-- Gathering (mining, chopping, fishing), farming (crops + creatures), the market and island visits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Harvest = require(script.Parent.Harvest)

local Gameplay = {}
local Remotes
local rng = Random.new()

local function fmtTime(s: number): string
	s = math.max(0, math.ceil(s))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

local function burst(pos: Vector3, color: Color3, count: number)
	local p = Models.part(workspace, { Size = Vector3.one * 0.2, CFrame = CFrame.new(pos), Transparency = 1, CanCollide = false, CanQuery = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Rate = 0
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Speed = NumberRange.new(6, 12)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Size = NumberSequence.new(0.5, 0)
	pe.Color = ColorSequence.new(color)
	pe.Acceleration = Vector3.new(0, -20, 0)
	pe.Parent = p
	pe:Emit(count)
	game:GetService("Debris"):AddItem(p, 1.5)
end

-- Mining and chopping live in Harvest (strike meter).

---------------------------------------------------------------------------------------------------
-- Fishing: the server picks the bite time; the client shows it and reports the reel; the server checks it.
local fishing: { [Player]: any } = {}

local function castLine(player: Player, island)
	local now = os.clock()
	local st = fishing[player]
	if st and (st.active or st.hooked or now < st.cooldownUntil) then
		return
	end
	local lvl = Progress.level(player, "Gathering")
	local wait = rng:NextNumber(Config.Fishing.minWait, Config.Fishing.maxWait)
	local _, rod = Harvest.tool(player, "rod")
	local window = math.min(Config.Fishing.maxWindow, Config.Fishing.baseWindow + lvl * Config.Fishing.windowPerLevel) + (rod.power - 1) * 0.25
	fishing[player] = { active = true, biteAt = now + wait, window = window, cooldownUntil = 0 }
	-- bobber dangling into the mist below the dock
	local spot = island.dock.PrimaryPart
	local tip = spot.Position + Vector3.new(2, 1, 0)
	-- the float rides on the cloud-water pool below the dock
	local floatAt = if island.pool then island.pool.surface + Vector3.new(-3, 0.25, rng:NextNumber(-2, 2)) else tip + Vector3.new(4, -9, 0)
	local bob = Models.part(island.folder.Features, { Name = "Bobber", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7, CFrame = CFrame.new(floatAt), Color = Color3.fromRGB(230, 60, 60), Material = Enum.Material.SmoothPlastic, CanCollide = false })
	local a0 = Instance.new("Attachment")
	a0.Parent = bob
	local anchor = Models.part(bob, { Size = Vector3.one * 0.1, CFrame = CFrame.new(tip), Transparency = 1, CanCollide = false })
	local a1 = Instance.new("Attachment")
	a1.Parent = anchor
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = 0.05
	beam.Width1 = 0.05
	beam.Color = ColorSequence.new(Color3.fromRGB(240, 240, 240))
	beam.FaceCamera = true
	beam.Parent = bob
	bob:SetAttribute("Bob", true)
	fishing[player].bobber = bob
	Remotes.Fishing:FireClient(player, "cast", wait, window)
end

local function endFishing(player: Player)
	local st = fishing[player]
	if st then
		st.active = false
		st.cooldownUntil = os.clock() + Config.Fishing.cooldown
		if st.bobber then
			st.bobber:Destroy()
			st.bobber = nil
		end
	end
end

-- Better rods pull rarer fish: Glowgill and Stormray weights scale with rod power.
local function rollCatch(lvl: number, rodPower: number)
	local total = 0
	local options = {}
	for _, c in Config.Fishing.catches do
		if lvl >= c.level or (c.id == "Stormray" and rodPower >= 3) then
			local w = c.weight + (c.weightPerLevel or 0) * math.max(0, lvl - c.level)
			if c.id == "Glowgill" or c.id == "Stormray" then
				w *= 1 + 0.4 * (rodPower - 1)
			end
			total += w
			table.insert(options, { c, w })
		end
	end
	local roll = rng:NextNumber() * total
	for _, o in options do
		roll -= o[2]
		if roll <= 0 then
			return o[1]
		end
	end
	return options[1][1]
end

function Gameplay.reel(player: Player)
	local st = fishing[player]
	if not st or not st.active then
		return false, "Not fishing"
	end
	local now = os.clock()
	local island = IslandService.get(player)
	endFishing(player)
	-- small allowance for network latency on both sides of the window
	if now < st.biteAt - 0.15 then
		Remotes.Fishing:FireClient(player, "result", "Too early - the fish swam off!")
		return true
	end
	if now > st.biteAt + st.window + 0.35 then
		Remotes.Fishing:FireClient(player, "result", "Too slow - it got away!")
		return true
	end
	-- hooked: now the fish fights. The client runs a reel bar and reports how well it was timed.
	local lvl = Progress.level(player, "Gathering")
	local _, rod = Harvest.tool(player, "rod")
	local c = rollCatch(lvl, rod.power)
	local F = Config.Fishing
	local R = F.reel[c.id] or { 0.24, 1 }
	-- the server places the reel bar's zone and keeps the bar's timing, so the pull's quality is checked
	-- here instead of taken on the client's word (see Gameplay.land)
	local zone = math.min(0.5, R[1] + (rod.power - 1) * F.reelPerRod)
	local center = rng:NextNumber(0.2 + zone / 2, 0.8 - zone / 2)
	st.hooked = { c = c, at = now, zone = zone, center = center, sweep = R[2] }
	local name = if c.id == "Shard" then "Something glittering" elseif c.id == "Driftwood" then "Something heavy" else "A " .. Config.Items[c.id].name
	if island and island.pool then
		burst(island.pool.surface + Vector3.new(-3, 0.5, 0), Color3.fromRGB(220, 236, 255), 14)
	end
	Remotes.Fishing:FireClient(player, "hooked", {
		name = name,
		zone = zone,
		center = center,
		sweep = R[2],
		rare = c.id == "Stormray" or c.id == "Shard" or c.id == "Glowgill",
	})
	return true
end

-- The reel bar's result. A miss lets the fish go; a perfect pull can land two.
function Gameplay.land(player: Player, quality)
	local st = fishing[player]
	local h = st and st.hooked
	if not h then
		return false, "Nothing on the line"
	end
	st.hooked = nil
	st.cooldownUntil = os.clock() + Config.Fishing.cooldown
	local age = os.clock() - h.at
	if age < 0.2 or age > 9 then
		quality = "miss"
	end
	-- the best pull the timing allows: the marker's place on the bar at any moment the press could have
	-- happened (the hook's trip to the client and the press's trip back, with room for lag). A claimed
	-- quality better than that is lowered to it; honest players always get what they saw.
	if (quality == "perfect" or quality == "good") and h.center then
		local lag = math.clamp(player:GetNetworkPing() * 2 + 0.25, 0.25, 1.5)
		local best = math.huge
		for i = 0, 20 do
			local t = age - lag * i / 20
			if t >= 0 then
				local u = (t / h.sweep) % 2
				local x = if u < 1 then u else 2 - u
				best = math.min(best, math.abs(x - h.center))
			end
		end
		local allowed = if best <= h.zone * 0.2 + 0.03 then "perfect" elseif best <= h.zone / 2 + 0.03 then "good" else "miss"
		local claimed = quality
		if quality == "perfect" and allowed ~= "perfect" then
			quality = allowed
		elseif quality == "good" and allowed == "miss" then
			quality = "miss"
		end
		if quality ~= claimed then
			require(script.Parent.Security).flag(player, "fishing timing", 3)
		end
	end
	local c = h.c
	if quality ~= "perfect" and quality ~= "good" then
		Progress.addXP(player, "Gathering", 2)
		Remotes.Fishing:FireClient(player, "result", "It slipped the hook!")
		return true
	end
	local island = IslandService.get(player)
	local perfect = quality == "perfect"
	local count = if perfect and c.id ~= "Shard" and rng:NextNumber() < Config.Fishing.doubleOnPerfect then 2 else 1
	local text
	if c.id == "Shard" then
		Progress.addShards(player, 1)
		text = "You fished up a Sky Shard!"
	elseif c.id == "Driftwood" then
		Progress.addItem(player, "Wood", 2 * count)
		text = string.format("Driftwood! +%d Sky Oak Log", 2 * count)
	else
		Progress.addItem(player, c.id, count)
		text = if count > 1 then string.format("Perfect pull! Two %s!", Config.Items[c.id].name) else "Caught a " .. Config.Items[c.id].name .. "!"
	end
	Progress.addXP(player, "Gathering", math.floor(c.xp * (if perfect then 1.5 else 1)))
	if island then
		island.data.stats.fished += count
		if island.pool then
			burst(island.pool.surface + Vector3.new(-3, 1, 0), Color3.fromRGB(200, 230, 255), 24)
		end
	end
	Progress.challenge(player, "fish", count)
	Remotes.Fishing:FireClient(player, "result", text, c.id)
	return true
end

function Gameplay.cancelFishing(player: Player)
	endFishing(player)
	if fishing[player] then
		fishing[player].hooked = nil
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- Farming: crops
local function plotState(island, idx: number)
	return island.data.island.plots[tostring(idx)]
end

local function cropProgress(st)
	local def = Config.Crops[st.c]
	local p = (os.time() - st.t) / def.grow
	return math.clamp(p, 0, 1), p >= 1, def.grow - (os.time() - st.t)
end

-- A giant crop: the grown model scaled up from the soil, with a slow golden shimmer over it.
local function giantify(plot)
	local m = plot.crop
	m:ScaleTo(Config.Farm.GiantScale)
	local cf, size = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + Vector3.new(plot.base.X - cf.X, plot.base.Y + 0.3 - (cf.Y - size.Y / 2), plot.base.Z - cf.Z))
	cf, size = m:GetBoundingBox()
	local glowPart = Instance.new("Part")
	glowPart.Name = "GiantGlow"
	glowPart.Anchored, glowPart.CanCollide, glowPart.CanQuery, glowPart.CanTouch = true, false, false, false
	glowPart.Transparency = 1
	glowPart.Size = Vector3.new(size.X, 0.2, size.Z)
	glowPart.CFrame = CFrame.new(cf.X, cf.Y - size.Y / 2 + 0.5, cf.Z)
	glowPart.Parent = m
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 226, 120))
	e.LightEmission = 0.7
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Rate = 6
	e.Speed = NumberRange.new(1.5, 3)
	e.SpreadAngle = Vector2.new(20, 20)
	e.EmissionDirection = Enum.NormalId.Top
	e.Parent = glowPart
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 120)
	light.Brightness = 0.6
	light.Range = 10
	light.Parent = glowPart
