-- Combat: player health and gear, melee attacks, Mistlings, and the weekly Gale Warden raid on the
-- Gale Spire island. Everything that deals or takes damage is decided here on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local StarterPlayer = game:GetService("StarterPlayer")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local Hunts = require(script.Parent.Hunts)
local IslandService = require(script.Parent.IslandService)
local MobNav = require(script.Parent.MobNav)

local Combat = {}
Combat.destinations = {} -- extra portal destinations: [name] = { cf = CFrame, text = string?, gate = CFrame? }
-- seconds after your last swing or hit before portals and island travel open again
Combat.FightLock = 8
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
local combo: { [Player]: { n: number, at: number } } = {}
local invulnUntil: { [Player]: number } = {}
local dodgeReady: { [Player]: number } = {}
local critBuffUntil: { [Player]: number } = {}
local abilityReady: { [Player]: { [string]: number } } = {}
-- One ability at a time: an ability or sword art reserves the player until its move and recovery are over
-- (Config busy times). The reservation just runs out, so no late callback can free a newer one; it is
-- cleared on respawn. Checked before any cooldown, damage or effect, so a refused press costs nothing.
local busyUntil: { [Player]: number } = {}
local function reserve(player: Player, seconds: number): boolean
	local now = os.clock()
	-- a little slack for the client's own clock and network jitter: the client keeps the same rule
	if now < (busyUntil[player] or 0) - 0.08 then
		return false
	end
	busyUntil[player] = now + seconds
	return true
end
local mobTurn: { [Player]: number } = {}
local fightAt: { [Player]: number } = {} -- last swing, ability or hit taken
-- Resolve (the ultimate meter, Config.Resolve): a player attribute so the HUD can show it
local ulting: { [Player]: boolean } = {} -- an ultimate is playing: its own hits don't refill the meter
local function syncUltPicks(player: Player)
	if player:GetAttribute("UltSynced") then
		return
	end
	player:SetAttribute("UltSynced", true)
	local record = DataService.get(player)
	for w, idx in (record and record.ultPick) or {} do
		player:SetAttribute("Ult_" .. w, idx)
	end
end
local function gainResolve(player: Player, amount: number)
	if ulting[player] or amount <= 0 then
		return
	end
	syncUltPicks(player)
	local R = Config.Resolve
	player:SetAttribute("Resolve", math.min(R.Max, (player:GetAttribute("Resolve") or 0) + amount))
end
local AbilityById = {}
for _, a in Config.Abilities do
	AbilityById[a.id] = a
end
local boss = nil -- active boss record
local bossCooldownUntil = 0

local routeMoonveil = require(script.Parent.MoonveilRoutes)
local function ground(p: Vector3): Vector3
	-- Moonveil's land is imported mesh, not terrain: it supplies its own ground lookup
	if Combat.MoonveilGround and Combat.onMoonveil and Combat.onMoonveil(p) then
		local hit = Combat.MoonveilGround(p)
		if hit then
			return hit
		end
	end
	return IslandService.groundAt(p)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- walls, trees and players' bodies block a monster's way; monsters, effects and loose bits don't
MobNav.init(ground, function()
	local list: { Instance } = { enemyFolder }
	for _, pl in Players:GetPlayers() do
		if pl.Character then
			table.insert(list, pl.Character)
		end
	end
	for _, name in { "Fx", "AbilityFx", "CombatFx", "Drops" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	return list
end)

-- Fight zones: monsters stay inside their zone and only chase players standing in it.
local ZONES = {
	Raid = { center = RAID_CENTER, radius = RAID_RADIUS },
}
Combat.Zones = ZONES

-- a zone may also carry `rect = { x0, x1, z0, z1 }` (world studs): walls its monsters may not cross (a Moonwell
-- Sanctum room - the circle alone reached past the Gallery's side walls and Hollowmasks drifted through them)
local function clampRect(pos: Vector3, zone, pad: number): Vector3
	local r = zone.rect
	if not r then
		return pos
	end
	return Vector3.new(math.clamp(pos.X, r.x0 + pad, r.x1 - pad), pos.Y, math.clamp(pos.Z, r.z0 + pad, r.z1 - pad))
end

local function inZone(pos: Vector3, zone): boolean
	return flat(pos - zone.center).Magnitude < zone.radius + 6 and math.abs(pos.Y - zone.center.Y) < 60
end

-- Safe camps: a zone may carry `safe = { center, radius }`. Monsters can't step inside one, won't
-- pick a target standing in it, and nothing hurts a player sheltering there.
local function inSafe(pos: Vector3): boolean
	for _, z in ZONES do
		local s = z.safe
		if s and flat(pos - s.center).Magnitude < s.radius and math.abs(pos.Y - s.center.Y) < 40 then
			return true
		end
	end
	return false
end
Combat.inSafe = inSafe

local function inRaidZone(pos: Vector3): boolean
	return inZone(pos, ZONES.Raid)
end

local function inAnyZone(pos: Vector3): boolean
	for _, z in ZONES do
		if inZone(pos, z) then
			return true
		end
	end
	return false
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
	-- never empty-handed: the equipped blade is gone (sold, traded, unequipped), so take up the best
	-- blade still in the bag, and if there's none at all, a fresh Cloudstone Blade
	local best, bestTier = nil, -1
	for id, n in data.inv do
		local def = Config.Items[id]
		if n > 0 and def and def.weapon and (def.tier or 0) > bestTier then
			best, bestTier = id, def.tier or 0
		end
	end
	if not best then
		best = "StoneBlade"
		data.inv.StoneBlade = 1
	end
	data.gear.weapon = best
	return best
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

-- In a combat zone the equipped blade is worn: drawn in the right hand, or sheathed across the back
-- with the hilt over the right shoulder (player attribute "Drawn").
local BLADE_SCALE = 1.3
local function updateHeldWeapon(player: Player)
	local char = player.Character
	local hand = char and char:FindFirstChild("RightHand")
	local torso = char and char:FindFirstChild("UpperTorso")
	if not hand or not torso then
		return
	end
	-- the blade is always worn (sheathed on the back); it's drawn only where it may be used
	local want = weaponOf(player)
	local drawn = player:GetAttribute("Drawn") == true and player:GetAttribute("Armed") == true
	local current = char:FindFirstChild("Weapon")
	if current and current:GetAttribute("Id") == want and current:GetAttribute("Drawn") == drawn then
		return
	end
	if current then
		current:Destroy()
	end
	if want then
		local w = Models.weapon(want)
		local sc = char:GetScale() -- the blade matches the (smaller) body
		-- (2026-12-25, the user: "make the swords bigger") blades are worn and swung 1.3x their old size;
		-- the grip offsets below still use the body's scale, so the hilt stays in the hand
		w:ScaleTo(sc * BLADE_SCALE)
		w:SetAttribute("Id", want)
		w:SetAttribute("Drawn", drawn)
		local data = DataService.get(player)
		local base = w.PrimaryPart:FindFirstChildOfClass("Trail")
		if base and data and data.secrets and data.secrets.Star then
			-- Starlight (a secret): a second, longer trail of twinkling stars behind every cut
			local st = Instance.new("Trail")
			st.Name = "StarTrail"
			st.Attachment0, st.Attachment1 = base.Attachment0, base.Attachment1
			st.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			st.TextureMode = Enum.TextureMode.Wrap
			st.TextureLength = 1.2
			st.LightEmission = 1
			st.Lifetime = 0.45
			st.MinLength = 0.05
			st.FaceCamera = true
			st.Color = ColorSequence.new(Color3.fromRGB(255, 250, 220), Color3.fromRGB(170, 200, 255))
			st.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) })
			st.Enabled = false -- the client lights it with the swing
			st.Parent = w.PrimaryPart
		end
		local grip = Instance.new("Motor6D")
		grip.Name = "WeaponGrip"
		grip.Part1 = w.PrimaryPart
		if drawn then
			grip.Part0 = hand
			grip.C0 = CFrame.new(Vector3.new(0, -0.25, -0.1) * sc) * CFrame.Angles(math.rad(-90), 0, 0)
			grip.Parent = hand
		else
			grip.Part0 = torso
			grip.C0 = CFrame.new(Vector3.new(0.75, 1.1, 0.64) * sc) * CFrame.Angles(0, 0, math.rad(145))
			grip.Parent = torso
		end
		w:PivotTo(grip.Part0.CFrame * grip.C0)
		w.Parent = char
		w.Destroying:Connect(function()
			grip:Destroy()
		end)
	end
end

local function autoDraw(player: Player)
	if player:GetAttribute("Drawn") ~= true and weaponOf(player) then
		player:SetAttribute("Drawn", true)
		updateHeldWeapon(player)
	end
end

-- Draw or sheathe the blade. Attacking draws it too.
function Combat.draw(player: Player, on)
	if not weaponOf(player) then
		return false, "No blade equipped - forge one at the Sky Forge in the plaza"
	end
	if type(on) ~= "boolean" then
		on = player:GetAttribute("Drawn") ~= true
	end
	local root = aliveRoot(player)
	if on and root and Combat.onMoonveil and Combat.onMoonveil(root.Position) then
		player:SetAttribute("Armed", true)
		player:SetAttribute("InRaid", true)
	end
	if on and not player:GetAttribute("Armed") then
		return false, "The Sky Plaza is a peaceful place - draw your blade on your island or out in the wilds"
	end
	player:SetAttribute("Drawn", on)
	-- the blade leaves the back (or goes home) when the hand reaches the shoulder in the draw move
	-- (BladeDraw on the clients); an attack that draws it (autoDraw) moves it at once
	task.delay(if on then 0.15 else 0.24, function()
		if player.Parent and (player:GetAttribute("Drawn") == true) == on then
			updateHeldWeapon(player)
		end
	end)
	return true, on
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
	if def.weapon and data.gear.weapon == id then
		return false, "Your blade stays with you - equip another one to swap"
	end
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
	local now = os.clock()
	if now < (invulnUntil[player] or 0) then
		-- dodged at the last moment: reward it with a guaranteed critical on the next hit
		if now > (critBuffUntil[player] or 0) and not ulting[player] then
			critBuffUntil[player] = now + CC.PerfectDodgeBuff
			Remotes.Combat:FireClient(player, "perfect")
			gainResolve(player, Config.Resolve.Perfect)
		end
		return
	end
	if inSafe(root.Position) then
		return -- sheltering in a safe camp
	end
	lastHurt[player] = now
	fightAt[player] = now
	if Combat.takenMult then
		amount *= Combat.takenMult(player) -- a Warding lantern's circle (Lanterns)
	end
	hum:TakeDamage(amount)
	-- the client owns its character's physics, so it applies the knock-back itself
	Remotes.Combat:FireClient(player, "hurt", amount, from)
	Remotes.Combat:FireAllClients("dmgPlayer", root.Position + Vector3.new(0, 3, 0), amount)
end

---------------------------------------------------------------------------------------------------
-- Enemies
local telegraphAt -- forward

local function floatHeight(pos: Vector3, hover: number?): number
	return ground(pos).Y + (hover or 3.6)
end

-- Spawns a regular monster. Mistlings roll a size: a bigger one has more health and hits harder.
-- opts: zone (default the raid island), hp / damage multipliers, scale override, aggro override.
local function spawnEnemy(kind: string, pos: Vector3, home: Vector3, opts: any?)
	opts = opts or {}
	local def = Config.Enemies[kind]
	local scale = opts.scale or (if def.sizes then rng:NextNumber(def.sizes[1], def.sizes[2]) else def.scale or 1)
	local hover = if def.ground then def.hover * scale else def.hover * (0.5 + scale * 0.5) -- walkers stand on their legs
	local cf = CFrame.new(Vector3.new(pos.X, floatHeight(pos, hover), pos.Z))
	local m = (Models[string.lower(kind)] or Models.mistling)(enemyFolder, cf, scale)
	local sizeMult = if def.sizes or opts.scale then scale else 1 -- only rolled sizes change health and damage
	local hp = math.floor(def.hp * sizeMult * (opts.hp or 1) + 0.5)
	m:SetAttribute("HP", hp)
	m:SetAttribute("MaxHP", hp)
	m:SetAttribute("Radius", def.radius * scale)
	m:SetAttribute("Scale", scale)
	CollectionService:AddTag(m, "Monster") -- clients animate tagged monsters
	local e = {
		kind = kind,
		def = def,
		scale = scale,
		hover = hover,
		radius = def.radius * scale,
		damage = math.floor(def.damage * (0.6 + sizeMult * 0.4) * (opts.damage or 1) + 0.5),
		zone = opts.zone or ZONES.Raid,
		aggro = opts.aggro or def.aggro,
		model = m,
		root = m.PrimaryPart,
		hp = hp,
		max = hp,
		pos = cf.Position,
		home = home,
		nextAttack = 0,
		wanderTo = nil,
		phase = rng:NextNumber(0, 6),
		hitters = {},
		flank = rng:NextNumber(-1, 1), -- which side it closes in from
		orbit = if rng:NextNumber() < 0.5 then -1 else 1, -- which way it circles while waiting
		roam = rng:NextNumber(6, 14), -- how far it wanders from home
		stomp = opts.stomp, -- { radius, telegraph, damage multiplier }: a boss stomp after each charge
		enrageAt = opts.enrageAt, -- health fraction at which it attacks faster
	}
	enemies[m] = e
	return e
end

