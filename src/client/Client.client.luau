-- Nimbara client: HUD, menus, build mode, fishing minigame, toasts and small world animations.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local Config = require(Nimbara:WaitForChild("Config"))
local Models = require(Nimbara:WaitForChild("Models"))
local Outfit = require(Nimbara:WaitForChild("Outfit"))
local MarketplaceService = game:GetService("MarketplaceService")
local UI = require(script.Parent:WaitForChild("UI"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Remotes = Nimbara:WaitForChild("Remotes")
local Request = Remotes:WaitForChild("Request")
local Inputs = ReplicatedStorage:WaitForChild("Inputs")
local new, C = UI.new, UI.Colors

task.spawn(function()
	for _ = 1, 10 do
		-- no Roblox backpack, and no Roblox health display: the game has its own HP bar, and the
		-- default one tints the screen edge red whenever you take damage
		if
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false)
			and pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false)
		then
			break
		end
		task.wait(0.5)
	end
end)

local state = nil
local function call(action: string, ...)
	local ok, a, b = pcall(Request.InvokeServer, Request, action, ...)
	if not ok then
		return false, "Connection problem"
	end
	return a, b
end

---------------------------------------------------------------------------------------------------
-- Screen + scaling
local gui = new("ScreenGui", { Name = "NimbaraHUD", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local scales = {}
local function scaled(frame)
	table.insert(scales, new("UIScale", { Parent = frame }))
	return frame
end
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	local s = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.6, 1.15) * (player:GetAttribute("SettingUi") or 1) -- (the Settings page's Interface size)
	for _, sc in scales do
		sc.Scale = s
	end
end

---------------------------------------------------------------------------------------------------
-- Toasts
local toastHolder = scaled(new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(460, 300), Parent = gui }, { UI.list(nil, 6, Enum.HorizontalAlignment.Center) }))
toastHolder:FindFirstChildOfClass("UIListLayout").VerticalAlignment = Enum.VerticalAlignment.Top
local toastColors = { info = C.accent, gain = C.good, level = C.gold, challenge = C.gold, reward = C.shard, error = C.bad }
local toastOrder = 0
local toastSounds = { level = "level", challenge = "chime", reward = "sparkle" }
local function toast(text: string, kind: string?)
	toastOrder += 1
	if kind and toastSounds[kind] then
		Sfx.play(toastSounds[kind])
	end
	local t = UI.panel({ Size = UDim2.fromOffset(440, 40), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = toastOrder, BackgroundTransparency = 0.08, Parent = toastHolder })
	new("Frame", { BackgroundColor3 = toastColors[kind or "info"] or C.accent, BorderSizePixel = 0, Size = UDim2.new(0, 5, 1, -12), Position = UDim2.fromOffset(8, 6), Parent = t }, { UI.corner(3) })
	local l = UI.label({ Text = text, TextWrapped = true, Size = UDim2.new(1, -36, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(22, 0), TextSize = 17, Parent = t })
	new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), Parent = l })
	local kids = {}
	for _, c in toastHolder:GetChildren() do
		if c:IsA("Frame") then
			table.insert(kids, c)
		end
	end
	if #kids > 4 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		kids[1]:Destroy()
	end
	task.delay(if kind == "level" or kind == "challenge" then 5 else 3.2, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(l, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			task.wait(0.3)
			t:Destroy()
		end
	end)
end
Remotes.Notify.OnClientEvent:Connect(toast)

---------------------------------------------------------------------------------------------------
-- Stats card (top left)
local statsCard = scaled(UI.panel({ Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(260, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = gui }, nil))
UI.pad(12).Parent = statsCard
UI.list(nil, 8).Parent = statsCard
local currencyRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), Parent = statsCard }, { UI.list(Enum.FillDirection.Horizontal, 8) })
UI.icon("coin", 20).Parent = currencyRow
local coinLabel = UI.label({ Text = "0", FontFace = UI.Bold, TextSize = 22, Size = UDim2.fromOffset(100, 26), Parent = currencyRow })
UI.icon("shard", 24).Parent = currencyRow
local shardLabel = UI.label({ Text = "0", FontFace = UI.Bold, TextSize = 22, TextColor3 = C.shard, Size = UDim2.fromOffset(60, 26), Parent = currencyRow })

local skillRows = {}
for i, skill in Config.Skills do
	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = i, Parent = statsCard })
	UI.label({ Text = skill, FontFace = UI.Bold, TextSize = 15, Size = UDim2.new(0.6, 0, 0, 16), Parent = row })
	local lv = UI.label({ Text = "Lv 1", TextSize = 15, TextColor3 = Config.SkillInfo[skill].color, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0.4, 0, 0, 16), Position = UDim2.fromScale(0.6, 0), Parent = row })
	local bar, fill = UI.bar(Config.SkillInfo[skill].color, { Size = UDim2.new(1, 0, 0, 10), Position = UDim2.fromOffset(0, 21), Parent = row })
	skillRows[skill] = { lv = lv, fill = fill, bar = bar, row = row }
	row.Visible = false -- the card stays small: a skill shows only while it earns XP (or on hover)
end
do -- (a block, so its locals don't count against this script's top-level limit)
-- Show one skill row for a few seconds (when it earns XP), or all of them while the card is hovered
local hoverStats = false
local function peekSkill(skill: string?)
	for name, r in skillRows do
		if hoverStats or name == skill then
			r.row.Visible = true
			if name == skill then
				r.until_ = os.clock() + 4
			end
		end
	end
end
-- sit just under Roblox's chat window (top left) so chat never covers the card; follows it if it moves
local TCS = game:GetService("TextChatService")
local function placeStats()
	local win = TCS:FindFirstChildOfClass("ChatWindowConfiguration")
	local bar = TCS:FindFirstChildOfClass("ChatInputBarConfiguration")
	if not (win and win.Enabled) then
		return -- hidden for a book: keep the card where it is
	end
	local y = win.AbsolutePosition.Y + win.AbsoluteSize.Y
	if bar and bar.Enabled then
		y = math.max(y, bar.AbsolutePosition.Y + bar.AbsoluteSize.Y)
	end
	if win.AbsoluteSize.Y < 1 or win.AbsolutePosition.X > 300 then
		y = 0 -- chat off or moved away
	end
	statsCard.Position = UDim2.fromOffset(14, math.max(14, y + 10))
end
task.spawn(function()
	while statsCard.Parent do
		pcall(placeStats)
		task.wait(1)
	end
end)
local baseOrder = gui.DisplayOrder
statsCard.MouseEnter:Connect(function()
	hoverStats = true
	gui.DisplayOrder = 40 -- the opened card sits over neighbouring buttons (e.g. Blades, order 28) while hovered
	peekSkill(nil)
end)
statsCard.MouseLeave:Connect(function()
	hoverStats = false
	gui.DisplayOrder = baseOrder
end)
task.spawn(function()
	while statsCard.Parent do
		task.wait(0.5)
		local now = os.clock()
		for _, r in skillRows do
			if r.row.Visible and not hoverStats and (r.until_ or 0) < now then
				r.row.Visible = false
			end
		end
	end
end)

local function floatText(parent: GuiObject, text: string, color: Color3)
	local l = UI.label({ Text = text, FontFace = UI.Bold, TextSize = 15, TextColor3 = color, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0, 8), Size = UDim2.fromOffset(120, 18), TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 5, Parent = parent })
	TweenService:Create(l, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { Position = UDim2.new(1, -4, 0, -14), TextTransparency = 1 }):Play()
	task.delay(1.2, function()
		l:Destroy()
	end)
end
Remotes.XP.OnClientEvent:Connect(function(skill, amount)
	local r = skillRows[skill]
	if r then
		peekSkill(skill)
		floatText(r.row, "+" .. amount .. " XP", Config.SkillInfo[skill].color)
	end
end)
end

---------------------------------------------------------------------------------------------------
-- Side buttons (right): now tabs in the Menu book (GameMenu.addTab, near the end of this script)
local GameMenu = require(script.Parent:WaitForChild("GameMenu"))

---------------------------------------------------------------------------------------------------
-- Window (one at a time)
local window = scaled(UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(500, 460), BackgroundTransparency = 0.05, Parent = gui }))
local windowTitle = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 24, Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -80, 0, 30), Parent = window })
local windowSub = UI.label({ Text = "", TextSize = 15, TextColor3 = C.sub, TextWrapped = true, Position = UDim2.fromOffset(18, 42), Size = UDim2.new(1, -36, 0, 36), TextYAlignment = Enum.TextYAlignment.Top, Parent = window })
local content = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(12, 84), Size = UDim2.new(1, -24, 1, -96), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 5, ScrollBarImageColor3 = C.sub, Parent = window }, { UI.list(nil, 8), UI.pad(4) })
local currentMenu, currentArg = nil, nil
local menus = {}

local function closeWindow()
	window.Visible = false
	currentMenu = nil
end
UI.button("X", C.panel2, closeWindow, { Size = UDim2.fromOffset(34, 34), Position = UDim2.new(1, -46, 0, 12), TextColor3 = C.text, Parent = window })

local function renderWindow()
	if not currentMenu or not state then
		return
	end
	local y = content.CanvasPosition.Y
	for _, c in content:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	menus[currentMenu](currentArg)
	content.CanvasPosition = Vector2.new(0, y)
end

local function openWindow(name: string, arg)
	if currentMenu == name and currentArg == arg and window.Visible then
		closeWindow()
		return
	end
	currentMenu, currentArg = name, arg
	window.Visible = true
	content.CanvasPosition = Vector2.zero
	renderWindow()
end
Remotes.OpenMenu.OnClientEvent:Connect(openWindow)

local function row(height: number?)
	local r = new("Frame", { BackgroundColor3 = C.panel2, BackgroundTransparency = 0.2, Size = UDim2.new(1, -8, 0, height or 56), Parent = content }, { UI.corner(10) })
	return r
end
local function rowText(r, title: string, sub: string, color: Color3?)
	UI.label({ Text = title, FontFace = UI.Bold, TextSize = 17, TextColor3 = color or C.text, Position = UDim2.fromOffset(12, 7), Size = UDim2.new(0.6, 0, 0, 20), Parent = r })
	UI.label({ Text = sub, TextSize = 14, TextColor3 = C.sub, TextWrapped = true, Position = UDim2.fromOffset(12, 27), Size = UDim2.new(0.62, 0, 0, 24), TextYAlignment = Enum.TextYAlignment.Top, Parent = r })
end
local function rowButtons(r, buttons)
	local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(262, 34), Parent = r }, { UI.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right) })
	for i, b in buttons do
		local btn = UI.button(b[1], b[3] or C.accent, b[2], { Size = UDim2.fromOffset(b[4] or 84, 32), LayoutOrder = i, TextSize = 15, Parent = holder })
		if b[5] == false then
			btn.BackgroundColor3 = Color3.fromRGB(70, 78, 92)
			btn.TextColor3 = C.sub
			btn.AutoButtonColor = false
		end
	end
end
local function note(text: string)
	UI.label({ Text = text, TextSize = 15, TextColor3 = C.sub, TextWrapped = true, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = content })
end
local function costText(cost): string
	local parts = {}
	for item, n in cost do
		table.insert(parts, n .. " " .. (Config.Items[item] and Config.Items[item].name or item))
	end
	return table.concat(parts, ", ")
end
local function act(action: string, ...)
	local args = table.pack(...)
	return function()
		task.spawn(function()
			local ok, err = call(action, table.unpack(args, 1, args.n))
			if not ok and err then
				toast(err, "error")
			end
		end)
	end
end

GameMenu.init({
	gui = gui, scaled = scaled, window = window, openWindow = openWindow, closeWindow = closeWindow, renderWindow = renderWindow,
	menus = menus, windowTitle = windowTitle, windowSub = windowSub, row = row, rowText = rowText, rowButtons = rowButtons,
	UI = UI, C = C, call = call, Sfx = Sfx, CombatFx = require(script.Parent.CombatFx), AbilityFx = require(script.Parent.AbilityFx),
	setUiScale = function(k)
		player:SetAttribute("SettingUi", k)
		rescale()
	end,
})

menus.Market = function()
	windowTitle.Text = "Market"
	windowSub.Text = "Sell what you gather and grow, and buy a bigger bag."
	local bagTier = state.bag or 1
	local nextBag = Config.Bag[bagTier + 1]
	local br = row(66)
	if nextBag then
		local parts = { UI.formatNumber(nextBag.coins) .. " coins" }
		local okMats = state.coins >= nextBag.coins
		for item, n in nextBag.cost do
			table.insert(parts, n .. " " .. Config.Items[item].name)
			if (state.inv[item] or 0) < n then
				okMats = false
			end
		end
		rowText(br, string.format("Bag  %d / %d", Config.bagUsed(state.inv), Config.Bag[bagTier].size), string.format("Upgrade to %d: %s", nextBag.size, table.concat(parts, ", ")), C.gold)
		rowButtons(br, { { "Upgrade", act("UpgradeBag"), C.gold, 90, okMats } })
	else
		rowText(br, string.format("Bag  %d / %d", Config.bagUsed(state.inv), Config.Bag[bagTier].size), "Your bag is fully upgraded.", C.gold)
	end
	local any, total = false, 0
	local demand = Config.demand()
	local wanted = {}
	for id in demand do
		table.insert(wanted, Config.Items[id].name)
	end
	table.sort(wanted)
	local dr = row(46)
	rowText(dr, "In demand today: " .. table.concat(wanted, " and "), "These sell for double until the day turns over.", C.gold)
	for _, id in Config.ItemOrder do
		local n = state.inv[id] or 0
		if n > 0 and Config.Items[id].sell > 0 then
			any = true
			local def = Config.Items[id]
			local price = Config.sellPrice(id)
			total += n * price
			local r = row()
			rowText(r, string.format("%s  x%d", def.name, n), if price > def.sell then string.format("%d coins each  -  in demand, double!", price) else string.format("%d coins each", price), if price > def.sell then C.gold else def.color)
			rowButtons(r, { { "Sell 1", act("Sell", id, 1), C.panel2 }, { "Sell all", act("Sell", id, "all"), C.gold } })
		end
	end
	if not any then
		note("Your bag is empty. Mine rocks, chop trees, fish off the dock or harvest crops first.")
	else
		note(string.format("Everything is worth %s coins.", UI.formatNumber(total)))
	end
end

menus.Seeds = function(plotIdx)
	windowTitle.Text = "Plant Seeds"
	windowSub.Text = "Crops keep growing while you are away (counted for up to 2 hours)."
	note(string.format("Water growing crops to skip part of their growth. Compost (%d in your bag, craft it at the workbench) is worked in when you plant: +1 yield and a better chance of a Giant crop. Care raises the chance of Silver and Golden harvests.", state.inv.Compost or 0))
	local wr = row(46)
	wr.BackgroundTransparency = 1
	rowButtons(wr, { { "Water all", function()
		closeWindow()
		act("WaterAll")()
	end, C.accent, 110 } })
	local lvl = state.skills.Farming.level
	for _, id in Config.CropOrder do
		local def = Config.Crops[id]
		local item = Config.Items[id]
		local locked = lvl < def.level
		local r = row(62)
		local price = Config.sellPrice(id)
		rowText(r, if price > item.sell then id .. "  (in demand today!)" else id, if locked then "Unlocks at Farming " .. def.level else string.format("%s  -  %d-%d %s  -  sells %d each", UI.fmtTime(def.grow), def.yield[1], def.yield[2], id, price), if locked then C.sub elseif price > item.sell then C.gold else item.color)
		rowButtons(r, {
			{ string.format("Plant %dc", def.seedCost), function()
				closeWindow()
				act("Plant", plotIdx, id)()
			end, C.good, 96, not locked },
			{ "Plant all", function()
				closeWindow()
				act("PlantAll", id)()
			end, C.panel2, 84, not locked },
		})
	end
end

menus.Pen = function()
	windowTitle.Text = "Creature Pen"
	local lvl = state.skills.Farming.level
	local max = Config.maxCreatures(lvl)
	windowSub.Text = string.format("Creatures make goods over time, even offline (stores up to 2 hours). Pen: %d / %d", state.creatures, max)
	for _, id in Config.CreatureOrder do
		local def = Config.Creatures[id]
		local locked = lvl < def.level
		local r = row(62)
		rowText(r, id, if locked then "Unlocks at Farming " .. def.level else def.desc, if locked then C.sub else C.text)
		rowButtons(r, { { "Adopt " .. def.cost .. "c", act("Adopt", id), C.good, 110, not locked and state.creatures < max and state.coins >= def.cost } })
	end
	note("Pen space grows by 1 every 5 Farming levels (up to 8).")
end

menus.Heart = function()
	windowTitle.Text = "Island Heart"
	local tier = Config.Tiers[state.tier]
	windowSub.Text = string.format("Tier %d  -  radius %d  -  %d farm plots  -  build pieces %d / %d", state.tier, tier.radius, tier.plots, state.blockCount, tier.maxBuild)
	local nxt = Config.Tiers[state.tier + 1]
	if not nxt then
		note("Your island is fully grown. More regions open in later updates.")
		return
	end
	local function req(label: string, ok: boolean)
		local r = row(40)
		UI.label({ Text = (if ok then "[done]  " else "[  ]  ") .. label, TextSize = 16, TextColor3 = if ok then C.good else C.text, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -24, 1, 0), Parent = r })
	end
	note(string.format("Next: Tier %d - radius %d, %d farm plots, %d trees, %d rocks, %d build pieces.", state.tier + 1, nxt.radius, nxt.plots, nxt.trees, nxt.rocks, nxt.maxBuild))
	req(string.format("Building level %d  (you: %d)", nxt.level, state.skills.Building.level), state.skills.Building.level >= nxt.level)
	req(string.format("%d Sky Shards  (you: %d)", nxt.shards, state.shards), state.shards >= nxt.shards)
	req(string.format("%s coins  (you: %s)", UI.formatNumber(nxt.coins), UI.formatNumber(state.coins)), state.coins >= nxt.coins)
	local r = row(50)
	r.BackgroundTransparency = 1
	UI.button("Expand Island", C.shard, act("Expand"), { Size = UDim2.fromOffset(200, 40), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = r })
	note("Sky Shards come from daily challenges, every 5th skill level, and rare finds while mining and fishing.")
end

menus.Daily = function()
	windowTitle.Text = "Daily Challenges"
	local nextReset = (state.daily.day + 1) * 86400 - os.time()
	windowSub.Text = "New challenges in " .. UI.fmtTime(nextReset) .. ". Finish all three for +" .. Config.ChallengeAllBonusShards .. " bonus shards."
	for i, c in state.daily.list do
		local def
		for _, d in Config.ChallengePool do
			if d.id == c.id then
				def = d
			end
		end
		if def then
			local r = row(70)
			local done = c.progress >= def.goal
			rowText(r, string.format(def.text, def.goal), string.format("Reward: %d coins + %d shard", def.coins, def.shards), if c.claimed then C.sub else C.text)
			local _, fill = UI.bar(C.gold, { Size = UDim2.new(0.6, 0, 0, 8), Position = UDim2.fromOffset(12, 54), Parent = r })
			fill.Size = UDim2.fromScale(c.progress / def.goal, 1)
			if c.claimed then
				rowButtons(r, { { "Claimed", nil, C.panel2, 90, false } })
			else
				rowButtons(r, { { if done then "Claim" else string.format("%d/%d", c.progress, def.goal), act("Claim", i), C.gold, 90, done } })
			end
		end
	end
end

