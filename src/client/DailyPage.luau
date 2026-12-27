-- DailyPage: the Menu's Daily page. A header card with three diamonds that light up as tasks are
-- claimed (all three = the bonus shards) and when new tasks come; then one card per task with its
-- reward, a gold bar and a Claim button (or a tick once claimed).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Config"))

local DailyPage = {}

local CARD = Color3.fromRGB(36, 42, 78)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_LIGHT = Color3.fromRGB(255, 240, 200)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(150, 156, 186)
local TRACK = Color3.fromRGB(58, 64, 104)
local DARK = Color3.fromRGB(34, 30, 56)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local SANS_REG = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)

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
local function text(parent, props)
	props.BackgroundTransparency = 1
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.Parent = parent
	return new("TextLabel", props)
end
local function card(row, h)
	local f = row(h)
	f.BackgroundColor3 = CARD
	f.BackgroundTransparency = 0.05
	new("UIStroke", { Color = GOLD, Transparency = 0.8, Thickness = 1, Parent = f })
	return f
end
local function fmt(sec: number): string
	sec = math.max(0, math.floor(sec))
	local h, m = sec // 3600, (sec % 3600) // 60
	return if h > 0 then string.format("%dh %02dm", h, m) else string.format("%dm", m)
end

local function def(id)
	for _, d in Config.ChallengePool do
		if d.id == id then
			return d
		end
	end
	return nil
end

-- deps: row, state, windowTitle, windowSub, act
function DailyPage.render(deps)
	local row, state = deps.row, deps.state
	local daily = state.daily
	deps.windowTitle.Text = "Daily"
	deps.windowSub.Text = "New tasks in " .. fmt((daily.day + 1) * 86400 - os.time())

	-- header: three diamonds for three tasks, the bonus for finishing them all
	local claimed = 0
	for _, c in daily.list do
		if c.claimed then
			claimed += 1
		end
	end
	-- the daily gift (the card that greets you each day), so it can still be claimed after closing it
	local login = state.login
	if login and Config.LoginRewards and login.streak and login.streak >= 1 then
		local got = login.claimed == login.last
		local n = #Config.LoginRewards
		local g = card(row, 70)
		if not got then
			g:FindFirstChildOfClass("UIStroke").Transparency = 0.35
		end
		text(g, { Text = string.format("Daily gift  -  day %d of %d", login.streak, n), FontFace = SERIF, TextSize = 16, TextColor3 = GOLD, Position = UDim2.fromOffset(18, 12), Size = UDim2.new(1, -150, 0, 22) })
		for i = 1, n do
			local lit = i < login.streak or (i == login.streak and got)
			local here = i == login.streak and not got
			new("Frame", {
				BackgroundColor3 = if lit then GOLD elseif here then GOLD_LIGHT else TRACK, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = if here then 0.3 else 0,
				Position = UDim2.fromOffset(24 + (i - 1) * 20, 48), Size = UDim2.fromOffset(if i == n then 11 else 9, if i == n then 11 else 9), Parent = g,
			}, { corner(2) })
		end
		if got then
			text(g, { Text = "Back tomorrow", FontFace = SANS, TextSize = 14, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(120, 24) })
		else
			local b = new("TextButton", {
				Text = "Claim", FontFace = SANS, TextSize = 15, TextColor3 = DARK, BackgroundColor3 = GOLD, AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(96, 34), Parent = g,
			}, { corner(17) })
			b.MouseEnter:Connect(function()
				TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = GOLD_LIGHT }):Play()
			end)
			b.MouseLeave:Connect(function()
				TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = GOLD }):Play()
			end)
			b.Activated:Connect(deps.act("Claim", "login"))
		end
	end

	local head = card(deps.row, 74)
	head.BackgroundTransparency = 0.25
	text(head, { Text = if claimed >= #daily.list then "All done for today" else "Today's tasks", FontFace = SERIF, TextSize = 17, TextColor3 = GOLD, Position = UDim2.fromOffset(18, 14), Size = UDim2.new(1, -150, 0, 24) })
	text(head, {
		Text = if daily.bonus then string.format("Bonus claimed: +%d shards", Config.ChallengeAllBonusShards) else string.format("Finish all %d for +%d bonus shards", #daily.list, Config.ChallengeAllBonusShards),
		FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, Position = UDim2.fromOffset(18, 40), Size = UDim2.new(1, -150, 0, 18),
	})
	for i = 1, #daily.list do
		local lit = i <= claimed
		local d = new("Frame", {
			BackgroundColor3 = if lit then GOLD else TRACK, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -30 - (#daily.list - i) * 30, 0.5, 0), Size = UDim2.fromOffset(14, 14), Parent = head,
		}, { corner(3) })
		if lit then
			new("UIStroke", { Color = GOLD_LIGHT, Transparency = 0.3, Thickness = 1, Parent = d })
		end
	end

	for i, c in daily.list do
		local d = def(c.id)
		if not d then
			continue
		end
		local prog = math.min(c.progress, d.goal)
		local done = prog >= d.goal
		local f = card(row, 78)
		if c.claimed then
			f.BackgroundTransparency = 0.45
		end
		-- bullet: empty ring, glowing when done, ticked when claimed
		local dot = new("Frame", { BackgroundColor3 = if c.claimed then GOLD elseif done then GOLD_LIGHT else TRACK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(26, 26), Size = UDim2.fromOffset(16, 16), Parent = f }, { corner(8) })
		if c.claimed then
			text(dot, { Text = "✓", FontFace = SANS, TextSize = 12, TextColor3 = DARK, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) })
		end
		text(f, { Text = string.format(d.text, d.goal), FontFace = SERIF, TextSize = 15, TextColor3 = if c.claimed then MUTED else INK, Position = UDim2.fromOffset(46, 14), Size = UDim2.new(1, -170, 0, 22) })
		text(f, { Text = string.format("%d coins  +  %d shard%s", d.coins, d.shards, if d.shards == 1 then "" else "s"), FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, Position = UDim2.fromOffset(46, 36), Size = UDim2.new(1, -170, 0, 16) })
		if not c.claimed then
			local track = new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, Position = UDim2.fromOffset(46, 60), Size = UDim2.new(1, -170, 0, 4), Parent = f }, { corner(2) })
			local fill = new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track }, { corner(2) })
			TweenService:Create(fill, TweenInfo.new(0.5, Enum.EasingStyle.Quint), { Size = UDim2.fromScale(prog / d.goal, 1) }):Play()
		end
		-- right side: the count, a Claim button, or Claimed
		if done and not c.claimed then
			local b = new("TextButton", {
				Text = "Claim", FontFace = SANS, TextSize = 15, TextColor3 = DARK, BackgroundColor3 = GOLD, AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(96, 34), Parent = f,
			}, { corner(17) })
			b.MouseEnter:Connect(function()
				TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = GOLD_LIGHT }):Play()
			end)
			b.MouseLeave:Connect(function()
				TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = GOLD }):Play()
			end)
			b.Activated:Connect(deps.act("Claim", i))
		else
			text(f, {
				Text = if c.claimed then "Claimed" else string.format("%d / %d", prog, d.goal), FontFace = SANS, TextSize = 15,
				TextColor3 = if c.claimed then GOLD else MUTED, TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(100, 24),
			})
		end
	end
end

return DailyPage
