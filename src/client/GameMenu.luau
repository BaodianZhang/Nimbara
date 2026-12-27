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
local BookFx = require(script.Parent:WaitForChild("BookFx"))
-- the book's moving parts: `rig` is the scaled holder, `book` the leather (its width opens and closes, the
-- spread inside stays put against its right edge), `cover` the front board over the right page, `leaf` the
-- inside of the cover sweeping over the left page, `pop` the book's own UIScale
local rig, spread, cover, coverShade, leaf, pop, leftPageRef, bookStroke, shadow, halo
local BOOK_W, BOOK_H, CLOSED_W = 900, 560, 630
local animToken = 0
local turning = false -- a page is turning (the window may blink shut while its page changes)
local settled = false -- the book is open and still (page turns animate only then)
local stopMotes, stopShimmer
local kickRibbon -- the bookmark ribbon's swing (BookFx.ribbon)
local isOpen, current = false, nil
local windowHome -- where the window lives when the book is closed
local settings = { music = 1, sfx = 1, flashes = true, warnings = "subtle", shake = 1, ui = 1, motion = "full", today = true }
local function calm(): boolean
	return settings.motion == "calm" -- the Settings page's "Book animations: Calm"
end
GameMenu.calm = calm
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
				local was = t.ribbon.Visible
				t.button.BackgroundTransparency = if on then 0 else 1
				t.ribbon.Visible = on
				t.label.TextColor3 = if on then GOLD else INK
				if on and not was then
					t.ribbon.Size = UDim2.fromOffset(0, 0)
					t.ribbon.Rotation = -45
					BookFx.tween(t.ribbon, 0.35, { Size = UDim2.fromOffset(8, 8), Rotation = 45 }, Enum.EasingStyle.Back)
					t.label.Position = UDim2.fromOffset(34, 0)
					BookFx.tween(t.label, 0.3, { Position = UDim2.fromOffset(40, 0) }, Enum.EasingStyle.Quint)
					if settled then
						BookFx.sparkles(t.button, 22, 21, 30, 4, 22)
					end
				end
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

-- where the Menu button sits, in the rig's design pixels from the rig's centre (the book flies out of it)
local function buttonOffset(): Vector2
	if not menuButton or menuButton.AbsoluteSize.X <= 0 or rig.AbsoluteSize.X <= 0 then
		return Vector2.new(360, -40)
	end
	local k = rig.AbsoluteSize.X / BOOK_W
	local c = menuButton.AbsolutePosition + menuButton.AbsoluteSize / 2
	local r = rig.AbsolutePosition + rig.AbsoluteSize / 2
	return (c - r) / k
end

local function bounceButton()
	local s = menuButton and menuButton:FindFirstChild("Bounce", true)
	if s then
		s.Scale = 0.86
		BookFx.tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	end
end

-- the book closed (only the cover showing) / open
local resetLeaf
local function setClosed()
	resetLeaf()
	book.Size = UDim2.fromOffset(CLOSED_W, BOOK_H)
	cover.Size = UDim2.new(0, CLOSED_W, 1, 0)
	coverShade.BackgroundTransparency = 1
	leaf.BackgroundTransparency = 0
	leaf.Visible = false
	leftPageRef.Visible = false
	spread.Visible = false -- (rotation turns clipping off, so the pages stay hidden while the book flies)
	book.ClipsDescendants = false
end

local function stopAmbient()
	if stopMotes then
		stopMotes()
		stopMotes = nil
	end
	if stopShimmer then
		stopShimmer()
		stopShimmer = nil
	end
end

