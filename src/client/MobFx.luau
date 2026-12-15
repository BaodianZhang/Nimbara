-- Monster animation and move effects (client). Rigged monsters (see Models.weldAll) are posed every
-- frame through Motor6D.Transform: an idle loop, the wind-up of an attack and the strike itself, per
-- monster kind. Each move also gets its own effects on the ground and in the air.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- Plays a tween after `delay` seconds. A tween given its delay through TweenInfo counts down from the
-- moment it is played and cancels any tween already running on the same property, so a "rise, then
-- sink later" pair would never rise; this starts the later tween only when its time comes.
local function playLater(inst: Instance, info: TweenInfo, goal, delay: number)
	task.delay(delay, function()
		if inst.Parent then
			TweenService:Create(inst, info, goal):Play()
		end
	end)
end
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")

local AbilityFx = require(script.Parent.AbilityFx)

local MobFx = {}
-- shared effect helpers from the client script, set by MobFx.init
local fxFolder: Folder
local burstAt, sparksAt, streak

local fxRng = Random.new()
local mobAnim = setmetatable({}, { __mode = "k" })
local function animOf(m: Model)
	local a = mobAnim[m]
	if not a then
		a = { phase = fxRng:NextNumber(0, 20), motors = {}, side = 1 }
		local root = m.PrimaryPart
		if root then
			for _, j in root:GetChildren() do
				if j:IsA("Motor6D") then
					a.motors[j.Name] = j
				end
			end
		end
		mobAnim[m] = a
	end
	return a
end
local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function setPose(a, name: string, cf: CFrame)
	local j = a.motors[name]
	if j and j.Parent then
		j.Transform = cf
	end
end
local Ang = CFrame.Angles
local SIDES = { { -1, "L" }, { 1, "R" } }

-- Moves the whole body on top of where the server put it (bob, sway, lean), without fighting the
-- server: a new server position becomes the base, our offset is laid over it each frame.
local function bodyPose(a, root: BasePart, off: CFrame)
	local cur = root.CFrame
	if a.applied == nil or cur ~= a.applied then
		a.base = cur
	end
	root.CFrame = a.base * off
	a.applied = root.CFrame
end
-- where the server has the body (ignoring our own bob)
local function basePos(a, root: BasePart): Vector3
	return if a.base and root.CFrame == a.applied then a.base.Position else root.Position
end

-- how fast a monster is really moving over the ground (studs/s at scale 1), smoothed
local function groundSpeed(a, m: Model, now: number): (number, number)
	local pos = basePos(a, m.PrimaryPart)
	local dt = if a.lastT then math.clamp(now - a.lastT, 0, 0.1) else 0
	local speed = if a.lastPos and dt > 0 then ((pos - a.lastPos) * Vector3.new(1, 0, 1)).Magnitude / dt else 0
	a.lastPos, a.lastT = pos, now
	a.speed = (a.speed or 0) + (speed - (a.speed or 0)) * math.clamp(dt * 8, 0, 1)
	return a.speed / m:GetScale(), dt
end

