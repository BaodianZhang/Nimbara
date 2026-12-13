-- Server roles. Nimbara runs one place in three modes:
--   "hub"      public servers: the Sky Plaza and the Gale Spire raid, shared by everyone.
--   "island"   reserved (private) servers: one player's home island; their friends may visit.
--   "combined" Studio playtests: plaza and every player's island in one server, because teleports
--              don't work in Studio. Set ServerStorage attribute NimbaraMode to "hub" or "island"
--              before a playtest to try a single role.
-- A reserved island server finds its owner from a data store entry the hub wrote when it reserved
-- the server, so teleport data (which the client could alter) is never trusted for ownership.
-- Open islands are listed in a MemoryStore sorted map so friends anywhere can find and join them.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ServerStorage = game:GetService("ServerStorage")

local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local World = {}
World.ownerId = 0

local OPEN_TTL = 600 -- seconds an open-island listing lives without a refresh
local REFRESH = 120

local function detectMode(): string
	if RunService:IsStudio() then
		local forced = ServerStorage:GetAttribute("NimbaraMode")
		return if forced == "hub" or forced == "island" then forced else "combined"
	end
	if game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
		return "island"
	end
	return "hub"
end
World.mode = detectMode()
workspace:SetAttribute("ServerMode", World.mode)

local ownerStore, openMap
pcall(function()
	ownerStore = DataStoreService:GetDataStore("NimbaraIslandOwners_v1")
end)
pcall(function()
	openMap = MemoryStoreService:GetSortedMap("NimbaraOpenIslands_v1")
end)

function World.hasPlaza(): boolean
	return World.mode ~= "island"
end

-- Does this player's own island belong in this server?
function World.ownsIslandHere(player: Player): boolean
	if World.mode == "combined" then
		return true
	elseif World.mode == "island" then
		return player.UserId == World.ownerId
	end
	return false
end

---------------------------------------------------------------------------------------------------
-- Owner lookup for reserved servers
local ownerReady = Instance.new("BindableEvent")
local ownerKnown = false

local function resolveOwner()
	if World.mode == "combined" then
		ownerKnown = true
		return
	end
	if World.mode == "island" and RunService:IsStudio() then
		-- local test of the island role: the first player to join owns it
		local p = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
		World.ownerId = p.UserId
	elseif World.mode == "island" then
		for attempt = 1, 5 do
			local ok, result = pcall(function()
				return ownerStore:GetAsync("PS_" .. game.PrivateServerId)
			end)
			if ok then
				World.ownerId = tonumber(result) or 0
				break
			end
			task.wait(attempt)
		end
		if World.ownerId == 0 then
			-- data store unreachable: fall back to whoever arrived heading home
			local function claims(p: Player): boolean
				local join = p:GetJoinData()
				local td = join and join.TeleportData
				return type(td) == "table" and td.dest == "home"
			end
			local found
			for _, p in Players:GetPlayers() do
				if claims(p) then
					found = p
				end
			end
			while not found do
				local p = Players.PlayerAdded:Wait()
				if claims(p) then
					found = p
				end
			end
			World.ownerId = found.UserId
		end
	end
	if World.mode == "island" then
		workspace:SetAttribute("IslandOwner", World.ownerId)
	end
	ownerKnown = true
	ownerReady:Fire()
end

function World.waitForOwner()
	if not ownerKnown then
		ownerReady.Event:Wait()
	end
	return World.ownerId
end

---------------------------------------------------------------------------------------------------
-- Teleports
local function teleport(player: Player, options: TeleportOptions?)
	-- write the save first; the next server waits for this one to release the profile
	DataService.save(player)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { player }, options)
	end)
	if not ok then
		warn("[Nimbara] Teleport failed: " .. tostring(err))
		return false, "Couldn't travel right now - try again in a moment"
	end
	return true
end

local function islandCode(player: Player): string?
	local data = DataService.get(player)
	if data.home.code ~= "" then
		return data.home.code
	end
	local ok, code, psid = pcall(function()
		return TeleportService:ReserveServer(game.PlaceId)
	end)
	if not ok then
		warn("[Nimbara] ReserveServer failed: " .. tostring(code))
		return nil
	end
	local saved = pcall(function()
		ownerStore:SetAsync("PS_" .. psid, player.UserId, { player.UserId })
	end)
	if not saved then
		return nil
	end
	data.home.code = code
	return code
end

function World.goHome(player: Player)
	if World.ownsIslandHere(player) then
		return nil -- caller moves them on this server
	end
	if RunService:IsStudio() then
		return false, "Teleports don't work in Studio playtests"
	end
	local code = islandCode(player)
	if not code then
		return false, "Couldn't open your island right now - try again in a moment"
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	options:SetTeleportData({ dest = "home" })
	Progress.notify(player, "Flying home...", "info")
	return teleport(player, options)
