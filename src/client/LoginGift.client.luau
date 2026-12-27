-- LoginGift: the daily gift, once a day. A leather card drops in with a row of seven days: the ones you've
-- already collected are ticked, today's glows and bobs, the rest wait in the dark. Claim it and today's
-- tile pops with sparkles and a tick, then the card flies home into the Menu button. Missing a day starts
-- the streak again (server Progress.claimLogin; rewards in Config.LoginRewards).
-- It waits for the prologue and title book to finish and never shows over the Menu book.
-- Studio: set the workspace attribute "GiftTest" to a day (1-7) to preview that day (no claim), or "GiftAuto"
-- to true to let it appear and claim for real as in a live game.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local Remotes = Nimbara:WaitForChild("Remotes")
local Config = require(Nimbara:WaitForChild("Config"))
local BookFx = require(script.Parent:WaitForChild("BookFx"))
local GameMenu = require(script.Parent:WaitForChild("GameMenu"))

local LEATHER = Color3.fromRGB(30, 36, 72)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_DK = Color3.fromRGB(150, 116, 60)
local GOLD_LIGHT = Color3.fromRGB(255, 240, 200)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(150, 156, 186)
local SHARD = Color3.fromRGB(130, 200, 255)
local MOON = Color3.fromRGB(206, 214, 255)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SERIF_REG = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

local CARD_W, CARD_H = 620, 330
local TILE_W, TILE_H, GAP = 70, 104, 10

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
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) })
end

---------------------------------------------------------------------------------------------------
local gui = new("ScreenGui", { Name = "LoginGift", ResetOnSpawn = false, DisplayOrder = 35, IgnoreGuiInset = true, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local shade = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(6, 8, 20), BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(CARD_W, CARD_H), Parent = gui })
local fit = new("UIScale", { Parent = holder })
local function refit()
	local v = workspace.CurrentCamera.ViewportSize
	fit.Scale = math.clamp(math.min(v.X / (CARD_W + 60), v.Y / (CARD_H + 120)), 0.55, 1.15)
end
refit()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refit)

local card = new("CanvasGroup", { BackgroundColor3 = LEATHER, Size = UDim2.fromScale(1, 1), GroupTransparency = 1, Parent = holder }, {
	corner(20),
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 170)) }),
})
local rim = new("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.15, Parent = holder })
-- the CanvasGroup clips strokes, so the rim lives on a twin frame on top
local rimFrame = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = holder }, { corner(20) })
rim.Parent = rimFrame
new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(7, 7), Size = UDim2.new(1, -14, 1, -14), Parent = card }, {
	corner(15), new("UIStroke", { Color = GOLD_DK, Transparency = 0.5, Thickness = 1 }),
})
-- soft moonlight from the top
new("Frame", { BackgroundColor3 = MOON, BackgroundTransparency = 0.9, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 170), Parent = card }, {
	-- fades out downward and toward both sides, so it has no edge
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }),
})

local title = new("TextLabel", { BackgroundTransparency = 1, Text = "Daily Gift", FontFace = SERIF, TextSize = 28, TextColor3 = GOLD, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 34), Parent = card })
local sub = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SERIF_REG, TextSize = 14, TextColor3 = MUTED, Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 20), Parent = card })
-- gold divider with a diamond
new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.35, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 88), Size = UDim2.fromOffset(360, 1), Parent = card }, {
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0), NumberSequenceKeypoint.new(0.75, 0), NumberSequenceKeypoint.new(1, 1) }) }),
})
new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 88), Size = UDim2.fromOffset(7, 7), Parent = card })

local row = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 108), Size = UDim2.fromOffset(7 * TILE_W + 6 * GAP, TILE_H + 16), Parent = card })

local claimBtn = new("TextButton", {
	Text = "Claim", FontFace = SERIF, TextSize = 18, TextColor3 = Color3.fromRGB(44, 32, 16), AutoButtonColor = false,
	BackgroundColor3 = GOLD, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.fromOffset(170, 42), Parent = card,
}, {
	new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(210, 196, 170)) }),
})
local claimScale = new("UIScale", { Parent = claimBtn })
local closeBtn = new("TextButton", {
	Text = "×", FontFace = SERIF, TextSize = 24, TextColor3 = GOLD, AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(24, 29, 58),
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 16), Size = UDim2.fromOffset(30, 30), ZIndex = 6, Parent = holder,
}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), new("UIStroke", { Color = GOLD, Transparency = 0.5 }) })