menus.Islands = function()
	local mode = workspace:GetAttribute("ServerMode")
	local hostId = workspace:GetAttribute("IslandOwner")
	windowTitle.Text = "Sky Gate"
	windowSub.Text = if mode == "hub"
		then "Fly home to your private island, or join a friend's."
		elseif mode == "island" and hostId ~= player.UserId then "You're visiting a friend's private island."
		elseif mode == "island" then "Your private island. Invite friends over, or fly to the Sky Plaza."
		else "Fly home, visit an island in this server, or head to the Sky Plaza."
	local onOwn = mode == "island" and hostId == player.UserId
	local r = row(50)
	r.BackgroundTransparency = 1
	local function invite()
		local SocialService = game:GetService("SocialService")
		local okCan, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
		if not okCan or not can then
			toast("Invites aren't available on this account right now.", "error")
			return
		end
		local opts = Instance.new("ExperienceInviteOptions")
		opts.PromptMessage = if mode == "island" then "Come visit my sky island!" else "Come meet me in the Sky Plaza!"
		if mode == "island" and hostId then
			opts.LaunchData = tostring(hostId) -- arrivals are sent on from the plaza to this island
		end
		pcall(SocialService.PromptGameInvite, SocialService, player, opts)
	end
	local travelButtons = {}
	if not onOwn then
		table.insert(travelButtons, { "Go Home", act("Home"), C.good, 66 })
	end
	if mode ~= "hub" then
		table.insert(travelButtons, { "Sky Plaza", act("Plaza"), C.panel2, 72 })
	end
	table.insert(travelButtons, { "Invite", invite, C.gold, 62 })
	rowButtons(r, travelButtons)
	-- adventures leave from your island's Sky Gate (island servers); the plaza is peaceful
	if mode == "hub" then
		note("The Sky Plaza is peaceful. Adventures - the Thornwild, the Sky Arena and the Gale Spire raid - start from the Sky Gate on your island.")
	else
		UI.label({ Text = "Adventures", FontFace = UI.Bold, TextSize = 18, Size = UDim2.new(1, -8, 0, 26), Parent = content })
		for _, dest in {
			{ "Wilds", "The Thornwild", "Explore: wayshrines, foraging, Bramblehogs and the Cache Warden guarding today's cache", Color3.fromRGB(110, 190, 120) },
			{ "Arena", "Sky Arena", "Co-op wave trials - every cleared wave pays everyone in the ring", Color3.fromRGB(230, 150, 90) },
			{ "Moonveil", "Moonveil Sanctuary", "Blossom valley, Moonlake and the crystal grotto", Color3.fromRGB(245, 174, 211) },
			{ "Raid", "Gale Spire", "Mistlings and Stormhorns, and the weekly Gale Warden raid at the Storm Altar", Color3.fromRGB(150, 130, 240) },
		} do
			if dest[1] == "Moonveil" and not workspace:GetAttribute("MoonveilOpen") then
				continue -- only where the island is installed and running
			end
			local rr = row()
			rowText(rr, dest[2], dest[3], dest[4])
			rowButtons(rr, { { "Go", function()
				closeWindow()
				act("Travel", dest[1])()
			end, dest[4] } })
		end
	end
	local loading = UI.label({ Text = "Looking for islands...", TextColor3 = C.sub, Size = UDim2.new(1, 0, 0, 24), Parent = content })
	task.spawn(function()
		local ok, list = call("Islands")
		if not loading.Parent then
			return
		end
		loading:Destroy()
		if not ok then
			return
		end
		local others = 0
		for _, info in list do
			if not info.self then
				others += 1
				local rr = row()
				local where = if info.friend then "Friend  -  island open now" elseif mode == "island" then "Here on this island" else "In this server"
				rowText(rr, info.name .. "'s Island", string.format("Tier %d  -  %d build pieces  -  %s", info.tier, info.pieces, where))
				if info.friend then
					rowButtons(rr, { { "Join", act("Visit", info.userId), C.accent } })
				elseif mode == "combined" then
					rowButtons(rr, { { "Visit", act("Visit", info.userId), C.accent } })
				end
			end
		end
		if others == 0 then
			note("No friends' islands are open right now. Invite friends to visit yours - islands are private to you and your friends.")
		end
	end)
end

-- Field Journal: every creature met and material gathered. A creature is recorded at your first blow
-- (or, for Moonveil's friendly residents, when you come close); a material when it first enters your
-- bag. Materials list what they're used for.
menus.Journal = function(page)
	-- (kept inside the function: Client is at the 200 top-level locals limit)
	local JOURNAL_MOBS = { "Petalwolf", "Rootwarden", "CamelliaMantis", "Tidepin", "Shardbat", "BlushFox", "Gardenback", "Mistling", "Stormhorn", "Bramblehog", "Boss" }
	local JOURNAL_ITEMS = { "Wood", "Stone", "Ore", "Mistfin", "Glowgill", "Stormray", "Skywheat", "Cloudberry", "Sunroot", "Starmelon", "Egg", "Wool", "Thornberry", "Wildroot", "Thornhide", "MistEssence", "WardenCore" }
	local JOURNAL_HINTS = {
		Petalwolf = "Moonveil - the bend beyond the flowers. Hunts in threes.",
		Rootwarden = "Moonveil - the descent to the lagoon.",
		CamelliaMantis = "Moonveil - the west shore.",
		Tidepin = "Moonveil - deep in the grotto.",
		Shardbat = "Moonveil - under the crystal arches.",
		BlushFox = "Friendly - look in the tall grass near the landing.",
		Gardenback = "Friendly - watch for the flowering shell near the lagoon.",
		Mistling = "Gale Spire - watch for its dash.",
		Stormhorn = "Gale Spire - move clear of the stomp.",
		Bramblehog = "Thornwild - step out of its charge.",
		Boss = "Gale Spire - the Storm Altar.",
	}
	local JOURNAL_NAMES = { CamelliaMantis = "Camellia Mantis", BlushFox = "Blush Fox", Boss = "Gale Warden" }
	local bestiary = page ~= "Resources"
	local seen = state.fieldJournal or {}
	local found, count = 0, 0
	require(script.Parent.LivingJournal).progress(row, seen, if bestiary then JOURNAL_MOBS else JOURNAL_ITEMS, state.inv, bestiary)
	windowTitle.Text = "Field Journal"
	local tabs = row(54)
	rowText(tabs, if bestiary then "Creatures" else "Materials", "")
	rowButtons(tabs, {
		{ if bestiary then "Materials" else "Creatures", function()
			openWindow("Journal", if bestiary then "Resources" else "Mobs")
		end, C.accent, 100 },
		{ "Bag", function()
			openWindow("Bag")
		end, C.panel2 },
	})
	for _, id in (if bestiary then JOURNAL_MOBS else JOURNAL_ITEMS) do
		local def = Config.Items[id]
		if not bestiary and not def then
			continue
		end
		count += 1
		local discovered = seen[(if bestiary then "mob:" else "item:") .. id] or (not bestiary and (state.inv[id] or 0) > 0)
		if not discovered then
			rowText(row(58), "Undiscovered", if bestiary then "Land a blow on it, or get close to a friendly one." else "Collect this material to identify it.", C.sub)
		elseif bestiary then
			found += 1
			require(script.Parent.LivingJournal).card(row, id, JOURNAL_NAMES[id] or id, JOURNAL_HINTS[id] or "", count)
			-- the hunt: kills so far, the next title and a bar toward it (server Hunts)
			local HC = Config.Hunts
			if HC.Names[id] then
				local kills = (state.hunts or {})[id] or 0
				local lit = (state.hunts or {})["moonlit:" .. id] or 0
				local nextAt, rank = nil, 0
				for i, m in HC.Milestones do
					if kills >= m then
						rank = i
					elseif not nextAt then
						nextAt = i
					end
				end
				local line = string.format("Defeated %d", kills)
				if rank > 0 then
					line ..= "  -  " .. HC.Names[id] .. " " .. HC.Ranks[rank]
				end
				if lit > 0 then
					line ..= string.format("  -  %d Moonlit", lit)
				end
				local hr = row(46)
				local sub = if nextAt then string.format("Next: %s %s at %d", HC.Names[id], HC.Ranks[nextAt], HC.Milestones[nextAt]) else "Every title earned!"
				rowText(hr, line, sub, if lit > 0 then Color3.fromRGB(200, 230, 255) else Color3.fromRGB(255, 222, 140))
				if nextAt then
					local prev = if nextAt > 1 then HC.Milestones[nextAt - 1] else 0
					local frac = math.clamp((kills - prev) / (HC.Milestones[nextAt] - prev), 0, 1)
					UI.new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0.34, 0, 0, 6), Position = UDim2.new(0.62, 0, 0.5, -3), BackgroundColor3 = Color3.fromRGB(59, 65, 88), Parent = hr })
					UI.new("Frame", { BorderSizePixel = 0, Size = UDim2.new(0.34 * frac, 0, 0, 6), Position = UDim2.new(0.62, 0, 0.5, -3), BackgroundColor3 = Color3.fromRGB(255, 200, 110), Parent = hr })
				end
			end
		else
			found += 1
			local uses = {}
			for _, recipe in Config.Recipes do
				if recipe.cost and recipe.cost[id] and Config.Items[recipe.out] then
					table.insert(uses, Config.Items[recipe.out].name)
				end
			end
			local purpose = if #uses > 0 then "Used in " .. table.concat(uses, ", ") elseif (def.sell or 0) > 0 then "Merchant value - " .. def.sell .. " coins" else "Collected on your travels"
			local card = row(64 + math.ceil(#purpose / 44) * 17)
			rowText(card, def.name .. "  x" .. tostring(state.inv[id] or 0), "", def.color)
			UI.label({ Text = purpose, TextColor3 = C.sub, TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -24, 1, -32), Position = UDim2.fromOffset(12, 30), Parent = card })
		end
	end
	windowSub.Text = string.format("%d / %d discovered   -   %s", found, count, if bestiary then "first encounters" else "materials and their uses")
end

menus.Bag = function()
	windowTitle.Text = "Bag"
	windowSub.Text = string.format("%d of %d slots used", Config.bagUsed(state.inv), Config.Bag[state.bag or 1].size)
	-- tools in use
	local tr = row(56)
	local names = {}
	for _, slot in { "rod" } do
		local id = state.gear and state.gear[slot]
		if not id or id == "" or (state.inv[id] or 0) <= 0 then
			id = Config.ToolSlots[slot]
		end
		table.insert(names, string.format("%s (power %d)", Config.Items[id].name, Config.Items[id].power))
	end
	rowText(tr, "Tools", table.concat(names, "  -  "), C.accent)
	local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = content }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(108, 74), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local any = false
	for i, id in Config.ItemOrder do
		local n = state.inv[id] or 0
		if n > 0 then
			any = true
			local def = Config.Items[id]
			local card = new("Frame", { BackgroundColor3 = C.panel2, BackgroundTransparency = 0.15, LayoutOrder = i, Parent = grid }, { UI.corner(10) })
			new("Frame", { BackgroundColor3 = def.color, Size = UDim2.new(1, -16, 0, 4), Position = UDim2.fromOffset(8, 6), BorderSizePixel = 0, Parent = card }, { UI.corner(2) })
			UI.label({ Text = def.name, TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -8, 0, 32), Position = UDim2.fromOffset(4, 12), Parent = card })
			UI.label({ Text = "x" .. n, FontFace = UI.Bold, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 46), Parent = card })
		end
	end
	if not any then
		note("Empty. Everything you gather, grow and catch lands here.")
	end
	-- gear and food
	local gearAny = false
	for _, id in Config.ItemOrder do
		local def = Config.Items[id]
		local n = state.inv[id] or 0
		if n > 0 and (def.weapon or def.armor or def.heal or def.tool) then
			if not gearAny then
				gearAny = true
				UI.label({ Text = "Tools, Gear & Food", FontFace = UI.Bold, TextSize = 18, Size = UDim2.new(1, -8, 0, 26), Parent = content })
			end
			local r = row()
			local equipped = state.gear and (state.gear.weapon == id or state.gear.armor == id or (def.tool and state.gear[def.tool] == id))
			local info = if def.weapon then string.format("%d damage per hit", def.weapon) elseif def.armor then string.format("+%d max health", def.armor) elseif def.tool then string.format("power %d, tier %d", def.power, def.tier) else string.format("Restores %d health", def.heal)
			rowText(r, string.format("%s  x%d", def.name, n), info .. (if equipped then "  -  equipped" else ""), if equipped then C.good else def.color)
			if def.heal then
				rowButtons(r, { { "Eat", act("Eat", id), C.good } })
			else
				rowButtons(r, { { if equipped then "Unequip" else "Equip", act("Equip", id), if equipped then C.panel2 else C.accent } })
			end
		end
	end
end

-- Skills: every skill's level, progress, perks and what it unlocks next, plus lifetime stats.
local function skillUnlocks(skill: string)
	local list = {}
	local function add(level: number, name: string)
		table.insert(list, { level = level, name = name })
	end
	local function itemName(id: string): string
		return if Config.Items[id] then Config.Items[id].name else id
	end
	if skill == "Building" then
		for _, b in Config.Build do
			add(b.level, b.name)
		end
		for i, t in Config.Tiers do
			if t.level then
				add(t.level, "Island tier " .. i)
			end
		end
	elseif skill == "Gathering" then
		for _, c in Config.Fishing.catches do
			add(c.level, itemName(c.id))
		end
	elseif skill == "Farming" then
		for _, id in Config.CropOrder do
			add(Config.Crops[id].level, itemName(id) .. " seeds")
		end
		for _, id in Config.CreatureOrder do
			add(Config.Creatures[id].level, id)
		end
		for lv = 5, 30, 5 do
			add(lv, "Creature slot " .. Config.maxCreatures(lv))
		end
	elseif skill == "Crafting" then
		for _, r in Config.Recipes do
			add(r.level, itemName(r.out))
		end
	elseif skill == "Combat" then
		for _, a in Config.Abilities do
			add(a.level, a.name)
		end
	elseif skill == "Exploring" then
		for lv = 5, 25, 5 do
			add(lv, string.format("%d%% double forage", math.floor(Config.Wilds.DoublePerLevel * lv * 100 + 0.5)))
		end
	end
	table.sort(list, function(a, b)
		return a.level < b.level
	end)
	return list
