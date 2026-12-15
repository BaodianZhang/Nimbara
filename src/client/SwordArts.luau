-- Sword arts and lock-on (client). Every blade has its own special move (Config.Arts); this module
-- plays its effects, timed to match the server's hits. Lock-on picks a monster in view: a turning
-- reticle marks it, the character keeps facing it and the camera swings to keep both in frame.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local SwordArts = {}
local player = Players.LocalPlayer
local rng = Random.new()
local deps -- fxFolder, burstAt, sparksAt, ringAt, streak, arc, addShake, Sfx, MobFx, toast

local Ang = CFrame.Angles
local UP = Vector3.yAxis
-- Nimbara's own high-resolution flipbooks (4x4 sheets: emit() sets the layout for them)
local FxTextures = require(script.Parent.FxTextures)
local SMOKE = FxTextures.uri("smoke_flipbook")
local SPARK = FxTextures.uri("spark_flipbook")

local function fxPart(props, class: string?): BasePart
	local p = Instance.new(class or "Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	for k, v in props do
		p[k] = v
	end
	p.Parent = deps.fxFolder
	return p
end
local function tween(i: Instance, t: number, props, style: Enum.EasingStyle?, dir: Enum.EasingDirection?, delay: number?)
	local tw = TweenService:Create(i, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	-- a delayed tween waits before it is played: played at once, it would cancel any tween still
	-- running on the same property (a slab's rise, a puff's fade-in)
	if delay and delay > 0 then
		task.delay(delay, function()
			if i.Parent then
				tw:Play()
			end
		end)
	else
		tw:Play()
	end
	return tw
end
local function seq(...)
	local v = { ... }
	local keys = {}
	for i, x in v do
		table.insert(keys, NumberSequenceKeypoint.new((i - 1) / (#v - 1), x))
	end
	return NumberSequence.new(keys)
end
-- a one-shot particle burst
local function emit(pos: Vector3, count: number, props)
	local a = fxPart({ Transparency = 1, Size = Vector3.one * 0.2, Position = pos })
	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.SpreadAngle = Vector2.new(180, 180)
	if props.Texture == SMOKE or props.Texture == SPARK then
		pe.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		pe.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	end
	for k, v in props do
		pe[k] = v
	end
	pe.Parent = a
	pe:Emit(count)
	Debris:AddItem(a, 3)
end
-- a flat ring racing outwards along the ground
local function shockwave(at: Vector3, radius: number, color: Color3, time: number, thick: number?)
	local r = fxPart({ Shape = Enum.PartType.Cylinder, Color = color, Transparency = 0.15, Size = Vector3.new(thick or 0.25, 1, 1), CFrame = CFrame.new(at + Vector3.new(0, 0.25, 0)) * Ang(0, 0, math.rad(90)) })
	tween(r, time, { Size = Vector3.new(0.05, radius * 2, radius * 2), Transparency = 1 })
	Debris:AddItem(r, time + 0.05)
end
local function flashLight(at: Vector3, color: Color3, range: number, brightness: number, time: number)
	local a = fxPart({ Transparency = 1, Size = Vector3.one * 0.2, Position = at })
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = a
	tween(l, time, { Brightness = 0 })
	Debris:AddItem(a, time + 0.05)
end
local function near(at: Vector3, dist: number): boolean
	local cam = workspace.CurrentCamera
	return cam ~= nil and (cam.CFrame.Position - at).Magnitude < dist
end

---------------------------------------------------------------------------------------------------
-- The arts
local FX = {}

-- Skull Bonk: a two-handed smash. Wood chips, a puff of dust, a dent of cracks in the ground.
function FX.bonk(_, at: Vector3, def)
	task.delay(0.26, function()
		deps.burstAt(at + Vector3.new(0, 0.6, 0), Color3.fromRGB(196, 170, 130), 16, 1.1)
		shockwave(at, 6, def.color, 0.35)
		deps.MobFx.groundCracks(at, 4, Color3.fromRGB(255, 190, 110), 5)
		deps.MobFx.flingDebris(at, 6, Color3.fromRGB(150, 110, 70), 10, 0.5)
		deps.Sfx.play("slam", at, 0.9, 1.15)
		deps.Sfx.play("smash", at)
		deps.Sfx.play("hit", at)
		if near(at, 40) then
			deps.addShake(0.4)
		end
	end)
end

-- Rockbreaker: the blade drives into the ground and a fissure tears forward, slabs of stone jutting
-- up on both sides of it.
function FX.line(_, a: Vector3, def, b: Vector3)
	-- the detailed version: faceted stone, a molten seam, flipbook dust (AbilityFx); this one is the
	-- fallback for devices that can't build its meshes
	local AbilityFx = require(script.Parent.AbilityFx)
	if AbilityFx.ready() and AbilityFx.rockbreaker(a, b, def.color) then
		return
	end
	local dir = (b - a) * Vector3.new(1, 0, 1)
	local len = dir.Magnitude
	if len < 1 then
		return
	end
	dir = dir.Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local steps = math.floor(len / 1.4)
	task.delay(0.28, function()
		deps.Sfx.play("crumble", a, 1, 0.8)
		deps.Sfx.play("slam", a, 0.8, 0.9)
		deps.Sfx.play("smash", a, 1, 0.8)
		if near(a, 50) then
			deps.addShake(0.45)
		end
		-- the glowing crack along the line
		local mid = a:Lerp(b, 0.5)
		local scar = fxPart({ Material = Enum.Material.Slate, Color = Color3.fromRGB(40, 34, 30), Size = Vector3.new(1.1, 0.12, len), CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.08, 0), mid + Vector3.new(0, 0.08, 0) + dir) })
		local hot = fxPart({ Color = Color3.fromRGB(255, 170, 90), Size = Vector3.new(0.35, 0.14, 0.1), CFrame = CFrame.lookAt(a + Vector3.new(0, 0.1, 0), a + Vector3.new(0, 0.1, 0) + dir) })
		tween(hot, 0.25, { Size = Vector3.new(0.35, 0.14, len), CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.1, 0), mid + Vector3.new(0, 0.1, 0) + dir) }, Enum.EasingStyle.Linear)
		tween(hot, 0.8, { Transparency = 1 }, nil, Enum.EasingDirection.In, 0.5)
		tween(scar, 1, { Transparency = 1 }, nil, Enum.EasingDirection.In, 1.6)
		Debris:AddItem(hot, 1.4)
		Debris:AddItem(scar, 2.7)
		for i = 1, steps do
			task.delay(i * 0.018, function()
				local p = a + dir * (i * 1.4)
				local g = deps.MobFx.groundBelow(p + Vector3.new(0, 4, 0)) or p
				for s = -1, 1, 2 do
					local h = rng:NextNumber(1.6, 3.2) * (1 - i / steps * 0.35)
					local base = g + side * s * rng:NextNumber(0.7, 1.3)
					local tilt = CFrame.lookAt(base, base + UP + side * s * 0.45) * Ang(-math.pi / 2, 0, 0) * Ang(0, rng:NextNumber(0, 6), 0)
					local slab = fxPart({ Material = Enum.Material.Slate, Color = Color3.fromRGB(150, 140, 128):Lerp(Color3.fromRGB(110, 102, 96), rng:NextNumber()), Size = Vector3.new(rng:NextNumber(0.8, 1.3), h, rng:NextNumber(0.7, 1.1)) }, if rng:NextNumber() < 0.5 then "WedgePart" else "Part")
					slab.CFrame = tilt * CFrame.new(0, -h * 0.6, 0)
					tween(slab, 0.1, { CFrame = tilt * CFrame.new(0, h * 0.3, 0) }, Enum.EasingStyle.Back)
					tween(slab, 0.45, { CFrame = tilt * CFrame.new(0, -h * 0.7, 0), Transparency = 1 }, nil, Enum.EasingDirection.In, 0.75 + i * 0.01)
					Debris:AddItem(slab, 1.4 + i * 0.01)
				end
				if i % 2 == 0 then
					deps.burstAt(g + Vector3.new(0, 0.5, 0), Color3.fromRGB(200, 186, 160), 4, 0.8)
				end
			end)
		end
		deps.MobFx.flingDebris(b, 7, Color3.fromRGB(130, 122, 114), 12, 0.7)
	end)
end

-- Prism Arc: a full circle of light cuts the air around you, then shatters into glinting shards.
function FX.ring(_, at: Vector3, def, radius: number)
	local center = at + Vector3.new(0, 2.4, 0)
	local n = 28
	deps.Sfx.play("gliss", at, 0.9, 1.25)
	task.delay(0.05, function()
		deps.Sfx.play("swing", at, 1, 0.8)
	end)
	for i = 0, n - 1 do
		task.delay(i * 0.006, function()
			local a = i / n * math.pi * 2
			local p = center + Vector3.new(math.cos(a), 0, math.sin(a)) * radius * 0.92
			local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
			local seg = fxPart({ Color = if i % 3 == 0 then Color3.fromRGB(255, 230, 250) else def.color, Transparency = 0.05, Size = Vector3.new(0.12, 0.9, radius * 0.24), CFrame = CFrame.lookAt(p, p + tangent) })
			tween(seg, 0.4, { Size = Vector3.new(0.02, 0.15, radius * 0.26), Transparency = 1 }, nil, nil, 0.08)
			Debris:AddItem(seg, 0.55)
		end)
	end
	task.delay(0.15, function()
		-- the disc of light behind the cut, and prism shards flung outwards
		local disc = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Glass, Color = Color3.fromRGB(200, 236, 255), Transparency = 0.4, Size = Vector3.new(0.1, radius * 0.6, radius * 0.6), CFrame = CFrame.new(center) * Ang(0, 0, math.rad(90)) })
		tween(disc, 0.3, { Size = Vector3.new(0.05, radius * 2.1, radius * 2.1), Transparency = 1 })
		Debris:AddItem(disc, 0.35)
		local prism = { Color3.fromRGB(150, 225, 255), Color3.fromRGB(255, 190, 240), Color3.fromRGB(255, 250, 210), Color3.fromRGB(190, 255, 230) }
		for _ = 1, 16 do
			local a = rng:NextNumber(0, math.pi * 2)
			local out = Vector3.new(math.cos(a), rng:NextNumber(-0.1, 0.35), math.sin(a))
			local p0 = center + out * radius * 0.85
			local shard = fxPart({ Material = Enum.Material.Glass, Color = prism[rng:NextInteger(1, #prism)], Transparency = 0.15, Size = Vector3.new(0.15, rng:NextNumber(0.6, 1.2), 0.35), CFrame = CFrame.new(p0) * Ang(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0) }, "WedgePart")
			tween(shard, 0.6, { CFrame = CFrame.new(p0 + out * rng:NextNumber(3, 6) - Vector3.new(0, 2, 0)) * Ang(rng:NextNumber(0, 12), rng:NextNumber(0, 12), 0), Transparency = 1 })
			Debris:AddItem(shard, 0.65)
		end
		emit(center, 30, { Texture = SPARK, Color = ColorSequence.new(def.color, Color3.new(1, 1, 1)), LightEmission = 1, Size = seq(0.45, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(14, 26), Drag = 5, SpreadAngle = Vector2.new(180, 20) })
		flashLight(center, def.color, radius * 2, 4, 0.4)
		shockwave(at, radius * 1.1, def.color, 0.4, 0.15)
	end)
end

-- Bramble Rift: thorns burst from the ground in a widening cone, flinging leaves and sap.
function FX.cone(_, at: Vector3, def, look: Vector3)
	local fwd = Vector3.new(look.X, 0, look.Z)
	fwd = if fwd.Magnitude > 0.01 then fwd.Unit else Vector3.zAxis
	task.delay(0.18, function()
		deps.Sfx.play("foliage", at, 1, 0.75)
		deps.Sfx.play("debris", at, 0.8, 0.8)
		if near(at, 40) then
			deps.addShake(0.3)
		end
		for row = 1, 5 do
			task.delay(row * 0.04, function()
				local d = row * def.range / 5
				local spread = math.rad(35)
				local count = 1 + row
				for k = 1, count do
					local a = if count == 1 then 0 else (k - 1) / (count - 1) * 2 * spread - spread
					a += rng:NextNumber(-0.12, 0.12)
					local dir = CFrame.Angles(0, a, 0):VectorToWorldSpace(fwd)
					local p = at + dir * d
					local g = deps.MobFx.groundBelow(p + Vector3.new(0, 4, 0)) or p
					deps.MobFx.thornSpike(g, dir, rng:NextNumber(2.2, 3.6) * (0.8 + row * 0.08))
				end
				local c = at + fwd * d
				deps.MobFx.leaves(c + Vector3.new(0, 1.5, 0), 5, d * 0.4)
				deps.burstAt(c + Vector3.new(0, 0.5, 0), Color3.fromRGB(110, 90, 60), 4, 0.8)
			end)
		end
		emit(at + fwd * 4 + Vector3.new(0, 1.2, 0), 18, { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(180, 255, 120)), LightEmission = 0.6, Size = seq(0.3, 0), Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(6, 12), Acceleration = Vector3.new(0, -20, 0), SpreadAngle = Vector2.new(60, 60), EmissionDirection = Enum.NormalId.Top })
	end)
end

-- Thunderclap: a storm cloud gathers over the target, a blue-black bolt splits it, then arcs leap
-- from monster to monster.
function FX.chain(_, at: Vector3, def, points)
	local first = if type(points) == "table" and points[1] then points[1] else at + Vector3.new(0, 2, 0)
	local sky = first + Vector3.new(0, 26, 0)
	-- the cloud: dark billows that swell over the target, then disperse
	for _ = 1, 7 do
		local o = Vector3.new(rng:NextNumber(-4, 4), rng:NextNumber(-1, 1.5), rng:NextNumber(-4, 4))
		local s = rng:NextNumber(4, 7)
		local puff = fxPart({ Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(22, 24, 44):Lerp(Color3.fromRGB(60, 66, 100), rng:NextNumber()), Transparency = 1, Size = Vector3.new(s, s * 0.55, s), CFrame = CFrame.new(sky + o) })
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = puff
		tween(puff, 0.3, { Transparency = 0.15 })
		tween(puff, 0.6, { Transparency = 1, Size = Vector3.new(s * 1.4, s * 0.6, s * 1.4) }, nil, nil, 0.55)
		Debris:AddItem(puff, 1.2)
	end
	deps.Sfx.play("thunder", first, 0.6, 1.3)
	task.delay(0.33, function()
		-- the strike: a dark core inside a bright bolt, a flash, a burst of void
		deps.MobFx.bolt(sky, first, Color3.fromRGB(14, 16, 40), 1.1, 0.35)
		deps.MobFx.bolt(sky, first, Color3.fromRGB(130, 180, 255), 0.45, 0.3)
		deps.MobFx.bolt(sky + Vector3.new(1, 0, -1), first, Color3.fromRGB(70, 110, 255), 0.2, 0.25)
		flashLight(first, Color3.fromRGB(110, 150, 255), 40, 8, 0.35)
		local void = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(6, 8, 22), Size = Vector3.one, Position = first })
		local rim = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.ForceField, Color = Color3.fromRGB(80, 130, 255), Size = Vector3.one, Position = first })
		tween(void, 0.1, { Size = Vector3.one * 6 })
		tween(rim, 0.14, { Size = Vector3.one * 7.5 })
		tween(void, 0.25, { Size = Vector3.one * 0.2, Transparency = 1 }, nil, Enum.EasingDirection.In, 0.12)
		tween(rim, 0.35, { Transparency = 1 }, nil, nil, 0.12)
		Debris:AddItem(void, 0.45)
		Debris:AddItem(rim, 0.5)
		local g = deps.MobFx.groundBelow(first) or at
		deps.MobFx.groundCracks(g, 6, Color3.fromRGB(90, 140, 255), 7)
		shockwave(g, 9, Color3.fromRGB(90, 140, 255), 0.4)
		deps.sparksAt(first, Color3.fromRGB(150, 190, 255), 24)
		deps.burstAt(first, Color3.fromRGB(14, 16, 40), 10, 1.1)
		deps.Sfx.play("thunder", first, 1, 1)
		if near(first, 60) then
			deps.addShake(0.7)
		end
		-- arcs leaping on down the chain
		if type(points) == "table" then
			for i = 2, #points do
				task.delay((i - 1) * 0.07, function()
					deps.MobFx.bolt(points[i - 1], points[i], Color3.fromRGB(14, 16, 40), 0.5, 0.25)
					deps.MobFx.bolt(points[i - 1], points[i], Color3.fromRGB(140, 190, 255), 0.22, 0.22)
					deps.sparksAt(points[i], Color3.fromRGB(150, 190, 255), 12)
					deps.Sfx.play("crit", points[i], 0.7, 1.4)
				end)
			end
		end
	end)
