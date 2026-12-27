-- Player save data. One key per player ("User_<UserId>") so Roblox's automated right-to-be-forgotten
-- deletion can find it. If the data store is unreachable (e.g. Studio without API access) the player
-- still plays with session-only data and nothing is written, so real saves are never overwritten.
--
-- Data safety:
--   * a session lock: once loaded, the save is claimed for this server (session.job); a write from any other
--     server that still holds an older copy is refused, so a slow or stale server can never roll a save back
--   * saves retry (3 tries) and every number is checked first (NaN or infinity never reaches the store)
--   * a live server that can't load a save, or loses its claim, asks the player to rejoin rather than let
--     them play a session that won't be kept
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Nimbara.Config)

local DataService = {}

local STORE_NAME = "NimbaraSave_v1"
local store
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[Nimbara] Data store unavailable: " .. tostring(result))
	end
end

local profiles: { [Player]: any } = {}
local canSave: { [Player]: boolean } = {}
local claimed: { [Player]: boolean } = {} -- this server owns the save (its session lock is written)

local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- walk the save: any NaN or infinite number (a bug, or an exploit) becomes 0 before it is written
local function scrub(t: any, depth: number)
	if depth > 8 then
		return
	end
	for k, v in t do
		if type(v) == "number" and not finite(v) then
			t[k] = 0
		elseif type(v) == "table" then
			scrub(v, depth + 1)
		end
	end
end

local function sessionFresh(s): boolean
	return type(s) == "table" and s.open == true and os.time() - (tonumber(s.t) or 0) < Config.AutosaveSeconds + 90
end

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in t do
		c[k] = deepCopy(v)
	end
	return c
end

function DataService.template()
	local skills = {}
	for _, s in Config.Skills do
		skills[s] = { level = 1, xp = 0 }
	end
	return {
		version = Config.SaveVersion,
		coins = Config.StartingCoins,
		shards = 0,
		inv = {},
		fieldJournal = {},
		skills = skills,
		island = { tier = 1, blocks = {}, plots = {}, creatures = {} },
		daily = { day = -1, list = {}, bonus = false },
		stats = { mined = 0, chopped = 0, fished = 0, harvested = 0, placed = 0, visits = 0, crafted = 0, defeated = 0, raids = 0, foraged = 0, caches = 0 },
		gear = { weapon = "", armor = "", pick = "", axe = "", rod = "" },
		bag = 1,
		raid = { week = -1, cleared = false },
		hub = { giftDay = -1, streak = 0, climbDay = -1, climbBest = 0, marketDay = -1, bought = {} },
		arena = { best = 0, day = -1, claimed = {} }, -- claimed: milestone waves paid today
		home = { code = "" }, -- access code of the player's reserved island server
		explore = { found = {}, count = 0, cacheDay = -1 }, -- wayshrines found (by id), daily cache
		look = {}, -- Wardrobe choices (see shared Outfit); empty = the default look
		secrets = {}, -- Config.Secrets found (by id)
		hunts = {}, -- kills per monster kind (and "moonlit:<kind>"), for Hunts milestones and titles
		settings = {}, -- the menu's Settings page (music, sfx, flashes, warnings, shake, ui)
		prologue = false, -- true once the first-join prologue and tutorial are done
		longGrow = false, -- set each join from the Grow Lamp pass
		lastSeen = os.time(),
	}
end

-- Fill in any fields added since the save was written, without touching existing values.
local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = deepCopy(v)
		elseif type(v) == "table" and type(data[k]) == "table" and next(v) ~= nil and #v == 0 then
			reconcile(data[k], v)
		end
	end
end

-- Swords only (2026-12-13): the Oak Club and Gale Blade were retired and axes and pickaxes are gone
-- (trees and rocks are cut with the sword). Old saves trade them in; everyone carries at least the
-- starter Cloudstone Blade.
local RETIRED = { Club = "StoneBlade", GaleBlade = "StormBlade" }
local OLD_TOOLS = { WornPick = 0, StonePick = 15, GlimmerPick = 60, StormPick = 160, WornAxe = 0, StoneAxe = 15, GlimmerAxe = 60, StormAxe = 160 }
function DataService.migrate(data)
	-- Field Journal (Moonveil): optional, so old saves keep everything; whatever is already in the
	-- bag counts as discovered
	if type(data.fieldJournal) ~= "table" then
		data.fieldJournal = {}
	end
	for id, count in data.inv or {} do
		if type(count) == "number" and count > 0 then
			data.fieldJournal["item:" .. id] = true
		end
	end
	local inv = data.inv
	for old, new in RETIRED do
		if (inv[old] or 0) > 0 then
			inv[new] = math.max(inv[new] or 0, 1)
			inv[old] = nil
		end
		if data.gear.weapon == old then
			data.gear.weapon = new
		end
	end
	for id, refund in OLD_TOOLS do
		if (inv[id] or 0) > 0 then
			data.coins += refund * inv[id]
			inv[id] = nil
		end
	end
	data.gear.pick, data.gear.axe = "", ""
	if (inv.StoneBlade or 0) <= 0 then
		inv.StoneBlade = 1
	end
	local w = data.gear.weapon
	if w == "" or not Config.Items[w] or not Config.Items[w].weapon or (inv[w] or 0) <= 0 then
		data.gear.weapon = "StoneBlade"
	end
	for id in inv do
		if not Config.Items[id] then
			inv[id] = nil -- anything else retired
		end
	end
