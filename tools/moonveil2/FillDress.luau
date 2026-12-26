-- FillDress (Edit-time, 2026-12-25 "make some part of the island not empty"): dresses the island's sparse
-- ground with small anime-garden scenes built only from the Blender meshes (trees, bushes, ferns, flowers,
-- rocks, moss, bamboo), so no corner of the walkable grass is bare.
--
-- How it decides: a 40-stud grid over the island counts what already stands in each cell; a grass cell with
-- fewer than SPARSE things gets one theme, chosen by where it is and a stable hash:
--   grove       2-3 trees, bushes, ferns, flowers, a mossy rock         (the old groves get these first)
--   meadow      flower carpets and wildflower clumps, a bush or two     (the wolf meadow and lake shore: plants only)
--   rockGarden  rocks with moss, ferns, spider lilies, one small tree
--   bamboo      a bamboo copse with ferns at its feet
-- Rules: only on Grass (never path, sand, rock or water) with a gentle slope; solids (trees, rocks, bushes,
-- bamboo) stay off the paths, away from the arrival, shrine, Moonwell and dock, out of the wolf meadow and the
-- lake shore, and clear of everything already standing (an overlap test); trees keep 14 studs apart.
-- Every tree gets its trunk boxes (as TreePlant does), every bush a collision box, every rock the data's boxes.
-- All of it goes in MoonveilNew.FillDress; restore() moves that folder (never deletes) into
-- ServerStorage.MoonveilRetired.FillDress.
--
--   require(ServerStorage.NimbaraDev.FillDress:Clone()).run()      -- returns a count per theme and kind
--   require(ServerStorage.NimbaraDev.FillDress:Clone()).restore()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local F = {}

local CELL = 40
local SPARSE = 10
local MESHES = ReplicatedStorage.Nimbara.Meshes

local TREES_BLOSSOM = { "TreeSakura1", "TreeSakura2", "TreeSakura3" }
local TREES_LEAF = { "TreeMoonoak1", "TreeMoonoak2", "TreeMoonoak3", "TreeWisteria1", "TreeWisteria2" }
local BUSHES = { "BushAzalea1", "BushAzalea2", "BushCamellia1", "BushCamellia2", "BushCamellia3", "BushMoonbell1", "BushMoonbell2" }
local FERNS = { "PropFern1", "PropFern2", "PropFern3" }
local FLOWERS = { "PropWildflowerPink1", "PropWildflowerLilac1", "PropWildflowerGold1", "PropWildflowerBlue1", "PropWildflowerWhite1" }
local CARPETS = { "PropCarpetPink1", "PropCarpetLilac1", "PropCarpetGold1", "PropCarpetBlue1", "PropCarpetWhite1" }
local ROCKS = { "PropRock1", "PropRock2", "PropRock3" }
local MOSS = { "PropMoss1", "PropMoss2", "PropMoss3" }
local LILIES = { "PropSpiderLily1", "PropSpiderLily2" }
local SHROOMS = { "PropMushroom1", "PropMushroom2" }
local BAMBOO = { "PropBamboo1", "PropBamboo2", "PropBamboo3" }

local info = {}
local function meshInfo(name)
	if info[name] == nil then
		local mod = MESHES:FindFirstChild(name)
		info[name] = if mod then require(mod:Clone()) else false
	end
	return info[name] or nil
end

-- deterministic randomness: a run gives the same island every time

local island, folder
local counts = {}
local function count(k, n)
	counts[k] = (counts[k] or 0) + (n or 1)
end

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.IgnoreWater = false

-- ground under (x, z): position, material, normal (nil over the void)
local function probe(x: number, z: number)
	local hit = workspace:Raycast(Vector3.new(x, 420, z), Vector3.new(0, -600, 0), terrainOnly)
	if not hit then
		return nil
	end
	return hit.Position, hit.Material, hit.Normal
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include

-- is anything solid or visible already standing in this box? (ignores invisible markers and soft ground cover)
local SOFT = { Fern = true, Flowers = true, Carpet = true, Moss = true, Plants = true, Wildflowers = true, Lily = true, Mushroom = true, Reeds = true }
local function blocked(pos: Vector3, r: number, h: number): boolean
	for _, p in workspace:GetPartBoundsInBox(CFrame.new(pos + Vector3.new(0, h / 2 + 0.3, 0)), Vector3.new(r * 2, h, r * 2), overlap) do
		if p:IsA("BasePart") and (p.CanCollide or p.Transparency < 0.9) then
			local m = p:FindFirstAncestorOfClass("Model")
			if not (m and SOFT[m.Name]) then
				return true
			end
		end
	end
	return false
end

-- keep-clear zones for solids (world positions, radius)
local CLEAR = {}
local PLANTS_ONLY = {}
local function inZones(list, p: Vector3): boolean
	for _, z in list do
		if ((p - z.at) * Vector3.new(1, 0, 1)).Magnitude < z.r then
			return true
		end
	end
	return false
end

-- a path within `r` studs? (the paths are painted Cobblestone/Mud/Sand/Slate terrain)
local PATHY = { [Enum.Material.Cobblestone] = true, [Enum.Material.Mud] = true, [Enum.Material.Sand] = true, [Enum.Material.Slate] = true,
	[Enum.Material.Basalt] = true, [Enum.Material.Rock] = true, [Enum.Material.Water] = true }
