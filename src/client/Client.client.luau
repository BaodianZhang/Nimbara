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
	local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(240, 34), Parent = r }, { UI.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right) })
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
	windowSub.Text = "Sell what you gather and grow. Trading with other players opens in a later update."
	local any, total = false, 0
	for _, id in Config.ItemOrder do
		local n = state.inv[id] or 0
		if n > 0 then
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
	rowButtons(r, { { "Go Home", act("Home"), C.good, 110 }, { "Sky Plaza", act("Plaza"), C.panel2, 110 } })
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
	windowSub.Text = string.format("Rocks mined %d  -  trees chopped %d  -  fish caught %d  -  harvests %d", s.mined, s.chopped, s.fished, s.harvested)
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