local function rewardKill(e, killer: Player?)
	if e.kind ~= "Boss" then
		local def = e.def
		for player in e.hitters do
			if player.Parent then
				Progress.addXP(player, "Combat", def.xp)
				Progress.addCoins(player, def.coins)
				local essence = rng:NextInteger(def.essence[1], def.essence[2])
				if essence > 0 then
					Progress.addItem(player, "MistEssence", essence)
				end
				if def.drop then
					-- bigger beasts drop a little more
					local n = rng:NextInteger(def.drop[2], def.drop[3]) + (if e.scale >= 1.3 then 1 else 0)
					Progress.addItem(player, def.drop[1], n)
				end
				if e.kind == "Bramblehog" then
					Progress.addXP(player, "Exploring", Config.Wilds.KillXP)
				end
				Progress.challenge(player, "defeat", 1)
				local data = DataService.get(player)
				if data then
					data.stats.defeated += 1
				end
				Hunts.onKill(player, e) -- kill counts, milestone titles, Moonlit rewards
			end
		end
		if e.onKill then
			task.spawn(e.onKill, e) -- extra rewards for special beasts (the Cache Warden)
		end
	end
end

local function killEnemy(e)
	enemies[e.model] = nil
	if e.lane then
		e.lane:Destroy()
		e.lane = nil
	end
	Remotes.Combat:FireAllClients("poof", e.root.Position, if e.kind == "Boss" then 3 elseif e.kind == "Stormhorn" then 2.4 elseif e.kind == "Bramblehog" then 1.4 * e.scale else e.scale, e.kind)
	-- the body leaves the fight at once (counts and searches no longer see it) but stays in the world
	-- for a moment, so every client can copy it for the killing-blow effect (KillFx) before it goes
	local dying = workspace:FindFirstChild("DyingMobs")
	if not dying then
		dying = Instance.new("Folder")
		dying.Name = "DyingMobs"
		dying.Parent = workspace
	end
	e.model:SetAttribute("HP", 0)
	e.model.Parent = dying
	local model = e.model
	task.delay(0.4, function()
		model:Destroy()
	end)
end

local finishBoss -- forward