local function nearPath(p: Vector3, r: number): boolean
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local _, mat = probe(p.X + math.cos(a) * r, p.Z + math.sin(a) * r)
		if mat == nil or PATHY[mat] then
			return true
		end
	end
	return false
end

local trees = {}
local function treeClear(p: Vector3, d: number): boolean
	for _, q in trees do
		if ((p - q) * Vector3.new(1, 0, 1)).Magnitude < d then
			return false
		end
	end
	return true
end

local function marker(m: Model, mesh: string, cf: CFrame, scale: number, near: number, sway: number?, parts: string?)
	local mk = Instance.new("Part")
	mk.Name = "Marker"
	mk.Size = Vector3.one
	mk.Anchored, mk.CanCollide, mk.CanQuery, mk.CanTouch = true, false, false, false
	mk.Transparency = 1
	mk.CastShadow = false
	mk.CFrame = cf
	mk:SetAttribute("Forge", "blender")
	mk:SetAttribute("Mesh", mesh)
	mk:SetAttribute("Scale", scale)
	mk:SetAttribute("Near", near)
	mk:SetAttribute("FillDress", true)
	if sway then
		mk:SetAttribute("SwayAmp", math.rad(sway))
	end
	if parts then
		mk:SetAttribute("Parts", parts)
	end
	mk.Parent = m
	m.PrimaryPart = mk
	return mk
end

local function boxesFrom(m: Model, data, cf: CFrame, scale: number, material)
	if not data.boxes then
		return
	end
	for row in string.gmatch(data.boxes, "[^;]+") do
		local n = {}
		for x in string.gmatch(row, "[%-%d%.]+") do
			n[#n + 1] = tonumber(x)
		end
		local b = Instance.new("Part")
		b.Name = "Collision"
		b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, true, true, false
		b.Transparency = 1
		b.CastShadow = false
		b.Material = material
		b.Size = Vector3.new(n[4], n[5], n[6]) * scale
		b.CFrame = cf * CFrame.new(Vector3.new(n[1], n[2], n[3]) * scale)
		b.Parent = m
	end
end

local function yawAt(p: Vector3)
	return CFrame.Angles(0, (p.X * 7.13 + p.Z * 3.71) % (math.pi * 2), 0)
end

-- --------------------------------------------------------------------------------------------- the pieces
local function plantTree(group: Instance, foot: Vector3, mesh: string, scale: number): boolean
	local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)
	local bark = MESHES:FindFirstChild(mesh .. "_Bark")
	if not bark then
		return false
	end
	local cf = CFrame.new(foot - Vector3.new(0, 0.4 * scale, 0)) * yawAt(foot)
	local m = Instance.new("Model")
	m.Name = mesh .. "_Fill"
	m:SetAttribute("TreeMesh", mesh)
	local parts = { "Bark", "Crown" }
	for k = 1, 6 do
		if MESHES:FindFirstChild(mesh .. "_Leaf" .. k) then
			table.insert(parts, "Leaf" .. k)
		end
	end
	-- fill trees draw a little nearer than the landmark trees, so the many groves stay light
	marker(m, mesh, cf, scale, 360, 0.5, table.concat(parts, ","))
	local col = BM.collision(require(bark:Clone()), cf, m)
	for _, b in col:GetChildren() do
		b.Material = Enum.Material.Wood
		local wide = if b.Size.Y < 6 and b.Position.Y - cf.Y < 4 then 1.2 else 1.18
		b.Size = Vector3.new(b.Size.X * wide * scale, b.Size.Y * scale, b.Size.Z * wide * scale)
		b.CFrame = cf * CFrame.new(cf:PointToObjectSpace(b.Position) * scale) * (cf.Rotation:Inverse() * b.CFrame.Rotation)
	end
	m.Parent = group
	table.insert(trees, foot)
	count("Tree")
	return true
end

local function plantBush(group: Instance, foot: Vector3, mesh: string, scale: number)
	local data = meshInfo(mesh)
	if not data then
		return
	end
	local m = Instance.new("Model")
	m.Name = "Bush"
	m:SetAttribute("BushMesh", mesh)
	local cf = CFrame.new(foot - Vector3.new(0, 0.15, 0)) * yawAt(foot)
	marker(m, mesh, cf, scale, 260, 1.2)
	local box = Instance.new("Part")
	box.Name = "Collision"
	box.Anchored, box.CanCollide, box.CanQuery, box.CanTouch = true, true, true, false
	box.Transparency = 1
	box.CastShadow = false
	box.Material = Enum.Material.Grass
	local hw = data.size.X * 0.36 * scale
	local h = math.max(3.2, data.size.Y * 0.72 * scale)
	box.Size = Vector3.new(hw * 2, h, hw * 2)
	box.CFrame = cf * CFrame.new(0, h / 2 + 0.15, 0)
	box.Parent = m
	m.Parent = group
	count("Bush")
end

local function plantSoft(group: Instance, name: string, foot: Vector3, mesh: string, scale: number, sway: number?, near: number?)
	if not meshInfo(mesh) then
		return
	end
	local m = Instance.new("Model")
	m.Name = name
	marker(m, mesh, CFrame.new(foot - Vector3.new(0, 0.05, 0)) * yawAt(foot), scale, near or 220, sway)
	m.Parent = group
	count(name)
end

