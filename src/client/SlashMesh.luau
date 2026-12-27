-- SlashMesh: sword smears and flying crescents built as real meshes at runtime (EditableMesh).
--
-- A smear is a ribbon of geometry that follows the blade through a cut: its leading edge sits on
-- the blade, the band runs from a little up the blade to just past the tip, and it thins and fades
-- toward the tail. It is textured with the slash_streak brush texture and lit as Neon, so bloom
-- picks it up. When the cut ends it wipes away from the tail and puffs outward a little.
--
-- A crescent is a pre-shaped arc (for finishers and abilities) that flies out from a point,
-- growing and fading.
--
-- Smears are pooled: a few MeshParts are made once, each with its own fixed-size EditableMesh whose
-- vertices are moved every frame (fixed-size meshes cost little of the device's editable-mesh
-- budget; growable ones cost a lot, so they only exist for a moment while each mesh is built).
-- Crescents are plain DataModel content, copied freely. If the device cannot make editable meshes,
-- `available()` is false and the caller keeps its beam-only look.
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FxTextures = require(script.Parent.FxTextures)

local SlashMesh = {}

local COLS = 28 -- samples along the cut
local ROWS = 3 -- inner edge, middle, outer edge
local BOUND = 14 -- half size of the fixed bounding box (studs): keeps MeshSize constant
local POOL = 14 -- each cut uses two: the bright smear and its ink rim
local INK = Color3.fromRGB(16, 10, 24)

type Smear = {
	em: EditableMesh,
	mp: MeshPart,
	verts: { { { { number } } } }, -- [side][col][row] -> vertex ids (a corner can be split in two)
	colors: { { { number } } }, -- [col][row] -> colour ids
	busy: boolean,
}

local pool: { Smear } = {}
local ready = false
local folder: Folder? = nil
local crescentTemplates: { [string]: MeshPart } = {}

-- Where a grid corner sits while the mesh is being built: every corner gets its own spot, so the
-- corners can be found again after the mesh is converted (ids are not kept by the conversion).
local SPOT = 0.3
local function spot(side: number, c: number, r: number): Vector3
	return Vector3.new(c * SPOT, r * SPOT, side * SPOT)
end

-- Builds the ribbon grid (both faces) as a plain editable mesh, positioned at the decode spots.
local function buildGrid(shape: ((side: number, c: number, r: number) -> Vector3)?, alpha: ((c: number, r: number) -> number)?)
	local em = AssetService:CreateEditableMesh()
	local verts = {}
	for side = 1, 2 do
		verts[side] = {}
		for c = 1, COLS do
			verts[side][c] = {}
			for r = 1, ROWS do
				local p = if shape then shape(side, c, r) else spot(side, c, r)
				verts[side][c][r] = em:AddVertex(p)
			end
		end
	end
	local uvs, colors = {}, {}
	for c = 1, COLS do
		uvs[c], colors[c] = {}, {}
		for r = 1, ROWS do
			-- u runs along the cut (tail 0 -> head 1), v across it (inner 0 -> outer 1)
			uvs[c][r] = em:AddUV(Vector2.new((c - 1) / (COLS - 1), (r - 1) / (ROWS - 1)))
			colors[c][r] = em:AddColor(Color3.new(1, 1, 1), if alpha then alpha(c, r) else 0)
		end
	end
	local function tri(a, b, d, ua, ub, ud, ca, cb, cd)
		local f = em:AddTriangle(a, b, d)
		em:SetFaceUVs(f, { ua, ub, ud })
		em:SetFaceColors(f, { ca, cb, cd })
	end
	for c = 1, COLS - 1 do
		for r = 1, ROWS - 1 do
			local ua, ub, uc, ud = uvs[c][r], uvs[c + 1][r], uvs[c + 1][r + 1], uvs[c][r + 1]
			local ka, kb, kc, kd = colors[c][r], colors[c + 1][r], colors[c + 1][r + 1], colors[c][r + 1]
			-- both faces, each with its own vertices, so it reads from either side
			local V = verts[1]
			tri(V[c][r], V[c + 1][r], V[c + 1][r + 1], ua, ub, uc, ka, kb, kc)
			tri(V[c][r], V[c + 1][r + 1], V[c][r + 1], ua, uc, ud, ka, kc, kd)
			V = verts[2]
			tri(V[c][r], V[c + 1][r + 1], V[c + 1][r], ua, uc, ub, ka, kc, kb)
			tri(V[c][r], V[c][r + 1], V[c + 1][r + 1], ua, ud, uc, ka, kd, kc)
		end
	end
	return em