-- Open: the closed book flies out of the Menu button, tumbling a little, lands with a soft thump, dust and
-- sparkles, then its cover swings over to the left and the pages settle; gold motes drift up around it.
local function playOpen()
	animToken += 1
	local my = animToken
	settled = false
	stopAmbient()
	if calm() then
		-- calm: the open book simply eases in
		resetLeaf()
		book.Size = UDim2.fromOffset(BOOK_W, BOOK_H)
		book.Position = UDim2.fromScale(0.5, 0.5)
		book.Rotation = 0
		book.ClipsDescendants = false
		cover.Size = UDim2.new(0, 0, 1, 0)
		leaf.Visible = false
		leftPageRef.Visible = true
		spread.Visible = true
		shadow.BackgroundTransparency = 0.55
		shadow.Size = UDim2.fromOffset(BOOK_W + 40, 46)
		pop.Scale = 0.94
		BookFx.sound("open", 0.4, 1.1)
		BookFx.tween(pop, 0.2, { Scale = 1 }, Enum.EasingStyle.Quad)
		settled = true
		return
	end
	local from = buttonOffset()
	setClosed()
	book.Position = UDim2.new(0.5, from.X, 0.5, from.Y)
	book.Rotation = -14
	pop.Scale = 0.12
	shadow.BackgroundTransparency = 1
	shadow.Size = UDim2.fromOffset(CLOSED_W * 0.5, 40)
	bounceButton()
	BookFx.sound("open", 0.4, 1.25)
	BookFx.tween(book, 0.32, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Quint)
	BookFx.tween(book, 0.36, { Rotation = 0 }, Enum.EasingStyle.Back)
	BookFx.tween(pop, 0.32, { Scale = 1 }, Enum.EasingStyle.Quint)
	BookFx.tween(shadow, 0.32, { BackgroundTransparency = 0.55, Size = UDim2.fromOffset(CLOSED_W + 40, 46) }, Enum.EasingStyle.Quint)
	-- a short trail of gold behind it
	task.spawn(function()
		for _ = 1, 6 do
			task.wait(0.045)
			if my ~= animToken then
				return
			end
			local k = rig.AbsoluteSize.X / BOOK_W
			if k > 0 then
				local c = (book.AbsolutePosition + book.AbsoluteSize / 2 - rig.AbsolutePosition) / k
				BookFx.sparkles(rig, c.X, c.Y, 70, 2, 70)
			end
		end
	end)
	task.wait(0.3)
	if my ~= animToken then
		return
	end
	-- the landing: a soft squash, a thump, dust along the bottom edge and a ring of sparkles
	BookFx.thumpSound()
	pop.Scale = 1.04
	BookFx.tween(pop, 0.22, { Scale = 1 }, Enum.EasingStyle.Back)
	BookFx.dust(rig, BOOK_W / 2, BOOK_H - 4, CLOSED_W, 20, Color3.fromRGB(196, 202, 236))
	halo.Size = UDim2.fromOffset(CLOSED_W + 30, BOOK_H + 30)
	halo.BackgroundTransparency = 0.55
	BookFx.tween(halo, 0.9, { BackgroundTransparency = 1, Size = UDim2.fromOffset(CLOSED_W + 170, BOOK_H + 120) }, Enum.EasingStyle.Quint)
	BookFx.sparkles(rig, BOOK_W / 2, BOOK_H / 2, 70, 12, 260)
	BookFx.glint(cover, 62, 0.4, 0.28)
	task.wait(0.09)
	if my ~= animToken then
		return
	end
	-- the cover lifts on its hinge (it narrows toward the spine and darkens as it turns edge-on)
	book.Rotation = 0
	spread.Visible = true
	BookFx.sound("foliage", 0.3, 1.2)
	BookFx.tween(cover, 0.15, { Size = UDim2.new(0, 0, 1, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	BookFx.tween(coverShade, 0.15, { BackgroundTransparency = 0.25 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.wait(0.15)
	if my ~= animToken then
		return
	end
	-- and comes down on the left: the book widens, the inside of the cover sweeping over the left page
	leftPageRef.Visible = true
	leaf.Visible = true
	book.ClipsDescendants = true
	BookFx.tween(book, 0.28, { Size = UDim2.fromOffset(BOOK_W, BOOK_H) }, Enum.EasingStyle.Quint)
	BookFx.tween(shadow, 0.28, { Size = UDim2.fromOffset(BOOK_W + 40, 46) }, Enum.EasingStyle.Quint)
	task.wait(0.16)
	if my ~= animToken then
		return
	end
	BookFx.sound("land", 0.18, 1.4)
	-- the lining's stars and moon go first, then the lining itself lifts away from the left page
	for _, c in leaf:GetDescendants() do
		if c:IsA("Frame") and c:GetAttribute("Base") then
			c.BackgroundTransparency = 1
		elseif c:IsA("UIStroke") then
			BookFx.tween(c, 0.12, { Transparency = 1 })
		end
	end
	BookFx.tween(leaf, 0.3, { BackgroundTransparency = 1 }, Enum.EasingStyle.Sine)
	task.wait(0.3)
	if my ~= animToken then
		return
	end
	leaf.Visible = false
	book.ClipsDescendants = false
	settled = true
	kickRibbon(1)
	stopMotes = BookFx.motes(rig, 20, 0.12)
	stopShimmer = BookFx.shimmer(bookStroke, 5)
end

-- restore the leaf's lining (the open animation faded it)
function resetLeaf()
	leaf.BackgroundTransparency = 0
	for _, c in leaf:GetDescendants() do
		local base = c:GetAttribute("Base")
		if base then
			if c:IsA("Frame") then
				c.BackgroundTransparency = base
			elseif c:IsA("TextLabel") then
				c.TextTransparency = base
			elseif c:IsA("UIStroke") then
				c.Transparency = base
			end
		end
	end
end

-- Close: the cover swings back over, the book closes, and it flies home into the Menu button.
local function playClose()
	animToken += 1
	local my = animToken
	settled = false
	stopAmbient()
	if calm() then
		BookFx.tween(pop, 0.14, { Scale = 0.94 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		BookFx.tween(overlay, 0.16, { BackgroundTransparency = 1 })
		if blur then
			BookFx.tween(blur, 0.16, { Size = 0 })
		end
		task.wait(0.15)
		if my ~= animToken then
			return
		end
		rig.Visible = false
		overlay.Visible = false
		pop.Scale = 1
		if not isOpen then
			d.closeWindow()
			dockWindow(false)
		end
		return
	end
	resetLeaf()
	for _, c in leaf:GetDescendants() do
		if c:IsA("Frame") then
			c.BackgroundTransparency = 1
		elseif c:IsA("TextLabel") then
			c.TextTransparency = 1
		elseif c:IsA("UIStroke") then
			c.Transparency = 1
		end
	end
	leaf.BackgroundTransparency = 1
	leaf.Visible = true
	leftPageRef.Visible = true
	book.ClipsDescendants = true
	BookFx.sound("foliage", 0.26, 1.35)
	-- the cover lining rises over the left page, then the book folds shut
	BookFx.tween(leaf, 0.1, { BackgroundTransparency = 0 })
	task.wait(0.08)
	if my ~= animToken then
		return
	end
	BookFx.tween(book, 0.2, { Size = UDim2.fromOffset(CLOSED_W, BOOK_H) }, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
	BookFx.tween(shadow, 0.2, { Size = UDim2.fromOffset(CLOSED_W + 40, 46) }, Enum.EasingStyle.Quart, Enum.EasingDirection.In)
	task.wait(0.2)
	if my ~= animToken then
		return
	end
	leftPageRef.Visible = false
	leaf.Visible = false
	book.ClipsDescendants = false
	coverShade.BackgroundTransparency = 0.25
	task.delay(0.16, function()
		if my == animToken then
			spread.Visible = false
		end
	end)
	BookFx.tween(cover, 0.16, { Size = UDim2.new(0, CLOSED_W, 1, 0) }, Enum.EasingStyle.Quad)
	BookFx.tween(coverShade, 0.16, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
	task.wait(0.16)
	if my ~= animToken then
		return
	end
	BookFx.sound("land", 0.22, 1.1)
	pop.Scale = 1.03
	BookFx.tween(pop, 0.1, { Scale = 1 })
	task.wait(0.08)
	if my ~= animToken then
		return
	end
	-- home into the Menu button
	local to = buttonOffset()
	BookFx.tween(book, 0.28, { Position = UDim2.new(0.5, to.X, 0.5, to.Y), Rotation = 12 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	BookFx.tween(pop, 0.28, { Scale = 0.1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	BookFx.tween(shadow, 0.2, { BackgroundTransparency = 1 })
	BookFx.tween(overlay, 0.28, { BackgroundTransparency = 1 })
	if blur then
		BookFx.tween(blur, 0.28, { Size = 0 })
	end
	task.wait(0.28)
	if my ~= animToken then
		return
	end
	rig.Visible = false
	overlay.Visible = false
	bounceButton()
	if menuButton and menuButton.AbsoluteSize.X > 0 then
		local gui = menuButton.Parent
		local c = menuButton.AbsolutePosition + menuButton.AbsoluteSize / 2 - gui.AbsolutePosition
		BookFx.sparkles(gui, c.X, c.Y, 40, 8, 70)
	end
	-- the window goes back to its own place only now, so the page never empties while you can see it
	if not isOpen then
		d.closeWindow()
		dockWindow(false)
	end
end

function GameMenu.close()
	if not isOpen then
		return
	end
	isOpen = false
	BookFx.holdChat("menu", false)
	task.spawn(playClose)
end

local function openTab(t)
	if t.flagged and t.badge then
		t.flagged = false
		t.badge.Visible = false
	end
	if t.kind == "action" then
		-- run it once the book has flown home: the close puts the book's page window away at its very
		-- end, which would otherwise shut a window the action opens (the Wardrobe)
		GameMenu.close()
		task.spawn(function()
			local t0 = os.clock()
			while rig and rig.Visible and os.clock() - t0 < 2 do
				task.wait()
			end
			task.wait()
			if not isOpen then
				t.onClick()
			end
		end)
		return
	end
	local function show()
		t.onClick()
		-- the tab's window opened inside the book (openWindow toggles: make sure it is showing)
		if not d.window.Visible then
			t.onClick()
		end
	end
	if settled and current ~= t.name and not calm() then
		-- turn the page: the sheet sweeps over, the new page is written underneath, and its lines ease in
		select(t.name)
		settled = false
		turning = true
		task.spawn(function()
			kickRibbon(0.6)
			BookFx.pageTurn(book, rightPage, 40, PAGE, function()
				show()
				d.window.Position = UDim2.fromOffset(10, 0)
				BookFx.tween(d.window, 0.4, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
				BookFx.inkReveal(rightPage, 35, PAGE, 0.5)
			end)
			turning = false
			task.wait(0.22)
			if isOpen then
				settled = true
			end
		end)
		return
	end
	select(t.name)
	show()
end

function GameMenu.open(name: string?)
	if not book then
		return
	end
	local justOpened = not isOpen
	if not isOpen then
		isOpen = true
		overlay.Visible = true
		rig.Visible = true
		dockWindow(true)
		overlay.BackgroundTransparency = 1
		TweenService:Create(overlay, TweenInfo.new(0.3), { BackgroundTransparency = 0.3 }):Play()
		if not blur or not blur.Parent then
			blur = new("BlurEffect", { Name = "MenuBlur", Size = 0, Parent = game:GetService("Lighting") })
		end
		TweenService:Create(blur, TweenInfo.new(0.35), { Size = 10 }):Play()
		BookFx.holdChat("menu", true)
		task.spawn(playOpen)
	end
	local want = name or current or "Bag"
	for _, t in tabs do
		if t.name == want and t.kind ~= "action" then
			if justOpened then
				if d.window.Visible then
					d.closeWindow()
				end
				openTab(t)
			elseif t.name ~= current or not d.window.Visible then
				openTab(t) -- already open: turn to it
			end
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

-- Marks a tab as having something new (a dot on it and on the Menu button) until it is opened.
function GameMenu.flagTab(name: string)
	for _, t in tabs do
		if t.name == name and t.badge then
			if current == name and isOpen then
				return
			end
			t.flagged = true
			t.badge.Visible = true
		end
	end
end

-- The Menu button (for effects that fly into it) and a little bounce of its moon.
function GameMenu.button(): GuiObject?
	return menuButton
end
function GameMenu.bounce()
	if menuButton then
		local s = menuButton:FindFirstChild("Bounce", true)
		if s then
			s.Scale = 1.35
			TweenService:Create(s, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end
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
		new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 17), LayoutOrder = 49, Parent = rail }, {
			new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.72, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -36, 0, 1) }),
		})
	end
	local b = new("TextButton", {
		Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(40, 48, 92), BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 38), LayoutOrder = t.order * 10, Parent = rail,
	}, { corner(12) })
	-- the chosen page: a small gold diamond before its name
	t.ribbon = new("Frame", { Visible = false, BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(22, 19), Size = UDim2.fromOffset(8, 8), Rotation = 45, Parent = b })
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
			BookFx.tween(b, 0.15, { BackgroundTransparency = 0.55 })
			BookFx.sound("click", 0.12, 1.6)
			BookFx.tween(t.label, 0.18, { Position = UDim2.fromOffset(45, 0) }, Enum.EasingStyle.Quint)
		end
	end)
	b.MouseLeave:Connect(function()
		if current ~= t.name then
			BookFx.tween(b, 0.2, { BackgroundTransparency = 1 })
			BookFx.tween(t.label, 0.22, { Position = UDim2.fromOffset(40, 0) }, Enum.EasingStyle.Quint)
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
-- a page from another script: render(content) draws it into the book's right page (d.menus), and its tab
-- opens it. Pages added before the book is built are kept until it is.
local pendingPages: { { any } } = {}
function GameMenu.addPage(name: string, hint: string?, order: number, render: (any) -> ())
	if d then
		d.menus[name] = render
	else
		table.insert(pendingPages, { name, render })
	end
	return GameMenu.addTab(name, hint, order, function()
		d.openWindow(name)
	end)
end
-- the book's page bits, for pages drawn elsewhere
function GameMenu.page()
	return d and { title = d.windowTitle, sub = d.windowSub, row = d.row, window = d.window, render = d.renderWindow } or nil
end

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

	g, s = key("today")
	switch(settingRow("Today list", "Your daily tasks under the Menu button"), g, s)
	g, s = key("motion")
	segmented(settingRow("Book animations", "How the Menu book opens and turns"), { { "full", "Full" }, { "calm", "Calm" } }, g, s)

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
		settings = { music = 1, sfx = 1, flashes = true, warnings = "subtle", shake = 1, ui = 1, motion = "full", today = true }
		saveSettings()
		d.renderWindow()
	end)
end

---------------------------------------------------------------------------------------------------
-- Hero: who you are in Nimbara - your hunts at a glance, the titles you've earned (choose the one that
-- floats over your head) and how close each hunt is to its next title.
local Config = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Config"))
local hero = { hunts = {}, journal = {} } -- kept from the server's state pushes
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")
	remotes:WaitForChild("State").OnClientEvent:Connect(function(st)
		if type(st) ~= "table" then
			return
		end
		hero.hunts = if type(st.hunts) == "table" then st.hunts else hero.hunts
		hero.journal = if type(st.fieldJournal) == "table" then st.fieldJournal else hero.journal
		if isOpen and current == "Hero" and settled then
			d.renderWindow()
		end
	end)
end)

local HERO_NAMES = { CamelliaMantis = "Camellia Mantis", MoonDrake = "Midnight Drake" }
local function heroPage()
	local HC = Config.Hunts
	local me = Players.LocalPlayer
	d.windowTitle.Text = me.DisplayName
	local worn = me:GetAttribute("HunterTitle")
	local choiceNow = me:GetAttribute("TitleChoice")
	d.windowSub.Text = if worn then "Wearing the title  ~ " .. worn .. " ~" elseif choiceNow == "none" then "Your title is hidden" else "No title over your head yet"

	-- at a glance: four numbers in a row
	local kills, lit, found = 0, 0, 0
	for k, v in hero.hunts do
		if type(v) == "number" then
			if string.sub(k, 1, 8) == "moonlit:" then
				lit += v
			elseif HC.Names[k] then
				kills += v
			end
		end
	end
	for k in hero.journal do
		if string.sub(k, 1, 4) == "mob:" and k ~= "mob:Dummy" then
			found += 1
		end
	end
	local earned = {}
	for kind in HC.Names do
		local n = hero.hunts[kind] or 0
		for i, m in HC.Milestones do
			if n >= m then
				table.insert(earned, { title = HC.Names[kind] .. " " .. HC.Ranks[i], rank = i })
			end
		end
	end
	if lit > 0 then
		table.insert(earned, { title = "Moonlit Hunter", rank = 0, moon = true })
	end
	table.sort(earned, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.title < b.title
	end)
	local stats = openRow(78)
	local list = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = stats }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 10) }),
	})
	for i, st in { { kills, "Defeated" }, { found, "In the journal" }, { #earned, "Titles" }, { lit, "Moonlit" } } do
		local cell = new("Frame", { BackgroundColor3 = Color3.fromRGB(30, 36, 66), LayoutOrder = i, Size = UDim2.new(0.25, -10, 0, 66), Parent = list }, {
			corner(12),
			new("UIStroke", { Color = GOLD, Thickness = 1, Transparency = 0.7 }),
		})
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 30), Text = string.format("%d", st[1]), FontFace = SERIF, TextSize = 26, TextColor3 = if i == 4 then Color3.fromRGB(200, 222, 255) else GOLD, Parent = cell })
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 18), Text = st[2], FontFace = d.UI.Font, TextSize = 13, TextColor3 = MUTED, Parent = cell })
	end

	-- titles
	heading("Titles")
	local choice = me:GetAttribute("TitleChoice") or "auto"
	local function wear(r, key: string, label: string)
		local on = choice == key
		local b = new("TextButton", {
			Text = if on then (if key == "none" then "Hidden" else "Wearing") else label, AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(96, 30),
			BackgroundColor3 = if on then GOLD else TRACK, TextColor3 = if on then LEATHER_DK else INK, FontFace = d.UI.Bold, TextSize = 14, Parent = r,
		}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		if not on then
			b.MouseEnter:Connect(function()
				BookFx.tween(b, 0.12, { BackgroundColor3 = GOLD_DK })
			end)
			b.MouseLeave:Connect(function()
				BookFx.tween(b, 0.15, { BackgroundColor3 = TRACK })
			end)
			b.Activated:Connect(function()
				d.Sfx.play("click", nil, 0.5)
				b.Text = "..."
				task.spawn(function()
					d.call("SetTitle", key)
					task.wait(0.25)
					if isOpen and current == "Hero" then
						d.renderWindow()
					end
				end)
			end)
		end
	end
	if #earned == 0 then
		local r = settingRow("No titles yet", "Defeat 10 of any monster to earn your first")
		local _ = r
	else
		wear(settingRow("Your best title", "Changes by itself as you earn better ones"), "auto", "Wear")
		for _, e in earned do
			local r = settingRow(e.title, if e.moon then "Felled a Moonlit beast" else nil)
			if e.moon then
				(r:FindFirstChildWhichIsA("TextLabel") :: TextLabel).TextColor3 = Color3.fromRGB(200, 222, 255)
			end
			wear(r, e.title, "Wear")
		end
		wear(settingRow("No title", "Hide the title over your head"), "none", "Hide")
	end

	-- hunts: how close each one is to its next title
	heading("Hunts")
	local kinds = {}
	for kind in HC.Names do
		table.insert(kinds, kind)
	end
	table.sort(kinds, function(a, b)
		local na, nb = hero.hunts[a] or 0, hero.hunts[b] or 0
		if na ~= nb then
			return na > nb
		end
		return a < b
	end)
	for _, kind in kinds do
		local n = hero.hunts[kind] or 0
		local nextI, lo = nil, 0
		for i, m in HC.Milestones do
			if n >= m then
				lo = m
			elseif not nextI then
				nextI = i
			end
		end
		local name = HERO_NAMES[kind] or kind
		local met = hero.journal["mob:" .. kind] or n > 0
		local sub = if not met then "Not met yet" elseif nextI then string.format("%d / %d for %s %s", n, HC.Milestones[nextI], HC.Names[kind], HC.Ranks[nextI]) else "Every title earned"
		local r = settingRow(if met then name else "???", sub)
		local at = if nextI then HC.Milestones[nextI] else n
		local frac = if nextI then (n - lo) / math.max(at - lo, 1) else 1
		local track = new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.fromOffset(170, 6), Parent = r }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local fill = new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			new("UIGradient", { Color = ColorSequence.new(GOLD_DK, GOLD) }),
		})
		BookFx.tween(fill, 0.6, { Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1) }, Enum.EasingStyle.Quint)
	end
