-- GameMenu: one Menu button on the right (it replaced the column of side buttons) opening the Nimbara
-- journal, a moonlit book: tabs down the left page (Bag, Skills, Daily, Build, Wardrobe, Store, Settings,
-- Help), the chosen page on the right. The right page is the game's ordinary window (Client.client.luau's
-- `window`), carried into the book while it is open, so every menu keeps working as it did; a window opened
-- some other way (a shop prompt) still shows on its own.
-- Settings (music, sound, flashes, warnings, camera shake, UI size) are saved with the player's data
-- (server "SetSettings"); M or the gamepad Select button opens and closes the book.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameMenu = {}

local LEATHER = Color3.fromRGB(30, 36, 72)
local LEATHER_DK = Color3.fromRGB(17, 20, 44)
local PAGE = Color3.fromRGB(22, 27, 50)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_DK = Color3.fromRGB(150, 116, 60)
local INK = Color3.fromRGB(236, 232, 220)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SERIF_REG = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)

local d -- dependencies from Client
local tabs = {} -- { name, hint, order, onClick, button, hintLabel, badge, kind }
local pending = {} -- tabs added before the book is built
local book, overlay, rail, rightPage, menuButton, menuBadge
local isOpen, current = false, nil
local windowHome -- where the window lives when the book is closed
local settings = { music = 1, sfx = 1, flashes = true, warnings = "subtle", shake = 1, ui = 1 }
local saveQueued = false

local function new(class, props, children)
	local o = Instance.new(class)
	for k, v in props or {} do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if props and props.Parent then
		o.Parent = props.Parent
	end
	return o
end
local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) })
end
local function goldStroke(th, tr)
	return new("UIStroke", { Color = GOLD, Thickness = th or 1.5, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function leatherGradient()
	return new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 205)) })
end

-- a gold medallion with a letter, the tabs' icons (drawn, so no image assets are needed)
local function medallion(letter: string, size: number, parent)
	local m = new("Frame", { BackgroundColor3 = LEATHER_DK, Size = UDim2.fromOffset(size, size), Parent = parent }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		goldStroke(1.5),
	})
	new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = letter, FontFace = SERIF, TextSize = math.floor(size * 0.55), TextColor3 = GOLD, Parent = m })
	return m
end

-- a crescent moon from two discs
local function crescent(size: number, parent, back: Color3)
	local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Parent = parent })
	new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = holder }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.fromRGB(255, 240, 196), GOLD) }),
	})
	new("Frame", { BackgroundColor3 = back, BorderSizePixel = 0, Size = UDim2.fromScale(0.84, 0.84), Position = UDim2.fromScale(0.3, -0.06), Parent = holder }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	return holder
end

---------------------------------------------------------------------------------------------------
-- settings
local function applySettings()
	local S = d.Sfx
	if S.setMusicVolume then
		S.setMusicVolume(settings.music)
		S.setEffectsVolume(settings.sfx)
	else
		S.setMusic(settings.music > 0)
		S.setEffects(settings.sfx > 0)
	end
	if d.CombatFx and d.CombatFx.setFlashes then
		d.CombatFx.setFlashes(settings.flashes)
	end
	if d.AbilityFx and d.AbilityFx.warnings() ~= settings.warnings then
		d.AbilityFx.setWarnings(settings.warnings)
	end
	Players.LocalPlayer:SetAttribute("SettingShake", settings.shake)
	if d.setUiScale then
		d.setUiScale(settings.ui)
	end
end

local function saveSettings()
	applySettings()
	if saveQueued then
		return
	end
	saveQueued = true
	task.delay(1.5, function()
		saveQueued = false
		task.spawn(d.call, "SetSettings", settings)
	end)
end

-- the saved settings arrive with the player's state
local settingsLoaded = false
function GameMenu.loadSettings(saved)
	if settingsLoaded or type(saved) ~= "table" then
		return
	end
	settingsLoaded = true
	for k, v in saved do
		if settings[k] ~= nil and type(v) == type(settings[k]) then
			settings[k] = v
		end
	end
	applySettings()
end

function GameMenu.settings()
	return settings
end

---------------------------------------------------------------------------------------------------
-- the book
local function select(name: string?)
	current = name
	for _, t in tabs do
		if t.button then
			local on = t.name == name
			t.button.BackgroundTransparency = if on then 0 else 1
			t.ribbon.Visible = on
			t.label.TextColor3 = if on then GOLD else INK
		end
	end
end

local function dockWindow(inBook: boolean)
	local w = d.window
	if inBook then
		if not windowHome then
			windowHome = { parent = w.Parent, pos = w.Position, size = w.Size, anchor = w.AnchorPoint, scale = w:FindFirstChildOfClass("UIScale") }
		end
		if windowHome.scale then
			windowHome.scale.Parent = nil -- the book is scaled already
		end
		w.AnchorPoint = Vector2.zero
		w.Position = UDim2.fromOffset(0, 0)
		w.Size = UDim2.fromScale(1, 1)
		w.BackgroundTransparency = 1
		-- the page has the book's frame and close button: hide the window's own
		for _, c in w:GetChildren() do
			if c:IsA("UIStroke") or (c:IsA("TextButton") and c.Text == "X") then
				if c:IsA("UIStroke") then
					c.Enabled = false
				else
					c.Visible = false
				end
			end
		end
		w.Parent = rightPage
	elseif windowHome then
		w.Parent = windowHome.parent
		w.AnchorPoint, w.Position, w.Size = windowHome.anchor, windowHome.pos, windowHome.size
		w.BackgroundTransparency = 0.05
		for _, c in w:GetChildren() do
			if c:IsA("UIStroke") then
				c.Enabled = true
			elseif c:IsA("TextButton") and c.Text == "X" then
				c.Visible = true
			end
		end
		if windowHome.scale then
			windowHome.scale.Parent = w
		end
	end
end

function GameMenu.close()
	if not isOpen then
		return
	end
	isOpen = false
	d.closeWindow()
	dockWindow(false)
	TweenService:Create(overlay, TweenInfo.new(0.18), { BackgroundTransparency = 1 }):Play()
	local sc = book:FindFirstChild("Pop")
	TweenService:Create(sc, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.94 }):Play()
	task.delay(0.16, function()
		if not isOpen then
			book.Visible = false
			overlay.Visible = false
		end
	end)
