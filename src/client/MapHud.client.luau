--!strict
-- MapHud: the island map on screen, painted by MapData from what the island really holds.
--   minimap   a round window at the top right that follows you: north is up, your arrow turns as you do,
--             a soft cone shows where the camera looks, other players are little dots, and the place
--             you're in is named under it. Click it (or press N) for the big map.
--   Map page  in the Menu book: the whole island with its named places (a "?" until you've found one),
--             you and everyone else on it. Scroll or pinch to zoom, drag to look around.
-- It only appears where the server offers a map (MapService), so islands without one show nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local AssetService = game:GetService("AssetService")

local player = Players.LocalPlayer
local MapData = require(script.Parent:WaitForChild("MapData"))
local GameMenu = require(script.Parent:WaitForChild("GameMenu"))
local Remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")

local LEATHER = Color3.fromRGB(30, 36, 72)
local LEATHER_DK = Color3.fromRGB(17, 20, 44)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_DK = Color3.fromRGB(150, 116, 60)
local INK = Color3.fromRGB(236, 232, 220)
local MAP_INK = Color3.fromRGB(52, 44, 92)
local SKY_TOP = Color3.fromRGB(196, 214, 246)
local SKY_LOW = Color3.fromRGB(246, 214, 226)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SERIF_IT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)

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
	o.Parent = props.Parent
	return o
end
local function round(px: number?)
	return new("UICorner", { CornerRadius = if px then UDim.new(0, px) else UDim.new(1, 0) })
end
local function stroke(c: Color3, t: number, tr: number?)
	return new("UIStroke", { Color = c, Thickness = t, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function skyGradient()
	return new("UIGradient", { Rotation = 90, Color = ColorSequence.new(SKY_TOP, SKY_LOW) })
end

---------------------------------------------------------------------------------------------------
-- little painted images: the player's arrow and the camera's view cone (drawn once, crisp at any size)
local function paint(size: number, fn: (number, number) -> (number, number, number, number)): EditableImage?
	local img = AssetService:CreateEditableImage({ Size = Vector2.new(size, size) })
	if not img then
		return nil
	end
	local b = buffer.create(size * size * 4)
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local r, g, bl, a = fn(x + 0.5, y + 0.5)
			local o = (y * size + x) * 4
			buffer.writeu8(b, o, math.clamp(math.floor(r), 0, 255))
			buffer.writeu8(b, o + 1, math.clamp(math.floor(g), 0, 255))
			buffer.writeu8(b, o + 2, math.clamp(math.floor(bl), 0, 255))
			buffer.writeu8(b, o + 3, math.clamp(math.floor(a * 255), 0, 255))
		end
	end
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), b)
	return img
end

-- distance from a point to the arrow's outline (negative inside): a sleek pointer with a notch at its tail
local ARROW = { Vector2.new(32, 6), Vector2.new(52, 54), Vector2.new(32, 43), Vector2.new(12, 54) }
local function arrowDist(x: number, y: number): number
	local p = Vector2.new(x, y)
	local best = math.huge
	local inside = false
	local n = #ARROW
	for i = 1, n do
		local a, b = ARROW[i], ARROW[i % n + 1]
		local ab = b - a
		local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
		best = math.min(best, (p - (a + ab * t)).Magnitude)
		if (a.Y > y) ~= (b.Y > y) and x < (b.X - a.X) * (y - a.Y) / (b.Y - a.Y) + a.X then
			inside = not inside
		end
	end
	return if inside then -best else best
end
local arrowImg = paint(64, function(x, y)
	local d = arrowDist(x, y)
	-- a soft shadow down-right first
	local sd = arrowDist(x - 2, y - 3)
	local shadowA = math.clamp((3 - sd) / 4, 0, 1) * 0.35
	if d > 4.5 then
		return 30, 24, 60, shadowA
	end
	local r, g, b
	if d < -3.2 then
		-- the body: cream, lit on its left half
		if x < 32 then
			r, g, b = 255, 252, 240
		else
			r, g, b = 236, 226, 206
		end
	elseif d < 0.4 then
		r, g, b = 236, 196, 110 -- gold edge
	else
		r, g, b = 52, 44, 92 -- ink outline
	end
	local a = math.clamp(4.5 - d, 0, 1)
	return r, g, b, math.max(a, shadowA)
end)
local coneImg = paint(128, function(x, y)
	local dx, dy = x - 64, y - 64
	local r = math.sqrt(dx * dx + dy * dy)
	local ang = math.abs(math.deg(math.atan2(dx, -dy)))
	local edge = math.clamp((38 - ang) / 8, 0, 1)
	local fade = math.clamp(1 - r / 64, 0, 1)
	return 255, 248, 226, edge * fade * fade * 0.55
end)

