-- JournalFx: your kills are written into the Field Journal, and you can see it happen.
-- When a monster you fought falls (server Hunts fires Combat "journal"), a gold spark lifts off the body
-- and arcs into a small journal card beside the Menu button; the card's tally ticks up and its bar fills
-- toward the next hunter title. A creature met for the first time gets a "New journal entry" card, and the
-- Journal tab in the Menu is marked until you open it. Several kills of one kind share one card.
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

local HC = Config.Hunts
local LEATHER = Color3.fromRGB(30, 36, 72)
local LEATHER_DK = Color3.fromRGB(17, 20, 44)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_LIGHT = Color3.fromRGB(255, 240, 200)
local PAGE = Color3.fromRGB(240, 230, 208)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(160, 166, 196)
local MOON = Color3.fromRGB(200, 222, 255)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local SANS_REG = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)

local NICE = {
	CamelliaMantis = "Camellia Mantis", BlushFox = "Blush Fox", MoonDrake = "Midnight Drake", Boss = "Gale Warden",
}
local function niceName(kind: string): string
	return NICE[kind] or kind
end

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
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- the next title for `kills` of a kind: (rank index or nil, milestone)
local function nextTitle(kills: number): (number?, number?)
	for i, m in HC.Milestones do
		if kills < m then
			return i, m
		end
	end
	return nil, nil
end
local function prevMilestone(kills: number): number
	local p = 0
	for _, m in HC.Milestones do
		if kills >= m then
			p = m
		end
	end
	return p
end

---------------------------------------------------------------------------------------------------
-- the layer
local gui = new("ScreenGui", { Name = "JournalFx", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local scale = new("UIScale", { Parent = nil })
-- cards stack upward from beside the Menu button (below it sits the Today tracker)
local holder = new("Frame", {
	BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -100, 0.45, 32), Size = UDim2.fromOffset(310, 300), Parent = gui,
}, {
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Bottom }),
})
scale.Parent = holder
-- a twin of the holder (same place and scale, no layout) for things that sit beside the cards
local side = new("Frame", { BackgroundTransparency = 1, AnchorPoint = holder.AnchorPoint, Position = holder.Position, Size = holder.Size, Parent = gui })
local sideScale = new("UIScale", { Parent = side })
holder:GetPropertyChangedSignal("Position"):Connect(function()
	side.Position = holder.Position
end)
scale:GetPropertyChangedSignal("Scale"):Connect(function()
	sideScale.Scale = scale.Scale
end)
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.6, 1.15) * (player:GetAttribute("SettingUi") or 1)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
player:GetAttributeChangedSignal("SettingUi"):Connect(rescale)

-- the cards follow the Menu button down when it is lower on small screens (it is centred at 45% height)
local function placeHolder()
	local b = GameMenu.button()
	if b and b.AbsoluteSize.X > 0 then
		local inset = game:GetService("GuiService"):GetGuiInset()
		local cy = b.AbsolutePosition.Y + inset.Y + b.AbsoluteSize.Y / 2
		local right = workspace.CurrentCamera.ViewportSize.X - (b.AbsolutePosition.X + inset.X) + 12
		holder.Position = UDim2.new(1, -right, 0, cy + 31 * scale.Scale) -- bottom card level with the button
	end
end

---------------------------------------------------------------------------------------------------
-- a card
local cards = {} -- kind -> card
local order = 0

-- a little open book: two cream pages tilted up from a gold spine
local function bookIcon(parent)
	local icon = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(31, 31), Size = UDim2.fromOffset(40, 40), Parent = parent })
	new("Frame", { BackgroundColor3 = LEATHER_DK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(40, 40), Parent = icon }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Color = GOLD, Thickness = 1.2, Transparency = 0.3 }),
	})
	for _, side in { -1, 1 } do
		new("Frame", {
			BackgroundColor3 = PAGE, BorderSizePixel = 0, AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5), Rotation = side * 10,
			Position = UDim2.new(0.5, 0, 0.5, 1), Size = UDim2.fromOffset(11, 15), Parent = icon,
		}, {
			new("UICorner", { CornerRadius = UDim.new(0, 2) }),
			new("UIGradient", { Rotation = if side < 0 then 0 else 180, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 196, 176)) }),
		})
		-- two lines of ink on each page
		for k = 0, 1 do
			new("Frame", { BackgroundColor3 = Color3.fromRGB(120, 104, 110), BorderSizePixel = 0, AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0), Rotation = side * 10, Position = UDim2.new(0.5, side * 2, 0.5, -3 + k * 4), Size = UDim2.fromOffset(6, 1), Parent = icon })
		end
	end
	new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 1), Size = UDim2.fromOffset(2, 16), Parent = icon })
	return icon
end

