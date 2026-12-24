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
--   Moonlit Hollow: a hidden grotto behind the waterfall with a crystal song puzzle (see setupHollow).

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

-- Moonlit Hollow: the hidden grotto behind the waterfall.
--   Finding it the first time gives a shard (data.moonveil.hollowFound).
--   The crystal song: "Listen" at the lotus altar plays a short tune on the four singing crystals for that
--   player; striking the crystals in the same order opens the pearl. Each player has their own tune, and
--   anyone can strike any crystal just to hear it (everyone nearby hears every note). The first solve ever
--   gives a shard and coins; after that, coins once a day; every solve gives the Moonstep blessing for 3
--   minutes. A wrong note ends the attempt gently ("listen again"); the tune is 4 notes, 5 once solved.
local SONG_GAP = 0.85
local SONG_FIRST_COINS = 100
local SONG_DAY_COINS = 40
local SONG_MOONSTEP = 180

local function setupHollow(wonders: Instance, remote: RemoteEvent)
	local hollow = wonders:FindFirstChild("Hollow")
	local altar = hollow and hollow:FindFirstChild("Altar")
	local singingF = hollow and hollow:FindFirstChild("Singing")
	local zone = hollow and hollow:FindFirstChild("Zone")
	if not (altar and singingF and zone) then
		return false
	end
	local crystals: { BasePart } = {}
	for i = 1, 4 do
		local c = singingF:FindFirstChild("Crystal" .. i)
		if not c then
			return false
		end
		crystals[i] = c
	end
	local state: { [Player]: any } = {}
	local found: { [Player]: boolean } = {}
	Players.PlayerRemoving:Connect(function(pl)
		state[pl], found[pl] = nil, nil
	end)

	local listen = Instance.new("ProximityPrompt")
	listen.Name = "Listen"
	listen.ActionText = "Listen"
	listen.ObjectText = "Lotus altar"
	listen.HoldDuration = 0.5
	listen.MaxActivationDistance = 10
	listen.RequiresLineOfSight = false
	listen.Parent = altar:FindFirstChild("Pearl") or altar

	listen.Triggered:Connect(function(pl)
		if not near(pl, altar.Position, 14) then
			return
		end
		local now = os.clock()
		local st = state[pl] or {}
		state[pl] = st
		if st.busyUntil and now < st.busyUntil then
			return
		end
		local data = DataService.get(pl)
		local solved = data and data.moonveil and (data.moonveil.hollowSongs or 0) > 0
		local n = if solved then 5 else 4
		local seq, list = {}, {}
		for i = 1, n do
			local k
			repeat
				k = math.random(1, 4)
			until i == 1 or k ~= seq[i - 1] -- never the same crystal twice in a row: easier to follow
			seq[i] = k
			list[i] = crystals[k]
		end
		st.seq, st.pos = seq, 1
		st.busyUntil = now + n * SONG_GAP + 0.4
		remote:FireClient(pl, "hollowSong", list, SONG_GAP)
		if not st.toldHow then
			st.toldHow = true
			task.delay(n * SONG_GAP + 0.3, function()
				if pl.Parent then
					Progress.notify(pl, "Strike the crystals in the same order.", "info")
				end
			end)
		end
	end)

	local function solve(pl: Player)
		remote:FireAllClients("hollowOpen", altar)
		local data = DataService.get(pl)
		local today = Config.dayIndex()
		local text = "The pearl rises, and the Hollow sings with you."
		if data then
			data.moonveil = data.moonveil or {}
			local mv = data.moonveil
			mv.hollowSongs = (mv.hollowSongs or 0) + 1
			if mv.hollowSongs == 1 then
				mv.songDay = today
				Progress.addShards(pl, 1)
				Progress.addCoins(pl, SONG_FIRST_COINS)
				text = "The pearl rises! The Hollow remembers your song. (+1 shard, +" .. SONG_FIRST_COINS .. " coins)"
			elseif mv.songDay ~= today then
				mv.songDay = today
				Progress.addCoins(pl, SONG_DAY_COINS)
				text = "The pearl rises, and the Hollow sings with you. (+" .. SONG_DAY_COINS .. " coins)"
			end
		end
		-- the island's own gift: Moonstep (keeps a longer blessing if one is already running)
		local untilT = workspace:GetServerTimeNow() + SONG_MOONSTEP
		if (pl:GetAttribute("MoonstepUntil") or 0) < untilT then
			pl:SetAttribute("MoonstepUntil", untilT)
			remote:FireClient(pl, "blessed", SONG_MOONSTEP)
			text ..= "  Moonstep for 3 minutes."
		end
		task.delay(1.2, function()
			if pl.Parent then
				Progress.notify(pl, text, "reward")
			end
		end)
	end

	for i, c in crystals do
		local p = Instance.new("ProximityPrompt")
		p.Name = "Strike"
		p.ActionText = "Strike"
		p.ObjectText = "Singing crystal"
		p.HoldDuration = 0
		p.MaxActivationDistance = 8
		p.RequiresLineOfSight = false
		p.Parent = c
		p.Triggered:Connect(function(pl)
			if not near(pl, c.Position, 12) then
				return
			end
			local now = os.clock()
			local st = state[pl] or {}
			state[pl] = st
			if st.lastStrike and now - st.lastStrike < 0.22 then
				return
			end
			st.lastStrike = now
			remote:FireAllClients("hollowNote", c, i)
			if not st.seq or (st.busyUntil and now < st.busyUntil) then
				return -- free play (or the tune is still being played to them)
			end
			if st.seq[st.pos] == i then
				st.pos += 1
				if st.pos > #st.seq then
					st.seq = nil
					st.busyUntil = now + 6 -- let the pearl finish before the next tune
					solve(pl)
				end
			else
				st.seq = nil
				remote:FireClient(pl, "hollowFail", c)
				Progress.notify(pl, "The song falters... listen again.", "info")
			end
		end)
	end

	-- discovery: the first time someone stands in the Hollow
	task.spawn(function()
		while zone.Parent do
			task.wait(1)
			for _, pl in Players:GetPlayers() do
				if found[pl] then
					continue
				end
				local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
				if root then
					local lp = zone.CFrame:PointToObjectSpace(root.Position)
					local h = zone.Size / 2
					if math.abs(lp.X) < h.X and math.abs(lp.Y) < h.Y and math.abs(lp.Z) < h.Z then
						found[pl] = true
						local data = DataService.get(pl)
						if data then
							data.moonveil = data.moonveil or {}
							if not data.moonveil.hollowFound then
								data.moonveil.hollowFound = true
								Progress.addShards(pl, 1)
								task.delay(2.5, function()
									if pl.Parent then
										Progress.notify(pl, "You found a hidden place: the Moonlit Hollow. (+1 shard)", "reward")
									end
								end)
							end
						end
					end
				end
			end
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
			done[name .. "Lanterns"] = setupLanterns(island, wonders, remote)
			done[name .. "Hollow"] = setupHollow(wonders, remote)
		end
	end
	return done
end

return Wonders
