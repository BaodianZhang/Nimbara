--!strict
-- LanternFx (client): every player's lantern, and the shrine lanterns set down on the ground.
--
--   Carried: the lantern each player carries (player attribute Lantern) hangs from a short cord at their left hip
--     and swings as they move: its own model (Meshes/Lantern<Id>, made in tools/blender/lanterns.py) with a Neon
--     glow mesh, a soft camera-facing halo, a flickering light, the lantern's own effect (petals, fireflies, moon
--     motes, cinders, wisps, sparks) and, for the finer lanterns, light trails circling it.
--   Placed: workspace.PlacedLanterns markers (src/server/Lanterns.luau) become a shrine lantern that floats above a
--     circle of light: it rises into place with a shock ring, bobs and turns slowly, sends a soft shaft of light
--     down to the circle and is circled by light trails. Each shrine lantern has its own aura (embers, a warding
--     dome, sparks, falling stars). It gutters in its last seconds, then lifts away and fades.
--   Buffed: a player standing in a circle (attribute LanternBuffs) gets motes in the buff's colour; you also see
--     small badges above your hotbar saying what the circle gives you.
--   Placing: L, or the round lantern button left of the hotbar (shown while a shrine lantern is carried), with
--     its cooldown drawn on it.
-- The Menu's Lanterns page is LanternPage.luau.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Nimbara")
local L = require(Shared:WaitForChild("Lanterns"))
local BM = require(Shared:WaitForChild("BlenderMesh"))
local Meshes = Shared:WaitForChild("Meshes")
local Remotes = Shared:WaitForChild("Remotes")
local here = script.Parent
local FxTextures = require(here:WaitForChild("FxTextures"))
local Quality = require(here:WaitForChild("Quality"))
local Sfx = require(here:WaitForChild("Sfx"))
local GameMenu = require(here:WaitForChild("GameMenu"))
local LanternPage = require(here:WaitForChild("LanternPage"))

local player = Players.LocalPlayer
local request = Remotes:WaitForChild("LanternRequest") :: RemoteFunction

local fx = Instance.new("Folder")
fx.Name = "LanternFx"
fx.Parent = workspace

local BUFF_COLOR = {
	Hearth = Color3.fromRGB(255, 186, 110),
	Ward = Color3.fromRGB(130, 206, 255),
	Valor = Color3.fromRGB(255, 120, 96),
	Moonlight = Color3.fromRGB(206, 190, 255),
}

local rng = Random.new()

---------------------------------------------------------------------------------------------------
-- model templates: built once per colour, then cloned (static meshes give their budget back)
local templates: { [string]: any } = {}

-- returns the template or nil while it is still building (callers try again next frame)
local function template(key: string, mesh: string, recolor: ((Color3) -> Color3)?, material: Enum.Material?)
	local t = templates[key]
	if t then
		return if t.part then t else nil
	end
	t = { building = true }
	templates[key] = t
	task.spawn(function()
		local data = require(Meshes:WaitForChild(mesh) :: ModuleScript) :: any
		local opts: any = { static = true, material = material }
		if recolor then
			opts.recolor = recolor
			opts.tintKey = key
		end
		local ok, part, live = pcall(BM.build, data, CFrame.new(), nil, opts)
		if not ok or not part or (live and live.stub) then
			task.wait(3) -- out of mesh budget for a moment: try again
			templates[key] = nil
			return
		end
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		part.CastShadow = false
		if material == Enum.Material.Neon then
			part.Transparency = tonumber(data.glowAlpha) or 0.08
		end
		t.part = part
		t.size = data.size
		t.offset = live.offset
		-- the mesh's own origin (a carried lantern's hang point, a shrine lantern's middle) to the part's centre
		t.center = if data.lo then data.lo + data.size / 2 else Vector3.zero
		t.data = data
	end)
	return nil
end

-- a lantern's frame and its glow mesh: both, or nil while either is building
local function lanternPair(def)
	local name = "Lantern" .. def.id
	local body = template(name, name)
	local gl = template(name .. "Glow", name .. "Glow", nil, Enum.Material.Neon)
	if body and gl then
		-- the glow mesh glows in the lantern's colour (its vertex colours shade it), as see-through as the module says
		if not gl.tuned then
			gl.tuned = true
			gl.part.Color = body.data.glow or def.flame
			gl.part.Transparency = math.max(tonumber(body.data.glowAlpha) or 0.08, 0.18)
		end
		return body, gl
	end
	return nil
end

-- each lantern's aura: light trails circling it (count, radius, speed, tilt), and a few one-off touches
type Aura = { orbit: number, r: number, speed: number, tilt: number, color: Color3?, dome: boolean?, fall: boolean?, pillar: boolean? }
local AURA: { [string]: Aura } = {
	Paper = { orbit = 0, r = 0, speed = 0, tilt = 0 },
	Sakura = { orbit = 2, r = 0.95, speed = 1.3, tilt = 0.35, color = Color3.fromRGB(255, 180, 214) },
	Firefly = { orbit = 0, r = 0, speed = 0, tilt = 0 },
	Moonglass = { orbit = 2, r = 0.85, speed = -1.1, tilt = 1.1, color = Color3.fromRGB(190, 214, 255) },
	Ember = { orbit = 1, r = 0.8, speed = 2.4, tilt = 0.2, color = Color3.fromRGB(255, 140, 60) },
	Hearth = { orbit = 2, r = 2.6, speed = 0.7, tilt = 0.15, pillar = true },
	Warding = { orbit = 3, r = 2.4, speed = -0.9, tilt = 0.5, dome = true },
	Valor = { orbit = 3, r = 2.3, speed = 1.9, tilt = 0.3, pillar = true },
	Moonlit = { orbit = 3, r = 2.8, speed = 0.55, tilt = 0.9, dome = true, fall = true },
}
-- the sigils a shrine lantern writes into its circle and lets drift round it
local GLYPHS: { [string]: { string } } = {
	Hearth = { "癒", "灯", "温", "火" },
	Warding = { "守", "護", "結", "界" },
	Valor = { "勇", "炎", "力", "武" },
	Moonlit = { "月", "光", "星", "夢" },
}
local CARRY_SCALE = 0.9
local SHRINE_SCALE = 1.45
local HOVER = 5 -- studs from the ground to a shrine lantern's middle

---------------------------------------------------------------------------------------------------
-- glow, light and effects
local function glow(parent: Instance, color: Color3, size: number, transparency: number, maxDist: number?)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Glow"
	bb.Size = UDim2.fromScale(size, size)
	bb.LightInfluence = 0
	bb.MaxDistance = maxDist or 160
	bb.Brightness = 1.2
	bb.Parent = parent
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = FxTextures.uri("core_glow")
	img.ImageColor3 = color
	img.ImageTransparency = transparency
	img.Parent = bb
	return bb, img
end

