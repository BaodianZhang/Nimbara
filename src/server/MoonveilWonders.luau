-- MoonveilWonders (server): the interactive places of a Moonveil island (task 021).
--
-- Reads the Wonders folder that IslandWonders builds into an island (workspace.MoonveilNew for the
-- rebuilt island) and gives each place its prompt and its rules; everything visual happens on the
-- clients (MoonveilWonders.client).
--   Koi pond: "Feed the koi" at the dock's food bucket. Every client sees the food land and the koi come.
--     A player who feeds the pond 5 times in a visit calls up the golden koi (once per server visit for
--     them); the first golden koi of the day also gives a small reward.
--   Spirit lanterns: six stone lanterns hidden round the island. Anyone can light one (hold the prompt);
--     each sends a wisp to the Moon Shrine. When all six burn, the Moonbloom begins for everyone on the
--     server (2.5 minutes): the moon orb in the shrine wakes and each player can receive its blessing,
--     Moonstep (double jump and glide on the island for 5 minutes; MoonstepUntil attribute, server time),
--     with a reward the first time each day. Afterwards the lanterns go out one by one, ready again.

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

local BLOOM_TIME = 150
local BLESS_TIME = 300
local BLOOM_COINS = 60

local function setupLanterns(island: Instance, wonders: Instance, remote: RemoteEvent)
	local folder = wonders:FindFirstChild("Lanterns")
	local shrine = island:FindFirstChild("MoonShrine")
	local orb = shrine and shrine:FindFirstChild("MoonOrb")
	if not (folder and orb) then
		return false
	end
	local lanterns = folder:GetChildren()
	local total = #lanterns
	local bloomUntil, bloomId = 0, 0
	local blessed: { [Player]: number } = {}
	local starting = false

	local function setLit(m: Instance, on: boolean)
		m:SetAttribute("Lit", on)
		local flame = m:FindFirstChild("Flame")
		if flame then
			flame.Transparency = if on then 0.05 else 1
			local light = flame:FindFirstChild("FlameLight")
			if light then
				light.Enabled = on
			end
			local p = flame:FindFirstChild("Light")
			if p then
				p.Enabled = not on
			end
		end
	end
	local function litCount(): number
		local n = 0
		for _, m in lanterns do
			if m:GetAttribute("Lit") then
				n += 1
			end
		end
		return n
	end

	-- the blessing, only while the Moonbloom lasts
	local bless = Instance.new("ProximityPrompt")
	bless.Name = "Blessing"
	bless.ActionText = "Receive the blessing"
	bless.ObjectText = "Moon orb"
	bless.HoldDuration = 1
	bless.MaxActivationDistance = 11
	bless.RequiresLineOfSight = false
	bless.Enabled = false
	bless.Parent = orb

	local function startBloom()
		bloomId += 1
		local id = bloomId
		bloomUntil = workspace:GetServerTimeNow() + BLOOM_TIME
		island:SetAttribute("MoonbloomUntil", bloomUntil)
		bless.Enabled = true
		starting = false
		remote:FireAllClients("moonbloom", island, bloomUntil)
		for _, pl in Players:GetPlayers() do
			Progress.notify(pl, "All six lights burn. The Moonbloom has begun! Receive the blessing at the Moon Shrine.", "reward")
		end
		task.delay(BLOOM_TIME, function()
			if bloomId ~= id then
				return
			end
			bless.Enabled = false
			island:SetAttribute("MoonbloomUntil", 0)
			-- the lanterns go out one by one, so the hunt can begin again
			for _, m in lanterns do
				task.wait(1.5)
				setLit(m, false)
			end
		end)
	end

	for _, m in lanterns do
		local flame = m:FindFirstChild("Flame")
		if not (flame and m.PrimaryPart) then
			continue
		end
		local p = Instance.new("ProximityPrompt")
		p.Name = "Light"
		p.ActionText = "Light"
		p.ObjectText = "Spirit lantern"
		p.HoldDuration = 1.2
		p.MaxActivationDistance = 8
		p.RequiresLineOfSight = false
		p.Parent = flame
		setLit(m, false)
		p.Triggered:Connect(function(pl)
			if m:GetAttribute("Lit") or starting or not near(pl, m.PrimaryPart.Position, 12) then
				return
			end
			setLit(m, true)
			local n = litCount()
			remote:FireAllClients("lanternLit", m, orb.Position, n, total)
			Progress.notify(pl, string.format("A spirit lantern wakes. (%d of %d)", n, total), "info")
			for _, o in Players:GetPlayers() do
				if o ~= pl then
					Progress.notify(o, string.format("%s woke a spirit lantern. (%d of %d)", pl.DisplayName, n, total), "info")
				end
			end
			if n >= total then
				starting = true
				task.delay(4, startBloom) -- the last wisp reaches the shrine first
			end
		end)
	end

	bless.Triggered:Connect(function(pl)
		if workspace:GetServerTimeNow() > bloomUntil or not near(pl, orb.Position, 16) then
			return
		end
		if blessed[pl] == bloomId then
			Progress.notify(pl, "The moon has already blessed you.", "info")
			return
		end
		blessed[pl] = bloomId
		pl:SetAttribute("MoonstepUntil", workspace:GetServerTimeNow() + BLESS_TIME)
		remote:FireClient(pl, "blessed", BLESS_TIME)
		local reward = ""
		local data = DataService.get(pl)
		local today = Config.dayIndex()
		if data then
			data.moonveil = data.moonveil or {}
			if data.moonveil.bloomDay ~= today then
				data.moonveil.bloomDay = today
				Progress.addCoins(pl, BLOOM_COINS)
				reward = "  (+" .. BLOOM_COINS .. " coins)"
			end
		end
		Progress.notify(pl, "Moonstep! In the air, jump again to leap; hold jump to glide. 5 minutes." .. reward, "reward")
	end)
	Players.PlayerRemoving:Connect(function(pl)
		blessed[pl] = nil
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
			done[name .. "Lanterns"] = setupLanterns(island, wonders, remote)
		end
	end
	return done
end

return Wonders
