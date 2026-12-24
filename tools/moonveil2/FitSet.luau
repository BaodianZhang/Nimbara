--!nonstrict
-- FitSet: FitCheck for the Moonwell Sanctum's Blender set pieces (DUNGEON.md "Redesign v2"). Studio dev tool,
-- installed as ServerStorage.NimbaraDev.FitSet. Edit mode, read-only except a test folder it makes and clears.
--
--   local FS = require(ServerStorage.NimbaraDev.FitSet)
--   print(FS.check("SetRotunda"))            -- summary text; FS.last holds the FitCheck records
--   print(FS.check("SetRotunda", { band = 9, mark = true }))  -- red markers at the worst samples
--   opts.where(p) -> bool keeps only triangles whose middle is in the walkable area (FS.WHERE has each set's)
--
-- It rebuilds the set's stone triangles from the exported data (the same bytes the client draws), keeps only the
-- band a player can touch (below `band` studs above the floor), builds the set's collision boxes, and runs
-- FitCheck's hitbox fit with the collision as the FitShell. Art under the floor's top is buried (never touched).
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FS = {}
FS.last = nil
-- each set's walkable area (room frame): the surfaces a player can reach; walls' backs and buried faces are not
FS.WHERE = {
	SetRotunda = function(p: Vector3): boolean
		return Vector2.new(p.X, p.Z - 24).Magnitude < 22.45 or (p.Z > 40 and p.Z < 45.65 and math.abs(p.X) < 7.5)
	end,
	-- inside the walls; the water's surface and the lotus on it are meant to be waded through (no collision)
	SetBridge = function(p: Vector3): boolean
		local onWater = p.Y > -3.45 and p.Y < -2.4 and math.abs(p.X) > 6.3
		return math.abs(p.X) < 23.3 and p.Z > 0.1 and p.Z < 111.9 and not onWater
	end,
}
-- each set's lowest walkable floor (art below it is buried); 0 unless listed
FS.FLOOR = {
	SetBridge = -4,
}

local DIG = {}
for i = 1, 64 do
	DIG[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
end
local function d3(s, i)
	local a, b, c = string.byte(s, i, i + 2)
	return DIG[a] * 4096 + DIG[b] * 64 + DIG[c]
end

local function triangles(data, band: number, where: ((Vector3) -> boolean)?, floor: number)
	local v, t = data.v, data.t
	local pts = {}
	for i = 1, #v, 11 do
		pts[#pts + 1] = Vector3.new((d3(v, i) - 131072) / 100, (d3(v, i + 3) - 131072) / 100, (d3(v, i + 6) - 131072) / 100)
	end
	local out = {}
	for i = 1, #t, 9 do
		local a, b, c = pts[d3(t, i)], pts[d3(t, i + 3)], pts[d3(t, i + 6)]
		if math.max(a.Y, b.Y, c.Y) < band and math.min(a.Y, b.Y, c.Y) > floor - 0.05 and (not where or where((a + b + c) / 3)) then -- touchable, not under the floor, inside the walkable area
			table.insert(out, a)
			table.insert(out, b)
			table.insert(out, c)
		end
	end
	return out
end

function FS.check(manifestName: string, opts: any?): string
	opts = opts or {}
	local band = opts.band or 9
	local FC = require(ServerStorage.NimbaraDev.FitCheck:Clone())
	-- a fresh copy (Edit caches requires), parented beside the original so it finds MeshForge
	local bmCopy = ReplicatedStorage.Nimbara.BlenderMesh:Clone()
	bmCopy.Name = "BlenderMesh_FitSet"
	bmCopy.Parent = ReplicatedStorage.Nimbara
	local BM = require(bmCopy)
	bmCopy:Destroy()
	local M = ReplicatedStorage.Nimbara.Meshes
	local man = require(M:FindFirstChild(manifestName):Clone())
	local old = workspace:FindFirstChild("FitSet_" .. manifestName)
	if old then
		old:Destroy()
	end
	local test = Instance.new("Folder")
	test.Name = "FitSet_" .. manifestName
	test.Parent = workspace
	local cf = CFrame.new(0, 900, 0) -- far above everything
	local col = BM.collision({ name = manifestName, boxes = man.boxes }, cf, test)
	local parts = {}
	for _, name in man.stone do
		local tris = triangles(require(M:FindFirstChild(name):Clone()), band, opts.where or FS.WHERE[manifestName], opts.floor or FS.FLOOR[manifestName] or 0)
		if #tris > 0 then
			local lo, hi = Vector3.one * 1e9, -Vector3.one * 1e9
			for _, q in tris do
				lo, hi = lo:Min(q), hi:Max(q)
			end
			local mid = (lo + hi) / 2
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.Transparency = 1
			p.Size = (hi - lo):Max(Vector3.one * 0.2)
			p.CFrame = cf * CFrame.new(mid)
			p.Parent = test
			local rel = table.create(#tris)
			for i, q in tris do
				rel[i] = q - mid
			end
			FC.meshTris[p] = rel
			local ov = Instance.new("ObjectValue")
			ov.Name = "FitShell"
			ov.Value = col
			ov.Parent = p
			table.insert(parts, p)
		end
	end
	-- a short probe: set pieces have narrow gaps (a pillar 1.8 studs off a wall) that a long probe would cross
	local rs = FC.run(parts, { skipOverlaps = true, skipFloat = true, world = { test }, probe = opts.probe or 1.5 })
	FS.last = rs
	if opts.mark then
		local mk = Instance.new("Folder")
		mk.Name = "Marks"
		mk.Parent = test
		FC.mark(rs, mk)
	elseif not opts.keep then
		test:Destroy()
	end
	return FC.summary(rs)
end

-- The other direction: invisible floor. Samples the top face of every collision box on a grid and looks straight
-- down and up for the art's own surface; a sample with no art within `tol` studs of the box top is phantom (a
-- player would stand on air there). Tops covered by another box are skipped. Returns a summary; FS.lastPhantom
-- holds the phantom points (room frame).
--   print(FS.phantom("SetBridge", { step = 1, tol = 0.5 }))
local function rayTri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3): number?
	local e1, e2 = b - a, c - a
	local pv = d:Cross(e2)
	local det = e1:Dot(pv)
	if math.abs(det) < 1e-9 then
		return nil
	end
	local inv = 1 / det
	local tv = o - a
	local u = tv:Dot(pv) * inv
	if u < 0 or u > 1 then
		return nil
	end
	local qv = tv:Cross(e1)
	local v = d:Dot(qv) * inv
	if v < 0 or u + v > 1 then
		return nil
	end
	return e2:Dot(qv) * inv
end

function FS.phantom(manifestName: string, opts: any?): string
	opts = opts or {}
	local step, tol = opts.step or 1, opts.tol or 0.5
	local band = opts.band or 9
	local floor = opts.floor or FS.FLOOR[manifestName] or 0
	local where = opts.where or FS.WHERE[manifestName]
	local M = ReplicatedStorage.Nimbara.Meshes
	local man = require(M:FindFirstChild(manifestName):Clone())
	-- every stone triangle, hashed by 4-stud XZ cells
	local CELL = 4
	local grid = {}
	local function key(x, z)
		return math.floor(x / CELL) .. "," .. math.floor(z / CELL)
	end
	for _, name in man.stone do
		local tris = triangles(require(M:FindFirstChild(name):Clone()), 1e9, nil, -1e9)
		for i = 1, #tris, 3 do
			local a, b, c = tris[i], tris[i + 1], tris[i + 2]
			local lo, hi = a:Min(b):Min(c), a:Max(b):Max(c)
			for cx = math.floor(lo.X / CELL), math.floor(hi.X / CELL) do
				for cz = math.floor(lo.Z / CELL), math.floor(hi.Z / CELL) do
					local k = cx .. "," .. cz
					local list = grid[k]
					if not list then
						list = {}
						grid[k] = list
					end
					table.insert(list, { a, b, c })
				end
			end
		end
	end
	-- the boxes (room frame), turned about Y
	local boxes = {}
	for row in string.gmatch(man.boxes or "", "[^;]+") do
		local n = {}
		for x in string.gmatch(row, "[%-%d%.]+") do
			n[#n + 1] = tonumber(x)
		end
		table.insert(boxes, { cf = CFrame.new(n[1], n[2], n[3]) * CFrame.Angles(0, math.rad(n[7] or 0), 0), size = Vector3.new(n[4], n[5], n[6]) })
	end
	local function inside(p: Vector3, skip)
		for _, b in boxes do
			if b ~= skip then
				local l = b.cf:PointToObjectSpace(p)
				if math.abs(l.X) < b.size.X / 2 and math.abs(l.Y) < b.size.Y / 2 and math.abs(l.Z) < b.size.Z / 2 then
					return true
				end
			end
		end
		return false
	end
	local total, phantom, pts = 0, 0, {}
	local yieldAt = os.clock()
	for _, b in boxes do
		local sx, sz = b.size.X, b.size.Z
		local nx, nz = math.max(1, math.floor(sx / step)), math.max(1, math.floor(sz / step))
		for i = 0, nx do
			for j = 0, nz do
				-- just inside the face's edge, so a box's rim is tested too
				local lx = (i / nx - 0.5) * (sx - 0.1)
				local lz = (j / nz - 0.5) * (sz - 0.1)
				local top = b.cf * Vector3.new(lx, b.size.Y / 2, lz)
				local reach = top.Y < band and top.Y > floor - 0.05 and (not where or where(top))
				if reach and not inside(top + Vector3.new(0, 0.05, 0), nil) then
					total += 1
					local best = math.huge
					for _, t in grid[key(top.X, top.Z)] or {} do
						local d = rayTri(top + Vector3.new(0, tol + 0.01, 0), Vector3.new(0, -1, 0), t[1], t[2], t[3])
						if d and d <= 2 * tol + 0.02 then
							best = math.min(best, math.abs(d - tol - 0.01))
						end
					end
					if best > tol then
						phantom += 1
						table.insert(pts, top)
					end
				end
			end
			if os.clock() - yieldAt > 0.2 then
				task.wait()
				yieldAt = os.clock()
			end
		end
	end
	FS.lastPhantom = pts
	local out = { ("Phantom floor %s: %d of %d box-top samples have no art within %.2f studs (%.1f%%)"):format(manifestName, phantom, total, tol, if total > 0 then 100 * phantom / total else 0) }
	-- the worst areas: phantom samples bucketed by 4-stud cells
	local buckets = {}
	for _, p in pts do
		local k = ("x%d y%.1f z%d"):format(math.floor(p.X / 4) * 4, p.Y, math.floor(p.Z / 4) * 4)
		buckets[k] = (buckets[k] or 0) + 1
	end
	local list = {}
	for k, n in buckets do
		table.insert(list, { k, n })
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	for i = 1, math.min(opts.top or 15, #list) do
		table.insert(out, ("  %s: %d"):format(list[i][1], list[i][2]))
	end
	return table.concat(out, "\n")
end

return FS
