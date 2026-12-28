-- Nimbara server entry point: remotes, player lifecycle, request routing, autosave.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Nimbara.Config)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Gameplay = require(script.Parent.Gameplay)
local Combat = require(script.Parent.Combat)
local Crafting = require(script.Parent.Crafting)
local Harvest = require(script.Parent.Harvest)
local Hub = require(script.Parent.Hub)
local Stalls = require(script.Parent.Stalls)
local World = require(script.Parent.World)
local Arena = require(script.Parent.Arena)
local Wilds = require(script.Parent.Wilds)
local Wardrobe = require(script.Parent.Wardrobe)
local Secrets = require(script.Parent.Secrets)
local Onboarding = require(script.Parent.Onboarding)

-- Remotes ------------------------------------------------------------------------------------------
local remotesFolder = ReplicatedStorage.Nimbara:FindFirstChild("Remotes")
if remotesFolder then
	remotesFolder:Destroy()
end
remotesFolder = Instance.new("Folder")
remotesFolder.Name = "Remotes"
local Remotes = {}
for _, n in { "State", "Notify", "XP", "Fishing", "OpenMenu", "Combat", "Gather", "Hub", "Arena", "Wilds", "Loading", "Wonders" } do
	local r = Instance.new("RemoteEvent")
	r.Name = n
	r.Parent = remotesFolder
	Remotes[n] = r
end
local Request = Instance.new("RemoteFunction")
Request.Name = "Request"
Request.Parent = remotesFolder
Remotes.Request = Request
remotesFolder.Parent = ReplicatedStorage.Nimbara

World.init()
task.spawn(IslandService.buildSea)
Progress.init(Remotes)
Gameplay.init(Remotes)
local MapService = require(script.Parent.MapService)
if World.hasPlaza() then
	IslandService.buildPlaza()
	local plaza = workspace:FindFirstChild("Plaza")
	if plaza then
		MapService.add("plaza", plaza, {
			name = "Sky Plaza", sub = "where every journey starts",
			center = Vector3.new(0, Config.IslandTopY, 0), radius = Config.Hub.Radius + 10, places = function()
				return {}
			end,
		})
	end
end
-- each player's island has its map too: what they build is on it a moment later
local function islandMap(player: Player, island)
	MapService.add("island_" .. island.slot, island.folder, {
		name = player.DisplayName .. "'s Island", sub = "a home in the sky",
		center = island.center, radius = IslandService.radius(island) + 10,
		places = function()
			local gate = island.folder:FindFirstChild("SkyGate", true)
			local out = if gate and gate:IsA("Model") then { { "Sky Gate", gate:GetPivot().Position, "known", "gate" } } else {}
			-- the island's places (HomeIsland): the orchard, the hill, the pond and the rest it has unlocked
			for _, p in IslandService.places(island) do
				table.insert(out, { p.name, p.pos, "known", "place" })
			end
			return out
		end,
	})
end
IslandService.onSpawned(islandMap)
IslandService.onExpanded(islandMap)
Combat.init(Remotes)
require(script.Parent.Hunts).init(Remotes)
require(script.Parent.MoveGuard).init() -- lenient speed/teleport/fly check: puts impossible moves back
local Security = require(script.Parent.Security) -- suspicion score, honeypots, wrong-way remotes, coin watch
Security.init(remotesFolder, DataService)
require(script.Parent.Lanterns).init(Combat, Security) -- carried lanterns and the shrine lanterns set down with L
Harvest.init(Remotes)
Wardrobe.init()
if World.hasPlaza() then
	Hub.init(Remotes)
else
	Hub.startSky(World.mode == "moonveil")
end
-- adventures (the Thornwild, the Sky Arena, the Gale Spire raid, Moonveil) are reached from your
-- island's Sky Gate; the hub is a peaceful plaza. An adventure with a place of its own
-- (Config.Places) runs only on that place's servers, so island servers stay light.
if World.hosts("Arena") then
	Arena.init(Remotes)