local function seq(...): NumberSequence
	local args = { ... }
	local keys = {}
	for i = 1, #args, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(args[i], args[i + 1]))
	end
	return NumberSequence.new(keys)
end

-- the lantern's own effect, around `parent` (a part or attachment). scale: bigger for the stone lanterns.
local function effect(parent: Instance, style: string, color: Color3, scale: number): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "LanternEffect"
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.35))
	e.Rotation = NumberRange.new(0, 360)
	e.Texture = FxTextures.uri("glint_star")
	if style == "petals" then
		e.Texture = FxTextures.uri("core_glow")
		e.Color = ColorSequence.new(Color3.fromRGB(255, 196, 222), Color3.fromRGB(255, 236, 244))
		e.LightEmission = 0.3
		e.Squash = seq(0, 0.6, 1, -0.4)
		e.Size = seq(0, 0.28 * scale, 1, 0.22 * scale)
		e.Transparency = seq(0, 1, 0.15, 0.15, 0.8, 0.3, 1, 1)
		e.Lifetime = NumberRange.new(2.5, 3.5)
		e.Rate = 2.5
		e.Speed = NumberRange.new(0.4, 0.9)
		e.SpreadAngle = Vector2.new(70, 70)
		e.Acceleration = Vector3.new(0.5, -0.7, 0.2)
		e.RotSpeed = NumberRange.new(-90, 90)
		e.Drag = 0.6
	elseif style == "fireflies" then
		e.Size = seq(0, 0.18 * scale, 1, 0.14 * scale)
		e.Transparency = seq(0, 1, 0.12, 0.1, 0.3, 0.8, 0.5, 0.05, 0.7, 0.75, 0.88, 0.1, 1, 1)
		e.Lifetime = NumberRange.new(3, 4.5)
		e.Rate = 2.5
		e.Speed = NumberRange.new(0.5, 1.1)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Drag = 1
		e.RotSpeed = NumberRange.new(-40, 40)
	elseif style == "moonmotes" then
		e.Size = seq(0, 0.05, 0.25, 0.22 * scale, 1, 0)
		e.Transparency = seq(0, 0.6, 0.3, 0.1, 1, 1)
		e.Lifetime = NumberRange.new(2.2, 3.2)
		e.Rate = 3.5
		e.Speed = NumberRange.new(0.8, 1.4)
		e.SpreadAngle = Vector2.new(35, 35)
		e.EmissionDirection = Enum.NormalId.Top
		e.Acceleration = Vector3.new(0, 0.2, 0)
		e.RotSpeed = NumberRange.new(-60, 60)
	elseif style == "cinders" then
		e.Texture = FxTextures.uri("core_glow")
		e.Size = seq(0, 0.14 * scale, 1, 0)
		e.Transparency = seq(0, 0, 0.7, 0.2, 1, 1)
		e.Lifetime = NumberRange.new(0.9, 1.6)
		e.Rate = 5
		e.Speed = NumberRange.new(1.4, 2.6)
		e.SpreadAngle = Vector2.new(22, 22)
		e.EmissionDirection = Enum.NormalId.Top
		e.Acceleration = Vector3.new(0.3, 1.2, 0)
	elseif style == "wisps" then
		e.Texture = FxTextures.uri("core_glow")
		e.Squash = seq(0, -0.5, 1, 0.3)
		e.Size = seq(0, 0.1, 0.3, 0.42 * scale, 1, 0)
		e.Transparency = seq(0, 0.8, 0.3, 0.25, 1, 1)
		e.Lifetime = NumberRange.new(1.6, 2.4)
		e.Rate = 3
		e.Speed = NumberRange.new(0.6, 1.1)
		e.SpreadAngle = Vector2.new(40, 40)
		e.EmissionDirection = Enum.NormalId.Top
	elseif style == "sparks" then
		e.Size = seq(0, 0.24 * scale, 1, 0)
		e.Transparency = seq(0, 0, 1, 0.6)
		e.Lifetime = NumberRange.new(0.4, 0.8)
		e.Rate = 5
		e.Speed = NumberRange.new(2, 3.5)
		e.SpreadAngle = Vector2.new(70, 70)
		e.Drag = 3
		e.RotSpeed = NumberRange.new(-200, 200)
	else -- glow: a few slow motes
		e.Size = seq(0, 0.12 * scale, 1, 0)
		e.Transparency = seq(0, 0.4, 1, 1)
		e.Lifetime = NumberRange.new(1.4, 2)
		e.Rate = 1.5
		e.Speed = NumberRange.new(0.3, 0.6)
		e.SpreadAngle = Vector2.new(50, 50)
		e.EmissionDirection = Enum.NormalId.Top
	end
	e:SetAttribute("BaseRate", e.Rate)
	e.Parent = parent
	return e
end

-- fewer effects on the Low graphics setting
local function rateScale(): number
	return if Quality.extras() then 1 else 0.35
end

-- light trails that circle a lantern: small invisible parts, each carrying a Trail between two attachments
type Orbiter = { part: BasePart, phase: number }
local function makeOrbiters(n: number, color: Color3, width: number): { Orbiter }
	local out = {}
	for i = 1, n do
		local p = Instance.new("Part")
		p.Name = "LanternOrbit"
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = Vector3.one * 0.1
		p.Parent = fx
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, width / 2, 0)
		a0.Parent = p
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -width / 2, 0)
		a1.Parent = p
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Texture = FxTextures.uri("light_streak")
		tr.TextureMode = Enum.TextureMode.Stretch
		tr.LightEmission = 1
		tr.LightInfluence = 0
		tr.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
		tr.Transparency = seq(0, 0, 0.5, 0.45, 1, 1)
		tr.WidthScale = seq(0, 1, 1, 0.15)
		tr.Lifetime = 0.8
		tr.Brightness = 2
		tr.FaceCamera = true
		tr.Parent = p
		-- a bright bead at the head of the trail
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromScale(width * 4, width * 4)
		bb.LightInfluence = 0
		bb.MaxDistance = 140
		bb.Parent = p
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = FxTextures.uri("core_glow")
		img.ImageColor3 = color:Lerp(Color3.new(1, 1, 1), 0.6)
		img.Parent = bb
		table.insert(out, { part = p, phase = (i - 1) / n * math.pi * 2 })
	end
	return out
end

-- move them round `center`: a tilted circle that wobbles a little, so it never looks mechanical
local function stepOrbiters(list: { Orbiter }, center: Vector3, a: Aura, t: number, scale: number, show: boolean)
	for i, o in list do
		local ang = t * a.speed + o.phase
		local r = a.r * scale * (1 + 0.08 * math.sin(t * 1.7 + i))
		local tilt = a.tilt * math.sin(o.phase + t * 0.3)
		local pos = Vector3.new(math.cos(ang) * r, math.sin(ang) * r * math.sin(tilt) + 0.15 * scale * math.sin(t * 2 + i), math.sin(ang) * r * math.cos(tilt))
		o.part.CFrame = CFrame.new(center + pos)
		local tr = o.part:FindFirstChildOfClass("Trail")
		if tr then
			tr.Enabled = show
		end
		local bb = o.part:FindFirstChildOfClass("BillboardGui")
		if bb then
			bb.Enabled = show
		end
	end
