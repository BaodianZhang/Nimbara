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
local SlashMesh = require(script.Parent.SlashMesh)
local MobPose = require(script.Parent.MobPose)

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
		mobAnim[m] = a
	end
	-- a streamed monster can arrive as its root before its joints: look again once a second until the
	-- root's children stop changing, or it would stand frozen in its rest pose for good
	local root = m.PrimaryPart
	if root and (a.scanAt == nil or os.clock() - a.scanAt > 1) then
		a.scanAt = os.clock()
		local kids = #root:GetChildren()
		if kids ~= a.kids then
			a.kids = kids
			for _, j in root:GetChildren() do
				if j:IsA("Motor6D") then
					a.motors[j.Name] = j
				end
			end
			a.plant = nil -- rest geometry is read from the joints, so read it again
		end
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
	MobPose.write(root, a.base * off)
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

-- Moonveil's beasts. Each has its own gait and its own poses for each move: the wind-up holds the tell,
-- the strike snaps through it. a.tell / a.tellAngle (set by tellFx) and a.strikeMove (set by strikeFx) say
-- which move is coming or landing (a.strikeMove); a narrow fan means a long reach (pounce, slash, sting, roots).
local function lerpTo(a, key: string, want: number, dt: number, rate: number): number
	local v = (a[key] or 0) + (want - (a[key] or 0)) * math.clamp(dt * rate, 0, 1)
	a[key] = v
	return v
end
-- a walk for any number of legs: legs in `gaits` move in time with phase offsets; sprawled legs
-- (insects, crabs) swing about the vertical and lift sideways, hanging legs swing forward and back
local function multiLegs(a, m: Model, now: number, legs, legLen: number, reach: number, planted: number, sprawl: boolean): (number, number, number)
	local v, dt = groundSpeed(a, m, now)
	local want = math.clamp((v - 0.6) / (legLen * 0.5), 0, 1) * (1 - planted)
	local move = lerpTo(a, "move", want, dt, 7)
	a.gait = ((a.gait or 0) + v * dt * 2 * math.pi / math.max(0.5, 4 * legLen * math.sin(reach))) % (2 * math.pi)
	local sc = m:GetScale()
	for _, L in legs do
		local name, ph0, side, front = L[1], L[2], L[3], L[4]
		local ph = a.gait + ph0
		local swing = math.sin(ph) * reach * move
		local lift = math.max(0, math.cos(ph)) * move
		if sprawl then
			-- forward is a turn about the vertical; up is a roll away from the body
			setPose(a, name, Ang(0, side * swing, side * lift * 0.45))
		else
			setPose(a, name, CFrame.new(0, lift * 0.12 * legLen * sc, 0) * Ang(swing + (if front then -lift * 0.3 else lift * 0.3), 0, 0))
		end
	end
	return a.gait, move, dt
end
local WOLF_LEGS = { { "LegFL", 0, -1, true }, { "LegBR", 0.25, 1, false }, { "LegFR", math.pi, 1, true }, { "LegBL", math.pi + 0.25, -1, false } }
local MANTIS_LEGS = {
	{ "Leg1L", 0, -1 }, { "Leg2R", 0, 1 }, { "Leg3L", 0, -1 },
	{ "Leg1R", math.pi, 1 }, { "Leg2L", math.pi, -1 }, { "Leg3R", math.pi, 1 },
}
local CRAB_LEGS = {}
for i = 1, 4 do
	-- a wave down each side, the two sides half a step apart
	table.insert(CRAB_LEGS, { "Leg" .. i .. "L", i * 0.9, -1 })
	table.insert(CRAB_LEGS, { "Leg" .. i .. "R", i * 0.9 + math.pi, 1 })
end

