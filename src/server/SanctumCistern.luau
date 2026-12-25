-- SanctumCistern (server): the Tidewheel Cistern, the Moonwell Sanctum's third room (tools/blender/room_cistern.py).
--
-- A stepwell round a deep glowing basin. The only way on is the moon gate in the jali screen across the water, and
-- the only road there is lotus pads. Three tide wheels stand at the basin's edges, one for each band of the basin
-- (south, middle, north); every quarter turn of a wheel sinks its band's pads and raises them in another pattern.
-- A band's pattern enters on one lane and leaves on another, so the road only reaches the gate when all three line
-- up (worked out from the gate back to the shore, Genshin-shrine style). Anyone who falls in is carried back to the
-- south terrace by the tide, a little bruised; a pad sinking under your feet when a friend turns its wheel counts.
--
-- Koi Wraiths hunt the basin meanwhile. Under the water no blade reaches them. One rises under whoever stands by
-- the water (a ring of light marks where it will land), leaps in an arc and strikes, knocking them back; landing
-- on stone or a pad it lies stranded for a moment, and that is the time to cut it down.
--
-- The puzzle tables match room_cistern.py's BANDS / SOLUTION / LANES.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
local Combat = require(script.Parent.Combat)

local C = {}

C.WATER = -7.2
C.LOW = -6.0
C.BASIN = { x0 = -23, x1 = 23, a0 = 16, a1 = 60 }
C.LANES = { -15, -5, 5, 15 }
C.GATE_LANE = 3 -- (1-based) x = 5
-- for each band (south to north), the wheel's quarter turn (0..3) -> { lane in, lane out } (0-based lanes)
C.BANDS = {
	{ { 0, 1 }, { 1, 2 }, { 2, 3 }, { 3, 2 } },
	{ { 2, 2 }, { 3, 1 }, { 0, 0 }, { 2, 3 } },
	{ { 0, 0 }, { 1, 0 }, { 3, 3 }, { 1, 2 } },
}
C.SOLUTION = { 2, 1, 3 }
C.WHEEL_NAMES = { "Lotus Tidewheel", "Koi Tidewheel", "Crescent Tidewheel" }
C.PHASES = { "New Moon", "Crescent", "Half Moon", "Full Moon" }
C.PAD_UP = -6.55 -- top of a raised pad
C.PAD_DOWN = -9.8 -- top of a sunken one (under the water)
C.PAD_R = 1.7
C.PADS = 5 -- pads per band: a lane change of two lanes is still a short hop (gap about 2.4 studs)
C.TURN_TIME = 1.1
C.KOI = 3 -- koi in the basin at once (one more for every two players past the first)
C.KOI_RESPAWN = 7
C.KOI_GAP = 4.5 -- seconds after a leap before any koi may leap at the same player again
C.FALL_DAMAGE = 0.08 -- of max health, when the tide carries you back

local TEAL = Color3.fromRGB(110, 255, 220)

local sanctum: Folder
local folder: Folder
local pads: { { part: BasePart, band: number, positions: { [number]: boolean } } } = {}
local cranks: { BasePart } = {}
local gate: BasePart
local zone: any
local z0 = 0
local s: any = nil -- this run's Cistern state

local function at(x: number, y: number, along: number): Vector3
	return L.at(x, y, z0 + along)
end

local function man(): any
	local m = ReplicatedStorage.Nimbara.Meshes:FindFirstChild("SetCistern")
	return m and require(m :: ModuleScript)
end

local function anchor(name: string, fallback: Vector3): Vector3
	local m = man()
	local a = m and m.anchors[name]
	return if a then L.at(0, 0, z0) + a else fallback
end

