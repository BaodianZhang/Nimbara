-- GroundCover: lays anime ground cover over Moonveil's lawns (2026-12-26). Studio dev tool, installed as
-- ServerStorage.NimbaraDev.GroundCover.
--
--   local GC = require(game.ServerStorage.NimbaraDev.GroundCover:Clone())
--   GC.build(seed)   -- (re)builds workspace.MoonveilNew.GroundCover; returns a summary
--   GC.clear()       -- removes it
--
-- Patches (Blender, tools/blender/moon_props.py): PropGrassCarpet1-3 (dense lawn carpets), PropGrassPatch1-3 (clumps of fine blades, seed heads, tiny
-- flowers), PropClover1-2 (a clover carpet with white flowers), PropPetalScatter1-2 (fallen sakura petals).
-- Rules: only on Grass terrain with a gentle slope, never on or beside a path (Cobblestone/Mud/Sand/Slate...),
-- never inside anything solid, the arrival dais or water. Under each sakura crown the ground gets fallen
-- petals; along the path edges grass gathers thicker (a soft verge); open lawns get an even, jittered field of
-- grass with clover drifts. Markers are walk-through (no collision), shadowless and drawn only near the camera
-- (Near 85; ForgeDress scales it down on low graphics settings), static (no sway: ForgeDress walks every swaying
-- marker each frame, and the terrain's own grass already moves in the wind underneath).

local GC = {}

local CENTRE = Vector3.new(1480, 0, 1000)
local RIM = 330 -- stay inside the island's edge (the rim runs 335..420 from the centre)
local STEP = 8 -- the lawn grid (carpets are ~9 studs across and fade at the rim, so neighbours overlap into one field)
local NEAR_GRASS, NEAR_PETAL = 85, 80

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = false

local everything = RaycastParams.new()
everything.FilterType = Enum.RaycastFilterType.Exclude
everything.IgnoreWater = false
everything.RespectCanCollide = true

local function probe(x: number, z: number)
	local hit = workspace:Raycast(Vector3.new(x, 420, z), Vector3.new(0, -600, 0), terrainOnly)
	if not hit then
		return nil
	end
	return hit.Position, hit.Material, hit.Normal
end

local PATHY = {
	[Enum.Material.Cobblestone] = true, [Enum.Material.Mud] = true, [Enum.Material.Sand] = true, [Enum.Material.Slate] = true,
	[Enum.Material.Basalt] = true, [Enum.Material.Rock] = true, [Enum.Material.Water] = true, [Enum.Material.Ground] = true,
}
local function pathWithin(p: Vector3, r: number): boolean
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local _, mat = probe(p.X + math.cos(a) * r, p.Z + math.sin(a) * r)
		if mat == nil or PATHY[mat] then
			return true
		end
	end
	return false
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.RespectCanCollide = true

-- anything solid standing here (a collider, a trunk box, the dais)?
local function solidHere(p: Vector3, r: number): boolean
	local parts = workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 1.6, 0)), Vector3.new(r * 2, 3, r * 2), overlap)
	for _, q in parts do
		if q.CanCollide and q ~= workspace.Terrain then
			return true
		end
	end
	return false
end

-- the first thing a ray from the sky meets must be the terrain (not a roof, a deck, the dais)
local function openSky(p: Vector3): boolean
	local hit = workspace:Raycast(p + Vector3.new(0, 60, 0), Vector3.new(0, -61, 0), everything)
	return hit == nil or hit.Instance == workspace.Terrain
end

local function sakuraCrowns(island: Instance)
	local out = {}
	for _, m in island:GetDescendants() do
		if m:IsA("BasePart") and m:GetAttribute("Forge") == "blender" then
			local mesh = tostring(m:GetAttribute("Mesh"))
			if mesh:sub(1, 10) == "TreeSakura" or mesh:sub(1, 12) == "TreeWisteria" then
				table.insert(out, { at = m.Position, r = 11 * (m:GetAttribute("Scale") or 1), kind = mesh:sub(5, 10) })
			end
		end
	end
	return out
end

local function addMarker(parent: Instance, mesh: string, at: Vector3, normal: Vector3, scale: number, near: number, rng: Random)
	local mk = Instance.new("Part")
	mk.Name = "Cover"
	mk.Size = Vector3.one
	mk.Anchored, mk.CanCollide, mk.CanQuery, mk.CanTouch = true, false, false, false
	mk.Transparency = 1
	mk.CastShadow = false
	-- yaw at random; tilt half-way to the slope so a patch on a bank neither floats nor buries its edge
	local up = (Vector3.yAxis + normal).Unit
	local look = Vector3.new(math.cos(rng:NextNumber() * math.pi * 2), 0, math.sin(rng:NextNumber() * math.pi * 2))
	local right = look:Cross(up).Unit
	local fwd = up:Cross(right).Unit
	mk.CFrame = CFrame.fromMatrix(at - Vector3.new(0, 0.06, 0), right, up, -fwd)
	mk:SetAttribute("Forge", "blender")
	mk:SetAttribute("Mesh", mesh)
	mk:SetAttribute("Scale", scale)
	mk:SetAttribute("Near", near)
	mk:SetAttribute("NoShadow", true)
	mk:SetAttribute("GroundCover", true)
	mk.Parent = parent
