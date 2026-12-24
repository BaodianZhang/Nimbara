--!strict
-- CaveCarve: carve walkable caves and tunnels into terrain, then measure them.
--
--   local Cave = require(ServerStorage.NimbaraDev.CaveCarve)
--   local backup = Cave.backup(lo, hi)                  -- TerrainRegion copy (ServerStorage.NimbaraDev)
--   Cave.tunnel({ {pos=Vector3, floor=number}, ... }, {width=9, height=12, floor=Enum.Material.Slate})
--   Cave.chamber(centre, floorY, {rx=10, rz=12, height=16, lobes={...}, floor=...})
--   IslandGen.repaint(spec, origin, scale, lo, hi)      -- then re-shade walls with the island's own slots
--   local r = Cave.audit(points, {minCover=5, outsideOnly=true})
--   Cave.restore(backup)                                -- undo everything in the backed-up box
--   Cave.walk(start, targets, opts)                     -- can a player walk from the mouth to every target?
--
-- Shapes are built from overlapping spheres (FillBall Air) so walls stay organic, then the
-- floor is flattened with a slab so 1.7x characters never snag on voxel bumps.
-- Painting: do NOT paint walls with ReadVoxels/WriteVoxels or ReplaceMaterial on an island that
-- uses custom material slots (Moonveil uses 40-55). Those APIs only know Enum materials: a
-- WriteVoxels round trip resets every voxel in the box to the stock material and drops water that
-- shares a voxel with a bed. IslandGen.repaint() re-derives the shades from the spec and gives a
-- cave cut under a hill the dark cliff mix automatically.
-- audit() casts rays from each node up and sideways: anything closer than minCover studs to
-- open air is a likely breach (light leak, hole in a hilltop) and is reported with its position.
-- Terrain collision updates a frame later: run audit() in a separate call after carving.

local Cave = {}

local T = workspace.Terrain
local AIR = Enum.Material.Air

local function vmin(a: Vector3, b: Vector3) return Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z)) end
local function vmax(a: Vector3, b: Vector3) return Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z)) end

-- CopyRegion/PasteRegion take Region3int16 in VOXEL CELLS (studs / 4), not studs. The copy keeps
-- custom material slots and liquid, so it is a true undo.
function Cave.backup(lo: Vector3, hi: Vector3, name: string?)
	local a = Vector3int16.new(math.floor(lo.X / 4), math.floor(lo.Y / 4), math.floor(lo.Z / 4))
	local b = Vector3int16.new(math.ceil(hi.X / 4), math.ceil(hi.Y / 4), math.ceil(hi.Z / 4))
	local reg = T:CopyRegion(Region3int16.new(a, b))
	reg.Name = name or ("CaveBackup_" .. os.time())
	reg:SetAttribute("Corner", Vector3.new(a.X, a.Y, a.Z))
	local dev = game:GetService("ServerStorage"):FindFirstChild("NimbaraDev")
	reg.Parent = dev or game:GetService("ServerStorage")
	return reg
end

function Cave.restore(reg: TerrainRegion)
	local c = reg:GetAttribute("Corner") :: Vector3
	T:PasteRegion(reg, Vector3int16.new(c.X, c.Y, c.Z), true)
end

-- path: { {pos=Vector3 (x,z used), floor=number}, ... }
function Cave.tunnel(path: { any }, opts: any?)
	local o = opts or {}
	local width = o.width or 9
	local height = o.height or 12
	local floorMat = o.floor or Enum.Material.Slate
	local r = width / 2
	-- stack of balls: enough rows that the ceiling reaches floor+height
	local rows = math.max(1, math.ceil((height - r) / (r * 0.8)))
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local pa = Vector3.new(a.pos.X, a.floor, a.pos.Z)
		local pb = Vector3.new(b.pos.X, b.floor, b.pos.Z)
		lo = vmin(lo, vmin(pa, pb) - Vector3.new(r + 3, 3, r + 3))
		hi = vmax(hi, vmax(pa, pb) + Vector3.new(r + 3, height + 3, r + 3))
	end
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local pa = Vector3.new(a.pos.X, a.floor, a.pos.Z)
		local pb = Vector3.new(b.pos.X, b.floor, b.pos.Z)
		local len = (pb - pa).Magnitude
		local n = math.max(1, math.ceil(len / (r * 0.5)))
		for k = 0, n do
			local p = pa:Lerp(pb, k / n)
			for row = 0, rows do
				local y = p.Y + r * 0.75 + row * ((height - r * 1.5) / math.max(1, rows))
				-- slight wobble so the walls do not read as a pipe
				local wob = math.noise(p.X * 0.13, p.Z * 0.13, row) * 0.9
				T:FillBall(Vector3.new(p.X, y, p.Z), r * (if row == rows then 0.85 else 1) + wob, AIR)
			end
		end
		-- flat floor slab along the segment
		local mid = (pa + pb) / 2
		local cf = CFrame.lookAt(mid, mid + Vector3.new(pb.X - pa.X, 0, pb.Z - pa.Z))
		local slope = (pb.Y - pa.Y)
		local flat = Vector3.new(pb.X - pa.X, 0, pb.Z - pa.Z).Magnitude
		local tilt = math.atan2(slope, math.max(flat, 0.01))
		cf = cf * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, -2, 0)
		T:FillBlock(cf, Vector3.new(width * 0.95, 4, len + r), floorMat)
	end
	return { lo = lo, hi = hi }