-- Planted feet: once the body's offset for this frame is known, each leg turns about its hip so its
-- paw stays on the spot it stood on (at ground height, keeping the leg's length), instead of riding
-- along as the body crouches, rocks back or lunges. `w` fades it out at a run or in the air. The rest
-- geometry is read once from the rig: the hip is the motor's C0, the paw is the `<Leg>_Flash` claw.
local function plantLegs(a, m: Model, legs, off: CFrame, w: number)
	if w <= 0.01 then
		return
	end
	local pl = a.plant
	if pl == nil then
		-- the paws may not have streamed in yet: until every leg is found, look again each second
		if a.plantTry and os.clock() - a.plantTry < 1 then
			return
		end
		a.plantTry = os.clock()
		pl = {}
		for _, L in legs do
			local j = a.motors[L[1]]
			local bone = j and j.Part1
			local paw = bone and m:FindFirstChild(L[1] .. "_Flash", true)
			if not (paw and paw:IsA("BasePart")) then
				return
			end
			local pb = bone.CFrame:PointToObjectSpace(paw.Position)
			pl[L[1]] = { j.C0.Position, (j.C0 * j.C1:Inverse()) * pb }
		end
		a.plant = pl
	end
	local inv = off:Inverse()
	for name, g in pl do
		local j = a.motors[name]
		if j and j.Parent then
			local H, P = g[1], g[2]
			local r = P - H
			local d = inv * P - H -- the planted paw, seen from the moved hip
			-- aim the leg at its spot: pitch in the leg's side plane, then roll in its own plane. These
			-- legs have no knee, so a deep crouch sinks the paw a little rather than sliding it
			local ax = math.atan2(d.Z, d.Y) - math.atan2(r.Z, r.Y)
			ax = math.clamp((ax + math.pi) % (2 * math.pi) - math.pi, -0.9, 0.9)
			local d2 = Ang(-ax, 0, 0) * d
			local az = math.clamp(((math.atan2(d2.Y, d2.X) - math.atan2(r.Y, r.X)) + math.pi) % (2 * math.pi) - math.pi, -0.4, 0.4)
			j.Transform = Ang(ax * w, 0, 0) * Ang(0, 0, az * w) * j.Transform
		end
	end
end

-- Smears drawn by a limb itself (a jaw, a claw): a shaped 3D band through the path the real part
-- takes, from SlashMesh. The attachment pair sits on the bone: tip at the named part, base at the
-- joint, so the band covers the last stretch of the limb.
local function limbSmear(a, m: Model, key: string, bone: string, tipPart: string, on: boolean, color: Color3, scale: number)
	a.smears = a.smears or {}
	local s = a.smears[key]
	if s == nil or (s == false and on) then
		-- (not found yet: the part may still be streaming in, so look again when it is needed)
		s = false
		local j = a.motors[bone]
		local b = j and j.Part1
		local tp = b and m:FindFirstChild(tipPart, true)
		if b and tp and tp:IsA("BasePart") then
			local tip = Instance.new("Attachment")
			tip.Name = "SmearTip"
			tip.Position = b.CFrame:PointToObjectSpace(tp.Position)
			tip.Parent = b
			local base = Instance.new("Attachment")
			base.Name = "SmearBase"
			base.Parent = b
			s = { tip = tip, base = base, on = false }
		end
		a.smears[key] = s
	end
	if not s then
		return
	end
	if on and not s.on then
		local cam = workspace.CurrentCamera
		if cam and (cam.CFrame.Position - s.tip.WorldPosition).Magnitude < 140 then
			s.on = SlashMesh.start(s.tip, s.tip, s.base, color, scale) and true or false
		end
	elseif not on and s.on then
		s.on = false
		SlashMesh.stop(s.tip)
	end
end
local WOLF_PINK = Color3.fromRGB(255, 132, 178)

local function animateMoonveil(m: Model, a, now: number, t: number, wind: number, sp: number, striking: boolean, hurt: number, hs: number): boolean
	local name = m.Name
	local root = m.PrimaryPart
	local sc = m:GetScale()
	local long = (a.tellAngle or 90) < 40 -- the narrow, far-reaching version of its attack
	local mv = a.strikeMove
	if name == "Petalwolf" then
		local pounce = (striking and mv == "pounce") or (not striking and wind > 0 and long)
		local g, move = multiLegs(a, m, now, WOLF_LEGS, 2.8, 0.55, if wind > 0 and not striking then 1 else 0, false)
		local headX, headZ, crouch, pitch = 0.06 * math.sin(t * 1.6), 0, 0, 0
		-- shift: the body's weight along its length (+ back over the hind legs, - forward over the
		-- fore); plantW: how firmly the paws hold their spots while the body moves over them
		local shift, plantW, headFwd = 0, 1 - move, 0.2 * wind
		local jawSmear, pawSmear = false, false
		if wind > 0 and not striking then
			if pounce then
				-- the weight rocks back onto the hind legs and sinks; the shoulders drop lower than the
				-- hips with the forepaws still planted, the haunches load and tremble on the last beat;
				-- head down and drawn back (its ears lie flat in the mesh's head, so the whole head
				-- carries that), eyes on the line it will spring down
				local load = wind + (if wind > 0.7 then 0.08 * math.sin(t * 42) * (wind - 0.7) / 0.3 else 0)
				crouch, pitch, headX = 0.7 * wind, -0.17 * wind, -0.22 * wind
				shift = 0.45 * load
				setPose(a, "LegBL", Ang(-0.22 * load, 0, 0))
				setPose(a, "LegBR", Ang(-0.22 * load, 0, 0))
			else
				-- hackles up, head drawn back and lifted, lips curled; the weight settles back off the
				-- forepaws so it can drive forward through them: a growl with a quiver in it
				headX, headZ = 0.32 * wind + 0.04 * math.sin(t * 34) * wind, 0
				crouch, pitch = 0.25 * wind, 0.05 * wind
				shift = 0.35 * wind
			end
		elseif striking then
			if mv == "pounce" then
				-- stretched out flat in the air along the line (the server's leap takes the first
				-- 0.32 s of this half second), then the front paws land first and rake down through the
				-- ground (each claw draws its smear), the forelegs fold to take the weight, the chest
				-- dips, and the body settles back onto all fours with the paws holding where they hit
				local k = math.sin(math.clamp(sp / 0.64, 0, 1) * math.pi)
				local land = if sp > 0.6 then math.sin(math.clamp((sp - 0.6) / 0.4, 0, 1) * math.pi) else 0
				setPose(a, "LegFL", Ang(1.1 * k - 0.45 * land, 0, 0))
				setPose(a, "LegFR", Ang(1.0 * k - 0.4 * land, 0, 0))
				setPose(a, "LegBL", Ang(-1.0 * k + 0.25 * land, 0, 0))
				setPose(a, "LegBR", Ang(-1.1 * k + 0.25 * land, 0, 0))
				headX, pitch, crouch = -0.2 * k + 0.12 * land, -0.12 * k - 0.14 * land, -0.9 * k + 0.4 * land
				shift = -0.3 * land
				plantW = ease((sp - 0.62) / 0.2)
				pawSmear = sp > 0.42 and sp < 0.78
			else
				-- the bite: the hind legs drive, the whole body lunges forward over the planted forepaws
				-- and the head snaps down and forward, jaws first; then it pulls back onto its haunches
				local k = if sp < 0.3 then ease(sp / 0.3) else 1 - ease((sp - 0.3) / 0.7)
				local back = math.sin(math.clamp((sp - 0.35) / 0.6, 0, 1) * math.pi)
				headX, pitch = -0.55 * k, -0.1 * k
				shift = -0.75 * k + 0.18 * back
				crouch = 0.12 * k
				headFwd = -0.5
				jawSmear = sp < 0.34
			end
		end
		limbSmear(a, m, "jaw", "Head", "Head_Ivory", jawSmear, WOLF_PINK, 0.55)
		limbSmear(a, m, "pawL", "LegFL", "LegFL_Flash", pawSmear, WOLF_PINK, 0.45)
		limbSmear(a, m, "pawR", "LegFR", "LegFR_Flash", pawSmear, WOLF_PINK, 0.45)
		setPose(a, "Head", CFrame.new(0, 0, headFwd * sc) * Ang(headX + 0.1 * math.sin(g * 2) * move + hurt * 0.45, 0.15 * math.sin(t * 0.7) * (1 - move) + hs * hurt * 0.3, headZ))
		-- the tail streams out behind at a run, wags when it idles, bristles up on the wind-up
		setPose(a, "Tail", Ang(-0.35 * wind + 0.25 * move - hurt * 0.4, math.sin(t * (2.5 + 4 * move)) * (0.45 - 0.3 * move), 0))
		local bob = -math.cos(g * 2) * 0.1 * move + 0.03 * math.sin(t * 2) * (1 - move)
		local off = CFrame.new(0, (bob - crouch) * sc, shift * sc) * Ang(pitch + hurt * 0.15, 0, math.sin(g) * 0.04 * move + hs * hurt * 0.08)
		plantLegs(a, m, WOLF_LEGS, off, plantW)
		bodyPose(a, root, off)
		return true
	elseif name == "MoonDrake" then
		-- the Midnight Drake, awake (Moonveil's world boss). Which move: a.tell is "fan" for the three fans
		-- (told apart by width: the breath is narrow, the wing buffet very wide) or "starfall"
		local ta = a.tellAngle or 90
		local kind = if striking then mv else (if wind > 0 then (if a.tell == "starfall" then "starfall" elseif ta < 40 then "breath" elseif ta > 150 then "wing" else "claw") else nil)
		local g, move = multiLegs(a, m, now, WOLF_LEGS, 2.0, 0.42, if wind > 0 or striking then 1 else 0, false)
		-- idle: a slow deep breath that lifts the chest, the wings and the neck with it; the head looks about
		local br = math.sin(t * 1.25)
		local neckX, neckY = 0.05 * br, 0.16 * math.sin(t * 0.4) * (1 - move)
		local headX, headY, jaw = -0.03 * br, 0.1 * math.sin(t * 0.55 + 1) * (1 - move), 0.05 + 0.04 * math.max(0, br)
		local wingUp, wingOut = 0.06 * br + 0.05 * move, 0
		local crouch, pitch, shift, roll = 0, 0, 0, 0
		local quiver = if wind > 0.7 and not striking then math.sin(t * 40) * (wind - 0.7) / 0.3 else 0
		if kind == "claw" then
			-- the right forepaw rises high and back, the weight sits back; then it rakes down across the ground
			local k = if striking then (if sp < 0.22 then 1 - ease(sp / 0.22) else 0) else wind
			local after = if striking then math.sin(math.clamp(sp / 0.9, 0, 1) * math.pi) else 0
			setPose(a, "LegFR", Ang(1.5 * k - 0.35 * after, 0, 0.25 * k))
			shift, pitch = 0.35 * k - 0.45 * after, 0.12 * k - 0.1 * after
			neckX, headX = neckX + 0.15 * k - 0.25 * after, headX - 0.1 * k + 0.1 * after
			neckY = 0.25 * k - 0.2 * after
			jaw += 0.25 * k + 0.2 * after
			roll = 0.06 * k - 0.05 * after
		elseif kind == "wing" then
			-- both wings swing high and wide; then they beat down and forward in one gust, the body dipping
			local up = if striking then 1 - ease(sp / 0.25) else wind
			local beat = if striking then math.sin(math.clamp(sp / 0.8, 0, 1) * math.pi) else 0
			wingUp, wingOut = 0.95 * up - 0.45 * beat, 0.4 * up + 0.5 * beat
			crouch, pitch = -0.25 * up + 0.35 * beat, 0.08 * up - 0.06 * beat
			neckX = neckX + 0.2 * up - 0.15 * beat
			jaw += 0.2 * up
		elseif kind == "breath" then
			-- it draws back and rears, neck coiled, jaws parting on a glow; then the neck drives forward and
			-- down, jaws wide, and holds as the moonfire rolls out
			local load = if striking then 0 else wind
			local hold = if striking then (if sp < 0.15 then ease(sp / 0.15) elseif sp < 0.8 then 1 else 1 - ease((sp - 0.8) / 0.2)) else 0
			pitch, shift = 0.2 * load - 0.08 * hold, 0.4 * load - 0.3 * hold
			neckX = neckX + 0.45 * load - 0.35 * hold + 0.03 * quiver
			headX = headX - 0.3 * load + 0.15 * hold
			jaw += 0.3 * load + 0.55 * hold
			wingUp, wingOut = wingUp + 0.35 * load + 0.2 * hold, 0.3 * load + 0.25 * hold
		elseif kind == "starfall" then
			-- it rears up on its hind legs, wings spread, and roars at the sky; then it drops and stomps
			local rear = if striking then 1 - ease(sp / 0.3) else wind
			local stomp = if striking then math.sin(math.clamp((sp - 0.15) / 0.5, 0, 1) * math.pi) else 0
			pitch, crouch, shift = 0.42 * rear, -0.9 * rear + 0.3 * stomp, 0.6 * rear
			setPose(a, "LegFL", Ang(0.9 * rear - 0.2 * stomp, 0, -0.1 * rear))
			setPose(a, "LegFR", Ang(0.8 * rear - 0.2 * stomp, 0, 0.1 * rear))
			setPose(a, "LegBL", Ang(-0.42 * rear, 0, 0))
			setPose(a, "LegBR", Ang(-0.42 * rear, 0, 0))
			neckX = neckX + 0.35 * rear + 0.04 * quiver - 0.2 * stomp
			headX = headX + 0.35 * rear
			jaw += 0.6 * rear
			wingUp, wingOut = 0.7 * rear, 0.55 * rear
		end
		neckX += hurt * 0.25
		setPose(a, "Neck", Ang(neckX, neckY + hs * hurt * 0.2, 0))
		setPose(a, "Head", Ang(headX + 0.06 * math.sin(g * 2) * move, headY, 0))
		setPose(a, "Jaw", Ang(-math.clamp(jaw, 0, 0.75), 0, 0))
		for _, s2 in SIDES do
			local flap = 0.06 * math.sin(t * 0.9 + s2[1])
			setPose(a, "Wing" .. s2[2], Ang(0, s2[1] * wingOut, s2[1] * (wingUp + flap)))
		end
		-- the tail sways slowly, a beat behind at the tip; it lifts on a wind-up and lashes as it strikes
		local tw = math.sin(t * (0.8 + 1.4 * move)) * (0.22 + 0.1 * move)
		local lash = if striking then math.sin(sp * math.pi) * 0.35 else 0
		setPose(a, "Tail", Ang(0.12 * wind - 0.05 * move, tw + lash, 0))
		setPose(a, "Tail2", Ang(0.08 * wind, math.sin(t * (0.8 + 1.4 * move) - 0.9) * (0.3 + 0.1 * move) + lash * 0.6, 0))
		local bob = -math.cos(g * 2) * 0.06 * move + 0.05 * br * (1 - move)
		local off = CFrame.new(0, (bob - crouch) * sc, shift * sc) * Ang(pitch + hurt * 0.06, 0, roll + math.sin(g) * 0.025 * move + hs * hurt * 0.04)
		bodyPose(a, root, off)
		return true
	elseif name == "Rootwarden" then
		local g, move = walkLegs(a, m, now, 3.6, 0.34, math.max(wind, if striking then 1 else 0))
		-- arms: X raises forward, Z swings out to the side
		local arm = { L = { 0, 0, 0 }, R = { 0, 0, 0 } }
		local twist, bow, headX, drop = 0, 0, 0, 0
		-- roots brace: its feet spread and dig in through the wind-up and hold through the blow
		local brace = if striking then 1 - ease((sp - 0.6) / 0.4) else wind
		if brace > 0 then
			for _, s in SIDES do
				setPose(a, "Leg" .. s[2], Ang(0, 0, s[1] * 0.17 * brace))
			end
		end
		local kind = if striking then mv else (if wind > 0 then (if a.tell == "boulder" then "boulder" elseif long then "roots" else "sweep") else nil)
		if kind == "sweep" then
			-- the right arm hauls back and out, the trunk twisting away; then it scythes across
			if striking then
				local k = ease(math.min(1, sp / 0.35))
				local rec = ease((sp - 0.55) / 0.45)
				arm.R = { (0.4 + 0.9 * k) * (1 - rec), 0, (1.3 - 2.3 * k) * (1 - rec) }
				twist = (0.45 - 0.9 * k) * (1 - rec)
				drop = 0.15 * k * (1 - rec)
			else
				arm.R = { 0.4 * wind, 0, 1.3 * wind }
				twist = 0.45 * wind
				headX = -0.1 * wind
			end
		elseif kind == "roots" then
			-- both arms high, then driven down into the ground: roots answer along the line
			if striking then
				-- the weight drops into the slam; the arms sink a little further and settle on the
				-- ground (the fingers bedding in) before they pull free
				local k = ease(math.min(1, sp / 0.25))
				local settle = 0.12 * math.sin(math.clamp((sp - 0.25) / 0.3, 0, 1) * math.pi)
				local rec = ease((sp - 0.6) / 0.4)
				for _, s in { "L", "R" } do
					arm[s] = { (2.5 - 1.9 * k - settle) * (1 - rec), 0, 0 }
				end
				bow = (0.35 * k + settle) * (1 - rec)
				drop = 0.35 * k * (1 - rec)
			else
				-- both arms rise high; the hips turn a little into the line
				for _, s in { "L", "R" } do
					arm[s] = { 2.5 * wind + 0.04 * math.sin(t * 30) * wind, 0, 0 }
				end
				headX, bow, twist = 0.25 * wind, -0.08 * wind, 0.12 * wind
			end
		elseif kind == "boulder" then
			-- hoists the stone overhead with both arms, then heaves it forward
			if striking then
				local k = ease(math.min(1, sp / 0.3))
				local rec = ease((sp - 0.5) / 0.5)
				for _, s in { "L", "R" } do
					arm[s] = { (2.9 - 1.8 * k) * (1 - rec), 0, 0 }
				end
				bow = 0.25 * k * (1 - rec)
				drop = 0.2 * k * (1 - rec)
			else
				for _, s in { "L", "R" } do
					arm[s] = { 2.9 * wind, 0, 0 }
				end
				bow = -0.12 * wind
			end
		end
		for i, s in SIDES do
			local side = s[1]
			local A = arm[s[2]]
			-- branches creak back and forth as it lumbers, swaying in an idle breeze
			local stride = -side * math.sin(g) * 0.3 * move
			local idle = 0.06 * math.sin(t * 0.9 + i) * (1 - move)
			setPose(a, "Arm" .. s[2], Ang(A[1] + stride + idle + hurt * 0.3, 0, A[3] + side * (0.08 + hurt * 0.3)))
		end
		setPose(a, "Head", Ang(headX + 0.05 * math.sin(t * 0.8) + hurt * 0.3, 0.1 * math.sin(t * 0.35) + hs * hurt * 0.15, 0))
		local bob = (math.abs(math.sin(g)) - 0.5) * 0.18 * move + 0.04 * math.sin(t * 0.9) * (1 - move)
		bodyPose(a, root, CFrame.new(0, (bob - drop) * sc, 0) * Ang(-bow - 0.05 * move + hurt * 0.1, twist, math.sin(g) * 0.07 * move + hs * hurt * 0.06))
		return true
	elseif name == "CamelliaMantis" then
		local g, move = multiLegs(a, m, now, MANTIS_LEGS, 2.2, 0.38, math.max(wind, if striking then 1 else 0), true)
		local kind = if striking then mv else (if wind > 0 then (if long then "slash" else "rake") else nil)
		-- scythes folded in prayer at rest; X lifts them, Y opens them outward. The left scythe leads:
		-- in the wind-up the forelegs open at different heights and the torso twists toward the lead;
		-- the blow is two scissoring cuts, the lead first, and each foreleg recoils on its own
		local idleLift, headZ = 0.12 * math.sin(t * 1.3), 0.1 * math.sin(t * 0.6)
		local lift = { L = idleLift, R = idleLift }
		local open = { L = 0.05, R = 0.05 }
		local twist = 0
		local function cut(s: string, delay: number, len: number, recAt: number): (number, number)
			return ease(math.clamp((sp - delay) / len, 0, 1)), ease(math.clamp((sp - recAt) / 0.3, 0, 1))
		end
		if kind == "rake" or kind == "slash" then
			local L0, O0 = (if kind == "rake" then 1.25 else 0.9), (if kind == "rake" then 0.35 else 1.1)
			if striking then
				twist = 0.22 * (1 - ease(sp / 0.45))
				for _, s in SIDES do
					local lead = s[2] == "L"
					local k, rec = cut(s[2], if lead then 0 else 0.1, 0.2, if lead then 0.45 else 0.62)
					local l0 = if lead then L0 else L0 * 0.6
					lift[s[2]] = (l0 - (l0 + 0.75) * k) * (1 - rec) + idleLift * rec
					open[s[2]] = (O0 - (O0 + 0.25) * k) * (1 - rec) + 0.05 * rec
				end
			else
				local quiver = 0.03 * math.sin(t * 36) * wind
				lift.L, lift.R = L0 * wind, L0 * 0.6 * wind
				open.L, open.R = O0 * wind + quiver, O0 * 0.8 * wind - quiver
				twist = 0.22 * wind
				headZ = 0.2 * wind
			end
		elseif a.tell == "blink" and wind > 0 then
			lift.L, lift.R, open.L, open.R = 0.4 * wind, 0.4 * wind, 0.6 * wind, 0.6 * wind
		end
		for _, s in SIDES do
			local side = s[1]
			setPose(a, "Scythe" .. s[2], Ang(lift[s[2]] + hurt * 0.4, side * open[s[2]], 0))
		end
		setPose(a, "Head", Ang(0.1 * wind + hurt * 0.3, 0.2 * math.sin(t * 0.45) * (1 - wind) - twist * 0.5, headZ + hs * hurt * 0.3))
		local sway = 0.06 * math.sin(t * 1.1) * (1 - move)
		bodyPose(a, root, CFrame.new(0, (0.04 * math.sin(g * 2) * move - 0.2 * wind) * sc, 0) * Ang(-0.1 * wind + hurt * 0.12, twist, sway + hs * hurt * 0.08))
		return true
	elseif name == "Tidepin" then
		local g, move = multiLegs(a, m, now, CRAB_LEGS, 1.6, 0.32, math.max(wind, if striking then 1 else 0), true)
		local kind = if striking then mv else (if wind > 0 then (if a.tell == "bolt" then "bolt" elseif long then "sting" else "pinch") else nil)
		-- feet brace: every leg presses down and out through the wind-up and the strike
		local brace = if striking then 1 - ease((sp - 0.55) / 0.45) else wind
		if brace > 0 then
			for _, L in CRAB_LEGS do
				setPose(a, L[1], Ang(0, 0, -L[3] * 0.16 * brace))
			end
		end
		-- claws: Y opens them outward, X raises them; the tail curls over the back in three joints
		local open, raise = 0.08 * math.sin(t * 1.4), 0
		local c1, c2, c3 = 0.05 * math.sin(t * 1.1), 0.06 * math.sin(t * 1.3 + 1), 0.08 * math.sin(t * 1.7 + 2)
		if kind == "pinch" then
			if striking then
				local k = ease(math.min(1, sp / 0.2))
				open, raise = 0.6 - 0.9 * k, 0.3 - 0.2 * k
			else
				open, raise = 0.6 * wind + 0.04 * math.sin(t * 30) * wind, 0.3 * wind
			end
		elseif kind == "sting" then
			-- curls tight over its back, trembling, then the barb stabs down far in front
			if striking then
				local k = ease(math.min(1, sp / 0.18))
				local rec = ease((sp - 0.5) / 0.5)
				c1, c2, c3 = (-0.35 - 0.2 * k) * (1 - rec), (-0.55 - 0.3 * k) * (1 - rec), (-0.6 - 0.9 * k) * (1 - rec)
			else
				c1, c2, c3 = -0.35 * wind, -0.55 * wind, -0.6 * wind + 0.06 * math.sin(t * 38) * wind
			end
		elseif kind == "bolt" then
			-- tail raised high, the barb aimed; it spits the venom from the tip
			c1, c2, c3 = -0.25 * wind, -0.3 * wind, -0.45 * wind
			if striking then
				local k = 1 - ease(sp)
				c1, c2, c3 = -0.25 * k, -0.3 * k, (-0.45 - 0.4 * math.sin(math.min(1, sp * 3) * math.pi)) * k
			end
		end
		for _, s in SIDES do
			local side = s[1]
			setPose(a, "Claw" .. s[2], Ang(raise + hurt * 0.3, side * open + side * math.sin(g) * 0.1 * move, 0))
		end
		setPose(a, "Tail1", Ang(c1 + hurt * 0.25, 0.08 * math.sin(t * 0.9) * (1 - wind), 0))
		setPose(a, "Tail2", Ang(c2, 0, 0))
		setPose(a, "Tail3", Ang(c3 - hurt * 0.3, 0, 0))
		bodyPose(a, root, CFrame.new(0, (0.03 * math.sin(g * 4) * move - 0.15 * wind) * sc, 0) * Ang(hurt * 0.12, 0, math.sin(g * 2) * 0.03 * move + hs * hurt * 0.08))
		return true
	elseif name == "Shardbat" then
		-- wings beat fast while it hangs in the air, spread and glide when it dives
		local v, dt = groundSpeed(a, m, now)
		local rate = 11 + math.min(v, 14) * 0.25
		a.flap = ((a.flap or 0) + dt * rate) % (2 * math.pi)
		local amp, spread, headX, dive, bank, rise = 0.75, 0, 0, 0, 0, 0
		local kind = if striking then mv else (if wind > 0 then a.tell else nil)
		if not striking and kind == "fan" then
			-- the dive's wind-up: wings flare wide to brake and the beat slows, nose up; then it banks
			-- and folds, nose dropping toward where its shadow is sliding
			local brake = math.clamp(wind / 0.5, 0, 1)
			local fold = math.clamp((wind - 0.5) / 0.5, 0, 1)
			amp = 0.75 - 0.5 * brake
			spread = 0.55 * brake * (1 - fold) - 0.55 * fold
			rise = -0.25 * brake * (1 - fold) + 0.35 * fold -- (pitch: nose up, then down)
			bank = 0.4 * fold
			a.flap -= dt * 5 * brake * (1 - fold)
		elseif kind == "bolt" or kind == "fan" or kind == "rake" then
			if striking and mv == "rake" then
				-- folded, it drops through the line; then the wings snap open to slow it and it beats
				-- hard to climb away
				local k = math.sin(math.min(1, sp) * math.pi)
				local open = math.clamp((sp - 0.5) / 0.3, 0, 1)
				amp, spread, dive = 0.2 + 0.8 * open, -0.9 * k * (1 - open) + 0.5 * open * (1 - sp), k
				a.flap += dt * 8 * open
			elseif striking then
				-- the crystal shard snaps out of its jaws
				headX = -0.4 * (1 - ease(sp))
			else
				-- hangs back, wings wide and beating hard, jaws open on a gathering shard
				amp, spread, headX = 0.45, 0.35 * wind, 0.35 * wind
				a.flap += dt * 6 * wind
			end
		end
		local beat = math.sin(a.flap)
		for _, s in SIDES do
			local side = s[1]
			-- up is a roll away from the body on each side; the wingtips sweep back on the downstroke
			setPose(a, "Wing" .. s[2], Ang(0, side * (0.2 * beat), side * (beat * amp + spread + hurt * 0.5)))
		end
		setPose(a, "Head", Ang(headX + 0.1 * math.sin(t * 2.1) + hurt * 0.4, 0.2 * math.sin(t * 0.8), hs * hurt * 0.3))
		-- each downstroke lifts the body a touch; the dive pitches it nose-down; it banks into the turn
		bodyPose(a, root, CFrame.new(0, (math.max(0, -beat) * 0.18 - dive * 1.2) * sc, -dive * 1.5 * sc) * Ang(-0.5 * dive - rise + hurt * 0.2, 0, bank + hs * hurt * 0.12))
		return true
	elseif name == "Hollowmask" then
		-- a yokai that drifts and never walks: the mask rides a slow float and looks about, the cloak and the
		-- two fox tails trail behind its motion like cloth in water, the hands hover at its sides. Every pose
		-- is sines plus eased wind-up/strike curves, so nothing snaps from one frame to the next.
		local v, dt = groundSpeed(a, m, now)
		a.drift = (a.drift or 0) + (math.clamp(v / 12, 0, 1) - (a.drift or 0)) * math.clamp(dt * 3, 0, 1)
		local dr = a.drift
		-- the tails' wave runs faster as it drifts faster: its phase is accumulated (never time * a changing
		-- rate, which would leap whenever the rate changes)
		a.tailPh = ((a.tailPh or a.phase) + dt * (1.9 + dr * 1.4)) % (2 * math.pi * 10)
		local kind = if striking then mv else (if wind > 0 then a.tell else nil)
		-- rake: both hands rise up and back over the shoulders, then sweep down and across in front
		-- bolt: the hands come together before the mask, cupping fox-fire, then thrust it out
		local raise, swipe, cup, thrust = 0, 0, 0, 0
		if kind == "fan" or kind == "rake" then
			if striking then
				raise = 1 - ease(math.min(1, sp * 1.8))
				swipe = math.sin(math.min(1, sp) * math.pi)
			else
				raise = ease(wind)
			end
		elseif kind == "bolt" then
			if striking then
				cup = 1 - ease(math.min(1, sp * 2))
				thrust = math.sin(math.min(1, sp) * math.pi)
			else
				cup = ease(wind)
			end
		elseif kind == "blink" and not striking then
			cup = 0.5 * ease(wind)
		end
		-- the curves above jump when a move begins, changes or is cut short; each pose follows its curve
		-- through a quick exponential glide (a ~60 ms lag), so the claws whip without ever teleporting
		local f = a.hmPose or { 0, 0, 0, 0 }
		a.hmPose = f
		local k = 1 - math.exp(-dt * 16)
		f[1] += (raise - f[1]) * k
		f[2] += (swipe - f[2]) * k
		f[3] += (cup - f[3]) * k
		f[4] += (thrust - f[4]) * k
		raise, swipe, cup, thrust = f[1], f[2], f[3], f[4]
		local look = 0.2 * math.sin(t * 0.37) * (1 - wind)
		setPose(a, "Mask", CFrame.new(0, 0.07 * math.sin(t * 1.6 + 0.6) * sc, (-0.25 * swipe - 0.2 * thrust) * sc)
			* Ang(0.05 * math.sin(t * 1.1) + 0.2 * raise - 0.3 * swipe + 0.12 * cup - 0.22 * thrust + hurt * 0.5, look, 0.09 * math.sin(t * 0.7) + hs * hurt * 0.35))
		setPose(a, "Cloak", Ang(0.26 * dr + 0.04 * math.sin(t * 1.3) + 0.1 * swipe + hurt * 0.2, -look * 0.4, 0.05 * math.sin(t * 0.9) + hs * hurt * 0.1))
		for _, s in SIDES do
			local side = s[1]
			local f = t * 1.8 + side * 1.3
			local pos = Vector3.new(
				-side * (0.75 * cup + 0.35 * swipe),
				0.12 * math.sin(f) + 0.9 * raise - 0.55 * swipe + 0.3 * cup,
				0.35 * dr + 0.5 * raise - 1.0 * swipe - 0.7 * cup - 0.8 * thrust
			) * sc
			setPose(a, "Hand" .. s[2], CFrame.new(pos) * Ang(0.15 * math.sin(f + 0.5) + 1.1 * raise - 1.5 * swipe + 0.35 * dr - 0.5 * cup + hurt * 0.4, side * (0.45 * swipe + 0.3 * cup), side * (0.12 * math.sin(f) + 0.5 * raise + 0.6 * hurt)))
			local w = a.tailPh + side * 1.1
			setPose(a, "Tail" .. s[2], Ang(0.16 * math.sin(w * 0.8) - 0.3 * dr + 0.3 * raise + hurt * 0.3, side * (0.12 + 0.28 * math.sin(w)), side * 0.14 * math.sin(w + 1)))
		end
		bodyPose(a, root, CFrame.new(0, 0.22 * math.sin(t * 1.6) * sc, 0) * Ang(-0.16 * dr - 0.12 * swipe + hurt * 0.15, 0, 0.05 * math.sin(t * 0.8) + hs * hurt * 0.1))
		return true
	elseif name == "KoiWraith" then
		-- a koi swims with a travelling wave: the head yaws a little, the tail a lot and a beat later, the fins
		-- row slowly and the veils trail. Rising it beats hard; in the air it straightens, fins swept back; stranded
		-- it flops. The beat's phase is accumulated (its rate changes with the state) and every amplitude glides
		-- toward its state's value, so no change of state pops a frame.
		local _, dt = groundSpeed(a, m, now)
		local st = m:GetAttribute("Koi") or "swim"
		local want = ({ swim = { 2.2, 0.35, 0.18 }, rise = { 7.5, 0.55, 0.1 }, leap = { 3.0, 0.12, 0.05 }, beach = { 9.0, 0.75, 0.3 }, dive = { 4.5, 0.4, 0.12 } })[st] or { 2.2, 0.35, 0.18 }
		local g = a.koiAmp or { want[1], want[2], want[3] }
		a.koiAmp = g
		local k = 1 - math.exp(-dt * 6)
		for i = 1, 3 do
			g[i] += (want[i] - g[i]) * k
		end
		a.koiPh = ((a.koiPh or a.phase) + dt * g[1]) % (2 * math.pi * 10)
		local ph, amp, row = a.koiPh, g[2], g[3]
		local air = if st == "leap" then 1 else 0
		a.koiAir = (a.koiAir or 0) + (air - (a.koiAir or 0)) * k
		local sweep = a.koiAir -- fins and veils swept back in flight
		setPose(a, "Head", Ang(0.05 * math.sin(ph * 0.5) + hurt * 0.3, amp * 0.35 * math.sin(ph), hs * hurt * 0.2))
		setPose(a, "Tail", Ang(0.06 * math.sin(ph * 0.5 + 1), -amp * math.sin(ph - 1.1), 0.12 * amp * math.sin(ph - 0.6)))
		setPose(a, "Body", Ang(0, -amp * 0.12 * math.sin(ph - 0.5), 0.05 * math.sin(ph * 0.5)))
		for _, s in SIDES do
			local side = s[1]
			local f = ph * 0.6 + side * 0.9
			setPose(a, "Fin" .. s[2], Ang(row * math.sin(f) - 0.6 * sweep + hurt * 0.3, side * (0.25 * math.sin(f + 0.8) - 0.7 * sweep), side * (0.35 * math.sin(f) + 0.15 - 0.4 * sweep)))
		end
		setPose(a, "Veil", Ang(-0.25 * sweep + 0.08 * math.sin(ph * 0.7), 0.25 * amp * math.sin(ph - 1.6), 0.1 * math.sin(ph * 0.9 - 1.2)))
		bodyPose(a, root, CFrame.new(0, 0.05 * math.sin(t * 1.3) * sc, 0))
		-- out of the water it throws spray; under it, a dark shape slides along the surface over it
		local spray = root:FindFirstChild("Spray") :: ParticleEmitter?
		if spray then
			spray.Rate = if st == "leap" or st == "rise" then 45 elseif st == "beach" then 14 else 0
		end
		local shadow = a.koiShadow
		if not shadow or not shadow.Parent then
			shadow = Instance.new("Part")
			shadow.Name = "KoiShadow"
			shadow.Anchored = true
			shadow.CanCollide = false
			shadow.CanQuery = false
			shadow.CanTouch = false
			shadow.CastShadow = false
			shadow.Shape = Enum.PartType.Cylinder
			shadow.Material = Enum.Material.Neon
			shadow.Color = Color3.fromRGB(120, 240, 220)
			shadow.Size = Vector3.new(0.05, 3.2 * sc, 3.2 * sc)
			shadow.Parent = m
			a.koiShadow = shadow
		end
		local under = st == "swim" or st == "rise" or st == "dive"
		local surf = root.Position.Y + 2.8 * (if st == "swim" then 1 else 0)
		local pos = root.Position
		-- a pale ring on the water where it swims, brightening as it rises (the warning before the leap)
		local goalT = if not under then 1 elseif st == "rise" then 0.35 else 0.82
		shadow.Transparency += (goalT - shadow.Transparency) * k
		if under then
			local w = if st == "rise" then 4.4 else 3.0
			shadow.Size = Vector3.new(0.05, w * sc, w * sc)
			shadow.CFrame = CFrame.new(pos.X, (if st == "swim" then surf else pos.Y + 1.2) + 0.05, pos.Z) * CFrame.Angles(0, 0, math.pi / 2)
		end
		return true
	elseif name == "LotusKnight" then
		-- a temple guardian's weight: every pose is a blend of seven stances (kneel, guard, raise, thrust, lean, open,
		-- stagger) gliding toward the server state's mix, so nothing pops. The strike itself is the one fast motion:
		-- a "Strike" attribute change starts a 0.32 s swing (ease-out), and the follow-through holds while it
		-- breathes "open". Its shield arm stays toward you in guard; the glaive rides high behind it.
		local _, dt = groundSpeed(a, m, now)
		local st = m:GetAttribute("Knight") or "guard"
		local want = ({
			intro = { 1, 0, 0, 0, 0, 0, 0 },
			guard = { 0, 1, 0, 0, 0, 0, 0 },
			sweep = { 0, 0.25, 1, 0, 0, 0, 0 },
			thrust = { 0, 0.2, 0, 1, 0, 0, 0 },
			step = { 0, 0.5, 0, 0, 1, 0, 0 },
			open = { 0, 0, 0, 0, 0, 1, 0 },
			leap = { 0.55, 0, 0, 0, 0.6, 0, 0 },
			ward = { 1, 0, 0, 0, 0, 0, 0 },
			broken = { 0.35, 0, 0, 0, 0, 0, 1 },
		})[st] or { 0, 1, 0, 0, 0, 0, 0 }
		local g = a.knightMix or table.clone(want)
		a.knightMix = g
		local k = 1 - math.exp(-dt * (if st == "sweep" or st == "thrust" then 7 else 4.5))
		for i = 1, 7 do
			g[i] += (want[i] - g[i]) * k
		end
		local kneel, guardK, raise, thrust, lean, openK, stagger = g[1], g[2], g[3], g[4], g[5], g[6], g[7]
		local strikeV = m:GetAttribute("Strike")
		if strikeV ~= a.knightStrikeV then
			a.knightStrikeV = strikeV
			a.knightStrikeT = if a.knightStrikeV ~= nil and a.knightSeen then now else -99
			a.knightSeen = true
		end
		local sw = math.clamp((now - (a.knightStrikeT or -99)) / 0.32, 0, 1)
		sw = 1 - (1 - sw) ^ 3
		local follow = sw * (raise + thrust + openK) -- the swing's follow-through, held while it breathes
		local breath = math.sin(t * 1.6)
		local enr = if m:GetAttribute("Enraged") then 1 else 0
		local twitch = enr * 0.03 * math.sin(t * 23)
		-- body: kneels low, leans into steps and thrusts, twists for the sweep (wound right, unwinding left)
		local twist = 0.55 * raise * (1 - sw) - 0.65 * raise * sw + 0.25 * thrust * (1 - sw) - 0.15 * thrust * sw
		local pitch = 0.3 * lean + 0.22 * kneel + 0.18 * thrust * sw - 0.28 * stagger + 0.04 * openK * breath
		bodyPose(a, root, CFrame.new(0, (-1.5 * kneel + 0.05 * breath * (guardK + openK) + 0.4 * stagger * math.sin(t * 3)) * sc, 0) * Ang(pitch + hurt * 0.12, twist + twitch, 0.04 * math.sin(t * 0.7) + hs * hurt * 0.08 + 0.12 * stagger * math.sin(t * 2.4)))
		setPose(a, "Head", Ang(0.55 * kneel - 0.1 * guardK - 0.35 * stagger + 0.08 * openK * breath + hurt * 0.35, -0.5 * twist + 0.12 * math.sin(t * 0.4) * guardK, hs * hurt * 0.25))
		-- the shield arm: up and forward in guard, lowered when open, flung out when staggered
		setPose(a, "ArmL", Ang(1.15 * guardK + 0.45 * kneel + 0.5 * lean + 0.15 * openK + 0.4 * raise - 0.2 * stagger + hurt * 0.3, 0.45 * guardK + 0.2 * raise, -0.9 * stagger - 0.15 * openK))
		-- the glaive arm: high behind in the wind-up, sweeping across on the strike; drawn back then driven forward
		-- in the thrust; resting point-down when it kneels
		local rx = 0.55 * guardK + 2.3 * raise * (1 - sw) + 1.1 * raise * sw + 0.15 * thrust * (1 - sw) + 1.55 * thrust * sw + 0.25 * kneel + 0.6 * lean + 0.35 * openK * (1 - follow) - 0.3 * stagger
		local ry = 0.55 * raise * (1 - sw) - 1.35 * raise * sw + 0.7 * thrust * (1 - sw) - 0.1 * thrust * sw
		local rz = 0.45 * raise * (1 - sw) + 0.25 * stagger + 0.1 * guardK
		setPose(a, "ArmR", Ang(rx + hurt * 0.25, ry, rz))
		-- legs: a planted stance, one knee down to kneel, stepping when it blinks
		local stride = math.sin(t * 6) * 0.35 * lean
		setPose(a, "LegL", Ang(0.3 * guardK + 1.35 * kneel + stride + 0.45 * thrust * sw + 0.2 * openK, 0, -0.08 * guardK - 0.2 * stagger))
		setPose(a, "LegR", Ang(-0.25 * guardK - 0.35 * kneel - stride - 0.4 * thrust * sw - 0.1 * openK, 0, 0.08 * guardK + 0.2 * stagger))
		-- the cape streams behind: lifts with motion and in the leap, settles in a slow ripple
		setPose(a, "Cape", Ang(-0.12 - 0.5 * lean - 0.35 * thrust * sw - 0.25 * raise * sw + 0.05 * math.sin(t * 1.3), 0.08 * math.sin(t * 0.9), 0.06 * math.sin(t * 1.1 + 1)))
		return true
	elseif name == "Nocturne" or name == "Duskmoth" then
		-- a moth's flight: the forewings beat round the body's long axis and the hindwings follow a beat behind,
		-- smaller. Each state of the fight has its own beat - rate, amplitude, how high the wings ride (raised and
		-- closed over the back in the Eclipse, flat and trembling when dazzled, drooping when spent, swept back in
		-- the dive). Every value glides toward its state's (no popped frames); the beat's phase is accumulated so
		-- a change of rate never jumps it. A "Strike" change snaps one hard downbeat.
		local _, dt = groundSpeed(a, m, now)
		local dusk = name == "Duskmoth"
		local st = if dusk then (if wind > 0 or striking then "cast" else "hover") else (m:GetAttribute("Moth") or "hover")
		local want = ({
			intro = { 1.6, 0.7, 0.2, 0 },
			hover = { 2.1, 0.55, 0.15, 0 },
			perch = { 0.9, 0.22, 0.4, 0 },
			cast = { 3.0, 0.5, 0.45, 0 },
			gust = { 1.3, 0.25, 0.95, -0.15 },
			dive = { 0.5, 0.08, -0.35, 0.75 },
			lured = { 3.6, 0.6, 0.1, 0 },
			dazzled = { 7.0, 0.06, -0.02, 0 },
			rise = { 4.0, 0.8, 0.25, 0 },
			eclipse = { 0.6, 0.12, 1.2, 0.1 },
			exhausted = { 1.0, 0.15, -0.3, 0.1 },
			land = { 2.6, 0.5, 0.2, 0 },
			nova = { 0.9, 0.2, 0.65, 0 },
			beam = { 0.8, 0.18, 0.55, 0 },
		})[st] or { 2.1, 0.55, 0.15, 0 }
		if dusk then
			want = if st == "cast" then { 16, 0.45, 0.6, 0 } else { 13, 0.7, 0.2, 0 }
		end
		local g = a.mothAmp or table.clone(want)
		a.mothAmp = g
		local k = 1 - math.exp(-dt * (if dusk then 8 else 3.5))
		for i = 1, 4 do
			g[i] += (want[i] - g[i]) * k
		end
		local enr = if m:GetAttribute("Enraged") then 1.35 else 1
		a.mothPh = ((a.mothPh or a.phase) + dt * g[1] * enr * 2 * math.pi) % (2 * math.pi * 64)
		local ph, amp, bias, sweep = a.mothPh, g[2], g[3], g[4]
		-- the strike: one hard downbeat (fast down, slower recovery)
		local strikeV = m:GetAttribute("Strike")
		if strikeV ~= a.mothStrikeV then
			a.mothStrikeV = strikeV
			a.mothStrikeT = if a.mothSeen then now else -99
			a.mothSeen = true
		end
		local se = now - (a.mothStrikeT or -99)
		local snap = if se < 0.12 then se / 0.12 elseif se < 0.6 then 1 - (se - 0.12) / 0.48 else 0
		snap = math.clamp(snap, 0, 1)
		local tremble = if st == "dazzled" then 0.04 * math.sin(t * 41) else 0
		for _, sd in SIDES do
			local side = sd[1]
			local fore = bias + amp * math.sin(ph) - 1.3 * snap + tremble
			local hind = bias * 0.85 + amp * 0.8 * math.sin(ph - 0.55) - 1.0 * snap + tremble * 0.7
			setPose(a, "WingF" .. sd[2], Ang(0.06 * math.sin(ph + 0.4), -side * sweep, side * fore))
			if not dusk then
				setPose(a, "WingH" .. sd[2], Ang(-0.05 * math.sin(ph), -side * sweep * 1.2, side * hind))
			end
		end
		-- the body rides the beat: it lifts a little on each downstroke, pitches nose-down in the dive, sways
		local lift = (if dusk then 0.12 else 0.45) * math.sin(ph + math.pi) * amp
		local pitch = -0.45 * math.max(0, sweep) + 0.1 * snap + 0.05 * math.sin(t * 0.9)
		bodyPose(a, root, CFrame.new(0, lift * sc, 0) * Ang(pitch + hurt * 0.15, 0.06 * math.sin(t * 0.6), 0.05 * math.sin(t * 0.8) + hs * hurt * 0.1))
		local dustE = root:FindFirstChild("Scales") :: ParticleEmitter?
		if dustE then
			dustE.Rate = if st == "eclipse" then 2 elseif st == "dazzled" then 40 else 14
		end
		return true
	elseif name == "Shardveil" then
		-- a glass dancer drifting on the air: a slow figure-of-eight sway, the shard skirt trailing a beat behind,
		-- arms floating in a dance, the hagoromo rippling, the broken halo turning. Casting, it raises both arms
		-- and the halo spins up; dazed (burned by the beam) it reels back with its arms thrown wide; slipping into
		-- a statue it folds small and fades. Every amplitude glides toward its state's value (no popped frames).
		local _, dt = groundSpeed(a, m, now)
		local st = m:GetAttribute("Veil") or "drift"
		local want = ({
			drift = { 1.0, 0.0, 0.0, 0.0 },
			seek = { 1.6, 0.0, 0.0, 0.6 },
			cast = { 0.6, 1.0, 0.0, 0.0 },
			dazed = { 0.4, 0.0, 1.0, 0.0 },
			possess = { 0.3, 0.0, 0.0, 1.0 },
		})[st] or { 1, 0, 0, 0 }
		local g = a.veilAmp or table.clone(want)
		a.veilAmp = g
		local k = 1 - math.exp(-dt * 5)
		for i = 1, 4 do
			g[i] += (want[i] - g[i]) * k
		end
		local tempo, cast, daze, fold = g[1], g[2], g[3], g[4]
		a.veilPh = ((a.veilPh or a.phase) + dt * (1.1 + 0.6 * tempo)) % (2 * math.pi * 20)
		a.haloPh = ((a.haloPh or 0) + dt * (0.6 + 5 * cast + 2 * daze)) % (2 * math.pi)
		local ph = a.veilPh
		setPose(a, "Body", Ang(0.06 * math.sin(ph * 0.5) - 0.25 * daze + 0.15 * fold, 0.12 * math.sin(ph * 0.5 + 0.4), 0.08 * math.sin(ph) + hs * hurt * 0.25))
		setPose(a, "Head", Ang(0.08 * math.sin(ph * 0.7 + 1) - 0.25 * cast + 0.35 * daze + hurt * 0.5, 0.25 * math.sin(ph * 0.35), 0.1 * math.sin(ph * 0.5 + 2) + hs * hurt * 0.3))
		setPose(a, "Halo", Ang(0, 0, a.haloPh) * CFrame.new(0, 0, 0))
		for _, s in SIDES do
			local side = s[1]
			local f = ph + side * 1.2
			setPose(a, "Arm" .. s[2], Ang(0.25 * math.sin(f) + 0.3 + 2.2 * cast - 0.4 * daze + 0.6 * fold + hurt * 0.4, side * (0.2 * math.sin(f * 0.5) - 0.9 * daze), side * (0.35 + 0.25 * math.sin(f + 0.6) + 0.5 * cast + 1.1 * daze - 0.4 * fold)))
		end
		setPose(a, "Ribbon", Ang(0.18 * math.sin(ph * 0.8 - 1.0) - 0.3 * daze, 0.12 * math.sin(ph * 0.6), 0.1 * math.sin(ph * 0.9 - 2)))
		bodyPose(a, root, CFrame.new(0, (0.18 * math.sin(t * 1.3) - 0.35 * fold) * sc, 0) * Ang(0, 0, 0.04 * math.sin(t * 0.8)))
		-- folded into a statue it fades; the rest of the time it's solid glass
		local fade = 0.85 * fold
		if math.abs((a.veilFade or 0) - fade) > 0.02 then
			a.veilFade = fade
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") and d.Name:sub(1, 5) == "Dress" then
					d.LocalTransparencyModifier = fade
				end
			end
		end
		return true
	end
	return false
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
	if animateMoonveil(m, a, now, t, wind, sp, striking, hurt, hs) then
		return
	end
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
-- Moonveil's beasts each glow their own colour: rose, moss, camellia red, tide blue, amethyst
local MOON_COL = {
	Petalwolf = Color3.fromRGB(255, 132, 178),
	Rootwarden = Color3.fromRGB(150, 214, 96),
	CamelliaMantis = Color3.fromRGB(255, 70, 92),
	Tidepin = Color3.fromRGB(70, 220, 230),
	Shardbat = Color3.fromRGB(186, 120, 255),
	Hollowmask = Color3.fromRGB(120, 226, 255),
	MoonDrake = Color3.fromRGB(170, 205, 255),
}
local mobRocks = setmetatable({}, { __mode = "k" })

