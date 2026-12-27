-- Hunts: the long grind behind every fight (2026-12-26).
--
--  * Kill counts: every kill of a kind (Config.Hunts.Names) counts for everyone who hit it. At each
--    milestone (10 / 50 / 200 / 1000) the player is paid coins, Moon Shards and Sky Shards and earns a
--    title ("Petalwolf Hunter" > "Slayer" > "Bane" > "Legend"). The best title floats over their head in
--    gold, and reaching Bane or Legend is announced to the whole server.
--  * Moonlit beasts: now and then (Config.Hunts.MoonlitChance per group) a Moonveil monster spawns Moonlit:
--    a pale glow and outline, sparkles, a "Moonlit ..." name, much more health and harder hits. The server
--    is told it has appeared; whoever helps bring it down gets coins, Moon Shards and a Moonlit Petal, and
--    the kill is announced. A first Moonlit kill gives the "Moonlit Hunter" title.
--  * Moonrise: every 25 minutes on Moonveil the moon swells for 3 minutes - Moonlit beasts become common,
--    groups respawn fast and kills drop extra Moon Shards. Clients show a countdown (MoonriseHud).
--  * Daily challenges: each kill also counts toward that kind's daily challenge (Config.ChallengePool).
--
-- Combat calls Hunts.onKill for every hitter; MoonveilWildlife calls rollMoonlit / dressMoonlit on spawn.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Nimbara.Config)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Hunts = {}
local H = Config.Hunts
local rng = Random.new()
local Remotes

local MOON = Color3.fromRGB(196, 228, 255)
local GOLD = Color3.fromRGB(255, 222, 140)

local function announce(text: string, kind: string?)
	if not Remotes then
		return
	end
	for _, pl in Players:GetPlayers() do
		Remotes.Notify:FireClient(pl, text, kind or "info")
	end
end

Hunts.announce = function(text: string, kind: string?)
	announce(text, kind)
end

local function nameOf(kind: string): string
	return H.Names[kind] or kind
end

-- every title the player has earned: each rank reached on each kind, and "Moonlit Hunter" once they've
-- felled a Moonlit beast
function Hunts.earned(data): { string }
	local list = {}
	local hunts = data and data.hunts
	if type(hunts) ~= "table" then
		return list
	end
	for kind in H.Names do
		local n = hunts[kind] or 0
		for i, m in H.Milestones do
			if n >= m then
				table.insert(list, nameOf(kind) .. " " .. H.Ranks[i])
			end
		end
	end
	for k, v in hunts do
		if type(k) == "string" and string.sub(k, 1, 8) == "moonlit:" and v > 0 then
			table.insert(list, "Moonlit Hunter")
			break
		end
	end
	-- friends made with island visitors (IslandVisitors counts greetings as "friend:<kind>")
	for kind, title in H.Friends do
		if (hunts["friend:" .. kind] or 0) >= H.FriendAt then
			table.insert(list, title)
		end
	end
	table.sort(list)
	return list
end

-- the title shown over the player's head: the one they chose in the Menu (if still earned), none if they
-- chose to hide it, otherwise their best
function Hunts.title(data): string?
	local worn = data and data.wornTitle
	if worn == "none" then
		return nil
	elseif type(worn) == "string" then
		for _, t in Hunts.earned(data) do
			if t == worn then
				return worn
			end
		end
	end
	return Hunts.bestTitle(data)
end

-- the player's best title: the highest rank reached on any kind (most kills breaks a tie); with none,
-- "Moonlit Hunter" once they've felled a Moonlit beast
function Hunts.bestTitle(data): string?
	local hunts = data and data.hunts
	if type(hunts) ~= "table" then
		return nil
	end
	local bestRank, bestCount, bestKind = 0, 0, nil
	for kind in H.Names do
		local n = hunts[kind] or 0
		local rank = 0
		for i, m in H.Milestones do
			if n >= m then
				rank = i
			end
		end
		if rank > bestRank or (rank == bestRank and rank > 0 and n > bestCount) then
			bestRank, bestCount, bestKind = rank, n, kind
		end
	end
	local moonlit = 0
	for k, v in hunts do
		if type(k) == "string" and string.sub(k, 1, 8) == "moonlit:" then
			moonlit += v
		end
	end
	if bestRank >= 2 or (bestRank == 1 and moonlit == 0) then
		return nameOf(bestKind) .. " " .. H.Ranks[bestRank]
	elseif moonlit > 0 then
		return "Moonlit Hunter"
	end
	return nil