end
local function skillPerk(skill: string, lv: number): string
	if skill == "Building" then
		return string.format("Island tier %d of %d", state.tier or 1, #Config.Tiers)
	elseif skill == "Gathering" then
		local f = Config.Fishing
		return string.format("Catch window %.1fs  -  rarer fish bite more often", math.min(f.maxWindow, f.baseWindow + f.windowPerLevel * lv))
	elseif skill == "Farming" then
		local F = Config.Farm
		return string.format("Silver %d%%  -  gold %.1f%%  -  %d creature slots", math.floor((F.SilverChance + F.PerLevel * lv) * 100 + 0.5), (F.GoldChance + F.PerLevel * lv) * 100, Config.maxCreatures(lv))
	elseif skill == "Crafting" then
		local known = 0
		for _, r in Config.Recipes do
			if r.level <= lv then
				known += 1
			end
		end
		return string.format("%d of %d recipes known", known, #Config.Recipes)
	elseif skill == "Exploring" then
		local W = Config.Wilds
		return string.format("%d%% double forage  -  wayshrines found: %d", math.floor(W.DoublePerLevel * lv * 100 + 0.5), state.shrines or 0)
	else
		local CCfg = Config.Combat
		return string.format("+%d%% damage  -  %d max health", math.floor(CCfg.DamagePerLevel * (lv - 1) * 100 + 0.5), CCfg.BaseHealth + CCfg.HealthPerLevel * (lv - 1))
	end
end
menus.Skills = function()
	windowTitle.Text = "Skills & Stats"
	local total = 0
	for _, sk in Config.Skills do
		total += state.skills[sk].level
	end
	windowSub.Text = string.format("Total level %d. Each skill levels on its own; every 5 levels earns a Sky Shard.", total)
	for _, sk in Config.Skills do
		local info = Config.SkillInfo[sk]
		local sd = state.skills[sk]
		local need = Config.xpToNext(sd.level)
		local r = row(96)
		UI.label({ Text = sk, FontFace = UI.Bold, TextSize = 18, TextColor3 = info.color, Position = UDim2.fromOffset(12, 7), Size = UDim2.new(0.5, 0, 0, 20), Parent = r })
		UI.label({ Text = "Lv " .. sd.level, FontFace = UI.Bold, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.new(0.5, 0, 0, 7), Size = UDim2.new(0.5, -14, 0, 20), Parent = r })
		local _, fill = UI.bar(info.color, { Size = UDim2.new(1, -24, 0, 8), Position = UDim2.fromOffset(12, 31), Parent = r })
		fill.Size = UDim2.fromScale(math.clamp(sd.xp / need, 0, 1), 1)
		UI.label({ Text = string.format("%d / %d XP  -  %s", sd.xp, need, skillPerk(sk, sd.level)), TextSize = 13, TextColor3 = C.sub, Position = UDim2.fromOffset(12, 43), Size = UDim2.new(1, -24, 0, 16), Parent = r })
		local nextOnes = {}
		for _, u in skillUnlocks(sk) do
			if u.level > sd.level and #nextOnes < 3 then
				table.insert(nextOnes, string.format("%s (Lv %d)", u.name, u.level))
			end
		end
		UI.label({
			Text = if #nextOnes > 0 then "Next: " .. table.concat(nextOnes, ", ") else info.desc,
			TextSize = 14,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(12, 62),
			Size = UDim2.new(1, -24, 0, 30),
			Parent = r,
		})
	end
	UI.label({ Text = "Lifetime", FontFace = UI.Bold, TextSize = 18, Size = UDim2.new(1, -8, 0, 26), Parent = content })
	local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = content }, {
		new("UIGridLayout", { CellSize = UDim2.fromOffset(108, 62), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local st = state.stats or {}
	local cards = {
		{ "Rocks mined", st.mined }, { "Trees chopped", st.chopped }, { "Fish caught", st.fished },
		{ "Harvests", st.harvested }, { "Pieces built", st.placed }, { "Items crafted", st.crafted },
		{ "Monsters beaten", st.defeated }, { "Raids won", st.raids }, { "Islands visited", st.visits },
		{ "Wild finds", st.foraged }, { "Caches dug", st.caches }, { "Wayshrines", state.shrines },
	}
	for i, c in cards do
		local card = new("Frame", { BackgroundColor3 = C.panel2, BackgroundTransparency = 0.15, LayoutOrder = i, Parent = grid }, { UI.corner(10) })
		UI.label({ Text = tostring(c[2] or 0), FontFace = UI.Bold, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 8), Parent = card })
		UI.label({ Text = c[1], TextSize = 13, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 36), Parent = card })
	end
	-- Secrets: found ones show what they gave; hidden ones show only a hint
	local found = state.secrets or {}
	local n = 0
	for _, sdef in Config.Secrets do
		if found[sdef.id] then
			n += 1
		end
	end
	UI.label({ Text = string.format("Secrets  %d / %d", n, #Config.Secrets), FontFace = UI.Bold, TextSize = 18, Size = UDim2.new(1, -8, 0, 26), Parent = content })
	for _, sdef in Config.Secrets do
		local got = found[sdef.id] == true
		local r = row(58)
		UI.label({ Text = if got then sdef.name else "???", FontFace = UI.Bold, TextSize = 16, TextColor3 = if got then C.gold else C.sub, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 20), Parent = r })
		UI.label({ Text = if got then sdef.reward else "Hint: " .. sdef.hint, TextSize = 13, TextWrapped = true, TextColor3 = if got then C.text else C.sub, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(12, 27), Size = UDim2.new(1, -24, 0, 28), Parent = r })
	end
end

-- Traders' Row --------------------------------------------------------------------------------
-- Stalls publish their owner and lots as attributes on the stall model; menus read them live.
-- (a block of its own: the main chunk is near Luau's 200-local limit)
do
	local function stallInfo(i: number)
		local plaza = workspace:FindFirstChild("Plaza")
		local m = plaza and plaza:FindFirstChild("TraderStall" .. tostring(i))
		if not m then
			return nil
		end
		local ok, list = pcall(function()
			return game:GetService("HttpService"):JSONDecode(m:GetAttribute("Listings") or "[]")
		end)
		return { model = m, ownerId = m:GetAttribute("OwnerId") or 0, owner = m:GetAttribute("OwnerName") or "", lots = if ok then list else {} }
	end
	local stallDraft: { item: string?, n: number, price: number } = { item = nil, n = 1, price = 1 }
	local watchedStalls = {}
	local function watchStall(info)
		if info and not watchedStalls[info.model] then
			watchedStalls[info.model] = true
			info.model.AttributeChanged:Connect(function()
				if window.Visible and (currentMenu == "Stall" or currentMenu == "MyStall" or currentMenu == "TradeStall") then
					renderWindow()
				end
			end)
		end
	end

	menus.Stall = function(i)
		local info = stallInfo(i)
		watchStall(info)
		if not info or info.ownerId == 0 then
			windowTitle.Text = "Trading Stall"
			windowSub.Text = "This stall has closed."
			return
		end
		windowTitle.Text = info.owner .. "'s Stall"
		windowSub.Text = string.format("Buy a whole lot for coins. You have %s coins.", UI.formatNumber(state.coins))
		if #info.lots == 0 then
			note(info.owner .. " hasn't put anything on the counter yet.")
		end
		for _, lot in info.lots do
			local item, n, price = lot[1], lot[2], lot[3]
			local def = Config.Items[item]
			if def then
				local total = n * price
				local market = Config.sellPrice(item)
				local r = row(58)
				rowText(r, string.format("%s  x%d", def.name, n), string.format("%s coins  (%s each, market pays %d)", UI.formatNumber(total), UI.formatNumber(price), market), def.color)
				rowButtons(r, { { "Buy", act("StallBuy", i, item, n, price), C.gold, 84, state.coins >= total } })
			end
		end
		note("Traders set their own prices. Goods go straight into your bag.")
	end

	menus.MyStall = function(i)
		local info = stallInfo(i)
		watchStall(info)
		windowTitle.Text = "Your Stall"
		windowSub.Text = string.format("Up to %d lots on the counter. Everyone in the plaza can buy them while you're here.", Config.Stalls.MaxListings)
		if not info or info.ownerId ~= player.UserId then
			note("This stall isn't yours any more.")
			return
		end
		local listed = {}
		for _, lot in info.lots do
			local item, n, price = lot[1], lot[2], lot[3]
			local def = Config.Items[item]
			if def then
				listed[item] = true
				local r = row(58)
				rowText(r, string.format("%s  x%d  -  on sale", def.name, n), string.format("%s coins for the lot (%s each)", UI.formatNumber(n * price), UI.formatNumber(price)), def.color)
				rowButtons(r, { { "Take down", act("StallUnlist", item), C.panel2, 100 } })
			end
		end
		local d = stallDraft
		if d.item and (state.inv[d.item] or 0) > 0 then
			-- the lot being set up: amount and price steppers, then onto the counter
			local def = Config.Items[d.item]
			local have = state.inv[d.item] or 0
			d.n = math.clamp(d.n, 1, math.min(have, Config.Stalls.MaxLot))
			d.price = math.clamp(d.price, 1, Config.Stalls.MaxPrice)
			local function step(field: string, by: number, mult: boolean?)
				return function()
					if mult then
						d[field] = math.max(1, math.floor(d[field] * by + (if by > 1 then 1 else 0)))
					else
						d[field] += by
					end
					renderWindow()
				end
			end
			local hr = row(46)
			rowText(hr, "New lot: " .. def.name, string.format("You have %d. The market pays %d each today.", have, Config.sellPrice(d.item)), def.color)
			local ar = row(52)
			rowText(ar, "Amount  " .. d.n, "")
			rowButtons(ar, { { "-10", step("n", -10), C.panel2, 52 }, { "-1", step("n", -1), C.panel2, 44 }, { "+1", step("n", 1), C.panel2, 44 }, { "+10", step("n", 10), C.panel2, 52 }, { "All", function()
				d.n = have
				renderWindow()
			end, C.panel2, 46 } })
			local pr = row(52)
			rowText(pr, string.format("Price  %s each", UI.formatNumber(d.price)), string.format("Lot total: %s coins", UI.formatNumber(d.n * d.price)))
			rowButtons(pr, { { "-10%", step("price", 0.9, true), C.panel2, 56 }, { "-1", step("price", -1), C.panel2, 44 }, { "+1", step("price", 1), C.panel2, 44 }, { "+10%", step("price", 1.1, true), C.panel2, 56 } })
			local lr = row(46)
			lr.BackgroundTransparency = 1
			rowButtons(lr, { { "Cancel", function()
				d.item = nil
				renderWindow()
			end, C.panel2, 90 }, { if listed[d.item] then "Update lot" else "Put on counter", function()
				local item, n, price = d.item, d.n, d.price
				d.item = nil
				act("StallList", item, n, price)()
			end, C.good, 140, #info.lots < Config.Stalls.MaxListings or listed[d.item] } })
		else
			d.item = nil
			note("Pick something from your bag to sell:")
			for _, id in Config.ItemOrder do
				local n = state.inv[id] or 0
				local def = Config.Items[id]
				if n > 0 and def.sell > 0 then
					local r = row(50)
					rowText(r, string.format("%s  x%d", def.name, n), string.format("market pays %d each", Config.sellPrice(id)), def.color)
					rowButtons(r, { { if listed[id] then "Change" else "Sell here", function()
						d.item = id
						-- start from a fair asking price: a bit above what the market pays
						d.price = math.max(1, math.ceil(Config.sellPrice(id) * 1.25))
						d.n = math.min(n, 10)
						renderWindow()
					end, C.accent, 100, #info.lots < Config.Stalls.MaxListings or listed[id] } })
				end
			end
		end
		local cr = row(46)
		cr.BackgroundTransparency = 1
		rowButtons(cr, { { "Close stall", function()
			closeWindow()
			act("StallClose")()
		end, C.bad or C.panel2, 120 } })
	end

	-- a free stall: one button to make it yours
	menus.FreeStall = function(i)
		windowTitle.Text = "Free Stall"
		windowSub.Text = "Claim this stall to sell your goods to everyone in the plaza, at your own prices."
		local mine = false
		for k = 1, Config.Stalls.Count do
			local other = stallInfo(k)
			if other and other.ownerId == player.UserId then
				mine = true
			end
		end
		local r = row(58)
		if mine then
			rowText(r, "You already run a stall", "Close your own stall first to move here.", C.sub)
		else
			rowText(r, "Open this stall", "It stays yours until you close it or leave the server.", C.gold)
			rowButtons(r, { { "Claim", act("StallClaim", i), C.good, 100 } })
		end
		note("Step off the mat to close this menu.")
	end

	-- the walk-in menu: whichever view fits who runs the stall right now (it switches live when
	-- someone claims or closes the stall while you stand there)
	menus.TradeStall = function(i)
		local info = stallInfo(i)
		watchStall(info)
		if not info or info.ownerId == 0 then
			menus.FreeStall(i)
		elseif info.ownerId == player.UserId then
			menus.MyStall(i)
		else
			menus.Stall(i)
		end
	end

	-- Walk-in zones: standing on a stall's glowing mat opens its menu, stepping off closes it.
	-- Closing the menu by hand keeps it shut until you step off and back on.
	local inZone: number? = nil
	local nextCheck = 0
	local function zoneAt(pos: Vector3): number?
		local plaza = workspace:FindFirstChild("Plaza")
		if not plaza then
			return nil
		end
		for k = 1, Config.Stalls.Count do
			local m = plaza:FindFirstChild("TraderStall" .. k)
			local z = m and m:FindFirstChild("TradeZone")
			if z then
				-- a little wider to stay in than to get in, so standing on the edge doesn't flicker
				local grow = if inZone == k then 0.8 else 0
				local lp = z.CFrame:PointToObjectSpace(pos)
				if math.abs(lp.X) <= z.Size.X / 2 + grow and math.abs(lp.Z) <= z.Size.Z / 2 + grow and lp.Y > -2 and lp.Y < 7 then
					return k
				end
			end
		end
		return nil
	end
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now < nextCheck then
			return
		end
		nextCheck = now + 0.1
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local k = if root and hum and hum.Health > 0 then zoneAt(root.Position) else nil
		if k == inZone then
			return
		end
		if inZone and window.Visible and currentMenu == "TradeStall" and currentArg == inZone then
			closeWindow()
		end
		inZone = k
		if k and state then
			stallDraft.item = nil
			openWindow("TradeStall", k)
		end
	end)
end

-- Daily Market at the Sky Plaza: the same four deals for everyone today, limited per player.
menus.DailyMarket = function()
	windowTitle.Text = "Daily Market"
	local left = (state.day + 1) * 86400 - os.time()
	windowSub.Text = string.format("Today's deals at the Sky Plaza. New stock in %dh %dm.", left // 3600, (left % 3600) // 60)
	local hub = state.hub or {}
	local bought = if hub.marketDay == state.day then hub.bought or {} else {}
	for slot, idx in Config.marketOffers(state.day) do
		local offer = Config.Hub.MarketPool[idx]
		local def = Config.Items[offer.item]
		local n = bought["i" .. idx] or 0
		local r = row(58)
		rowText(r, string.format("%s  x%d", def.name, offer.amount), string.format("%s coins  -  %d of %d left today", UI.formatNumber(offer.price), offer.limit - n, offer.limit), def.color)
		rowButtons(r, { { "Buy", act("HubBuy", slot), C.gold, 84, n < offer.limit and state.coins >= offer.price } })
	end
	note("The market restocks every day. Open the gift chest by the fountain daily to build your streak, and ring the bell atop the Cloudhop Climb once a day for a reward.")
end

-- Wardrobe at the Sky Plaza: every style and colour of Nimbara's own look, worn live as you pick.
-- The camera swings round to face you while it's open, and the window slides left out of the way.
local wardrobeCam: RBXScriptConnection? = nil
local function endWardrobeCam()
	if wardrobeCam then
		wardrobeCam:Disconnect()
		wardrobeCam = nil
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		window.Position = UDim2.fromScale(0.5, 0.52)
	end
end
local function startWardrobeCam()
	if wardrobeCam then
		return
	end
	window.Position = UDim2.fromScale(0.32, 0.52)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	local t = 0
	wardrobeCam = RunService.RenderStepped:Connect(function(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if currentMenu ~= "Wardrobe" or not window.Visible or not root then
			endWardrobeCam()
			return
		end
		t = math.min(1, t + dt * 3)
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		local right = root.CFrame.RightVector
		local sc = player.Character:GetScale() -- frame the (smaller) body the same way
		local target = root.Position + Vector3.new(0, 0.6, 0) * sc + right * 2.2 * sc
		local goal = CFrame.lookAt(target + look.Unit * 9 * sc + Vector3.new(0, 1.2, 0) * sc, target)
		cam.CFrame = cam.CFrame:Lerp(goal, t)
	end)
end

local wardrobeDraft = nil
menus.Wardrobe = function()
	windowTitle.Text = "Wardrobe"
	windowSub.Text = "Pick a style or colour and you'll wear it straight away. Gold marks need a pass from the Store."
	startWardrobeCam()
	wardrobeDraft = Outfit.sanitize(state.look, { premium = true, patron = true, secrets = state.secrets or {} })
	local perks = { premium = player:GetAttribute("Pass_WardrobePlus") == true, patron = player:GetAttribute("Pass_SkyPatron") == true, secrets = state.secrets or {} }
	for i, field in Outfit.Order do
		UI.label({ Text = field.label, FontFace = UI.Bold, TextSize = 16, Size = UDim2.new(1, -8, 0, 20), LayoutOrder = i * 2, Parent = content })
		local isColor = field.list ~= nil
		local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i * 2 + 1, Parent = content }, {
			new("UIGridLayout", { CellSize = if isColor then UDim2.fromOffset(34, 34) else UDim2.fromOffset(88, 32), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		local count = if isColor then #field.list else #field.names
		for v = 1, count do
			local value = if isColor then v else field.names[v]
			local lock = Outfit.lock(field, value)
			local unlocked = Outfit.unlocked(field, value, perks)
			local selected = wardrobeDraft[field.key] == value
			local color = if isColor then (if typeof(field.list[v]) == "Color3" then field.list[v] else field.list[v].c) else C.panel2
			local b = new("TextButton", { Text = if isColor then "" else value, FontFace = UI.Bold, TextSize = 14, TextColor3 = if unlocked then C.text else C.sub, BackgroundColor3 = color, AutoButtonColor = true, LayoutOrder = v, Parent = grid }, { UI.corner(if isColor then 17 else 8) })
			new("UIStroke", { Color = if selected then C.gold elseif lock then Color3.fromRGB(200, 160, 70) else Color3.new(1, 1, 1), Thickness = if selected then 3 else 1, Transparency = if selected then 0 elseif lock then 0.2 else 0.85, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
			if lock and not unlocked then
				new("Frame", { BackgroundColor3 = C.gold, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(9, 9), Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
			end
			b.Activated:Connect(function()
				if not unlocked then
					if lock == "secret" then
						toast(Outfit.SecretHint[value] or "Hidden somewhere in the world - see Secrets on the Skills page.", "info")
						return
					end
					local def = if lock == "patron" then "Sky Patron" else "Wardrobe Plus"
					toast("That needs the " .. def .. " pass - see the Store.", "info")
					return
				end
				wardrobeDraft[field.key] = value
				state.look = wardrobeDraft
				renderWindow()
				task.spawn(call, "SetLook", wardrobeDraft)
			end)
		end
	end
	local resetRow = row(48)
	resetRow.LayoutOrder = 999
	rowText(resetRow, "Start over", "Back to the default look")
	rowButtons(resetRow, { { "Reset", function()
		wardrobeDraft = table.clone(Outfit.Default)
		state.look = wardrobeDraft
		renderWindow()
		task.spawn(call, "SetLook", wardrobeDraft)
	end, C.panel2, 84 } })
end

-- Store: Robux passes. Looks and convenience only - nothing that wins fights, nothing random.
menus.Store = function()
	windowTitle.Text = "Patron Store"
	windowSub.Text = "Support Nimbara. Passes change how you look or save you time - never your power, and nothing is random."
	for _, def in Config.Passes do
		local owned = player:GetAttribute("Pass_" .. def.id) == true
		local r = row(30 + #def.perks * 20 + 20)
		UI.label({ Text = def.name, FontFace = UI.Bold, TextSize = 18, TextColor3 = C.gold, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(0.62, 0, 0, 22), Parent = r })
		for k, perk in def.perks do
			UI.label({ Text = "• " .. perk, TextSize = 14, TextColor3 = C.sub, TextWrapped = true, Position = UDim2.fromOffset(12, 12 + k * 20), Size = UDim2.new(0.66, 0, 0, 18), Parent = r })
		end
		rowButtons(r, { { if owned then "Owned" else "R$ " .. def.robux, function()
			if owned then
				return
			end
			if def.gamePassId <= 0 then
				toast("Passes open when Nimbara launches - thanks for the support!", "info")
				return
			end
			MarketplaceService:PromptGamePassPurchase(player, def.gamePassId)
		end, if owned then C.good else C.gold, 96, not owned } })
	end
	note("Wardrobe changes are free in the Sky Plaza. Every skill, weapon and island upgrade is earned by playing.")
end

menus.Craft = function()
	windowTitle.Text = "Workbench"
	local lvl = state.skills.Crafting.level
	windowSub.Text = string.format("Crafting level %d. Gear for the Gale Spire, food that heals, and goods worth more than their parts.", lvl)
	local ordered = {}
	for _, cat in { "Tools", "Farming", "Food", "Gear", "Goods" } do
		for _, r in Config.Recipes do
			if r.cat == cat then
				table.insert(ordered, r)
			end
		end
	end
	local lastCat = nil
	for _, r in ordered do
		if r.cat ~= lastCat then
			lastCat = r.cat
			UI.label({ Text = r.cat, FontFace = UI.Bold, TextSize = 18, Size = UDim2.new(1, -8, 0, 24), Parent = content })
		end
		local def = Config.Items[r.out]
		local locked = lvl < r.level
		local can = not locked
		for item, n in r.cost do
			if (state.inv[item] or 0) < n then
				can = false
			end
		end
		local info = if def.weapon then string.format("%d dmg", def.weapon) elseif def.armor then string.format("+%d HP", def.armor) elseif def.tool then string.format("power %d", def.power) elseif def.heal then string.format("heals %d", def.heal) elseif r.makes then string.format("makes %d", r.makes) else string.format("sells %d", def.sell)
		local rr = row(66)
		rowText(rr, def.name .. "  (" .. info .. ")", if locked then "Unlocks at Crafting " .. r.level else costText(r.cost), if locked then C.sub elseif can then def.color else C.text)
		rowButtons(rr, { { "Craft", act("Craft", r.out, 1), C.good, 70, can }, { "x5", act("Craft", r.out, 5), C.panel2, 48, can } })
	end
	note("Blades are forged at the Sky Forge in the Sky Plaza.")
end

menus.Forge = function()
	windowTitle.Text = "Sky Forge"
	local lvl = state.skills.Crafting.level
	windowSub.Text = string.format("Crafting level %d. Every blade carries its own sword art - the rarer the steel, the bigger the art.", lvl)
	for _, r in Config.Recipes do
		if r.cat == "Blades" then
			local def = Config.Items[r.out]
			local art = Config.Arts[r.out]
			local locked = lvl < r.level
			local can = not locked
			for item, n in r.cost do
				if (state.inv[item] or 0) < n then
					can = false
				end
			end
			local owned = (state.inv[r.out] or 0) > 0
			local rr = row(88)
			rowText(rr, string.format("%s  (%d dmg)%s", def.name, def.weapon, if owned then "  -  owned" else ""), if art then art.name .. ": " .. art.desc else "", if locked then C.sub elseif can then def.color else C.text)
			UI.label({ Text = if locked then "Unlocks at Crafting " .. r.level else costText(r.cost), TextSize = 13, TextColor3 = if can then C.good else C.sub, TextWrapped = true, Position = UDim2.fromOffset(12, 58), Size = UDim2.new(0.62, 0, 0, 24), TextYAlignment = Enum.TextYAlignment.Top, Parent = rr })
			rowButtons(rr, { { "Forge", act("Craft", r.out, 1), C.good, 84, can } })
		end
	end
	note("A new blade that beats the one you carry is equipped straight away. In a fight: R draws or sheathes it, T locks on to a monster, 4 unleashes its art.")
end

menus.Raid = function()
	windowTitle.Text = "Storm Altar"
	local resetIn = math.max(0, state.nextWeek - os.time())
	windowSub.Text = "Summon the Gale Warden, a stone colossus of the upper winds. Its health grows with every raider present."
	local r1 = row(64)
	if state.raidCleared then
		rowText(r1, "Weekly reward claimed", "Resets in " .. UI.fmtTime(resetIn) .. ". Clears still give coins and Combat XP.", C.good)
	else
		local fc = Config.Raid.FirstClear
		rowText(r1, "Weekly reward available", string.format("%d coins, %d Sky Shards, %d Warden Cores, %d Combat XP", fc.coins, fc.shards, fc.cores, fc.xp), C.gold)
	end
	note("Dodge the red circles: the Warden slams the ground around itself and drops storm shards on raiders. At two-thirds and one-third health it calls Mistlings. Bring food - Berry Tarts and Sunroot Stew restore health (F).")
	local w = state.gear and state.gear.weapon or ""
	local a = state.gear and state.gear.armor or ""
	note(string.format("Your gear: %s, %s. Max health %d.", if w ~= "" then Config.Items[w].name else "bare hands", if a ~= "" then Config.Items[a].name else "no armour", Config.Combat.BaseHealth + (if a ~= "" then Config.Items[a].armor else 0) + Config.Combat.HealthPerLevel * (state.skills.Combat.level - 1)))
	local r = row(56)
	r.BackgroundTransparency = 1
	UI.button("Summon the Gale Warden", Color3.fromRGB(150, 120, 230), function()
		closeWindow()
		act("Summon")()
	end, { Size = UDim2.fromOffset(260, 44), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = r })
end

---------------------------------------------------------------------------------------------------
-- HUD refresh
local dailyBadge
local function refreshHUD()
	if not state then
		return
	end
	coinLabel.Text = UI.formatNumber(state.coins)
	shardLabel.Text = tostring(state.shards)
	for skill, r in skillRows do
		local s = state.skills[skill]
		r.lv.Text = "Lv " .. s.level
		local need = Config.xpToNext(s.level)
		TweenService:Create(r.fill, TweenInfo.new(0.25), { Size = UDim2.fromScale(if s.level >= Config.MaxLevel then 1 else math.clamp(s.xp / need, 0, 1), 1) }):Play()
	end
	local claimable = false
	for _, c in state.daily.list do
		for _, d in Config.ChallengePool do
			if d.id == c.id and c.progress >= d.goal and not c.claimed then
				claimable = true
			end
		end
	end
	if dailyBadge then
		dailyBadge.Visible = claimable
	end
end

local lookHinted = false
Remotes.State.OnClientEvent:Connect(function(s)
	state = s
	GameMenu.loadSettings(s.settings) -- (only the first arrival counts)
	refreshHUD()
	if not lookHinted then
		lookHinted = true
		if type(s.look) == "table" and next(s.look) == nil then
			task.delay(6, toast, "Make this look your own: visit the Wardrobe in the Sky Plaza.", "info")
		end
	end
	if window.Visible and currentMenu ~= "Islands" then
		renderWindow()
	end
end)

---------------------------------------------------------------------------------------------------
-- Build mode
local BuildContext = Inputs:WaitForChild("BuildContext")
local GlobalContext = Inputs:WaitForChild("GlobalContext")
local FishContext = Inputs:WaitForChild("FishContext")
BuildContext.Enabled = false
FishContext.Enabled = false

local building, deleteMode = false, false
local selected, rotation = 1, 0
local ghost, ghostId = nil, nil
local target = nil -- {i,k,j} or {key}
local highlight = new("Highlight", { FillTransparency = 0.55, OutlineTransparency = 0.1, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false, Parent = workspace })

local buildBar = scaled(UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(760, 132), Parent = gui }))
local buildHint = UI.label({ Text = "", TextSize = 14, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 18), Parent = buildBar })
local hotbar = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -20, 1, -34), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ScrollBarThickness = 4, Parent = buildBar }, { UI.list(Enum.FillDirection.Horizontal, 8) })
local touchButtons = scaled(new("Frame", { Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -160), Size = UDim2.fromOffset(110, 170), Parent = gui }, { UI.list(nil, 8, Enum.HorizontalAlignment.Right) }))
local placeBtn = UI.button("Place", C.good, nil, { Size = UDim2.fromOffset(104, 50), TextSize = 18, LayoutOrder = 1, Parent = touchButtons })
local rotateBtn = UI.button("Rotate", C.panel2, nil, { Size = UDim2.fromOffset(104, 44), TextColor3 = C.text, LayoutOrder = 2, Parent = touchButtons })
local deleteBtn = UI.button("Remove", C.panel2, nil, { Size = UDim2.fromOffset(104, 44), TextColor3 = C.text, LayoutOrder = 3, Parent = touchButtons })
-- touch bindings route the on-screen buttons through the same input actions
for btn, actionName in { [placeBtn] = "Place", [rotateBtn] = "Rotate", [deleteBtn] = "Delete" } do
	local binding = BuildContext[actionName]:FindFirstChild("Touch")
	if binding then
		binding.UIButton = btn
	end
end

local hotbarCards = {}
local function myIsland()
	for _, f in workspace:WaitForChild("Islands"):GetChildren() do
		if f:GetAttribute("OwnerId") == player.UserId then
			return f
		end
	end
	return nil
end

local function refreshHotbar()
	if not state then
		return
	end
	for _, c in hotbarCards do
		c:Destroy()
	end
	hotbarCards = {}
	local lvl = state.skills.Building.level
	for i, def in Config.Build do
		local locked = lvl < def.level
		local afford = true
		for item, n in def.cost do
			if (state.inv[item] or 0) < n then
				afford = false
			end
		end
		local card = new("TextButton", { Text = "", AutoButtonColor = not locked, BackgroundColor3 = if i == selected then Color3.fromRGB(56, 84, 120) else C.panel2, BackgroundTransparency = 0.1, Size = UDim2.fromOffset(92, 88), LayoutOrder = i, Parent = hotbar }, { UI.corner(10) })
		if i == selected then
			UI.stroke(0, C.accent).Parent = card
		end
		local swatch = new("Frame", { BackgroundColor3 = def.color or Color3.fromRGB(150, 106, 68), Size = UDim2.fromOffset(28, 28), Position = UDim2.new(0.5, -14, 0, 6), BorderSizePixel = 0, Parent = card }, { UI.corner(if def.kind == "furniture" then 14 else 6) })
		if def.kind == "wedge" then
			swatch.Rotation = 45
		end
		UI.label({ Text = def.name, TextSize = 13, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -6, 0, 28), Position = UDim2.fromOffset(3, 36), Parent = card })
		UI.label({ Text = if locked then "Building " .. def.level else costText(def.cost):gsub("Sky Oak Log", "Wood"):gsub("Cloudstone", "Stone"):gsub("Glimmer Ore", "Ore"):gsub("Cloud Wool", "Wool"), TextSize = 12, TextColor3 = if locked then C.bad elseif afford then C.good else C.gold, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -6, 0, 22), Position = UDim2.fromOffset(3, 64), Parent = card })
		if locked then
			card.BackgroundTransparency = 0.5
		end
		card.Activated:Connect(function()
			if not locked then
				selected = i
				deleteMode = false
				refreshHotbar()
			end
		end)
		table.insert(hotbarCards, card)
	end
end

local function hintText()
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		buildHint.Text = "R2 place  -  X rotate  -  D-pad left/right choose  -  D-pad down remove mode  -  D-pad up exit"
	elseif input == Enum.PreferredInput.Touch then
		buildHint.Text = "Aim with the centre of the screen, then tap Place"
	else
		buildHint.Text = "Click place  -  R rotate  -  Z / C choose  -  X remove mode  -  B exit"
	end
	if deleteMode then
		buildHint.Text = "REMOVE MODE - pieces are refunded.  " .. buildHint.Text
	end
	touchButtons.Visible = building and input == Enum.PreferredInput.Touch
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(hintText)

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost, ghostId = nil, nil
	end
	highlight.Enabled = false
	highlight.Adornee = nil
end

local function makeGhost(id: string)
	clearGhost()
	ghost = Models.buildPiece(id, CFrame.new(0, -1000, 0))
	ghostId = id
	local list = if ghost:IsA("BasePart") then { ghost } else ghost:GetDescendants()
	for _, d in list do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			if d.Transparency < 1 then
				d.Transparency = 0.35 + d.Transparency * 0.5
			end
		elseif d:IsA("Light") then
			d:Destroy()
		end
	end
	ghost.Parent = workspace
end

local function setBuilding(on: boolean)
	if on and not myIsland() then
		toast("You can build on your own island. Walk through the Home Islands gate in the plaza.", "info")
		on = false
	end
	building = on
	BuildContext.Enabled = on
	buildBar.Visible = on
	deleteMode = false
	if on then
		closeWindow()
		refreshHotbar()
	else
		clearGhost()
	end
	hintText()
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function computeTarget()
	local island = myIsland()
	local cam = workspace.CurrentCamera
	if not island or not cam or not state then
		return nil
	end
	local p2 = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then UserInputService:GetMouseLocation() else cam.ViewportSize / 2
	local ray = cam:ViewportPointToRay(p2.X, p2.Y)
	rayParams.FilterDescendantsInstances = { player.Character, ghost }
	local res = workspace:Raycast(ray.Origin, ray.Direction * 160, rayParams)
	if not res then
		return nil
	end
	local center = island:GetAttribute("Center")
	local piece = res.Instance
	while piece and piece.Parent ~= island.Builds do
		piece = piece.Parent
		if piece == workspace then
			piece = nil
		end
	end
	if deleteMode then
		return if piece then { key = piece:GetAttribute("Cell"), piece = piece } else nil
	end
	local i, k, j
	if piece then
		local a, b, c = string.match(piece:GetAttribute("Cell"), "(-?%d+),(-?%d+),(-?%d+)")
		i, k, j = tonumber(a), tonumber(b), tonumber(c)
		local n = res.Normal
		local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
		if piece.Name == "Floor" and n.Y > 0.5 then
			-- furniture stands on a floor inside the same cell
		elseif ay >= ax and ay >= az then
			k += math.sign(n.Y)
		elseif ax >= az then
			i += math.sign(n.X)
		else
			j += math.sign(n.Z)
		end
	else
		local lp = res.Position + res.Normal * 0.5 - center - Vector3.new(0, Config.GroundOffset, 0)
		i, j, k = math.round(lp.X / 4), math.round(lp.Z / 4), math.max(0, math.floor(lp.Y / 4))
	end
	local cf = CFrame.new(center + Vector3.new(i * 4, Config.GroundOffset + k * 4 + 2, j * 4)) * CFrame.Angles(0, rotation * math.pi / 2, 0)
	return { i = i, k = k, j = j, cf = cf, center = center }
end

local function canAfford(def): boolean
	for item, n in def.cost do
		if (state.inv[item] or 0) < n then
			return false
		end
	end
	return true
end

RunService.RenderStepped:Connect(function()
	if not building then
		return
	end
	target = computeTarget()
	if deleteMode then
		if ghost then
			clearGhost()
		end
		if target then
			highlight.Adornee = target.piece
			highlight.FillColor = C.bad
			highlight.OutlineColor = C.bad
			highlight.Enabled = true
		else
			highlight.Enabled = false
		end
		return
	end
	local def = Config.Build[selected]
	if not target then
		if ghost then
			ghost:PivotTo(CFrame.new(0, -1000, 0))
		end
		return
	end
	if ghostId ~= def.id then
		makeGhost(def.id)
	end
	ghost:PivotTo(target.cf)
	local radius = Config.Tiers[state.tier].radius - 3
	local ok = Vector2.new(target.i * 4, target.j * 4).Magnitude <= radius and target.k >= 0 and target.k <= Config.BuildMaxHeightCells and canAfford(def)
	highlight.Adornee = ghost
	highlight.FillColor = if ok then C.good else C.bad
	highlight.OutlineColor = if ok then C.good else C.bad
	highlight.Enabled = true
end)

local lastPlace = 0
local function isOverGui(): boolean
	if UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
		return false
	end
	local m = UserInputService:GetMouseLocation()
	local inset = game:GetService("GuiService"):GetGuiInset()
	for _, o in player.PlayerGui:GetGuiObjectsAtPosition(m.X - inset.X, m.Y - inset.Y) do
		if o:IsDescendantOf(gui) and o.Visible and (o:IsA("GuiButton") or o.BackgroundTransparency < 0.9) then
			return true
		end
	end
	return false
end

BuildContext.Place.Pressed:Connect(function()
	if not building or os.clock() - lastPlace < 0.12 or isOverGui() then
		return
	end
	lastPlace = os.clock()
	local t = target
	if not t then
		return
	end
	if deleteMode then
		if t.key then
			act("Remove", t.key)()
		end
	else
		act("Place", Config.Build[selected].id, t.i, t.k, t.j, rotation)()
	end
end)
BuildContext.Rotate.Pressed:Connect(function()
	rotation = (rotation + 1) % 4
end)
BuildContext.Delete.Pressed:Connect(function()
	deleteMode = not deleteMode
	clearGhost()
	hintText()
end)
local function cycle(dir: number)
	local lvl = state and state.skills.Building.level or 1
	for _ = 1, #Config.Build do
		selected = (selected - 1 + dir) % #Config.Build + 1
		if Config.Build[selected].level <= lvl then
			break
		end
	end
	deleteMode = false
	refreshHotbar()
	hintText()
end
BuildContext.Next.Pressed:Connect(function()
	cycle(1)
end)
BuildContext.Prev.Pressed:Connect(function()
	cycle(-1)
end)
GlobalContext.ToggleBuild.Pressed:Connect(function()
	if UserInputService:GetFocusedTextBox() then
		return
	end
	setBuilding(not building)
end)

Remotes.State.OnClientEvent:Connect(function()
	if building then
		refreshHotbar()
	end
end)

---------------------------------------------------------------------------------------------------
-- Fishing minigame
-- Wait out the nibbles (reeling on one scares the fish), hook it when it really bites, then time
-- the reel bar: stop the marker in the zone. Rarer fish fight with a narrower zone and a faster marker.
local fishPanel = scaled(UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -170), Size = UDim2.fromOffset(360, 150), Parent = gui }))
local fishText = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 28), Parent = fishPanel })
local fishSub = UI.label({ Text = "", TextSize = 14, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 18), Parent = fishPanel })
local reelBar = new("Frame", { Visible = false, BackgroundColor3 = Color3.fromRGB(30, 40, 56), BorderSizePixel = 0, Position = UDim2.new(0, 20, 0, 62), Size = UDim2.new(1, -40, 0, 18), Parent = fishPanel }, { UI.corner(9) })
local reelZone = new("Frame", { BackgroundColor3 = C.good, BackgroundTransparency = 0.25, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.25, 1), Parent = reelBar }, { UI.corner(9) })
new("Frame", { BackgroundColor3 = C.gold, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.4, 1), Parent = reelZone }, { UI.corner(9) })
local reelMarker = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(0, 6, 1, 10), ZIndex = 3, Parent = reelBar }, { UI.corner(3) })
local fishBtn = UI.button("Reel in!", C.gold, nil, { Size = UDim2.fromOffset(150, 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, -40, 0, 92), TextSize = 20, Parent = fishPanel })
UI.button("Stop", C.panel2, function()
	FishContext.Enabled = false
	fishPanel.Visible = false
	act("CancelFish")()
end, { Size = UDim2.fromOffset(70, 46), AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0.5, 42, 0, 92), TextColor3 = C.text, Parent = fishPanel })
local touchReel = FishContext.Reel:FindFirstChild("Touch")
if touchReel then
	touchReel.UIButton = fishBtn