Combat._recentVictim = setmetatable({}, {__mode="k"})
local function damageEnemy(e, amount: number, player: Player, crit: boolean?, realCrit: boolean?)
	if e.hp <= 0 then
		return
	end
	-- e.vuln: a boss caught open takes more (Nocturne dazzled by a brazier)
	amount = math.floor(amount * (e.vuln or 1) + 0.5)
	if e.def and e.def.dummy then
		-- practice dummies show the numbers but pay nothing and never fall: they stuff themselves
		-- back to full when emptied, and mend a few seconds after the last hit
		e.hp -= amount
		if e.hp <= 0 then
			e.hp = e.max
		end
		e.lastHit = os.clock()
		e.model:SetAttribute("HP", e.hp)
		Remotes.Combat:FireAllClients("hit", e.root.Position + Vector3.new(rng:NextNumber(-0.6, 0.6), 1.5, rng:NextNumber(-0.6, 0.6)), amount, e.model, player, crit, nil, nil, realCrit == true)
		return
	end
	-- a guarded monster turns the blow aside (the Moonwell Sanctum's Hollowmasks outside the light, the Lotus
	-- Knight behind its petal shield): e.guard(e, player) returns a short reason the clients show
	if e.guard then
		local why = e.guard(e, player)
		if why then
			Remotes.Combat:FireAllClients("guard", e.root.Position + Vector3.new(0, (e.radius or 1.5) * 1.6, 0), e.model, player, why)
			return
		end
	end
	e.hp -= amount
	e.hitters[player] = (e.hitters[player] or 0) + amount
	if amount > 0 then
		if not ulting[player] then Combat._recentVictim[player]={enemy=e,time=os.clock()} end
		gainResolve(player, if crit then Config.Resolve.Heavy else Config.Resolve.Hit)
	end
	-- Field Journal: the first blow on a kind of monster records it (practice dummies returned above)
	if amount > 0 then
		local record = DataService.get(player)
		if record then
			record.fieldJournal = record.fieldJournal or {}
			local key = "mob:" .. tostring(e.kind)
			if not record.fieldJournal[key] then
				record.fieldJournal[key] = true
				Progress.push(player)
			end
		end
	end
	e.model:SetAttribute("HP", math.max(0, e.hp))
	-- (the trailing hp and max let clients dress near-kill and killing blows, and the last flag says
	-- whether it was a true critical - `crit` above also marks finishers and ability blows as heavy -
	-- for the damage numbers; damage is unchanged)
	Remotes.Combat:FireAllClients("hit", e.root.Position + Vector3.new(rng:NextNumber(-1, 1), if e.kind == "Boss" then 7 else (e.radius or 1.5) * 1.6, rng:NextNumber(-1, 1)), amount, e.model, player, crit, math.max(0, e.hp), e.max, realCrit == true)
	Progress.addXP(player, "Combat", math.max(1, math.floor(amount * CC.XPPerDamage)))
	if e.kind ~= "Boss" and not inSafe((aliveRoot(player) or e.root).Position) then
		e.target = player -- turn on whoever hit it (unless they're poking it from a safe camp)
		e.calmUntil = nil
		-- knock back (bigger on critical hits, barely for heavy brutes); a critical also breaks a
		-- small monster's wind-up, but not a brute's
		local root = aliveRoot(player)
		local away = root and flat(e.pos - root.Position)
		if away and away.Magnitude > 0.1 then
			e.pos += away.Unit * (if crit then 4 else 1.5) * e.def.knock
		end
		if crit and not e.def.poise and not e.charging then
			e.windup = nil
			if e.lane then
				e.lane:Destroy()
				e.lane = nil
			end
		end
	end
	if e.hp <= 0 then
		if e.kind == "Boss" then
			finishBoss(true)
		else
			rewardKill(e, player)
			gainResolve(player, Config.Resolve.Kill)
			killEnemy(e)
		end
	end
end

local function weaponDamage(player: Player, fist: boolean?): number
	local data = DataService.get(player)
	local w = if fist then nil else weaponOf(player)
	local base = if w then Config.Items[w].weapon else CC.FistDamage
	local lantern = if Combat.dealtMult then Combat.dealtMult(player) else 1 -- a Valor lantern's circle (Lanterns)
	return base * (1 + CC.DamagePerLevel * (data.skills.Combat.level - 1)) * lantern
end

-- Rolls a critical: 10%, or guaranteed while the perfect-dodge buff is up (which it consumes).
local function rollCrit(player: Player): boolean
	if os.clock() < (critBuffUntil[player] or 0) then
		critBuffUntil[player] = 0
		return true
	end
	return rng:NextNumber() < 0.1
end

-- Enemies within reach of a point, nearest first. cone = minimum dot with `look` (nil = all around).
local function enemiesNear(pos: Vector3, reach: number, look: Vector3?, cone: number?)
	local list = {}
	for _, e in enemies do
		local r = reach + (e.radius or 1.5)
		local to = flat(e.root.Position - pos)
		local dist = to.Magnitude
		local vertical = math.abs(e.root.Position.Y - pos.Y)
		if dist <= r and vertical < (if e.kind == "Boss" then 16 else 8) and (not look or dist < 3 or to.Unit:Dot(look) > cone) then
			table.insert(list, { e = e, d = dist })
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	return list
end

-- The client turns its character toward the target as it swings; use the facing it sends so the
-- hit doesn't depend on when the new rotation replicates.
local function facing(root: BasePart, dir): Vector3
	if typeof(dir) == "Vector3" and dir == dir then
		local f = flat(dir)
		if f.Magnitude > 0.5 then
			return f.Unit
		end
	end
	return flat(root.CFrame.LookVector).Unit
end

-- Basic attack: a four-hit chain. The third hit is a spinning cut that reaches all around; the
-- fourth is a wide, heavy finisher.
function Combat.attack(player: Player, dir, wantLastCut)
	local root = aliveRoot(player)
	if not root then
		return false
	end
	if not player:GetAttribute("Armed") then
		return false -- no fighting in the Sky Plaza
	end
	local now = os.clock()
	-- with the blade sheathed you fight with your fists: quick, short and weak
	local fist = player:GetAttribute("Drawn") ~= true or weaponOf(player) == nil
	local c = combo[player] or { n = 0, at = 0 }
	local hitsInChain = #CC.ComboMult
	local recovery = if c.n == hitsInChain then CC.FinisherRecovery else CC.SwingCooldown
	if now - (lastSwing[player] or 0) < recovery - 0.08 then
		return false
	end
	lastSwing[player] = now
	if now - c.at > CC.ComboWindow then
		c.n = 0
	end
	c.n = c.n % hitsInChain + 1
	c.at = now
	combo[player] = c
	local finisher = c.n == hitsInChain
	local spin = c.n == 3
	local w = if fist then nil else weaponOf(player)
	local dmg = weaponDamage(player, fist) * CC.ComboMult[c.n]
	local look = facing(root, dir)
	local maxHits = if fist then 1 else (if w == "Voidrend" or w == "StormBlade" then 3 else 2) + (if finisher then 2 else 0)
	local reach = if fist then CC.FistReach else CC.Reach + (if finisher then 2 else 0)
	local cone = if fist then 0.3 elseif spin then -1.01 elseif finisher then -0.3 else 0.1
	local hits = 0
	-- the finishing cut: the attacker's client plays it when its own target is a real monster in its
	-- last quarter of health; the server passes that on to every screen only if this swing really
	-- reaches such a monster (and it is an ordinary cut, not the combo's last). Damage is unchanged.
	local lastCut = false
	for _, cand in enemiesNear(root.Position, reach, look, cone) do
		if hits >= maxHits then
			break
		end
		hits += 1
		if wantLastCut == true and not fist and not finisher and not (cand.e.def and cand.e.def.dummy) then
			lastCut = lastCut or (cand.e.hp > 0 and cand.e.hp <= cand.e.max * 0.25)
		end
		local crit = rollCrit(player)
		damageEnemy(cand.e, if crit then dmg * 1.5 else dmg, player, crit or finisher, crit)
	end
	if hits > 0 then
		fightAt[player] = now -- cutting trees doesn't lock the portals, fighting does
	end
	if hits == 0 and not fist and Combat.swingHook then
		-- no monster in reach: the blade bites into the tree or rock ahead instead
		Combat.swingHook(player, root, look, finisher)
	end
	Remotes.Combat:FireAllClients("swing", player, c.n, fist, lastCut)
	return true, hits, c.n
end

-- Dodge: a short burst of invulnerability; the client moves the character.
function Combat.dodge(player: Player)
	local root = aliveRoot(player)
	local now = os.clock()
	if not root or now < (dodgeReady[player] or 0) then
		return false
	end
	dodgeReady[player] = now + CC.DodgeCooldown
	invulnUntil[player] = now + CC.DodgeIFrames
	Remotes.Combat:FireAllClients("dodge", player)
	return true
end

function Combat.ability(player: Player, id, dir)
	local def = type(id) == "string" and AbilityById[id]
	local root = aliveRoot(player)
	if not def or not root then
		return false
	end
	if not player:GetAttribute("InRaid") then
		return false, "Abilities work in combat zones"
	end
	if Progress.level(player, "Combat") < def.level then
		return false, string.format("%s unlocks at Combat level %d", def.name, def.level)
	end
	local now = os.clock()
	local ready = abilityReady[player] or {}
	abilityReady[player] = ready
	if now < (ready[id] or 0) - 0.1 then
		return false
	end
	if not reserve(player, def.busy or 0.6) then
		return false, "busy"
	end
	ready[id] = now + def.cooldown
	fightAt[player] = now
	autoDraw(player)
	local dmg = weaponDamage(player) * def.mult
	Remotes.Combat:FireAllClients("ability", player, id)
	if id == "GaleDash" then
		-- cut everything along the dash path; brief invulnerability while dashing
		invulnUntil[player] = math.max(invulnUntil[player] or 0, now + 0.3)
		local start = root.Position
		dir = facing(root, dir)
		for _, e in enemies do
			local rel = flat(e.root.Position - start)
			local along = rel:Dot(dir)
			local side = (rel - dir * along).Magnitude
			if along > -2 and along < def.range + 3 and side < (if e.kind == "Boss" then 9 else 5) and math.abs(e.root.Position.Y - start.Y) < 16 then
				local crit = rollCrit(player)
				damageEnemy(e, if crit then dmg * 1.5 else dmg, player, true, crit)
			end
		end
	elseif id == "Cyclone" then
		task.spawn(function()
			for _ = 1, def.ticks do
				local r = aliveRoot(player)
				if not r then
					break
				end
				for _, cand in enemiesNear(r.Position, def.radius) do
					local e = cand.e
					if e.kind ~= "Boss" and not e.def.poise then
						local pull = flat(r.Position - e.pos)
						if pull.Magnitude > 3 then
							e.pos += pull.Unit * math.min(3, pull.Magnitude - 3)
						end
					end
					damageEnemy(e, dmg, player)
				end
				task.wait(0.3)
			end
		end)
	elseif id == "Skyfall" then
		invulnUntil[player] = math.max(invulnUntil[player] or 0, now + 0.7)
		task.delay(0.6, function()
			local r = aliveRoot(player)
			if not r then
				return
			end
			local at = ground(r.Position)
			Remotes.Combat:FireAllClients("shock", at, def.radius)
			for _, cand in enemiesNear(at, def.radius) do
				local crit = rollCrit(player)
				damageEnemy(cand.e, if crit then dmg * 1.5 else dmg, player, true, crit)
			end
		end)
	end
	return true, def.cooldown
end

-- how many monsters are hunting this player right now
local function chasers(player: Player): number
	local n = 0
	for _, o in enemies do
		if o.target == player and o.hp > 0 then
			n += 1
		end
	end
	return n
end

-- a monster loses interest: it stops hunting, ignores players for a while and ambles home
local function giveUp(e, now: number)
	e.target = nil
	e.calmUntil = now + CC.BoredTime
	e.wanderTo = e.home
	e.idleUntil = nil
	e.windup = nil
	e.chargeTo = nil
	e.slamAt = nil
	if e.lane then
		e.lane:Destroy()
		e.lane = nil
	end
end

local function nearestPlayer(pos: Vector3, maxDist: number, zone)
	local best, bestD = nil, maxDist
	for _, p in Players:GetPlayers() do
		local root = aliveRoot(p)
		if root and inZone(root.Position, zone or ZONES.Raid) and not inSafe(root.Position) then
			local d = (root.Position - pos).Magnitude
			if d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best, bestD
end

-- a flat warning lane on the ground that stretches out to its full length over the wind-up
local function laneAt(from: Vector3, to: Vector3, width: number, duration: number): BasePart
	local a, b = ground(from), ground(to)
	local mid = ground((from + to) / 2)
	local y = math.max(a.Y, b.Y, mid.Y) + 0.12
	local fa, fb = Vector3.new(a.X, y, a.Z), Vector3.new(b.X, y, b.Z)
	local len = (fb - fa).Magnitude
	local dirCF = CFrame.lookAt(fa, fb)
	local lane = Instance.new("Part")
	lane.Name = "Lane"
	lane.Anchored = true
	lane.CanCollide = false
	lane.CanQuery = false
	lane.CanTouch = false
	lane.CastShadow = false
	-- invisible: clients draw the marker; this part only says the charge is still on
	lane.Transparency = 1
	lane.Size = Vector3.new(width * 2, 0.12, 0.2)
	lane.CFrame = dirCF * CFrame.new(0, 0, -0.1)
	lane.Parent = raidFolder
	-- clients add crisp edges and arrows racing down the lane
	Remotes.Combat:FireAllClients("lane", fa, fb, width, duration, lane)
	return lane
end

-- distance from a point to the segment a-b on the ground plane
local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = flat(b - a)
	local ap = flat(p - a)
	local l2 = ab:Dot(ab)
	local t = if l2 > 0 then math.clamp(ap:Dot(ab) / l2, 0, 1) else 0
	return (ap - ab * t).Magnitude
end

-- a charging beast runs down its lane; everyone it passes through is gored once
local function stepCharge(e, now: number)
	local c = e.charging
	local t = math.clamp((now - c.t0) / c.dur, 0, 1)
	local k = 1 - (1 - t) ^ 2
	local p = c.from:Lerp(c.to, k)
	for _, pl in Players:GetPlayers() do
		if not c.hit[pl] then
			local r = aliveRoot(pl)
			if r and segDist(r.Position, c.from, p) <= c.width + 1 and math.abs(r.Position.Y - p.Y) < 8 then
				c.hit[pl] = true
				hurtPlayer(pl, e.damage, p - c.dir * 2)
			end
		end
	end
	e.pos = Vector3.new(p.X, floatHeight(p, e.hover), p.Z)
	e.root.CFrame = CFrame.lookAt(e.pos, e.pos + c.dir) * CFrame.Angles(-0.12, 0, 0)
	e.yaw = math.atan2(-c.dir.X, -c.dir.Z)
	e.yawVel = 0
	if t >= 1 then
		e.charging = nil
		e.lunge = now
		e.backoffUntil = now + 0.7 -- skids round and shuffles sideways before lining up again
		if e.lane then
			e.lane:Destroy()
			e.lane = nil
		end
		if e.stomp then
			-- a boss beast skids to a stop and rears up: its hooves come down in a marked ring
			e.stompAt = now + e.stomp.telegraph
			e.stompPos = e.pos
			telegraphAt(e.pos, e.stomp.radius, e.stomp.telegraph)
			Remotes.Combat:FireAllClients("windup", e.model, e.stomp.telegraph)
		end
	end
end

-- the boss stomp lands: a shockwave ring around where it stopped
local function stepStomp(e, now: number): boolean
	if not e.stompAt then
		return false
	end
	if now < e.stompAt then
		return true -- reared up, it holds still until the hooves land
	end
	local at = ground(e.stompPos)
	e.stompAt, e.stompPos = nil, nil
	e.lunge = now
	Remotes.Combat:FireAllClients("strike", e.model, at)
	Remotes.Combat:FireAllClients("shock", at, e.stomp.radius)
	for _, p in Players:GetPlayers() do
		local r = aliveRoot(p)
		if r and flat(r.Position - at).Magnitude <= e.stomp.radius and math.abs(r.Position.Y - at.Y) < 10 then
			hurtPlayer(p, math.floor(e.damage * e.stomp.damage + 0.5), at)
		end
	end
	return false
end

-- Pack tactics: the monsters hunting one player share the circle round them. Every so often each
-- hunter is given its own direction to come from (evenly spaced, in the order they already stand
-- round their prey, so they never cross over one another): with two they come from opposite sides,
-- with three they close a triangle. So a pack surrounds you instead of queueing up in a clump, and
-- the next blow can come from behind.
local slotsAt = 0
local function assignSlots(now: number)
	if now - slotsAt < 0.3 then
		return
	end
	slotsAt = now
	local packs: { [Player]: { any } } = {}
	for _, e in enemies do
		if e.kind ~= "Boss" and e.target and not e.def.dummy and e.hp > 0 then
			packs[e.target] = packs[e.target] or {}
			table.insert(packs[e.target], e)
		else
			e.slot = nil
		end
	end
	for p, pack in packs do
		local r = aliveRoot(p)
		if not r then
			for _, e in pack do
				e.slot = nil
			end
			continue
		end
		local c = r.Position
		local n = #pack
		for _, e in pack do
			local d = flat(e.pos - c)
			e.slotAngNow = math.atan2(d.Z, d.X)
		end
		table.sort(pack, function(a, b)
			return a.slotAngNow < b.slotAngNow
		end)
		-- rotate the evenly spaced set to sit as close as possible to where they already are
		local sx, sz = 0, 0
		for k, e in pack do
			local off = e.slotAngNow - (k - 1) * 2 * math.pi / n
			sx += math.cos(off)
			sz += math.sin(off)
		end
		local base = math.atan2(sz, sx)
		for k, e in pack do
			local a = base + (k - 1) * 2 * math.pi / n
			e.slot = Vector3.new(math.cos(a), 0, math.sin(a))
		end
	end
end

-- turn unit vector `from` toward `to` by at most `maxAng` radians (both flat)
local function turnToward(from: Vector3, to: Vector3, maxAng: number): Vector3
	local a1 = math.atan2(from.Z, from.X)
	local a2 = math.atan2(to.Z, to.X)
	local d = (a2 - a1 + math.pi) % (2 * math.pi) - math.pi
	local a = a1 + math.clamp(d, -maxAng, maxAng)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

---------------------------------------------------------------------------------------------------
-- Monster moves. A monster with a move set (Config.Enemies[kind].moves) picks what to do from how far
-- off its prey is, so a fight mixes close blows, shots from range and surprises, and each has its own
-- tell: a fan swept in front of it, an orb gathering in its jaws, mist where it will reappear, a
-- boulder held overhead whose shadow marks where it lands.
local shotId = 0
local shotParams = RaycastParams.new()
shotParams.FilterType = Enum.RaycastFilterType.Exclude

local function inCone(pos: Vector3, origin: Vector3, dir: Vector3, radius: number, half: number): boolean
	local d = flat(pos - origin)
	if d.Magnitude > radius then
		return false
	end
	return d.Magnitude < 1.5 or d.Unit:Dot(dir) >= math.cos(half)
end

local function moveRadius(e, m): number
	return m.radius * (0.7 + 0.3 * e.scale)
end

-- weighs up what it can do from here; far off it may also just keep closing in
local function pickMove(e, dist: number): string?
	local choices, total = {}, 0
	local melee = false
	for id, m in e.def.moves do
		if dist >= (m.min or 0) and dist <= (m.max or e.def.range + 0.5) then
			local w = (m.weight or 1) * (if e.lastMove == id then 0.35 else 1)
			table.insert(choices, { id, w })
			total += w
			if not m.min then
				melee = true
			end
		end
	end
	if not melee then
		table.insert(choices, { false, 2.2 }) -- keep coming
		total += 2.2
	end
	local r = rng:NextNumber() * total
	for _, c in choices do
		r -= c[2]
		if r <= 0 then
			return c[1] or nil
		end
	end
	return nil
end

local function startMove(e, id: string, targetRoot: BasePart, now: number, windup: number?)
	local m = e.def.moves[id]
	local to = flat(targetRoot.Position - e.pos)
	local dir = if to.Magnitude > 0.1 then to.Unit else Vector3.zAxis
	local dur = windup or m.windup
	e.move, e.moveDir, e.moveFrom = id, dir, e.pos
	e.windup, e.windupDur, e.lastMove = now, dur, id
	e.nextAttack = now + e.def.cooldown * (e.cooldownMult or 1)
	mobTurn[e.target] = now + CC.PackSpacing
	Remotes.Combat:FireAllClients("windup", e.model, dur)
	if m.angle then
		Remotes.Combat:FireAllClients("mobTell", e.model, "fan", dur, ground(e.pos), dir, moveRadius(e, m), m.angle)
	elseif m.snare then
		-- a ring closing round its prey, drawn where they stand now: only the middle (and outside) is safe
		e.snareAt = ground(targetRoot.Position)
		Combat.telegraphShape(m.snare, e.snareAt, nil, m.radius, dur)
		Remotes.Combat:FireAllClients("mobTell", e.model, id, dur)
	elseif id == "blink" then
		-- it will come out of the mist beside or behind its prey
		local back = -dir
		local turn = (if rng:NextNumber() < 0.5 then 1 else -1) * rng:NextNumber(1.9, 2.7)
		local dest = targetRoot.Position + CFrame.Angles(0, turn, 0):VectorToWorldSpace(back) * 4.5
		if not inZone(dest, e.zone) or inSafe(dest) then
			dest = targetRoot.Position + back * 4.5
		end
		if e.zone.nav then
			-- out of the mist on open ground, never inside a wall or a rock
			local chest = targetRoot.Position
			local spot = MobNav.clearTo(chest, Vector3.new(dest.X, chest.Y, dest.Z), 1.2)
			dest = Vector3.new(spot.X, dest.Y, spot.Z)
		end
		e.blinkTo = clampRect(dest, e.zone, (e.radius or 2) + 0.5)
		Remotes.Combat:FireAllClients("mobTell", e.model, "blink", dur, ground(dest))
	else
		if id == "bolt" and m.lane then
			-- a marked shot: the lane shows where it will fly, and it flies exactly there (step out of it)
			Combat.telegraphShape(m.lane, ground(e.pos), dir, m.dist, dur, { width = m.laneWidth or 3.2 })
		end
		Remotes.Combat:FireAllClients("mobTell", e.model, id, dur)
	end
end

local function releaseMove(e, targetRoot: BasePart?, now: number)
	local id = e.move
	local m = e.def.moves[id]
	e.move, e.windupDur = nil, nil
	local dmg = math.floor(e.damage * (m.damage or 1) + 0.5)
	if m.angle then
		-- a rake or a quake: everyone inside the fan is struck (a quake travels, so it lands a beat
		-- later the further out you stand)
		local origin, dir = e.moveFrom, e.moveDir
		e.holdDir, e.holdUntil = dir, now + 0.45 -- follow through the way it swung
		if m.leap then
			-- a pounce: it springs along the marked line (stopping short of anything solid)
			local to = e.pos + dir * m.leap * (0.8 + 0.2 * e.scale)
			if e.zone.nav then
				local up = Vector3.new(0, 2.5 * e.scale, 0)
				to = MobNav.clearTo(e.pos + up, to + up, 1) - up
			end
			e.leapUntil = now + 0.32
			e.vel = flat(to - e.pos) / 0.32
		end
		local radius = moveRadius(e, m)
		local half = math.rad(m.angle / 2)
		Remotes.Combat:FireAllClients("strike", e.model, ground(origin + dir * radius * 0.55), id, dir, radius, m.angle)
		for _, p in Players:GetPlayers() do
			local r = aliveRoot(p)
			if r and math.abs(r.Position.Y - origin.Y) < 9 and inCone(r.Position, origin, dir, radius + 0.6, half) then
				local delay = if id == "quake" or m.travel then flat(r.Position - origin).Magnitude / 42 else 0
				task.delay(delay, function()
					local r2 = aliveRoot(p)
					if r2 and inCone(r2.Position, origin, dir, radius + 0.6, half) then
						hurtPlayer(p, dmg, origin)
					end
				end)
			end
		end
	elseif id == "bolt" and targetRoot then
		-- a bolt of mist spat at where its prey stands now: step aside and it flies past
		local from = e.pos + Vector3.new(0, 0.4 * e.scale, 0) + e.moveDir * 1.2 * e.scale
		local dir = targetRoot.Position - from
		dir = if dir.Magnitude > 0.1 then dir.Unit else e.moveDir
		if m.lane then
			dir = e.moveDir -- it keeps to the lane it marked
		end
		shotId += 1
		local sid = shotId
		Remotes.Combat:FireAllClients("strike", e.model, targetRoot.Position, "bolt")
		Remotes.Combat:FireAllClients("mobShot", sid, from, dir, m.speed, m.dist, e.kind)
		local ignore = { enemyFolder }
		for _, pl in Players:GetPlayers() do
			if pl.Character then
				table.insert(ignore, pl.Character)
			end
		end
		shotParams.FilterDescendantsInstances = ignore
		task.spawn(function()
			local t0 = os.clock()
			local prev = from
			while true do
				task.wait()
				local travelled = math.min(m.speed * (os.clock() - t0), m.dist)
				local pos = from + dir * travelled
				for _, pl in Players:GetPlayers() do
					local r = aliveRoot(pl)
					if r and segDist(r.Position, prev, pos) <= 2.1 and math.abs(r.Position.Y - pos.Y) < 4.5 then
						hurtPlayer(pl, dmg, pos)
						Remotes.Combat:FireAllClients("shotEnd", sid, pos)
						return
					end
				end
				local wall = workspace:Raycast(prev, pos - prev, shotParams)
				if wall then
					Remotes.Combat:FireAllClients("shotEnd", sid, wall.Position)
					return
				end
				if travelled >= m.dist then
					Remotes.Combat:FireAllClients("shotEnd", sid, pos)
					return
				end
				prev = pos
			end
		end)
	elseif m.snare and e.snareAt then
		local at, radius = e.snareAt, m.radius
		e.snareAt = nil
		Remotes.Combat:FireAllClients("strike", e.model, at, id)
		for _, pl in Players:GetPlayers() do
			local r = aliveRoot(pl)
			if r and math.abs(r.Position.Y - at.Y) < 9 then
				local d = flat(r.Position - at).Magnitude
				if d >= radius * (m.inner or 0.34) - 0.3 and d <= radius + 0.6 then
					hurtPlayer(pl, dmg, at)
				end
			end
		end
	elseif id == "blink" and e.blinkTo then
		-- out of the mist beside its prey, and straight into a quick rake
		local to = e.blinkTo
		e.blinkTo = nil
		e.pos = Vector3.new(to.X, floatHeight(to, e.hover), to.Z)
		e.vel = Vector3.zero
		e.navPrev = nil -- a jump through the mist, not a walk: nothing to sweep
		Remotes.Combat:FireAllClients("mobTell", e.model, "appear", 0, ground(e.pos))
		if targetRoot and e.def.moves.rake then
			startMove(e, "rake", targetRoot, now, 0.38)
			mobTurn[e.target] = now + 0.38 -- the follow-up belongs to the same turn
			e.lastMove = "blink"
		end
		return
	elseif id == "boulder" and targetRoot then
		-- hurled in a high arc at where its prey stands, leading a little if they're running
		local from = e.pos + Vector3.new(0, 4.5 * e.scale, 0)
		local vel = flat(targetRoot.AssemblyLinearVelocity)
		local to = ground(targetRoot.Position + vel * math.min(0.35, m.flight * 0.35))
		local radius = m.radius
		Remotes.Combat:FireAllClients("strike", e.model, to, "boulder")
		Remotes.Combat:FireAllClients("mobLob", e.model, from, to, m.flight, radius)
		task.delay(m.flight, function()
			for _, pl in Players:GetPlayers() do
				local r = aliveRoot(pl)
				if r and flat(r.Position - to).Magnitude <= radius and math.abs(r.Position.Y - to.Y) < 9 then
					hurtPlayer(pl, dmg, to)
				end
			end
		end)
	end
	e.backoffUntil = now + rng:NextNumber(0.5, 0.9)
	if rng:NextNumber() < 0.5 then
		e.orbit = -e.orbit
	end
end

local function stepMob(e, dt: number, now: number)
	local def = e.def
	if def.dummy then
		if e.hp < e.max and os.clock() - (e.lastHit or 0) > 4 then
			e.hp = e.max
			e.model:SetAttribute("HP", e.hp)
		end
		return
	end
	if e.brain then
		-- a room's own creature (the Cistern's koi): its script moves it and picks its attacks
		e.brain(e, dt, now)
		return
	end
	if e.charging then
		stepCharge(e, now)
		return
	end
	if e.stunUntil and now < e.stunUntil then
		-- dazed: the wind-up is lost and it stands reeling until it shakes it off
		if e.lane then
			e.lane:Destroy()
			e.lane = nil
		end
		e.windup, e.chargeTo, e.slamAt, e.stompAt = nil, nil, nil, nil
		e.move, e.windupDur, e.blinkTo = nil, nil, nil
		return
	end
	if stepStomp(e, now) then
		return
	end
	if e.enrageAt and not e.enraged and e.hp <= e.max * e.enrageAt then
		-- wounded, it grows frantic: shorter wind-ups between charges
		e.enraged = true
		e.cooldownMult = 0.6
		e.model:SetAttribute("Enraged", true)
		Remotes.Combat:FireAllClients("shock", e.pos, 8)
	end
	local targetRoot = e.target and aliveRoot(e.target)
	local strayed = e.zone.leash and e.home and flat(e.pos - e.home).Magnitude > e.zone.leash
	if targetRoot and (inSafe(targetRoot.Position) or strayed) then
		-- its prey slipped into a safe camp, or it has been led too far from its patch: it gets
		-- bored and wanders home rather than loitering where it can be poked at
		giveUp(e, now)
		targetRoot = nil
	elseif not targetRoot or not inZone(targetRoot.Position, e.zone) or (targetRoot.Position - e.pos).Magnitude > e.aggro * (def.leash or 1.5) then
		e.target = nil
		targetRoot = nil
		if now >= (e.calmUntil or 0) then
			local p = nearestPlayer(e.pos, e.aggro, e.zone)
			-- a few hunters at a time; the rest keep to their own patch
			if p and (e.kind == "Boss" or e.zone.arena or chasers(p) < CC.MaxChasers) then
				e.target = p
				targetRoot = aliveRoot(p)
			end
		end
	end
	local goal
	e.circling = false
	if targetRoot then
		local to = flat(targetRoot.Position - e.pos)
		local waiting = now < (mobTurn[e.target] or 0) or now < e.nextAttack
		if rng:NextNumber() < dt * 0.2 then
			e.orbit = -e.orbit -- now and then it changes direction, so its circling isn't predictable
		end
		if e.backoffUntil and now < e.backoffUntil and not e.windup and to.Magnitude > 0.1 then
			-- after a strike it gives ground and sidesteps, then comes again from a new angle
			local away = -to.Unit
			local side = Vector3.new(-away.Z, 0, away.X) * e.orbit
			goal = e.pos + (away * 0.8 + side).Unit * 6
			e.circling = true
		elseif e.slot and to.Magnitude > 0.1 and (waiting or to.Magnitude > def.range - 1) then
			-- pack tactics: work round to its own side of the prey along an arc (never through it),
			-- weaving a little; it holds just outside reach until its turn, then steps in from there
			local from = -to.Unit
			local dist = to.Magnitude
			local dir = turnToward(from, e.slot, 0.9)
			local wobble = math.sin(now * 1.7 + e.phase) * 0.18
			dir = CFrame.Angles(0, wobble, 0):VectorToWorldSpace(dir)
			local hold = if waiting then def.range + 2.5 + math.sin(now * 0.9 + e.phase) * 0.8 else def.range - 1.5
			-- far off it closes the distance first, sweeping round as it comes
			local r = math.max(hold, math.min(dist - 3, dist * 0.75))
			goal = targetRoot.Position + dir * r
			e.circling = waiting and dist < def.range + 5
		elseif to.Magnitude > def.range - 1 then
			-- each monster closes in along its own line, so a pack fans out around its prey instead
			-- of queueing up behind one another
			local side = if to.Magnitude > def.range + 6 then e.flank * 0.85 else e.flank * 0.4
			-- and weaves as it comes, so it doesn't run a straight, predictable line
			side += math.sin(now * 1.7 + e.phase) * 0.35
			local approach = CFrame.Angles(0, side, 0):VectorToWorldSpace(to.Unit)
			goal = targetRoot.Position - approach * (def.range - 1.5)
		elseif waiting and not e.windup and to.Magnitude > 0.1 then
			-- not its turn yet: circle the prey at the edge of reach, looking for an opening
			local around = CFrame.Angles(0, e.orbit * 0.6, 0):VectorToWorldSpace(-to.Unit)
			goal = targetRoot.Position + around * (def.range + 2.5)
			e.circling = true
		end
		-- wind up (flash and rear back), then lunge: a clear tell that can be dodged
		-- a pack takes turns: attacks on the same player are spaced out, so a crowd stays readable
		if def.moves and not e.windup and now >= e.nextAttack and now >= (mobTurn[e.target] or 0) and now >= (e.moveRollAt or 0) then
			local id = pickMove(e, to.Magnitude)
			if id then
				startMove(e, id, targetRoot, now)
			else
				e.moveRollAt = now + 0.5
			end
		elseif e.windup and e.move then
			-- planted through the wind-up, so the tell on the ground stays true
			goal = nil
			if now - e.windup >= e.windupDur then
				e.windup = nil
				e.lunge = now
				releaseMove(e, targetRoot, now)
			end
		elseif not def.moves and not e.windup and to.Magnitude <= def.range + 0.5 and now >= e.nextAttack and now >= (mobTurn[e.target] or 0) then
			e.windup = now
			e.nextAttack = now + def.cooldown * (e.cooldownMult or 1)
			mobTurn[e.target] = now + CC.PackSpacing
			Remotes.Combat:FireAllClients("windup", e.model, def.windup)
			if def.charge then
				-- the beast lowers its head and marks the lane it will run, through and past its prey
				local dir = to.Unit
				local len = def.charge.length * (0.8 + e.scale * 0.2)
				local zc, zr = e.zone.center, e.zone.radius - 4
				local endAt = e.pos + dir * len
				for _ = 1, 12 do
					if flat(endAt - zc).Magnitude <= zr then
						break
					end
					len *= 0.85
					endAt = e.pos + dir * len
				end
				e.chargeDir = dir
				e.chargeTo = Vector3.new(endAt.X, e.pos.Y, endAt.Z)
				e.lane = laneAt(e.pos, endAt, def.charge.width * (0.7 + e.scale * 0.3), def.windup)
			elseif def.slamRadius then
				-- the brute marks where its fists will land, just in front of it
				e.slamAt = e.pos + to.Unit * math.min(to.Magnitude, def.range - 2)
				telegraphAt(e.slamAt, def.slamRadius, def.windup)
			end
		elseif e.windup and now - e.windup >= def.windup then
			e.windup = nil
			e.lunge = now
			if def.charge and e.chargeTo then
				Remotes.Combat:FireAllClients("strike", e.model, ground(e.chargeTo))
				e.charging = { from = e.pos, to = e.chargeTo, dir = e.chargeDir, t0 = now, dur = def.charge.time * (0.85 + e.scale * 0.15), hit = {}, width = def.charge.width * (0.7 + e.scale * 0.3) }
				e.chargeTo = nil
				return
			end
			e.backoffUntil = now + rng:NextNumber(0.5, 0.9)
			if rng:NextNumber() < 0.5 then
				e.orbit = -e.orbit
			end
			Remotes.Combat:FireAllClients("strike", e.model, if e.slamAt then ground(e.slamAt) else targetRoot.Position)
			if def.slamRadius and e.slamAt then
				local at = ground(e.slamAt)
				Remotes.Combat:FireAllClients("shock", at, def.slamRadius)
				for _, p in Players:GetPlayers() do
					local r = aliveRoot(p)
					if r and flat(r.Position - at).Magnitude <= def.slamRadius and math.abs(r.Position.Y - at.Y) < 10 then
						hurtPlayer(p, e.damage, at)
					end
				end
				e.slamAt = nil
			elseif to.Magnitude <= def.range + 1.5 then
				hurtPlayer(e.target, e.damage, e.pos)
			end
		end
	else
		if not e.wanderTo or flat(e.wanderTo - e.pos).Magnitude < 2 then
			-- roam its own patch: pick a spot, amble there, pause and look around, move on
			if not e.idleUntil then
				e.idleUntil = now + rng:NextNumber(0.8, 3.2)
			elseif now >= e.idleUntil then
				-- of a few spots on its patch, it picks the one furthest from the others, so idle
				-- monsters spread over the ground instead of bunching up
				local best, bestRoom = nil, -1
				for _ = 1, 4 do
					local a = rng:NextNumber(0, math.pi * 2)
					local spot = e.home + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(3, e.roam)
					local room = math.huge
					for _, o in enemies do
						-- every neighbour counts, whatever its species: Moonveil gives each species its own
						-- zone, so a wolf pack and a mantis used to drift onto the same glade
						if o ~= e and (o.zone == e.zone or flat(o.pos - e.home).Magnitude < e.roam + 30) then
							room = math.min(room, flat(o.pos - spot).Magnitude)
						end
					end
					if room > bestRoom then
						best, bestRoom = spot, room
					end
				end
				e.wanderTo = best
				e.idleUntil = nil
			end
		end
		goal = if e.idleUntil then nil else e.wanderTo
		if e.lane then
			-- lost its prey mid wind-up: stand down
			e.lane:Destroy()
			e.lane, e.windup, e.chargeTo = nil, nil, nil
		end
		if e.move then
			if e.move == "blink" then
				Remotes.Combat:FireAllClients("mobTell", e.model, "appear", 0, ground(e.pos))
			end
			e.move, e.windup, e.windupDur, e.blinkTo = nil, nil, nil, nil
		end
	end
	-- unsticking: a hunter that wants to close in but has barely moved for 2 s (boxed in by rocks, a
	-- ledge it can't climb, a crowd) first tries a detour to one side, then the other, and after a
	-- third failure gives up and goes home instead of standing frozen in front of the player
	if targetRoot and not e.windup and not e.move then
		local far = flat(targetRoot.Position - e.pos).Magnitude > def.range + 6
		if not e.progAt or now - e.progAt >= 2 then
			if far and e.progPos and flat(e.pos - e.progPos).Magnitude < 1.2 then
				e.stuckN = (e.stuckN or 0) + 1
				if e.stuckN >= 3 then
					e.stuckN = 0
					giveUp(e, now)
					targetRoot = nil
					goal = e.wanderTo
				else
					local to = flat(targetRoot.Position - e.pos)
					local side = Vector3.new(-to.Z, 0, to.X).Unit * (e.orbit or 1) * (if e.stuckN == 2 then -1 else 1)
					e.detourTo = e.pos + side * 10 - to.Unit * 3
					e.detourUntil = now + 1.4
				end
			elseif not far or (e.progPos and flat(e.pos - e.progPos).Magnitude > 4) then
				e.stuckN = 0
			end
			e.progAt, e.progPos = now, e.pos
		end
		if targetRoot and e.detourUntil and now < e.detourUntil then
			goal = e.detourTo
			e.circling = false
		end
	end
	if def.charge and e.windup then
		goal = nil -- plants its hooves while it paws the ground
	end
	local speed = if not targetRoot then (if e.calmUntil and now < e.calmUntil then def.speed * 0.6 else def.speed * 0.4) elseif e.circling then def.speed * 0.65 else def.speed
	if targetRoot and not e.circling and def.dart then
		-- quick hunters dart in from afar, then slow to a stalk inside striking distance
		local d = flat(targetRoot.Position - e.pos).Magnitude
		speed *= 1 + (def.dart - 1) * math.clamp((d - def.range - 4) / 8, 0, 1)
	end
	-- momentum: they speed up and slow down instead of snapping between still and full speed, and
	-- ease into a stop at their goal
	local want = Vector3.zero
	if e.zone.nav then
		goal = routeMoonveil(e, goal, now)
	end
	if goal then
		local to = flat(goal - e.pos)
		local dist = to.Magnitude
		if dist > 0.05 then
			want = to.Unit * math.min(speed, dist * 5)
		end
	end
	if e.zone.nav and want.Magnitude > 0.1 then
		want = MobNav.steer(e, want, now)
	end
	if not (e.leapUntil and now < e.leapUntil) then
		e.vel = (e.vel or Vector3.zero):Lerp(want, math.clamp(dt * (def.accel or 8), 0, 1))
	end
	e.pos += e.vel * dt
	-- keep a little room between monsters so they never stack inside each other: every monster nearby,
	-- whatever its kind or patch (a Petalwolf and a mantis hunting the same player used to walk into one
	-- another, as only monsters of one zone kept apart). A boss is a rock to the others; it isn't pushed.
	if e.kind ~= "Boss" then
		for _, o in enemies do
			if o ~= e then
				local d = flat(e.pos - o.pos)
				local room = (e.radius + o.radius) * 0.9
					-- hunters of the same prey keep a wider berth, so a pack spreads round its prey
					+ (if e.target and o.target == e.target then 4 else 1)
				if d.X * d.X + d.Z * d.Z < room * room and math.abs(e.pos.Y - o.pos.Y) < 10 then
					local push = if d.Magnitude > 0.01 then d.Unit else Vector3.new(math.cos(e.phase), 0, math.sin(e.phase))
					-- softer than a shove: most of the gap closes per second, faster when they truly overlap
					local overlap = room - d.Magnitude
					local rate = if d.Magnitude < (e.radius + o.radius) * 0.8 then 14 else 8
					e.pos += push * math.min(overlap, rate * dt)
					-- and lose the part of its velocity that drives into the other
					local into = (e.vel or Vector3.zero):Dot(-push)
					if into > 0 then
						e.vel += push * into * 0.5
					end
				end
			end
		end
	end
	-- and round tree trunks rather than through them: pushed out to the trunk's edge, losing the part
	-- of their velocity that heads into it, so they slide round
	local obstacles = e.zone.obstacles
	if obstacles then
		local er = e.radius or 2
		for _, o in obstacles do
			local d = flat(e.pos - o.at)
			local room = o.r + er
			if d.X * d.X + d.Z * d.Z < room * room then
				local n = if d.Magnitude > 0.01 then d.Unit else Vector3.xAxis
				e.pos = Vector3.new(o.at.X, e.pos.Y, o.at.Z) + n * room
				local into = e.vel:Dot(n)
				if into < 0 then
					e.vel -= n * into
				end
			end
		end
	end
	-- stay over the island
	local zc, zr = e.zone.center, e.zone.radius
	local fromCenter = flat(e.pos - zc)
	if fromCenter.Magnitude > zr - 4 then
		e.pos = zc + fromCenter.Unit * (zr - 4) + Vector3.new(0, e.pos.Y - zc.Y, 0)
	end
	-- and inside its room's walls
	if e.zone.rect then
		local was = e.pos
		e.pos = clampRect(e.pos, e.zone, (e.radius or 2) + 0.5)
		if e.pos ~= was and e.vel then
			-- lose the part of its velocity that drives into the wall, so it slides along it
			local pushed = flat(e.pos - was)
			if pushed.Magnitude > 0.001 then
				local n = pushed.Unit
				local into = e.vel:Dot(n)
				if into < 0 then
					e.vel -= n * into
				end
			end
		end
	end
	-- and out of the safe camp
	local safe = e.zone.safe
	if safe then
		local fromCamp = flat(e.pos - safe.center)
		local keep = safe.radius + 2 + (e.scale or 1) * 1.5
		if fromCamp.Magnitude < keep then
			local dir = if fromCamp.Magnitude > 0.1 then fromCamp.Unit else Vector3.zAxis
			e.pos = safe.center + dir * keep + Vector3.new(0, e.pos.Y - safe.center.Y, 0)
		end
	end
	if e.zone.nav then
		-- swept against walls, rocks and trees: it slides along them and hops onto low ledges, but
		-- never passes through (this also covers knock-back and lunges)
		MobNav.resolve(e, now)
	end
	local bob = if def.ground then 0 else math.sin(now * (if def.poise then 1.2 else 2.2) + e.phase) * (if def.poise then 0.25 else 0.5)
	local y = floatHeight(e.pos, e.hover) + bob
	if e.zone.nav then
		if def.ground then
			y += MobNav.lift(e, now)
		else
			-- a flier keeps under a cave roof
			local floorY = ground(e.pos).Y
			y = math.max(floorY + 1.2, math.min(y, MobNav.ceiling(e.pos, floorY) - 1.6 * e.scale))
		end
	end
	e.pos = Vector3.new(e.pos.X, y, e.pos.Z)
	-- a sweep or quake is aimed when its warning appears: the beast stays turned to that warning through
	-- the wind-up and the blow, so it strikes where the ground was marked, not where you ran to
	local aimed = e.move and e.def.moves and e.def.moves[e.move] and e.def.moves[e.move].angle and e.moveDir
	if not aimed and e.holdDir and now < (e.holdUntil or 0) then
		aimed = e.holdDir
	end
	local face = if aimed then aimed elseif e.windup and e.chargeDir then e.chargeDir elseif targetRoot then flat(targetRoot.Position - e.pos) else flat((goal or e.pos + e.root.CFrame.LookVector) - e.pos)
	if def.ground and face.Magnitude < 0.1 then
		face = flat(e.root.CFrame.LookVector)
	end
	local cf = if face.Magnitude > 0.1 then CFrame.lookAt(e.pos, e.pos + face) else CFrame.new(e.pos) * (e.root.CFrame - e.root.Position)
	if not def.ground then
		-- fliers dip their nose as they speed up and bank into turns (brutes only a little)
		local lv = cf:VectorToObjectSpace(e.vel) / math.max(1, def.speed)
		local k = if def.poise then 0.12 else 0.32
		local tilt = Vector2.new(math.clamp(lv.Z, -1, 1) * k, math.clamp(-lv.X, -1, 1) * k * 1.2)
		e.tilt = (e.tilt or Vector2.zero):Lerp(tilt, math.clamp(dt * 6, 0, 1))
		cf *= CFrame.Angles(e.tilt.X, 0, e.tilt.Y)
	else
		-- walkers follow the slope of the ground under them, and turn smoothly rather than snapping
		local f = face.Unit * 2.2 * e.scale
		local dy = ground(e.pos + f).Y - ground(e.pos - f).Y
		local pitch = math.clamp(math.atan2(dy, 4.4 * e.scale), -0.5, 0.5)
		-- turn about the vertical only (blending whole rotations can roll a beast over the top when
		-- it spins round), yaw and slope pitch each on a critically damped spring: a turn gathers speed
		-- and settles without overshoot, instead of whipping round fastest on its first frame
		local w = if def.poise then 6 else 10
		local h = math.min(dt, 1 / 30) -- a long server frame must not kick the spring
		local wantYaw = math.atan2(-face.X, -face.Z)
		if not e.yaw then
			local lv = e.root.CFrame.LookVector
			e.yaw = math.atan2(-lv.X, -lv.Z)
		end
		local dYaw = (wantYaw - e.yaw + math.pi) % (2 * math.pi) - math.pi
		e.yawVel = (e.yawVel or 0) + (dYaw * w * w - 2 * w * (e.yawVel or 0)) * h
		e.yaw += e.yawVel * h
		local dSlope = pitch - (e.slope or 0)
		e.slopeVel = (e.slopeVel or 0) + (dSlope * w * w - 2 * w * (e.slopeVel or 0)) * h
		e.slope = (e.slope or 0) + e.slopeVel * h
		cf = CFrame.new(e.pos) * CFrame.Angles(0, e.yaw, 0) * CFrame.Angles(e.slope, 0, 0)
	end
	-- the body's pose on top of where it stands (coil, lunge, skid): gathered into one offset and eased (about
	-- 0.06 s), so a wind-up flowing into its pounce, a wind-up cut short or a skid ending never pops a frame
	local off = CFrame.identity
	if def.charge then
		if e.lunge and now - e.lunge < 0.5 then
			-- skids to a halt at the end of the charge, haunches dropping
			local t = (now - e.lunge) / 0.5
			off = CFrame.Angles(0.18 * math.sin(t * math.pi), 0, 0)
		end
	elseif def.poise then
		-- brute: hunches low and coils (fists drawn back), then lurches forward onto the marked ring
		if e.windup then
			local t = math.clamp((now - e.windup) / def.windup, 0, 1)
			local k = t * t * (3 - 2 * t)
			-- the tremble is drawn a little larger, as the easing softens it
			off = CFrame.new(0, -0.5 * k * e.scale, 0.6 * k) * CFrame.Angles(-0.16 * k, 0, 0.06 * math.sin(now * 34) * k)
		elseif e.lunge and now - e.lunge < 0.35 then
			local t = (now - e.lunge) / 0.35
			off = CFrame.new(0, -1.4 * math.sin(t * math.pi) * (if def.ground then 0.5 else 1), -1.5 * math.sin(t * math.pi)) * CFrame.Angles(-0.35 * math.sin(t * math.pi), 0, 0)
		end
	elseif e.windup then
		-- coils: sinks low and draws back, slow to start and settling into the crouch
		local t = math.clamp((now - e.windup) / def.windup, 0, 1)
		t = t * t * (3 - 2 * t)
		off = CFrame.new(0, (if def.ground then -0.3 else 0.4) * t * e.scale, 1.0 * t) * CFrame.Angles(-0.3 * t, 0, 0)
	elseif e.lunge and now - e.lunge < 0.25 then
		-- pounce: a low hop forward
		local k = math.sin((now - e.lunge) / 0.25 * math.pi)
		off = CFrame.new(0, (if def.ground then 0.7 * k * e.scale else 0), -k * 2.6)
	end
	e.poseOff = (e.poseOff or CFrame.identity):Lerp(off, 1 - math.exp(-dt / 0.06))
	e.root.CFrame = cf * e.poseOff
end

---------------------------------------------------------------------------------------------------
-- Sword arts: each blade's own special move (Config.Arts). The client sends the monster it is
-- locked on to; it is used only if it is real and in reach. Hit timings match the client effects.
local artReady: { [Player]: number } = {}

-- Ultimates: the blade's big move, paid for with a full Resolve meter (Config.Ultimates)
local function ultDef(player: Player): (string?, any)
	local w = weaponOf(player)
	local list = w and Config.Ultimates[w]
	if not list then
		return w, nil
	end
	syncUltPicks(player)
	local pick = player:GetAttribute("Ult_" .. w)
	return w, list[if pick == 2 then 2 else 1]
end

function Combat.ultPick(player: Player, idx)
	local w = weaponOf(player)
	local list = w and Config.Ultimates[w]
	if not list or (idx ~= 1 and idx ~= 2) then
		return false
	end
	syncUltPicks(player)
	player:SetAttribute("Ult_" .. w, idx)
	local record = DataService.get(player)
	if record then
		record.ultPick = record.ultPick or {}
		record.ultPick[w] = idx
	end
	return true, list[idx].name
end

function Combat.ultimate(player: Player, dir, target)
	local root = aliveRoot(player)
	if not root then
		return false
	end
	if not player:GetAttribute("InRaid") then
		return false, "Ultimates work in combat zones"
	end
	local w, def = ultDef(player)
	if not def then
		return false, "Forge a blade at the Sky Forge to wield an ultimate"
	end
	if (player:GetAttribute("Resolve") or 0) < Config.Resolve.Max - 0.01 then
		return false, "Resolve isn't full yet"
	end
	-- Target selection and every impact are server-owned. Prefer an explicit
	-- lock, then the last enemy actually hurt, then a visible foe ahead.
	local reach = def.range or (def.rings and def.rings[#def.rings]) or def.radius or 16
	local look = facing(root, dir)
	local filter = RaycastParams.new()
	filter.FilterDescendantsInstances = {root.Parent, enemyFolder}
	filter.RespectCanCollide = true
	local function visible(e)
		if not e or enemies[e.model] ~= e or e.hp <= 0 or not e.root.Parent then return false end
		local delta = e.root.Position-root.Position
		if math.abs(delta.Y) > (if e.kind=="Boss" then 16 else 9) then return false end
		local offset = Vector3.yAxis*.6
		local wall = workspace:Raycast(root.Position+offset,delta,filter)
		return not wall or wall.Instance:IsDescendantOf(e.model)
	end
	local function legal(e)
		return visible(e) and flat(e.root.Position-root.Position).Magnitude <= reach+(e.radius or 1.5)
	end
	local te = if typeof(target) == "Instance" then enemies[target] else nil
	if not legal(te) then
		local last=Combat._recentVictim[player]
		te=if last and os.clock()-last.time < 6 and legal(last.enemy) then last.enemy else nil
	end
	if not te then
		for _,candidate in enemiesNear(root.Position,reach,look,.05) do
			if legal(candidate.e) then te=candidate.e break end
		end
	end
	if not te then return false,"Face a nearby monster with a clear path" end
	local lead = 4.55
	local duration = lead+math.max(1.6,def.busy, if def.ticks then .42+(def.ticks-1)*def.tick else 0)
	if ulting[player] or not reserve(player,duration) then return false,"busy" end
	local now=os.clock()
	player:SetAttribute("Resolve",0)
	ulting[player]=true
	fightAt[player]=now
	invulnUntil[player]=math.max(invulnUntil[player] or 0,now+duration)
	autoDraw(player)
	local epoch=workspace:GetServerTimeNow()
	local initial=root.Position
	local lastPoint=te.root.Position
	local dmg=weaponDamage(player)*def.mult
	local function valid()
		return player.Parent and player:GetAttribute("InRaid") and aliveRoot(player)==root
			and (root.Position-initial).Magnitude<12 and weaponOf(player)==w
	end
	local function strike(e,amount:number,beat:number?)
		if valid() and visible(e) then
			local hp=e.hp
			local crit=rollCrit(player)
			damageEnemy(e,if crit then amount*1.5 else amount,player,true,crit)
			if beat and e.hp<hp then
				Remotes.Combat:FireAllClients("ult",player,w,def.id,{contact=beat,point=lastPoint,radius=e.radius or 1.5})
			end
		end
	end
	task.delay(duration,function()
		ulting[player]=nil
	end)
	Remotes.Combat:FireAllClients("ult",player,w,def.id,{
		scene=true,enemy=te.model,point=lastPoint,epoch=epoch,lead=lead,duration=duration,radius=te.radius or 1.5,
	})
	local spent=0
	for index,beat in {1.92,3.36} do
		task.delay(beat,function()
			if valid() and legal(te) then
				lastPoint=te.root.Position
				local portion=math.floor(dmg*.1)
				if portion>0 then
					spent+=portion
					strike(te,portion,index)
				end
			end
		end)
	end
	task.delay(lead,function()
		if not valid() then return end
		local start=root.Position
		local primary=if legal(te) then te else nil
		-- Finish at the last confirmed point if the mark evades. A target that
		-- has since reached cover or escaped cannot receive a phantom hit.
		if not primary and enemies[te.model]==te then
			Remotes.Combat:FireAllClients("ult",player,w,def.id,{miss=true,point=lastPoint})
			return
		end
		if primary then lastPoint=primary.root.Position end
		local aim=flat(lastPoint-start)
		if aim.Magnitude>.1 then look=aim.Unit end
		local te=primary
		local dmg=dmg-spent
		local kind = def.kind
		local payload: any
		if kind == "quake" then
			payload = ground(lastPoint)
			task.spawn(function()
				local hit = {}
				for i, r in def.rings do
					task.wait(if i == 1 then 0.32 else def.gap)
					if not valid() then return end
					for _, cand in enemiesNear(payload, r) do
						local e = cand.e
						-- each ring cuts what it reaches for the first time, plus a smaller share again
						strike(e, if hit[e] then dmg * 0.35 else dmg)
						hit[e] = true
					end
				end
			end)
		elseif kind == "wave" then
			local from = ground(start)
			payload = { from, look }
			for _, e in enemies do
				local rel = flat(e.root.Position - start)
				local along = rel:Dot(look)
				local side = (rel - look * along).Magnitude
				if along > -2 and along < def.range + (e.radius or 1.5) and side < def.width / 2 + (e.radius or 1.5) and math.abs(e.root.Position.Y - start.Y) < 14 then
					task.delay(0.3 + math.max(0, along) / def.speed, function()
						local off=flat(e.root.Position-start)
						local alongNow=off:Dot(look)
						if alongNow>=-2 and alongNow<=def.range+(e.radius or 1.5) and math.abs(alongNow-along)<=4+(e.radius or 1.5) and (off-look*alongNow).Magnitude<=def.width/2+(e.radius or 1.5) then strike(e,dmg) end
					end)
				end
			end
		elseif kind == "flurry" then
			local at = if te then ground(te.root.Position) else ground(lastPoint)
			payload = at
			task.spawn(function()
				task.wait(0.3)
				for _ = 1, def.hits do
					for _, cand in enemiesNear(at, def.radius) do
						strike(cand.e, dmg)
					end
					task.wait(def.step)
				end
				task.wait(0.12)
				for _, cand in enemiesNear(at, def.radius + 2) do
					strike(cand.e, dmg * def.finale)
				end
			end)
		elseif kind == "field" then
			local at = if te then ground(te.root.Position) else ground(lastPoint)
			payload = at
			task.spawn(function()
				task.wait(0.3)
				for _ = 1, def.ticks do
					for _, cand in enemiesNear(at, def.radius) do
						local e = cand.e
						if visible(e) and def.pull and e.kind ~= "Boss" and not e.def.poise then
							local pull = flat(at - e.pos)
							if pull.Magnitude > 2 then
								e.pos += pull.Unit * math.min(2.4, pull.Magnitude - 2)
							end
						end
						strike(e, dmg)
					end
					task.wait(def.tick)
				end
			end)
		elseif kind == "blink" or kind == "strikes" then
			local count = def.targets or def.bolts
			local list = enemiesNear(start, def.range)
			local chosen = {}
			if te then
				table.insert(chosen, te)
			end
			for _, cand in list do
				if #chosen >= count then
					break
				end
				if cand.e ~= te and visible(cand.e) then
					table.insert(chosen, cand.e)
				end
			end
			local models = {}
			for _, e in chosen do
				table.insert(models, e.model)
			end
			payload = models
			task.spawn(function()
				task.wait(0.3)
				for _, e in chosen do
					strike(e, dmg)
					task.wait(def.step)
				end
			end)
		end
		Remotes.Combat:FireAllClients("ult", player, w, def.id, {release=true, data=payload})
	end)
	return true
end

function Combat.art(player: Player, dir, target)
	local root = aliveRoot(player)
	local w = weaponOf(player)
	local def = w and Config.Arts[w]
	if not root then
		return false
	end
	if not player:GetAttribute("InRaid") then
		return false, "Sword arts work in combat zones"
	end
	if not def then
		return false, "Bare hands have no art - forge a blade at the Sky Forge"
	end
	local now = os.clock()
	if now < (artReady[player] or 0) - 0.1 then
		return false
	end
	if not reserve(player, CC.ArtBusy or 0.6) then
		return false, "busy"
	end
	artReady[player] = now + def.cooldown
	fightAt[player] = now
	autoDraw(player)
	local look = facing(root, dir)
	local dmg = weaponDamage(player) * def.mult
	local start = root.Position
	local te = if typeof(target) == "Instance" then enemies[target] else nil
	if te and (flat(te.root.Position - start).Magnitude > (def.range or 12) + (te.radius or 1.5) + 4 or math.abs(te.root.Position.Y - start.Y) > 20) then
		te = nil
	end
	if not te then
		local list = enemiesNear(start, def.range or def.radius or 12, look, 0.2)
		te = list[1] and list[1].e
	end
	local function strike(e, amount: number)
		if enemies[e.model] then
			local crit = rollCrit(player)
			damageEnemy(e, if crit then amount * 1.5 else amount, player, crit, crit)
		end
	end
	local kind = def.kind
	local at = if te then ground(te.root.Position) else ground(start + look * math.min(8, def.range or 8))
	if kind == "bonk" then
		if te and flat(te.root.Position - start).Magnitude > def.range + te.radius then
			te = nil -- nothing in reach: the smash lands in front anyway
		end
		if not te then
			at = ground(start + look * 4)
		end
		Remotes.Combat:FireAllClients("art", player, w, at, te and te.model)
		task.delay(0.28, function()
			if te and enemies[te.model] then
				strike(te, dmg)
				if te.kind ~= "Boss" then
					local stun = def.stun * (if te.def.poise then 0.5 else 1)
					te.stunUntil = os.clock() + stun
					Remotes.Combat:FireAllClients("stun", te.model, stun)
				end
			end
		end)
	elseif kind == "line" then
		-- a fissure tears forward from the blade's point
		local finish = start + look * def.range
		Remotes.Combat:FireAllClients("art", player, w, ground(start + look * 2), ground(finish))
		task.delay(0.3, function()
			for _, e in enemies do
				if segDist(e.root.Position, start, finish) <= def.width / 2 + e.radius * 0.6 and math.abs(e.root.Position.Y - start.Y) < 12 then
					strike(e, dmg)
				end
			end
		end)
	elseif kind == "ring" then
		Remotes.Combat:FireAllClients("art", player, w, ground(start), def.radius)
		task.delay(0.18, function()
			local r = aliveRoot(player)
			for _, cand in enemiesNear(if r then r.Position else start, def.radius) do
				strike(cand.e, dmg)
			end
		end)
	elseif kind == "cone" then
		Remotes.Combat:FireAllClients("art", player, w, ground(start), look)
		task.delay(0.22, function()
			local wounded = {}
			for _, cand in enemiesNear(start, def.range, look, 0.45) do
				strike(cand.e, dmg)
				table.insert(wounded, cand.e)
			end
			-- the thorns leave wounds that keep bleeding for a few seconds
			for _ = 1, def.bleed do
				task.wait(0.6)
				for _, e in wounded do
					if enemies[e.model] then
						damageEnemy(e, weaponDamage(player) * def.bleedMult, player)
						Remotes.Combat:FireAllClients("bleed", e.model)
					end
				end
			end
		end)
	elseif kind == "chain" then
		-- the bolt strikes the target, then leaps to the nearest monsters it hasn't struck yet
		local chain, struck = {}, {}
		local cur = te
		if cur then
			table.insert(chain, cur)
			struck[cur] = true
			for _ = 1, def.chains do
				local best, bestD = nil, def.chainRange
				for _, o in enemies do
					if not struck[o] then
						local d = (o.root.Position - cur.root.Position).Magnitude
						if d < bestD then
							best, bestD = o, d
						end
					end
				end
				if not best then
					break
				end
				struck[best] = true
				table.insert(chain, best)
				cur = best
			end
		end
		local points = {}
		for _, e in chain do
			table.insert(points, e.root.Position)
		end
		Remotes.Combat:FireAllClients("art", player, w, at, points)
		task.delay(0.35, function()
			if #chain == 0 then
				for _, cand in enemiesNear(at, 4) do
					strike(cand.e, dmg)
				end
			end
			for i, e in chain do
				strike(e, if i == 1 then dmg else weaponDamage(player) * def.chainMult)
			end
		end)
	elseif kind == "storm" or kind == "void" then
		Remotes.Combat:FireAllClients("art", player, w, at, def.radius)
		local gap = if kind == "storm" then 0.32 else 0.2
		task.spawn(function()
			task.wait(0.3)
			for _ = 1, def.ticks do
				for _, cand in enemiesNear(at, def.radius) do
					local e = cand.e
					if kind == "storm" and e.kind ~= "Boss" and not e.def.poise then
						local pull = flat(at - e.pos)
						if pull.Magnitude > 2 then
							e.pos += pull.Unit * math.min(1.6, pull.Magnitude - 2)
						end
					end
					strike(e, dmg)
				end
				task.wait(gap)
			end
			if kind == "void" then
				-- the rifts collapse: everything is dragged to the centre and crushed
				task.wait(0.25)
				for _, cand in enemiesNear(at, def.radius + 2) do
					local e = cand.e
					if e.kind ~= "Boss" and not e.def.poise then
						local pull = flat(at - e.pos)
						if pull.Magnitude > 1.5 then
							e.pos += pull.Unit * (pull.Magnitude - 1.5)
						end
					end
					strike(e, weaponDamage(player) * def.finale)
				end
			end
		end)
	end
	return true, def.cooldown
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

-- danger markers are drawn by each client (smooth, detailed, timed to the blow)
function telegraphAt(pos: Vector3, radius: number, duration: number, color: Color3?)
	Remotes.Combat:FireAllClients("tele", ground(pos), radius, duration, color)
end

local function spawnBoss(summoner: Player)
	local present = raidPlayers()
	local n = math.max(1, #present)
	local hp = math.floor(Config.Raid.BaseHealth * (1 + Config.Raid.HealthPerExtraPlayer * (n - 1)))
	local pos = ground(RAID_CENTER) + Vector3.new(0, 11, 0)
	local m = Models.warden(enemyFolder, CFrame.new(pos) * CFrame.Angles(0, math.pi, 0))
	m.Name = "Boss"
	m:SetAttribute("Radius", 6)
	m:SetAttribute("HP", hp)
	m:SetAttribute("MaxHP", hp)
	m:SetAttribute("BossName", Config.Raid.Boss)
	CollectionService:AddTag(m, "Monster")
	local now = os.clock()
	boss = {
		kind = "Boss",
		def = { poise = true, knock = 0 }, -- (shared code reads a monster definition)
		radius = 6,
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
			if d:IsA("WeldConstraint") or d:IsA("Motor6D") then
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
	local y = b.pos.Y -- (it walks on its legs now, no floating bob)
	-- the slam: it sinks into a deep, braced crouch as it gathers itself (no leap), then drives its
	-- whole weight down through both fists
	if b.action == "slamRise" then
		local k = math.clamp((now - b.actionAt) / R.SlamTelegraph, 0, 1)
		y -= 0.8 * math.sin(k * math.pi * 0.5)
	elseif b.action == "slamDown" then
		local k = math.clamp((now - b.actionAt) / 0.18, 0, 1)
		y -= 0.8 + 0.4 * k
	elseif b.action == "recover" then
		y -= 1.2 * (1 - math.clamp((now - b.actionAt) / 0.8, 0, 1))
	end
	local pos = Vector3.new(b.pos.X, y, b.pos.Z)
	local look = if troot then flat(troot.Position - pos) else Vector3.zAxis
	if b.holdDir and now < (b.holdUntil or 0) then
		look = b.holdDir -- mid-swipe: stays turned to the marked ground
	end
	b.root.CFrame = if look.Magnitude > 0.1 then CFrame.lookAt(pos, pos + look) else CFrame.new(pos)
	if b.rising then
		return
	end
	-- slam: rise, telegraph, crash down
	if not b.action and now >= b.nextSlam then
		b.action, b.actionAt = "slamRise", now
		b.slamAt = flat(b.pos) + Vector3.new(0, RAID_CENTER.Y, 0)
		Remotes.Combat:FireAllClients("bossAct", b.model, "slam", R.SlamTelegraph)
	elseif b.action == "slamRise" and now - b.actionAt >= R.SlamTelegraph then
		b.action, b.actionAt = "slamDown", now
	elseif b.action == "slamDown" and now - b.actionAt >= 0.18 then
		b.action = "recover"
		b.actionAt = now
		b.nextSlam = now + R.SlamEvery * pace
		-- the fists land: a crushing blow right under it, and a wall of wind rolls outwards across
		-- the arena. Jump it or dodge through it; anyone standing on the ground as it passes is hit.
		local at = ground(b.slamAt)
		Remotes.Combat:FireAllClients("shock", at, 6, "boss")
		Remotes.Combat:FireAllClients("wave", at, R.SlamRadius * 2, 26)
		local struck = {}
		for _, p in present do
			local root = aliveRoot(p)
			if root and flat(root.Position - at).Magnitude <= 6 then
				struck[p] = true
				hurtPlayer(p, R.SlamDamage, at)
			end
		end
		task.spawn(function()
			local t0 = os.clock()
			local reach = R.SlamRadius * 2
			while boss == b do
				local front = (os.clock() - t0) * 26
				if front > reach + 2 then
					break
				end
				for _, p in Players:GetPlayers() do
					local root = aliveRoot(p)
					if root and not struck[p] and math.abs(flat(root.Position - at).Magnitude - front) < 1.8 then
						local rp = RaycastParams.new()
						rp.FilterType = Enum.RaycastFilterType.Exclude
						rp.FilterDescendantsInstances = { root.Parent, enemyFolder }
						local below = workspace:Raycast(root.Position, Vector3.new(0, -4.2, 0), rp)
						if below then
							struck[p] = true
							hurtPlayer(p, math.floor(R.SlamDamage * 0.7 + 0.5), at)
						end
					end
				end
				task.wait()
			end
		end)
	elseif b.action == "recover" and now - b.actionAt > 0.8 then
		b.action = nil
	end
	-- storm-shard volley on up to three raiders
	if now >= b.nextVolley and b.action == nil then
		b.nextVolley = now + R.VolleyEvery * pace
		Remotes.Combat:FireAllClients("bossAct", b.model, "volley", 0.9)
		local picks = table.clone(present)
		for _ = 1, math.min(3, #picks) do
			local p = table.remove(picks, rng:NextInteger(1, #picks))
			local root = aliveRoot(p)
			if root then
				local at = root.Position
				Remotes.Combat:FireAllClients("mobTell", b.model, "shadow", 1.6, ground(at), R.VolleyRadius)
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
		-- fist swipe: marked on the ground first, lands after a short wind-up
		b.nextMelee = now + 3 * pace
		local at = troot.Position
		local origin = ground(b.pos)
		local sdir = flat(at - b.pos)
		sdir = if sdir.Magnitude > 0.1 then sdir.Unit else Vector3.zAxis
		local sreach = flat(at - b.pos).Magnitude + 6
		b.holdDir, b.holdUntil = sdir, now + CC.BossSwipeWindup + 0.45
		Remotes.Combat:FireAllClients("mobTell", b.model, "fan", CC.BossSwipeWindup, origin, sdir, sreach, 80)
		Remotes.Combat:FireAllClients("bossAct", b.model, "swipe", CC.BossSwipeWindup, at)
		task.delay(CC.BossSwipeWindup, function()
			if boss ~= b then
				return
			end
			Remotes.Combat:FireAllClients("swipe", b.root.Position, at)
			for _, p in Players:GetPlayers() do
				local r = aliveRoot(p)
				if r and inCone(r.Position, origin, sdir, sreach, math.rad(40)) then
					hurtPlayer(p, R.MeleeDamage, b.pos)
				end
			end
		end)
	end
	-- call Mistlings at two-thirds and one-third health
	local thresholds = { 0.66, 0.33 }
	local nextT = thresholds[b.addsSpawned + 1]
	if nextT and b.hp < b.max * nextT then
		b.addsSpawned += 1
		Remotes.Combat:FireAllClients("bossAct", b.model, "summon", 0.8)
		for k = 1, 2 + math.floor(#present / 2) do
			local a = rng:NextNumber(0, math.pi * 2)
			local p = flat(b.pos) + Vector3.new(math.cos(a) * 10, RAID_CENTER.Y, math.sin(a) * 10)
			local e = spawnEnemy("Mistling", p, p)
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
	-- (fills reach just above the lawn surface so they replace the grass voxels)
	local floorY = Config.GroundOffset - 0.8
	T:FillCylinder(CFrame.new(RAID_CENTER + Vector3.new(0, floorY, 0)), 2.4, 26, Enum.Material.Slate)
	T:FillCylinder(CFrame.new(RAID_CENTER + Vector3.new(0, floorY, 0)), 2.4, 9, Enum.Material.Cobblestone)
	T:FillCylinder(CFrame.new(RAID_CENTER + Vector3.new(0, floorY, 30)), 2.4, 5, Enum.Material.Cobblestone)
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
	local portal = Models.portal(decor, CFrame.lookAt(rp, Vector3.new(RAID_CENTER.X, rp.Y, RAID_CENTER.Z)), Color3.fromRGB(150, 220, 255), "Home Island")
	local pp = IslandService.prompt(portal.PrimaryPart, "Travel", "Back to your island", 0, "Portal")
	pp:SetAttribute("Dest", "Home")
	pp:SetAttribute("From", "Raid")
	pp.MaxActivationDistance = 12
	raidSpawn = CFrame.lookAt(rp + Vector3.new(0, 4, -8), Vector3.new(RAID_CENTER.X, rp.Y + 4, RAID_CENTER.Z))
	-- portal on the plaza edge facing the spire
	local pz = ground(Vector3.new(0, Config.IslandTopY, -62))
	plazaArrival = CFrame.lookAt(pz + Vector3.new(0, 4, 8), Vector3.new(0, pz.Y + 4, 0))
	Combat.destinations.Raid = { cf = raidSpawn, gate = plazaArrival }
	raidFolder.Parent = workspace
	return topY
end

-- In a fight: swung, used an ability or got hit in the last few seconds.
function Combat.inCombat(player: Player): boolean
	return os.clock() - (fightAt[player] or -100) < Combat.FightLock
end

-- A monster has this player as its prey and is close: no foraging or digging with a beast on you.
function Combat.threatened(player: Player): boolean
	local root = aliveRoot(player)
	if not root then
		return false
	end
	for _, e in enemies do
		if e.target == player and e.kind ~= "Boss" and flat(e.pos - root.Position).Magnitude < 22 then
			return true
		end
	end
	return false
end

function Combat.fightLockLeft(player: Player): number
	return math.max(0, math.ceil(Combat.FightLock - (os.clock() - (fightAt[player] or -100))))
end

-- from: the region a return portal stands in, so you come out of that region's gate in the plaza
function Combat.travel(player: Player, dest, from)
	local char = player.Character
	if not char or not char.PrimaryPart then
		return false, "No character"
	end
	-- (no wait inside a safe camp: you've already escaped the fight)
	if Combat.inCombat(player) and not inSafe(char.PrimaryPart.Position) then
		local msg = string.format("You're in a fight - portals open %ds after your last blow.", Combat.fightLockLeft(player))
		Progress.notify(player, msg, "error")
		return false, msg
	end
	-- where to, and what to call it on the loading screen
	local cf, label, note
	if dest == "Raid" then
		cf, label = raidSpawn, "the Gale Spire"
		note = "Welcome to the Gale Spire. Fight Mistlings, then use the Storm Altar to summon the Gale Warden."
	elseif Combat.destinations[dest] then
		local d = Combat.destinations[dest]
		cf, label, note = d.cf, (if dest == "Wilds" then "the Thornwild" elseif dest == "Arena" then "the Sky Arena" else dest), d.text
	else
		-- home: back to your own island, or the host's island when visiting
		local island = IslandService.get(player)
		if not island then
			for _, other in IslandService.all() do
				island = other
				break
			end
		end
		cf, label = (if island then IslandService.spawnCFrame(island) else plazaArrival), "your island"
	end
	-- the loading screen covers the jump: it fades in, the destination streams in around you, you're
	-- moved, and the screen lifts only once the ground under you has loaded
	Remotes.Loading:FireClient(player, "show", label)
	task.wait(0.4)
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 8)
	end)
	if not char.Parent then
		return false
	end
	char:PivotTo(cf)
	Remotes.Loading:FireClient(player, "arrive", cf)
	if note then
		task.delay(1.2, function()
			Progress.notify(player, note, "info")
		end)
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- Wave reset: every few cleared Mistling waves, a Gloam Mistling - a big violet elite - rises with
-- the pack. It drops a Gloam Plume (for the Voidrend), and the first one ever unlocks the Gloamwing cape.
local wave = { n = 0, kills = 0, elite = nil }
local ELITE_TINT = Color3.fromRGB(150, 90, 255)
local function spawnElite()
	local EL = Config.Raid.Elite
	if wave.elite and enemies[wave.elite.model] then
		return
	end
	local a = rng:NextNumber(0, math.pi * 2)
	local pos = RAID_CENTER + Vector3.new(math.cos(a) * 12, 0, math.sin(a) * 12 - 6)
	local e = spawnEnemy("Mistling", pos, pos, { scale = EL.scale, hp = EL.hp, damage = EL.damage, aggro = 34 })
	wave.elite = e
	local m = e.model
	m:SetAttribute("Title", EL.name)
	m:SetAttribute("Elite", true)
	-- dusk colours: a deep violet body, glowing bits and its trailing smoke turn violet too
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			p.Color = if p.Material == Enum.Material.Neon then ELITE_TINT else Color3.fromRGB(88, 54, 148)
		elseif p:IsA("ParticleEmitter") then
			p.Color = ColorSequence.new(Color3.fromRGB(110, 70, 190))
		end
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = Color3.fromRGB(190, 140, 255)
	hl.OutlineTransparency = 0.25
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = m
	local light = Instance.new("PointLight")
	light.Color = ELITE_TINT
	light.Range = 14
	light.Brightness = 1.6
	light.Parent = e.root
	local wisps = Instance.new("ParticleEmitter")
	wisps.Texture = "rbxasset://textures/particles/smoke_main.dds"
	wisps.Color = ColorSequence.new(Color3.fromRGB(120, 70, 220), Color3.fromRGB(40, 20, 80))
	wisps.LightEmission = 0.4
	wisps.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
	wisps.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	wisps.Lifetime = NumberRange.new(0.8, 1.4)
	wisps.Rate = 14
	wisps.Speed = NumberRange.new(0.5, 2)
	wisps.SpreadAngle = Vector2.new(180, 180)
	wisps.Parent = e.root
	-- a nameplate with its health
	local bb = Instance.new("BillboardGui")
	bb.Name = "Nameplate"
	bb.Size = UDim2.fromOffset(170, 38)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 3.2 * EL.scale, 0)
	bb.MaxDistance = 90
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 20)
	name.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	name.TextSize = 18
	name.Text = EL.name
	name.TextColor3 = Color3.fromRGB(205, 170, 255)
	name.TextStrokeTransparency = 0.35
	name.Parent = bb
	local back = Instance.new("Frame")
	back.Size = UDim2.new(0.86, 0, 0, 13)
	back.Position = UDim2.new(0.07, 0, 0, 22)
	back.BackgroundColor3 = Color3.fromRGB(24, 18, 36)
	back.BorderSizePixel = 0
	Instance.new("UICorner", back).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = ELITE_TINT
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	fill.Parent = back
	local num = Instance.new("TextLabel")
	num.BackgroundTransparency = 1
	num.Size = UDim2.fromScale(1, 1)
	num.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy)
	num.TextSize = 12
	num.TextColor3 = Color3.new(1, 1, 1)
	num.TextStrokeTransparency = 0.3
	num.ZIndex = 3
	num.Text = string.format("%d / %d", e.max, e.max)
	num.Parent = back
	back.Parent = bb
	bb.Parent = e.root
	m:GetAttributeChangedSignal("HP"):Connect(function()
		fill.Size = UDim2.fromScale(math.clamp((m:GetAttribute("HP") or 0) / e.max, 0, 1), 1)
		num.Text = string.format("%d / %d", math.max(0, math.ceil(m:GetAttribute("HP") or 0)), e.max)
	end)
	Remotes.Combat:FireAllClients("poof", e.root.Position, 2.6, "Mistling")
	e.onKill = function(dead)
		for player in dead.hitters do
			if player.Parent then
				Progress.addItem(player, "GloamPlume", 1)
				Progress.addCoins(player, EL.coins)
				Progress.addXP(player, "Combat", EL.xp)
				local data = DataService.get(player)
				local first = data ~= nil and not (data.secrets and data.secrets.Gloam)
				if first then
					data.secrets = data.secrets or {}
					data.secrets.Gloam = true
					Remotes.Hub:FireClient(player, "secret", "Gloam")
				end
				Progress.notify(player, string.format("The Gloam Mistling fades! +1 Gloam Plume, +%d coins%s", EL.coins, if first then ".  Gloamwing cape unlocked in the Wardrobe!" else ""), "reward")
				Progress.push(player)
			end
		end
	end
end
Combat.spawnElite = spawnElite

-- Monsters live in the raid island's folder, which only servers with the raid island put into the world.
-- The plaza calls this when something there spawns one (the tutorial islet's practice dummy).
function Combat.showEnemies()
	if not raidFolder.Parent then
		raidFolder.Parent = workspace
	end
end

function Combat.init(remotes)
	Remotes = remotes
	-- no automatic regeneration script: health comes back out of combat (below) or by eating
	local scripts = StarterPlayer:FindFirstChildOfClass("StarterCharacterScripts")
	if scripts and not scripts:FindFirstChild("Health") then
		local blank = Instance.new("Script")
		blank.Name = "Health"
		blank.Parent = scripts
	end
	local hubOnly = workspace:GetAttribute("ServerMode") == "hub"
	if not hubOnly then
		buildRaidIsland() -- the Gale Spire belongs to island servers; the hub plaza is peaceful
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local kind = prompt:GetAttribute("Kind")
		if kind == "Portal" then
			Combat.travel(player, prompt:GetAttribute("Dest"), prompt:GetAttribute("From"))
		elseif kind == "IslandGate" then
			if Combat.inCombat(player) then
				Progress.notify(player, string.format("You're in a fight - the gate opens %ds after your last blow.", Combat.fightLockLeft(player)), "error")
			else
				Remotes.OpenMenu:FireClient(player, "Islands")
			end
		elseif kind == "Altar" then
			Remotes.OpenMenu:FireClient(player, "Raid")
		end
	end)

	local function onCharacter(player: Player, char: Model)
		busyUntil[player] = nil -- a new life starts free
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum then
			return
		end
		task.wait()
		local max = Combat.maxHealth(player)
		hum.MaxHealth = max
		hum.Health = max
		-- falling is gentle: the body stays whole (the client fades it into light) and the knockout card
		-- names the nearest monster as what did it
		hum.BreakJointsOnDeath = false
		hum.Died:Connect(function()
			local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not root then
				return
			end
			local best, bestD = nil, 45
			for _, e in enemies do
				if e.root and e.root.Parent then
					local d = (e.root.Position - root.Position).Magnitude
					if d < bestD then
						best, bestD = e, d
					end
				end
			end
			if best then
				local names = Config.Hunts and Config.Hunts.Names
				local name = (names and names[best.kind]) or tostring(best.kind)
				Remotes.Combat:FireClient(player, "knockedOut", name)
			end
		end)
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
		lastSwing[p], lastEat[p], lastHurt[p], fightAt[p] = nil, nil, nil, nil
		combo[p], invulnUntil[p], dodgeReady[p], critBuffUntil[p], abilityReady[p], mobTurn[p] = nil, nil, nil, nil, nil, nil
		artReady[p], busyUntil[p] = nil, nil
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
		for k = 1, if hubOnly then 0 else Config.Raid.PracticeMistlings do
			-- spread over the north half of the island, well away from the arrival portal on the south edge
			local a = math.pi + k / (Config.Raid.PracticeMistlings + 1) * math.pi
			practiceSlots[k] = { kind = "Mistling", pos = RAID_CENTER + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22), e = nil, respawnAt = 0, respawn = 20 }
		end
		-- one Stormhorn guards the far north rim
		if not hubOnly then
			table.insert(practiceSlots, { kind = "Stormhorn", pos = RAID_CENTER + Vector3.new(0, 0, -32), e = nil, respawnAt = 0, respawn = 45 })
		end
		while true do
			local dt = task.wait(0.5)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local root, hum = aliveRoot(player)
				local inside = root ~= nil and (inAnyZone(root.Position)
					or (Combat.onMoonveil ~= nil and Combat.onMoonveil(root.Position)))
				-- Armed: the blade may be drawn - in combat zones and on home islands (to cut trees and
				-- rocks), never in the Sky Plaza
				-- Moonveil: the whole island, by its own footprint (its enemy areas stay small)
				local armed = inside
				if root and not armed then
					for _, island in IslandService.all() do
						if flat(root.Position - island.center).Magnitude < IslandService.radius(island) + 8 and math.abs(root.Position.Y - island.center.Y) < 80 then
							armed = true
							break
						end
					end
				end
				if player:GetAttribute("Armed") ~= armed then
					player:SetAttribute("Armed", armed)
					if not armed then
						player:SetAttribute("Drawn", false)
						updateHeldWeapon(player)
					end
				end
				if player:GetAttribute("InRaid") ~= inside then
					player:SetAttribute("InRaid", inside)
					if not armed then
						player:SetAttribute("Drawn", false) -- leaving for the plaza puts the blade away
					end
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
					slot.respawnAt = now + slot.respawn
					if slot.kind == "Mistling" then
						wave.kills += 1
					end
				end
			end
			if wave.kills >= Config.Raid.PracticeMistlings then
				-- a wave cleared: the pack regroups at once, and every few waves a Gloam Mistling leads it
				wave.kills = 0
				wave.n += 1
				local eliteNow = wave.n % Config.Raid.Elite.every == 0 and not (wave.elite and enemies[wave.elite.model])
				for _, slot in practiceSlots do
					if slot.kind == "Mistling" then
						slot.respawnAt = math.min(slot.respawnAt, now + 3)
					end
				end
				for _, player in raidPlayers() do
					if eliteNow then
						Progress.notify(player, "The mist darkens... a Gloam Mistling rises! It carries a Gloam Plume.", "reward")
					else
						local left = Config.Raid.Elite.every - wave.n % Config.Raid.Elite.every
						Progress.notify(player, string.format("Wave cleared! The Mistlings regroup.  (%d more for the Gloam Mistling)", left), "gain")
					end
				end
				if eliteNow then
					task.delay(3, spawnElite)
				end
			end
			for _, slot in practiceSlots do
				if not slot.e and now >= slot.respawnAt then
					slot.e = spawnEnemy(slot.kind, slot.pos, slot.pos)
				end
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		assignSlots(now)
		for _, e in enemies do
			if e.kind ~= "Boss" then
				stepMob(e, dt, now)
			end
		end
		if boss then
			stepBoss(boss, dt, now)
		end
	end)
end

Combat.RaidCenter = RAID_CENTER
Combat.RaidRadius = RAID_RADIUS
-- rebuild the held blade (after a secret changes how it looks)
function Combat.refreshWeapon(player: Player)
	local char = player.Character
	local w = char and char:FindFirstChild("Weapon")
	if w then
		w:Destroy()
	end
	updateHeldWeapon(player)
end
-- shared with the Sky Arena
Combat.spawnEnemy = spawnEnemy
-- every live monster record, for read-only tools (tools/moblab MobScope); a fresh list each call
function Combat.enemies(): { any }
	local list = {}
	for _, e in enemies do
		if e.hp > 0 then
			table.insert(list, e)
		end
	end
	return list
end
Combat.inZone = inZone
Combat.aliveRoot = aliveRoot
Combat.telegraphAt = function(pos: Vector3, radius: number, duration: number)
	return telegraphAt(pos, radius, duration)
end
-- a themed telegraph (client Telegraphs.luau, tools/telegraph/teledesign.py): design name ("Glass", "Ink", "Ripple",
-- "Lotus", "Glaive", "Moonfall", "Wing", "Halo", "Foxfire"), ground point, facing, radius (or a lane's length),
-- wind-up seconds, options ({ width = lane width })
Combat.telegraphShape = function(design: string, pos: Vector3, dir: Vector3?, size: number, duration: number, opts: any?)
	Remotes.Combat:FireAllClients("tele2", design, ground(pos), dir or Vector3.zAxis, size, duration, opts)
end
-- a travelling ring (Telegraphs.wave): rolls from r0 to r1 studs over duration; the caller does the hits
Combat.telegraphWave = function(design: string, pos: Vector3, r0: number, r1: number, duration: number, opts: any?)
	Remotes.Combat:FireAllClients("wave2", design, ground(pos), r0, r1, duration, opts)
end
Combat.hurtPlayer = hurtPlayer -- room hazards and boss moves outside the monster engine (Moonwell Sanctum)
Combat.damageEnemy = damageEnemy -- room hazards that hurt monsters (the Starglass Orrery's moonbeam)
function Combat.isAlive(e): boolean
	return e ~= nil and enemies[e.model] ~= nil
end
-- Studio test probe (reached through ServerStorage.NimbaraDebug "call"): one line per monster of a kind.
function Combat.debugEnemies(player: Player, kind: string): string
	local now, out = os.clock(), {}
	local root = aliveRoot(player)
	for _, e in enemies do
		if e.kind == kind then
			table.insert(out, string.format(
				"%s pos %s home %s target %s chasersOfMe %d dHome %.1f dPlayer %.1f inZone %s safe %s nextAttack %+.1f calm %+.1f windup %s move %s",
				e.kind, tostring(e.pos), tostring(e.home), tostring(e.target), chasers(player),
				e.home and flat(e.pos - e.home).Magnitude or -1, root and (root.Position - e.pos).Magnitude or -1,
				tostring(root and inZone(root.Position, e.zone)), tostring(root and inSafe(root.Position)),
				(e.nextAttack or 0) - now, (e.calmUntil or 0) - now, tostring(e.windup), tostring(e.move)))
		end
	end
	return table.concat(out, "\n")
end
-- Studio test probe: hold every monster of a kind still (its stun path) for `seconds`, so client
-- animation can be measured without the body walking away. Returns how many were held.
function Combat.debugHold(player: Player, kind: string, seconds: number): number
	local n = 0
	for _, e in enemies do
		if e.kind == kind then
			e.stunUntil = os.clock() + (seconds or 5)
			n += 1
		end
	end
	return n
end
function Combat.clearZone(zone)
	for _, e in enemies do
		if e.zone == zone and e.kind ~= "Boss" then
			killEnemy(e)
		end
	end
end
-- Resolve drains slowly once the fight is over
task.spawn(function()
	local R = Config.Resolve
	while true do
		task.wait(0.5)
		local now = os.clock()
		for _, p in Players:GetPlayers() do
			local v = p:GetAttribute("Resolve")
			if v and v > 0 and v < R.Max and now - (fightAt[p] or 0) > R.DecayAfter then
				p:SetAttribute("Resolve", math.max(0, v - R.DecayPerSec * 0.5))
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	ulting[p] = nil
end)

return Combat