end

local function refreshPlot(island, idx: number, force: boolean?)
	local plot = island.plots[idx]
	if not plot then
		return
	end
	local st = plotState(island, idx)
	local prompt = plot.prompt
	local stage
	if not st then
		stage = "empty"
		prompt.ActionText = "Plant"
		prompt.ObjectText = "Empty plot"
	else
		local p, ready, left = cropProgress(st)
		stage = if ready then (if st.g then "giant" else "ready") else tostring(math.floor(p * 5))
		prompt.ActionText = if ready then (if st.g then "Strike it!" else "Harvest") elseif not st.w then "Water" else "Growing"
		prompt.ObjectText = if ready then (if st.g then "Giant " .. st.c .. "! Cut it open with your sword" else st.c .. " is ready!") else string.format("%s  %s%s%s", st.c, fmtTime(left), if st.w then "  (watered)" else "  (thirsty)", if st.f then "  +compost" else "")
	end
	stage = (st and st.c or "") .. stage
	if stage ~= plot.stage or force then
		plot.stage = stage
		if plot.crop then
			plot.crop:Destroy()
			plot.crop = nil
		end
		if st then
			local p, ready = cropProgress(st)
			plot.crop = Models.crop(plot.model, st.c, plot.base + Vector3.new(0, 0.5, 0), p, ready)
			if ready and st.g then
				giantify(plot)
			end
		end
		plot.giantHp = nil
	end