end
local wildsHere = World.hosts("Wilds")
if wildsHere then
	Wilds.init(Remotes)
end
-- Moonveil (the rebuilt Terrain island, Workspace.MoonveilNew): alive where it's hosted, removed elsewhere
local Moonveil = require(script.Parent.Moonveil)
Moonveil.init(Combat, World.hosts("Moonveil"))
-- the linked Moongates on Moonveil (Moon Shards wake their sigils; open, each carries you to the other)
require(script.Parent.Moongate).init(World.hosts("Moonveil"))
require(script.Parent.Sanctum).init(World.hosts("Moonveil"))
require(script.Parent.SanctumRun).init(World.hosts("Moonveil"))
-- the rebuilt island's interactive places (koi pond, ...); the clients do the visuals
require(script.Parent.MoonveilWonders).init(Remotes)
if World.isRemote("Moonveil") then
	workspace:SetAttribute("MoonveilOpen", true) -- listed at the Sky Gate; the trip is a teleport
end
World.routeTravel(Combat)
-- secrets: the plaza's where there is a plaza, the adventure ones where their islands are
local islandServer = World.mode == "island" or World.mode == "combined"
Secrets.init(Remotes, {
	skywell = Hub.Skywell,
	summit = Hub.Summit,
	spire = Hub.Spire,
	wilds = if wildsHere then Wilds.Center else nil,
	wildsRadius = Config.Wilds.Radius,
	raid = if World.mode ~= "hub" then Combat.RaidCenter else nil,
	raidRadius = Combat.RaidRadius,
	islands = if islandServer then workspace:FindFirstChild("Islands") else nil,
	onFound = function(player: Player, id: string)
		if id == "Nest" or id == "Ring" then
			Wardrobe.applyTo(player) -- the title, and the cape is now allowed
		elseif id == "Star" then
			Combat.refreshWeapon(player)
		end
	end,
})

local function plazaSpawn(): CFrame
	return CFrame.new(IslandService.groundAt(Vector3.new(0, Config.IslandTopY, 18)) + Vector3.new(0, 4, 0))
end
-- the first-join prologue, tutorial islet and title book
Onboarding.init({ Combat = Combat, Gameplay = Gameplay, World = World, DataService = DataService, IslandService = IslandService, plazaSpawn = plazaSpawn })

-- A new character first appears on the place's SpawnLocation and is moved once its profile has
-- loaded, which can take a few seconds after a teleport. Keep the pad out of sight, waiting at this
-- server's usual arrival point (its top flush with the ground there), so nobody sees a bare pad.
local pad = workspace:FindFirstChildOfClass("SpawnLocation")
local function movePad(cf: CFrame?)
	if pad and cf then
		pad.CFrame = CFrame.new(cf.Position - Vector3.new(0, 4, 0))
	end
end
if pad then
	pad.Transparency = 1
	pad.CanQuery = false
	pad.CanTouch = false
	pad.Size = Vector3.new(6, 1, 6)
	for _, d in pad:GetChildren() do
		if d:IsA("Decal") then
			d.Transparency = 1
		end
	end
	local adventure = World.adventure()
	if adventure then
		local d = Combat.destinations[adventure]
		movePad(d and d.cf)
	elseif World.hasPlaza() then
		movePad(plazaSpawn())
	elseif World.mode == "island" then
		-- the owner's island isn't built yet: wait where it will rise (the first slot)
		movePad(CFrame.new(IslandService.slotCenter(1) + Vector3.new(0, 4, 0)))
	end
end