-- Two-legged walk: the stride follows the real ground speed (so feet don't skate), the swinging leg
-- lifts as it comes forward, and a planted leg pushes back. Returns the gait phase and how much the
-- monster is walking (0 standing .. 1 full stride), for arms and heads to swing in time.
-- legLen is the leg's length at scale 1; reach is the largest swing in radians.
local function walkLegs(a, m: Model, now: number, legLen: number, reach: number, planted: number?): (number, number)
	local v, dt = groundSpeed(a, m, now)
	-- below a shuffle it stands with its feet together; the stride eases in and out
	local want = math.clamp((v - 0.8) / (legLen * 0.5), 0, 1) * (1 - (planted or 0))
	a.move = (a.move or 0) + (want - (a.move or 0)) * math.clamp(dt * 7, 0, 1)
	local move = a.move
	-- one stride (two steps) covers about 4 * legLen * sin(reach) at a full swing
	a.gait = ((a.gait or 0) + v * dt * 2 * math.pi / math.max(0.5, 4 * legLen * math.sin(reach))) % (2 * math.pi)
	local sc = m:GetScale()
	for i, s in SIDES do
		local ph = a.gait + (i - 1) * math.pi
		local swing = math.sin(ph) * reach * move
		local lift = math.max(0, math.cos(ph)) * move
		-- a lifted foot also bends the leg forward a touch at the hip, like a knee coming through
		setPose(a, "Leg" .. s[2], CFrame.new(0, lift * 0.1 * legLen * sc, 0) * Ang(swing + lift * 0.15, 0, s[1] * 0.03 * move))
	end
	return a.gait, move
end

local function animateMob(m: Model, now: number)
	local a = animOf(m)
	local t = now + a.phase
	local wind = 0
	if a.windAt and now < a.windAt + a.windDur then
		wind = ease((now - a.windAt) / a.windDur)
	end
	local sp = if a.strikeAt then (now - a.strikeAt) / (a.strikeDur or 0.4) else 2
	local striking = sp >= 0 and sp < 1
	-- flinch: every blow snaps the head and limbs back for a moment (a fast rise, a quick settle)
	local hp = m:GetAttribute("HP")
	if a.hp and hp and hp < a.hp then
		a.hurtAt = now
		a.hurtSide = -(a.hurtSide or 1)
	end
	a.hp = hp
	local since = if a.hurtAt then now - a.hurtAt else 9
	local hurt = math.clamp(since * 25, 0, 1) * math.exp(-since * 7)
	local hs = a.hurtSide or 1
	if m.Name == "Dummy" then
		-- rocks back on its post when struck, then wobbles to a stop like a sprung pole
		local hp = m:GetAttribute("HP") or 0
		if a.lastHP and hp ~= a.lastHP then
			a.hitAt = now
			a.hitDir = (a.hitDir or 1) * -1
		end
		a.lastHP = hp
		local since = if a.hitAt then now - a.hitAt else 99
		local wob = math.exp(-since * 3.2) * math.sin(since * 15) * 0.32
		setPose(a, "Body", Ang(-math.abs(wob) * 0.6 + wob * 0.4, 0, wob * 0.5 * (a.hitDir or 1) + 0.015 * math.sin(t * 0.9)))
		return
	elseif m.Name == "Mistling" then
		-- a hunched, quick prowl on two legs; jaw gapes and claws rise through the wind-up, then the
		-- claws rake down and the jaw snaps shut
		local raise = if striking then 1 - ease(sp * 1.6) else wind
		local rake = if striking then math.sin(sp * math.pi) else 0
		local g, move = walkLegs(a, m, now, 3.1, 0.6, math.max(wind, if striking then 1 else 0))
		setPose(a, "Tail", Ang(math.sin(t * 2.6) * 0.22 + raise * 0.5 - hurt * 0.7, math.sin(t * 1.9) * 0.35 + hs * hurt * 0.5, 0))
		setPose(a, "Crown", Ang(-0.08 * math.sin(t * 3.1) - raise * 0.55 + hurt * 0.6, 0, hs * hurt * 0.25))
		setPose(a, "Jaw", Ang(-math.max(0, 0.08 + 0.05 * math.sin(t * 9) + raise * 0.65 - rake * 0.9 + hurt * 0.55), 0, 0))
		for _, s in SIDES do
			local side = s[1]
			local idle = math.sin(t * 2.2 + side) * 0.15 * (1 - move)
			-- claws swing against the legs while it walks
			local stride = -side * math.sin(g) * 0.45 * move
			setPose(a, "Claw" .. s[2], Ang(idle + stride + raise * 1.6 - rake * 1.1 + hurt * 0.5, 0, side * (0.08 * math.sin(t * 1.7) + raise * 0.5 + hurt * 0.8)))
		end
		-- the body: a springy bob on every step, a sway from foot to foot, hunched further forward
		-- the faster it prowls; a slow breath when still; thrown back by a blow
		local sc = m:GetScale()
		local bob = (math.abs(math.sin(g)) - 0.5) * 0.22 * move + 0.05 * math.sin(t * 2.2) * (1 - move)
		bodyPose(a, m.PrimaryPart, CFrame.new(0, bob * sc, 0) * Ang(-0.14 * move + hurt * 0.18, 0, math.sin(g) * 0.07 * move + hs * hurt * 0.08))
	elseif m.Name == "Bramblehog" then
		-- gait from how fast it is really moving: a plod, a trot, and a flat-out gallop on the charge
		local root = m.PrimaryPart
		local pos = basePos(a, root)
		local dt = if a.lastT then math.clamp(now - a.lastT, 0, 0.1) else 0
		local speed = if a.lastPos and dt > 0 then ((pos - a.lastPos) * Vector3.new(1, 0, 1)).Magnitude / dt else 0
		a.lastPos, a.lastT = pos, now
		a.speed = (a.speed or 0) + (speed - (a.speed or 0)) * math.clamp(dt * 10, 0, 1)
		local sc = m:GetScale()
		local v = a.speed / sc
		a.gait = (a.gait or 0) + v * dt * 0.75
		local g = a.gait
		local amp = math.clamp(v / 9, 0, 1) * 0.55 + math.clamp((v - 14) / 30, 0, 1) * 0.35
		local gallop = math.clamp((v - 14) / 20, 0, 1)
		-- a diagonal trot that breaks into a bounding gallop: at full tilt the front pair and the back
		-- pair each land nearly together, half a stride apart, and the body rocks over them
		local legs = { { "LegFL", 0 }, { "LegBR", (math.pi + 0.2) * gallop }, { "LegFR", math.pi + (0.35 - math.pi) * gallop }, { "LegBL", math.pi + 0.55 * gallop } }
		for i, L in legs do
			local ph = g + L[2]
			local swing = math.sin(ph) * amp
			local lift = math.max(0, math.cos(ph)) * amp * 0.5 -- knee tucks as the leg comes forward
			local front = i == 1 or i == 3
			setPose(a, L[1], CFrame.new(0, lift * 0.25 * sc, 0) * Ang(swing + (if front then -lift * 0.3 else lift * 0.3), 0, 0))
		end
		local headX = 0.05 * math.sin(t * 1.3) + 0.08 * math.sin(g * 2) * math.clamp(v / 9, 0, 1)
		local headY = 0.18 * math.sin(t * 0.45) * (1 - wind) * math.clamp(1 - v / 6, 0, 1)
		local headZ = 0
		local bristle = wind
		if wind > 0 and not striking then
			-- head down, tossing the tusks, one forehoof raking the dirt
			headX = -0.38 * wind + 0.05 * math.sin(t * 9)
			headZ = 0.14 * math.sin(t * 7) * wind
			setPose(a, "LegFR", Ang(-0.15 + math.sin(t * 13) * 0.55 * wind, 0, 0))
		elseif striking then
			headX = -0.3 * (1 - sp) + headX * sp
			bristle = 1 - ease(sp)
		end
		setPose(a, "Head", Ang(headX + hurt * 0.4, headY, headZ + hs * hurt * 0.25))
		bristle = math.max(bristle, hurt)
		setPose(a, "Spines", CFrame.new(0, 0.35 * bristle * sc, 0) * Ang(-0.22 * bristle + 0.03 * math.sin(t * 31) * bristle, 0, 0))
		setPose(a, "Tail", Ang(0.25 * bristle + 0.1 * math.sin(t * 2) + 0.5 * gallop, math.sin(t * (3 + v * 0.3)) * 0.45 * (1 - gallop * 0.6), 0))
		-- the body: two little bobs per trotting stride, a rocking-horse pitch at the gallop, a
		-- slow breath at rest; tensed low on the wind-up and kicked back by a blow
		local trot = math.clamp(v / 9, 0, 1)
		local bob = -math.cos(g * 2) * 0.12 * trot * (1 - gallop) + (math.abs(math.sin(g)) - 0.4) * 0.35 * gallop + 0.04 * math.sin(t * 1.8) * (1 - trot)
		local pitch = math.sin(g) * 0.1 * gallop - 0.05 * gallop
		local crouch = if wind > 0 and not striking then wind else 0
		bodyPose(a, root, CFrame.new(0, (bob - 0.25 * crouch) * sc, 0) * Ang(pitch - 0.06 * crouch + hurt * 0.14, 0, math.sin(g) * 0.04 * trot * (1 - gallop) + hs * hurt * 0.06))
	elseif m.Name == "Stormhorn" then
		-- fists rise overhead with a roar, crash down on the strike, then the brute settles
		local armX, squeeze, headX
		-- wind-up: it hunches, draws both fists back low behind its hips and drops its head with a
		-- shuddering growl; the strike swings them up and over into a two-fisted hammer blow
		if striking then
			if sp < 0.22 then
				local k = ease(sp / 0.22)
				armX, squeeze, headX = -0.85 + 2.35 * k, 1 - k * 0.6, -0.3 + 0.55 * k
			elseif sp < 0.42 then
				local k = ease((sp - 0.22) / 0.2)
				armX, squeeze, headX = 1.5 - 2.1 * k, 0.4 - 0.4 * k, 0.25 - 0.6 * k
			else
				local k = 1 - ease((sp - 0.42) / 0.58)
				armX, squeeze, headX = -0.6 * k, 0, -0.35 * k
			end
		else
			armX, squeeze, headX = -0.85 * wind + 0.05 * math.sin(t * 30) * wind, wind, -0.3 * wind
		end
		-- a heavy, rolling stride; the great arms swing against the legs
		local g, move = walkLegs(a, m, now, 4, 0.42, math.max(wind, if striking then 1 else 0))
		for _, s in SIDES do
			local side = s[1]
			local idle = 0.07 * math.sin(t * 1.4 + side * 0.8) * (1 - wind)
			local stride = -side * math.sin(g) * 0.35 * move
			setPose(a, "Arm" .. s[2], Ang(armX + idle + stride + hurt * 0.3, 0, side * (0.04 * math.sin(t * 1.1) - 0.3 * squeeze + hurt * 0.35)))
		end
		-- a heavy roll from leg to leg, leaning into the walk; breathing hard at rest
		bodyPose(a, m.PrimaryPart, CFrame.new(0, ((math.abs(math.sin(g)) - 0.5) * 0.16 * move + 0.06 * math.sin(t * 1.4) * (1 - move)) * m:GetScale(), 0) * Ang(-0.08 * move + hurt * 0.1, 0, math.sin(g) * 0.06 * move + hs * hurt * 0.05))
		local growl = if wind > 0 then 0.05 * math.sin(t * 40) * wind else 0
		setPose(a, "Head", Ang(headX + 0.05 * math.sin(t * 1.4) + 0.06 * math.abs(math.sin(g)) * move + hurt * 0.4, 0.12 * math.sin(t * 0.5) * (1 - wind) * (1 - move) + 0.08 * math.sin(g) * move + hs * hurt * 0.2, growl))
	else
		-- Gale Warden: the cloud mantle turns slowly, fists drift; moves come from bossAct
		setPose(a, "Mantle", Ang(0, now * 0.4, 0) * Ang(0.04 * math.sin(t * 0.8), 0, 0.04 * math.cos(t * 0.8)))
		local act = a.act
		if act and now > a.actAt + a.actDur + 1.6 then
			a.act, act = nil, nil
		end
		local ap = if act then (now - a.actAt) / a.actDur else 0
		local after = if act then now - (a.actAt + a.actDur) else 0
		local headX, headY = 0.05 * math.sin(t), 0.2 * math.sin(t * 0.4)
		-- slow, ground-shaking strides while it closes in; planted while it acts
		local g, move = walkLegs(a, m, now, 8.4, 0.32, if act then 1 else 0)
		for _, s in SIDES do
			local side = s[1]
			local x = 0.12 * math.sin(t * 1.3 + side * 1.2) * (1 - move) - side * math.sin(g) * 0.3 * move
			local y = 0
			local z = side * 0.06 * math.sin(t * 0.9)
			if act == "slam" then
				-- both fists lift to shoulder height and draw apart as it crouches, trembling with
				-- the strain; then they hammer down together
				if ap < 1 then
					local w = ease(ap)
					local shake = 0.04 * math.sin(t * 38) * w
					x += 1.25 * w + shake
					z += side * 0.45 * w
					headX -= 0.25 * w
				else
					local down = ease(after / 0.16)
					local rec = ease((after - 0.7) / 0.6)
					x += (1.25 - 1.9 * down) * (1 - rec)
					z += side * 0.45 * (1 - down) * (1 - rec)
					headX += (-0.25 + 0.45 * down) * (1 - rec)
				end
			elseif act == "swipe" and side == a.side then
				if ap < 1 then
					local w = ease(ap)
					y -= side * 0.9 * w
					z += side * 0.5 * w
					x += 0.3 * w
				else
					local k = ease(after / 0.22)
					local rec = ease((after - 0.45) / 0.5)
					y += (-side * 0.9 + side * 2.0 * k) * (1 - rec)
					z += side * 0.5 * (1 - k) * (1 - rec)
					x += (0.3 + 0.5 * k) * (1 - rec)
				end
			elseif act == "volley" or act == "summon" then
				local w = if ap < 1 then ease(ap / 0.4) else 1 - ease(after / 0.5)
				z += side * 1.3 * w
				x += 0.4 * w
				headX += 0.45 * w
			end
			setPose(a, "Fist" .. s[2], Ang(x, y, z))
		end
		setPose(a, "Head", Ang(headX + hurt * 0.2, headY + hs * hurt * 0.15, 0))
	end
end

local function stepAll()
	local now = os.clock()
	local cam = workspace.CurrentCamera.CFrame.Position
	for _, m in CollectionService:GetTagged("Monster") do
		local root = m:IsA("Model") and m.PrimaryPart
		if root and (root.Position - cam).Magnitude < 260 then
			animateMob(m, now)
		end
	end
end

-- Monster move effects ---------------------------------------------------------------------------
local fxParams = RaycastParams.new()
fxParams.FilterType = Enum.RaycastFilterType.Exclude
local function groundBelow(pos: Vector3): Vector3?
	local filter = { fxFolder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(filter, p.Character)
		end
	end
	local raid = workspace:FindFirstChild("Raid")
	if raid and raid:FindFirstChild("Enemies") then
		table.insert(filter, raid.Enemies)
	end
	fxParams.FilterDescendantsInstances = filter
	local hit = workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -60, 0), fxParams)
	return hit and hit.Position
