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
local UI = require(script.Parent:WaitForChild("UI"))
local Remotes = Nimbara:WaitForChild("Remotes")
local Request = Remotes:WaitForChild("Request")
local Inputs = ReplicatedStorage:WaitForChild("Inputs")
local new, C = UI.new, UI.Colors

task.spawn(function()
	for _ = 1, 10 do
		if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false) then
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
	local s = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.6, 1.15)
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
local function toast(text: string, kind: string?)
	toastOrder += 1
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
local coinIcon = UI.icon("coin", 20)
coinIcon.Parent = currencyRow
local coinLabel = UI.label({ Text = "0", FontFace = UI.Bold, TextSize = 22, Size = UDim2.fromOffset(100, 26), Parent = currencyRow })
local shardIcon = UI.icon("shard", 24)
shardIcon.Parent = currencyRow
local shardLabel = UI.label({ Text = "0", FontFace = UI.Bold, TextSize = 22, TextColor3 = C.shard, Size = UDim2.fromOffset(60, 26), Parent = currencyRow })

local skillRows = {}
for i, skill in Config.Skills do
	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = i, Parent = statsCard })
	UI.label({ Text = skill, FontFace = UI.Bold, TextSize = 15, Size = UDim2.new(0.6, 0, 0, 16), Parent = row })
	local lv = UI.label({ Text = "Lv 1", TextSize = 15, TextColor3 = Config.SkillInfo[skill].color, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0.4, 0, 0, 16), Position = UDim2.fromScale(0.6, 0), Parent = row })
	local bar, fill = UI.bar(Config.SkillInfo[skill].color, { Size = UDim2.new(1, 0, 0, 10), Position = UDim2.fromOffset(0, 21), Parent = row })
	skillRows[skill] = { lv = lv, fill = fill, bar = bar, row = row }
end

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
		floatText(r.row, "+" .. amount .. " XP", Config.SkillInfo[skill].color)
	end
end)

---------------------------------------------------------------------------------------------------
-- Side buttons (right)
local side = scaled(new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.45, 0), Size = UDim2.fromOffset(84, 360), Parent = gui }, { UI.list(nil, 10, Enum.HorizontalAlignment.Right) }))
local function sideButton(textValue: string, hint: string, order: number, onClick)
	local b = new("TextButton", { Text = "", AutoButtonColor = true, BackgroundColor3 = C.panel, BackgroundTransparency = 0.12, Size = UDim2.fromOffset(78, 64), LayoutOrder = order, Parent = side }, { UI.corner(14), UI.stroke() })
	UI.label({ Text = textValue, FontFace = UI.Bold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 14), Parent = b })
	local h = UI.label({ Name = "Hint", Text = hint, TextSize = 13, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 38), Parent = b })
	local dot = new("Frame", { Name = "Badge", Visible = false, BackgroundColor3 = C.bad, Size = UDim2.fromOffset(12, 12), Position = UDim2.new(1, -16, 0, 4), Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	b.Activated:Connect(onClick)
	return b, h, dot
end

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
	for _, id in Config.ItemOrder do
		local n = state.inv[id] or 0
		if n > 0 and Config.Items[id].sell > 0 then
			any = true
			local def = Config.Items[id]
			total += n * def.sell
			local r = row()
			rowText(r, string.format("%s  x%d", def.name, n), string.format("%d coins each", def.sell), def.color)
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
	note(string.format("Water growing crops to skip part of their growth. Compost (%d in your bag, craft it at the workbench) is worked in when you plant: +1 yield. Care raises the chance of Silver and Golden harvests.", state.inv.Compost or 0))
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
		rowText(r, id, if locked then "Unlocks at Farming " .. def.level else string.format("%s  -  %d-%d %s  -  sells %d each", UI.fmtTime(def.grow), def.yield[1], def.yield[2], id, item.sell), if locked then C.sub else item.color)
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
	windowTitle.Text = "Sky Islands"
	windowSub.Text = "Visit the other islands in this server, or head to the Sky Plaza."
	local r = row(50)
	r.BackgroundTransparency = 1
	rowButtons(r, { { "Go Home", act("Home"), C.good, 74 }, { "Sky Plaza", act("Plaza"), C.panel2, 80 }, { "Gale Spire", act("Travel", "Raid"), Color3.fromRGB(150, 120, 230), 86 } })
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
				rowText(rr, info.name .. "'s Island", string.format("Tier %d  -  %d build pieces", info.tier, info.pieces))
				rowButtons(rr, { { "Visit", act("Visit", info.userId), C.accent } })
			end
		end
		if others == 0 then
			note("No one else is here yet. Invite friends to join your server to visit each other's islands!")
		end
	end)
end

menus.Bag = function()
	windowTitle.Text = "Bag"
	local s = state.stats
	windowSub.Text = string.format("Bag %d / %d   -   rocks %d  -  trees %d  -  fish %d  -  harvests %d", Config.bagUsed(state.inv), Config.Bag[state.bag or 1].size, s.mined, s.chopped, s.fished, s.harvested)
	-- tools in use
	local tr = row(56)
	local names = {}
	for _, slot in { "pick", "axe", "rod" } do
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

Remotes.State.OnClientEvent:Connect(function(s)
	state = s
	refreshHUD()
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
local fishPanel = scaled(UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -170), Size = UDim2.fromOffset(340, 120), Parent = gui }))
local fishText = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 28), Parent = fishPanel })
local fishBtn = UI.button("Reel in!", C.gold, nil, { Size = UDim2.fromOffset(150, 46), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, -40, 0, 56), TextSize = 20, Parent = fishPanel })
UI.button("Stop", C.panel2, function()
	FishContext.Enabled = false
	fishPanel.Visible = false
	act("CancelFish")()
end, { Size = UDim2.fromOffset(70, 46), AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0.5, 42, 0, 56), TextColor3 = C.text, Parent = fishPanel })
local touchReel = FishContext.Reel:FindFirstChild("Touch")
if touchReel then
	touchReel.UIButton = fishBtn