end

local function openTab(t)
	if t.kind == "action" then
		GameMenu.close()
		t.onClick()
		return
	end
	select(t.name)
	t.onClick()
	-- the tab's window opened inside the book (openWindow toggles: make sure it is showing)
	if not d.window.Visible then
		t.onClick()
	end
end

function GameMenu.open(name: string?)
	if not book then
		return
	end
	if not isOpen then
		isOpen = true
		overlay.Visible = true
		book.Visible = true
		dockWindow(true)
		overlay.BackgroundTransparency = 1
		TweenService:Create(overlay, TweenInfo.new(0.22), { BackgroundTransparency = 0.45 }):Play()
		local sc = book:FindFirstChild("Pop")
		sc.Scale = 0.92
		TweenService:Create(sc, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		d.Sfx.play("open", nil, 0.5)
	end
	local want = name or current or "Bag"
	for _, t in tabs do
		if t.name == want and t.kind ~= "action" then
			if d.window.Visible then
				d.closeWindow()
			end
			openTab(t)
			return
		end
	end
end

function GameMenu.toggle()
	if isOpen then
		GameMenu.close()
	else
		GameMenu.open()
	end
end

function GameMenu.isOpen(): boolean
	return isOpen
end

local function buildTab(t)
	local b = new("TextButton", {
		Text = "", AutoButtonColor = false, BackgroundColor3 = LEATHER, BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44), LayoutOrder = t.order, Parent = rail,
	}, { corner(10) })
	t.ribbon = new("Frame", { Visible = false, BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.new(0, 4, 1, -14), Position = UDim2.fromOffset(0, 7), Parent = b }, { corner(2) })
	local m = medallion(t.name:sub(1, 1), 30, b)
	m.Position = UDim2.fromOffset(12, 7)
	t.label = new("TextLabel", { BackgroundTransparency = 1, Text = t.name, FontFace = SERIF, TextSize = 16, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(52, 5), Size = UDim2.new(1, -60, 0, 20), Parent = b })
	t.hintLabel = new("TextLabel", { Name = "Hint", BackgroundTransparency = 1, Text = t.hint or "", FontFace = SERIF_REG, TextSize = 12, TextColor3 = Color3.fromRGB(170, 176, 200), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(52, 24), Size = UDim2.new(1, -60, 0, 14), Parent = b })
	t.badge = new("Frame", { Name = "Badge", Visible = false, BackgroundColor3 = Color3.fromRGB(240, 100, 100), Size = UDim2.fromOffset(10, 10), Position = UDim2.new(1, -18, 0.5, -5), Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	t.badge:GetPropertyChangedSignal("Visible"):Connect(function()
		-- any tab waiting for you lights the Menu button too
		local any = false
		for _, o in tabs do
			if o.badge and o.badge.Visible then
				any = true
			end
		end
		menuBadge.Visible = any
	end)
	b.MouseEnter:Connect(function()
		if current ~= t.name then
			b.BackgroundTransparency = 0.6
		end
	end)
	b.MouseLeave:Connect(function()
		if current ~= t.name then
			b.BackgroundTransparency = 1
		end
	end)
	b.Activated:Connect(function()
		d.Sfx.play("click", nil, 0.5)
		openTab(t)
	end)
	t.button = b
end

-- Adds a tab. kind "action" closes the book and runs onClick (Build); otherwise onClick opens a window page.
-- Returns the button, its hint label and its badge (the same shape the old side buttons returned).
function GameMenu.addTab(name: string, hint: string?, order: number, onClick, kind: string?)
	local t = { name = name, hint = hint, order = order, onClick = onClick, kind = kind }
	table.insert(tabs, t)
	if rail then
		buildTab(t)
	end
	return t.button, t.hintLabel, t.badge
end

---------------------------------------------------------------------------------------------------
-- pages the book adds itself: Settings and Help
local function settingsPage()
	local UI, C = d.UI, d.C
	d.windowTitle.Text = "Settings"
	d.windowSub.Text = "Saved with your game, so they follow you to every island."
	local function stepper(title, sub, getText, dec, inc)
		local r = d.row(56)
		d.rowText(r, title, sub)
		local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(190, 34), Parent = r })
		UI.button("-", C.panel2, function()
			dec()
			saveSettings()
			d.renderWindow()
		end, { Size = UDim2.fromOffset(34, 32), Position = UDim2.fromOffset(0, 1), Parent = holder })
		UI.label({ Text = getText(), FontFace = UI.Bold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(38, 0), Size = UDim2.fromOffset(110, 34), Parent = holder })
		UI.button("+", C.panel2, function()
			inc()
			saveSettings()
			d.renderWindow()
		end, { Size = UDim2.fromOffset(34, 32), Position = UDim2.fromOffset(152, 1), Parent = holder })
	end
	local function toggle(title, sub, getText, flip)
		local r = d.row(56)
		d.rowText(r, title, sub)
		d.rowButtons(r, { { getText(), function()
			flip()
			saveSettings()
			d.renderWindow()
		end, C.panel2, 110 } })
	end
	local function pct(v)
		return if v <= 0 then "Off" else string.format("%d%%", math.floor(v * 100 + 0.5))
	end
	local function step(key, by, lo, hi)
		return function()
			settings[key] = math.clamp(math.floor((settings[key] + by) * 4 + 0.5) / 4, lo, hi)
		end
	end
	stepper("Music", "The island songs", function()
		return pct(settings.music)
	end, step("music", -0.25, 0, 1), step("music", 0.25, 0, 1))
	stepper("Sound effects", "Swords, footsteps, the world around you", function()
		return pct(settings.sfx)
	end, step("sfx", -0.25, 0, 1), step("sfx", 0.25, 0, 1))
	stepper("Camera shake", "How hard big hits shake the view", function()
		return pct(settings.shake)
	end, step("shake", -0.25, 0, 1), step("shake", 0.25, 0, 1))
	stepper("Interface size", "Bigger or smaller menus and buttons", function()
		return string.format("%d%%", math.floor(settings.ui * 100 + 0.5))
	end, function()
		settings.ui = math.clamp(math.floor((settings.ui - 0.1) * 10 + 0.5) / 10, 0.8, 1.3)
	end, function()
		settings.ui = math.clamp(math.floor((settings.ui + 0.1) * 10 + 0.5) / 10, 0.8, 1.3)
	end)
	toggle("Screen flashes", "The white flash on heavy hits", function()
		return if settings.flashes then "On" else "Off"
	end, function()
		settings.flashes = not settings.flashes
	end)
	toggle("Attack warnings", "Subtle: only the exact reach. Clear: bold filled zones", function()
		return if settings.warnings == "clear" then "Clear" else "Subtle"
	end, function()
		settings.warnings = if settings.warnings == "clear" then "subtle" else "clear"
	end)
	local r = d.row(56)
	d.rowText(r, "Start over", "Back to the default settings")
	d.rowButtons(r, { { "Reset", function()
		settings = { music = 1, sfx = 1, flashes = true, warnings = "subtle", shake = 1, ui = 1 }
		saveSettings()
		d.renderWindow()
	end, C.panel2, 110 } })