local function windupFx(m: Model, dur: number)
	local root = m.PrimaryPart
	if not root then
		return
	end
	local scale = m:GetScale()
	alert(m, dur)
	local moon = MOON_COL[m.Name]
	if moon then
		-- its colour gathers on its body and drips off as sparks through the wind-up
		brighten(m, 3, dur)
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < dur and root.Parent do
				local _, size = m:GetBoundingBox()
				sparksAt(root.Position + fxRng:NextUnitVector() * size.Magnitude * 0.18, moon, 2)
				task.wait(0.09)
			end
		end)
		if m.Name == "Rootwarden" then
			leaves(root.Position + Vector3.new(0, 4 * scale, 0), 10, 2.2 * scale)
		elseif m.Name == "Petalwolf" then
			local g = groundBelow(root.Position)
			if g then
				burstAt(g + Vector3.new(0, 0.4, 0), Color3.fromRGB(150, 128, 110), 5, 0.9 * scale)
			end
			-- petals on the ground in front of it are dragged in toward its paws as its legs load
			local cf = root.CFrame
			for i = 1, 9 do
				local ang = (i / 9 - 0.5) * 2.2
				local from = cf.Position + (cf.LookVector * math.cos(ang) + cf.RightVector * math.sin(ang)) * fxRng:NextNumber(3.5, 6) * scale
				local paw = (cf * CFrame.new((if i % 2 == 0 then 0.8 else -0.8) * scale, 0, -1.6 * scale)).Position
				local a0 = groundBelow(from + Vector3.new(0, 3, 0))
				local a1 = groundBelow(paw + Vector3.new(0, 3, 0))
				if a0 and a1 then
					local petal = fxPart({
						Material = Enum.Material.SmoothPlastic,
						Color = Color3.fromRGB(255, 150, 190):Lerp(Color3.fromRGB(255, 220, 236), fxRng:NextNumber()),
						Transparency = 0.1,
						Size = Vector3.new(0.4, 0.05, 0.28) * scale,
						CFrame = CFrame.new(a0 + Vector3.new(0, 0.08, 0)) * Ang(0, fxRng:NextNumber(0, 6), 0),
					})
					TweenService:Create(petal, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(a1 + Vector3.new(0, 0.08, 0)) * Ang(0, fxRng:NextNumber(0, 6), 0) }):Play()
					playLater(petal, TweenInfo.new(0.3), { Transparency = 1 }, dur)
					Debris:AddItem(petal, dur + 0.35)
				end
			end
		end
		return
	end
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
	local moon = MOON_COL[m.Name]
	if moon then
		animOf(m).strikeMove = move
		local g = groundBelow(root.Position) or at
		if m.Name == "MoonDrake" and move == "starfall" then
			-- a star called down out of the sky onto the marked circle
			if not AbilityFx.shardFall(at, 8, moon) then
				sparksAt(at, moon, 20)
			end
			AbilityFx.scorch(at, 8, Color3.fromRGB(236, 244, 255), moon)
			return
		end
		if dir and radius then
			if move == "breath" then
				-- moonfire rolls out along the cone from its jaws: the ground cracks with light, sparks stream
				AbilityFx.quake(g, dir, radius, angle or 28, moon)
				local mouth = (root.CFrame * CFrame.new(0, 2.5 * scale, -3.7 * scale)).Position
				AbilityFx.blow(mouth, moon, 0.9 * scale)
				for i = 1, 5 do
					task.delay(i * 0.08, function()
						sparksAt(g + dir * radius * i / 6 + Vector3.new(0, 1, 0), moon, 10)
					end)
				end
			elseif move == "roots" then
				-- roots split the ground along the line, front to back, throwing up earth and moss
				AbilityFx.quake(g, dir, radius, angle or 34, moon)
				flingDebris(g + dir * 3, 6, Color3.fromRGB(86, 70, 48), 18, 0.9)
				leaves(g + dir * radius * 0.5 + Vector3.new(0, 2, 0), 8, 3)
			else
				AbilityFx.claw(g, dir, radius, moon)
				if move == "pounce" then
					-- dust kicked up along the line it springs down
					for i = 1, 4 do
						local p = groundBelow(g + dir * radius * i / 5)
						if p then
							burstAt(p + Vector3.new(0, 0.4, 0), Color3.fromRGB(176, 160, 140), 4, 0.9)
						end
					end
				elseif move == "sting" then
					sparksAt(g + dir * radius * 0.85 + Vector3.new(0, 0.6, 0), moon, 16)
				end
			end
		elseif move == "bolt" then
			local mouth = (root.CFrame * CFrame.new(0, 0.3 * scale, -1.4 * scale)).Position
			sparksAt(mouth, moon, 10)
			AbilityFx.blow(mouth, moon, 0.5 * scale)
		elseif move == nil then
			sparksAt(at, moon, 10)
		end
		return
	end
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
	return MOON_COL[m.Name] or (if m.Name == "Stormhorn" then EMBER elseif m.Name == "Mistling" then VIOLET else GALE)