end

local HELP = {
	{ "Moving", "WASD or the thumbstick to walk, Shift to run, Space to jump. Q dashes (B on a gamepad)." },
	{ "Fighting", "Click to swing, keep clicking for a combo. Monsters wind up before they strike and the ground shows where: step out, then hit back." },
	{ "Sword arts", "1 to 4 use your sword's arts. Fighting fills your ultimate; press G to unleash it." },
	{ "Your island", "Plant crops, raise creatures and build (B). It's yours, and friends can visit." },
	{ "Adventures", "Step through the Sky Gate on your island to reach Moonveil, the Thornwild and more. Moonveil's hidden places fill your Journal." },
	{ "Every day", "A daily gift greets you each day - come back seven days running for the big one. Your three daily tasks wait under the Menu button." },
	{ "Hunting", "Every kill is written in your Field Journal. Ten of a kind earns a Hunter title to wear (Hero page); quick kills build a chain." },
	{ "Moonveil nights", "Watch the right of the screen: at Moonrise, rare silver Moonlit beasts roam, and the Midnight Drake wakes on the spring mesa." },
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
	local moonPop = new("UIScale", { Name = "Bounce", Parent = moon })
	menuButton.MouseEnter:Connect(function()
		TweenService:Create(moonPop, TweenInfo.new(0.15), { Scale = 1.15 }):Play()
	end)
	menuButton.MouseLeave:Connect(function()
		TweenService:Create(moonPop, TweenInfo.new(0.15), { Scale = 1 }):Play()
	end)
	menuButton.Activated:Connect(GameMenu.toggle)

	-- the dim behind the book; a click outside closes it
	overlay = new("TextButton", { Text = "", AutoButtonColor = false, Visible = false, BackgroundColor3 = Color3.fromRGB(6, 8, 20), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = gui })
	overlay.Activated:Connect(GameMenu.close)

	-- the book: leather cover, gold trim, two dark pages and a spine. `rig` is the scaled holder (the UI size
	-- setting); `book` is the leather inside it, which can be narrowed to the closed cover and fly about;
	-- `spread` (the pages) stays pinned to the book's right edge, so narrowing the book hides the left page
	rig = d.scaled(new("Frame", {
		Name = "MenuBook", Visible = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromOffset(BOOK_W, BOOK_H), ZIndex = 21, Parent = gui,
	}))
	-- a soft shadow on the table under the book
	shadow = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 8), Size = UDim2.fromOffset(BOOK_W + 40, 46), ZIndex = 20, Parent = rig }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }) }),
	})
	-- a soft gold glow that flares behind the book when it lands
	halo = new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(BOOK_W, BOOK_H), ZIndex = 20, Parent = rig }, {
		new("UICorner", { CornerRadius = UDim.new(0, 60) }),
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.3), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) }) }),
	})
	bookStroke = goldStroke(2.5)
	book = new("Frame", {
		Name = "Leather", BackgroundColor3 = LEATHER, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(BOOK_W, BOOK_H), ZIndex = 21, Parent = rig,
	}, { corner(20), bookStroke, leatherGradient() })
	pop = new("UIScale", { Name = "Pop", Parent = book })
	new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 1, -16), Position = UDim2.fromOffset(8, 8), ZIndex = 21, Parent = book }, { corner(15), goldStroke(1, 0.5) })
	spread = new("Frame", { Name = "Spread", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(BOOK_W, BOOK_H), ZIndex = 21, Parent = book })
	local leftPage = new("Frame", { BackgroundColor3 = PAGE, Position = UDim2.fromOffset(18, 18), Size = UDim2.new(0, 250, 1, -36), ZIndex = 22, Parent = spread }, { corner(12) })
	leftPageRef = leftPage
	rightPage = new("Frame", { BackgroundColor3 = PAGE, Position = UDim2.fromOffset(282, 18), Size = UDim2.new(1, -300, 1, -36), ZIndex = 22, Parent = spread }, { corner(12) })
	-- the spine: a soft fold between the pages, with a fine gold thread down its middle
	new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.fromOffset(270, 22), Size = UDim2.new(0, 10, 1, -44), ZIndex = 23, Parent = spread }, {
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, PAGE), ColorSequenceKeypoint.new(0.5, LEATHER_DK), ColorSequenceKeypoint.new(1, PAGE) }) }),
	})
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.6, BorderSizePixel = 0, Position = UDim2.fromOffset(274.5, 40), Size = UDim2.new(0, 1, 1, -80), ZIndex = 24, Parent = spread })
	-- a rose silk bookmark hanging out of the bottom of the book, a little right of the spine
	kickRibbon = BookFx.ribbon(spread, 318, BOOK_H - 10, 20, Color3.fromRGB(176, 66, 92), 58)
	-- corner studs, like a bound book
	for _, p in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		new("Frame", { BackgroundColor3 = GOLD, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(p.X, if p.X == 0 then 9 else -9, p.Y, if p.Y == 0 then 9 else -9), Size = UDim2.fromOffset(9, 9), ZIndex = 62, Parent = book }, {
			new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.fromRGB(255, 240, 200), GOLD_DK) }),
		})
	end
	-- the front cover, over the right page while the book is shut: it narrows toward the spine as it opens
	cover = new("Frame", {
		Name = "Cover", BackgroundColor3 = LEATHER, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(1, -CLOSED_W, 0, 0),
		Size = UDim2.new(0, CLOSED_W, 1, 0), ClipsDescendants = true, ZIndex = 60, Parent = book,
	}, { corner(20), leatherGradient() })
	local face = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(CLOSED_W, BOOK_H), ZIndex = 60, Parent = cover })
	new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 14), Size = UDim2.new(1, -28, 1, -28), ZIndex = 61, Parent = face }, { corner(14), goldStroke(2, 0.1) })
	new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 24), Size = UDim2.new(1, -48, 1, -48), ZIndex = 61, Parent = face }, { corner(10), goldStroke(1, 0.5) })
	local emblem = crescent(84, face, LEATHER)
	emblem.AnchorPoint = Vector2.new(0.5, 0.5)
	emblem.Position = UDim2.new(0.5, -6, 0.38, 0)
	for _, c in emblem:GetChildren() do
		c.ZIndex = 61
	end
	emblem:GetChildren()[2].BackgroundColor3 = Color3.fromRGB(28, 33, 66)
	emblem:GetChildren()[2].ZIndex = 62
	new("TextLabel", { BackgroundTransparency = 1, Text = "NIMBARA", FontFace = SERIF, TextSize = 40, TextColor3 = GOLD, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.56, 0), Size = UDim2.fromOffset(400, 48), ZIndex = 61, Parent = face })
	new("TextLabel", { BackgroundTransparency = 1, Text = "A traveller's journal", FontFace = SERIF_REG, TextSize = 17, TextColor3 = Color3.fromRGB(196, 190, 210), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.56, 52), Size = UDim2.fromOffset(400, 24), ZIndex = 61, Parent = face })
	for i = -1, 1 do
		new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, i * 22, 0.56, 96), Size = UDim2.fromOffset(if i == 0 then 8 else 5, if i == 0 then 8 else 5), ZIndex = 61, Parent = face })
	end
	coverShade = new("Frame", { BackgroundColor3 = Color3.fromRGB(4, 5, 14), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 63, Parent = cover }, { corner(20) })
	-- the inside of the cover, lying over the left page as the book opens (it always fills exactly the
	-- part of the book left of the spine, so it grows and shrinks with the book's width by itself)
	leaf = new("Frame", {
		Name = "Leaf", BackgroundColor3 = LEATHER_DK, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -CLOSED_W, 0, 0),
		Size = UDim2.new(1, -CLOSED_W, 1, 0), ClipsDescendants = true, Visible = false, ZIndex = 58, Parent = book,
	}, { corner(20) })
	local lining = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(BOOK_W - CLOSED_W, BOOK_H), ZIndex = 58, Parent = leaf })
	local ls = goldStroke(1, 0.55)
	ls:SetAttribute("Base", 0.55)
	new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 16), Size = UDim2.new(1, -24, 1, -32), ZIndex = 59, Parent = lining }, { corner(12), ls })
	local ls2 = goldStroke(1, 0.8)
	ls2:SetAttribute("Base", 0.8)
	new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 24), Size = UDim2.new(1, -40, 1, -48), ZIndex = 59, Parent = lining }, { corner(8), ls2 })
	-- a scatter of tiny stars on the lining
	local rng = Random.new(7)
	for _ = 1, 26 do
		local st = rng:NextInteger(2, 4)
		local f = new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.35, BorderSizePixel = 0, Rotation = 45, Position = UDim2.fromOffset(rng:NextInteger(36, BOOK_W - CLOSED_W - 30), rng:NextInteger(40, BOOK_H - 40)), Size = UDim2.fromOffset(st, st), ZIndex = 59, Parent = lining })
		f:SetAttribute("Base", 0.35)
	end
	local lm = crescent(54, lining, LEATHER_DK)
	lm.AnchorPoint = Vector2.new(0.5, 0.5)
	lm.Position = UDim2.fromScale(0.53, 0.46)
	for _, c in lm:GetChildren() do
		c.ZIndex = 59
		c:SetAttribute("Base", 0)
	end
	lm:GetChildren()[2].ZIndex = 60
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
	local x = new("TextButton", { Text = "X", FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy), TextSize = 17, TextColor3 = LEATHER_DK, BackgroundColor3 = GOLD, AutoButtonColor = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(32, 32), ZIndex = 30, Parent = spread }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Color = LEATHER_DK, Thickness = 2 }),
	})
	x.MouseEnter:Connect(function()
		BookFx.tween(x, 0.25, { Rotation = 90, Size = UDim2.fromOffset(36, 36) }, Enum.EasingStyle.Back)
	end)
	x.MouseLeave:Connect(function()
		BookFx.tween(x, 0.25, { Rotation = 0, Size = UDim2.fromOffset(32, 32) }, Enum.EasingStyle.Quint)
	end)
	x.Activated:Connect(GameMenu.close)

	-- the pages the book carries itself
	d.menus.Settings = settingsPage
	d.menus.Help = helpPage
	d.menus.Hero = heroPage
	for _, p in pendingPages do
		d.menus[p[1]] = p[2]
	end
	GameMenu.addTab("Hero", nil, 0, function()
		d.openWindow("Hero")
	end)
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
		if isOpen and not turning and not d.window.Visible then
			task.defer(function()
				if isOpen and not turning and not d.window.Visible then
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