end

local function styleFx(mp: MeshPart)
	mp.Anchored = true
	mp.CanCollide = false
	mp.CanQuery = false
	mp.CanTouch = false
	mp.CastShadow = false
	mp.Material = Enum.Material.Neon
	-- smear_edge: streaked body, hot white leading edge, then a narrow dark rim so the cut still
	-- reads against bright sky and pale ground (v = 1, the outer edge, is the rim)
	mp.TextureID = (FxTextures.uri("smear_edge"))
	mp.Transparency = 0.02
end

-- A smear mesh. Editable meshes are expensive while their size can change and cheap once fixed, so
-- the grid is built once, frozen into DataModel content and reopened as a fixed-size editable mesh:
-- the vertices still move freely, the mesh just can't gain or lose any.
local warned = false -- the budget is often full for a few seconds at start: say so once, then retry quietly
local function buildOne(): Smear?
	local ok, result = pcall(function()
		local em = buildGrid()
		-- a degenerate triangle at the corners of a fixed box: the mesh's size never changes, so
		-- vertex positions are plain studs in the part's space
		local b1 = em:AddVertex(Vector3.new(-BOUND, -BOUND, -BOUND))
		local b2 = em:AddVertex(Vector3.new(BOUND, BOUND, BOUND))
		local b3 = em:AddVertex(Vector3.new(BOUND, BOUND, BOUND))
		em:AddTriangle(b1, b2, b3)
		local res, content = AssetService:CreateDataModelContentAsync(Content.fromObject(em))
		em:Destroy()
		assert(res == Enum.CreateContentResult.Success, "content: " .. tostring(res))
		local fixed = AssetService:CreateEditableMeshAsync(content, { FixedSize = true })
		-- find every grid corner again by where it was built
		local verts, colors = {}, {}
		for side = 1, 2 do
			verts[side] = {}
			for c = 1, COLS do
				verts[side][c] = {}
				for r = 1, ROWS do
					verts[side][c][r] = {}
				end
			end
		end
		for c = 1, COLS do
			colors[c] = {}
			for r = 1, ROWS do
				colors[c][r] = {}
			end
		end
		local found = 0
		for _, v in fixed:GetVertices() do
			local p = fixed:GetPosition(v)
			if math.abs(p.X) < BOUND - 0.5 then
				local c = math.round(p.X / SPOT)
				local r = math.round(p.Y / SPOT)
				local side = math.round(p.Z / SPOT)
				local list = verts[side] and verts[side][c] and verts[side][c][r]
				if list then
					table.insert(list, v)
					found += 1
					for _, col in fixed:GetVertexColors(v) do
						if not table.find(colors[c][r], col) then
							table.insert(colors[c][r], col)
						end
					end
					fixed:SetPosition(v, Vector3.zero)
				end
			end
		end
		assert(found >= COLS * ROWS * 2, "lost corners: " .. found)
		local mp = AssetService:CreateMeshPartAsync(Content.fromObject(fixed))
		mp.Name = "Smear"
		styleFx(mp)
		mp.Size = mp.MeshSize
		return { em = fixed, mp = mp, verts = verts, colors = colors, busy = false }
	end)
	if ok then
		return result
	end
	if not warned then
		warned = true
		warn("[SlashMesh] editable meshes unavailable (will retry): " .. tostring(result))
	end
	return nil
end

