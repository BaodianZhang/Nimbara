-- AbilityFx: the set-piece effects for the big moves - Cyclone, Skyfall and Rockbreaker.
--
-- Built from meshes made once at start-up (frozen editable meshes, so copies cost nothing against
-- the device's editable-mesh budget) and Nimbara's own textures:
--   whirl   a 300-degree blade band that fades from a hot head to nothing at the tail; it spins with
--           the real blade tip, so each turn of Cyclone leaves a crisp ring of cut air
--   funnel  a widening cone of wind streaks; two counter-turning layers make the tornado
--   spike   jagged, faceted stone (three shapes): fissures, craters and flying chips
-- plus flipbook smoke and sparks, ForceField shock domes and a few lights. Everything is
-- CanQuery/CanCollide off and cleans itself up. Counts drop with the graphics quality.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local FxTextures = require(script.Parent.FxTextures)

local AbilityFx = {}
local player = Players.LocalPlayer
local rng = Random.new()
local deps = nil
local folder: Folder? = nil
local T: { [string]: MeshPart } = {} -- mesh templates
local spikes: { MeshPart } = {}

local UP = Vector3.yAxis
local WHIRL_ARC = math.rad(300)

local function quality(): number
	local ok, q = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	if not ok or q == 0 then
		return 0.75 -- automatic
	end
	return math.clamp(q / 10, 0.1, 1)
end
local function count(n: number): number
	return math.max(1, math.round(n * (0.4 + 0.6 * quality())))
end
local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end
local function near(p: Vector3, d: number): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - p).Magnitude < d
end

-- runs step(age) every frame until it returns false, then done()
local function run(step: (number) -> boolean, done: (() -> ())?)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local ok, more = pcall(step, os.clock() - t0)
		if not ok or not more then
			conn:Disconnect()
			if done then
				done()
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Mesh building

-- freeze an editable mesh into plain content and make a MeshPart of it
local function freeze(em: EditableMesh, name: string): MeshPart
	local res, content = AssetService:CreateDataModelContentAsync(Content.fromObject(em))
	em:Destroy()
	assert(res == Enum.CreateContentResult.Success, "content: " .. tostring(res))
	local mp = AssetService:CreateMeshPartAsync(content)
	mp.Name = name
	mp.Anchored = true
	mp.CanCollide = false
	mp.CanQuery = false
	mp.CanTouch = false
	mp.CastShadow = false
	return mp
end

-- a box of degenerate triangles: sets where the part's origin is (the box's centre)
local function bound(em: EditableMesh, lo: Vector3, hi: Vector3)
	local a = em:AddVertex(lo)
	local b = em:AddVertex(hi)
	local c = em:AddVertex(hi)
	em:AddTriangle(a, b, c)
end

-- a two-sided grid: pos(u, v) places each corner, alpha(u, v) its opacity, uv(u, v) its texture spot
local function grid(cols: number, rows: number, pos, alpha, uv): EditableMesh
	local em = AssetService:CreateEditableMesh()
	local V, U, C = { {}, {} }, {}, {}
	for c = 1, cols do
		local u = (c - 1) / (cols - 1)
		V[1][c], V[2][c], U[c], C[c] = {}, {}, {}, {}
		for r = 1, rows do
			local v = (r - 1) / (rows - 1)
			local p = pos(u, v)
			V[1][c][r] = em:AddVertex(p)
			V[2][c][r] = em:AddVertex(p)
			U[c][r] = em:AddUV(uv(u, v))
			C[c][r] = em:AddColor(Color3.new(1, 1, 1), math.clamp(alpha(u, v), 0, 1))
		end
	end
	local function tri(a, b, d, ua, ub, ud, ca, cb, cd)
		local f = em:AddTriangle(a, b, d)
		em:SetFaceUVs(f, { ua, ub, ud })
		em:SetFaceColors(f, { ca, cb, cd })
	end
	for c = 1, cols - 1 do
		for r = 1, rows - 1 do
			local ua, ub, uc, ud = U[c][r], U[c + 1][r], U[c + 1][r + 1], U[c][r + 1]
			local ka, kb, kc, kd = C[c][r], C[c + 1][r], C[c + 1][r + 1], C[c][r + 1]
			local A = V[1]
			tri(A[c][r], A[c + 1][r], A[c + 1][r + 1], ua, ub, uc, ka, kb, kc)
			tri(A[c][r], A[c + 1][r + 1], A[c][r + 1], ua, uc, ud, ka, kc, kd)
			A = V[2]
			tri(A[c][r], A[c + 1][r + 1], A[c + 1][r], ua, uc, ub, ka, kc, kb)
			tri(A[c][r], A[c][r + 1], A[c + 1][r + 1], ua, ud, uc, ka, kd, kc)
		end
	end
	return em
end

-- the blade band: lies flat (XZ), radius 1, u = 0 tail -> 1 head running in the +yaw direction,
-- v = 0 inner edge -> 1 outer edge. Thick and bright at the head, a thin fading wisp at the tail.
local function buildWhirl(thick: number, name: string): MeshPart
	local em = grid(56, 4, function(u, v)
		local th = u * WHIRL_ARC
		local w = thick * (0.2 + 0.8 * u ^ 0.7)
		local r = 1 - w * (1 - v)
		-- the band leans a little outward and down, like a blade's path seen edge-on
		return Vector3.new(math.cos(th) * r, -0.06 * (1 - v) * u, -math.sin(th) * r)
	end, function(u, v)
		local head = math.clamp((1 - u) / 0.025, 0, 1) -- clean cut-off at the very front
		return u ^ 1.6 * head * (0.35 + 0.65 * v)
	end, function(u, v)
		return Vector2.new(u * 2, v)
	end)
	bound(em, Vector3.new(-1.1, -1.1, -1.1), Vector3.new(1.1, 1.1, 1.1))
	local mp = freeze(em, name)
	mp.Material = Enum.Material.Neon
	mp.TextureID = FxTextures.uri("smear_edge")
	return mp
