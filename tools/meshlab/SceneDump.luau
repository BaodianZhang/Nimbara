-- SceneDump: an area of the Edit world (parts, terrain, water) as triangles for meshview.py (task 021).
-- Lets builds be looked at from any angle while Studio's viewport is busy (e.g. during a playtest).
--
--   local SD = require(NimbaraDev.SceneDump)
--   local b = SD.region(centre, radius, { step = 1.5, include = {workspace.MoonveilNew}, maxParts = 3000 })
--   _G.MeshDump = b:dump()   -- then read it in <= 90k pieces and run meshview.py --persp
-- Parts: blocks, wedges, cylinders, balls and Sphere SpecialMeshes become shaded solids in their own colour
-- (Neon parts are tagged "glow"; transparent ones "glass"). MeshParts and unions are drawn as their boxes
-- (group "mesh"), so their placement can still be judged; with `meshes = true` MeshParts are drawn from their
-- real triangles (read through FitCheck, in the part's colour) until `triBudget` (default 400k) runs out;
-- `cluster = 0.3` merges vertices on a 0.3-stud grid so big meshes fit in a dump (use dumpPacked()).
--   SD.model(model, { meshes = true })  -- one model (a tree, a rigged monster) on its own, no terrain Terrain is a height field from straight-down
-- rays, coloured by material; water is its own translucent group.

local Forge = require(game.ReplicatedStorage.Nimbara.MeshForge)
local SD = {}

local function box(b, cf: CFrame, s: Vector3, col: Color3)
	local h = s / 2
	local c = {}
	for i = 0, 7 do
		local x = if i % 2 == 0 then -h.X else h.X
		local y = if math.floor(i / 2) % 2 == 0 then -h.Y else h.Y
		local z = if math.floor(i / 4) == 0 then -h.Z else h.Z
		c[i] = cf * Vector3.new(x, y, z)
	end
	-- each face gets its own 4 vertices so it shades flat
	local faces = { { 0, 2, 3, 1 }, { 4, 5, 7, 6 }, { 0, 1, 5, 4 }, { 2, 6, 7, 3 }, { 0, 4, 6, 2 }, { 1, 3, 7, 5 } }
	for _, f in faces do
		local a = b:vertex(c[f[1]], col)
		local bb = b:vertex(c[f[2]], col)
		local cc = b:vertex(c[f[3]], col)
		local d = b:vertex(c[f[4]], col)
		b:tri(a, cc, bb)
		b:tri(a, d, cc)
	end
end

local function wedge(b, cf: CFrame, s: Vector3, col: Color3)
	local h = s / 2
	local p = {
		cf * Vector3.new(-h.X, -h.Y, -h.Z), cf * Vector3.new(h.X, -h.Y, -h.Z),
		cf * Vector3.new(-h.X, -h.Y, h.Z), cf * Vector3.new(h.X, -h.Y, h.Z),
		cf * Vector3.new(-h.X, h.Y, h.Z), cf * Vector3.new(h.X, h.Y, h.Z),
	}
	local function quad(i, j, k, l)
		local a, bb, cc, d = b:vertex(p[i], col), b:vertex(p[j], col), b:vertex(p[k], col), b:vertex(p[l], col)
		b:tri(a, bb, cc)
		b:tri(a, cc, d)
	end
	quad(1, 2, 4, 3)
	quad(3, 4, 6, 5)
	quad(1, 5, 6, 2)
	local function tri(i, j, k)
		b:tri(b:vertex(p[i], col), b:vertex(p[j], col), b:vertex(p[k], col))
	end
	tri(1, 3, 5)
	tri(2, 6, 4)
end

local function ellipsoid(b, cf: CFrame, s: Vector3, col: Color3)
	local prof = {}
	for i = 0, 8 do
		local a = -math.pi / 2 + math.pi * i / 8
		table.insert(prof, { math.cos(a) * 0.5, math.sin(a) * 0.5 })
	end
	local first = #b.P + 1
	b:lathe(prof, 14, function()
		return col, 1
	end)
	for i = first, #b.P do
		local p = b.P[i]
		b.P[i] = cf * Vector3.new(p.X * s.X, p.Y * s.Y, p.Z * s.Z)
	end
end

local function cylinder(b, cf: CFrame, s: Vector3, col: Color3)
	-- Roblox cylinders run along X
	local r1, r2, len = s.Y / 2, s.Z / 2, s.X
	local first = #b.P + 1
	b:lathe({ { 0, -0.5 }, { 1, -0.5 }, { 1, 0.5 }, { 0, 0.5 } }, 16, function()
		return col, 1
	end)
	for i = first, #b.P do
		local p = b.P[i]
		b.P[i] = cf * Vector3.new(p.Y * len, p.X * r1, p.Z * r2)
	end
end

local FitCheck
local function meshTris(b, p: MeshPart, col: Color3, budget)
	FitCheck = FitCheck or require(game.ServerStorage.NimbaraDev.FitCheck)
	local t = FitCheck.tris(p)
	if not t or #t / 3 > budget.left then
		return false
	end
	budget.left -= #t / 3
	local g = budget.cluster
	if not g then
		for i = 1, #t, 3 do
			b:tri(b:vertex(t[i], col), b:vertex(t[i + 1], col), b:vertex(t[i + 2], col))
		end
		return true
	end
	-- vertex clustering: snap to a `cluster`-stud grid, share snapped vertices, drop collapsed triangles
	local ids = {}
	local function vid(v: Vector3)
		local k = math.floor(v.X / g + 0.5) .. "," .. math.floor(v.Y / g + 0.5) .. "," .. math.floor(v.Z / g + 0.5)
		local id = ids[k]
		if not id then
			id = b:vertex(Vector3.new(math.floor(v.X / g + 0.5), math.floor(v.Y / g + 0.5), math.floor(v.Z / g + 0.5)) * g, col)
			ids[k] = id
		end
		return id
	end
	local seen = {}
	for i = 1, #t, 3 do
		local a, c, d = vid(t[i]), vid(t[i + 1]), vid(t[i + 2])
		if a ~= c and c ~= d and a ~= d then
			local lo, hi = math.min(a, c, d), math.max(a, c, d)
			local key = lo .. ":" .. (a + c + d - lo - hi) .. ":" .. hi
			if not seen[key] then
				seen[key] = true
				b:tri(a, c, d)
			end
		end
	end
	return true
end

function SD.parts(b, list: { BasePart }, o)
	o = o or {}
	local budget = { left = o.triBudget or 400000, cluster = o.cluster }
	for _, p in list do
		if p.Transparency >= 0.98 then
			continue
		end
		local col = p.Color
		local grp = if p.Material == Enum.Material.Neon then "glow" elseif p.Transparency > 0.2 then "glass" else "solid"
		b:setGroup(grp)
		local sm = p:FindFirstChildOfClass("SpecialMesh")
		if o.meshes and p:IsA("MeshPart") and meshTris(b, p, col, budget) then
			continue
		elseif p:IsA("MeshPart") or p:IsA("UnionOperation") then
			b:setGroup("mesh")
			box(b, p.CFrame, p.Size, col)
		elseif sm and sm.MeshType == Enum.MeshType.Sphere then
			ellipsoid(b, p.CFrame, p.Size * sm.Scale, col)
		elseif p:IsA("WedgePart") then
			wedge(b, p.CFrame, p.Size, col)
		elseif p:IsA("Part") and p.Shape == Enum.PartType.Ball then
			ellipsoid(b, p.CFrame, Vector3.one * math.min(p.Size.X, p.Size.Y, p.Size.Z), col)
		elseif p:IsA("Part") and p.Shape == Enum.PartType.Cylinder then
			cylinder(b, p.CFrame, p.Size, col)
		else
			box(b, p.CFrame, p.Size, col)
		end
	end
end

function SD.terrain(b, centre: Vector3, radius: number, step: number)
	local T = workspace.Terrain
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { T }
	rp.IgnoreWater = true
	local wp = RaycastParams.new()
	wp.FilterType = Enum.RaycastFilterType.Include
	wp.FilterDescendantsInstances = { T }
	wp.IgnoreWater = false
	local n = math.floor(radius * 2 / step)
	local grid, water = {}, {}
	for j = 0, n do
		for i = 0, n do
			local x, z = centre.X - radius + i * step, centre.Z - radius + j * step
			local hit = workspace:Raycast(Vector3.new(x, centre.Y + 300, z), Vector3.new(0, -600, 0), rp)
			if hit then
				local ok, c = pcall(function()
					return T:GetMaterialColor(hit.Material)
				end)
				grid[j * (n + 1) + i] = { hit.Position, if ok then c else Color3.fromRGB(120, 140, 90) }
				local w = workspace:Raycast(Vector3.new(x, centre.Y + 300, z), Vector3.new(0, -600, 0), wp)
				if w and w.Material == Enum.Material.Water and w.Position.Y > hit.Position.Y + 0.05 then
					water[j * (n + 1) + i] = w.Position
				end
			end
		end
	end
	local function sheet(src, grp, colOf)
		b:setGroup(grp)
		local id = {}
		for k, v in src do
			local p = if typeof(v) == "Vector3" then v else v[1]
			id[k] = b:vertex(p, colOf(v))
		end
		for j = 0, n - 1 do
			for i = 0, n - 1 do
				local a, c1, c2, d = id[j * (n + 1) + i], id[j * (n + 1) + i + 1], id[(j + 1) * (n + 1) + i], id[(j + 1) * (n + 1) + i + 1]
				if a and c1 and c2 and d then
					b:tri(a, c2, c1)
					b:tri(c1, c2, d)
				end
			end
		end
	end
	sheet(grid, "terrain", function(v)
		return v[2]
	end)
	sheet(water, "water", function()
		return Color3.fromRGB(70, 120, 150)
	end)
end

function SD.region(centre: Vector3, radius: number, o)
	o = o or {}
	local b = Forge.new()
	local params = OverlapParams.new()
	if o.include then
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = o.include
	end
	local list = workspace:GetPartBoundsInBox(CFrame.new(centre), Vector3.new(radius * 2, o.height or 200, radius * 2), params)
	local keep = {}
	for _, p in list do
		if p ~= workspace.Terrain and #keep < (o.maxParts or 3000) then
			table.insert(keep, p)
		end
	end
	SD.parts(b, keep, o)
	if o.terrain ~= false then
		SD.terrain(b, centre, radius, o.step or 2)
	end
	return b, #keep
end

function SD.model(m: Instance, o)
	local b = Forge.new()
	local list = {}
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	if m:IsA("BasePart") then
		table.insert(list, m)
	end
	SD.parts(b, list, o)
	return b, #list
end

return SD