-- every spot a pad can rise in: one part per spot, raised when its band's wheel is in a position that uses it
local function buildPads()
	local spots = {}
	local bandLen = (C.BASIN.a1 - C.BASIN.a0) / 3
	for b, tbl in C.BANDS do
		for p, lanes in tbl do
			local li, lo = C.LANES[lanes[1] + 1], C.LANES[lanes[2] + 1]
			for j = 0, C.PADS - 1 do
				local x = li + (lo - li) * j / (C.PADS - 1)
				local along = C.BASIN.a0 + bandLen * (b - 1) + bandLen * (j + 0.5) / C.PADS
				local key = string.format("%d:%.2f:%.2f", b, x, along)
				local sp = spots[key]
				if not sp then
					sp = { band = b, x = x, along = along, positions = {} }
					spots[key] = sp
				end
				sp.positions[p - 1] = true
			end
		end
	end
	local keys = {}
	for k in spots do
		table.insert(keys, k)
	end
	table.sort(keys)
	for i, k in keys do
		local sp = spots[k]
		local part = Instance.new("Part")
		part.Name = "Pad" .. i
		part.Shape = Enum.PartType.Cylinder
		part.Anchored = true
		part.CanCollide = true
		part.CanTouch = false
		part.Transparency = 1
		part.Size = Vector3.new(0.5, C.PAD_R * 2, C.PAD_R * 2)
		part.CFrame = CFrame.new(at(sp.x, C.PAD_DOWN - 0.25, sp.along)) * CFrame.Angles(0, 0, math.pi / 2)
		part:SetAttribute("Up", false)
		part:SetAttribute("Variant", if i % 3 == 0 then "A" else "B")
		part:SetAttribute("Yaw", (i * 137) % 360)
		CollectionService:AddTag(part, "CisternPad")
		part.Parent = folder
		table.insert(pads, { part = part, band = sp.band, positions = sp.positions })
	end
end

local function setPad(pd, up: boolean, instant: boolean?)
	local part = pd.part
	if part:GetAttribute("Up") == up and not instant then
		return
	end
	part:SetAttribute("Up", up)
	local y = (if up then C.PAD_UP else C.PAD_DOWN) - 0.25
	local p = part.Position
	local goal = CFrame.new(Vector3.new(p.X, L.ORIGIN.Y + y, p.Z)) * CFrame.Angles(0, 0, math.pi / 2)
	if instant then
		part.CFrame = goal
	else
		-- sinking is quicker than rising: the pad drops out from under you, a new one rises gently
		TweenService:Create(part, TweenInfo.new(if up then 0.9 else 0.45, Enum.EasingStyle.Sine, if up then Enum.EasingDirection.Out else Enum.EasingDirection.In), { CFrame = goal }):Play()
	end
end

local function applyWheels(instant: boolean?)
	local pos = if s then s.pos else { 0, 0, 0 }
	for _, pd in pads do
		setPad(pd, pd.positions[pos[pd.band]] == true, instant)
	end
	for i = 1, 3 do
		sanctum:SetAttribute("Tidewheel" .. i, pos[i])
	end
end

local function solvedNow(): boolean
	for i = 1, 3 do
		if s.pos[i] ~= C.SOLUTION[i] then
			return false
		end
	end
	return true
end

function C.goal(): string
	if not s then
		return ""
	end
	if s.solved then
		return "The moon gate is open. Climb the stair north."
	end
	local parts = {}
	for i = 1, 3 do
		table.insert(parts, C.PHASES[s.pos[i] + 1])
	end
	return "Turn the tidewheels until the lotus road reaches the moon gate. Wheels: " .. table.concat(parts, " / ")
end

---------------------------------------------------------------------------------------------------
-- Koi Wraiths: driven here through Combat's e.brain hook (Heartbeat), hit through Combat as usual
local function solidBelow(pos: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { sanctum }
	local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), params)
	if hit and hit.Position.Y > L.ORIGIN.Y + C.WATER + 0.3 then
		return hit.Position
	end
	return nil
end

-- the nearest point in the open water to `p`, `inset` studs in from the basin's edges
local function inWater(p: Vector3, inset: number): Vector3
	local o = L.ORIGIN
	local x = math.clamp(p.X - o.X, C.BASIN.x0 + inset, C.BASIN.x1 - inset)
	local a = math.clamp(p.Z - o.Z - z0, C.BASIN.a0 + inset, C.BASIN.a1 - inset)
	return at(x, C.WATER, a)
end

local function inRoom(p: Vector3): boolean
	local r = L.room("Cistern")
	local q = p - L.ORIGIN
	return q.X > r.x0 and q.X < r.x1 and q.Z > r.z0 and q.Z < r.z1 and q.Y > -20
end

local SWIM_DEPTH = 2.8
local RISE, LEAP, BEACH, BACK = 1.0, 0.85, 2.4, 0.7