end

local function buildPlots(island)
	island.plots = island.plots or {}
	local tierDef = Config.Tiers[island.data.island.tier]
	for idx = 1, tierDef.plots do
		if not island.plots[idx] then
			local base = IslandService.groundAt(IslandService.world(island, IslandService.PlotPositions[idx]))
			local m = Models.soilPlot(island.folder.Plots, base)
			m.Name = "Plot" .. idx
			local p = IslandService.prompt(m.PrimaryPart, "Plant", "Empty plot", 0, "Plot")
			p:SetAttribute("Plot", idx)
			p.MaxActivationDistance = 8
			island.plots[idx] = { model = m, base = base, prompt = p }
			refreshPlot(island, idx, true)
		end
	end
end

function Gameplay.plant(player: Player, idx: number, crop: string)
	local island = IslandService.get(player)
	local def = Config.Crops[crop]
	if not island or not def or type(idx) ~= "number" or not island.plots[idx] then
		return false, "Can't plant there"
	end
	if plotState(island, idx) then
		return false, "Plot is already planted"
	end
	if Progress.level(player, "Farming") < def.level then
		return false, "Requires Farming level " .. def.level
	end
	local data = island.data
	if data.coins < def.seedCost then
		return false, "Not enough coins for seeds"
	end
	data.coins -= def.seedCost
	local st = { c = crop, t = os.time() }
	-- compost is worked into the soil automatically when you have some
	if (data.inv.Compost or 0) > 0 then
		Progress.addItem(player, "Compost", -1)
		st.f = 1
	end
	-- a giant is decided at planting but only shows once it is fully grown
	if rng:NextNumber() < Config.Farm.GiantChance + (if st.f then Config.Farm.GiantCompost else 0) then
		st.g = 1
	end
	data.island.plots[tostring(idx)] = st
	refreshPlot(island, idx, true)
	Progress.push(player)
	return true
