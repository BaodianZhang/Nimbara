-- Cutting trees and breaking rocks with the sword. On your own island the nearest tree or rock in
-- reach lights up (client); a sword swing that hits no monster strikes it instead. No tools and no
-- timing bar: blade tier sets how hard each strike bites, combo finishers (the fourth hit) bite twice as hard and
-- raise the gem odds, and rich nodes double the yield.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)

local Harvest = {}
local Remotes
local rng = Random.new()
local sessions: { [Player]: any } = {}
local streaks: { [Player]: { n: number, t: number } } = {}

local function cfgOf(node)
	return Config.Gather[if node.kind == "Rock" and node.ore then "OreRock" else node.kind]
end

-- The player's tool for a slot ("pick", "axe", "rod"): the equipped one if still owned, else the worn default.
function Harvest.tool(player: Player, slot: string)
	local data = DataService.get(player)
	local id = data and data.gear[slot]
	if id and id ~= "" and (data.inv[id] or 0) > 0 then
		return id, Config.Items[id]
	end
	local default = Config.ToolSlots[slot]
	return default, Config.Items[default]
end

-- Axes and pickaxes are gone: these stay so older calls fail quietly.
function Harvest.holdTool() end
function Harvest.hold()
	return false, "Trees and rocks are cut with your sword now - draw it (R) and strike"
end

local function burst(pos: Vector3, color: Color3, count: number)
	Remotes.Gather:FireAllClients("burst", pos, color, count)
end

local function payout(player: Player, island, node, s)
	local cfg = cfgOf(node)
	local lvl = Progress.level(player, "Gathering")
	local bonus = math.floor(lvl / 10)
	local mult = if node.rich then 2 else 1
	-- the Lucky Clover (a secret) now and then doubles a plain node too
	local data = DataService.get(player)
	local lucky = false
	if mult == 1 and data and data.secrets and data.secrets.Lantern and rng:NextNumber() < Config.SecretLuck then
		mult, lucky = 2, true
	end
	local perfectShare = s.perfects / math.max(1, s.strikes)
	local extra = if perfectShare >= 0.5 then 1 else 0
	-- the gathering streak: keep breaking nodes back to back and the haul grows
	local GS = Config.GatherStreak
	local now = os.clock()
	local streak = streaks[player]
	if streak and now - streak.t <= GS.Window then
		streak.n = math.min(GS.Max, streak.n + 1)
	else
		streak = { n = 1 }
		streaks[player] = streak
	end
	streak.t = now
	if streak.n >= GS.Max or rng:NextNumber() < (streak.n - 1) * GS.ExtraPerLevel then
		extra += 1
	end
	if streak.n > 1 then
		Remotes.Gather:FireClient(player, "streak", streak.n, s.pos, GS.Max, GS.Window)
	end
	local gains = {}
	local pos = s.pos
	local function give(item: string, n: number)
		if n > 0 then
			local got = Progress.addItem(player, item, n)
			table.insert(gains, string.format("+%d %s", got, Config.Items[item].name))
		end
	end
	if node.kind == "Rock" then
		give("Stone", (rng:NextInteger(2, 3) + bonus + extra) * mult)
		if node.ore then
			give("Ore", (rng:NextInteger(1, 2) + extra) * mult)
		elseif rng:NextNumber() < 0.1 + lvl * 0.004 then
			give("Ore", 1)
		end
		island.data.stats.mined += 1
		Progress.challenge(player, "mine", 1)
	else
		give("Wood", (rng:NextInteger(2, 3) + bonus + extra) * mult)
		island.data.stats.chopped += 1
		Progress.challenge(player, "chop", 1)
	end
	local gemChance = cfg.gemChance + s.bestCombo * Config.Strike.GemPerCombo + (if node.rich then 0.04 else 0) + (streak.n - 1) * GS.GemPerLevel
	if rng:NextNumber() < gemChance then
		give(cfg.gem, 1)
		Remotes.Gather:FireClient(player, "gem", Config.Items[cfg.gem].name, pos)
	end
	if rng:NextNumber() < cfg.shardChance then
		Progress.addShards(player, 1)
		table.insert(gains, "+1 Sky Shard")
	end
	Progress.notify(player, table.concat(gains, "   ") .. (if node.rich then "   (rich!)" elseif lucky then "   (lucky clover!)" else ""), "gain")
	Progress.addXP(player, "Gathering", cfg.xp + s.perfects * Config.Strike.PerfectXP)
	burst(pos + Vector3.new(0, if node.kind == "Tree" then 6 else 1, 0), if node.kind == "Tree" then Color3.fromRGB(120, 190, 90) else Color3.fromRGB(180, 186, 200), 22)
	IslandService.depleteNode(island, node)
	task.delay(cfg.respawn, function()
		if IslandService.get(player) == island and node.depleted then
			node.rich = rng:NextNumber() < cfg.richChance
			IslandService.growNode(island, node)
		end
	end)