local function arrowLabel(size: number, parent: Instance, z: number?): ImageLabel
	local l = new("ImageLabel", { Name = "Arrow", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), ZIndex = z or 5, Parent = parent })
	if arrowImg then
		l.ImageContent = Content.fromObject(arrowImg)
	end
	return l
end
local function coneLabel(size: number, parent: Instance): ImageLabel
	local l = new("ImageLabel", { Name = "View", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), ZIndex = 4, Parent = parent })
	if coneImg then
		l.ImageContent = Content.fromObject(coneImg)
	end
	return l
end

-- where you are and which way you face, and where the camera looks
local function me(): (Vector3?, number, number)
	local ch = player.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil, 0, 0
	end
	local lv = root.CFrame.LookVector
	local cv = workspace.CurrentCamera.CFrame.LookVector
	return root.Position, math.deg(math.atan2(lv.X, -lv.Z)), math.deg(math.atan2(cv.X, -cv.Z))
end

---------------------------------------------------------------------------------------------------
-- discovered places (from the server's state)
local found: { [string]: boolean } = {}
Remotes:WaitForChild("State").OnClientEvent:Connect(function(s)
	if type(s) == "table" and type(s.places) == "table" then
		for k, v in s.places do
			if v then
				found[k] = true
			end
		end
	end
end)

-- the named places, one point each (a place made of several zones sits at their middle)
local function namedPlaces(): { { any } }
	local sum: { [string]: { number } } = {}
	local order = {}
	for _, p in MapData.places() do
		local s = sum[p[1]]
		if not s then
			s = { 0, 0, 0 }
			sum[p[1]] = s
			table.insert(order, p[1])
		end
		s[1] += p[2]
		s[2] += p[3]
		s[3] += 1
	end
	local out = {}
	for _, name in order do
		local s = sum[name]
		table.insert(out, { name, s[1] / s[3], s[2] / s[3] })
	end
	return out
end

---------------------------------------------------------------------------------------------------
-- the minimap
local gui = new("ScreenGui", { Name = "MapHud", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 3, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local SIZE = 150
local VIEW = 230 -- studs across the minimap

local mini = new("TextButton", {
	Name = "Minimap", Text = "", AutoButtonColor = false, Visible = false, BackgroundColor3 = LEATHER_DK,
	AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 10), Size = UDim2.fromOffset(SIZE, SIZE), Parent = gui,
}, { round(), stroke(GOLD, 3) })
local miniScale = new("UIScale", { Parent = mini })
local clip = new("CanvasGroup", {
	BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, -10, 1, -10), Parent = mini,
}, { round(), skyGradient() })
local miniImg = new("ImageLabel", { BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromOffset(10, 10), ZIndex = 2, Parent = clip })
local miniDots = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = clip })
local miniCone = coneLabel(150, clip)
miniCone.Position = UDim2.fromScale(0.5, 0.5)
local miniArrow = arrowLabel(26, clip, 6)
miniArrow.Position = UDim2.fromScale(0.5, 0.5)
-- a soft inner shade round the rim, so the map sinks into its frame
new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = clip }, { round(), stroke(MAP_INK, 6, 0.75) })
new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -4, 1, -4), Parent = mini }, { round(), stroke(GOLD, 1, 0.5) })
-- north: a gold badge on the rim, and small diamonds for the other three
local nBadge = new("Frame", { BackgroundColor3 = GOLD, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(22, 22), ZIndex = 8, Parent = mini }, { round(), stroke(LEATHER_DK, 2) })
new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "N", FontFace = SERIF, TextSize = 12, TextColor3 = LEATHER_DK, ZIndex = 9, Parent = nBadge })
for _, pos in { UDim2.new(1, -2, 0.5, 0), UDim2.new(0.5, 0, 1, -2), UDim2.new(0, 2, 0.5, 0) } do
	new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(7, 7), ZIndex = 8, Parent = mini }, { stroke(LEATHER_DK, 1.5) })
