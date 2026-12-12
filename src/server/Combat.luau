-- Combat: player health and gear, melee attacks, Mistlings, and the weekly Gale Warden raid on the
-- Gale Spire island. Everything that deals or takes damage is decided here on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local StarterPlayer = game:GetService("StarterPlayer")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)

local Combat = {}
local Remotes
local CC = Config.Combat
local RAID_CENTER = Vector3.new(0, Config.IslandTopY, -190)
local RAID_RADIUS = 46
local rng = Random.new()

local raidFolder = Instance.new("Folder")
raidFolder.Name = "Raid"
local enemyFolder = Instance.new("Folder")
enemyFolder.Name = "Enemies"
enemyFolder.Parent = raidFolder

local enemies = {} -- [Model] = record
local lastSwing: { [Player]: number } = {}
local lastEat: { [Player]: number } = {}
local lastHurt: { [Player]: number } = {}
local boss = nil -- active boss record
local bossCooldownUntil = 0

local function ground(p: Vector3): Vector3
	return IslandService.groundAt(p)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function inRaidZone(pos: Vector3): boolean
	return flat(pos - RAID_CENTER).Magnitude < RAID_RADIUS + 6 and math.abs(pos.Y - RAID_CENTER.Y) < 60
end

local function aliveRoot(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return root, hum
	end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Player health and gear
function Combat.maxHealth(player: Player): number
	local data = DataService.get(player)
	if not data then
		return CC.BaseHealth
	end
	local armor = Config.Items[data.gear.armor]
	return CC.BaseHealth + (if armor and armor.armor then armor.armor else 0) + CC.HealthPerLevel * (data.skills.Combat.level - 1)
end

local function weaponOf(player: Player): string?
	local data = DataService.get(player)
	if not data then
		return nil
	end
	local w = data.gear.weapon
	if w ~= "" and (data.inv[w] or 0) > 0 then
		return w
	end
	return nil
end

local function applyHealth(player: Player)
	local _, hum = aliveRoot(player)
	if not hum then
		return
	end
	local max = Combat.maxHealth(player)
	if math.abs(hum.MaxHealth - max) > 0.5 then
		local frac = hum.Health / hum.MaxHealth
		hum.MaxHealth = max
		hum.Health = math.min(max, math.max(1, frac * max))
	end
end

-- Holds the equipped weapon in the right hand while on the Gale Spire.
local function updateHeldWeapon(player: Player)
	local char = player.Character
	local hand = char and char:FindFirstChild("RightHand")
	if not hand then
		return
	end
	local want = if player:GetAttribute("InRaid") then weaponOf(player) else nil
	local current = char:FindFirstChild("Weapon")
	if current and current:GetAttribute("Id") == want then
		return
	end
	if current then
		current:Destroy()
	end
	if want then
		local w = Models.weapon(want)
		w:SetAttribute("Id", want)
		w:PivotTo(hand.CFrame)
		local grip = Instance.new("Motor6D")
		grip.Name = "WeaponGrip"
		grip.Part0 = hand
		grip.Part1 = w.PrimaryPart
		grip.C0 = CFrame.new(0, -0.25, -0.1) * CFrame.Angles(math.rad(-90), 0, 0)
		grip.Parent = hand
		w.Parent = char
		w.Destroying:Connect(function()
			grip:Destroy()
		end)
	end
end

function Combat.equip(player: Player, id)
	local data = DataService.get(player)
	local def = type(id) == "string" and Config.Items[id]
	if not def or not (def.weapon or def.armor or def.tool) then
		return false, "Can't equip that"
	end
	if (data.inv[id] or 0) <= 0 then
		return false, "You don't have one"
	end
	local slot = if def.weapon then "weapon" elseif def.tool then def.tool else "armor"
	data.gear[slot] = if data.gear[slot] == id then "" else id
	applyHealth(player)
	updateHeldWeapon(player)
	Progress.notify(player, if data.gear[slot] == "" then def.name .. " unequipped" else def.name .. " equipped", "info")
	Progress.push(player)
	return true
end

function Combat.eat(player: Player, id)
	local data = DataService.get(player)
	local root, hum = aliveRoot(player)
	if not root then
		return false, "Can't eat right now"
	end
	if os.clock() - (lastEat[player] or 0) < CC.EatCooldown then
		return false, "Still chewing..."
	end
	if hum.Health >= hum.MaxHealth then
		return false, "You're already at full health"
	end
	if type(id) ~= "string" then
		-- best food that doesn't waste much: the smallest heal that covers the missing health, else the biggest
		local missing = hum.MaxHealth - hum.Health
		local best, bestHeal = nil, 0
		for item, n in data.inv do
			local def = Config.Items[item]
			if n > 0 and def and def.heal then
				local better = if bestHeal >= missing then def.heal >= missing and def.heal < bestHeal else def.heal > bestHeal
				if not best or better then
					best, bestHeal = item, def.heal
				end
			end
		end
		id = best
	end
	local def = id and Config.Items[id]
	if not def or not def.heal or (data.inv[id] or 0) <= 0 then
		return false, "No food - craft Berry Tarts or Sunroot Stew"
	end
	lastEat[player] = os.clock()
	Progress.addItem(player, id, -1)
	hum.Health = math.min(hum.MaxHealth, hum.Health + def.heal)
	Remotes.Combat:FireAllClients("heal", root.Position + Vector3.new(0, 3, 0), def.heal)
	return true
end

local function hurtPlayer(player: Player, amount: number, from: Vector3?)
	local root, hum = aliveRoot(player)
	if not root then
		return
	end
	lastHurt[player] = os.clock()
	hum:TakeDamage(amount)
	-- the client owns its character's physics, so it applies the knock-back itself
	Remotes.Combat:FireClient(player, "hurt", amount, from)
	Remotes.Combat:FireAllClients("dmgPlayer", root.Position + Vector3.new(0, 3, 0), amount)
end

---------------------------------------------------------------------------------------------------
-- Enemies
local function floatHeight(pos: Vector3): number
	return ground(pos).Y + 3.6
end

local function spawnMistling(pos: Vector3, home: Vector3)
	local cf = CFrame.new(Vector3.new(pos.X, floatHeight(pos), pos.Z))
	local m = Models.mistling(enemyFolder, cf)
	local def = Config.Enemies.Mistling
	m:SetAttribute("HP", def.hp)
	m:SetAttribute("MaxHP", def.hp)
	local e = {
		kind = "Mistling",
		model = m,
		root = m.PrimaryPart,
		hp = def.hp,
		max = def.hp,
		pos = cf.Position,
		home = home,
		nextAttack = 0,
		wanderTo = nil,
		phase = rng:NextNumber(0, 6),
		hitters = {},
	}
	enemies[m] = e
	return e
end

local function rewardKill(e, killer: Player?)
	if e.kind == "Mistling" then
		local def = Config.Enemies.Mistling
		for player in e.hitters do
			if player.Parent then
				Progress.addXP(player, "Combat", def.xp)
				Progress.addCoins(player, def.coins)
				Progress.addItem(player, "MistEssence", rng:NextInteger(def.essence[1], def.essence[2]))
				Progress.challenge(player, "defeat", 1)
				local data = DataService.get(player)
				if data then
					data.stats.defeated += 1
				end
			end
		end
	end
end

local function killEnemy(e)
	enemies[e.model] = nil
	Remotes.Combat:FireAllClients("poof", e.root.Position, if e.kind == "Mistling" then 1 else 3)
	e.model:Destroy()
end

local finishBoss -- forward

local function damageEnemy(e, amount: number, player: Player)
	if e.hp <= 0 then
		return
	end
	amount = math.floor(amount + 0.5)
	e.hp -= amount
	e.hitters[player] = (e.hitters[player] or 0) + amount
	e.model:SetAttribute("HP", math.max(0, e.hp))
	Remotes.Combat:FireAllClients("hit", e.root.Position + Vector3.new(rng:NextNumber(-1, 1), if e.kind == "Boss" then 7 else 2.5, rng:NextNumber(-1, 1)), amount)
	Progress.addXP(player, "Combat", math.max(1, math.floor(amount * CC.XPPerDamage)))
	if e.kind == "Mistling" then
		e.target = player -- turn on whoever hit it
		-- small knock back
		local root = aliveRoot(player)
		if root then
			e.pos += flat(e.pos - root.Position).Unit * 1.5
		end
	end
	if e.hp <= 0 then
		if e.kind == "Boss" then
			finishBoss(true)
		else
			rewardKill(e, player)
			killEnemy(e)
		end
	end
end

function Combat.attack(player: Player)
	local root = aliveRoot(player)
	if not root then
		return false
	end
	local now = os.clock()
	if now - (lastSwing[player] or 0) < CC.SwingCooldown - 0.05 then
		return false
	end
	lastSwing[player] = now
	local data = DataService.get(player)
	local w = weaponOf(player)
	local base = if w then Config.Items[w].weapon else CC.FistDamage
	local dmg = base * (1 + CC.DamagePerLevel * (data.skills.Combat.level - 1))
	local look = flat(root.CFrame.LookVector).Unit
	local hits = 0
	local maxHits = if w == "GaleBlade" or w == "StormBlade" then 3 else 2
	-- nearest enemies in front of the player first
	local candidates = {}
	for _, e in enemies do
		local reach = CC.Reach + (if e.kind == "Boss" then 6 else 1.5)
		local to = flat(e.root.Position - root.Position)
		local dist = to.Magnitude
		local vertical = math.abs(e.root.Position.Y - root.Position.Y)
		if dist <= reach and vertical < (if e.kind == "Boss" then 16 else 8) and (dist < 3 or to.Unit:Dot(look) > 0.1) then
			table.insert(candidates, { e = e, d = dist })
		end
	end
	table.sort(candidates, function(a, b)
		return a.d < b.d
	end)
	for _, c in candidates do
		if hits >= maxHits then
			break
		end
		hits += 1
		local crit = rng:NextNumber() < 0.1
		damageEnemy(c.e, if crit then dmg * 1.5 else dmg, player)
	end
	Remotes.Combat:FireAllClients("swing", player)
	return true, hits
end

local function nearestPlayer(pos: Vector3, maxDist: number)
	local best, bestD = nil, maxDist
	for _, p in Players:GetPlayers() do
		local root = aliveRoot(p)
		if root and inRaidZone(root.Position) then
			local d = (root.Position - pos).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best, bestD
end

local function stepMistling(e, dt: number, now: number)
	local def = Config.Enemies.Mistling
	local targetRoot = e.target and aliveRoot(e.target)
	if not targetRoot or not inRaidZone(targetRoot.Position) or (targetRoot.Position - e.pos).Magnitude > def.aggro * 1.5 then
		e.target = nil
		targetRoot = nil
		local p = nearestPlayer(e.pos, def.aggro)
		if p then
			e.target = p
			targetRoot = aliveRoot(p)
		end
	end
	local goal
	if targetRoot then
		local to = flat(targetRoot.Position - e.pos)
		if to.Magnitude > def.range - 1 then
			goal = targetRoot.Position - to.Unit * (def.range - 1.5)
		end
		if to.Magnitude <= def.range + 0.5 and now >= e.nextAttack then
			e.nextAttack = now + def.cooldown
			hurtPlayer(e.target, def.damage, e.pos)
			e.lunge = now
		end
	else
		if not e.wanderTo or flat(e.wanderTo - e.pos).Magnitude < 2 then
			local a = rng:NextNumber(0, math.pi * 2)
			e.wanderTo = e.home + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(2, 9)
		end
		goal = e.wanderTo
	end
	local speed = if targetRoot then def.speed else def.speed * 0.35
	if goal then
		local to = flat(goal - e.pos)
		if to.Magnitude > 0.05 then
			e.pos += to.Unit * math.min(to.Magnitude, speed * dt)
		end
	end
	-- stay over the island
	local fromCenter = flat(e.pos - RAID_CENTER)
	if fromCenter.Magnitude > RAID_RADIUS - 4 then
		e.pos = RAID_CENTER + fromCenter.Unit * (RAID_RADIUS - 4) + Vector3.new(0, e.pos.Y - RAID_CENTER.Y, 0)
	end
	local y = floatHeight(e.pos) + math.sin(now * 2.2 + e.phase) * 0.5
	e.pos = Vector3.new(e.pos.X, y, e.pos.Z)
	local face = if targetRoot then flat(targetRoot.Position - e.pos) else flat((goal or e.pos + Vector3.zAxis) - e.pos)
	local cf = if face.Magnitude > 0.1 then CFrame.lookAt(e.pos, e.pos + face) else CFrame.new(e.pos) * (e.root.CFrame - e.root.Position)
	if e.lunge and now - e.lunge < 0.25 then
		cf *= CFrame.new(0, 0, -math.sin((now - e.lunge) / 0.25 * math.pi) * 1.6)
	end
	e.root.CFrame = cf
end

---------------------------------------------------------------------------------------------------
-- The Gale Warden raid
local function raidPlayers()
	local list = {}
	for _, p in Players:GetPlayers() do
		local root = aliveRoot(p)
		if root and inRaidZone(root.Position) then
			table.insert(list, p)
		end
	end
	return list
end

local function telegraphAt(pos: Vector3, radius: number, duration: number)
	local t = Models.telegraph(raidFolder, ground(pos), radius)
	t.Size = Vector3.new(0.12, 1, 1)
	TweenService:Create(t, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = Vector3.new(0.12, radius * 2, radius * 2), Transparency = 0.4 }):Play()
	task.delay(duration + 0.15, function()
		t:Destroy()
	end)
	return t
