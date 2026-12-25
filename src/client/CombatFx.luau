-- CombatFx: the look of a fight. Sword cuts draw crisp crescents along the blade's real path (a white
-- core inside a coloured edge, thick in the middle, tapering at both ends, then thinning away);
-- hits throw out impact lines and a shockwave ring; big moments get a short screen flash and an
-- "impact frame" (a contrast punch). The three abilities have their own set pieces.
--
-- Most of it is built from Beams on attachments in the Terrain and a few short-lived neon parts,
-- driven by one RenderStepped loop; sword smears and flying crescents are runtime meshes
-- (SlashMesh) textured with Nimbara's own brush textures (FxTextures). Counts scale with the
-- player's graphics quality so phones stay smooth.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Config"))
local SlashMesh = require(script.Parent.SlashMesh)
local Slash3D = require(script.Parent.Slash3D)
local FxTextures = require(script.Parent.FxTextures)
local AbilityFx = require(script.Parent.AbilityFx)
local CombatFlipbook = require(script.Parent.CombatFlipbook)

local CombatFx = {}
local player = Players.LocalPlayer
local deps: any = nil
local terrain = workspace:WaitForChild("Terrain")
local rng = Random.new()

---------------------------------------------------------------------------------------------------
-- Quality: 0.35 (lowest graphics) .. 1 (highest). Automatic graphics counts as 0.75, touch devices
-- are capped at 0.6.
local quality = 0.75
local function readQuality()
	local ok, lvl = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	local q = if ok and lvl and lvl > 0 then math.clamp(lvl / 10, 0.35, 1) else 0.75
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		q = math.min(q, 0.6)
	end
	quality = q
end
readQuality()
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(readQuality)
local function count(n: number): number
	return math.max(1, math.floor(n * quality + 0.5))
end
CombatFx.count = count

local function cameraNear(pos: Vector3, dist: number): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - pos).Magnitude < dist
end

---------------------------------------------------------------------------------------------------
-- The effect loop: each live effect is a function of its age that returns false when done.
local live: { { t0: number, step: (number) -> boolean, done: () -> () } } = {}
local function run(step: (number) -> boolean, done: () -> ())
	table.insert(live, { t0 = os.clock(), step = step, done = done })
end
-- workspace attribute FxSlowmo (Studio checks only) stretches every effect's clock, e.g. 10 = 10x slower
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	local slow = workspace:GetAttribute("FxSlowmo") or 1
	for i = #live, 1, -1 do
		local e = live[i]
		local ok, keep = pcall(e.step, (now - e.t0) / slow)
		if not ok or not keep then
			pcall(e.done)
			table.remove(live, i)
		end
	end
end)