end
local fishToken = 0
local fishing = false
local biteAt = 0
local nibbleUntil = 0
local reeling = nil -- { zone, center, sweep, t0 } while the reel bar runs

local function reelX(): number
	local u = ((os.clock() - reeling.t0) / reeling.sweep) % 2
	return if u < 1 then u else 2 - u
end

local function reel()
	if reeling then
		-- stop the marker: inside the gold heart is perfect, inside the green is good
		local d = math.abs(reelX() - reeling.center)
		local quality = if d <= reeling.zone * 0.2 then "perfect" elseif d <= reeling.zone / 2 then "good" else "miss"
		reeling = nil
		FishContext.Enabled = false
		fishText.Text = if quality == "perfect" then "PERFECT PULL!" elseif quality == "good" then "Landing it..." else "The line goes slack..."
		fishText.TextColor3 = if quality == "miss" then C.sub else C.gold
		Sfx.play("swing", nil, 0.6, if quality == "perfect" then 1.3 else 1)
		act("Land", quality)()
		return
	end
	if not fishing then
		return
	end
	fishing = false
	FishContext.Enabled = false
	fishText.Text = "Setting the hook..."
	act("Reel")()
end
FishContext.Reel.Pressed:Connect(reel)

RunService.RenderStepped:Connect(function()
	if reeling and not fishPanel.Visible then
		reeling = nil -- stopped from the panel
	end
	if reeling then
		reelMarker.Position = UDim2.fromScale(reelX(), 0.5)
		if os.clock() - reeling.t0 > 6 then
			reel() -- the fish tires of waiting: a late pull counts where the marker is
		end
	end
end)

Remotes.Fishing.OnClientEvent:Connect(function(kind, a, b)
	if kind == "cast" then
		fishToken += 1
		local token = fishToken
		fishing = true
		reeling = nil
		reelBar.Visible = false
		biteAt = os.clock() + a
		FishContext.Enabled = true
		if building then
			setBuilding(false)
		end
		fishPanel.Visible = true
		fishText.Text = "Waiting for a bite..."
		fishText.TextColor3 = C.text
		fishSub.Text = "Nibbles aren't bites - wait for the float to go under"
		fishBtn.Text = "Hook!"
		fishBtn.BackgroundColor3 = Color3.fromRGB(70, 78, 92)
		Sfx.play("swing", nil, 0.5, 0.8)
		-- a few teasing nibbles before the real bite
		local rngN = Random.new()
		for _ = 1, rngN:NextInteger(0, 3) do
			local at = rngN:NextNumber(0.6, math.max(0.7, a - 0.7))
			task.delay(at, function()
				if token == fishToken and fishing and os.clock() < biteAt - 0.4 then
					nibbleUntil = os.clock() + 0.35
					fishText.Text = "...a nibble"
					fishText.TextColor3 = C.sub
					Sfx.play("splash", nil, 0.25, 1.8)
					task.delay(0.6, function()
						if token == fishToken and fishing and os.clock() < biteAt then
							fishText.Text = "Waiting for a bite..."
							fishText.TextColor3 = C.text
						end
					end)
				end
			end)
		end
		task.delay(a, function()
			if token == fishToken and fishing then
				Sfx.play("splash", nil, 0.8, 1.2)
				fishText.Text = "BITE! Hook it now!"
				fishText.TextColor3 = C.gold
				fishBtn.BackgroundColor3 = C.gold
			end
		end)
		task.delay(a + b + 0.7, function()
			if token == fishToken and fishing then
				reel()
			end
		end)
	elseif kind == "hooked" then
		-- the fight: stop the sweeping marker inside the zone
		reeling = { zone = a.zone, sweep = a.sweep, center = Random.new():NextNumber(0.2 + a.zone / 2, 0.8 - a.zone / 2), t0 = os.clock() }
		reelZone.Size = UDim2.fromScale(a.zone, 1)
		reelZone.Position = UDim2.fromScale(reeling.center, 0)
		reelBar.Visible = true
		fishText.Text = a.name .. " is on the line!"
		fishText.TextColor3 = if a.rare then C.gold else C.text
		fishSub.Text = "Reel when the marker crosses the zone - gold for a perfect pull"
		fishBtn.Text = "Reel!"
		fishBtn.BackgroundColor3 = C.good
		FishContext.Enabled = true
		Sfx.play("splash", nil, 0.9, 0.9)
	elseif kind == "result" then
		fishing = false
		reeling = nil
		reelBar.Visible = false
		FishContext.Enabled = false
		fishPanel.Visible = false
		toast(a, if b then "gain" else "error")
		if b then
			Sfx.play("splash")
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- World: hide other islands' prompts for this player, spin gems, bob the fishing float.
local animated = {}
local function watch(d: Instance)
	if d:IsA("ProximityPrompt") then
		local f = d
		while f and f.Parent ~= workspace.Islands do
			f = f.Parent
		end
		if f and f:GetAttribute("OwnerId") ~= player.UserId and d:GetAttribute("Kind") ~= "Door" then
			d.Enabled = false
		end
	elseif d:IsA("BasePart") and (d:GetAttribute("Spin") or d:GetAttribute("Bob") or d:GetAttribute("Hover")) then
		animated[d] = d.CFrame
		d.Destroying:Connect(function()
			animated[d] = nil
		end)
	end
end
local islandsFolder = workspace:WaitForChild("Islands")
for _, d in islandsFolder:GetDescendants() do
	watch(d)
end
islandsFolder.DescendantAdded:Connect(watch)

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for p, base in animated do
		if p:GetAttribute("Hover") then
			-- upright float and slow turn, for crystals that should not tumble
			p.CFrame = CFrame.new(base.Position + Vector3.new(0, math.sin(t * 1.1) * 0.6, 0)) * CFrame.Angles(0, t * 0.5, 0) * base.Rotation
		elseif p:GetAttribute("Spin") then
			p.CFrame = CFrame.new(base.Position + Vector3.new(0, math.sin(t * 1.5) * 0.4, 0)) * CFrame.Angles(0, t * 0.8, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45))
		else
			local dip = if fishing and t >= biteAt then -0.9 + math.sin(t * 18) * 0.3
				elseif t < nibbleUntil then -0.3 + math.sin(t * 34) * 0.12
				else math.sin(t * 2.5) * 0.25
			p.CFrame = base + Vector3.new(0, dip, 0)
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- Combat: health bar, boss bar, attack/eat input, swing animation and hit effects
local CombatContext = Inputs:WaitForChild("CombatContext", 10)
local Debris = game:GetService("Debris")
local combatPanel = scaled(new("Frame", { Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.fromOffset(420, 64), Parent = gui }))
local hpBack = UI.panel({ Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 0), Parent = combatPanel })
local hpFill = new("Frame", { BackgroundColor3 = Color3.fromRGB(110, 220, 120), BorderSizePixel = 0, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), Parent = hpBack }, { UI.corner(8) })
local hpText = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = hpBack })
-- Smooth health loss (task 016): the fill eases to the confirmed health, and a white segment shows
-- what was just lost before draining after it (HealthTrail). Kept in a block so its locals don't
-- count against the script's limit.
do
	local trail = require(script.Parent:WaitForChild("HealthTrail")).new(1)
	local hpTrail = new("Frame", { Name = "Trail", BackgroundColor3 = Color3.fromRGB(255, 250, 240), BorderSizePixel = 0, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), ZIndex = 1, Parent = hpBack }, { UI.corner(8) })
	hpFill.ZIndex = 2
	local lastHum: Humanoid? = nil
	RunService.Heartbeat:Connect(function(dt)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not hum then
			return
		end
		local now = os.clock()
		local f = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		if hum ~= lastHum then
			lastHum = hum -- respawned: start clean
			trail:reset(f)
		end
		trail:set(f, now)
		local shown, behind = trail:step(now, dt)
		if combatPanel.Visible then
			hpFill.Size = UDim2.new(shown, -8 * shown, 1, -8)
			hpFill.Visible = shown > 0.004
			hpTrail.Size = UDim2.new(behind, -8 * behind, 1, -8)
			hpTrail.Visible = behind > shown + 0.002
			hpFill.BackgroundColor3 = if f > 0.5 then Color3.fromRGB(110, 220, 120) elseif f > 0.25 then Color3.fromRGB(240, 200, 80) else Color3.fromRGB(240, 90, 80)
			hpText.Text = string.format("%d / %d", math.max(0, math.ceil(hum.Health)), hum.MaxHealth)
		end
	end)
end
local combatHint = UI.label({ Text = "", TextSize = 14, TextColor3 = Color3.fromRGB(235, 240, 250), TextStrokeTransparency = 0.45, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 20), Parent = combatPanel })
local combatTouch = scaled(new("Frame", { Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -150), Size = UDim2.fromOffset(120, 206), Parent = gui }, { UI.list(nil, 8, Enum.HorizontalAlignment.Right) }))
local lockBtn = UI.button("Lock On", Color3.fromRGB(200, 90, 80), nil, { Size = UDim2.fromOffset(110, 36), TextSize = 15, LayoutOrder = -2, Parent = combatTouch })
local drawBtn = UI.button("Draw", C.panel2, nil, { Size = UDim2.fromOffset(110, 36), TextSize = 15, LayoutOrder = -1, Parent = combatTouch })
local attackBtn = UI.button("Attack", C.bad, nil, { Size = UDim2.fromOffset(110, 64), TextSize = 20, LayoutOrder = 1, Parent = combatTouch })
local eatBtn = UI.button("Eat", C.good, nil, { Size = UDim2.fromOffset(110, 44), LayoutOrder = 2, Parent = combatTouch })
player:GetAttributeChangedSignal("Drawn"):Connect(function()
	drawBtn.Text = if player:GetAttribute("Drawn") then "Sheathe" else "Draw"
end)
if CombatContext then
	CombatContext.Enabled = false
	for btn, name in { [attackBtn] = "Attack", [eatBtn] = "Eat" } do
		local b = CombatContext[name]:FindFirstChild("Touch")
		if b then
			b.UIButton = btn
		end
	end
end

-- the boss bar is drawn by MobBars: slanted gold-rimmed blade, phase notches, enrage pulse
local bossBar = require(script.Parent:WaitForChild("MobBars")).boss(gui)
-- damage and heal numbers keep clear of the health bar, ability slots and the boss bar
require(script.Parent:WaitForChild("DamageNumbers")).init(function()
	return { combatPanel, bossBar.root }
end)
scaled(bossBar.root)

local function inRaid(): boolean
	return player:GetAttribute("InRaid") == true
end

local function foodCount(): number
	local n = 0
	if state then
		for id, c in state.inv do
			if Config.Items[id] and Config.Items[id].heal then
				n += c
			end
		end
	end
	return n
end

