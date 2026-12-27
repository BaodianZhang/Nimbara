-- Tracker: today's tasks at a glance, under the Menu button on the right. Each daily challenge shows its
-- progress and a fine bar; one that's done glows and can be claimed right here (server "Claim"); claimed
-- ones are ticked off. Progress pops as it rises and a finished task sparkles. Click the header to fold
-- the list away (remembered for the session). Hidden while the Menu book is open.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
local TRACK = Color3.fromRGB(54, 60, 98)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local SANS_REG = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
local W = 262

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

local function def(id: string)
	for _, c in Config.ChallengePool do
		if c.id == id then
			return c
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------
local gui = new("ScreenGui", { Name = "Tracker", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local panel = new("CanvasGroup", { Name = "Today", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0.45, 50), Size = UDim2.fromOffset(W, 40), Parent = gui })
local scale = new("UIScale", { Parent = panel })
local body = new("Frame", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.12, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4), Parent = panel }, {
	new("UICorner", { CornerRadius = UDim.new(0, 14) }),
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 200, 215)) }),
	new("UIStroke", { Color = GOLD, Thickness = 1.2, Transparency = 0.55 }),
})
-- header: a diamond, TODAY, the count done and a fold chevron
local header = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), Parent = body })
new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(18, 18), Size = UDim2.fromOffset(7, 7), Parent = header })
new("TextLabel", { BackgroundTransparency = 1, Text = "Today", FontFace = SERIF, TextSize = 15, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -90, 1, 0), Parent = header })
local countLbl = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SANS, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -34, 0, 0), Size = UDim2.fromOffset(60, 36), Parent = header })
local chevron = new("TextLabel", { BackgroundTransparency = 1, Text = "^", FontFace = SANS, TextSize = 16, TextColor3 = MUTED, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 2), Size = UDim2.fromOffset(16, 16), Parent = header })
local list = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -36), Parent = body }, {
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 8) }),
})

local folded = false
-- on touch screens the list starts folded (the header still shows the count), so it never sits over the
-- on-screen buttons; a tap on the header opens it
local UserInputService = game:GetService("UserInputService")
local touchFolded = false
local function touchCheck()
	local ok, touch = pcall(function()
		return UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end)
	if ok and touch and not touchFolded then
		touchFolded = true
		folded = true
	end
end
touchCheck()
local rows = {} -- index -> { frame, text, num, fill, btn, check, last, claimed }

local function layout(animate: boolean)
	local h = 36
	if not folded then
		for _, r in rows do
			h += r.frame.Size.Y.Offset + 2
		end
		h += 8
	end
	list.Visible = not folded
	chevron.Rotation = if folded then 180 else 0
	if animate then
		tween(panel, 0.25, { Size = UDim2.fromOffset(W, h) }, Enum.EasingStyle.Quint)
	else
		panel.Size = UDim2.fromOffset(W, h)
	end
end

pcall(function()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		touchCheck()
		layout(true)
	end)
end)
header.Activated:Connect(function()
	folded = not folded
	BookFx.sound("click", 0.3, 1.3)
	layout(true)
end)
header.MouseEnter:Connect(function()
	tween(body.UIStroke, 0.15, { Transparency = 0.2 })
end)
header.MouseLeave:Connect(function()
	tween(body.UIStroke, 0.2, { Transparency = 0.55 })
end)

