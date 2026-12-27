-- Coins, items, skill XP, daily challenges and pushing state to the client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Nimbara.Config)
local DataService = require(script.Parent.DataService)

local Progress = {}

local Remotes -- set by init
local dirty: { [Player]: boolean } = {}
Progress.LevelChanged = Instance.new("BindableEvent") -- (player, skill, level)

function Progress.init(remotes)
	Remotes = remotes
end

function Progress.notify(player: Player, text: string, kind: string?)
	Remotes.Notify:FireClient(player, text, kind or "info")
end

-- Snapshot of the profile for the client (build pieces are omitted; they exist in the world).
local function snapshot(data)
	local island = data.island
	return {
		look = data.look,
		coins = data.coins,
		shards = data.shards,
		inv = data.inv,
		fieldJournal = data.fieldJournal or {},
		skills = data.skills,
		tier = island.tier,
		blockCount = #island.blocks,
		creatures = #island.creatures,
		daily = data.daily,
		stats = data.stats,
		gear = data.gear,
		bag = data.bag,
		raidCleared = data.raid.week == Config.weekIndex() and data.raid.cleared,
		nextWeek = (Config.weekIndex() + 1) * 7 * 86400 + 4 * 86400,
		hub = data.hub,
		day = Config.dayIndex(),
		shrines = data.explore and data.explore.count or 0,
		found = data.explore and data.explore.found or {},
		cacheDay = data.explore and data.explore.cacheDay or -1,
		secrets = data.secrets or {},
		hunts = data.hunts or {},
		settings = data.settings or {},
		prologue = data.prologue == true,
		login = data.login,
		places = data.places or {},
	}
end

function Progress.push(player: Player)
	-- coalesce several changes in one frame into one network message
	if dirty[player] then
		return
	end
	dirty[player] = true
	task.defer(function()
		dirty[player] = nil
		local data = DataService.get(player)
		if data and player.Parent then
			Remotes.State:FireClient(player, snapshot(data))
			local ls = player:FindFirstChild("leaderstats")
			if ls then
				ls.Coins.Value = data.coins
				local total = 0
				for _, s in Config.Skills do
					total += data.skills[s].level
				end
				ls.Level.Value = total
			end
		end
	end)
end

function Progress.level(player: Player, skill: string): number
	local data = DataService.get(player)
	return if data then data.skills[skill].level else 1
end

function Progress.addCoins(player: Player, n: number)
	local data = DataService.get(player)
	data.coins = math.max(0, data.coins + n)
	Progress.push(player)
end

function Progress.addShards(player: Player, n: number)
	local data = DataService.get(player)
	data.shards += n
	Progress.push(player)
end

function Progress.bagSize(player: Player): number
	local data = DataService.get(player)
	local tier = Config.Bag[data and data.bag or 1] or Config.Bag[1]
	return tier.size
end

-- Adds (or removes, n < 0) items. Gains that count toward the bag are capped by its free space;
-- returns how many were actually added.
local lastFullWarning: { [Player]: number } = {}
function Progress.addItem(player: Player, item: string, n: number): number
	local data = DataService.get(player)
	local def = Config.Items[item]
	if n > 0 and def and not def.noBag and not def.weapon and not def.armor then
		local free = Progress.bagSize(player) - Config.bagUsed(data.inv)
		if n > free then
			n = math.max(0, free)
			if os.clock() - (lastFullWarning[player] or 0) > 6 then
				lastFullWarning[player] = os.clock()
				Progress.notify(player, "Your bag is full! Sell, craft or upgrade your bag at the market.", "error")
			end
		end
	end
	data.inv[item] = (data.inv[item] or 0) + n
	if n > 0 then
		data.fieldJournal = data.fieldJournal or {}
		data.fieldJournal["item:" .. item] = true
	end
	if data.inv[item] <= 0 then
		data.inv[item] = nil
	end
	Progress.push(player)
	return n
end

function Progress.has(player: Player, cost): boolean
	local data = DataService.get(player)
	for item, n in cost do
		if (data.inv[item] or 0) < n then
			return false
		end
	end
	return true
end

function Progress.take(player: Player, cost): boolean
	if not Progress.has(player, cost) then
		return false
	end
	for item, n in cost do
		Progress.addItem(player, item, -n)
	end
	return true
end