end

-- the tornado: a cone of wind streaks, narrow at the ground (v = 0) and wide at the top (v = 1),
-- with every column given its own strength so the surface reads as separate gusts
local function buildFunnel(): MeshPart
	local cols = 64
	local gust = {}
	for c = 1, cols do
		gust[c] = 0.25 + 0.75 * rng:NextNumber() ^ 1.5
	end
	gust[cols] = gust[1]
	local em = grid(cols, 9, function(u, v)
		local th = u * math.pi * 2
		local r = 0.32 + 0.68 * v ^ 1.25
		local twist = th + v * 1.1
		return Vector3.new(math.cos(twist) * r, v * 2 - 1, -math.sin(twist) * r)
	end, function(u, v)
		local c = math.clamp(math.round(u * (cols - 1)) + 1, 1, cols)
		return math.sin(math.pi * v) ^ 0.9 * gust[c]
	end, function(u, v)
		return Vector2.new(u * 3, v)
	end)
	bound(em, Vector3.new(-1.1, -1.1, -1.1), Vector3.new(1.1, 1.1, 1.1))
	local mp = freeze(em, "Funnel")
	mp.Material = Enum.Material.Neon
	mp.TextureID = FxTextures.uri("wind_streak")
	return mp
end

-- a jagged stone spike, flat-shaded (each face its own corners so the facets catch the light):
-- an uneven base ring, a kinked waist and a chipped point. Origin at the base centre, height 1.
local function buildSpike(seed: number): MeshPart
	local r = Random.new(seed)
	local em = AssetService:CreateEditableMesh()
	local n = r:NextInteger(5, 7)
	local rings = {
		{ y = 0, rad = 1 },
		{ y = r:NextNumber(0.3, 0.42), rad = r:NextNumber(0.72, 0.86) },
		{ y = r:NextNumber(0.62, 0.74), rad = r:NextNumber(0.38, 0.5) },
	}
	local lean = Vector3.new(r:NextNumber(-0.15, 0.15), 0, r:NextNumber(-0.15, 0.15))
	local pts = {}
	for k, ring in rings do
		pts[k] = {}
		for i = 1, n do
			local a = (i - 1) / n * math.pi * 2 + r:NextNumber(-0.25, 0.25)
			local rr = ring.rad * r:NextNumber(0.78, 1.12)
			pts[k][i] = Vector3.new(math.cos(a) * rr, ring.y, math.sin(a) * rr) + lean * ring.y
		end
	end
	local tip = Vector3.new(r:NextNumber(-0.12, 0.12), 1, r:NextNumber(-0.12, 0.12)) + lean
	local function face(a: Vector3, b: Vector3, c: Vector3)
		local va, vb, vc = em:AddVertex(a), em:AddVertex(b), em:AddVertex(c)
		local f = em:AddTriangle(va, vb, vc)
		local ua = em:AddUV(Vector2.new(a.X + a.Z, a.Y))
		local ub = em:AddUV(Vector2.new(b.X + b.Z, b.Y))
		local uc = em:AddUV(Vector2.new(c.X + c.Z, c.Y))
		em:SetFaceUVs(f, { ua, ub, uc })
	end
	for k = 1, #rings - 1 do
		for i = 1, n do
			local j = i % n + 1
			local a, b, c, d = pts[k][i], pts[k][j], pts[k + 1][j], pts[k + 1][i]
			face(a, c, b)
			face(a, d, c)
		end
	end
	local top = pts[#rings]
	for i = 1, n do
		local j = i % n + 1
		face(top[i], tip, top[j])
	end
	-- the underside, so a spike tipped over never shows a hole
	for i = 2, n - 1 do
		face(pts[1][1], pts[1][i], pts[1][i + 1])
	end
	bound(em, Vector3.new(-1.3, -1.05, -1.3), Vector3.new(1.3, 1.05, 1.3))
	local mp = freeze(em, "Spike")
	mp.Material = Enum.Material.Slate
	return mp
end

-- a flat danger disc, radius 1: a faint fill that strengthens toward the edge, a bright rim, and a
-- feathered outer edge (alpha falls to nothing over the last few hundredths, so it never looks
-- stepped or jagged at any size). Rows crowd toward the rim, where the detail is.
local function buildDisc(): MeshPart
	local function rr(v: number): number
		return 1 - (1 - v) ^ 2.2
	end
	local em = grid(72, 16, function(u, v)
		local th = u * math.pi * 2
		local r = rr(v)
		return Vector3.new(math.cos(th) * r, 0, -math.sin(th) * r)
	end, function(_, v)
		local r = rr(v)
		local rim = math.exp(-((r - 0.935) / 0.03) ^ 2)
		local a = 0.18 + 0.3 * r ^ 3 + 0.82 * rim
		return a * math.clamp((1 - r) / 0.035, 0, 1)
	end, function(u, v)
		return Vector2.new(u, rr(v))
	end)
	bound(em, Vector3.new(-1.05, -1.05, -1.05), Vector3.new(1.05, 1.05, 1.05))
	local mp = freeze(em, "Disc")
	mp.Material = Enum.Material.Neon
	return mp
end

-- a flat lane strip: x across (-1..1), z along (-0.5..0.5). Bright feathered edges down both sides
-- over a faint fill.
local function buildStrip(): MeshPart
	local function xx(v: number): number
		return v * 2 - 1
	end
	local em = grid(2, 24, function(u, v)
		return Vector3.new(xx(v), 0, u - 0.5)
	end, function(_, v)
		local x = math.abs(xx(v))
		local edge = math.exp(-((x - 0.9) / 0.045) ^ 2)
		return (0.22 + 0.8 * edge) * math.clamp((1 - x) / 0.04, 0, 1)
	end, function(u, v)
		return Vector2.new(v, u)
	end)
	bound(em, Vector3.new(-1.05, -1.05, -1.05), Vector3.new(1.05, 1.05, 1.05))
	local mp = freeze(em, "Strip")
	mp.Material = Enum.Material.Neon
	return mp
end

function AbilityFx.init(d)
	deps = d
	task.spawn(function()
		local f = Instance.new("Folder")
		f.Name = "AbilityFx"
		f.Parent = workspace
		folder = f
		local ok, err = pcall(function()
			T.whirl = buildWhirl(0.34, "Whirl")
			T.whirlCore = buildWhirl(0.1, "WhirlCore")
			T.funnel = buildFunnel()
			T.disc = buildDisc()
			T.strip = buildStrip()
			for s = 1, 3 do
				table.insert(spikes, buildSpike(s * 7919))
			end
		end)
		if not ok then
			warn("[AbilityFx] meshes unavailable: " .. tostring(err))
		end
	end)
end

function AbilityFx.ready(): boolean
	return T.whirl ~= nil and #spikes > 0
end

---------------------------------------------------------------------------------------------------
-- Small pieces

local function part(props, class: string?): BasePart
	local p = Instance.new(class or "Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	return p
end

local function tween(inst: Instance, t: number, goal, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, delay: number?)
	local tw = TweenService:Create(inst, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out, 0, false, delay or 0), goal)
	tw:Play()
	return tw
end

-- a short-lived emitter at a point
local function emit(at: Vector3, n: number, props)
	local holder = part({ Transparency = 1, Size = Vector3.one * 0.2, Position = at })
	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	for k, v in props do
		(pe :: any)[k] = v
	end
	pe.Parent = holder
	pe:Emit(n)
	local life = props.Lifetime and props.Lifetime.Max or 1
	Debris:AddItem(holder, life + 0.2)
	return pe
end

local function seq(a: number, b: number): NumberSequence
	return NumberSequence.new(a, b)
end

-- rolling smoke from Nimbara's own flipbook: soft, layered, catches the light
local function smoke(at: Vector3, n: number, size: number, color: Color3, speed: number, spread: Vector2?, accel: Vector3?)
	emit(at, count(n), {
		Texture = FxTextures.uri("smoke_flipbook"),
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Color = ColorSequence.new(color),
		LightInfluence = 0.6,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.5), NumberSequenceKeypoint.new(1, size * 1.6) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.12, 0.25), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.3),
		Speed = NumberRange.new(speed * 0.5, speed),
		SpreadAngle = spread or Vector2.new(180, 180),
		Drag = 5,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
		Acceleration = accel or Vector3.new(0, 2, 0),
		ZOffset = 0.5,
	})