local function plantRock(group: Instance, foot: Vector3, mesh: string, scale: number)
	local data = meshInfo(mesh)
	if not data then
		return
	end
	local m = Instance.new("Model")
	m.Name = "Rock"
	local cf = CFrame.new(foot - Vector3.new(0, 0.25 * scale, 0)) * yawAt(foot)
	marker(m, mesh, cf, scale, 320)
	boxesFrom(m, data, cf, scale, Enum.Material.Slate)
	m.Parent = group
	count("Rock")
end

local function plantBamboo(group: Instance, foot: Vector3, mesh: string, scale: number)
	local m = Instance.new("Model")
	m.Name = "Bamboo"
	marker(m, mesh, CFrame.new(foot - Vector3.new(0, 0.2, 0)) * yawAt(foot), scale, 420, 1.6)
	local c = Instance.new("Part")
	c.Name = "Collision"
	c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, true, true, false
	c.Transparency = 1
	c.CastShadow = false
	c.Material = Enum.Material.Wood
	c.Size = Vector3.new(0.8, 9 * scale, 0.8)
	c.CFrame = CFrame.new(foot + Vector3.new(0, 4.5 * scale, 0))
	c.Parent = m
	m.Parent = group
	count("Bamboo")
end

-- --------------------------------------------------------------------------------------------- placement
local function pick(list, rng)
	return list[rng:NextInteger(1, #list)]
end

-- a spot in the cell for something of radius r: grass, gentle slope, (solid) off paths and clear zones and not
-- crowding what stands there. Returns the ground point or nil after a few tries.
local function spot(cx: number, cz: number, rng, r: number, solid: boolean, spread: number?)
	spread = spread or CELL * 0.45
	for _ = 1, 10 do
		local x, z = cx + rng:NextNumber(-spread, spread), cz + rng:NextNumber(-spread, spread)
		local p, mat, n = probe(x, z)
		if p and mat == Enum.Material.Grass and n.Y > (if solid then 0.88 else 0.8) then
			if solid then
				if not inZones(CLEAR, p) and not inZones(PLANTS_ONLY, p) and not nearPath(p, r + 3) and not blocked(p, r, 6) then
					return p
				end
			elseif not blocked(p, r * 0.6, 1.5) then
				return p
			end
		end
	end
	return nil
end

local function softRing(group, cx, cz, rng, n, pool, name, scale0, scale1, sway, spread)
	for _ = 1, n do
		local p = spot(cx, cz, rng, 1, false, spread)
		if p then
			plantSoft(group, name, p, pick(pool, rng), rng:NextNumber(scale0, scale1), sway)
		end
	end
end

local THEMES = {}
function THEMES.grove(group, cx, cz, rng, district)
	local nT = rng:NextInteger(2, 3)
	local blossom = rng:NextNumber() < 0.5
	for _ = 1, nT do
		local p = spot(cx, cz, rng, 6, true)
		if p and treeClear(p, 14) then
			plantTree(group, p, pick(if blossom then TREES_BLOSSOM else TREES_LEAF, rng), rng:NextNumber(0.75, 1.05))
		end
	end
	for _ = 1, rng:NextInteger(2, 4) do
		local p = spot(cx, cz, rng, 2.5, true)
		if p then
			plantBush(group, p, pick(BUSHES, rng), rng:NextNumber(0.6, 1.0))
		end
	end
	softRing(group, cx, cz, rng, rng:NextInteger(5, 8), FERNS, "Fern", 0.6, 1.0, 2)
	softRing(group, cx, cz, rng, rng:NextInteger(3, 6), FLOWERS, "Flowers", 0.8, 1.2, 3)
	softRing(group, cx, cz, rng, rng:NextInteger(1, 3), SHROOMS, "Mushroom", 0.7, 1.1, nil)
	local r = spot(cx, cz, rng, 2, true)
	if r then
		plantRock(group, r, pick(ROCKS, rng), rng:NextNumber(0.6, 1.0))
		plantSoft(group, "Moss", r + Vector3.new(1.2, 0, 0.8), pick(MOSS, rng), 0.8, nil)
	end
end

function THEMES.meadow(group, cx, cz, rng, district)
	softRing(group, cx, cz, rng, rng:NextInteger(5, 8), CARPETS, "Carpet", 0.9, 1.4, nil, CELL * 0.48)
	softRing(group, cx, cz, rng, rng:NextInteger(6, 10), FLOWERS, "Flowers", 0.8, 1.3, 3, CELL * 0.48)
	softRing(group, cx, cz, rng, rng:NextInteger(1, 3), FERNS, "Fern", 0.5, 0.8, 2)
	if district ~= "open" then
		for _ = 1, rng:NextInteger(1, 2) do
			local p = spot(cx, cz, rng, 2.5, true)
			if p then
				plantBush(group, p, pick(BUSHES, rng), rng:NextNumber(0.55, 0.85))
			end
		end
	end
end

function THEMES.rockGarden(group, cx, cz, rng, district)
	for _ = 1, rng:NextInteger(2, 4) do
		local p = spot(cx, cz, rng, 2.5, true, CELL * 0.3)
		if p then
			plantRock(group, p, pick(ROCKS, rng), rng:NextNumber(0.7, 1.3))
			plantSoft(group, "Moss", p + Vector3.new(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5)), pick(MOSS, rng), rng:NextNumber(0.7, 1.1), nil)
		end
	end
	softRing(group, cx, cz, rng, rng:NextInteger(4, 6), FERNS, "Fern", 0.6, 1.0, 2, CELL * 0.35)
	softRing(group, cx, cz, rng, rng:NextInteger(2, 4), LILIES, "Lily", 0.8, 1.1, 2, CELL * 0.35)
	local p = spot(cx, cz, rng, 5, true)
	if p and treeClear(p, 14) then
		plantTree(group, p, pick(TREES_BLOSSOM, rng), rng:NextNumber(0.6, 0.8))
	end
end

function THEMES.bamboo(group, cx, cz, rng, district)
	local c = spot(cx, cz, rng, 4, true, CELL * 0.3)
	if not c then
		return THEMES.meadow(group, cx, cz, rng, district)
	end
	for _ = 1, rng:NextInteger(5, 8) do
		local q = c + Vector3.new(rng:NextNumber(-3.5, 3.5), 0, rng:NextNumber(-3.5, 3.5))
		local p, mat, n = probe(q.X, q.Z)
		if p and mat == Enum.Material.Grass and n.Y > 0.85 and not blocked(p, 0.5, 6) then
			plantBamboo(group, p, pick(BAMBOO, rng), rng:NextNumber(0.75, 1.1))
		end
	end
	softRing(group, c.X, c.Z, rng, 5, FERNS, "Fern", 0.6, 1.0, 2, 6)
end

-- --------------------------------------------------------------------------------------------- run
local function setupZones()
	local function at(name)
		local m = island:FindFirstChild(name, true)
		if m then
			local cf = if m:IsA("Model") then m:GetBoundingBox() else m.CFrame
			return cf.Position
		end
		return nil
	end
	CLEAR = {}
	PLANTS_ONLY = {}
	local arrival = at("ArrivalCircle")
	if arrival then
		table.insert(CLEAR, { at = arrival, r = 34 })
	end
	local shrine = at("MoonShrine")
	if shrine then
		table.insert(CLEAR, { at = shrine, r = 26 })
	end
	table.insert(CLEAR, { at = Vector3.new(1406, 186.7, 834), r = 50 }) -- the Moonwell
	table.insert(CLEAR, { at = Vector3.new(1626, 185, 1176), r = 22 }) -- the lake dock trail
	-- the wolf meadow and the lake shore keep open ground for the fights there: plants, never solids
	local den = island:FindFirstChild("Habitat_Petalwolf")
	table.insert(PLANTS_ONLY, { at = if den then den.Position else Vector3.new(1740, 185, 1055), r = 75 })
	table.insert(PLANTS_ONLY, { at = Vector3.new(1655, 185, 1210), r = 52 })
	for _, sp in island:GetDescendants() do
		if sp:IsA("SpawnLocation") then
			table.insert(CLEAR, { at = sp.Position, r = 16 })
		end
	end
end

local DISTRICT = {
	{ name = "grove", at = Vector3.new(1242.5, 185, 862.5), r = 70 }, -- the old grove (Rootwarden)
	{ name = "grove", at = Vector3.new(1530, 185, 1300), r = 65 }, -- the south grove (Camellia Mantis)
	{ name = "grove", at = Vector3.new(1455, 185, 762.5), r = 55 }, -- the woods below the spring mesa (Shardbat)
	{ name = "open", at = Vector3.new(1740, 185, 1055), r = 80 }, -- the wolf meadow
	{ name = "open", at = Vector3.new(1655, 185, 1210), r = 55 }, -- the lake shore
}

function F.run()
	island = workspace.MoonveilNew
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	counts = {}
	trees = {}
	setupZones()
	for _, t in (island:FindFirstChild("Trees") or island):GetDescendants() do
		if t:IsA("BasePart") and t.Name == "Marker" and t:GetAttribute("Forge") == "blender" then
			table.insert(trees, t.Position)
		end
	end
	folder = island:FindFirstChild("FillDress")
	if folder then
		return "FillDress already exists (" .. #folder:GetChildren() .. " groups); restore() first to rebuild"
	end
	folder = Instance.new("Folder")
	folder.Name = "FillDress"
	folder.Parent = island
	local cf, size = island:GetBoundingBox()
	local x0, z0 = cf.X - size.X / 2, cf.Z - size.Z / 2
	local nx, nz = math.ceil(size.X / CELL), math.ceil(size.Z / CELL)
	local density = {}
	for _, p in island:GetDescendants() do
		if p:IsA("BasePart") and (p:GetAttribute("Forge") == "blender" or (p.Transparency < 1 and p.Size.Magnitude > 1.5)) then
			local k = math.floor((p.Position.X - x0) / CELL) .. "," .. math.floor((p.Position.Z - z0) / CELL)
			density[k] = (density[k] or 0) + 1
		end
	end
	local cells = 0
	for j = 0, nz - 1 do
		for i = 0, nx - 1 do
			if (density[i .. "," .. j] or 0) >= SPARSE then
				continue
			end
			local cx, cz = x0 + (i + 0.5) * CELL, z0 + (j + 0.5) * CELL
			local p, mat = probe(cx, cz)
			if not p then
				continue
			end
			-- a cell counts if at least some of it is grass
			local grassy = mat == Enum.Material.Grass
			if not grassy then
				for _, o in { Vector3.new(12, 0, 0), Vector3.new(-12, 0, 0), Vector3.new(0, 0, 12), Vector3.new(0, 0, -12) } do
					local _, m2 = probe(cx + o.X, cz + o.Z)
					if m2 == Enum.Material.Grass then
						grassy = true
						break
					end
				end
			end
			if not grassy then
				continue
			end
			local rng = Random.new(i * 7919 + j * 104729 + 17)
			local district = "any"
			for _, d in DISTRICT do
				if ((p - d.at) * Vector3.new(1, 0, 1)).Magnitude < d.r then
					district = d.name
					break
				end
			end
			local theme
			if district == "open" then
				theme = "meadow"
			elseif district == "grove" then
				theme = if rng:NextNumber() < 0.8 then "grove" else "rockGarden"
			else
				local roll = rng:NextNumber()
				theme = if roll < 0.36 then "grove" elseif roll < 0.68 then "meadow" elseif roll < 0.88 then "rockGarden" else "bamboo"
			end
			local group = Instance.new("Model")
			group.Name = "Fill_" .. theme .. "_" .. i .. "_" .. j
			group:SetAttribute("Theme", theme)
			THEMES[theme](group, cx, cz, rng, district)
			if #group:GetChildren() > 0 then
				group.Parent = folder
				cells += 1
				count("theme:" .. theme)
			else
				group:Destroy()
			end
			if cells % 6 == 0 then
				task.wait()
			end
		end
	end
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return string.format("filled %d cells: %s", cells, table.concat(out, ", "))
end

-- accents (second pass): the first fill counted any part as "dressed", so slopes covered only in small flowers
-- stayed open. This pass counts only big things (trees, bushes, rocks, bamboo, buildings) on a half-offset grid
-- and plants a small copse wherever a cell has none: a tree or two, bushes and a mossy rock. Built into
-- MoonveilNew.FillAccents; restoreAccents() moves it to MoonveilRetired.
local BIG = { Tree = true } -- bushes, rocks and bamboo alone still read as open ground from eye height
local function isBig(p: BasePart): boolean
	local mesh = p:GetAttribute("Mesh")
	if typeof(mesh) == "string" then
		for prefix in BIG do
			if string.sub(mesh, 1, #prefix) == prefix then
				return true
			end
		end
		-- built props (bridge, shrine, lanterns, torii...) also count; ground cover does not
		if string.sub(mesh, 1, 4) == "Prop" then
			for _, soft in { "Fern", "Wildflower", "Carpet", "Moss", "SpiderLily", "Mushroom", "StepStone", "Lily", "Reed", "Petal" } do
				if string.find(mesh, soft, 5, true) then
					return false
				end
			end
			return true
		end
		return false
	end
	return p.Transparency < 1 and p.Size.Magnitude > 8 and not p:IsDescendantOf(workspace.Terrain)
end

function F.accents()
	island = workspace.MoonveilNew
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	counts = {}
	setupZones()
	trees = {}
	if island:FindFirstChild("FillAccents") then
		return "FillAccents already exists; restoreAccents() first"
	end
	local big = {}
	local cf, size = island:GetBoundingBox()
	local x0, z0 = cf.X - size.X / 2 + CELL / 2, cf.Z - size.Z / 2 + CELL / 2
	for _, p in island:GetDescendants() do
		if p:IsA("BasePart") and isBig(p) then
			local k = math.floor((p.Position.X - x0) / CELL) .. "," .. math.floor((p.Position.Z - z0) / CELL)
			big[k] = (big[k] or 0) + 1
			local mesh = p:GetAttribute("Mesh")
			if typeof(mesh) == "string" and string.sub(mesh, 1, 4) == "Tree" then
				table.insert(trees, p.Position)
			end
		end
	end
	folder = Instance.new("Folder")
	folder.Name = "FillAccents"
	folder.Parent = island
	local nx, nz = math.ceil(size.X / CELL), math.ceil(size.Z / CELL)
	local cells = 0
	for j = 0, nz - 2 do
		for i = 0, nx - 2 do
			if (big[i .. "," .. j] or 0) > 0 then
				continue
			end
			local cx, cz = x0 + (i + 0.5) * CELL, z0 + (j + 0.5) * CELL
			local p, mat = probe(cx, cz)
			if not p or mat ~= Enum.Material.Grass or inZones(CLEAR, p) then
				continue
			end
			local rng = Random.new(i * 6271 + j * 99991 + 5)
			local group = Instance.new("Model")
			group.Name = "Accent_" .. i .. "_" .. j
			local open = inZones(PLANTS_ONLY, p)
			if open then
				-- the wolf meadow and lake shore stay open for fights: clumps of flowers and ferns only
				softRing(group, cx, cz, rng, rng:NextInteger(4, 6), FLOWERS, "Flowers", 0.9, 1.3, 3, CELL * 0.4)
				softRing(group, cx, cz, rng, rng:NextInteger(2, 4), FERNS, "Fern", 0.6, 0.9, 2, CELL * 0.4)
			else
				local pool = if rng:NextNumber() < 0.45 then { "TreeMaple1", "TreeMaple2" } else TREES_BLOSSOM
				for _ = 1, rng:NextInteger(1, 2) do
					local q = spot(cx, cz, rng, 6, true, CELL * 0.35)
					if q and treeClear(q, 14) then
						plantTree(group, q, pick(pool, rng), rng:NextNumber(0.7, 1.0))
					end
				end
				for _ = 1, rng:NextInteger(1, 3) do
					local q = spot(cx, cz, rng, 2.5, true, CELL * 0.4)
					if q then
						plantBush(group, q, pick(BUSHES, rng), rng:NextNumber(0.6, 0.95))
						plantSoft(group, "Fern", q + Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2)), pick(FERNS, rng), 0.7, 2)
					end
				end
				local q = spot(cx, cz, rng, 2, true, CELL * 0.4)
				if q and rng:NextNumber() < 0.6 then
					plantRock(group, q, pick(ROCKS, rng), rng:NextNumber(0.6, 1.0))
					plantSoft(group, "Moss", q + Vector3.new(1.1, 0, 0.7), pick(MOSS, rng), 0.8, nil)
				end
				softRing(group, cx, cz, rng, rng:NextInteger(3, 5), FLOWERS, "Flowers", 0.8, 1.2, 3, CELL * 0.4)
			end
			if #group:GetChildren() > 0 then
				group.Parent = folder
				cells += 1
			else
				group:Destroy()
			end
			if cells % 6 == 0 then
				task.wait()
			end
		end
	end
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return string.format("accented %d cells: %s", cells, table.concat(out, ", "))
end