end

local HELP = {
	{ "Moving", "WASD or the thumbstick to walk, Shift to run, Space to jump. Dash with Q (or B on a gamepad)." },
	{ "Fighting", "Click to swing your sword, keep clicking for a combo. Watch a monster's body: it winds up before it strikes, and the ground shows where. Step out, then hit back." },
	{ "Arts and ultimate", "1-4 use your sword arts. Fill the meter by fighting, then G for your ultimate." },
	{ "Your island", "Your home island is yours: plant crops, raise creatures and build (Build tab, or B). Visit friends' islands from the Sky Plaza." },
	{ "Adventures", "Adventures leave from the Sky Gate on your own island: Moonveil, the Thornwild and more, with monsters, wayshrines, caches and the Midnight Drake." },
	{ "Daily", "New tasks every day pay coins and Moon Shards. Hunts give titles that show over your head." },
	{ "This book", "M (or Select on a gamepad) opens it from anywhere." },
}
local function helpPage()
	d.windowTitle.Text = "Help"
	d.windowSub.Text = "How Nimbara works, in a page."
	for _, h in HELP do
		local r = d.row(70)
		d.UI.label({ Text = h[1], FontFace = d.UI.Bold, TextSize = 17, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 20), Parent = r })
		d.UI.label({ Text = h[2], TextSize = 14, TextColor3 = d.C.sub, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(12, 27), Size = UDim2.new(1, -24, 0, 40), Parent = r })
	end
