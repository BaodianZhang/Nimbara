--!strict
-- MapHud: the island map on screen, painted by MapData from what the island really holds.
--   minimap   a round window at the top right that follows you: north is up, your arrow turns as you do,
--             a soft cone shows where the camera looks, other players are little dots, and the place
--             you're in is named under it. Click it (or press N) for the big map.
--   Map page  in the Menu book: the whole island with its named places (a "?" until you've found one),
--             you and everyone else on it. Scroll or pinch to zoom, drag to look around.
-- It only appears where the server offers a map (MapService), so islands without one show nothing.

local CollectionService = game:GetService("CollectionService")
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
local mapOpen = false -- the big map is showing (the minimap hides meanwhile)
local shownImage: EditableImage? = nil -- the map image the big map was drawn with

-- what the player has found (from the server's state): Moonveil's places and the Thornwild's wayshrines
local found: { [string]: boolean } = {}
Remotes:WaitForChild("State").OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then
		return
	end
	for k, v in (if type(s.places) == "table" then s.places else {}) do
		if v then
			found["place:" .. k] = true
		end
	end
	for k, v in (if type(s.found) == "table" then s.found else {}) do
		if v then
			found["shrine:" .. k] = true
		end
	end
end)

-- the places on the map: only the significant ones the server lists, and only once found (or ones
-- everyone knows, like a camp or a Sky Gate). One point each: a place of several zones sits at their middle.
local function shownPlaces(): { { any } }
	local sum: { [string]: { any } } = {}
	local order = {}
	for _, p in MapData.places() do
		if p[4] ~= "known" and not found[p[4]] then
			continue
		end
		local s = sum[p[1]]
		if not s then
			s = { 0, 0, 0, p[5] }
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
		table.insert(out, { name, s[1] / s[3], s[2] / s[3], s[4] })
	end
	return out
end
local function mapName(): string
	return if MapData.info then MapData.info.name else ""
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
	local text = if type(a) == "string" then a else mapName()
	if areaLbl.Text ~= text then
		areaLbl.Text = text
		areaLbl.TextTransparency = 1
		TweenService:Create(areaLbl, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	end
end
player:GetAttributeChangedSignal("AreaNow"):Connect(setArea)

-- other players' dots, kept per player
-- who's who on the map: your party (jade, named), your friends (rose, named), everyone else (small, quiet)
local PARTY_C, FRIEND_C, OTHER_C = Color3.fromRGB(96, 214, 166), Color3.fromRGB(250, 140, 186), Color3.fromRGB(255, 252, 240)
local VISITOR_C = Color3.fromRGB(255, 196, 128) -- a creature visiting your island
local friendOf: { [number]: boolean } = {}
local function isFriend(p: Player): boolean
	local known = friendOf[p.UserId]
	if known == nil then
		friendOf[p.UserId] = false -- (asking; until Roblox answers, a stranger)
		task.spawn(function()
			local ok, yes = pcall(player.IsFriendsWith, player, p.UserId)
			friendOf[p.UserId] = ok and yes == true
		end)
		return false
	end
	return known
end
Players.PlayerRemoving:Connect(function(p)
	friendOf[p.UserId] = nil
end)
local function relation(p: Player): string
	local mine = player:GetAttribute("PartyId")
	if mine and p:GetAttribute("PartyId") == mine then
		return "party"
	end
	return if isFriend(p) then "friend" else "other"
end

local function dotFor(holder: Instance, p: Player, size: number, rel: string): Frame
	local dot = holder:FindFirstChild(p.Name) :: Frame?
	if dot and dot:GetAttribute("Rel") == rel then
		return dot
	end
	if dot then
		dot:Destroy()
	end
	local colour = if rel == "party" then PARTY_C elseif rel == "friend" then FRIEND_C else OTHER_C
	local big = rel ~= "other"
	local f = new("Frame", {
		Name = p.Name, BackgroundColor3 = colour, AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(if big then size + 3 else size - 2, if big then size + 3 else size - 2), ZIndex = if big then 5 else 4, Parent = holder,
	}, { round(), stroke(if big then Color3.new(1, 1, 1) else MAP_INK, if big then 2 else 1.2, if big then 0 else 0.3) })
	f:SetAttribute("Rel", rel)
	if big then
		-- a soft halo so friends stand out even over a busy forest
		local halo = new("Frame", { BackgroundColor3 = colour, BackgroundTransparency = 0.65, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(2.1, 2.1), ZIndex = f.ZIndex - 1, Parent = f }, { round() })
		TweenService:Create(halo, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Size = UDim2.fromScale(2.6, 2.6), BackgroundTransparency = 0.85 }):Play()
		if holder:GetAttribute("Named") then
			new("TextLabel", {
				BackgroundColor3 = colour, BackgroundTransparency = 0.05, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4),
				Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, Text = (if rel == "party" then "◆ " else "♥ ") .. p.DisplayName,
				FontFace = SANS, TextSize = 11, TextColor3 = MAP_INK, ZIndex = 6, Parent = f,
			}, { round(8), new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }) })
		end
	end
	return f