end

function DataService.key(player: Player): string
	return "User_" .. player.UserId
end

-- Returns the profile and how long (seconds) the player was away.
function DataService.load(player: Player)
	local data
	local ok = false
	if store then
		local waited = 0
		local attempt = 0
		while attempt < 3 do
			attempt += 1
			local success, result = pcall(function()
				return store:GetAsync(DataService.key(player))
			end)
			-- another server (the one the player just teleported from) may still hold the profile:
			-- wait for it to write its final save, up to 20 seconds, unless its lock has gone stale
			local s = success and type(result) == "table" and result.session
			if s and s.open and s.job ~= game.JobId and os.time() - (s.t or 0) < Config.AutosaveSeconds + 60 and waited < 20 and player.Parent then
				task.wait(1)
				waited += 1
				attempt = 0
				continue
			end
			if success then
				ok = true
				data = result
				break
			end
			warn(string.format("[Nimbara] Load attempt %d failed for %s: %s", attempt, player.Name, tostring(result)))
			if string.find(tostring(result), "Studio access", 1, true) then
				break -- Studio without API access: retrying can't help
			end
			task.wait(1 + attempt)
		end
	end
	canSave[player] = ok
	if not ok and store and not RunService:IsStudio() then
		-- never let someone play a session that can't be saved: their real save stays untouched
		warn("[Nimbara] Couldn't load " .. player.Name .. "'s save; asking them to rejoin")
		task.defer(function()
			if player.Parent then
				player:Kick("Nimbara couldn't reach your save just now. Your progress is safe - please rejoin in a minute.")
			end
		end)
	elseif not ok and not RunService:IsStudio() then
		warn("[Nimbara] Playing without saving for " .. player.Name)
	end
	if type(data) ~= "table" then
		data = DataService.template()
	else
		if data.prologue == nil then
			data.prologue = true -- saves from before the prologue existed: they already know the game
		end
		reconcile(data, DataService.template())
	end
	DataService.migrate(data)
	local away = math.max(0, os.time() - (data.lastSeen or os.time()))
	data.lastSeen = os.time()
	profiles[player] = data
	if ok then
		-- claim the save for this server now, so a slower server still holding it can't write over it later
		claimed[player] = DataService.save(player, false, true)
	end
	return data, away, ok
end

function DataService.get(player: Player)
	return profiles[player]
end

function DataService.canSave(player: Player): boolean
	return canSave[player] == true
end

-- takeover: the claim written right after loading (it may replace a stale or slow server's lock)
function DataService.save(player: Player, final: boolean?, takeover: boolean?): boolean
	local data = profiles[player]
	if not data or not store or not canSave[player] then
		return false
	end
	data.lastSeen = os.time()
	scrub(data, 0)
	local refused = false
	for attempt = 1, 3 do
		refused = false
		local ok, err = pcall(function()
			store:UpdateAsync(DataService.key(player), function(old)
				if not takeover and type(old) == "table" then
					local s = old.session
					-- another server has claimed this save since we loaded it: our copy is older, keep theirs
					if type(s) == "table" and s.job ~= game.JobId and (sessionFresh(s) or (tonumber(old.saveSeq) or 0) > (tonumber(data.saveSeq) or 0)) then
						refused = true
						return nil
					end
				end
				data.saveSeq = (if type(old) == "table" then tonumber(old.saveSeq) or 0 else 0) + 1
				data.session = { job = game.JobId, t = os.time(), open = not final }
				return data, { player.UserId }
			end)
		end)
		if ok then
			if refused then
				warn("[Nimbara] " .. player.Name .. "'s save is held by another server; not overwriting it")
				canSave[player] = false
				if not final and player.Parent then
					task.defer(function()
						if player.Parent then
							player:Kick("Your Nimbara save was opened in another server. Please rejoin to keep playing.")
						end
					end)
				end
				return false
			end
			return true
		end
		warn(string.format("[Nimbara] Save attempt %d failed for %s: %s", attempt, player.Name, tostring(err)))
		if string.find(tostring(err), "Studio access", 1, true) then
			break
		end
		if attempt < 3 then
			task.wait(attempt * 1.5)
		end
	end
	return false
end

function DataService.release(player: Player)
	DataService.save(player, true)
	profiles[player] = nil
	canSave[player] = nil
	claimed[player] = nil
end

function DataService.all()
	return profiles
end

return DataService
