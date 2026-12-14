-- The Thornwild: a wild, overgrown island off the Sky Plaza, the first region to explore. Ancient
-- wayshrines pay Exploring XP the first time each is found, thornberry and wildroot bushes refill
-- for everyone on the server, one hidden cache can be dug up per player per day (a signpost hints
-- where), and Bramblehogs roam the glades: charging boars that drop Thornhide for new gear.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Combat = require(script.Parent.Combat)

local Wilds = {}
local W = Config.Wilds
local CENTER = Vector3.new(-210, Config.IslandTopY, 40)
-- the explorers' camp just inside the portal: a ring of ward stones monsters can't cross
local CAMP = Vector2.new(0, -(W.Radius - 22))
local zone = {
	center = CENTER,
	radius = W.Radius,
	safe = { center = CENTER + Vector3.new(CAMP.X, 0, CAMP.Y), radius = W.SafeRadius },
}
Combat.Zones.Wilds = zone

local Remotes
local folder: Folder
local rng = Random.new()

-- landmarks (offsets from the centre). Shrines pay once each; caches rotate daily among the spots.
local SHRINES = {
	{ id = "Mossgate", at = Vector2.new(-58, 38) },
	{ id = "Thornrise", at = Vector2.new(52, -45) },
	{ id = "Stillwater", at = Vector2.new(20, 70) },
	{ id = "Redwood Hollow", at = Vector2.new(-66, -40) },
}
local CACHE_SPOTS = {
	{ at = Vector2.new(-74, -12), hint = "under the tallest redwoods on the west rim" },
	{ at = Vector2.new(74, 16), hint = "past the broken pillars to the east" },
	{ at = Vector2.new(-42, -72), hint = "near the cliff edge, west of the camp" },
	{ at = Vector2.new(28, 42), hint = "between the pond and Stillwater shrine" },
	{ at = Vector2.new(-40, 72), hint = "where the glowcaps crowd the north woods" },
	{ at = Vector2.new(14, -24), hint = "in the bramble thicket by the dens" },
}
local DENS = {
	Vector2.new(-31, -24), Vector2.new(34, -14), Vector2.new(-10, 31), Vector2.new(50, 38), Vector2.new(-52, 10),
	Vector2.new(16, -50), Vector2.new(-64, -50), Vector2.new(72, -36), Vector2.new(-30, 70), Vector2.new(6, 78),
	Vector2.new(78, 6), Vector2.new(-82, -8), Vector2.new(44, -64), Vector2.new(2, 4),
}
local POND = Vector2.new(46, 58)
local PILLARS = Vector2.new(64, -4)

local forage = {} -- [prompt] = { kind, model, ready }
local dens = {} -- [i] = { e = enemy record?, at = respawn time }
local cacheModel: Model?
local cacheDay = -1
local hintSign: Model?

local function ground(x: number, z: number): Vector3
	return IslandService.groundAt(CENTER + Vector3.new(x, 0, z))
end

local function near(v: Vector2, list, dist: number): boolean
	for _, o in list do
		local p = if typeof(o) == "Vector2" then o else o.at
		if (v - p).Magnitude < dist then
			return true
		end
	end
	return false
end

-- keep the camp and the trail from it into the island clear
local function inCamp(v: Vector2, pad: number): boolean
	return (v - CAMP).Magnitude < W.SafeRadius + pad
end
local function onTrail(v: Vector2, pad: number): boolean
	return math.abs(v.X) < pad and v.Y < -6 and v.Y > CAMP.Y
end