end

local function dropOrbiters(list: { Orbiter }?)
	if list then
		for _, o in list do
			o.part:Destroy()
		end
	end
end

---------------------------------------------------------------------------------------------------
-- carried lanterns
type Held = {
	id: string,
	part: BasePart?,
	glowPart: BasePart?,
	center: Vector3,
	glowCenter: Vector3,
	orbit: { Orbiter }?,
	cord: BasePart,
	light: Light?,
	glowImg: ImageLabel?,
	emitter: ParticleEmitter?,
	h: number,
	tilt: Vector2,
	vel: Vector2,
	lastPos: Vector3?,
	seed: number,
}
local held: { [Player]: Held } = {}

local function dropHeld(p: Player)
	local h = held[p]
	held[p] = nil
	if h then
		if h.part then
			h.part:Destroy()
		end
		if h.glowPart then
			h.glowPart:Destroy()
		end
		dropOrbiters(h.orbit)
		h.cord:Destroy()
	end
end

local function makeCord(): BasePart
	local c = Instance.new("Part")
	c.Name = "LanternCord"
	c.Anchored = true
	c.CanCollide, c.CanQuery, c.CanTouch = false, false, false
	c.CastShadow = false
	c.Material = Enum.Material.SmoothPlastic
	c.Color = Color3.fromRGB(70, 46, 38)
	c.Size = Vector3.new(0.07, 0.6, 0.07)
	c.Parent = fx
	return c
end

local function dressHeld(h: Held, def)
	local t, tg = lanternPair(def)
	if not t or not tg then
		return false
	end
	local part = t.part:Clone()
	part.Size = t.part.Size * CARRY_SCALE
	part.Name = "Lantern_" .. def.id
	part.Parent = fx
	local gp = tg.part:Clone()
	gp.Size = tg.part.Size * CARRY_SCALE
	gp.Name = "LanternGlow_" .. def.id
	gp.Parent = fx
	-- the light, halo and effect sit at the glow's heart (the module's `light` point)
	local heart = Instance.new("Attachment")
	heart.Name = "Heart"
	heart.Position = ((t.data.light or Vector3.zero) - tg.center) * CARRY_SCALE
	heart.Parent = gp
	-- a spot pointing straight down from the lantern: a pool of light on the ground beside its owner, never a
	-- light shining on them (a point light at the hip lit the player from 2.7 studs and bloomed their clothes)
	local lightAt = Instance.new("Attachment")
	lightAt.Name = "LightAt"
	lightAt.Position = heart.Position
	lightAt.Parent = gp
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 55
	light.Color = def.flame
	light.Brightness = def.light[1]
	light.Range = def.light[2]
	light.Shadows = false
	light.Parent = lightAt
	-- a soft halo only: a big bright one hides the lantern (and bleaches its owner) under bloom
	glow(heart, def.flame, 2.2, 0.8)
	local _, inner = glow(heart, def.flame:Lerp(Color3.new(1, 1, 1), 0.4), 0.9, 0.5)
	h.part = part
	h.glowPart = gp
	h.center = t.center * CARRY_SCALE
	h.glowCenter = tg.center * CARRY_SCALE
	h.light = light
	h.glowImg = inner
	h.emitter = effect(heart, def.fx, def.flame, 1)
	h.h = t.size.Y * CARRY_SCALE
	local a = AURA[def.id]
	if a and a.orbit > 0 and Quality.extras() then
		h.orbit = makeOrbiters(a.orbit, a.color or def.flame, 0.22)
	end
	return true
end

local function hip(char: Model): BasePart?
	return (char:FindFirstChild("LowerTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")) :: BasePart?
end

local function updateHeld(p: Player, dt: number, t: number, camPos: Vector3)
	local id = p:GetAttribute("Lantern")
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hp = char and hip(char)
	local def = if type(id) == "string" then L.byId[id] else nil
	if not def or not hp or not hum or hum.Health <= 0 then
		dropHeld(p)
		return
	end
	local h = held[p]
	if h and h.id ~= def.id then
		dropHeld(p)
		h = nil
	end
	if not h then
		h = { id = def.id, cord = makeCord(), h = 1.4, center = Vector3.zero, glowCenter = Vector3.zero, tilt = Vector2.zero, vel = Vector2.zero, seed = rng:NextNumber(0, 100) } :: Held
		held[p] = h
	end
	if not h.part and not dressHeld(h, def) then
		h.cord.Transparency = 1
		return
	end
	local part = h.part :: BasePart
	local far = (hp.Position - camPos).Magnitude > 220
	part.Transparency = if far then 1 else 0
	h.cord.Transparency = part.Transparency
	local gp = h.glowPart :: BasePart
	local tg = templates["Lantern" .. def.id .. "Glow"]
	gp.Transparency = if far then 1 else (if tg and tg.part then tg.part.Transparency else 0.08)
	if far then
		if h.orbit then
			for _, o in h.orbit do
				o.part.CFrame = CFrame.new(0, -500, 0)
			end
		end
		return
	end
	-- a pendulum on the hip: swings back as you run, settles with a little bounce
	local cf = hp.CFrame
	local anchor = cf * CFrame.new(-hp.Size.X * 0.78, hp.Size.Y * 0.4, -hp.Size.Z * 0.12)
	local pos = anchor.Position
	local vel = if h.lastPos and dt > 0 then (pos - h.lastPos) / dt else Vector3.zero
	h.lastPos = pos
	local localVel = cf:VectorToObjectSpace(vel)
	local target = Vector2.new(math.clamp(localVel.Z * 0.035, -0.7, 0.7), math.clamp(-localVel.X * 0.035, -0.6, 0.6))
	-- idle sway
	target += Vector2.new(math.sin(t * 1.3 + h.seed) * 0.04, math.sin(t * 0.9 + h.seed * 2) * 0.03)
	local k, damp = 60, 7
	local acc = (target - h.tilt) * k - h.vel * damp
	h.vel += acc * math.min(dt, 0.05)
	h.tilt += h.vel * math.min(dt, 0.05)
	local cordLen = 0.3
	local hang = anchor * CFrame.Angles(h.tilt.X, 0, h.tilt.Y)
	h.cord.CFrame = hang * CFrame.new(0, -cordLen / 2, 0)
	-- the model's origin is its hang point: hang it from the end of the cord
	local origin = hang * CFrame.new(0, -cordLen, 0)
	part.CFrame = origin * CFrame.new(h.center)
	gp.CFrame = origin * CFrame.new(h.glowCenter)
	if h.orbit then
		local a = AURA[def.id]
		local heart = gp:FindFirstChild("Heart") :: Attachment?
		stepOrbiters(h.orbit, if heart then heart.WorldPosition else gp.Position, a, t, CARRY_SCALE, true)
	end
	-- the flame breathes
	local f = 0.85 + 0.1 * math.noise(t * 3 + h.seed, 0.5) + 0.05 * math.sin(t * 9 + h.seed)
	if h.light then
		h.light.Brightness = def.light[1] * 0.8 * f
	end
	if h.glowImg then
		h.glowImg.ImageTransparency = 0.5 - (f - 0.85) * 1.5
	end
	if h.emitter then
		h.emitter.Rate = (h.emitter:GetAttribute("BaseRate") or 2) * rateScale() * (if p == player then 1 else 0.7)
	end
