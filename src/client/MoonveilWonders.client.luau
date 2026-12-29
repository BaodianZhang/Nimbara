-- MoonveilWonders (client): the living parts of a Moonveil island's wonders (task 021).
-- Koi ponds (KoiPond): built near the camera, removed far away; food and the golden koi come from the
-- server's "Wonders" remote.
-- Spirit lanterns: lit flames breathe (light and flame size drift slowly, never flicker harshly); a newly
-- lit lantern sends a wisp along a soft arc to the Moon Shrine. Moonbloom: the light warms toward rose,
-- petals drift round the player, the shrine's moon orb glows; all eased in and out.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local KoiPond = require(Nimbara:WaitForChild("KoiPond"))
local Remotes = Nimbara:WaitForChild("Remotes")

local camera = workspace.CurrentCamera
local NEAR, FAR = 230, 300 -- build koi inside NEAR, remove beyond FAR (studs from the camera)

local localFolder = Instance.new("Folder")
localFolder.Name = "LocalWonders"
localFolder.Parent = workspace

local ponds = {} -- [marker Part] = pond

local function watch(d: Instance)
	if d.Name == "KoiPond" and d:IsA("BasePart") and not ponds[d] then
		ponds[d] = KoiPond.new(d, localFolder)
	end
end
for _, d in workspace:GetDescendants() do
	watch(d)
end
workspace.DescendantAdded:Connect(watch)

---------------------------------------------------------------------------------------- lanterns
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local function wisp(from: Vector3, to: Vector3)
	local orb = Instance.new("Part")
	orb.Name = "Wisp"
	orb.Anchored, orb.CanCollide, orb.CanQuery, orb.CanTouch, orb.CastShadow = true, false, false, false, false
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.one * 0.55
	orb.Material = Enum.Material.Neon
	orb.Color = Color3.fromRGB(255, 226, 180)
	orb.Position = from
	orb.Parent = localFolder
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 160)
	light.Range = 10
	light.Brightness = 0.7
	light.Parent = orb
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.18, 0)
	a0.Parent = orb
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.18, 0)
	a1.Parent = orb
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.9
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 230, 190), Color3.fromRGB(255, 190, 220))
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = orb
	-- a soft arc: rise, travel high, settle onto the orb; eased so it never snaps
	local mid = (from + to) / 2 + Vector3.new(0, 18 + (to - from).Magnitude * 0.12, 0)
	local dur = math.clamp((to - from).Magnitude / 45, 2.5, 6)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - t0) / dur, 0, 1)
		local e = t * t * (3 - 2 * t)
		local p = from:Lerp(mid, e):Lerp(mid:Lerp(to, e), e)
		orb.Position = p + Vector3.new(0, math.sin(os.clock() * 6) * 0.15 * (1 - e), 0)
		if t >= 1 then
			conn:Disconnect()
			local burst = Instance.new("ParticleEmitter")
			burst.Texture = SPARK
			burst.Color = ColorSequence.new(Color3.fromRGB(255, 236, 200))
			burst.LightEmission = 1
			burst.Size = NumberSequence.new(0.5, 0)
			burst.Speed = NumberRange.new(3, 7)
			burst.SpreadAngle = Vector2.new(180, 180)
			burst.Lifetime = NumberRange.new(0.6, 1.1)
			burst.Rate = 0
			burst.Parent = orb
			burst:Emit(26)
			orb.Transparency = 1
			light.Enabled = false
			task.delay(1.3, function()
				orb:Destroy()
			end)
		end
	end)
end

-- lit lanterns breathe: slow, smooth variation (no harsh flicker)
local lanternLights = {}
local function track(d: Instance)
	if d.Name == "FlameLight" and d:IsA("PointLight") and d.Parent and d.Parent.Name == "Flame" then
		lanternLights[d] = { flame = d.Parent, seed = math.random() * 100, size = d.Parent.Size }
	end
end
for _, d in workspace:GetDescendants() do
	track(d)
end
workspace.DescendantAdded:Connect(track)