end

local function sparks(at: Vector3, n: number, color: Color3, speed: number, spread: Vector2?)
	emit(at, count(n), {
		Texture = FxTextures.uri("spark_flipbook"),
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Color = ColorSequence.new(Color3.new(1, 1, 1), color),
		LightEmission = 1,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.1) }),
		Lifetime = NumberRange.new(0.25, 0.5),
		Speed = NumberRange.new(speed * 0.6, speed),
		SpreadAngle = spread or Vector2.new(180, 180),
		Drag = 4,
		Acceleration = Vector3.new(0, -30, 0),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-0.8),
	})
end

-- a light that flares and dies
local function flare(at: Vector3, color: Color3, range: number, brightness: number, dur: number)
	local holder = part({ Transparency = 1, Size = Vector3.one * 0.2, Position = at })
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = holder
	tween(l, dur, { Brightness = 0 })
	Debris:AddItem(holder, dur + 0.05)
end

-- a shimmering shock dome (ForceField renders as a bright, animated rim)
local function dome(at: Vector3, r: number, color: Color3, dur: number)
	local b = part({ Shape = Enum.PartType.Ball, Material = Enum.Material.ForceField, Color = color, Size = Vector3.one * 1, Position = at, Transparency = 0 })
	tween(b, dur, { Size = Vector3.one * r * 2, Transparency = 1 }, Enum.EasingStyle.Quart)
	Debris:AddItem(b, dur + 0.05)
end

-- a flat ring wave across the ground, built from the whirl band laid flat and spun, so its edge is
-- the crisp, streaked blade edge instead of a plain disc
local function groundWave(at: Vector3, r0: number, r1: number, dur: number, color: Color3, spinRate: number?)
	if not T.whirl then
		return
	end
	for k = 0, 1 do
		local w = T.whirl:Clone()
		w.Color = Color3.new(1, 1, 1):Lerp(color, 0.55)
		w.Parent = folder
		local a0 = rng:NextNumber(0, math.pi * 2) + k * math.pi
		run(function(age)
			local t = math.clamp(age / dur, 0, 1)
			local e = 1 - (1 - t) ^ 3
			local r = r0 + (r1 - r0) * e
			w.Size = w.MeshSize * Vector3.new(r, 1.4, r)
			w.CFrame = CFrame.new(at + Vector3.new(0, 0.25 + k * 0.1, 0)) * CFrame.Angles(0, a0 + (spinRate or 4) * age, 0)
			w.Transparency = 0.05 + 0.95 * t ^ 1.3
			return t < 1
		end, function()
			w:Destroy()
		end)
	end
end