end

-- a small gold title over the player's head (built on the server so everyone sees it)
local function applyTitle(player: Player)
	local data = DataService.get(player)
	local title = Hunts.title(data)
	player:SetAttribute("HunterTitle", title)
	player:SetAttribute("TitleChoice", data and data.wornTitle or "auto") -- (the Menu's Hero page)
	local ch = player.Character
	if not ch then
		return
	end
	local head = ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart")
	if not head then
		return
	end
	local bb = head:FindFirstChild("HunterTitle")
	if not title then
		if bb then
			bb:Destroy()
		end
		return
	end
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "HunterTitle"
		bb.Size = UDim2.fromOffset(220, 26)
		bb.StudsOffset = Vector3.new(0, if head.Name == "Head" then 2.6 else 4.6, 0)
		bb.MaxDistance = 70
		bb.LightInfluence = 0
		local t = Instance.new("TextLabel")
		t.Name = "Text"
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
		t.TextSize = 17
		t.TextStrokeTransparency = 0.45
		t.TextStrokeColor3 = Color3.fromRGB(40, 30, 50)
		t.Parent = bb
		bb.Parent = head
	end
	local t = bb:FindFirstChild("Text") :: TextLabel
	t.Text = "~ " .. title .. " ~"
	t.TextColor3 = if title == "Moonlit Hunter" then MOON else GOLD
end

Hunts.applyTitle = applyTitle -- (IslandVisitors: a new friend title)

function Hunts.init(remotes)
	Remotes = remotes
	-- (a character can spawn before the save has loaded: wait for it, so the title isn't lost)
	local function applyWhenLoaded(player: Player)
		local t0 = os.clock()
		while player.Parent and not DataService.get(player) and os.clock() - t0 < 60 do
			task.wait(0.5)
		end
		applyTitle(player)
	end
	local function hook(player: Player)
		player.CharacterAdded:Connect(function()
			task.wait(1)
			applyWhenLoaded(player)
		end)
		if player.Character then
			task.spawn(applyWhenLoaded, player)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, pl in Players:GetPlayers() do
		hook(pl)
	end
end

-- the Menu's Hero page: wear an earned title, "none" to hide it, or "auto" for the best one
function Hunts.setTitle(player: Player, title): boolean
	local data = DataService.get(player)
	if not data or type(title) ~= "string" then
		return false
	end
	if title == "auto" then
		data.wornTitle = nil
	elseif title == "none" then
		data.wornTitle = "none"
	else
		local ok = false
		for _, t in Hunts.earned(data) do
			if t == title then
				ok = true
			end
		end
		if not ok then
			return false
		end
		data.wornTitle = title
	end
	applyTitle(player)
	return true
end

-- one kill, credited to one player who hit it
function Hunts.onKill(player: Player, e)
	local data = DataService.get(player)
	if not data or not H.Names[e.kind] then
		return
	end
	data.hunts = data.hunts or {}
	local kind = e.kind
	local n = (data.hunts[kind] or 0) + 1
	data.hunts[kind] = n
	Progress.challenge(player, kind, 1)
	if H.MoonlitKinds[kind] and Hunts.moonriseActive() then
		Progress.addItem(player, "MoonShard", rng:NextInteger(MR.BonusShards[1], MR.BonusShards[2]))
	end
	local titleChanged = false
	for i, m in H.Milestones do
		if n == m then
			local r = H.Rewards[i]
			data.coins += r.coins
			data.shards += r.shards
			Progress.addItem(player, "MoonShard", r.moon)
			local title = nameOf(kind) .. " " .. H.Ranks[i]
			Progress.notify(player, string.format("%d %s defeated! New title: %s   +%d coins  +%d Moon Shards  +%d Sky Shards",
				m, nameOf(kind), title, r.coins, r.moon, r.shards), "level")
			if i >= 3 then
				announce(string.format("%s earned the title %s!", player.DisplayName, title), "reward")
			end
			titleChanged = true
		end
	end
	if e.moonlit then
		local key = "moonlit:" .. kind
		local first = (data.hunts[key] or 0) == 0
		data.hunts[key] = (data.hunts[key] or 0) + 1
		local R = H.MoonlitReward
		data.coins += R.coins
		Progress.addItem(player, "MoonShard", R.moon)
		Progress.addItem(player, "MoonlitPetal", R.petal)
		Progress.notify(player, string.format("Moonlit %s defeated!  +%d coins  +%d Moon Shards  +1 Moonlit Petal", nameOf(kind), R.coins, R.moon), "reward")
		if first then
			titleChanged = true
		end
	end
	Progress.push(player)
	if titleChanged then
		applyTitle(player)
	end
	-- the killer's Field Journal writes it down (client JournalFx: a spark flies from the body into the book)
	if Remotes and Remotes.Combat then
		local root = e.root
		Remotes.Combat:FireClient(player, "journal", kind, n, e.moonlit == true, root and root.Position)
	end
end

-- after a Moonlit beast falls: one server-wide line naming everyone who helped
function Hunts.moonlitFallen(e)
	local names = {}
	for pl in e.hitters do
		if pl.Parent then
			table.insert(names, pl.DisplayName)
		end
	end
	if #names > 0 then
		announce(string.format("%s brought down the Moonlit %s!", table.concat(names, ", "), nameOf(e.kind)), "reward")
	end
end

-- Moonrise: a server-wide event on Moonveil every H.Moonrise.Every seconds (workspace attributes MoonriseAt =
-- when the next one starts, MoonriseUntil = when the current one ends; clients draw the countdown from them)
local MR = H.Moonrise
function Hunts.moonriseActive(): boolean
	return (workspace:GetAttribute("MoonriseUntil") or 0) > os.time()
end

function Hunts.startMoonrise()
	if workspace:GetAttribute("MoonriseAt") then
		return -- already running
	end
	task.spawn(function()
		-- the first one comes a little sooner after the server starts, so early players see one
		local nextAt = os.time() + math.floor(MR.Every * 0.4)
		if game:GetService("RunService"):IsStudio() and workspace:GetAttribute("MoonriseSoon") then
			nextAt = os.time() + 20 -- Studio test switch: the first Moonrise starts 20 seconds in
		end
		workspace:SetAttribute("MoonriseAt", nextAt)
		while true do
			local now = os.time()
			if now >= nextAt then
				local untilAt = now + MR.Length
				workspace:SetAttribute("MoonriseUntil", untilAt)
				nextAt = now + MR.Every
				workspace:SetAttribute("MoonriseAt", nextAt)
				announce("Moonrise! Moonlit beasts roam Moonveil for the next 3 minutes - and every kill drops extra Moon Shards.", "challenge")
				task.wait(MR.Length)
				announce("The moon sets. The next Moonrise comes in " .. math.floor(MR.Every / 60) .. " minutes.", "info")
			elseif nextAt - now == 60 then
				announce("The moon is rising... Moonrise in 1 minute!", "info")
				task.wait(1)
			else
				task.wait(1)
			end
		end
	end)
end

function Hunts.rollMoonlit(kind: string): boolean
	local chance = if Hunts.moonriseActive() then MR.Chance else H.MoonlitChance
	return H.MoonlitKinds[kind] == true and rng:NextNumber() < chance
end

function Hunts.respawnDelay(normal: number): number
	return if Hunts.moonriseActive() then MR.Respawn else normal
end

-- dress a freshly spawned enemy as Moonlit (its health and damage were already raised by the spawner)
function Hunts.dressMoonlit(e, where: string?)
	e.moonlit = true
	local m = e.model
	m:SetAttribute("Moonlit", true)
	m:SetAttribute("Title", "Moonlit " .. nameOf(e.kind))
	local hl = Instance.new("Highlight")
	hl.Name = "MoonlitGlow"
	hl.FillColor = MOON
	hl.FillTransparency = 0.78
	hl.OutlineColor = Color3.fromRGB(230, 244, 255)
	hl.OutlineTransparency = 0.15
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = m
	local root = e.root
	local light = Instance.new("PointLight")
	light.Color = MOON
	light.Range = 16
	light.Brightness = 1.4
	light.Parent = root
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "MoonlitSparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), MOON)
	sparks.LightEmission = 0.8
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	sparks.Lifetime = NumberRange.new(0.8, 1.6)
	sparks.Rate = 10
	sparks.Speed = NumberRange.new(0.6, 2)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, 1.5, 0)
	sparks.Parent = root
	announce(string.format("A Moonlit %s has appeared%s! Defeat it for a Moonlit Petal.", nameOf(e.kind), if where then " " .. where else ""), "challenge")
	local onKill = e.onKill
	e.onKill = function(dead)
		Hunts.moonlitFallen(dead)
		if onKill then
			onKill(dead)
		end
	end
end

return Hunts
