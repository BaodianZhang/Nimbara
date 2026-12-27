-- Slash3D (client): the sword's cut as real 3D volume (task 013; user: "STOP MAKING EVERYTHING FOR SWORD VFX 2D").
--
-- The look is Codex's (SpiritCuts.cut): three silk bands laid along the blade, each a fraction of the blade, each
-- living a set time behind the moving edge, coloured from that sword's palette. Codex drew them as Trails, flat
-- camera-facing ribbons. Here each band is a closed volume swept along the blade's real path:
--
--   * every frame the blade's base and tip (the weapon's Trail attachments) are sampled into a timed history;
--   * a band is the stretch of that history younger than its life, so its length behind the blade is Codex's
--     trail Lifetime, and its width along the blade is Codex's attachment fractions;
--   * across the band the cross-section is a lens: thin at both edges, thickest a little toward the cutting edge,
--     swept back against the motion, so it has a top and an underside and catches light like an object;
--   * band 1 (Codex's LightEmission 0) is lit SmoothPlastic, shaded by the scene; band 2 (0.52) is ForceField,
--     which glows at grazing angles and so shows the volume's rim; band 3 (0.91) is the white-hot Neon edge;
--   * a light rides the head of the cut in the sword's colour, so the swing lights the ground and the enemy.
--
-- Meshes are pooled fixed-size EditableMeshes (cheap against the device budget once frozen), like SlashMesh.
-- `available()` is false when they cannot be made; the caller then keeps the older looks.

local AnimeSlash = require(script.Parent.AnimeSlash)
local Poses = require(script.Parent.Poses)
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Slash3D = {}

local C = Color3.fromRGB
-- Codex's palettes (SpiritCuts): deep, body, hot, accent
local PALETTES = {
	StoneBlade = { C(19, 40, 65), C(94, 206, 217), C(245, 255, 250), C(255, 205, 125) },
	GlimmerBlade = { C(19, 34, 78), C(43, 238, 210), C(219, 255, 255), C(147, 177, 255) },
	ThornCleaver = { C(21, 46, 37), C(142, 215, 76), C(255, 246, 169), C(255, 97, 98) },
	StormBlade = { C(39, 32, 104), C(105, 149, 255), C(235, 252, 255), C(245, 196, 91) },
	Voidrend = { C(10, 6, 27), C(122, 84, 241), C(245, 207, 255), C(250, 74, 156) },
}
local WHITE = { C(70, 80, 100), C(214, 226, 240), C(255, 255, 255), C(255, 236, 200) }
Slash3D.PALETTES = PALETTES

-- Codex's three silks: blade fractions lo..hi, life (s), head transparency, glow; ours adds lens thickness
-- (as a share of the band's width) and the material that stands for the glow
local BANDS = {
	{ lo = 0.13, hi = 0.98, life = 0.17, alpha = 0.88, thick = 0.07, material = Enum.Material.SmoothPlastic },
	{ lo = 0.47, hi = 1.015, life = 0.13, alpha = 0.62, thick = 0.1, material = Enum.Material.ForceField },
	{ lo = 0.94, hi = 1.02, life = 0.1, alpha = 0.2, thick = 0.5, material = Enum.Material.Neon },
	-- rev 2 (preview: "no fine detail"): two brush hairs, thin Neon strands that trail off the blade at their own
	-- lengths, so the cut has the stringy edge of an ink stroke instead of one smooth slab
	-- (rev 4, 2026-12-25: the brush hairs went; the anime brush ring from AnimeSlash carries the detail now and the
	-- shells sit behind it as a faint volume)
}
-- per sword, Codex stretches every life: Thorn's silk lingers, Storm's snaps
local LIFE = { ThornCleaver = 1.25, StormBlade = 0.76 }

local COLS = 30 -- samples along the cut (rev 2: 22 left visible kinks on a long arc)
local V = 6 -- points across the top of the lens, edges included
local RING = 2 * (V - 1) -- the lens's closed cross-section
local BOUND = 16
local POOL = 20 -- four cuts at once, five bands each
local SPOT = 0.3
local STEP = math.rad(8) -- the most the blade turns between two laid samples

type Shell = {
	em: EditableMesh,
	mp: MeshPart,
	ids: { number }, -- every vertex id, flattened
	slot: { number }, -- for each id, its (c, k) slot: (c - 1) * RING + k + 1
	cols: { number }, -- every colour id, flattened
	colSlot: { number },
	busy: boolean,
}
local pool: { Shell } = {}
local ready = false
local folder: Folder? = nil

local function vAt(k: number): (number, number)
	-- ring slot k (0-based) -> across-the-band v (0 inner .. 1 outer) and side (+1 top, -1 underside)
	if k <= V - 1 then
		return k / (V - 1), 1
	end
	return (RING - k) / (V - 1), -1
end

local warned = false
local function build(): Shell?
	local ok, res = pcall(function()
		local em = AssetService:CreateEditableMesh()
		local vid, cid = {}, {}
		for c = 1, COLS do
			vid[c], cid[c] = {}, {}
			for k = 0, RING - 1 do
				vid[c][k] = em:AddVertex(Vector3.new(c * SPOT, k * SPOT, 0))
				cid[c][k] = em:AddColor(Color3.new(1, 1, 1), 0)
			end
		end
		for c = 1, COLS - 1 do
			for k = 0, RING - 1 do
				local k2 = (k + 1) % RING
				local a, b, d, e = vid[c][k], vid[c + 1][k], vid[c + 1][k2], vid[c][k2]
				local f1 = em:AddTriangle(a, b, d)
				em:SetFaceColors(f1, { cid[c][k], cid[c + 1][k], cid[c + 1][k2] })
				local f2 = em:AddTriangle(a, d, e)
				em:SetFaceColors(f2, { cid[c][k], cid[c + 1][k2], cid[c][k2] })
			end
		end
		-- a degenerate triangle at the corners of a fixed box keeps the mesh's size, so positions are plain studs
		local b1 = em:AddVertex(Vector3.new(-BOUND, -BOUND, -BOUND))
		local b2 = em:AddVertex(Vector3.new(BOUND, BOUND, BOUND))
		local b3 = em:AddVertex(Vector3.new(BOUND, BOUND, BOUND))
		em:AddTriangle(b1, b2, b3)
		local result, content = AssetService:CreateDataModelContentAsync(Content.fromObject(em))
		em:Destroy()
		assert(result == Enum.CreateContentResult.Success, "content: " .. tostring(result))
		local fixed = AssetService:CreateEditableMeshAsync(content, { FixedSize = true })
		local ids, slot, cols, colSlot = {}, {}, {}, {}
		local seenCol = {}
		for _, v in fixed:GetVertices() do
			local p = fixed:GetPosition(v)
			if math.abs(p.X) < BOUND - 0.5 then
				local c = math.round(p.X / SPOT)
				local k = math.round(p.Y / SPOT)
				if c >= 1 and c <= COLS and k >= 0 and k < RING then
					local s = (c - 1) * RING + k + 1
					table.insert(ids, v)
					table.insert(slot, s)
					for _, col in fixed:GetVertexColors(v) do
						if not seenCol[col] then
							seenCol[col] = true
							table.insert(cols, col)
							table.insert(colSlot, s)
						end
					end
				end
			end
		end
		assert(#ids >= COLS * RING, "lost vertices: " .. #ids)
		-- normals follow the shape as it moves (auto-computed), so the lens shades as a solid
		pcall(function()
			fixed:BatchSetValues(fixed:GetNormals(), nil)
		end)
		local zero = table.create(#ids, Vector3.zero)
		fixed:BatchSetValues(ids, zero)
		local mp = AssetService:CreateMeshPartAsync(Content.fromObject(fixed))
		mp.Name = "Slash3D"
		mp.Anchored = true
		mp.CanCollide = false
		mp.CanQuery = false
		mp.CanTouch = false
		mp.CastShadow = false
		mp.Size = mp.MeshSize
		return { em = fixed, mp = mp, ids = ids, slot = slot, cols = cols, colSlot = colSlot, busy = false }
	end)
	if ok then
		return res
	end
	if not warned then -- once: the pool keeps retrying quietly
		warned = true
		warn("[Slash3D] editable meshes unavailable (will retry): " .. tostring(res))
	end
	return nil
end

function Slash3D.init()
	AnimeSlash.init()
	task.spawn(function()
		local f = Instance.new("Folder")
		f.Name = "Slash3D"
		f.Parent = Workspace
		folder = f
		-- (the client's EditableMesh budget can be full for a while at start, while the island's trees and plants
		-- are baked: keep trying every few seconds rather than going without slashes for the whole session)
		for _ = 1, 40 do
			while #pool < POOL do
				local s = build()
				if not s then
					break
				end
				table.insert(pool, s)
				task.wait()
			end
			ready = #pool >= 3
			if #pool >= POOL then
				break
			end
			task.wait(3)
		end
	end)
end

function Slash3D.available(): boolean
	return ready
end

local function take(): Shell?
	for _, s in pool do
		if not s.busy then
			s.busy = true
			return s
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------
type Sample = { t: number, b: Vector3, p: Vector3 } -- blade base and tip, in the cut's own space
type Cut = {
	key: any,
	tip: Attachment,
	base: Attachment,
	origin: CFrame,
	hist: { Sample },
	shells: { { s: Shell, band: any, life: number, colors: { Color3 } } },
	pal: { Color3 },
	ended: number?,
	light: PointLight?,
	lamp: BasePart?,
	scale: number,
	weapon: Instance?,
}
local live: { [any]: Cut } = {}

-- colours across the lens for band i: Codex's ColorSequences laid from the band's head edge inward
local function bandColor(i: number, pal, v: number): Color3
	-- Codex: band 1 p2 -> p1 -> p1, band 2 p3 -> p2 -> p1, band 3 p3 -> p4 -> p2 (head .. tail); across the lens we
	-- use the same ramp from the outer (cutting) edge to the inner edge, which reads as light pouring off the edge
	-- rev 3 (preview: white swamped the colour): white lives only on the cutting edge; the body stays in the
	-- sword's colour deep into the lens, the hairs carry the accent
	local a, b, c
	if i == 1 then
		a, b, c = pal[2], pal[2]:Lerp(pal[1], 0.45), pal[1]
	elseif i == 2 then
		a, b, c = pal[3]:Lerp(pal[2], 0.5), pal[2], pal[1]
	elseif i == 3 then
		a, b, c = pal[3], pal[2], pal[2]:Lerp(pal[1], 0.4)
	else
		a, b, c = pal[2]:Lerp(pal[4], 0.55), pal[2], pal[1]
	end
	local x = 1 - v
	if x < 0.63 then
		return a:Lerp(b, x / 0.63)
	end
	return b:Lerp(c, (x - 0.63) / 0.37)
end

local function paint(sh, i: number, pal)
	local em = sh.s.em
	local list = table.create(#sh.s.cols)
	for n, s in sh.s.colSlot do
		local k = (s - 1) % RING
		local v = vAt(k)
		list[n] = bandColor(i, pal, v)
	end
	em:BatchSetValues(sh.s.cols, list)
end

local function sample(cut: Cut, now: number)
	if not cut.tip.Parent or not cut.base.Parent then
		return
	end
	local b = cut.origin:PointToObjectSpace(cut.base.WorldPosition)
	local p = cut.origin:PointToObjectSpace(cut.tip.WorldPosition)
	local last = cut.hist[#cut.hist]
	if last and (p - last.p).Magnitude < 0.04 and (b - last.b).Magnitude < 0.04 then
		last.t = now -- a held blade: the head stays fresh but nothing new is laid
		return
	end
	-- a sword crosses up to 6 studs in one frame (recorded: 43 ms from the right shoulder to the left hip), so the
	-- samples between frames are laid on the arc the blade really swept: its direction turns about the base in
	-- steps of at most STEP, its base and length move linearly
	if last then
		local d0, d1 = last.p - last.b, p - b
		local l0, l1 = d0.Magnitude, d1.Magnitude
		if l0 > 1e-3 and l1 > 1e-3 then
			local u0, u1 = d0 / l0, d1 / l1
			local ang = math.acos(math.clamp(u0:Dot(u1), -1, 1))
			local steps = math.min(12, math.floor(ang / STEP))
			if steps >= 1 then
				local axis = u0:Cross(u1)
				if axis.Magnitude < 1e-4 then
					-- (half a turn: any axis across the blade)
					axis = u0:Cross(Vector3.yAxis)
					if axis.Magnitude < 1e-4 then
						axis = u0:Cross(Vector3.xAxis)
					end
				end
				axis = axis.Unit
				for k = 1, steps do
					local f = k / (steps + 1)
					local dir = CFrame.fromAxisAngle(axis, ang * f):VectorToWorldSpace(u0)
					local bb = last.b:Lerp(b, f)
					table.insert(cut.hist, { t = last.t + (now - last.t) * f, b = bb, p = bb + dir * (l0 + (l1 - l0) * f) })
				end
			end
		end
	end
	table.insert(cut.hist, { t = now, b = b, p = p })
	while #cut.hist > 96 do
		table.remove(cut.hist, 1)
	end
end

local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)
end

-- lay one band over the history: columns spread evenly over the time the band lives
local positions = table.create(COLS * RING)
local alphas = table.create(COLS * RING)
local function layout(cut: Cut, sh, now: number)
	local h = cut.hist
	local n = #h
	local band = sh.band
	local life = sh.life
	local em = sh.s.em
	local headT = if cut.ended then cut.ended else now
	local drain = if cut.ended then now - cut.ended else 0
	if n < 2 then
		return false
	end
	-- the band covers ages [drain, life]: the head drains away once the blade stops
	local any = false
	local prevN: Vector3? = nil
	local seg = 1
	for c = 1, COLS do
		-- c = 1 the tail (oldest), c = COLS the head
		local u = (c - 1) / (COLS - 1)
		local age = life * (1 - u)
		local tWant = headT - age
		local visible = age >= drain and tWant >= h[1].t - 1e-3
		-- find the history samples around tWant (columns run oldest to newest, so walk forward)
		while seg < n - 1 and h[seg + 1].t < tWant do
			seg += 1
		end
		local s0, s1 = h[seg], h[math.min(n, seg + 1)]
		local span = s1.t - s0.t
		local a = if span > 1e-5 then math.clamp((tWant - s0.t) / span, 0, 1) else 1
		-- rev 2: a Catmull-Rom curve through the samples, not straight lines between them (the kinks)
		local sm, s2 = h[math.max(1, seg - 1)], h[math.min(n, seg + 2)]
		local b = catmull(sm.b, s0.b, s1.b, s2.b, a)
		local p = catmull(sm.p, s0.p, s1.p, s2.p, a)
		local along = p - b
		local inner = b + along * band.lo
		local outer = b + along * band.hi
		-- motion direction here (toward the head)
		local q0, q1 = h[math.max(1, seg - 1)], h[math.min(n, seg + 2)]
		local tan = (q1.b:Lerp(q1.p, band.hi) - q0.b:Lerp(q0.p, band.hi))
		tan = if tan.Magnitude > 1e-4 then tan.Unit else Vector3.yAxis
		local width = outer - inner
		local wLen = width.Magnitude
		local nrm = tan:Cross(width)
		nrm = if nrm.Magnitude > 1e-5 then nrm.Unit else (prevN or Vector3.zAxis)
		if prevN and nrm:Dot(prevN) < 0 then
			nrm = -nrm -- keep the lens's top on one side where the path curls
		end
		prevN = nrm
		-- Codex's width curve over the band's life: 1 at the head, 0.81 midway, 0 at the tail
		local wk = if u > 0.55 then 1 - (1 - u) / 0.45 * 0.19 else 0.81 * (u / 0.55)
		-- rev 2: the anime crescent, a needle tail swelling to a round head (thickness only; the band keeps its width)
		local swell = math.sin(math.pi * 0.5 * math.clamp(u / 0.8, 0, 1)) ^ 1.6
		if u > 0.94 then
			swell *= 1 - (u - 0.94) / 0.06 * 0.45
		end
		local thick = band.thick * wLen * swell * cut.scale
		-- Codex's transparency over the life: head alpha, +0.13 by a third, gone at the tail
		local tr
		if u > 0.66 then
			tr = band.alpha + 0.13 * (1 - u) / 0.34
		else
			tr = band.alpha + 0.13 + (1 - band.alpha - 0.13) * (1 - u / 0.66)
		end
		local alpha = if visible then math.clamp(1 - tr, 0, 1) else 0
		if alpha > 0.01 then
			any = true
		end
		local mid = inner:Lerp(outer, 0.5)
		for k = 0, RING - 1 do
			local v, side = vAt(k)
			-- the lens: zero at both edges, thickest at v ~ 0.62 (toward the cutting edge)
			local prof = math.sin(math.pi * v) ^ 0.75 * (0.7 + 0.3 * v)
			-- swept back against the motion, most at the inner edge, so the section is a crescent
			local back = -tan * wLen * 0.12 * (1 - v) ^ 2 * wk
			local pnt = if visible then inner:Lerp(outer, v) + nrm * side * thick * prof + back else mid
			local idx = (c - 1) * RING + k + 1
			positions[idx] = pnt
			-- the inner edge melts away; the cutting edge carries the colour
			alphas[idx] = alpha * (0.25 + 0.75 * v ^ 0.6)
		end
	end
	local pos = table.create(#sh.s.ids)
	for i, s in sh.s.slot do
		pos[i] = positions[s]
	end
	em:BatchSetValues(sh.s.ids, pos)
	local al = table.create(#sh.s.cols)
	for i, s in sh.s.colSlot do
		al[i] = alphas[s]
	end
	em:BatchSetValues(sh.s.cols, al)
	return any
end

local function hideCodexSilk(cut: Cut)
	-- Codex's flat Silk trails stand in for these bands; while the volume runs they stay hidden
	local base = cut.base.Parent
	if base then
		for _, d in base:GetChildren() do
			if d:IsA("Trail") and string.sub(d.Name, 1, 4) == "Silk" and d.Enabled then
				d.Enabled = false
			end
		end
	end
end

local function finish(key: any, cut: Cut)
	live[key] = nil
	for _, sh in cut.shells do
		sh.s.mp.Parent = nil
		sh.s.busy = false
	end
	if cut.lamp then
		cut.lamp:Destroy()
	end
end

-- start the cut for `key` (the character): the blade runs base -> tip; weaponId picks Codex's palette
function Slash3D.start(key: any, tip: Attachment, base: Attachment, weaponId: string?, scale: number?): boolean
	local old = live[key]
	if old then
		live[key] = nil
		old.ended = old.ended or os.clock()
		live[old] = old
	end
	if not ready or not folder then
		return false
	end
	local pal = PALETTES[weaponId or ""] or WHITE
	local lifeK = LIFE[weaponId or ""] or 1
	local origin = CFrame.new(base.WorldPosition)
	local shells = {}
	for i, band in BANDS do
		local s = take()
		if not s then
			for _, sh in shells do
				sh.s.busy = false
				sh.s.mp.Parent = nil
			end
			return false
		end
		local sh = { s = s, band = band, life = band.life * lifeK * (0.85 + 0.3 * (scale or 1)) }
		local mp = s.mp
		mp.CFrame = origin
		mp.Material = band.material
		mp.Transparency = if band.material == Enum.Material.ForceField then 0 else 0.02
		mp.Color = if i == 2 then pal[2]:Lerp(pal[3], 0.35) elseif i == 3 then Color3.new(1, 1, 1) else Color3.new(1, 1, 1)
		mp.Reflectance = 0
		paint(sh, i, pal)
		mp.Parent = folder
		table.insert(shells, sh)
	end
	local lamp = Instance.new("Part")
	lamp.Name = "Slash3DLight"
	lamp.Anchored, lamp.CanCollide, lamp.CanQuery, lamp.CanTouch = true, false, false, false
	lamp.Transparency = 1
	lamp.Size = Vector3.new(0.2, 0.2, 0.2)
	lamp.CFrame = CFrame.new(tip.WorldPosition)
	local light = Instance.new("PointLight")
	light.Color = pal[2]
	light.Range = 11
	light.Brightness = 0
	light.Shadows = false
	light.Parent = lamp
	lamp.Parent = folder
	local cut: Cut = {
		key = key, tip = tip, base = base, origin = origin, hist = {}, shells = shells, pal = pal,
		light = light, lamp = lamp, scale = scale or 1, weapon = base.Parent,
	}
	live[key] = cut
	sample(cut, os.clock())
	-- the anime brush arc (the user's reference, 2026-12-25) rides on top, laid in the swing's own plane
	local root = typeof(key) == "Instance" and key:FindFirstChild("HumanoidRootPart")
	if root then
		local clip = Poses.clips[key]
		AnimeSlash.follow(key, tip, root :: BasePart, pal, clip ~= nil and clip.pose.combo == Poses.COMBO, base)
	end
	return true
end

function Slash3D.stop(key: any)
	local cut = live[key]
	if cut and not cut.ended then
		cut.ended = os.clock()
	end
	AnimeSlash.finish(key)
end

-- for tests: how many cuts are drawing and how many pooled shells exist
function Slash3D.stats(): (number, number)
	local n = 0
	for _ in live do
		n += 1
	end
	return n, #pool
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for key, cut in live do
		if not cut.ended then
			if not cut.tip.Parent or not cut.base.Parent then
				cut.ended = now
			else
				sample(cut, now)
				hideCodexSilk(cut)
			end
		end
		local any = false
		for _, sh in cut.shells do
			if layout(cut, sh, now) then
				any = true
			end
		end
		-- the light rides the head and dies with the cut
		local head = cut.hist[#cut.hist]
		if head and cut.lamp and cut.light then
			cut.lamp.CFrame = cut.origin * CFrame.new(head.p)
			local k = if cut.ended then math.clamp(1 - (now - cut.ended) / 0.2, 0, 1) else 1
			cut.light.Brightness = 2.2 * k
		end
		local maxLife = 0
		for _, sh in cut.shells do
			maxLife = math.max(maxLife, sh.life)
		end
		if cut.ended and (now - cut.ended > maxLife + 0.05 or not any) then
			finish(key, cut)
		end
	end
end)

return Slash3D