-- the arrival is the first thing a player sees, but its lawn stays clear of solids for spawning: ring it with
-- walk-through drifts (carpets, wildflowers, spider lilies, ferns) from just outside the circle out to the
-- clear-zone edge, keeping the paths open. Built as FillAccents.ArrivalGarden.
function F.arrivalGarden()
	island = workspace.MoonveilNew
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	counts = {}
	local acc = island:FindFirstChild("FillAccents")
	if not acc then
		return "run accents() first"
	end
	if acc:FindFirstChild("ArrivalGarden") then
		return "ArrivalGarden already exists"
	end
	local circle = island:FindFirstChild("ArrivalCircle")
	local c = circle:GetBoundingBox().Position
	local group = Instance.new("Model")
	group.Name = "ArrivalGarden"
	local rng = Random.new(2412)
	-- drifts: a centre and a few plants of one kind around it, so colour reads in clumps, not confetti
	for _ = 1, 26 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(17, 33)
		local dc = c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local p0, mat = probe(dc.X, dc.Z)
		if p0 and mat == Enum.Material.Grass and not nearPath(p0, 3) then
			local roll = rng:NextNumber()
			local pool, name, s0, s1, sway =
				CARPETS, "Carpet", 1.0, 1.5, nil
			if roll < 0.4 then
				pool, name, s0, s1, sway = FLOWERS, "Flowers", 0.9, 1.3, 3
			elseif roll < 0.55 then
				pool, name, s0, s1, sway = LILIES, "Lily", 0.8, 1.1, 2
			elseif roll < 0.7 then
				pool, name, s0, s1, sway = FERNS, "Fern", 0.6, 0.95, 2
			end
			local kind = pick(pool, rng)
			for _ = 1, rng:NextInteger(3, 6) do
				local q = dc + Vector3.new(rng:NextNumber(-3.5, 3.5), 0, rng:NextNumber(-3.5, 3.5))
				local p, m2, n = probe(q.X, q.Z)
				if p and m2 == Enum.Material.Grass and n.Y > 0.8 and not nearPath(p, 2) and not blocked(p, 0.6, 1.5) then
					plantSoft(group, name, p, kind, rng:NextNumber(s0, s1), sway)
				end
			end
		end
	end
	group.Parent = acc
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return "arrival garden: " .. table.concat(out, ", ")
end