end
local function fxPart(props, class: string?): BasePart
	local p = Instance.new(class or "Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in props do
		p[k] = v
	end
	p.Parent = fxFolder
	return p
end
-- a jagged lightning bolt between two points
local function bolt(a: Vector3, b: Vector3, color: Color3, width: number, life: number)
	local dir = b - a
	if dir.Magnitude < 0.2 then
		return
	end
	local segs = math.clamp(math.floor(dir.Magnitude / 1.6), 3, 10)
	local side = dir:Cross(Vector3.yAxis)
	side = if side.Magnitude < 0.01 then Vector3.xAxis else side.Unit
	local up = dir:Cross(side).Unit
	local jag = math.min(1.1, dir.Magnitude * 0.14)
	local prev = a
	for i = 1, segs do
		local p = if i == segs then b else a + dir * (i / segs) + side * fxRng:NextNumber(-1, 1) * jag + up * fxRng:NextNumber(-1, 1) * jag
		local len = (p - prev).Magnitude
		local s = fxPart({ Material = Enum.Material.Neon, Color = color, Size = Vector3.new(width, width, len + width), CFrame = CFrame.lookAt((prev + p) / 2, p) })
		TweenService:Create(s, TweenInfo.new(life), { Transparency = 1, Size = Vector3.new(width * 0.3, width * 0.3, len) }):Play()
		Debris:AddItem(s, life + 0.05)
		prev = p
	end
end
-- the ground under a point, with its slope (nil off the edge)
local function groundHit(pos: Vector3): RaycastResult?
	groundBelow(pos) -- refreshes the filter
	return workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -60, 0), fxParams)