end

-- Plants the same crop on every empty plot (convenience for larger farms).
function Gameplay.plantAll(player: Player, crop: string)
	local island = IslandService.get(player)
	if not island then
		return false, "No island"
	end
	local planted = 0
	for idx in island.plots do
		if not plotState(island, idx) then
			local ok, err = Gameplay.plant(player, idx, crop)
			if not ok then
				if planted == 0 then
					return false, err
				end
				break
			end
			planted += 1
		end
	end
	if planted == 0 then
		return false, "No empty plots"
	end
	return true
end

local function harvest(player: Player, island, idx: number, cut: boolean?)
	local st = plotState(island, idx)
	if not st then
		Remotes.OpenMenu:FireClient(player, "Seeds", idx)
		return
	end
	local _, ready, left = cropProgress(st)
	local def = Config.Crops[st.c]
	local F = Config.Farm
	if not ready then
		if not st.w then
			-- watering once skips part of the remaining growth and improves the harvest quality
			st.w = 1
			st.t -= math.floor(math.min(left, def.grow * F.WaterSkip))
			burst(island.plots[idx].base + Vector3.new(0, 2, 0), Color3.fromRGB(120, 190, 255), 14)
			Remotes.Gather:FireAllClients("water", island.plots[idx].base)
			Progress.addXP(player, "Farming", math.max(1, math.floor(def.xp * 0.2)))
			refreshPlot(island, idx, true)
		else
			Progress.notify(player, string.format("%s will be ready in %s", st.c, fmtTime(left)), "info")
		end
		return
	end
	if st.g and not cut then
		Progress.notify(player, "It's far too big to pull up - draw your sword and cut it open!", "info")
		return
	end
	local n = rng:NextInteger(def.yield[1], def.yield[2]) + (if st.f then F.CompostYield else 0)
	local lvl = Progress.level(player, "Farming")
	local care = (if st.w then F.WaterBonus else 0) + (if st.f then F.CompostBonus else 0)
	local roll = rng:NextNumber()
	local quality = ""
	if roll < F.GoldChance + lvl * F.PerLevel + care * 0.4 then
		quality = "Golden"
		n = math.floor(n * F.GoldMult + 0.5)
	elseif roll < F.GoldChance + F.SilverChance + lvl * F.PerLevel * 2 + care then
		quality = "Silver"
		n = math.floor(n * F.SilverMult + 0.5)
	end
	local pdata = DataService.get(player)
	local lucky = pdata ~= nil and pdata.secrets ~= nil and pdata.secrets.Lantern == true and rng:NextNumber() < Config.SecretLuck
	if lucky then
		n *= 2 -- the Lucky Clover (a secret)
	end
	local giant = st.g ~= nil
	if giant then
		n *= F.GiantMult
		Progress.addShards(player, 1)
	end
	local got = Progress.addItem(player, st.c, n)
	island.data.island.plots[tostring(idx)] = nil
	island.data.stats.harvested += 1
	burst(island.plots[idx].base + Vector3.new(0, 2, 0), if quality == "Golden" then Color3.fromRGB(255, 214, 90) else Config.Items[st.c].color, if quality == "" then 16 else 34)
	refreshPlot(island, idx, true)
	Progress.addXP(player, "Farming", (def.xp + (if quality == "Golden" then def.xp else 0)) * (if giant then 2 else 1))
	Progress.challenge(player, "harvest", 1)
	Progress.notify(player, string.format("%s%s%s+%d %s%s", if giant then "GIANT " .. st.c .. "!  " else "", if lucky then "Lucky clover!  " else "", if quality ~= "" then quality .. " harvest!  " else "", got, Config.Items[st.c].name, if giant then "   +1 Sky Shard" else ""), if quality == "Golden" or giant then "reward" else "gain")
