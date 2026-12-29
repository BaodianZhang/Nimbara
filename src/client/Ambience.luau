-- Client-side mood lighting that follows the server's day/night clock: a cooler colour grade and
-- stronger bloom after dusk, lamps and glowcaps that brighten at night, grass that darkens with the
-- light, and fireflies drifting around the player.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Ambience = {}

local player = Players.LocalPlayer
local Terrain = workspace.Terrain

-- 0 in full daylight, 1 at night, easing through dawn (5-7) and dusk (17-19); matches Hub.skyLoop
function Ambience.night(): number
	local clock = Lighting.ClockTime
	if clock >= 7 and clock <= 17 then
		return 0
	elseif clock > 5 and clock < 7 then
		return 1 - (clock - 5) / 2
	elseif clock > 17 and clock < 19 then
		return (clock - 17) / 2
	end
	return 1
end

local NIGHT_LAMPS = 0.6
local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local grade = Lighting:FindFirstChild("NimbaraGrade") :: ColorCorrectionEffect?
local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")

-- Tone mapping: Roblox's filmic tone mapper (TonemapperPreset.Default) pinned explicitly, so the look never
-- falls back to the flat pre-2019 curve; the per-hour grade below does the rest of the "tone" work
if not Lighting:FindFirstChildOfClass("ColorGradingEffect") then
	local cg = Instance.new("ColorGradingEffect")
	cg.Name = "NimbaraTonemap"
	cg.TonemapperPreset = Enum.TonemapperPreset.Default
	cg.Parent = Lighting
end

-- The look of each hour (every server but Moonveil, which has MoonveilSky): an anime palette rather than one
-- day-to-night blend. Colour grade (tint, saturation, contrast, brightness), bloom (intensity, threshold, size)
-- and sun rays (intensity, spread). Low sun = long god rays and a soft warm bloom; noon = crisp and clear with a
-- high bloom threshold so nothing white glows; night = cool, gently lifted shadows, bloom only on lamps.
local rgb = Color3.fromRGB
local LOOK = {
	-- clock, tint, sat, con, bri, bloomI, bloomT, bloomS, raysI, raysSpread
	{ 0, rgb(200, 214, 255), 0.08, 0.08, 0.03, 0.6, 1.4, 36, 0, 0.5 },
	{ 4.8, rgb(206, 212, 255), 0.08, 0.08, 0.028, 0.6, 1.4, 36, 0, 0.5 },
	{ 5.8, rgb(255, 222, 236), 0.14, 0.05, 0.01, 0.55, 1.42, 36, 0.13, 0.75 },
	{ 7, rgb(255, 238, 224), 0.16, 0.06, 0.005, 0.45, 1.55, 32, 0.1, 0.7 },
	{ 9, rgb(255, 252, 248), 0.12, 0.05, 0, 0.35, 1.7, 28, 0.05, 0.55 },
	{ 15, rgb(255, 252, 248), 0.12, 0.05, 0, 0.35, 1.7, 28, 0.05, 0.55 },
	{ 16.8, rgb(255, 236, 214), 0.18, 0.07, 0.004, 0.45, 1.55, 32, 0.12, 0.75 },
	{ 17.9, rgb(255, 232, 218), 0.18, 0.06, 0.015, 0.5, 1.45, 34, 0.16, 0.8 },
	{ 18.8, rgb(240, 214, 240), 0.12, 0.07, 0.022, 0.56, 1.42, 36, 0.05, 0.7 },
	{ 20, rgb(204, 216, 255), 0.08, 0.08, 0.03, 0.6, 1.4, 36, 0, 0.5 },
	{ 24, rgb(200, 214, 255), 0.08, 0.08, 0.03, 0.6, 1.4, 36, 0, 0.5 },
}
local function lookAt(clock: number)
	for i = 1, #LOOK - 1 do
		local a, b = LOOK[i], LOOK[i + 1]
		if clock >= a[1] and clock <= b[1] then
			local t = (clock - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t)
			local out = {}
			for k = 2, #a do
				local x, y = a[k], b[k]
				out[k] = if typeof(x) == "Color3" then x:Lerp(y, t) else x + (y - x) * t
			end
			return out
		end
	end
	return LOOK[1]
end
Ambience.lookAt = lookAt
-- day grass: a cool fresh green (the place's own was a yellow-lime that went harsh under the noon sun, r7)
local GRASS = {
	[Enum.Material.Grass] = Color3.fromRGB(92, 152, 86),
	[Enum.Material.LeafyGrass] = Color3.fromRGB(70, 128, 72),
}
local NIGHT_GRASS = Color3.fromRGB(58, 100, 98) -- moonlit blue-green, not black (lighting r13)

-- glowcap caps: plain by day, neon at night
local glowParts: { [BasePart]: Color3 } = {}
local function trackGlow(p: Instance)
	if p:IsA("BasePart") then
		glowParts[p] = p.Color
	end
end
for _, p in CollectionService:GetTagged("NightGlow") do
	trackGlow(p)
end
CollectionService:GetInstanceAddedSignal("NightGlow"):Connect(trackGlow)
CollectionService:GetInstanceRemovedSignal("NightGlow"):Connect(function(p)
	glowParts[p] = nil
end)

---------------------------------------------------------------------------------------------------
-- Fireflies: an emitter on an invisible slab that follows the player, plus a few real light motes.
local fireflyRoot = Instance.new("Part")
fireflyRoot.Name = "Fireflies"
fireflyRoot.Anchored = true
fireflyRoot.CanCollide = false
fireflyRoot.CanQuery = false
fireflyRoot.CanTouch = false
fireflyRoot.Transparency = 1
fireflyRoot.Size = Vector3.new(70, 5, 70)
fireflyRoot.Parent = workspace.CurrentCamera

local emitter = Instance.new("ParticleEmitter")
emitter.Shape = Enum.ParticleEmitterShape.Box
emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
emitter.Color = ColorSequence.new(Color3.fromRGB(214, 255, 140), Color3.fromRGB(255, 226, 120))
emitter.LightEmission = 1
emitter.LightInfluence = 0
emitter.Lifetime = NumberRange.new(4, 7)
emitter.Speed = NumberRange.new(0.3, 1)
emitter.SpreadAngle = Vector2.new(180, 180)
emitter.Acceleration = Vector3.new(0, 0.15, 0)
emitter.RotSpeed = NumberRange.new(-30, 30)
emitter.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.15, 0.35),
	NumberSequenceKeypoint.new(0.3, 0.12),
	NumberSequenceKeypoint.new(0.5, 0.38),
	NumberSequenceKeypoint.new(0.7, 0.1),
	NumberSequenceKeypoint.new(0.85, 0.32),
	NumberSequenceKeypoint.new(1, 0),
})
emitter.Rate = 0
emitter.Parent = fireflyRoot