end

-- lobes: extra { offset=Vector3 (relative to centre at floor level), r=number }
function Cave.chamber(centre: Vector3, floorY: number, opts: any?)
	local o = opts or {}
	local rx, rz, h = o.rx or 10, o.rz or 10, o.height or 15
	local floorMat = o.floor or Enum.Material.Slate
	local lo = Vector3.new(centre.X - rx - 4, floorY - 3, centre.Z - rz - 4)
	local hi = Vector3.new(centre.X + rx + 4, floorY + h + 3, centre.Z + rz + 4)
	-- ellipsoid dome from balls on a grid
	local step = 3
	local rr = math.min(rx, rz) * 0.55
	for dx = -rx + rr * 0.6, rx - rr * 0.6, step do
		for dz = -rz + rr * 0.6, rz - rr * 0.6, step do
			local e = (dx / rx) ^ 2 + (dz / rz) ^ 2
			if e <= 1 then
				local top = floorY + h * math.sqrt(1 - e * 0.85)
				local y = math.max(floorY + rr * 0.8, top - rr)
				T:FillBall(Vector3.new(centre.X + dx, y, centre.Z + dz), rr, AIR)
				if y - rr * 0.6 > floorY + rr * 0.8 then
					T:FillBall(Vector3.new(centre.X + dx, floorY + rr * 0.8, centre.Z + dz), rr, AIR)
				end
			end
		end
	end
	for _, l in o.lobes or {} do
		T:FillBall(Vector3.new(centre.X + l.offset.X, floorY + l.offset.Y, centre.Z + l.offset.Z), l.r, AIR)
	end
	T:FillBlock(CFrame.new(centre.X, floorY - 2, centre.Z), Vector3.new(rx * 2 - 1, 4, rz * 2 - 1), floorMat)
	return { lo = lo, hi = hi }
end

