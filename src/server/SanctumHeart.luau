-- SanctumHeart: the Moonwell Heart, the Moonwell Sanctum's last room, and its boss Nocturne, the Moon Moth
-- (tools/blender/mob_nocturne.py; DUNGEON.md). A great luna moth that has drunk the moonwell's light.
--
-- One idea carries the fight: a moth cannot resist a flame. Four Moonfire braziers stand round the chamber. Light
-- one and Nocturne breaks off whatever it is doing, flutters to the flame and is dazzled: grounded, wings spread,
-- taking far more damage for a few seconds. Each brazier then burns out and needs time to cool. Learning when to
-- spend a brazier is the skill of the fight (SkyBlock floor bosses' "use the room" mechanics; Genshin weekly
-- bosses' break windows).
--
-- Three phases, each with marks of its own (tools/telegraph/teledesign.py, the Nocturne designs):
--   I   Moonlit Dance (100-66%): it hovers round the well.
--         Moonscale Rain  circles of falling wing-scales on each of you and around (Dust)      - keep moving
--         Wing Gust       a wingbeat cone that hurts and throws you back (Gust)               - step out of the cone
--         Lunar Dive      a feathered lane, then it dives down it (Dive)                      - step sideways
--   II  Eclipse (at 66%): it rises into the oculus and swallows the light. The chamber goes dark; pools of
--         moonlight (Sanctuary) open and move every few seconds - outside them the dark burns. A lit brazier makes
--         its own safe light (but the moth will not come to it now). Its Duskmoth brood swarms down. It ends after
--         a while, and the moth sinks, exhausted, open to blows.
--   III Full Moon (under 33%): it lands on the moonwell, wings wide.
--         Halo Wave       rings roll out from the well (Nova)                                  - jump them
--         Crescent Beams  two beams of moonlight sweep round it (Crescent)                     - run with them
--         and the scale rain keeps falling. Under 12% it enrages: faster, doubled waves.
--
-- The client side: NocturneFx (client) draws the beams, the braziers' fire, the eclipse dark and the moth's light;
-- MobFx flaps the wings from the "Moth" attribute; the boss bar reads workspace.Sanctum.Boss.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local L = require(Nimbara.SanctumLayout)
local Combat = require(script.Parent.Combat)

local H = {}

H.ECLIPSE_AT = 0.66
H.FULLMOON_AT = 0.33
H.ENRAGE = 0.12
H.ECLIPSE_TIME = 26
H.DAZZLE_TIME = 7
H.DAZZLE_VULN = 1.75
H.BRAZIER_COOL = 22
H.CENTRE = Vector2.new(0, 56) -- the well, in the room frame (x, along)
H.HOVER = 13 -- flying height over the floor
H.BRAZIERS = { Vector2.new(-38, 20), Vector2.new(38, 20), Vector2.new(38, 92), Vector2.new(-38, 92) }
H.BRAZIER_NAMES = { "south-west brazier", "south-east brazier", "north-east brazier", "north-west brazier" }

local folder: Folder? = nil
local bossRef: ObjectValue? = nil
local z0 = 0
local zone = nil
local braziers: { BasePart } = {}
local s = nil

H.say = function(_text: string) end

local function at(x: number, y: number, along: number): Vector3
	return L.at(x, y, z0 + along)
end

local function local2(p: Vector3): Vector2
	local o = L.at(0, 0, z0)
	return Vector2.new(p.X - o.X, p.Z - o.Z)
end

local function floorY(): number
	return L.ORIGIN.Y
end

local function flat(v: Vector3): Vector3
	local f = v * Vector3.new(1, 0, 1)
	return if f.Magnitude > 0.01 then f.Unit else Vector3.zAxis
end

local function centre(y: number?): Vector3
	return at(H.CENTRE.X, y or 0, H.CENTRE.Y)
end

local function partyAlive(): { { pl: Player, root: BasePart, hum: Humanoid } }
	local out = {}
	if not s then
		return out
	end
	for _, pl in s.party do
		local c = pl.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and h and h.Health > 0 then
			local q = local2(r.Position)
			if q.X > -58 and q.X < 58 and q.Y > -2 and q.Y < 114 then
				table.insert(out, { pl = pl, root = r, hum = h })
			end
		end
	end
	return out
end

local function nearest(p: Vector3)
	local best, bd = nil, math.huge
	for _, it in partyAlive() do
		local d = ((it.root.Position - p) * Vector3.new(1, 0, 1)).Magnitude
		if d < bd then
			best, bd = it, d
		end
	end
	return best, bd
end

local function randomTarget()
	local list = partyAlive()
	return if #list > 0 then list[math.random(1, #list)] else nil
end

-- keep a point inside the chamber
local function clampXZ(p: Vector3, y: number): Vector3
	local q = local2(p)
	q = Vector2.new(math.clamp(q.X, -48, 48), math.clamp(q.Y, 8, 104))
	local v = at(q.X, 0, q.Y)
	return Vector3.new(v.X, y, v.Z) -- y is a world height
end

local function setState(e, st: string)
	s.state = st
	s.t0 = os.clock()
	e.model:SetAttribute("Moth", st)
end

local function hurtIf(test: (BasePart) -> boolean, dmg: number, from: Vector3)
	for _, it in partyAlive() do
		if test(it.root) then
			Combat.hurtPlayer(it.pl, dmg, from)
		end
	end
end

local function pace(): number
	return if s and s.enraged then 0.72 else 1
end

-- how high a player's feet are off the floor (0 standing): waves are jumped
local function airborne(it): number
	local stand = it.hum.HipHeight + it.root.Size.Y / 2
	return it.root.Position.Y - floorY() - stand
end

---------------------------------------------------------------------------------------------------
-- the braziers

local function brazierLit(i: number): boolean
	return folder ~= nil and folder:GetAttribute("Brazier" .. i) == "lit"
end

local function setBrazier(i: number, st: string)
	if folder then
		folder:SetAttribute("Brazier" .. i, st)
	end
	local pr = braziers[i] and braziers[i]:FindFirstChild("LightPrompt") :: ProximityPrompt?
	if pr then
		pr.Enabled = s ~= nil and st == "ready"
	end
end

local function resetBraziers()
	for i = 1, #H.BRAZIERS do
		setBrazier(i, "ready")
	end
end

function H.light(i: number, pl: Player): boolean
	if not s or not folder or folder:GetAttribute("Brazier" .. i) ~= "ready" then
		return false
	end
	setBrazier(i, "lit")
	folder:SetAttribute("Brazier" .. i .. "At", workspace:GetServerTimeNow())
	s.brazierEnd[i] = os.clock() + H.DAZZLE_TIME + 2.5
	local e = s.e
	local st = s.state
	-- the moth comes to the flame, unless it is busy swallowing the moon or already caught
	if st ~= "eclipse" and st ~= "rise" and st ~= "lured" and st ~= "dazzled" and st ~= "intro" and st ~= "exhausted" then
		s.lureTo = i
		s.lureFrom = e.pos
		setState(e, "lured")
		H.say(string.format("%s lights the %s. Nocturne turns toward the flame...", pl.DisplayName, H.BRAZIER_NAMES[i]))
	elseif st == "eclipse" then
		H.say(string.format("%s lights the %s - a pool of firelight holds back the dark.", pl.DisplayName, H.BRAZIER_NAMES[i]))
	else
		H.say(string.format("%s lights the %s.", pl.DisplayName, H.BRAZIER_NAMES[i]))
	end
	return true
end

local function tickBraziers(now: number)
	for i = 1, #H.BRAZIERS do
		local st = folder and folder:GetAttribute("Brazier" .. i)
		if st == "lit" and now >= (s.brazierEnd[i] or 0) then
			setBrazier(i, "cooling")
			s.brazierReady[i] = now + H.BRAZIER_COOL
		elseif st == "cooling" and now >= (s.brazierReady[i] or 0) then
			setBrazier(i, "ready")
		end
	end
end

---------------------------------------------------------------------------------------------------
-- pending blows (circles that land later, waves that roll, beams that sweep)

local function addFall(spot: Vector3, r: number, t: number, dmg: number)
	table.insert(s.falls, { at = spot, r = r, t = t, dmg = dmg })
end

local function scaleRain(e, now: number, count: number)
	-- one circle under each of you, the rest scattered round the chamber, landing in a quick ripple
	local list = partyAlive()
	local P = pace()
	local n = 0
	for _, it in list do
		local spot = Vector3.new(it.root.Position.X, floorY(), it.root.Position.Z)
		local d = 1.35 * P + n * 0.12
		Combat.telegraphShape("Dust", spot, nil, 4.6, d)
		addFall(spot, 4.9, now + d, math.floor(e.damage * 0.75 + 0.5))
		n += 1
	end
	for _ = n + 1, count do
		local spot = at(math.random(-44, 44), 0, math.random(14, 100))
		local d = 1.35 * P + n * 0.12
		Combat.telegraphShape("Dust", spot, nil, 4.6, d)
		addFall(spot, 4.9, now + d, math.floor(e.damage * 0.75 + 0.5))
		n += 1
	end
end

local function startWave(now: number, delay: number)
	local dur = 3.6 * pace()
	local spot = centre()
	table.insert(s.waves, { t0 = now + delay, dur = dur, r0 = 3, r1 = 58, hit = {} })
	task.delay(delay, function()
		if s then
			Combat.telegraphWave("Nova", spot, 3, 58, dur)
		end
	end)
end

local function startBeams(e, now: number)
	local wind = 1.6 * pace()
	local a0 = math.random() * math.pi * 2
	local dir = if math.random() < 0.5 then 1 else -1
	local speed = dir * (if s.enraged then 0.78 else 0.58)
	local dur = 7.5
	s.beams = { t0 = now + wind, a0 = a0, speed = speed, dur = dur, hitAt = {} }
	local c = centre()
	for k = 0, 1 do
		local a = a0 + k * math.pi
		Combat.telegraphShape("Crescent", c, Vector3.new(math.sin(a), 0, math.cos(a)), 46, wind, { width = 3.4 })
	end
	if folder then
		-- NocturneFx draws the sweeping beams from these
		folder:SetAttribute("BeamStart", workspace:GetServerTimeNow() + wind)
		folder:SetAttribute("BeamA0", a0)
		folder:SetAttribute("BeamSpeed", speed)
		folder:SetAttribute("BeamDur", dur)
	end
	e.model:SetAttribute("Strike", now)
end

local function tickBlows(e, now: number)
	for _, f in s.falls do
		if not f.done and now >= f.t then
			f.done = true
			local c = f.at
			hurtIf(function(r)
				return ((r.Position - c) * Vector3.new(1, 0, 1)).Magnitude <= f.r
			end, f.dmg, c)
		end
	end
	if #s.falls > 40 then
		local keep = {}
		for _, f in s.falls do
			if not f.done then
				table.insert(keep, f)
			end
		end
		s.falls = keep
	end
	-- halo waves: the ring's radius grows; touching it on the ground hurts, once per wave
	local c = centre()
	local keepW = {}
	for _, w in s.waves do
		local k = (now - w.t0) / w.dur
		if k <= 1 then
			table.insert(keepW, w)
		end
		if k >= 0 and k <= 1 then
			local r = w.r0 + (w.r1 - w.r0) * k
			for _, it in partyAlive() do
				if not w.hit[it.pl] then
					local d = ((it.root.Position - c) * Vector3.new(1, 0, 1)).Magnitude
					if math.abs(d - r) < 1.7 and airborne(it) < 1.1 then
						w.hit[it.pl] = true
						Combat.hurtPlayer(it.pl, math.floor(e.damage * 0.95 + 0.5), c)
					end
				end
			end
		end
	end
	s.waves = keepW
	-- crescent beams: two lanes from the well, turning
	local b = s.beams
	if b then
		local el = now - b.t0
		if el > b.dur then
			s.beams = nil
		elseif el >= 0 then
			local ang = b.a0 + b.speed * el
			for k = 0, 1 do
				local a = ang + k * math.pi
				local dir = Vector3.new(math.sin(a), 0, math.cos(a))
				for _, it in partyAlive() do
					local rel = (it.root.Position - c) * Vector3.new(1, 0, 1)
					local along = rel:Dot(dir)
					local across = (rel - dir * along).Magnitude
					if along > 2 and along < 48 and across < 1.9 and now >= (b.hitAt[it.pl] or 0) then
						b.hitAt[it.pl] = now + 0.9
						Combat.hurtPlayer(it.pl, math.floor(e.damage * 0.8 + 0.5), c)
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- the eclipse

local POOL_EVERY = 6.5

local function placePools(now: number)
	-- three pools of moonlight, spread round the chamber; each shows for its stretch plus a short overlap
	local spots = {}
	local base = math.random() * math.pi * 2
	for k = 1, 3 do
		local a = base + k * math.pi * 2 / 3 + (math.random() - 0.5) * 0.6
		local r = 18 + math.random() * 18
		local p = centre() + Vector3.new(math.sin(a) * r, 0, math.cos(a) * r)
		p = clampXZ(p, floorY())
		table.insert(spots, p)
		Combat.telegraphShape("Sanctuary", p, nil, 6.5, POOL_EVERY + 1.2)
	end
	-- the old pools still count for the overlap
	s.oldPools = s.pools
	s.oldPoolsUntil = now + 1.2
	s.pools = spots
	s.nextPools = now + POOL_EVERY
end

local function inLight(p: Vector3, now: number): boolean
	local lists = { s.pools or {} }
	if s.oldPools and now < (s.oldPoolsUntil or 0) then
		table.insert(lists, s.oldPools)
	end
	for _, list in lists do
		for _, c in list do
			if ((p - c) * Vector3.new(1, 0, 1)).Magnitude <= 6.8 then
				return true
			end
		end
	end
	for i, b in H.BRAZIERS do
		if brazierLit(i) and ((p - at(b.X, 0, b.Y)) * Vector3.new(1, 0, 1)).Magnitude <= 8 then
			return true
		end
	end
	return false
end

local function spawnBrood(count: number)
	for _ = 1, count do
		local a = math.random() * math.pi * 2
		local p = centre() + Vector3.new(math.sin(a) * 26, 0, math.cos(a) * 26)
		local m = Combat.spawnEnemy("Duskmoth", p, p, { zone = zone })
		if m then
			table.insert(s.brood, m)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- the moth

local function guard(_e, _player: Player?)
	if not s then
		return nil
	end
	if s.state == "eclipse" or s.state == "rise" then
		return "eclipse" -- hidden in the oculus, beyond any blade
	end
	return nil
end

local function chooseAttack(e, now: number, tgt, dist)
	local P = pace()
	local phase3 = s.phase == 3
	local roll = math.random()
	local move
	if phase3 then
		move = if roll < 0.38 then "wave" elseif roll < 0.68 then "beams" else "rain"
	else
		if dist > 16 and roll < 0.4 then
			move = "dive"
		elseif dist < 20 and roll < 0.72 then
			move = "gust"
		else
			move = "rain"
		end
	end
	if move == s.lastMove then
		move = if phase3 then (if move == "wave" then "beams" else "wave") else (if move == "rain" then "gust" else "rain")
	end
	s.lastMove = move
	if move == "rain" then
		setState(e, "cast")
		scaleRain(e, now, 5 + #partyAlive() * 2)
		s.castEnd = now + 1.4 * P
	elseif move == "gust" then
		setState(e, "gust")
		s.wind = 1.15 * P
		s.dir = flat(tgt.root.Position - e.pos)
		s.gustFrom = Vector3.new(e.pos.X, floorY(), e.pos.Z)
		Combat.telegraphShape("Gust", s.gustFrom, s.dir, 22, s.wind)
	elseif move == "dive" then
		setState(e, "dive")
		s.wind = 1.3 * P
		s.dir = flat(tgt.root.Position - e.pos)
		s.diveFrom = Vector3.new(e.pos.X, floorY(), e.pos.Z)
		s.diveLen = math.clamp(dist + 12, 24, 44)
		Combat.telegraphShape("Dive", s.diveFrom, s.dir, s.diveLen, s.wind, { width = 6.5 })
		s.dived = false
	elseif move == "wave" then
		setState(e, "nova")
		startWave(now, 0.6 * P)
		if s.enraged then
			startWave(now, 2.1 * P)
		end
		s.castEnd = now + 1.2 * P
		e.model:SetAttribute("Strike", now)
	elseif move == "beams" then
		setState(e, "beam")
		startBeams(e, now)
		s.castEnd = now + 1.8 * P
	end
end

local function brain(e, dt: number, now: number)
	if not s then
		return
	end
	local st = s.state
	local pos = e.pos
	local look = s.look
	local frac = e.hp / e.max
	local tgt, dist = nearest(pos)
	local P = pace()
	tickBraziers(now)
	-- phase thresholds
	if s.phase == 1 and frac <= H.ECLIPSE_AT and st ~= "lured" and st ~= "dazzled" then
		s.phase = 2
		setState(e, "rise")
		s.riseFrom = pos
		e.vuln = nil
		H.say("Nocturne spirals up into the oculus and swallows the moon. The dark burns - stay in the moonlight!")
		st = s.state
	elseif s.phase == 2 and st == "exhausted" and frac <= H.FULLMOON_AT then
		-- (beaten down through the exhausted window: the full moon comes straight after)
		s.phase = 3
	elseif s.phase == 2 and st ~= "eclipse" and st ~= "rise" and frac <= H.FULLMOON_AT then
		s.phase = 3
	end
	if s.phase == 3 and not s.landed and st ~= "lured" and st ~= "dazzled" and st ~= "eclipse" and st ~= "rise" then
		s.landed = true
		setState(e, "land")
		s.landFrom = pos
		H.say("The moon is full. Nocturne settles on the moonwell, wings wide - the light rolls out in rings. Jump them!")
		st = s.state
	end
	if not s.enraged and frac <= H.ENRAGE then
		s.enraged = true
		e.model:SetAttribute("Enraged", true)
		H.say("Nocturne's wings blaze white. It burns the last of the moon!")
	end
	local hover = H.HOVER

	if st == "intro" then
		local u = math.clamp((now - s.t0) / 4, 0, 1)
		local k = 1 - (1 - u) ^ 3
		pos = centre(hover + 26 * (1 - k))
		if u >= 1 then
			setState(e, "hover")
			s.nextAct = now + 1.2
		end
	elseif st == "hover" or st == "perch" then
		-- drift: a slow figure-of-eight round the well (in phase III it stays perched on the well)
		local goal
		if st == "perch" then
			goal = centre(6)
		else
			s.orbit = (s.orbit or 0) + dt * 0.32
			local a = s.orbit
			goal = centre(hover + 1.2 * math.sin(now * 1.7)) + Vector3.new(math.sin(a) * 20, 0, math.sin(a * 2) * 12)
		end
		pos = pos:Lerp(goal, 1 - math.exp(-dt * 1.6))
		if tgt then
			look = flat(tgt.root.Position - pos)
			if now >= s.nextAct then
				chooseAttack(e, now, tgt, dist)
			end
		end
	elseif st == "cast" or st == "nova" or st == "beam" then
		if now >= (s.castEnd or 0) then
			setState(e, if s.landed then "perch" else "hover")
			s.nextAct = now + (1.6 + math.random() * 0.9) * P
		end
	elseif st == "gust" then
		-- it drops to wing height and beats once, hard
		local goal = Vector3.new(pos.X, floorY() + 6.5, pos.Z)
		pos = pos:Lerp(goal, 1 - math.exp(-dt * 4))
		look = look:Lerp(s.dir, 1 - math.exp(-dt * 8))
		if now - s.t0 >= s.wind then
			local o, dir = s.gustFrom, s.dir
			hurtIf(function(r)
				local to = (r.Position - o) * Vector3.new(1, 0, 1)
				return to.Magnitude <= 22.5 and (to.Magnitude < 2 or to.Unit:Dot(dir) >= math.cos(math.rad(42)))
			end, e.damage, o)
			e.model:SetAttribute("Strike", now)
			setState(e, "hover")
			s.nextAct = now + (1.8 + math.random() * 0.8) * P
		end
	elseif st == "dive" then
		local el = now - s.t0
		if el < s.wind then
			-- it pulls up and back, gathering itself
			pos = pos:Lerp(pos - s.dir * 0.4 + Vector3.new(0, 0.6, 0), 1 - math.exp(-dt * 2))
			look = look:Lerp(s.dir, 1 - math.exp(-dt * 8))
		else
			if not s.dived then
				s.dived = true
				s.diveStart = pos
				e.model:SetAttribute("Strike", now)
			end
			local u = math.clamp((el - s.wind) / 0.55, 0, 1)
			local k = u * u * (3 - 2 * u)
			local goal = s.diveFrom + s.dir * s.diveLen + Vector3.new(0, 3.5, 0)
			pos = clampXZ(s.diveStart:Lerp(goal, k), s.diveStart.Y + (goal.Y - s.diveStart.Y) * k - math.sin(u * math.pi) * 2)
			if not s.diveHit and u > 0.3 then
				s.diveHit = true
				local from, dir, len = s.diveFrom, s.dir, s.diveLen
				hurtIf(function(r)
					local rel = (r.Position - from) * Vector3.new(1, 0, 1)
					local along = rel:Dot(dir)
					local across = (rel - dir * along).Magnitude
					return along > -1 and along < len + 1 and across <= 3.6
				end, math.floor(e.damage * 1.3 + 0.5), from)
			end
			if u >= 1 then
				s.diveHit = false
				setState(e, "hover")
				s.nextAct = now + (1.4 + math.random() * 0.8) * P
			end
		end
	elseif st == "lured" then
		local b = H.BRAZIERS[s.lureTo]
		local goal = at(b.X * 0.86, 2.8, H.CENTRE.Y + (b.Y - H.CENTRE.Y) * 0.86)
		local u = math.clamp((now - s.t0) / 1.8, 0, 1)
		local k = u * u * (3 - 2 * u)
		pos = s.lureFrom:Lerp(goal, k) + Vector3.new(0, math.sin(u * math.pi) * 3, 0)
		look = flat(at(b.X, 0, b.Y) - pos)
		if u >= 1 then
			setState(e, "dazzled")
			s.dazzleEnd = now + H.DAZZLE_TIME
			e.vuln = H.DAZZLE_VULN
			H.say("Nocturne is dazzled by the flame - strike now!")
		end
	elseif st == "dazzled" then
		pos = pos + Vector3.new(0, math.sin(now * 3) * 0.01, 0)
		if now >= s.dazzleEnd then
			e.vuln = nil
			setState(e, if s.landed then "land" else "hover")
			if s.landed then
				s.landFrom = pos
			end
			s.nextAct = now + 1.2 * P
		end
	elseif st == "rise" then
		local u = math.clamp((now - s.t0) / 2.4, 0, 1)
		local k = u * u * (3 - 2 * u)
		pos = s.riseFrom:Lerp(centre(34), k)
		if u >= 1 then
			setState(e, "eclipse")
			s.eclipseEnd = now + H.ECLIPSE_TIME
			s.nextBurn = now + 2.5
			s.broodWave = 1
			if folder then
				folder:SetAttribute("Eclipse", true)
			end
			placePools(now)
			spawnBrood(math.min(7, 2 + 2 * #s.party))
		end
	elseif st == "eclipse" then
		pos = centre(34 + math.sin(now * 0.8))
		if now >= s.nextPools then
			placePools(now)
		end
		if s.broodWave == 1 and now >= s.eclipseEnd - H.ECLIPSE_TIME / 2 then
			s.broodWave = 2
			spawnBrood(math.min(5, 1 + #s.party))
		end
		-- the dark burns whoever stands outside the light
		if now >= s.nextBurn then
			s.nextBurn = now + 1.1
			for _, it in partyAlive() do
				if not inLight(it.root.Position, now) then
					Combat.hurtPlayer(it.pl, math.floor(e.damage * 0.4 + 0.5), it.root.Position + Vector3.new(0, 2, 0))
				end
			end
		end
		if now >= s.eclipseEnd then
			if folder then
				folder:SetAttribute("Eclipse", false)
			end
			s.pools, s.oldPools = nil, nil
			setState(e, "exhausted")
			s.exhaustEnd = now + 6
			s.exhaustFrom = pos
			e.vuln = 1.4
			H.say("The eclipse breaks. Nocturne sinks from the oculus, spent - attack!")
		end
	elseif st == "exhausted" then
		local u = math.clamp((now - s.t0) / 2.0, 0, 1)
		local k = u * u * (3 - 2 * u)
		pos = s.exhaustFrom:Lerp(centre(3), k)
		if now >= s.exhaustEnd then
			e.vuln = nil
			setState(e, "hover")
			s.nextAct = now + 1.5
		end
	elseif st == "land" then
		local u = math.clamp((now - s.t0) / 2.2, 0, 1)
		local k = u * u * (3 - 2 * u)
		pos = s.landFrom:Lerp(centre(6), k)
		if u >= 1 then
			setState(e, "perch")
			s.nextAct = now + 1.0
		end
	end
	tickBlows(e, now)
	if look.Magnitude > 0.05 then
		s.look = s.look:Lerp(look.Unit, 1 - math.exp(-dt * 4))
	end
	e.pos = pos
	e.root.CFrame = CFrame.lookAt(pos, pos + s.look)
end

---------------------------------------------------------------------------------------------------
-- set up, run, reset

function H.init(_sanctumFolder: Folder, propsFolder: Folder, sanctumBoss: ObjectValue?)
	z0 = L.room("Heart").z0
	folder = Instance.new("Folder")
	folder.Name = "Heart"
	folder.Parent = propsFolder
	for i, b in H.BRAZIERS do
		local p = Instance.new("Part")
		p.Name = "Brazier" .. i
		p.Anchored = true
		p.CanCollide = true
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.new(3.4, 4.2, 3.4)
		p.CFrame = CFrame.new(at(b.X, 2.1, b.Y))
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "LightPrompt"
		pr.ActionText = "Light"
		pr.ObjectText = "Moonfire brazier"
		pr.HoldDuration = 0.6
		pr.MaxActivationDistance = 10
		pr.RequiresLineOfSight = false
		pr.Enabled = false
		pr.Parent = p
		p.Parent = folder
		braziers[i] = p
	end
	bossRef = sanctumBoss
	zone = { center = centre(), radius = 58, leash = 120, arena = true, rect = L.rect("Heart", 1.5) }
	Combat.Zones.SanctumHeart = zone
	H.reset()
end

H.braziers = braziers

function H.reset()
	if zone then
		Combat.clearZone(zone)
	end
	s = nil
	if folder then
		for i = 1, #H.BRAZIERS do
			folder:SetAttribute("Brazier" .. i, "ready")
		end
		folder:SetAttribute("Eclipse", false)
		folder:SetAttribute("Defeated", false)
		folder:SetAttribute("BeamStart", 0)
	end
	for _, p in braziers do
		(p:FindFirstChild("LightPrompt") :: ProximityPrompt).Enabled = false
	end
end

function H.begin(party: { Player })
	local spawnAt = centre(H.HOVER + 26)
	local e = Combat.spawnEnemy("Nocturne", spawnAt, spawnAt, { zone = zone })
	local hp = e.max * (1 + 0.5 * (#party - 1))
	e.max, e.hp = hp, hp
	e.model:SetAttribute("MaxHP", hp)
	e.model:SetAttribute("HP", hp)
	e.pos = spawnAt
	e.brain = brain
	e.guard = guard
	s = {
		party = party, e = e, state = "intro", t0 = os.clock(), look = -Vector3.zAxis, phase = 1, falls = {}, waves = {},
		brood = {}, brazierEnd = {}, brazierReady = {}, nextAct = 0,
	}
	e.model:SetAttribute("Moth", "intro")
	if bossRef then
		bossRef.Value = e.model
	end
	resetBraziers()
end

function H.active(): boolean
	return s ~= nil
end

-- called by the run loop: "defeated" once, when the moth falls
function H.tick(): string?
	if s and not Combat.isAlive(s.e) then
		s = nil
		if folder then
			folder:SetAttribute("Eclipse", false)
			folder:SetAttribute("Defeated", true)
			folder:SetAttribute("BeamStart", 0)
		end
		for _, p in braziers do
			(p:FindFirstChild("LightPrompt") :: ProximityPrompt).Enabled = false
		end
		if bossRef then
			bossRef.Value = nil
		end
		-- the brood scatters with its mother
		if zone then
			Combat.clearZone(zone)
		end
		return "defeated"
	end
	return nil
end

-- dev hooks (SanctumRun.heartHp / heart / heartKill)
function H.devHp(frac: number): boolean
	if not s then
		return false
	end
	s.e.hp = s.e.max * frac
	s.e.model:SetAttribute("HP", s.e.hp)
	return true
end

function H.devKill(pl: Player): boolean
	if not s then
		return false
	end
	s.state = "hover"
	Combat.damageEnemy(s.e, s.e.hp / (s.e.vuln or 1) + 10, pl, false, false)
	return true
end

function H.stats()
	if not s then
		return { active = false, defeated = folder and folder:GetAttribute("Defeated") }
	end
	local lit = {}
	for i = 1, #H.BRAZIERS do
		lit[i] = folder and folder:GetAttribute("Brazier" .. i)
	end
	return { active = true, state = s.state, phase = s.phase, hp = s.e.hp, max = s.e.max, vuln = s.e.vuln, enraged = s.enraged == true, braziers = lit, brood = #s.brood, eclipse = folder and folder:GetAttribute("Eclipse") }
end

function H.goal(): string
	if not s then
		return "The Moonwell Heart: Nocturne has fallen."
	end
	if s.state == "eclipse" then
		return string.format("Eclipse: stay in the pools of moonlight (or a lit brazier's glow) - %ds", math.max(0, math.ceil((s.eclipseEnd or 0) - os.clock())))
	elseif s.state == "dazzled" then
		return "Nocturne is dazzled by the flame - strike it now!"
	elseif s.state == "exhausted" then
		return "Nocturne is spent - strike it now!"
	elseif s.phase == 3 then
		return "Full Moon: jump the halo waves, run with the crescent beams. Light a brazier to pull Nocturne off the well."
	end
	return "Defeat Nocturne, the Moon Moth. Moths can't resist a flame: light a Moonfire brazier to dazzle it."
end

return H
