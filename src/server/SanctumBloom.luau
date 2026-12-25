-- SanctumBloom: the Bloom Court, the Moonwell Sanctum's fifth room (tools/moonveil2/DUNGEON.md; the set is
-- tools/blender/room_bloom.py, a Suzhou moon garden under an oculus). Its trial is the Lotus Knight.
--
-- The fight, in three readable beats (SkyBlock floor bosses and Genshin's weekly bosses: a guard to get round, a
-- break mechanic the whole party works on, an enrage at the end):
--   * the Petal Shield turns every blade from the front. Get behind it, or punish the breath after a big attack
--     (the knight stands "open" for a moment, shield down).
--   * three attacks, each with its own telegraph and its own answer:
--       Crescent Sweep  a 160-degree glaive arc (Glaive)            - step back out of it, or roll behind
--       Moonfall Thrust a long lane, then a lunge down it (Lance)    - step sideways
--       Lotus Step      it blinks toward you three times, leaving lotus circles that burst (Lotus) - keep moving
--   * the Bloom Ward, at half and at a quarter health: the knight leaps to the terrace's heart and kneels inside a
--     ward no blade touches; a great lotus spreads under the whole terrace. Ring the court's four bells (each in its
--     own pavilion, the fourth under the Moonbloom tree) before it opens, and the ward shatters: the knight is
--     stunned and open for six seconds. Too slow, and Full Bloom hits the whole court and heals the knight.
--     Moon circles keep falling on whoever runs for the bells.
--   * under 15% health it enrages: shorter breaths, faster wind-ups, a Lotus Step after every sweep.
--
-- The client side: SanctumArt hangs the four Blender bells (BloomBell) at the set's Bell anchors and swings them
-- when the folder's Bell<i>Rings count rises; MobFx poses the knight from its "Knight" attribute; the boss bar
-- reads workspace.Sanctum.Boss.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local L = require(Nimbara.SanctumLayout)
local Combat = require(script.Parent.Combat)

local B = {}

B.WARD_TIME = 24 -- seconds to ring all four bells
B.BROKEN_TIME = 6
B.WARDS = { 0.5, 0.25 }
B.ENRAGE = 0.15
B.ARENA = Vector2.new(0, 40) -- the terrace's middle in the room frame (x, along)
B.ARENA_R = 15

local sanctum: Folder? = nil
local folder: Folder? = nil
local bossRef: ObjectValue? = nil
local z0 = 0
local zone = nil
local bells: { BasePart } = {}
local s = nil -- the fight in progress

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

B.say = function(_text: string) end

local function partyAlive(): { { pl: Player, root: BasePart } }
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
			if q.X > -42 and q.X < 42 and q.Y > -2 and q.Y < 82 then
				table.insert(out, { pl = pl, root = r })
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

local function flat(v: Vector3): Vector3
	local f = v * Vector3.new(1, 0, 1)
	return if f.Magnitude > 0.01 then f.Unit else Vector3.zAxis
end

-- keep the knight on the room's floor, inside the walls
local function clampPos(p: Vector3): Vector3
	local q = local2(p)
	q = Vector2.new(math.clamp(q.X, -33, 33), math.clamp(q.Y, 8, 72))
	return at(q.X, 4, q.Y)
end

local function setState(e, st: string)
	s.state = st
	s.t0 = os.clock()
	e.model:SetAttribute("Knight", st)
end

local function hurtIf(test: (Vector3) -> boolean, dmg: number, from: Vector3)
	for _, it in partyAlive() do
		if test(it.root.Position) then
			Combat.hurtPlayer(it.pl, dmg, from)
		end
	end
end

---------------------------------------------------------------------------------------------------
-- the bells

local function resetBells()
	if not folder then
		return
	end
	for i = 1, 4 do
		folder:SetAttribute("Bell" .. i .. "Lit", false)
	end
end

local function litCount(): number
	local n = 0
	for i = 1, 4 do
		if folder and folder:GetAttribute("Bell" .. i .. "Lit") then
			n += 1
		end
	end
	return n