-- a stone spike pushed up out of the ground, held, then sunk back. `tilt` leans it (radians) away
-- from `out`. Returns the part (already parented).
local function spikeAt(g: Vector3, h: number, w: number, out: Vector3, tilt: number, color: Color3, rise: number, hold: number)
	local tpl = spikes[rng:NextInteger(1, #spikes)]
	if not tpl then
		return nil
	end
	local s = tpl:Clone()
	s.Color = color
	s.Size = s.MeshSize * Vector3.new(w, h, w)
	local axis = flat(out)
	axis = if axis.Magnitude > 0.01 then axis.Unit else Vector3.xAxis
	local side = axis:Cross(UP)
	local base = CFrame.new(g) * CFrame.fromAxisAngle(side, -tilt) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	-- origin is the base centre (the mesh's bound is symmetric about y = 0, height spans 0..1 of it)
	local down = base * CFrame.new(0, -h * 1.05, 0)
	local upc = base * CFrame.new(0, -h * 0.12, 0)
	s.CFrame = down
	s.Parent = folder
	tween(s, rise, { CFrame = upc }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	tween(s, 0.5, { CFrame = down, Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In, rise + hold)
	Debris:AddItem(s, rise + hold + 0.55)
	return s
end

-- small stone chips thrown on arcs (anchored, so they never roll into anything)
local function chips(at: Vector3, n: number, color: Color3, speed: number, upBias: number)
	if #spikes == 0 then
		return
	end
	for _ = 1, count(n) do
		local s = spikes[rng:NextInteger(1, #spikes)]:Clone()
		local sz = rng:NextNumber(0.25, 0.6)
		s.Size = s.MeshSize * sz * 0.5
		s.Color = color:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.25))
		s.Parent = folder
		local dir = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
		dir = (if dir.Magnitude > 0.05 then dir.Unit else Vector3.xAxis) + UP * upBias * rng:NextNumber(0.6, 1.3)
		local v = dir * speed * rng:NextNumber(0.6, 1.1)
		local spinX, spinY = rng:NextNumber(-12, 12), rng:NextNumber(-12, 12)
		local r0 = CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0)
		local life = rng:NextNumber(0.6, 0.9)
		run(function(age)
			local t = math.min(age, life)
			local p = at + v * t + Vector3.new(0, -48, 0) * t * t * 0.5
			s.CFrame = CFrame.new(p) * r0 * CFrame.Angles(t * spinX, t * spinY, 0)
			s.Transparency = math.clamp((age - life * 0.7) / (life * 0.3), 0, 1)
			return age < life
		end, function()
			s:Destroy()
		end)
	end
end

local function bladeTip(char: Model): (Vector3?, Vector3?)
	local w = char:FindFirstChild("Weapon")
	local handle = w and (w :: Model).PrimaryPart
	local trail = handle and handle:FindFirstChildOfClass("Trail")
	if trail and trail.Attachment0 and trail.Attachment1 then
		return trail.Attachment1.WorldPosition, trail.Attachment0.WorldPosition
	end
	return nil, nil
end

---------------------------------------------------------------------------------------------------
-- Cyclone: three full turns, one hit each (0, 0.3, 0.6 s). Each turn leaves a ring of cut air that
-- rides the real blade tip; a tornado of wind streaks winds up around you, pulling dust and leaves
-- in; the last turn bursts outward.
function AbilityFx.cyclone(char: Model, color: Color3, mine: boolean)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not T.whirl or not T.funnel then
		return false
	end
	local g0 = deps.MobFx.groundBelow(root.Position) or (root.Position - Vector3.new(0, 3, 0))
	local hot = Color3.new(1, 1, 1):Lerp(color, 0.35)
	-- wind-up: dust drawn in toward your feet, a low ring scraped into the ground
	smoke(g0 + Vector3.new(0, 0.6, 0), 10, 3, Color3.fromRGB(226, 222, 210), 12, Vector2.new(70, 180), Vector3.new(0, 6, 0))
	groundWave(g0, 9, 2.5, 0.3, color, -10)

	-- the tornado: two counter-turning layers, rising out of the ground and dissolving at the end
	local layers = {}
	for k = 1, 2 do
		local f = T.funnel:Clone()
		f.Color = if k == 1 then hot else Color3.new(1, 1, 1)
		f.Parent = folder
		layers[k] = f
	end
	local DUR = 1.05
	run(function(age)
		if not root.Parent then
			return false
		end
		local t = math.clamp(age / DUR, 0, 1)
		local p = root.Position
		local g = Vector3.new(p.X, g0.Y, p.Z)
		local grow = 1 - (1 - math.clamp(t / 0.25, 0, 1)) ^ 3
		local out = math.clamp((t - 0.72) / 0.28, 0, 1)
		for k, f in layers do
			local h = (if k == 1 then 9 else 7) * (0.45 + 0.55 * grow)
			local r = (if k == 1 then 5.5 else 4) * (0.6 + 0.4 * grow + 0.5 * out)
			f.Size = f.MeshSize * Vector3.new(r, h / 2, r)
			local spin = age * (if k == 1 then 13 else -17)
			f.CFrame = CFrame.new(g + Vector3.new(0, h / 2 + 0.2, 0)) * CFrame.Angles(0, spin, 0)
			f.Transparency = math.clamp(0.25 + (if k == 2 then 0.25 else 0) + 0.75 * out + 0.6 * (1 - grow), 0, 1)
		end
		return t < 1
	end, function()
		for _, f in layers do
			f:Destroy()
		end
	end)

	-- leaves and grit spiralling up the funnel
	local bits = {}
	for _ = 1, count(14) do
		local b = part({ Material = Enum.Material.SmoothPlastic, Color = if rng:NextNumber() < 0.6 then Color3.fromRGB(120, 170, 80):Lerp(Color3.fromRGB(190, 200, 90), rng:NextNumber()) else Color3.fromRGB(170, 156, 130), Size = Vector3.new(rng:NextNumber(0.15, 0.35), 0.05, rng:NextNumber(0.2, 0.45)), Transparency = 0 })
		table.insert(bits, { p = b, a = rng:NextNumber(0, 6.28), r = rng:NextNumber(3, 6), h = rng:NextNumber(0, 1.5), rate = rng:NextNumber(7, 11), climb = rng:NextNumber(5, 9) })
	end
	run(function(age)
		if not root.Parent then
			return false
		end
		local p = root.Position
		for _, b in bits do
			local r = b.r * (1 - 0.35 * math.min(age / 0.6, 1)) + (if age > 0.75 then (age - 0.75) * 30 else 0)
			local a = b.a + age * b.rate
			local y = g0.Y + b.h + age * b.climb
			b.p.CFrame = CFrame.new(p.X + math.cos(a) * r, y, p.Z - math.sin(a) * r) * CFrame.Angles(age * 9, a, age * 5)
			b.p.Transparency = math.clamp((age - 0.85) / 0.25, 0, 1)
		end
		return age < 1.1
	end, function()
		for _, b in bits do
			b.p:Destroy()
		end
	end)

	-- one blade ring per turn, locked to the real blade tip
	for turn = 0, 2 do
		task.delay(turn * 0.3, function()
			if not root.Parent then
				return
			end
			local tilt = (if turn == 1 then -1 else 1) * math.rad(7 + turn * 2)
			local rings = {}
			for k = 1, 2 do
				local w = (if k == 1 then T.whirl else T.whirlCore):Clone()
				w.Color = if k == 1 then Color3.new(1, 1, 1):Lerp(color, 0.7) else Color3.new(1, 1, 1)
				w.Parent = folder
				rings[k] = w
			end
			local last = turn == 2
			local life = if last then 0.42 else 0.34
			local lastAng = nil
			run(function(age)
				if not root.Parent then
					return false
				end
				local t = math.clamp(age / life, 0, 1)
				local c = root.Position
				local tip = bladeTip(char)
				local ang
				if tip and age < life * 0.75 then
					local d = flat(tip - c)
					ang = if d.Magnitude > 0.3 then math.atan2(-d.Z, d.X) else lastAng
				end
				-- once the blade stops sweeping, the ring keeps turning on its own momentum
				ang = ang or ((lastAng or 0) + 0.25)
				lastAng = ang
				local reach = 6.2 + (if last then 7 * (1 - (1 - t) ^ 3) else 1.2 * t)
				local y = (tip and tip.Y or c.Y) - c.Y
				for k, w in rings do
					local r = reach * (if k == 1 then 1 else 1.01)
					w.Size = w.MeshSize * Vector3.new(r, 1, r)
					w.CFrame = CFrame.new(c + Vector3.new(0, y * 0.8, 0)) * CFrame.Angles(tilt, 0, tilt * 0.5) * CFrame.Angles(0, ang - WHIRL_ARC, 0)
					w.Transparency = 0.02 + 0.98 * t ^ (if k == 1 then 1.2 else 0.8)
				end
				return t < 1
			end, function()
				for _, w in rings do
					w:Destroy()
				end
			end)
			local g = deps.MobFx.groundBelow(root.Position) or g0
			smoke(g + Vector3.new(0, 0.4, 0), 4, 2.2, Color3.fromRGB(226, 222, 210), 16, Vector2.new(10, 180))
			if last then
				-- the release: everything thrown outward
				groundWave(g, 2, 14, 0.45, color, 6)
				dome(root.Position, 9, color, 0.4)
				smoke(g + Vector3.new(0, 0.6, 0), 14, 3.4, Color3.fromRGB(230, 226, 214), 34, Vector2.new(5, 180))
				sparks(root.Position, 16, color, 46, Vector2.new(15, 180))
				chips(g + Vector3.new(0, 0.5, 0), 8, Color3.fromRGB(140, 130, 116), 20, 0.7)
				flare(root.Position, hot, 26, 4, 0.35)
				if mine then
					deps.addShake(0.35)
				end
			end
		end)
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- Skyfall: launch (0), front flip at the top (0.2-0.45), dive (0.45), land (0.6).
function AbilityFx.skyfall(char: Model, color: Color3, mine: boolean)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not T.whirl then
		return false
	end
	local hot = Color3.new(1, 1, 1):Lerp(color, 0.3)
	local g0 = deps.MobFx.groundBelow(root.Position) or (root.Position - Vector3.new(0, 3, 0))
	-- launch: the ground cracks under the jump, a plume of dust and a rising sleeve of wind
	smoke(g0 + Vector3.new(0, 0.5, 0), 12, 3, Color3.fromRGB(228, 224, 212), 22, Vector2.new(25, 180), Vector3.new(0, -4, 0))
	smoke(g0 + Vector3.new(0, 0.5, 0), 6, 2.4, Color3.fromRGB(240, 238, 230), 30, Vector2.new(12, 12), Vector3.new(0, -20, 0))
	groundWave(g0, 1, 7, 0.4, color, 3)
	chips(g0 + Vector3.new(0, 0.3, 0), 6, Color3.fromRGB(140, 130, 116), 14, 1.4)
	if T.funnel then
		local f = T.funnel:Clone()
		f.Color = Color3.new(1, 1, 1)
		f.Parent = folder
		local start = root.Position
		run(function(age)
			local t = math.clamp(age / 0.4, 0, 1)
			local h = 3 + 10 * (1 - (1 - t) ^ 2)
			f.Size = f.MeshSize * Vector3.new(2.6 - 1.2 * t, h / 2, 2.6 - 1.2 * t)
			f.CFrame = CFrame.new(start + Vector3.new(0, h / 2 - 1.5 + 8 * t, 0)) * CFrame.Angles(math.pi, age * 16, 0)
			f.Transparency = 0.3 + 0.7 * t
			return t < 1
		end, function()
			f:Destroy()
		end)
	end
	-- the flip: a vertical blade ring follows the tip over the top
	task.delay(0.2, function()
		if not root.Parent then
			return
		end
		local rings = {}
		for k = 1, 2 do
			local w = (if k == 1 then T.whirl else T.whirlCore):Clone()
			w.Color = if k == 1 then Color3.new(1, 1, 1):Lerp(color, 0.7) else Color3.new(1, 1, 1)
			w.Parent = folder
			rings[k] = w
		end
		local look = flat(root.CFrame.LookVector)
		look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
		local side = look:Cross(UP).Unit -- to the right
		local lastAng = 0
		run(function(age)
			if not root.Parent then
				return false
			end
			local t = math.clamp(age / 0.4, 0, 1)
			local c = root.Position
			local tip = bladeTip(char)
			-- angle of the tip in the vertical plane through your facing
			if tip and age < 0.3 then
				local d = tip - c
				local x, y = d:Dot(look), d.Y
				if math.abs(x) + math.abs(y) > 0.3 then
					lastAng = math.atan2(y, x)
				end
			else
				lastAng += 0.3
			end
			-- the band lies in its own XZ plane; stand it up in the plane of (look, up)
			local frame = CFrame.fromMatrix(c, look, -side, UP) -- x = look, y = -side (band normal), z = up
			for k, w in rings do
				local r = 5.2 * (if k == 1 then 1 else 1.01)
				w.Size = w.MeshSize * Vector3.new(r, 1, r)
				-- in band space, yaw a goes from x toward -z; z is up here, so negate to sweep forward-over
				w.CFrame = frame * CFrame.Angles(0, -lastAng - WHIRL_ARC + math.pi * 2, 0)
				w.Transparency = 0.02 + 0.98 * t ^ (if k == 1 then 1.3 else 0.9)
			end
			return t < 1
		end, function()
			for _, w in rings do
				w:Destroy()
			end
		end)
	end)
	-- the dive: a column of light behind you all the way down
	task.delay(0.42, function()
		if not root.Parent then
			return
		end
		local top = root.Position
		local col = part({ Color = hot, Transparency = 0.15, Size = Vector3.new(0.7, 1, 0.7), CFrame = CFrame.new(top) })
		local core = part({ Color = Color3.new(1, 1, 1), Transparency = 0, Size = Vector3.new(0.25, 1, 0.25), CFrame = CFrame.new(top) })
		run(function(age)
			if not root.Parent then
				return false
			end
			local p = root.Position
			local len = math.max(1, top.Y - p.Y)
			local mid = Vector3.new(p.X, (top.Y + p.Y) / 2 + 1, p.Z)
			local k = math.clamp((age - 0.18) / 0.3, 0, 1)
			col.Size = Vector3.new(0.9 * (1 - k * 0.8), len, 0.9 * (1 - k * 0.8))
			core.Size = Vector3.new(0.3 * (1 - k), len, 0.3 * (1 - k))
			col.CFrame, core.CFrame = CFrame.new(mid), CFrame.new(mid)
			col.Transparency, core.Transparency = 0.15 + 0.85 * k, k
			return k < 1
		end, function()
			col:Destroy()
			core:Destroy()
		end)
	end)
	-- the landing
	task.delay(0.6, function()
		if not root.Parent then
			return
		end
		local g = deps.MobFx.groundBelow(root.Position) or (root.Position - Vector3.new(0, 3, 0))
		local rock = Color3.fromRGB(128, 120, 110)
		-- a crown of stone thrown up around the crater, leaning outward
		local n = count(12)
		for i = 1, n do
			local a = (i / n) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local d = rng:NextNumber(3.2, 4.6)
			local gp = deps.MobFx.groundBelow(g + out * d + Vector3.new(0, 4, 0)) or (g + out * d)
			spikeAt(gp - Vector3.new(0, 0.2, 0), rng:NextNumber(2, 3.6), rng:NextNumber(0.9, 1.5), out, rng:NextNumber(0.45, 0.8), rock:Lerp(Color3.fromRGB(96, 90, 84), rng:NextNumber()), 0.12, 0.9 + rng:NextNumber(0, 0.3))
		end
		-- inner ring of smaller shards
		for i = 1, count(8) do
			local a = rng:NextNumber(0, math.pi * 2)
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			spikeAt(g + out * rng:NextNumber(1.6, 2.4) - Vector3.new(0, 0.1, 0), rng:NextNumber(0.8, 1.4), rng:NextNumber(0.5, 0.8), out, rng:NextNumber(0.7, 1.1), rock, 0.08, 0.8)
		end
		dome(g + Vector3.new(0, 0.5, 0), 12, color, 0.45)
		dome(g + Vector3.new(0, 0.5, 0), 7, Color3.new(1, 1, 1), 0.25)
		groundWave(g, 2, 16, 0.55, color, 5)
		task.delay(0.08, function()
			groundWave(g, 1, 10, 0.4, Color3.new(1, 1, 1), -7)
		end)
		-- a wall of dust rolling out low along the ground, and a plume straight up
		smoke(g + Vector3.new(0, 0.6, 0), 22, 3.8, Color3.fromRGB(226, 220, 206), 40, Vector2.new(4, 180), Vector3.new(0, 1, 0))
		smoke(g + Vector3.new(0, 1, 0), 8, 3, Color3.fromRGB(236, 232, 222), 22, Vector2.new(20, 20), Vector3.new(0, -6, 0))
		sparks(g + Vector3.new(0, 1, 0), 22, color, 50, Vector2.new(60, 180))
		chips(g + Vector3.new(0, 0.6, 0), 14, rock, 26, 1.1)
		flare(g + Vector3.new(0, 2, 0), hot, 36, 6, 0.5)
		if mine then
			deps.addShake(0.8)
		end
	end)
	return true
end

---------------------------------------------------------------------------------------------------
-- Rockbreaker: a fissure tears forward from the blade's point. Jagged stone bursts up along it in
-- a rolling wave, leaning out to both sides, with a molten seam in the crack, dust thrown up behind
-- the wave, chips flying, and a final crown of big spikes where it ends.
function AbilityFx.rockbreaker(a: Vector3, b: Vector3, color: Color3)
	if #spikes == 0 then
		return false
	end
	local dir = flat(b - a)
	local len = dir.Magnitude
	if len < 1 then
		return true
	end
	dir = dir.Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local rock = Color3.fromRGB(150, 140, 128)
	local seamColor = Color3.fromRGB(255, 176, 96)
	local steps = math.floor(len / 1.25)
	task.delay(0.28, function()
		deps.Sfx.play("crumble", a, 1, 0.8)
		deps.Sfx.play("slam", a, 0.8, 0.9)
		deps.Sfx.play("smash", a, 1, 0.8)
		if near(a, 50) then
			deps.addShake(0.45)
		end
		-- impact at the blade: a ring wave and a puff
		groundWave(a, 0.5, 5, 0.35, color, 4)
		smoke(a + Vector3.new(0, 0.5, 0), 8, 2.6, Color3.fromRGB(220, 210, 190), 16, Vector2.new(30, 180))
		sparks(a + Vector3.new(0, 0.5, 0), 10, seamColor, 30, Vector2.new(40, 180))
		-- the molten seam: a dark scar with a glowing core that races to the end
		local mid = a:Lerp(b, 0.5)
		local look = CFrame.lookAt(mid + Vector3.new(0, 0.06, 0), mid + Vector3.new(0, 0.06, 0) + dir)
		local scar = part({ Material = Enum.Material.Slate, Color = Color3.fromRGB(36, 30, 28), Size = Vector3.new(1.3, 0.1, len), CFrame = look })
		local glowA = part({ Color = seamColor, Size = Vector3.new(0.5, 0.12, 0.1), CFrame = CFrame.lookAt(a + Vector3.new(0, 0.1, 0), a + Vector3.new(0, 0.1, 0) + dir) })
		local glowB = part({ Color = Color3.fromRGB(255, 240, 210), Size = Vector3.new(0.16, 0.14, 0.1), CFrame = glowA.CFrame })
		for _, gp in { glowA, glowB } do
			tween(gp, steps * 0.022, { Size = Vector3.new(gp.Size.X, gp.Size.Y, len), CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.1, 0), mid + Vector3.new(0, 0.1, 0) + dir) }, Enum.EasingStyle.Linear)
			tween(gp, 0.9, { Transparency = 1 }, nil, Enum.EasingDirection.In, 0.6)
			Debris:AddItem(gp, 1.6)
		end
		tween(scar, 1, { Transparency = 1 }, nil, Enum.EasingDirection.In, 1.8)
		Debris:AddItem(scar, 2.9)
		local light = Instance.new("PointLight")
		light.Color = seamColor
		light.Range = 10
		light.Brightness = 3
		light.Parent = glowB
		-- the rolling wave of stone
		for i = 1, steps do
			task.delay(i * 0.022, function()
				local t = i / steps
				local p = a + dir * (i * 1.25)
				local g = deps.MobFx.groundBelow(p + Vector3.new(0, 4, 0)) or p
				for s = -1, 1, 2 do
					local h = (1.6 + 1.8 * t) * rng:NextNumber(0.75, 1.2)
					local off = side * s * rng:NextNumber(0.6, 1.2) + dir * rng:NextNumber(-0.3, 0.3)
					spikeAt(g + off - Vector3.new(0, 0.15, 0), h, rng:NextNumber(0.6, 0.95) * (0.8 + 0.4 * t), side * s, rng:NextNumber(0.25, 0.55), rock:Lerp(Color3.fromRGB(104, 96, 90), rng:NextNumber()), 0.09, 0.7 + (1 - t) * 0.2)
				end
				if i % 2 == 0 then
					smoke(g + Vector3.new(0, 0.6, 0), 3, 2, Color3.fromRGB(214, 204, 184), 10, Vector2.new(35, 180), Vector3.new(0, 3, 0))
				end
				if i % 3 == 0 then
					chips(g + Vector3.new(0, 0.6, 0), 2, rock, 14, 1.3)
				end
			end)
		end
		-- the end of the fissure: a crown of big spikes bursting outward
		task.delay(steps * 0.022 + 0.04, function()
			local g = deps.MobFx.groundBelow(b + Vector3.new(0, 4, 0)) or b
			for k = 1, count(6) do
				local ang = (k / 6) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
				local out = (dir * math.cos(ang) + side * math.sin(ang))
				spikeAt(g + out * rng:NextNumber(0.4, 1.4) - Vector3.new(0, 0.2, 0), rng:NextNumber(3, 4.6), rng:NextNumber(1.1, 1.6), out, rng:NextNumber(0.2, 0.55), rock, 0.12, 0.75)
			end
			dome(g + Vector3.new(0, 1, 0), 5, color, 0.3)
			smoke(g + Vector3.new(0, 1, 0), 12, 3.2, Color3.fromRGB(220, 210, 190), 24, Vector2.new(30, 180))
			chips(g + Vector3.new(0, 1, 0), 8, rock, 20, 1.2)
			sparks(g + Vector3.new(0, 1, 0), 10, seamColor, 30)
			flare(g + Vector3.new(0, 2, 0), seamColor, 22, 3, 0.4)
		end)
	end)
	return true
end

---------------------------------------------------------------------------------------------------
-- Monster tells: crisp, soft-edged ground warnings with low mist

-- mist that hangs low over an area and drifts (one emitter, switched off after `dur`)
local function mist(center: Vector3, size: Vector3, color: Color3, dur: number, rate: number)
	local holder = part({ Transparency = 1, Size = size, CFrame = CFrame.new(center) })
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = FxTextures.uri("smoke_flipbook")
	pe.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	pe.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 0.35
	pe.LightInfluence = 0.4
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 3.2) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.8, 1.3)
	pe.Speed = NumberRange.new(0.5, 1.5)
	pe.SpreadAngle = Vector2.new(180, 10)
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-30, 30)
	pe.Acceleration = Vector3.new(0, 0.6, 0)
	pe.Rate = rate * (0.4 + 0.6 * quality())
	pe.Parent = holder
	task.delay(dur, function()
		pe.Enabled = false
	end)
	Debris:AddItem(holder, dur + 1.4)