end
-- a monster kind's colour, for shots and lobs (the shot only knows the kind)
local function kindColor(kind: string?): Color3
	return (kind and MOON_COL[kind]) or (if kind == "Stormhorn" then EMBER else VIOLET)
end
-- What the world does as a Moonveil beast gathers itself, at the real reach (g = ground under it,
-- dir = the committed direction, radius/angle = the server's fan): the Rootwarden's dust lifts where
-- the blow will land, the Shardbat's shadow slides to where it will dive. (The Petalwolf's petals are
-- in windupFx, the Tidepin's tightening ripples are its reach pulses.)
local function physicalTell(m: Model, g: Vector3, dir: Vector3, radius: number, angle: number, dur: number)
	local root = m.PrimaryPart
	if not root or typeof(g) ~= "Vector3" or typeof(dir) ~= "Vector3" then
		return
	end
	local d = Vector3.new(dir.X, 0, dir.Z)
	d = if d.Magnitude > 0.01 then d.Unit else Vector3.zAxis
	local right = Vector3.new(-d.Z, 0, d.X)
	if m.Name == "Rootwarden" then
		-- dust stirs where the blow will land: across the arc for the sweep, down the line for roots
		local narrow = angle < 60
		local spots = {}
		for i = 1, 5 do
			local u = (i - 3) / 2
			local p = if narrow
				then g + d * radius * (0.3 + 0.17 * (i - 1))
				else g + (d * math.cos(u * math.rad(angle) * 0.4) + right * math.sin(u * math.rad(angle) * 0.4)) * radius * 0.75
			table.insert(spots, p)
		end
		task.spawn(function()
			for pass = 1, 3 do
				for _, p in spots do
					local gp = groundBelow(p + Vector3.new(0, 4, 0))
					if gp then
						burstAt(gp + Vector3.new(0, 0.3, 0), Color3.fromRGB(150, 132, 104), 2 + pass, 0.5 + 0.15 * pass)
					end
				end
				task.wait(dur / 3.2)
			end
		end)
	elseif m.Name == "Shardbat" then
		-- its shadow slides from beneath it to where it will drop, growing as it comes
		local under = groundBelow(root.Position) or g
		AbilityFx.movingShadow(under, g + d * radius * 0.55, 1.2, radius * 0.45, dur)
	end
end

-- Sanctum monsters draw their own designs (tools/telegraph/teledesign.py) instead of the island's fan
local Telegraphs = require(script.Parent.Telegraphs)
local TELE_FAN = { Hollowmask = "Ink", Shardveil = "Glass", KoiWraith = "Ripple", Duskmoth = "Wing" }

local function tellFx(m: Model, move: string, dur: number, a, b, c, d)
	if typeof(m) ~= "Instance" then
		return
	end
	local col = colorOf(m)
	local an = animOf(m)
	an.tell, an.tellAngle = move, if move == "fan" then d else nil
	if move == "fan" and TELE_FAN[m.Name] and Telegraphs.play(TELE_FAN[m.Name], a, b, c, dur) then
		-- a Sanctum monster with its own warning shape (Telegraphs.luau); its body still winds up (animOf tell)
		return
	end
	if move == "fan" then
		local moon = MOON_COL[m.Name] ~= nil
		-- Moonveil's beasts warn with their bodies first (see animateMoonveil and physicalTell); the
		-- ground shows only the exact reach, unless the player chose clear warnings
		local drawn = moon and AbilityFx.warnings() ~= "clear" and AbilityFx.reach(a, b, c, d, dur, col, m.Name == "Tidepin")
		if not drawn and not AbilityFx.fan(a, b, c, d, dur, col) then
			telegraph(a + b * c * 0.5, c * 0.5, dur, col)
		end
		if moon then
			physicalTell(m, a, b, c, d, dur)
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
	-- after MobSmooth's glide (Camera - 2) in the same frame, before the camera: the body pose sits on the
	-- smoothed position and the legs stride from its smoothed speed (task 013 leg glitch: on Stepped, MobSmooth
	-- overwrote the bob before every render and read it back as a server snapshot)
	RunService:BindToRenderStep("MobFx", Enum.RenderPriority.Camera.Value - 1, stepAll)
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
MobFx.colorOf = colorOf
MobFx.kindColor = kindColor

return MobFx