-- the Moonwell waterfall lands on bare slate at the mesa foot, a few studs short of its stream: dress it as a plunge
-- basin. Wet boulders in an arc round the splash (solid, left clear of the strands' landing points), moss and ferns
-- on the cliff foot, reeds along the first stretch of stream and lily pads where the pool is wide enough.
-- Built as FillAccents.MoonwellBasin.
local function isWater(x: number, z: number): (boolean, Vector3?)
	local h = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -500, 0), terrainOnly)
	return h ~= nil and h.Material == Enum.Material.Water, h and h.Position
end

function F.wellDress()
	island = workspace.MoonveilNew
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	counts = {}
	local acc = island:FindFirstChild("FillAccents")
	local wf = island:FindFirstChild("Waterfall")
	if not acc or not wf then
		return "needs FillAccents and Waterfall"
	end
	if acc:FindFirstChild("MoonwellBasin") then
		return "MoonwellBasin already exists"
	end
	-- where the strands land
	local lands = {}
	for _, a in wf:GetDescendants() do
		if a:IsA("Attachment") and string.sub(a.Name, 1, 6) == "Bottom" then
			table.insert(lands, a.WorldPosition)
		end
	end
	if #lands == 0 then
		return "no strand landings"
	end
	local c = Vector3.zero
	for _, p in lands do
		c += p
	end
	c /= #lands
	local function clearOfStrands(p: Vector3, r: number): boolean
		for _, q in lands do
			if ((p - q) * Vector3.new(1, 0, 1)).Magnitude < r + 2.2 then
				return false
			end
		end
		return true
	end
	local group = Instance.new("Model")
	group.Name = "MoonwellBasin"
	local rng = Random.new(8344)
	-- boulders: an arc round the splash, bigger at the back against the cliff
	local placed = 0
	for k = 0, 17 do
		local a = k / 18 * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local r = rng:NextNumber(6.5, 10)
		local q = c + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local p, mat, n = probe(q.X, q.Z)
		local wet = isWater(q.X, q.Z)
		if p and p.Y < c.Y + 4 and not wet and n.Y > 0.6 and clearOfStrands(p, 2) and not blocked(p, 2, 4) then
			plantRock(group, p, pick(ROCKS, rng), rng:NextNumber(0.55, 1.05))
			plantSoft(group, "Moss", p + Vector3.new(rng:NextNumber(-1.4, 1.4), 0, rng:NextNumber(-1.4, 1.4)), pick(MOSS, rng), rng:NextNumber(0.7, 1.1), nil)
			placed += 1
		end
	end
	-- ferns and moss along the cliff foot either side of the fall
	for _ = 1, 22 do
		local q = c + Vector3.new(rng:NextNumber(-16, 16), 0, rng:NextNumber(-12, 6))
		local p, mat, n = probe(q.X, q.Z)
		-- stay on the basin floor: ledges up the cliff face read as plants hanging in the air
		if p and p.Y < c.Y + 3.5 and not isWater(q.X, q.Z) and n.Y > 0.7 and clearOfStrands(p, 1) and not blocked(p, 0.6, 1.5) then
			if rng:NextNumber() < 0.6 then
				plantSoft(group, "Fern", p, pick(FERNS, rng), rng:NextNumber(0.7, 1.1), 2)
			else
				plantSoft(group, "Moss", p, pick(MOSS, rng), rng:NextNumber(0.8, 1.2), nil)
			end
		end
	end
	-- reeds on the banks and lily pads on open water, down the first 45 studs of stream
	local pads = {}
	for _ = 1, 140 do
		local q = c + Vector3.new(rng:NextNumber(-14, 22), 0, rng:NextNumber(0, 45))
		local wet, hit = isWater(q.X, q.Z)
		if wet then
			-- lily pads only where water reaches 2.5 studs on every side
			local open = true
			for _, o in { Vector3.new(2.5, 0, 0), Vector3.new(-2.5, 0, 0), Vector3.new(0, 0, 2.5), Vector3.new(0, 0, -2.5) } do
				if not isWater(q.X + o.X, q.Z + o.Z) then
					open = false
					break
				end
			end
			local spaced = true
			for _, o in pads do
				if (o - hit).Magnitude < 3.2 then
					spaced = false
					break
				end
			end
			if open and spaced and rng:NextNumber() < 0.5 then
				table.insert(pads, hit)
				plantSoft(group, "Lily", hit + Vector3.new(0, 0.05, 0), pick({ "PropLilyPad1", "PropLilyPad2" }, rng), rng:NextNumber(0.7, 1.0), nil)
			end
		else
			local bank = false
			for _, o in { Vector3.new(2, 0, 0), Vector3.new(-2, 0, 0), Vector3.new(0, 0, 2), Vector3.new(0, 0, -2) } do
				if isWater(q.X + o.X, q.Z + o.Z) then
					bank = true
					break
				end
			end
			if bank then
				local p, mat, n = probe(q.X, q.Z)
				if p and n.Y > 0.6 and not blocked(p, 0.5, 1.5) then
					plantSoft(group, "Reeds", p, pick({ "PropReeds1", "PropReeds2" }, rng), rng:NextNumber(0.7, 1.05), 3)
				end
			end
		end
	end
	group.Parent = acc
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return string.format("Moonwell basin (splash at %d,%d,%d): %s", c.X, c.Y, c.Z, table.concat(out, ", "))
end