---------------------------------------------------------------------------------------- moonbloom
local bloomCC = Instance.new("ColorCorrectionEffect")
bloomCC.Name = "MoonbloomTint"
bloomCC.TintColor = Color3.new(1, 1, 1)
bloomCC.Parent = Lighting
local bloomEnd = 0
local petals
local function bloomOn(island: Instance, untilTime: number)
	bloomEnd = untilTime
	TweenService:Create(bloomCC, TweenInfo.new(4, Enum.EasingStyle.Sine), { TintColor = Color3.fromRGB(255, 238, 246), Saturation = 0.08, Brightness = 0.02 }):Play()
	local shrine = island:FindFirstChild("MoonShrine")
	local orb = shrine and shrine:FindFirstChild("MoonOrb")
	if orb and not orb:FindFirstChild("BloomGlow") then
		local g = Instance.new("PointLight")
		g.Name = "BloomGlow"
		g.Color = Color3.fromRGB(205, 215, 255)
		g.Range = 22
		g.Brightness = 0
		g.Parent = orb
		TweenService:Create(g, TweenInfo.new(3, Enum.EasingStyle.Sine), { Brightness = 1.4 }):Play()
		local sp = Instance.new("ParticleEmitter")
		sp.Name = "BloomMotes"
		sp.Texture = SPARK
		sp.Color = ColorSequence.new(Color3.fromRGB(220, 226, 255), Color3.fromRGB(255, 214, 236))
		sp.LightEmission = 1
		sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 0) })
		sp.Speed = NumberRange.new(0.6, 1.6)
		sp.SpreadAngle = Vector2.new(180, 180)
		sp.Lifetime = NumberRange.new(2.5, 4)
		sp.Rate = 14
		sp.Parent = orb
	end
	if not petals then
		-- petals drift round the player (a box that follows the camera, so it costs the same anywhere)
		petals = Instance.new("Part")
		petals.Name = "BloomPetals"
		petals.Anchored, petals.CanCollide, petals.CanQuery, petals.CanTouch = true, false, false, false
		petals.Transparency = 1
		petals.Size = Vector3.new(70, 1, 70)
		petals.Parent = localFolder
		local e = Instance.new("ParticleEmitter")
		e.Texture = SPARK
		e.Color = ColorSequence.new(Color3.fromRGB(255, 196, 220), Color3.fromRGB(255, 232, 240))
		e.LightEmission = 0.3
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.15, 0.45), NumberSequenceKeypoint.new(0.85, 0.4), NumberSequenceKeypoint.new(1, 0) })
		e.Speed = NumberRange.new(1.2, 2.6)
		e.EmissionDirection = Enum.NormalId.Bottom
		e.SpreadAngle = Vector2.new(35, 35)
		e.Acceleration = Vector3.new(1.4, -0.6, 0.6)
		e.Drag = 0.6
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-70, 70)
		e.Lifetime = NumberRange.new(7, 11)
		e.Rate = 0
		e.Parent = petals
		TweenService:Create(e, TweenInfo.new(5, Enum.EasingStyle.Sine), { Rate = 26 }):Play()
	end
end
local function bloomOff(island: Instance)
	TweenService:Create(bloomCC, TweenInfo.new(5, Enum.EasingStyle.Sine), { TintColor = Color3.new(1, 1, 1), Saturation = 0, Brightness = 0 }):Play()
	local shrine = island and island:FindFirstChild("MoonShrine")
	local orb = shrine and shrine:FindFirstChild("MoonOrb")
	if orb then
		local g = orb:FindFirstChild("BloomGlow")
		if g then
			TweenService:Create(g, TweenInfo.new(4), { Brightness = 0 }):Play()
			task.delay(4.2, function()
				g:Destroy()
			end)
		end
		local mo = orb:FindFirstChild("BloomMotes")
		if mo then
			mo.Enabled = false
			task.delay(4.5, function()
				mo:Destroy()
			end)
		end
	end
	if petals then
		local e = petals:FindFirstChildOfClass("ParticleEmitter")
		local p = petals
		petals = nil
		if e then
			TweenService:Create(e, TweenInfo.new(4), { Rate = 0 }):Play()
		end
		task.delay(12, function()
			p:Destroy()
		end)
	end
end
local bloomIsland
local function checkIsland(island: Instance)
	local u = island:GetAttribute("MoonbloomUntil") or 0
	if u > workspace:GetServerTimeNow() then
		bloomIsland = island
		bloomOn(island, u)
	end