local function makeRow(i: number)
	local frame = new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = i, Parent = list }, {
		new("UICorner", { CornerRadius = UDim.new(0, 8) }),
	})
	local r = { frame = frame }
	r.check = new("Frame", { BackgroundColor3 = TRACK, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0, 15), Size = UDim2.fromOffset(12, 12), Parent = frame }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	r.tick = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SANS, TextSize = 11, TextColor3 = LEATHER, Size = UDim2.fromScale(1, 1), Parent = r.check })
	r.text = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SANS_REG, TextSize = 13, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(22, 5), Size = UDim2.new(1, -74, 0, 18), Parent = frame })
	r.num = new("TextLabel", { BackgroundTransparency = 1, Text = "", FontFace = SANS, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 5), Size = UDim2.fromOffset(50, 18), Parent = frame }, {
		new("UIScale", { Name = "Pop" }),
	})
	local track = new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, Position = UDim2.fromOffset(22, 28), Size = UDim2.new(1, -22, 0, 3), Parent = frame }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	r.fill = new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	r.track = track
	r.btn = new("TextButton", {
		Visible = false, Text = "Claim", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 3), Size = UDim2.fromOffset(58, 22),
		BackgroundColor3 = GOLD, TextColor3 = LEATHER, FontFace = SANS, TextSize = 13, Parent = frame,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	r.btn.MouseEnter:Connect(function()
		tween(r.btn, 0.12, { BackgroundColor3 = GOLD_LIGHT })
	end)
	r.btn.MouseLeave:Connect(function()
		tween(r.btn, 0.15, { BackgroundColor3 = GOLD })
	end)
	r.btn.Activated:Connect(function()
		r.btn.Text = "..."
		BookFx.sound("click", 0.4, 1)
		task.spawn(function()
			local okCall, ok, msg = pcall(Remotes.Request.InvokeServer, Remotes.Request, "Claim", i)
			if not (okCall and ok) then
				r.btn.Text = "Claim"
				return
			end
			-- the reward floats up from the row and fades
			local at = r.frame.AbsolutePosition
			local lbl = new("TextLabel", {
				BackgroundTransparency = 1, Text = tostring(msg or "Claimed"):gsub("  %- .*", ""), FontFace = SANS, TextSize = 14,
				TextColor3 = GOLD_LIGHT, TextStrokeTransparency = 0.5, AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.fromOffset(at.X + r.frame.AbsoluteSize.X, at.Y), Size = UDim2.fromOffset(240, 20),
				TextXAlignment = Enum.TextXAlignment.Right, Parent = gui,
			})
			tween(lbl, 1.3, { Position = lbl.Position - UDim2.fromOffset(0, 34), TextTransparency = 1, TextStrokeTransparency = 1 }, Enum.EasingStyle.Quad)
			task.delay(1.4, function()
				lbl:Destroy()
			end)
			BookFx.sound("coins", 0.35, 1.1)
		end)
	end)
	rows[i] = r
	return r
end

local function render(daily, first: boolean)
	local entries = type(daily) == "table" and daily.list
	if type(entries) ~= "table" or #entries == 0 then
		panel.Visible = false
		return
	end
	panel.Visible = true
	local done = 0
	for i, c in entries do
		local d = def(c.id)
		if not d then
			continue
		end
		local r = rows[i] or makeRow(i)
		local prog = math.min(c.progress or 0, d.goal)
		local finished = prog >= d.goal
		local claimed = c.claimed == true
		if claimed then
			done += 1
		end
		r.text.Text = string.format(d.text, d.goal)
		r.num.Text = string.format("%d/%d", prog, d.goal)
		r.num.Visible = not finished -- a done task shows its Claim button, a claimed one just the tick
		r.frame.Size = UDim2.new(1, 0, 0, if claimed then 28 else 40) -- claimed tasks tuck up small
		r.btn.Visible = finished and not claimed
		if r.btn.Visible then
			r.btn.Text = "Claim"
		end
		r.text.TextColor3 = if claimed then MUTED else INK
		r.text.TextTransparency = if claimed then 0.35 else 0
		r.check.BackgroundColor3 = if claimed then GOLD else (if finished then GOLD_LIGHT else TRACK)
		r.tick.Text = if claimed then "✓" else ""
		r.frame.BackgroundTransparency = if finished and not claimed then 0.86 else 1
		r.track.Visible = not claimed
		local frac = prog / d.goal
		local grew = r.last and prog > r.last
		if grew and not first then
			tween(r.fill, 0.45, { Size = UDim2.fromScale(frac, 1) }, Enum.EasingStyle.Quint)
			local pop = r.num:FindFirstChild("Pop")
			pop.Scale = 1.35
			tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			if finished then
				-- done: a glint across the row and sparkles from its bullet
				BookFx.glint(r.frame, 3, 0.55, 0.4)
				local c0 = r.check.AbsolutePosition + r.check.AbsoluteSize / 2
				BookFx.sparkles(gui, c0.X, c0.Y, 5, 8, 50)
				BookFx.sound("level", 0.25, 1.5)
			end
		else
			r.fill.Size = UDim2.fromScale(frac, 1)
		end
		if claimed and r.claimed == false and not first then
			local c0 = r.check.AbsolutePosition + r.check.AbsoluteSize / 2
			BookFx.sparkles(gui, c0.X, c0.Y, 5, 10, 60)
		end
		r.last, r.claimed = prog, claimed
	end
	for i = #entries + 1, #rows do
		if rows[i] then
			rows[i].frame:Destroy()
			rows[i] = nil
		end
	end
	countLbl.Text = string.format("%d / %d", done, #entries)
	if done == #entries then
		countLbl.Text = "All done"
		countLbl.TextColor3 = GOLD
	else
		countLbl.TextColor3 = MUTED
	end
	layout(not first)
end

local gotFirst = false
local lastDaily
Remotes:WaitForChild("State").OnClientEvent:Connect(function(s)
	if type(s) == "table" and s.daily then
		lastDaily = s.daily
		render(s.daily, not gotFirst)
		gotFirst = true
	end
end)

-- Studio only: workspace attribute TrackerTest = "index:progress[:claimed]" fakes a change locally
if game:GetService("RunService"):IsStudio() then
	workspace:GetAttributeChangedSignal("TrackerTest"):Connect(function()
		local v = workspace:GetAttribute("TrackerTest")
		if type(v) ~= "string" or not lastDaily then
			return
		end
		local i, prog, cl = v:match("^(%d+):(%d+):?(%a*)")
		local e = lastDaily.list[tonumber(i) or 0]
		if e then
			local copy = table.clone(lastDaily)
			copy.list = table.clone(lastDaily.list)
			copy.list[tonumber(i)] = { id = e.id, progress = tonumber(prog), claimed = cl == "claimed" }
			lastDaily = copy
			render(copy, false)
		end
	end)
end

-- size with the screen like the rest of the HUD, sit under the Menu button, and step aside while the
-- Menu book is open
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 1280, v.Y / 760), 0.6, 1.15) * (player:GetAttribute("SettingUi") or 1)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
player:GetAttributeChangedSignal("SettingUi"):Connect(rescale)
local hiddenForMenu = false
task.spawn(function()
	while gui.Parent do
		local b = GameMenu.button()
		if b and b.AbsoluteSize.X > 0 then
			local gap = 14 * scale.Scale
			panel.Position = UDim2.new(1, -16, 0, b.AbsolutePosition.Y + b.AbsoluteSize.Y + gap)
		end
		local open = GameMenu.isOpen() or GameMenu.settings().today == false -- (Settings: Today list off)
		if open ~= hiddenForMenu then
			hiddenForMenu = open
			if not open then
				body.Visible = true
			end
			tween(panel, 0.2, { GroupTransparency = if open then 1 else 0 })
			if open then
				task.delay(0.22, function()
					body.Visible = not hiddenForMenu -- hidden, so it can't catch clicks either
				end)
			end
		end
		task.wait(0.2)
	end
end)