---------------------------------------------------------------------------------------------------
-- one day's tile
local function icon(parent, r, big: boolean)
	local s = if big then 34 else 26
	local holderIcon = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 52), Size = UDim2.fromOffset(s + 10, s + 10), Parent = parent })
	if r.item then
		-- a moonlit star: two crossed petals and a soft halo
		new("Frame", { BackgroundColor3 = MOON, BackgroundTransparency = 0.75, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s + 14, s + 14), Parent = holderIcon }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		-- an eight-point sparkle: long thin rays, short diagonal ones, each fading toward its tips
		local fade = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 0.9) })
		for k, ray in { { 0, 1.15, 0.12 }, { 90, 1.15, 0.12 }, { 45, 0.7, 0.1 }, { 135, 0.7, 0.1 } } do
			new("Frame", {
				BackgroundColor3 = if k <= 2 then Color3.fromRGB(240, 246, 255) else MOON, BorderSizePixel = 0, Rotation = ray[1],
				AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s * ray[2], s * ray[3]), Parent = holderIcon,
			}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), new("UIGradient", { Transparency = fade }) })
		end
		new("Frame", { BackgroundColor3 = GOLD_LIGHT, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s * 0.32, s * 0.32), Parent = holderIcon })
	elseif r.coins and not r.shards then
		new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 200, 84), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s, s), Parent = holderIcon }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			new("UIStroke", { Color = Color3.fromRGB(190, 130, 40), Thickness = 2 }),
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(220, 190, 150)) }),
		})
		new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 236, 170), BackgroundTransparency = 0.3, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s * 0.45, s * 0.45), Parent = holderIcon }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	else
		new("Frame", { BackgroundColor3 = SHARD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s * 0.72, s * 0.72), Parent = holderIcon }, {
			new("UICorner", { CornerRadius = UDim.new(0, 4) }),
			new("UIStroke", { Color = Color3.fromRGB(70, 130, 210), Thickness = 2 }),
			new("UIGradient", { Rotation = 0, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 200, 230)) }),
		})
	end
	return holderIcon
end

local function amountText(r): string
	if r.item then
		return "Moonlit Petal"
	elseif r.coins and r.shards then
		return r.coins .. " + " .. r.shards
	elseif r.coins then
		return r.coins .. " coins"
	end
	return r.shards .. " shards"
end

local tiles = {}
local function buildTiles(streak: number, claimedToday: boolean)
	for _, t in tiles do
		t.frame:Destroy()
	end
	tiles = {}
	for i, r in Config.LoginRewards do
		local big = i == #Config.LoginRewards
		local past = i < streak or (i == streak and claimedToday)
		local today = i == streak and not claimedToday
		local f = new("Frame", {
			BackgroundColor3 = if today then Color3.fromRGB(52, 60, 108) elseif big then Color3.fromRGB(40, 44, 90) else Color3.fromRGB(24, 29, 58),
			Position = UDim2.fromOffset((i - 1) * (TILE_W + GAP), 8), Size = UDim2.fromOffset(TILE_W, TILE_H), Parent = row,
		}, { corner(12) })
		local stroke = new("UIStroke", { Color = if today then GOLD_LIGHT elseif big then MOON else GOLD_DK, Thickness = if today then 2 else 1, Transparency = if today then 0 elseif big then 0.4 else 0.6, Parent = f })
		new("TextLabel", { BackgroundTransparency = 1, Text = "Day " .. i, FontFace = SERIF, TextSize = 12, TextColor3 = if today then GOLD else MUTED, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 14), Parent = f })
		local ic = icon(f, r, big)
		new("TextLabel", { BackgroundTransparency = 1, Text = amountText(r), FontFace = SANS, TextSize = if r.item then 10 else 12, TextColor3 = if today then INK else MUTED, TextWrapped = true, Position = UDim2.new(0, 3, 1, -30), Size = UDim2.new(1, -6, 0, 24), Parent = f })
		local tick = new("Frame", { Visible = past, BackgroundColor3 = Color3.fromRGB(14, 18, 38), BackgroundTransparency = 0.15, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = f }, { corner(12) })
		new("TextLabel", { BackgroundTransparency = 1, Text = "✓", FontFace = SANS, TextSize = 30, TextColor3 = GOLD, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = tick })
		local scale = new("UIScale", { Parent = f })
		tiles[i] = { frame = f, stroke = stroke, icon = ic, tick = tick, scale = scale, today = today }
	end