end

---------------------------------------------------------------------------------------------------
-- placed shrine lanterns
type Placed = {
	marker: BasePart,
	def: any,
	stone: BasePart?,
	glowPart: BasePart?,
	center: Vector3,
	glowCenter: Vector3,
	heart: Vector3,
	rise: number, -- 0 below, 1 in place (it rises in, and lifts away when it ends)
	runes: Frame?,
	sigils: { BillboardGui },
	sigilPart: { BasePart },
	alpha: number, -- the glow mesh's own transparency
	orbit: { Orbiter }?,
	beam: Beam?,
	beamTop: Attachment?,
	dome: BasePart?,
	extra: { Instance },
	ring: BasePart,
	outer: ImageLabel,
	inner: ImageLabel,
	fill: ImageLabel,
	flame: Part,
	light: Light,
	flameGlow: ImageLabel,
	label: TextLabel,
	motes: ParticleEmitter,
	born: number,
	gone: boolean,
}
local placedList: { [BasePart]: Placed } = {}

local function surfaceImage(gui: SurfaceGui, image: string, color: Color3, size: number, transparency: number): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(size, size)
	img.Image = image
	img.ImageColor3 = color
	img.ImageTransparency = transparency
	img.Parent = gui
	return img
end

local function ownerName(userId: number): string
	local p = Players:GetPlayerByUserId(userId)
	return if p then p.DisplayName else "A traveller"
end