end

-- Skyrend: a tornado of wind and blades spins up on the target; each turn a crescent of light
-- slices through it.
function FX.storm(_, at: Vector3, def, radius: number)
	local life = 0.3 + def.ticks * 0.32 + 0.2
	local rings = {}
	for k = 1, 7 do
		local h = k * 1.6
		local r = radius * (0.35 + k * 0.1)
		local ring = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.ForceField, Color = def.color, Transparency = 1, Size = Vector3.new(0.6, r * 2, r * 2), CFrame = CFrame.new(at + Vector3.new(0, h, 0)) * Ang(0, 0, math.rad(90)) })
		tween(ring, 0.25, { Transparency = 0.25 })
		tween(ring, 0.3, { Transparency = 1 }, nil, nil, life - 0.3)
		Debris:AddItem(ring, life + 0.05)
		table.insert(rings, { p = ring, h = h, r = r, spin = (if k % 2 == 0 then 1 else -1) * rng:NextNumber(5, 8) })
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > life then
			conn:Disconnect()
			return
		end
		for _, r in rings do
			if r.p.Parent then
				local wob = Vector3.new(math.sin(t * 3 + r.h) * 0.4, 0, math.cos(t * 2.6 + r.h) * 0.4)
				r.p.CFrame = CFrame.new(at + Vector3.new(0, r.h, 0) + wob) * Ang(0, t * r.spin, math.rad(90))
			end
		end
	end)
	emit(at + Vector3.new(0, 0.5, 0), 26, { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(236, 246, 250)), Size = seq(1, 3), Transparency = seq(0.4, 1), Lifetime = NumberRange.new(0.8, 1.3), Speed = NumberRange.new(10, 18), Drag = 3, SpreadAngle = Vector2.new(180, 5), EmissionDirection = Enum.NormalId.Top })
	deps.Sfx.play("wings", at, 1, 0.7)
	for i = 1, def.ticks do
		task.delay(0.3 + (i - 1) * 0.32, function()
			for _ = 1, 3 do
				local a = rng:NextNumber(0, math.pi * 2)
				local from = at + Vector3.new(math.cos(a), 0, math.sin(a)) * radius
				deps.MobFx.crescent(at + Vector3.new(0, rng:NextNumber(0.5, 3.5), 0), from, radius * 0.7, if rng:NextNumber() < 0.3 then Color3.fromRGB(255, 236, 170) else Color3.fromRGB(225, 250, 255))
			end
			for _ = 1, 4 do
				local a = rng:NextNumber(0, math.pi * 2)
				local h = rng:NextNumber(1, 9)
				deps.streak(at + Vector3.new(math.cos(a) * radius, h, math.sin(a) * radius), at + Vector3.new(math.cos(a + 1.3) * radius * 0.3, h + 2, math.sin(a + 1.3) * radius * 0.3), Color3.fromRGB(240, 252, 255))
			end
			deps.sparksAt(at + Vector3.new(0, 2, 0), Color3.fromRGB(255, 236, 170), 8)
			deps.Sfx.play("swing", at, 0.9, 0.9 + i * 0.06)
		end)
	end
	if near(at, 50) then
		deps.addShake(0.35)
	end