---------------------------------------------------------------------------------------------------
-- The island
local function build()
	folder = Instance.new("Folder")
	folder.Name = "Thornwild"
	local T = workspace.Terrain
	local R = W.Radius
	T:FillCylinder(CFrame.new(CENTER + Vector3.new(0, -70, 0)), 280, R + 22, Enum.Material.Air)
	IslandService.sculpt(CENTER, R + 8, 7272)
	local prng = Random.new(7373)
	-- rolling ground: grassy knolls, bare earth and leaf litter under the big trees
	for _ = 1, 20 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(12, R - 12)
		local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if not near(v, SHRINES, 12) and not near(v, { POND }, 18) and not inCamp(v, 6) then
			local r = prng:NextNumber(7, 13)
			T:FillBall(CENTER + Vector3.new(v.X, Config.GroundOffset - r * 0.8, v.Y), r, Enum.Material.Grass)
		end
	end
	for _ = 1, 16 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(8, R - 8)
		T:FillCylinder(CFrame.new(CENTER + Vector3.new(math.cos(a) * d, Config.GroundOffset - 0.8, math.sin(a) * d)), 2.4, prng:NextNumber(3, 6), Enum.Material.Ground)
	end
	for _ = 1, 22 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(R * 0.5, R - 6)
		T:FillCylinder(CFrame.new(CENTER + Vector3.new(math.cos(a) * d, Config.GroundOffset - 0.8, math.sin(a) * d)), 2.4, prng:NextNumber(5, 9), Enum.Material.LeafyGrass)
	end
	-- a still pond with a mud rim
	local pc = CENTER + Vector3.new(POND.X, 0, POND.Y)
	T:FillCylinder(CFrame.new(pc + Vector3.new(0, Config.GroundOffset - 0.8, 0)), 2.4, 12, Enum.Material.Mud)
	T:FillBall(pc + Vector3.new(0, Config.GroundOffset + 1.5, 0), 10, Enum.Material.Air)
	T:FillCylinder(CFrame.new(pc + Vector3.new(0, Config.GroundOffset - 2.2, 0)), 1.6, 9, Enum.Material.Water)
	-- the camp clearing and the trail from it into the island
	T:FillCylinder(CFrame.new(CENTER + Vector3.new(CAMP.X, Config.GroundOffset - 0.8, CAMP.Y)), 2.4, 9, Enum.Material.Ground)
	for k = 0, 16 do
		local z = -(R - 6) + k * 5.5
		T:FillCylinder(CFrame.new(CENTER + Vector3.new(math.sin(k * 0.7) * 2, Config.GroundOffset - 0.8, z)), 2.4, 3.2, Enum.Material.Ground)
	end
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	-- the redwood forest: giants crowd the outer half of the island and thin to glades at its heart
	local giants = {}
	for tries = 1, 600 do
		if #giants >= 46 then
			break
		end
		local a, d = prng:NextNumber(0, math.pi * 2), R * math.sqrt(prng:NextNumber(0.14, 0.9))
		local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if not near(v, giants, 13) and not near(v, SHRINES, 13) and not near(v, CACHE_SPOTS, 9) and not near(v, DENS, 10)
			and not near(v, { POND }, 18) and not near(v, { PILLARS }, 16) and not inCamp(v, 6) and not onTrail(v, 9) then
			table.insert(giants, v)
			Models.redwood(decor, ground(v.X, v.Y), prng, if d > R * 0.6 then prng:NextNumber(1, 1.25) else prng:NextNumber(0.8, 1))
		end
		if tries % 40 == 0 then
			task.wait()
		end
	end
	-- younger broadleaf trees in the glades
	local young = 0
	for _ = 1, 200 do
		if young >= 22 then
			break
		end
		local a, d = prng:NextNumber(0, math.pi * 2), R * math.sqrt(prng:NextNumber(0.02, 0.5))
		local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if not near(v, giants, 9) and not near(v, SHRINES, 8) and not near(v, CACHE_SPOTS, 5) and not near(v, DENS, 7)
			and not near(v, { POND }, 14) and not inCamp(v, 3) and not onTrail(v, 6) then
			table.insert(giants, v)
			Models.tree(decor, ground(v.X, v.Y), prng)
			young += 1
		end
	end
	-- fallen giants
	for _ = 1, 8 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(R * 0.35, R * 0.85)
		local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if not near(v, SHRINES, 14) and not near(v, DENS, 10) and not near(v, CACHE_SPOTS, 10) and not inCamp(v, 10) and not onTrail(v, 14) and not near(v, { POND }, 20) then
			Models.fallenLog(decor, ground(v.X, v.Y), prng)
		end
	end
	task.wait()
	-- the forest floor: ferns thick under the giants, bushes, flowers, stones and glowcaps
	for _ = 1, 140 do
		local a, d = prng:NextNumber(0, math.pi * 2), R * math.sqrt(prng:NextNumber(0.05, 0.93))
		local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if not onTrail(v, 3) and not near(v, { POND }, 12) and not near(v, SHRINES, 4) then
			Models.fern(decor, ground(v.X, v.Y), prng)
		end
	end
	for _ = 1, 140 do
		local a, d = prng:NextNumber(0, math.pi * 2), R * math.sqrt(prng:NextNumber(0.02, 0.92))
		local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if not near(v, SHRINES, 5) and not near(v, { POND }, 12) and not onTrail(v, 3) and not inCamp(v, -8) then
			local roll = prng:NextNumber()
			local kind = if roll < 0.38 then "Bush" elseif roll < 0.58 then "Flowers" elseif roll < 0.78 then "Stones" else "Glowcaps"
			Models.scenery(decor, kind, ground(v.X, v.Y), prng)
		end
	end
	-- broken pillars of an older age to the east
	for k = 0, 6 do
		local v = PILLARS + Vector2.new(prng:NextNumber(-6, 6), -15 + k * 5)
		Models.ruinPillar(decor, ground(v.X, v.Y), prng, prng:NextNumber(3, 11))
	end
	decor.Parent = folder
	-- wayshrines
	for i, s in SHRINES do
		local base = ground(s.at.X, s.at.Y)
		local face = CFrame.lookAt(base, Vector3.new(CENTER.X, base.Y, CENTER.Z))
		local m = Models.wayshrine(folder, face, 100 + i)
		m.Name = "Wayshrine_" .. s.id
		local p = IslandService.prompt(m.PrimaryPart, "Attune", s.id .. " Wayshrine", 1.5, "Wayshrine")
		p:SetAttribute("Id", s.id)
		p.MaxActivationDistance = 10
		p.RequiresLineOfSight = false
	end
	-- forage bushes and roots
	local fr = Random.new(8181)
	local placed = {}
	local function addForage(kind: string, count: number)
		local n = 0
		for _ = 1, 400 do
			if n >= count then
				break
			end
			local a, d = fr:NextNumber(0, math.pi * 2), fr:NextNumber(10, R - 8)
			local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
			if not near(v, placed, 9) and not near(v, SHRINES, 7) and not near(v, { POND }, 14) and not near(v, giants, 5) and not inCamp(v, 2) then
				table.insert(placed, v)
				local m = Models.forage(folder, kind, ground(v.X, v.Y), fr:NextInteger(1, 1e6))
				local p = IslandService.prompt(m.PrimaryPart, "Forage", Config.Items[kind].name, 1.0, "Forage")
				p.MaxActivationDistance = 9
				forage[p] = { kind = kind, model = m, ready = true }
				n += 1
			end
		end
	end
	addForage("Thornberry", 14)
	addForage("Wildroot", 10)
	-- the portal home at the island's south edge, and the camp just inside it
	local rp = ground(0, -(R - 4))
	local portal = Models.portal(folder, CFrame.lookAt(rp, Vector3.new(CENTER.X, rp.Y, CENTER.Z)), Color3.fromRGB(140, 230, 160), "Home Island")
	local pp = IslandService.prompt(portal.PrimaryPart, "Travel", "Back to your island", 0, "Portal")
	pp:SetAttribute("Dest", "Home")
	pp:SetAttribute("From", "Wilds")
	pp.MaxActivationDistance = 12
	local cb = ground(CAMP.X + 5, CAMP.Y + 1)
	Models.camp(folder, CFrame.lookAt(cb, Vector3.new(CENTER.X, cb.Y, CENTER.Z)))
	local wr = Random.new(4242)
	local campCenter = CENTER + Vector3.new(CAMP.X, 0, CAMP.Y)
	for k = 0, 15 do
		local a = k / 16 * math.pi * 2 + 0.1
		local v = CAMP + Vector2.new(math.cos(a), math.sin(a)) * W.SafeRadius
		if (v - Vector2.new(0, -(R - 4))).Magnitude > 7 and v.Magnitude < R - 2 then
			Models.wardStone(folder, ground(v.X, v.Y), campCenter, wr)
		end
	end
	local sp = ground(-7, CAMP.Y + 14)
	Models.signpost(folder, CFrame.lookAt(sp, Vector3.new(CENTER.X - 7, sp.Y, CENTER.Z - 200)), "The Thornwild")
	local hp = ground(7, CAMP.Y + 14)
	hintSign = Models.signpost(folder, CFrame.lookAt(hp, Vector3.new(CENTER.X + 7, hp.Y, CENTER.Z - 200)), "")
	local campSign = ground(-9, CAMP.Y - 2)
	Models.signpost(folder, CFrame.lookAt(campSign, Vector3.new(CENTER.X + 30, campSign.Y, CENTER.Z + CAMP.Y - 2)), "Safe Camp")
	Combat.destinations.Wilds = {
		cf = CFrame.lookAt(rp + Vector3.new(0, 4, 7), Vector3.new(CENTER.X, rp.Y + 4, CENTER.Z)),
		text = "The Thornwild. Rest at the camp - nothing can hurt you inside the ward stones. Then head into the redwoods: find the old wayshrines, forage the bushes and dig up today's hidden cache once you've brought down the huge Cache Warden guarding it. Step out of a Bramblehog's lane when it charges!",
	}
	folder.Parent = workspace