function F.restoreAccents()
	local f = workspace.MoonveilNew:FindFirstChild("FillAccents")
	if f then
		f.Parent = game.ServerStorage:FindFirstChild("MoonveilRetired") or game.ServerStorage
		f.Name = "FillAccents_retired"
	end
	return "ok"
end

-- maple accents (TreeMaple1-2, added after the first fill): every third filled moon-oak becomes a maple at the
-- same foot (the oak model is retired, never deleted)
function F.addMaples()
	island = workspace.MoonveilNew
	local f = island:FindFirstChild("FillDress")
	if not f then
		return "no FillDress"
	end
	local store = ServerStorage:FindFirstChild("MoonveilRetired")
	local old = store:FindFirstChild("FillDressSwapped") or Instance.new("Folder")
	old.Name = "FillDressSwapped"
	old.Parent = store
	counts = {}
	trees = {}
	local n, made = 0, 0
	for _, m in f:GetDescendants() do
		if m:IsA("Model") and m.Name:match("^TreeMoonoak%d_Fill$") then
			n += 1
			if n % 3 == 1 then
				local mk = m:FindFirstChild("Marker")
				local scale = mk:GetAttribute("Scale") or 1
				local foot = mk.Position + Vector3.new(0, 0.4 * scale, 0)
				local group = m.Parent
				m:SetAttribute("OldParent", group:GetFullName())
				m.Parent = old
				if plantTree(group, foot, "TreeMaple" .. (n % 2 + 1), scale * 0.95) then
					made += 1
				end
			end
		end
	end
	return string.format("%d moon-oaks seen, %d became maples", n, made)
