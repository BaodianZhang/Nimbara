-- Seal-Edges: invisible walls along every edge of Moonveil's ground that drops into open sky, inside
-- Safety.Rim. Studio, Edit mode (the sea under the island only exists at runtime, so a ray that finds nothing
-- here is open sky). Rebuilds Safety.Notches; replaces the notch-only pass in Seal-Notches.luau (its Cracks
-- part still stands).
--
-- Why: the first pass only fenced 17 known rim notches and set each column's foot from walkable ground
-- (normal.Y >= 0.3). Codex's InspectorV3 walks found cliff edges elsewhere, and at the east one the player
-- slid down a steep outcrop face beneath the columns and out over the sea (62-70 stud falls, rescued).
--
-- How: a 4-stud survey of the whole island inside the rim outline finds open-sky cells next to anything
-- solid; around those it surveys again at 2 studs. Every open-sky 2-stud cell with any solid surface
-- (steep faces too) within 4 studs gets a wall from 6 below the lowest of those surfaces to 12 above the
-- highest ground within 12 studs (a first run used 9 above the ground within 4, and players sliding down a
-- slope at speed cleared it). Neighbouring cells in a row with similar heights are merged into one part to
-- keep the count down.
-- Parts keep the old names (Notches / NotchWall) so MoonveilSafety and Moonveil.luau treat them as before.
local O = Vector3.new(1480, 184.954, -990.5)
local island = workspace.MoonveilSanctuary
local safety = island.Safety

local old = safety:FindFirstChild("Notches")
if old then
	old.Parent = game.ServerStorage -- out of the scan, but kept if this run fails; destroyed at the end
end

local solids = { workspace.Terrain }
for _, d in island:GetChildren() do
	if d.Name ~= "Safety" then
		table.insert(solids, d)
	end
end
for _, d in safety:GetChildren() do
	if d.Name ~= "Rim" and d.Name ~= "TreePilot" then
		table.insert(solids, d)
	end
end
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = solids
rp.RespectCanCollide = true
rp.IgnoreWater = true

-- rim outline (Codex's BoundaryCandidate)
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
		v = if h then h.Position.Y else false
		cache[k] = v
	end
	return v
end

-- 1. coarse survey
local R = 964
local coarse = {}
local n = 0
for x = -R, R, 4 do
	for z = -R, R, 4 do
		if x * x + z * z <= R * R and inside(x, z) then
			coarse[x .. "," .. z] = sample(x, z)
		end
	end
	n += 1
	if n % 8 == 0 then
		task.wait()
	end
end
local edges = {}
for k, v in coarse do
	if v == false then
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

-- 2. fine survey around coarse edges, and the walls
local marked = {}
n = 0
for _, e in edges do
	for x = e[1] - 6, e[1] + 6, 2 do
		for z = e[2] - 6, e[2] + 6, 2 do
			local k = x .. "," .. z
			if marked[k] == nil and inside(x, z) and sample(x, z) == false then
				local lo, hi = math.huge, -math.huge
				for dx = -4, 4, 2 do
					for dz = -4, 4, 2 do
						local g = sample(x + dx, z + dz)
						if g then
							lo, hi = math.min(lo, g), math.max(hi, g)
						end
					end
				end
				if lo < math.huge then
					-- tall enough that a player sliding or dashing down from higher ground nearby can't clear it
					for dx = -12, 12, 2 do
						for dz = -12, 12, 2 do
							local g = sample(x + dx, z + dz)
							if g then
								hi = math.max(hi, g)
							end
						end
					end
				end
				marked[k] = if lo < math.huge then { x = x, z = z, bottom = lo - 6, top = hi + 12 } else false
			end
		end
	end
	n += 1
	if n % 40 == 0 then
		task.wait()
	end
end

-- 3. merge runs along x and build
local rows = {}
for _, c in marked do
	if c then
		rows[c.z] = rows[c.z] or {}
		table.insert(rows[c.z], c)
	end
end
local folder = Instance.new("Folder")
folder.Name = "Notches"
folder:SetAttribute("Why", "walls along every ground edge over open sky inside the rim (Seal-Edges.luau)")
local parts, cells = 0, 0
local function build(run)
	local x0, x1 = run[1].x, run[#run].x
	local bottom, top = math.huge, -math.huge
	for _, c in run do
		bottom, top = math.min(bottom, c.bottom), math.max(top, c.top)
	end
	local p = Instance.new("Part")
	p.Name = "NotchWall"
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = true
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Size = Vector3.new(x1 - x0 + 2.2, top - bottom, 2.2)
	p.CFrame = CFrame.new(O.X + (x0 + x1) / 2, (bottom + top) / 2, O.Z + run[1].z)
	p:SetAttribute("Cells", #run)
	p.Parent = folder
	parts += 1
	cells += #run
end
for _, row in rows do
	table.sort(row, function(a, b)
		return a.x < b.x
	end)
	local run = {}
	for _, c in row do
		local last = run[#run]
		if last and (c.x - last.x ~= 2 or math.abs(c.top - run[1].top) > 3 or math.abs(c.bottom - run[1].bottom) > 6 or #run >= 12) then
			build(run)
			run = {}
		end
		table.insert(run, c)
	end
	if #run > 0 then
		build(run)
	end
end
folder.Parent = safety
if old then
	old:Destroy()
end
local ncoarse = 0
for _ in edges do
	ncoarse += 1
end
return string.format("%d coarse edge cells, %d wall cells merged into %d parts", ncoarse, cells, parts)