end

---------------------------------------------------------------------------------------------------
-- Daily cache
local function placeCache()
	local day = Config.dayIndex()
	if day == cacheDay and cacheModel then
		return
	end
	cacheDay = day
	if cacheModel then
		cacheModel:Destroy()
	end
	local spot = CACHE_SPOTS[day % #CACHE_SPOTS + 1]
	local base = ground(spot.at.X, spot.at.Y)
	cacheModel = Models.cache(folder, CFrame.new(base) * CFrame.Angles(0, (day * 1.7) % (math.pi * 2), 0))
	local p = IslandService.prompt(cacheModel.PrimaryPart, "Dig Up", "Hidden Cache", 2.5, "Cache")
	p.MaxActivationDistance = 8
	if hintSign then
		for _, l in hintSign:GetDescendants() do
			if l:IsA("TextLabel") then
				l.Text = "Cache: " .. spot.hint
			end
		end
	end
end

-- The Cache Warden: an old, huge Bramblehog that beds down beside today's cache. While it lives the
-- cache stays buried, so the daily dig is a real fight, not a run past the boars.
local warden = { e = nil, at = 0 }
local function wardenAlive(): boolean
	return warden.e ~= nil and Combat.isAlive(warden.e)
end

local function stepWarden()
	local now = os.clock()
	if warden.e and not Combat.isAlive(warden.e) then
		warden.e = nil
		warden.at = now + W.RespawnTime * 3
	end
	if warden.e or now < warden.at then
		return
	end
	local spot = CACHE_SPOTS[cacheDay % #CACHE_SPOTS + 1]
	local pos = ground(spot.at.X + 4, spot.at.Y + 3)
	local e = Combat.spawnEnemy("Bramblehog", pos, pos, {
		zone = zone,
		scale = W.WardenScale,
		hp = W.WardenHP,
		damage = W.WardenDamage,
		aggro = 26,
		stomp = { radius = W.WardenStompRadius, telegraph = 0.9, damage = 0.8 },
		enrageAt = 0.4,
	})
	e.roam = 5 -- it never strays far from its cache
	e.model:SetAttribute("Title", "Cache Warden")
	e.onKill = function(dead)
		for player in dead.hitters do
			if player.Parent then
				Progress.addCoins(player, W.WardenCoins)
				Progress.addXP(player, "Exploring", W.WardenXP)
				Progress.addItem(player, "Thornhide", 3)
				Progress.notify(player, string.format("The Cache Warden falls! +%d coins, +3 Thornhide. Today's cache is unguarded - dig it up!", W.WardenCoins), "reward")
			end
		end
	end
	-- a nameplate with its health, so players can see what they're up against
	local bb = Instance.new("BillboardGui")
	bb.Name = "Nameplate"
	bb.Size = UDim2.fromOffset(170, 34)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.5 * W.WardenScale, 0)
	bb.MaxDistance = 90
	bb.AlwaysOnTop = false
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 20)
	name.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	name.TextSize = 18
	name.Text = "Cache Warden"
	name.TextColor3 = Color3.fromRGB(255, 196, 150)
	name.TextStrokeTransparency = 0.35
	name.Parent = bb
	local back = Instance.new("Frame")
	back.Size = UDim2.new(0.8, 0, 0, 7)
	back.Position = UDim2.new(0.1, 0, 0, 23)
	back.BackgroundColor3 = Color3.fromRGB(30, 20, 22)
	back.BorderSizePixel = 0
	Instance.new("UICorner", back).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(230, 96, 70)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	fill.Parent = back
	back.Parent = bb
	bb.Parent = e.root
	e.model:GetAttributeChangedSignal("HP"):Connect(function()
		fill.Size = UDim2.fromScale(math.clamp((e.model:GetAttribute("HP") or 0) / e.max, 0, 1), 1)
	end)
	e.model:GetAttributeChangedSignal("Enraged"):Connect(function()
		-- wounded and frantic: it glows ember-red and says so
		name.Text = "Cache Warden - enraged!"
		name.TextColor3 = Color3.fromRGB(255, 110, 80)
		local glow = Instance.new("Highlight")
		glow.FillColor = Color3.fromRGB(255, 70, 40)
		glow.FillTransparency = 0.8
		glow.OutlineColor = Color3.fromRGB(255, 150, 90)
		glow.OutlineTransparency = 0.4
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = e.model
	end)
	warden.e = e