local function addPlaced(marker: Instance)
	if not marker:IsA("BasePart") or placedList[marker] then
		return
	end
	local def = L.byId[marker:GetAttribute("Kind") or ""]
	if not def or not def.place then
		return
	end
	local r = marker:GetAttribute("Radius") or def.place.radius
	local base = marker.CFrame
	local color = BUFF_COLOR[def.place.buff] or def.flame

	-- the circle on the ground: a thin flat part carrying the ring images (they turn, the part never moves)
	local ring = Instance.new("Part")
	ring.Name = "LanternCircle"
	ring.Anchored = true
	ring.CanCollide, ring.CanQuery, ring.CanTouch = false, false, false
	ring.CastShadow = false
	ring.Transparency = 1
	ring.Size = Vector3.new(r * 2, 0.05, r * 2)
	ring.CFrame = base * CFrame.new(0, 0.25, 0)
	ring.Parent = fx
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.MaxDistance = 260
	gui.Parent = ring
	local fill = surfaceImage(gui, FxTextures.uri("core_glow"), color, 1.05, 1)
	local outer = surfaceImage(gui, FxTextures.uri("energy_ring"), color, 0, 0.15)
	local inner = surfaceImage(gui, FxTextures.uri("energy_ring"), color:Lerp(Color3.new(1, 1, 1), 0.4), 0, 0.45)
	local shock = surfaceImage(gui, FxTextures.uri("shock_ring"), Color3.new(1, 1, 1), 0.1, 0)

	-- motes rising inside the circle
	local motes = effect(ring, "moonmotes", color, 1.4)
	motes.Shape = Enum.ParticleEmitterShape.Disc
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Rate = 7
	motes:SetAttribute("BaseRate", 7)
	motes.Speed = NumberRange.new(1.2, 2.2)
	motes.Lifetime = NumberRange.new(2.4, 3.4)

	-- the flame, its light and a name tag
	local flame = Instance.new("Part")
	flame.Name = "LanternFlame"
	flame.Anchored = true
	flame.CanCollide, flame.CanQuery, flame.CanTouch = false, false, false
	flame.Transparency = 1
	flame.Size = Vector3.one * 0.3
	flame.CFrame = base * CFrame.new(0, HOVER, 0)
	flame.Parent = fx
	-- a soft wide spot from the lantern down onto its circle, like the shaft of light it sends: the ground glows,
	-- people inside get a gentle light from above, never a lamp in their face (a point light inside the model
	-- bleached it white; one low over the circle flooded whoever stood next to it)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 120
	light.Color = def.flame
	light.Range = HOVER + 10
	light.Brightness = 0
	light.Shadows = false
	light.Parent = flame
	glow(flame, def.flame, 5.5, 0.5)
	local _, flameGlow = glow(flame, def.flame:Lerp(Color3.new(1, 1, 1), 0.45), 2, 0.2)
	effect(flame, def.fx, def.flame, 1.3)
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(220, 40)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0)
	tag.MaxDistance = 70
	tag.LightInfluence = 0
	tag.Parent = flame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	label.TextSize = 15
	label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.55)
	label.TextStrokeTransparency = 0.55
	label.TextStrokeColor3 = Color3.fromRGB(20, 18, 36)
	label.Parent = tag

	local entry: Placed = {
		marker = marker, def = def, ring = ring, outer = outer, inner = inner, fill = fill, flame = flame,
		light = light, flameGlow = flameGlow, label = label, motes = motes, born = os.clock(), gone = false,
		center = Vector3.zero, glowCenter = Vector3.zero, heart = Vector3.zero, rise = 0, alpha = 0.08, extra = {},
		sigils = {}, sigilPart = {},
	}
	placedList[marker] = entry
	local a = AURA[def.id] or AURA.Hearth
	local glyphs = GLYPHS[def.id] or GLYPHS.Hearth

	-- a ring of written sigils just inside the circle's edge: it turns against the outer ring and fades in
	local runes = Instance.new("Frame")
	runes.Name = "Runes"
	runes.BackgroundTransparency = 1
	runes.AnchorPoint = Vector2.new(0.5, 0.5)
	runes.Position = UDim2.fromScale(0.5, 0.5)
	runes.Size = UDim2.fromScale(1, 1)
	runes.Parent = gui
	local runeGroup = Instance.new("CanvasGroup")
	runeGroup.BackgroundTransparency = 1
	runeGroup.Size = UDim2.fromScale(1, 1)
	runeGroup.GroupTransparency = 1
	runeGroup.Parent = runes
	-- glyphs about 2.4 studs tall whatever the circle's size, as many as fit round it
	local slots = math.clamp(math.floor(2 * math.pi * 0.8 * r / 3.4), 12, 40)
	local gs = math.clamp(2.4 / (2 * r), 0.03, 0.1)
	for i = 1, slots do
		local ang = (i - 1) / slots * math.pi * 2
		local g = Instance.new("TextLabel")
		g.BackgroundTransparency = 1
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Position = UDim2.fromScale(0.5 + math.cos(ang) * 0.4, 0.5 + math.sin(ang) * 0.4)
		g.Size = UDim2.fromScale(gs, gs)
		g.Rotation = math.deg(ang) + 90
		g.Text = glyphs[(i - 1) % #glyphs + 1]
		g.TextScaled = true
		g.Font = Enum.Font.Antique
		g.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35)
		g.TextTransparency = 0.15
		g.Parent = runeGroup
	end
	TweenService:Create(runeGroup, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { GroupTransparency = 0.25 }):Play()
	entry.runes = runes

	-- a low mist that pools in the circle
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = FxTextures.uri("smoke_flipbook")
	mist.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	mist.FlipbookMode = Enum.ParticleFlipbookMode.Loop
	mist.FlipbookFramerate = NumberRange.new(4, 6)
	mist.Shape = Enum.ParticleEmitterShape.Disc
	mist.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5))
	mist.LightEmission = 0.4
	mist.LightInfluence = 0.3
	mist.Size = seq(0, 2.5, 1, 5)
	mist.Transparency = seq(0, 1, 0.35, 0.82, 1, 1)
	mist.Lifetime = NumberRange.new(4, 6)
	mist.Speed = NumberRange.new(0.1, 0.35)
	mist.Rotation = NumberRange.new(0, 360)
	mist.RotSpeed = NumberRange.new(-8, 8)
	mist.Rate = 2.5
	mist:SetAttribute("BaseRate", 2.5)
	mist.Parent = ring
	table.insert(entry.extra, mist)

	-- three sigils that drift slowly round the lantern, glowing in and out
	for i = 1, 3 do
		local sp = Instance.new("Part")
		sp.Name = "LanternSigil"
		sp.Anchored = true
		sp.CanCollide, sp.CanQuery, sp.CanTouch = false, false, false
		sp.Transparency = 1
		sp.Size = Vector3.one * 0.1
		sp.CFrame = base * CFrame.new(0, HOVER, 0)
		sp.Parent = fx
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromScale(1.3, 1.3)
		bb.LightInfluence = 0
		bb.MaxDistance = 90
		bb.Parent = sp
		local halo = Instance.new("ImageLabel")
		halo.BackgroundTransparency = 1
		halo.AnchorPoint = Vector2.new(0.5, 0.5)
		halo.Position = UDim2.fromScale(0.5, 0.5)
		halo.Size = UDim2.fromScale(2.2, 2.2)
		halo.Image = FxTextures.uri("core_glow")
		halo.ImageColor3 = color
		halo.ImageTransparency = 0.6
		halo.Parent = bb
		local tl = Instance.new("TextLabel")
		tl.BackgroundTransparency = 1
		tl.Size = UDim2.fromScale(1, 1)
		tl.Text = glyphs[i]
		tl.TextScaled = true
		tl.Font = Enum.Font.Antique
		tl.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.6)
		tl.TextStrokeColor3 = color
		tl.TextStrokeTransparency = 0.4
		tl.Parent = bb
		table.insert(entry.sigils, bb)
		table.insert(entry.sigilPart, sp)
	end

	-- a soft shaft of light from the lantern down to the circle
	local beamBottom = Instance.new("Attachment")
	beamBottom.Position = Vector3.new(0, 0, 0)
	beamBottom.Parent = ring
	local beamTop = Instance.new("Attachment")
	beamTop.Parent = flame
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = beamTop, beamBottom
	beam.Texture = FxTextures.uri("light_streak")
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureSpeed = 0.4
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(def.flame:Lerp(Color3.new(1, 1, 1), 0.4), color)
	beam.Transparency = seq(0, 0.55, 0.5, 0.72, 1, 0.92)
	beam.Width0 = 0.9
	beam.Width1 = math.min(if a.pillar then r * 0.5 else r * 0.3, 9)
	beam.Segments = 6
	beam.Parent = flame
	entry.beam = beam
	entry.beamTop = beamTop

	-- light trails circling the lantern
	if a.orbit > 0 then
		entry.orbit = makeOrbiters(if Quality.extras() then a.orbit else 1, a.color or color, 0.5)
	end

	-- a warding dome over the circle (Warding, Moonlit): a shimmering half-sphere of light
	if a.dome then
		local dome = Instance.new("Part")
		dome.Name = "LanternDome"
		dome.Shape = Enum.PartType.Ball
		dome.Anchored = true
		dome.CanCollide, dome.CanQuery, dome.CanTouch = false, false, false
		dome.CastShadow = false
		dome.Material = Enum.Material.ForceField
		dome.Color = color
		dome.Transparency = 1
		dome.Size = Vector3.one * 0.5
		dome.CFrame = base
		dome.Parent = fx
		entry.dome = dome
		TweenService:Create(dome, TweenInfo.new(1.1, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = Vector3.one * (r * 2), Transparency = 0.2 }):Play()
	end

	-- falling starlight inside the circle (Moonlit), or embers welling up round the edge (the others)
	local extraFx = Instance.new("ParticleEmitter")
	extraFx.Texture = FxTextures.uri("glint_star")
	extraFx.LightEmission = 1
	extraFx.LightInfluence = 0
	extraFx.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
	extraFx.Rotation = NumberRange.new(0, 360)
	extraFx.RotSpeed = NumberRange.new(-120, 120)
	if a.fall then
		local sky = Instance.new("Attachment")
		sky.Position = Vector3.new(0, HOVER * 2.2, 0)
		sky.Parent = ring
		extraFx.Shape = Enum.ParticleEmitterShape.Disc
		extraFx.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		extraFx.EmissionDirection = Enum.NormalId.Bottom
		extraFx.Size = seq(0, 0, 0.2, 0.35, 1, 0.1)
		extraFx.Transparency = seq(0, 1, 0.2, 0.1, 1, 1)
		extraFx.Lifetime = NumberRange.new(2, 3)
		extraFx.Speed = NumberRange.new(3, 4.5)
		extraFx.Rate = 5
		extraFx.Parent = sky
		-- the disc follows its attachment's scale: a part-sized disc as wide as the circle
		local discHolder = Instance.new("Part")
		discHolder.Anchored = true
		discHolder.CanCollide, discHolder.CanQuery, discHolder.CanTouch = false, false, false
		discHolder.Transparency = 1
		discHolder.Size = Vector3.new(r * 1.6, 0.1, r * 1.6)
		discHolder.CFrame = base * CFrame.new(0, HOVER * 2.2, 0)
		discHolder.Parent = fx
		extraFx.Parent = discHolder
		sky:Destroy()
		table.insert(entry.extra, discHolder)
	else
		extraFx.Shape = Enum.ParticleEmitterShape.Disc
		extraFx.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		extraFx.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		extraFx.ShapePartial = 1
		extraFx.EmissionDirection = Enum.NormalId.Top
		extraFx.Size = seq(0, 0.3, 1, 0)
		extraFx.Transparency = seq(0, 0.2, 1, 1)
		extraFx.Lifetime = NumberRange.new(1.2, 2)
		extraFx.Speed = NumberRange.new(1.5, 3)
		extraFx.Rate = 6
		extraFx.Parent = ring
	end
	extraFx:SetAttribute("BaseRate", extraFx.Rate)
	table.insert(entry.extra, extraFx)

	-- it opens: the circle spreads out with a white shock ring, the light swells
	local info = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(outer, info, { Size = UDim2.fromScale(1, 1) }):Play()
	TweenService:Create(inner, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromScale(0.62, 0.62) }):Play()
	TweenService:Create(fill, TweenInfo.new(1.2), { ImageTransparency = 0.78 }):Play()
	TweenService:Create(shock, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1.25, 1.25), ImageTransparency = 1 }):Play()
	TweenService:Create(light, TweenInfo.new(0.6), { Brightness = def.light[1] * 0.6 }):Play()
	task.delay(0.9, function()
		shock:Destroy()
	end)
	Sfx.play("chime", base.Position, 0.5, 1.15)
	Sfx.play("gliss", base.Position, 0.35)

	-- the shrine lantern itself (built when its model is ready): it rises into place and floats
	task.spawn(function()
		local t, tg
		for _ = 1, 200 do
			t, tg = lanternPair(def)
			if t or entry.gone then
				break
			end
			task.wait(0.1)
		end
		if not t or not tg or entry.gone then
			return
		end
		local stone = t.part:Clone()
		stone.Name = "ShrineLantern"
		stone.Size = t.part.Size * SHRINE_SCALE
		stone.Parent = fx
		local gp = tg.part:Clone()
		gp.Name = "ShrineLanternGlow"
		gp.Size = tg.part.Size * SHRINE_SCALE
		gp.Parent = fx
		entry.alpha = tg.part.Transparency
		entry.center = t.center * SHRINE_SCALE
		entry.glowCenter = tg.center * SHRINE_SCALE
		entry.heart = (t.data.light or Vector3.zero) * SHRINE_SCALE
		entry.stone = stone
		entry.glowPart = gp
		local v = Instance.new("NumberValue")
		v.Value = 0
		v.Changed:Connect(function(k)
			entry.rise = k
		end)
		local tw = TweenService:Create(v, TweenInfo.new(1.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
		tw:Play()
		tw.Completed:Wait()
		v:Destroy()
	end)
end

local fadingList: { { e: Placed, start: number } } = {}

-- put the floating lantern, its light and its trails where they belong this frame
local function poseLantern(e: Placed, t: number, lift: number, fade: number)
	local base = e.marker.CFrame
	local bob = math.sin(t * 1.4 + base.Position.X) * 0.22
	local y = HOVER - (1 - e.rise) * 2.4 + bob + lift
	local spin = CFrame.Angles(0, t * 0.35 + (1 - e.rise) * 1.2, 0)
	local origin = base * CFrame.new(0, y, 0) * spin * CFrame.Angles(math.sin(t * 0.9) * 0.04, 0, math.cos(t * 0.7) * 0.04)
	if e.stone then
		e.stone.CFrame = origin * CFrame.new(e.center)
		e.stone.Transparency = math.clamp(1 - e.rise * 1.5, 0, 1) + fade
	end
	if e.glowPart then
		e.glowPart.CFrame = origin * CFrame.new(e.glowCenter)
		e.glowPart.Transparency = math.max(e.alpha, math.clamp(1 - e.rise * 1.5, 0, 1)) + fade
	end
	local heart = origin * CFrame.new(e.heart)
	e.flame.CFrame = CFrame.new(heart.Position)
	if e.orbit then
		local a = AURA[e.def.id] or AURA.Hearth
		stepOrbiters(e.orbit, heart.Position, a, t, SHRINE_SCALE * math.max(e.rise, 0.2), fade < 0.5)
	end
	-- the drifting sigils: a slow wide circle, each rising and sinking, glowing in and out on its own beat
	for i, sp in e.sigilPart do
		local ang = -t * 0.25 + (i - 1) / 3 * math.pi * 2
		local rr = 3.6 * math.max(e.rise, 0.3)
		sp.CFrame = CFrame.new(base.Position + Vector3.new(math.cos(ang) * rr, HOVER - 0.8 + math.sin(t * 0.6 + i * 2) * 0.9, math.sin(ang) * rr))
		local bb = e.sigils[i]
		local pulse = 0.5 + 0.5 * math.sin(t * 0.8 + i * 2.1)
		local tl = bb:FindFirstChildOfClass("TextLabel")
		local halo = bb:FindFirstChildOfClass("ImageLabel")
		local vis = math.clamp(e.rise, 0, 1) * (1 - fade)
		if tl then
			tl.TextTransparency = 1 - vis * (0.35 + 0.6 * pulse)
			tl.TextStrokeTransparency = 1 - vis * 0.5 * pulse
		end
		if halo then
			halo.ImageTransparency = 1 - vis * 0.35 * pulse
		end
	end
	if e.runes then
		e.runes.Rotation = (-t * 6) % 360
	end
end

local function fadePlaced(e: Placed)
	if e.gone then
		return
	end
	e.gone = true
	e.motes.Enabled = false
	local info = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(e.outer, info, { ImageTransparency = 1, Size = UDim2.fromScale(0.85, 0.85) }):Play()
	TweenService:Create(e.inner, info, { ImageTransparency = 1 }):Play()
	TweenService:Create(e.fill, info, { ImageTransparency = 1 }):Play()
	TweenService:Create(e.light, info, { Brightness = 0 }):Play()
	TweenService:Create(e.flameGlow, info, { ImageTransparency = 1 }):Play()
	e.label.Visible = false
	for _, g in e.flame:GetChildren() do
		if g:IsA("ParticleEmitter") then
			g.Enabled = false
		elseif g:IsA("BillboardGui") then
			for _, img in g:GetChildren() do
				if img:IsA("ImageLabel") then
					TweenService:Create(img, info, { ImageTransparency = 1 }):Play()
				end
			end
		end
	end
	if e.beam then
		TweenService:Create(e.beam, info, { Width1 = 0 }):Play()
	end
	local rg = e.runes and e.runes:FindFirstChildOfClass("CanvasGroup")
	if rg then
		TweenService:Create(rg, info, { GroupTransparency = 1 }):Play()
	end
	if e.dome then
		TweenService:Create(e.dome, info, { Transparency = 1, Size = e.dome.Size * 1.15 }):Play()
	end
	for _, x in e.extra do
		if x:IsA("ParticleEmitter") then
			x.Enabled = false
		end
	end
	-- the lantern drifts up and fades (updateFading moves it)
	local fading = { e = e, start = os.clock() }
	table.insert(fadingList, fading)
	task.delay(1.4, function()
		e.ring:Destroy()
		e.flame:Destroy()
		if e.stone then
			e.stone:Destroy()
		end
		if e.glowPart then
			e.glowPart:Destroy()
		end
		if e.dome then
			e.dome:Destroy()
		end
		dropOrbiters(e.orbit)
		for _, sp in e.sigilPart do
			sp:Destroy()
		end
		for _, x in e.extra do
			if x.Parent then
				x:Destroy()
			end
		end
		placedList[e.marker] = nil
	end)
end

local function updatePlaced(t: number)
	for i = #fadingList, 1, -1 do
		local f = fadingList[i]
		local k = math.clamp((os.clock() - f.start) / 1.3, 0, 1)
		if f.e.marker and k < 1 then
			poseLantern(f.e, t, k * k * 3.5, k)
		else
			table.remove(fadingList, i)
		end
	end
	local now = workspace:GetServerTimeNow()
	for marker, e in placedList do
		if e.gone then
			continue
		end
		local left = (marker:GetAttribute("Until") or 0) - now
		if left <= 0 or not marker.Parent then
			fadePlaced(e)
			continue
		end
		poseLantern(e, t, 0, 0)
		e.outer.Rotation = (t * 12) % 360
		e.inner.Rotation = (-t * 20) % 360
		if e.dome then
			e.dome.CFrame = marker.CFrame * CFrame.Angles(0, t * 0.2, 0)
		end
		for _, x in e.extra do
			if x:IsA("ParticleEmitter") then
				x.Rate = (x:GetAttribute("BaseRate") or 5) * rateScale()
			end
		end
		local f = 0.88 + 0.08 * math.noise(t * 2.5, marker.Position.X) + 0.04 * math.sin(t * 8)
		-- the last five seconds: it gutters
		if left < 5 then
			f *= 0.55 + 0.45 * math.abs(math.sin(t * (6 + (5 - left) * 2)))
		end
		e.light.Brightness = e.def.light[1] * 0.6 * f
		e.flameGlow.ImageTransparency = 0.2 + (1 - f) * 0.8
		e.outer.ImageTransparency = 0.15 + (1 - f) * 0.9
		e.motes.Rate = 7 * rateScale()
		local buff = L.Buffs[e.def.place.buff]
		e.label.Text = string.format("%s's %s · %s · %ds", ownerName(marker:GetAttribute("Owner") or 0), e.def.name, buff.name, math.ceil(left))
	end
end

---------------------------------------------------------------------------------------------------
-- buffed players: motes in the buff's colour rise around them
local auras: { [Player]: { emitter: ParticleEmitter, key: string } } = {}
local function updateAura(p: Player)
	local s = p:GetAttribute("LanternBuffs")
	local key = if type(s) == "string" then s else ""
	local a = auras[p]
	local char = p.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if a and (a.key ~= key or not a.emitter.Parent) then
		a.emitter:Destroy()
		auras[p] = nil
		a = nil
	end
	if key == "" or not root or a then
		return
	end
	local first = string.match(key, "^[^,]+") or key
	local e = effect(root, "moonmotes", BUFF_COLOR[first] or Color3.new(1, 1, 1), 1.2)
	e.Rate = 4
	e:SetAttribute("BaseRate", 4)
	e.Shape = Enum.ParticleEmitterShape.Cylinder
	auras[p] = { emitter = e, key = key }
end

---------------------------------------------------------------------------------------------------
-- HUD: the place button and the buff badges
local gui = Instance.new("ScreenGui")
gui.Name = "LanternHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 3
gui.Parent = player:WaitForChild("PlayerGui")
local hudScale = Instance.new("UIScale")
hudScale.Parent = gui

local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local SANS_MED = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
local GOLD = Color3.fromRGB(232, 198, 124)

local function corner(parent: Instance, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = if r then UDim.new(0, r) else UDim.new(1, 0)
	c.Parent = parent
end

-- the round place button
local button = Instance.new("TextButton")
button.Name = "PlaceLantern"
button.Text = ""
button.AutoButtonColor = false
button.AnchorPoint = Vector2.new(1, 1)
button.Position = UDim2.new(0.5, -48, 1, -20)
button.Size = UDim2.fromOffset(56, 56)
button.BackgroundColor3 = Color3.fromRGB(30, 28, 52)
button.BackgroundTransparency = 0.1
button.Visible = false
button.Parent = gui
corner(button)
local stroke = Instance.new("UIStroke")
stroke.Color = GOLD
stroke.Thickness = 2
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Parent = button
local icon = LanternPage.icon(button, L.byId.Hearth, 30)
icon.AnchorPoint = Vector2.new(0.5, 0.5)
icon.Position = UDim2.fromScale(0.5, 0.48)
local cool = Instance.new("Frame")
cool.Name = "Cooldown"
cool.AnchorPoint = Vector2.new(0, 1)
cool.Position = UDim2.fromScale(0, 1)
cool.Size = UDim2.fromScale(1, 0)
cool.BackgroundColor3 = Color3.fromRGB(10, 10, 20)
cool.BackgroundTransparency = 0.35
cool.BorderSizePixel = 0
cool.Parent = button
corner(cool)
local coolText = Instance.new("TextLabel")
coolText.BackgroundTransparency = 1
coolText.Size = UDim2.fromScale(1, 1)
coolText.FontFace = SANS
coolText.TextSize = 18
coolText.TextColor3 = Color3.new(1, 1, 1)
coolText.TextStrokeTransparency = 0.4
coolText.Text = ""
coolText.ZIndex = 3
coolText.Parent = button
local keyChip = Instance.new("TextLabel")
keyChip.AnchorPoint = Vector2.new(0.5, 0.5)
keyChip.Position = UDim2.new(1, -6, 0, 6)
keyChip.Size = UDim2.fromOffset(20, 20)
keyChip.BackgroundColor3 = GOLD
keyChip.FontFace = SANS
keyChip.TextSize = 13
keyChip.TextColor3 = Color3.fromRGB(30, 26, 40)
keyChip.Text = "L"
keyChip.ZIndex = 4
keyChip.Parent = button
corner(keyChip, 6)

-- buff badges above the hotbar
local badges = Instance.new("Frame")
badges.Name = "LanternBuffs"
badges.BackgroundTransparency = 1
badges.AnchorPoint = Vector2.new(0.5, 1)
badges.Position = UDim2.new(0.5, 0, 1, -94)
badges.Size = UDim2.fromOffset(600, 30)
badges.Parent = gui
local list = Instance.new("UIListLayout")
list.FillDirection = Enum.FillDirection.Horizontal
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.Padding = UDim.new(0, 8)
list.SortOrder = Enum.SortOrder.Name
list.Parent = badges

local shown: { [string]: Frame } = {}
local function updateBadges()
	local s = player:GetAttribute("LanternBuffs")
	local want = {}
	for b in string.gmatch(if type(s) == "string" then s else "", "[^,]+") do
		want[b] = true
	end
	for b, f in shown do
		if not want[b] then
			shown[b] = nil
			local info = TweenInfo.new(0.25)
			for _, c in f:GetDescendants() do
				if c:IsA("TextLabel") then
					TweenService:Create(c, info, { TextTransparency = 1 }):Play()
				elseif c:IsA("UIStroke") then
					TweenService:Create(c, info, { Transparency = 1 }):Play()
				elseif c:IsA("Frame") then
					TweenService:Create(c, info, { BackgroundTransparency = 1 }):Play()
				end
			end
			TweenService:Create(f, info, { BackgroundTransparency = 1 }):Play()
			task.delay(0.3, function()
				f:Destroy()
			end)
		end
	end
	for b in want do
		if shown[b] or not L.Buffs[b] then
			continue
		end
		local color = BUFF_COLOR[b] or GOLD
		local f = Instance.new("Frame")
		f.Name = b
		f.AutomaticSize = Enum.AutomaticSize.X
		f.Size = UDim2.fromOffset(0, 28)
		f.BackgroundColor3 = Color3.fromRGB(26, 24, 46)
		f.BackgroundTransparency = 0.15
		f.Parent = badges
		corner(f)
		local st = Instance.new("UIStroke")
		st.Color = color
		st.Thickness = 1.5
		st.Transparency = 0.2
		st.Parent = f
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 12)
		pad.Parent = f
		local row = Instance.new("UIListLayout")
		row.FillDirection = Enum.FillDirection.Horizontal
		row.VerticalAlignment = Enum.VerticalAlignment.Center
		row.Padding = UDim.new(0, 7)
		row.SortOrder = Enum.SortOrder.LayoutOrder
		row.Parent = f
		local dot = Instance.new("Frame")
		dot.Size = UDim2.fromOffset(9, 9)
		dot.Rotation = 45
		dot.BackgroundColor3 = color
		dot.BorderSizePixel = 0
		dot.LayoutOrder = 1
		dot.Parent = f
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.AutomaticSize = Enum.AutomaticSize.X
		name.Size = UDim2.fromOffset(0, 28)
		name.FontFace = SANS
		name.TextSize = 15
		name.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5)
		name.Text = L.Buffs[b].name
		name.LayoutOrder = 2
		name.Parent = f
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.AutomaticSize = Enum.AutomaticSize.X
		text.Size = UDim2.fromOffset(0, 28)
		text.FontFace = SANS_MED
		text.TextSize = 14
		text.TextColor3 = Color3.fromRGB(214, 212, 228)
		text.Text = L.Buffs[b].text
		text.LayoutOrder = 3
		text.Parent = f
		local sc = Instance.new("UIScale")
		sc.Scale = 0.6
		sc.Parent = f
		TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		shown[b] = f
		Sfx.play("sparkle", nil, 0.3, 1.2)
	end
end
player:GetAttributeChangedSignal("LanternBuffs"):Connect(updateBadges)

-- the page asks the server; the button needs the cooldown it returns
local readyAt = 0
local serverOffset = 0
local function applyState(s)
	if type(s) ~= "table" then
		return
	end
	readyAt = s.readyAt or 0
	serverOffset = (s.now or workspace:GetServerTimeNow()) - workspace:GetServerTimeNow()
end
LanternPage.onState = applyState

local busy = false
local function placeLantern()
	local def = L.byId[player:GetAttribute("Lantern") or ""]
	if busy or not def or not def.place then
		return
	end
	busy = true
	local ok, res = pcall(function()
		return request:InvokeServer("place")
	end)
	busy = false
	if ok and type(res) == "table" then
		applyState(res.state)
		if not res.ok then
			Sfx.play("click", nil, 0.4, 0.8)
		end
	end
end
button.Activated:Connect(placeLantern)

-- L: an InputAction of its own (always on, outside the combat keys)
do
	local ok = pcall(function()
		local inputs = ReplicatedStorage:FindFirstChild("Inputs")
		local ctx = Instance.new("InputContext")
		ctx.Name = "LanternContext"
		ctx.Enabled = true
		local act = Instance.new("InputAction")
		act.Name = "PlaceLantern"
		local b = Instance.new("InputBinding")
		b.KeyCode = Enum.KeyCode.L
		b.Parent = act
		act.Parent = ctx
		ctx.Parent = if inputs then inputs else player:WaitForChild("PlayerGui")
		act.Pressed:Connect(placeLantern)
	end)
	if not ok then
		UserInputService.InputBegan:Connect(function(io, gp)
			if not gp and io.KeyCode == Enum.KeyCode.L then
				placeLantern()
			end
		end)
	end
end

local function refreshButton()
	local def = L.byId[player:GetAttribute("Lantern") or ""]
	local can = def ~= nil and def.place ~= nil
	button.Visible = can
	if can then
		icon:Destroy()
		icon = LanternPage.icon(button, def, 30)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.48)
		stroke.Color = BUFF_COLOR[def.place.buff] or GOLD
	end