local function koiTarget(e): (Player?, BasePart?)
	local best, bestRoot, bestD = nil, nil, e.aggro
	-- one koi at a time on any player: the others keep circling until it is back under the water
	local taken = {}
	for _, o in s.koi do
		local ok = o ~= e and o.koi and (o.koi.state == "rise" or o.koi.state == "leap")
		if ok and o.koi.target then
			taken[o.koi.target] = true
		end
	end
	for _, pl in s.party do
		if taken[pl] or (s.rest[pl] or 0) > os.clock() then
			continue
		end
		local c = pl.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and h and h.Health > 0 and inRoom(r.Position) then
			local feet = r.Position.Y - L.ORIGIN.Y - 3
			-- only whoever is down by the water: on a pad or the lower terrace (or in the air over the basin)
			if feet < C.LOW + 2.5 then
				local w = inWater(r.Position, 1.5)
				local d = ((w - r.Position) * Vector3.new(1, 0, 1)).Magnitude + ((e.pos - r.Position) * Vector3.new(1, 0, 1)).Magnitude * 0.3
				if d < bestD and ((w - r.Position) * Vector3.new(1, 0, 1)).Magnitude < 9 then
					best, bestRoot, bestD = pl, r, d
				end
			end
		end
	end
	return best, bestRoot
end

local function koiBrain(e, dt: number, _now: number)
	local k = e.koi
	local now = os.clock()
	local surface = L.ORIGIN.Y + C.WATER
	local pos, look = e.pos, k.look
	local roll = 0
	if k.state == "swim" then
		k.ang += dt * k.spin
		local goal = k.home + Vector3.new(math.cos(k.ang) * k.r, 0, math.sin(k.ang) * k.r)
		goal = Vector3.new(goal.X, surface - SWIM_DEPTH, goal.Z)
		local step = goal - pos
		pos = pos + step * (1 - math.exp(-dt * 2.5))
		if step.Magnitude > 0.05 then
			look = Vector3.new(step.X, 0, step.Z).Unit
		end
		if now >= k.next then
			local pl, r = koiTarget(e)
			if pl and r then
				k.target = pl
				k.from = inWater(r.Position, 1.6)
				-- it lands where its prey stands now, leading a step if they are moving
				local v = r.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
				local land = r.Position + v * 0.25
				local floor = solidBelow(land)
				k.to = if floor then floor else Vector3.new(land.X, surface, land.Z)
				k.state, k.t0 = "rise", now
				k.start = pos
				Combat.telegraphShape("Ripple", k.to, nil, 4.2, RISE + LEAP * 0.85)
				e.model:SetAttribute("Koi", "rise")
			else
				k.next = now + 1.0
			end
		end
	elseif k.state == "rise" then
		local t = math.clamp((now - k.t0) / RISE, 0, 1)
		local tt = t * t * (3 - 2 * t)
		local goal = Vector3.new(k.from.X, surface - 1.2, k.from.Z)
		pos = k.start:Lerp(goal, tt)
		local d = (k.to - k.from) * Vector3.new(1, 0, 1)
		if d.Magnitude > 0.1 then
			look = look:Lerp(d.Unit, 1 - math.exp(-dt * 8))
		end
		if t >= 1 then
			k.state, k.t0 = "leap", now
			k.start = pos
			e.model:SetAttribute("Koi", "leap")
		end
	elseif k.state == "leap" then
		local t = math.clamp((now - k.t0) / LEAP, 0, 1)
		local land = k.to + Vector3.new(0, 1.1 * e.scale, 0)
		pos = k.start:Lerp(land, t) + Vector3.new(0, math.sin(math.pi * t) * 8, 0)
		local vel = (land - k.start) + Vector3.new(0, math.cos(math.pi * t) * 8 * math.pi, 0)
		look = vel.Unit
		if t >= 1 then
			-- the strike: everyone in the ring is hit and thrown back from where it lands
			for _, pl in s.party do
				local c = pl.Character
				local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and ((r.Position - k.to) * Vector3.new(1, 0, 1)).Magnitude <= 4.4 and math.abs(r.Position.Y - k.to.Y) < 6 then
					Combat.hurtPlayer(pl, e.damage, k.to)
				end
			end
			-- whoever it leapt at gets a breather before the next koi may choose them (hit or dodged)
			if k.target then
				s.rest[k.target] = os.clock() + C.KOI_GAP
			end
			if solidBelow(k.to) then
				k.state, k.t0 = "beach", now
				k.restAt = land
				e.model:SetAttribute("Koi", "beach")
			else
				k.state, k.t0 = "dive", now
				k.start = pos
				e.model:SetAttribute("Koi", "dive")
			end
		end
	elseif k.state == "beach" then
		-- stranded: it flops on its side, small hops, and can be cut down
		local t = now - k.t0
		local hop = math.abs(math.sin(t * 7)) * 0.5 * math.max(0, 1 - t / BEACH)
		pos = k.restAt + Vector3.new(0, hop, 0)
		e.pos = pos -- knock-back from blows moves e.pos; the koi stays where it lies
		roll = math.rad(80) + math.sin(t * 7) * 0.25
		look = Vector3.new(look.X, 0, look.Z)
		look = if look.Magnitude > 0.05 then look.Unit else Vector3.zAxis
		if t >= BEACH then
			k.state, k.t0 = "back", now
			k.start = pos
			k.from = inWater(pos, 4.0)
			e.model:SetAttribute("Koi", "leap")
		end
	elseif k.state == "back" then
		local t = math.clamp((now - k.t0) / BACK, 0, 1)
		local goal = Vector3.new(k.from.X, surface - 1, k.from.Z)
		pos = k.start:Lerp(goal, t) + Vector3.new(0, math.sin(math.pi * t) * 4, 0)
		local vel = (goal - k.start) + Vector3.new(0, math.cos(math.pi * t) * 4 * math.pi, 0)
		look = vel.Unit
		if t >= 1 then
			k.state, k.t0 = "dive", now
			k.start = pos
			e.model:SetAttribute("Koi", "dive")
		end
	elseif k.state == "dive" then
		local t = math.clamp((now - k.t0) / 0.5, 0, 1)
		local goal = Vector3.new(pos.X, surface - SWIM_DEPTH, pos.Z)
		pos = k.start:Lerp(Vector3.new(k.start.X, surface - SWIM_DEPTH, k.start.Z), t)
		look = Vector3.new(look.X, 0, look.Z)
		look = if look.Magnitude > 0.05 then look.Unit else Vector3.zAxis
		if t >= 1 then
			pos = goal
			k.state = "swim"
			k.next = now + math.random() * 3 + 4
			e.model:SetAttribute("Koi", "swim")
		end
	end
	k.look = look
	e.pos = pos
	-- facing along its path: CFrame.lookAt with the path's slope, rolled onto its side when stranded
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local cf
	if look.Magnitude > 0.01 and flatLook.Magnitude > 0.01 then
		cf = CFrame.lookAt(pos, pos + look)
	else
		cf = CFrame.new(pos) * (e.root.CFrame - e.root.Position)
	end
	k.cf = if k.cf then k.cf:Lerp(cf * CFrame.Angles(0, 0, roll), 1 - math.exp(-dt * 14)) else cf
	e.root.CFrame = k.cf