end

function B.ring(i: number, pl: Player): boolean
	if not folder then
		return false
	end
	-- a bell always rings (it is a bell), but it only counts inside the ward
	folder:SetAttribute("Bell" .. i .. "Rings", (folder:GetAttribute("Bell" .. i .. "Rings") or 0) + 1)
	if not (s and s.state == "ward") or folder:GetAttribute("Bell" .. i .. "Lit") then
		return false
	end
	folder:SetAttribute("Bell" .. i .. "Lit", true)
	local n = litCount()
	if n < 4 then
		B.say(string.format("%s rings the %s. %d of 4 bells answer.", pl.DisplayName, B.BELL_NAMES[i], n))
	end
	return true
end

B.BELL_NAMES = { "Hexagon Pavilion bell", "Water Pavilion bell", "Fan Pavilion bell", "Moonbloom bell" }

---------------------------------------------------------------------------------------------------
-- the knight

local function guard(e, player: Player?)
	if not s then
		return nil
	end
	local st = s.state
	if st == "ward" then
		return "ward"
	end
	if st == "open" or st == "broken" or st == "intro" then
		return nil
	end
	local r = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if r then
		local to = (r.Position - e.pos) * Vector3.new(1, 0, 1)
		if to.Magnitude > 0.1 and to.Unit:Dot(s.look) > 0.05 then
			return "petal"
		end
	end
	return nil
end

local function pace(): number
	return if s and s.enraged then 0.78 else 1
end

local function openFor(e, t: number)
	setState(e, "open")
	s.openUntil = os.clock() + t * (if s.enraged then 0.6 else 1)
end