end
-- toPos gives where a player goes (or nil if off this map); edge(pos) pins friends to the rim instead
local function placeDots(holder: Instance, size: number, toPos: (Vector3) -> UDim2?, edge: ((Vector3) -> UDim2?)?)
	local seen = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local rel = relation(p)
				local pos = toPos(root.Position)
				if not pos and edge and rel ~= "other" then
					pos = edge(root.Position)
				end
				if pos then
					local f = dotFor(holder, p, size, rel)
					f.Position = pos
					seen[p.Name] = true
				end
			end
		end
	end
	-- creatures visiting a home island (IslandVisitors): a soft blossom badge, named on the big map
	for i, m in CollectionService:GetTagged("IslandVisitor") do
		if m:IsA("Model") and m.Parent then
			local pos = toPos(m:GetPivot().Position)
			if pos then
				local key = "Visitor_" .. m.Name .. "_" .. i
				local f = holder:FindFirstChild(key) :: Frame?
				if not f then
					f = new("Frame", {
						Name = key, BackgroundColor3 = VISITOR_C, AnchorPoint = Vector2.new(0.5, 0.5),
						Size = UDim2.fromOffset(size + 1, size + 1), ZIndex = 4, Parent = holder,
					}, { round(4), stroke(Color3.new(1, 1, 1), 1.6, 0) })
					if holder:GetAttribute("Named") then
						new("TextLabel", {
							BackgroundColor3 = VISITOR_C, BackgroundTransparency = 0.05, AnchorPoint = Vector2.new(0.5, 0),
							Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X,
							Text = tostring(m:GetAttribute("Display") or m.Name), FontFace = SANS, TextSize = 11, TextColor3 = MAP_INK, ZIndex = 6, Parent = f,
						}, { round(8), new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }) })
					end
				end
				f.Position = pos
				seen[key] = true
			end
		end
	end
	for _, c in holder:GetChildren() do
		if c:IsA("Frame") and not seen[c.Name] then
			c:Destroy()
		end
	end
end

-- a fog image over a map image (a child of it, so it pans and zooms with it)
local function fogLabel(parent: Instance): ImageLabel
	return new("ImageLabel", { Name = "Fog", BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = parent })
end
local function setFog(label: ImageLabel)
	local f = MapData.fogImage
	label.Visible = f ~= nil
	if f then
		label.ImageContent = Content.fromObject(f)
		label.Size = UDim2.fromScale(MapData.fogScale.X, MapData.fogScale.Y)
	end
end
local miniFog = fogLabel(miniImg)
local fogVer = 0 -- counts map changes, so an open big map knows to refresh its clouds

local function setImage(label: ImageLabel)
	local img = MapData.image
	if img then
		label.ImageContent = Content.fromObject(img)
	end
end
MapData.Changed:Connect(function()
	fogVer += 1
	setImage(miniImg)
	setFog(miniFog)
	setArea() -- travelled to another map: its name, not the last one's
end)

RunService.RenderStepped:Connect(function()
	local show = MapData.ready and player:GetAttribute("Onboard") == nil and not GameMenu.isOpen() and not mapOpen
	if mini.Visible ~= show then
		mini.Visible = show
		if show then
			setImage(miniImg)
			setFog(miniFog)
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
	local rim = inner / 2 - 8
	placeDots(miniDots, 8, function(p: Vector3)
		local dx, dz = (p.X - pos.X) * pxPerStud, (p.Z - pos.Z) * pxPerStud
		if dx * dx + dz * dz > rim * rim then
			return nil
		end
		return UDim2.new(0.5, dx, 0.5, dz)
	end, function(p: Vector3)
		-- a friend or party member further off: on the rim, in their direction
		local d = Vector2.new(p.X - pos.X, p.Z - pos.Z)
		if d.Magnitude < 1 then
			return nil
		end
		d = d.Unit * rim
		return UDim2.new(0.5, d.X, 0.5, d.Y)
	end)
end)

---------------------------------------------------------------------------------------------------
-- the big map: its own window over the game (N, or click the minimap), not a page of the Menu book
local BookFx = require(script.Parent:WaitForChild("BookFx"))
local Lighting = game:GetService("Lighting")
local closing = false
local conns: { RBXScriptConnection } = {}