end

local function dig(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local ex = data.explore
	local day = Config.dayIndex()
	if ex.cacheDay == day then
		Progress.notify(player, "You've already dug up today's cache. A new one is buried every day.", "info")
		return
	end
	if wardenAlive() then
		Progress.notify(player, "The Cache Warden guards this spot - bring it down before you dig.", "error")
		return
	end
	ex.cacheDay = day
	local lv = data.skills.Exploring.level
	local coins = rng:NextInteger(W.CacheCoins[1], W.CacheCoins[2]) + lv * 4
	Progress.addCoins(player, coins)
	Progress.addXP(player, "Exploring", W.CacheXP)
	local text = string.format("Hidden cache!  +%d coins", coins)
	if rng:NextNumber() < W.CacheShardChance then
		Progress.addShards(player, 1)
		text ..= "  +1 Sky Shard"
	end
	-- a handful of useful materials
	local loot = { { "Wildroot", 2 }, { "Thornberry", 3 }, { "Ore", 3 }, { "MistEssence", 2 } }
	local pick = loot[rng:NextInteger(1, #loot)]
	local got = Progress.addItem(player, pick[1], pick[2])
	if got > 0 then
		text ..= string.format("  +%d %s", got, Config.Items[pick[1]].name)
	end
	data.stats.caches += 1
	Progress.notify(player, text, "reward")
	Remotes.Wilds:FireClient(player, "cache", cacheModel and cacheModel.PrimaryPart.Position)
	Progress.push(player)
end

---------------------------------------------------------------------------------------------------
-- Wayshrines and foraging
local function attune(player: Player, prompt: ProximityPrompt)
	local data = DataService.get(player)
	if not data then
		return
	end
	local id = prompt:GetAttribute("Id")
	local ex = data.explore
	if ex.found[id] then
		Progress.notify(player, "The " .. id .. " wayshrine already knows you. Its waters restore you.", "info")
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.Health = hum.MaxHealth
		end
		Remotes.Wilds:FireClient(player, "heal", prompt.Parent.Position)
		return
	end
	ex.found[id] = true
	ex.count = 0
	for _ in ex.found do
		ex.count += 1
	end
	Progress.addXP(player, "Exploring", W.ShrineXP)
	Progress.addCoins(player, W.ShrineCoins)
	local text = string.format("Wayshrine found: %s  (%d/%d)  +%d coins", id, ex.count, #SHRINES, W.ShrineCoins)
	if ex.count == #SHRINES then
		Progress.addShards(player, 2)
		text ..= "  Every Thornwild shrine found! +2 Sky Shards"
	end
	Progress.notify(player, text, "reward")
	Remotes.Wilds:FireClient(player, "shrine", prompt.Parent.Position, id)
	Progress.push(player)
end

local function pick(player: Player, prompt: ProximityPrompt)
	local node = forage[prompt]
	if not node or not node.ready then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local y = W.ForageYield[node.kind]
	local n = rng:NextInteger(y[1], y[2])
	local double = rng:NextNumber() < W.DoublePerLevel * data.skills.Exploring.level
	if double then
		n *= 2
	end
	local got = Progress.addItem(player, node.kind, n)
	if got <= 0 then
		return -- bag full (already warned)
	end
	node.ready = false
	prompt.Enabled = false
	for _, d in node.model:GetDescendants() do
		if d.Name == "Fruit" and d:IsA("BasePart") then
			d.Transparency = 1
		end
	end
	Progress.addXP(player, "Exploring", W.ForageXP)
	data.stats.foraged += 1
	Remotes.Wilds:FireAllClients("forage", node.model.PrimaryPart.Position, node.kind, got, double, player)
	task.delay(W.ForageRespawn * rng:NextNumber(0.85, 1.15), function()
		node.ready = true
		prompt.Enabled = true
		for _, d in node.model:GetDescendants() do
			if d.Name == "Fruit" and d:IsA("BasePart") then
				d.Transparency = 0
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Bramblehogs: each den keeps one beast; a new one wanders in a while after it falls
local function stepDens()
	local now = os.clock()
	for i, v in DENS do
		local d = dens[i]
		if not d then
			d = { at = now + (i - 1) * 0.5 }
			dens[i] = d
		end
		if d.e and not Combat.isAlive(d.e) then
			d.e = nil
			d.at = now + W.RespawnTime * rng:NextNumber(0.8, 1.2)
		end
		if not d.e and now >= d.at and i <= W.Bramblehogs then
			local pos = ground(v.X, v.Y)
			d.e = Combat.spawnEnemy("Bramblehog", pos, pos, { zone = zone })
		end
	end
end

function Wilds.init(remotes)
	Remotes = remotes
	build()
	placeCache()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local kind = prompt:GetAttribute("Kind")
		if (kind == "Wayshrine" or kind == "Forage" or kind == "Cache") and Combat.threatened(player) then
			-- no picking berries with a boar on your heels: drive it off first
			Progress.notify(player, "A beast is on you - drive it off first!", "error")
			return
		end
		if kind == "Wayshrine" then
			attune(player, prompt)
		elseif kind == "Forage" then
			pick(player, prompt)
		elseif kind == "Cache" then
			dig(player)
		end
	end)
	task.spawn(function()
		while true do
			stepDens()
			placeCache()
			stepWarden()
			task.wait(2)
		end
	end)
end

Wilds.Center = CENTER
Wilds.Shrines = SHRINES
return Wilds