end

-- Called (through Harvest) when a sword swing hits no monster and no tree or rock: strikes a ripe
-- giant crop in reach on the player's own island. Returns true if one was struck.
function Gameplay.giantSwing(player: Player, root: BasePart, look: Vector3, finisher: boolean): boolean
	local island = IslandService.get(player)
	if not island or not island.plots then
		return false
	end
	local best, bestD
	for idx, plot in island.plots do
		local st = plotState(island, idx)
		if st and st.g and plot.crop then
			local _, ready = cropProgress(st)
			local to = (plot.base - root.Position) * Vector3.new(1, 0, 1)
			local d = to.Magnitude
			if ready and d < 9 and math.abs(plot.base.Y - root.Position.Y) < 9 and (d < 3 or to.Unit:Dot(look) > -0.1) and (not bestD or d < bestD) then
				best, bestD = idx, d
			end
		end
	end
	if not best then
		return false
	end
	local plot = island.plots[best]
	plot.giantHp = (plot.giantHp or Config.Farm.GiantHp) - (if finisher then 2 else 1)
	local pos = plot.base + Vector3.new(0, 2, 0)
	Remotes.Gather:FireAllClients("hit", pos, "Crop", if finisher then "perfect" else "good", player, plot.crop)
	if plot.giantHp <= 0 then
		plot.giantHp = nil
		Remotes.Gather:FireAllClients("broke", pos, "Crop")
		harvest(player, island, best, true)
		Progress.push(player)
	end
	return true
end

-- Waters every thirsty growing plot (a quick lap of the farm), used by the farm menu button.
function Gameplay.waterAll(player: Player)
	local island = IslandService.get(player)
	if not island then
		return false, "No island"
	end
	local n = 0
	for idx in island.plots do
		local st = plotState(island, idx)
		if st and not st.w then
			local _, ready = cropProgress(st)
			if not ready then
				harvest(player, island, idx)
				n += 1
			end
		end
	end
	if n == 0 then
		return false, "Nothing needs water"
	end
	Progress.notify(player, string.format("Watered %d plot%s", n, if n == 1 then "" else "s"), "info")
	return true
end

-- Bag upgrades are bought at the market.
function Gameplay.upgradeBag(player: Player)
	local data = DataService.get(player)
	local nextTier = Config.Bag[data.bag + 1]
	if not nextTier then
		return false, "Your bag is as big as it gets"
	end
	if data.coins < nextTier.coins then
		return false, "Not enough coins"
	end
	if not Progress.has(player, nextTier.cost) then
		return false, "Missing materials"
	end
	Progress.take(player, nextTier.cost)
	data.coins -= nextTier.coins
	data.bag += 1
	Progress.notify(player, string.format("Bag upgraded: holds %d items", nextTier.size), "level")
	Progress.push(player)
	return true
end

---------------------------------------------------------------------------------------------------
-- Farming: creatures
local function creatureReady(entry, data)
	local def = Config.Creatures[entry.k]
	local cap = math.floor(Config.offlineCap(data) / def.interval)
	local n = math.min(cap, math.floor((os.time() - entry.t) / def.interval))
	return n, cap, def
end

