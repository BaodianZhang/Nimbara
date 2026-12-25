--!nonstrict
-- DungeonProbe: a test player fights through a Moonwell Sanctum room and reports how every monster moved and
-- fought. Studio dev tool, installed as ServerStorage.NimbaraDev.DungeonProbe; run from execute_luau on the Server
-- of a running playtest (NimbaraMode = moonveil), after SanctumDev "devStart":
--
--   local P = require(game.ServerStorage.NimbaraDev.DungeonProbe:Clone())
--   print(P.room("Gallery", 40))        -- walk in, fight for 40 s, report per monster kind
--
-- Each 0.2 s it samples every monster in Raid.Enemies: height over the floor under it (raycast), speed between
-- samples (teleport-like jumps), whether it is inside its room, how long it stood still while the player was near
-- and alive, and its HP. The test player is kept near the nearest monster, faces it and swings its sword through
-- the live Combat module (ServerStorage.NimbaraDebug "call" Combat.attack), and is healed when below half, with
-- the damage it took counted. Flags (per kind):
--   FLOAT    a ground monster more than 1.5 studs over its floor for over 20% of samples (flyers are allowed)
--   BURIED   its root under the floor
--   ESCAPE   samples outside the room
--   JUMP     a step faster than 90 studs/s (a snap, not a dash)
--   STUCK    still for 6 s+ while the player was out of its reach but within 30 studs
--   HARMLESS dealt no damage in the whole run
--   UNHURT   took no damage although the player landed hits
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local P = {}
local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
local Config = require(ReplicatedStorage.Nimbara.Config)

local function enemies(): { Model }
	local raid = workspace:FindFirstChild("Raid")
	local en = raid and raid:FindFirstChild("Enemies")
	local out = {}
	for _, m in (en and en:GetChildren() or {}) do
		if m:IsA("Model") and m:FindFirstChild("Root") and L.inside((m.Root :: BasePart).Position, 30) then
			table.insert(out, m)
		end
	end
	return out
end

local function floorUnder(pos: Vector3, ignore: { Instance }): number?
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -60, 0), rp)
	return hit and hit.Position.Y
end

local function inRoom(id: string, p: Vector3): boolean
	local r = L.room(id)
	if not r then
		return true
	end
	local o = p - L.ORIGIN
	return o.X > r.x0 - 1 and o.X < r.x1 + 1 and o.Z > r.z0 - 1 and o.Z < r.z1 + 1 and o.Y > -12 and o.Y < L.WALL_H + 40
end

local function rel(p: Vector3): string
	local o = p - L.ORIGIN
	return string.format("(%.0f, %.1f, %.0f)", o.X, o.Y, o.Z)
end

local function note(s, what: string, p: Vector3, extra: string)
	s.ex[what] = s.ex[what] or {}
	if #s.ex[what] < 3 then
		table.insert(s.ex[what], rel(p) .. " " .. extra)
	end
end