end

function GC.clear()
	local island = workspace:FindFirstChild("MoonveilNew")
	local f = island and island:FindFirstChild("GroundCover")
	if f then
		f:Destroy()
	end
end

function GC.build(seed: number?)
	local island = workspace.MoonveilNew
	GC.clear()
	local rng = Random.new(seed or 26)
	local root = Instance.new("Folder")
	root.Name = "GroundCover"
	local crowns = sakuraCrowns(island)
	local counts = { grass = 0, verge = 0, clover = 0, petals = 0, skipped = 0 }
	local cellFolders = {}
	local function cellFolder(x: number, z: number)
		local k = math.floor(x / 80) .. "_" .. math.floor(z / 80)
		local f = cellFolders[k]
		if not f then
			f = Instance.new("Folder")
			f.Name = "Grass_" .. k
			f.Parent = root
			cellFolders[k] = f
		end
		return f
	end
	local function underCrown(p: Vector3)
		for _, c in crowns do
			if ((p - c.at) * Vector3.new(1, 0, 1)).Magnitude < c.r then
				return c
			end
		end
		return nil
	end
	local function cloverDrift(x: number, z: number): boolean
		return math.noise(x / 55, z / 55, (seed or 26) * 0.37) > 0.22
	end
	local n = 0
	for gx = CENTRE.X - RIM, CENTRE.X + RIM, STEP do
		for gz = CENTRE.Z - RIM, CENTRE.Z + RIM, STEP do
			local x = gx + rng:NextNumber(-STEP * 0.45, STEP * 0.45)
			local z = gz + rng:NextNumber(-STEP * 0.45, STEP * 0.45)
			if Vector2.new(x - CENTRE.X, z - CENTRE.Z).Magnitude < RIM then
				local p, mat, normal = probe(x, z)
				if p and mat == Enum.Material.Grass and normal.Y > 0.85 and openSky(p) and not solidHere(p, 1.4) then
					local f = cellFolder(x, z)
					local crown = underCrown(p)
					if pathWithin(p, 1.6) then
						counts.skipped += 1
					elseif crown and crown.kind == "Sakura" and rng:NextNumber() < 0.85 then
						addMarker(f, "PropPetalScatter" .. rng:NextInteger(1, 2), p, normal, rng:NextNumber(0.9, 1.25), NEAR_PETAL, rng)
						counts.petals += 1
					elseif cloverDrift(x, z) and rng:NextNumber() < 0.7 then
						addMarker(f, "PropClover" .. rng:NextInteger(1, 2), p, normal, rng:NextNumber(1.0, 1.5), NEAR_GRASS, rng)
						counts.clover += 1
					elseif not pathWithin(p, 4.6) then
						-- open lawn: a dense anime carpet (soft blades, sunlit tips) that melts into its neighbours
						addMarker(f, "PropGrassCarpet" .. rng:NextInteger(1, 3), p, normal, rng:NextNumber(1.15, 1.4), NEAR_GRASS, rng)
						counts.grass += 1
					else
						-- near a path: a smaller carpet sized to stop short of the stones, plus the airier seed-head tufts
						local sc = if pathWithin(p, 3.4) then 0.5 else 0.78
						addMarker(f, "PropGrassCarpet" .. rng:NextInteger(1, 3), p, normal, sc * rng:NextNumber(0.92, 1.08), NEAR_GRASS, rng)
						if rng:NextNumber() < 0.5 then
							addMarker(f, "PropGrassPatch" .. rng:NextInteger(1, 3), p, normal, rng:NextNumber(0.6, 0.8), NEAR_GRASS, rng)
						end
						counts.verge += 1
						-- the verge: a second, smaller clump beside the path when one runs within a few studs
						if pathWithin(p, 5) then
							local a = rng:NextNumber() * math.pi * 2
							local q, m2, n2 = probe(p.X + math.cos(a) * 3, p.Z + math.sin(a) * 3)
							if q and m2 == Enum.Material.Grass and n2.Y > 0.85 and not pathWithin(q, 1.8) and not solidHere(q, 1.2) and openSky(q) then
								addMarker(f, "PropGrassPatch" .. rng:NextInteger(1, 3), q, n2, rng:NextNumber(0.7, 0.95), NEAR_GRASS, rng)
								counts.verge += 1
							end
						end
					end
				end
			end
			n += 1
			if n % 60 == 0 then
				task.wait()
			end
		end
	end
	root.Parent = island
	return string.format("GroundCover: %d grass, %d verge, %d clover, %d petal patches (%d spots beside paths left bare)",
		counts.grass, counts.verge, counts.clover, counts.petals, counts.skipped)
end

return GC