-- Ability bar: dodge plus the three combat abilities, with key hints, cooldowns and level locks.
local Abilities = Config.Abilities
local CC = Config.Combat
-- sits at the bottom right, where the thumb rests on touch and away from the health bar
local abilityBar = scaled(new("Frame", { Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24), Size = UDim2.fromOffset(5 * 70 + 4 * 10, 70), Parent = gui }, { UI.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right) }))
local slots = {}
local function makeSlot(id: string, label: string, color: Color3, order: number)
	local b = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = C.panel, BackgroundTransparency = 0.1, Size = UDim2.fromOffset(70, 70), LayoutOrder = order, Parent = abilityBar }, { UI.corner(12), UI.stroke(0.5, color) })
	new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.55, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(26, 26), Rotation = 45, Parent = b }, { UI.corner(6) })
	local name = UI.label({ Text = label, FontFace = UI.Bold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Position = UDim2.new(0, 2, 1, -26), Size = UDim2.new(1, -4, 0, 24), ZIndex = 2, Parent = b })
	local key = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 13, TextColor3 = C.gold, Position = UDim2.fromOffset(6, 3), Size = UDim2.fromOffset(30, 16), ZIndex = 4, Parent = b })
	local shade = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0), ZIndex = 3, Parent = b }, { UI.corner(12) })
	local cd = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 1, -18), ZIndex = 5, Parent = b })
	local lock = UI.label({ Visible = false, Text = "", FontFace = UI.Bold, TextSize = 13, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = b })
	slots[id] = { button = b, key = key, shade = shade, cd = cd, lock = lock, name = name, stroke = b:FindFirstChildOfClass("UIStroke") }
	return b
end
makeSlot("Dodge", "Dodge", Color3.fromRGB(150, 220, 255), 0)
local abilityColors = { GaleDash = Color3.fromRGB(140, 230, 255), Cyclone = Color3.fromRGB(190, 240, 200), Skyfall = Color3.fromRGB(255, 190, 120) }
for i, a in Abilities do
	makeSlot(a.id, a.name, abilityColors[a.id] or C.accent, i)
end
-- the fifth slot is the art of whatever blade you carry
makeSlot("Art", "Sword Art", Color3.fromRGB(255, 200, 120), 10)
local dodgeBtn = UI.button("Dodge", C.accent, nil, { Size = UDim2.fromOffset(110, 44), LayoutOrder = 3, Parent = combatTouch })
dodgeBtn.Visible = false -- the abilityBar slot doubles as the touch button
if CombatContext then
	local function bindTouch(action: string, btn: GuiButton)
		local a = CombatContext:FindFirstChild(action)
		local t = a and a:FindFirstChild("Touch")
		if t then
			t.UIButton = btn
		end
	end
	bindTouch("Dodge", slots.Dodge.button)
	for i, a in Abilities do
		bindTouch("Ability" .. i, slots[a.id].button)
	end
	bindTouch("Art", slots.Art.button)
	bindTouch("Draw", drawBtn)
	bindTouch("Lock", lockBtn)
end

local cdUntil: { [string]: number } = {}
local cdLength: { [string]: number } = { Dodge = CC.DodgeCooldown, Art = 10 }
for _, a in Abilities do
	cdLength[a.id] = a.cooldown
end
local function combatLevel(): number
	return state and state.skills.Combat.level or 1
end

---------------------------------------------------------------------------------------------------
-- Poses: sword combos, dodges, abilities and arts are keyframed full-body moves (see Poses), layered
-- over the Animator's walk and idle every frame before physics.
local Poses = require(script.Parent:WaitForChild("Poses"))
local Moves = require(script.Parent:WaitForChild("Moves"))
local POSES = Poses.LIB
local COMBO = Poses.COMBO
for i = 1, COMBO do
	POSES["slash" .. i].combo = i
	POSES["punch" .. i].combo = i
end
POSES.dashslash.combo = 1 -- opens the chain out of a run
POSES.lastcut.combo = 2 -- the finishing cut keeps an ordinary swing's whoosh and step-in
local artPose = { bonk = "bonk", line = "plunge", ring = "prism", cone = "rift", chain = "invoke", storm = "invoke", void = "invoke" }
local dodgePose = Poses.dodge
local hitStopUntil = 0
local function setTrail(char: Model, on: boolean)
	require(script.Parent.CombatFx).onTrail(char, on) -- the slash crescent follows the same window
	local w = char:FindFirstChild("Weapon")
	if w and w.PrimaryPart then
		for _, trail in w.PrimaryPart:GetChildren() do
			if trail:IsA("Trail") then
				trail.Enabled = on
			end
		end
	end
end
Poses.onTrail = setTrail
local playPose = Poses.play
do -- (a block: this script is at Luau's limit of 200 top-level locals)
	local Stance = require(script.Parent:WaitForChild("Stance"))
	require(script.Parent:WaitForChild("MobBars")).init()
	local studio = RunService:IsStudio()
	RunService.PreSimulation:Connect(function(dt)
		-- Studio checks only: workspace attribute AnimSlowmo (e.g. 0.1) slows every pose down
		local slow = if studio then workspace:GetAttribute("AnimSlowmo") else nil
		if type(slow) == "number" and slow > 0 then
			dt *= slow
		end
		Stance.update(math.min(dt, 0.1), Poses)
		Poses.step(math.min(dt, 0.1), function(char)
			return char == player.Character and os.clock() < hitStopUntil
		end)
	end)
end
local function playSwing(p: Player)
	playPose(p.Character, POSES.chop)
end

-- Floating numbers and effects in the world (client-side only).
local fxFolder = new("Folder", { Name = "NimbaraFX", Parent = workspace })
local function worldText(pos: Vector3, text: string, color: Color3, size: number)
	local anchor = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one * 0.2, Position = pos, Parent = fxFolder })
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(140, 44), AlwaysOnTop = true, StudsOffset = Vector3.zero, Parent = anchor })
	local l = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color, TextStrokeTransparency = 0.35, FontFace = UI.Bold, TextSize = size, Parent = bb })
	local pop = new("UIScale", { Scale = 1.6, Parent = l })
	TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 1)
end
local function burstAt(pos: Vector3, color: Color3, count: number, size: number)
	local p = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Transparency = 1, Size = Vector3.one, Position = pos, Parent = fxFolder })
	local pe = new("ParticleEmitter", {
		-- Nimbara's own high-resolution smoke flipbook (the built-in smoke is a small, blurry sheet)
		Texture = require(script.Parent.FxTextures).uri("smoke_flipbook"),
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-50, 50),
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 2.2) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.6, 1.1),
		Speed = NumberRange.new(6, 14),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 4,
		Enabled = false,
		Parent = p,
	})
	pe:Emit(count)
	Debris:AddItem(p, 1.5)
end
local function sparksAt(pos: Vector3, color: Color3, count: number)
	local p = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Transparency = 1, Size = Vector3.one, Position = pos, Parent = fxFolder })
	local pe = new("ParticleEmitter", {
		-- hot metal sparks: small, white-orange, thrown out and dropping under their own weight
		Texture = require(script.Parent.FxTextures).uri("spark_flipbook"),
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Color = ColorSequence.new(Color3.fromRGB(255, 244, 220), color:Lerp(Color3.fromRGB(255, 150, 60), 0.6)),
		LightEmission = 0.6,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.25, 0.5),
		Speed = NumberRange.new(14, 26),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -60, 0),
		Drag = 3,
		Enabled = false,
		Parent = p,
	})
	pe:Emit(count)
	Debris:AddItem(p, 0.6)
end
local function ringAt(pos: Vector3, radius: number, color: Color3)
	local r = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = color, Transparency = 0.3, Size = Vector3.new(0.3, 2, 2), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)), Parent = fxFolder })
	TweenService:Create(r, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Size = Vector3.new(0.3, radius * 2.2, radius * 2.2), Transparency = 1 }):Play()
	Debris:AddItem(r, 0.5)
end
-- a bright streak between two points, used for the dash
local function streak(a: Vector3, b: Vector3, color: Color3)
	local len = (b - a).Magnitude
	if len < 1 then
		return
	end
	local s = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.Neon, Color = color, Transparency = 0.25, Size = Vector3.new(0.6, 0.6, len), CFrame = CFrame.lookAt((a + b) / 2, b), Parent = fxFolder })
	TweenService:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = Vector3.new(0.05, 0.05, len), Transparency = 1 }):Play()
	Debris:AddItem(s, 0.4)
end

-- a jagged lightning arc: short neon segments jittered off the straight line, gone in a blink
local function arc(a: Vector3, b: Vector3, color: Color3, width: number)
	local n = 5
	local prev = a
	local side = (b - a):Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	for i = 1, n do
		local t = i / n
		local p = a:Lerp(b, t)
		if i < n then
			p += side * (math.random() - 0.5) * 1.6 + Vector3.new(0, (math.random() - 0.5) * 1.2, 0)
		end
		local len = (p - prev).Magnitude
		local seg = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Material = Enum.Material.Neon, Color = color, Size = Vector3.new(width, width, len), CFrame = CFrame.lookAt((p + prev) / 2, p), Parent = fxFolder })
		TweenService:Create(seg, TweenInfo.new(0.18), { Transparency = 1, Size = Vector3.new(width * 0.3, width * 0.3, len) }):Play()
		Debris:AddItem(seg, 0.2)
		prev = p
	end
end

-- Hits from signature blades get their own impact: the Storm Blade bursts a ball of void that
-- collapses inward while electric arcs crack out of it; the Gale Blade blows a ring of wind.
local MobFxRef -- MobFx loads further down; set right after it is required
local function bladeHitFx(weaponId: string?, pos: Vector3, from: Vector3?, heavy: boolean?)
	if weaponId == "StormBlade" then
		local void = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(6, 8, 22), Transparency = 0.15, Size = Vector3.one * 0.5, Position = pos, Parent = fxFolder })
		local rim = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Shape = Enum.PartType.Ball, Material = Enum.Material.ForceField, Color = Color3.fromRGB(70, 130, 255), Size = Vector3.one * 0.6, Position = pos, Parent = fxFolder })
		local big = if heavy then 5.5 else 3.6
		TweenService:Create(void, TweenInfo.new(0.09, Enum.EasingStyle.Quad), { Size = Vector3.one * big }):Play()
		TweenService:Create(rim, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { Size = Vector3.one * (big + 1) }):Play()
		task.delay(0.1, function()
			TweenService:Create(void, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 0.1, Transparency = 1 }):Play()
			TweenService:Create(rim, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end)
		Debris:AddItem(void, 0.4)
		Debris:AddItem(rim, 0.45)
		for _ = 1, if heavy then 6 else 4 do
			local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
			if dir.Magnitude > 0.05 then
				arc(pos, pos + dir.Unit * (3 + math.random() * 3), if math.random() < 0.5 then Color3.fromRGB(120, 170, 255) else Color3.fromRGB(60, 90, 255), 0.12)
			end
		end
		if from and MobFxRef then
			MobFxRef.crescent(pos, from, if heavy then 5 else 3.5, Color3.fromRGB(40, 70, 220))
		end
		sparksAt(pos, Color3.fromRGB(110, 150, 255), 14)
		burstAt(pos, Color3.fromRGB(14, 16, 40), 8, 0.9)
	elseif weaponId == "GaleBlade" then
		ringAt(pos - Vector3.new(0, 1, 0), if heavy then 7 else 4.5, Color3.fromRGB(210, 250, 255))
		burstAt(pos, Color3.fromRGB(235, 250, 255), 10, 0.7)
		sparksAt(pos, Color3.fromRGB(255, 236, 170), 10)
		if from and MobFxRef then
			MobFxRef.crescent(pos, from, if heavy then 5 else 3.6, Color3.fromRGB(220, 250, 255))
		end
	elseif weaponId == "GlimmerBlade" then
		sparksAt(pos, Color3.fromRGB(170, 230, 255), 12)
	elseif weaponId == "ThornCleaver" then
		burstAt(pos, Color3.fromRGB(120, 170, 80), 6, 0.6)
		if MobFxRef then
			MobFxRef.leaves(pos, 6, 0.8)
		end
	end
end

-- Camera shake through Humanoid.CameraOffset, decaying quickly.
local shake = 0
local function addShake(amount: number)
	shake = math.min(1.2, shake + amount * (player:GetAttribute("SettingShake") or 1))
end
RunService.RenderStepped:Connect(function(dt)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if shake > 0.01 then
		local t = os.clock() * 40
		hum.CameraOffset = Vector3.new(math.noise(t, 0) * shake, math.noise(0, t) * shake, 0)
		shake *= math.exp(-dt * 9)
	elseif shake > 0 then
		shake = 0
		hum.CameraOffset = Vector3.zero
	end
end)

-- Highlights on enemies: a white flash when hit, a red glow while winding up an attack.
local function flash(model: Instance?, color: Color3, from: number, time: number, name: string)
	if typeof(model) ~= "Instance" or not model.Parent then
		return
	end
	local h = model:FindFirstChild(name)
	if not h then
		h = new("Highlight", { Name = name, DepthMode = Enum.HighlightDepthMode.Occluded, OutlineTransparency = 1, Parent = model })
	end
	h.FillColor = color
	h.FillTransparency = from
	TweenService:Create(h, TweenInfo.new(time, Enum.EasingStyle.Quad), { FillTransparency = 1 }):Play()
	task.delay(time + 0.05, function()
		if h.Parent and h.FillTransparency >= 0.99 then
			h:Destroy()
		end
	end)
end

local colorFx = new("ColorCorrectionEffect", { Name = "NimbaraCombatFX", Parent = workspace.CurrentCamera })
local function perfectFx()
	colorFx.TintColor = Color3.fromRGB(190, 225, 255)
	colorFx.Saturation = -0.35
	colorFx.Contrast = 0.15
	TweenService:Create(colorFx, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { TintColor = Color3.new(1, 1, 1), Saturation = 0, Contrast = 0 }):Play()
	Moves.kick(8)
end

local function rootOf(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function abilityFx(p: Player, id: string)
	local root = rootOf(p)
	if not root then
		return
	end
	local color = abilityColors[id] or Color3.new(1, 1, 1)
	-- the big set piece (afterimages, wind spirals, the Skyfall landing) lives in CombatFx
	require(script.Parent.CombatFx).ability(p, id)
	if id == "GaleDash" then
		local start = root.Position
		burstAt(start, color, 10, 0.8)
		task.delay(0.24, function()
			if root.Parent then
				streak(start, root.Position, color)
				burstAt(root.Position, color, 8, 0.7)
			end
		end)
	elseif id == "Cyclone" then
		for i = 0, 2 do
			task.delay(i * 0.3, function()
				if root.Parent then
					ringAt(root.Position - Vector3.new(0, 2.6, 0), 11, color)
					burstAt(root.Position, color, 12, 1)
				end
			end)
		end
	elseif id == "Skyfall" then
		burstAt(root.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(230, 225, 215), 14, 1.2)
	end
end
local abilityPose = { GaleDash = "dash", Cyclone = "cyclone", Skyfall = "skyfall" }

---------------------------------------------------------------------------------------------------
-- Sky Plaza events: the climb timer, the gift chest and Starfall.
local climbLabel = new("TextLabel", { Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 74), Size = UDim2.fromOffset(300, 40), FontFace = UI.Bold, TextSize = 30, TextColor3 = Color3.fromRGB(190, 236, 255), TextStrokeTransparency = 0.4, Text = "", Parent = gui })
local climbStart: number? = nil
RunService.RenderStepped:Connect(function()
	if climbStart then
		climbLabel.Text = string.format("Climb  %.1fs", os.clock() - climbStart)
	end
end)
Remotes.Hub.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "stallSale" then
		-- a = stall position, b = colour of the goods: a little shower of coins over the counter
		Sfx.play("coins", a + Vector3.new(0, 3, 0))
		burstAt(a + Vector3.new(0, 4, 0), Color3.fromRGB(255, 214, 90), 14, 0.5)
		burstAt(a + Vector3.new(0, 3.5, 0), b, 8, 0.4)
	elseif kind == "secret" then
		-- a secret found: a fanfare, a golden flash and a burst of sparkles around you
		Sfx.play("gliss")
		Sfx.play("level")
		perfectFx()
		local root = rootOf(player)
		if root then
			sparksAt(root.Position, Color3.fromRGB(255, 226, 140), 30)
			burstAt(root.Position, Color3.fromRGB(255, 240, 200), 12, 0.8)
		end
	elseif kind == "climbStart" then
		climbStart = os.clock()
		climbLabel.Visible = true
		toast("Climb started! Hop the clouds to the summit bell.", "info")
		Sfx.play("chain")
	elseif kind == "climbStop" then
		climbStart = nil
		climbLabel.Visible = false
		toast("Climb cancelled - you left the spire. Step on the glowing pad to start again.", "info")
	elseif kind == "climbEnd" then
		climbStart = nil
		climbLabel.Text = string.format("Summit  %.1fs", a)
		Sfx.play("level")
		task.delay(3, function()
			if not climbStart then
				climbLabel.Visible = false
			end
		end)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			sparksAt(root.Position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 220, 140), 30)
			ringAt(root.Position - Vector3.new(0, 2.5, 0), 8, Color3.fromRGB(255, 220, 140))
		end
	elseif kind == "gift" then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			sparksAt(root.Position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 214, 120), 26)
			worldText(root.Position + Vector3.new(0, 3, 0), "+" .. a .. " coins", Color3.fromRGB(255, 220, 120), 28)
			Sfx.play("coins")
		end
	elseif kind == "starLand" then
		ringAt(a - Vector3.new(0, 1, 0), 3, Color3.fromRGB(255, 220, 130))
		sparksAt(a, Color3.fromRGB(255, 230, 160), 10)
	elseif kind == "starTaken" then
		sparksAt(a, Color3.fromRGB(255, 236, 170), 22)
		burstAt(a, Color3.fromRGB(255, 226, 150), 6, 0.8)
		Sfx.play("sparkle", a)
		if b == player.UserId then
			worldText(a + Vector3.new(0, 2, 0), c, Color3.fromRGB(255, 222, 120), 26)
		end
	end
end)

local MobFx = require(script.Parent.MobFx)
local AbilityFx = require(script.Parent.AbilityFx)
local Telegraphs = require(script.Parent.Telegraphs)
task.defer(Telegraphs.warm)
MobFxRef = MobFx
-- anime-style cut crescents, impact lines, rings, flashes and the ability set pieces
require(script.Parent.CombatFx).init({ Remotes = Remotes, Poses = Poses, MobFx = MobFx, addShake = addShake, burstAt = burstAt, sparksAt = sparksAt, fxFolder = fxFolder, Moves = Moves, Sfx = Sfx })
MobFx.init({ fxFolder = fxFolder, burstAt = burstAt, sparksAt = sparksAt, streak = streak })
do
	local CombatFxK = require(script.Parent.CombatFx)
	require(script.Parent.KillFx).init({
		fxFolder = fxFolder,
		ring = CombatFxK.ring,
		dustRing = CombatFxK.dustRing,
		groundBelow = MobFx.groundBelow,
		addShake = addShake,
		extendHitStop = function(t: number)
			hitStopUntil = math.max(hitStopUntil, os.clock() + t)
		end,
		zoomPunch = function(deg: number)
			Moves.zoom(deg)
		end,
	})
end
local SwordArts = require(script.Parent.SwordArts)
SwordArts.init({
	fxFolder = fxFolder,
	burstAt = burstAt,
	sparksAt = sparksAt,
	ringAt = ringAt,
	streak = streak,
	arc = arc,
	addShake = addShake,
	Sfx = Sfx,
	MobFx = MobFx,
	toast = toast,
	Config = Config,
	onLockChanged = function(_, on)
		lockBtn.Text = if on then "Lock: On" else "Lock On"
	end,
})
local Ambience = require(script.Parent.Ambience)
Ambience.init()
task.spawn(function()
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
	player:SetAttribute("LocalAmbienceReady", true)
end)
Sfx.init({ night = Ambience.night })
Moves.init({ Sfx = Sfx, fxFolder = fxFolder, addShake = addShake, Config = Config })
-- sound cues for region and arena events (their visual effects live in WildsFx / ArenaFx)
task.spawn(function()
Remotes:WaitForChild("Wilds").OnClientEvent:Connect(function(kind, a)
	local at = if typeof(a) == "Vector3" then a elseif typeof(a) == "Instance" and a:IsA("BasePart") then a.Position else nil
	if kind == "shrine" then
		Sfx.play("gliss", at)
		Sfx.play("level")
	elseif kind == "heal" then
		Sfx.play("sparkle", at)
	elseif kind == "forage" then
		Sfx.play("rustle", at)
	elseif kind == "cache" then
		Sfx.play("crumble", at, 0.7)
		Sfx.play("coins")
		Sfx.play("sparkle")
	elseif kind == "ring" and at then
		-- the fairy ring answers: its mushrooms flare and spores swirl up
		sparksAt(at + Vector3.new(0, 1, 0), Color3.fromRGB(150, 230, 255), 26)
		burstAt(at + Vector3.new(0, 0.5, 0), Color3.fromRGB(200, 255, 220), 10, 0.7)
	end
end)
Remotes:WaitForChild("Arena").OnClientEvent:Connect(function(kind, a, b)
	if kind == "wave" then
		Sfx.play(if b then "rumble" else "chain", nil, 0.8)
	elseif kind == "cleared" then
		Sfx.play("chime")
	elseif kind == "over" then
		Sfx.play(if b == "victory" then "level" else "chime")
	elseif kind == "rift" and typeof(a) == "Vector3" then
		Sfx.play("gliss", a, 0.8, 0.7)
	end
end)
end)
-- every button in the HUD gives a soft click
local function clicky(d: Instance)
	if d:IsA("GuiButton") then
		d.Activated:Connect(function()
			Sfx.play("click")
		end)
	end