end

local function koiGuard(e, _player)
	local st = e.koi and e.koi.state
	if st == "beach" or st == "leap" or st == "back" then
		return nil
	end
	return "deep"
end

local function spawnKoi(i: number)
	local homes = { at(-9, C.WATER, 24), at(10, C.WATER, 38), at(-2, C.WATER, 52), at(12, C.WATER, 26), at(-12, C.WATER, 46) }
	local home = homes[(i - 1) % #homes + 1]
	local spawnAt = home - Vector3.new(0, SWIM_DEPTH, 0)
	local e = Combat.spawnEnemy("KoiWraith", spawnAt, home, { zone = zone })
	e.pos = spawnAt
	e.koi = {
		state = "swim",
		home = home,
		r = 3 + math.random() * 3,
		ang = math.random() * math.pi * 2,
		spin = (if math.random() < 0.5 then -1 else 1) * (0.5 + math.random() * 0.3),
		next = os.clock() + 2 + i * 1.3,
		look = Vector3.zAxis,
	}
	e.model:SetAttribute("Koi", "swim")
	e.brain = koiBrain
	e.guard = koiGuard
	return e
end

---------------------------------------------------------------------------------------------------
function C.init(sanctumFolder: Folder, propsFolder: Folder)
	sanctum = sanctumFolder
	z0 = L.room("Cistern").z0
	folder = Instance.new("Folder")
	folder.Name = "Cistern"
	folder.Parent = propsFolder
	buildPads()
	for i = 1, 3 do
		local cp = anchor("Crank" .. i, at(if i == 2 then 25.7 else -25.7, C.LOW, ({ 23.3, 38, 52.7 })[i]))
		local p = Instance.new("Part")
		p.Name = "Crank" .. i
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.new(1, 1, 1)
		p.Position = cp + Vector3.new(0, 1.3, 0)
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "CrankPrompt"
		pr.ActionText = "Turn"
		pr.ObjectText = C.WHEEL_NAMES[i]
		pr.HoldDuration = 0.45
		pr.MaxActivationDistance = 8
		pr.RequiresLineOfSight = false
		pr.Enabled = false
		pr.Parent = p
		p.Parent = folder
		cranks[i] = p
	end
	local g = anchor("Gate", at(5, C.LOW + 2.8, 60.35))
	gate = Instance.new("Part")
	gate.Name = "MoonGateSeal"
	gate.Anchored = true
	gate.CanTouch = false
	gate.Material = Enum.Material.Neon
	gate.Color = TEAL
	gate.Transparency = 0.5
	gate.CastShadow = false
	gate.Size = Vector3.new(4.6, 5.6, 0.3)
	gate.CFrame = CFrame.new(g)
	gate.Parent = folder
	zone = { center = at(0, C.WATER, 38), radius = 40, leash = 80, arena = true, rect = L.rect("Cistern", 1.5) }
	Combat.Zones.SanctumCistern = zone
	C.reset()
end

C.cranks = cranks

function C.reset()
	if zone then
		Combat.clearZone(zone)
	end
	s = nil
	for _, c in cranks do
		(c:FindFirstChild("CrankPrompt") :: ProximityPrompt).Enabled = false
	end
	if gate then
		gate.CanCollide = true
		gate.Transparency = 0.5
	end
	applyWheels(true)
end

-- the party has walked into the Cistern
function C.begin(party: { Player })
	s = { party = party, pos = { 0, 0, 0 }, solved = false, koi = {}, respawnAt = {}, turning = {}, rest = {} }
	for _, c in cranks do
		(c:FindFirstChild("CrankPrompt") :: ProximityPrompt).Enabled = true
	end
	applyWheels(true)
	local n = C.KOI + math.floor((#party - 1) / 2)
	for i = 1, n do
		s.koi[i] = spawnKoi(i)
	end
end

function C.active(): boolean
	return s ~= nil and not s.solved
end

-- a player turns wheel i one quarter; returns true when that solves the room
function C.turn(i: number, _pl: Player): boolean
	if not s or s.solved or s.turning[i] then
		return false
	end
	s.turning[i] = true
	s.pos[i] = (s.pos[i] + 1) % 4
	s.turns = (s.turns or 0) + 1
	sanctum:SetAttribute("Tidewheel" .. i, s.pos[i])
	-- the pads follow as the wheel finishes its turn
	task.delay(C.TURN_TIME * 0.6, function()
		if s then
			applyWheels(false)
		end
	end)
	task.delay(C.TURN_TIME, function()
		if s then
			s.turning[i] = nil
		end
	end)
	if solvedNow() then
		s.solved = true
		task.delay(C.TURN_TIME, function()
			if gate then
				gate.CanCollide = false
				TweenService:Create(gate, TweenInfo.new(1.6, Enum.EasingStyle.Sine), { Transparency = 1 }):Play()
			end
		end)
		for _, c in cranks do
			(c:FindFirstChild("CrankPrompt") :: ProximityPrompt).Enabled = false
		end
		task.delay(2.5, function()
			if zone then
				Combat.clearZone(zone)
			end
		end)
		return true
	end
	return false
end

-- every quarter second during the run while the party is in or past the Cistern: the tide and the koi
function C.tick(dt: number, notify: (Player, string) -> ())
	if not s then
		return
	end
	local surface = L.ORIGIN.Y + C.WATER
	for _, pl in s.party do
		local c = pl.Character
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if r and h and h.Health > 0 and inRoom(r.Position) and r.Position.Y < surface - 0.6 then
			-- in the water: the tide carries them back to the south terrace
			local back = at(math.clamp(r.Position.X - L.ORIGIN.X, -20, 20), C.LOW + 3, 13.5)
			c:PivotTo(CFrame.new(back, back + Vector3.new(0, 0, 1)))
			r.AssemblyLinearVelocity = Vector3.zero
			h:TakeDamage(h.MaxHealth * C.FALL_DAMAGE)
			s.falls = (s.falls or 0) + 1
			notify(pl, "The tide carries you back to the shore.")
		end
	end
	if s.solved then
		return
	end
	for i, e in s.koi do
		if not Combat.isAlive(e) then
			if not s.respawnAt[i] then
				s.respawnAt[i] = os.clock() + C.KOI_RESPAWN
			elseif os.clock() >= s.respawnAt[i] then
				s.respawnAt[i] = nil
				s.koi[i] = spawnKoi(i)
			end
		end
	end
end

function C.stats()
	return s and { pos = table.clone(s.pos), solved = s.solved, turns = s.turns or 0, falls = s.falls or 0, koi = #s.koi }
end

-- dev: put the wheels straight to a position (tests)
function C.devSet(p1: number, p2: number, p3: number)
	if s then
		s.pos = { p1, p2, p3 }
		applyWheels(true)
	end
end

return C