end

function Harvest.stop(player: Player)
	sessions[player] = nil
end
function Harvest.strike()
	return false
end

-- Nodes take sword strikes. Each node keeps its own health; strikes from the starter blade deal 1,
-- each blade tier above adds 1, and a finisher (fourth hit of the combo) deals double.
local REACH = 8.5
local function bladeTier(player: Player): number
	local data = DataService.get(player)
	local def = data and Config.Items[data.gear.weapon]
	return if def and def.weapon then def.tier or 1 else 1
end

-- The node a player standing at root would strike: the nearest one ahead within reach.
local function nodeAhead(island, pos: Vector3, look: Vector3)
	local best, bestD = nil, math.huge
	for _, node in island.nodes do
		if not node.depleted and node.model then
			local to = (node.pos - pos) * Vector3.new(1, 0, 1)
			local d = to.Magnitude
			if d <= REACH and d < bestD and math.abs(node.pos.Y - pos.Y) < 9 and (d < 3 or to.Unit:Dot(look) > -0.1) then
				best, bestD = node, d
			end
		end
	end
	return best
end

-- Called by Combat when a sword swing hits no monster: cut the tree or rock in front, if any.
function Harvest.swing(player: Player, root: BasePart, look: Vector3, finisher: boolean): boolean
	local island = IslandService.get(player)
	if not island or not island.nodes then
		return false
	end
	local node = nodeAhead(island, root.Position, look)
	if not node then
		-- nothing to cut here: maybe a giant crop in the field
		return if Harvest.cropHook then Harvest.cropHook(player, root, look, finisher) else false
	end
	local cfg = cfgOf(node)
	node.hp = node.hp or cfg.hp
	node.strikes = (node.strikes or 0) + 1
	if finisher then
		node.finishers = (node.finishers or 0) + 1
	end
	local lvlBonus = math.floor(Progress.level(player, "Gathering") / 25)
	local dmg = (bladeTier(player) + lvlBonus) * (if finisher then 2 else 1)
	node.hp -= dmg
	local pos = node.model.PrimaryPart.Position
	node.model:SetAttribute("HP", math.max(0, node.hp))
	Remotes.Gather:FireAllClients("hit", pos, node.kind, if finisher then "perfect" else "good", player, node.model)
	if node.hp <= 0 then
		local s = { perfects = node.finishers or 0, strikes = node.strikes, bestCombo = node.finishers or 0, pos = pos }
		node.hp, node.strikes, node.finishers = nil, nil, nil
		Remotes.Gather:FireAllClients("broke", pos, node.kind)
		payout(player, island, node, s)
	end
	return true
end

function Harvest.init(remotes)
	Remotes = remotes
	require(script.Parent.Combat).swingHook = Harvest.swing
	Players.PlayerRemoving:Connect(function(p)
		sessions[p] = nil
		streaks[p] = nil
	end)
	-- a fresh character starts empty-handed
	local function watch(p: Player)
		p.CharacterAdded:Connect(function()
			p:SetAttribute("Held", nil)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
end

return Harvest