local overlay = new("ScreenGui", { Name = "MapView", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
local dim = new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = LEATHER_DK, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = overlay })
local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.86, 0.84), Parent = overlay }, {
	new("UISizeConstraint", { MaxSize = Vector2.new(1180, 1180) }),
})
local pop = new("UIScale", { Parent = holder })
local frame = new("Frame", { Name = "Frame", BackgroundColor3 = LEATHER_DK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = holder }, {
	round(18), stroke(GOLD, 3),
})
local aspect = new("UIAspectRatioConstraint", { AspectRatio = 1, Parent = frame })
-- a gold hairline inside the rim and a diamond on each corner
new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -6, 1, -6), ZIndex = 9, Parent = frame }, { round(16), stroke(GOLD, 1, 0.55) })
for _, c in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
	new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(c.X, if c.X == 0 then 6 else -6, c.Y, if c.Y == 0 then 6 else -6), Size = UDim2.fromOffset(10, 10), ZIndex = 10, Parent = frame }, { stroke(LEATHER_DK, 1.5) })
end
-- a ribbon on top with the map's name, and the key under the map
local ribbon2 = new("Frame", { BackgroundColor3 = LEATHER, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(250, 38), ZIndex = 11, Parent = frame }, { round(19), stroke(GOLD, 2) })
local ribbonText = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "Map", FontFace = SERIF, TextSize = 17, TextColor3 = GOLD, ZIndex = 12, Parent = ribbon2 })
-- the key, on a small pill at the bottom of the map
new("TextLabel", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, Text = "Scroll to zoom  ·  drag to look around  ·  N to close", FontFace = SERIF_IT, TextSize = 13, TextColor3 = INK, ZIndex = 11, Parent = frame }, {
	round(13), stroke(GOLD, 1.5), new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
})
-- close: a round gold button on the corner, like the book's
local closeBtn = new("TextButton", { Text = "×", FontFace = SANS, TextSize = 24, TextColor3 = LEATHER_DK, BackgroundColor3 = GOLD, AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Size = UDim2.fromOffset(36, 36), ZIndex = 13, Parent = frame }, { round(), stroke(LEATHER_DK, 2) })
closeBtn.MouseEnter:Connect(function()
	TweenService:Create(closeBtn, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Rotation = 90, Size = UDim2.fromOffset(40, 40) }):Play()
end)
closeBtn.MouseLeave:Connect(function()
	TweenService:Create(closeBtn, TweenInfo.new(0.25, Enum.EasingStyle.Quint), { Rotation = 0, Size = UDim2.fromOffset(36, 36) }):Play()
end)