local function att(cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = terrain
	return a
end
local function beam(a0: Attachment, a1: Attachment, color: Color3, w0: number, w1: number, emission: number?): Beam
	local b = Instance.new("Beam")
	b.Attachment0 = a0
	b.Attachment1 = a1
	b.Color = ColorSequence.new(color)
	b.LightEmission = emission or 1
	b.LightInfluence = 0
	b.FaceCamera = true
	b.Segments = 8
	b.Width0 = w0
	b.Width1 = w1
	b.Transparency = NumberSequence.new(0)
	b.Parent = terrain
	return b
end
-- a frame at p whose X axis runs along t (beams curve along their attachments' X axes)
local function along(p: Vector3, t: Vector3): CFrame
	if t.Magnitude < 1e-4 then
		return CFrame.new(p)
	end
	t = t.Unit
	local ref = if math.abs(t.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	local z = t:Cross(ref).Unit
	return CFrame.fromMatrix(p, t, z:Cross(t).Unit, z)
end
local function fade(b: Beam, a: number)
	b.Transparency = NumberSequence.new(math.clamp(a, 0, 1))
end

---------------------------------------------------------------------------------------------------
-- Screen: a soft flash and an impact frame, rate-limited so nothing strobes.
local screen = Instance.new("ScreenGui")
screen.Name = "CombatFxScreen"
screen.IgnoreGuiInset = true
screen.ResetOnSpawn = false
screen.DisplayOrder = 5
screen.Parent = player:WaitForChild("PlayerGui")
local flashFrame = Instance.new("Frame")
flashFrame.Size = UDim2.fromScale(1, 1)
flashFrame.BackgroundColor3 = Color3.new(1, 1, 1)
flashFrame.BackgroundTransparency = 1
flashFrame.BorderSizePixel = 0
flashFrame.Parent = screen
local grade = Instance.new("ColorCorrectionEffect")
grade.Name = "CombatFxGrade"
grade.Parent = workspace.CurrentCamera
local lastFlash = 0
local flashToken = 0
-- Screen flashes and impact frames can be turned off (the "Flashes" side button); they start off
-- for players who have Reduced Motion on in their Roblox settings.
local flashesOn = true
pcall(function()
	if game:GetService("GuiService").ReducedMotionEnabled then
		flashesOn = false
	end
end)
function CombatFx.flashesOn(): boolean
	return flashesOn
end
-- strength 0..1: 1 is the biggest moment (Skyfall's landing). Never brighter than 30% white.
function CombatFx.flash(strength: number, color: Color3?)
	local now = os.clock()
	if not flashesOn or now - lastFlash < 0.22 then
		return
	end
	lastFlash = now
	flashToken += 1
	local token = flashToken
	local peak = 1 - 0.3 * math.clamp(strength, 0, 1)
	flashFrame.BackgroundColor3 = color or Color3.new(1, 1, 1)
	local contrast, sat = 0.35 * strength, -0.35 * strength
	local dur = 0.08 + 0.14 * strength
	-- an impact frame this cut short may have left the grade warm and bright: start clean
	grade.Brightness = 0
	grade.TintColor = Color3.new(1, 1, 1)
	run(function(age)
		if token ~= flashToken then
			return false
		end
		local k = math.clamp(age / dur, 0, 1)
		local e = (1 - k) * (1 - k)
		flashFrame.BackgroundTransparency = 1 - (1 - peak) * e
		grade.Contrast = contrast * e
		grade.Saturation = sat * e
		return k < 1
	end, function()
		if token == flashToken then
			flashFrame.BackgroundTransparency = 1
			grade.Contrast = 0
			grade.Saturation = 0
		end
	end)
end

-- Speed lines: thin streaks racing in from the screen edge toward the centre (Gale Dash).
function CombatFx.speedLines(dur: number, color: Color3?)
	local n = count(18)
	local lines = {}
	for i = 1, n do
		local ang = (i / n) * 360 + rng:NextNumber(-8, 8)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, 0.5)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color or Color3.new(1, 1, 1)
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(rng:NextNumber(0.18, 0.32), 0, 0, rng:NextInteger(2, 4))
		f.Rotation = ang
		f.Parent = screen
		local r = math.rad(ang)
		table.insert(lines, { f = f, dx = math.cos(r), dy = math.sin(r), off = rng:NextNumber(0, 0.3) })
	end
	run(function(age)
		local k = age / dur
		for _, l in lines do
			local d = 0.75 - 0.25 * math.clamp((k + l.off) % 1, 0, 1)
			l.f.Position = UDim2.fromScale(0.5 + l.dx * d * 0.62, 0.5 + l.dy * d * 0.62)
			l.f.Rotation = math.deg(math.atan2(l.dy, l.dx)) + 180
			l.f.BackgroundTransparency = 0.35 + 0.65 * math.max(0, k * 1.2 - 0.2) + (if k < 0.1 then (0.1 - k) * 6 else 0)
		end
		return k < 1
	end, function()
		for _, l in lines do
			l.f:Destroy()
		end
	end)
end

-- Impact frame, for the biggest hits only. About a quarter of a second in three beats:
--   1. ink: two frames of stark black-and-white (everything a silhouette) with black speed lines
--      converging on the hit
--   2. burst: colour floods back warm and bright, the lines flip to white and rush outward, a
--      white-gold core and a four-point glint open on the hit, and long tapered light streaks fly
--      out from it
--   3. settle: everything fades back to normal
-- Every piece is a smooth, filtered texture (no flat rectangles, which turn jagged when rotated),
-- sized from the real screen so it stays sharp at any resolution. At most once every 1.2 seconds.
local lastImpactFrame = 0
local function screenImage(name: string, z: number): ImageLabel
	local im = Instance.new("ImageLabel")
	im.BackgroundTransparency = 1
	im.AnchorPoint = Vector2.new(0.5, 0.5)
	im.Image = FxTextures.uri(name)
	im.ImageTransparency = 1
	im.ResampleMode = Enum.ResamplerMode.Default
	im.ZIndex = z
	im.Visible = false
	im.Parent = screen
	return im
end
local ifLines, ifCore, ifStar
function CombatFx.impactFrame(at: Vector3)
	local now = os.clock()
	local cam = workspace.CurrentCamera
	if not flashesOn or not cam or now - lastImpactFrame < 1.2 then
		return
	end
	lastImpactFrame = now
	lastFlash = now
	flashToken += 1
	local token = flashToken
	ifLines = ifLines or screenImage("focus_lines", 3)
	ifCore = ifCore or screenImage("core_glow", 4)
	ifStar = ifStar or screenImage("glint_star", 5)
	local vp = cam.ViewportSize
	local big = math.max(vp.X, vp.Y)
	local sp, onScreen = cam:WorldToViewportPoint(at)
	local cx, cy = if onScreen then sp.X else vp.X / 2, if onScreen then sp.Y else vp.Y / 2
	for _, im in { ifLines, ifCore, ifStar } do
		im.Position = UDim2.fromOffset(cx, cy)
		im.Visible = true
	end
	local starRot = rng:NextNumber(-20, 20)
	local streaks = {}
	for i = 1, count(12) do
		local ang = (i / count(12)) * 360 + rng:NextNumber(-10, 10)
		local im = screenImage("light_streak", 6)
		local l = rng:NextNumber(0.22, 0.5) * big
		im.Size = UDim2.fromOffset(l, math.max(8, l * 0.07))
		im.Rotation = ang
		im.ImageColor3 = if i % 3 == 0 then Color3.fromRGB(255, 226, 160) else Color3.new(1, 1, 1)
		local r = math.rad(ang)
		table.insert(streaks, { im = im, dx = math.cos(r), dy = math.sin(r), l = l, start = rng:NextNumber(0.02, 0.06) * big })
	end
	local INK, BURST, OUT = 0.05, 0.09, 0.14
	run(function(age)
		if token ~= flashToken then
			return false
		end
		if age < INK then
			grade.Saturation = -1
			grade.Contrast = 2.6
			grade.Brightness = 0.04
			grade.TintColor = Color3.new(1, 1, 1)
			flashFrame.BackgroundTransparency = 1
			ifLines.ImageColor3 = Color3.new(0, 0, 0)
			ifLines.ImageTransparency = 0.05
			ifLines.Size = UDim2.fromOffset(big * 1.5, big * 1.5)
			ifLines.Rotation = 0
		elseif age < INK + BURST + OUT then
			local k = math.clamp((age - INK) / BURST, 0, 1)
			local o = math.clamp((age - INK - BURST) / OUT, 0, 1)
			local e = 1 - (1 - k) ^ 3
			grade.Saturation = -0.35 * (1 - o)
			grade.Contrast = 0.45 * (1 - o)
			grade.Brightness = 0.06 * (1 - o)
			grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 240, 214), 1 - o)
			flashFrame.BackgroundColor3 = Color3.new(1, 1, 1)
			flashFrame.BackgroundTransparency = 0.82 + 0.18 * math.max(e, o)
			ifLines.ImageColor3 = Color3.new(1, 1, 1)
			ifLines.ImageTransparency = 0.15 + 0.85 * o
			ifLines.Size = UDim2.fromOffset(big * (1.5 + 0.7 * e), big * (1.5 + 0.7 * e))
			ifLines.Rotation = 4 * e
			local core = big * (0.08 + 0.32 * e)
			ifCore.Size = UDim2.fromOffset(core, core)
			ifCore.ImageColor3 = Color3.fromRGB(255, 244, 220)
			ifCore.ImageTransparency = 0.05 + 0.95 * o
			local star = big * (0.12 + 0.26 * e) * (1 - 0.4 * o)
			ifStar.Size = UDim2.fromOffset(star, star)
			ifStar.Rotation = starRot + 25 * e
			ifStar.ImageTransparency = o
			for _, st in streaks do
				local d = st.start + big * 0.5 * e + o * big * 0.06 + st.l / 2
				st.im.Visible = true
				st.im.Position = UDim2.fromOffset(cx + st.dx * d, cy + st.dy * d)
				st.im.ImageTransparency = 0.05 + 0.95 * o
			end
		else
			return false
		end
		return true
	end, function()
		for _, st in streaks do
			st.im:Destroy()
		end
		-- the lines, core and star are this effect's own: always put them away, even when another
		-- flash cut it short (otherwise the star hung on screen until the next big hit)
		for _, im in { ifLines, ifCore, ifStar } do
			im.Visible = false
			im.ImageTransparency = 1
		end
		if token == flashToken then
			flashFrame.BackgroundTransparency = 1
			flashFrame.BackgroundColor3 = Color3.new(1, 1, 1)
			grade.Saturation = 0
			grade.Contrast = 0
			grade.Brightness = 0
			grade.TintColor = Color3.new(1, 1, 1)
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Rings: a circle of 4 curved beams, either facing the camera (a shockwave in the air) or lying
-- flat (a wave across the ground). Grows from r0 to r1 and thins away.
function CombatFx.ring(center: Vector3, r0: number, r1: number, dur: number, color: Color3, width: number, flat: boolean?)
	local cam = workspace.CurrentCamera
	if not cam or not cameraNear(center, 220) then
		return
	end
	local u, v
	if flat then
		u, v = Vector3.xAxis, Vector3.zAxis
	else
		local cf = CFrame.lookAt(cam.CFrame.Position, center)
		u, v = cf.RightVector, cf.UpVector
	end
	local atts, beams = {}, {}
	for i = 1, 4 do
		local a = att(CFrame.new(center))
		atts[i] = a
	end
	for i = 1, 4 do
		local b = beam(atts[i], atts[i % 4 + 1], color, width, width, 1)
		b.Segments = 10
		beams[i] = b
	end
	local function place(r: number)
		for i = 1, 4 do
			local ang = (i - 1) * math.pi / 2
			local p = center + (u * math.cos(ang) + v * math.sin(ang)) * r
			local t = -u * math.sin(ang) + v * math.cos(ang)
			atts[i].CFrame = along(p, t)
		end
		for _, b in beams do
			b.CurveSize0 = r * 0.5523
			b.CurveSize1 = r * 0.5523
		end
	end
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		local e = 1 - (1 - k) ^ 3
		place(r0 + (r1 - r0) * e)
		local w = width * (1 - k * 0.85)
		for _, b in beams do
			b.Width0, b.Width1 = w, w
			fade(b, k * k)
		end
		return k < 1
	end, function()
		for _, b in beams do
			b:Destroy()
		end
		for _, a in atts do
			a:Destroy()
		end
	end)
end

-- Impact lines: sharp spikes bursting out of a hit, gone in a blink.
function CombatFx.impactLines(at: Vector3, n: number, len: number, color: Color3, width: number)
	if not cameraNear(at, 160) then
		return
	end
	local items = {}
	for _ = 1, count(n) do
		local d = rng:NextUnitVector()
		d = (d + Vector3.new(0, 0.25, 0)).Unit
		local a0, a1 = att(CFrame.new(at)), att(CFrame.new(at))
		local b = beam(a0, a1, color, width, 0, 1)
		b.Segments = 1
		table.insert(items, { a0 = a0, a1 = a1, b = b, d = d, l = len * rng:NextNumber(0.6, 1.2) })
	end
	local dur = 0.16
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		local e = 1 - (1 - k) ^ 2
		for _, it in items do
			it.a0.Position = at + it.d * (0.4 + it.l * 0.75 * e)
			it.a1.Position = at + it.d * (0.6 + it.l * (0.35 + 0.65 * e))
			it.b.Width0 = width * (1 - k)
			fade(it.b, k * 0.8)
		end
		return k < 1
	end, function()
		for _, it in items do
			it.b:Destroy()
			it.a0:Destroy()
			it.a1:Destroy()
		end
	end)