end

-- A circle on the ground: the area fades in, a second disc fills it from the centre to show how long
-- is left, mist curls low inside it, and on the blow the whole thing flashes white and is gone.
function AbilityFx.zone(g: Vector3, radius: number, dur: number, color: Color3): boolean
	if not T.disc then
		return false
	end
	local base = T.disc:Clone()
	base.Color = color
	base.Transparency = 1
	base.Size = base.MeshSize * Vector3.new(radius, 1, radius)
	base.CFrame = CFrame.new(g + Vector3.new(0, 0.1, 0))
	base.Parent = folder
	local fill = T.disc:Clone()
	fill.Color = Color3.new(1, 1, 1):Lerp(color, 0.6)
	fill.Transparency = 0.3
	fill.Parent = folder
	mist(g + Vector3.new(0, 0.6, 0), Vector3.new(radius * 1.35, 0.6, radius * 1.35), Color3.new(1, 1, 1):Lerp(color, 0.45), dur, 6 + radius * 2.5)
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		base.Transparency = 0.05 + 0.95 * (1 - math.clamp(age / 0.12, 0, 1))
		local r = math.max(0.05, radius * k)
		fill.Size = fill.MeshSize * Vector3.new(r, 1, r)
		fill.CFrame = CFrame.new(g + Vector3.new(0, 0.14, 0))
		if dur - age < 0.25 then
			-- last beat: the rim runs white
			base.Color = color:Lerp(Color3.new(1, 1, 1), 1 - (dur - age) / 0.25)
		end
		return k < 1
	end, function()
		fill.Color = Color3.new(1, 1, 1)
		base.Color = Color3.new(1, 1, 1)
		tween(base, 0.25, { Transparency = 1 })
		tween(fill, 0.25, { Transparency = 1 })
		Debris:AddItem(base, 0.3)
		Debris:AddItem(fill, 0.3)
	end)
	return true