end
-- the place you're in, on a ribbon under the map
local ribbon = new("Frame", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.08, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.fromOffset(SIZE + 10, 24), ZIndex = 8, Parent = mini }, { round(12), stroke(GOLD, 1.2, 0.35) })
local areaLbl = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(8, 0), Text = "Moonveil", FontFace = SERIF, TextSize = 12, TextColor3 = GOLD, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 9, Parent = ribbon })
local keyChip = new("Frame", { BackgroundColor3 = LEATHER_DK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -2, 0.5, 0), Size = UDim2.fromOffset(20, 20), ZIndex = 9, Parent = ribbon }, { round(6), stroke(GOLD, 1) })
new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "N", FontFace = SERIF, TextSize = 11, TextColor3 = GOLD, ZIndex = 10, Parent = keyChip })
keyChip.Visible = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse

mini.MouseEnter:Connect(function()
	TweenService:Create(miniScale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1.05 }):Play()
end)
mini.MouseLeave:Connect(function()
	TweenService:Create(miniScale, TweenInfo.new(0.2), { Scale = 1 }):Play()
end)

local function setArea()
	local a = player:GetAttribute("AreaNow")
	local text = if type(a) == "string" then a else "Moonveil"
	if areaLbl.Text ~= text then
		areaLbl.Text = text
		areaLbl.TextTransparency = 1
		TweenService:Create(areaLbl, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	end
end
player:GetAttributeChangedSignal("AreaNow"):Connect(setArea)

-- other players' dots, kept per player
local function dotFor(holder: Instance, p: Player, size: number, named: boolean): Frame
	local dot = holder:FindFirstChild(p.Name) :: Frame?
	if dot then
		return dot
	end
	local f = new("Frame", { Name = p.Name, BackgroundColor3 = Color3.fromRGB(255, 252, 240), AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), ZIndex = 4, Parent = holder }, { round(), stroke(Color3.fromRGB(92, 176, 140), 2) })
	if named then
		new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(120, 14), Text = p.DisplayName, FontFace = SANS, TextSize = 12, TextColor3 = MAP_INK, TextStrokeColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.3, ZIndex = 4, Parent = f })
	end
	return f
end
local function placeDots(holder: Instance, size: number, named: boolean, toPos: (Vector3) -> UDim2?)
	local seen = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local pos = root and toPos(root.Position)
			if pos then
				local f = dotFor(holder, p, size, named)
				f.Position = pos
				seen[p.Name] = true
			end
		end
	end
	for _, c in holder:GetChildren() do
		if c:IsA("Frame") and not seen[c.Name] then
			c:Destroy()
		end
	end
end

local function setImage(label: ImageLabel)
	local img = MapData.image
	if img then
		label.ImageContent = Content.fromObject(img)
	end
end
MapData.Changed:Connect(function()
	setImage(miniImg)
end)

RunService.RenderStepped:Connect(function()
	local show = MapData.ready and player:GetAttribute("Onboard") == nil and not GameMenu.isOpen()
	if mini.Visible ~= show then
		mini.Visible = show
		if show then
			setImage(miniImg)
			setArea()
		end
	end
	if not show then
		return
	end
	local pos, face, look = me()
	if not pos then
		return
	end
	local info = MapData.info
	local inner = clip.AbsoluteSize.X
	if inner <= 0 then
		return
	end
	local pxPerStud = inner / VIEW
	local spanX, spanZ = info.w * info.cell, info.h * info.cell
	local uv = MapData.toUV(pos)
	miniImg.Size = UDim2.fromOffset(spanX * pxPerStud, spanZ * pxPerStud)
	miniImg.Position = UDim2.fromOffset(inner / 2 - uv.X * spanX * pxPerStud, inner / 2 - uv.Y * spanZ * pxPerStud)
	miniArrow.Rotation = face
	miniCone.Rotation = look
	placeDots(miniDots, 8, false, function(p: Vector3)
		local dx, dz = (p.X - pos.X) * pxPerStud, (p.Z - pos.Z) * pxPerStud
		if dx * dx + dz * dz > (inner / 2 - 6) ^ 2 then
			return nil
		end
		return UDim2.new(0.5, dx, 0.5, dz)
	end)
end)

