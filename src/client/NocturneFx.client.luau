-- NocturneFx (client): the Moonwell Heart's fight effects (server SanctumHeart).
--   * the four Moonfire braziers: carved stone bowls on three legs. Ready: a pilot spark and a slow pulse on the
--     rim (light me). Lit: a tall pale-blue moonfire with sparks, a strong light and heat shimmer. Cooling: embers
--     and a thread of smoke.
--   * the crescent beams: two blades of moonlight sweeping round the well, drawn from the folder's BeamStart /
--     BeamA0 / BeamSpeed / BeamDur so every client sweeps in step with the server's hits (server time).
--   * the eclipse: SanctumHud's grade darkens from the folder's Eclipse flag (this script only eases the factor).
-- Everything is built locally (nothing replicates but the attributes) and eased per frame.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local L = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("SanctumLayout"))

local player = Players.LocalPlayer
local MOONFIRE = Color3.fromRGB(170, 200, 255)
local MOONFIRE_CORE = Color3.fromRGB(235, 245, 255)
local STONE = Color3.fromRGB(78, 80, 110)
local STONE_DARK = Color3.fromRGB(48, 48, 76)
local GOLD = Color3.fromRGB(226, 190, 120)
local BEAM = Color3.fromRGB(196, 176, 255)

local function folderNow(): Folder?
	local s = workspace:FindFirstChild("Sanctum")
	local p = s and s:FindFirstChild("Props")
	return p and p:FindFirstChild("Heart") :: Folder?
end

local function part(parent: Instance, props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function cyl(parent: Instance, name: string, at: Vector3, d: number, h: number, colour: Color3, mat: Enum.Material?): BasePart
	return part(parent, {
		Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, d, d), CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2),
		Color = colour, Material = mat or Enum.Material.Slate,
	})
end

---------------------------------------------------------------------------------------------------
-- braziers

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/fire_main.dds"
	e.LightEmission = 1
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

