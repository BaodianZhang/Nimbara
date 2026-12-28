--!strict
-- LanternPage: the Menu's Lanterns page. One card per lantern: a small drawn lantern glowing in its colour, its
-- name and tier, a line about its light, what a shrine lantern's circle gives, and Carry / Carrying / Craft with
-- the cost (each part dimmed red while you don't have enough). Registered by LanternFx.client.luau through
-- GameMenu.addPage; the server (LanternRequest) owns every rule.
--   LanternPage.render(d, request)   d = the Menu window helpers (row, windowTitle, windowSub, renderWindow, UI, C)
--   LanternPage.icon(parent, def, px) a drawn lantern (also used on the place button)
--   LanternPage.onState = fn(state)   told whenever a fresh state arrives (the place button's cooldown)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local L = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Lanterns"))

local LanternPage = {}
LanternPage.onState = nil :: ((any) -> ())?

local CARD = Color3.fromRGB(36, 42, 78)
local GOLD = Color3.fromRGB(232, 198, 124)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(156, 160, 190)
local SHORT = Color3.fromRGB(236, 140, 140)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local SANS_REG = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
local GLOW = "rbxassetid://139402411404347" -- FxTextures core_glow

local BUFF_COLOR = {
	Hearth = Color3.fromRGB(255, 186, 110),
	Ward = Color3.fromRGB(130, 206, 255),
	Valor = Color3.fromRGB(255, 120, 96),
	Moonlight = Color3.fromRGB(206, 190, 255),
}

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
local function corner(r: number?)
	return new("UICorner", { CornerRadius = if r then UDim.new(0, r) else UDim.new(1, 0) })
end
local function box(parent: Instance, color: Color3, x: number, y: number, w: number, h: number, r: number?, z: number?)
	return new("Frame", {
		BackgroundColor3 = color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y), Size = UDim2.fromScale(w, h), ZIndex = z or 2, Parent = parent,
	}, { corner(r) })
end

-- the paper colour a lantern shows (its red turned by Lanterns.recolor)
local function paperOf(def): Color3
	local base = Color3.fromRGB(196, 52, 60)
	local f = L.recolor(def.paper)
	return if f then f(base) else base
end

-- A drawn lantern, square, px across. Carried ones: a paper lantern with ribs and gold caps. Shrine ones: a
-- stone lantern with a glowing fire window.
function LanternPage.icon(parent: Instance, def, px: number): Frame
	local f = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(px, px), Parent = parent })
	new("ImageLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, if def.place then 0.42 else 0.52),
		Size = UDim2.fromScale(1.7, 1.7), Image = GLOW, ImageColor3 = def.flame, ImageTransparency = 0.35, ZIndex = 1, Parent = f,
	})
	if def.place then
		local stone = if def.place.stone then Color3.fromHSV(def.place.stone[1], 0.18, 0.86) else Color3.fromRGB(150, 154, 170)
		local dark = stone:Lerp(Color3.new(0, 0, 0), 0.3)
		box(f, dark, 0.5, 0.93, 0.64, 0.1, 3)
		box(f, stone, 0.5, 0.76, 0.2, 0.26, 2)
		box(f, dark, 0.5, 0.61, 0.5, 0.07, 2)
		box(f, stone, 0.5, 0.45, 0.44, 0.27, 3)
		box(f, def.flame, 0.5, 0.45, 0.22, 0.17, 2, 3)
		box(f, Color3.new(1, 1, 1):Lerp(def.flame, 0.4), 0.5, 0.45, 0.08, 0.1, 2, 4)
		box(f, stone:Lerp(Color3.new(1, 1, 1), 0.12), 0.5, 0.27, 0.78, 0.1, 4)
		box(f, dark, 0.5, 0.2, 0.36, 0.07, 3)
		box(f, stone, 0.5, 0.12, 0.12, 0.1)
	else
		local paper = paperOf(def)
		local rib = paper:Lerp(Color3.new(0, 0, 0), 0.25)
		local lit = paper:Lerp(def.flame, 0.55):Lerp(Color3.new(1, 1, 1), 0.15)
		box(f, Color3.fromRGB(80, 56, 44), 0.5, 0.08, 0.05, 0.12, 1)
		local body = box(f, paper, 0.5, 0.53, 0.56, 0.66, math.floor(px * 0.2))
		new("UIGradient", {
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, paper), ColorSequenceKeypoint.new(0.5, lit), ColorSequenceKeypoint.new(1, paper) }),
			Parent = body,
		})
		for _, y in { 0.36, 0.53, 0.7 } do
			box(f, rib, 0.5, y, 0.5, 0.025, 0, 3)
		end
		box(f, GOLD, 0.5, 0.19, 0.36, 0.08, 2, 3)
		box(f, GOLD, 0.5, 0.87, 0.36, 0.08, 2, 3)
	end
	return f