end
local CRACK_DARK = Color3.fromRGB(28, 24, 22)
local CRACK_EMBER = Color3.fromRGB(96, 34, 12)
-- A fissure drawn along `pts`, every point snapped to the ground so it follows slopes and bumps.
-- It tapers from w0 to w1, runs outwards one segment every `step` seconds, burns white-hot near
-- the start and dimmer towards the tip, then cools to an ember and leaves a dark scar that fades.
local function crackPath(pts: { Vector3 }, glow: Color3, w0: number, w1: number, step: number, life: number, startDelay: number)
	local gp, gn = {}, {}
	for i, p in pts do
		local h = groundHit(p + Vector3.new(0, 3, 0))
		if not h or (i > 1 and math.abs(h.Position.Y - gp[i - 1].Y) > 2.5) then
			break
		end
		gp[i], gn[i] = h.Position, h.Normal
	end
	local n = #gp
	for k = 1, n - 1 do
		local t = (k - 1) / math.max(1, n - 2)
		local w = w0 + (w1 - w0) * t
		local up = (gn[k] + gn[k + 1]).Unit
		local a, b = gp[k] + up * 0.05, gp[k + 1] + up * 0.05
		local len = (b - a).Magnitude
		if len > 0.05 then
			local cf = CFrame.lookAt((a + b) / 2, b, up)
			task.delay(startDelay + (k - 1) * step, function()
				local dark = fxPart({ Material = Enum.Material.Slate, Color = CRACK_DARK, Transparency = 0.08, Size = Vector3.new(w * 2, 0.06, len + w * 0.9), CFrame = cf })
				local hot = fxPart({
					Material = Enum.Material.Neon,
					Color = Color3.new(1, 1, 1):Lerp(glow, 0.3 + 0.7 * t),
					Transparency = 0.05 + 0.35 * t,
					Size = Vector3.new(w * 0.5, 0.08, len + w * 0.3),
					CFrame = cf * CFrame.new(0, 0.012, 0),
				})
				local cool = life * (1 - 0.45 * t)
				TweenService:Create(hot, TweenInfo.new(cool, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Transparency = 1,
					Size = Vector3.new(w * 0.15, 0.08, len),
					Color = glow:Lerp(CRACK_EMBER, 0.65),
				}):Play()
				playLater(dark, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }, life + 0.7)
				Debris:AddItem(hot, cool + 0.05)
				Debris:AddItem(dark, life + 1.7)
			end)
		end
	end
	return gp
end
-- a wandering line: heads along `dir`, turning a little at each step
local function jaggedPath(from: Vector3, dir: Vector3, length: number, segLen: number, jag: number): { Vector3 }
	local pts = { from }
	local n = math.max(2, math.floor(length / segLen + 0.5))
	local d, p = dir, from
	for _ = 1, n do
		local perp = Vector3.new(-d.Z, 0, d.X)
		local turned = d + perp * fxRng:NextNumber(-jag, jag)
		-- pull back towards the main heading so it zigzags instead of curling away
		d = (turned + dir * 0.6).Unit
		p += d * (length / n) * fxRng:NextNumber(0.8, 1.2)
		table.insert(pts, p)
	end
	return pts
end
-- glowing fissures that split the ground outwards from a point: jagged, forking, following the
-- ground, hottest at the centre, over a scorched pool that ties them into the impact
local function groundCracks(at: Vector3, radius: number, glow: Color3, count: number)
	count = math.max(3, count)
	local step = 0.02
	for i = 1, count do
		local ang = i / count * math.pi * 2 + fxRng:NextNumber(-0.3, 0.3)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local total = radius * fxRng:NextNumber(0.55, 1.05)
		local pts = jaggedPath(at + dir * fxRng:NextNumber(0.3, 0.9), dir, total, 1.1, 0.7)
		local laid = crackPath(pts, glow, 0.4, 0.08, step, 1.2, 0)
		-- a fork from partway along, thinner and shorter
		if #laid >= 4 and fxRng:NextNumber() < 0.7 then
			local j = fxRng:NextInteger(2, #laid - 2)
			local along = laid[j + 1] - laid[j]
			along = Vector3.new(along.X, 0, along.Z)
			if along.Magnitude > 0.01 then
				along = along.Unit
				local sgn = if fxRng:NextNumber() < 0.5 then -1 else 1
				local fdir = (along + Vector3.new(-along.Z, 0, along.X) * sgn * 0.85).Unit
				crackPath(jaggedPath(laid[j], fdir, total * fxRng:NextNumber(0.3, 0.5), 0.8, 0.8), glow, 0.2, 0.06, step, 0.95, (j - 1) * step)
			end
		end
	end
	-- the blend: a scorched pool under the cracks that glows and cools with them
	AbilityFx.scorch(at, radius * 0.6, glow, Color3.fromRGB(40, 34, 30))
end
-- loose chunks thrown outwards that tumble and fade
local function flingDebris(at: Vector3, count: number, color: Color3, speed: number, size: number)
	local classes = { "Part", "WedgePart" }
	for i = 1, count do
		local sz = fxRng:NextNumber(0.5, 1) * size
		local p = AbilityFx.chunk(sz * 1.2, color) or fxPart({ Material = Enum.Material.Slate, Color = color, Size = Vector3.new(sz, sz * 0.75, sz * 1.1) }, classes[i % 2 + 1])
		p.CFrame = CFrame.new(at + Vector3.new(0, 0.8, 0)) * Ang(fxRng:NextNumber(0, 6), fxRng:NextNumber(0, 6), 0)
		p.Anchored = false
		p.Massless = true
		local ang = fxRng:NextNumber(0, math.pi * 2)
		p.AssemblyLinearVelocity = Vector3.new(math.cos(ang), 0, math.sin(ang)) * fxRng:NextNumber(speed * 0.4, speed) + Vector3.new(0, fxRng:NextNumber(16, 30), 0)
		p.AssemblyAngularVelocity = fxRng:NextUnitVector() * 12
		playLater(p, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }, 0.6)
		Debris:AddItem(p, 1.2)
	end
end
-- a ring closing in on a point, the tell of a gathering charge
local function chargeRing(pos: Vector3, radius: number, color: Color3, dur: number)
	local r = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = color, Transparency = 0.7, Size = Vector3.new(0.15, radius * 2, radius * 2), CFrame = CFrame.new(pos + Vector3.new(0, 0.2, 0)) * Ang(0, 0, math.rad(90)) })
	TweenService:Create(r, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(0.15, 0.6, 0.6), Transparency = 0.2 }):Play()
	Debris:AddItem(r, dur)