end
local fishToken = 0
local fishing = false
local biteAt = 0

local function reel()
	if not fishing then
		return
	end
	fishing = false
	FishContext.Enabled = false
	fishText.Text = "Reeling..."
	act("Reel")()
end
FishContext.Reel.Pressed:Connect(reel)

Remotes.Fishing.OnClientEvent:Connect(function(kind, a, b)
	if kind == "cast" then
		fishToken += 1
		local token = fishToken
		fishing = true
		biteAt = os.clock() + a
		FishContext.Enabled = true
		if building then
			setBuilding(false)
		end
		fishPanel.Visible = true
		fishText.Text = "Waiting for a bite..."
		fishText.TextColor3 = C.text
		fishBtn.BackgroundColor3 = Color3.fromRGB(70, 78, 92)
		task.delay(a, function()
			if token == fishToken and fishing then
				fishText.Text = "BITE! Reel in now!"
				fishText.TextColor3 = C.gold
				fishBtn.BackgroundColor3 = C.gold
			end
		end)
		task.delay(a + b + 0.7, function()
			if token == fishToken and fishing then
				reel()
			end
		end)
	elseif kind == "result" then
		fishing = false
		FishContext.Enabled = false
		fishPanel.Visible = false
		toast(a, if b then "gain" else "error")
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
	elseif d:IsA("BasePart") and (d:GetAttribute("Spin") or d:GetAttribute("Bob")) then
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
		if p:GetAttribute("Spin") then
			p.CFrame = CFrame.new(base.Position + Vector3.new(0, math.sin(t * 1.5) * 0.4, 0)) * CFrame.Angles(0, t * 0.8, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45))
		else
			local dip = if fishing and t >= biteAt then -0.9 + math.sin(t * 18) * 0.3 else math.sin(t * 2.5) * 0.25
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
local combatHint = UI.label({ Text = "", TextSize = 14, TextColor3 = C.sub, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 0, 20), Parent = combatPanel })
local combatTouch = scaled(new("Frame", { Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -150), Size = UDim2.fromOffset(120, 140), Parent = gui }, { UI.list(nil, 10, Enum.HorizontalAlignment.Right) }))
local attackBtn = UI.button("Attack", C.bad, nil, { Size = UDim2.fromOffset(110, 64), TextSize = 20, LayoutOrder = 1, Parent = combatTouch })
local eatBtn = UI.button("Eat", C.good, nil, { Size = UDim2.fromOffset(110, 44), LayoutOrder = 2, Parent = combatTouch })
if CombatContext then
	CombatContext.Enabled = false
	for btn, name in { [attackBtn] = "Attack", [eatBtn] = "Eat" } do
		local b = CombatContext[name]:FindFirstChild("Touch")
		if b then
			b.UIButton = btn
		end
	end
end