function Progress.addXP(player: Player, skill: string, amount: number)
	local data = DataService.get(player)
	local s = data.skills[skill]
	if s.level >= Config.MaxLevel then
		return
	end
	s.xp += amount
	local leveled = false
	while s.level < Config.MaxLevel and s.xp >= Config.xpToNext(s.level) do
		s.xp -= Config.xpToNext(s.level)
		s.level += 1
		leveled = true
		local coins = s.level * Config.LevelCoinReward
		data.coins += coins
		local msg = string.format("%s reached level %d!  +%d coins", skill, s.level, coins)
		if s.level % 5 == 0 then
			data.shards += 1
			msg ..= "  +1 Sky Shard"
		end
		Progress.notify(player, msg, "level")
	end
	if s.level >= Config.MaxLevel then
		s.xp = 0
	end
	Remotes.XP:FireClient(player, skill, amount)
	Progress.push(player)
	if leveled then
		Progress.LevelChanged:Fire(player, skill, s.level)
	end
end

---------------------------------------------------------------------------------------------------
-- Daily challenges
local function today(): number
	return math.floor(os.time() / 86400)
end

-- Daily gift: a 7-day streak. Coming back the next day moves you one step along (after day 7 it starts
-- over); missing a day starts it again from day 1. One gift per day, claimed with Claim("login").
local function refreshLogin(data, day: number)
	local login = data.login
	if type(login) ~= "table" then
		login = { streak = 0, last = -1, claimed = -1, total = 0 }
		data.login = login
	end
	if login.last == day then
		return
	end
	login.streak = if login.last == day - 1 then login.streak % #Config.LoginRewards + 1 else 1
	login.last = day
	login.total = (login.total or 0) + 1
end

function Progress.claimLogin(player: Player)
	local data = DataService.get(player)
	if not data then
		return false, "Not loaded yet"
	end
	local day = today()
	refreshLogin(data, day)
	local login = data.login
	if login.claimed == day then
		return false, "Today's gift is already yours - come back tomorrow"
	end
	local r = Config.LoginRewards[login.streak]
	login.claimed = day
	local parts = {}
	if r.coins then
		data.coins += r.coins
		table.insert(parts, string.format("+%d coins", r.coins))
	end
	if r.shards then
		data.shards += r.shards
		table.insert(parts, string.format("+%d Sky Shards", r.shards))
	end
	if r.item then
		local got = Progress.addItem(player, r.item, r.count or 1)
		if got > 0 then
			table.insert(parts, string.format("+%d %s", got, Config.Items[r.item].name))
		end
	end
	Progress.notify(player, string.format("Daily gift, day %d:  %s", login.streak, table.concat(parts, "  ")), "reward")
	Progress.push(player)
	return true
end

function Progress.refreshDaily(player: Player)
	local data = DataService.get(player)
	local day = today()
	refreshLogin(data, day)
	if data.daily.day == day then
		return
	end
	local rng = Random.new(day * 1000003 + player.UserId % 1000003)
	local pool = table.clone(Config.ChallengePool)
	local list = {}
	for _ = 1, Config.ChallengesPerDay do
		local idx = rng:NextInteger(1, #pool)
		local c = table.remove(pool, idx)
		table.insert(list, { id = c.id, progress = 0, claimed = false })
	end
	data.daily = { day = day, list = list, bonus = false }
	Progress.push(player)
end

function Progress.challengeDef(id: string)
	for _, c in Config.ChallengePool do
		if c.id == id then
			return c
		end
	end
	return nil
end

function Progress.challenge(player: Player, id: string, amount: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	Progress.refreshDaily(player)
	for _, c in data.daily.list do
		if c.id == id and not c.claimed then
			local def = Progress.challengeDef(id)
			local before = c.progress
			c.progress = math.min(def.goal, c.progress + amount)
			if before < def.goal and c.progress >= def.goal then
				Progress.notify(player, "Challenge complete: " .. string.format(def.text, def.goal) .. " - claim it in Challenges!", "challenge")
			end
			Progress.push(player)
		end
	end
end

function Progress.claim(player: Player, index: any)
	if index == "login" then
		return Progress.claimLogin(player)
	end
	local data = DataService.get(player)
	Progress.refreshDaily(player)
	local c = data.daily.list[index]
	if not c or c.claimed then
		return false, "Nothing to claim"
	end
	local def = Progress.challengeDef(c.id)
	if c.progress < def.goal then
		return false, "Not finished yet"
	end
	c.claimed = true
	data.coins += def.coins
	data.shards += def.shards
	local msg = string.format("+%d coins  +%d Sky Shard", def.coins, def.shards)
	local all = true
	for _, other in data.daily.list do
		if not other.claimed then
			all = false
		end
	end
	if all and not data.daily.bonus then
		data.daily.bonus = true
		data.shards += Config.ChallengeAllBonusShards
		msg ..= string.format("  - all done! +%d bonus shards", Config.ChallengeAllBonusShards)
	end
	Progress.notify(player, msg, "reward")
	Progress.push(player)
	return true
end

return Progress