end
-- A danger marker on the ground: a dark scorch shows the whole area at once, a crisp segmented
-- rim outlines it, warning dashes turn slowly round the rim, and a glowing fill swells from the
-- centre - when the fill reaches the rim, the blow lands. The rim flares white for the last beat.
local function telegraph(pos: Vector3, radius: number, dur: number, color: Color3?)
	local col = color or Color3.fromRGB(255, 84, 60)
	local g = groundBelow(pos + Vector3.new(0, 3, 0)) or pos
	-- the smooth, soft-edged version (meshes); the part-built one below is the fallback
	if AbilityFx.ready() and AbilityFx.zone(g, radius, dur, col) then
		return
	end
	local base = CFrame.new(g + Vector3.new(0, 0.12, 0))
	local flatDisc = Ang(0, 0, math.rad(90))
	local shade = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(26, 10, 10), Transparency = 1, Size = Vector3.new(0.06, radius * 2, radius * 2), CFrame = base * flatDisc })
	TweenService:Create(shade, TweenInfo.new(0.15), { Transparency = 0.6 }):Play()
	local fill = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = col, Transparency = 0.55, Size = Vector3.new(0.08, 0.2, 0.2), CFrame = base * CFrame.new(0, 0.03, 0) * flatDisc })
	TweenService:Create(fill, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Size = Vector3.new(0.08, radius * 2, radius * 2), Transparency = 0.35 }):Play()
	local rim = {}
	local n = math.clamp(math.floor(radius * 5), 20, 56)
	local segLen = 2 * math.pi * radius / n * 0.8
	for i = 0, n - 1 do
		local a = (i + 0.5) / n * math.pi * 2
		local p = g + Vector3.new(math.cos(a) * radius, 0.2, math.sin(a) * radius)
		local seg = fxPart({ Color = col:Lerp(Color3.new(1, 1, 1), 0.25), Transparency = 1, Size = Vector3.new(0.22, 0.1, segLen), CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(a), 0, math.cos(a))) })
		TweenService:Create(seg, TweenInfo.new(0.12), { Transparency = 0.05 }):Play()
		table.insert(rim, seg)
	end
	-- warning dashes pointing inward, circling the rim
	local dashes = {}
	for i = 0, 5 do
		local d = fxPart({ Color = col, Transparency = 0.2, Size = Vector3.new(0.18, 0.08, math.min(1.6, radius * 0.25)) })
		dashes[i] = d
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur do
			local t = os.clock() - t0
			local spin = t * 0.9
			for i, d in dashes do
				local a = spin + i / 6 * math.pi * 2
				local p = g + Vector3.new(math.cos(a), 0, math.sin(a)) * (radius - d.Size.Z * 0.6) + Vector3.new(0, 0.18, 0)
				d.CFrame = CFrame.lookAt(p, Vector3.new(g.X, p.Y, g.Z))
			end
			if dur - t < 0.3 then
				-- last beat: the rim flares white
				local k = 1 - (dur - t) / 0.3
				for _, seg in rim do
					seg.Color = col:Lerp(Color3.new(1, 1, 1), 0.25 + 0.75 * k)
				end
			end
			RunService.Heartbeat:Wait()
		end
		-- the blow: everything flashes and fades
		for _, p in { shade, fill, table.unpack(rim) } do
			TweenService:Create(p, TweenInfo.new(0.25), { Transparency = 1 }):Play()
			Debris:AddItem(p, 0.3)
		end
		for _, d in dashes do
			d:Destroy()
		end
		fill.Color = Color3.new(1, 1, 1)
	end)
end
-- A charge lane: bright edges down both sides and chevrons racing along it toward where the beast
-- will run, fading with the lane (which the server removes if the charge is called off)
local function laneFx(a: Vector3, b: Vector3, width: number, dur: number, lane: Instance?)
	local len = (b - a).Magnitude
	if len < 1 then
		return
	end
	local cf = CFrame.lookAt(a, b)
	local col = Color3.fromRGB(255, 120, 80)
	if AbilityFx.ready() and AbilityFx.lane(a, b, width, dur, col, lane) then
		return
	end
	local parts = {}
	-- a dark strip shows the whole path at once; a warm fill sweeps down it as the charge builds
	local shade = fxPart({ Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(30, 12, 10), Transparency = 1, Size = Vector3.new(width * 2, 0.05, len), CFrame = cf * CFrame.new(0, 0.02, -len / 2) })
	TweenService:Create(shade, TweenInfo.new(0.15), { Transparency = 0.62 }):Play()
	table.insert(parts, shade)
	local fill = fxPart({ Color = col, Transparency = 0.6, Size = Vector3.new(width * 1.6, 0.06, 0.2), CFrame = cf * CFrame.new(0, 0.04, -0.1) })
	TweenService:Create(fill, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Size = Vector3.new(width * 1.6, 0.06, len), CFrame = cf * CFrame.new(0, 0.04, -len / 2), Transparency = 0.45 }):Play()
	table.insert(parts, fill)
	for s = -1, 1, 2 do
		local edge = fxPart({ Color = col:Lerp(Color3.new(1, 1, 1), 0.3), Transparency = 0.1, Size = Vector3.new(0.18, 0.1, 0.2), CFrame = cf * CFrame.new(s * width, 0.06, -0.1) })
		TweenService:Create(edge, TweenInfo.new(dur * 0.6, Enum.EasingStyle.Quad), { Size = Vector3.new(0.18, 0.1, len), CFrame = cf * CFrame.new(s * width, 0.06, -len / 2) }):Play()
		table.insert(parts, edge)
	end
	local chevrons = {}
	for i = 1, 3 do
		local arms = {}
		for s = -1, 1, 2 do
			table.insert(arms, fxPart({ Color = col, Transparency = 0.15, Size = Vector3.new(0.2, 0.08, width * 0.9) }))
		end
		chevrons[i] = arms
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < dur and (lane == nil or lane.Parent) do
			local t = os.clock() - t0
			for i, arms in chevrons do
				local u = ((t * 1.6 + i / 3) % 1)
				local reach = math.min(1, t / (dur * 0.6)) * len
				local z = -u * reach
				for k, arm in arms do
					local s = if k == 1 then -1 else 1
					arm.CFrame = cf * CFrame.new(s * width * 0.32, 0.08, z + width * 0.28) * Ang(0, s * math.rad(-50), 0)
					arm.Transparency = 0.15 + u * 0.6
				end
			end
			RunService.Heartbeat:Wait()
		end
		for _, arms in chevrons do
			for _, arm in arms do
				arm:Destroy()
			end
		end
		for _, p in parts do
			TweenService:Create(p, TweenInfo.new(0.2), { Transparency = 1 }):Play()
			Debris:AddItem(p, 0.25)
		end
	end)
end
-- A sharp "!" over a monster's head the moment it commits to an attack (it pops in, then pulses)
local function alert(m: Model, dur: number, color: Color3?)
	local root = m.PrimaryPart
	if not root then
		return
	end
	local _, size = m:GetBoundingBox()
	local bb = Instance.new("BillboardGui")
	bb.Name = "Alert"
	bb.Adornee = root
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = 90
	bb.Size = UDim2.fromOffset(44, 44)
	bb.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.5 + 2.5, 0)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.AnchorPoint = Vector2.new(0.5, 0.5)
	t.Position = UDim2.fromScale(0.5, 0.5)
	t.Size = UDim2.fromScale(0.2, 0.2)
	t.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	t.TextScaled = true
	t.Text = "!"
	t.TextColor3 = color or Color3.fromRGB(255, 186, 60)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(60, 14, 8)
	st.Thickness = 2.5
	st.Parent = t
	t.Parent = bb
	bb.Parent = fxFolder
	TweenService:Create(t, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) }):Play()
	task.delay(math.max(0.2, dur - 0.25), function()
		t.TextColor3 = Color3.fromRGB(255, 80, 60)
		TweenService:Create(t, TweenInfo.new(0.25), { TextTransparency = 1, Size = UDim2.fromScale(1.4, 1.4) }):Play()
		TweenService:Create(st, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		Debris:AddItem(bb, 0.3)
	end)
end
local function brighten(m: Model, mult: number, dur: number)
	for _, l in m:GetDescendants() do
		if l:IsA("PointLight") then
			local base = l:GetAttribute("Base") or l.Brightness
			l:SetAttribute("Base", base)
			TweenService:Create(l, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = base * mult }):Play()
			task.delay(dur + 0.2, function()
				if l.Parent then
					TweenService:Create(l, TweenInfo.new(0.5), { Brightness = base }):Play()
				end
			end)
		end
	end
