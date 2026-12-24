-- MoonveilWonders (server): the interactive places of a Moonveil island (task 021).
--
-- Reads the Wonders folder that IslandWonders builds into an island (workspace.MoonveilNew for the
-- rebuilt island) and gives each place its prompt and its rules; everything visual happens on the
-- clients (MoonveilWonders.client).
--   Koi pond: "Feed the koi" at the dock's food bucket. Every client sees the food land and the koi come.
--     A player who feeds the pond 5 times in a visit calls up the golden koi (once per server visit for
--     them); the first golden koi of the day also gives a small reward.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage.Nimbara.Config)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Wonders = {}

local FEED_COOLDOWN = 5
local GOLDEN_AFTER = 5
local GOLDEN_COINS = 40

local function near(player: Player, at: Vector3, range: number): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - at).Magnitude <= range
end

local function setupKoi(wonders: Instance, remote: RemoteEvent)
	local pond = wonders:FindFirstChild("KoiPond")
	local dock = wonders:FindFirstChild("KoiDock")
	local food = dock and dock:FindFirstChild("Food", true)
	local feedPoint = food and food:FindFirstChild("FeedPoint")
	if not (pond and food and feedPoint) then
		return false
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FeedKoi"
	prompt.ActionText = "Feed the koi"
	prompt.ObjectText = "Koi food"
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = food
	local last: { [Player]: number } = {}
	local fed: { [Player]: number } = {}
	local goldenSeen: { [Player]: boolean } = {}
	Players.PlayerRemoving:Connect(function(pl)
		last[pl], fed[pl], goldenSeen[pl] = nil, nil, nil
	end)
	prompt.Triggered:Connect(function(pl)
		if not near(pl, food.Position, 12) then
			return
		end
		local now = os.clock()
		if now - (last[pl] or -math.huge) < FEED_COOLDOWN then
			Progress.notify(pl, "The koi are still busy with the last handful.", "info")
			return
		end
		last[pl] = now
		-- land the food a little way out from the dock, scattered so each throw looks different
		local at = feedPoint.WorldPosition + Vector3.new(math.random() * 3 - 1.5, 0, math.random() * 3 - 1.5)
		remote:FireAllClients("koiFeed", pond, at)
		fed[pl] = (fed[pl] or 0) + 1
		if fed[pl] >= GOLDEN_AFTER and not goldenSeen[pl] then
			goldenSeen[pl] = true
			task.delay(2.5, function()
				if not pl.Parent then
					return
				end
				remote:FireClient(pl, "goldenKoi", pond)
				local data = DataService.get(pl)
				local today = Config.dayIndex()
				if data then
					data.moonveil = data.moonveil or {}
					if data.moonveil.goldenDay ~= today then
						data.moonveil.goldenDay = today
						Progress.addCoins(pl, GOLDEN_COINS)
						Progress.notify(pl, "A golden koi rises to meet you. Good fortune today! (+" .. GOLDEN_COINS .. " coins)", "reward")
						return
					end
				end
				Progress.notify(pl, "A golden koi rises to meet you.", "info")
			end)
		elseif fed[pl] == GOLDEN_AFTER - 2 then
			Progress.notify(pl, "The koi gather closer...", "info")
		end
	end)
	return true
end

function Wonders.init(remotes)
	local remote = remotes.Wonders
	local done = {}
	for _, name in { "MoonveilNew", "MoonveilSanctuary" } do
		local island = workspace:FindFirstChild(name)
		local wonders = island and island:FindFirstChild("Wonders")
		if wonders then
			done[name] = setupKoi(wonders, remote)
		end
	end
	return done
end

return Wonders
