-- MeshForge: real, smooth meshes built from code (task 021).
--
-- Instead of stacking Parts (three balls for a face), a model is described as surfaces: a loft (rings
-- along a spine: fish bodies, stems, roots), a lathe (a profile spun round an axis: lanterns, vases, eyes,
-- lotus pods) and sheets (any u,v surface: fins, petals, leaves). Every vertex carries its own colour, so
-- patterns (koi patches, petal blush, leaf veins) are painted on the surface, not glued on as parts.
-- Normals are computed smooth (area-weighted), so curves shade as curves.
--
-- The same builder dumps its triangles as JSON, which tools/meshlab/meshview.py renders from several
-- views: models can be checked without a Studio viewport.
--
--   local Forge = require(ReplicatedStorage.Nimbara.MeshForge)
--   local b = Forge.new()
--   b:lathe({ {0,0}, {1,0.2}, {0.6,1} }, 16, function(u, t, p) return Color3.new(1,1,1) end)
--   local part, live = b:build()      -- MeshPart (+ handle for vertex animation), client or Studio
--   local json = b:dump()             -- for meshview.py
--
-- EditableMesh content is not saved with the place and doesn't replicate, so decorative meshes are made
-- on the client at run time (and in Studio for previews).

local Forge = {}
Forge.__index = Forge

local AssetService = game:GetService("AssetService")

function Forge.new()
	return setmetatable({ P = {}, C = {}, A = {}, U = {}, G = {}, F = {}, group = "main" }, Forge)
end

-- vertices added from now on belong to this group (for animation and for splitting into parts)
function Forge:setGroup(name: string)
	self.group = name
end

function Forge:vertex(p: Vector3, c: Color3, a: number?, u: number?): number
	local n = #self.P + 1
	self.P[n] = p
	self.C[n] = c
	self.A[n] = a or 1
	self.U[n] = u or 0
	self.G[n] = self.group
	return n
end