end

-- leaves shaken loose: small flat blades that flutter down, spinning
local LEAF = { Color3.fromRGB(96, 130, 60), Color3.fromRGB(130, 150, 70), Color3.fromRGB(160, 120, 60) }
local function leaves(at: Vector3, count: number, spread: number)
	for _ = 1, count do
		local p = at + Vector3.new(fxRng:NextNumber(-1, 1) * spread, fxRng:NextNumber(0, 1) * spread * 0.5, fxRng:NextNumber(-1, 1) * spread)
		local leaf = fxPart({ Material = Enum.Material.Grass, Color = LEAF[fxRng:NextInteger(1, #LEAF)], Size = Vector3.new(0.32, 0.05, 0.5), CFrame = CFrame.new(p) * Ang(fxRng:NextNumber(0, 6), fxRng:NextNumber(0, 6), fxRng:NextNumber(0, 6)) })
		local fall = fxRng:NextNumber(1.2, 2)
		local drift = Vector3.new(fxRng:NextNumber(-2, 2), -fxRng:NextNumber(2.5, 4), fxRng:NextNumber(-2, 2))
		TweenService:Create(leaf, TweenInfo.new(fall, Enum.EasingStyle.Sine), { CFrame = CFrame.new(p + drift) * Ang(fxRng:NextNumber(0, 12), fxRng:NextNumber(0, 12), fxRng:NextNumber(0, 12)) }):Play()
		playLater(leaf, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In), { Transparency = 1 }, fall - 0.4)
		Debris:AddItem(leaf, fall + 0.05)
	end
end
-- a bramble thorn bursting out of the ground at an angle, then sinking back
local function thornSpike(base: Vector3, out: Vector3, h: number)
	local tilt = CFrame.lookAt(base, base + out * 0.6 + Vector3.new(0, 1, 0))
	local spike = fxPart({ Material = Enum.Material.Wood, Color = Color3.fromRGB(58, 42, 32), Size = Vector3.new(0.45, 0.45, h) }, "Part")
	local tip = fxPart({ Material = Enum.Material.Wood, Color = Color3.fromRGB(160, 136, 100), Size = Vector3.new(0.22, 0.22, h * 0.45) })
	local hidden = tilt * CFrame.new(0, 0, h * 0.6)
	local shown = tilt * CFrame.new(0, 0, -h * 0.35)
	spike.CFrame = hidden
	tip.CFrame = hidden * CFrame.new(0, 0, -h * 0.65)
	TweenService:Create(spike, TweenInfo.new(0.12, Enum.EasingStyle.Back), { CFrame = shown }):Play()
	TweenService:Create(tip, TweenInfo.new(0.12, Enum.EasingStyle.Back), { CFrame = shown * CFrame.new(0, 0, -h * 0.65) }):Play()
	for _, p in { spike, tip } do
		playLater(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = (if p == tip then hidden * CFrame.new(0, 0, -h * 0.65) else hidden), Transparency = 1 }, 0.9)
		Debris:AddItem(p, 1.45)
	end
end
-- a churned furrow of dark earth
local function furrow(a: Vector3, b: Vector3, width: number)
	local len = (b - a).Magnitude
	if len < 0.3 then
		return
	end
	local scar = fxPart({ Material = Enum.Material.Ground, Color = Color3.fromRGB(70, 52, 38), Size = Vector3.new(width, 0.1, len), CFrame = CFrame.lookAt((a + b) / 2 + Vector3.new(0, 0.05, 0), b + Vector3.new(0, 0.05, 0)) })
	playLater(scar, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }, 2.2)
	Debris:AddItem(scar, 3.5)
end

local VIOLET = Color3.fromRGB(214, 92, 255)
local EMBER = Color3.fromRGB(255, 110, 40)
local GALE = Color3.fromRGB(140, 225, 255)
local mobRocks = setmetatable({}, { __mode = "k" })

local function windupFx(m: Model, dur: number)
	local root = m.PrimaryPart
	if not root then
		return
	end
	local scale = m:GetScale()
	alert(m, dur)
	if m.Name == "Mistling" then
		-- static crackles over its body and the core brightens as it charges
		brighten(m, 3.5, dur)
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < dur and root.Parent do
				local c = root.Position
				bolt(c + fxRng:NextUnitVector() * 0.9 * scale, c + fxRng:NextUnitVector() * 1.9 * scale, Color3.fromRGB(236, 170, 255), 0.08 * scale, 0.08)
				task.wait(0.05)
			end
		end)
	elseif m.Name == "Bramblehog" then
		-- sap glows hot, it snorts steam and rakes up clods of earth; leaves shake off its thorns
		brighten(m, 3, dur)
		leaves(root.Position + Vector3.new(0, 1.8 * scale, 0), 8, 1.2 * scale)
		task.spawn(function()
			local t0 = os.clock()
			local n = 0
			while os.clock() - t0 < dur and root.Parent do
				n += 1
				local cf = root.CFrame
				local hoof = groundBelow((cf * CFrame.new(1.1 * scale, 0, -1.5 * scale)).Position)
				if hoof then
					burstAt(hoof + Vector3.new(0, 0.3, 0) + cf.LookVector * 0.6, Color3.fromRGB(120, 96, 72), 4, 0.6 * scale)
					if n % 2 == 0 then
						local clod = fxPart({ Material = Enum.Material.Ground, Color = Color3.fromRGB(84, 62, 44), Size = Vector3.one * 0.35 * scale, CFrame = CFrame.new(hoof + Vector3.new(0, 0.4, 0)) })
						clod.Anchored = false
						clod.AssemblyLinearVelocity = -cf.LookVector * fxRng:NextNumber(10, 16) + Vector3.new(fxRng:NextNumber(-3, 3), fxRng:NextNumber(8, 13), 0)
						Debris:AddItem(clod, 0.9)
					end
				end
				if n % 3 == 1 then
					-- snorts: two jets of steam from the snout
					for s = -1, 1, 2 do
						local nose = (cf * CFrame.new(0.2 * s * scale, -0.4 * scale, -5 * scale)).Position
						local puff = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(236, 236, 236), Transparency = 0.5, Size = Vector3.one * 0.3 * scale, CFrame = CFrame.new(nose) })
						TweenService:Create(puff, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = Vector3.one * 1.3 * scale, Transparency = 1, CFrame = CFrame.new(nose + cf.LookVector * 1.4 * scale + Vector3.new(0, -0.5, 0) + cf.RightVector * s * 0.5) }):Play()
						Debris:AddItem(puff, 0.55)
					end
				end
				task.wait(0.14)
			end
		end)
	elseif m.Name == "Stormhorn" then
		-- a roar: embers pour out of the chest rift and stones tear loose from the ground and hover
		brighten(m, 2.5, dur)
		for _, d in m:GetDescendants() do
			if d:IsA("ParticleEmitter") and d.Parent:IsA("BasePart") and d.Parent.Material == Enum.Material.Neon then
				d:Emit(30)
			end
		end
		local g = groundBelow(root.Position)
		if g then
			burstAt(g + Vector3.new(0, 0.6, 0), Color3.fromRGB(150, 140, 128), 10, 1.6)
			local rocks = {}
			for i = 1, 7 do
				local ang = i / 7 * math.pi * 2 + fxRng:NextNumber(-0.3, 0.3)
				local r = fxRng:NextNumber(2.5, 5) * scale
				local p = g + Vector3.new(math.cos(ang) * r, 0.2, math.sin(ang) * r)
				local sz = fxRng:NextNumber(0.6, 1.3)
				local rock = AbilityFx.chunk(sz * 1.3) or fxPart({ Material = Enum.Material.Slate, Color = Color3.fromRGB(96, 90, 84), Size = Vector3.new(sz, sz * 0.8, sz * 1.1) }, if i % 2 == 0 then "WedgePart" else "Part")
				rock.CFrame = CFrame.new(p) * Ang(fxRng:NextNumber(0, 6), fxRng:NextNumber(0, 6), 0)
				TweenService:Create(rock, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = CFrame.new(p + Vector3.new(0, fxRng:NextNumber(1.5, 4) * scale, 0)) * Ang(fxRng:NextNumber(0, 6), fxRng:NextNumber(0, 6), 0) }):Play()
				Debris:AddItem(rock, dur + 1.5)
				table.insert(rocks, rock)
			end
			mobRocks[m] = rocks
		end
	end