end

---------------------------------------------------------------------------------------------------
local showing, claiming, closing = false, false, false
local bobConn: RBXScriptConnection? = nil
local stopShimmer: (() -> ())? = nil
local testDay: number? = nil
local gotIt = false -- claimed while this card was up

local function flyHome()
	if closing then
		return
	end
	closing = true
	if bobConn then
		bobConn:Disconnect()
		bobConn = nil
	end
	if stopShimmer then
		stopShimmer()
		stopShimmer = nil
	end
	local target = UDim2.fromScale(0.5, 0.5)
	local btn = GameMenu.button()
	if btn then
		local p, s = btn.AbsolutePosition, btn.AbsoluteSize
		local v = gui.AbsoluteSize
		target = UDim2.fromScale((p.X + s.X / 2) / v.X, (p.Y + s.Y / 2) / v.Y)
	end
	BookFx.sound("chime", 0.35, 1.2)
	tween(holder, 0.55, { Position = target, Rotation = 12 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	tween(fit, 0.55, { Scale = fit.Scale * 0.08 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	tween(card, 0.5, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(rim, 0.4, { Transparency = 1 })
	tween(closeBtn, 0.3, { TextTransparency = 1, BackgroundTransparency = 1 })
	tween(shade, 0.5, { BackgroundTransparency = 1 })
	task.delay(0.56, function()
		gui.Enabled = false
		showing, closing = false, false
		BookFx.holdChat("gift", false)
		pcall(GameMenu.bounce)
		if not gotIt and not testDay then
			pcall(GameMenu.flagTab, "Daily") -- still waiting on the Daily page
		end
	end)
end

local function show(streak: number, claimedToday: boolean)
	if showing then
		return
	end
	showing, claiming, closing = true, false, false
	gotIt = false
	buildTiles(streak, claimedToday)
	sub.Text = if claimedToday
		then "Come back tomorrow for day " .. (streak % #Config.LoginRewards + 1)
		elseif streak == #Config.LoginRewards then "Day 7  -  a whole week! The moonlit gift is yours"
		else string.format("Day %d of %d  -  come back each day for a bigger gift", streak, #Config.LoginRewards)
	claimBtn.Text = if claimedToday then "See you tomorrow" else "Claim"
	claimBtn.Active = not claimedToday
	-- reset, then drop in
	gui.Enabled = true
	BookFx.holdChat("gift", true)
	refit()
	holder.Position = UDim2.new(0.5, 0, 0.5, -60)
	holder.Rotation = -3
	card.GroupTransparency = 1
	rim.Transparency = 1
	closeBtn.TextTransparency, closeBtn.BackgroundTransparency = 1, 1
	shade.BackgroundTransparency = 1
	tween(shade, 0.4, { BackgroundTransparency = 0.5 })
	tween(holder, 0.6, { Position = UDim2.fromScale(0.5, 0.5), Rotation = 0 }, Enum.EasingStyle.Back)
	tween(card, 0.35, { GroupTransparency = 0 })
	tween(rim, 0.5, { Transparency = 0.15 })
	tween(closeBtn, 0.5, { TextTransparency = 0, BackgroundTransparency = 0 })
	BookFx.pageSound()
	stopShimmer = BookFx.shimmer(rim, 3.5)
	-- tiles rise in one after another
	for i, t in tiles do
		t.scale.Scale = 0.6
		task.delay(0.12 + i * 0.05, function()
			if t.frame.Parent then
				tween(t.scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end)
	end
	-- today's tile bobs and breathes; the claim button pulses softly
	local today = tiles[streak]
	if today and today.today then
		task.delay(0.9, function()
			if today.frame.Parent then
				BookFx.glint(today.frame, 5, 0.7, 0.35)
			end
		end)
	end
	local t0 = os.clock()
	bobConn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if today and today.today then
			today.icon.Position = UDim2.new(0.5, 0, 0, 52 + math.sin(t * 3) * 3)
			today.stroke.Transparency = 0.15 + 0.15 * math.sin(t * 2.4)
		end
		if claimBtn.Active and not claiming then
			claimScale.Scale = 1 + 0.025 * math.sin(t * 3.2)
		end
	end)
end

claimBtn.MouseEnter:Connect(function()
	if claimBtn.Active then
		tween(claimBtn, 0.15, { BackgroundColor3 = GOLD_LIGHT })
	end
end)
claimBtn.MouseLeave:Connect(function()
	tween(claimBtn, 0.15, { BackgroundColor3 = GOLD })
end)

local lastState = nil
claimBtn.Activated:Connect(function()
	if not showing or closing then
		return
	end
	if not claimBtn.Active or claiming then
		flyHome()
		return
	end
	claiming = true
	local ok, err
	if testDay then
		ok = true -- Studio preview: no real claim
	else
		local okCall, a, b = pcall(Remotes.Request.InvokeServer, Remotes.Request, "Claim", "login")
		ok, err = okCall and a, if okCall then b else a
	end
	if not ok then
		claiming = false
		sub.Text = tostring(err or "Couldn't claim right now - try again")
		BookFx.sound("click", 0.4, 0.8)
		return
	end
	-- today's tile pops, sparkles and gets its tick
	local streak = if testDay then testDay elseif lastState and lastState.login then lastState.login.streak else 1
	local t = tiles[streak]
	BookFx.sound("coins", 0.6)
	if t then
		tween(t.scale, 0.18, { Scale = 1.25 }, Enum.EasingStyle.Quad).Completed:Wait()
		tween(t.scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		local cx = (streak - 1) * (TILE_W + GAP) + TILE_W / 2 + row.Position.X.Offset + (CARD_W - row.Size.X.Offset) / 2
		BookFx.sparkles(holder, cx, 108 + 8 + TILE_H / 2, 8, 16, 110)
		t.tick.Visible = true
		t.tick.BackgroundTransparency = 1
		tween(t.tick, 0.3, { BackgroundTransparency = 0.15 })
		t.today = false
	end
	gotIt = true
	claimBtn.Text = "Collected!"
	claimBtn.Active = false
	claimScale.Scale = 1
	sub.Text = "Come back tomorrow for day " .. (streak % #Config.LoginRewards + 1)
	task.wait(1.3)
	flyHome()
end)
closeBtn.Activated:Connect(flyHome)

---------------------------------------------------------------------------------------------------
-- when to show it: once per session, after onboarding, when today's gift is waiting, and not over the Menu
local shownThisSession = false
local function tryShow()
	if shownThisSession or showing or not lastState or not lastState.login then
		return
	end
	local login = lastState.login
	if login.claimed == login.last then
		return
	end
	if player:GetAttribute("Onboard") ~= nil or GameMenu.isOpen() then
		return
	end
	if RunService:IsStudio() and not workspace:GetAttribute("GiftAuto") then
		return -- Studio playtests stay quick (set GiftAuto to see the real flow)
	end
	shownThisSession = true
	task.wait(1.5) -- let the world settle in first
	if GameMenu.isOpen() or player:GetAttribute("Onboard") ~= nil then
		shownThisSession = false
		return
	end
	show(login.streak, false)
end

Remotes:WaitForChild("State").OnClientEvent:Connect(function(s)
	lastState = s
	task.spawn(tryShow)
end)
player:GetAttributeChangedSignal("Onboard"):Connect(function()
	task.spawn(tryShow)
end)
task.spawn(function()
	while true do
		task.wait(3)
		tryShow()
	end
end)

if RunService:IsStudio() then
	workspace:GetAttributeChangedSignal("GiftTest"):Connect(function()
		local d = tonumber(workspace:GetAttribute("GiftTest"))
		if d and d >= 1 and d <= #Config.LoginRewards then
			testDay = d
			show(d, false)
		end
	end)
end