local function startWard(e)
	s.wardsUsed += 1
	setState(e, "leap")
	s.leapFrom = e.pos
	s.leapTo = at(B.ARENA.X, 4.5, B.ARENA.Y)
	B.say("The Lotus Knight leaps to the terrace and kneels. A ward of petals closes round it - ring the four bells!")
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
	-- the thresholds come first: a ward can begin from any attack's end
	if st ~= "ward" and st ~= "leap" and st ~= "broken" and st ~= "intro" and s.wardsUsed < #B.WARDS and frac <= B.WARDS[s.wardsUsed + 1] then
		startWard(e)
		st = s.state
	end
	if not s.enraged and frac <= B.ENRAGE then
		s.enraged = true
		e.model:SetAttribute("Enraged", true)
		B.say("The Lotus Knight's armour cracks and blazes pink. It fights like a storm now!")
	end
	if st == "intro" then
		look = if tgt then flat(tgt.root.Position - pos) else look
		if now - s.t0 > 3.2 then
			setState(e, "guard")
			s.nextAct = now + 1.0
		end
	elseif st == "guard" then
		-- advance behind the shield, turning to keep it toward the nearest player; strafe a little when close
		if tgt then
			local to = tgt.root.Position - pos
			look = flat(to)
			local want = if dist > 7 then look * math.min(dist - 6, 9) * dt * 1.2 else Vector3.zero
			pos = clampPos(pos + want * Vector3.new(1, 0, 1))
			if now >= s.nextAct then
				local roll = math.random()
				if dist > 12 and roll < 0.55 then
					s.move = "thrust"
				elseif dist > 6 and roll < 0.85 then
					s.move = "step"
				elseif dist <= 10 then
					s.move = "sweep"
				else
					s.move = "step"
				end
				-- no move twice in a row (each fight has a shape to read)
				if s.move == s.lastMove then
					s.move = if s.move == "sweep" then "step" elseif s.move == "step" then (if dist > 10 then "thrust" else "sweep") else "sweep"
				end
				s.lastMove = s.move
				if s.move == "sweep" then
					setState(e, "sweep")
					s.wind = 1.05 * P
					s.dir = look
					Combat.telegraphShape("Glaive", Vector3.new(pos.X, floorY(), pos.Z), s.dir, 10, s.wind)
				elseif s.move == "thrust" then
					setState(e, "thrust")
					s.wind = 1.1 * P
					s.dir = look
					s.from = Vector3.new(pos.X, floorY(), pos.Z)
					s.len = math.min(28, dist + 8)
					Combat.telegraphShape("Lance", s.from, s.dir, s.len, s.wind, { width = 4.2 })
				else
					setState(e, "step")
					s.steps = 3
					s.stepAt = now
					s.blooms = {}
				end
			end
		end
	elseif st == "sweep" then
		look = look:Lerp(s.dir, 1 - math.exp(-dt * 8))
		if now - s.t0 >= s.wind then
			local o = pos
			hurtIf(function(p)
				local to = (p - o) * Vector3.new(1, 0, 1)
				return to.Magnitude <= 10.6 and (to.Magnitude < 1.5 or to.Unit:Dot(s.dir) >= math.cos(math.rad(82)))
			end, e.damage, o)
			e.model:SetAttribute("Strike", now)
			if s.enraged then
				setState(e, "step")
				s.steps, s.stepAt, s.blooms = 2, now + 0.35, {}
			else
				openFor(e, 1.5)
			end
		end
	elseif st == "thrust" then
		local el = now - s.t0
		look = s.dir
		if el >= s.wind and not s.lunged then
			s.lunged = true
			s.lungeFrom = pos
			e.model:SetAttribute("Strike", now)
		end
		if s.lunged then
			local u = math.clamp((el - s.wind) / 0.32, 0, 1)
			local k = 1 - (1 - u) ^ 3
			pos = clampPos(s.lungeFrom + s.dir * (s.len - 3) * k)
			if not s.thrustHit and u > 0.2 then
				s.thrustHit = true
				local from, dir, len = s.from, s.dir, s.len
				hurtIf(function(p)
					local rel = (p - from) * Vector3.new(1, 0, 1)
					local along = rel:Dot(dir)
					local across = (rel - dir * along).Magnitude
					return along > -1 and along < len + 1 and across <= 2.7
				end, math.floor(e.damage * 1.25 + 0.5), from)
			end
			if u >= 1 then
				s.lunged, s.thrustHit = false, false
				openFor(e, 1.7)
			end
		end
	elseif st == "step" then
		-- three blinks toward the target; each leaves a lotus that bursts a moment later
		if s.steps > 0 and now >= s.stepAt then
			s.steps -= 1
			s.stepAt = now + 0.55 * P
			local goal = if tgt then tgt.root.Position + flat(pos - tgt.root.Position) * 3 else pos
			local from = pos
			pos = clampPos(from + (goal - from) * Vector3.new(1, 0, 1) * 0.65)
			look = if tgt then flat(tgt.root.Position - pos) else look
			local spot = Vector3.new(from.X, floorY(), from.Z)
			Combat.telegraphShape("Lotus", spot, nil, 4.2, 1.15 * P)
			table.insert(s.blooms, { at = spot, t = now + 1.15 * P })
			e.model:SetAttribute("Blink", now)
		end
		for _, b in s.blooms do
			if not b.done and now >= b.t then
				b.done = true
				local c = b.at
				hurtIf(function(p)
					return ((p - c) * Vector3.new(1, 0, 1)).Magnitude <= 4.6
				end, math.floor(e.damage * 0.8 + 0.5), c)
			end
		end
		local pending = false
		for _, b in s.blooms do
			pending = pending or not b.done
		end
		if s.steps <= 0 and not pending then
			openFor(e, 1.2)
		end
	elseif st == "open" then
		-- shield down, breathing: the window to strike from the front
		if now >= s.openUntil then
			setState(e, "guard")
			s.nextAct = now + (0.9 + math.random() * 0.8) * P
		end
	elseif st == "leap" then
		local u = math.clamp((now - s.t0) / 1.1, 0, 1)
		local k = u * u * (3 - 2 * u)
		pos = s.leapFrom:Lerp(s.leapTo, k) + Vector3.new(0, math.sin(u * math.pi) * 9, 0)
		if u >= 1 then
			setState(e, "ward")
			s.wardEnd = now + B.WARD_TIME
			s.nextFall = now + 2.5
			resetBells()
			if folder then
				folder:SetAttribute("Ward", true)
				folder:SetAttribute("WardEnd", workspace:GetServerTimeNow() + B.WARD_TIME)
			end
			Combat.telegraphShape("Lotus", Vector3.new(pos.X, floorY(), pos.Z), nil, B.ARENA_R + 2, B.WARD_TIME)
		end
	elseif st == "ward" then
		if tgt then
			look = look:Lerp(flat(tgt.root.Position - pos), 1 - math.exp(-dt * 2))
		end
		-- moon circles fall on the bell-runners
		if now >= s.nextFall then
			s.nextFall = now + 3.2
			for _, it in partyAlive() do
				local spot = Vector3.new(it.root.Position.X, floorY(), it.root.Position.Z)
				Combat.telegraphShape("Moonfall", spot, nil, 3.4, 1.25)
				table.insert(s.falls, { at = spot, t = now + 1.25 })
			end
		end
		if litCount() >= 4 then
			setState(e, "broken")
			s.brokenUntil = now + B.BROKEN_TIME
			if folder then
				folder:SetAttribute("Ward", false)
			end
			B.say("All four bells sing! The ward shatters - the Lotus Knight reels, wide open!")
			e.model:SetAttribute("WardBreak", now)
		elseif now >= s.wardEnd then
			-- Full Bloom: the whole court is struck, the knight drinks the light
			hurtIf(function(_p)
				return true
			end, math.floor(e.damage * 1.9 + 0.5), pos)
			e.hp = math.min(e.max, e.hp + e.max * 0.08)
			e.model:SetAttribute("HP", e.hp)
			e.model:SetAttribute("FullBloom", now)
			if folder then
				folder:SetAttribute("Ward", false)
			end
			resetBells()
			B.say("Full Bloom! The lotus bursts across the court and the knight's wounds close.")
			openFor(e, 1.0)
		end
	elseif st == "broken" then
		if now >= s.brokenUntil then
			resetBells()
			setState(e, "guard")
			s.nextAct = now + 1.0
		end
	end
	-- the moon circles land wherever the state machine is
	for _, f in s.falls do
		if not f.done and now >= f.t then
			f.done = true
			local c = f.at
			hurtIf(function(p)
				return ((p - c) * Vector3.new(1, 0, 1)).Magnitude <= 3.8
			end, math.floor(e.damage * 0.6 + 0.5), c)
		end
	end
	if #s.falls > 24 then
		local keep = {}
		for _, f in s.falls do
			if not f.done then
				table.insert(keep, f)
			end
		end
		s.falls = keep
	end
	if look.Magnitude > 0.05 then
		s.look = s.look:Lerp(look.Unit, 1 - math.exp(-dt * (if st == "guard" then 5 else 9)))
	end
	e.pos = pos
	e.root.CFrame = CFrame.lookAt(pos, pos + s.look)
