-- HomeIsland (server): the look of every player's home island, around the village IslandService builds.
--
-- The village (Heart, farm field, pen, market, workbench, Sky Gate) keeps its spots in the middle, so every
-- player's saved builds stay where they were. Around it the island is laid out in a ring of small places:
--   Sky Orchard     the gather trees (Blender oaks and maples), ferns and clover underneath   (north)
--   Glimmer Hill    a soft grassy hill with rock faces; the gather rocks and glimmer ore       (north-east)
--   Lily Pond       a still pond with lily pads, lotus, reeds, stepping stones and a skiff    (south-west)
--   Flower Meadow   drifts of flowers round one great sakura                                  (south)
--   Blossom Grove   sakura trees over petal scatter and azaleas                               (west)
--   Cloud Lookout   a torii at the rim framing the sky, two stone lanterns, a bench           (south-east rim)
--   Bamboo Copse    (tier 3) a bamboo stand with ferns at its feet                            (far north-west)
--   Fox Shrine      (tier 4) a little hokora with lanterns and a fox                          (far south-west)
--   Wisteria Walk   (tier 5) three wisteria trees at the far north-east rim
-- and a frame of tall trees and bushes round the rim, with anime grass carpets on the open lawn.
--
-- Everything visible is a Blender mesh drawn on each client by ForgeDress from an invisible Marker
-- (Forge = "blender"); the server holds only the markers and the collision boxes, so a tree or rock can
-- never be walked through, and grass, flowers and ferns can.
--
--   HomeIsland.zone(island, id) -> local position or nil (not yet unlocked)
--   HomeIsland.shape(island)            terrain: the hill and the pond (safe to run again after a regrow)
--   HomeIsland.paths(island)            -> { { a, c, b } } quadratic paths from the village out to each place
--   HomeIsland.reserved(island, p)      -> true where nothing may be built (pond, hill, lookout, shrine)
--   HomeIsland.treeSpots(island) / rockSpots(island) -> gather node spots, ids stable as the island grows
--   HomeIsland.treeModel(parent, foot, rng) / rockModel(parent, foot, rng, ore) -> node models
--   HomeIsland.dress(island, folder, free)  fills the Scenery folder; free(localPos, r) says a spot is open

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)

local Terrain = workspace.Terrain
local MESHES = ReplicatedStorage.Nimbara.Meshes

local H = {}

---------------------------------------------------------------------------------------------------
-- Places (local positions on the lawn, relative to the island's centre)
local ZONES = {
	orchard = { at = Vector3.new(-4, 0, -66), r = 27, tier = 1, name = "Sky Orchard" },
	quarry = { at = Vector3.new(60, 0, -50), r = 18, tier = 1, name = "Glimmer Hill" },
	pond = { at = Vector3.new(-58, 0, 52), r = 13, tier = 1, name = "Lily Pond" },
	meadow = { at = Vector3.new(14, 0, 68), r = 20, tier = 1, name = "Flower Meadow" },
	grove = { at = Vector3.new(-72, 0, -22), r = 15, tier = 1, name = "Blossom Grove" },
	lookout = { dir = Vector3.new(0.74, 0, 0.67).Unit, inset = 13, r = 10, tier = 1, name = "Cloud Lookout" },
	bamboo = { at = Vector3.new(-40, 0, -104), r = 11, tier = 3, name = "Bamboo Copse" },
	shrine = { at = Vector3.new(-98, 0, 64), r = 9, tier = 4, name = "Fox Shrine" },
	wisteria = { at = Vector3.new(96, 0, -100), r = 11, tier = 5, name = "Wisteria Walk" },
}
H.ZONES = ZONES
local HILL_H = 8 -- Glimmer Hill's crown above the lawn
local POND_DEPTH = 4

local function tierOf(island): number
	return island.data.island.tier
end
local function radiusOf(island): number
	return Config.Tiers[tierOf(island)].radius
end

function H.zone(island, id: string): Vector3?
	local z = ZONES[id]
	if not z or tierOf(island) < z.tier then
		return nil
	end
	if z.dir then
		return z.dir * (radiusOf(island) - z.inset)
	end
	return z.at
end

local function inZone(island, p: Vector3, id: string, pad: number?): boolean
	local at = H.zone(island, id)
	return at ~= nil and ((p - at) * Vector3.new(1, 0, 1)).Magnitude < ZONES[id].r + (pad or 0)
end

-- nothing may be built in the pond, on the hill, at the lookout or by the shrine
function H.reserved(island, p: Vector3): boolean
	return inZone(island, p, "pond", 2) or inZone(island, p, "quarry", 1) or inZone(island, p, "lookout", 2)
		or inZone(island, p, "shrine", 1) or inZone(island, p, "wisteria", 0)
end

---------------------------------------------------------------------------------------------------
-- Terrain
-- the lawn's surface (the sculpted grass sits GroundOffset above the island's centre height)
local function lawnY(island): number
	return island.center.Y + Config.GroundOffset
end