-- draws the map into the frame (fresh each time it opens)
local function buildMap()
	local old = frame:FindFirstChild("View")
	if old then
		old:Destroy()
	end
	local info = MapData.info
	shownImage = MapData.image
	aspect.AspectRatio = info.w / info.h
	local view = new("CanvasGroup", { Name = "View", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -14, 1, -14), Active = true, Parent = frame }, { round(14), skyGradient() })
	-- slow clouds in the sky round the island
	for i = 1, 5 do
		local cloud = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.55, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(math.random(), 0.1 + 0.8 * math.random()), Size = UDim2.fromOffset(math.random(60, 120), math.random(14, 24)), Parent = view }, { round() })
		TweenService:Create(cloud, TweenInfo.new(40 + i * 9, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, true), { Position = cloud.Position + UDim2.fromScale(0.25, 0) }):Play()
	end
	local img = new("ImageLabel", { BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Stretch, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = view })
	setImage(img)
	local bigFog = fogLabel(img)
	setFog(bigFog)
	local seenFog = fogVer
	local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = img })
	-- named places: a pin and the name once found, a "?" until then
	ribbonText.Text = "Map of " .. string.gsub(info.name, "^The ", "the ")
	-- the places you've found: a pin in its own colour and the name on a small tag
	local PIN = { place = GOLD, shrine = Color3.fromRGB(120, 214, 170), camp = Color3.fromRGB(250, 170, 96), gate = Color3.fromRGB(255, 220, 150) }
	for _, p in shownPlaces() do
		local name, u, v, kind = p[1], p[2], p[3], p[4]
		local pin = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(u, v), Size = UDim2.fromOffset(16, 16), ZIndex = 3, Parent = inner })
		local colour = PIN[kind] or GOLD
		if kind == "camp" or kind == "gate" then
			new("Frame", { BackgroundColor3 = colour, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(11, 11), ZIndex = 3, Parent = pin }, { round(), stroke(MAP_INK, 1.5) })
		else
			new("Frame", { BackgroundColor3 = colour, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(9, 9), ZIndex = 3, Parent = pin }, { stroke(MAP_INK, 1.5) })
		end
		local tag = new("TextLabel", {
			BackgroundColor3 = Color3.fromRGB(255, 250, 238), BackgroundTransparency = 0.12, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 1),
			Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, Text = (string.gsub(name, "^The ", "")), FontFace = SERIF, TextSize = 12, TextColor3 = MAP_INK, ZIndex = 3, Parent = pin,
		}, { round(9), stroke(GOLD_DK, 1, 0.4), new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }) })
		tag.Name = "Tag"
	end
	local others = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = inner })
	others:SetAttribute("Named", true)
	-- a key for the dots, bottom left
	local key = new("Frame", { BackgroundColor3 = LEATHER, BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 8, Parent = view }, {
		round(13), stroke(GOLD, 1.2, 0.3), new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local keys = { { "Party", PARTY_C }, { "Friends", FRIEND_C }, { "Others", OTHER_C } }
	if #CollectionService:GetTagged("IslandVisitor") > 0 then
		table.insert(keys, { "Visitor", VISITOR_C, 4 }) -- a creature is visiting this island right now
	end
	for i, k in keys do
		new("Frame", { BackgroundColor3 = k[2], Size = UDim2.fromOffset(9, 9), LayoutOrder = i * 2, ZIndex = 9, Parent = key }, { round(k[3]) })
		new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, Text = k[1] .. (if i < #keys then "   " else ""), FontFace = SANS, TextSize = 12, TextColor3 = INK, LayoutOrder = i * 2 + 1, ZIndex = 9, Parent = key })
	end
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
	local title = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 8), Size = UDim2.fromOffset(240, 26), Text = info.name, FontFace = SERIF, TextSize = 20, TextColor3 = MAP_INK, TextStrokeColor3 = Color3.fromRGB(255, 252, 240), TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 8, Parent = view })
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 1, 0), Size = UDim2.fromOffset(240, 16), Text = info.sub, FontFace = SERIF_IT, TextSize = 12, TextColor3 = MAP_INK, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 8, Parent = title })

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
		if state == Enum.UserInputState.Change and view.Parent then
			zoomBy(math.clamp(scale, 0.9, 1.1))
		end
	end))
	apply()

	-- follow everyone while the map is open
	table.insert(conns, RunService.RenderStepped:Connect(function()
		local pos, face, look = me()
		if pos then
			local uv = MapData.toUV(pos)
			you.Position = UDim2.fromScale(uv.X, uv.Y)
			arrow.Rotation = face
			cone.Rotation = look
		end
		if seenFog ~= fogVer then
			seenFog = fogVer
			setFog(bigFog)
		end
		placeDots(others, 10, function(p: Vector3)
			local uv = MapData.toUV(p)
			return UDim2.fromScale(uv.X, uv.Y)
		end)
	end))
end

local blur: BlurEffect? = nil
local function closeMap()
	if not mapOpen or closing then
		return
	end
	closing = true
	for _, c in conns do
		c:Disconnect()
	end
	table.clear(conns)
	TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.94 }):Play()
	TweenService:Create(dim, TweenInfo.new(0.22), { BackgroundTransparency = 1 }):Play()
	if blur then
		TweenService:Create(blur, TweenInfo.new(0.22), { Size = 0 }):Play()
	end
	BookFx.holdChat("map", false)
	BookFx.pageSound()
	task.delay(0.23, function()
		overlay.Enabled = false
		if blur then
			blur:Destroy()
			blur = nil
		end
		mapOpen, closing = false, false
	end)
end

local function openMap()
	if mapOpen or not MapData.ready or player:GetAttribute("Onboard") ~= nil then
		return
	end
	if GameMenu.isOpen() then
		GameMenu.close()
	end
	mapOpen = true
	buildMap()
	overlay.Enabled = true
	pop.Scale = 0.9
	dim.BackgroundTransparency = 1
	TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 0.3 }):Play()
	blur = new("BlurEffect", { Name = "MapBlur", Size = 0, Parent = Lighting })
	TweenService:Create(blur :: BlurEffect, TweenInfo.new(0.3), { Size = 10 }):Play()
	BookFx.holdChat("map", true)
	BookFx.pageSound()
end

-- the map under you changed while the big map is open (you travelled, or it was drawn afresh): draw it
-- again; a change of the things on the same map just shows in its image
MapData.Changed:Connect(function()
	if not mapOpen or closing then
		return
	end
	if not MapData.ready then
		closeMap()
	elseif MapData.image ~= shownImage then
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)
		buildMap()
	end
end)

dim.Activated:Connect(closeMap)
closeBtn.Activated:Connect(closeMap)
mini.Activated:Connect(openMap)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.N then
		return
	end
	if mapOpen then
		closeMap()
	else
		openMap()
	end
end)