end

-- Crackling energy: jagged arcs that flicker into new shapes a few times, then die.
function CombatFx.crackle(at: Vector3, n: number, len: number, color: Color3, dur: number?)
	if not cameraNear(at, 140) then
		return
	end
	dur = dur or 0.2
	local bolts = {}
	for _ = 1, count(n) do
		local dir = rng:NextUnitVector()
		local pts = {}
		for _ = 0, 3 do
			table.insert(pts, att(CFrame.new(at)))
		end
		local bs = {}
		for j = 1, 3 do
			local b = beam(pts[j], pts[j + 1], if j == 1 then Color3.new(1, 1, 1) else color, 0.14, 0.08, 1)
			b.Segments = 1
			table.insert(bs, b)
		end
		table.insert(bolts, { dir = dir, pts = pts, bs = bs, len = len * rng:NextNumber(0.6, 1.1) })
	end
	local function shape(bolt)
		local side = bolt.dir:Cross(Vector3.yAxis)
		side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
		local up = side:Cross(bolt.dir).Unit
		for j, a in bolt.pts do
			local t = (j - 1) / 3
			local jit = if j == 1 then Vector3.zero else (side * rng:NextNumber(-1, 1) + up * rng:NextNumber(-1, 1)) * bolt.len * 0.22
			a.Position = at + bolt.dir * (0.3 + bolt.len * t) + jit
		end
	end
	local nextShape = 0
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		if age >= nextShape then
			nextShape = age + 0.045
			for _, bolt in bolts do
				shape(bolt)
			end
		end
		for _, bolt in bolts do
			for _, b in bolt.bs do
				fade(b, k ^ 1.5)
			end
		end
		return k < 1
	end, function()
		for _, bolt in bolts do
			for _, b in bolt.bs do
				b:Destroy()
			end
			for _, a in bolt.pts do
				a:Destroy()
			end
		end
	end)
end

-- A thick ring of dust and smoke rolling out across the ground: a circle of puff emitters, each
-- aimed outward and a little up, so the smoke rolls away from the hit like a wave.
function CombatFx.dustRing(ground: Vector3, radius: number, color: Color3?)
	if not cameraNear(ground, 180) then
		return
	end
	local slow = workspace:GetAttribute("FxSlowmo") or 1
	local holder = Instance.new("Part")
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch, holder.CastShadow = true, false, false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.one * 0.2
	holder.CFrame = CFrame.new(ground + Vector3.new(0, 0.4, 0))
	holder.Parent = deps.fxFolder
	local dust = color or Color3.fromRGB(205, 192, 168)
	local spokes = count(10)
	for i = 1, spokes do
		local ang = (i / spokes) * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		local dir = Vector3.new(math.cos(ang), 0.12, math.sin(ang)).Unit
		local a = Instance.new("Attachment")
		-- an emitter on an attachment fires along the attachment's own Front (-Z) when told Front
		a.CFrame = CFrame.lookAt(dir * radius * 0.2, dir * radius)
		a.Parent = holder
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = FxTextures.uri("smoke_flipbook")
		pe.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		pe.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		pe.Rotation = NumberRange.new(0, 360)
		pe.Color = ColorSequence.new(dust)
		pe.EmissionDirection = Enum.NormalId.Front
		pe.SpreadAngle = Vector2.new(14, 8)
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, radius * 0.35), NumberSequenceKeypoint.new(1, radius * 0.9) })
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.55, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.6, 0.95)
		pe.Speed = NumberRange.new(radius * 3.4, radius * 4.2)
		pe.Drag = 6
		pe.Acceleration = Vector3.new(0, 1.5, 0)
		pe.RotSpeed = NumberRange.new(-70, 70)
		pe.Rotation = NumberRange.new(0, 360)
		pe.LightInfluence = 0.5
		-- the built-in smoke sprite is soft, so it is pushed bright and opaque to read as thick dust
		pe.Brightness = 1.4
		pe.Enabled = false
		-- follows the Studio slow-motion check like the rest of the effects
		pe.TimeScale = 1 / slow
		pe.Parent = a
		pe:Emit(if quality > 0.5 then 5 else 3)
	end
	task.delay(1.2 * slow, function()
		holder:Destroy()
	end)