end
for _, d in gui:GetDescendants() do
	clicky(d)
end
gui.DescendantAdded:Connect(clicky)
require(script.Parent.ArenaFx).init({ UI = UI, Remotes = Remotes, fxFolder = fxFolder, burstAt = burstAt, sparksAt = sparksAt })
require(script.Parent.WildsFx).init({ Remotes = Remotes, fxFolder = fxFolder, burstAt = burstAt, sparksAt = sparksAt, MobFx = MobFx, getState = function()
	return state
end })

Remotes.Combat.OnClientEvent:Connect(function(kind, a, b, c, d, e, f, g, h)
	if kind == "hit" then
		-- a = pos, b = amount, c = enemy model, d = attacker, e = critical/heavy, f/g = hp/max after,
		-- h = a true critical (only those get the orange number and the bar highlight)
		require(script.Parent.DamageNumbers).show(a, b, if h then "crit" else "hit", c)
		if h and require(script.Parent.CombatFx).flashesOn() then
			require(script.Parent.MobBars).crit(c)
		end
		flash(c, Color3.new(1, 1, 1), if e then 0.05 else 0.3, if e then 0.22 else 0.14, "HitFlash")
		sparksAt(a - Vector3.new(0, 1, 0), if e then Color3.fromRGB(255, 200, 120) else Color3.fromRGB(255, 255, 230), if e then 16 else 8)
		Sfx.play("hit", a, if d == player then 1 else 0.6)
		if e then
			Sfx.play("crit", a, 0.8)
		end
		local wpn = typeof(d) == "Instance" and d:IsA("Player") and d.Character and d.Character:FindFirstChild("Weapon")
		if wpn then
			local droot = rootOf(d)
			local wid = wpn:GetAttribute("Id")
			bladeHitFx(wid, a, droot and droot.Position, e)
			if wid == "StormBlade" then
				Sfx.play("crit", a, 0.5, 0.6)
			elseif wid == "GaleBlade" then
				Sfx.play("dodge", a, 0.8, 0.9)
			end
		end
		if d == player then
			hitStopUntil = math.max(hitStopUntil, os.clock() + require(script.Parent.CombatFx).hitStop(e))
			addShake(if e then 0.35 else 0.12)
		end
		-- the killing blow: the body splits, shatters and its wisps fly to whoever cut it (KillFx)
		if f == 0 and g then
			require(script.Parent.KillFx).play(c, a, d, e)
		end
	elseif kind == "dmgPlayer" then
		require(script.Parent.DamageNumbers).show(a, b, "hurt", "p" .. math.floor(a.X / 4) .. "," .. math.floor(a.Z / 4))
		Sfx.play("bodyHit", a, 0.5)
	elseif kind == "heal" then
		require(script.Parent.DamageNumbers).show(a, b, "heal", "p" .. math.floor(a.X / 4) .. "," .. math.floor(a.Z / 4))
	elseif kind == "hurt" then
		addShake(0.6)
		Sfx.play("hurt")
		local root = rootOf(player)
		if root and b then
			local push = (root.Position - b) * Vector3.new(1, 0, 1)
			if push.Magnitude > 0.1 then
				require(script.Parent.CombatBalance).hit(root, push)
			end
		end
	elseif kind == "perfect" then
		toast("Perfect dodge! Your next hit is a critical.", "info")
		Sfx.play("perfect")
		perfectFx()
		local root = rootOf(player)
		if root then
			sparksAt(root.Position, Color3.fromRGB(190, 230, 255), 20)
		end
	elseif kind == "swing" then
		if a ~= player then
			-- d: the server saw this cut land on a monster in its last quarter of health
			playPose(a.Character, if d == true and not c then POSES.lastcut else POSES[(if c then "punch" else "slash") .. (b or 1)] or POSES.slash1)
		end
	elseif kind == "dodge" then
		if a ~= player then
			-- roll the way they're actually moving (the burst replicates a moment after the event)
			local char = a.Character
			task.delay(0.06, function()
				local r = char and char:FindFirstChild("HumanoidRootPart")
				if not r or not r:IsA("BasePart") then
					return
				end
				local v = r.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
				local fwd, side = -1, 0
				if v.Magnitude > 6 then
					local rel = r.CFrame:VectorToObjectSpace(v.Unit)
					fwd, side = -rel.Z, rel.X
				end
				playPose(char, dodgePose(fwd, side))
			end)
			local root = rootOf(a)
			if root then
				burstAt(root.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(230, 235, 245), 6, 0.8)
			end
		end
	elseif kind == "ability" then
		if a ~= player then
			playPose(a.Character, POSES[abilityPose[b] or "dash"])
			abilityFx(a, b)
		end
	elseif kind == "art" then
		-- a = player, b = blade id, c = where, d = extra (end point, radius, chain points, target)
		local def = Config.Arts[b]
		if a ~= player and def then
			playPose(a.Character, POSES[artPose[def.kind]])
		end
		SwordArts.fx(a, b, c, d)
	elseif kind == "stun" then
		SwordArts.stun(a, b)
	elseif kind == "bleed" then
		SwordArts.bleed(a)
	elseif kind == "windup" then
		-- an enemy is about to strike: glow red for the wind-up so it can be dodged
		if typeof(a) == "Instance" and a.Parent then
			local h = a:FindFirstChild("Windup") or new("Highlight", { Name = "Windup", DepthMode = Enum.HighlightDepthMode.Occluded, Parent = a })
			h.FillColor = Color3.fromRGB(255, 60, 50)
			h.OutlineColor = Color3.fromRGB(255, 90, 70)
			h.FillTransparency = 0.9
			h.OutlineTransparency = 0.6
			TweenService:Create(h, TweenInfo.new(b or 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { FillTransparency = 0.62, OutlineTransparency = 0 }):Play()
			task.delay(b or 0.5, function()
				if h.Parent then
					h:Destroy()
				end
			end)
			local anim = MobFx.anim(a)
			anim.windAt, anim.windDur = os.clock(), b or 0.5
			MobFx.windup(a, b or 0.5)
			local body = a.PrimaryPart or a:FindFirstChildWhichIsA("BasePart")
			if body then
				local scale = a:GetAttribute("Scale") or 1
				if a.Name == "Bramblehog" then
					Sfx.play("boarGrunt", body, 1, 1.05 / scale)
				elseif a.Name == "Stormhorn" then
					Sfx.play("bullBreath", body)
				else
					Sfx.play("screech", body, 0.8, 1.6 / scale)
				end
			end
		end
	elseif kind == "strike" then
		-- a = monster, b = where the blow lands
		if typeof(a) == "Instance" and a.Parent then
			local anim = MobFx.anim(a)
			anim.strikeAt, anim.strikeDur = os.clock(), if a.Name == "Stormhorn" or a.Name == "Rootwarden" or a.Name == "MoonDrake" then 0.9 elseif a.Name == "Bramblehog" then 0.7 elseif a.Name == "Petalwolf" or a.Name == "CamelliaMantis" or a.Name == "Tidepin" or a.Name == "Shardbat" then 0.5 else 0.4
			MobFx.strike(a, b, c, d, e, f)
			local at = if typeof(b) == "Vector3" then b else (a.PrimaryPart and a.PrimaryPart.Position)
			local body = a.PrimaryPart or a:FindFirstChildWhichIsA("BasePart")
			if body then
				-- the swing itself: a heavy whoosh through the air, deeper the bigger the beast
				local base = if a.Name == "Stormhorn" or a.Name == "MoonDrake" then 0.6 elseif a.Name == "Bramblehog" then 0.8 else 1.15
				Sfx.play("mobSwing", body, 1, base / math.sqrt(a:GetAttribute("Scale") or 1))
			end
			if at then
				if a.Name == "Stormhorn" or a.Name == "MoonDrake" then
					Sfx.play("thunder", at, 0.8)
					Sfx.heavy(at)
				elseif a.Name == "Bramblehog" then
					Sfx.play("debris", at)
					Sfx.play("foliage", at, 0.8)
				else
					Sfx.play("wings", at)
				end
			end
		end
	elseif kind == "tele" then
		MobFx.telegraph(a, b, c, d)
	elseif kind == "tele2" then
		-- a themed telegraph (Telegraphs.luau): design, ground point, direction, size, wind-up, options
		if not Telegraphs.play(a, b, c, d, e, f) then
			MobFx.telegraph(b, d, e, f and f.colour)
		end
	elseif kind == "wave2" then
		-- a travelling ring: design, ground point, start radius, end radius, duration, options
		Telegraphs.wave(a, b, c, d, e, f)
	elseif kind == "mobTell" then
		-- a = monster, b = move, c = wind-up, d.. = the move's own data
		MobFx.tell(a, b, c, d, e, f, g)
	elseif kind == "mobShot" then
		-- a = id, b = from, c = direction, d = speed, e = range, f = kind
		AbilityFx.shot(a, b, c, d, e, MobFx.kindColor(f))
		Sfx.play("wings", b, 0.8, 1.3)
	elseif kind == "shotEnd" then
		AbilityFx.shotEnd(a, b)
		Sfx.play("crit", b, 0.6, 1.4)
	elseif kind == "mobLob" then
		-- a = monster, b = from, c = to, d = flight, e = radius
		AbilityFx.lob(a, b, c, d, e, if typeof(a) == "Instance" then MobFx.colorOf(a) else Color3.fromRGB(255, 110, 40))
		Sfx.play("mobSwing", b, 1, 0.5)
		task.delay(d, function()
			Sfx.play("thunder", c, 0.6)
			Sfx.heavy(c)
			local root = rootOf(player)
			if root and (root.Position - c).Magnitude < 22 then
				addShake(0.45)
			end
		end)
	elseif kind == "wave" then
		-- a = centre, b = reach, c = speed: the Warden's wall of wind
		AbilityFx.wave(a, b, c, Color3.fromRGB(140, 225, 255))
		Sfx.play("rumble", a)
	elseif kind == "lane" then
		MobFx.lane(a, b, c, d, e)
	elseif kind == "bossAct" then
		-- a = boss, b = move, c = wind-up time, d = target spot
		if typeof(a) == "Instance" and a.Parent then
			local anim = MobFx.anim(a)
			anim.act, anim.actAt, anim.actDur = b, os.clock(), c or 1
			if b == "swipe" then
				anim.side = -anim.side
			end
			MobFx.bossAct(a, b, c or 1, d)
			local body = a.PrimaryPart or a:FindFirstChildWhichIsA("BasePart")
			if body then
				Sfx.play("growl", body, 1, if b == "swipe" then 0.8 else 0.65)
			end
		end
	elseif kind == "poof" then
		Sfx.play("crumble", a, 0.8, 1.1 / math.max(b, 0.5))
		if c == "Bramblehog" then
			burstAt(a, Color3.fromRGB(150, 126, 96), 12 * b, 1.1 * b)
			MobFx.leaves(a, 14, 1.4 * b)
			Sfx.play("boarGrunt", a, 0.8, 0.7)
		else
			burstAt(a, Color3.fromRGB(226, 222, 255), 14 * b, 1.2 * b)
		end
	elseif kind == "shock" then
		ringAt(a, b, Color3.fromRGB(255, 140, 90))
		burstAt(a, Color3.fromRGB(200, 196, 190), 30, 2.5)
		Sfx.heavy(a)
		if c == "boss" then
			Sfx.play("rumble", a)
		end
		if c == "boss" then
			MobFx.wardenSlam(a, b)
		end
		local root = rootOf(player)
		if root and (root.Position - a).Magnitude < b * 3 then
			addShake(0.5)
		end
	elseif kind == "shard" and AbilityFx.ready() then
		AbilityFx.shardFall(a, b, Color3.fromRGB(140, 220, 255))
		task.delay(0.2, function()
			Sfx.play("crit", a, 0.9, 0.7)
			Sfx.play("gliss", a, 0.7)
		end)
	elseif kind == "shard" then
		local spike = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.Neon, Color = Color3.fromRGB(140, 220, 255), Size = Vector3.new(1.4, 7, 1.4), CFrame = CFrame.new(a + Vector3.new(0, 40, 0)) * CFrame.Angles(0, 0, math.rad(45)), Parent = fxFolder })
		TweenService:Create(spike, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(a + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(45)) }):Play()
		task.delay(0.2, function()
			Sfx.play("crit", a, 0.9, 0.7)
			Sfx.play("gliss", a, 0.7)
			ringAt(a, b, Color3.fromRGB(140, 220, 255))
			burstAt(a, Color3.fromRGB(180, 230, 255), 18, 1.4)
			TweenService:Create(spike, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			Debris:AddItem(spike, 0.7)
		end)
	elseif kind == "swipe" then
		-- a = boss position, b = where the swipe lands
		local at = b or a
		local sdir = (at - a) * Vector3.new(1, 0, 1)
		if not (sdir.Magnitude > 0.1 and AbilityFx.claw(MobFx.groundBelow(a) or a, sdir, sdir.Magnitude + 6, Color3.fromRGB(140, 225, 255))) then
			ringAt(at, 6, Color3.fromRGB(255, 120, 90))
			MobFx.crescent(at, a, 6, Color3.fromRGB(255, 214, 190))
		end
		Sfx.play("swing", at, 1, 0.6)
		Sfx.play("debris", at, 0.7)
		burstAt(at + Vector3.new(0, 1, 0), Color3.fromRGB(200, 200, 210), 14, 1.6)
		local root = rootOf(player)
		if root and (root.Position - at).Magnitude < 14 then
			addShake(0.4)
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- Movement helpers: short bursts along the ground that stop at walls and island edges.
local moveParams = RaycastParams.new()
moveParams.FilterType = Enum.RaycastFilterType.Exclude
local function safeDistance(root: BasePart, dir: Vector3, want: number): number
	-- dashes pass through enemies, so only terrain and buildings stop them
	local raid = workspace:FindFirstChild("Raid")
	local filter = { player.Character, fxFolder }
	if raid and raid:FindFirstChild("Enemies") then
		table.insert(filter, raid.Enemies)
	end
	moveParams.FilterDescendantsInstances = filter
	-- sweep a ball the width of your body at chest and at knee height, so a tree trunk you would
	-- only clip with a shoulder (or a root at your feet) still stops the dash short of it - running
	-- into it at dash speed is what threw you up into the air
	-- The low sweep rides just above a step's height off the ground under you, not at a fixed depth
	-- below the body: on a small (scaled) character a fixed one sat inside bumpy terrain and "hit" the
	-- ground itself, so dashes and dodges on the Gale Spire's hills sometimes went nowhere. Hits on
	-- walkable slopes, and bumps low enough to step over, don't count as walls.
	local limit = want
	local floor = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), moveParams)
	local floorY = if floor then floor.Position.Y else root.Position.Y - 3
	local knee = math.min(-0.4, floorY + 1.0 + 0.9 - root.Position.Y)
	for _, h in { 0.6, knee } do
		local wall = workspace:Spherecast(root.Position + Vector3.new(0, h, 0), 0.9, dir * (want + 1.5), moveParams)
		if wall and wall.Normal.Y < 0.55 and wall.Position.Y > floorY + 1.1 then
			limit = math.min(limit, math.max(0, wall.Distance - 1.2))
		end
	end
	-- walk the path in steps and stop before the first spot with no ground below
	local safe = 0
	local step = 2
	local d = step
	while d <= limit do
		local p = root.Position + dir * d
		if not workspace:Raycast(p, Vector3.new(0, -14, 0), moveParams) then
			break
		end
		safe = d
		d += step
	end
	return math.min(safe, limit)
end
local burst = require(script.Parent:WaitForChild("CombatBalance")).burst
require(script.Parent.CombatBalance).watch(player)
local function face(root: BasePart, dir: Vector3)
	if dir.Magnitude > 0.1 then
		root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.new(dir.X, 0, dir.Z))
	end
end

-- Where the player means to go right now: the direction they're pressing, else the way they face.
-- The body turns toward a new input over a few frames, so reading its facing on the frame you turn
-- sent abilities off toward where you were facing before.
local function intendedDir(root: BasePart): Vector3
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	local mv = if hum then hum.MoveDirection * Vector3.new(1, 0, 1) else Vector3.zero
	if mv.Magnitude > 0.1 then
		return mv.Unit
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	return if look.Magnitude > 0 then look.Unit else Vector3.zAxis
end

-- Soft lock: the nearest enemy roughly in front (or very close), so swings turn toward it. With
-- `strict`, only enemies inside a cone round `look` count (or ones right against you), so an ability
-- never swings round to one behind you when you've just turned away from it.
local function softTarget(root: BasePart, range: number, look: Vector3?, strict: boolean?): BasePart?
	local raid = workspace:FindFirstChild("Raid")
	local folder = raid and raid:FindFirstChild("Enemies")
	if not folder then
		return nil
	end
	look = look or root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0 then look.Unit else Vector3.zAxis
	local best, bestScore = nil, math.huge
	for _, m in folder:GetChildren() do
		local p = m:IsA("Model") and m.PrimaryPart
		if p and (m:GetAttribute("HP") or 1) > 0 then
			local to = (p.Position - root.Position) * Vector3.new(1, 0, 1)
			local reachExtra = (m:GetAttribute("Radius") or 1.5) - 1.5
			local dist = to.Magnitude - reachExtra
			if dist < range and math.abs(p.Position.Y - root.Position.Y) < 16 then
				local dot = if to.Magnitude > 0.1 then to.Unit:Dot(look) else 1
				local score = dist - dot * (if strict then 10 else 6)
				if score < bestScore and (not strict or dot > 0.45 or dist < 3.5) then
					best, bestScore = p, score
				end
			end
		end
	end
	return best
end

local function combatReady(): boolean
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return player:GetAttribute("Armed") == true and not building and hum ~= nil and hum.Health > 0
end

-- The tree or rock a sword swing would cut on your own island: the nearest one ahead within reach
-- (the server picks the same way). Also drives the glow that marks it.
local function focusNode(root: BasePart): Model?
	if inRaid() then
		return nil
	end
	local mine
	for _, f in workspace.Islands:GetChildren() do
		if f:GetAttribute("OwnerId") == player.UserId then
			mine = f:FindFirstChild("Nodes")
		end
	end
	if not mine then
		return nil
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0 then look.Unit else Vector3.zAxis
	local best, bestScore = nil, math.huge
	for _, m in mine:GetChildren() do
		local p = m:IsA("Model") and m:GetAttribute("NodeId") and m.PrimaryPart
		if p then
			local to = (p.Position - root.Position) * Vector3.new(1, 0, 1)
			local d = to.Magnitude
			if d <= 8.5 and math.abs(p.Position.Y - root.Position.Y) < 12 then
				local dot = if d > 0.1 then to.Unit:Dot(look) else 1
				local score = d - dot * 3
				if (d < 3 or dot > -0.1) and score < bestScore then
					best, bestScore = m, score
				end
			end
		end
	end
	return best
end

-- Attacks: a four-hit chain with buffered input, matching the server's combo timing.
local comboN, lastAttack, nextAttack = 0, 0, 0
-- each strike carries the body a short step forward as the blade lands (none when already on top
-- of the target); the finisher lunges furthest
local STEP = { 1, 1, 0.6, 1.8 }
local stepNext = 0
local GROUND_DUST = Color3.fromRGB(222, 214, 196)
local function impactRing(pos: Vector3, radius: number, color: Color3)
	local ring = new("Part", {
		Shape = Enum.PartType.Cylinder, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		-- a ring of dust kicked out along the ground, not a glowing halo
		Material = Enum.Material.SmoothPlastic, Color = color:Lerp(GROUND_DUST, 0.7), Transparency = 0.45,
		Size = Vector3.new(0.08, 0.6, 0.6), CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), Parent = fxFolder,
	})
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quart), { Size = Vector3.new(0.04, radius * 2, radius * 2), Transparency = 1 }):Play()
	Debris:AddItem(ring, 0.4)
