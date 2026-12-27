-- Toasts: the little notes that drop in at the top of the screen. Book style to match the Menu: a dark
-- leather pill sized to its words, a thin gold rim and a coloured diamond for the kind of note. They drop
-- in with a small pop and rise away; level-ups and finished challenges glint and sparkle.
local TweenService = game:GetService("TweenService")

local BookFx = require(script.Parent:WaitForChild("BookFx"))

local Toasts = {}

local LEATHER = Color3.fromRGB(28, 33, 66)
local GOLD = Color3.fromRGB(232, 198, 124)
local INK = Color3.fromRGB(240, 236, 224)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.SemiBold)

local KIND = {
	info = { color = Color3.fromRGB(150, 178, 255) },
	gain = { color = Color3.fromRGB(140, 222, 150) },
	reward = { color = Color3.fromRGB(130, 210, 255), sparkle = true },
	level = { color = GOLD, big = true, sparkle = true },
	challenge = { color = GOLD, big = true, sparkle = true },
	error = { color = Color3.fromRGB(240, 118, 118), shake = true },
}

local function new(class, props)
	local o = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- A skill level-up also gets a moment in the middle of the screen: LEVEL UP, the skill and its new level,
-- a gold ring that bursts outward and sparkles, then it fades.
local function levelBanner(gui: ScreenGui, skill: string, level: string)
	local holder = new("CanvasGroup", { BackgroundTransparency = 1, GroupTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(420, 150), ZIndex = 60, Parent = gui })
	local sc = new("UIScale", { Scale = 0.7, Parent = holder })
	local ring = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(60, 60), Parent = gui, ZIndex = 59 })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
	local rs = new("UIStroke", { Color = GOLD, Thickness = 4, Transparency = 0.1, Parent = ring })
	ring.Position = UDim2.fromScale(0.5, 0.3)
	local function lbl(t, font, size, color, y, h)
		return new("TextLabel", { BackgroundTransparency = 1, Text = t, FontFace = font, TextSize = size, TextColor3 = color, TextStrokeTransparency = 0.6, TextStrokeColor3 = Color3.fromRGB(20, 18, 40), Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h), Parent = holder })
	end
	-- a soft dark band behind the words so they read over a bright sky
	local band = new("Frame", { BackgroundColor3 = Color3.fromRGB(16, 16, 36), BorderSizePixel = 0, Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 108), Parent = holder })
	new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 1) }), Parent = band })
	lbl("LEVEL UP", Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy), 16, GOLD, 18, 20)
	lbl(skill, SERIF, 38, Color3.fromRGB(255, 240, 210), 40, 46)
	lbl("Level " .. level, Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold), 20, Color3.fromRGB(220, 226, 255), 90, 26)
	-- in
	tween(holder, 0.25, { GroupTransparency = 0 })
	tween(sc, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(ring, 0.8, { Size = UDim2.fromOffset(460, 460) }, Enum.EasingStyle.Quart)
	tween(rs, 0.8, { Transparency = 1, Thickness = 1 }, Enum.EasingStyle.Quad)
	local c = holder.AbsolutePosition + holder.AbsoluteSize / 2
	BookFx.sparkles(gui, c.X, c.Y, 58, 16, 170)
	-- out
	task.delay(2.3, function()
		tween(holder, 0.45, { GroupTransparency = 1, Position = UDim2.fromScale(0.5, 0.27) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.wait(0.5)
		holder:Destroy()
		ring:Destroy()
	end)
end

local order = 0
-- holder: a Frame with a vertical UIListLayout (Client's toastHolder)
function Toasts.show(holder: GuiObject, text: string, kind: string?)
	local k = KIND[kind or "info"] or KIND.info
	local skill, level = string.match(text, "^(%a+) reached level (%d+)")
	if kind == "level" and skill then
		local gui = holder:FindFirstAncestorOfClass("ScreenGui")
		if gui then
			task.spawn(levelBanner, gui, skill, level)
		end
	end
	order += 1
	local slot = new("Frame", { Name = "Toast", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0), LayoutOrder = order, Parent = holder })
	local card = new("CanvasGroup", {
		BackgroundColor3 = LEATHER, BackgroundTransparency = 0.08, GroupTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, if k.big then 44 else 38), Position = UDim2.fromOffset(0, -10), Parent = slot,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = card })
	new("UIStroke", { Color = if kind == "error" then k.color else GOLD, Transparency = if k.big then 0.15 else 0.55, Thickness = if k.big then 1.6 else 1.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = card })
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 220)), Parent = card })
	new("UIPadding", { PaddingLeft = UDim.new(0, 40), PaddingRight = UDim.new(0, 20), PaddingTop = UDim.new(0, 0), PaddingBottom = UDim.new(0, 0), Parent = card })
	local scale = new("UIScale", { Scale = 0.86, Parent = card })
	-- the diamond (drawn, so it never shows as a missing glyph)
	local dia = new("Frame", {
		BackgroundColor3 = k.color, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -20, 0.5, 0), Size = UDim2.fromOffset(if k.big then 11 else 9, if k.big then 11 else 9), Parent = card,
	})
	new("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.6, Thickness = 1, Parent = dia })
	local label = new("TextLabel", {
		BackgroundTransparency = 1, Text = text, FontFace = if k.big then SERIF else SANS, TextSize = if k.big then 17 else 16,
		TextColor3 = if k.big then Color3.fromRGB(255, 236, 196) else INK, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, if k.big then 44 else 38), TextXAlignment = Enum.TextXAlignment.Left, Parent = card,
	})
	new("UISizeConstraint", { MaxSize = Vector2.new(520, math.huge), Parent = label })
	new("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2), Parent = label })

	-- in: drop and pop
	tween(card, 0.22, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
	tween(scale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
	dia.Rotation = 0
	tween(dia, 0.45, { Rotation = 45 }, Enum.EasingStyle.Back)
	if k.shake then
		task.spawn(function()
			for _, x in { 6, -5, 3, -2, 0 } do
				card.Position = UDim2.fromOffset(x, 0)
				task.wait(0.04)
			end
		end)
	end
	if k.big or k.sparkle then
		task.delay(0.2, function()
			if card.Parent then
				if k.big then
					BookFx.glint(card, 5, 0.6, 0.5)
				end
				local p = dia.AbsolutePosition + dia.AbsoluteSize / 2
				local gui = holder:FindFirstAncestorOfClass("ScreenGui")
				if gui then
					BookFx.sparkles(gui, p.X, p.Y, 50, if k.big then 10 else 6, if k.big then 60 else 40)
				end
			end
		end)
	end

	-- keep at most 4 on screen
	local kids = {}
	for _, c in holder:GetChildren() do
		if c.Name == "Toast" then
			table.insert(kids, c)
		end
	end
	if #kids > 4 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		kids[1]:Destroy()
	end

	-- out: rise and fade
	task.delay(if k.big then 5 else 3.2, function()
		if slot.Parent then
			tween(card, 0.3, { GroupTransparency = 1, Position = UDim2.fromOffset(0, -8) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.wait(0.3)
			slot:Destroy()
		end
	end)
end

return Toasts