function Forge:tri(a: number, b: number, c: number)
	local F = self.F
	F[#F + 1] = a
	F[#F + 1] = b
	F[#F + 1] = c
end

-- Flat (faceted) triangle: three fresh vertices, so smooth normals give the face's own normal and the
-- facet reads crisp (crystals, cut stone). `inside` is any point behind the face; the winding is flipped
-- so the face looks away from it. colour(p) -> Color3, alpha; `lift` brightens this facet (0..1) so
-- neighbouring facets catch the light differently.
function Forge:flatTri(p1: Vector3, p2: Vector3, p3: Vector3, inside: Vector3, colour, lift: number?, u: number?)
	if (p2 - p1):Cross(p3 - p1):Dot((p1 + p2 + p3) / 3 - inside) < 0 then
		p2, p3 = p3, p2
	end
	local ids = {}
	for i, p in { p1, p2, p3 } do
		local c, a = colour(p)
		if lift and lift > 0 then
			c = c:Lerp(Color3.new(1, 1, 1), lift)
		end
		ids[i] = self:vertex(p, c, a, u)
	end
	self:tri(ids[1], ids[2], ids[3])
	return ids[1]
end

function Forge:flatQuad(p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3, inside: Vector3, colour, lift: number?, u: number?)
	self:flatTri(p1, p2, p3, inside, colour, lift, u)
	self:flatTri(p1, p3, p4, inside, colour, lift, u)
end

-- default colour function: plain white
local function white()
	return Color3.new(1, 1, 1), 1
end

-- Loft: rings along a spine. rings[i] = { c = Vector3 centre, w = half width, h = half height,
--   hb = half height below (default h), tw = twist (radians), up = Vector3?, u = parameter for colour/anim }
-- seg vertices round each ring. Ends with a radius above ~0 are closed with a fan. `shape(t, u)` can scale
-- the ring radius at angle t (1 = ellipse). colour(u, t, pos) -> Color3, alpha
function Forge:loft(rings, seg: number, colour, shape)
	colour = colour or white
	local first = #self.P + 1
	local n = #rings
	for i, r in rings do
		local prev = rings[math.max(1, i - 1)].c
		local nxt = rings[math.min(n, i + 1)].c
		local fwd = (nxt - prev)
		fwd = if fwd.Magnitude > 1e-6 then fwd.Unit else Vector3.xAxis
		local up0 = r.up or Vector3.yAxis
		local side = fwd:Cross(up0)
		side = if side.Magnitude > 1e-6 then side.Unit else Vector3.zAxis
		local up = side:Cross(fwd).Unit
		local u = r.u or (i - 1) / math.max(1, n - 1)
		for k = 0, seg - 1 do
			local t = k / seg * math.pi * 2 + (r.tw or 0)
			local s = if shape then shape(t, u) else 1
			local ct, st = math.cos(t), math.sin(t)
			local hh = if st >= 0 then r.h else (r.hb or r.h)
			local p = r.c + side * ct * r.w * s + up * st * hh * s
			local col, a = colour(u, t, p)
			self:vertex(p, col, a, u)
		end
	end
	for i = 0, n - 2 do
		for k = 0, seg - 1 do
			local a = first + i * seg + k
			local b = first + i * seg + (k + 1) % seg
			local c = a + seg
			local d = b + seg
			self:tri(a, c, b)
			self:tri(b, c, d)
		end
	end
	-- caps
	for _, endI in { 1, n } do
		local r = rings[endI]
		if math.max(r.w, r.h) > 1e-4 then
			local col, a = colour(r.u or (if endI == 1 then 0 else 1), 0, r.c)
			local ctr = self:vertex(r.c, col, a, r.u or (if endI == 1 then 0 else 1))
			local base = first + (endI - 1) * seg
			for k = 0, seg - 1 do
				local a1, b1 = base + k, base + (k + 1) % seg
				if endI == 1 then
					self:tri(ctr, a1, b1)
				else
					self:tri(ctr, b1, a1)
				end
			end
		end
	end
	return first, #self.P
end

-- Lathe: profile = { {r, y}, ... } from bottom to top, spun round the Y axis of `cf`.
function Forge:lathe(profile, seg: number, colour, cf: CFrame?, shape)
	colour = colour or white
	cf = cf or CFrame.identity
	local first = #self.P + 1
	local n = #profile
	for i, pr in profile do
		local u = (i - 1) / math.max(1, n - 1)
		for k = 0, seg - 1 do
			local t = k / seg * math.pi * 2
			local s = if shape then shape(t, u) else 1
			local p = cf * Vector3.new(math.cos(t) * pr[1] * s, pr[2], math.sin(t) * pr[1] * s)
			local col, a = colour(u, t, p)
			self:vertex(p, col, a, u)
		end
	end
	for i = 0, n - 2 do
		for k = 0, seg - 1 do
			local a = first + i * seg + k
			local b = first + i * seg + (k + 1) % seg
			self:tri(a, b, a + seg)
			self:tri(b, b + seg, a + seg)
		end
	end
	return first, #self.P
end

-- Sheet: surface(u, v) -> Vector3 on a nu x nv grid (u, v in 0..1). Two-sided sheets get a back face
-- with its own vertices, so each side shades correctly. colour(u, v, pos) -> Color3, alpha.
-- anim(u, v) gives the animation parameter stored on each vertex (default u).
function Forge:sheet(surface, nu: number, nv: number, colour, twoSided: boolean?, anim)
	colour = colour or white
	local first = #self.P + 1
	local function grid(flip)
		local base = #self.P + 1
		for j = 0, nv do
			for i = 0, nu do
				local u, v = i / nu, j / nv
				local p = surface(u, v)
				local col, a = colour(u, v, p)
				self:vertex(p, col, a, if anim then anim(u, v) else u)
			end
		end
		local row = nu + 1
		for j = 0, nv - 1 do
			for i = 0, nu - 1 do
				local a = base + j * row + i
				local b, c, d = a + 1, a + row, a + row + 1
				if flip then
					self:tri(a, b, c)
					self:tri(b, d, c)
				else
					self:tri(a, c, b)
					self:tri(b, c, d)
				end
			end
		end
	end
	grid(false)
	if twoSided then
		grid(true)
	end
	return first, #self.P
end

-- move/rotate vertices [from, to] by a CFrame (about the origin of the model)
function Forge:transform(cf: CFrame, from: number, to: number)
	for i = from, to do
		self.P[i] = cf * self.P[i]
	end
end

-- smooth per-vertex normals (area weighted), for the vertices of one group or all. A vertex with a set normal
-- (self.NC[i], e.g. foliage normals from a Blender model, see BlenderMesh) keeps it.
function Forge:normals(): { Vector3 }
	local N = table.create(#self.P, Vector3.zero)
	local NC = self.NC
	local P, F = self.P, self.F
	for i = 1, #F, 3 do
		local a, b, c = F[i], F[i + 1], F[i + 2]
		local n = (P[b] - P[a]):Cross(P[c] - P[a])
		N[a] += n
		N[b] += n
		N[c] += n
	end
	for i, n in N do
		N[i] = if NC and NC[i] then NC[i] elseif n.Magnitude > 1e-9 then n.Unit else Vector3.yAxis
	end
	return N
end

-- the bounding box centre, so a built part can be placed by its model origin
function Forge:bounds(group: string?): (Vector3, Vector3)
	local lo = Vector3.one * math.huge
	local hi = -lo
	for i, p in self.P do
		if not group or self.G[i] == group then
			lo = lo:Min(p)
			hi = hi:Max(p)
		end
	end
	return lo, hi
end

-- Build a MeshPart from the vertices of `group` (or all). Returns the part and a live handle:
--   live.rest[i] (model-space rest position), live.u[i], live.vid[i] (EditableMesh vertex id),
--   live.mesh (EditableMesh), live.offset (model origin -> part centre)
-- Place the part with part.CFrame = modelCFrame * CFrame.new(live.offset).
-- opts.static = true bakes the mesh into opaque content and destroys the EditableMesh (live.mesh is nil): the
-- client's EditableMesh memory budget is small, and a mesh that never changes needn't hold it (a moss collar,
-- wisteria, crystals). Only meshes whose vertices move every frame (koi) should stay editable.
-- budget telemetry: counts kept as attributes on this module's script, so a playtest can read how often the
-- client's EditableMesh budget made a build wait, skip, or stay editable (dev tools read them; nothing depends on it)
function Forge.note(key: string)
	local holder = script
	holder:SetAttribute(key, (holder:GetAttribute(key) or 0) + 1)
end

function Forge:build(group: string?, opts: any?)
	opts = opts or {}
	-- The client's EditableMesh budget fills for a moment while many meshes build at once (sets, monster dress,
	-- island trees); CreateEditableMesh then returns nil. Static meshes give their budget back as soon as they
	-- bake, so wait for room instead of failing (a nil here used to abort the whole Sanctum build: no art at all).
	local em = AssetService:CreateEditableMesh({})
	local waited = 0
	while not em and waited < 20 do
		Forge.note("MeshBudgetWaits")
		task.wait(0.2 + math.min(waited * 0.1, 0.8))
		waited += 1
		em = AssetService:CreateEditableMesh({})
	end
	if not em then
		Forge.budgetFailures = (Forge.budgetFailures or 0) + 1
		Forge.note("MeshBudgetSkips")
		warn("MeshForge: no EditableMesh budget after waiting; this mesh is skipped")
		local stub = Instance.new("Part")
		stub.Anchored, stub.CanCollide, stub.CanQuery, stub.CanTouch = true, false, false, false
		stub.Transparency = 1
		stub.Size = Vector3.one * 0.2
		return stub, { rest = {}, u = {}, vid = {}, nid = {}, normal = {}, mesh = nil, offset = Vector3.zero, stub = true }
	end
	local N = self:normals()
	local lo, hi = self:bounds(group)
	local centre = (lo + hi) / 2
	local map = {}
	local live = { rest = {}, u = {}, vid = {}, nid = {}, normal = {}, mesh = em, offset = centre }
	for i, p in self.P do
		if not group or self.G[i] == group then
			local v = em:AddVertex(p - centre)
			local c = em:AddColor(self.C[i], self.A[i])
			local n = em:AddNormal(N[i])
			map[i] = { v, c, n }
			local k = #live.rest + 1
			live.rest[k] = p - centre
			live.u[k] = self.U[i]
			live.vid[k] = v
			live.nid[k] = n
			live.normal[k] = N[i]
		end
	end
	local F = self.F
	for i = 1, #F, 3 do
		local a, b, c = map[F[i]], map[F[i + 1]], map[F[i + 2]]
		if a and b and c then
			local f = em:AddTriangle(a[1], b[1], c[1])
			em:SetFaceColors(f, { a[2], b[2], c[2] })
			em:SetFaceNormals(f, { a[3], b[3], c[3] })
		end
	end
	local content = Content.fromObject(em)
	if opts.fixed and not opts.static then
		-- a moving mesh (koi) still needs vertex access, but a full-size EditableMesh holds a big slice of the
		-- client's budget for the whole session (near the lake 14 koi left no room for any other mesh). A FixedSize
		-- copy keeps SetPosition and costs far less; vertex ids change, so map them back by rest position.
		local ok, res, baked = pcall(AssetService.CreateDataModelContentAsync, AssetService, content)
		local fixed = nil
		if ok and res == Enum.CreateContentResult.Success then
			-- give the full-size mesh's slot back first: when the budget is full the copy only fits once it is gone
			em:Destroy()
			content = baked
			live.mesh = nil
			for attempt = 1, 14 do -- the budget is busiest while an area's props load; it frees within seconds
				local okF, f = pcall(AssetService.CreateEditableMeshAsync, AssetService, baked, { FixedSize = true })
				if okF and f ~= nil then -- an EditableMesh is an Object, not an Instance, to typeof
					fixed = f
					break
				end
				task.wait(0.3 + 0.08 * attempt)
			end
			if not fixed then
				-- no room even for a small copy: the mesh stays baked and still (it no longer bends, but it draws)
				Forge.note("MeshFixedStill")
			end
		end
		if fixed then
			local function key(v: Vector3)
				return string.format("%d,%d,%d", math.round(v.X * 500), math.round(v.Y * 500), math.round(v.Z * 500))
			end
			local slots = {}
			for k, rp in live.rest do
				local kk = key(rp)
				slots[kk] = slots[kk] or {}
				table.insert(slots[kk], k)
			end
			local newVid, hit = table.create(#live.rest), 0
			for _, v in fixed:GetVertices() do
				local list = slots[key(fixed:GetPosition(v))]
				if list then
					for _, k in list do
						if not newVid[k] then
							newVid[k] = v
							hit += 1
							break
						end
					end
				end
			end
			if hit == #live.rest then
				em = fixed
				live.mesh = fixed
				live.vid = newVid
				live.nid = {}
				content = Content.fromObject(fixed)
				Forge.note("MeshFixedCopies")
			else
				fixed:Destroy()
				Forge.note("MeshFixedMisses")
			end
		end
	end
	if opts.static then
		-- the bake can fail for a moment when many meshes bake at once; an unbaked "static" mesh would keep its
		-- EditableMesh and eat the client's budget for the whole session, so retry before giving up
		for attempt = 1, 4 do
			local ok, res, baked = pcall(AssetService.CreateDataModelContentAsync, AssetService, content)
			if ok and res == Enum.CreateContentResult.Success then
				content = baked
				break
			end
			if attempt == 4 then
				Forge.bakeFailures = (Forge.bakeFailures or 0) + 1
				Forge.note("MeshBakeFails")
				warn("MeshForge: static bake failed, mesh stays editable:", if ok then res else baked)
			else
				task.wait(0.1 * attempt)
			end
		end
	end
	local part = AssetService:CreateMeshPartAsync(content, {
		CollisionFidelity = opts.collision or Enum.CollisionFidelity.Box,
	})
	if opts.static and content ~= nil and content.SourceType ~= Enum.ContentSourceType.Object then
		em:Destroy()
		live.mesh = nil
	end
	part.Anchored = true
	part.CanCollide = opts.canCollide or false
	part.CanTouch = false
	part.CanQuery = opts.canQuery or false
	part.CastShadow = if opts.shadow == nil then true else opts.shadow
	part.Material = opts.material or Enum.Material.SmoothPlastic
	part.Transparency = opts.transparency or 0
	part.Color = Color3.new(1, 1, 1) -- vertex colours carry the look
	return part, live
end

-- Compact JSON for tools/meshlab/meshview.py: positions in thousandths (integers), colours 0-255,
-- faces 0-based, groups as runs: { s = 1000, v = {x,y,z,...}, c = {r,g,b,a,...}, f = {...}, g = {{name, count}} }
-- Studio returns at most ~100k characters per call, so read long dumps in pieces (MeshLab does this).
function Forge:dump(): string
	local HttpService = game:GetService("HttpService")
	local v, c, f, g = {}, {}, {}, {}
	local function q(x)
		return math.floor(x * 1000 + 0.5)
	end
	local function b(x)
		return math.floor(math.clamp(x, 0, 1) * 255 + 0.5)
	end
	for i, p in self.P do
		v[#v + 1] = q(p.X)
		v[#v + 1] = q(p.Y)
		v[#v + 1] = q(p.Z)
		local col = self.C[i]
		c[#c + 1] = b(col.R)
		c[#c + 1] = b(col.G)
		c[#c + 1] = b(col.B)
		c[#c + 1] = b(self.A[i])
		local last = g[#g]
		if last and last[1] == self.G[i] then
			last[2] += 1
		else
			g[#g + 1] = { self.G[i], 1 }
		end
	end
	for _, i in self.F do
		f[#f + 1] = i - 1
	end
	return HttpService:JSONEncode({ s = 1000, v = v, c = c, f = f, g = g })
end

-- Packed dump (about a third of dump()): "MF1|cx,cy,cz|res|groups|verts|faces", base-64 digits.
-- Positions are 3 digits per axis relative to the centre at `res` studs per step (default 0.005: +-655
-- studs); colours one digit per channel (64 levels) plus alpha; faces 3 digits per index.
-- groups = "name:count,name:count" runs. Decoded by meshview.py.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function Forge:dumpPacked(res: number?): string
	res = res or 0.005
	local lo, hi = self:bounds()
	local c = (lo + hi) / 2
	local digit = {}
	for k = 0, 63 do
		digit[k] = B64:sub(k + 1, k + 1)
	end
	local function n3(v: number): string
		v = math.clamp(math.floor(v + 131072.5), 0, 262143)
		return digit[v // 4096] .. digit[(v // 64) % 64] .. digit[v % 64]
	end
	local function u3(v: number): string
		return digit[v // 4096] .. digit[(v // 64) % 64] .. digit[v % 64]
	end
	local function c1(x: number): string
		return digit[math.clamp(math.floor(x * 63 + 0.5), 0, 63)]
	end
	local vs = table.create(#self.P)
	for i, p in self.P do
		local d = (p - c) / res
		local col = self.C[i]
		vs[i] = n3(d.X) .. n3(d.Y) .. n3(d.Z) .. c1(col.R) .. c1(col.G) .. c1(col.B) .. c1(self.A[i])
	end
	local fs = table.create(#self.F)
	for k, idx in self.F do
		fs[k] = u3(idx - 1)
	end
	local runs = {}
	local last, count = nil, 0
	for i = 1, #self.P do
		local g = self.G[i]
		if g == last then
			count += 1
		else
			if last then
				table.insert(runs, last .. ":" .. count)
			end
			last, count = g, 1
		end
	end
	if last then
		table.insert(runs, last .. ":" .. count)
	end
	return string.format("MF1|%.3f,%.3f,%.3f|%g|%s|%s|%s", c.X, c.Y, c.Z, res, table.concat(runs, ","), table.concat(vs), table.concat(fs))
end

-- smooth helpers for recipes
function Forge.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Forge.smooth(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

-- piecewise-smooth curve through { {x, y}, ... } sorted by x (cosine eased between keys)
function Forge.curve(keys)
	return function(x: number): number
		if x <= keys[1][1] then
			return keys[1][2]
		end
		for i = 2, #keys do
			local k0, k1 = keys[i - 1], keys[i]
			if x <= k1[1] then
				local t = (x - k0[1]) / (k1[1] - k0[1])
				t = (1 - math.cos(t * math.pi)) / 2
				return k0[2] + (k1[2] - k0[2]) * t
			end
		end
		return keys[#keys][2]
	end
end

function Forge.mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

return Forge