end
-- the moment a swing's blade lands: the whoosh, the step-in, and for the finisher a ground impact
Poses.onHit = function(char: Model, pose)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not pose.combo then
		return
	end
	local finisher = pose.combo == COMBO and not pose.fist
	local mine = char == player.Character
	Sfx.play("swing", root, (if mine then 1 else 0.6) * (if pose.fist then 0.6 else 1), if pose.fist then 1.5 elseif finisher then 0.85 elseif pose.combo == 3 then 1.15 else nil)
	if not mine then
		return
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		return
	end
	look = look.Unit
	if stepNext > 0 then
		-- a short step: stop before walls and never off an edge
		local dist = stepNext
		stepNext = 0
		local wall = workspace:Raycast(root.Position, look * (dist + 1), moveParams)
		if wall then
			dist = math.max(0, wall.Distance - 1.2)
		end
		if dist > 0 and workspace:Raycast(root.Position + look * dist, Vector3.new(0, -14, 0), moveParams) then
			burst(root, look, dist, 0.1)
		end
	end
	if pose == POSES.dashslash then
		-- the running cut: a kick of dust behind and the view widening with the lunge
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), moveParams)
		if hit then
			burstAt(hit.Position - look * 1.2, GROUND_DUST, 6, 0.6)
		end
		Moves.kick(5)
	end
	if finisher then
		local hit = workspace:Raycast(root.Position + look * 2.2, Vector3.new(0, -8, 0), moveParams)
		if hit then
			burstAt(hit.Position, GROUND_DUST, 10, 0.7)
			impactRing(hit.Position + Vector3.new(0, 0.05, 0), 4, Color3.fromRGB(255, 240, 210))
		end
		addShake(0.3)
		Moves.kick(4)
		Sfx.play("slam", root, 0.45, 1.3)
		Sfx.play("smash", root, 0.7)
	end
end
local queuedAttack = 0
local function attack()
	if not combatReady() or isOverGui() then
		return
	end
	local now = os.clock()
	if now < nextAttack then
		if nextAttack - now < 0.3 then
			queuedAttack = now -- buffered: fires as soon as the recovery ends
		end
		return
	end
	queuedAttack = 0
	if now - lastAttack > CC.ComboWindow then
		comboN = 0
	end
	comboN = comboN % COMBO + 1
	lastAttack = now
	nextAttack = now + (if comboN == COMBO then CC.FinisherRecovery else CC.SwingCooldown)
	-- blade sheathed: fists (short, weak, never auto-draws). Out of a run the sword chain opens
	-- with a lunging cut that carries the run's momentum.
	local fist = player:GetAttribute("Drawn") ~= true
	local fromRun = comboN == 1 and Moves.running and not fist
	do
		-- keep the run going while you hold a direction: swinging on the move never stalls you
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not (hum and hum.MoveDirection.Magnitude > 0.5) then
			Moves.breakRun()
		end
	end
	stepNext = if fromRun then 3.6 elseif fist then STEP[comboN] * 0.5 else STEP[comboN]
	local lastCut = false -- the swing's own target is a real monster in its last quarter of health
	local root = rootOf(player)
	local dir = root and root.CFrame.LookVector
	if root then
		-- a locked-on monster takes priority when it is close enough to swing at
		local lockedOn = SwordArts.target()
		local reach = if fist then CC.FistReach else CC.Reach
		local target = if lockedOn and (lockedOn.PrimaryPart.Position - root.Position).Magnitude < reach + 10 then lockedOn.PrimaryPart else softTarget(root, reach + 6)
		if not target then
			local node = if fist then nil else focusNode(root)
			if fist and focusNode(root) and os.clock() - (script:GetAttribute("FistHintAt") or -99) > 6 then
				script:SetAttribute("FistHintAt", os.clock()) -- (no spare top-level local)
				toast("Draw your sword (R) to cut trees and rocks", "info")
			end
			if node and node.PrimaryPart then
				stepNext = 0 -- cutting a tree or rock: plant your feet
				local to = (node.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
				if to.Magnitude > 0.5 then
					dir = to.Unit
					face(root, dir)
				end
			end
		end
		if target then
			local to = (target.Position - root.Position) * Vector3.new(1, 0, 1)
			if to.Magnitude > 0.5 then
				dir = to.Unit
				face(root, dir)
				-- step in when the target is just out of reach
				local gap = to.Magnitude - 2.5 - (target.Parent and target.Parent:GetAttribute("Radius") or 1.5)
				if gap > 1 then
					burst(root, dir, math.min(gap, safeDistance(root, dir, 6)), 0.12)
					stepNext = 0 -- already closed in
				elseif gap < 0 then
					stepNext = 0 -- right on top of it: no step
				end
			end
		end
	end
	-- the finishing cut: one of the two monsters this swing will reach (the same pick the server
	-- makes: nearest first, in front) is a real monster in its last quarter of health
	local folder = workspace:FindFirstChild("Raid") and workspace.Raid:FindFirstChild("Enemies")
	if root and dir and folder and not fist and not fromRun and comboN < COMBO then
		local near = {}
		for _, m in folder:GetChildren() do
			local p = m:IsA("Model") and m.PrimaryPart
			if p and m.Name ~= "Dummy" then
				local to = (p.Position - root.Position) * Vector3.new(1, 0, 1)
				local d = to.Magnitude
				if d <= CC.Reach + (m:GetAttribute("Radius") or 1.5) and math.abs(p.Position.Y - root.Position.Y) < 8
					and (d < 3 or to.Unit:Dot(dir * Vector3.new(1, 0, 1)) > 0.1) then
					table.insert(near, { m = m, d = d })
				end
			end
		end
		table.sort(near, function(x, y)
			return x.d < y.d
		end)
		for i = 1, math.min(2, #near) do
			local hp, top = near[i].m:GetAttribute("HP"), near[i].m:GetAttribute("MaxHP")
			if type(hp) == "number" and type(top) == "number" and top > 0 and hp > 0 and hp <= top * 0.25 then
				lastCut = true
			end
		end
	end
	playPose(player.Character, if fromRun then POSES.dashslash elseif fist then POSES["punch" .. comboN] elseif lastCut then POSES.lastcut else POSES["slash" .. comboN])
	task.spawn(call, "Attack", dir, lastCut)
end
local function eat()
	if not inRaid() then
		return
	end
	act("Eat")()
end

local function moveDir(root: BasePart): (Vector3, number, number)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local mv = hum and hum.MoveDirection or Vector3.zero
	if mv.Magnitude < 0.1 then
		-- no stick input: hop backwards
		return -(root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit, -1, 0
	end
	mv = (mv * Vector3.new(1, 0, 1)).Unit
	local rel = root.CFrame:VectorToObjectSpace(mv)
	return mv, -rel.Z, rel.X
end

local function dodge()
	if not combatReady() then
		return
	end
	local now = os.clock()
	if now < (cdUntil.Dodge or 0) then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	cdUntil.Dodge = now + CC.DodgeCooldown
	local dir, fwd, side = moveDir(root)
	burst(root, dir, safeDistance(root, dir, 11), 0.22)
	playPose(player.Character, dodgePose(fwd, side))
	burstAt(root.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(230, 235, 245), 6, 0.8)
	Sfx.play("dodge", root)
	-- a dodge cancels the swing recovery, so you can attack straight out of it
	nextAttack = math.min(nextAttack, now + 0.2)
	task.spawn(call, "Dodge")
end

local function useAbility(i: number)
	local def = Abilities[i]
	if not def or not combatReady() or not inRaid() then
		return
	end
	if combatLevel() < def.level then
		toast(string.format("%s unlocks at Combat level %d", def.name, def.level), "error")
		return
	end
	local now = os.clock()
	-- one ability at a time: while another ability or art plays out, the press is ignored (no move, no
	-- effect, no cooldown); the server keeps the same rule (Combat.luau reserve)
	if now < (cdUntil[def.id] or 0) or now < (cdUntil.Busy or 0) then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	cdUntil.Busy = now + (def.busy or 0.6)
	cdUntil[def.id] = now + def.cooldown
	local dir = intendedDir(root)
	local lockedOn = SwordArts.target()
	local target = if lockedOn then lockedOn.PrimaryPart else softTarget(root, def.range or def.radius or 12, dir, true)
	if target then
		local to = (target.Position - root.Position) * Vector3.new(1, 0, 1)
		if to.Magnitude > 0.5 then
			dir = to.Unit
		end
	end
	face(root, dir) -- snap round at once: the move leaves in the direction it shows
	playPose(player.Character, POSES[abilityPose[def.id]])
	abilityFx(player, def.id)
	if def.id == "GaleDash" then
		burst(root, dir, safeDistance(root, dir, def.range), 0.24)
	elseif def.id == "Skyfall" then
		root.AssemblyLinearVelocity = Vector3.new(0, 58, 0) + dir * 6
		task.delay(0.45, function()
			if root.Parent then
				root.AssemblyLinearVelocity = Vector3.new(0, -95, 0)
			end
		end)
		task.delay(0.62, function()
			addShake(0.6)
		end)
	end
	nextAttack = math.max(nextAttack, now + 0.25)
	task.spawn(function()
		local ok, msg = call("Ability", def.id, dir)
		if not ok then
			cdUntil[def.id] = 0
			if type(msg) == "string" and msg ~= "busy" then
				toast(msg, "error")
			end
		end
	end)
end

-- Sword arts, drawing the blade and lock-on
local function currentWeapon(): string?
	local w = state and state.gear and state.gear.weapon
	return if w and w ~= "" and (state.inv[w] or 0) > 0 then w else nil
end
local function useArt()
	if not combatReady() then
		return
	end
	local w = currentWeapon()
	local def = w and Config.Arts[w]
	if not def then
		toast("Forge a blade at the Sky Forge to use a sword art", "error")
		return
	end
	local now = os.clock()
	if now < (cdUntil.Art or 0) or now < (cdUntil.Busy or 0) then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	cdUntil.Busy = now + (Config.Combat.ArtBusy or 0.6)
	cdUntil.Art = now + def.cooldown
	cdLength.Art = def.cooldown
	local lockedOn = SwordArts.target()
	local dir = intendedDir(root)
	local tp = if lockedOn then lockedOn.PrimaryPart else softTarget(root, def.range or def.radius or 12, dir, true)
	if tp then
		local to = (tp.Position - root.Position) * Vector3.new(1, 0, 1)
		if to.Magnitude > 0.5 then
			dir = to.Unit
		end
	end
	face(root, dir) -- snap round at once: the art leaves in the direction it shows
	playPose(player.Character, POSES[artPose[def.kind]])
	Sfx.play("swing", root, 1, 0.8)
	nextAttack = math.max(nextAttack, now + 0.45)
	local targetModel = if tp then tp.Parent else nil
	task.spawn(function()
		local ok, msg = call("Art", dir, targetModel)
		if not ok then
			cdUntil.Art = 0
			if type(msg) == "string" and msg ~= "busy" then
				toast(msg, "error")
			end
		end
	end)
end
local function toggleDraw()
	if not combatReady() then
		return
	end
	if not currentWeapon() then
		toast("No blade equipped - forge one at the Sky Forge in the plaza", "error")
		return
	end
	local root = rootOf(player)
	if root then
		Sfx.play(if player:GetAttribute("Drawn") then "chain" else "draw", root, if player:GetAttribute("Drawn") then 0.6 else 1, if player:GetAttribute("Drawn") then 1.4 else nil)
	end
	task.spawn(function()
		local ok, message = call("Draw")
		if not ok then
			warn("Draw rejected", root and root.Position, player:GetAttribute("Armed"), message)
			toast(tostring(message or "Blade unavailable"), "error")
		end
	end)
end
local function toggleLock()
	if combatReady() then
		SwordArts.toggleLock()
	end
end

if CombatContext then
	CombatContext.Attack.Pressed:Connect(attack)
	CombatContext.Eat.Pressed:Connect(eat)
	for name, fn in { Art = useArt, Draw = toggleDraw, Lock = toggleLock } do
		local a = CombatContext:FindFirstChild(name)
		if a then
			a.Pressed:Connect(fn)
		end
	end
	local d = CombatContext:FindFirstChild("Dodge")
	if d then
		d.Pressed:Connect(dodge)
	end
	for i = 1, #Abilities do
		local a = CombatContext:FindFirstChild("Ability" .. i)
		if a then
			a.Pressed:Connect(function()
				useAbility(i)
			end)
		end
	end
end
RunService.Heartbeat:Connect(function()
	if queuedAttack > 0 and os.clock() >= nextAttack then
		if os.clock() - queuedAttack < 0.45 then
			attack()
		else
			queuedAttack = 0
		end
	end
end)

local function refreshCombat()
	local on = inRaid()
	local armed = player:GetAttribute("Armed") == true
	if CombatContext then
		CombatContext.Enabled = armed and not building
	end
	combatPanel.Visible = on
	-- the bar shows whenever the blade is out (dodge works anywhere you're armed; abilities and the
	-- sword art only where there's fighting, and say so)
	abilityBar.Visible = on or (armed and player:GetAttribute("Drawn") == true)
	local input = UserInputService.PreferredInput
	local touch = input == Enum.PreferredInput.Touch
	local pad = input == Enum.PreferredInput.Gamepad
	combatTouch.Visible = armed and touch
	eatBtn.Visible = on
	lockBtn.Visible = on
	-- on touch the Attack/Eat buttons sit above the ability row
	combatTouch.Position = UDim2.new(1, -24, 1, -110)
	local keys = if pad then { "B", "X", "Y", "R1", "L1" } elseif touch then { "", "", "", "", "" } else { "Q", "1", "2", "3", "4" }
	slots.Dodge.key.Text = keys[1]
	for i, a in Abilities do
		slots[a.id].key.Text = keys[i + 1] or ""
	end
	slots.Art.key.Text = keys[5]
	local w = currentWeapon()
	local art = w and Config.Arts[w]
	slots.Art.name.Text = if art then art.name else "Sword Art"
	if art then
		slots.Art.stroke.Color = art.color
	end
	combatHint.Text = if touch
		then string.format("Tap Attack for a 4-hit combo  -  Lock On to stay on one monster  -  Eat (%d food)", foodCount())
		elseif pad then string.format("R2 attack  -  B dodge  -  L1 sword art  -  R3 lock on  -  D-pad left draw  -  D-pad down eat (%d)", foodCount())
		else string.format("Click attack  -  Q dodge  -  4 sword art  -  T lock on  -  R draw/sheathe  -  F eat (%d food)", foodCount())
	eatBtn.Text = string.format("Eat (%d)", foodCount())
end
player:GetAttributeChangedSignal("InRaid"):Connect(refreshCombat)
player:GetAttributeChangedSignal("Armed"):Connect(refreshCombat)
player:GetAttributeChangedSignal("Drawn"):Connect(refreshCombat)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshCombat)
Remotes.State.OnClientEvent:Connect(refreshCombat)

---------------------------------------------------------------------------------------------------
-- Hotbar: your sword, shown as its real model turning slowly in its slot. Pick it (or press R) to
-- draw it; again to sheathe it. It comes out on your island (to cut trees and rocks) and wherever
-- there's fighting, never in the Sky Plaza.
do -- its own scope: the main chunk is near Luau's 200-local limit
	local ToolContext = Inputs:FindFirstChild("ToolContext")
	local hotbar = scaled(new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(64, 64), Parent = gui }, { UI.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center) }))
	local hotSlots = {}
	local HOT = {
		{ id = "blade", label = "Blade", key = "R", pad = "D-L" },
	}
	local function ownedTool(slot: string): string?
		if not state then
			return nil
		end
		if slot == "blade" then
			return currentWeapon()
		end
		local id = state.gear and state.gear[slot]
		if id and id ~= "" and (state.inv[id] or 0) > 0 then
			return id
		end
		return Config.ToolSlots[slot]
	end
	-- show a model in a ViewportFrame, tilted along the slot's diagonal and framed to fit
	local function showModel(vf: ViewportFrame, m: Model)
		for _, c in vf:GetChildren() do
			if not c:IsA("Camera") then
				c:Destroy()
			end
		end
		for _, d in m:GetDescendants() do
			if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Light") then
				d:Destroy()
			end
		end
		local pose = CFrame.Angles(0, math.rad(20), 0) * CFrame.Angles(0, 0, math.rad(-42))
		m:PivotTo(pose)
		m.Parent = vf
		local cf, size = m:GetBoundingBox()
		local cam = vf.CurrentCamera
		local reach = math.max(size.X, size.Y) * 0.5
		cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0, 0, reach / math.tan(math.rad(cam.FieldOfView / 2)) * 1.08 + size.Z), cf.Position)
		-- the slot spins the model about its own middle, not its handle
		m:SetAttribute("Center", cf.Position)
		m:SetAttribute("Pose", pose)
	end
	for i, h in HOT do
		local b = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = C.panel, BackgroundTransparency = 0.15, Size = UDim2.fromOffset(64, 64), LayoutOrder = i, Parent = hotbar }, { UI.corner(12), UI.stroke(0.6, Color3.new(1, 1, 1)) })
		local vf = new("ViewportFrame", { BackgroundTransparency = 1, Ambient = Color3.fromRGB(150, 150, 160), LightColor = Color3.fromRGB(255, 250, 240), LightDirection = Vector3.new(-1, -1.5, -1), Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -8, 1, -14), Parent = b })
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.Parent = vf
		vf.CurrentCamera = cam
		local key = UI.label({ Text = h.key, FontFace = UI.Bold, TextSize = 13, TextColor3 = C.gold, Position = UDim2.fromOffset(6, 3), Size = UDim2.fromOffset(24, 14), ZIndex = 3, Parent = b })
		local name = UI.label({ Text = h.label, FontFace = UI.Bold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.5, Position = UDim2.new(0, 0, 1, -15), Size = UDim2.new(1, 0, 0, 13), ZIndex = 3, Parent = b })
		local lock = new("Frame", { Visible = false, BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = b }, { UI.corner(12) })
		hotSlots[h.id] = { button = b, vf = vf, key = key, name = name, lock = lock, stroke = b:FindFirstChildOfClass("UIStroke"), shown = nil }
	end

	local function holding(slot: string): boolean
		if slot == "blade" then
			return player:GetAttribute("Drawn") == true
		end
		return player:GetAttribute("Held") == slot
	end
	local function refreshHotbar()
		local fight = inRaid()
		local input = UserInputService.PreferredInput
		local touch = input == Enum.PreferredInput.Touch
		local pad = input == Enum.PreferredInput.Gamepad
		-- in a fight the health bar takes the bottom centre: sit just above it
		hotbar.Position = UDim2.new(0.5, 0, 1, if fight then -92 else -16)
		hotbar.Visible = not building and state ~= nil
		for _, h in HOT do
			local s = hotSlots[h.id]
			local id = ownedTool(h.id)
			if id ~= s.shown then
				s.shown = id
				if id then
					local ok, m = pcall(if h.id == "blade" then Models.weapon else Models.harvestTool, id)
					if ok and m then
						showModel(s.vf, m)
					end
				else
					showModel(s.vf, Instance.new("Model"))
				end
				s.name.Text = if h.id == "blade" and id then Config.Items[id].name else h.label
			end
			local usable = player:GetAttribute("Armed") == true and id ~= nil
			s.lock.Visible = not usable
			s.key.Text = if touch then "" elseif pad then h.pad else h.key
			if not usable then
				s.key.Text = ""
			end
			local on = holding(h.id)
			s.stroke.Color = if on then C.gold else Color3.new(1, 1, 1)
			s.stroke.Thickness = if on then 2.5 else 1
			s.stroke.Transparency = if on then 0 else 0.6
			s.button.BackgroundColor3 = if on then C.panel2 else C.panel
		end
		if ToolContext then
			ToolContext.Enabled = false -- R (CombatContext) draws the blade now
		end
	end

	local function useHotbar(slot: string)
		if building then
			return
		end
		local root = rootOf(player)
		if slot == "blade" then
			if player:GetAttribute("Armed") ~= true then
				toast("The Sky Plaza is a peaceful place - draw your blade on your island or out in the wilds", "error")
				return
			end
			toggleDraw()
			return
		end
		if inRaid() then
			toast("Tools stay packed in a fight - draw your blade instead", "error")
			return
		end
		if root then
			Sfx.play("click", nil, 0.8, if holding(slot) then 0.8 else 1.1)
		end
		task.spawn(function()
			local ok, msg = call("Hold", slot)
			if not ok and type(msg) == "string" then
				toast(msg, "error")
			end
		end)
	end
	for _, h in HOT do
		hotSlots[h.id].button.Activated:Connect(function()
			useHotbar(h.id)
		end)
	end
	if ToolContext then
		ToolContext.Enabled = false
		for i, h in HOT do
			local a = ToolContext:FindFirstChild("Tool" .. i)
			if a then
				a.Pressed:Connect(function()
					useHotbar(h.id)
				end)
			end
		end
	end
	for _, attr in { "Held", "Drawn", "InRaid", "Armed" } do
		player:GetAttributeChangedSignal(attr):Connect(refreshHotbar)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHotbar)
	Remotes.State.OnClientEvent:Connect(function()
		task.defer(refreshHotbar)
	end)
	-- slow turn of the held item's model so the bar feels alive
	local lastBuilding = nil
	RunService.RenderStepped:Connect(function()
		if lastBuilding ~= building then
			lastBuilding = building
			refreshHotbar()
		end
		if not hotbar.Visible then
			return
		end
		local t = os.clock()
		for id, s in hotSlots do
			local m = s.vf:FindFirstChildOfClass("Model")
			local c, pose = m and m:GetAttribute("Center"), m and m:GetAttribute("Pose")
			if c and pose then
				local spin = if holding(id) then t * 1.6 else math.sin(t * 0.8) * 0.25
				m:PivotTo(CFrame.new(c) * CFrame.Angles(0, spin, 0) * CFrame.new(-c) * pose)
			end
		end
	end)
	task.defer(refreshHotbar)