function H.shape(island)
	local c = island.center
	local y0 = lawnY(island)
	-- Glimmer Hill: a soft grassy dome, rock faces breaking through on its flanks, a slate crown
	local q = H.zone(island, "quarry")
	if q then
		local r, h = ZONES.quarry.r, HILL_H
		local s = (r * r + h * h) / (2 * h)
		local top = c + q + Vector3.new(0, y0 - c.Y, 0)
		Terrain:FillBall(top + Vector3.new(0, h - s, 0), s, Enum.Material.Grass)
		-- a second, smaller swell so the hill isn't a perfect cap
		Terrain:FillBall(top + Vector3.new(-7, h * 0.55 - 9, 6), 9, Enum.Material.Grass)
		local rng = Random.new(island.seed + 31)
		for k = 1, 7 do
			local a = k / 7 * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local d = r * rng:NextNumber(0.45, 0.7)
			local hy = h * (1 - (d / r) ^ 2) * 0.75
			local p = top + Vector3.new(math.cos(a) * d, hy - 1.5, math.sin(a) * d)
			Terrain:FillBall(p, rng:NextNumber(2.6, 4.2), if k % 3 == 0 then Enum.Material.Slate else Enum.Material.Rock)
		end
		Terrain:FillBall(top + Vector3.new(1, h - 2.4, -1), 3.2, Enum.Material.Slate)
	end
	-- Lily Pond: a bowl of still water (stacked discs, widest at the top), a thin mud shore round its lip
	local p = H.zone(island, "pond")
	if p then
		local r, d = ZONES.pond.r, POND_DEPTH
		local mid = c + p + Vector3.new(0, y0 - c.Y, 0)
		local wy = H.pondSurface(island) :: number
		-- clear the lawn inside the lip, lay a mud bed a little wider than the water, then the water (fills a
		-- voxel at a time, 4 studs: anything thinner barely registers, so each layer is a full voxel deep)
		Terrain:FillCylinder(CFrame.new(Vector3.new(mid.X, wy + 4, mid.Z)), 8, r + 0.5, Enum.Material.Air)
		Terrain:FillCylinder(CFrame.new(Vector3.new(mid.X, wy - d / 2 - 1, mid.Z)), d + 2, r + 2.2, Enum.Material.Mud)
		-- (water only fills the empty part of a voxel, so the bowl is hollowed to air before it is poured; the
		-- deeper middle, narrower, makes the bowl read rounded)
		local body = CFrame.new(Vector3.new(mid.X, wy - d / 2, mid.Z))
		local deep = CFrame.new(Vector3.new(mid.X, wy - d - 2, mid.Z))
		Terrain:FillCylinder(body, d, r, Enum.Material.Air)
		Terrain:FillCylinder(deep, 4, r * 0.6, Enum.Material.Air)
		Terrain:FillCylinder(body, d, r, Enum.Material.Water)
		Terrain:FillCylinder(deep, 4, r * 0.6, Enum.Material.Water)
	end
end

function H.pondSurface(island): number?
	local p = H.zone(island, "pond")
	if not p then
		return nil
	end
	-- (on a voxel boundary, 2 below the lawn: a full voxel of water under it, none above, so it lies flat and low)
	return lawnY(island) - 2
end

-- quadratic paths from the village's edge to each place, bending gently (control point off the straight line)
function H.paths(island)
	local list = {}
	local function add(id: string, from: Vector3, bend: number, stop: number)
		local at = H.zone(island, id)
		if not at then
			return
		end
		local dir = (at - from).Unit
		local b = at - dir * (ZONES[id].r * stop)
		local mid = (from + b) / 2
		local side = Vector3.new(-dir.Z, 0, dir.X)
		table.insert(list, { from, mid + side * bend, b })
	end
	add("orchard", Vector3.new(0, 0, -20), 5, 0.75)
	add("quarry", Vector3.new(18, 0, -18), -6, 0.95)
	add("pond", Vector3.new(-30, 0, 30), 6, 1.05)
	add("meadow", Vector3.new(4, 0, 24), -6, 0.55)
	add("grove", Vector3.new(-26, 0, -8), -5, 0.7)
	add("lookout", Vector3.new(22, 0, 26), 7, 0.6)
	add("bamboo", Vector3.new(-14, 0, -56), 6, 0.8)
	add("shrine", Vector3.new(-62, 0, 38), -5, 0.7)
	add("wisteria", Vector3.new(68, 0, -66), 4, 0.8)
	return list
end

---------------------------------------------------------------------------------------------------
-- Mesh data, markers and collision
local info = {}
local function meshInfo(name: string)
	if info[name] == nil then
		local mod = MESHES:FindFirstChild(name)
		info[name] = if mod then require(mod) else false
	end
	return info[name] or nil
end

local function yawAt(p: Vector3): CFrame
	return CFrame.Angles(0, (p.X * 7.13 + p.Z * 3.71) % (math.pi * 2), 0)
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
	if sway then
		mk:SetAttribute("SwayAmp", math.rad(sway))
	end
	if parts then
		mk:SetAttribute("Parts", parts)
	end
	mk.Parent = m
	return mk
end

local function box(m: Model, cf: CFrame, size: Vector3, material: Enum.Material)
	local b = Instance.new("Part")
	b.Name = "Collision"
	b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, true, true, false
	b.Transparency = 1
	b.CastShadow = false
	b.Material = material
	b.Size = size
	b.CFrame = cf
	b.Parent = m
	return b
