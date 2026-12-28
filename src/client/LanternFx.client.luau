--!strict
-- LanternFx (client): every player's lantern, and the shrine lanterns set down on the ground.
--
--   Carried: the lantern each player carries (player attribute Lantern) hangs from a short cord at their left hip
--     and swings as they move: the paper lantern model in that lantern's colour, a soft camera-facing glow, a
--     flickering light and the lantern's own effect (petals, fireflies, moon motes, cinders, wisps, sparks).
--   Placed: workspace.PlacedLanterns markers (src/server/Lanterns.luau) become a stone shrine lantern that rises
--     out of the ground with a shock ring, its flame, and a circle of light on the ground that turns slowly while
--     motes rise inside it. It flickers in its last seconds and fades out.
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

local function stoneTint(look: { number }?): ((Color3) -> Color3)?
	if not look then
		return nil
	end
	return function(c: Color3): Color3
		local _, s, v = c:ToHSV()
		return Color3.fromHSV(look[1], math.clamp(s * look[2] + 0.06, 0, 1), math.clamp(v * look[3], 0, 1))
	end
end

-- returns the template or nil while it is still building (callers try again next frame)
local function template(key: string, mesh: string, recolor: ((Color3) -> Color3)?)
	local t = templates[key]
	if t then
		return if t.part then t else nil
	end
	t = { building = true }
	templates[key] = t
	task.spawn(function()
		local data = require(Meshes:WaitForChild(mesh) :: ModuleScript) :: any
		local opts: any = { static = true }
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
		t.part = part
		t.size = data.size
		t.offset = live.offset
	end)
	return nil
end

local function carriedTemplate(def)
	return template("chochin|" .. def.id, "PropChochin1", L.recolor(def.paper))
end
local function stoneTemplate(def)
	local look = def.place and def.place.stone
	return template(if look then "toro|" .. def.id else "toro", "PropToro1", stoneTint(look))
end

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

---------------------------------------------------------------------------------------------------
-- carried lanterns
type Held = {
	id: string,
	part: BasePart?,
	cord: BasePart,
	light: PointLight?,
	glowImg: ImageLabel?,
	emitter: ParticleEmitter?,
	h: number,
	tilt: Vector2,
	vel: Vector2,
	lastPos: Vector3?,
	seed: number,
}
local held: { [Player]: Held } = {}
local SCALE = 0.72

local function dropHeld(p: Player)
	local h = held[p]
	held[p] = nil
	if h then
		if h.part then
			h.part:Destroy()
		end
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
	local t = carriedTemplate(def)
	if not t then
		return false
	end
	local part = t.part:Clone()
	part.Size = t.part.Size * SCALE
	part.Name = "Lantern_" .. def.id
	part.Parent = fx
	local light = Instance.new("PointLight")
	light.Color = def.flame
	light.Brightness = def.light[1]
	light.Range = def.light[2]
	light.Shadows = false
	light.Parent = part
	glow(part, def.flame, 3.2, 0.55)
	local _, inner = glow(part, def.flame:Lerp(Color3.new(1, 1, 1), 0.4), 1.3, 0.25)
	h.part = part
	h.light = light
	h.glowImg = inner
	h.emitter = effect(part, def.fx, def.flame, 1)
	h.h = t.size.Y * SCALE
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
		h = { id = def.id, cord = makeCord(), h = 1.4, tilt = Vector2.zero, vel = Vector2.zero, seed = rng:NextNumber(0, 100) } :: Held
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
	if far then
		return
	end
	-- a pendulum on the hip: swings back as you run, settles with a little bounce
	local cf = hp.CFrame
	local anchor = cf * CFrame.new(-hp.Size.X * 0.56, -hp.Size.Y * 0.15, -hp.Size.Z * 0.1)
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
	local cordLen = 0.45
	local hang = anchor * CFrame.Angles(h.tilt.X, 0, h.tilt.Y)
	h.cord.CFrame = hang * CFrame.new(0, -cordLen / 2, 0)
	part.CFrame = hang * CFrame.new(0, -cordLen - h.h / 2, 0)
	-- the flame breathes
	local f = 0.85 + 0.1 * math.noise(t * 3 + h.seed, 0.5) + 0.05 * math.sin(t * 9 + h.seed)
	if h.light then
		h.light.Brightness = def.light[1] * f
	end
	if h.glowImg then
		h.glowImg.ImageTransparency = 0.3 - (f - 0.85) * 1.5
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
	ring: BasePart,
	outer: ImageLabel,
	inner: ImageLabel,
	fill: ImageLabel,
	flame: Part,
	light: PointLight,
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
	flame.CFrame = base * CFrame.new(0, 5.93 * 0.72, 0)
	flame.Parent = fx
	local light = Instance.new("PointLight")
	light.Color = def.flame
	light.Range = def.light[2] + 6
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
	}
	placedList[marker] = entry

	-- it opens: the circle spreads out with a white shock ring, the light swells
	local info = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(outer, info, { Size = UDim2.fromScale(1, 1) }):Play()
	TweenService:Create(inner, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromScale(0.62, 0.62) }):Play()
	TweenService:Create(fill, TweenInfo.new(1.2), { ImageTransparency = 0.78 }):Play()
	TweenService:Create(shock, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1.25, 1.25), ImageTransparency = 1 }):Play()
	TweenService:Create(light, TweenInfo.new(0.6), { Brightness = def.light[1] + 0.4 }):Play()
	task.delay(0.9, function()
		shock:Destroy()
	end)
	Sfx.play("chime", base.Position, 0.5, 1.15)
	Sfx.play("gliss", base.Position, 0.35)

	-- the stone lantern rises out of the ground (built when its model is ready)
	task.spawn(function()
		local t
		for _ = 1, 200 do
			t = stoneTemplate(def)
			if t or entry.gone then
				break
			end
			task.wait(0.1)
		end
		if not t or entry.gone then
			return
		end
		local stone = t.part:Clone()
		stone.Name = "ShrineLantern"
		stone.Parent = fx
		entry.stone = stone
		local up = base * CFrame.new(t.offset)
		local v = Instance.new("NumberValue")
		v.Value = 0
		v.Changed:Connect(function(k)
			stone.CFrame = up * CFrame.new(0, (k - 1) * t.size.Y * 0.9, 0) * CFrame.Angles(0, (1 - k) * 0.6, 0)
		end)
		stone.CFrame = up * CFrame.new(0, -t.size.Y * 0.9, 0)
		local tw = TweenService:Create(v, TweenInfo.new(0.75, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
		tw:Play()
		tw.Completed:Wait()
		v:Destroy()
	end)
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
	local stone = e.stone
	if stone then
		local start = stone.CFrame
		local v = Instance.new("NumberValue")
		v.Changed:Connect(function(k)
			stone.CFrame = start * CFrame.new(0, -k * stone.Size.Y * 1.05, 0)
		end)
		TweenService:Create(v, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 1 }):Play()
	end
	task.delay(1.3, function()
		e.ring:Destroy()
		e.flame:Destroy()
		if e.stone then
			e.stone:Destroy()
		end
		placedList[e.marker] = nil
	end)
end

local function updatePlaced(t: number)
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
		e.outer.Rotation = (t * 12) % 360
		e.inner.Rotation = (-t * 20) % 360
		local f = 0.88 + 0.08 * math.noise(t * 2.5, marker.Position.X) + 0.04 * math.sin(t * 8)
		-- the last five seconds: it gutters
		if left < 5 then
			f *= 0.55 + 0.45 * math.abs(math.sin(t * (6 + (5 - left) * 2)))
		end
		e.light.Brightness = (e.def.light[1] + 0.4) * f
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