end

-- thicket pass (2026-12-26 "filled with enough stuff where it's kinda crowded but smooth"): a finer 20-stud
-- grid counts everything mid-size that stands in each cell (trees, bushes, rocks, ferns, flowers, carpets,
-- lanterns; not the ground cover) and layers a small vignette into any grass cell with fewer than THICK things:
-- a bush or two with ferns and a flower clump at its foot, a mossy rock with lilies, or (wolf meadow, lake shore)
-- flowers only. Solids keep off paths and clear zones and out of each other (the spot test), so it stays walkable.
-- Built into MoonveilNew.FillThicket; restoreThicket() moves it to MoonveilRetired.
local THICK_CELL, THICK = 20, 4
function F.thicket()
	island = workspace.MoonveilNew
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	counts = {}
	setupZones()
	trees = {}
	if island:FindFirstChild("FillThicket") then
		return "FillThicket already exists; restoreThicket() first"
	end
	local cf, size = island:GetBoundingBox()
	local x0, z0 = cf.X - size.X / 2, cf.Z - size.Z / 2
	local dens = {}
	local gc = island:FindFirstChild("GroundCover")
	for _, p in island:GetDescendants() do
		if p:IsA("BasePart") and (p.Name == "Marker" or p:GetAttribute("Forge") == "blender") and not (gc and p:IsDescendantOf(gc)) then
			local k = math.floor((p.Position.X - x0) / THICK_CELL) .. "," .. math.floor((p.Position.Z - z0) / THICK_CELL)
			dens[k] = (dens[k] or 0) + 1
			local mesh = p:GetAttribute("Mesh")
			if typeof(mesh) == "string" and string.sub(mesh, 1, 4) == "Tree" then
				table.insert(trees, p.Position)
			end
		end
	end
	folder = Instance.new("Folder")
	folder.Name = "FillThicket"
	folder.Parent = island
	local nx, nz = math.ceil(size.X / THICK_CELL), math.ceil(size.Z / THICK_CELL)
	local cells, n = 0, 0
	local sp = THICK_CELL * 0.45
	for j = 0, nz - 1 do
		for i = 0, nx - 1 do
			if (dens[i .. "," .. j] or 0) >= THICK then
				continue
			end
			local cx, cz = x0 + (i + 0.5) * THICK_CELL, z0 + (j + 0.5) * THICK_CELL
			local p, mat = probe(cx, cz)
			n += 1
			if n % 40 == 0 then
				task.wait()
			end
			if not p or mat ~= Enum.Material.Grass or inZones(CLEAR, p) then
				continue
			end
			local rng = Random.new(i * 7919 + j * 104729 + 11)
			local group = Instance.new("Model")
			group.Name = "Thicket_" .. i .. "_" .. j
			if inZones(PLANTS_ONLY, p) then
				softRing(group, cx, cz, rng, rng:NextInteger(2, 4), FLOWERS, "Flowers", 0.8, 1.2, 3, sp)
				softRing(group, cx, cz, rng, rng:NextInteger(1, 2), CARPETS, "Carpet", 0.8, 1.2, nil, sp)
			else
				local theme = rng:NextNumber()
				if theme < 0.6 then
					for _ = 1, rng:NextInteger(1, 2) do
						local q = spot(cx, cz, rng, 2.5, true, sp)
						if q then
							plantBush(group, q, pick(BUSHES, rng), rng:NextNumber(0.55, 0.9))
							for _ = 1, 2 do
								local a = rng:NextNumber() * math.pi * 2
								plantSoft(group, "Fern", q + Vector3.new(math.cos(a) * 2.4, 0, math.sin(a) * 2.4), pick(FERNS, rng), rng:NextNumber(0.55, 0.8), 2)
							end
						end
					end
					softRing(group, cx, cz, rng, rng:NextInteger(2, 3), FLOWERS, "Flowers", 0.8, 1.2, 3, sp)
				elseif theme < 0.85 then
					local q = spot(cx, cz, rng, 2, true, sp)
					if q then
						plantRock(group, q, pick(ROCKS, rng), rng:NextNumber(0.55, 0.9))
						plantSoft(group, "Moss", q + Vector3.new(1.1, 0, 0.7), pick(MOSS, rng), 0.75, nil)
					end
					softRing(group, cx, cz, rng, rng:NextInteger(1, 3), LILIES, "Lily", 0.8, 1.1, 2, sp)
					softRing(group, cx, cz, rng, rng:NextInteger(1, 2), FERNS, "Fern", 0.6, 0.9, 2, sp)
				else
					softRing(group, cx, cz, rng, rng:NextInteger(2, 3), CARPETS, "Carpet", 0.9, 1.3, nil, sp)
					softRing(group, cx, cz, rng, rng:NextInteger(2, 4), FLOWERS, "Flowers", 0.8, 1.2, 3, sp)
					softRing(group, cx, cz, rng, rng:NextInteger(0, 2), SHROOMS, "Mushroom", 0.7, 1.0, nil, sp)
				end
			end
			if #group:GetChildren() > 0 then
				group.Parent = folder
				cells += 1
			else
				group:Destroy()
			end
		end
	end
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return string.format("thicket: %d cells: %s", cells, table.concat(out, ", "))
end

function F.restoreThicket()
	local f = workspace.MoonveilNew:FindFirstChild("FillThicket")
	if f then
		f.Parent = game.ServerStorage:FindFirstChild("MoonveilRetired") or game.ServerStorage
		f.Name = "FillThicket_retired_" .. os.time()
	end
	return "ok"
end

function F.restore()
	island = workspace.MoonveilNew
	local f = island:FindFirstChild("FillDress")
	if not f then
		return "nothing to restore"
	end
	local r = ServerStorage:FindFirstChild("MoonveilRetired") or Instance.new("Folder")
	r.Name = "MoonveilRetired"
	r.Parent = ServerStorage
	f.Name = "FillDress_" .. os.time()
	f:SetAttribute("OldParent", island:GetFullName())
	f.Parent = r
	return "moved FillDress to " .. f:GetFullName()
end

return F