end
for _, name in { "MoonveilNew" } do
	local isl = workspace:FindFirstChild(name)
	if isl then
		checkIsland(isl)
	end
end

----------------------------------------------------------------------------------- moonlit hollow
-- crystals and the lotus altar are MeshForge meshes made on this client (ForgeDress); the crystal song
-- only needs light, sparkle and a chime per note. Notes are a pentatonic run (C D E G A), so any order
-- sounds sweet and a wrong note never sounds harsh.
local Dress = require(script.Parent:WaitForChild("ForgeDress"))
Dress.start()
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local NOTE_PITCH = { 1, 1.122, 1.26, 1.498, 1.682 }

local function sparkle(at: BasePart | Attachment, colour: Color3, n: number, speed: number)
	local holder = at
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Color = ColorSequence.new(colour, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.3), NumberSequenceKeypoint.new(1, 0) })
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(50, 50)
	e.Acceleration = Vector3.new(0, 1.5, 0)
	e.Drag = 1.2
	e.Lifetime = NumberRange.new(0.9, 1.6)
	e.Rate = 0
	e.Parent = holder
	e:Emit(n)
	task.delay(2, function()
		e:Destroy()
	end)
end

local function crystalPulse(m: BasePart, k: number)
	local glow = m:FindFirstChild("Glow")
	local colour = Color3.fromRGB(170, 200, 255)
	if glow and glow:IsA("PointLight") then
		colour = glow.Color
		local base = glow:GetAttribute("Base") or glow.Brightness
		local baseRange = glow:GetAttribute("BaseRange") or glow.Range
		glow:SetAttribute("Base", base)
		glow:SetAttribute("BaseRange", baseRange)
		glow.Brightness = base + 2.4 * k
		glow.Range = baseRange + 5 * k
		TweenService:Create(glow, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Brightness = base, Range = baseRange }):Play()
	end
	local parts = Dress.parts(m)
	local cr = parts and parts.crystal
	if cr then
		cr.Transparency = 0
		TweenService:Create(cr, TweenInfo.new(1.1, Enum.EasingStyle.Sine), { Transparency = 0.18 }):Play()
	end
	sparkle(m, colour, math.floor(8 * k + 2), 3)
end

local function strike(m: BasePart, note: number, k: number?)
	crystalPulse(m, k or 1)
	Sfx.play("chime", m, 0.9, NOTE_PITCH[note] or 1)
end

local function falter(m: BasePart)
	local glow = m:FindFirstChild("Glow")
	if glow and glow:IsA("PointLight") then
		local base = glow:GetAttribute("Base") or glow.Brightness
		glow:SetAttribute("Base", base)
		glow.Brightness = 0.08
		TweenService:Create(glow, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { Brightness = base }):Play()
	end
	Sfx.play("chime", m, 0.45, 0.62)
end

local pearlBusy = false
local function pearlOpen(altar: BasePart)
	local parts = Dress.parts(altar)
	local pearl = parts and parts.pearl
	local light = altar:FindFirstChild("PearlLight")
	local att = altar:FindFirstChild("Pearl")
	if pearlBusy then
		return
	end
	pearlBusy = true
	-- the four crystals answer in a rising run, then the pearl lifts and glows
	local singing = altar.Parent and altar.Parent:FindFirstChild("Singing")
	if singing then
		for i = 1, 4 do
			local c = singing:FindFirstChild("Crystal" .. i)
			if c then
				task.delay(i * 0.16, strike, c, i, 0.7)
			end
		end
	end
	task.delay(0.9, function()
		Sfx.play("gliss", altar, 0.9)
		if light then
			TweenService:Create(light, TweenInfo.new(2.2, Enum.EasingStyle.Sine), { Brightness = 1.8 }):Play()
		end
		if pearl then
			local rest = pearl.CFrame
			TweenService:Create(pearl, TweenInfo.new(2.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = rest + Vector3.new(0, 1.3, 0) }):Play()
			task.delay(12, function()
				if pearl.Parent then
					TweenService:Create(pearl, TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = rest }):Play()
				end
			end)
		end
		if att then
			sparkle(att, Color3.fromRGB(236, 226, 255), 40, 5)
		end
		task.delay(12, function()
			if light then
				TweenService:Create(light, TweenInfo.new(3, Enum.EasingStyle.Sine), { Brightness = 0 }):Play()
			end
			task.wait(3)
			pearlBusy = false
		end)
	end)