end

-- A charge lane: the whole path shows at once, a brighter fill runs down it as the charge builds,
-- pulses race along it, and dust hangs low over it. Ends when `dur` is up or `lane` is removed.
function AbilityFx.lane(a: Vector3, b: Vector3, width: number, dur: number, color: Color3, lane: Instance?): boolean
	if not T.strip then
		return false
	end
	local len = (b - a).Magnitude
	if len < 1 then
		return true
	end
	local cf = CFrame.lookAt(a, b)
	local base = T.strip:Clone()
	base.Color = color
	base.Transparency = 1
	base.Size = base.MeshSize * Vector3.new(width * 1.1, 1, len)
	base.CFrame = cf * CFrame.new(0, 0.08, -len / 2)
	base.Parent = folder
	local fill = T.strip:Clone()
	fill.Color = Color3.new(1, 1, 1):Lerp(color, 0.5)
	fill.Transparency = 0.25
	fill.Parent = folder
	local pulses = {}
	for i = 1, 3 do
		local p = T.strip:Clone()
		p.Color = Color3.new(1, 1, 1)
		p.Parent = folder
		pulses[i] = p
	end
	mist(cf * CFrame.new(0, 0.6, -len / 2).Position, Vector3.new(width * 1.2, 0.6, len), Color3.fromRGB(226, 214, 196), dur, 4 + len * 0.6)
	run(function(age)
		if lane and not lane.Parent then
			return false
		end
		local k = math.clamp(age / dur, 0, 1)
		base.Transparency = 0.05 + 0.95 * (1 - math.clamp(age / 0.12, 0, 1))
		local reach = math.max(0.1, len * math.min(1, age / (dur * 0.7)))
		fill.Size = fill.MeshSize * Vector3.new(width * 0.8, 1, reach)
		fill.CFrame = cf * CFrame.new(0, 0.11, -reach / 2)
		for i, p in pulses do
			local u = (age * 1.4 + i / 3) % 1
			local seg = math.min(2.5, len * 0.2)
			p.Size = p.MeshSize * Vector3.new(width * 0.55, 1, seg)
			p.CFrame = cf * CFrame.new(0, 0.13, -u * reach)
			p.Transparency = 0.1 + 0.9 * u
		end
		return k < 1
	end, function()
		for _, p in pulses do
			p:Destroy()
		end
		for _, p in { base, fill } do
			tween(p, 0.2, { Transparency = 1 })
			Debris:AddItem(p, 0.25)
		end
	end)
	return true
