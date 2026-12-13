-- Mining and chopping with the strike meter. Pressing Mine/Chop starts a session on a node; the client
-- sweeps a marker over a bar and reports each strike as "perfect", "good" or "miss". The server limits
-- the strike rate, applies tool power, and pays out when the node breaks: rich nodes double the yield,
-- perfect combos raise the gem chance.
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

-- The axe or pickaxe appears in the right hand while striking, and is put away after.
local function holdTool(player: Player, id: string?)
	local char = player.Character
	local hand = char and char:FindFirstChild("RightHand")
	local current = char and char:FindFirstChild("HeldTool")
	if current and current:GetAttribute("Id") == id then
		return
	end
	if current then
		current:Destroy()
	end
	if not id or not hand then
		return
	end
	local t = Models.harvestTool(id)
	t:PivotTo(hand.CFrame)
	local grip = Instance.new("Motor6D")
	grip.Name = "ToolGrip"
	grip.Part0 = hand
	grip.Part1 = t.PrimaryPart
	grip.C0 = CFrame.new(0, -0.25, -0.1) * CFrame.Angles(math.rad(-90), 0, 0)
	grip.Parent = hand
	t.Parent = char
	t.Destroying:Connect(function()
		grip:Destroy()
	end)
	-- a drawn weapon is sheathed while working
	local w = char:FindFirstChild("Weapon")
	if w then
		w:Destroy()
	end
end
Harvest.holdTool = holdTool

-- The hotbar: the axe or pickaxe the player chose to hold out (player attribute "Held"). It stays in
-- hand between strikes; starting to chop or mine switches to the right tool by itself.
local function heldId(player: Player): string?
	local slot = player:GetAttribute("Held")
	if slot == "axe" or slot == "pick" then
		return (Harvest.tool(player, slot))
	end
	return nil
end

function Harvest.hold(player: Player, slot)
	if slot ~= "axe" and slot ~= "pick" then
		return false
	end
	if player:GetAttribute("InRaid") then
		return false, "Tools stay packed in a fight - draw your blade instead"
	end
	if sessions[player] then
		return false
	end
	if player:GetAttribute("Held") == slot then
		player:SetAttribute("Held", nil)
		holdTool(player, nil)
		return true, nil
	end
	player:SetAttribute("Held", slot)
	holdTool(player, heldId(player))
	return true, slot
end

local function burst(pos: Vector3, color: Color3, count: number)
	Remotes.Gather:FireAllClients("burst", pos, color, count)
end

local function payout(player: Player, island, node, s)
	local cfg = cfgOf(node)
	local lvl = Progress.level(player, "Gathering")
	local bonus = math.floor(lvl / 10)
	local mult = if node.rich then 2 else 1
	local perfectShare = s.perfects / math.max(1, s.strikes)
	local extra = if perfectShare >= 0.5 then 1 else 0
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
	local gemChance = cfg.gemChance + s.bestCombo * Config.Strike.GemPerCombo + (if node.rich then 0.04 else 0)
	if rng:NextNumber() < gemChance then
		give(cfg.gem, 1)
		Remotes.Gather:FireClient(player, "gem", Config.Items[cfg.gem].name, pos)
	end
	if rng:NextNumber() < cfg.shardChance then
		Progress.addShards(player, 1)
		table.insert(gains, "+1 Sky Shard")
	end
	Progress.notify(player, table.concat(gains, "   ") .. (if node.rich then "   (rich!)" else ""), "gain")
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
	local s = sessions[player]
	sessions[player] = nil
	if s then
		Remotes.Gather:FireClient(player, "stop")
	end
	holdTool(player, heldId(player))
end

-- Starts striking a node (from its prompt).
function Harvest.begin(player: Player, island, node)
	if node.depleted or not node.model then
		return
	end
	local cfg = cfgOf(node)
	local slot = if node.kind == "Tree" then "axe" else "pick"
	local toolId, tool = Harvest.tool(player, slot)
	if (cfg.tier or 1) > tool.tier then
		Progress.notify(player, string.format("Your %s can't break that. Craft a Cloudstone %s at the workbench.", tool.name, if slot == "pick" then "Pickaxe" else "Axe"), "error")
		return
	end
	local lvl = Progress.level(player, "Gathering")
	local s = {
		node = node,
		island = island,
		hp = cfg.hp,
		max = cfg.hp,
		power = tool.power,
		last = 0,
		strikes = 0,
		perfects = 0,
		combo = 0,
		bestCombo = 0,
		pos = node.model.PrimaryPart.Position,
	}
	sessions[player] = s
	player:SetAttribute("Held", slot) -- the right tool comes out, and stays out afterwards
	holdTool(player, toolId)
	local sweep = math.max(0.55, Config.Strike.SweepTime - lvl * 0.006)
	Remotes.Gather:FireClient(player, "start", {
		kind = node.kind,
		name = if node.kind == "Tree" then "Sky Oak" elseif node.ore then "Glimmer Rock" else "Cloudstone Rock",
		hp = s.hp,
		max = s.max,
		tool = tool.name,
		toolId = toolId,
		sweep = sweep,
		good = Config.Strike.GoodWidth + lvl * 0.002,
		perfect = Config.Strike.PerfectWidth + lvl * 0.0008,
		rich = node.rich == true,
		pos = s.pos,
	})
end

function Harvest.strike(player: Player, quality)
	local s = sessions[player]
	if not s then
		return false
	end
	local now = os.clock()
	if now - s.last < Config.Strike.MinInterval then
		return false
	end
	s.last = now
	local node = s.node
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if node.depleted or not node.model or not root or (root.Position - s.pos).Magnitude > 16 then
		Harvest.stop(player)
		return false
	end
	local dmg
	if quality == "perfect" then
		dmg = s.power * 2
		s.perfects += 1
		s.combo += 1
		s.bestCombo = math.max(s.bestCombo, s.combo)
	elseif quality == "good" then
		dmg = s.power
		s.combo = 0
	else
		dmg = Config.Strike.MissDamage * s.power
		s.combo = 0
	end
	s.strikes += 1
	s.hp -= dmg
	Remotes.Gather:FireAllClients("hit", s.pos, node.kind, quality, player)
	if s.hp <= 0 then
		sessions[player] = nil
		Remotes.Gather:FireClient(player, "done", s.perfects, s.strikes)
		payout(player, s.island, node, s)
		task.delay(0.6, function()
			if not sessions[player] then
				holdTool(player, heldId(player))
			end
		end)
		return true, 0
	end
	return true, s.hp, s.combo
end

function Harvest.init(remotes)
	Remotes = remotes
	Players.PlayerRemoving:Connect(function(p)
		sessions[p] = nil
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
