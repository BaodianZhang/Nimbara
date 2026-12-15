-- Seal-Notches: the last places a player could drop out of Moonveil after the Highland skins (SkinMesh.luau).
-- Studio, Edit mode; rebuilds Safety.Cracks and Safety.Notches only.
-- Superseded for Notches: Seal-Edges.luau (then Seal-Cliffs.luau) now rebuilds Safety.Notches over the whole
-- island. Rerunning this file would bring back the old notch-only walls; run those two after it.
--
-- 1. Cracks: 2-stud holes with ground within 12 studs on all four sides (a 2-stud enclosed-gap scan of the
--    whole island). Each gets a 2x2 invisible block whose top is the LOWEST neighbouring ground, so it can
--    never stick up above walkable ground; 6 studs deep.
-- 2. Notches: open-sky gaps between the rim rocks and ledges, 11-27 studs inside Safety.Rim, with no island
--    art in them at all (checked with MeshProbe against every visible mesh). Filling them would mean walking on
--    air over a visible hole, so instead the void cells that touch anything a player can stand or slide on
--    (normal.Y >= 0.3 within 4 studs: grass, ledges, rock tops; a first pass with gentle ground only let
--    players slide off rock tops and ledges into the gaps) get invisible 2x2 columns from 4 below to 9 above
--    that surface: the player is stopped at the edge, the same as at the Rim wall. Monsters (MobNav) see them
--    as obstacles too. A few old Bed patches poke into two notches (their outer cells have no art over
--    them); they are kept, and their bare edges are fenced like any other ground.
local HS = game:GetService("HttpService")
local O = Vector3.new(1480, 184.954, -990.5)
local island = workspace.MoonveilSanctuary
local safety = island.Safety

-- enclosed cracks found by the 2-stud scan (rel x, rel z, lowest neighbour y, highest neighbour y)
local CRACKS = HS:JSONDecode(game.ServerStorage.NimbaraDev.WorldInspector.Cracks.Value)
-- rim notch centres (rel x, rel z), from Codex's Samples.csv rows that stayed unsupported
local NOTCHES = {
	{ 200, -668 }, { -112, -662 }, { 76, -636 }, { -646, -466 }, { -746, -196 }, { 828, -32 }, { -812, 18 },
	{ 822, 160 }, { -868, 172 }, { -887, 242 }, { -786, 304 }, { 670, 438 }, { 558, 448 }, { -496, 536 },
	{ 332, 662 }, { -212, 676 }, { 60, 736 },
}

local function block(parent: Instance, name: string, cf: CFrame, size: Vector3)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = true
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

for _, n in { "Cracks", "Notches" } do
	local old = safety:FindFirstChild(n)
	if old then
		old:Destroy()
	end
end

local cracks = Instance.new("Folder")
cracks.Name = "Cracks"
cracks:SetAttribute("Why", "2-stud holes enclosed by ground; top = lowest neighbouring ground")
for _, c in CRACKS do
	local top = O.Y + c[3]
	block(cracks, "Crack", CFrame.new(O.X + c[1], top - 3, O.Z + c[2]), Vector3.new(2.4, 6, 2.4))
end
cracks.Parent = safety

local solids = { workspace.Terrain }
for _, d in island:GetChildren() do
	if d.Name ~= "Safety" then
		table.insert(solids, d)
	end
end
for _, d in safety:GetChildren() do
	if d.Name ~= "Rim" then
		table.insert(solids, d)
	end
end
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = solids
rp.RespectCanCollide = true
rp.IgnoreWater = true

local notches = Instance.new("Folder")
notches.Name = "Notches"
notches:SetAttribute("Why", "open-sky gaps inside the rim with no art; walls at the edge of walkable ground")
local walls = 0
for _, ctr in NOTCHES do
	local R = 36
	local grid = {}
	for x = ctr[1] - R, ctr[1] + R, 2 do
		for z = ctr[2] - R, ctr[2] + R, 2 do
			local h = workspace:Raycast(O + Vector3.new(x, 425, z), Vector3.new(0, -700, 0), rp)
			grid[x .. "," .. z] = if h then { y = h.Position.Y, standable = h.Normal.Y >= 0.3 } else false
		end
	end
	for x = ctr[1] - R, ctr[1] + R, 2 do
		for z = ctr[2] - R, ctr[2] + R, 2 do
			if grid[x .. "," .. z] == false then
				local lo, hi = math.huge, -math.huge
				for dx = -4, 4, 2 do
					for dz = -4, 4, 2 do
						local g = grid[(x + dx) .. "," .. (z + dz)]
						if g and g.standable then
							lo, hi = math.min(lo, g.y), math.max(hi, g.y)
						end
					end
				end
				if lo < math.huge then
					local bottom, top = lo - 4, hi + 9
					local p = block(notches, "NotchWall", CFrame.new(O.X + x, (bottom + top) / 2, O.Z + z), Vector3.new(2.2, top - bottom, 2.2))
					p:SetAttribute("Notch", ctr[1] .. "," .. ctr[2])
					walls += 1
				end
			end
		end
	end
	task.wait()
end
-- only inside the rim: past Safety.Rim nobody can get to the island's outer edge anyway (outline built like
-- Codex's BoundaryCandidate.luau: each rim wall's end, less the generator's 3-stud overlap)
local outline = {}
for _, wall in safety:GetChildren() do
	if wall.Name == "Rim" and wall:IsA("BasePart") then
		local e = wall.Position + wall.CFrame.LookVector * ((wall.Size.Z - 3) * 0.5) - O
		table.insert(outline, { x = e.X, z = e.Z, a = math.atan2(e.Z, e.X) })
	end
end
table.sort(outline, function(a, b)
	return a.a < b.a
end)
local function inside(px: number, pz: number): boolean
	local ins = false
	local a = outline[#outline]
	for _, b in outline do
		if (a.z > pz) ~= (b.z > pz) and px < a.x + (pz - a.z) * (b.x - a.x) / (b.z - a.z) then
			ins = not ins
		end
		a = b
	end
	return ins
end
for _, p in notches:GetChildren() do
	local r = p.Position - O
	if not inside(r.X, r.Z) then
		p:Destroy()
		walls -= 1
	end
end
notches.Parent = safety
return string.format("%d crack fills, %d notch wall columns", #CRACKS, walls)