end

-- a scorch left where a blow lands: a dark, soft-edged mark that cools and fades
function AbilityFx.scorch(g: Vector3, radius: number, hot: Color3, cold: Color3): boolean
	if not T.disc then
		return false
	end
	local d = T.disc:Clone()
	d.Color = hot
	d.Transparency = 0.1
	d.Size = d.MeshSize * Vector3.new(radius, 1, radius)
	d.CFrame = CFrame.new(g + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0)
	d.Parent = folder
	tween(d, 1.2, { Color = cold, Transparency = 1 })
	Debris:AddItem(d, 1.3)
	return true
end

-- a crisp burst where a monster's blow lands: a soft core flash, flipbook sparks and a ring of mist
function AbilityFx.blow(at: Vector3, color: Color3, size: number)
	sparks(at, 12, color, 26 * size)
	smoke(at, 5, 1.8 * size, Color3.new(1, 1, 1):Lerp(color, 0.35), 10 * size, Vector2.new(180, 30))
	flare(at, color, 12 * size, 2.5, 0.25)
	if T.disc then
		local g = deps and deps.MobFx.groundBelow(at + Vector3.new(0, 1, 0))
		if g then
			local d = T.disc:Clone()
			d.Color = Color3.new(1, 1, 1):Lerp(color, 0.4)
			d.Transparency = 0.05
			d.Size = d.MeshSize * Vector3.new(0.5, 1, 0.5)
			d.CFrame = CFrame.new(g + Vector3.new(0, 0.12, 0))
			d.Parent = folder
			tween(d, 0.35, { Size = d.MeshSize * Vector3.new(3.2 * size, 1, 3.2 * size), Transparency = 1 }, Enum.EasingStyle.Quart)
			Debris:AddItem(d, 0.4)
		end
	end
end

return AbilityFx