end

-- The big hit: a white-gold core flash, crackling energy, a dust ring rolling out along the ground
-- and faint ripples on it.
function CombatFx.superImpact(at: Vector3, color: Color3, size: number)
	if not cameraNear(at, 180) then
		return
	end
	local gold = Color3.fromRGB(255, 236, 180)
	local core = Instance.new("Part")
	core.Shape = Enum.PartType.Ball
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
	core.Material = Enum.Material.Neon
	core.Color = gold
	core.Size = Vector3.one * 0.4
	core.CFrame = CFrame.new(at)
	core.Parent = deps.fxFolder
	local light = Instance.new("PointLight")
	light.Color = gold
	light.Range = 10 * size
	light.Brightness = 4
	light.Shadows = false
	light.Parent = core
	run(function(age)
		local k = math.clamp(age / 0.2, 0, 1)
		local grow = math.min(1, age / 0.05)
		core.Size = Vector3.one * (0.4 + 2.2 * size * grow * (1 - k * 0.6))
		core.Transparency = math.max(0, k * 1.15 - 0.1)
		core.Color = gold:Lerp(Color3.new(1, 1, 1), 1 - k)
		light.Brightness = 4 * (1 - k)
		return k < 1
	end, function()
		core:Destroy()
	end)
	CombatFx.crackle(at, 5, 2.6 * size, color:Lerp(gold, 0.4), 0.22)
	local g = deps.MobFx and deps.MobFx.groundBelow(at)
	if g then
		CombatFx.dustRing(g, 3.2 * size)
		CombatFx.ring(g + Vector3.new(0, 0.12, 0), 1, 6 * size, 0.5, Color3.fromRGB(235, 240, 255), 0.18, true)
		task.delay(0.09, function()
			CombatFx.ring(g + Vector3.new(0, 0.12, 0), 0.8, 8.5 * size, 0.7, Color3.fromRGB(235, 240, 255), 0.1, true)
		end)
	end
end

---------------------------------------------------------------------------------------------------
-- Slash crescents, drawn live along the blade's path while a cut's trail is on.
local DEFAULT_EDGE = Color3.fromRGB(150, 205, 255)
local function edgeColor(weaponId: string?): Color3
	if weaponId == "StoneBlade" or weaponId == nil then
		return DEFAULT_EDGE
	end
	local def = Config.Items[weaponId]
	return if def then def.color:Lerp(Color3.new(1, 1, 1), 0.15) else DEFAULT_EDGE
end
CombatFx.edgeColor = edgeColor

local arcs: { [Model]: any } = {}
local FADE = 0.2

local function finishArc(arc)
	if arc.finished then
		return
	end
	arc.finished = true
	local pts = arc.pts
	local n = #pts
	if n < 3 then
		for _, b in arc.beams do
			b:Destroy()
		end
		for _, a in arc.atts do
			a:Destroy()
		end
		return
	end
	-- final crescent profile: thin at both ends, thickest a little past the middle
	local function prof(u: number): number
		return math.sin(math.pi * math.clamp(u, 0, 1) ^ 0.8) ^ 0.75
	end
	local segs = arc.segs
	local HAZE = FADE * 1.9
	run(function(age)
		local k = math.clamp(age / FADE, 0, 1)
		local kh = math.clamp(age / HAZE, 0, 1)
		local thin = 1 - k ^ 1.4
		for i, s in segs do
			local uh0, uh1 = (i - 1) / (n - 1), i / (n - 1)
			-- the haze swells a little as it fades, like smoke left in the air
			s.haze.Width0 = arc.hazeW * prof(uh0) * (1 + kh * 0.5)
			s.haze.Width1 = arc.hazeW * prof(uh1) * (1 + kh * 0.5)
			fade(s.haze, 0.8 + 0.2 * kh)
			local u0, u1 = (i - 1) / (n - 1), i / (n - 1)
			-- the crescent also wipes away from its tail toward the leading end
			local wipe0 = math.clamp((u0 - k * 1.3) * 4 + 1, 0, 1)
			local wipe1 = math.clamp((u1 - k * 1.3) * 4 + 1, 0, 1)
			s.core.Width0 = arc.coreW * prof(u0) * thin * wipe0
			s.core.Width1 = arc.coreW * prof(u1) * thin * wipe1
			s.glow.Width0 = arc.glowW * prof(u0) * thin * wipe0
			s.glow.Width1 = arc.glowW * prof(u1) * thin * wipe1
			fade(s.glow, 0.5 + 0.5 * k)
			fade(s.core, k * k)
		end
		return kh < 1
	end, function()
		for _, b in arc.beams do
			b:Destroy()
		end
		for _, a in arc.atts do
			a:Destroy()
		end
	end)
	-- wind arcs: thin echoes of the cut, pushed out from the swordsman a beat later
	local root = arc.char:FindFirstChild("HumanoidRootPart")
	if root and quality > 0.45 and arc.scale >= 1 then
		for e = 1, 2 do
			task.delay(0.03 * e, function()
				local push = 0.45 * e
				local eatts, ebeams = {}, {}
				for i, p in pts do
					local out = (p - root.Position) * Vector3.new(1, 0.6, 1)
					out = if out.Magnitude > 0.05 then out.Unit else Vector3.zero
					local q = p + out * push
					local nxt = pts[math.min(n, i + 1)]
					local prv = pts[math.max(1, i - 1)]
					table.insert(eatts, att(along(q, nxt - prv)))
				end
				for i = 1, n - 1 do
					local b = beam(eatts[i], eatts[i + 1], Color3.new(1, 1, 1), arc.coreW * 0.4, arc.coreW * 0.4, 1)
					local l = (pts[i + 1] - pts[i]).Magnitude / 3
					b.CurveSize0, b.CurveSize1 = l, l
					table.insert(ebeams, b)
				end
				run(function(age)
					local k = math.clamp(age / 0.2, 0, 1)
					for i, b in ebeams do
						local u0, u1 = (i - 1) / (n - 1), i / (n - 1)
						b.Width0 = arc.coreW * 0.45 * prof(u0) * (1 - k)
						b.Width1 = arc.coreW * 0.45 * prof(u1) * (1 - k)
						fade(b, 0.25 + 0.75 * k)
					end
					return k < 1
				end, function()
					for _, b in ebeams do
						b:Destroy()
					end
					for _, a in eatts do
						a:Destroy()
					end
				end)
			end)
		end
	end