end

local function strikeFx(m: Model, at: Vector3?, move: string?, dir: Vector3?, radius: number?, angle: number?)
	local root = m.PrimaryPart
	if not root or not at then
		return
	end
	local scale = m:GetScale()
	if m.Name == "Mistling" and move == "rake" and dir and AbilityFx.claw(groundBelow(root.Position) or at, dir, radius or 6, VIOLET) then
		return
	elseif m.Name == "Mistling" and move == "bolt" then
		-- the bolt leaves its jaws in a spray of sparks (the bolt itself is drawn as it flies)
		local mouth = (root.CFrame * CFrame.new(0, 0.3 * scale, -1.4 * scale)).Position
		sparksAt(mouth, VIOLET, 10)
		AbilityFx.blow(mouth, VIOLET, 0.5 * scale)
		return
	elseif m.Name == "Stormhorn" and (move == "quake" or move == "boulder") then
		if move == "quake" and dir then
			local g = groundBelow(root.Position) or at
			AbilityFx.quake(g, dir, radius or 16, angle or 60, EMBER)
			flingDebris(g + dir * 3, 6, Color3.fromRGB(90, 84, 78), 22, 1)
		end
		-- the stones it tore loose are flung out along the blow
		for _, rock in mobRocks[m] or {} do
			if rock.Parent then
				local out = (rock.Position - root.Position) * Vector3.new(1, 0, 1)
				out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
				if dir then
					out = (out + dir * 1.5).Unit
				end
				rock.Anchored = false
				rock.AssemblyLinearVelocity = out * fxRng:NextNumber(24, 40) + Vector3.new(0, 12, 0)
				rock.AssemblyAngularVelocity = fxRng:NextUnitVector() * 10
				playLater(rock, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }, 0.5)
			end
		end
		mobRocks[m] = nil
		return
	end
	if m.Name == "Mistling" then
		-- the lunge discharges as a forked bolt into its prey
		local from = root.Position + root.CFrame.LookVector * scale
		bolt(from, at, Color3.fromRGB(226, 150, 255), 0.24 * scale, 0.2)
		bolt(from, at, Color3.new(1, 1, 1), 0.09, 0.12)
		sparksAt(at, VIOLET, 14)
		AbilityFx.blow(at, VIOLET, scale)
		local g = groundBelow(at)
		if g and AbilityFx.scorch(g, 1.8 * scale, Color3.fromRGB(150, 70, 200), Color3.fromRGB(30, 20, 40)) then
			g = nil
		end
		if g then
			local scorch = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 50, 160), Transparency = 0.3, Size = Vector3.new(0.08, 3.4 * scale, 3.4 * scale), CFrame = CFrame.new(g + Vector3.new(0, 0.06, 0)) * Ang(0, 0, math.rad(90)) })
			TweenService:Create(scorch, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Transparency = 1, Color = Color3.fromRGB(30, 20, 40) }):Play()
			Debris:AddItem(scorch, 1.3)
		end
	elseif m.Name == "Bramblehog" then
		-- the charge: it tears a furrow down the lane, kicking up earth, and brambles burst out of the
		-- ground in its wake; it skids to a stop in a spray of dirt at the far end
		local start = groundBelow(root.Position)
		if not start then
			return
		end
		local dir = (at - start) * Vector3.new(1, 0, 1)
		local len = dir.Magnitude
		if len < 1 then
			return
		end
		dir = dir.Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local steps = math.max(3, math.floor(len / 2.4))
		local dur = 0.5 * (0.85 + scale * 0.15)
		task.spawn(function()
			local prev = start
			for i = 1, steps do
				local k = i / steps
				local p = groundBelow(start + dir * len * (1 - (1 - k) ^ 2)) or prev
				furrow(prev, p, 1.6 * scale)
				burstAt(p + Vector3.new(0, 0.5, 0), Color3.fromRGB(130, 104, 78), 5, 1.1 * scale)
				if i % 2 == 0 then
					for s = -1, 1, 2 do
						thornSpike(p + side * s * fxRng:NextNumber(1.4, 2.2) * scale, side * s, fxRng:NextNumber(1.6, 2.6) * scale)
					end
				end
				if i % 3 == 0 then
					streak(p + side * 1.6 * scale + Vector3.new(0, 1.2 * scale, 0) - dir * 3, p + side * 1.6 * scale + Vector3.new(0, 1.2 * scale, 0) - dir * 8, Color3.fromRGB(230, 220, 200))
					streak(p - side * 1.6 * scale + Vector3.new(0, 1.2 * scale, 0) - dir * 3, p - side * 1.6 * scale + Vector3.new(0, 1.2 * scale, 0) - dir * 8, Color3.fromRGB(230, 220, 200))
				end
				prev = p
				task.wait(dur / steps)
			end
			-- skid: a fan of dirt thrown forward and a ring of dust
			flingDebris(prev, 7, Color3.fromRGB(96, 74, 54), 18, 0.7 * scale)
			burstAt(prev + Vector3.new(0, 0.6, 0), Color3.fromRGB(150, 126, 100), 14, 2 * scale)
			leaves(prev + Vector3.new(0, 2, 0), 6, 1.5)
		end)
	elseif m.Name == "Stormhorn" then
		-- fists split the ground: burning fissures, thrown rubble and the hovering stones flung out
		AbilityFx.blow(at + Vector3.new(0, 1, 0), EMBER, 1.6)
		flingDebris(at, 10, Color3.fromRGB(90, 84, 78), 30, 1.1)
		sparksAt(at + Vector3.new(0, 1, 0), EMBER, 24)
		for _, rock in mobRocks[m] or {} do
			if rock.Parent then
				local out = (rock.Position - at) * Vector3.new(1, 0, 1)
				out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
				rock.Anchored = false
				rock.AssemblyLinearVelocity = out * fxRng:NextNumber(24, 40) + Vector3.new(0, 14, 0)
				rock.AssemblyAngularVelocity = fxRng:NextUnitVector() * 10
				playLater(rock, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 }, 0.5)
			end
		end
		mobRocks[m] = nil
	end
