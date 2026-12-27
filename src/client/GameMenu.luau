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
local blur -- a soft blur over the world while the book is open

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
			if t.footer then
				t.label.TextColor3 = if on then GOLD else Color3.fromRGB(170, 176, 204)
			else
				t.button.BackgroundTransparency = if on then 0 else 1
				t.ribbon.Visible = on
				t.label.TextColor3 = if on then GOLD else INK
			end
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
	if blur then
		TweenService:Create(blur, TweenInfo.new(0.18), { Size = 0 }):Play()
	end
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
		TweenService:Create(overlay, TweenInfo.new(0.22), { BackgroundTransparency = 0.3 }):Play()
		if not blur or not blur.Parent then
			blur = new("BlurEffect", { Name = "MenuBlur", Size = 0, Parent = game:GetService("Lighting") })
		end
		TweenService:Create(blur, TweenInfo.new(0.25), { Size = 10 }):Play()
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

local footer -- the links at the bottom of the left page (Settings, Help)
local dividerMade = false
local function buildTab(t)
	if t.footer then
		local b = new("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromOffset(96, 30), LayoutOrder = t.order, Parent = footer,
		})
		t.label = new("TextLabel", { BackgroundTransparency = 1, Text = t.name, FontFace = SERIF_REG, TextSize = 15, TextColor3 = Color3.fromRGB(170, 176, 204), Size = UDim2.fromScale(1, 1), Parent = b })
		b.MouseEnter:Connect(function()
			if current ~= t.name then
				t.label.TextColor3 = INK
			end
		end)
		b.MouseLeave:Connect(function()
			if current ~= t.name then
				t.label.TextColor3 = Color3.fromRGB(170, 176, 204)
			end
		end)
		b.Activated:Connect(function()
			d.Sfx.play("click", nil, 0.5)
			openTab(t)
		end)
		t.button = b
		t.hintLabel = t.label
		t.badge = new("Frame", { Visible = false, Parent = b })
		return
	end
	-- a thin rule between the everyday pages and the rest
	if t.order >= 5 and not dividerMade then
		dividerMade = true
		new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 17), LayoutOrder = 45, Parent = rail }, {
			new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.72, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -36, 0, 1) }),
		})
	end
	local b = new("TextButton", {
		Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(40, 48, 92), BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 42), LayoutOrder = t.order * 10, Parent = rail,
	}, { corner(12) })
	-- the chosen page: a small gold diamond before its name
	t.ribbon = new("Frame", { Visible = false, BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(22, 21), Size = UDim2.fromOffset(8, 8), Rotation = 45, Parent = b })
	t.label = new("TextLabel", { BackgroundTransparency = 1, Text = t.name, FontFace = SERIF, TextSize = 18, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -60, 1, 0), Parent = b })
	t.hintLabel = t.label
	t.badge = new("Frame", { Name = "Badge", Visible = false, BackgroundColor3 = Color3.fromRGB(240, 110, 110), Size = UDim2.fromOffset(9, 9), Position = UDim2.new(1, -22, 0.5, -4), Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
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
			b.BackgroundTransparency = 0.55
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
	local t = { name = name, hint = hint, order = order, onClick = onClick, kind = kind, footer = kind == "footer" }
	if t.footer then
		t.kind = nil
	end
	table.insert(tabs, t)
	if rail then
		buildTab(t)
	end
	return t.button, t.hintLabel, t.badge
end

---------------------------------------------------------------------------------------------------
-- pages the book adds itself: Settings and Help. Both are drawn as open page rows (no boxes): a small
-- gold heading per group, the setting's name on the left and one simple control on the right.
local MUTED = Color3.fromRGB(150, 156, 186)
local TRACK = Color3.fromRGB(54, 60, 98)

local function openRow(height: number)
	local r = d.row(height)
	r.BackgroundTransparency = 1
	return r
end
local function heading(text: string, first: boolean?)
	local r = openRow(if first then 24 else 34)
	new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, -2), Size = UDim2.new(1, -8, 0, 18), Text = string.upper(text), FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold), TextSize = 13, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.75, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, 0), Size = UDim2.new(1, -8, 0, 1), Parent = r })
end
local function settingRow(title: string, sub: string?)
	local r = openRow(if sub then 50 else 40)
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, if sub then 6 else 0), Size = UDim2.new(0.5, 0, 0, if sub then 22 else 40), Text = title, FontFace = d.UI.Bold, TextSize = 17, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
	if sub then
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 28), Size = UDim2.new(0.5, 0, 0, 18), Text = sub, FontFace = d.UI.Font, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r })
	end
	return r
end