end

local state: any = nil
local fetchedAt = -1e9
local fetching = false

local function setState(s)
	if type(s) == "table" then
		state = s
		fetchedAt = os.clock()
		if LanternPage.onState then
			LanternPage.onState(s)
		end
	end
end

local function costLines(parent: Instance, def, have)
	local parts = L.costParts(def.cost)
	local enough = true
	local holder = new("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 9),
		Size = UDim2.fromOffset(150, 60), Parent = parent,
	}, {
		new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }),
	})
	for i, p in parts do
		local ok = (have[p[2]] or 0) >= p[3]
		enough = enough and ok
		new("TextLabel", {
			BackgroundTransparency = 1, Size = UDim2.fromOffset(150, 15), Text = p[1], FontFace = SANS_REG, TextSize = 13,
			TextColor3 = if ok then MUTED else SHORT, TextXAlignment = Enum.TextXAlignment.Right, LayoutOrder = i, Parent = holder,
		})
	end
	return enough, #parts
end

local function actionButton(parent: Instance, text: string, style: string, y: number, onClick: (() -> ())?)
	local filled = style == "gold"
	local b = new("TextButton", {
		Text = text, FontFace = SANS, TextSize = 15, AutoButtonColor = false,
		TextColor3 = if filled then Color3.fromRGB(34, 28, 40) elseif style == "dim" then MUTED else GOLD,
		BackgroundColor3 = if filled then GOLD else CARD, BackgroundTransparency = if filled then 0 else 0.2,
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -y), Size = UDim2.fromOffset(104, 30), Parent = parent,
	}, { corner(8) })
	new("UIStroke", { Color = GOLD, Transparency = if style == "dim" then 0.75 else 0.2, Thickness = 1.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b })
	local sc = new("UIScale", { Parent = b })
	if onClick then
		b.MouseEnter:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.15), { Scale = 1.05 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(sc, TweenInfo.new(0.15), { Scale = 1 }):Play()
		end)
		b.Activated:Connect(onClick)
	end
	return b
end

local function heading(d, text: string, sub: string?)
	local r = d.row(if sub then 48 else 30)
	r.BackgroundTransparency = 1
	new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 4), Size = UDim2.new(1, -12, 0, 18), Text = string.upper(text),
		FontFace = SANS, TextSize = 13, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = r,
	})
	if sub then
		new("TextLabel", {
			BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 22), Size = UDim2.new(1, -12, 0, 18), Text = sub,
			FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Parent = r,
		})
	end
	new("Frame", {
		BackgroundColor3 = GOLD, BackgroundTransparency = 0.75, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, 0), Size = UDim2.new(1, -12, 0, 1), Parent = r,
	})
end