end

local function spawnBoss(summoner: Player)
	local present = raidPlayers()
	local n = math.max(1, #present)
	local hp = math.floor(Config.Raid.BaseHealth * (1 + Config.Raid.HealthPerExtraPlayer * (n - 1)))
	local pos = ground(RAID_CENTER) + Vector3.new(0, 11, 0)
	local m = Models.warden(enemyFolder, CFrame.new(pos) * CFrame.Angles(0, math.pi, 0))
	m.Name = "Boss"
	m:SetAttribute("HP", hp)
	m:SetAttribute("MaxHP", hp)
	m:SetAttribute("BossName", Config.Raid.Boss)
	local now = os.clock()
	boss = {
		kind = "Boss",
		model = m,
		root = m.PrimaryPart,
		hp = hp,
		max = hp,
		pos = pos,
		hitters = {},
		nextSlam = now + 5,
		nextVolley = now + 8,
		nextMelee = now + 2,
		addsSpawned = 0,
		emptySince = nil,
		action = nil,
		started = now,
	}
	enemies[m] = boss
	for _, p in present do
		Progress.notify(p, string.format("The %s awakens! (%d raider%s)", Config.Raid.Boss, n, if n == 1 then "" else "s"), "challenge")
	end
	Remotes.Combat:FireAllClients("bossStart", m)
	-- rise out of the clouds
	boss.pos = pos - Vector3.new(0, 14, 0)
	boss.rising = now
end

function finishBoss(won: boolean)
	local b = boss
	if not b then
		return
	end
	boss = nil
	enemies[b.model] = nil
	bossCooldownUntil = os.clock() + 20
	if won then
		local week = Config.weekIndex()
		for player, dealt in b.hitters do
			local data = DataService.get(player)
			if player.Parent and data and dealt > 0 then
				if data.raid.week ~= week then
					data.raid = { week = week, cleared = false }
				end
				data.stats.raids += 1
				if not data.raid.cleared then
					data.raid.cleared = true
					local r = Config.Raid.FirstClear
					Progress.addCoins(player, r.coins)
					Progress.addShards(player, r.shards)
					Progress.addItem(player, "WardenCore", r.cores)
					Progress.addXP(player, "Combat", r.xp)
					Progress.notify(player, string.format("Gale Warden defeated! Weekly reward: +%d coins, +%d Sky Shards, +%d Warden Cores", r.coins, r.shards, r.cores), "reward")
				else
					local r = Config.Raid.Repeat
					Progress.addCoins(player, r.coins)
					Progress.addXP(player, "Combat", r.xp)
					Progress.notify(player, string.format("Gale Warden defeated again! +%d coins (weekly reward already claimed)", r.coins), "reward")
				end
			end
		end
		Remotes.Combat:FireAllClients("poof", b.root.Position, 6)
		-- crumble: drop the welded body as loose debris for a moment
		for _, d in b.model:GetDescendants() do
			if d:IsA("WeldConstraint") then
				d:Destroy()
			elseif d:IsA("BasePart") and d ~= b.root then
				d.CanCollide = true
				d.Anchored = false
			end
		end
		task.delay(4, function()
			b.model:Destroy()
		end)
	else
		for _, p in raidPlayers() do
			Progress.notify(p, "The Gale Warden returns to the storm. Gather your crew and try again!", "error")
		end
		b.model:Destroy()
	end
	-- clear summoned adds
	for _, e in enemies do
		if e.summoned then
			killEnemy(e)
		end
	end
	Remotes.Combat:FireAllClients("bossEnd", won)
end

function Combat.summon(player: Player)
	local root = aliveRoot(player)
	if not root or not inRaidZone(root.Position) then
		return false, "Travel to the Gale Spire first"
	end
	if boss then
		return false, "The Gale Warden is already here!"
	end
	if os.clock() < bossCooldownUntil then
		return false, string.format("The storm is still gathering (%ds)", math.ceil(bossCooldownUntil - os.clock()))
	end
	spawnBoss(player)
	return true
end

local function stepBoss(b, dt: number, now: number)
	local R = Config.Raid
	local enraged = b.hp < b.max * 0.25
	local pace = if enraged then 0.7 else 1
	local present = raidPlayers()
	if #present == 0 then
		b.emptySince = b.emptySince or now
		if now - b.emptySince > 8 then
			finishBoss(false)
			return
		end
	else
		b.emptySince = nil
	end
	-- rising entrance
	local home = ground(RAID_CENTER) + Vector3.new(0, 11, 0)
	if b.rising then
		local t = math.clamp((now - b.rising) / 2.5, 0, 1)
		b.pos = home - Vector3.new(0, 14 * (1 - t) ^ 2, 0)
		if t >= 1 then
			b.rising = nil
		end
	end
	local target, dist = nearestPlayer(b.pos, 200)
	local troot = target and aliveRoot(target)
	-- drift toward the raiders, staying near the arena centre
	if troot and not b.rising and not b.action then
		local want = flat(troot.Position - b.pos)
		if want.Magnitude > 9 then
			local step = want.Unit * math.min(want.Magnitude - 9, 4 * dt)
			local nextPos = b.pos + step
			if flat(nextPos - RAID_CENTER).Magnitude < 18 then
				b.pos = nextPos
			end
		end
	end
	local bob = math.sin(now * 1.3) * 0.8
	local y = b.pos.Y
	if b.action == "slamRise" then
		y += math.clamp((now - b.actionAt) / R.SlamTelegraph, 0, 1) * 4
	elseif b.action == "slamDown" then
		y += 4 * (1 - math.clamp((now - b.actionAt) / 0.18, 0, 1)) - 3 * math.clamp((now - b.actionAt) / 0.18, 0, 1)
	end
	local pos = Vector3.new(b.pos.X, y + bob, b.pos.Z)
	local look = if troot then flat(troot.Position - pos) else Vector3.zAxis
	b.root.CFrame = if look.Magnitude > 0.1 then CFrame.lookAt(pos, pos + look) else CFrame.new(pos)
	if b.rising then
		return
	end
	-- slam: rise, telegraph, crash down
	if not b.action and now >= b.nextSlam then
		b.action, b.actionAt = "slamRise", now
		b.slamAt = flat(b.pos) + Vector3.new(0, RAID_CENTER.Y, 0)
		telegraphAt(b.slamAt, R.SlamRadius, R.SlamTelegraph)
	elseif b.action == "slamRise" and now - b.actionAt >= R.SlamTelegraph then
		b.action, b.actionAt = "slamDown", now
	elseif b.action == "slamDown" and now - b.actionAt >= 0.18 then
		b.action = "recover"
		b.actionAt = now
		b.nextSlam = now + R.SlamEvery * pace
		Remotes.Combat:FireAllClients("shock", ground(b.slamAt), R.SlamRadius)
		for _, p in present do
			local root = aliveRoot(p)
			if root and flat(root.Position - b.slamAt).Magnitude <= R.SlamRadius then
				hurtPlayer(p, R.SlamDamage, b.slamAt)
			end
		end
	elseif b.action == "recover" and now - b.actionAt > 0.8 then
		b.action = nil
	end
	-- storm-shard volley on up to three raiders
	if now >= b.nextVolley and b.action == nil then
		b.nextVolley = now + R.VolleyEvery * pace
		local picks = table.clone(present)
		for _ = 1, math.min(3, #picks) do
			local p = table.remove(picks, rng:NextInteger(1, #picks))
			local root = aliveRoot(p)
			if root then
				local at = root.Position
				telegraphAt(at, R.VolleyRadius, 1.6)
				task.delay(1.6, function()
					local g = ground(at)
					Remotes.Combat:FireAllClients("shard", g, R.VolleyRadius)
					for _, q in Players:GetPlayers() do
						local qr = aliveRoot(q)
						if qr and flat(qr.Position - g).Magnitude <= R.VolleyRadius then
							hurtPlayer(q, R.VolleyDamage, g)
						end
					end
				end)
			end
		end
	end
	-- close-range fist swipe
	-- (flat distance, so raiders who keep at the edge of their reach can avoid it)
	if troot and flat(troot.Position - b.pos).Magnitude < R.MeleeRange and now >= b.nextMelee and b.action == nil then
		b.nextMelee = now + 3 * pace
		Remotes.Combat:FireAllClients("swipe", b.root.Position)
		hurtPlayer(target, R.MeleeDamage, b.pos)
	end
	-- call Mistlings at two-thirds and one-third health
	local thresholds = { 0.66, 0.33 }
	local nextT = thresholds[b.addsSpawned + 1]
	if nextT and b.hp < b.max * nextT then
		b.addsSpawned += 1
		for k = 1, 2 + math.floor(#present / 2) do
			local a = rng:NextNumber(0, math.pi * 2)
			local p = flat(b.pos) + Vector3.new(math.cos(a) * 10, RAID_CENTER.Y, math.sin(a) * 10)
			local e = spawnMistling(p, p)
			e.summoned = true
		end
		for _, p in present do
			Progress.notify(p, "The Warden calls Mistlings from the clouds!", "challenge")
		end
	end
	if enraged and not b.enrageAnnounced then
		b.enrageAnnounced = true
		for _, p in present do
			Progress.notify(p, "The Gale Warden is enraged - its attacks come faster!", "error")
		end
	end
end

---------------------------------------------------------------------------------------------------
-- The Gale Spire island and travel
local raidSpawn: CFrame
local plazaArrival: CFrame

local function buildRaidIsland()
	local T = workspace.Terrain
	T:FillBlock(CFrame.new(RAID_CENTER + Vector3.new(0, -60, 0)), Vector3.new(160, 200, 160), Enum.Material.Air)
	IslandService.sculpt(RAID_CENTER, RAID_RADIUS, 4242)
	local topY = RAID_CENTER.Y + Config.GroundOffset
	-- flagstone arena with a cobbled inner ring, framed by grass
	T:FillCylinder(CFrame.new(RAID_CENTER + Vector3.new(0, 0.5, 0)), 3, 26, Enum.Material.Slate)
	T:FillCylinder(CFrame.new(RAID_CENTER + Vector3.new(0, 0.5, 0)), 3, 9, Enum.Material.Cobblestone)
	T:FillCylinder(CFrame.new(RAID_CENTER + Vector3.new(0, 0.5, 30)), 3, 5, Enum.Material.Cobblestone)
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = raidFolder
	local prng = Random.new(91)
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2 + 0.15
		local p = RAID_CENTER + Vector3.new(math.cos(a) * 30, 0, math.sin(a) * 30)
		if flat(p - (RAID_CENTER + Vector3.new(0, 0, 32))).Magnitude > 9 then
			Models.ruinPillar(decor, ground(p), prng, if k % 3 == 0 then prng:NextNumber(3, 5) else prng:NextNumber(8, 13))
		end
	end
	for _ = 1, 14 do
		local a = prng:NextNumber(0, math.pi * 2)
		local d = prng:NextNumber(33, RAID_RADIUS - 5)
		local p = RAID_CENTER + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		Models.scenery(decor, if prng:NextNumber() < 0.5 then "Stones" else "Bush", ground(p), Random.new(prng:NextInteger(1, 1e6)))
	end
	local altarPos = ground(RAID_CENTER + Vector3.new(0, 0, -20))
	local altar = Models.altar(decor, CFrame.lookAt(altarPos, Vector3.new(RAID_CENTER.X, altarPos.Y, RAID_CENTER.Z)))
	local ap = IslandService.prompt(altar.PrimaryPart, "Open", "Storm Altar", 0, "Altar")
	ap.MaxActivationDistance = 12
	-- return portal on the south edge
	local rp = ground(RAID_CENTER + Vector3.new(0, 0, 36))
	local portal = Models.portal(decor, CFrame.lookAt(rp, Vector3.new(RAID_CENTER.X, rp.Y, RAID_CENTER.Z)), Color3.fromRGB(150, 220, 255))
	local pp = IslandService.prompt(portal.PrimaryPart, "Travel", "Back to the Sky Plaza", 0, "Portal")
	pp:SetAttribute("Dest", "Plaza")
	pp.MaxActivationDistance = 12
	raidSpawn = CFrame.lookAt(rp + Vector3.new(0, 4, -8), Vector3.new(RAID_CENTER.X, rp.Y + 4, RAID_CENTER.Z))
	-- portal on the plaza edge facing the spire
	local pz = ground(Vector3.new(0, Config.IslandTopY, -22))
	local plazaPortal = Models.portal(decor, CFrame.lookAt(pz, Vector3.new(0, pz.Y, 0)), Color3.fromRGB(170, 150, 255))
	local p2 = IslandService.prompt(plazaPortal.PrimaryPart, "Travel", "Gale Spire (raid)", 0, "Portal")
	p2:SetAttribute("Dest", "Raid")
	p2.MaxActivationDistance = 12
	plazaArrival = CFrame.lookAt(pz + Vector3.new(0, 4, 8), Vector3.new(0, pz.Y + 4, 0))
	raidFolder.Parent = workspace
	return topY
end

function Combat.travel(player: Player, dest)
	local char = player.Character
	if not char or not char.PrimaryPart then
		return false, "No character"
	end
	if dest == "Raid" then
		char:PivotTo(raidSpawn)
		Progress.notify(player, "Welcome to the Gale Spire. Fight Mistlings, then use the Storm Altar to summon the Gale Warden.", "info")
	else
		char:PivotTo(plazaArrival)
	end
	return true
end

---------------------------------------------------------------------------------------------------
function Combat.init(remotes)
	Remotes = remotes
	-- no automatic regeneration script: health comes back out of combat (below) or by eating
	local scripts = StarterPlayer:FindFirstChildOfClass("StarterCharacterScripts")
	if scripts and not scripts:FindFirstChild("Health") then
		local blank = Instance.new("Script")
		blank.Name = "Health"
		blank.Parent = scripts
	end
	buildRaidIsland()

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local kind = prompt:GetAttribute("Kind")
		if kind == "Portal" then
			Combat.travel(player, prompt:GetAttribute("Dest"))
		elseif kind == "Altar" then
			Remotes.OpenMenu:FireClient(player, "Raid")
		end
	end)

	local function onCharacter(player: Player, char: Model)
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum then
			return
		end
		task.wait()
		local max = Combat.maxHealth(player)
		hum.MaxHealth = max
		hum.Health = max
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayer, p)
	end
	Players.PlayerRemoving:Connect(function(p)
		lastSwing[p], lastEat[p], lastHurt[p] = nil, nil, nil
		if boss then
			boss.hitters[p] = nil
		end
	end)
	Progress.LevelChanged.Event:Connect(function(player, skill)
		if skill == "Combat" then
			applyHealth(player)
		end
	end)

	-- zone flags, held weapons, out-of-combat regen, practice Mistlings
	task.spawn(function()
		local practiceSlots = {}
		for k = 1, Config.Raid.PracticeMistlings do
			-- spread over the north half of the island, well away from the arrival portal on the south edge
			local a = math.pi + k / (Config.Raid.PracticeMistlings + 1) * math.pi
			practiceSlots[k] = { pos = RAID_CENTER + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22), e = nil, respawnAt = 0 }
		end
		while true do
			local dt = task.wait(0.5)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local root, hum = aliveRoot(player)
				local inside = root ~= nil and inRaidZone(root.Position)
				if player:GetAttribute("InRaid") ~= inside then
					player:SetAttribute("InRaid", inside)
				end
				if root then
					updateHeldWeapon(player)
					applyHealth(player)
					if now - (lastHurt[player] or 0) > CC.RegenDelay and hum.Health < hum.MaxHealth then
						hum.Health = math.min(hum.MaxHealth, hum.Health + hum.MaxHealth * CC.RegenPerSecond * dt)
					end
				end
			end
			for _, slot in practiceSlots do
				if slot.e and not enemies[slot.e.model] then
					slot.e = nil
					slot.respawnAt = now + 20
				end
				if not slot.e and now >= slot.respawnAt then
					slot.e = spawnMistling(slot.pos, slot.pos)
				end
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for _, e in enemies do
			if e.kind == "Mistling" then
				stepMistling(e, dt, now)
			end
		end
		if boss then
			stepBoss(boss, dt, now)
		end
	end)
end

Combat.RaidCenter = RAID_CENTER
return Combat
