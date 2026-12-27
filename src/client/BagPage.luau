-- BagPage: the Menu's Bag page. A slots meter (turns rose when nearly full), the tools in use, a grid of
-- everything carried (a colour gem, the name and how many) that fills the page width, then gear and food
-- with Equip / Eat.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Config"))

local BagPage = {}

local CARD = Color3.fromRGB(36, 42, 78)
local GOLD = Color3.fromRGB(232, 198, 124)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(150, 156, 186)
local TRACK = Color3.fromRGB(58, 64, 104)
local DARK = Color3.fromRGB(34, 30, 56)
local ROSE = Color3.fromRGB(240, 140, 150)
local JADE = Color3.fromRGB(150, 230, 170)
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
local function gem(parent, color: Color3, x: number, y: number, size: number)
	return new("Frame", { BackgroundColor3 = color, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size), Parent = parent }, {
		corner(math.max(3, size // 5)),
		new("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.6, Thickness = 1 }),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 190)) }),
	})
end
local function pillButton(parent, label: string, color: Color3, onClick)
	local b = new("TextButton", {
		Text = label, FontFace = SANS, TextSize = 14, TextColor3 = DARK, BackgroundColor3 = color, AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(92, 32), Parent = parent,
	}, { corner(16) })
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35) }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = color }):Play()
	end)
	b.Activated:Connect(onClick)
	return b
end

-- deps: row, state, content, windowTitle, windowSub, act
function BagPage.render(deps)
	local row, state = deps.row, deps.state
	local used, size = Config.bagUsed(state.inv), Config.Bag[state.bag or 1].size
	local full = used / size
	deps.windowTitle.Text = "Bag"
	deps.windowSub.Text = if full >= 0.9 then string.format("%d of %d slots - nearly full, sell or use some", used, size) else string.format("%d of %d slots used", used, size)

	-- slots meter and the tools in use
	local top = card(row, 64)
	top.BackgroundTransparency = 0.25
	local tools = {}
	for _, slot in { "rod" } do
		local id = state.gear and state.gear[slot]
		if not id or id == "" or (state.inv[id] or 0) <= 0 then
			id = Config.ToolSlots[slot]
		end
		local d = Config.Items[id]
		if d then
			table.insert(tools, string.format("%s  (power %d)", d.name, d.power or 0))
		end
	end
	text(top, { Text = "Tools", FontFace = SERIF, TextSize = 15, TextColor3 = GOLD, Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(200, 20) })
	text(top, { Text = table.concat(tools, "   "), FontFace = SANS_REG, TextSize = 13, TextColor3 = INK, Position = UDim2.fromOffset(16, 34), Size = UDim2.new(0.55, -16, 0, 18) })
	text(top, { Text = string.format("%d / %d", used, size), FontFace = SANS, TextSize = 13, TextColor3 = if full >= 0.9 then ROSE else MUTED, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 12), Size = UDim2.fromOffset(120, 18) })
	local track = new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 38), Size = UDim2.new(0.38, 0, 0, 6), Parent = top }, { corner(3) })
	new("Frame", { BackgroundColor3 = if full >= 0.9 then ROSE else GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(full, 0, 1), 1), Parent = track }, { corner(3) })

	-- everything carried
	local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = deps.content }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.2, -7, 0, 92), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local any = false
	for i, id in Config.ItemOrder do
		local n = state.inv[id] or 0
		local def = Config.Items[id]
		if n > 0 and def then
			any = true
			local tile = new("Frame", { BackgroundColor3 = CARD, BackgroundTransparency = 0.05, LayoutOrder = i, Parent = grid }, {
				corner(10), new("UIStroke", { Color = def.color or GOLD, Transparency = 0.75, Thickness = 1 }),
			})
			gem(tile, def.color or GOLD, 0, 0, 18).Position = UDim2.new(0.5, 0, 0, 22)
			text(tile, { Text = def.name, FontFace = SANS_REG, TextSize = 13, TextColor3 = INK, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(4, 38), Size = UDim2.new(1, -8, 0, 30) })
			text(tile, { Text = "x" .. n, FontFace = SANS, TextSize = 14, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 18) })
		end
	end
	if not any then
		local f = card(row, 56)
		text(f, { Text = "Empty. Everything you gather, grow and catch lands here.", FontFace = SANS_REG, TextSize = 14, TextColor3 = MUTED, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -32, 1, 0) })
	end

	-- gear and food
	local heading = false
	for _, id in Config.ItemOrder do
		local def = Config.Items[id]
		local n = state.inv[id] or 0
		if def and n > 0 and (def.weapon or def.armor or def.heal or def.tool) then
			if not heading then
				heading = true
				local h = row(34)
				h.BackgroundTransparency = 1
				text(h, { Text = "Gear & food", FontFace = SERIF, TextSize = 16, TextColor3 = GOLD, Position = UDim2.fromOffset(4, 10), Size = UDim2.new(1, -8, 0, 22) })
			end
			local equipped = state.gear and (state.gear.weapon == id or state.gear.armor == id or (def.tool and state.gear[def.tool] == id))
			local info = if def.weapon then string.format("%d damage per hit", def.weapon) elseif def.armor then string.format("+%d max health", def.armor) elseif def.tool then string.format("Power %d, tier %d", def.power, def.tier) else string.format("Restores %d health", def.heal)
			local f = card(row, 60)
			gem(f, def.color or GOLD, 26, 30, 18)
			text(f, { Text = string.format("%s", def.name), FontFace = SERIF, TextSize = 15, TextColor3 = if equipped then JADE else INK, Position = UDim2.fromOffset(48, 10), Size = UDim2.new(1, -170, 0, 20) })
			text(f, { Text = info .. string.format("   x%d", n) .. (if equipped then "   -   equipped" else ""), FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, Position = UDim2.fromOffset(48, 32), Size = UDim2.new(1, -170, 0, 18) })
			if def.heal then
				pillButton(f, "Eat", JADE, deps.act("Eat", id))
			elseif equipped then
				local b = pillButton(f, "Unequip", TRACK, deps.act("Equip", id))
				b.TextColor3 = INK
			else
				pillButton(f, "Equip", GOLD, deps.act("Equip", id))
			end
		end
	end
end

return BagPage
