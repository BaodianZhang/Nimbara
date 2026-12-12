-- Small UI kit: consistent dark-glass panels, rounded corners and BuilderSans type.
local TweenService = game:GetService("TweenService")

local UI = {}

UI.Colors = {
	panel = Color3.fromRGB(18, 24, 36),
	panel2 = Color3.fromRGB(30, 38, 54),
	text = Color3.fromRGB(240, 244, 250),
	sub = Color3.fromRGB(160, 172, 194),
	accent = Color3.fromRGB(122, 196, 255),
	gold = Color3.fromRGB(255, 206, 92),
	shard = Color3.fromRGB(130, 215, 255),
	good = Color3.fromRGB(110, 210, 130),
	bad = Color3.fromRGB(240, 100, 100),
}

local FAMILY = "rbxasset://fonts/families/BuilderSans.json"
UI.Font = Font.new(FAMILY, Enum.FontWeight.Medium)
UI.Bold = Font.new(FAMILY, Enum.FontWeight.Bold)

function UI.new(class: string, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in props or {} do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	o.Parent = parent
	return o
end
local new = UI.new

function UI.corner(r: number?)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 10) })
end

function UI.stroke(transparency: number?, color: Color3?)
	return new("UIStroke", { Color = color or Color3.new(1, 1, 1), Transparency = transparency or 0.86, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

function UI.pad(n: number)
	return new("UIPadding", { PaddingTop = UDim.new(0, n), PaddingBottom = UDim.new(0, n), PaddingLeft = UDim.new(0, n), PaddingRight = UDim.new(0, n) })
end

function UI.list(dir, gap: number?, align)
	dir = dir or Enum.FillDirection.Vertical
	return new("UIListLayout", {
		FillDirection = dir,
		Padding = UDim.new(0, gap or 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = if dir == Enum.FillDirection.Vertical then Enum.VerticalAlignment.Top else Enum.VerticalAlignment.Center,
	})
end

function UI.panel(props)
	props.BackgroundColor3 = props.BackgroundColor3 or UI.Colors.panel
	props.BackgroundTransparency = props.BackgroundTransparency or 0.12
	props.BorderSizePixel = 0
	local f = new("Frame", props)
	UI.corner(12).Parent = f
	UI.stroke().Parent = f
	return f
end

function UI.label(props)
	props.BackgroundTransparency = 1
	props.FontFace = props.FontFace or UI.Font
	props.TextColor3 = props.TextColor3 or UI.Colors.text
	props.TextSize = props.TextSize or 16
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return new("TextLabel", props)
end

function UI.button(textValue: string, color: Color3?, onClick, props)
	props = props or {}
	props.Text = textValue
	props.FontFace = UI.Bold
	props.TextSize = props.TextSize or 16
	color = color or UI.Colors.accent
	local lum = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	props.TextColor3 = props.TextColor3 or (if lum < 0.45 then UI.Colors.text else Color3.fromRGB(16, 22, 32))
	props.BackgroundColor3 = color
	props.AutoButtonColor = true
	props.BorderSizePixel = 0
	props.Size = props.Size or UDim2.fromOffset(110, 34)
	local b = new("TextButton", props)
	UI.corner(8).Parent = b
	local scale = new("UIScale", { Parent = b })
	b.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

function UI.bar(color: Color3, props)
	props.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	props.BackgroundTransparency = 0.3
	props.BorderSizePixel = 0
	local back = new("Frame", props)
	UI.corner(6).Parent = back
	local fill = new("Frame", { Name = "Fill", BackgroundColor3 = color, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = back })
	UI.corner(6).Parent = fill
	new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)), Rotation = 90, Parent = fill })
	return back, fill
end

-- A coin or shard glyph made of frames (no image assets needed).
function UI.icon(kind: string, size: number)
	if kind == "shard" then
		local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) })
		local d = new("Frame", { BackgroundColor3 = UI.Colors.shard, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.62, 0.62), Rotation = 45, Parent = holder })
		UI.corner(3).Parent = d
		new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(80, 160, 230)), Rotation = 45, Parent = d })
		return holder
	end
	local c = new("Frame", { BackgroundColor3 = UI.Colors.gold, BorderSizePixel = 0, Size = UDim2.fromOffset(size, size) })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = c })
	new("UIStroke", { Color = Color3.fromRGB(196, 140, 40), Thickness = 2, Parent = c })
	new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(240, 180, 60)), Rotation = 90, Parent = c })
	return c
end

function UI.formatNumber(n: number): string
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 10000 then
		return string.format("%.1fK", n / 1e3)
	end
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

function UI.fmtTime(s: number): string
	s = math.max(0, math.ceil(s))
	if s >= 3600 then
		return string.format("%dh %02dm", s // 3600, (s % 3600) // 60)
	elseif s >= 60 then
		return string.format("%dm %02ds", s // 60, s % 60)
	end
	return s .. "s"
end

return UI
