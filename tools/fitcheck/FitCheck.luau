--!strict
-- FitCheck: does each part's hitbox match what you see, does anything overlap, does anything float?
-- Studio tool (installed as ServerStorage.NimbaraDev.FitCheck). Edit or server. Read-only unless you call mark().
--
--   local FC = require(FitCheck)
--   local r = FC.fit(part, opts)        -- hitbox vs art for one MeshPart/Part
--   local rs = FC.run(parts, opts)      -- fit + floating + overlaps for a list, yields between parts
--   print(FC.summary(rs)); FC.csv(rs)   -- text summary / CSV rows
--   FC.mark(rs, folder)                 -- red markers at the worst samples (Studio only, deletable folder)
--
-- Hitbox fit: points are sampled on the visible triangles (EditableMesh, area weighted). From each point a ray is
-- cast back at the surface along its normal, from `probe` studs outside, against the part's colliders only.
--   off = how far the collision surface stands outside the art there (+ = floats/stands off, - = sunk inside art)
--   leak = no collision found within `probe` studs either side (you'd walk into the art)
-- Samples facing down (undersides), samples tucked in a joint of the art itself (opts.crevice, default 0.35 studs)
-- and samples pressed against another solid (buried in terrain or another rock)
-- are skipped: nobody touches them.
-- Colliders: the part itself if CanCollide; plus every BasePart under an ObjectValue child named "FitShell"
-- (fitted collision cells made by fitshell.py). Pass opts.colliders(part) -> {Instance} to override.
local AssetService = game:GetService("AssetService")

local FitCheck = {}

export type Opts = {
	samples: number?, -- target samples per part (default: one per 6 square studs of surface, 300 to 2500)
	probe: number?, -- ray start distance outside the art (default 6)
	walkableNy: number?, -- normal.Y at or above this counts as a walkable top (default 0.7)
	tol: number?, -- pass tolerance in studs for |off| at p90 (default 0.5)
	leakPct: number?, -- pass if leaks are at most this % of checked samples (default 2)
	floatGap: number?, -- base more than this above any support = floating (default 0.3)
	overlapDepth: number?, -- visible overlap deeper than this is reported (default 0.5)
	allowOverlap: ((a: BasePart, b: BasePart) -> boolean)?,
	colliders: ((p: BasePart) -> { Instance })?,
	world: { Instance }?, -- what counts as support/other solids (default: workspace)
	skipOverlaps: boolean?,
	skipFloat: boolean?,
	ground: { Instance }?, -- walkable ground; art below its surface counts as buried (never touched)
}

local triCache: { [string]: { Vector3 } } = {}

local function localTris(meshId: string): { Vector3 }?
	if triCache[meshId] then
		return triCache[meshId]
	end
	local ok, em = pcall(function()
		return AssetService:CreateEditableMeshAsync(Content.fromUri(meshId))
	end)
	if not ok or not em then
		return nil
	end
	local list = {}
	for _, f in em:GetFaces() do
		local vs = em:GetFaceVertices(f)
		if #vs == 3 then
			table.insert(list, em:GetPosition(vs[1]))
			table.insert(list, em:GetPosition(vs[2]))
			table.insert(list, em:GetPosition(vs[3]))
		end
	end
	em:Destroy()
	triCache[meshId] = list
	return list
end

-- Meshes built in code (MeshForge, BlenderMesh) have no MeshId to read: register their triangles here, in the
-- part's own space (corners, 3 per triangle), before checking. Weak keys, so destroyed parts drop out.
FitCheck.meshTris = setmetatable({}, { __mode = "k" }) :: { [BasePart]: { Vector3 } }

-- world-space triangles of a part (MeshPart from its mesh; plain parts from a box)
function FitCheck.tris(p: BasePart): { Vector3 }?
	local cf = p.CFrame
	local reg = FitCheck.meshTris[p]
	if reg then
		local out = table.create(#reg)
		for i, v in reg do
			out[i] = cf:PointToWorldSpace(v)
		end
		return out
	end
	if p:IsA("MeshPart") then
		local list = localTris(p.MeshId)
		if not list then
			return nil
		end
		local s = p.Size / p.MeshSize
		local out = table.create(#list)
		for i, v in list do
			out[i] = cf:PointToWorldSpace(v * s)
		end
		return out
	end
	local h = p.Size / 2
	local shape = if p:IsA("WedgePart") then "Wedge" elseif p:IsA("Part") then p.Shape.Name else "Block"
	local out = {}
	-- faces are turned to face away from a point inside the shape (convex shapes only)
	local inner = if shape == "Wedge" then Vector3.new(0, -h.Y / 3, h.Z / 3) else Vector3.zero
	local function tri(a: Vector3, b: Vector3, c: Vector3)
		if (b - a):Cross(c - a):Dot((a + b + c) / 3 - inner) < 0 then
			b, c = c, b
		end
		table.insert(out, cf:PointToWorldSpace(a))
		table.insert(out, cf:PointToWorldSpace(b))
		table.insert(out, cf:PointToWorldSpace(c))
	end
	if shape == "Wedge" then
		-- full bottom, vertical back face at +Z, slope rising from the front-bottom edge (-Z) to the back-top edge
		local x, y, z = h.X, h.Y, h.Z
		local a, b, c, d = Vector3.new(-x, -y, -z), Vector3.new(x, -y, -z), Vector3.new(x, -y, z), Vector3.new(-x, -y, z)
		local e, f = Vector3.new(-x, y, z), Vector3.new(x, y, z)
		tri(a, c, b)
		tri(a, d, c) -- bottom
		tri(d, f, c)
		tri(d, e, f) -- back
		tri(a, b, f)
		tri(a, f, e) -- slope
		tri(a, e, d) -- -x side
		tri(b, c, f) -- +x side
		return out
	elseif shape == "Cylinder" then
		-- axis along local X; 16 sides
		local n, r = 16, math.min(h.Y, h.Z)
		for i = 0, n - 1 do
			local a0, a1 = i * 2 * math.pi / n, (i + 1) * 2 * math.pi / n
			local p0 = Vector3.new(0, math.cos(a0) * r, math.sin(a0) * r)
			local p1 = Vector3.new(0, math.cos(a1) * r, math.sin(a1) * r)
			local L, R = Vector3.new(-h.X, 0, 0), Vector3.new(h.X, 0, 0)
			tri(L + p0, R + p0, R + p1)
			tri(L + p0, R + p1, L + p1)
			tri(L, L + p0, L + p1)
			tri(R, R + p1, R + p0)
		end
		return out
	elseif shape == "Ball" then
		local r, n, m = math.min(h.X, h.Y, h.Z), 12, 8
		local function v(i, j)
			local th, ph = i * 2 * math.pi / n, j * math.pi / m
			return Vector3.new(math.sin(ph) * math.cos(th), math.cos(ph), math.sin(ph) * math.sin(th)) * r
		end
		for i = 0, n - 1 do
			for j = 0, m - 1 do
				tri(v(i, j), v(i + 1, j), v(i + 1, j + 1))
				tri(v(i, j), v(i + 1, j + 1), v(i, j + 1))
			end
		end
		return out
	end
	-- box: 12 triangles, CCW seen from outside
	local function c(x, y, z)
		return cf:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z))
	end
	local q = {
		{ c(-1, 1, -1), c(-1, 1, 1), c(1, 1, 1), c(1, 1, -1) }, -- top
		{ c(-1, -1, -1), c(1, -1, -1), c(1, -1, 1), c(-1, -1, 1) }, -- bottom
		{ c(1, -1, -1), c(1, 1, -1), c(1, 1, 1), c(1, -1, 1) }, -- +x
		{ c(-1, -1, 1), c(-1, 1, 1), c(-1, 1, -1), c(-1, -1, -1) }, -- -x
		{ c(-1, -1, 1), c(1, -1, 1), c(1, 1, 1), c(-1, 1, 1) }, -- +z
		{ c(1, -1, -1), c(-1, -1, -1), c(-1, 1, -1), c(1, 1, -1) }, -- -z
	}
	for _, f in q do
		for _, v in { f[1], f[2], f[3], f[1], f[3], f[4] } do
			table.insert(out, v)
		end
	end
	return out
end

-- nearest crossing of the ray (origin o, unit direction d) with the triangles, within maxT (Moller-Trumbore)
local function rayTris(tris: { Vector3 }, o: Vector3, d: Vector3, maxT: number): number?
	local best: number? = nil
	for i = 1, #tris, 3 do
		local a = tris[i]
		local e1, e2 = tris[i + 1] - a, tris[i + 2] - a
		local pv = d:Cross(e2)
		local det = e1:Dot(pv)
		if math.abs(det) > 1e-9 then
			local inv = 1 / det
			local tv = o - a
			local u = tv:Dot(pv) * inv
			if u >= 0 and u <= 1 then
				local qv = tv:Cross(e1)
				local v = d:Dot(qv) * inv
				if v >= 0 and u + v <= 1 then
					local t = e2:Dot(qv) * inv
					if t > 1e-4 and t < maxT and (not best or t < best) then
						best = t
					end
				end
			end
		end
	end
	return best
end

local function defaultColliders(p: BasePart): { Instance }
	local list: { Instance } = {}
	if p.CanCollide then
		table.insert(list, p)
	end
	local shell = p:FindFirstChild("FitShell")
	if shell and shell:IsA("ObjectValue") and shell.Value then
		table.insert(list, shell.Value)
	end
	return list
end

local function quantile(sorted: { number }, q: number): number
	if #sorted == 0 then
		return 0
	end
	return sorted[math.clamp(math.ceil(#sorted * q), 1, #sorted)]
end

-- deterministic sample points on the triangles, area weighted
local function samplePoints(tris: { Vector3 }, want: number?)
	local areas, total = {}, 0
	for i = 1, #tris, 3 do
		local a, b, c = tris[i], tris[i + 1], tris[i + 2]
		local n = (b - a):Cross(c - a)
		local area = n.Magnitude / 2
		areas[(i + 2) // 3] = area
		total += area
	end
	local pts = {}
	if total <= 0 then
		return pts
	end
	local rng = Random.new(1)
	local per = (want or math.clamp(total / 6, 300, 2500)) / total
	local carry = 0
	for t = 1, #areas do
		local area = areas[t]
		if area > 1e-6 then
			carry += area * per
			local i = (t - 1) * 3 + 1
			local a, b, c = tris[i], tris[i + 1], tris[i + 2]
			local n = (b - a):Cross(c - a).Unit
			while carry >= 1 do
				carry -= 1
				local u, v = rng:NextNumber(), rng:NextNumber()
				if u + v > 1 then
					u, v = 1 - u, 1 - v
				end
				table.insert(pts, { p = a + (b - a) * u + (c - a) * v, n = n })
			end
		end
	end
	return pts
end

function FitCheck.fit(p: BasePart, opts: Opts?)
	local o: Opts = opts or {}
	local probe = o.probe or 6
	local walk = o.walkableNy or 0.7
	local rec: any = { part = p, name = p:GetFullName(), ok = false }
	local tris = FitCheck.tris(p)
	if not tris then
		rec.err = "mesh not readable"
		return rec
	end
	local cols = (o.colliders or defaultColliders)(p)
	rec.hasCollision = #cols > 0
	local mine = RaycastParams.new()
	mine.FilterType = Enum.RaycastFilterType.Include
	mine.FilterDescendantsInstances = cols
	mine.RespectCanCollide = false
	local others = RaycastParams.new()
	others.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = { p }
	for _, c in cols do
		table.insert(ex, c)
	end
	others.FilterDescendantsInstances = ex
	others.RespectCanCollide = true

	local groundParams: RaycastParams? = nil
	if o.ground then
		groundParams = RaycastParams.new()
		groundParams.FilterType = Enum.RaycastFilterType.Include
		groundParams.FilterDescendantsInstances = o.ground
	end
	local tops, sides = {}, {}
	local leaksTop, leaksSide, checked, buried = 0, 0, 0, 0
	local worst = {}
	for _, s in samplePoints(tris, o.samples) do
		local n: Vector3 = s.n
		if n.Y >= -0.3 then
			-- pressed against something else (terrain, another rock, ground tiles)? then it's hidden
			local out: any = workspace:Raycast(s.p + n * 0.05, n * 1.5, others)
			-- or tucked in a joint of its own art (mortar gaps between blocks, the faces between stacked stones)
			if not out and rayTris(tris, s.p + n * 0.02, n, o.crevice or 0.35) then
				out = true
			end
			if not out and groundParams then
				local g = workspace:Raycast(Vector3.new(s.p.X, s.p.Y + 400, s.p.Z), Vector3.new(0, -400, 0), groundParams)
				if g and g.Position.Y > s.p.Y + 0.5 then
					out = g
				end
			end
			if out then
				buried += 1
			else
				checked += 1
				local hit = workspace:Raycast(s.p + n * probe, -n * (probe * 2), mine)
				local isTop = n.Y >= walk
				if not hit then
					if isTop then
						leaksTop += 1
					else
						leaksSide += 1
					end
					table.insert(worst, { p = s.p, off = -probe, leak = true })
				else
					local off = probe - hit.Distance
					if math.abs(off) > (o.tol or 0.5) then
						-- the art's own first surface on this ray (an overhang above the sample) is what the
						-- collision should match there, not the sample point
						local tArt = rayTris(tris, s.p + n * probe, -n, probe - 0.05)
						if tArt then
							off = tArt - hit.Distance
						end
					end
					table.insert(if isTop then tops else sides, off)
					if math.abs(off) > (o.tol or 0.5) then
						table.insert(worst, { p = s.p, off = off })
					end
				end
			end
		end
	end
	table.sort(tops)
	table.sort(sides)
	table.sort(worst, function(a, b)
		return math.abs(a.off) > math.abs(b.off)
	end)
	for i = #worst, 13, -1 do
		worst[i] = nil
	end
	rec.ok = true
	rec.checked, rec.buried = checked, buried
	rec.topN, rec.sideN = #tops, #sides
	rec.topP50, rec.topP90, rec.topMax = quantile(tops, 0.5), quantile(tops, 0.9), tops[#tops] or 0
	rec.topSink = tops[1] or 0
	rec.sideP90, rec.sideMax, rec.sideSink = quantile(sides, 0.9), sides[#sides] or 0, sides[1] or 0
	rec.leaks = leaksTop + leaksSide
	rec.leakPct = if checked > 0 then 100 * rec.leaks / checked else 0
	rec.worst = worst
	local tol = o.tol or 0.5
	local issues = {}
	if rec.topN > 0 and (rec.topP90 > tol or quantile(tops, 0.1) < -tol) then
		table.insert(issues, ("top off p90 %.2f"):format(rec.topP90))
	end
	if rec.sideN > 0 and (rec.sideP90 > tol * 2 or quantile(sides, 0.1) < -tol * 2) then
		table.insert(issues, ("side off p90 %.2f"):format(rec.sideP90))
	end
	if rec.leakPct > (o.leakPct or 2) and rec.hasCollision then
		table.insert(issues, ("leaks %.0f%%"):format(rec.leakPct))
	end
	rec.issues = issues
	return rec
end

-- floating: the lowest part of the art has nothing under it. Anything visible counts as support (a lantern's
-- glass resting on a non-colliding frame is fine), and so does the ground; invisible collision does not.
local function visible(x: Instance): boolean
	return x:IsA("Terrain") or (x:IsA("BasePart") and x.Transparency < 0.99)
end

function FitCheck.floating(p: BasePart, tris: { Vector3 }?, opts: Opts?): (boolean, number)
	local o: Opts = opts or {}
	tris = tris or FitCheck.tris(p)
	if not tris or #tris == 0 then
		return false, 0
	end
	local minY = math.huge
	for _, v in tris do
		minY = math.min(minY, v.Y)
	end
	local ex: { Instance } = { p }
	local shell = p:FindFirstChild("FitShell")
	if shell and shell:IsA("ObjectValue") and shell.Value then
		table.insert(ex, shell.Value)
	end
	-- resting in or against another visible part counts as support (rays that start inside a part don't hit it)
	local q = OverlapParams.new()
	q.FilterType = Enum.RaycastFilterType.Exclude
	q.FilterDescendantsInstances = ex
	q.RespectCanCollide = false
	for _, other in workspace:GetPartsInPart(p, q) do
		if visible(other) then
			return false, 0
		end
	end
	-- points under the base: an 11 x 11 grid over the low triangles' footprint, kept where a low triangle covers it
	local low = {}
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for i = 1, #tris, 3 do
		local a, b, c = tris[i], tris[i + 1], tris[i + 2]
		if math.max(a.Y, b.Y, c.Y) <= minY + 0.5 then
			table.insert(low, { a, b, c })
			for _, v in { a, b, c } do
				x0, x1, z0, z1 = math.min(x0, v.X), math.max(x1, v.X), math.min(z0, v.Z), math.max(z1, v.Z)
			end
		end
	end
	local pts = {}
	if #low > 0 then
		for i = 0, 10 do
			for k = 0, 10 do
				local x, z = x0 + (x1 - x0) * i / 10, z0 + (z1 - z0) * k / 10
				for _, t in low do
					local a, b, c = t[1], t[2], t[3]
					local d1 = (x - b.X) * (a.Z - b.Z) - (a.X - b.X) * (z - b.Z)
					local d2 = (x - c.X) * (b.Z - c.Z) - (b.X - c.X) * (z - c.Z)
					local d3 = (x - a.X) * (c.Z - a.Z) - (c.X - a.X) * (z - a.Z)
					local neg = d1 < -1e-6 or d2 < -1e-6 or d3 < -1e-6
					local pos = d1 > 1e-6 or d2 > 1e-6 or d3 > 1e-6
					if not (neg and pos) then
						table.insert(pts, Vector3.new(x, minY, z))
						break
					end
				end
			end
		end
	end
	if #pts == 0 then
		for _, v in tris do
			if v.Y <= minY + 0.5 then
				table.insert(pts, v)
			end
		end
	end
	-- a base sunk into the ground (a trunk, a footing) is held by it
	if o.ground then
		local gp = RaycastParams.new()
		gp.FilterType = Enum.RaycastFilterType.Include
		gp.FilterDescendantsInstances = o.ground
		gp.IgnoreWater = true
		for _, v in pts do
			local hit = workspace:Raycast(Vector3.new(v.X, v.Y + 400, v.Z), Vector3.new(0, -800, 0), gp)
			if hit and hit.Position.Y > v.Y - 0.05 then
				return false, 0
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = false
	local best = math.huge
	for _, v in pts do
		local skip = table.clone(ex)
		for _ = 1, 6 do
			params.FilterDescendantsInstances = skip
			local hit = workspace:Raycast(v + Vector3.new(0, 0.5, 0), Vector3.new(0, -40, 0), params)
			if not hit then
				break
			end
			if visible(hit.Instance) then
				best = math.min(best, v.Y - hit.Position.Y)
				break
			end
			table.insert(skip, hit.Instance)
		end
		if best <= (o.floatGap or 0.3) then
			break
		end
	end
	return best > (o.floatGap or 0.3), best
end

-- is point inside the closed triangle soup? (vertical parity test)
local function inside(tris: { Vector3 }, pt: Vector3): (boolean, number)
	local above, below, nearest = 0, 0, math.huge
	for i = 1, #tris, 3 do
		local a, b, c = tris[i], tris[i + 1], tris[i + 2]
		local d = (b.Z - c.Z) * (a.X - c.X) + (c.X - b.X) * (a.Z - c.Z)
		if math.abs(d) > 1e-9 then
			local l1 = ((b.Z - c.Z) * (pt.X - c.X) + (c.X - b.X) * (pt.Z - c.Z)) / d
			local l2 = ((c.Z - a.Z) * (pt.X - c.X) + (a.X - c.X) * (pt.Z - c.Z)) / d
			local l3 = 1 - l1 - l2
			if l1 >= 0 and l2 >= 0 and l3 >= 0 then
				local y = l1 * a.Y + l2 * b.Y + l3 * c.Y
				if y > pt.Y then
					above += 1
				else
					below += 1
				end
				nearest = math.min(nearest, math.abs(y - pt.Y))
			end
		end
	end
	return above % 2 == 1 and below % 2 == 1, nearest
end

-- visible overlap between two parts: how deep do A's vertices go inside B (vertical depth, studs)
function FitCheck.overlapDepth(a: BasePart, ta: { Vector3 }, b: BasePart, tb: { Vector3 }): number
	local bmin, bmax = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, v in tb do
		bmin, bmax = bmin:Min(v), bmax:Max(v)
	end
	local depth = 0
	local step = math.max(1, math.floor(#ta / 600))
	for i = 1, #ta, step do
		local v = ta[i]
		if v.X > bmin.X and v.X < bmax.X and v.Y > bmin.Y and v.Y < bmax.Y and v.Z > bmin.Z and v.Z < bmax.Z then
			local isIn, d = inside(tb, v)
			if isIn then
				depth = math.max(depth, d)
			end
		end
	end
	return depth
end

-- world bounding boxes of parts in a grid; near(p) lists the other parts whose boxes touch p's (grown by pad).
-- Our own index, not spatial queries, so art with CanQuery off (tree canopies) is still seen.
function FitCheck.boxIndex(parts: { BasePart }, pad: number): (BasePart) -> { BasePart }
	local boxes, grid = {}, {}
	local G = 24
	local function cells(lo: Vector3, hi: Vector3, fn)
		for gx = math.floor(lo.X / G), math.floor(hi.X / G) do
			for gy = math.floor(lo.Y / G), math.floor(hi.Y / G) do
				for gz = math.floor(lo.Z / G), math.floor(hi.Z / G) do
					fn(gx .. "," .. gy .. "," .. gz)
				end
			end
		end
	end
	for _, p in parts do
		local cf, h = p.CFrame, p.Size / 2
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local ext = Vector3.new(
			math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z,
			math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z,
			math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
		) + Vector3.one * pad
		local box = { cf.Position - ext, cf.Position + ext }
		boxes[p] = box
		cells(box[1], box[2], function(k)
			grid[k] = grid[k] or {}
			table.insert(grid[k], p)
		end)
	end
	return function(p: BasePart): { BasePart }
		local A = boxes[p]
		local out, seen = {}, { [p] = true }
		if not A then
			return out
		end
		cells(A[1], A[2], function(k)
			for _, q in grid[k] or {} do
				if not seen[q] then
					seen[q] = true
					local B = boxes[q]
					if A[1].X <= B[2].X and B[1].X <= A[2].X and A[1].Y <= B[2].Y and B[1].Y <= A[2].Y and A[1].Z <= B[2].Z and B[1].Z <= A[2].Z then
						table.insert(out, q)
					end
				end
			end
		end)
		return out
	end
end

function FitCheck.run(parts: { BasePart }, opts: Opts?)
	local o: Opts = opts or {}
	local results = {}
	local trisOf = {}
	local t0 = os.clock()
	for i, p in parts do
		local r = FitCheck.fit(p, o)
		if r.ok and not o.skipFloat then
			trisOf[p] = FitCheck.tris(p)
			local fl, gap = FitCheck.floating(p, trisOf[p], o)
			r.floating, r.floatGap = fl, gap
			if fl then
				table.insert(r.issues, ("floating %.2f"):format(gap))
			end
		end
		table.insert(results, r)
		if os.clock() - t0 > 0.1 then
			task.wait()
			t0 = os.clock()
		end
	end
	-- support chains: a part touching a supported visible part is supported too (rails between posts, a canopy
	-- on its branches, a glyph on its stone). Touching = world bounding boxes within 0.15 studs.
	local okParts = {}
	for _, r in results do
		if r.ok then
			table.insert(okParts, r.part)
		end
	end
	local near = FitCheck.boxIndex(okParts, 0.15)
	if not o.skipFloat then
		local supported = {}
		for _, r in results do
			if r.ok and r.part.Transparency < 0.99 then
				supported[r.part] = not r.floating
			end
		end
		local changed = true
		while changed do
			changed = false
			for p, ok in supported do
				if not ok then
					for _, other in near(p) do
						if supported[other] then
							supported[p] = true
							changed = true
							break
						end
					end
				end
			end
		end
		for _, r in results do
			if r.ok and r.floating and supported[r.part] then
				r.floating = false
				for i = #r.issues, 1, -1 do
					if r.issues[i]:sub(1, 8) == "floating" then
						table.remove(r.issues, i)
					end
				end
			end
		end
	end
	if not o.skipOverlaps then
		local set = {}
		for _, p in parts do
			set[p] = true
		end
		for _, r in results do
			if r.ok then
				local p = r.part
				r.overlaps = {}
				for _, other in near(p) do
					if set[other] and (not o.allowOverlap or not o.allowOverlap(p, other)) then
						trisOf[p] = trisOf[p] or FitCheck.tris(p)
						trisOf[other] = trisOf[other] or FitCheck.tris(other)
						local d = 0
						if trisOf[p] and trisOf[other] then
							d = FitCheck.overlapDepth(p, trisOf[p], other, trisOf[other])
						end
						if d > (o.overlapDepth or 0.5) then
							table.insert(r.overlaps, { other = other, depth = d })
							table.insert(r.issues, ("overlaps %s by %.1f"):format(other.Name, d))
						end
					end
				end
				if os.clock() - t0 > 0.1 then
					task.wait()
					t0 = os.clock()
				end
			end
		end
	end
	return results
end

function FitCheck.summary(results): string
	local n, bad, fail = 0, 0, 0
	local tops = {}
	local lines = {}
	local sorted = table.clone(results)
	table.sort(sorted, function(a, b)
		return (a.topP90 or 0) > (b.topP90 or 0)
	end)
	for _, r in sorted do
		n += 1
		if not r.ok then
			fail += 1
		else
			if r.topN > 0 then
				table.insert(tops, r.topP90)
			end
			if #r.issues > 0 then
				bad += 1
				if #lines < 20 then
					table.insert(lines, ("  %s: %s"):format(r.part.Name, table.concat(r.issues, "; ")))
				end
			end
		end
	end
	table.sort(tops)
	return ("FitCheck %d parts: %d pass, %d with issues, %d unreadable. Top-fit p90 across parts: median %.2f, p90 %.2f, max %.2f\n%s"):format(
		n,
		n - bad - fail,
		bad,
		fail,
		quantile(tops, 0.5),
		quantile(tops, 0.9),
		tops[#tops] or 0,
		table.concat(lines, "\n")
	)
end

function FitCheck.csv(results): string
	local rows = { "name,checked,buried,topN,topP50,topP90,topMax,sideP90,leakPct,floating,issues" }
	for _, r in results do
		if r.ok then
			table.insert(
				rows,
				("%s,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%.1f,%s,%s"):format(
					r.name,
					r.checked,
					r.buried,
					r.topN,
					r.topP50,
					r.topP90,
					r.topMax,
					r.sideP90,
					r.leakPct,
					tostring(r.floating or false),
					table.concat(r.issues, " | ")
				)
			)
		else
			table.insert(rows, r.name .. ",,,,,,,,,," .. (r.err or "?"))
		end
	end
	return table.concat(rows, "\n")
end

-- red (stands off / floats) and blue (sunk / leak) markers at the worst samples, in one folder
function FitCheck.mark(results, parent: Instance?): Folder
	local f = Instance.new("Folder")
	f.Name = "FitCheckMarkers"
	for _, r in results do
		if r.ok and #r.issues > 0 then
			for _, w in r.worst do
				local m = Instance.new("Part")
				m.Shape = Enum.PartType.Ball
				m.Size = Vector3.one * 0.8
				m.Anchored, m.CanCollide, m.CanQuery, m.CanTouch = true, false, false, false
				m.Material = Enum.Material.Neon
				m.Color = if w.off > 0 then Color3.fromRGB(255, 60, 60) else Color3.fromRGB(60, 120, 255)
				m.Position = w.p
				m.Name = r.part.Name .. ("_%.1f"):format(w.off)
				m.Parent = f
			end
		end
	end
	f.Parent = parent or workspace
	return f
end

return FitCheck