function P.room(id: string, seconds: number?, opts: any?): string
	opts = opts or {}
	seconds = seconds or 40
	local pl = Players:GetPlayers()[1]
	local dbg = ServerStorage:FindFirstChild("NimbaraDebug")
	local hum = pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
	local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
	assert(hum and hrp and dbg, "no player or debug hook")
	pl:SetAttribute("Armed", true)
	pcall(function()
		dbg:Invoke("call", "Combat", "draw", true)
	end)
	local r = L.room(id)
	pl.Character:PivotTo(CFrame.new(L.at(0, 4, r.z0 + 8)))
	task.wait(opts.settle or 3)
	local stats = {}
	local last = {}
	local still = {}
	local dmgTaken, swings, hits = 0, 0, 0
	local home = {}
	local prevHp = hum.Health
	local t0 = os.clock()
	local nextSwing = 0
	local ignore = {}
	local deaths = 0
	while os.clock() - t0 < seconds do
		local now = os.clock()
		-- the character can die and respawn mid-run: follow the current one
		local ch = pl.Character
		local h2 = ch and ch:FindFirstChildOfClass("Humanoid")
		local r2 = ch and ch:FindFirstChild("HumanoidRootPart")
		if not (h2 and r2 and h2.Health > 0) then
			if hum and hum.Health <= 0 and hum ~= h2 then
				deaths += 1
				hum = nil
			end
			task.wait(0.5)
			continue
		end
		if h2 ~= hum then
			if hum then
				deaths += 1
			end
			hum, hrp = h2, r2
			prevHp = hum.Health
			pl.Character:PivotTo(CFrame.new(L.at(0, 4, r.z0 + 8)))
		end
		if hum.Health < prevHp then
			dmgTaken += prevHp - hum.Health
		end
		if hum.Health < hum.MaxHealth * 0.7 then
			hum.Health = hum.MaxHealth
		end
		prevHp = hum.Health
		local list = enemies()
		ignore = { pl.Character }
		for _, m in list do
			table.insert(ignore, m)
		end
		local nearest, nd = nil, math.huge
		for _, m in list do
			local root = m.Root :: BasePart
			-- a monster belongs to this room's report only if it was first seen inside the room
			if home[m] == nil then
				home[m] = inRoom(id, root.Position)
			end
			if not home[m] then
				continue
			end
			local kind = m.Name
			local def = Config.Enemies[kind] or {}
			local s = stats[kind]
			if not s then
				s = { ex = {}, n = 0, samples = 0, float = 0, buried = 0, escape = 0, jump = 0, maxSpeed = 0, stuck = 0, hpDrop = 0, seen = {}, maxH = -99, minH = 99, flyer = def.ground == false }
				stats[kind] = s
			end
			if not s.seen[m] then
				s.seen[m] = { hp0 = m:GetAttribute("HP") }
				s.n += 1
			end
			s.samples += 1
			local p = root.Position
			local fl = floorUnder(p, ignore)
			if fl then
				local h = p.Y - fl - root.Size.Y / 2
				s.maxH = math.max(s.maxH, h)
				s.minH = math.min(s.minH, h)
				if not s.flyer and h > 1.5 then
					s.float += 1
					note(s, "float", p, string.format("%.1f over floor", h))
				end
				if p.Y < fl - 0.5 then
					s.buried += 1
					note(s, "buried", p, string.format("root %.1f under floor", fl - p.Y))
				end
			end
			if not inRoom(id, p) then
				s.escape += 1
				note(s, "escape", p, "")
			end
			local lp = last[m]
			if lp then
				local v = (p - lp).Magnitude / 0.2
				s.maxSpeed = math.max(s.maxSpeed, v)
				if v > 90 then
					s.jump += 1
					note(s, "jump", p, string.format("%.0f studs/s from %s", v, rel(lp)))
				end
				local dPl = (hrp.Position - p).Magnitude
				-- standing still counts only while the player is out of its reach but near (a monster already
				-- trading blows at melee range has no reason to move)
				local reachD = root.Size.X / 2 + 6
				if v < 0.3 and dPl < 30 and dPl > reachD then
					still[m] = (still[m] or 0) + 0.2
					if still[m] >= 6 then
						s.stuck += 1
						still[m] = -999 -- count once
					end
				elseif v >= 0.3 then
					still[m] = 0
				end
			end
			last[m] = p
			local hp = m:GetAttribute("HP")
			if hp and s.seen[m].hp0 then
				s.seen[m].last = hp
			end
			local d = (hrp.Position - p).Magnitude
			-- only fight from solid ground: below minFloor (the Cistern's water) a real player would not stand
			local fl0 = floorUnder(p, ignore)
			local dry = opts.minFloor == nil or (fl0 ~= nil and fl0 >= L.ORIGIN.Y + opts.minFloor)
			if dry and d < nd and (hp == nil or hp > 0) and inRoom(id, p) then
				nearest, nd = m, d
			end
		end
		-- fight: stand by the nearest monster (on its floor, 5 studs off), face it and swing
		if nearest and now >= nextSwing and not opts.noFight then
			local p = (nearest.Root :: BasePart).Position
			local fl = floorUnder(p, ignore) or (L.ORIGIN.Y)
			local away = Vector3.new(hrp.Position.X - p.X, 0, hrp.Position.Z - p.Z)
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			local reachR = ((nearest.Root :: BasePart).Size.X / 2) + 3.5
			local stand = Vector3.new(p.X, fl + 3, p.Z) + away * reachR
			if (hrp.Position - stand).Magnitude > 3 then
				pl.Character:PivotTo(CFrame.lookAt(stand, Vector3.new(p.X, stand.Y, p.Z)))
			end
			local dir = Vector3.new(p.X - stand.X, 0, p.Z - stand.Z).Unit
			local ok, did, h = pcall(function()
				return dbg:Invoke("call", "Combat", "attack", dir, false)
			end)
			if ok and did then
				swings += 1
				hits += (h or 0)
			end
			nextSwing = now + 0.45
		end
		task.wait(0.2)
	end
	local out = { string.format("%s: %.0f s, %d swings, %d hits, player took %.0f damage, died %d", id, seconds, swings, hits, dmgTaken, deaths) }
	for kind, s in stats do
		local dropped = 0
		for _, rec in s.seen do
			if rec.hp0 and rec.last then
				dropped += math.max(0, rec.hp0 - rec.last)
			end
		end
		local flags = {}
		if s.float > s.samples * 0.2 then
			table.insert(flags, "FLOAT")
		end
		if s.buried > 0 then
			table.insert(flags, "BURIED")
		end
		if s.escape > 0 then
			table.insert(flags, "ESCAPE")
		end
		if s.jump > 0 then
			table.insert(flags, "JUMP")
		end
		if s.stuck > 0 then
			table.insert(flags, "STUCK")
		end
		if hits > 0 and dropped == 0 then
			table.insert(flags, "UNHURT")
		end
		table.insert(out, string.format("  %-13s x%d  height %.1f..%.1f  max speed %.0f  float %d buried %d escape %d jump %d stuck %d  hp lost %d  %s",
			kind, s.n, s.minH, s.maxH, s.maxSpeed, s.float, s.buried, s.escape, s.jump, s.stuck, dropped, table.concat(flags, " ")))
		for what, list in s.ex do
			table.insert(out, "      " .. what .. ": " .. table.concat(list, "; "))
		end
	end
	if dmgTaken == 0 and next(stats) then
		table.insert(out, "  HARMLESS: nothing hurt the player")
	end
	return table.concat(out, "\n")
end

return P