local function makeCard(kind: string, isNew: boolean)
	order += 1
	local H = if isNew then 74 else 62
	local card = new("CanvasGroup", {
		Name = "Card_" .. kind, BackgroundTransparency = 1, Size = UDim2.fromOffset(300, H), GroupTransparency = 1, LayoutOrder = order, Parent = holder,
	})
	local body = new("Frame", { BackgroundColor3 = LEATHER, Position = UDim2.fromOffset(40, 0), Size = UDim2.fromScale(1, 1), Parent = card }, {
		new("UICorner", { CornerRadius = UDim.new(0, 12) }),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 196, 212)) }),
		new("UIStroke", { Color = GOLD, Thickness = 1.2, Transparency = 0.45, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
	})
	local c = { kind = kind, card = card, body = body, isNew = isNew }
	local top = 0
	if isNew then
		new("TextLabel", { BackgroundTransparency = 1, Text = "NEW JOURNAL ENTRY", FontFace = SANS, TextSize = 11, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(60, 8), Size = UDim2.new(1, -70, 0, 13), Parent = body })
		top = 12
	end
	c.icon = bookIcon(body)
	c.icon.Position = UDim2.fromOffset(31, H / 2)
	c.name = new("TextLabel", { BackgroundTransparency = 1, Text = niceName(kind), FontFace = SERIF, TextSize = 16, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(60, 8 + top), Size = UDim2.new(1, -130, 0, 20), Parent = body })
	c.count = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SANS, TextSize = 19, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 7 + top), Size = UDim2.fromOffset(70, 22), Parent = body }, {
		new("UIScale", { Name = "Pop" }),
	})
	c.sub = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(60, 29 + top), Size = UDim2.new(1, -74, 0, 16), Parent = body })
	local track = new("Frame", { BackgroundColor3 = Color3.fromRGB(54, 60, 98), BorderSizePixel = 0, Position = UDim2.new(0, 60, 1, -12), Size = UDim2.new(1, -74, 0, 3), Parent = body }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	c.fill = new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIGradient", { Color = ColorSequence.new(GOLD, GOLD_LIGHT) }),
	})
	c.track = track
	-- click a card: the Menu opens on the Field Journal
	local hit = new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = body })
	hit.MouseEnter:Connect(function()
		c.hideAt = math.huge
		tween(body.UIStroke, 0.15, { Transparency = 0 })
	end)
	hit.MouseLeave:Connect(function()
		c.hideAt = os.clock() + 1.6
		tween(body.UIStroke, 0.2, { Transparency = 0.45 })
	end)
	hit.Activated:Connect(function()
		c.hideAt = 0
		GameMenu.open("Journal")
	end)
	-- slide in from the right and fade up
	tween(card, 0.3, { GroupTransparency = 0 })
	tween(body, 0.4, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
	c.hideAt = os.clock() + 3.4
	cards[kind] = c
	-- leave after a quiet while
	task.spawn(function()
		while card.Parent do
			task.wait(0.2)
			if os.clock() >= c.hideAt and not c.flying then
				break
			end
		end
		if cards[kind] == c then
			cards[kind] = nil
		end
		tween(card, 0.35, { GroupTransparency = 1 })
		tween(body, 0.4, { Position = UDim2.fromOffset(30, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(card, 0.4, { Size = UDim2.fromOffset(300, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.42)
		card:Destroy()
	end)
	return c
end

-- write a tally into a card: the count, what's next, and the bar toward it
local function setTally(c, kills: number, moonlit: boolean?, animate: boolean)
	if kills <= 0 then
		c.count.Text = ""
		c.sub.Text = "Added to your Field Journal"
		c.fill.Size = UDim2.fromScale(0, 1)
		return
	end
	c.count.Text = "x" .. kills
	local rank, at = nextTitle(kills)
	local hunterName = HC.Names[c.kind]
	local earned = false
	for i, m in HC.Milestones do
		if kills == m then
			earned = true
			c.sub.Text = "New title: " .. (hunterName or niceName(c.kind)) .. " " .. HC.Ranks[i] .. "!"
			c.sub.TextColor3 = GOLD_LIGHT
		end
	end
	if not earned then
		c.sub.TextColor3 = if moonlit then MOON else MUTED
		if moonlit then
			c.sub.Text = "A Moonlit one - written in silver"
		elseif rank and hunterName then
			c.sub.Text = string.format("%d more for %s %s", at - kills, hunterName, HC.Ranks[rank])
		else
			c.sub.Text = "Defeated - every title earned"
		end
	end
	local lo = prevMilestone(kills)
	local frac = if at then (kills - lo) / math.max(at - lo, 1) else 1
	if earned then
		frac = 1
	end
	if animate then
		tween(c.fill, 0.45, { Size = UDim2.fromScale(frac, 1) }, Enum.EasingStyle.Quint)
		local pop = c.count:FindFirstChild("Pop")
		pop.Scale = 1.45
		tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	else
		c.fill.Size = UDim2.fromScale(frac, 1)
	end
	if moonlit then
		c.name.TextColor3 = MOON
	end
	if earned then
		BookFx.glint(c.body, 5, 0.6, 0.35)
		GameMenu.flagTab("Journal")
	end
end

---------------------------------------------------------------------------------------------------
-- the spark: a gold mote with a short tail, arcing from where the monster fell to the card's book
local function centreOf(o: GuiObject): Vector2
	return o.AbsolutePosition + o.AbsoluteSize / 2 + game:GetService("GuiService"):GetGuiInset()
end

local function spark(fromWorld: Vector3?, c, moonlit: boolean?, onArrive: () -> ())
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local p0 = Vector2.new(vp.X * 0.5, vp.Y * 0.6)
	if fromWorld then
		local v, onScreen = cam:WorldToViewportPoint(fromWorld + Vector3.new(0, 2, 0))
		if onScreen and v.Z > 0 then
			p0 = Vector2.new(v.X, v.Y)
		end
	end
	local color = if moonlit then MOON else GOLD
	local head = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 12), Position = UDim2.fromOffset(p0.X, p0.Y), ZIndex = 10, Parent = gui }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIStroke", { Color = color, Thickness = 3, Transparency = 0.25 }),
	})
	local tail = {}
	for i = 1, 7 do
		local s = 10 - i
		tail[i] = new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0.15 + i * 0.1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(s, s), Position = head.Position, ZIndex = 9, Parent = gui }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		})
	end
	-- a small burst where it lifts off
	BookFx.sparkles(gui, p0.X, p0.Y, 9, 5, 40)
	c.flying = true
	local trail = {}
	local T = 0.62
	local t = 0
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		local a = math.clamp(t / T, 0, 1)
		-- ease in-out along a curve that rises then dives into the card
		local e = if a < 0.5 then 2 * a * a else 1 - (-2 * a + 2) ^ 2 / 2
		local p2 = if c.card.Parent then centreOf(c.icon) else Vector2.new(vp.X - 130, vp.Y * 0.45)
		local mid = (p0 + p2) / 2 + Vector2.new(0, -math.max(120, (p2 - p0).Magnitude * 0.35))
		local p = (1 - e) ^ 2 * p0 + 2 * (1 - e) * e * mid + e * e * p2
		head.Position = UDim2.fromOffset(p.X, p.Y)
		table.insert(trail, 1, p)
		for i, f in tail do
			local q = trail[math.min(i * 2, #trail)]
			f.Position = UDim2.fromOffset(q.X, q.Y)
		end
		if a >= 1 then
			conn:Disconnect()
			head:Destroy()
			for _, f in tail do
				f:Destroy()
			end
			c.flying = false
			BookFx.sparkles(gui, p2.X, p2.Y, 11, 7, 46)
			BookFx.sound("foliage", 0.18, 2.1 + math.random() * 0.2) -- the scratch of a quill
			local pop = c.icon
			pop.Size = UDim2.fromOffset(48, 48)
			tween(pop, 0.3, { Size = UDim2.fromOffset(40, 40) }, Enum.EasingStyle.Back)
			GameMenu.bounce()
			onArrive()
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- kills (server Hunts) and first meetings (the Field Journal in each state push)
local shown = {} -- kind -> the tally a card last showed

-- Hunting chain: kills less than 3.4 s apart build a chain; from two on a gold "x3 chain" pill sits beside
-- the newest card, pops on each kill and fades when the chain breaks.
local CHAIN_GAP = 3.4 -- the same time the newest card stays up
local chain = { n = 0, last = 0, pill = nil :: Frame?, num = nil :: TextLabel?, pop = nil :: UIScale? }
local function bumpChain(c)
	local now = os.clock()
	chain.n = if now - chain.last < CHAIN_GAP then chain.n + 1 else 1
	chain.last = now
	if chain.n < 2 then
		return
	end
	if not chain.pill then
		chain.pill = new("Frame", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.05, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -310, 1, -31), Size = UDim2.fromOffset(84, 34), Parent = side }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			new("UIStroke", { Color = GOLD, Thickness = 1.5, Transparency = 0.2 }),
		})
		chain.pop = new("UIScale", { Parent = chain.pill })
		chain.num = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SERIF, TextSize = 18, TextColor3 = GOLD, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 40, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = chain.pill })
		new("TextLabel", { BackgroundTransparency = 1, Text = "chain", FontFace = SANS_REG, TextSize = 12, TextColor3 = MUTED, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.new(0, 34, 1, 0), TextXAlignment = Enum.TextXAlignment.Right, Parent = chain.pill })
		task.spawn(function()
			while chain.pill do
				task.wait(0.2)
				if os.clock() - chain.last > CHAIN_GAP then
					local p = chain.pill
					chain.pill, chain.n = nil, 0
					tween(p, 0.3, { BackgroundTransparency = 1 })
					for _, d in p:GetDescendants() do
						if d:IsA("TextLabel") then
							tween(d, 0.3, { TextTransparency = 1 })
						elseif d:IsA("UIStroke") then
							tween(d, 0.3, { Transparency = 1 })
						end
					end
					task.delay(0.35, function()
						p:Destroy()
					end)
				end
			end
		end)
	end
	chain.num.Text = "x" .. chain.n
	local _ = c -- (it sits beside the bottom card, level with the Menu button)
	chain.pop.Scale = 1.3
	tween(chain.pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function onKill(kind: string, kills: number, moonlit: boolean, pos: Vector3?)
	local c = cards[kind]
	if not c then
		c = makeCard(kind, false)
		setTally(c, shown[kind] or (kills - 1), false, false)
	end
	c.hideAt = os.clock() + 3.4
	task.defer(bumpChain, c) -- (deferred: the card is laid out by then)
	if GameMenu.calm and GameMenu.calm() then
		-- calm: no spark, the tally simply updates
		setTally(c, kills, moonlit, true)
		shown[kind] = kills
		return
	end
	spark(pos, c, moonlit, function()
		if cards[kind] == c then
			c.hideAt = os.clock() + 3
			setTally(c, kills, moonlit, true)
		end
	end)
	shown[kind] = kills
end

local function onNewEntry(kind: string)
	pcall(function()
		require(script.Parent:WaitForChild("JournalPage")).markNew("mob:" .. kind) -- a "New" tag on its Journal card
	end)
	if cards[kind] then
		return
	end
	local c = makeCard(kind, true)
	c.hideAt = os.clock() + 4.5
	setTally(c, 0, false, false)
	task.delay(0.25, function()
		BookFx.glint(c.body, 5, 0.6, 0.3)
		BookFx.sparkles(gui, centreOf(c.icon).X, centreOf(c.icon).Y, 11, 9, 60)
		BookFx.sound("level", 0.25, 1.4)
	end)
	GameMenu.flagTab("Journal")
end

Remotes:WaitForChild("Combat").OnClientEvent:Connect(function(kind, a, b, c, d)
	if kind == "journal" and type(a) == "string" then
		placeHolder()
		onKill(a, tonumber(b) or 1, c == true, typeof(d) == "Vector3" and d or nil)
	end
end)

local known -- the Field Journal's creature entries at the last state (nil until the first arrives)
Remotes:WaitForChild("State").OnClientEvent:Connect(function(s)
	local fj = type(s) == "table" and s.fieldJournal
	if type(fj) ~= "table" then
		return
	end
	if type(s.hunts) == "table" then
		for k, v in s.hunts do
			if type(v) == "number" and not string.find(k, ":") and not shown[k] then
				shown[k] = v
			end
		end
	end
	-- places found on Moonveil count as journal entries too ("place:<name>")
	if type(s.places) == "table" and next(s.places) then
		fj = table.clone(fj)
		for name in s.places do
			fj["place:" .. name] = true
		end
	end
	if not known then
		known = {}
		for k in fj do
			known[k] = true
		end
		return
	end
	for k in fj do
		if not known[k] then
			known[k] = true
			local kind = string.match(k, "^mob:(.+)$")
			if kind and kind ~= "Dummy" then
				placeHolder()
				onNewEntry(kind)
			elseif string.sub(k, 1, 5) == "item:" or string.sub(k, 1, 6) == "place:" then
				-- a new material or place: a "New" tag on its Journal card and the Journal tab marked
				pcall(function()
					require(script.Parent:WaitForChild("JournalPage")).markNew(k)
				end)
				GameMenu.flagTab("Journal")
			end
		end
	end
end)

-- Studio checks only: workspace attribute JournalTest = "Kind" fakes a kill of that kind at the player;
-- "new:Kind" fakes a first meeting
if RunService:IsStudio() then
	workspace:GetAttributeChangedSignal("JournalTest"):Connect(function()
		local v = workspace:GetAttribute("JournalTest")
		if type(v) ~= "string" or v == "" then
			return
		end
		placeHolder()
		local kind = string.match(v, "^new:(.+)$")
		if kind then
			onNewEntry(kind)
		else
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local n = (shown[v] or 0) + 1
			onKill(v, n, false, root and (root.Position + root.CFrame.LookVector * 10))
		end
	end)
end