end

-- Abyss Rend: the ground goes black, blue-edged rifts slash through the air six times, and then the
-- whole thing collapses inward with a flash.
local voidGrade
function FX.void(_, at: Vector3, def, radius: number)
	local core = Color3.fromRGB(4, 4, 12)
	local edge = def.color
	local pool = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, Color = core, Transparency = 0.1, Size = Vector3.new(0.1, 1, 1), CFrame = CFrame.new(at + Vector3.new(0, 0.1, 0)) * Ang(0, 0, math.rad(90)) })
	local rim = fxPart({ Shape = Enum.PartType.Cylinder, Color = edge, Transparency = 0.2, Size = Vector3.new(0.08, 1.4, 1.4), CFrame = CFrame.new(at + Vector3.new(0, 0.08, 0)) * Ang(0, 0, math.rad(90)) })
	tween(pool, 0.3, { Size = Vector3.new(0.1, radius * 2, radius * 2) }, Enum.EasingStyle.Back)
	tween(rim, 0.3, { Size = Vector3.new(0.08, radius * 2 + 0.8, radius * 2 + 0.8) }, Enum.EasingStyle.Back)
	local finaleAt = 0.3 + def.ticks * 0.2 + 0.25
	tween(pool, 0.25, { Size = Vector3.new(0.1, 0.5, 0.5), Transparency = 1 }, nil, Enum.EasingDirection.In, finaleAt - 0.1)
	tween(rim, 0.25, { Size = Vector3.new(0.08, 0.5, 0.5), Transparency = 1 }, nil, Enum.EasingDirection.In, finaleAt - 0.1)
	Debris:AddItem(pool, finaleAt + 0.3)
	Debris:AddItem(rim, finaleAt + 0.3)
	-- black smoke curling up off the pool the whole time
	local smokeHolder = fxPart({ Transparency = 1, Size = Vector3.new(radius * 1.6, 0.2, radius * 1.6), CFrame = CFrame.new(at + Vector3.new(0, 0.3, 0)) })
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	smoke.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	smoke.Shape = Enum.ParticleEmitterShape.Box
	smoke.Color = ColorSequence.new(Color3.fromRGB(10, 10, 26), Color3.fromRGB(30, 40, 110))
	smoke.Size = seq(1, 2.4)
	smoke.Transparency = seq(0.35, 1)
	smoke.Lifetime = NumberRange.new(0.6, 1)
	smoke.Rate = 40
	smoke.Speed = NumberRange.new(2, 5)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Parent = smokeHolder
	task.delay(finaleAt - 0.2, function()
		smoke.Enabled = false
	end)
	Debris:AddItem(smokeHolder, finaleAt + 1.2)
	deps.Sfx.play("rumble", at, 0.8, 1.4)
	for i = 1, def.ticks do
		task.delay(0.3 + (i - 1) * 0.2, function()
			-- a rift: a long black slash with a burning blue edge, at a new angle each time
			local a = rng:NextNumber(0, math.pi)
			local tilt = rng:NextNumber(-0.5, 0.5)
			local c = at + Vector3.new(rng:NextNumber(-2, 2), rng:NextNumber(1.5, 4), rng:NextNumber(-2, 2))
			local cf = CFrame.new(c) * Ang(0, a, 0) * Ang(0, 0, tilt)
			local len = radius * 2.2
			local slash = fxPart({ Material = Enum.Material.SmoothPlastic, Color = core, Size = Vector3.new(0.5, 0.18, 0.4), CFrame = cf })
			local glow = fxPart({ Color = edge, Transparency = 0.1, Size = Vector3.new(0.75, 0.3, 0.4), CFrame = cf })
			local hot = fxPart({ Color = Color3.fromRGB(200, 220, 255), Transparency = 0.2, Size = Vector3.new(0.1, 0.1, 0.4), CFrame = cf * CFrame.new(0, 0.1, 0) })
			tween(slash, 0.08, { Size = Vector3.new(0.5, 0.18, len) }, Enum.EasingStyle.Linear)
			tween(glow, 0.08, { Size = Vector3.new(0.75, 0.3, len + 0.4) }, Enum.EasingStyle.Linear)
			tween(hot, 0.08, { Size = Vector3.new(0.1, 0.1, len * 0.9) }, Enum.EasingStyle.Linear)
			for _, p in { slash, glow, hot } do
				tween(p, 0.3, { Size = Vector3.new(0.02, 0.02, len * 1.05), Transparency = 1 }, nil, Enum.EasingDirection.In, 0.12)
				Debris:AddItem(p, 0.45)
			end
			deps.sparksAt(c, Color3.fromRGB(110, 140, 255), 10)
			deps.burstAt(c, Color3.fromRGB(10, 10, 26), 5, 0.8)
			for _ = 1, 2 do
				local d = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-0.3, 0.6), rng:NextNumber(-1, 1))
				if d.Magnitude > 0.1 then
					deps.arc(c, c + d.Unit * rng:NextNumber(2, 4), Color3.fromRGB(90, 130, 255), 0.1)
				end
			end
			deps.Sfx.play("swing", c, 1, 0.65 + i * 0.03)
			deps.Sfx.play("crit", c, 0.45, 0.7)
		end)
	end
	task.delay(finaleAt, function()
		-- the collapse: a black sphere swells to fill the pool, then crushes down to a point
		local c = at + Vector3.new(0, 2.5, 0)
		local ball = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Color = core, Size = Vector3.one * radius * 2.2, Position = c, Transparency = 0.6 })
		local shell = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.ForceField, Color = edge, Size = Vector3.one * radius * 2.4, Position = c })
		tween(ball, 0.18, { Size = Vector3.one * 0.4, Transparency = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(shell, 0.2, { Size = Vector3.one * 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Debris:AddItem(ball, 0.25)
		Debris:AddItem(shell, 0.25)
		task.delay(0.2, function()
			local flash = fxPart({ Shape = Enum.PartType.Ball, Color = Color3.fromRGB(210, 225, 255), Size = Vector3.one * 1, Position = c })
			tween(flash, 0.25, { Size = Vector3.one * radius * 1.6, Transparency = 1 })
			Debris:AddItem(flash, 0.3)
			shockwave(at, radius * 1.8, edge, 0.5, 0.4)
			shockwave(at, radius * 1.2, Color3.fromRGB(10, 10, 30), 0.35, 0.6)
			deps.MobFx.groundCracks(at, radius * 0.8, edge, 9)
			deps.sparksAt(c, Color3.fromRGB(150, 180, 255), 30)
			flashLight(c, edge, 50, 10, 0.5)
			for _ = 1, 6 do
				local d = Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(0, 0.8), rng:NextNumber(-1, 1))
				if d.Magnitude > 0.1 then
					deps.arc(c, c + d.Unit * rng:NextNumber(4, 8), Color3.fromRGB(120, 160, 255), 0.18)
				end
			end
			deps.Sfx.play("thunder", c, 1, 0.75)
			deps.Sfx.heavy(c)
			if near(c, 60) then
				deps.addShake(0.9)
				-- the world loses its colour for a moment
				if not voidGrade then
					voidGrade = Instance.new("ColorCorrectionEffect")
					voidGrade.Name = "NimbaraVoidFX"
					voidGrade.Parent = workspace.CurrentCamera
				end
				voidGrade.Saturation = -0.7
				voidGrade.TintColor = Color3.fromRGB(170, 185, 255)
				voidGrade.Contrast = 0.25
				tween(voidGrade, 0.8, { Saturation = 0, TintColor = Color3.new(1, 1, 1), Contrast = 0 })
			end
		end)
	end)
end

-- plays the effect of a sword art used by `p` (the server's "art" event)
function SwordArts.fx(_p: Player, weaponId: string, at: Vector3, extra)
	local Config = deps.Config
	local def = Config.Arts[weaponId]
	if not def or typeof(at) ~= "Vector3" then
		return
	end
	local f = FX[def.kind]
	if f then
		if def.kind == "bonk" then
			f(_p, at, def)
		else
			f(_p, at, def, extra)
		end
	end
end

-- dizzy stars circling a stunned monster's head
function SwordArts.stun(m: Model, dur: number)
	if typeof(m) ~= "Instance" or not m.PrimaryPart then
		return
	end
	local root = m.PrimaryPart
	local radius = (m:GetAttribute("Radius") or 1.5)
	local stars = {}
	for k = 1, 3 do
		local s = fxPart({ Shape = Enum.PartType.Ball, Color = Color3.fromRGB(255, 226, 120), Size = Vector3.one * 0.45, Position = root.Position })
		local sp = Instance.new("Sparkles")
		sp.SparkleColor = Color3.fromRGB(255, 236, 160)
		sp.Parent = s
		stars[k] = s
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > dur or not root.Parent then
			conn:Disconnect()
			for _, s in stars do
				s:Destroy()
			end
			return
		end
		local top = root.Position + Vector3.new(0, radius * 1.7 + 1, 0)
		for k, s in stars do
			local a = t * 7 + k * (math.pi * 2 / 3)
			s.Position = top + Vector3.new(math.cos(a) * radius * 0.7, math.sin(t * 9 + k) * 0.2, math.sin(a) * radius * 0.7)
		end
	end)
end

-- a bleeding wound ticks
function SwordArts.bleed(m: Model)
	if typeof(m) ~= "Instance" or not m.PrimaryPart then
		return
	end
	emit(m.PrimaryPart.Position, 6, { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(150, 220, 100), Color3.fromRGB(90, 140, 50)), LightEmission = 0.4, Size = seq(0.3, 0), Lifetime = NumberRange.new(0.3, 0.6), Speed = NumberRange.new(4, 8), Acceleration = Vector3.new(0, -25, 0) })
end

---------------------------------------------------------------------------------------------------
-- Lock-on
local locked: Model? = nil
-- Lock-on is a mode: once on it stays on until it's turned off again. While it's on, the nearest
-- monster that comes close is locked automatically; when it falls or gets away, the next one that
-- comes close is picked up. With nothing near, nothing is locked and you move freely.
local lockMode = false
local AUTO_RANGE = 28 -- studs: how close a monster must come to be picked up
local reticle: BillboardGui? = nil
local ringA, ringB, hpFill
local LOCK_RANGE = 70

local function enemiesFolder(): Instance?
	local raid = workspace:FindFirstChild("Raid")
	return raid and raid:FindFirstChild("Enemies")
end
local function alive(m: Model?): boolean
	return m ~= nil and m.Parent ~= nil and m.PrimaryPart ~= nil and (m:GetAttribute("HP") or 1) > 0
end
local function myRoot(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- the monster nearest the middle of the screen (and not too far)
local function pickTarget(maxDist: number, exclude: Model?): Model?
	local folder = enemiesFolder()
	local root = myRoot()
	local cam = workspace.CurrentCamera
	if not folder or not root or not cam then
		return nil
	end
	local vp = cam.ViewportSize
	local best, bestScore = nil, math.huge
	for _, m in folder:GetChildren() do
		if m ~= exclude and m:IsA("Model") and alive(m) then
			local p = m.PrimaryPart.Position
			local d = (p - root.Position).Magnitude
			if d < maxDist then
				local sp, onScreen = cam:WorldToViewportPoint(p)
				local off = if onScreen then (Vector2.new(sp.X, sp.Y) - vp / 2).Magnitude / math.max(vp.X, 1) else 2
				local score = off * 60 + d
				if score < bestScore then
					best, bestScore = m, score
				end
			end
		end
	end
	return best
end

local function makeReticle()
	local bb = Instance.new("BillboardGui")
	bb.Name = "LockReticle"
	bb.Size = UDim2.fromOffset(84, 96)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	local function diamond(size: number, color: Color3, thick: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.new(0.5, 0, 0, 42)
		f.Size = UDim2.fromOffset(size, size)
		f.BackgroundTransparency = 1
		f.Rotation = 45
		local s = Instance.new("UIStroke")
		s.Color = color
		s.Thickness = thick
		s.Parent = f
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 4)
		c.Parent = f
		f.Parent = bb
		return f
	end
	ringA = diamond(46, Color3.fromRGB(255, 110, 90), 2.5)
	ringB = diamond(30, Color3.fromRGB(255, 230, 210), 1.5)
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.new(0.5, 0, 0, 42)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Color3.fromRGB(255, 110, 90)
	dot.BorderSizePixel = 0
	local dc = Instance.new("UICorner")
	dc.CornerRadius = UDim.new(1, 0)
	dc.Parent = dot
	dot.Parent = bb
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 0, 84)
	back.Size = UDim2.fromOffset(70, 7)
	back.BackgroundColor3 = Color3.fromRGB(30, 22, 26)
	back.BorderSizePixel = 0
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(1, 0)
	bc.Parent = back
	back.Parent = bb
	hpFill = Instance.new("Frame")
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = Color3.fromRGB(255, 110, 90)
	hpFill.BorderSizePixel = 0
	local fc = Instance.new("UICorner")
	fc.CornerRadius = UDim.new(1, 0)
	fc.Parent = hpFill
	hpFill.Parent = back
	return bb
end

local function setLocked(m: Model?)
	locked = m
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if m then
		reticle = reticle or makeReticle()
		reticle.Adornee = m.PrimaryPart
		reticle.StudsOffset = Vector3.new(0, 0, 0)
		reticle.Parent = player:FindFirstChildOfClass("PlayerGui")
		local s = Instance.new("UIScale")
		s.Scale = 1.8
		s.Parent = ringA
		tween(s, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
		Debris:AddItem(s, 0.3)
		deps.Sfx.play("click", nil, 1.2, 0.9)
		if hum then
			hum.AutoRotate = false
		end
	else
		if reticle then
			reticle.Parent = nil
		end
		if hum then
			hum.AutoRotate = true
		end
	end
	if deps.onLockChanged then
		deps.onLockChanged(locked, lockMode)
	end
end

function SwordArts.toggleLock()
	lockMode = not lockMode
	if lockMode then
		-- take the monster in sight now if there is one; otherwise wait for one to come close
		setLocked(pickTarget(LOCK_RANGE))
		deps.toast(if locked then "Lock-on: on" else "Lock-on: on - it locks onto the next monster that comes close", "info")
	else
		setLocked(nil)
		deps.toast("Lock-on: off", "info")
	end
end

function SwordArts.unlock()
	lockMode = false
	if locked then
		setLocked(nil)
	elseif deps.onLockChanged then
		deps.onLockChanged(nil, false)
	end
end

function SwordArts.lockOn(): boolean
	return lockMode
end

function SwordArts.target(): Model?
	return if alive(locked) then locked else nil
end

local nextScan = 0
local function stepLock(dt: number)
	if not lockMode then
		return
	end
	local root = myRoot()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 or player:GetAttribute("InRaid") ~= true then
		-- dead, or out of a combat zone: hold nothing, but the mode stays on
		if locked then
			setLocked(nil)
		end
		return
	end
	if locked and (not alive(locked) or (locked.PrimaryPart.Position - root.Position).Magnitude > LOCK_RANGE) then
		setLocked(nil) -- the target fell or got away: the next one that comes close is picked up
	end
	if not locked then
		local now = os.clock()
		if now < nextScan then
			return
		end
		nextScan = now + 0.15
		local m = pickTarget(AUTO_RANGE)
		if not m then
			return
		end
		setLocked(m)
	end
	local tp = locked.PrimaryPart.Position
	-- reticle: two diamonds turning against each other, and the target's health
	local t = os.clock()
	ringA.Rotation = 45 + t * 90
	ringB.Rotation = 45 - t * 140
	local hp, max = locked:GetAttribute("HP") or 1, locked:GetAttribute("MaxHP") or 1
	hpFill.Size = UDim2.fromScale(math.clamp(hp / math.max(1, max), 0, 1), 1)
	reticle.StudsOffset = Vector3.new(0, 0, 0)
	-- face the target
	local to = (tp - root.Position) * Vector3.new(1, 0, 1)
	if to.Magnitude > 0.5 then
		local want = CFrame.lookAt(root.Position, root.Position + to)
		root.CFrame = root.CFrame:Lerp(want, math.clamp(dt * 14, 0, 1))
	end
	-- swing the camera round behind you so you and the target are both in view
	local cam = workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Custom then
		local focus = cam.Focus.Position
		local dist = (cam.CFrame.Position - focus).Magnitude
		local flatTo = (tp - focus) * Vector3.new(1, 0, 1)
		if flatTo.Magnitude > 1 and dist > 0.6 then
			local dir = flatTo.Unit
			local height = math.clamp(dist * 0.32, 2, 14)
			local camPos = focus - dir * dist + Vector3.new(0, height, 0)
			local lookAt = focus:Lerp(tp, 0.35)
			local want = CFrame.lookAt(camPos, lookAt)
			cam.CFrame = cam.CFrame:Lerp(want, math.clamp(dt * 6, 0, 1))
		end
	end
end

function SwordArts.init(d)
	deps = d
	RunService:BindToRenderStep("NimbaraLockOn", Enum.RenderPriority.Camera.Value + 1, stepLock)
	player.CharacterAdded:Connect(function()
		locked = nil -- the mode itself stays as it was
		if reticle then
			reticle.Parent = nil
		end
	end)
end

return SwordArts