local function buildBrazier(i: number, base: Vector3)
	local m = Instance.new("Model")
	m.Name = "MoonfireBrazier" .. i
	-- a stepped plinth, three curved legs, a deep bowl with a gold lip and a ring of moon-phase studs
	cyl(m, "Plinth", base + Vector3.new(0, 0.2, 0), 4.4, 0.4, STONE_DARK)
	cyl(m, "Step", base + Vector3.new(0, 0.55, 0), 3.6, 0.3, STONE)
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3 + i
		local foot = base + Vector3.new(math.sin(a) * 1.25, 0.7, math.cos(a) * 1.25)
		local knee = base + Vector3.new(math.sin(a) * 1.45, 2.0, math.cos(a) * 1.45)
		local top = base + Vector3.new(math.sin(a) * 0.95, 3.1, math.cos(a) * 0.95)
		for _, seg in { { foot, knee }, { knee, top } } do
			local a0, a1 = seg[1], seg[2]
			part(m, { Name = "Leg", Size = Vector3.new(0.32, 0.32, (a1 - a0).Magnitude + 0.1), CFrame = CFrame.lookAt((a0 + a1) / 2, a1), Color = STONE, Material = Enum.Material.Slate })
		end
		part(m, { Name = "Claw", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, CFrame = CFrame.new(foot), Color = GOLD, Material = Enum.Material.Metal })
	end
	cyl(m, "BowlBase", base + Vector3.new(0, 3.0, 0), 1.6, 0.35, STONE)
	cyl(m, "Bowl", base + Vector3.new(0, 3.45, 0), 2.6, 0.6, STONE)
	cyl(m, "BowlTop", base + Vector3.new(0, 3.85, 0), 3.1, 0.3, STONE)
	cyl(m, "Lip", base + Vector3.new(0, 4.03, 0), 3.25, 0.08, GOLD, Enum.Material.Metal)
	for k = 0, 7 do
		local a = k * math.pi / 4
		part(m, { Name = "Stud", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.26, CFrame = CFrame.new(base + Vector3.new(math.sin(a) * 1.32, 3.45, math.cos(a) * 1.32)), Color = if k % 2 == 0 then GOLD else MOONFIRE, Material = if k % 2 == 0 then Enum.Material.Metal else Enum.Material.Neon })
	end
	local coals = cyl(m, "Coals", base + Vector3.new(0, 3.98, 0), 2.6, 0.1, Color3.fromRGB(40, 40, 60), Enum.Material.Neon)
	local fireAt = part(m, { Name = "FireAt", Size = Vector3.new(2, 0.2, 2), CFrame = CFrame.new(base + Vector3.new(0, 4.1, 0)), Transparency = 1 })
	local light = Instance.new("PointLight")
	light.Color = MOONFIRE
	light.Range = 0
	light.Brightness = 0
	light.Shadows = true
	light.Parent = fireAt
	local flames = emitter(fireAt, {
		Name = "Flames", Color = ColorSequence.new(MOONFIRE_CORE, MOONFIRE),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(0.6, 1.1), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.7, 1.1), Speed = NumberRange.new(4, 6.5), SpreadAngle = Vector2.new(12, 12), Rate = 0,
		RotSpeed = NumberRange.new(-60, 60), Rotation = NumberRange.new(0, 360), Acceleration = Vector3.new(0, 2, 0),
	})
	local sparks = emitter(fireAt, {
		Name = "Sparks", Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(MOONFIRE_CORE),
		Size = NumberSequence.new(0.16, 0), Lifetime = NumberRange.new(1, 2), Speed = NumberRange.new(5, 9), SpreadAngle = Vector2.new(30, 30), Rate = 0,
		Acceleration = Vector3.new(0, -3, 0),
	})
	local smoke = emitter(fireAt, {
		Name = "Smoke", Texture = "rbxasset://textures/particles/smoke_main.dds", LightEmission = 0, Color = ColorSequence.new(Color3.fromRGB(120, 120, 150)),
		Size = NumberSequence.new(0.6, 2.4), Transparency = NumberSequence.new(0.7, 1), Lifetime = NumberRange.new(2.5, 3.5), Speed = NumberRange.new(1.5, 2.5),
		SpreadAngle = Vector2.new(8, 8), Rate = 0,
	})
	-- the pilot: a little spark that says "I can be lit", and a ring of light on the floor round the brazier
	local ring = part(m, { Name = "ReadyRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 7, 7), CFrame = CFrame.new(base + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color = MOONFIRE, Material = Enum.Material.Neon, Transparency = 1 })
	m.Parent = workspace:FindFirstChild("SanctumArt") or workspace
	return { model = m, light = light, flames = flames, sparks = sparks, smoke = smoke, coals = coals, ring = ring, k = 0, ember = 0 }
end

local braziers = {}
local beams: { BasePart }? = nil

local function ensureBuilt(f: Folder)
	if #braziers > 0 and braziers[1].model.Parent then
		return
	end
	braziers = {}
	for i = 1, 4 do
		local b = f:FindFirstChild("Brazier" .. i) :: BasePart?
		if b then
			braziers[i] = buildBrazier(i, b.Position - Vector3.new(0, b.Size.Y / 2, 0))
		end
	end
end

local function buildBeams(parent: Instance): { BasePart }
	local out = {}
	for k = 1, 2 do
		local glowPart = part(parent, { Name = "CrescentBeam" .. k, Size = Vector3.new(3.4, 1.2, 46), Color = BEAM, Material = Enum.Material.Neon, Transparency = 1 })
		local core = part(glowPart, { Name = "Core", Size = Vector3.new(0.9, 0.5, 46), Color = Color3.fromRGB(246, 244, 255), Material = Enum.Material.Neon, Transparency = 1 })
		local dust = emitter(glowPart, {
			Name = "Moondust", Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(240, 236, 255), BEAM),
			Size = NumberSequence.new(0.3, 0), Lifetime = NumberRange.new(0.6, 1.2), Speed = NumberRange.new(1, 3), SpreadAngle = Vector2.new(180, 180), Rate = 0,
		})
		dust.Shape = Enum.ParticleEmitterShape.Box
		table.insert(out, glowPart)
		core.Name = "Core"
	end
	return out
end

---------------------------------------------------------------------------------------------------

---------------------------------------------------------------------------------------------------
local eclipseK = 0
-- the moth's moves, dressed: each Moth state the server sets gets its own effect, started on the change
--   dive      two wingtip ribbons of moonlight (Trails) that stream behind it
--   gust      wind slashes fanning out of its wings along the gust, curling as they fade
--   nova      a white flash swelling from the well as the ring leaves it
--   dazzled   starbursts round its head (the brazier's light in its eyes)
--   eclipse   the moon above the oculus is swallowed: a dark disc slides over it and leaves a burning corona
--   defeat    a burst of glowing scales and a last flare of light

local fxFolder: Folder? = nil
local function fx(): Folder
	if not fxFolder or not fxFolder.Parent then
		local ff = Instance.new("Folder")
		ff.Name = "NocturneFx"
		ff.Parent = workspace
		fxFolder = ff
	end
	return fxFolder :: Folder
end

local boss: Model? = nil
local lastState: string? = nil
local trailBits: { Instance } = {}
local live: { { part: BasePart, t0: number, life: number, step: (BasePart, number) -> () } } = {}

local function findBoss(): Model?
	if boss and boss.Parent then
		return boss
	end
	local raid = workspace:FindFirstChild("Raid")
	local en = raid and raid:FindFirstChild("Enemies")
	boss = en and en:FindFirstChild("Nocturne") :: Model?
	return boss
end

local function spawnLive(p: BasePart, life: number, step: (BasePart, number) -> ())
	table.insert(live, { part = p, t0 = os.clock(), life = life, step = step })
end

local function setTrails(root: BasePart, on: boolean)
	if on and #trailBits == 0 then
		for _, sx in { -1, 1 } do
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(sx * 10.5, 0.4, -1.5)
			a0.Parent = root
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(sx * 8.5, -0.4, 1.5)
			a1.Parent = root
			local tr = Instance.new("Trail")
			tr.Attachment0, tr.Attachment1 = a0, a1
			tr.Lifetime = 0.45
			tr.LightEmission = 1
			tr.Color = ColorSequence.new(Color3.fromRGB(240, 236, 255), BEAM)
			tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
			tr.WidthScale = NumberSequence.new(1, 0.2)
			tr.FaceCamera = true
			tr.Parent = root
			table.insert(trailBits, a0)
			table.insert(trailBits, a1)
			table.insert(trailBits, tr)
		end
	elseif not on and #trailBits > 0 then
		for _, b in trailBits do
			if b:IsA("Trail") then
				(b :: Trail).Enabled = false
			end
			task.delay(0.6, function()
				b:Destroy()
			end)
		end
		trailBits = {}
	end
end

local function gustBurst(root: BasePart)
	local cf = root.CFrame
	local fwd = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	fwd = if fwd.Magnitude > 0.01 then fwd.Unit else Vector3.zAxis
	local origin = Vector3.new(root.Position.X, L.centre("Heart").Y + 1.5, root.Position.Z)
	for i = 1, 11 do
		local a = math.rad(-38 + 76 * (i - 1) / 10) + (math.random() - 0.5) * 0.08
		local dir = CFrame.fromAxisAngle(Vector3.yAxis, a):VectorToWorldSpace(fwd)
		local len = 3 + math.random() * 2.5
		local p = part(fx(), { Name = "GustSlash", Size = Vector3.new(0.18, 0.18, len), Color = Color3.fromRGB(226, 240, 255), Material = Enum.Material.Neon, Transparency = 0.2 })
		local h = 0.6 + math.random() * 2.2
		local curl = (math.random() - 0.5) * 1.4
		spawnLive(p, 0.55 + math.random() * 0.2, function(bp, u)
			local d = 4 + 20 * (1 - (1 - u) ^ 2)
			local bend = CFrame.fromAxisAngle(Vector3.yAxis, curl * u):VectorToWorldSpace(dir)
			local at = origin + dir * d + Vector3.new(0, h, 0)
			bp.CFrame = CFrame.lookAt(at, at + bend)
			bp.Size = Vector3.new(0.18 * (1 - u) + 0.04, 0.18 * (1 - u) + 0.04, len * (1 - 0.5 * u))
			bp.Transparency = 0.2 + 0.8 * u
		end)
	end
end

local function novaFlash()
	local c = L.centre("Heart") + Vector3.new(0, 4, 0)
	local p = part(fx(), { Name = "NovaFlash", Shape = Enum.PartType.Ball, Size = Vector3.one * 4, Color = Color3.fromRGB(236, 232, 255), Material = Enum.Material.Neon, Transparency = 0.1, CFrame = CFrame.new(c) })
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = Color3.fromRGB(210, 200, 255), 40, 4
	l.Parent = p
	spawnLive(p, 0.6, function(bp, u)
		bp.Size = Vector3.one * (4 + 16 * u)
		bp.Transparency = 0.1 + 0.9 * u
		l.Brightness = 4 * (1 - u)
	end)
end

local function dazzleBurst(root: BasePart)
	local head = root.CFrame * Vector3.new(0, 1.2, -4.5)
	for i = 1, 6 do
		local a = i * math.pi / 3
		local p = part(fx(), { Name = "DazzleStar", Size = Vector3.new(0.2, 0.2, 2.2), Color = Color3.fromRGB(255, 236, 190), Material = Enum.Material.Neon, Transparency = 0 })
		local dir = (root.CFrame:VectorToWorldSpace(Vector3.new(math.cos(a), math.sin(a), 0))).Unit
		spawnLive(p, 0.5, function(bp, u)
			local at = head + dir * (1 + 3.5 * u)
			bp.CFrame = CFrame.lookAt(at, at + dir)
			bp.Size = Vector3.new(0.2, 0.2, 2.2 * (1 - u) + 0.2)
			bp.Transparency = u
		end)
	end
end

local function scaleBurst(at: Vector3)
	local p = part(fx(), { Name = "ScaleBurst", Size = Vector3.one * 0.5, Transparency = 1, CFrame = CFrame.new(at) })
	local e = emitter(p, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(246, 240, 255), Color3.fromRGB(190, 170, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) }), Lifetime = NumberRange.new(1.5, 3),
		Speed = NumberRange.new(8, 22), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -4, 0), Drag = 1.5, Rate = 0,
	})
	e:Emit(160)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = Color3.fromRGB(220, 210, 255), 50, 6
	l.Parent = p
	spawnLive(p, 3.2, function(_, u)
		l.Brightness = 6 * (1 - u) ^ 2
	end)