local function spawnCreature(island, entry, index: number)
	local pen = IslandService.groundAt(IslandService.world(island, Vector3.new(-17, 0, -19)))
	local cf = CFrame.new(pen + Vector3.new(rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4))) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	local m = Models.creature(island.folder.Creatures, entry.k, cf)
	m:SetAttribute("Index", index)
	local p = IslandService.prompt(m.PrimaryPart, "Collect", entry.k, 0, "Creature")
	p.MaxActivationDistance = 9
	p:SetAttribute("Index", index)
	return { model = m, entry = entry, prompt = p, pen = pen }
end

local function rebuildCreatures(island)
	for _, c in island.creatures or {} do
		c.model:Destroy()
	end
	island.creatures = {}
	for i, entry in island.data.island.creatures do
		island.creatures[i] = spawnCreature(island, entry, i)
	end
end

function Gameplay.adopt(player: Player, kind: string)
	local island = IslandService.get(player)
	local def = Config.Creatures[kind]
	if not island or not def then
		return false, "Unknown creature"
	end
	local lvl = Progress.level(player, "Farming")
	if lvl < def.level then
		return false, "Requires Farming level " .. def.level
	end
	local list = island.data.island.creatures
	if #list >= Config.maxCreatures(lvl) then
		return false, "Your pen is full - raise Farming to fit more"
	end
	if island.data.coins < def.cost then
		return false, "Not enough coins"
	end
	island.data.coins -= def.cost
	local entry = { k = kind, t = os.time() }
	table.insert(list, entry)
	island.creatures[#list] = spawnCreature(island, entry, #list)
	Progress.notify(player, "A " .. kind .. " joined your island!", "level")
	Progress.push(player)
	return true
end

local function collect(player: Player, island, index: number)
	local c = island.creatures[index]
	if not c then
		return
	end
	local n, cap, def = creatureReady(c.entry, island.data)
	if n <= 0 then
		local left = def.interval - (os.time() - c.entry.t)
		Progress.notify(player, string.format("%s needs %s more", c.entry.k, fmtTime(left)), "info")
		return
	end
	if n >= cap then
		c.entry.t = os.time()
	else
		c.entry.t += n * def.interval
	end
	Progress.addItem(player, def.item, n)
	Progress.addXP(player, "Farming", def.xp * n)
	Progress.challenge(player, "collect", n)
	burst(c.model.PrimaryPart.Position + Vector3.new(0, 3, 0), Config.Items[def.item].color, 12)
	Progress.notify(player, string.format("+%d %s", n, Config.Items[def.item].name), "gain")
end

---------------------------------------------------------------------------------------------------
-- Market
function Gameplay.sell(player: Player, item: string, amount)
	local data = DataService.get(player)
	local def = Config.Items[item]
	if not def or not data then
		return false, "Can't sell that"
	end
	local have = data.inv[item] or 0
	local n = if amount == "all" then have else math.floor(tonumber(amount) or 0)
	if n ~= n or n <= 0 or n > have then -- (n ~= n: NaN, which passes every comparison)
		return false, "You don't have that many"
	end
	if def.sell <= 0 then
		return false, "That can't be sold"
	end
	if def.weapon then
		-- a blade is never sold out of your hands: keep at least one, and not the one you hold
		local blades = 0
		for id, c in data.inv do
			local d = Config.Items[id]
			if d and d.weapon then
				blades += c
			end
		end
		if blades - n < 1 then
			return false, "That's your only blade - keep at least one"
		end
		if data.gear.weapon == item and have - n < 1 then
			return false, "You're holding that blade - equip another one before selling it"
		end
	end
	local price = Config.sellPrice(item)
	local earned = n * price
	Progress.addItem(player, item, -n)
	if (data.inv[item] or 0) == 0 then
		for slot, id in data.gear do
			if id == item then
				data.gear[slot] = "" -- sold the last one: unequip it
			end
		end
	end
	Progress.addCoins(player, earned)
	Progress.challenge(player, "sell", earned)
	Progress.notify(player, string.format("Sold %d %s for %d coins%s", n, def.name, earned, if price > def.sell then "  (in demand: double price!)" else ""), if price > def.sell then "reward" else "gain")
	return true
end

---------------------------------------------------------------------------------------------------
-- Visiting
function Gameplay.teleport(player: Player, cf: CFrame)
	local char = player.Character
	if char and char.PrimaryPart then
		char:PivotTo(cf)
	end
end

function Gameplay.visit(player: Player, userId)
	local target = Players:GetPlayerByUserId(tonumber(userId) or 0)
	local island = target and IslandService.get(target)
	if not island then
		return false, "That island isn't here right now"
	end
	Gameplay.teleport(player, IslandService.spawnCFrame(island))
	if target ~= player then
		DataService.get(player).stats.visits += 1
		Progress.challenge(player, "visit", 1)
		Progress.notify(target, player.DisplayName .. " is visiting your island!", "info")
	end
	return true
end

---------------------------------------------------------------------------------------------------
local function islandOf(inst: Instance)
	local f = inst
	while f and f.Parent ~= workspace.Islands do
		f = f.Parent
	end
	return f
end

function Gameplay.onPrompt(prompt: ProximityPrompt, player: Player)
	local kind = prompt:GetAttribute("Kind")
	local folder = islandOf(prompt)
	if not kind or not folder then
		return
	end
	if kind == "Door" then
		IslandService.toggleDoor(prompt)
		return
	end
	if kind == "IslandGate" then
		return -- anyone may use the Sky Gate; Combat opens the travel menu
	end
	if folder:GetAttribute("OwnerId") ~= player.UserId then
		Progress.notify(player, "Only the island's owner can do that.", "error")
		return
	end
	local island = IslandService.get(player)
	if not island then
		return
	end
	if kind == "Fish" then
		castLine(player, island)
	elseif kind == "Plot" then
		harvest(player, island, prompt:GetAttribute("Plot"))
	elseif kind == "Creature" then
		collect(player, island, prompt:GetAttribute("Index"))
	elseif kind == "Market" then
		Remotes.OpenMenu:FireClient(player, "Market")
	elseif kind == "Heart" then
		Remotes.OpenMenu:FireClient(player, "Heart")
	elseif kind == "Pen" then
		Remotes.OpenMenu:FireClient(player, "Pen")
	elseif kind == "Workbench" then
		Remotes.OpenMenu:FireClient(player, "Craft")
	end
end

-- Offline progress counts for at most Config.offlineCap(data) (longer with the Grow Lamp pass).
function Gameplay.applyOfflineCap(data, away: number)
	local excess = away - Config.offlineCap(data)
	if excess <= 0 then
		return
	end
	for _, st in data.island.plots do
		st.t += excess
	end
end

function Gameplay.init(remotes)
	Harvest.cropHook = Gameplay.giantSwing
	Remotes = remotes
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		Gameplay.onPrompt(prompt, player)
	end)
	IslandService.onSpawned(function(_, island)
		buildPlots(island)
		rebuildCreatures(island)
	end)
	IslandService.onExpanded(function(_, island)
		buildPlots(island)
	end)
	Players.PlayerRemoving:Connect(function(player)
		endFishing(player)
		fishing[player] = nil
	end)
	-- crop visuals / prompt text, creature labels and wandering
	task.spawn(function()
		while true do
			for _, island in IslandService.all() do
				if island.plots then
					for idx in island.plots do
						refreshPlot(island, idx)
					end
				end
				for _, c in island.creatures or {} do
					local n, cap = creatureReady(c.entry, island.data)
					c.prompt.ObjectText = if n > 0 then string.format("%s  (%d ready%s)", c.entry.k, n, if n >= cap then ", full" else "") else c.entry.k
					c.prompt.ActionText = if n > 0 then "Collect" else "Pet"
					if rng:NextNumber() < 0.35 and c.model.PrimaryPart then
						local root = c.model.PrimaryPart
						local target = c.pen + Vector3.new(rng:NextNumber(-5, 5), 0, rng:NextNumber(-5, 5))
						local here = root.Position
						local goal = Vector3.new(target.X, here.Y, target.Z)
						local dist = (goal - here).Magnitude
						if dist > 1 then
							root.CFrame = CFrame.lookAt(here, goal)
							TweenService:Create(root, TweenInfo.new(dist / 4, Enum.EasingStyle.Sine), { CFrame = CFrame.lookAt(goal, goal + (goal - here).Unit) }):Play()
						end
					end
				end
			end
			task.wait(2)
		end
	end)
end

return Gameplay