-- a notched slider: a track with a few stops; the stops up to the value are gold
local function notches(r, values: { number }, get: () -> number, set: (number) -> (), fmt: (number) -> string)
	local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(236, 30), Parent = r })
	local W = 170
	new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 7, 0.5, 0), Size = UDim2.fromOffset(W - 14, 4), Parent = holder }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local fill = new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 7, 0.5, 0), Size = UDim2.fromOffset(0, 4), Parent = holder }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local valueLbl = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(56, 30), FontFace = d.UI.Bold, TextSize = 16, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Right, Parent = holder })
	local dots = {}
	local function refresh()
		local v = get()
		local idx = 1
		for i, x in values do
			if math.abs(x - v) < 1e-3 then
				idx = i
			end
		end
		for i, dot in dots do
			local on = i <= idx
			dot.BackgroundColor3 = if on then GOLD else TRACK
			dot.Size = if i == idx then UDim2.fromOffset(16, 16) else UDim2.fromOffset(10, 10)
		end
		fill.Size = UDim2.fromOffset((idx - 1) / (#values - 1) * (W - 14), 4)
		valueLbl.Text = fmt(v)
	end
	for i, x in values do
		local px = 7 + (i - 1) / (#values - 1) * (W - 14)
		local hit = new("TextButton", { Text = "", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, px, 0.5, 0), Size = UDim2.fromOffset(26, 30), Parent = holder })
		dots[i] = new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), Parent = hit }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
		hit.Activated:Connect(function()
			set(x)
			d.Sfx.play("click", nil, 0.4)
			saveSettings()
			refresh()
		end)
	end
	refresh()
end

-- an on/off switch
local function switch(r, get: () -> boolean, set: (boolean) -> ())
	local b = new("TextButton", { Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(52, 28), BackgroundColor3 = TRACK, Parent = r }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local knob = new("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(22, 22), Parent = b }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local function refresh(animate: boolean?)
		local on = get()
		local goal = { Position = if on then UDim2.new(1, -25, 0.5, 0) else UDim2.new(0, 3, 0.5, 0) }
		if animate then
			TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad), goal):Play()
		else
			knob.Position = goal.Position
		end
		b.BackgroundColor3 = if on then GOLD_DK else TRACK
		knob.BackgroundColor3 = if on then Color3.fromRGB(255, 240, 204) else INK
	end
	b.Activated:Connect(function()
		set(not get())
		d.Sfx.play("click", nil, 0.4)
		saveSettings()
		refresh(true)
	end)
	refresh()
end

