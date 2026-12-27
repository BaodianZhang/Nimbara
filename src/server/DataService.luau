-- Player save data. One key per player ("User_<UserId>") so Roblox's automated right-to-be-forgotten
-- deletion can find it. If the data store is unreachable (e.g. Studio without API access) the player
-- still plays with session-only data and nothing is written, so real saves are never overwritten.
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
	if not ok and not RunService:IsStudio() then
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
	return data, away, ok
end

function DataService.get(player: Player)
	return profiles[player]
end

function DataService.canSave(player: Player): boolean
	return canSave[player] == true
end

function DataService.save(player: Player, final: boolean?): boolean
	local data = profiles[player]
	if not data or not store or not canSave[player] then
		return false
	end
	data.lastSeen = os.time()
	data.session = { job = game.JobId, t = os.time(), open = not final }
	local ok, err = pcall(function()
		store:UpdateAsync(DataService.key(player), function()
			return data, { player.UserId }
		end)
	end)
	if not ok then
		warn("[Nimbara] Save failed for " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

function DataService.release(player: Player)
	DataService.save(player, true)
	profiles[player] = nil
	canSave[player] = nil
end

function DataService.all()
	return profiles
end

return DataService
