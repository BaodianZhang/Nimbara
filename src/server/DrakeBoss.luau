-- The Midnight Drake, Moonveil's world boss. It sleeps curled on the spring mesa (MoonveilWildlife's
-- resident). Every Config.Hunts.Drake.Every seconds after its last fight it wakes: the sleeping drake is
-- lifted off the island and the awake one (ServerStorage.MoonveilBoss.MoonDrake, built by
-- tools/moonveil2/DrakeBossBuild.luau) rises in its place and fights for up to Length seconds:
--   claw     a wide rake in front of it
--   breath   a long cone of moonfire that rolls outward along the ground
--   starfall a star called down where you stand (the Moonfall circle marks it)
--   wing     a buffet of both wings, a wide short fan
-- Everyone who struck it is paid (xp, coins, Moon Shards, Drake Scales); the fight is announced to the
-- server, the screen boss bar shows it (workspace.WorldBoss points at the model), and when it falls or its
-- time runs out the sleeping drake curls up on the mesa again.
-- workspace attributes: DrakeWakeAt (next wake, os.time), DrakeAwakeUntil (end of the current fight).
-- Studio test switches: workspace DrakeSoon = true wakes it 20 seconds after the server starts; DrakeTestHP
-- (a number) multiplies its health.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local shared = game:GetService("ReplicatedStorage"):WaitForChild("Nimbara")
local Config = require(shared.Config)
local Models = require(shared.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local Hunts = require(script.Parent.Hunts)

local D = Config.Hunts.Drake
local NAME = "Midnight Drake"
local rng = Random.new()

local DrakeBoss = {}
local started = false

-- the boss's moves (see Combat's move engine). Sizes are in studs at the drake's own size (it is built
-- at 2.4x, the engine's scale stays 1).
local MOVES = {
	claw = { max = 11, windup = 0.85, radius = 12, angle = 120, weight = 3 },
	wing = { max = 9, windup = 0.7, radius = 10, angle = 200, damage = 0.8, weight = 1.5 },
	breath = { min = 9, max = 30, windup = 1.35, radius = 30, angle = 28, travel = true, damage = 1.35, weight = 2.2 },
	starfall = { min = 6, max = 34, windup = 1.4, radius = 8, inner = 0, damage = 1.2, weight = 1.7, snare = "Moonfall" },
}