-- two or three choices side by side
local function segmented(r, options: { { string } }, get: () -> string, set: (string) -> ())
	local holder = new("Frame", { BackgroundColor3 = TRACK, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(84 * #options + 6, 32), Parent = r }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 0) }),
	})
	local buttons = {}
	local function refresh()
		for key, b in buttons do
			local on = get() == key
			b.BackgroundTransparency = if on then 0 else 1
			b.TextColor3 = if on then LEATHER_DK else INK
		end
	end
	for i, o in options do
		local b = new("TextButton", { Text = o[2], AutoButtonColor = false, LayoutOrder = i, BackgroundColor3 = GOLD, BackgroundTransparency = 1, Size = UDim2.fromOffset(84, 26), FontFace = d.UI.Bold, TextSize = 15, Parent = holder }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		buttons[o[1]] = b
		b.Activated:Connect(function()
			set(o[1])
			d.Sfx.play("click", nil, 0.4)
			saveSettings()
			refresh()
		end)
	end
	refresh()
end

local function settingsPage()
	d.windowTitle.Text = "Settings"
	d.windowSub.Text = "Saved with your game, so they follow you everywhere."
	local function pct(v)
		return if v <= 0 then "Off" else string.format("%d%%", math.floor(v * 100 + 0.5))
	end
	local quarter = { 0, 0.25, 0.5, 0.75, 1 }
	local function key(k)
		return function()
			return settings[k]
		end, function(v)
			settings[k] = v
		end
	end

	heading("Sound", true)
	local g, s = key("music")
	notches(settingRow("Music"), quarter, g, s, pct)
	g, s = key("sfx")
	notches(settingRow("Sound effects"), quarter, g, s, pct)

	heading("Screen")
	g, s = key("ui")
	notches(settingRow("Interface size"), { 0.8, 0.9, 1, 1.1, 1.2, 1.3 }, g, s, function(v)
		return string.format("%d%%", math.floor(v * 100 + 0.5))
	end)
	g, s = key("shake")
	notches(settingRow("Camera shake"), quarter, g, s, pct)
	g, s = key("flashes")
	switch(settingRow("Screen flashes", "A white flash on the heaviest hits"), g, s)

	heading("Combat")
	g, s = key("warnings")
	segmented(settingRow("Attack warnings", "Where a monster's strike will land"), { { "subtle", "Subtle" }, { "clear", "Clear" } }, g, s)

	-- start over: a quiet link at the end
	local r = openRow(46)
	local reset = new("TextButton", { Text = "Reset to defaults", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), Size = UDim2.fromOffset(180, 28), FontFace = d.UI.Bold, TextSize = 14, TextColor3 = MUTED, Parent = r })
	reset.MouseEnter:Connect(function()
		reset.TextColor3 = GOLD
	end)
	reset.MouseLeave:Connect(function()
		reset.TextColor3 = MUTED
	end)
	reset.Activated:Connect(function()
		settings = { music = 1, sfx = 1, flashes = true, warnings = "subtle", shake = 1, ui = 1 }
		saveSettings()
		d.renderWindow()
	end)
end

local HELP = {
	{ "Moving", "WASD or the thumbstick to walk, Shift to run, Space to jump. Q dashes (B on a gamepad)." },
	{ "Fighting", "Click to swing, keep clicking for a combo. Monsters wind up before they strike and the ground shows where: step out, then hit back." },
	{ "Sword arts", "1 to 4 use your sword's arts. Fighting fills your ultimate; press G to unleash it." },
	{ "Your island", "Plant crops, raise creatures and build (B). It's yours, and friends can visit." },
	{ "Adventures", "Step through the Sky Gate on your island to reach Moonveil, the Thornwild and more." },
	{ "Every day", "Daily tasks pay coins and Moon Shards. Hunting earns titles that show over your head." },
}
local function helpPage()
	d.windowTitle.Text = "Help"
	d.windowSub.Text = "Everything you need, in a page. M opens this book anywhere."
	for i, h in HELP do
		local r = openRow(66)
		new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(10, 18), Size = UDim2.fromOffset(7, 7), Rotation = 45, Parent = r })
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 6), Size = UDim2.new(1, -30, 0, 22), Text = h[1], FontFace = d.UI.Bold, TextSize = 17, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = r })
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 28), Size = UDim2.new(1, -30, 0, 36), Text = h[2], TextWrapped = true, FontFace = d.UI.Font, TextSize = 14, TextColor3 = INK, TextTransparency = 0.12, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = r })
		if i < #HELP then
			new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.85, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 24, 1, 0), Size = UDim2.new(1, -30, 0, 1), Parent = r })
		end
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
	-- the spine: a soft fold between the pages, with a fine gold thread down its middle
	new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(270, 22), Size = UDim2.new(0, 10, 1, -44), ZIndex = 23, Parent = book }, {
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, PAGE), ColorSequenceKeypoint.new(0.5, LEATHER_DK), ColorSequenceKeypoint.new(1, PAGE) }) }),
	})
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromOffset(274.5, 40), Size = UDim2.new(0, 1, 1, -80), ZIndex = 24, Parent = book })
	-- corner studs, like a bound book
	for _, p in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		new("Frame", { BackgroundColor3 = GOLD, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(p.X, if p.X == 0 then 9 else -9, p.Y, if p.Y == 0 then 9 else -9), Size = UDim2.fromOffset(9, 9), ZIndex = 24, Parent = book }, {
			new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.fromRGB(255, 240, 200), GOLD_DK) }),
		})
	end
	-- the left page: title and the traveller's name, the tabs, and Settings / Help at the foot
	local head = crescent(24, leftPage, PAGE)
	head.Position = UDim2.fromOffset(20, 20)
	head.ZIndex = 23
	new("TextLabel", { BackgroundTransparency = 1, Text = "Nimbara", FontFace = SERIF, TextSize = 26, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(52, 13), Size = UDim2.new(1, -60, 0, 32), ZIndex = 23, Parent = leftPage })
	new("TextLabel", { BackgroundTransparency = 1, Text = Players.LocalPlayer.DisplayName .. "'s journal", FontFace = SERIF_REG, TextSize = 13, TextColor3 = Color3.fromRGB(170, 176, 204), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(53, 43), Size = UDim2.new(1, -62, 0, 16), ZIndex = 23, Parent = leftPage })
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.65, BorderSizePixel = 0, Position = UDim2.fromOffset(20, 72), Size = UDim2.new(1, -40, 0, 1), ZIndex = 23, Parent = leftPage })
	rail = new("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(12, 84), Size = UDim2.new(1, -24, 1, -146), ZIndex = 23,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 0, Parent = leftPage,
	}, { new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }) })
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.8, BorderSizePixel = 0, Position = UDim2.new(0, 20, 1, -56), Size = UDim2.new(1, -40, 0, 1), ZIndex = 23, Parent = leftPage })
	footer = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 1, -48), Size = UDim2.new(1, 0, 0, 32), ZIndex = 23, Parent = leftPage }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
	})
	new("Frame", { BackgroundColor3 = GOLD_DK, BorderSizePixel = 0, Size = UDim2.fromOffset(5, 5), Rotation = 45, LayoutOrder = 92, Parent = footer })
	-- close: a small gold X on the cover's corner
	local x = new("TextButton", { Text = "X", FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy), TextSize = 17, TextColor3 = LEATHER_DK, BackgroundColor3 = GOLD, AutoButtonColor = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(32, 32), ZIndex = 30, Parent = book }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Color = LEATHER_DK, Thickness = 2 }),
	})
	x.Activated:Connect(GameMenu.close)

	-- the pages the book carries itself
	d.menus.Settings = settingsPage
	d.menus.Help = helpPage
	GameMenu.addTab("Settings", nil, 90, function()
		d.openWindow("Settings")
	end, "footer")
	GameMenu.addTab("Help", nil, 95, function()
		d.openWindow("Help")
	end, "footer")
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