end

function World.goPlaza(player: Player)
	if World.hasPlaza() then
		return nil
	end
	if RunService:IsStudio() then
		return false, "Teleports don't work in Studio playtests"
	end
	Progress.notify(player, "Flying to the Sky Plaza...", "info")
	return teleport(player, nil)
end

---------------------------------------------------------------------------------------------------
-- Open islands: friends can find an owner's running island server here.
local function listing(): any?
	local owner = Players:GetPlayerByUserId(World.ownerId)
	local data = owner and DataService.get(owner)
	if not data then
		return nil
	end
	return { code = data.home.code, name = owner.DisplayName, tier = data.island.tier, pieces = #data.island.blocks, n = #Players:GetPlayers() }
end

local function publish()
	local entry = listing()
	if not openMap or not entry or entry.code == "" then
		return
	end
	pcall(function()
		openMap:SetAsync(tostring(World.ownerId), entry, OPEN_TTL)
	end)
end

local function unpublish()
	if openMap and World.ownerId ~= 0 then
		pcall(function()
			openMap:RemoveAsync(tostring(World.ownerId))
		end)
	end
end

-- Friends of the player whose islands are open right now, plus islands of players in this server.
local friendCache: { [number]: { t: number, set: { [number]: boolean } } } = {}
local function friendsOf(userId: number): { [number]: boolean }
	local c = friendCache[userId]
	if c and os.clock() - c.t < 300 then
		return c.set
	end
	local set = {}
	pcall(function()
		local pages = Players:GetFriendsAsync(userId)
		for _ = 1, 5 do
			for _, f in pages:GetCurrentPage() do
				set[f.Id] = true
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	friendCache[userId] = { t = os.clock(), set = set }
	return set
end

function World.openIslands(player: Player)
	local list = {}
	if not openMap then
		return list
	end
	local friends = friendsOf(player.UserId)
	local ok, items = pcall(function()
		return openMap:GetRangeAsync(Enum.SortDirection.Ascending, 200)
	end)
	if ok then
		for _, item in items do
			local id = tonumber(item.key)
			if id and id ~= player.UserId and friends[id] and type(item.value) == "table" then
				table.insert(list, { userId = id, name = item.value.name, tier = item.value.tier, pieces = item.value.pieces, friend = true })
			end
		end
	end
	return list
end

function World.visit(player: Player, userId: number)
	if RunService:IsStudio() then
		return false, "Teleports don't work in Studio playtests"
	end
	if userId == World.ownerId and World.mode == "island" then
		return nil -- already here
	end
	if not player:IsFriendsWith(userId) then
		return false, "You can only visit friends' islands"
	end
	local ok, entry = pcall(function()
		return openMap:GetAsync(tostring(userId))
	end)
	if not ok or type(entry) ~= "table" or not entry.code then
		return false, "Their island isn't open right now"
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = entry.code
	options:SetTeleportData({ dest = "visit", owner = userId })
	Progress.notify(player, "Flying to " .. tostring(entry.name) .. "'s island...", "info")
	return teleport(player, options)
end

-- Invited friends arrive in a hub server with the inviter's id as launch data; send them on.
local function followInvite(player: Player)
	local join = player:GetJoinData()
	local launch = join and join.LaunchData
	local id = tonumber(launch)
	if id and id ~= player.UserId then
		task.wait(3)
		if player.Parent then
			local ok, err = World.visit(player, id)
			if ok == false then
				Progress.notify(player, err, "error")
			end
		end
	end
end

function World.onPlayerAdded(player: Player)
	if World.mode == "hub" then
		task.spawn(followInvite, player)
	elseif World.mode == "island" then
		World.waitForOwner()
		if player.UserId == World.ownerId then
			task.delay(5, publish)
		elseif not player:IsFriendsWith(World.ownerId) and not RunService:IsStudio() then
			task.delay(2, function()
				Progress.notify(player, "This island is private.", "error")
				World.goPlaza(player)
			end)
		end
	end
end

function World.onPlayerRemoving(player: Player)
	if World.mode == "island" and player.UserId == World.ownerId then
		unpublish()
		-- the owner went home-less: send any visitors back to the plaza
		for _, p in Players:GetPlayers() do
			if p ~= player then
				Progress.notify(p, "The island's owner left, so you're heading back to the Sky Plaza.", "info")
				task.spawn(World.goPlaza, p)
			end
		end
	end
end

function World.init()
	task.spawn(resolveOwner)
	if World.mode == "island" then
		task.spawn(function()
			while true do
				task.wait(REFRESH)
				publish()
			end
		end)
		game:BindToClose(unpublish)
	end
end

return World