local bossBar = scaled(UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(560, 54), Parent = gui }))
local bossName = UI.label({ Text = "", FontFace = UI.Bold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 20), Parent = bossBar })
local bossBack = new("Frame", { BackgroundColor3 = Color3.fromRGB(40, 30, 40), BorderSizePixel = 0, Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 16), Parent = bossBar }, { UI.corner(6) })
local bossFill = new("Frame", { BackgroundColor3 = Color3.fromRGB(150, 220, 255), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = bossBack }, { UI.corner(6) })
local hurtFlash = new("Frame", { BackgroundColor3 = Color3.fromRGB(200, 30, 30), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = -5, Parent = gui })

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

-- Swing: override the right shoulder after the animator runs, for a short overhead-to-forward arc.
local swings: { [Model]: number } = {}
RunService.Stepped:Connect(function()
	local now = os.clock()
	for char, start in swings do
		local t = (now - start) / 0.32
		local upper = char.Parent and char:FindFirstChild("RightUpperArm")
		local shoulder = upper and upper:FindFirstChild("RightShoulder")
		if t >= 1 or not shoulder then
			swings[char] = nil
		elseif shoulder:IsA("Motor6D") then
			local a = if t < 0.35 then t / 0.35 * 2.4 else 2.4 - (t - 0.35) / 0.65 * 3.4
			shoulder.Transform = CFrame.Angles(a, 0, -0.3 * math.sin(t * math.pi))
		end
	end
end)
local function playSwing(p: Player)
	if p.Character then
		swings[p.Character] = os.clock()
	end
end

-- Floating numbers and effects in the world (client-side only).
local fxFolder = new("Folder", { Name = "NimbaraFX", Parent = workspace })
local function worldText(pos: Vector3, text: string, color: Color3, size: number)
	local anchor = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one * 0.2, Position = pos, Parent = fxFolder })
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(120, 40), AlwaysOnTop = true, StudsOffset = Vector3.zero, Parent = anchor })
	local l = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = text, TextColor3 = color, TextStrokeTransparency = 0.35, FontFace = UI.Bold, TextSize = size, Parent = bb })
	TweenService:Create(bb, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 1)
end
local function burstAt(pos: Vector3, color: Color3, count: number, size: number)
	local p = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Transparency = 1, Size = Vector3.one, Position = pos, Parent = fxFolder })
	local pe = new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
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
local function ringAt(pos: Vector3, radius: number, color: Color3)
	local r = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = color, Transparency = 0.3, Size = Vector3.new(0.3, 2, 2), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)), Parent = fxFolder })
	TweenService:Create(r, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Size = Vector3.new(0.3, radius * 2.2, radius * 2.2), Transparency = 1 }):Play()
	Debris:AddItem(r, 0.5)
end

Remotes.Combat.OnClientEvent:Connect(function(kind, a, b, c)
	if kind == "hit" then
		worldText(a, tostring(b), Color3.fromRGB(255, 236, 140), 26)
	elseif kind == "dmgPlayer" then
		worldText(a, "-" .. b, Color3.fromRGB(255, 110, 100), 20)
	elseif kind == "heal" then
		worldText(a, "+" .. b, Color3.fromRGB(120, 240, 140), 22)
	elseif kind == "hurt" then
		hurtFlash.BackgroundTransparency = 0.6
		TweenService:Create(hurtFlash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and b then
			local push = (root.Position - b) * Vector3.new(1, 0, 1)
			if push.Magnitude > 0.1 then
				root.AssemblyLinearVelocity += push.Unit * 34 + Vector3.new(0, 20, 0)
			end
		end
	elseif kind == "swing" then
		if a ~= player then
			playSwing(a)
		end
	elseif kind == "poof" then
		burstAt(a, Color3.fromRGB(226, 222, 255), 14 * b, 1.2 * b)
	elseif kind == "shock" then
		ringAt(a, b, Color3.fromRGB(255, 140, 90))
		burstAt(a, Color3.fromRGB(200, 196, 190), 30, 2.5)
	elseif kind == "shard" then
		local spike = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, Material = Enum.Material.Neon, Color = Color3.fromRGB(140, 220, 255), Size = Vector3.new(1.4, 7, 1.4), CFrame = CFrame.new(a + Vector3.new(0, 40, 0)) * CFrame.Angles(0, 0, math.rad(45)), Parent = fxFolder })
		TweenService:Create(spike, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(a + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(45)) }):Play()
		task.delay(0.2, function()
			ringAt(a, b, Color3.fromRGB(140, 220, 255))
			burstAt(a, Color3.fromRGB(180, 230, 255), 18, 1.4)
			TweenService:Create(spike, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			Debris:AddItem(spike, 0.7)
		end)
	elseif kind == "swipe" then
		burstAt(a + Vector3.new(0, -4, 0), Color3.fromRGB(200, 200, 210), 10, 1.5)
	end
end)

