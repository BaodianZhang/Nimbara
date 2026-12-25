--!nonstrict
-- SanctumMirrors (server): the Moonwell Sanctum's fourth room, the Starglass Orrery (Hall of Mirrors).
--
-- The orrery's moon core throws a beam west through a silver lens. Five moon attendants stand on compass stars, each
-- holding a mirror: a statue catches any beam that strikes it and sends it on the way it faces (Genshin's Guiding
-- Light mirrors). Turn the statues (a prompt each way, 45 degrees a turn) to carry the beam to the Moon Seal's
-- crystal before the north door, then HOLD it there while the seal charges: anyone standing in the beam blocks it,
-- and the Shardveils fight to break it. More than one road reaches the seal (west and north, or the long diagonal
-- through the south and east statues). A sixth target is hidden: a dim star in the south-east wall. Light it and the
-- mirror door of a little alcove slides open on a chest.
--
-- Shardveils (the room's monster, new): glass dancers with a mirror for a face. A blade from in front glances off
-- their mirror ward; strike from behind, or catch them in the beam, which burns them and leaves them dazed and open.
-- Their tricks: a rain of glass shards on a warned circle, and slipping INTO a statue the beam is using, turning it
-- off the road every few seconds; three blows on the possessed statue (or the beam) throw the Shardveil out, dazed.
--
-- The beam's path is published for the clients as workspace.Sanctum attribute MirrorBeam ("x,z;x,z;...|end", room
-- frame), MirrorCharge (0..1) and each statue part's Facing (0..7, 0 east, counter-clockwise) and Possessed.
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Combat = require(script.Parent.Combat)
local L = require(ReplicatedStorage.Nimbara.SanctumLayout)

local M = {}
M.BEAM_Z = 3.2
M.EMIT = Vector2.new(-6.4, 40)
M.STATUES = {
	Vector2.new(-24, 40),
	Vector2.new(-24, 64),
	Vector2.new(0, 64),
	Vector2.new(24, 40),
	Vector2.new(0, 16),
}
M.START = { 6, 4, 5, 2, 0 } -- facings at the start (none of the roads)
M.RECEIVER = Vector2.new(0, 75.6)
M.SECRET = Vector2.new(31.7, 16)
M.STATUE_R = 1.15 -- the mirror's catch radius on the beam
M.RECEIVER_R = 0.9
M.HOLD = 5 -- seconds of unbroken light to charge the seal
M.DECAY = 10 -- seconds for a full charge to drain away when the beam is broken
M.BEAM_DPS = 45 -- (kept for stats) the beam now strikes in one flare: BEAM_BURST, then a short immunity
M.BEAM_BURST = 38
M.BEAM_IMMUNE = 4.5
M.SHARDVEILS = 2
M.RESPAWN = 14
M.NAMES = { "the Pearl Maiden", "the Moon Rabbit", "the Jade Maiden", "the Silver Rabbit", "the Owl of the Crescent" }

local DIRS = {}
for k = 0, 7 do
	local a = k * math.pi / 4
	DIRS[k] = Vector2.new(math.cos(a), math.sin(a)) -- (x, along)
end

local sanctum: Folder
local folder: Folder
local statues: { BasePart } = {}
local door: BasePart?
local zone: any
local z0 = 0
local s: any = nil -- this run's state

local function at(x: number, y: number, along: number): Vector3
	return L.at(x, y, z0 + along)
end
local function local2(p: Vector3): Vector2
	local q = p - L.ORIGIN
	return Vector2.new(q.X, q.Z - z0)
end

local function man(): any
	local mod = ReplicatedStorage.Nimbara.Meshes:FindFirstChild("SetMirrors")
	return mod and require(mod :: ModuleScript) or nil
end

---------------------------------------------------------------------------------------------------
-- the beam

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.RespectCanCollide = true -- moonbeams, glows and prompt anchors let the light through

-- distance along the ray (o + d*t) to the first point within r of c, or nil
local function rayCircle(o: Vector2, d: Vector2, c: Vector2, r: number): number?
	local f = o - c
	local b = f:Dot(d)
	local cc = f:Dot(f) - r * r
	local disc = b * b - cc
	if disc < 0 then
		return nil
	end
	local t = -b - math.sqrt(disc)
	if t < 0.05 then
		return nil
	end
	return t
