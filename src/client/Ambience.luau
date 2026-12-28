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
local DAY_TINT, NIGHT_TINT = Color3.fromRGB(255, 250, 244), Color3.fromRGB(196, 212, 255)
local GRASS = {
	[Enum.Material.Grass] = Terrain:GetMaterialColor(Enum.Material.Grass),
	[Enum.Material.LeafyGrass] = Terrain:GetMaterialColor(Enum.Material.LeafyGrass),
}
local NIGHT_GRASS = Color3.fromRGB(38, 70, 62)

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
	if grade and not moonveil then
		grade.TintColor = DAY_TINT:Lerp(NIGHT_TINT, n)
		grade.Saturation = lerp(0.12, 0.02, n)
		grade.Contrast = lerp(0.06, 0.12, n)
	end
	if bloom and not moonveil then
		-- night bloom stays on lamps and lanterns, not on a lit player's shirt (it was threshold 0.95, intensity 0.95)
		bloom.Intensity = lerp(0.35, 0.7, n)
		bloom.Threshold = lerp(1.7, 1.3, n)
		bloom.Size = lerp(28, 36, n)
	end
	if rays and not moonveil then
		rays.Intensity = lerp(0.06, 0, n)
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