-- Where a player belongs on this server: their own island, the island they're visiting, or the plaza.
local function spawnFor(player: Player): CFrame?
	local hooked = World.spawnHook and World.spawnHook(player) -- the Moonwell Sanctum keeps its party below
	if hooked then
		return hooked
	end
	local island = IslandService.get(player)
	if island then
		return IslandService.spawnCFrame(island)
	end
	if World.mode == "island" then
		local owner = Players:GetPlayerByUserId(World.ownerId)
		local home = owner and IslandService.get(owner)
		return if home then IslandService.spawnCFrame(home) else nil
	end
	local adventure = World.adventure()
	if adventure then
		local d = Combat.destinations[adventure]
		return if d then d.cf else nil
	end
	return plazaSpawn()
end

-- Requests -----------------------------------------------------------------------------------------
local handlers = {
	Place = function(p, id, i, k, j, r)
		return IslandService.place(p, id, i, k, j, r)
	end,
	Remove = function(p, key)
		return IslandService.remove(p, key)
	end,
	Expand = function(p)
		return IslandService.expand(p)
	end,
	Plant = function(p, idx, crop)
		return Gameplay.plant(p, idx, crop)
	end,
	PlantAll = function(p, crop)
		return Gameplay.plantAll(p, crop)
	end,
	Adopt = function(p, kind)
		return Gameplay.adopt(p, kind)
	end,
	Sell = function(p, item, amount)
		return Gameplay.sell(p, item, amount)
	end,
	Reel = function(p)
		return Gameplay.reel(p)
	end,
	CancelFish = function(p)
		return Gameplay.cancelFishing(p)
	end,
	Land = function(p, quality)
		return Gameplay.land(p, if quality == "perfect" or quality == "good" then quality else "miss")
	end,
	Claim = function(p, idx)
		return Progress.claim(p, idx)
	end,
	Visit = function(p, userId)
		if Combat.inCombat(p) then
			return false, "You're in a fight - catch your breath first"
		end
		userId = tonumber(userId) or 0
		-- same server (Studio, or the island you're on): walk over; otherwise fly to their server
		if Players:GetPlayerByUserId(userId) and (World.mode == "combined" or userId == World.ownerId) then
			return Gameplay.visit(p, userId)
		end
		return World.visit(p, userId)
	end,
	Onboard = function(p, action, arg)
		return Onboarding.request(p, action, arg)
	end,
	Home = function(p)
		if Combat.inCombat(p) then
			return false, "You're in a fight - catch your breath first"
		end
		local ok, err = World.goHome(p)
		if ok ~= nil then
			return ok, err
		end
		local island = IslandService.get(p)
		if island then
			Gameplay.teleport(p, IslandService.spawnCFrame(island))
		end
		return true
	end,
	Plaza = function(p)
		if Combat.inCombat(p) then
			return false, "You're in a fight - catch your breath first"
		end
		local ok, err = World.goPlaza(p)
		if ok ~= nil then
			return ok, err
		end
		Gameplay.teleport(p, plazaSpawn())
		return true
	end,
	Craft = function(p, out, count)
		return Crafting.craft(p, out, count)
	end,
	Equip = function(p, id)
		return Combat.equip(p, id)
	end,
	Eat = function(p, id)
		return Combat.eat(p, id)
	end,
	Attack = function(p, dir, lastCut)
		return Combat.attack(p, dir, lastCut)
	end,
	Travel = function(p, dest)
		if Combat.inCombat(p) then
			return false, "You're in a fight - catch your breath first"
		end
		if World.mode == "hub" then
			return false, "Adventures start from the Sky Gate on your island"
		end
		if World.isRemote(dest) or dest == "Raid" or (type(dest) == "string" and Combat.destinations[dest]) then
			return Combat.travel(p, dest)
		end
		return Combat.travel(p, "Home")
	end,
	Summon = function(p)
		return Combat.summon(p)
	end,
	Dodge = function(p)
		return Combat.dodge(p)
	end,
	Ability = function(p, id, dir)
		return Combat.ability(p, id, dir)
	end,
	Art = function(p, dir, target)
		return Combat.art(p, dir, target)
	end,
	Ultimate = function(p, dir, target)
		return Combat.ultimate(p, dir, target)
	end,
	UltPick = function(p, idx)
		return Combat.ultPick(p, idx)
	end,
	Draw = function(p, on)
		return Combat.draw(p, on)
	end,
	Hold = function(p, slot)
		return Harvest.hold(p, slot)
	end,
	Strike = function(p, quality)
		return Harvest.strike(p, if quality == "perfect" or quality == "good" then quality else "miss")
	end,
	StopStrike = function(p)
		Harvest.stop(p)
		return true
	end,
	WaterAll = function(p)
		return Gameplay.waterAll(p)
	end,
	StallClaim = function(p, i)
		return Stalls.claim(p, i)
	end,
	StallList = function(p, item, n, price)
		return Stalls.list(p, item, n, price)
	end,
	StallUnlist = function(p, item)
		return Stalls.unlist(p, item)
	end,
	StallClose = function(p)
		return Stalls.closeOwn(p)
	end,
	StallBuy = function(p, i, item, n, price)
		return Stalls.buy(p, i, item, n, price)
	end,
	HubBuy = function(p, slot)
		return Hub.buy(p, slot)
	end,
	-- the menu's Settings page: only known keys, only sane values
	SetSettings = function(p, t)
		local data = DataService.get(p)
		if not data or type(t) ~= "table" then
			return false
		end
		local function num(v, lo, hi)
			return if type(v) == "number" and v == v then math.clamp(v, lo, hi) else nil
		end
		local s = data.settings or {}
		s.music = num(t.music, 0, 1) or s.music
		s.sfx = num(t.sfx, 0, 1) or s.sfx
		s.shake = num(t.shake, 0, 1) or s.shake
		s.ui = num(t.ui, 0.8, 1.3) or s.ui
		if type(t.flashes) == "boolean" then
			s.flashes = t.flashes
		end
		if t.warnings == "clear" or t.warnings == "subtle" then
			s.warnings = t.warnings
		end
		if t.motion == "full" or t.motion == "calm" then
			s.motion = t.motion
		end
		if type(t.today) == "boolean" then
			s.today = t.today
		end
		if t.graphics == "auto" or t.graphics == "high" or t.graphics == "balanced" or t.graphics == "low" then
			s.graphics = t.graphics
		end
		data.settings = s
		return true
	end,
	SetTitle = function(p, title)
		return require(script.Parent.Hunts).setTitle(p, title)
	end,
	SetLook = function(p, look)
		return Wardrobe.setLook(p, look)
	end,
	Passes = function(p)
		return Wardrobe.passes(p)
	end,
	UpgradeBag = function(p)
		return Gameplay.upgradeBag(p)
	end,
	Islands = function(p)
		local list, seen = {}, {}
		for owner, island in IslandService.all() do
			seen[owner.UserId] = true
			table.insert(list, { userId = owner.UserId, name = owner.DisplayName, tier = island.data.island.tier, pieces = #island.data.island.blocks, self = owner == p, here = true })
		end
		if World.mode ~= "combined" then
			for _, info in World.openIslands(p) do
				if not seen[info.userId] then
					table.insert(list, info)
				end
			end
		end
		return true, list, World.mode
	end,
}

local lastRequest: { [Player]: { number } } = {}

-- Anti-cheat: every argument a client sends must be a plain, sane value: finite numbers (no NaN or
-- infinity, which would poison coin maths and saves), short strings, small shallow tables, and only the
-- Roblox types handlers expect. Anything else is dropped before a handler sees it.
local function finiteNum(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end
local function cleanArg(v: any, depth: number): boolean
	local t = typeof(v)
	if t == "nil" or t == "boolean" then
		return true
	elseif t == "number" then
		return finiteNum(v)
	elseif t == "string" then
		local asNumber = tonumber(v) -- "nan" / "inf" would turn into a poisoned number wherever it's read
		return #v <= 200 and (asNumber == nil or finiteNum(asNumber))
	elseif t == "Vector3" then
		return finiteNum(v.X) and finiteNum(v.Y) and finiteNum(v.Z) and v.Magnitude < 1e6
	elseif t == "Vector2" then
		return finiteNum(v.X) and finiteNum(v.Y)
	elseif t == "CFrame" then
		local p = v.Position
		return finiteNum(p.X) and finiteNum(p.Y) and finiteNum(p.Z)
	elseif t == "Instance" then
		return true
	elseif t == "table" then
		if depth >= 3 then
			return false
		end
		local n = 0
		for k, x in v do
			n += 1
			if n > 64 or not cleanArg(k, depth + 1) or not cleanArg(x, depth + 1) then
				return false
			end
		end
		return true
	end
	return false
end

Request.OnServerInvoke = function(player: Player, action, ...)
	if type(action) ~= "string" or not handlers[action] then
		Security.flag(player, "unknown request", 25) -- the real client only ever sends known actions
		return false, "Unknown action"
	end
	local argc = select("#", ...)
	if argc > 8 then
		return false, "Bad request"
	end
	for i = 1, argc do
		if not cleanArg((select(i, ...)), 0) then
			warn(string.format("[Nimbara] dropped %s from %s: bad argument %d", action, player.Name, i))
			Security.flag(player, "bad argument", 15)
			return false, "Bad request"
		end
	end
	if not DataService.get(player) or not player:GetAttribute("Loaded") then
		return false, "Still loading"
	end
	-- simple rate limit: 20 requests per second burst
	local now = os.clock()
	local q = lastRequest[player] or {}
	lastRequest[player] = q
	while q[1] and now - q[1] > 1 do
		table.remove(q, 1)
	end
	if #q >= 20 then
		Security.flag(player, "request flood", 1)
		return false, "Slow down"
	end
	table.insert(q, now)
	local ok, a, b, c = pcall(handlers[action], player, ...)
	if not ok then
		warn("[Nimbara] " .. action .. " failed: " .. tostring(a))
		return false, "Something went wrong"
	end
	return a, b, c
end

-- Player lifecycle ---------------------------------------------------------------------------------
local function onCharacter(player: Player, char: Model)
	char:WaitForChild("HumanoidRootPart", 10)
	task.wait()
	local cf = spawnFor(player)
	if cf then
		char:PivotTo(cf)
	end
	Wardrobe.onCharacter(player, char)
	Secrets.wisp(player, char)
end

local function onPlayerAdded(player: Player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = ls
	local level = Instance.new("IntValue")
	level.Name = "Level"
	level.Parent = ls
	ls.Parent = player

	local data, away, saved = DataService.load(player)
	if not player.Parent then
		DataService.release(player)
		return
	end
	Wardrobe.load(player) -- pass perks first: the Grow Lamp lengthens offline growth
	Gameplay.applyOfflineCap(data, away)
	Progress.refreshDaily(player)
	World.waitForOwner()
	if World.ownsIslandHere(player) then
		local island = IslandService.create(player, data)
		if not island then
			player:Kick("This server is full of islands - please join another server.")
			return
		end
		if World.mode == "island" then
			movePad(IslandService.spawnCFrame(island))
		end
	elseif World.mode == "island" then
		-- visitors wait (briefly) for the host's island to finish building
		for _ = 1, 30 do
			local owner = Players:GetPlayerByUserId(World.ownerId)
			if owner and IslandService.get(owner) then
				break
			end
			task.wait(0.5)
		end
		local owner = Players:GetPlayerByUserId(World.ownerId)
		if not owner then
			Progress.notify(player, "That island has closed - heading back to the Sky Plaza.", "info")
			task.spawn(World.goPlaza, player)
		elseif owner ~= player then
			data.stats.visits += 1
			Progress.challenge(player, "visit", 1)
			Progress.notify(owner, player.DisplayName .. " is visiting your island!", "info")
		end
	end
	player:SetAttribute("Loaded", true)
	Onboarding.onLoaded(player, data)
	World.onPlayerAdded(player)
	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	Progress.push(player)
	if not saved then
		Progress.notify(player, "Saving is unavailable right now - progress this session won't be kept.", "error")
	end
	if away > 60 and #data.island.creatures + (next(data.island.plots) and 1 or 0) > 0 then
		Progress.notify(player, string.format("Welcome back! Your farm kept growing for %d min while you were away.", math.floor(math.min(away, Config.offlineCap(data)) / 60)), "level")
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayerAdded, p)
end

Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
	World.onPlayerRemoving(player)
	DataService.release(player)
	IslandService.destroy(player)
end)

game:BindToClose(function()
	local pending = 0
	for player in DataService.all() do
		pending += 1
		task.spawn(function()
			DataService.save(player, true)
			pending -= 1
		end)
	end
	local start = os.clock()
	while pending > 0 and os.clock() - start < 25 do
		task.wait(0.2)
	end
end)

-- Studio-only test hook: ServerStorage.NimbaraDebug:Invoke(op, ...) reaches the live modules.
--   "call", module, fn, ...  -> module[fn](firstPlayer, ...)
--   "get", "a.b.c" / "set", "a.b.c", value -> read/write the first player's save data
if game:GetService("RunService"):IsStudio() then
	local modules = { Wardrobe = Wardrobe, Gameplay = Gameplay, IslandService = IslandService, Progress = Progress, DataService = DataService, Combat = Combat, Crafting = Crafting, Harvest = Harvest, Hub = Hub, Arena = Arena, Wilds = Wilds, Secrets = Secrets, Security = Security }
	local hook = Instance.new("BindableFunction")
	hook.Name = "NimbaraDebug"
	hook.OnInvoke = function(op, a, b, ...)
		local player = Players:GetPlayers()[1]
		if op == "call" then
			return modules[a][b](player, ...)
		elseif op == "prompt" then -- trigger the first prompt of Kind a on the player's island
			local island = IslandService.get(player)
			for _, d in island.folder:GetDescendants() do
				if d:IsA("ProximityPrompt") and d:GetAttribute("Kind") == a and (b == nil or d:GetAttribute("Index") == b or d:GetAttribute("Plot") == b) then
					Gameplay.onPrompt(d, player)
					return true
				end
			end
			return false
		end
		local node = DataService.get(player)
		local keys = string.split(a, ".")
		local function key(t, k) -- numeric keys for arrays, string keys for maps such as plots
			local n = tonumber(k)
			return if n ~= nil and t[n] ~= nil then n elseif t[k] ~= nil or n == nil then k else n
		end
		for i = 1, #keys - 1 do
			node = node[key(node, keys[i])]
		end
		local last = key(node, keys[#keys])
		if op == "set" then
			node[last] = b
		end
		return node[last]
	end
	hook.Parent = game:GetService("ServerStorage")
end

-- Autosave + rescue players who fall into the cloud sea.
task.spawn(function()
	local t = 0
	while true do
		task.wait(1)
		t += 1
		for _, player in Players:GetPlayers() do
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum and hum:GetState() == Enum.HumanoidStateType.Swimming then
				local dock = IslandService.poolRescue(root.Position)
				if dock then
					char:PivotTo(dock)
					root.AssemblyLinearVelocity = Vector3.zero
				end
			end
			if root and root.Position.Y < Config.CloudSeaY and not Moonveil.covers(root.Position) then
				local cf = spawnFor(player)
				if cf then
					char:PivotTo(cf)
					root.AssemblyLinearVelocity = Vector3.zero
					Progress.notify(player, "The winds carried you back to solid ground.", "info")
				end
			end
		end
		if t % Config.AutosaveSeconds == 0 then
			for player in DataService.all() do
				task.spawn(DataService.save, player)
			end
		end
	end
end)