-- A crescent never changes shape once made, so it is plain DataModel content: copies cost nothing
-- against the editable-mesh budget. The arc lies in the XY plane, its middle along +Y, radius 1,
-- horns swept back (+Z) so it reads as flying forward.
local CRESCENT_ARC = 150
local function buildCrescent(thick: number, innerA: number): MeshPart?
	local ok, result = pcall(function()
		local function at(_, c: number, r: number): Vector3
			local u = (c - 1) / (COLS - 1)
			local v = (r - 1) / (ROWS - 1)
			local th = math.rad((u - 0.5) * CRESCENT_ARC)
			local dir = Vector3.new(math.sin(th), math.cos(th), 0)
			local sweep = (1 - math.cos(th)) * 0.55
			local w = math.sin(math.pi * u) ^ 0.6 * thick
			local rad = 1 - w * (1 - v)
			return dir * rad + Vector3.new(0, 0, sweep * (0.75 + 0.25 * v))
		end
		local function alpha(c: number, r: number): number
			local u = (c - 1) / (COLS - 1)
			local a = math.clamp(math.sin(math.pi * u) * 1.8, 0, 1)
			local rowA = ({ innerA, 0.6 + 0.4 * innerA, 1 })[r]
			return a * rowA
		end
		local em = buildGrid(at, alpha)
		-- a box around the arc's centre, so the part's origin is the centre of the arc
		local b1 = em:AddVertex(Vector3.new(-1.2, -1.2, -1.2))
		local b2 = em:AddVertex(Vector3.new(1.2, 1.2, 1.2))
		local b3 = em:AddVertex(Vector3.new(1.2, 1.2, 1.2))
		em:AddTriangle(b1, b2, b3)
		local res, content = AssetService:CreateDataModelContentAsync(Content.fromObject(em))
		em:Destroy()
		assert(res == Enum.CreateContentResult.Success, "content: " .. tostring(res))
		local mp = AssetService:CreateMeshPartAsync(content)
		mp.Name = "Crescent"
		styleFx(mp)
		return mp
	end)
	if ok then
		return result
	end
	if not warned then
		warned = true
		warn("[SlashMesh] crescent mesh failed (will retry): " .. tostring(result))
	end
	return nil
end

function SlashMesh.init()
	task.spawn(function()
		local f = Instance.new("Folder")
		f.Name = "SlashMeshes"
		f.Parent = Workspace
		folder = f
		-- the client's editable-mesh budget can be full while the world loads: keep trying for two minutes
		for _ = 1, 40 do
			crescentTemplates.glow = crescentTemplates.glow or buildCrescent(0.45, 0.45)
			crescentTemplates.core = crescentTemplates.core or buildCrescent(0.18, 0.8)
			while #pool < POOL do
				local s = buildOne()
				if not s then
					break
				end
				s.mp.Parent = nil
				table.insert(pool, s)
			end
			ready = #pool > 0
			if #pool >= POOL and crescentTemplates.glow and crescentTemplates.core then
				break
			end
			task.wait(3)
		end
	end)
end

function SlashMesh.available(): boolean
	return ready
end

local function take(): Smear?
	for _, s in pool do
		if not s.busy then
			s.busy = true
			return s
		end
	end
	return nil
end

local function release(s: Smear)
	s.mp.Parent = nil
	s.busy = false
end

local function setAlpha(s: Smear, c: number, r: number, a: number)
	for _, col in s.colors[c][r] do
		s.em:SetColorAlpha(col, a)
	end
end

local function hide(s: Smear)
	for c = 1, COLS do
		for r = 1, ROWS do
			setAlpha(s, c, r, 0)
		end
	end
end

-- write one column: inner and outer points (part space) and an alpha for the column
local function setColumn(s: Smear, c: number, inner: Vector3, outer: Vector3, normal: Vector3, alpha: number)
	local em = s.em
	-- only a slight bulge: the normal can flip between columns where the path curls, which folds the band
	local mid = inner:Lerp(outer, 0.5) + normal * (outer - inner).Magnitude * 0.015
	local off = normal * 0.004
	local pts = { inner, mid, outer }
	for r = 1, ROWS do
		for _, v in s.verts[1][c][r] do
			em:SetPosition(v, pts[r] + off)
		end
		for _, v in s.verts[2][c][r] do
			em:SetPosition(v, pts[r] - off)
		end
	end
	-- the outer edge carries the light; the inner edge melts away
	setAlpha(s, c, 1, alpha * 0.04)
	setAlpha(s, c, 2, alpha * 0.8)
	setAlpha(s, c, 3, alpha)