end

-- trace the beam from the lens: returns the points (room frame), what it ended on ("seal", "secret", "statue", "wall",
-- "player"), the statues it passed through in order, and the segments (for burning)
local function trace()
	local pts = { M.EMIT }
	local o, d = M.EMIT, DIRS[4]
	local used = {}
	local ending = "wall"
	local blockers = { sanctum }
	for _, pl in s.party do
		if pl.Character then
			table.insert(blockers, pl.Character)
		end
	end
	rayParams.FilterDescendantsInstances = blockers
	local from = nil
	for _ = 1, 12 do
		local best, what, which = 140, "wall", nil
		for i, c in M.STATUES do
			if i ~= from then
				local t = rayCircle(o, d, c, M.STATUE_R)
				if t and t < best then
					best, what, which = t, "statue", i
				end
			end
		end
		local t = rayCircle(o, d, M.RECEIVER, M.RECEIVER_R)
		if t and t < best then
			best, what = t, "seal"
		end
		-- walls, pillars and people (the set's collision boxes and the party's bodies)
		local wo = at(o.X, M.BEAM_Z, o.Y)
		local hit = workspace:Raycast(wo, Vector3.new(d.X, 0, d.Y) * best, rayParams)
		if hit and (what == "statue" or what == "seal") then
			-- the statue's (or the receiver's) own collision box stands a little proud of its mirror disc:
			-- a wall hit right round the target is the target itself
			local target = if what == "statue" then M.STATUES[which] else M.RECEIVER
			local tp3 = at(target.X, 0, target.Y)
			if (Vector2.new(hit.Position.X, hit.Position.Z) - Vector2.new(tp3.X, tp3.Z)).Magnitude < 2.4 then
				hit = nil
			end
		end
		if hit then
			best = (Vector2.new(hit.Position.X, hit.Position.Z) - Vector2.new(wo.X, wo.Z)).Magnitude
			local m = hit.Instance:FindFirstAncestorOfClass("Model")
			what = if m and Players:GetPlayerFromCharacter(m) then "player" else "wall"
			which = nil
			if what == "wall" and (o + d * best - M.SECRET).Magnitude < 1.3 then
				what = "secret"
			end
		end
		local p = o + d * best
		table.insert(pts, p)
		if what ~= "statue" then
			ending = what
			break
		end
		if used[which] then
			ending = "loop"
			break
		end
		used[which] = true
		table.insert(s.road, which)
		local face = statues[which]:GetAttribute("Facing") or 0
		o, d, from = M.STATUES[which], DIRS[face], which
		pts[#pts] = M.STATUES[which]
	end
	return pts, ending
end

local function publish(pts, ending: string)
	local parts = {}
	for _, p in pts do
		table.insert(parts, string.format("%.1f,%.1f", p.X, p.Y))
	end
	local str = table.concat(parts, ";") .. "|" .. ending
	if sanctum:GetAttribute("MirrorBeam") ~= str then
		sanctum:SetAttribute("MirrorBeam", str)
	end
end

---------------------------------------------------------------------------------------------------
-- the Shardveils

local DRIFT_H = 2.8
local CAST_WIND = 1.3
-- the long-range lance: a narrow lane from the veil past its target (read it and step sideways)
local LANCE_WIND, LANCE_LEN, LANCE_W = 1.15, 38, 3.4
-- the starfall: small moon circles round the target, landing one after another
local STAR_N, STAR_R, STAR_WIND, STAR_GAP = 5, 3.2, 1.0, 0.28
local function nearestPlayer(p: Vector3): (Player?, BasePart?, number)
	local best, br, bd = nil, nil, math.huge
	for _, pl in s.party do
		local c = pl.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r and h and h.Health > 0 then
			local q = local2(r.Position)
			if q.X > -40 and q.X < 40 and q.Y > 0 and q.Y < 80 then
				local d = (r.Position - p).Magnitude
				if d < bd then
					best, br, bd = pl, r, d
				end
			end
		end
	end
	return best, br, bd
end

local function segDist(p: Vector2, a: Vector2, b: Vector2): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

local function inBeam(p: Vector3): boolean
	if not s.pts then
		return false
	end
	local q = local2(p)
	local y = p.Y - L.ORIGIN.Y
	if math.abs(y - M.BEAM_Z) > 3 then
		return false
	end
	for i = 1, #s.pts - 1 do
		if segDist(q, s.pts[i], s.pts[i + 1]) < 1.6 then
			return true
		end
	end
	return false
end

-- how far p is from the beam's road, flat (huge when there's no beam)
local function beamDist(p: Vector3): number
	local q = local2(p)
	local best = math.huge
	for i = 1, #(s.pts or {}) - 1 do
		best = math.min(best, segDist(q, s.pts[i], s.pts[i + 1]))
	end
	return best