end

---------------------------------------------------------------------------------------------------
-- set up, run, reset

function B.init(sanctumFolder: Folder, propsFolder: Folder)
	sanctum = sanctumFolder
	z0 = L.room("Bloom").z0
	folder = Instance.new("Folder")
	folder.Name = "Bloom"
	folder.Parent = propsFolder
	for i = 1, 4 do
		local a = L.anchor("Bloom", "Bell" .. i)
		local p = Instance.new("Part")
		p.Name = "BloomBell" .. i
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Transparency = 1
		p.Size = Vector3.new(2, 2, 2)
		p.CFrame = CFrame.new((a or at(0, 4, 40)) - Vector3.new(0, 1.2, 0))
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "RingPrompt"
		pr.ActionText = "Ring"
		pr.ObjectText = B.BELL_NAMES[i]
		pr.HoldDuration = 0
		pr.MaxActivationDistance = 11
		pr.RequiresLineOfSight = false
		pr.Enabled = false
		pr.Parent = p
		p.Parent = folder
		bells[i] = p
		folder:SetAttribute("Bell" .. i .. "Rings", 0)
	end
	bossRef = Instance.new("ObjectValue")
	bossRef.Name = "Boss"
	bossRef.Parent = sanctumFolder
	zone = { center = at(0, 0, 40), radius = 42, leash = 90, arena = true, rect = L.rect("Bloom", 1.5) }
	Combat.Zones.SanctumBloom = zone
	B.reset()