local motes = {}
for i = 1, 6 do
	local p = Instance.new("Part")
	p.Name = "Firefly"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * 0.18
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(226, 255, 150)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(210, 255, 140)
	l.Range = 5
	l.Brightness = 0
	l.Parent = p
	p.Parent = workspace.CurrentCamera
	motes[i] = { part = p, light = l, seed = i * 17.3, home = Vector3.zero }
end

---------------------------------------------------------------------------------------------------
local lastSlow = 0
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
local function step()
	local n = Ambience.night()
	local now = os.clock()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?

	-- fireflies only near the ground, after dusk
	if root then
		groundParams.FilterDescendantsInstances = { player.Character :: Model, workspace.CurrentCamera }
		local ray = workspace:Raycast(root.Position, Vector3.new(0, -30, 0), groundParams)
		local ground = if ray then ray.Position else root.Position - Vector3.new(0, 3, 0)
		fireflyRoot.CFrame = CFrame.new(ground + Vector3.new(0, 2.5, 0))
		emitter.Rate = if n > 0.3 then 16 * n else 0
		for i, m in motes do
			if (m.home - ground).Magnitude > 30 then
				m.home = ground + Vector3.new(math.cos(i * 1.05) * (6 + i * 2), 0, math.sin(i * 1.05) * (6 + i * 2))
			end
			local t = now * 0.35 + m.seed
			m.part.Position = m.home + Vector3.new(math.sin(t) * 3, 1.6 + math.sin(t * 1.7) * 0.9, math.cos(t * 0.8) * 3)
			local blink = 0.5 + 0.5 * math.sin(now * 2.3 + m.seed)
			m.light.Brightness = n * 1.6 * blink
			m.part.Transparency = 1 - n * (0.3 + 0.7 * blink)
		end
	end

	if now - lastSlow < 0.25 then
		return
	end
	lastSlow = now

	-- on Moonveil's own servers MoonveilSky drives the grade, bloom and rays, and the terrain keeps its painted slots
	local moonveil = workspace:GetAttribute("MoonveilSky") == true
	local look = if moonveil then nil else Ambience.lookAt(Lighting.ClockTime) -- (via the table: a Studio test can swap it)
	if grade and look then
		grade.TintColor = look[2]
		grade.Saturation = look[3]
		grade.Contrast = look[4]
		grade.Brightness = look[5]
	end
	if bloom and look then
		-- night bloom stays on lamps and lanterns, not on a lit player's shirt (threshold never under 1.3)
		bloom.Intensity = look[6]
		bloom.Threshold = look[7]
		bloom.Size = look[8]
	end
	if rays and look then
		-- volumetric feel: long soft god rays when the sun is low, barely any at noon
		rays.Intensity = look[9]
		rays.Spread = look[10]
	end
	for mat, day in (if moonveil then {} else GRASS) do
		Terrain:SetMaterialColor(mat, day:Lerp(NIGHT_GRASS, n * 0.55))
	end
	for _, l in CollectionService:GetTagged("NightLight") do
		if l:IsA("Light") then
			local day, nightB = l:GetAttribute("Day") or 0.4, l:GetAttribute("Night") or 2
			-- night lamps at 60% of their old strength: they still pool light, but no longer flood whoever walks past
			l.Brightness = lerp(day, nightB * NIGHT_LAMPS, n)
		end
	end
	local glowing = n > 0.45
	for p, dayColor in glowParts do
		if p.Parent then
			p.Material = if glowing then Enum.Material.Neon else Enum.Material.SmoothPlastic
			p.Color = if glowing then dayColor:Lerp(p:GetAttribute("GlowColor") or dayColor, n) else dayColor
		else
			glowParts[p] = nil
		end
	end
end

function Ambience.init()
	RunService.RenderStepped:Connect(step)
	-- Christmas lights: a slow chase runs along each strand, and now and then a bulb twinkles
	task.spawn(function()
		while true do
			local t = os.clock()
			for _, b in CollectionService:GetTagged("XmasBulb") do
				if b:IsA("BasePart") then
					local i = b:GetAttribute("Index") or 0
					local wave = math.sin(t * 2.2 - i * 0.55) * 0.5 + 0.5
					local twinkle = if math.random() < 0.015 then 0.6 else 0
					b.Transparency = math.clamp(0.05 + (1 - wave) * 0.45 + twinkle, 0, 0.85)
				end
			end
			task.wait(0.08)
		end
	end)
end

return Ambience