---------------------------------------------------------------------------------------------------
-- the Map page in the Menu book
local function mapPage()
	local pg = GameMenu.page()
	if not pg then
		return
	end
	pg.title.Text = "Map"
	local area = player:GetAttribute("AreaNow")
	pg.sub.Text = if type(area) == "string" then "You are in " .. area .. ". Scroll to zoom, drag to look around." else "Moonveil. Scroll to zoom, drag to look around."
	local r = pg.row(10)
	local content = r.Parent :: GuiObject
	r.BackgroundTransparency = 1
	-- fill the page (its size settles once the book has opened)
	local function fit()
		if r.Parent then
			r.Size = UDim2.new(1, -8, 0, math.max(280, content.AbsoluteSize.Y - 44))
		end
	end
	fit()
	task.defer(fit)
	local fitConn = content:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	r.AncestryChanged:Connect(function()
		if not r.Parent then
			fitConn:Disconnect()
		end
	end)
	if not MapData.ready then
		new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "The map is still being drawn...", FontFace = SERIF_IT, TextSize = 16, TextColor3 = INK, TextTransparency = 0.3, Parent = r })
		local c
		c = MapData.Changed:Connect(function()
			c:Disconnect()
			if r.Parent then
				pg.render()
			end
		end)
		return
	end
	local info = MapData.info
	-- the frame keeps the island's shape, centred on the page
	local frame = new("Frame", { BackgroundColor3 = LEATHER_DK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = r }, {
		round(16), stroke(GOLD, 2.5),
		new("UIAspectRatioConstraint", { AspectRatio = info.w / info.h }),
	})
	local view = new("CanvasGroup", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -8, 1, -8), Active = true, Parent = frame }, { round(13), skyGradient() })
	-- slow clouds in the sky round the island
	for i = 1, 5 do
		local cloud = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.55, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(math.random(), 0.1 + 0.8 * math.random()), Size = UDim2.fromOffset(math.random(60, 120), math.random(14, 24)), Parent = view }, { round() })
		TweenService:Create(cloud, TweenInfo.new(40 + i * 9, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, true), { Position = cloud.Position + UDim2.fromScale(0.25, 0) }):Play()
	end
	local img = new("ImageLabel", { BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = view })
	setImage(img)
	local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = img })
	-- named places: a pin and the name once found, a "?" until then
	for _, p in namedPlaces() do
		local name, u, v = p[1], p[2], p[3]
		local pin = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(u, v), Size = UDim2.fromOffset(16, 16), ZIndex = 3, Parent = inner })
		if found[name] then
			new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(8, 8), ZIndex = 3, Parent = pin }, { stroke(MAP_INK, 1.5) })
			local tag = new("TextLabel", {
				BackgroundColor3 = Color3.fromRGB(255, 250, 238), BackgroundTransparency = 0.12, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 1),
				Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, Text = (string.gsub(name, "^The ", "")), FontFace = SERIF, TextSize = 12, TextColor3 = MAP_INK, ZIndex = 3, Parent = pin,
			}, { round(9), stroke(GOLD_DK, 1, 0.4), new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }) })
			tag.Name = "Tag"
		else
			local q = new("Frame", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.15, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(18, 18), ZIndex = 3, Parent = pin }, { round(), stroke(GOLD, 1.2, 0.3) })
			new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "?", FontFace = SERIF, TextSize = 12, TextColor3 = GOLD, ZIndex = 3, Parent = q })
		end
	end
	local others = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = inner })
	-- you: a pulse, the view cone and the arrow
	local you = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(2, 2), ZIndex = 5, Parent = inner })
	local pulse = new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.6, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(10, 10), ZIndex = 5, Parent = you }, { round(), stroke(GOLD, 1.5, 0.2) })
	TweenService:Create(pulse, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), { Size = UDim2.fromOffset(46, 46), BackgroundTransparency = 1 }):Play()
	TweenService:Create(pulse:FindFirstChildOfClass("UIStroke"), TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), { Transparency = 1 }):Play()
	local cone = coneLabel(90, you)
	cone.Position = UDim2.fromScale(0.5, 0.5)
	local arrow = arrowLabel(26, you, 6)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	-- a compass in the corner and the island's name
	local rose = new("Frame", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(36, 36), ZIndex = 8, Parent = view }, { round(), stroke(GOLD, 1.5) })
	new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "N", FontFace = SERIF, TextSize = 14, TextColor3 = GOLD, ZIndex = 9, Parent = rose })
	new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(7, 7), ZIndex = 9, Parent = rose })
	-- a cartouche for the island's name, so it reads over the map when zoomed in
	new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 250, 238), BackgroundTransparency = 0.18, Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(196, 50), ZIndex = 7, Parent = view }, { round(12), stroke(GOLD_DK, 1.2, 0.35) })
	local title = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(240, 26), Text = "Moonveil", FontFace = SERIF, TextSize = 20, TextColor3 = MAP_INK, TextStrokeColor3 = Color3.fromRGB(255, 252, 240), TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 8, Parent = view })
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 1, 0), Size = UDim2.fromOffset(240, 16), Text = "the sanctuary of the moon", FontFace = SERIF_IT, TextSize = 12, TextColor3 = MAP_INK, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 8, Parent = title })

	-- zoom and look around
	-- open framed on the island itself (the map's edges are mostly sky)
	local bnd = MapData.bounds
	local zoom = math.clamp(0.94 / math.max(bnd[3] - bnd[1], bnd[4] - bnd[2]), 1, 2.6)
	local centre = Vector2.new((bnd[1] + bnd[3]) / 2, (bnd[2] + bnd[4]) / 2) -- the map point in the middle of the view
	local function apply()
		local half = 0.5 / zoom
		centre = Vector2.new(math.clamp(centre.X, half, 1 - half), math.clamp(centre.Y, half, 1 - half))
		img.Size = UDim2.fromScale(zoom, zoom)
		img.Position = UDim2.fromScale(0.5 - centre.X * zoom, 0.5 - centre.Y * zoom)
	end
	local function zoomBy(f: number, at: Vector2?)
		local old = zoom
		zoom = math.clamp(zoom * f, 1, 2.6) -- past this the painted pixels start to show
		if at then
			-- keep the map point under the pointer where it is
			local rel = (at - view.AbsolutePosition) / view.AbsoluteSize - Vector2.new(0.5, 0.5)
			centre = centre + rel / old - rel / zoom
		end
		apply()
	end
	local function smallButton(text: string, y: number, fn: () -> ())
		local b = new("TextButton", { Text = text, FontFace = SERIF, TextSize = 16, TextColor3 = GOLD, AutoButtonColor = false, BackgroundColor3 = LEATHER, BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, y), Size = UDim2.fromOffset(32, 32), ZIndex = 8, Parent = view }, { round(), stroke(GOLD, 1.5) })
		b.Activated:Connect(fn)
		b.MouseEnter:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromRGB(46, 54, 100) }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = LEATHER }):Play()
		end)
	end
	smallButton("+", -84, function()
		zoomBy(1.5)
	end)
	smallButton("-", -47, function()
		zoomBy(1 / 1.5)
	end)
	smallButton("◎", -10, function()
		local pos = me()
		if pos then
			zoom = math.max(zoom, 2.2)
			centre = MapData.toUV(pos)
			apply()
		end
	end)
	local dragging: InputObject? = nil
	local last = Vector2.zero
	view.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = input
			last = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	view.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomBy(if input.Position.Z > 0 then 1.25 else 0.8, Vector2.new(input.Position.X, input.Position.Y))
		end
	end)
	local conns = {}
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragging) then
			local p = Vector2.new(input.Position.X, input.Position.Y)
			centre -= (p - last) / (view.AbsoluteSize * zoom)
			last = p
			apply()
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = nil
		end
	end))
	table.insert(conns, UserInputService.TouchPinch:Connect(function(_, scale, _, state)
		if state == Enum.UserInputState.Change and r.Parent then
			zoomBy(math.clamp(scale, 0.9, 1.1))
		end
	end))
	apply()

	-- follow everyone while the page is open
	table.insert(conns, RunService.RenderStepped:Connect(function()
		if not r.Parent then
			for _, c in conns do
				c:Disconnect()
			end
			return
		end
		local pos, face, look = me()
		if pos then
			local uv = MapData.toUV(pos)
			you.Position = UDim2.fromScale(uv.X, uv.Y)
			arrow.Rotation = face
			cone.Rotation = look
		end
		placeDots(others, 10, true, function(p: Vector3)
			local uv = MapData.toUV(p)
			return UDim2.fromScale(uv.X, uv.Y)
		end)
	end))
end

-- the Map tab and the N key, once this place has a map
local added = false
local function addMap()
	if added or not MapData.ready then
		return
	end
	added = true
	GameMenu.addPage("Map", "the island", 4.5, mapPage)
end
MapData.Changed:Connect(addMap)
addMap()

local function openMap()
	if MapData.ready and player:GetAttribute("Onboard") == nil then
		GameMenu.open("Map")
	end
end
mini.Activated:Connect(openMap)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.N then
		return
	end
	if GameMenu.isOpen() then
		GameMenu.close()
	else
		openMap()
	end
end)