end

-- the moon over the oculus and the disc that swallows it
local moon: { disc: BasePart, shadow: BasePart, corona: BasePart }? = nil
local function buildMoon()
	local c = L.centre("Heart") + Vector3.new(0, 72, 0)
	local down = CFrame.new(c) * CFrame.Angles(0, 0, math.pi / 2)
	local disc = part(fx(), { Name = "HeartMoon", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 26, 26), Color = Color3.fromRGB(232, 236, 255), Material = Enum.Material.Neon, CFrame = down })
	local corona = part(fx(), { Name = "HeartCorona", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 31, 31), Color = Color3.fromRGB(210, 190, 255), Material = Enum.Material.Neon, Transparency = 1, CFrame = down * CFrame.new(0.3, 0, 0) })
	local shadow = part(fx(), { Name = "HeartEclipse", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 26.6, 26.6), Color = Color3.fromRGB(8, 6, 20), Material = Enum.Material.SmoothPlastic, CFrame = down * CFrame.new(-0.4, 40, 0) })
	moon = { disc = disc, shadow = shadow, corona = corona }
end

local function mothFx(dt: number, now: number, f: Folder)
	if not moon or not moon.disc.Parent then
		buildMoon()
	end
	local m = moon :: any
	local c = L.centre("Heart") + Vector3.new(0, 72, 0)
	local down = CFrame.new(c) * CFrame.Angles(0, 0, math.pi / 2)
	-- the eclipse slides the dark disc over the moon (eclipseK), the corona flares as it covers
	local k = eclipseK
	m.shadow.CFrame = down * CFrame.new(-0.4, 30 * (1 - k), 4 * (1 - k))
	m.corona.Transparency = 1 - 0.75 * math.clamp((k - 0.6) / 0.4, 0, 1) * (0.85 + 0.15 * math.sin(now * 3))
	m.disc.Transparency = if f:GetAttribute("Defeated") then 0 else 0.05
	local b = findBoss()
	local root = b and b:FindFirstChild("Root") :: BasePart?
	local st = b and b:GetAttribute("Moth") :: string?
	if root and st ~= lastState then
		if st == "gust" then
			gustBurst(root)
		elseif st == "nova" then
			novaFlash()
		elseif st == "dazzled" then
			dazzleBurst(root)
		end
		setTrails(root, st == "dive")
		lastState = st
	end
	if root and st == "dazzled" and math.random() < dt * 2.5 then
		dazzleBurst(root)
	end
	if lastState and not root then
		-- it fell: the burst where it last was
		if boss == nil or not (boss :: Model).Parent then
			local at = L.centre("Heart") + Vector3.new(0, 6, 0)
			if f:GetAttribute("Defeated") then
				scaleBurst(at)
			end
			lastState = nil
			trailBits = {}
		end
	end
	for i = #live, 1, -1 do
		local it = live[i]
		local u = (now - it.t0) / it.life
		if u >= 1 or not it.part.Parent then
			it.part:Destroy()
			table.remove(live, i)
		else
			it.step(it.part, u)
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.1)
	local f = folderNow()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local near = f ~= nil and root ~= nil and (root.Position - L.centre("Heart")).Magnitude < 160
	if not near or not f then
		if eclipseK > 0 then
			eclipseK = 0
			player:SetAttribute("EclipseK", 0)
		end
		return
	end
	ensureBuilt(f)
	local now = os.clock()
	local k = 1 - math.exp(-dt * 4)
	for i, b in braziers do
		local st = f:GetAttribute("Brazier" .. i) or "ready"
		local want = if st == "lit" then 1 else 0
		b.k += (want - b.k) * k
		b.ember += ((if st == "cooling" then 1 else 0) - b.ember) * k
		local flick = 1 + 0.12 * math.sin(now * 13 + i) + 0.08 * math.sin(now * 21 + i * 2)
		b.light.Range = 4 + 20 * b.k + 5 * b.ember
		b.light.Brightness = (0.4 * b.ember + 2.6 * b.k) * flick
		b.light.Color = MOONFIRE:Lerp(Color3.fromRGB(255, 160, 120), b.ember * (1 - b.k))
		b.flames.Rate = 70 * b.k
		b.sparks.Rate = 10 * b.k
		b.smoke.Rate = 4 * b.ember
		b.coals.Color = Color3.fromRGB(40, 40, 60):Lerp(MOONFIRE_CORE, b.k):Lerp(Color3.fromRGB(255, 120, 80), b.ember * 0.5 * (1 - b.k))
		-- ready: the ring pulses gently so a newcomer sees what can be used
		local ready = st == "ready" and f:GetAttribute("Defeated") ~= true
		b.ring.Transparency = if ready then 0.75 + 0.15 * math.sin(now * 3 + i) else 1
	end
	-- the crescent beams
	local start = f:GetAttribute("BeamStart") or 0
	local dur = f:GetAttribute("BeamDur") or 0
	local tnow = workspace:GetServerTimeNow()
	local el = tnow - start
	if start > 0 and el > -0.05 and el < dur + 0.3 then
		if not beams or not beams[1].Parent then
			beams = buildBeams(workspace:FindFirstChild("SanctumArt") or workspace)
		end
		local a0 = f:GetAttribute("BeamA0") or 0
		local speed = f:GetAttribute("BeamSpeed") or 0.5
		local ang = a0 + speed * math.max(0, el)
		local fade = math.clamp(el / 0.25, 0, 1) * math.clamp((dur - el) / 0.3, 0, 1)
		local c = L.centre("Heart") + Vector3.new(0, 1.4, 0)
		for kk, bp in beams :: { BasePart } do
			local a = ang + (kk - 1) * math.pi
			local dir = Vector3.new(math.sin(a), 0, math.cos(a))
			local width = 1 + 0.08 * math.sin(now * 20 + kk)
			bp.Size = Vector3.new(3.4 * width, 1.2, 46)
			bp.CFrame = CFrame.lookAt(c + dir * 25, c + dir * 48)
			bp.Transparency = 1 - 0.6 * fade
			local core = bp:FindFirstChild("Core") :: BasePart
			core.CFrame = bp.CFrame
			core.Transparency = 1 - 0.9 * fade
			local dust = bp:FindFirstChild("Moondust") :: ParticleEmitter
			dust.Rate = 60 * fade
		end
	elseif beams then
		for _, bp in beams do
			bp:Destroy()
		end
		beams = nil
	end
	-- the eclipse factor eases in and out; SanctumHud's grade reads it
	local want = if f:GetAttribute("Eclipse") then 1 else 0
	eclipseK += (want - eclipseK) * (1 - math.exp(-dt * 1.5))
	player:SetAttribute("EclipseK", eclipseK)
	mothFx(dt, now, f)
end)