end

local function bossActFx(m: Model, act: string, dur: number, at: Vector3?)
	local root = m.PrimaryPart
	if not root then
		return
	end
	if act == "slam" then
		brighten(m, 2, dur)
		-- the storm gathers in its core as it sinks into the crouch
		AbilityFx.charge(m, dur, GALE)
	elseif act == "volley" then
		-- storm shards are hurled skywards from the core before they rain down on the marks
		brighten(m, 3, dur)
		sparksAt(root.Position, GALE, 24)
		for i = 1, 3 do
			local s = fxPart({ Material = Enum.Material.Neon, Color = GALE, Size = Vector3.new(1, 4, 1), CFrame = root.CFrame * CFrame.new((i - 2) * 2.5, 2, -3) })
			playLater(s, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = root.CFrame * CFrame.new((i - 2) * 8, 45, -6) * Ang(0, 0, math.rad(45)), Transparency = 0.6 }, dur * 0.6)
			Debris:AddItem(s, dur * 0.6 + 0.75)
		end
	elseif act == "swipe" and at then
		-- (the server marks the spot itself)
	elseif act == "summon" then
		-- violet storm rifts tear open around the Warden
		for k = 0, 3 do
			local ang = k / 4 * math.pi * 2
			local g = groundBelow(root.Position + Vector3.new(math.cos(ang) * 10, 0, math.sin(ang) * 10))
			if g then
				bolt(g + Vector3.new(0, 14, 0), g, VIOLET, 0.35, 0.3)
				burstAt(g, Color3.fromRGB(110, 70, 150), 10, 1.4)
			end
		end
	end
end

-- the Warden's swipe: a crescent of wind sweeping across the marked spot
local function crescent(center: Vector3, from: Vector3, radius: number, color: Color3)
	local fwd = (center - from) * Vector3.new(1, 0, 1)
	fwd = if fwd.Magnitude > 0.1 then fwd.Unit else Vector3.zAxis
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local n = 9
	for i = 0, n do
		local a = (i / n - 0.5) * math.pi * 0.9
		local p = center - fwd * radius * 0.4 + (fwd * math.cos(a) + right * math.sin(a)) * radius
		local tangent = (-fwd * math.sin(a) + right * math.cos(a))
		task.delay(i * 0.018, function()
			local s = fxPart({ Material = Enum.Material.Neon, Color = color, Transparency = 0.15, Size = Vector3.new(0.25, 1.6, radius * 0.38), CFrame = CFrame.lookAt(p + Vector3.new(0, 1.2, 0), p + Vector3.new(0, 1.2, 0) + tangent) })
			TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Transparency = 1, Size = Vector3.new(0.05, 0.3, radius * 0.38) }):Play()
			Debris:AddItem(s, 0.4)
		end)
	end
end

-- the Warden's slam: crystal spikes burst from the ground in a ring and a gust races outwards
local function wardenSlamFx(at: Vector3, radius: number)
	for i = 1, 12 do
		local ang = i / 12 * math.pi * 2 + fxRng:NextNumber(-0.2, 0.2)
		local r = radius * fxRng:NextNumber(0.45, 0.9)
		local base = at + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
		local h = fxRng:NextNumber(3, 6)
		local tilt = CFrame.Angles(0, -ang, 0) * CFrame.Angles(0, 0, math.rad(fxRng:NextNumber(-25, -10)))
		local spike = fxPart({ Material = Enum.Material.Glass, Color = GALE, Transparency = 0.2, Size = Vector3.new(0.9, h, 0.9), CFrame = CFrame.new(base - Vector3.new(0, h * 0.6, 0)) * tilt })
		TweenService:Create(spike, TweenInfo.new(0.12, Enum.EasingStyle.Back), { CFrame = CFrame.new(base + Vector3.new(0, h * 0.3, 0)) * tilt }):Play()
		playLater(spike, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(base - Vector3.new(0, h * 0.7, 0)) * tilt, Transparency = 1 }, 0.7)
		Debris:AddItem(spike, 1.3)
	end
	AbilityFx.blow(at + Vector3.new(0, 1.5, 0), GALE, 2)
end

-- the wind-up of a monster's chosen move (see Combat's move sets)
local function colorOf(m: Model): Color3
	return if m.Name == "Stormhorn" then EMBER elseif m.Name == "Mistling" then VIOLET else GALE
end
local function tellFx(m: Model, move: string, dur: number, a, b, c, d)
	if typeof(m) ~= "Instance" then
		return
	end
	local col = colorOf(m)
	if move == "fan" then
		if not AbilityFx.fan(a, b, c, d, dur, col) then
			telegraph(a + b * c * 0.5, c * 0.5, dur, col)
		end
	elseif move == "bolt" then
		AbilityFx.charge(m, dur, col)
	elseif move == "blink" then
		AbilityFx.blinkOut(m, dur, a, col)
	elseif move == "appear" then
		AbilityFx.blinkIn(m, a, col)
	elseif move == "boulder" then
		AbilityFx.hoist(m, dur)
	elseif move == "shadow" then
		if not AbilityFx.shadow(a, b, dur) then
			telegraph(a, b, dur, col)
		end
	end
end

function MobFx.init(deps)
	fxFolder, burstAt, sparksAt, streak = deps.fxFolder, deps.burstAt, deps.sparksAt, deps.streak
	RunService.Stepped:Connect(stepAll)
end
MobFx.anim = animOf
MobFx.telegraph = telegraph
MobFx.lane = laneFx
MobFx.alert = alert
MobFx.windup = windupFx
MobFx.strike = strikeFx
MobFx.tell = tellFx
MobFx.bossAct = bossActFx
MobFx.crescent = crescent
MobFx.leaves = leaves
MobFx.wardenSlam = wardenSlamFx
MobFx.bolt = bolt
MobFx.groundCracks = groundCracks
MobFx.crackPath = crackPath
MobFx.jaggedPath = jaggedPath
MobFx.flingDebris = flingDebris
MobFx.thornSpike = thornSpike
MobFx.groundBelow = groundBelow

return MobFx
