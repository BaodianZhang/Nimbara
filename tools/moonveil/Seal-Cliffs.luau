-- Seal-Cliffs: fences cliff tops that drop into a dead end at the island's edge. Studio, Edit mode, after
-- Seal-Edges.luau (adds to Safety.Notches; parts named NotchWall with attribute Kind = "Cliff").
--
-- Why: with the edge walls in place nobody reaches the sea, but Codex's InspectorV3 walks still dropped 20-35
-- studs off cliff tops (east #297-303, south-west #22) onto steep rock or a shelf right beside open sky,
-- where the player wedged against the edge walls and was rescued, over and over if they tried again.
--
-- How: near every open-sky edge (the same 4-stud survey as Seal-Edges), each 2-stud cell gets its top
-- surface and slope. Where a cell a player can stand on (normal.Y >= 0.6) is more than 10 studs above a
-- neighbouring cell, and that lower cell is within 6 studs of open sky, the lower cell gets a wall from its
-- surface to 12 above the cliff top: the player stops at the top. Cliffs that drop onto ground inland are
-- left alone.
local O = Vector3.new(1480, 184.954, -990.5)
local island = workspace.MoonveilSanctuary
local safety = island.Safety
local notches = safety.Notches

for _, p in notches:GetChildren() do
	if p:GetAttribute("Kind") == "Cliff" then
		p:Destroy()
	end
end

local solids = { workspace.Terrain }
for _, d in island:GetChildren() do
	if d.Name ~= "Safety" then
		table.insert(solids, d)
	end
end
for _, d in safety:GetChildren() do
	if d.Name ~= "Rim" and d.Name ~= "TreePilot" and d.Name ~= "Notches" then
		table.insert(solids, d)
	end
end
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = solids
rp.RespectCanCollide = true
rp.IgnoreWater = true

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
assert(#outline == 180, "expected 180 rim walls, found " .. #outline)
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

local cache = {}
local function sample(x: number, z: number)
	local k = x .. "," .. z
	local v = cache[k]
	if v == nil then
		local h = workspace:Raycast(O + Vector3.new(x, 425, z), Vector3.new(0, -700, 0), rp)
		v = if h then { y = h.Position.Y, ny = h.Normal.Y } else false
		cache[k] = v
	end
	return v
end

-- open-sky edge cells (4-stud survey)
local R = 964
local coarse = {}
local n = 0
for x = -R, R, 4 do
	for z = -R, R, 4 do
		if x * x + z * z <= R * R and inside(x, z) then
			coarse[x .. "," .. z] = sample(x, z) ~= false
		end
	end
	n += 1
	if n % 8 == 0 then
		task.wait()
	end
end
local edges = {}
for k, solid in coarse do
	if not solid then
		local x, z = string.match(k, "(-?%d+),(-?%d+)")
		x, z = tonumber(x), tonumber(z)
		for dx = -4, 4, 4 do
			for dz = -4, 4, 4 do
				if coarse[(x + dx) .. "," .. (z + dz)] then
					edges[k] = { x, z }
				end
			end
		end
	end
end

local function nearSky(x: number, z: number): boolean
	for dx = -6, 6, 2 do
		for dz = -6, 6, 2 do
			if sample(x + dx, z + dz) == false then
				return true
			end
		end
	end
	return false
end

local walls = {}
n = 0
for _, e in edges do
	for x = e[1] - 14, e[1] + 14, 2 do
		for z = e[2] - 14, e[2] + 14, 2 do
			local c = sample(x, z)
			if c and c.ny >= 0.6 and inside(x, z) then
				for _, d in { { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } } do
					local nx, nz = x + d[1], z + d[2]
					local low = sample(nx, nz)
					if low and c.y - low.y > 10 and nearSky(nx, nz) then
						local k = nx .. "," .. nz
						local w = walls[k]
						local top = c.y + 12
						if not w then
							walls[k] = { x = nx, z = nz, bottom = low.y - 2, top = top }
						elseif top > w.top then
							w.top = top
						end
					end
				end
			end
		end
	end
	n += 1
	if n % 20 == 0 then
		task.wait()
	end
end

local count = 0
for _, w in walls do
	local p = Instance.new("Part")
	p.Name = "NotchWall"
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = true
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Size = Vector3.new(2.2, w.top - w.bottom, 2.2)
	p.CFrame = CFrame.new(O.X + w.x, (w.bottom + w.top) / 2, O.Z + w.z)
	p:SetAttribute("Kind", "Cliff")
	p.Parent = notches
	count += 1
end
return string.format("%d cliff-top wall columns", count)