end

B.bells = bells

function B.reset()
	if zone then
		Combat.clearZone(zone)
	end
	s = nil
	if folder then
		resetBells()
		folder:SetAttribute("Ward", false)
		folder:SetAttribute("Defeated", false)
	end
	for _, p in bells do
		(p:FindFirstChild("RingPrompt") :: ProximityPrompt).Enabled = false
	end
	if bossRef then
		bossRef.Value = nil
	end
end

function B.begin(party: { Player })
	local home = L.anchor("Bloom", "KnightHome") or at(0, 0, 46)
	local spawnAt = home + Vector3.new(0, 4, 0)
	local e = Combat.spawnEnemy("LotusKnight", spawnAt, spawnAt, { zone = zone })
	-- a party of more shares a longer fight
	local hp = e.max * (1 + 0.45 * (#party - 1))
	e.max, e.hp = hp, hp
	e.model:SetAttribute("MaxHP", hp)
	e.model:SetAttribute("HP", hp)
	e.pos = spawnAt
	e.brain = brain
	e.guard = guard
	s = { party = party, e = e, state = "intro", t0 = os.clock(), look = -Vector3.zAxis, wardsUsed = 0, falls = {}, nextAct = 0 }
	e.model:SetAttribute("Knight", "intro")
	if bossRef then
		bossRef.Value = e.model
	end
	for _, p in bells do
		(p:FindFirstChild("RingPrompt") :: ProximityPrompt).Enabled = true
	end
end

function B.active(): boolean
	return s ~= nil
end

-- called by the run loop: "defeated" once, when the knight falls
function B.tick(): string?
	if s and not Combat.isAlive(s.e) then
		s = nil
		if folder then
			folder:SetAttribute("Ward", false)
			folder:SetAttribute("Defeated", true)
		end
		for _, p in bells do
			(p:FindFirstChild("RingPrompt") :: ProximityPrompt).Enabled = false
		end
		if bossRef then
			bossRef.Value = nil
		end
		return "defeated"
	end
	return nil
end

-- dev hooks (SanctumRun.bloomHp / bloom)
function B.devHp(frac: number): boolean
	if not s then
		return false
	end
	s.e.hp = s.e.max * frac
	s.e.model:SetAttribute("HP", s.e.hp)
	return true
end

function B.devKill(pl: Player): boolean
	if not s then
		return false
	end
	setState(s.e, "open")
	s.openUntil = os.clock() + 5
	Combat.damageEnemy(s.e, s.e.hp + 1, pl, false, false)
	return true
end

function B.stats()
	if not s then
		return { active = false, defeated = folder and folder:GetAttribute("Defeated") }
	end
	return { active = true, state = s.state, hp = s.e.hp, max = s.e.max, wards = s.wardsUsed, lit = litCount(), enraged = s.enraged == true, ward = folder and folder:GetAttribute("Ward") }
end

function B.goal(): string
	if not s then
		return "The Bloom Court: the Lotus Knight has fallen. The vase door is open."
	end
	if s.state == "ward" then
		local left = math.max(0, math.ceil((s.wardEnd or 0) - os.clock()))
		return string.format("Bloom Ward: ring the four bells (%d/4) - %ds", litCount(), left)
	end
	if s.state == "broken" then
		return "The ward is broken - strike the Lotus Knight now!"
	end
	return "Defeat the Lotus Knight. Its Petal Shield turns blades from the front: strike from behind, or when it lowers its guard."
end

return B