end

local function newArc(char: Model, tip: Attachment, base: Attachment, scale: number)
	local len = (tip.WorldPosition - base.WorldPosition).Magnitude
	local w = char:FindFirstChild("Weapon")
	local edge = edgeColor(w and w:GetAttribute("Id"))
	return {
		char = char, tip = tip, base = base, edge = edge, mesh = SlashMesh.available(),
		pts = {}, atts = {}, segs = {}, beams = {},
		coreW = len * 0.15 * scale, glowW = len * 0.4 * scale, hazeW = len * 0.85 * scale,
		max = count(18) + 4, scale = scale,
	}
end

local function addPoint(arc, p: Vector3)
	local pts, atts = arc.pts, arc.atts
	table.insert(pts, p)
	local n = #pts
	local a = att(CFrame.new(p))
	table.insert(atts, a)
	table.insert(arc.beams, a)
	if n >= 2 then
		-- with a mesh smear carrying the body of the cut, the beams only add a crisp edge and a halo
		-- (the wide smoky haze is dropped: as one flat beam per segment it shows as pale panels
		-- wherever the swing curls, and the smear's own soft body already does its job)
		if arc.mesh and n == 2 then
			arc.coreW *= 0.55
			arc.glowW *= 0.6
			arc.hazeW = 0
		end
		local core = beam(atts[n - 1], a, Color3.new(1, 1, 1), arc.coreW, arc.coreW, 1)
		local glow = beam(atts[n - 1], a, arc.edge, arc.glowW, arc.glowW, 0.85)
		glow.ZOffset = -0.05
		fade(glow, 0.5)
		-- a soft, smoky band behind the sharp cut, slower to fade
		local haze = beam(atts[n - 1], a, Color3.fromRGB(226, 232, 242), arc.hazeW, arc.hazeW, 0.25)
		haze.ZOffset = -0.1
		fade(haze, 0.8)
		table.insert(arc.segs, { core = core, glow = glow, haze = haze })
		table.insert(arc.beams, core)
		table.insert(arc.beams, glow)
		table.insert(arc.beams, haze)
		if n == 2 then
			core.Width0, glow.Width0, haze.Width0 = 0, 0, 0
		end
	end
	-- smooth the path: each point's tangent looks at its neighbours (Catmull-Rom)
	for i = math.max(1, n - 1), n do
		local prev = pts[math.max(1, i - 1)]
		local nxt = pts[math.min(n, i + 1)]
		atts[i].CFrame = along(pts[i], nxt - prev)
	end
	for i = math.max(1, n - 2), n - 1 do
		local s = arc.segs[i]
		if s then
			local l = (pts[i + 1] - pts[i]).Magnitude / 3
			s.core.CurveSize0, s.core.CurveSize1 = l, l
			s.glow.CurveSize0, s.glow.CurveSize1 = l, l
			s.haze.CurveSize0, s.haze.CurveSize1 = l, l
		end
	end
end

local function sampleArc(arc)
	local tip, base = arc.tip, arc.base
	if not tip.Parent or not base.Parent then
		return
	end
	local p = base.WorldPosition:Lerp(tip.WorldPosition, 0.82)
	local last = arc.pts[#arc.pts]
	if last and (p - last).Magnitude < 0.3 then
		return
	end
	if #arc.pts >= arc.max then
		-- a long cut (a spin): close this crescent and chain a new one from here
		local char = arc.char
		finishArc(arc)
		local nxt = newArc(char, tip, base, arc.scale)
		arcs[char] = nxt
		addPoint(nxt, last)
		addPoint(nxt, p)
		return
	end
	addPoint(arc, p)
end

-- Poses tells us when a cut's trail turns on and off for any character.
function CombatFx.onTrail(char: Model, on: boolean)
	local old = arcs[char]
	if old then
		arcs[char] = nil
		finishArc(old)
		SlashMesh.stop(char)
	end
	Slash3D.stop(char)
	if not on or not deps then
		return
	end
	local w = char:FindFirstChild("Weapon")
	local handle = w and w.PrimaryPart
	local trail = handle and handle:FindFirstChildOfClass("Trail")
	if not trail or not trail.Attachment0 or not trail.Attachment1 then
		return
	end
	if not cameraNear(handle.Position, 140) then
		return
	end
	local clip = deps.Poses.clips[char]
	local pose = clip and clip.pose
	-- gathering chops leave a fainter, narrower cut than fighting
	local scale = if pose == deps.Poses.LIB.chop then 0.55 else 1
	-- (Claude, task 013) swords cut in 3D: Slash3D sweeps Codex's three silk bands as volumes along the blade's
	-- real path; the flat crescent, flat smear and flat Silk trails below are the fallback when it can't run
	if quality > 0.4 and w:GetAttribute("Id") and Slash3D.start(char, trail.Attachment1, trail.Attachment0, w:GetAttribute("Id"), scale) then
		return
	end
	arcs[char] = newArc(char, trail.Attachment1, trail.Attachment0, scale)
	if quality > 0.4 then
		SlashMesh.start(char, trail.Attachment1, trail.Attachment0, arcs[char].edge, scale)
	end
	sampleArc(arcs[char])
end

RunService.RenderStepped:Connect(function()
	for char, arc in arcs do
		if not char.Parent then
			arcs[char] = nil
			finishArc(arc)
		else
			sampleArc(arc)
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- Hits
local function finisherFor(attacker): boolean
	local char = typeof(attacker) == "Instance" and attacker:IsA("Player") and attacker.Character
	local clip = char and deps.Poses.clips[char]
	return clip ~= nil and clip.pose.combo == deps.Poses.COMBO and not clip.pose.fist
end

-- true when this hit gets the full-screen impact frame (the local player's combo finisher, flashes on):
-- other hit effects (the starter sword's strokes) stand aside so the two never stack
function CombatFx.fullScreenFinisher(attacker): boolean
	return flashesOn and attacker == player and finisherFor(attacker)
end

-- a = hit position, c = enemy model, d = attacker (Player), e = critical/heavy
function CombatFx.hit(a: Vector3, c, d, e)
	-- each sword's own drawn hit (Codex's Combat40 flipbooks); the older spark burst only if a sheet can't load
	if not CombatFlipbook.swordHit(a, d, e) then
		task.defer(function()
			require(script.Parent.LivingVFX).hit(a, d, e)
		end)
	end
	local w = typeof(d) == "Instance" and d:IsA("Player") and d.Character and d.Character:FindFirstChild("Weapon")
	local edge = edgeColor(w and w:GetAttribute("Id"))
	local fist = not w
	local fin = finisherFor(d)
	local heavy = e or fin
	local mine = d == player
	-- impact spikes: white for a normal cut, gold for a critical
	local spike = if e then Color3.fromRGB(255, 214, 140) else Color3.new(1, 1, 1)
	CombatFx.impactLines(a, if heavy then 9 else 6, if heavy then 3.4 else 2.2, spike, if heavy then 0.32 else 0.22)
	CombatFx.ring(a, 0.4, if heavy then 4.2 else 2.6, if heavy then 0.26 else 0.18, if fist then Color3.fromRGB(255, 236, 200) else edge, if heavy then 0.32 else 0.2)
	-- the combo's last cut throws a crescent of air through the target
	local root = typeof(d) == "Instance" and d:IsA("Player") and d.Character and d.Character:FindFirstChild("HumanoidRootPart")
	if fin and not fist and root and quality > 0.4 then
		local from = root.Position + Vector3.new(0, 0.4, 0)
		local flat = (a - from) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.1 then
			local cf = CFrame.lookAt(from, from + flat) * CFrame.Angles(0, 0, math.rad(-35))
			SlashMesh.crescent(cf, 2.4, edge, 0.36, 9)
		end
	end
	if heavy then
		-- the big hit: core flash, crackling energy, a dust ring and ripples, a second slower ring,
		-- grit flung off the ground, and a glassy crack on top of the hit sound
		CombatFx.superImpact(a, edge, if fin then 1.2 else 0.9)
		task.delay(0.05, function()
			CombatFx.ring(a, 1, 5.5, 0.34, Color3.new(1, 1, 1), 0.14)
		end)
		local g = deps.MobFx and deps.MobFx.groundBelow(a)
		if g and quality > 0.4 then
			deps.MobFx.flingDebris(g, count(5), Color3.fromRGB(120, 112, 100), 22, 0.35)
		end
		deps.Sfx.glassCrack(a, if mine then 1 else 0.6)
	end
	if mine and heavy then
		-- the finisher landing a critical is the one hit that gets a full impact frame
		if fin and e then
			CombatFx.impactFrame(a)
		else
			CombatFx.flash(if fin then 0.5 else 0.4)
		end
		deps.addShake(if fin then 0.55 else 0.4)
	end
end

-- how long the local player's swing freezes on a hit (Client reads this)
function CombatFx.hitStop(e): number
	if finisherFor(player) then
		return if e then 0.15 else 0.12
	end
	return if e then 0.11 else 0.065
end

---------------------------------------------------------------------------------------------------
-- Ability set pieces. Each follows the caster's root for as long as the move lasts.
local ABILITY_COLORS = {
	GaleDash = Color3.fromRGB(140, 230, 255),
	Cyclone = Color3.fromRGB(190, 240, 200),
	Skyfall = Color3.fromRGB(255, 190, 120),
}

-- a straight cut hanging in the air between two points: a hairline first, then the slash snaps
-- wide and bright, then thins away
local function cutLine(a: Vector3, b: Vector3, color: Color3, width: number, delay: number, life: number)
	if (b - a).Magnitude < 0.5 then
		return
	end
	local dir = b - a
	local a0, a1 = att(along(a, dir)), att(along(b, dir))
	local core = beam(a0, a1, Color3.new(1, 1, 1), 0, 0, 1)
	local glow = beam(a0, a1, color, 0, 0, 0.9)
	glow.ZOffset = -0.05
	core.Segments, glow.Segments = 1, 1
	-- full width along the cut, with both ends faded out so it reads as sharp
	local function taper(bm: Beam, w: number)
		bm.Width0, bm.Width1 = w, w
		bm.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.1),
			NumberSequenceKeypoint.new(0.85, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
	run(function(age)
		if age < delay then
			-- the hairline: the cut is there before it opens
			taper(core, 0.05)
			taper(glow, 0)
			return true
		end
		local k = math.clamp((age - delay) / life, 0, 1)
		local snap = if k < 0.12 then k / 0.12 else 1 - (k - 0.12) / 0.88
		taper(core, width * 0.35 * snap)
		taper(glow, width * snap)
		return k < 1
	end, function()
		core:Destroy()
		glow:Destroy()
		a0:Destroy()
		a1:Destroy()
	end)
end

-- glowing ghosts of the body left behind on a fast move
local function afterimage(char: Model, color: Color3, life: number)
	local ghosts = {}
	for _, bp in char:GetChildren() do
		if bp:IsA("BasePart") and bp.Name ~= "HumanoidRootPart" and bp.Transparency < 0.9 then
			local g = Instance.new("Part")
			g.Anchored, g.CanCollide, g.CanQuery, g.CanTouch, g.CastShadow = true, false, false, false, false
			g.Material = Enum.Material.Neon
			g.Color = color
			g.Size = bp.Size
			g.CFrame = bp.CFrame
			g.Transparency = 0.45
			g.Parent = deps.fxFolder
			table.insert(ghosts, g)
		end
	end
	run(function(age)
		local k = math.clamp(age / life, 0, 1)
		for _, g in ghosts do
			g.Transparency = 0.45 + 0.55 * k
		end
		return k < 1
	end, function()
		for _, g in ghosts do
			g:Destroy()
		end
	end)
end

-- wind ribbons spiralling up around a point that moves with the caster
local function spiral(root: BasePart, radius: number, height: number, dur: number, color: Color3, ribbons: number)
	local items = {}
	local N = 6
	for r = 1, ribbons do
		local pts = {}
		for _ = 1, N do
			table.insert(pts, att(CFrame.new(root.Position)))
		end
		local bs = {}
		for j = 1, N - 1 do
			local b = beam(pts[j], pts[j + 1], if r % 2 == 0 then Color3.new(1, 1, 1) else color, 0.3, 0.3, 1)
			b.Segments = 4
			table.insert(bs, b)
		end
		table.insert(items, { pts = pts, bs = bs, phase = (r - 1) / ribbons * math.pi * 2, rise = rng:NextNumber(0.85, 1.15) })
	end
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		if not root.Parent then
			return false
		end
		local base = root.Position - Vector3.new(0, 2.6, 0)
		for _, it in items do
			for j, a in it.pts do
				local u = (j - 1) / (N - 1)
				-- each ribbon is a short arc of a helix that sweeps round fast and climbs
				local ang = it.phase + age * 14 + u * 1.6
				local rr = radius * (0.55 + 0.45 * u) * (1 - 0.25 * k)
				local y = (u * 0.6 + k * 0.6) * height * it.rise
				local p = base + Vector3.new(math.cos(ang) * rr, y, math.sin(ang) * rr)
				local t = Vector3.new(-math.sin(ang), 0.25, math.cos(ang))
				a.CFrame = along(p, t)
			end
			for j, b in it.bs do
				local l = (it.pts[j + 1].Position - it.pts[j].Position).Magnitude / 3
				b.CurveSize0, b.CurveSize1 = l, l
				local u0, u1 = (j - 1) / (N - 1), j / (N - 1)
				local w = 0.38 * (1 - k * 0.6)
				b.Width0 = w * math.sin(math.pi * u0)
				b.Width1 = w * math.sin(math.pi * u1)
				fade(b, 0.15 + 0.85 * k * k)
			end
		end
		return k < 1
	end, function()
		for _, it in items do
			for _, b in it.bs do
				b:Destroy()
			end
			for _, a in it.pts do
				a:Destroy()
			end
		end
	end)
end

-- air rushing in toward a point (the pull of a whirlwind): streaks that start wide and close in
local function inrush(center: Vector3, radius: number, n: number, color: Color3, dur: number)
	local items = {}
	for _ = 1, count(n) do
		local ang = rng:NextNumber(0, math.pi * 2)
		local d = Vector3.new(math.cos(ang), rng:NextNumber(-0.1, 0.35), math.sin(ang)).Unit
		local a0, a1 = att(CFrame.new(center)), att(CFrame.new(center))
		local b = beam(a0, a1, color, 0.16, 0, 1)
		b.Segments = 1
		table.insert(items, { a0 = a0, a1 = a1, b = b, d = d, r = radius * rng:NextNumber(0.8, 1.15) })
	end
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		local e = k * k
		for _, it in items do
			local outer = it.r * (1 - e * 0.85)
			it.a0.Position = center + it.d * outer
			it.a1.Position = center + it.d * (outer - 2.4 * (1 - k * 0.5))
			fade(it.b, 0.2 + 0.8 * k)
		end
		return k < 1
	end, function()
		for _, it in items do
			it.b:Destroy()
			it.a0:Destroy()
			it.a1:Destroy()
		end
	end)
end

-- a four-pointed star glint, for the top of Skyfall's leap
local function glint(at: Vector3, size: number, color: Color3, dur: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local cf = CFrame.lookAt(cam.CFrame.Position, at)
	local arms = {}
	for i, dir in { cf.RightVector, cf.UpVector } do
		local len = size * (if i == 2 then 1.3 else 1)
		local a0, a1 = att(along(at - dir * len, dir)), att(along(at + dir * len, dir))
		local b = beam(a0, a1, Color3.new(1, 1, 1), 0, 0, 1)
		b.Segments = 1
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
		table.insert(arms, { a0 = a0, a1 = a1, b = b })
	end
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		local w = math.sin(math.pi * k) * size * 0.22
		for _, arm in arms do
			arm.b.Width0, arm.b.Width1 = w, w
		end
		return k < 1
	end, function()
		for _, arm in arms do
			arm.b:Destroy()
			arm.a0:Destroy()
			arm.a1:Destroy()
		end
	end)
	CombatFx.ring(at, 0.3, size * 0.8, dur * 0.8, color, 0.12)
end

-- a column of light falling with the caster (Skyfall's dive)
local function fallStreak(root: BasePart, color: Color3, dur: number)
	local top = att(CFrame.new(root.Position))
	local bottom = att(CFrame.new(root.Position))
	local core = beam(top, bottom, Color3.new(1, 1, 1), 0.2, 0.7, 1)
	local glow = beam(top, bottom, color, 0.8, 2.2, 0.9)
	glow.ZOffset = -0.05
	core.Segments, glow.Segments = 1, 1
	local startY = root.Position.Y
	run(function(age)
		local k = math.clamp(age / dur, 0, 1)
		if not root.Parent then
			return false
		end
		local p = root.Position
		bottom.WorldPosition = p
		top.WorldPosition = Vector3.new(p.X, math.max(startY, p.Y + 2) + 2, p.Z)
		fade(core, 0.1 + 0.4 * k)
		fade(glow, 0.45 + 0.4 * k)
		return k < 1
	end, function()
		core:Destroy()
		glow:Destroy()
		top:Destroy()
		bottom:Destroy()
	end)
end

function CombatFx.ability(p: Player, id: string)
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not deps or not root or not cameraNear(root.Position, 200) then
		return
	end
	local color = ABILITY_COLORS[id] or Color3.new(1, 1, 1)
	local mine = p == player
	if id == "GaleDash" then
		-- push-off dust, speed lines, afterimages along the path, then the cut opens behind you
		local start = root.Position
		local g0 = deps.MobFx.groundBelow(start)
		if g0 then
			CombatFx.dustRing(g0, 1.6)
		end
		if mine then
			CombatFx.speedLines(0.32, color)
		end
		for i = 0, count(4) - 1 do
			task.delay(i * 0.05, function()
				if char.Parent then
					afterimage(char, color, 0.28)
				end
			end)
		end
		task.delay(0.25, function()
			if not root.Parent then
				return
			end
			local finish = root.Position
			cutLine(start, finish, color, 1.4, 0.08, 0.32)
			task.delay(0.08, function()
				CombatFx.impactLines(finish, 7, 2.4, Color3.new(1, 1, 1), 0.24)
				CombatFx.ring(finish, 0.4, 3.2, 0.22, color, 0.24)
				if mine then
					CombatFx.flash(0.35)
				end
			end)
			-- skid: dust kicked up where you stop
			local g1 = deps.MobFx.groundBelow(finish)
			if g1 then
				CombatFx.dustRing(g1, 1.3)
			end
		end)
	elseif id == "Cyclone" and AbilityFx.ready() and quality > 0.3 then
		-- the mesh set piece: blade rings on the real tip, a tornado, dust, leaves and the release
		AbilityFx.cyclone(char, color, mine)
		for i = 0, 2 do
			task.delay(i * 0.3, function()
				if mine and root.Parent then
					deps.addShake(0.16)
				end
			end)
		end
	elseif id == "Skyfall" and AbilityFx.ready() and quality > 0.3 then
		AbilityFx.skyfall(char, color, mine)
		if mine then
			task.delay(0.42, function()
				CombatFx.speedLines(0.2, color)
			end)
		end
		task.delay(0.6, function()
			if not root.Parent then
				return
			end
			local g = deps.MobFx.groundBelow(root.Position) or (root.Position - Vector3.new(0, 3, 0))
			deps.MobFx.groundCracks(g, 8, color, count(9))
			deps.Sfx.glassCrack(g, if mine then 1 else 0.6)
			if mine then
				CombatFx.impactFrame(g + Vector3.new(0, 1, 0))
			end
		end)
	elseif id == "Cyclone" then
		-- wind ribbons spiral up around you while air rushes in; each of the three hits cuts a
		-- full ring through everything around you
		local radius = 11
		spiral(root, 4.5, 7, 1.05, color, if quality > 0.5 then 4 else 2)
		local g0 = deps.MobFx.groundBelow(root.Position)
		if g0 then
			CombatFx.dustRing(g0, 2.4)
		end
		for i = 0, 2 do
			task.delay(i * 0.3, function()
				if not root.Parent then
					return
				end
				local c = root.Position
				inrush(c, radius, 10, Color3.new(1, 1, 1), 0.28)
				local g = deps.MobFx.groundBelow(c) or (c - Vector3.new(0, 2.6, 0))
				CombatFx.ring(g + Vector3.new(0, 1.2, 0), 1.5, radius, 0.3, Color3.new(1, 1, 1), 0.3, true)
				CombatFx.ring(g + Vector3.new(0, 0.5, 0), 1, radius * 0.8, 0.36, color, 0.5, true)
				if mine then
					deps.addShake(0.18)
				end
			end)
		end
	elseif id == "Skyfall" then
		-- launch: a burst of dust and a ring; apex: a star glint; the dive: a falling column of light;
		-- the landing: a huge impact - core flash, cracks, debris, dust, double shockwave - and the
		-- impact frame for whoever cast it
		local g0 = deps.MobFx.groundBelow(root.Position)
		if g0 then
			CombatFx.dustRing(g0, 2.6)
			CombatFx.ring(g0 + Vector3.new(0, 0.15, 0), 0.8, 5, 0.35, Color3.new(1, 1, 1), 0.2, true)
		end
		task.delay(0.42, function()
			if root.Parent then
				glint(root.Position + Vector3.new(0, 1, 0), 3.2, color, 0.22)
				fallStreak(root, color, 0.24)
			end
		end)
		task.delay(0.62, function()
			if not root.Parent then
				return
			end
			local g = deps.MobFx.groundBelow(root.Position) or (root.Position - Vector3.new(0, 3, 0))
			CombatFx.superImpact(g + Vector3.new(0, 1, 0), color, 1.7)
			CombatFx.impactLines(g + Vector3.new(0, 1, 0), 12, 4.5, Color3.fromRGB(255, 226, 170), 0.36)
			task.delay(0.1, function()
				CombatFx.ring(g + Vector3.new(0, 0.3, 0), 2, 13, 0.55, color, 0.45, true)
			end)
			deps.MobFx.groundCracks(g, 7, color, count(7))
			if quality > 0.4 then
				deps.MobFx.flingDebris(g, count(8), Color3.fromRGB(120, 112, 100), 26, 0.5)
			end
			deps.Sfx.glassCrack(g, if mine then 1 else 0.6)
			if mine then
				CombatFx.impactFrame(g + Vector3.new(0, 1, 0))
			end
		end)
	end
end

---------------------------------------------------------------------------------------------------
function CombatFx.init(d)
	deps = d
	SlashMesh.init()
	Slash3D.init()
	CombatFlipbook.init(d.Remotes)
	AbilityFx.init(d)
	if d.sideButton then
		local btn
		btn = d.sideButton("Flashes", if flashesOn then "on" else "off", 8, function()
			flashesOn = not flashesOn
			local hint = btn and btn:FindFirstChild("Hint")
			if hint then
				hint.Text = if flashesOn then "on" else "off"
			end
		end)
		-- monster attack warnings: "subtle" marks only the exact reach on the ground (the beasts' own
		-- wind-ups carry the warning); "clear" shows bold filled zones for anyone who wants them
		local wbtn
		wbtn = d.sideButton("Warnings", AbilityFx.warnings(), 9, function()
			AbilityFx.setWarnings(if AbilityFx.warnings() == "clear" then "subtle" else "clear")
			local hint = wbtn and wbtn:FindFirstChild("Hint")
			if hint then
				hint.Text = AbilityFx.warnings()
			end
		end)
	end
	d.Remotes.Combat.OnClientEvent:Connect(function(kind, a, b, c, dd, e)
		if kind == "hit" and typeof(a) == "Vector3" then
			CombatFx.hit(a, c, dd, e)
		end
	end)
	-- Studio checks only: setting workspace attribute FxTest to an effect's name plays it in front of
	-- the local player ("impactFrame", "flash", "superImpact", "speedLines", "ability:<id>")
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("FxTest"):Connect(function()
			local name = workspace:GetAttribute("FxTest")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if type(name) ~= "string" or name == "" or not root then
				return
			end
			local at = root.Position + root.CFrame.LookVector * 4 + Vector3.new(0, 1.5, 0)
			if name == "impactFrame" then
				CombatFx.impactFrame(at)
			elseif name == "flash" then
				CombatFx.flash(0.6)
			elseif name == "superImpact" then
				CombatFx.superImpact(at, DEFAULT_EDGE, 1.2)
			elseif name == "speedLines" then
				CombatFx.speedLines(0.4)
			elseif string.sub(name, 1, 8) == "ability:" and CombatFx.ability then
				CombatFx.ability(player, string.sub(name, 9))
			end
		end)
	end
end

return CombatFx
