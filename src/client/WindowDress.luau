--!strict
-- WindowDress: dresses the shared one-at-a-time window (Market, Seeds, Pen, Island Heart, Sky Gate,
-- Wardrobe...) in the Menu book's look: deep page colour, double gold rim, serif title, a gold divider,
-- a round gold close button, and a soft drop-in with a shimmer along the rim when it opens.
-- Rows the menus add are re-tinted to match. Chat is held hidden while the window is open, as the book does.

local TweenService = game:GetService("TweenService")

local WindowDress = {}

local PAGE_TOP = Color3.fromRGB(34, 40, 76)
local ROW = Color3.fromRGB(32, 38, 70)
local BUTTON = Color3.fromRGB(48, 56, 100)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_DK = Color3.fromRGB(150, 116, 60)
local MUTED = Color3.fromRGB(170, 176, 204)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local function new(class: string, props: { [string]: any }, children: { Instance }?): any
	local o = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then
			(o :: any)[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if props.Parent then
		o.Parent = props.Parent
	end
	return o
end

local function tween(o: Instance, t: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local function diamond(parent: Instance, pos: UDim2, size: number, z: number)
	return new("Frame", {
		BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = pos, Size = UDim2.fromOffset(size, size), ZIndex = z, Parent = parent,
	})
end

function WindowDress.apply(window: Frame, title: TextLabel, sub: TextLabel, content: ScrollingFrame, C: any)
	local BookFx = require(script.Parent:WaitForChild("BookFx")) :: any
	local z = window.ZIndex
	local homeParent = window.Parent
	-- the Menu book borrows this window as its right page (GameMenu dockWindow): the page has its own
	-- frame and close button, so these extras only show when the window stands on its own
	local extras: { GuiObject } = {}

	-- page and rim
	window.BackgroundColor3 = PAGE_TOP
	window.BackgroundTransparency = 0.02
	local stroke = window:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = GOLD
		stroke.Thickness = 1.6
		stroke.Transparency = 0.2
	else
		stroke = new("UIStroke", { Color = GOLD, Thickness = 1.6, Transparency = 0.2, Parent = window })
	end
	local cornerObj = window:FindFirstChildOfClass("UICorner")
	if cornerObj then
		cornerObj.CornerRadius = UDim.new(0, 16)
	end
	-- UIGradient multiplies the colour, so fade from full to a little darker rather than between two dark tones
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(176, 176, 190)), Parent = window })
	-- a shimmer that runs along the rim when the window opens
	local shimmer = new("UIGradient", {
		Rotation = 35, Offset = Vector2.new(-1.2, 0),
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, GOLD), ColorSequenceKeypoint.new(0.45, GOLD),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 248, 226)),
			ColorSequenceKeypoint.new(0.55, GOLD), ColorSequenceKeypoint.new(1, GOLD),
		}),
		Parent = stroke,
	})
	-- inner hairline rim
	extras[#extras + 1] = new("Frame", {
		Name = "InnerRim", BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12), ZIndex = z, Parent = window,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 12) }),
		new("UIStroke", { Color = GOLD_DK, Thickness = 1, Transparency = 0.55 }),
	})
	-- tiny gold diamonds on the corners of the inner rim
	for _, p in { UDim2.fromOffset(14, 14), UDim2.new(1, -14, 0, 14), UDim2.new(0, 14, 1, -14), UDim2.new(1, -14, 1, -14) } do
		extras[#extras + 1] = diamond(window, p, 5, z + 1)
	end

	-- header
	title.FontFace = SERIF
	title.TextColor3 = GOLD
	title.TextSize = 23
	title.Position = UDim2.fromOffset(26, 14)
	sub.TextColor3 = MUTED
	sub.TextSize = 14
	sub.Position = UDim2.fromOffset(26, 44)
	sub.Size = UDim2.new(1, -52, 0, 34)
	-- gold divider under the header, fading at both ends, with a diamond in the middle
	local divider = new("Frame", {
		Name = "Divider", BackgroundColor3 = GOLD, BorderSizePixel = 0, BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 80), Size = UDim2.new(1, -60, 0, 1), ZIndex = z + 1, Parent = window,
	}, {
		new("UIGradient", { Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0), NumberSequenceKeypoint.new(0.8, 0), NumberSequenceKeypoint.new(1, 1),
		}) }),
	})
	diamond(window, UDim2.new(0.5, 0, 0, 80), 7, z + 2)
	content.Position = UDim2.fromOffset(14, 90)
	content.Size = UDim2.new(1, -28, 1, -104)
	content.ScrollBarImageColor3 = GOLD_DK

	-- close button: the plain "X" becomes a round gold mark that turns on hover
	for _, b in window:GetChildren() do
		if b:IsA("TextButton") and b.Text == "X" then
			b.Text = "×"
			b.TextSize = 26
			b.FontFace = SERIF
			b.TextColor3 = GOLD
			b.BackgroundColor3 = Color3.fromRGB(28, 33, 62)
			b.Position = UDim2.new(1, -48, 0, 16)
			b.Size = UDim2.fromOffset(32, 32)
			local c = b:FindFirstChildOfClass("UICorner")
			if c then
				c.CornerRadius = UDim.new(1, 0)
			end
			new("UIStroke", { Color = GOLD, Transparency = 0.45, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
			b.MouseEnter:Connect(function()
				tween(b, 0.25, { Rotation = 90 })
			end)
			b.MouseLeave:Connect(function()
				tween(b, 0.25, { Rotation = 0 })
			end)
			extras[#extras + 1] = b
		end
	end
	local function docked(): boolean
		return window.Parent ~= homeParent
	end
	local drop: Tween? = nil
	local function syncDock()
		for _, e in extras do
			e.Visible = not docked()
		end
		if docked() and drop then
			drop:Cancel() -- the book places the page itself
			drop = nil
			window.Rotation = 0
		end
	end
	window:GetPropertyChangedSignal("Parent"):Connect(syncDock)

	-- rows and buttons the menus add: match the page instead of the old grey-blue
	local plain, accent, yellow = C.panel2, C.accent, C.gold
	local function dress(o: Instance)
		if window.Parent ~= homeParent then
			return -- the Menu book's pages have their own look
		end
		if o:IsA("GuiObject") and o.BackgroundTransparency >= 0.99 then
			return -- layout-only frames stay invisible
		end
		if o:IsA("TextButton") and (o.BackgroundColor3 == accent or o.BackgroundColor3 == yellow) then -- one soft gold for every main action
			o.BackgroundColor3 = GOLD
			o.TextColor3 = Color3.fromRGB(40, 30, 16)
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(214, 200, 176)), Parent = o })
			return
		end
		if o:IsA("TextButton") and o.BackgroundColor3 == plain then
			o.BackgroundColor3 = BUTTON
			if not o:FindFirstChildOfClass("UIStroke") then
				new("UIStroke", { Color = GOLD_DK, Transparency = 0.6, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = o })
			end
			return
		end
		if o:IsA("GuiObject") and o.BackgroundColor3 == plain then
			o.BackgroundColor3 = ROW
			if o:IsA("Frame") and o.Parent == content and not o:FindFirstChildOfClass("UIStroke") then
				new("UIStroke", { Color = GOLD_DK, Transparency = 0.7, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = o })
			end
		end
	end
	content.DescendantAdded:Connect(function(o)
		task.defer(dress, o) -- after the menu has set its colours
	end)

	-- opening: drop in with a little settle, rim shimmer, chat held away; closing gives chat back
	local home = window.Position
	local function onVisible()
		if docked() then
			syncDock()
			if window.Visible then
				divider.Size = UDim2.new(0, 0, 0, 1)
				tween(divider, 0.6, { Size = UDim2.new(1, -60, 0, 1) })
			end
			return -- the book does its own opening
		end
		if window.Visible then
			BookFx.holdChat("window", true)
			window.Position = home + UDim2.fromOffset(0, 22)
			window.Rotation = -1.2
			drop = tween(window, 0.45, { Position = home, Rotation = 0 }, Enum.EasingStyle.Back)
			shimmer.Offset = Vector2.new(-1.2, 0)
			tween(shimmer, 0.9, { Offset = Vector2.new(1.2, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			divider.Size = UDim2.new(0, 0, 0, 1)
			tween(divider, 0.6, { Size = UDim2.new(1, -60, 0, 1) })
		else
			window.Position = home
			window.Rotation = 0
			BookFx.holdChat("window", false)
		end
	end
	window:GetPropertyChangedSignal("Visible"):Connect(onVisible)
end

return WindowDress