end
player:GetAttributeChangedSignal("Lantern"):Connect(refreshButton)
refreshButton()

-- ask once for the cooldown (and again whenever the carried lantern changes)
task.spawn(function()
	local ok, s = pcall(function()
		return request:InvokeServer("state")
	end)
	if ok then
		applyState(s)
	end
end)

-- the Menu page
GameMenu.addPage("Lanterns", "light your way", 1.5, function(d)
	LanternPage.render(d, request)
end)

---------------------------------------------------------------------------------------------------
-- every frame
local folder = workspace:WaitForChild("PlacedLanterns", 30)
if folder then
	folder.ChildAdded:Connect(addPlaced)
	for _, m in folder:GetChildren() do
		addPlaced(m)
	end
end

local auraAcc = 0
RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	for _, p in Players:GetPlayers() do
		updateHeld(p, dt, t, camPos)
	end
	for p in held do
		if not p.Parent then
			dropHeld(p)
		end
	end
	updatePlaced(t)
	auraAcc += dt
	if auraAcc > 0.3 then
		auraAcc = 0
		for _, p in Players:GetPlayers() do
			updateAura(p)
		end
		for p, a in auras do
			if not p.Parent then
				a.emitter:Destroy()
				auras[p] = nil
			end
		end
	end
	-- the button's cooldown
	if button.Visible then
		local left = readyAt - (workspace:GetServerTimeNow() + serverOffset)
		if left > 0 then
			cool.Size = UDim2.fromScale(1, math.clamp(left / L.Cooldown, 0, 1))
			coolText.Text = tostring(math.ceil(left))
		else
			cool.Size = UDim2.fromScale(1, 0)
			coolText.Text = ""
		end
	end
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 760)
	hudScale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 760), 0.6, 1.15) * (player:GetAttribute("SettingUi") or 1)
end)