-- Combat, the island model, the sleeping resident model, where it sleeps (ground point), and
-- Moonveil.inside (for counting who is on the island)
function DrakeBoss.start(Combat, island: Model, friend: Model, nest: Vector3, inside: (Vector3) -> boolean)
	if started then
		return
	end
	local template = ServerStorage:FindFirstChild("MoonveilBoss") and ServerStorage.MoonveilBoss:FindFirstChild("MoonDrake")
	if not template then
		warn("[DrakeBoss] ServerStorage.MoonveilBoss.MoonDrake is missing: no world boss")
		return
	end
	started = true
	local height = template:GetAttribute("Height") or 5.5
	local pivot = template:GetPivot()
	local zone = { center = nest, radius = 46, leash = 52, nav = true }
	Combat.Zones.MoonDrake = zone
	Config.Enemies.MoonDrake = {
		name = "MoonDrake",
		hp = D.HP,
		damage = D.Damage,
		speed = 7,
		windup = 1,
		radius = 6.5,
		range = 12,
		cooldown = 2.1,
		aggro = 60,
		hover = height,
		ground = true,
		moves = MOVES,
		jump = 2,
		knock = 0,
		poise = true, -- crits don't stagger it
		scale = 1,
		xp = D.XP,
		coins = D.Coins,
		essence = { 0, 0 },
		drop = { "DrakeScale", D.Scales[1], D.Scales[2] },
	}
	Models.moondrake = function(parent, cf)
		local m = template:Clone()
		m:PivotTo(cf * pivot.Rotation)
		m.Parent = parent
		return m
	end

	local ref = workspace:FindFirstChild("WorldBoss")
	if not ref then
		ref = Instance.new("ObjectValue")
		ref.Name = "WorldBoss"
		ref.Parent = workspace
	end
	local friendHome = friend:GetPivot()
	local stash = Instance.new("Folder")
	stash.Name = "DrakeAsleep"
	stash.Parent = ServerStorage

	local function playersOn(): number
		local n = 0
		for _, pl in Players:GetPlayers() do
			local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
			if r and inside(r.Position) then
				n += 1
			end
		end
		return n
	end

	local function sleep()
		ref.Value = nil
		workspace:SetAttribute("DrakeAwakeUntil", nil)
		friend:PivotTo(friendHome)
		friend.Parent = island
	end

	local function fight(): boolean -- true if it was felled
		local n = math.max(1, playersOn())
		friend.Parent = stash -- the sleeper rises: the awake drake takes its place
		local hpMul = 1 + D.HPPerPlayer * (n - 1)
		if RunService:IsStudio() and workspace:GetAttribute("DrakeTestHP") then
			hpMul = workspace:GetAttribute("DrakeTestHP") -- Studio test switch: a fraction of its health
		end
		local e = Combat.spawnEnemy("MoonDrake", nest, nest, {
			zone = zone,
			hp = hpMul,
			enrageAt = 0.3,
		})
		if not e then
			sleep()
			return false
		end
		e.roam = 10
		e.model:SetAttribute("BossName", NAME)
		ref.Value = e.model
		local untilAt = os.time() + D.Length
		workspace:SetAttribute("DrakeAwakeUntil", untilAt)
		Hunts.announce("The Midnight Drake has woken on the spring mesa! Strike it to share its hoard.", "challenge")
		local felled = false
		e.onKill = function(dead)
			felled = true
			local names = {}
			for player in dead.hitters do
				if player.Parent then
					table.insert(names, player.DisplayName)
					local shards = rng:NextInteger(D.Shards[1], D.Shards[2])
					Progress.addItem(player, "MoonShard", shards)
					local data = DataService.get(player)
					local first = data ~= nil and not (data.secrets and data.secrets.MoonDrake)
					if first then
						data.secrets = data.secrets or {}
						data.secrets.MoonDrake = true
					end
					Progress.notify(player, string.format("The Midnight Drake falls! +%d Moon Shards, Drake Scales, +%d coins%s", shards, D.Coins, if first then ". Your first drake!" else ""), "reward")
					Progress.push(player)
				end
			end
			if #names > 0 then
				Hunts.announce(string.format("%s brought down the Midnight Drake!", table.concat(names, ", ")), "reward")
			end
		end
		while Combat.isAlive(e) and os.time() < untilAt do
			task.wait(1)
		end
		if not felled then
			Combat.clearZone(zone)
			Hunts.announce("The Midnight Drake grows weary and curls up to sleep again.", "info")
		end
		task.wait(if felled then 6 else 1)
		sleep()
		return felled
	end

	task.spawn(function()
		local nextAt = os.time() + D.First
		if RunService:IsStudio() and workspace:GetAttribute("DrakeSoon") then
			nextAt = os.time() + 20
		end
		workspace:SetAttribute("DrakeWakeAt", nextAt)
		while island.Parent do
			local now = os.time()
			if now >= nextAt then
				workspace:SetAttribute("DrakeWakeAt", nil)
				fight()
				nextAt = os.time() + D.Every
				workspace:SetAttribute("DrakeWakeAt", nextAt)
				Hunts.announce("The Midnight Drake sleeps. It will wake again in " .. math.floor(D.Every / 60) .. " minutes.", "info")
			elseif nextAt - now == 60 then
				Hunts.announce("The Midnight Drake stirs on the spring mesa... it wakes in 1 minute!", "info")
			end
			task.wait(1)
		end
	end)
end

return DrakeBoss
