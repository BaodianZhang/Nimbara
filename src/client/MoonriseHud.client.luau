-- MoonriseHud: the countdown to Moonveil's Moonrise and the moonlit look while it lasts (server Hunts), and
-- under it the Midnight Drake's wake-up countdown and fight timer (server DrakeBoss).
-- The server sets workspace MoonriseAt (next start, unix time) and MoonriseUntil (current end). In the last
-- few minutes before a Moonrise a small silver pill on the right counts down; during it the pill glows and
-- counts the time left, and the world takes on a soft silver-blue tint that eases in and out.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Config"))
local MR = Config.Hunts.Moonrise
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "MoonriseHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 4
gui.Parent = player:WaitForChild("PlayerGui")

local function makePill(icon: string, y: number)
	local pill = Instance.new("Frame")
	pill.AnchorPoint = Vector2.new(1, 0)
	pill.Position = UDim2.new(1, -14, 0, y)
	pill.Size = UDim2.fromOffset(270, 52)
	pill.BackgroundColor3 = Color3.fromRGB(26, 30, 58)
	pill.BackgroundTransparency = 0.08
	pill.Visible = false
	pill.Parent = gui
	Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 14)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(200, 226, 255)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.35
	stroke.Parent = pill

	-- the icon, drawn from frames (text glyphs like a crescent or a star don't exist in every font)
	local ICON = Color3.fromRGB(226, 240, 255)
	local function disc(size: number, pos: UDim2, color: Color3, transparency: number?)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = pos
		f.Size = UDim2.fromOffset(size, size)
		f.BackgroundColor3 = color
		f.BackgroundTransparency = transparency or 0
		f.BorderSizePixel = 0
		Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
		f.Parent = pill
		return f
	end
	if icon == "moon" then
		disc(24, UDim2.fromOffset(22, 26), ICON)
		disc(21, UDim2.fromOffset(29, 22), pill.BackgroundColor3, pill.BackgroundTransparency)
	else -- "star": a four-point sparkle
		for _, sz in { Vector2.new(4, 24), Vector2.new(24, 4) } do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromOffset(22, 26)
			bar.Size = UDim2.fromOffset(sz.X, sz.Y)
			bar.BackgroundColor3 = ICON
			bar.BorderSizePixel = 0
			Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
			bar.Parent = pill
		end
		local mid = Instance.new("Frame")
		mid.AnchorPoint = Vector2.new(0.5, 0.5)
		mid.Position = UDim2.fromOffset(22, 26)
		mid.Size = UDim2.fromOffset(8, 8)
		mid.Rotation = 45
		mid.BackgroundColor3 = ICON
		mid.BorderSizePixel = 0
		mid.Parent = pill
	end

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(44, 6)
	title.Size = UDim2.new(1, -52, 0, 22)
	title.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	title.TextSize = 19
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(226, 240, 255)
	title.Parent = pill

	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(44, 28)
	sub.Size = UDim2.new(1, -52, 0, 18)
	sub.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
	sub.TextSize = 14
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextColor3 = Color3.fromRGB(180, 200, 235)
	sub.TextTruncate = Enum.TextTruncate.AtEnd -- never spill past the pill
	sub.Parent = pill

	return pill, stroke, title, sub
end
local pill, stroke, title, sub = makePill("moon", 206)
-- the Midnight Drake (server DrakeBoss): workspace DrakeWakeAt (next wake) and DrakeAwakeUntil (end of its fight)
local dPill, dStroke, dTitle, dSub = makePill("star", 264)
local DR = Config.Hunts.Drake

-- the moonlit tint: its own ColorCorrection, so it never fights the day/night grading
local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "MoonriseTint"
tint.TintColor = Color3.new(1, 1, 1)
tint.Parent = Lighting
local tinted = false
local function setTint(on: boolean)
	if on == tinted then
		return
	end
	tinted = on
	TweenService:Create(tint, TweenInfo.new(6, Enum.EasingStyle.Sine), {
		TintColor = if on then Color3.fromRGB(222, 232, 255) else Color3.new(1, 1, 1),
		Brightness = if on then 0.04 else 0,
		Contrast = if on then 0.06 else 0,
	}):Play()
end

local function clock(sec: number): string
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

-- step aside while the Menu book is open
task.spawn(function()
	local GameMenu = require(script.Parent:WaitForChild("GameMenu"))
	while gui.Parent do
		gui.Enabled = not GameMenu.isOpen()
		task.wait(0.2)
	end
end)

while true do
	local at = workspace:GetAttribute("MoonriseAt")
	local untilAt = workspace:GetAttribute("MoonriseUntil") or 0
	local now = workspace:GetServerTimeNow() -- the server's clock, so the countdown matches it
	if at and untilAt > now then
		pill.Visible = true
		title.Text = "MOONRISE  " .. clock(untilAt - now)
		sub.Text = "Moonlit beasts roam - extra Moon Shards"
		-- a slow silver pulse while it lasts
		local t = os.clock()
		stroke.Transparency = 0.15 + 0.25 * (0.5 + 0.5 * math.sin(t * 3))
		pill.BackgroundColor3 = Color3.fromRGB(44, 54, 98)
		setTint(true)
	elseif at and at - now <= MR.WarnAt and at > now then
		pill.Visible = true
		title.Text = "Moonrise in " .. clock(at - now)
		sub.Text = "Head to Moonveil's hunting grounds"
		stroke.Transparency = 0.35
		pill.BackgroundColor3 = Color3.fromRGB(26, 30, 58)
		setTint(false)
	else
		pill.Visible = false
		setTint(false)
	end
	local wake = workspace:GetAttribute("DrakeWakeAt")
	local awake = workspace:GetAttribute("DrakeAwakeUntil") or 0
	if awake > now then
		dPill.Visible = true
		dTitle.Text = "DRAKE AWAKE  " .. clock(awake - now)
		dSub.Text = "Strike it to share its hoard"
		dStroke.Transparency = 0.1 + 0.3 * (0.5 + 0.5 * math.sin(os.clock() * 4))
		dPill.BackgroundColor3 = Color3.fromRGB(52, 40, 92)
	elseif wake and wake > now and wake - now <= DR.WarnAt then
		dPill.Visible = true
		dTitle.Text = "Drake wakes in " .. clock(wake - now)
		dSub.Text = "On the spring mesa, Moonveil"
		dStroke.Transparency = 0.35
		dPill.BackgroundColor3 = Color3.fromRGB(26, 30, 58)
	else
		dPill.Visible = false
	end
	-- stacked under the Moonrise pill when both show, in its place when alone
	dPill.Position = UDim2.new(1, -14, 0, if pill.Visible then 264 else 206) -- under the minimap and its place ribbon
	task.wait(if (pill.Visible and untilAt > now) or awake > now then 0.1 else 0.5)
end