end

---------------------------------------------------------------------------------------------------
local function bindKey()
	local inputs = ReplicatedStorage:FindFirstChild("Inputs")
	local ok = pcall(function()
		local ctx = Instance.new("InputContext")
		ctx.Name = "MenuContext"
		ctx.Priority = 5
		local act = Instance.new("InputAction")
		act.Name = "OpenMenu"
		for _, k in { Enum.KeyCode.M, Enum.KeyCode.ButtonSelect } do
			local b = Instance.new("InputBinding")
			b.KeyCode = k
			b.Parent = act
		end
		act.Parent = ctx
		ctx.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		act.Pressed:Connect(function()
			if UserInputService:GetFocusedTextBox() then
				return
			end
			GameMenu.toggle()
		end)
	end)
	if not ok then
		UserInputService.InputBegan:Connect(function(io, gp)
			if not gp and (io.KeyCode == Enum.KeyCode.M or io.KeyCode == Enum.KeyCode.ButtonSelect) then
				GameMenu.toggle()
			end
		end)
	end
	local _ = inputs
end

function GameMenu.init(deps)
	d = deps
	local gui = d.gui

	-- the Menu button: a leather medallion with a gold crescent, on the right where the column was
	menuButton = d.scaled(new("TextButton", {
		Name = "MenuButton", Text = "", AutoButtonColor = false, BackgroundColor3 = LEATHER,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.45, 0), Size = UDim2.fromOffset(70, 70), Parent = gui,
	}, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		goldStroke(2.5),
		leatherGradient(),
	}))
	new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -10, 1, -10), Position = UDim2.fromOffset(5, 5), Parent = menuButton }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		goldStroke(1, 0.55),
	})
	local moon = crescent(26, menuButton, LEATHER)
	moon.Position = UDim2.new(0.5, -15, 0, 12)
	new("TextLabel", { BackgroundTransparency = 1, Text = "MENU", FontFace = SERIF, TextSize = 11, TextColor3 = GOLD, Position = UDim2.new(0, 0, 1, -26), Size = UDim2.new(1, 0, 0, 14), Parent = menuButton })
	local keyChip = new("Frame", { BackgroundColor3 = LEATHER_DK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 6, 1, -6), Size = UDim2.fromOffset(20, 20), Parent = menuButton }, { corner(6), goldStroke(1) })
	new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "M", FontFace = SERIF, TextSize = 12, TextColor3 = GOLD, Parent = keyChip })
	keyChip.Visible = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	menuBadge = new("Frame", { Visible = false, BackgroundColor3 = Color3.fromRGB(240, 100, 100), Position = UDim2.new(1, -16, 0, 2), Size = UDim2.fromOffset(14, 14), Parent = menuButton }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 1.5 }),
	})
	local pop = new("UIScale", { Parent = moon })
	menuButton.MouseEnter:Connect(function()
		TweenService:Create(pop, TweenInfo.new(0.15), { Scale = 1.15 }):Play()
	end)
	menuButton.MouseLeave:Connect(function()
		TweenService:Create(pop, TweenInfo.new(0.15), { Scale = 1 }):Play()
	end)
	menuButton.Activated:Connect(GameMenu.toggle)

	-- the dim behind the book; a click outside closes it
	overlay = new("TextButton", { Text = "", AutoButtonColor = false, Visible = false, BackgroundColor3 = Color3.fromRGB(6, 8, 20), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = gui })
	overlay.Activated:Connect(GameMenu.close)

	-- the book: leather cover, gold trim, two dark pages and a spine
	book = d.scaled(new("Frame", {
		Name = "MenuBook", Visible = false, BackgroundColor3 = LEATHER, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(900, 560), ZIndex = 21, Parent = gui,
	}, { corner(20), goldStroke(2.5), leatherGradient() }))
	new("UIScale", { Name = "Pop", Parent = book })
	new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 1, -16), Position = UDim2.fromOffset(8, 8), ZIndex = 21, Parent = book }, { corner(15), goldStroke(1, 0.5) })
	local leftPage = new("Frame", { BackgroundColor3 = PAGE, Position = UDim2.fromOffset(18, 18), Size = UDim2.new(0, 250, 1, -36), ZIndex = 22, Parent = book }, { corner(12) })
	rightPage = new("Frame", { BackgroundColor3 = PAGE, Position = UDim2.fromOffset(282, 18), Size = UDim2.new(1, -300, 1, -36), ZIndex = 22, Parent = book }, { corner(12) })
	new("Frame", { BackgroundColor3 = LEATHER_DK, BorderSizePixel = 0, Position = UDim2.fromOffset(271, 14), Size = UDim2.new(0, 8, 1, -28), ZIndex = 23, Parent = book }, {
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, LEATHER), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(8, 10, 26)), ColorSequenceKeypoint.new(1, LEATHER) }) }),
	})
	-- corner studs, like a bound book
	for _, p in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		new("Frame", { BackgroundColor3 = GOLD, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(p.X, if p.X == 0 then 9 else -9, p.Y, if p.Y == 0 then 9 else -9), Size = UDim2.fromOffset(9, 9), ZIndex = 24, Parent = book }, {
			new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.fromRGB(255, 240, 200), GOLD_DK) }),
		})
	end
	-- the left page: title, then the tabs
	local head = crescent(22, leftPage, PAGE)
	head.Position = UDim2.fromOffset(18, 18)
	head.ZIndex = 23
	new("TextLabel", { BackgroundTransparency = 1, Text = "Nimbara", FontFace = SERIF, TextSize = 26, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(48, 12), Size = UDim2.new(1, -56, 0, 32), ZIndex = 23, Parent = leftPage })
	new("TextLabel", { BackgroundTransparency = 1, Text = "A traveller's journal", FontFace = SERIF_REG, TextSize = 12, TextColor3 = Color3.fromRGB(170, 176, 200), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(49, 42), Size = UDim2.new(1, -56, 0, 16), ZIndex = 23, Parent = leftPage })
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromOffset(18, 66), Size = UDim2.new(1, -36, 0, 1), ZIndex = 23, Parent = leftPage })
	rail = new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(10, 76), Size = UDim2.new(1, -20, 1, -86), ZIndex = 23,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 3, ScrollBarImageColor3 = GOLD, Parent = leftPage,
	}, { new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }) })
	-- close: a small gold X on the cover's corner
	local x = new("TextButton", { Text = "X", FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy), TextSize = 17, TextColor3 = LEATHER_DK, BackgroundColor3 = GOLD, AutoButtonColor = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(32, 32), ZIndex = 30, Parent = book }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Color = LEATHER_DK, Thickness = 2 }),
	})
	x.Activated:Connect(GameMenu.close)

	-- the pages the book carries itself
	d.menus.Settings = settingsPage
	d.menus.Help = helpPage
	GameMenu.addTab("Settings", "sound, shake, size", 90, function()
		d.openWindow("Settings")
	end)
	GameMenu.addTab("Help", "how to play", 95, function()
		d.openWindow("Help")
	end)
	for _, t in tabs do
		if not t.button then
			buildTab(t)
		end
	end
	-- a window closed from inside (its own X) closes the book with it
	d.window:GetPropertyChangedSignal("Visible"):Connect(function()
		if isOpen and not d.window.Visible then
			task.defer(function()
				if isOpen and not d.window.Visible then
					GameMenu.close()
				end
			end)
		end
	end)
	bindKey()
	applySettings()
	-- Studio checks only: workspace attribute MenuTest = a tab's name opens the book there, "" closes it
	if game:GetService("RunService"):IsStudio() then
		workspace:GetAttributeChangedSignal("MenuTest"):Connect(function()
			local v = workspace:GetAttribute("MenuTest")
			if v == "" or v == nil then
				GameMenu.close()
			else
				GameMenu.open(v)
			end
		end)
	end
end

local _ = pending
return GameMenu