local function attack()
	if not inRaid() or building or isOverGui() then
		return
	end
	playSwing(player)
	task.spawn(call, "Attack")
end
local function eat()
	if not inRaid() then
		return
	end
	act("Eat")()
end
if CombatContext then
	CombatContext.Attack.Pressed:Connect(attack)
	CombatContext.Eat.Pressed:Connect(eat)
end

local function refreshCombat()
	local on = inRaid()
	if CombatContext then
		CombatContext.Enabled = on and not building
	end
	combatPanel.Visible = on
	combatTouch.Visible = on and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local input = UserInputService.PreferredInput
	combatHint.Text = string.format("%s attack  -  %s eat (%d food)", if input == Enum.PreferredInput.Gamepad then "R2" elseif input == Enum.PreferredInput.Touch then "Tap Attack to" else "Click to", if input == Enum.PreferredInput.Gamepad then "Y to" elseif input == Enum.PreferredInput.Touch then "Eat to" else "F to", foodCount())
	eatBtn.Text = string.format("Eat (%d)", foodCount())
end
player:GetAttributeChangedSignal("InRaid"):Connect(refreshCombat)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshCombat)
Remotes.State.OnClientEvent:Connect(refreshCombat)

RunService.Heartbeat:Connect(function()
	if CombatContext then
		CombatContext.Enabled = inRaid() and not building
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and combatPanel.Visible then
		local f = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		hpFill.Size = UDim2.new(f, -8 * f, 1, -8)
		hpFill.BackgroundColor3 = if f > 0.5 then Color3.fromRGB(110, 220, 120) elseif f > 0.25 then Color3.fromRGB(240, 200, 80) else Color3.fromRGB(240, 90, 80)
		hpText.Text = string.format("%d / %d", math.ceil(hum.Health), hum.MaxHealth)
	end
	local raid = workspace:FindFirstChild("Raid")
	local bossModel = raid and raid:FindFirstChild("Enemies") and raid.Enemies:FindFirstChild("Boss")
	local show = bossModel ~= nil and inRaid() and (bossModel:GetAttribute("HP") or 0) > 0
	bossBar.Visible = show
	toastHolder.Position = UDim2.new(0.5, 0, 0, if show then 72 else 12)
	if show then
		local hp, max = bossModel:GetAttribute("HP"), bossModel:GetAttribute("MaxHP")
		bossName.Text = string.format("%s  -  %s / %s", bossModel:GetAttribute("BossName") or "Boss", UI.formatNumber(hp), UI.formatNumber(max))
		bossFill.Size = UDim2.fromScale(math.clamp(hp / max, 0, 1), 1)
		bossFill.BackgroundColor3 = if hp < max * 0.25 then Color3.fromRGB(255, 120, 100) else Color3.fromRGB(150, 220, 255)
	end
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

local chipColors = { Tree = Color3.fromRGB(176, 130, 84), Rock = Color3.fromRGB(170, 172, 180) }
Remotes.Gather.OnClientEvent:Connect(function(kind, a, b, c, d)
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
			task.delay(0.25, endStrike)
		else
			endStrike()
		end
	elseif kind == "hit" then
		burstAt(a + Vector3.new(0, if b == "Tree" then 3 else 1, 0), chipColors[b] or chipColors.Rock, if c == "perfect" then 10 else 5, 0.35)
		if d ~= player then
			playSwing(d)
		end
	elseif kind == "gem" then
		toast("Rare find: " .. a .. "!", "reward")
		burstAt(b + Vector3.new(0, 2, 0), Color3.fromRGB(255, 230, 140), 24, 0.6)
	elseif kind == "burst" then
		burstAt(a, b, c, 0.6)
	elseif kind == "water" then
		burstAt(a + Vector3.new(0, 1.5, 0), Color3.fromRGB(130, 190, 255), 12, 0.4)
	end
end)

---------------------------------------------------------------------------------------------------
-- Side buttons and startup
sideButton("Build", "B", 1, function()
	setBuilding(not building)
end)
local _, _, badge = sideButton("Daily", "tasks", 2, function()
	openWindow("Daily")
end)
dailyBadge = badge
sideButton("Islands", "visit", 3, function()
	openWindow("Islands")
end)
sideButton("Bag", "items", 4, function()
	openWindow("Bag")
end)

workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()
hintText()
toast("Welcome to Nimbara! Chop trees, mine rocks, plant crops and build your sky island.", "level")