end

---------------------------------------------------------------------------------------------------
-- Smears that follow a blade
type Trail = {
	s: Smear,
	tip: Attachment,
	base: Attachment,
	origin: CFrame,
	hist: { { i: Vector3, o: Vector3 } },
	reach: number,
	inner: number,
	ending: number?,
	life: number,
	ink: Trail?,
}
local live: { [any]: Trail } = {}

-- resample the history (oldest first) into COLS columns spread evenly along the path of the tip
local function layout(t: Trail, fadeK: number)
	local h = t.hist
	local n = #h
	if n < 2 then
		return
	end
	local lens = { 0 }
	for k = 2, n do
		lens[k] = lens[k - 1] + (h[k].o - h[k - 1].o).Magnitude
	end
	local total = math.max(lens[n], 1e-3)
	local seg = 1
	for c = 1, COLS do
		local u = (c - 1) / (COLS - 1)
		local d = u * total
		while seg < n - 1 and lens[seg + 1] < d do
			seg += 1
		end
		local span = math.max(lens[seg + 1] - lens[seg], 1e-4)
		local a = math.clamp((d - lens[seg]) / span, 0, 1)
		local i = h[seg].i:Lerp(h[seg + 1].i, a)
		local o = h[seg].o:Lerp(h[seg + 1].o, a)
		-- the band is widest just behind the head and thins to nothing at the tail
		local w = math.sin(math.pi * 0.5 * math.clamp(u / 0.85, 0, 1)) ^ 1.3
		if u > 0.85 then
			w *= 1 - (u - 0.85) / 0.15 * 0.35
		end
		-- the wipe: when the cut is over, the tail eats the band toward the head
		local wipe = math.clamp((u - fadeK * 1.25) * 5 + 1, 0, 1)
		local width = w * wipe
		local inner = o:Lerp(i, width)
		-- the fading smear drifts outward like a puff of air
		local out = (o - i)
		out = if out.Magnitude > 1e-3 then out.Unit else Vector3.zero
		local push = out * fadeK * 0.35
		local tangent = (h[math.min(n, seg + 1)].o - h[seg].o)
		local normal = if tangent.Magnitude > 1e-4 then tangent:Cross(o - i) else Vector3.yAxis
		normal = if normal.Magnitude > 1e-4 then normal.Unit else Vector3.yAxis
		local alpha = (0.25 + 0.75 * u) * (1 - fadeK ^ 1.5) * (if width > 0.02 then 1 else 0)
		setColumn(t.s, c, inner + push, o + push, normal, alpha)
	end
end