end

-- area cards: walking into a Zone part with an AreaName shows its name softly in the middle of the
-- screen (once a minute at most), so a hidden place feels found
local Players = game:GetService("Players")
local areaZones: { BasePart } = {}
local function watchZone(d: Instance)
	if d:IsA("BasePart") and d:GetAttribute("AreaName") then
		table.insert(areaZones, d)
	end
end
for _, d in workspace:GetDescendants() do
	watchZone(d)
end
workspace.DescendantAdded:Connect(watchZone)
local shownAt: { [BasePart]: number } = {}
local insideZone: BasePart? = nil
local function areaCard(name: string, sub: string?)
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local GOLD = Color3.fromRGB(232, 198, 124)
	local GOLD_LIGHT = Color3.fromRGB(255, 240, 200)
	local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
	local SERIF_IT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Light, Enum.FontStyle.Italic)
	local old = pg:FindFirstChild("AreaCard")
	if old then
		old:Destroy() -- one card at a time
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "AreaCard"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	-- everything sits in one box so it scales with the screen height
	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.3)
	box.Size = UDim2.fromOffset(640, 130)
	box.Parent = gui
	local fit = Instance.new("UIScale")
	fit.Scale = math.clamp(camera.ViewportSize.Y / 820, 0.6, 1.2)
	fit.Parent = box
	-- a soft dark wash behind the words so they read over bright sky or blossom: nested faint pills, so
	-- the edges fall away in every direction instead of ending in a line
	local washes = {}
	for k, sz in { Vector2.new(640, 150), Vector2.new(540, 122), Vector2.new(440, 96), Vector2.new(340, 72) } do
		local wash = Instance.new("Frame")
		wash.BackgroundColor3 = Color3.fromRGB(10, 12, 30)
		wash.BackgroundTransparency = 1
		wash.BorderSizePixel = 0
		wash.AnchorPoint = Vector2.new(0.5, 0.5)
		wash.Position = UDim2.new(0.5, 0, 0, 72)
		wash.Size = UDim2.fromOffset(sz.X, sz.Y)
		wash.ZIndex = 0
		wash.Parent = box
		Instance.new("UICorner", wash).CornerRadius = UDim.new(1, 0)
		local wg = Instance.new("UIGradient")
		wg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
		wg.Parent = wash
		washes[k] = wash
	end
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.new(0.5, 0, 0, 52)
	title.Size = UDim2.fromOffset(640, 54)
	title.FontFace = SERIF
	title.Text = name
	title.TextSize = 44
	title.TextColor3 = Color3.fromRGB(248, 244, 255)
	title.TextStrokeColor3 = Color3.fromRGB(20, 22, 48)
	title.TextStrokeTransparency = 1
	title.TextTransparency = 1
	title.Parent = box
	-- the divider: two hairlines drawing outward from a small gold diamond
	local lines = {}
	for _, side in { -1, 1 } do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5)
		line.Position = UDim2.new(0.5, side * 9, 0, 88)
		line.Size = UDim2.fromOffset(0, 1)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = GOLD
		line.BackgroundTransparency = 0.2
		line.Parent = box
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new(if side < 0 then 1 else 0, if side < 0 then 0 else 1)
		g.Parent = line
		table.insert(lines, line)
	end
	local gem = Instance.new("Frame")
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Position = UDim2.new(0.5, 0, 0, 88)
	gem.Size = UDim2.fromOffset(0, 0)
	gem.Rotation = 45
	gem.BorderSizePixel = 0
	gem.BackgroundColor3 = GOLD_LIGHT
	gem.Parent = box
	local subL = Instance.new("TextLabel")
	subL.BackgroundTransparency = 1
	subL.AnchorPoint = Vector2.new(0.5, 0.5)
	subL.Position = UDim2.new(0.5, 0, 0, 110)
	subL.Size = UDim2.fromOffset(600, 24)
	subL.FontFace = SERIF_IT
	subL.Text = sub or ""
	subL.TextSize = 18
	subL.TextColor3 = Color3.fromRGB(214, 214, 240)
	subL.TextStrokeColor3 = Color3.fromRGB(20, 22, 48)
	subL.TextStrokeTransparency = 1
	subL.TextTransparency = 1
	subL.Parent = box
	gui.Parent = pg

	-- in: the title rises a little as it fades up, the lines draw out, the subtitle follows
	local inInfo = TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
	title.Position = UDim2.new(0.5, 0, 0, 62)
	TweenService:Create(title, TweenInfo.new(1.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 52) }):Play()
	TweenService:Create(title, inInfo, { TextTransparency = 0, TextStrokeTransparency = 0.7 }):Play()
	for _, w in washes do
		TweenService:Create(w, inInfo, { BackgroundTransparency = 0.93 }):Play()
	end
	TweenService:Create(gem, TweenInfo.new(0.7, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(7, 7) }):Play()
	for _, line in lines do
		TweenService:Create(line, TweenInfo.new(1.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(150, 1) }):Play()
	end
	task.delay(0.5, function()
		TweenService:Create(subL, inInfo, { TextTransparency = 0.05, TextStrokeTransparency = 0.8 }):Play()
	end)
	-- a few gold motes drift up around the name
	for k = 1, 7 do
		task.delay(0.2 + k * 0.18, function()
			if not gui.Parent then
				return
			end
			local m = Instance.new("Frame")
			local sz = math.random(3, 5)
			m.AnchorPoint = Vector2.new(0.5, 0.5)
			m.Position = UDim2.new(0.5, math.random(-230, 230), 0, math.random(40, 100))
			m.Size = UDim2.fromOffset(sz, sz)
			m.BorderSizePixel = 0
			m.BackgroundColor3 = if k % 2 == 0 then GOLD else GOLD_LIGHT
			m.BackgroundTransparency = 0.1
			m.Parent = box
			Instance.new("UICorner", m).CornerRadius = UDim.new(1, 0)
			local t = 2.2 + math.random() * 1.2
			TweenService:Create(m, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
				Position = m.Position + UDim2.fromOffset(math.random(-20, 20), -math.random(30, 60)), BackgroundTransparency = 1,
			}):Play()
			task.delay(t, function()
				m:Destroy()
			end)
		end)
	end
	task.delay(4.6, function()
		local out = TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		TweenService:Create(title, out, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(subL, out, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		for _, w in washes do
			TweenService:Create(w, out, { BackgroundTransparency = 1 }):Play()
		end
		TweenService:Create(gem, out, { BackgroundTransparency = 1 }):Play()
		for _, line in lines do
			TweenService:Create(line, out, { BackgroundTransparency = 1 }):Play()
		end
		task.wait(1.7)
		gui:Destroy()
	end)
end
-- zone ambience: a zone with an Ambience attribute (an rbxassetid) fades its loop in while you're
-- inside, and AmbientReverb (e.g. "Cave") colours every sound until you step out again
local SoundService = game:GetService("SoundService")
local ambSound: Sound? = nil
local baseReverb = SoundService.AmbientReverb
local function zoneAmbience(z: BasePart?)
	local old = ambSound
	ambSound = nil
	if old then
		local tw = TweenService:Create(old, TweenInfo.new(2.2, Enum.EasingStyle.Sine), { Volume = 0 })
		tw.Completed:Connect(function()
			old:Destroy()
		end)
		tw:Play()
	end
	local id = z and z:GetAttribute("Ambience")
	local rev = z and z:GetAttribute("AmbientReverb")
	local ok, enum = pcall(function()
		return (Enum.ReverbType :: any)[rev]
	end)
	SoundService.AmbientReverb = (rev and ok and enum) or baseReverb
	if id then
		local s = Instance.new("Sound")
		s.Name = "ZoneAmbience"
		s.SoundId = tostring(id)
		s.Looped = true
		s.Volume = 0
		s.Parent = SoundService
		s:Play()
		TweenService:Create(s, TweenInfo.new(2.6, Enum.EasingStyle.Sine), { Volume = z:GetAttribute("AmbienceVolume") or 0.35 }):Play()
		ambSound = s
	end
end
task.spawn(function()
	while true do
		task.wait(0.3)
		local ch = Players.LocalPlayer.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		if root then
			local now = os.clock()
			local found = nil
			for i = #areaZones, 1, -1 do
				local z = areaZones[i]
				if not z.Parent then
					table.remove(areaZones, i)
				else
					local lp = z.CFrame:PointToObjectSpace(root.Position)
					local h = z.Size / 2
					if math.abs(lp.X) < h.X and math.abs(lp.Y) < h.Y and math.abs(lp.Z) < h.Z then
						found = z
					end
				end
			end
			if found ~= insideZone then
				zoneAmbience(found)
				-- the map's area name reads this
				Players.LocalPlayer:SetAttribute("AreaNow", if found then found:GetAttribute("AreaName") else nil)
			end
			local bookOpen = false
			pcall(function()
				bookOpen = require(script.Parent.GameMenu).isOpen() -- no name card over the open Menu book
			end)
			if found and found ~= insideZone and not bookOpen and now - (shownAt[found] or -math.huge) > 60 then
				shownAt[found] = now
				areaCard(found:GetAttribute("AreaName"), found:GetAttribute("AreaSub"))
			end
			insideZone = found
		end
	end
end)

Remotes:WaitForChild("Wonders").OnClientEvent:Connect(function(kind, a, b, c, d)
	if kind == "hollowSong" then
		-- a: ordered list of crystals, b: seconds between notes
		task.spawn(function()
			for _, m in a do
				if m and m.Parent then
					strike(m, m:GetAttribute("Note") or 1, 1)
				end
				task.wait(b or 0.85)
			end
		end)
		return
	elseif kind == "hollowNote" then
		if a and a.Parent then
			strike(a, b or 1, 0.8)
		end
		return
	elseif kind == "hollowFail" then
		if a and a.Parent then
			falter(a)
		end
		return
	elseif kind == "hollowOpen" then
		if a and a.Parent then
			pearlOpen(a)
		end
		return
	end
	if kind == "lanternLit" then
		local flame = a and a:FindFirstChild("Flame")
		if flame then
			wisp(flame.Position, b)
		end
		return
	elseif kind == "moonbloom" then
		bloomIsland = a
		bloomOn(a, b)
		return
	end
	local pond = ponds[a]
	if not (pond and pond.built) then
		return
	end
	if kind == "koiFeed" then
		KoiPond.feed(pond, b)
	elseif kind == "goldenKoi" then
		KoiPond.golden(pond)
	end
end)

local frame = 0
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 1 / 15)
	frame += 1
	local now = os.clock()
	local cam = camera.CFrame.Position
	-- lantern flames breathe
	local t = os.clock()
	for light, rec in lanternLights do
		if not light.Parent then
			lanternLights[light] = nil
		elseif frame % 2 == 0 and light.Enabled and (rec.flame.Position - cam).Magnitude < 160 then -- slow drift: every 2nd frame is plenty
			local n = math.noise(t * 0.9, rec.seed)
			light.Brightness = 0.85 + n * 0.18
			if rec.sm == nil then
				rec.sm = rec.flame:FindFirstChildOfClass("SpecialMesh") or false
			end
			local sm = rec.sm
			if sm then
				local k = 1 + math.noise(t * 1.3, rec.seed + 7) * 0.08
				sm.Scale = Vector3.new(0.68 / k, 1 * k, 0.68 / k)
			end
		end
	end
	-- the Moonbloom: petals follow the camera; it fades when its time is up
	if petals then
		petals.CFrame = CFrame.new(cam + Vector3.new(0, 26, 0))
	end
	if bloomEnd > 0 and workspace:GetServerTimeNow() > bloomEnd then
		bloomEnd = 0
		bloomOff(bloomIsland)
	end
	for marker, pond in ponds do
		if not marker.Parent then
			pond.cleared = true
			KoiPond.clear(pond)
			ponds[marker] = nil
			continue
		end
		local d = (cam - pond.centre).Magnitude
		if d < NEAR and not pond.built and not pond.building then
			pond.cleared = false
			task.spawn(KoiPond.build, pond)
		elseif d > FAR and (pond.built or pond.building) then
			pond.cleared = true
			KoiPond.clear(pond)
		end
		if pond.built then
			KoiPond.step(pond, dt, now, cam, frame)
		end
	end
end)
