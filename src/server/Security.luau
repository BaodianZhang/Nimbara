--!strict
-- Security: one place where suspicious behaviour is noted, following Roblox's cheat-mitigation guidance
-- (create.roblox.com/docs/scripting/security): the server decides, harm is neutralised quietly first,
-- and no single signal punishes anyone.
--
--  * Security.flag(player, reason, weight) adds to a suspicion score that fades over time (half of it
--    gone every 10 minutes). Signals come from MoveGuard catches, malformed or unknown requests and
--    request floods, and the coin-gain watch below. Nothing visible happens to the player; the server
--    logs it, and a player whose score passes FLAG_AT is counted in their save (data.security) so repeat
--    cases can be looked into later. Scores stay on the server (Security.score / Security.report).
--  * Honeypots: two remotes no game script ever uses. Only a cheat tool probing the game fires them, so
--    that is the one high-confidence case that kicks.
--  * Wrong-way remotes: the server -> client events Main makes (State, Combat, ...) are never fired by a
--    real client; one fired from a client is a strong signal (flagged, and ignored).
--  * Coin-gain watch: coins gained faster than any real source allows are flagged (never taken away).

local Players = game:GetService("Players")

local Security = {}

local HALF_LIFE = 600 -- seconds for a score to halve
local FLAG_AT = 100
local COIN_WINDOW = 60 -- seconds
local COIN_SPIKE = 400000 -- coins in one window that no honest source reaches (a full stall sale is far less)
-- the RemoteEvents Main creates that only ever go server -> client
local SERVER_TO_CLIENT = { "State", "Notify", "XP", "Fishing", "OpenMenu", "Combat", "Gather", "Hub", "Arena", "Wilds", "Loading", "Wonders" }

type Record = { score: number, at: number, reasons: { [string]: number }, flagged: boolean }
local records: { [Player]: Record } = {}
local DataService: any = nil

local function record(player: Player): Record
	local r = records[player]
	local now = os.clock()
	if not r then
		r = { score = 0, at = now, reasons = {}, flagged = false }
		records[player] = r
	end
	-- fade the score since it was last touched
	r.score *= 0.5 ^ ((now - r.at) / HALF_LIFE)
	r.at = now
	return r
end

function Security.flag(player: Player, reason: string, weight: number)
	if not player or not player.Parent then
		return
	end
	local r = record(player)
	r.score += weight
	r.reasons[reason] = (r.reasons[reason] or 0) + 1
	-- (kept on the server only: player attributes reach every client, and would show a cheater what
	-- tripped the checks)
	if r.score >= FLAG_AT and not r.flagged then
		r.flagged = true
		local parts = {}
		for k, n in r.reasons do
			table.insert(parts, k .. " x" .. n)
		end
		warn(string.format("[Security] %s (%d) flagged: %s", player.Name, player.UserId, table.concat(parts, ", ")))
		local data = DataService and DataService.get(player)
		if data then
			local s = type(data.security) == "table" and data.security or {}
			s.flags = (tonumber(s.flags) or 0) + 1
			s.last = os.time()
			s.why = string.sub(table.concat(parts, ", "), 1, 180)
			data.security = s
		end
	end
end

function Security.score(player: Player): number
	return record(player).score
end

-- "score; reason xN, ..." for the Studio test hook and logs
function Security.report(player: Player): string
	local r = record(player)
	local parts = {}
	for k, n in r.reasons do
		table.insert(parts, k .. " x" .. n)
	end
	return string.format("%d; %s", math.floor(r.score), table.concat(parts, ", "))
end

local function honeypot(player: Player, name: string)
	Security.flag(player, "honeypot " .. name, 1000)
	warn(string.format("[Security] %s (%d) fired the %s honeypot: removed", player.Name, player.UserId, name))
	player:Kick("Something went wrong with your connection. Please rejoin.")
end

function Security.init(remotesFolder: Instance, dataService: any)
	DataService = dataService
	-- honeypots: plausible names, never used by the game
	local grant = Instance.new("RemoteEvent")
	grant.Name = "AdminGrant"
	grant.OnServerEvent:Connect(function(player)
		honeypot(player, "AdminGrant")
	end)
	grant.Parent = remotesFolder
	local give = Instance.new("RemoteFunction")
	give.Name = "GiveCurrency"
	give.OnServerInvoke = function(player)
		honeypot(player, "GiveCurrency")
		return false
	end
	give.Parent = remotesFolder

	-- wrong-way remotes
	for _, n in SERVER_TO_CLIENT do
		local r = remotesFolder:FindFirstChild(n)
		if r and r:IsA("RemoteEvent") then
			r.OnServerEvent:Connect(function(player)
				Security.flag(player, "fired " .. n .. " from the client", 40)
			end)
		end
	end

	-- coin-gain watch
	local lastCoins: { [Player]: number } = {}
	task.spawn(function()
		while true do
			task.wait(COIN_WINDOW)
			for _, p in Players:GetPlayers() do
				local data = DataService.get(p)
				local c = data and tonumber(data.coins)
				if c then
					local before = lastCoins[p]
					if before and c - before > COIN_SPIKE then
						Security.flag(p, "coin spike", 50)
						warn(string.format("[Security] %s gained %d coins in %ds", p.Name, c - before, COIN_WINDOW))
					end
					lastCoins[p] = c
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		local r = records[p]
		if r and r.score >= 30 then
			local parts = {}
			for k, n in r.reasons do
				table.insert(parts, k .. " x" .. n)
			end
			print(string.format("[Security] %s left with score %d (%s)", p.Name, math.floor(r.score), table.concat(parts, ", ")))
		end
		records[p] = nil
		lastCoins[p] = nil
	end)
end

return Security