local function card(d, def, request: RemoteFunction)
	local owned = state.owned[def.id] == true
	local carrying = state.eq == def.id
	local h = if def.place then 118 else 86
	local r = d.row(h)
	r.BackgroundColor3 = CARD
	r.BackgroundTransparency = if carrying then 0 else 0.08
	new("UIStroke", { Color = if carrying then GOLD else Color3.new(1, 1, 1), Transparency = if carrying then 0.15 else 0.88, Thickness = if carrying then 1.6 else 1, Parent = r })
	local ic = LanternPage.icon(r, def, 58)
	ic.AnchorPoint = Vector2.new(0, 0.5)
	ic.Position = UDim2.new(0, 16, 0.5, 0)
	if not owned then
		for _, c in ic:GetDescendants() do
			if c:IsA("Frame") then
				c.BackgroundTransparency = 0.45
			elseif c:IsA("ImageLabel") then
				c.ImageTransparency = 0.75
			end
		end
	end
	local x = 90
	local tierColor = L.TierColor[def.tier] or INK
	new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 10), Size = UDim2.new(1, -x - 130, 0, 22), Text = def.name,
		FontFace = SERIF, TextSize = 17, TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r,
	})
	new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 32), Size = UDim2.new(1, -x - 130, 0, 16), Text = string.upper(def.tier),
		FontFace = SANS, TextSize = 12, TextColor3 = tierColor, TextXAlignment = Enum.TextXAlignment.Left, Parent = r,
	})
	new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 50), Size = UDim2.new(1, -x - 130, 0, 30), Text = def.blurb,
		FontFace = SANS_REG, TextSize = 14, TextColor3 = MUTED, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top, Parent = r,
	})
	if def.place then
		local buff = L.Buffs[def.place.buff]
		local color = BUFF_COLOR[def.place.buff] or GOLD
		local line = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 80), Size = UDim2.new(1, -x - 130, 0, 18), Parent = r })
		new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(8, 8), Parent = line })
		new("TextLabel", {
			BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0),
			Text = string.format("%s: %s", buff.name, string.lower(string.sub(buff.text, 1, 1)) .. string.sub(buff.text, 2)),
			FontFace = SANS, TextSize = 13, TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.35), TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd, Parent = line,
		})
	end
	local function ask(op: string, arg: string?)
		local ok, res = pcall(function()
			return request:InvokeServer(op, arg)
		end)
		if ok and type(res) == "table" then
			setState(res.state)
		end
		d.renderWindow()
	end
	if carrying then
		actionButton(r, "Carrying", "dim", 12, nil)
	elseif owned then
		actionButton(r, "Carry", "line", 12, function()
			ask("equip", def.id)
		end)
	else
		local enough = costLines(r, def, state.have)
		actionButton(r, "Craft", if enough then "gold" else "dim", 12, function()
			ask("craft", def.id)
		end)
	end
end

function LanternPage.render(d, request: RemoteFunction)
	d.windowTitle.Text = "Lanterns"
	d.windowSub.Text = "Carry one on your belt. Shrine lanterns can be set down with L."
	if os.clock() - fetchedAt > 3 and not fetching then
		fetching = true
		task.spawn(function()
			local ok, s = pcall(function()
				return request:InvokeServer("state")
			end)
			fetching = false
			if ok then
				setState(s)
				d.renderWindow()
			end
		end)
	end
	if not state then
		local r = d.row(40)
		r.BackgroundTransparency = 1
		new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "Lighting the lanterns...", FontFace = SANS_REG, TextSize = 15, TextColor3 = MUTED, Parent = r })
		return
	end
	heading(d, "Carried lanterns", "Each has its own colour, light and glow.")
	for _, def in L.List do
		if not def.place then
			card(d, def, request)
		end
	end
	heading(d, "Shrine lanterns", string.format("Press L to set one down for %ds. Everyone in its circle shares the buff.", L.PlaceTime))
	for _, def in L.List do
		if def.place then
			card(d, def, request)
		end
	end
	if state.eq ~= "" then
		local r = d.row(36)
		r.BackgroundTransparency = 1
		local b = new("TextButton", {
			Text = "Carry no lantern", FontFace = SANS_REG, TextSize = 14, TextColor3 = MUTED, BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(160, 26), Parent = r,
		})
		b.Activated:Connect(function()
			local ok, res = pcall(function()
				return request:InvokeServer("equip", "")
			end)
			if ok and type(res) == "table" then
				setState(res.state)
			end
			d.renderWindow()
		end)
	end
end

return LanternPage
