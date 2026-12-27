--!strict
-- When you fall: no shattering body and no hard cut. Your character dissolves into soft motes of light,
-- the world blurs and dims, and a quiet card says what knocked you out (the server names the nearest
-- monster), that nothing was lost, and counts down until the winds set you back on your feet. The card
-- melts away as the new character arrives.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(232, 198, 124)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(176, 180, 206)
local NIGHT = Color3.fromRGB(14, 16, 38)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SERIF_IT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)

local function tween(o: Instance, t: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Sine, Enum.EasingDirection.Out), goal)
	tw:Play()
	return tw
end

---------------------------------------------------------------------------------------------------
-- the card
local gui = Instance.new("ScreenGui")
gui.Name = "KnockoutScreen"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local veil = Instance.new("Frame")
veil.BackgroundColor3 = NIGHT
veil.BackgroundTransparency = 1
veil.BorderSizePixel = 0
veil.Size = UDim2.fromScale(1, 1)
veil.Parent = gui
local veilGrad = Instance.new("UIGradient")
veilGrad.Rotation = 90
veilGrad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.5, 0.05), NumberSequenceKeypoint.new(1, 0.35) })
veilGrad.Parent = veil

local card = Instance.new("CanvasGroup")
card.BackgroundTransparency = 1
card.AnchorPoint = Vector2.new(0.5, 0.5)
card.Position = UDim2.fromScale(0.5, 0.46)
card.Size = UDim2.fromOffset(520, 230)
card.GroupTransparency = 1
card.Parent = gui

local function label(text: string, font: Font, size: number, color: Color3, y: number, h: number): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0, y)
	l.Size = UDim2.new(1, 0, 0, h)
	l.Text = text
	l.FontFace = font
	l.TextSize = size
	l.TextColor3 = color
	l.TextWrapped = true
	l.Parent = card
	return l
end

-- a small crescent crest with a line either side
local crest = Instance.new("Frame") -- a small gold diamond, like the Menu's marker
crest.BorderSizePixel = 0
crest.BackgroundColor3 = GOLD
crest.AnchorPoint = Vector2.new(0.5, 0.5)
crest.Position = UDim2.new(0.5, 0, 0, 19)
crest.Size = UDim2.fromOffset(11, 11)
crest.Rotation = 45
crest.Parent = card
for _, side in { -1, 1 } do
	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = GOLD
	line.BackgroundTransparency = 0.35
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.new(0.5, side * 74, 0, 19)
	line.Size = UDim2.fromOffset(96, 1)
	line.Parent = card
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new(if side < 0 then 1 else 0, if side < 0 then 0 else 1)
	g.Parent = line
end
local title = label("You were knocked out", SERIF, 34, INK, 46, 44)
local by = label("", SERIF_IT, 18, MUTED, 94, 24)
local calm = label("Nothing was lost. The winds will carry you somewhere safe.", SANS, 16, MUTED, 132, 22)
local count = label("", SANS, 15, GOLD, 172, 22)
local _ = crest

---------------------------------------------------------------------------------------------------
local blur: BlurEffect? = nil
local showing = false
local killer: string? = nil

-- the body fades into motes of light instead of falling apart
local function dissolve(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local a = Instance.new("Attachment")
		a.Parent = root
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 236, 200), Color3.fromRGB(196, 214, 255))
		e.LightEmission = 0.8
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(1.2, 2.2)
		e.Speed = NumberRange.new(1, 3)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, 4, 0)
		e.Drag = 1.5
		e.Rate = 60
		e.Parent = a
		e:Emit(40)
		task.delay(1.4, function()
			e.Enabled = false
		end)
	end
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			tween(d, 1.6, { Transparency = 1 })
		elseif d:IsA("Decal") then
			tween(d, 1.2, { Transparency = 1 })
		end
	end
end

local function show(char: Model)
	if showing then
		return
	end
	showing = true
	dissolve(char)
	gui.Enabled = true
	veil.BackgroundTransparency = 1
	card.GroupTransparency = 1
	card.Position = UDim2.fromScale(0.5, 0.49)
	tween(veil, 1.4, { BackgroundTransparency = 0.25 })
	task.delay(0.5, function()
		if showing then
			tween(card, 1.1, { GroupTransparency = 0 })
			tween(card, 1.4, { Position = UDim2.fromScale(0.5, 0.46) }, Enum.EasingStyle.Quint)
		end
	end)
	local b = Instance.new("BlurEffect")
	b.Name = "KnockoutBlur"
	b.Size = 0
	b.Parent = Lighting
	tween(b, 1.2, { Size = 14 })
	blur = b
	by.Text = if killer then "by a " .. killer else ""
	-- count down to the respawn (Players.RespawnTime; the server sets you back on your feet)
	local left = math.max(1, math.ceil(Players.RespawnTime))
	task.spawn(function()
		while showing and left > 0 do
			count.Text = string.format("Back on your feet in %d", left)
			task.wait(1)
			left -= 1
		end
		if showing then
			count.Text = "Waking..."
		end
	end)
end

local function hide()
	if not showing then
		return
	end
	showing = false
	killer = nil
	tween(card, 0.5, { GroupTransparency = 1 })
	tween(veil, 0.9, { BackgroundTransparency = 1 })
	local b = blur
	blur = nil
	if b then
		tween(b, 0.8, { Size = 0 })
		task.delay(0.9, function()
			b:Destroy()
		end)
	end
	task.delay(1, function()
		if not showing then
			gui.Enabled = false
		end
	end)
end

local function watch(char: Model)
	hide()
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	hum.Died:Connect(function()
		-- the server's word on who did it usually lands a moment after the death itself
		task.delay(0.15, show, char)
	end)
end

player.CharacterAdded:Connect(watch)
if player.Character then
	task.spawn(watch, player.Character)
end

-- the server names what knocked you out ("knockedOut", name)
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")
	local combat = remotes:WaitForChild("Combat") :: RemoteEvent
	combat.OnClientEvent:Connect(function(kind, name)
		if kind == "knockedOut" and type(name) == "string" then
			killer = name
			if showing then
				by.Text = "by a " .. name
			end
		end
	end)
end)