local function sampleTrail(t: Trail)
	if not t.tip.Parent or not t.base.Parent then
		return
	end
	local b, p = t.base.WorldPosition, t.tip.WorldPosition
	local along = p - b
	local o = b + along * t.reach
	local i = b + along * t.inner
	local last = t.hist[#t.hist]
	local lo = t.origin:PointToObjectSpace(o)
	if last and (lo - last.o).Magnitude < 0.05 then
		return
	end
	table.insert(t.hist, { i = t.origin:PointToObjectSpace(i), o = lo })
	if #t.hist > 40 then
		table.remove(t.hist, 1)
	end
end

-- start a smear for `key` (usually the character) along the blade between base and tip attachments
function SlashMesh.start(key: any, tip: Attachment, base: Attachment, color: Color3, scale: number?)
	-- a smear still running for this key fades on its own, under a key of its own
	local old = live[key]
	if old then
		live[key] = nil
		old.ending = old.ending or os.clock()
		live[old] = old
		if old.ink then
			old.ink.ending = old.ink.ending or os.clock()
		end
	end
	if not ready then
		return false
	end
	local s = take()
	if not s then
		return false
	end
	hide(s)
	local origin = CFrame.new(base.WorldPosition)
	s.mp.CFrame = origin
	s.mp.Material = Enum.Material.Neon
	s.mp.Transparency = 0.02
	s.mp.Color = Color3.new(1, 1, 1):Lerp(color, 0.35)
	s.mp.Parent = folder
	local sc = scale or 1
	local t: Trail = {
		s = s, tip = tip, base = base, origin = origin, hist = {},
		-- a narrow crescent near the tip: a wide body overlaps itself into flat sheets where the swing curls
		reach = 1 + 0.18 * sc, inner = 1 - 0.5 * sc, life = 0.2,
	}
	live[key] = t
	sampleTrail(t)
	-- the ink rim: a thin, near-black band riding just outside the bright edge, like the dry edge of
	-- a brush stroke. It outlasts the glow a little, so each cut leaves a dark afterimage that sits
	-- the white into the scene instead of floating on it.
	local s2 = take()
	if s2 then
		hide(s2)
		s2.mp.CFrame = origin
		s2.mp.Material = Enum.Material.SmoothPlastic
		s2.mp.Color = INK
		s2.mp.Transparency = 0.1
		s2.mp.Parent = folder
		local ink: Trail = {
			s = s2, tip = tip, base = base, origin = origin, hist = {},
			reach = t.reach + 0.1 * sc, inner = t.reach - 0.04 * sc, life = 0.3,
		}
		t.ink = ink
		live[ink] = ink
		sampleTrail(ink)
	end
	return true
end

-- end the smear for `key`: it wipes away from the tail and is returned to the pool
function SlashMesh.stop(key: any)
	local t = live[key]
	if t and not t.ending then
		t.ending = os.clock()
		if t.ink and not t.ink.ending then
			t.ink.ending = os.clock()
		end
	end
end

RunService.RenderStepped:Connect(function()
	for key, t in live do
		if t.ending then
			local k = math.clamp((os.clock() - t.ending) / t.life, 0, 1)
			layout(t, k)
			if k >= 1 then
				live[key] = nil
				release(t.s)
			end
		elseif not t.tip.Parent or not t.base.Parent then
			-- whatever drew it is gone (a monster that died mid-swing): let the smear wipe away
			t.ending = os.clock()
		else
			sampleTrail(t)
			layout(t, 0)
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- Flying crescents
-- cf: centre of the arc, its look vector the direction it flies, its up vector the arc's middle.
-- radius in studs, travel in studs over dur seconds. Two layers: a wide coloured glow and a thin
-- white-hot core riding just ahead of it; both grow as they fly and fade out.
function SlashMesh.crescent(cf: CFrame, radius: number, color: Color3, dur: number, travel: number)
	local glow, core = crescentTemplates.glow, crescentTemplates.core
	if not (glow and core and folder) then
		return false
	end
	local layers = {
		{ part = glow:Clone(), color = Color3.new(1, 1, 1):Lerp(color, 0.75), r = radius, lead = 0, life = dur },
		{ part = core:Clone(), color = Color3.new(1, 1, 1), r = radius * 1.02, lead = 0.06, life = dur * 0.8 },
		-- a dark ink copy just behind and a touch larger: a crisp black edge round the light
		{ part = glow:Clone(), color = INK, r = radius * 1.06, lead = -0.08, life = dur * 1.1, ink = true },
	}
	for _, l in layers do
		l.part.Color = l.color
		if l.ink then
			l.part.Material = Enum.Material.SmoothPlastic
		end
		l.part.Parent = folder
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local age = os.clock() - t0
		local alive = false
		for _, l in layers do
			local k = math.clamp(age / l.life, 0, 1)
			local e = 1 - (1 - k) ^ 2.5
			local grow = l.r * (0.7 + 0.5 * e)
			local m = l.part
			-- the template is a unit arc: scale it by the part's size against the mesh's own size
			m.Size = m.MeshSize * grow
			m.CFrame = cf * CFrame.new(0, 0, -travel * e - l.lead)
			m.Transparency = if l.ink then 0.3 + 0.7 * k ^ 1.2 else 0.02 + 0.98 * k ^ 1.4
			if k < 1 then
				alive = true
			end
		end
		if not alive then
			conn:Disconnect()
			for _, l in layers do
				l.part:Destroy()
			end
		end
	end)
	return true
end

return SlashMesh