end

-- the way out of the beam for a body at p: away from the nearest point of the road, flat
local function beamAway(p: Vector3): Vector3
	local q = local2(p)
	local best, away = math.huge, Vector2.new(1, 0)
	for i = 1, #(s.pts or {}) - 1 do
		local a, b = s.pts[i], s.pts[i + 1]
		local ab = b - a
		local t = math.clamp((q - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
		local c = a + ab * t
		local d = (q - c).Magnitude
		if d < best then
			best = d
			away = if d > 0.05 then (q - c).Unit else Vector2.new(-ab.Y, ab.X).Unit
		end
	end
	-- local (x, along) to world: x is world X, along is world Z
	return Vector3.new(away.X, 0, away.Y)
end

local function veilBrain(e, dt: number, _now: number)
	local v = e.veil
	local now = os.clock()
	local pos = e.pos
	local look = v.look
	local st = v.state
	-- the beam burns and dazes it wherever it is (unless it's hidden inside a statue)
	-- one flare per touch: a burst of damage, it's flung out of the light and hangs dazed, open to blades;
	-- then a moment's immunity, so the beam opens a fight rather than ending it
	if st ~= "possess" and now > (v.beamImmune or 0) and inBeam(pos) then
		local who = s.lastTurner or s.party[1]
		if who and who.Parent then
			e.beamHit = true
			M.damage(e, M.BEAM_BURST, who)
			e.beamHit = false
		end
		v.beamImmune = now + M.BEAM_IMMUNE
		v.push = beamAway(pos) * 7
		e.model:SetAttribute("BeamFlare", now)
		v.state, v.t0 = "dazed", now
		e.model:SetAttribute("Veil", "dazed")
		st = "dazed"
		v.dazedUntil = now + 1.8
	end
	if st == "drift" then
		local pl, r, d = nearestPlayer(pos)
		local goal = v.home
		if r then
			-- keep a dancer's distance: circle the target at ~11 studs
			v.ang += dt * v.spin
			goal = r.Position + Vector3.new(math.cos(v.ang) * 11, 0, math.sin(v.ang) * 11)
			look = (r.Position - pos) * Vector3.new(1, 0, 1)
		end
		local gq = local2(goal)
		gq = Vector2.new(math.clamp(gq.X, -30, 30), math.clamp(gq.Y, 8, 72))
		-- they fear the light: a drift that would cross the beam bends round it (only a seek dares it)
		local gw = at(gq.X, DRIFT_H, gq.Y)
		local bd = beamDist(gw)
		if bd < 5 then
			gw += beamAway(gw) * (5.5 - bd)
		end
		local pd = beamDist(pos)
		if pd < 4 then
			gw += beamAway(pos) * (4.5 - pd) * 2
		end
		gq = local2(gw)
		gq = Vector2.new(math.clamp(gq.X, -30, 30), math.clamp(gq.Y, 8, 72))
		goal = at(gq.X, DRIFT_H + math.sin(now * 1.7 + v.phase) * 0.5, gq.Y)
		pos = pos + (goal - pos) * (1 - math.exp(-dt * 1.8))
		if now > v.nextAct and r then
			-- the possession needs a statue the beam is using, and none taken; otherwise shards
			local target = nil
			if now > v.nextPossess and #s.road > 0 then
				for _, i in s.road do
					if not statues[i]:GetAttribute("Possessed") then
						target = i
						break
					end
				end
			end
			if target then
				v.state, v.t0, v.statue = "seek", now, target
				e.model:SetAttribute("Veil", "seek")
			elseif d < 42 then
				-- three spells, so each fight has a different shape to read: a shard circle where you stand (close),
				-- a crystal lance down a long lane (from range: step sideways), or a starfall of small moon circles
				-- scattered round you that land one after another (keep moving)
				v.state, v.t0 = "cast", now
				v.at = r.Position - Vector3.new(0, 2.5, 0)
				local roll = math.random()
				-- (the veils circle at ~11 studs, so the lance opens at 9; the three come up about equally)
				if d > 9 and roll < 0.38 then
					v.spell = "lance"
					local dir = (v.at - pos) * Vector3.new(1, 0, 1)
					v.dir = if dir.Magnitude > 0.1 then dir.Unit else v.look
					v.from = Vector3.new(pos.X, v.at.Y, pos.Z)
					v.wind = LANCE_WIND
					Combat.telegraphShape("Lance", v.from, v.dir, LANCE_LEN, LANCE_WIND, { width = LANCE_W })
				elseif d > 6 and roll < 0.7 then
					v.spell = "starfall"
					v.spots = {}
					for i = 1, STAR_N do
						local off = if i == 1 then Vector3.zero else Vector3.new(math.random() * 2 - 1, 0, math.random() * 2 - 1).Unit * (3 + math.random() * 5)
						local land = STAR_WIND + (i - 1) * STAR_GAP
						table.insert(v.spots, { at = v.at + off, t = land, done = false })
						Combat.telegraphShape("Moonfall", v.at + off, nil, STAR_R, land)
					end
					v.wind = STAR_WIND + (STAR_N - 1) * STAR_GAP
				else
					v.spell = "glass"
					v.wind = CAST_WIND
					Combat.telegraphShape("Glass", v.at, nil, 5, CAST_WIND)
				end
				e.model:SetAttribute("Veil", "cast")
				e.model:SetAttribute("Spell", v.spell)
			end
			v.nextAct = now + 2.5 + math.random() * 2
		end
	elseif st == "cast" then
		look = (v.at - pos) * Vector3.new(1, 0, 1)
		local el = now - v.t0
		if v.spell == "starfall" then
			for _, sp in v.spots do
				if not sp.done and el >= sp.t then
					sp.done = true
					for _, pl in s.party do
						local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if r and ((r.Position - sp.at) * Vector3.new(1, 0, 1)).Magnitude <= STAR_R + 0.4 then
							Combat.hurtPlayer(pl, math.floor(e.damage * 0.7 + 0.5), sp.at)
						end
					end
				end
			end
		end
		if el >= (v.wind or CAST_WIND) then
			for _, pl in s.party do
				local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if r and v.spell == "lance" then
					-- inside the lane: along it within its length, across it within half its width
					local rel = (r.Position - v.from) * Vector3.new(1, 0, 1)
					local along = rel:Dot(v.dir)
					local across = (rel - v.dir * along).Magnitude
					if along > -1 and along < LANCE_LEN + 1 and across <= LANCE_W / 2 + 0.6 then
						Combat.hurtPlayer(pl, math.floor(e.damage * 1.2 + 0.5), r.Position)
					end
				elseif r and v.spell ~= "starfall" and ((r.Position - v.at) * Vector3.new(1, 0, 1)).Magnitude <= 5.2 then
					Combat.hurtPlayer(pl, e.damage, v.at)
				end
			end
			v.state = "drift"
			e.model:SetAttribute("Veil", "drift")
		end
	elseif st == "seek" then
		local sp = statues[v.statue]
		if not sp or sp:GetAttribute("Possessed") then
			v.state = "drift"
			e.model:SetAttribute("Veil", "drift")
		else
			local goal = sp.Position + Vector3.new(0, 1.2, 0)
			local step = goal - pos
			pos = pos + step.Unit * math.min(step.Magnitude, dt * 16)
			look = step * Vector3.new(1, 0, 1)
			if step.Magnitude < 0.6 then
				v.state, v.t0 = "possess", now
				v.hits = 0
				v.nextTwist = now + 1.2
				sp:SetAttribute("Possessed", true)
				e.model:SetAttribute("Veil", "possess")
				M.say("A Shardveil slips into " .. M.NAMES[v.statue] .. "! Strike the statue to throw it out.")
			end
		end
	elseif st == "possess" then
		local sp = statues[v.statue]
		pos = sp.Position + Vector3.new(0, 1.2, 0)
		if now >= v.nextTwist then
			-- it turns its statue off the road: one or two steps, either way
			local f = sp:GetAttribute("Facing") or 0
			local step = (if math.random() < 0.5 then 1 else -1) * (if math.random() < 0.3 then 2 else 1)
			sp:SetAttribute("Facing", (f + step) % 8)
			v.nextTwist = now + 3.2
		end
		if now - v.t0 > 12 then
			M.eject(e)
		end
	elseif st == "dazed" then
		-- reeling: sinks a little and hangs open for blows
		pos = pos + (Vector3.new(pos.X, L.ORIGIN.Y + 1.8, pos.Z) - pos) * (1 - math.exp(-dt * 4))
		if v.push then
			-- flung clear of the light, easing to a stop
			local k = 1 - math.exp(-dt * 5)
			pos += v.push * k
			v.push *= (1 - k)
			if v.push.Magnitude < 0.05 then
				v.push = nil
			end
			local q = local2(pos)
			q = Vector2.new(math.clamp(q.X, -30, 30), math.clamp(q.Y, 8, 72))
			pos = at(q.X, pos.Y - L.ORIGIN.Y, q.Y)
		end
		if now > (v.dazedUntil or 0) then
			v.state = "drift"
			e.model:SetAttribute("Veil", "drift")
		end
	end
	if look.Magnitude > 0.05 then
		v.look = v.look:Lerp(look.Unit, 1 - math.exp(-dt * 6))
	end
	e.pos = pos
	e.root.CFrame = CFrame.lookAt(pos, pos + v.look)
end

local function veilGuard(e, player)
	local v = e.veil
	if e.beamHit or v.state == "dazed" then
		return nil
	end
	if v.state == "possess" then
		return "inside" -- the blows count on the statue instead
	end
	local r = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if r then
		local to = (r.Position - e.pos) * Vector3.new(1, 0, 1)
		if to.Magnitude > 0.1 and to.Unit:Dot(v.look) > 0.25 then
			return "mirror"
		end
	end
	return nil
end

local function spawnVeil(i: number)
	-- somewhere round the hall that's out of the beam (a Shardveil born in the light would only burn)
	local a, home
	for _ = 1, 12 do
		a = (i / 3) * math.pi * 2 + math.random() * 6.283
		home = at(math.cos(a) * 26, DRIFT_H, 40 + math.sin(a) * 26)
		if not inBeam(home) then
			break
		end
	end
	local e = Combat.spawnEnemy("Shardveil", home, home, { zone = zone })
	e.pos = home
	e.veil = {
		state = "drift",
		home = home,
		ang = a,
		spin = (if i % 2 == 0 then 1 else -1) * 0.45,
		phase = math.random() * 6,
		look = Vector3.zAxis,
		nextAct = os.clock() + 3 + i,
		nextPossess = os.clock() + 8 + i * 4,
	}
	e.model:SetAttribute("Veil", "drift")
	e.brain = veilBrain
	e.guard = veilGuard
	return e
end

function M.eject(e)
	local v = e.veil
	if v.state ~= "possess" then
		return
	end
	local sp = statues[v.statue]
	sp:SetAttribute("Possessed", false)
	v.state, v.t0 = "dazed", os.clock()
	v.dazedUntil = os.clock() + 3.5
	v.nextPossess = os.clock() + 14
	e.pos = sp.Position + Vector3.new(0, 1.5, 0) + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit * 3
	e.model:SetAttribute("Veil", "dazed")
end

---------------------------------------------------------------------------------------------------
-- set up, run, reset

M.say = function(_text: string) end
M.damage = function(_e, _amount: number, _pl: Player) end

local function statueAt(i: number): Vector3
	local c = M.STATUES[i]
	return at(c.X, 0, c.Y)
end

function M.init(sanctumFolder: Folder, propsFolder: Folder)
	sanctum = sanctumFolder
	z0 = L.room("Mirrors").z0
	folder = Instance.new("Folder")
	folder.Name = "Mirrors"
	folder.Parent = propsFolder
	for i = 1, #M.STATUES do
		local p = Instance.new("Part")
		p.Name = "MirrorStatue" .. i
		p.Shape = Enum.PartType.Cylinder
		p.Anchored = true
		p.CanTouch = false
		p.CanQuery = false -- the beam meets the mirror itself (traced), not this body
		p.Transparency = 1
		p.Size = Vector3.new(4.4, 2.6, 2.6) -- a cylinder's axis is X: stood upright below
		p.CFrame = CFrame.new(statueAt(i) + Vector3.new(0, 2.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		p:SetAttribute("Facing", M.START[i])
		p:SetAttribute("Index", i)
		for _, spec in { { "TurnRight", "Turn right", Enum.KeyCode.E, Enum.KeyCode.ButtonX }, { "TurnLeft", "Turn left", Enum.KeyCode.R, Enum.KeyCode.ButtonY } } do
			local pr = Instance.new("ProximityPrompt")
			pr.Name = spec[1]
			pr.ActionText = spec[2]
			pr.ObjectText = M.NAMES[i]
			pr.KeyboardKeyCode = spec[3]
			pr.GamepadKeyCode = spec[4]
			pr.HoldDuration = 0.2
			pr.MaxActivationDistance = 9
			pr.RequiresLineOfSight = false
			pr.Enabled = false
			pr.Parent = p
		end
		p.Parent = folder
		statues[i] = p
	end
	-- the secret alcove's mirror door (it slides into the wall when the star is lit)
	local mf = man()
	local sd = mf and mf.anchors.SecretDoor
	if sd then
		door = Instance.new("Part")
		door.Name = "SecretMirrorDoor"
		door.Anchored = true
		door.CanTouch = false
		door.Material = Enum.Material.Glass
		door.Reflectance = 0.35
		door.Color = Color3.fromRGB(150, 140, 210)
		door.Transparency = 0.15
		door.Size = Vector3.new(4.4, 4.2, 0.3)
		-- the alcove faces north-west into the room (side 7 of the octagon: outward normal south-east)
		local c = at(sd.X, 2.1, sd.Z)
		door.CFrame = CFrame.lookAt(c, c + Vector3.new(-1, 0, 1)) -- facing into the room
		door.Parent = folder
	end
	zone = { center = at(0, 0, 40), radius = 40, leash = 80, arena = true, rect = L.rect("Mirrors", 1.5) }
	Combat.Zones.SanctumMirrors = zone
	M.reset()
end

M.statues = statues

function M.reset()
	if zone then
		Combat.clearZone(zone)
	end
	s = nil
	for i, p in statues do
		p:SetAttribute("Facing", M.START[i])
		p:SetAttribute("Possessed", false)
		for _, pr in p:GetChildren() do
			if pr:IsA("ProximityPrompt") then
				pr.Enabled = false
			end
		end
	end
	if door and sanctum then
		local mf = man()
		local sd = mf and mf.anchors.SecretDoor
		if sd then
			local c = at(sd.X, 2.1, sd.Z)
			door.CFrame = CFrame.lookAt(c, c + Vector3.new(-1, 0, 1))
			door.CanCollide = true
		end
	end
	if sanctum then
		sanctum:SetAttribute("MirrorBeam", nil)
		sanctum:SetAttribute("MirrorCharge", 0)
		sanctum:SetAttribute("MirrorSecret", false)
	end
end

function M.begin(party: { Player })
	s = { party = party, charge = 0, solved = false, secret = false, veils = {}, respawnAt = {}, road = {}, pts = nil }
	for _, p in statues do
		for _, pr in p:GetChildren() do
			if pr:IsA("ProximityPrompt") then
				pr.Enabled = true
			end
		end
	end
	local n = M.SHARDVEILS + math.floor((#party - 1) / 2)
	for i = 1, n do
		s.veils[i] = spawnVeil(i)
	end
end

function M.active(): boolean
	return s ~= nil and not s.solved
end

-- a party member turns statue i one step (dir +1 counter-clockwise = "left", -1 = "right")
function M.turn(i: number, dir: number, pl: Player): boolean
	if not s or s.solved then
		return false
	end
	local p = statues[i]
	if p:GetAttribute("Possessed") then
		-- a possessed statue fights the hand: the turn becomes a blow on the Shardveil inside
		for _, e in s.veils do
			if e.veil and e.veil.statue == i and e.veil.state == "possess" and Combat.isAlive(e) then
				e.veil.hits += 1
				if e.veil.hits >= 3 then
					M.eject(e)
				end
				return false
			end
		end
		p:SetAttribute("Possessed", false)
	end
	p:SetAttribute("Facing", ((p:GetAttribute("Facing") or 0) + dir) % 8)
	s.lastTurner = pl
	return true
end

-- a sword blow that lands on a statue's part (Combat calls nothing for props: the client sends the prompt instead);
-- kept for the dev hook and for abilities that hit props
function M.strikeStatue(i: number)
	if not s then
		return
	end
	for _, e in s.veils do
		if e.veil and e.veil.statue == i and e.veil.state == "possess" then
			e.veil.hits += 1
			if e.veil.hits >= 3 then
				M.eject(e)
			end
		end
	end
end

-- run every 0.1 s by SanctumRun while the party is in the room; returns "solved" once, "secret" once
function M.tick(dt: number): string?
	if not s then
		return nil
	end
	s.road = {}
	local pts, ending = trace()
	s.pts = pts
	publish(pts, ending)
	local event = nil
	if ending == "secret" and not s.secret then
		s.secret = true
		sanctum:SetAttribute("MirrorSecret", true)
		if door then
			door.CanCollide = false
			-- it sinks slowly into the floor
			TweenService:Create(door, TweenInfo.new(2.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = door.CFrame * CFrame.new(0, -4.3, 0) }):Play()
		end
		event = "secret"
	end
	if not s.solved then
		if ending == "seal" then
			s.charge = math.min(1, s.charge + dt / M.HOLD)
		else
			s.charge = math.max(0, s.charge - dt / M.DECAY)
		end
		sanctum:SetAttribute("MirrorCharge", math.floor(s.charge * 100 + 0.5) / 100)
		if s.charge >= 1 then
			s.solved = true
			for _, e in s.veils do
				if e.veil and e.veil.state == "possess" then
					statues[e.veil.statue]:SetAttribute("Possessed", false)
				end
			end
			task.delay(1.2, function()
				if zone then
					Combat.clearZone(zone)
				end
			end)
			event = "solved"
		end
		-- the dead come back while the trial runs
		local now = os.clock()
		for i, e in s.veils do
			if not Combat.isAlive(e) then
				if e.veil and e.veil.state == "possess" then
					statues[e.veil.statue]:SetAttribute("Possessed", false)
					e.veil.state = "gone"
				end
				s.respawnAt[i] = s.respawnAt[i] or now + M.RESPAWN
				if now >= s.respawnAt[i] then
					s.respawnAt[i] = nil
					s.veils[i] = spawnVeil(i)
				end
			end
		end
	end
	return event
end

function M.goal(): string
	if not s then
		return ""
	end
	if s.solved then
		return "The Moon Seal is full. The north door stands open."
	end
	local pct = math.floor(s.charge * 100 + 0.5)
	if pct > 0 then
		return string.format("Hold the moonbeam on the Moon Seal! Charge %d%%. Shardveils turn the statues: strike them from behind, or burn them in the beam.", pct)
	end
	return "Turn the moon attendants to carry the beam to the Moon Seal before the north door."
end

function M.stats(): any
	if not s then
		return nil
	end
	local facings = {}
	for i, p in statues do
		facings[i] = p:GetAttribute("Facing")
	end
	local veils = {}
	for _, e in s.veils do
		table.insert(veils, if Combat.isAlive(e) then e.veil.state else "dead")
	end
	return { solved = s.solved, charge = s.charge, secret = s.secret, beam = sanctum:GetAttribute("MirrorBeam"), facings = facings, veils = veils }
end

function M.devSet(facings: { number })
	for i, f in facings do
		if statues[i] then
			statues[i]:SetAttribute("Facing", f % 8)
		end
	end
end

return M