end

-- the data's collision boxes (cx,cy,cz,sx,sy,sz[,yaw]), scaled about the model's foot
local function boxesFrom(m: Model, data, cf: CFrame, scale: number, material: Enum.Material, widen: number?)
	for row in string.gmatch(data.boxes or "", "[^;]+") do
		local n = {}
		for x in string.gmatch(row, "[%-%d%.]+") do
			n[#n + 1] = tonumber(x)
		end
		local w = widen or 1
		box(m, cf * CFrame.new(Vector3.new(n[1], n[2], n[3]) * scale) * CFrame.Angles(0, math.rad(n[7] or 0), 0),
			Vector3.new(n[4] * w, n[5], n[6] * w) * scale, material)
	end
end

-- one smooth round collider hugging the trunk: you slide round it instead of catching on the invisible square
-- root boxes the bark data carries (the user hit "invisible objects" there, 2026-12-28)
local function trunk(m: Model, data, cf: CFrame, scale: number)
	local boxes = {}
	for row in string.gmatch(data.boxes or "", "[^;]+") do
		local n = {}
		for x in string.gmatch(row, "[%-%d%.]+") do
			n[#n + 1] = tonumber(x)
		end
		if #n >= 6 then
			table.insert(boxes, n)
		end
	end
	if #boxes == 0 then
		return
	end
	local minY, maxY = math.huge, -math.huge
	for _, n in boxes do
		minY = math.min(minY, n[2] - n[5] / 2)
		maxY = math.max(maxY, n[2] + n[5] / 2)
	end
	local cx, cz, w, k = 0, 0, 0, 0
	for _, n in boxes do
		if n[2] - n[5] / 2 - minY > 1.9 then -- above the root flare
			cx += n[1]
			cz += n[3]
			w += math.min(n[4], n[6])
			k += 1
		end
	end
	if k == 0 then
		for _, n in boxes do
			cx += n[1]
			cz += n[3]
			w += math.min(n[4], n[6])
			k += 1
		end
	end
	local width = math.clamp(w / k * scale * 1.1, 1.2, 7)
	local h = math.max(6, (maxY - minY) * scale)
	local c = Instance.new("Part")
	c.Name = "Collision"
	c.Shape = Enum.PartType.Cylinder
	c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, true, true, false
	c.Transparency = 1
	c.CastShadow = false
	c.Material = Enum.Material.Wood
	c.Size = Vector3.new(h, width, width)
	c.CFrame = cf * CFrame.new(cx / k * scale, minY * scale + h / 2, cz / k * scale) * CFrame.Angles(0, 0, math.rad(90))
	c.Parent = m
end

local function treeParts(mesh: string): string
	local parts = { "Bark", "Crown" }
	for k = 1, 6 do
		if MESHES:FindFirstChild(mesh .. "_Leaf" .. k) then
			table.insert(parts, "Leaf" .. k)
		end
	end
	return table.concat(parts, ",")
end

-- a whole tree: marker, trunk collision (a little wider than the bark, so nobody slips into the trunk)
local function tree(parent: Instance, name: string, foot: Vector3, mesh: string, scale: number, near: number?): Model?
	local bark = meshInfo(mesh .. "_Bark")
	if not bark then
		return nil
	end
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("TreeMesh", mesh)
	local cf = CFrame.new(foot - Vector3.new(0, 0.4 * scale, 0)) * yawAt(foot)
	marker(m, mesh, cf, scale, near or 340, 0.45, treeParts(mesh))
	trunk(m, bark, cf, scale)
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Gather nodes. Ids come from the spot, so a node keeps its id (and its state) as the island grows.
local OAKS = { "TreeMoonoak1", "TreeMoonoak2", "TreeMoonoak3", "TreeMaple1", "TreeMaple2" }

local function ringSpots(at: Vector3, r: number, n: number, phase: number, out)
	for k = 1, n do
		local a = phase + k / n * math.pi * 2
		table.insert(out, at + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
	end
end

function H.treeSpots(island)
	local list = {}
	local o = ZONES.orchard.at
	table.insert(list, o + Vector3.new(0, 0, 2))
	ringSpots(o, 15, 5, 0.4, list)
	ringSpots(o, 27, 5, 1.0, list)
	-- beyond the orchard, a few in the wild woods between the places (outer ring, tier by tier)
	for _, p in { Vector3.new(-40, 0, -52), Vector3.new(30, 0, -84), Vector3.new(-90, 0, 18), Vector3.new(-28, 0, 88),
		Vector3.new(52, 0, 96), Vector3.new(104, 0, 30), Vector3.new(-112, 0, -38), Vector3.new(8, 0, -124) } do
		table.insert(list, p)
	end
	local out = {}
	local R = radiusOf(island)
	for _, p in list do
		if p.Magnitude < R - 14 then
			table.insert(out, { id = string.format("T%d_%d", math.round(p.X), math.round(p.Z)), pos = p })
		end
	end
	return out
end

function H.rockSpots(island)
	local list = {}
	local q = ZONES.quarry.at
	table.insert(list, { q + Vector3.new(1, 0, -1), true })
	for k = 1, 5 do
		local a = 0.7 + k / 5 * math.pi * 2
		table.insert(list, { q + Vector3.new(math.cos(a) * 10.5, 0, math.sin(a) * 10.5), k % 2 == 0 })
	end
	for k = 1, 4 do
		local a = 0.2 + k / 4 * math.pi * 2
		table.insert(list, { q + Vector3.new(math.cos(a) * 19, 0, math.sin(a) * 19), k == 3 })
	end
	for _, p in { Vector3.new(-58, 0, -96), Vector3.new(-110, 0, 40), Vector3.new(118, 0, -58), Vector3.new(84, 0, 112) } do
		table.insert(list, { p, false })
	end
	local out = {}
	local R = radiusOf(island)
	for _, e in list do
		if e[1].Magnitude < R - 12 then
			table.insert(out, { id = string.format("R%d_%d", math.round(e[1].X), math.round(e[1].Z)), pos = e[1], ore = e[2] })
		end
	end
	return out
end

local function hitbox(m: Model, foot: Vector3, h: number)
	local hb = Instance.new("Part")
	hb.Name = "Hitbox"
	hb.Size = Vector3.new(3, h, 3)
	hb.Anchored, hb.CanCollide, hb.CanQuery, hb.CanTouch = true, false, true, false
	hb.Transparency = 1
	hb.CastShadow = false
	hb.CFrame = CFrame.new(foot + Vector3.new(0, h / 2, 0))
	hb.Parent = m
	m.PrimaryPart = hb
end

-- a gather tree: a Blender oak or maple with trunk collision; returns (model, {}) like Models.tree
function H.treeModel(parent: Instance, foot: Vector3, rng: Random)
	local mesh = OAKS[rng:NextInteger(1, #OAKS)]
	local scale = rng:NextNumber(0.47, 0.57)
	local m = tree(parent, "Tree", foot, mesh, scale, 380)
	if not m then
		return nil
	end
	hitbox(m, foot, 6)
	return m, {}
end

-- a gather rock: a Blender boulder (ore rocks wear a glimmer crystal cluster); returns the model
function H.rockModel(parent: Instance, foot: Vector3, rng: Random, ore: boolean)
	local mesh = "PropRock" .. rng:NextInteger(1, 3)
	local data = meshInfo(mesh)
	local m = Instance.new("Model")
	m.Name = "Rock"
	local scale = rng:NextNumber(1.15, 1.4)
	local cf = CFrame.new(foot - Vector3.new(0, 0.35 * scale, 0)) * yawAt(foot)
	marker(m, mesh, cf, scale, 300)
	if data then
		boxesFrom(m, data, cf, scale, Enum.Material.Slate)
	end
	if ore then
		local c = Instance.new("Part")
		c.Name = "Crystal"
		c.Size = Vector3.one
		c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch = true, false, false, false
		c.Transparency = 1
		c.CFrame = cf * CFrame.new(0.6, 2.2 * scale, -0.3) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		c:SetAttribute("Forge", "crystal")
		c:SetAttribute("Palette", "moon")
		c:SetAttribute("Seed", rng:NextInteger(1, 999))
		c:SetAttribute("Size", 2.6)
		c:SetAttribute("Near", 220)
		c.Parent = m
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(150, 190, 255)
		glow.Range = 10
		glow.Brightness = 0.8
		glow.Parent = c
	end
	hitbox(m, foot, 3)
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Scenery
local BUSHES = { "BushAzalea1", "BushAzalea2", "BushCamellia1", "BushCamellia2", "BushCamellia3", "BushMoonbell1", "BushMoonbell2" }
local FERNS = { "PropFern1", "PropFern2", "PropFern3" }
local FLOWERS = { "PropWildflowerPink1", "PropWildflowerLilac1", "PropWildflowerGold1", "PropWildflowerBlue1", "PropWildflowerWhite1" }
local CARPETS = { "PropCarpetPink1", "PropCarpetLilac1", "PropCarpetGold1", "PropCarpetBlue1", "PropCarpetWhite1" }
local GRASS = { "PropGrassCarpet1", "PropGrassCarpet2", "PropGrassCarpet3", "PropGrassPatch1", "PropGrassPatch2", "PropGrassPatch3" }
local CLOVER = { "PropClover1", "PropClover2" }
local ROCKS = { "PropRock1", "PropRock2", "PropRock3" }
local MOSS = { "PropMoss1", "PropMoss2", "PropMoss3" }
local SHROOMS = { "PropMushroom1", "PropMushroom2" }
local LILIES = { "PropSpiderLily1", "PropSpiderLily2" }
local PETALS = { "PropPetalScatter1", "PropPetalScatter2" }
local SAKURA = { "TreeSakura1", "TreeSakura2", "TreeSakura3" }
local RIM_TREES = { "TreeMoonoak1", "TreeMoonoak2", "TreeMoonoak3", "TreeMaple1", "TreeMaple2", "TreeSakura1", "TreeSakura2" }

local function pick(list, rng: Random)
	return list[rng:NextInteger(1, #list)]
end

function H.dress(island, folder: Folder, free: (Vector3, number, boolean) -> boolean, groundAt: (Vector3) -> Vector3)
	local c = island.center
	local R = radiusOf(island)
	local rng = Random.new(island.seed + 9191)
	local solids = {} -- local positions and radii of everything solid placed so far
	local count = 0

	local function clear(p: Vector3, r: number): boolean
		for _, s in solids do
			if ((p - s[1]) * Vector3.new(1, 0, 1)).Magnitude < r + s[2] then
				return false
			end
		end
		return true
	end
	local function ground(p: Vector3): Vector3
		return groundAt(c + p)
	end
	local function cellOf(m: Model, p: Vector3)
		local g = Config.GridSize
		m:SetAttribute("Cell", math.round(p.X / g) .. "," .. math.round(p.Z / g))
	end
	-- something solid: tree, bush, rock or prop with collision
	local function solidOk(p: Vector3, r: number): boolean
		return p.Magnitude < R - 4 and free(p, r, true) and clear(p, r)
	end
	local function soft(name: string, p: Vector3, mesh: string, scale: number, sway: number?, near: number?)
		if not meshInfo(mesh) or p.Magnitude > R - 3 or not free(p, 1, false) then
			return
		end
		local m = Instance.new("Model")
		m.Name = name
		local foot = ground(p)
		marker(m, mesh, CFrame.new(foot - Vector3.new(0, 0.05, 0)) * yawAt(foot), scale, near or 200, sway)
		cellOf(m, p)
		m.Parent = folder
		count += 1
	end
	local function bush(p: Vector3, mesh: string, scale: number)
		local data = meshInfo(mesh)
		if not data or not solidOk(p, 3 * scale) then
			return
		end
		local m = Instance.new("Model")
		m.Name = "Bush"
		local foot = ground(p)
		local cf = CFrame.new(foot - Vector3.new(0, 0.15, 0)) * yawAt(foot)
		marker(m, mesh, cf, scale, 260, 1.2)
		local hw = data.size.X * 0.36 * scale -- bushes are walk-through (the user's ask); hw only spaces them out
		cellOf(m, p)
		m.Parent = folder
		table.insert(solids, { p, hw })
		count += 1
	end
	local function rock(p: Vector3, mesh: string, scale: number, sink: number?)
		local data = meshInfo(mesh)
		if not data or not solidOk(p, 3 * scale) then
			return
		end
		local m = Instance.new("Model")
		m.Name = "Stone"
		local foot = ground(p)
		local cf = CFrame.new(foot - Vector3.new(0, (sink or 0.3) * scale, 0)) * yawAt(foot)
		marker(m, mesh, cf, scale, 280)
		boxesFrom(m, data, cf, scale, Enum.Material.Slate)
		cellOf(m, p)
		m.Parent = folder
		table.insert(solids, { p, 3 * scale })
		count += 1
	end
	local function bigTree(p: Vector3, mesh: string, scale: number, r: number?): boolean
		if not solidOk(p, r or 7) then
			return false
		end
		local m = tree(folder, "Tree", ground(p), mesh, scale)
		if m then
			cellOf(m, p)
			table.insert(solids, { p, r or 7 })
			count += 1
		end
		return m ~= nil
	end
	-- a prop with its own collision boxes, set at a given facing
	local function prop(p: Vector3, mesh: string, scale: number, facing: Vector3?, r: number?, light: Color3?)
		local data = meshInfo(mesh)
		if not data then
			return nil
		end
		local foot = ground(p)
		local cf = if facing then CFrame.lookAt(foot, foot + facing * Vector3.new(1, 0, 1)) else CFrame.new(foot) * yawAt(foot)
		local m = Instance.new("Model")
		m.Name = mesh
		marker(m, mesh, cf, scale, 320)
		boxesFrom(m, data, cf, scale, Enum.Material.Wood)
		if light then
			local l = Instance.new("Part")
			l.Name = "Glow"
			l.Size = Vector3.one * 0.4
			l.Anchored, l.CanCollide, l.CanQuery, l.CanTouch = true, false, false, false
			l.Transparency = 1
			l.CFrame = cf * CFrame.new(0, data.size.Y * scale * 0.72, 0)
			local pl = Instance.new("PointLight")
			pl.Color = light
			pl.Range = 14
			pl.Brightness = 1.1
			pl.Shadows = false
			pl.Parent = l
			l.Parent = m
		end
		cellOf(m, p)
		m.Parent = folder
		table.insert(solids, { p, r or 2 })
		count += 1
		return m
	end
	-- a soft clump: n plants from a pool, scattered round a point
	local function clump(at: Vector3, n: number, spread: number, pool, name: string, s0: number, s1: number, sway: number?, near: number?)
		for _ = 1, n do
			local a, d = rng:NextNumber(0, math.pi * 2), spread * math.sqrt(rng:NextNumber())
			soft(name, at + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d), pick(pool, rng), rng:NextNumber(s0, s1), sway, near)
		end
	end
	local function around(at: Vector3, r0: number, r1: number): Vector3
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(r0, r1)
		return at + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
	end

	-- the gather nodes are solid too
	for _, node in island.nodes do
		table.insert(solids, { (node.pos - c) * Vector3.new(1, 0, 1), if node.kind == "Tree" then 3.5 else 4 })
	end

	---------------------------------------------------------------- the places
	local o = H.zone(island, "orchard")
	if o then
		clump(o, 26, ZONES.orchard.r, FERNS, "Fern", 0.8, 1.15, 2.4, 160)
		clump(o, 22, ZONES.orchard.r, CLOVER, "Clover", 0.9, 1.3, nil, 150)
		clump(o, 10, ZONES.orchard.r, SHROOMS, "Mushroom", 0.7, 1.0, nil, 130)
		clump(o, 12, ZONES.orchard.r + 4, FLOWERS, "Flowers", 0.8, 1.1, 2.6, 170)
		for _ = 1, 4 do
			rock(around(o, 8, ZONES.orchard.r), pick(MOSS, rng), rng:NextNumber(0.8, 1.1), 0.1)
		end
	end

	local q = H.zone(island, "quarry")
	if q then
		for _ = 1, 9 do
			rock(around(q, 4, ZONES.quarry.r + 4), pick(ROCKS, rng), rng:NextNumber(0.45, 0.85))
		end
		clump(q, 16, ZONES.quarry.r + 3, MOSS, "Moss", 0.7, 1.1, nil, 160)
		clump(q, 10, ZONES.quarry.r + 4, FERNS, "Fern", 0.7, 1.0, 2.2, 160)
		clump(q, 8, ZONES.quarry.r + 5, FLOWERS, "Flowers", 0.7, 1.0, 2.6, 160)
		for _ = 1, 3 do
			local p = around(q, ZONES.quarry.r - 2, ZONES.quarry.r + 4)
			if solidOk(p, 2) then
				local foot = ground(p)
				local cr = Instance.new("Part")
				cr.Name = "Crystal"
				cr.Size = Vector3.one
				cr.Anchored, cr.CanCollide, cr.CanQuery, cr.CanTouch = true, false, false, false
				cr.Transparency = 1
				cr.CFrame = CFrame.new(foot - Vector3.new(0, 0.3, 0)) * yawAt(foot)
				cr:SetAttribute("Forge", "crystal")
				cr:SetAttribute("Palette", pick({ "moon", "violet", "jade" }, rng))
				cr:SetAttribute("Seed", rng:NextInteger(1, 999))
				cr:SetAttribute("Size", rng:NextNumber(1.4, 2.2))
				cr:SetAttribute("Near", 200)
				local m = Instance.new("Model")
				m.Name = "Crystal"
				cr.Parent = m
				box(m, cr.CFrame * CFrame.new(0, 1, 0), Vector3.new(2.6, 2, 2.6), Enum.Material.Glass)
				cellOf(m, p)
				m.Parent = folder
				table.insert(solids, { p, 1.6 })
			end
		end
	end

	local pd = H.zone(island, "pond")
	if pd then
		local r = ZONES.pond.r
		local wy = H.pondSurface(island) :: number
		-- lily pads and lotus on the water
		for k = 1, 16 do
			local a, d = rng:NextNumber(0, math.pi * 2), r * 0.85 * math.sqrt(rng:NextNumber())
			local p = pd + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
			local m = Instance.new("Model")
			m.Name = "LilyPad"
			local mesh = if k % 4 == 0 then "PropLotus1" else "PropLilyPad" .. (k % 2 + 1)
			local at = Vector3.new(c.X + p.X, wy + 0.06, c.Z + p.Z)
			marker(m, mesh, CFrame.new(at) * yawAt(at), rng:NextNumber(0.8, 1.2), 200)
			m.Parent = folder
			count += 1
		end
		-- reeds and spider lilies round the shore, leaving the south-east lip open for the stones
		for k = 1, 22 do
			local a = k / 22 * math.pi * 2 + rng:NextNumber(-0.1, 0.1)
			if math.abs(math.atan2(math.sin(a - 0.8), math.cos(a - 0.8))) > 0.5 then
				local d = r + rng:NextNumber(0.6, 2.6)
				local p = pd + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
				soft("Reeds", p, if k % 3 == 0 then pick(LILIES, rng) else "PropReeds" .. (k % 2 + 1), rng:NextNumber(0.8, 1.2), 2.4, 170)
			end
		end
		-- stepping stones across the south-east corner of the water
		local dir = Vector3.new(math.cos(0.8), 0, math.sin(0.8))
		local side = Vector3.new(-dir.Z, 0, dir.X)
		for s = 0, 4 do
			local p = pd + dir * (r + 2 - s * 3.1) + side * (math.sin(s * 1.3) * 1.2 + (s - 2) * 1.9)
			local m = Instance.new("Model")
			m.Name = "SteppingStone"
			local at = Vector3.new(c.X + p.X, wy - 0.35, c.Z + p.Z)
			if s == 0 then
				at = ground(p) - Vector3.new(0, 0.5, 0)
			end
			local cf = CFrame.new(at) * yawAt(at)
			marker(m, "PropStepStone" .. (s % 3 + 1), cf, 1.25, 220)
			box(m, cf * CFrame.new(0, 0.3, 0), Vector3.new(3.4, 0.9, 2.6), Enum.Material.Slate)
			m.Parent = folder
			count += 1
		end
		-- a skiff tied at the north shore, a parasol and two moss rocks
		local m = Instance.new("Model")
		m.Name = "Skiff"
		local sk = pd + Vector3.new(-2, 0, -r + 3.2)
		local at = Vector3.new(c.X + sk.X, wy - 0.2, c.Z + sk.Z)
		marker(m, "PropSkiff1", CFrame.new(at) * CFrame.Angles(0, 0.35, 0), 1, 240)
		m.Parent = folder
		prop(pd + Vector3.new(r + 4, 0, -5), "PropKasa1", 1.3, Vector3.new(-1, 0, 0.2), 1.5)
		rock(pd + Vector3.new(-r - 3, 0, 4), pick(MOSS, rng), 1.1, 0.1)
		rock(pd + Vector3.new(4, 0, r + 4), pick(ROCKS, rng), 0.7)
		clump(pd, 14, r + 7, FLOWERS, "Flowers", 0.8, 1.1, 2.6, 170)
		clump(pd, 10, r + 7, FERNS, "Fern", 0.7, 1.0, 2.4, 160)
	end

	local md = H.zone(island, "meadow")
	if md then
		bigTree(md + Vector3.new(2, 0, 3), "TreeSakura1", 0.82, 6)
		clump(md, 46, ZONES.meadow.r, CARPETS, "FlowerCarpet", 0.9, 1.3, nil, 180)
		clump(md, 30, ZONES.meadow.r + 3, FLOWERS, "Flowers", 0.8, 1.2, 2.8, 180)
		clump(md, 10, 10, PETALS, "Petals", 1, 1.4, nil, 150)
		for _ = 1, 4 do
			bush(around(md, ZONES.meadow.r - 4, ZONES.meadow.r + 4), pick(BUSHES, rng), rng:NextNumber(0.7, 0.95))
		end
	end

	local gv = H.zone(island, "grove")
	if gv then
		for k = 1, 4 do
			local a = k / 4 * math.pi * 2 + 0.5
			bigTree(gv + Vector3.new(math.cos(a) * 8, 0, math.sin(a) * 8), pick(SAKURA, rng), rng:NextNumber(0.55, 0.7), 5)
		end
		clump(gv, 14, ZONES.grove.r + 2, PETALS, "Petals", 1, 1.5, nil, 150)
		clump(gv, 12, ZONES.grove.r + 3, FERNS, "Fern", 0.8, 1.1, 2.4, 160)
		clump(gv, 10, ZONES.grove.r + 3, LILIES, "SpiderLily", 0.8, 1.1, 2.4, 160)
		for _ = 1, 4 do
			bush(around(gv, 6, ZONES.grove.r + 4), "BushAzalea" .. rng:NextInteger(1, 2), rng:NextNumber(0.7, 0.95))
		end
	end

	local lk = H.zone(island, "lookout")
	if lk then
		local out = lk.Unit
		local side = Vector3.new(-out.Z, 0, out.X)
		local gate = lk + out * 3
		-- (the torii's beam runs along its own X: face it out to the sky so the gate frames the view)
		prop(gate, "PropTorii1", 0.62, out, 2)
		prop(gate - out * 3 + side * 7.5, "PropToro1", 0.9, -out, 1.6, Color3.fromRGB(255, 196, 120))
		prop(gate - out * 3 - side * 7.5, "PropToro2", 0.9, -out, 1.6, Color3.fromRGB(255, 196, 120))
		local bench = Models.buildPiece("Bench", CFrame.lookAt(ground(lk - out * 4) + Vector3.new(0, 2, 0), ground(lk - out * 4) + Vector3.new(0, 2, 0) + out))
		bench.Name = "LookoutBench"
		bench.Parent = folder
		table.insert(solids, { lk - out * 4, 3 })
		-- two blossom trees either side frame the gate from the path; azaleas and flowers at their feet
		bigTree(lk - out * 7 + side * 14, pick(SAKURA, rng), 0.55, 5)
		bigTree(lk - out * 9 - side * 15, "TreeMaple" .. rng:NextInteger(1, 2), 0.52, 5)
		bush(lk - out * 2 + side * 10, "BushAzalea1", 0.8)
		bush(lk - out * 3 - side * 10.5, "BushAzalea2", 0.8)
		clump(lk - out * 5, 14, 8, FLOWERS, "Flowers", 0.8, 1.1, 2.6, 170)
		clump(lk - out * 3, 6, 9, PETALS, "Petals", 1, 1.3, nil, 150)
		clump(lk - out * 4, 8, 8, GRASS, "Grass", 0.8, 1.2, nil, 150)
	end

	local bb = H.zone(island, "bamboo")
	if bb then
		for k = 1, 30 do
			local p = around(bb, 0, ZONES.bamboo.r)
			if solidOk(p, 1.1) then
				local m = Instance.new("Model")
				m.Name = "Bamboo"
				local foot = ground(p)
				local s = rng:NextNumber(0.75, 1.05)
				marker(m, "PropBamboo" .. (k % 3 + 1), CFrame.new(foot - Vector3.new(0, 0.2, 0)) * yawAt(foot), s, 380, 1.6)
				box(m, CFrame.new(foot + Vector3.new(0, 4.5 * s, 0)), Vector3.new(0.9, 9 * s, 0.9), Enum.Material.Wood)
				cellOf(m, p)
				m.Parent = folder
				table.insert(solids, { p, 1.1 })
				count += 1
			end
		end
		clump(bb, 16, ZONES.bamboo.r + 3, FERNS, "Fern", 0.8, 1.2, 2.4, 160)
		clump(bb, 8, ZONES.bamboo.r + 2, MOSS, "Moss", 0.7, 1.0, nil, 150)
	end

	local sh = H.zone(island, "shrine")
	if sh then
		local toC = (-sh).Unit
		local side = Vector3.new(-toC.Z, 0, toC.X)
		prop(sh, "PropHokora1", 1.1, toC, 2.4)
		prop(sh + toC * 4 + side * 3.5, "PropFox1", 0.9, toC, 1.2)
		prop(sh + toC * 4 - side * 3.5, "PropFox1", 0.9, toC, 1.2)
		prop(sh + toC * 7 + side * 4.5, "PropToro1", 0.8, toC, 1.4, Color3.fromRGB(255, 190, 120))
		prop(sh + toC * 7 - side * 4.5, "PropToro2", 0.8, toC, 1.4, Color3.fromRGB(255, 190, 120))
		prop(sh + toC * 10, "PropTorii1", 0.42, toC, 1.6)
		clump(sh, 12, ZONES.shrine.r, LILIES, "SpiderLily", 0.8, 1.1, 2.4, 160)
		clump(sh, 8, ZONES.shrine.r, MOSS, "Moss", 0.7, 1.0, nil, 150)
	end

	local ws = H.zone(island, "wisteria")
	if ws then
		for k = 1, 3 do
			local a = k / 3 * math.pi * 2
			bigTree(ws + Vector3.new(math.cos(a) * 7, 0, math.sin(a) * 7), "TreeWisteria" .. (k % 2 + 1), rng:NextNumber(0.55, 0.65), 5)
		end
		clump(ws, 12, ZONES.wisteria.r + 3, CARPETS, "FlowerCarpet", 0.9, 1.2, nil, 170)
	end

	---------------------------------------------------------------- the rim: a frame of trees and bushes
	local dockA = math.atan2(-4, R - 8)
	local steps = math.floor(2 * math.pi * (R - 11) / 15)
	for k = 1, steps do
		local a = k / steps * math.pi * 2 + rng:NextNumber(-0.04, 0.04)
		local da = math.abs(math.atan2(math.sin(a - dockA), math.cos(a - dockA)))
		if da > 0.2 then -- leave the dock's view open
			local d = R - rng:NextNumber(9, 13)
			local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
			local near = false
			for id in ZONES do
				if inZone(island, p, id, 2) then
					near = true
				end
			end
			if not near then
				if k % 3 ~= 0 then
					bigTree(p, pick(RIM_TREES, rng), rng:NextNumber(0.5, 0.66), 6)
				else
					bush(p, pick(BUSHES, rng), rng:NextNumber(0.75, 1.0))
				end
				clump(p, 3, 6, FERNS, "Fern", 0.8, 1.1, 2.4, 150)
				clump(p, 2, 7, FLOWERS, "Flowers", 0.8, 1.1, 2.6, 160)
			end
		end
	end

	---------------------------------------------------------------- the open lawn
	-- anime grass tufts and clover everywhere there is room, thinner in the village (players build there)
	local area = math.pi * R * R
	local tries = math.floor(area / 46)
	for _ = 1, tries do
		local a, d = rng:NextNumber(0, math.pi * 2), (R - 4) * math.sqrt(rng:NextNumber())
		local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		local inVillage = d < 36
		if (not inVillage or rng:NextNumber() < 0.25) and not inZone(island, p, "pond", 3) then
			local roll = rng:NextNumber()
			if roll < 0.7 then
				soft("Grass", p, pick(GRASS, rng), rng:NextNumber(0.9, 1.35), nil, 140)
			elseif roll < 0.85 then
				soft("Clover", p, pick(CLOVER, rng), rng:NextNumber(0.9, 1.3), nil, 140)
			else
				soft("Flowers", p, pick(FLOWERS, rng), rng:NextNumber(0.8, 1.1), 2.6, 160)
			end
		end
	end
	-- a few bushes and stones dotted between the places
	for _ = 1, math.floor(R * 0.22) do
		local a, d = rng:NextNumber(0, math.pi * 2), rng:NextNumber(40, R - 16)
		local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		local busy = false
		for id in ZONES do
			if inZone(island, p, id, 3) then
				busy = true
			end
		end
		if not busy then
			if rng:NextNumber() < 0.65 then
				bush(p, pick(BUSHES, rng), rng:NextNumber(0.65, 0.95))
				clump(p, 3, 5, FLOWERS, "Flowers", 0.8, 1.1, 2.6, 160)
			else
				rock(p, pick(ROCKS, rng), rng:NextNumber(0.5, 0.8))
				clump(p, 3, 4, MOSS, "Moss", 0.7, 1.0, nil, 140)
			end
		end
	end
	return count
end

return H