end

-- ability bar cooldowns and locks
RunService.RenderStepped:Connect(function()
	if not abilityBar.Visible then
		return
	end
	local now = os.clock()
	local lvl = combatLevel()
	local battle = inRaid()
	for id, s in slots do
		local def = nil
		for _, a in Abilities do
			if a.id == id then
				def = a
			end
		end
		local locked = def ~= nil and lvl < def.level
		if id == "Art" then
			local w = currentWeapon()
			locked = not (w and Config.Arts[w])
		end
		local away = not locked and not battle and id ~= "Dodge"
		locked = locked or away
		s.lock.Visible = locked
		if locked then
			s.lock.Text = if away then "In battle" elseif id == "Art" then "No blade" else "Lv " .. def.level
			s.shade.Size = UDim2.fromScale(1, 1)
			s.cd.Text = ""
		else
			local left = (cdUntil[id] or 0) - now
			-- another ability is playing out: this one waits, dimmed, until it's over
			local waiting = id ~= "Dodge" and left <= 0 and (cdUntil.Busy or 0) > now
			if left > 0 then
				s.shade.Size = UDim2.fromScale(1, math.clamp(left / cdLength[id], 0, 1))
				s.cd.Text = if left >= 1 then tostring(math.ceil(left)) else string.format("%.1f", left)
			elseif waiting then
				s.shade.Size = UDim2.fromScale(1, 1)
				s.cd.Text = ""
			else
				s.shade.Size = UDim2.fromScale(1, 0)
				s.cd.Text = ""
			end
		end
		s.stroke.Transparency = if locked or (cdUntil[id] or 0) > now or (id ~= "Dodge" and (cdUntil.Busy or 0) > now) then 0.7 else 0.2
	end
end)

RunService.Heartbeat:Connect(function()
	if CombatContext then
		CombatContext.Enabled = player:GetAttribute("Armed") == true and not building
	end
	local raid = workspace:FindFirstChild("Raid")
	local bossModel = raid and raid:FindFirstChild("Enemies") and raid.Enemies:FindFirstChild("Boss")
	local myRoot = rootOf(player)
	local show = bossModel ~= nil and inRaid() and (bossModel:GetAttribute("HP") or 0) > 0 and bossModel.PrimaryPart ~= nil and myRoot ~= nil and (bossModel.PrimaryPart.Position - myRoot.Position).Magnitude < 140
	if not show then
		-- the Moonwell Sanctum's bosses (the Lotus Knight): SanctumBloom points workspace.Sanctum.Boss at the model
		local sb = workspace:FindFirstChild("Sanctum")
		local ref = sb and sb:FindFirstChild("Boss") :: ObjectValue?
		local m = ref and ref.Value :: Model?
		if m and m.Parent and m.PrimaryPart and myRoot and (m:GetAttribute("HP") or 0) > 0 and (m.PrimaryPart.Position - myRoot.Position).Magnitude < 90 then
			bossModel, show = m, true
		end
	end
	if not show then
		-- Moonveil's world boss, the Midnight Drake (server/DrakeBoss.luau)
		local wb = workspace:FindFirstChild("WorldBoss") :: ObjectValue?
		local m = wb and wb.Value :: Model?
		if m and m.Parent and m.PrimaryPart and myRoot and (m:GetAttribute("HP") or 0) > 0 and (m.PrimaryPart.Position - myRoot.Position).Magnitude < 110 then
			bossModel, show = m, true
		end
	end
	bossBar.update(bossModel, show)
	toastHolder.Position = UDim2.new(0.5, 0, 0, if show then 98 else 12)
end)

-- animate spinning gems on the raid island too
task.spawn(function()
	local raid = workspace:WaitForChild("Raid", 30)
	if raid then
		for _, d in raid:GetDescendants() do
			watch(d)
		end
		raid.DescendantAdded:Connect(watch)
	end
end)

---------------------------------------------------------------------------------------------------
-- Strike meter: mining and chopping. A marker sweeps the bar; strike inside the green zone for a
-- Good hit, inside the gold centre for a Perfect (double damage, builds a combo that raises gem odds).
do
	local StrikeContext = Inputs:WaitForChild("StrikeContext", 10)
	local strikePanel = scaled(UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(420, 150), Parent = gui }))
	local strikeTitle = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 18, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -60, 0, 22), Parent = strikePanel })
	local strikeTool = UI.label({ Text = "", TextSize = 13, TextColor3 = C.sub, Position = UDim2.fromOffset(14, 30), Size = UDim2.new(1, -60, 0, 16), Parent = strikePanel })
	UI.button("X", C.panel2, function()
		act("StopStrike")()
	end, { Size = UDim2.fromOffset(32, 32), Position = UDim2.new(1, -42, 0, 10), TextColor3 = C.text, Parent = strikePanel })
	local nodeHpBack = new("Frame", { BackgroundColor3 = Color3.fromRGB(30, 36, 48), BorderSizePixel = 0, Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -28, 0, 8), Parent = strikePanel }, { UI.corner(4) })
	local nodeHpFill = new("Frame", { BackgroundColor3 = Color3.fromRGB(240, 196, 110), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = nodeHpBack }, { UI.corner(4) })
	local track = new("Frame", { BackgroundColor3 = Color3.fromRGB(24, 28, 38), BorderSizePixel = 0, Position = UDim2.fromOffset(14, 70), Size = UDim2.new(1, -28, 0, 30), ClipsDescendants = true, Parent = strikePanel }, { UI.corner(8) })
	local goodZone = new("Frame", { BackgroundColor3 = Color3.fromRGB(90, 190, 110), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.25, 1), Parent = track })
	local perfectZone = new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 214, 90), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.07, 1), Parent = track })
	local marker = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 5, 1, 8), Position = UDim2.fromScale(0, 0.5), ZIndex = 3, Parent = track }, { UI.corner(2) })
	local strikeResult = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 106), Size = UDim2.new(1, 0, 0, 22), Parent = strikePanel })
	local strikeHint = UI.label({ Text = "", TextSize = 13, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 128), Size = UDim2.new(1, 0, 0, 16), Parent = strikePanel })
	local strikeBtn = scaled(UI.button("Strike!", C.gold, nil, { Visible = false, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -160), Size = UDim2.fromOffset(120, 70), TextSize = 22, Parent = gui }))
	if StrikeContext then
		StrikeContext.Enabled = false
		local b = StrikeContext.Strike:FindFirstChild("Touch")
		if b then
			b.UIButton = strikeBtn
		end
	end

	local striking = nil
	local strikeRng = Random.new()
	local function newZone()
		if striking then
			striking.center = strikeRng:NextNumber(0.18, 0.82)
			goodZone.Position = UDim2.fromScale(striking.center, 0)
			perfectZone.Position = UDim2.fromScale(striking.center, 0)
		end
	end
	local function endStrike()
		striking = nil
		strikePanel.Visible = false
		strikeBtn.Visible = false
		if StrikeContext then
			StrikeContext.Enabled = false
		end
	end
	local function markerX(): number
		local u = ((os.clock() - striking.t0) / striking.sweep) % 2
		return if u < 1 then u else 2 - u
	end
	local function doStrike()
		local s = striking
		if not s or building or os.clock() - s.last < 0.3 then
			return
		end
		s.last = os.clock()
		local d = math.abs(markerX() - s.center)
		local quality = if d <= s.perfect / 2 then "perfect" elseif d <= s.good / 2 then "good" else "miss"
		if quality == "perfect" then
			s.combo += 1
			strikeResult.Text = if s.combo > 1 then string.format("PERFECT  x%d", s.combo) else "PERFECT!"
			strikeResult.TextColor3 = C.gold
		elseif quality == "good" then
			s.combo = 0
			strikeResult.Text = "Good"
			strikeResult.TextColor3 = C.good
		else
			s.combo = 0
			strikeResult.Text = "Glancing blow"
			strikeResult.TextColor3 = C.sub
		end
		playSwing(player)
		newZone()
		task.spawn(function()
			local ok, hp = call("Strike", quality)
			if ok and striking == s and hp then
				nodeHpFill.Size = UDim2.fromScale(math.clamp(hp / s.max, 0, 1), 1)
			end
		end)
	end
	if StrikeContext then
		StrikeContext.Strike.Pressed:Connect(function()
			if UserInputService.PreferredInput ~= Enum.PreferredInput.Touch and isOverGui() then
				return
			end
			doStrike()
		end)
	end
	RunService.RenderStepped:Connect(function()
		if striking then
			marker.Position = UDim2.fromScale(markerX(), 0.5)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not root or (root.Position - striking.pos).Magnitude > 16 then
				endStrike()
				act("StopStrike")()
			end
		end
	end)

	local chipColors = { Tree = Color3.fromRGB(176, 130, 84), Rock = Color3.fromRGB(170, 172, 180), Crop = Color3.fromRGB(150, 200, 90) }
	-- the tree or rock your next swing will cut glows, with its name and health above it
	local glow = new("Highlight", { FillColor = Color3.fromRGB(255, 236, 170), FillTransparency = 0.82, OutlineColor = Color3.fromRGB(255, 220, 130), OutlineTransparency = 0.05, DepthMode = Enum.HighlightDepthMode.Occluded, Enabled = false, Parent = workspace })
	local tag = new("BillboardGui", { Enabled = false, AlwaysOnTop = true, Size = UDim2.fromOffset(150, 36), StudsOffsetWorldSpace = Vector3.new(0, 4, 0), LightInfluence = 0, Parent = player:WaitForChild("PlayerGui") })
	local tagName = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.4, Size = UDim2.new(1, 0, 0, 18), Parent = tag })
	local tagBack = new("Frame", { BackgroundColor3 = Color3.fromRGB(30, 30, 36), BackgroundTransparency = 0.2, BorderSizePixel = 0, Position = UDim2.new(0.15, 0, 0, 22), Size = UDim2.new(0.7, 0, 0, 7), Parent = tag }, { UI.corner(4) })
	local tagFill = new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 210, 110), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = tagBack }, { UI.corner(4) })
	local focused = nil
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < 0.08 then
			return
		end
		since = 0
		local root = rootOf(player)
		local m = if root and not building and player:GetAttribute("Drawn") == true then focusNode(root) else nil
		if m ~= focused then
			focused = m
			glow.Adornee = m
			glow.Enabled = m ~= nil
			tag.Adornee = m and m.PrimaryPart
			tag.Enabled = m ~= nil
			if m then
				local rich = m:GetAttribute("Rich") == true
				tagName.Text = m:GetAttribute("Label") or ""
				tagName.TextColor3 = if rich then C.gold else Color3.new(1, 1, 1)
				local _, size = m:GetBoundingBox()
				tag.StudsOffsetWorldSpace = Vector3.new(0, if m:GetAttribute("Kind") == "Tree" then 5 else math.min(size.Y, 6) * 0.5 + 2.2, 0)
			end
		end
		if m then
			tagFill.Size = UDim2.fromScale(math.clamp((m:GetAttribute("HP") or 1) / (m:GetAttribute("MaxHP") or 1), 0, 1), 1)
		end
	end)
	-- a struck tree or rock shudders
	local function shudder(m: Model?, strong: boolean)
		if not m or not m.Parent or m:GetAttribute("Shaking") then
			return
		end
		m:SetAttribute("Shaking", true)
		local home = m:GetPivot()
		task.spawn(function()
			local amp = if strong then 0.035 else 0.02
			for i = 1, 8 do
				if not m.Parent then
					return
				end
				local k = (1 - i / 8) * amp
				m:PivotTo(home * CFrame.Angles(math.sin(i * 2.4) * k, 0, math.cos(i * 2.1) * k))
				task.wait(0.025)
			end
			if m.Parent then
				m:PivotTo(home)
				m:SetAttribute("Shaking", nil)
			end
		end)
	end

	Remotes.Gather.OnClientEvent:Connect(function(kind, a, b, c, d, e)
		if kind == "start" then
			striking = { sweep = a.sweep, good = a.good, perfect = a.perfect, max = a.max, pos = a.pos, t0 = os.clock(), last = 0, combo = 0, center = 0.5 }
			strikeTitle.Text = (if a.rich then "Rich " else "") .. a.name
			strikeTitle.TextColor3 = if a.rich then C.gold else C.text
			strikeTool.Text = "Using " .. a.tool
			nodeHpFill.Size = UDim2.fromScale(math.clamp(a.hp / a.max, 0, 1), 1)
			goodZone.Size = UDim2.fromScale(a.good, 1)
			perfectZone.Size = UDim2.fromScale(a.perfect, 1)
			strikeResult.Text = ""
			local input = UserInputService.PreferredInput
			strikeHint.Text = if input == Enum.PreferredInput.Touch then "Tap Strike when the marker is in the gold" elseif input == Enum.PreferredInput.Gamepad then "Press A when the marker is in the gold" else "Click or press Space when the marker is in the gold"
			newZone()
			strikePanel.Visible = true
			strikeBtn.Visible = input == Enum.PreferredInput.Touch
			if StrikeContext then
				StrikeContext.Enabled = true
			end
		elseif kind == "stop" or kind == "done" then
			if kind == "done" and striking then
				strikeResult.Text = string.format("Broken! %d / %d perfect", a, b)
				if striking.pos then
					Sfx.play(if strikeTitle.Text:find("Tree") then "foliage" else "crumble", striking.pos)
				end
				task.delay(0.25, endStrike)
			else
				endStrike()
			end
		elseif kind == "hit" then
			burstAt(a + Vector3.new(0, if b == "Tree" then 3 else 1, 0), chipColors[b] or chipColors.Rock, if c == "perfect" then 10 else 5, 0.35)
			local vol = if d == player then 1 else 0.6
			if b == "Tree" or b == "Crop" then
				Sfx.play("chop", a, vol)
				if b == "Crop" then
					Sfx.play("foliage", a, 0.6 * vol, 1.2)
				end
				if c == "perfect" then
					Sfx.play("rustle", a + Vector3.new(0, 6, 0), vol)
				end
			else
				Sfx.play("mine", a, vol)
			end
			if c == "perfect" then
				Sfx.play("crit", a, 0.35 * vol, 1.4)
			end
			shudder(e, c == "perfect")
			if e == focused then
				glow.FillTransparency = 0.45
				task.delay(0.08, function()
					glow.FillTransparency = 0.82
				end)
			end
		elseif kind == "broke" then
			Sfx.play(if b == "Tree" or b == "Crop" then "foliage" else "crumble", a)
			if b == "Crop" then
				Sfx.play("level", a, 0.6)
				burstAt(a + Vector3.new(0, 2, 0), Color3.fromRGB(255, 220, 110), 40, 0.7)
				addShake(0.3)
			end
			burstAt(a + Vector3.new(0, if b == "Tree" then 4 else 1.5, 0), chipColors[b] or chipColors.Rock, 26, 0.55)
			ringAt(a + Vector3.new(0, 0.2, 0), 6, chipColors[b] or chipColors.Rock)
		elseif kind == "gem" then
			toast("Rare find: " .. a .. "!", "reward")
			burstAt(b + Vector3.new(0, 2, 0), Color3.fromRGB(255, 230, 140), 24, 0.6)
		elseif kind == "burst" then
			burstAt(a, b, c, 0.6)
			Sfx.play("rustle", a, 0.7)
		elseif kind == "streak" then
			-- a = streak level, b = node position, c = max level
			local top = a >= c
			worldText(b + Vector3.new(0, 7, 0), if top then "IN THE ZONE  x" .. a else "Streak x" .. a, if top then Color3.fromRGB(255, 200, 80) else Color3.fromRGB(190, 240, 150), if top then 30 else 22 + a * 2)
			Sfx.play("chime", nil, 0.35 + a * 0.08, 0.9 + a * 0.08)
			if top then
				burstAt(b + Vector3.new(0, 3, 0), Color3.fromRGB(255, 214, 110), 20, 0.5)
			end
		elseif kind == "water" then
			burstAt(a + Vector3.new(0, 1.5, 0), Color3.fromRGB(130, 190, 255), 12, 0.4)
			Sfx.play("splash", a)
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Side buttons and startup
GameMenu.addTab("Bag", "your items", 1, function()
	openWindow("Bag")
end)
GameMenu.addTab("Skills", "levels and secrets", 2, function()
	openWindow("Skills")
end)
dailyBadge = select(3, GameMenu.addTab("Daily", "today's tasks", 3, function()
	openWindow("Daily")
end))
GameMenu.addTab("Journal", "creatures and finds", 4, function()
	openWindow("Journal")
end)
GameMenu.addTab("Wardrobe", "change your look", 5, function()
	openWindow("Wardrobe") -- (an action: the book closes, the camera swings round to face you)
end, "action")
GameMenu.addTab("Build", "on your island (B)", 6, function()
	setBuilding(not building)
end, "action")
GameMenu.addTab("Store", "patron passes", 7, function()
	openWindow("Store")
end)

---------------------------------------------------------------------------------------------------
-- Clock, bottom-left: time of day with a sun that sets into a moon
do
	local clockPanel = scaled(UI.panel({ Name = "Clock", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.fromOffset(150, 46), BackgroundTransparency = 0.15, Parent = gui }))
	if UserInputService.TouchEnabled then
		clockPanel.Position = UDim2.new(0, 12, 1, -200) -- clear of the thumbstick
	end
	local sky = new("Frame", { BackgroundColor3 = Color3.fromRGB(120, 170, 230), BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(32, 32), Parent = clockPanel }, { UI.corner(16) })
	local sunDisc = new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 214, 110), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), Parent = sky }, { UI.corner(7) })
	local bite = new("Frame", { BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 12), Parent = sunDisc }, { UI.corner(6) })
	local clockText = UI.label({ Text = "12:00", FontFace = UI.Bold, TextSize = 19, Position = UDim2.fromOffset(48, 4), Size = UDim2.new(1, -54, 0, 22), Parent = clockPanel })
	local clockSub = UI.label({ Text = "Day", TextSize = 13, TextColor3 = C.sub, Position = UDim2.fromOffset(48, 24), Size = UDim2.new(1, -54, 0, 16), Parent = clockPanel })
	local daySky, duskSky, nightSky = Color3.fromRGB(120, 170, 230), Color3.fromRGB(236, 142, 108), Color3.fromRGB(28, 36, 74)
	local function updateClock()
		local t = game:GetService("Lighting").ClockTime
		local h = math.floor(t)
		local m = math.floor((t - h) * 60)
		clockText.Text = string.format("%d:%02d %s", (h - 1) % 12 + 1, m, if h < 12 then "AM" else "PM")
		local night = t < 5.5 or t >= 18.5
		clockSub.Text = if t >= 5 and t < 7 then "Dawn" elseif t >= 17 and t < 19 then "Dusk" elseif night then "Night" else "Day"
		-- the disc arcs across the little sky: the sun by day, the moon by night
		local arc = if night then ((t - 18.5) % 24) / 11 else (t - 5.5) / 13
		arc = math.clamp(arc, 0, 1)
		sunDisc.Position = UDim2.fromOffset(4 + arc * 24, 24 - math.sin(arc * math.pi) * 14)
		sunDisc.BackgroundColor3 = if night then Color3.fromRGB(226, 232, 250) else Color3.fromRGB(255, 214, 110)
		local skyC = if night then nightSky elseif clockSub.Text == "Day" then daySky else duskSky
		sky.BackgroundColor3 = skyC
		bite.Visible = night -- a crescent: the sky colour eats one side of the moon
		bite.BackgroundColor3 = skyC
		bite.Position = UDim2.fromOffset(10, 4)
	end
	game:GetService("Lighting"):GetPropertyChangedSignal("ClockTime"):Connect(updateClock)
	updateClock()

	-- updrafts (the Fallen Star's rock): the character is ours to move, so the push happens here
	local lastLift = 0
	local function hookUpdraft(d)
		if d:IsA("BasePart") and d.Name == "Updraft" then
			d.Touched:Connect(function(hit)
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				local push = d:GetAttribute("Push")
				if root and typeof(push) == "Vector3" and hit:IsDescendantOf(char) and os.clock() - lastLift > 1 then
					lastLift = os.clock()
					root.AssemblyLinearVelocity = push
					Sfx.play("dodge")
					-- Use the same wall stop as combat so lift cannot keep pushing into a cliff.
					local flat = push * Vector3.new(1, 0, 1)
					burst(root, flat, flat.Magnitude * 0.55, 0.55)
				end
			end)
		end
	end
	for _, d in workspace:GetDescendants() do
		hookUpdraft(d)
	end
	workspace.DescendantAdded:Connect(hookUpdraft)

	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()
	hintText()
	toast("Welcome to Nimbara! Chop trees, mine rocks, plant crops and build your sky island.", "level")
end


-- (Claude, task 013) Studio-only test hook: automated playtests swing through the same attack() a click runs
if RunService:IsStudio() then
	local dev = Instance.new("BindableFunction")
	dev.Name = "DevCombat"
	dev.OnInvoke = function(what: string)
		if what == "attack" then
			attack()
			return true
		elseif what == "lock" then
			SwordArts.toggleLock()
			return SwordArts.target() ~= nil
		end
		return false
	end
	dev.Parent = player
end