-- For every node, distance to open air going up and to the 8 sides through rock.
-- A node is inside the cave; rays start from the cave ceiling/wall and continue until they
-- leave terrain. Returns {worst=number (thinnest cover to outside air), thin={...}}.
-- opts.outsideOnly drops thin walls between two parts of the same cave.
function Cave.audit(points: { Vector3 }, opts: any?)
	local o = opts or {}
	local minCover = o.minCover or 5
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { T }
	p.IgnoreWater = true
	local dirs = { Vector3.yAxis }
	for k = 0, 7 do
		local a = k * math.pi / 4
		dirs[#dirs + 1] = Vector3.new(math.cos(a), 0.35, math.sin(a)).Unit
	end
	local items, worst = {}, math.huge
	for _, pt in points do
		for _, d in dirs do
			local hit = workspace:Raycast(pt, d * 80, p)
			if hit then
				-- march through rock until the first empty sample
				-- The voxel at the surface itself is part-empty, so start 3 studs in and stop at the
				-- first sample whose occupancy drops under 0.25 (open air or water above a hilltop).
				local inside = hit.Position
				local cover = 60
				local sky = false
				for s = 3, 60 do
					local q = inside + d * s
					local g = Vector3.new(math.floor(q.X / 4) * 4, math.floor(q.Y / 4) * 4, math.floor(q.Z / 4) * 4)
					local m, occ = T:ReadVoxels(Region3.new(g, g + Vector3.one * 4), 4)
					if m[1][1][1] == Enum.Material.Water or occ[1][1][1] < 0.25 then
						cover = s
						-- outside air sees the sky; air of the same cave (a lobe behind a pillar) does not.
						-- Cast down from far above: a ray that starts inside rock never reports that rock.
						local top = workspace:Raycast(q + Vector3.new(0, 150, 0), Vector3.new(0, -148, 0), p)
						sky = top == nil
						break
					end
				end
				if sky then worst = math.min(worst, cover) end
				if cover < minCover and (sky or not o.outsideOnly) then
					items[#items + 1] = { at = hit.Position, dir = d, cover = cover, sky = sky }
				end
			else
				items[#items + 1] = { at = pt, dir = d, cover = 0, open = true }
			end
		end
	end
	return { worst = worst, thin = items }
end

-- Mark thin spots as small red neon spheres in workspace.CaveAuditMarks (clear with Cave.clear()).
function Cave.mark(report: any)
	local f = workspace:FindFirstChild("CaveAuditMarks") or Instance.new("Folder")
	f.Name = "CaveAuditMarks"
	f.Parent = workspace
	for _, it in report.thin do
		local s = Instance.new("Part")
		s.Shape = Enum.PartType.Ball
		s.Size = Vector3.one * 1.6
		s.Anchored, s.CanCollide, s.CanQuery = true, false, false
		s.Material = Enum.Material.Neon
		s.Color = if it.open then Color3.fromRGB(255, 60, 200) else Color3.fromRGB(255, 70, 50)
		s.Position = it.at
		s.Parent = f
	end
end

function Cave.clear()
	local f = workspace:FindFirstChild("CaveAuditMarks")
	if f then f:Destroy() end
end

-- Walk test for caves (MapAudit casts from the sky, so it can't see under a hill). Flood-fills a grid of
-- floor cells from `start`: a cell is standable when there is floor within reach below and a capsule of
-- `height` studs (radius `radius`) fits above it without touching terrain or any collidable part; two cells
-- connect when the floor step between them is at most `step`. Reports which targets have a standable cell
-- within `near` studs, and the number of cells, so a prop that blocks the tunnel shows up as a missing
-- target or a sudden drop in cells.
--   Cave.walk(start, { altar = Vector3, ... }, { grid = 1.5, height = 4.5, radius = 0.9, step = 2.2,
--             ignore = { instances }, limit = 6000, near = 4 }) -> { cells, reached = { name = bool }, missing = {...} }
function Cave.walk(start: Vector3, targets: { [string]: Vector3 }, opts: any?)
	local o = opts or {}
	local g = o.grid or 1.5
	local height = o.height or 4.5
	local radius = o.radius or 0.9
	local step = o.step or 2.2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = o.ignore or {}
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local function floorBelow(p: Vector3): Vector3?
		local h = workspace:Raycast(p + Vector3.new(0, 2.5, 0), Vector3.new(0, -6, 0), params)
		return h and h.Position
	end
	local function fits(f: Vector3): boolean
		-- a sphere swept up from the knees to the head must not hit anything
		local from = f + Vector3.new(0, radius + 0.6, 0)
		return workspace:Spherecast(from, radius, Vector3.new(0, height - radius * 2 - 0.6, 0), params) == nil
	end
	local f0 = floorBelow(start)
	if not f0 then
		return { cells = 0, reached = {}, missing = { "start has no floor" } }
	end
	local key = function(i: number, k: number)
		return i * 100000 + k
	end
	local seen: { [number]: Vector3 } = {}
	local queue = { { 0, 0, f0 } }
	seen[key(0, 0)] = f0
	local n, head = 0, 1
	while head <= #queue and n < (o.limit or 6000) do
		local c = queue[head]
		head += 1
		n += 1
		for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local i, k = c[1] + d[1], c[2] + d[2]
			local id = key(i, k)
			if not seen[id] then
				local p = Vector3.new(f0.X + i * g, c[3].Y, f0.Z + k * g)
				local f = floorBelow(p)
				if f and math.abs(f.Y - c[3].Y) <= step and fits(f) then
					seen[id] = f
					table.insert(queue, { i, k, f })
				end
			end
		end
	end
	local reached, missing = {}, {}
	for name, t in targets do
		local ok = false
		for _, f in seen do
			if (Vector3.new(f.X, 0, f.Z) - Vector3.new(t.X, 0, t.Z)).Magnitude <= (o.near or 4) and math.abs(f.Y - t.Y) < 6 then
				ok = true
				break
			end
		end
		reached[name] = ok
		if not ok then
			table.insert(missing, name)
		end
	end
	return { cells = n, reached = reached, missing = missing }
end

return Cave
