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

Remotes:WaitForChild("Wonders").OnClientEvent:Connect(function(kind, a, b, c, d)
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
		elseif light.Enabled and (rec.flame.Position - cam).Magnitude < 160 then
			local n = math.noise(t * 0.9, rec.seed)
			light.Brightness = 0.85 + n * 0.18
			local sm = rec.flame:FindFirstChildOfClass("SpecialMesh")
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
