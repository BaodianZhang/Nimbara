-- Onboarding (client): the first-join prologue cutscene, the tutorial on the Lantern Islet and the title book.
-- The server sets the player's "Onboard" attribute (server Onboarding.luau):
--   "prologue": play the cutscene (skippable), then the tutorial (walk, dash, strike the dummy, open the
--               Menu, walk through the torii), then the title book
--   "title":    the title book only (a fresh join to the plaza)
-- The title book is a leather journal that drops onto the screen and opens: the left page shows your
-- hero, the right page asks where to begin (your island or the Sky Plaza), with Settings and Help.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local Remotes = Nimbara:WaitForChild("Remotes")
local Request = Remotes:WaitForChild("Request")

local LEATHER = Color3.fromRGB(30, 36, 72)
local LEATHER_DK = Color3.fromRGB(17, 20, 44)
local PAGE = Color3.fromRGB(240, 230, 208)
local PAGE_DK = Color3.fromRGB(214, 198, 168)
local INK = Color3.fromRGB(52, 42, 58)
local INK_SOFT = Color3.fromRGB(110, 94, 104)
local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_DK = Color3.fromRGB(150, 116, 60)
local MOON = Color3.fromRGB(206, 214, 255)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SERIF_REG = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular)
local SERIF_IT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Regular, Enum.FontStyle.Italic)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local BookFx = require(script.Parent:WaitForChild("BookFx")) -- effects shared with the Menu journal

local function call(action: string, ...)
	local ok, a, b = pcall(Request.InvokeServer, Request, action, ...)
	if not ok then
		return false, "Connection problem"
	end
	return a, b
end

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
local function stroke(color, th, tr)
	return new("UIStroke", { Color = color, Thickness = th or 1.5, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local gui = new("ScreenGui", {
	Name = "Onboarding",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 30,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

-- ------------------------------------------------------------------------------------------- helpers
local hidden = {} -- ScreenGuis we turned off, to turn back on
local function hideHud(on: boolean)
	BookFx.holdChat("title", on)
	if on then
		for _, g in player.PlayerGui:GetChildren() do
			if g:IsA("ScreenGui") and g ~= gui and g.Enabled then
				g.Enabled = false
				hidden[g] = true
			end
		end
	else
		for g in hidden do
			if g.Parent then
				g.Enabled = true
			end
		end
		table.clear(hidden)
	end
end

-- holds the character still while the cutscene or the title book is up (the game has its own movement
-- controller, so the root is simply anchored on this client, which owns it)
local function controls(on: boolean)
	local c = player.Character
	local rp = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if rp then
		rp.Anchored = not on
	end
end

local function sound(key: string, vol: number?, pitch: number?)
	pcall(function()
		require(script.Parent:WaitForChild("Sfx")).play(key, nil, vol, pitch)
	end)
end

local function islet(): Folder?
	return workspace:FindFirstChild("LanternIslet") :: Folder?
end

local function rootPart(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- a crescent moon from two discs (no image assets)
local function crescent(size: number, parent, back: Color3, z: number?)
	local holder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), ZIndex = z or 1, Parent = parent })
	new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = z or 1, Parent = holder }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
		new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.fromRGB(255, 244, 204), GOLD) }),
	})
	new("Frame", { BackgroundColor3 = back, BorderSizePixel = 0, Size = UDim2.fromScale(0.84, 0.84), Position = UDim2.fromScale(0.3, -0.06), ZIndex = z or 1, Parent = holder }, {
		new("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
	return holder
end

-- a thin gold rule with a diamond in the middle
local function flourish(parent, y: number, width: number, z: number?)
	local f = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.fromOffset(width, 10), ZIndex = z or 2, Parent = parent })
	for side = -1, 1, 2 do
		new("Frame", { BackgroundColor3 = GOLD_DK, BorderSizePixel = 0, AnchorPoint = Vector2.new(side < 0 and 1 or 0, 0.5), Position = UDim2.new(0.5, side * 9, 0.5, 0), Size = UDim2.new(0.5, -12, 0, 1), ZIndex = z or 2, Parent = f }, {
			new("UIGradient", { Transparency = NumberSequence.new(side < 0 and 1 or 0, side < 0 and 0 or 1) }),
		})
	end
	new("Frame", { BackgroundColor3 = GOLD_DK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(7, 7), Rotation = 45, ZIndex = z or 2, Parent = f })
	return f
end

-- fits a design-size frame to the screen
local function fitScale(frame: GuiObject, w: number, h: number)
	local sc = new("UIScale", { Parent = frame })
	local function fit()
		local vp = workspace.CurrentCamera.ViewportSize
		sc.Scale = math.clamp(math.min(vp.X / (w + 60), vp.Y / (h + 90)), 0.45, 1.1)
	end
	fit()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	return sc
end

-- ------------------------------------------------------------------------------------------- prologue
local SHOTS = {
	-- { text, camera from, look at (both relative to the islet centre), seconds, mood }
	{ "Above the clouds drift the isles of Nimbara.", Vector3.new(150, 70, 190), Vector3.new(-40, -10, -60), Vector3.new(90, 55, 150), 6.5, "dusk" },
	{ "Long ago, the Gale Warden's storm tore the sky open...", Vector3.new(-110, 40, 60), Vector3.new(0, 0, 0), Vector3.new(-80, 30, 20), 5.5, "storm" },
	{ "...and the Mist poured in. Mistlings roam the wilds, and the wayshrines went dark.", Vector3.new(30, -60, 70), Vector3.new(0, -20, 0), Vector3.new(-20, -48, 55), 6.5, "mist" },
	{ "But tonight, a Skyborn wakes - with a Cloudstone Blade, and an island to call home.", Vector3.new(14, 8, 44), Vector3.new(0, 3, 27), Vector3.new(7, 5, 36), 6.5, "dawn" },
}

local function playPrologue(): boolean
	local cam = workspace.CurrentCamera
	hideHud(true)
	local root = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	local black = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = root })
	-- behind the black screen: onto the islet, and let the ground there stream in
	call("Onboard", "tutorial")
	local isl = islet()
	for _ = 1, 40 do
		isl = islet()
		if isl then
			break
		end
		task.wait(0.25)
	end
	local C = isl and isl:GetAttribute("Center") or ((rootPart() and rootPart().Position) or Vector3.new(0, 200, -760))
	for _ = 1, 30 do
		local rp = rootPart()
		if rp and (rp.Position - C).Magnitude < 60 then
			break
		end
		task.wait(0.1)
	end
	task.wait(0.8)
	controls(false)
	local topBar = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0.12, 0), ZIndex = 5, Parent = root })
	local botBar = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0.16, 0), ZIndex = 5, Parent = root })
	local flash = new("Frame", { BackgroundColor3 = Color3.fromRGB(220, 228, 255), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = root })
	local mist = new("Frame", { BackgroundColor3 = Color3.fromRGB(150, 156, 176), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root }, {
		new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(0.6, 0.2), NumberSequenceKeypoint.new(1, 0) }) }),
	})
	local caption = new("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.92), Size = UDim2.new(0.8, 0, 0.08, 0),
		FontFace = SERIF_IT, TextScaled = true, TextColor3 = Color3.fromRGB(242, 236, 222), TextTransparency = 1, ZIndex = 6, Parent = root,
	}, { new("UITextSizeConstraint", { MaxTextSize = 30, MinTextSize = 14 }) })
	local skip = new("TextButton", {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -22), Size = UDim2.fromOffset(110, 34),
		BackgroundColor3 = Color3.fromRGB(20, 22, 40), BackgroundTransparency = 0.3, Text = "Skip  >", FontFace = SANS, TextSize = 18,
		TextColor3 = GOLD, ZIndex = 21, Parent = root,
	}, { corner(17), stroke(GOLD, 1, 0.4) })

	local grade = new("ColorCorrectionEffect", { Name = "PrologueGrade", Parent = Lighting })
	local skipped = false
	skip.Activated:Connect(function()
		skipped = true
	end)
	local function wait(t)
		local e = 0
		while e < t and not skipped do
			e += task.wait()
		end
	end

	cam.CameraType = Enum.CameraType.Scriptable
	for i, s in SHOTS do
		if skipped then
			break
		end
		local text, from, look, to, secs, mood = s[1], s[2], s[3], s[4], s[5], s[6]
		cam.CFrame = CFrame.lookAt(C + from, C + look)
		local tw = tween(cam, secs + 0.8, { CFrame = CFrame.lookAt(C + to, C + look) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		-- the mood of the shot
		if mood == "storm" then
			tween(grade, 0.8, { TintColor = Color3.fromRGB(150, 140, 200), Brightness = -0.12, Contrast = 0.25, Saturation = -0.3 })
			task.spawn(function()
				for _ = 1, 3 do
					wait(math.random(10, 16) / 10)
					if skipped then
						return
					end
					flash.BackgroundTransparency = 0.15
					sound("thunder", 0.5)
					tween(flash, 0.5, { BackgroundTransparency = 1 })
				end
			end)
		elseif mood == "mist" then
			tween(grade, 1, { TintColor = Color3.fromRGB(190, 196, 214), Brightness = -0.05, Contrast = 0.05, Saturation = -0.45 })
			tween(mist, 1.4, { BackgroundTransparency = 0.35 })
		elseif mood == "dawn" then
			tween(mist, 1.2, { BackgroundTransparency = 1 })
			tween(grade, 1.6, { TintColor = Color3.fromRGB(255, 240, 230), Brightness = 0.03, Contrast = 0.05, Saturation = 0.1 })
		else
			grade.TintColor = Color3.fromRGB(255, 236, 226)
		end
		if i == 1 then
			tween(black, 1.6, { BackgroundTransparency = 1 })
		end
		caption.Text = text
		tween(caption, 0.9, { TextTransparency = 0 })
		wait(secs - 0.9)
		tween(caption, 0.7, { TextTransparency = 1 })
		wait(0.8)
		tw:Cancel()
	end
	-- the title card
	if not skipped then
		local card = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(560, 220), ZIndex = 7, Parent = root })
		fitScale(card, 560, 220)
		local moon = crescent(64, card, Color3.fromRGB(16, 18, 34), 8)
		moon.AnchorPoint = Vector2.new(0.5, 0)
		moon.Position = UDim2.new(0.5, 0, 0, 0)
		local title = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 80), Text = "NIMBARA", FontFace = SERIF, TextSize = 78, TextColor3 = GOLD, TextTransparency = 1, ZIndex = 8, Parent = card }, {
			new("UIStroke", { Color = Color3.fromRGB(40, 28, 20), Thickness = 2, Transparency = 1 }),
		})
		local sub = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 156), Size = UDim2.new(1, 0, 0, 30), Text = "Grow your island  ·  Explore the wilds  ·  Break the storm", FontFace = SERIF_IT, TextSize = 21, TextColor3 = Color3.fromRGB(240, 234, 220), TextTransparency = 1, ZIndex = 8, Parent = card })
		local back = new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 10, 24), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = root })
		tween(back, 1, { BackgroundTransparency = 0.45 })
		tween(title, 1.4, { TextTransparency = 0 })
		tween(title.UIStroke, 1.4, { Transparency = 0.2 })
		task.wait(0.7)
		tween(sub, 1.2, { TextTransparency = 0 })
		wait(3.2)
	end
	-- out: fade to black, hand the camera back, fade in on the islet
	black.BackgroundTransparency = 1
	tween(black, 0.6, { BackgroundTransparency = 0 }).Completed:Wait()
	grade:Destroy()
	cam.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
	for _, o in root:GetChildren() do
		if o ~= black then
			o:Destroy()
		end
	end
	task.wait(0.3)
	hideHud(false)
	controls(true)
	tween(black, 0.9, { BackgroundTransparency = 1 }).Completed:Wait()
	root:Destroy()
	return true
end

-- ------------------------------------------------------------------------------------------- tutorial
local function chime()
	sound("open", 0.6, 1.5)
end

-- a glowing ring with a soft beam, drawn only for this player
local function beacon(pos: Vector3, color: Color3)
	local m = new("Model", { Name = "TutorialBeacon", Parent = workspace })
	local ring = new("Part", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 7, 7), CFrame = CFrame.new(pos + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Material = Enum.Material.Neon, Color = color, Transparency = 0.35, CastShadow = false, Parent = m,
	})
	local inner = ring:Clone()
	inner.Size = Vector3.new(0.14, 5.6, 5.6)
	inner.Color = Color3.fromRGB(30, 34, 60)
	inner.Material = Enum.Material.SmoothPlastic
	inner.Transparency = 0.2
	inner.Parent = m
	local beam = new("Part", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(16, 4.5, 4.5), CFrame = CFrame.new(pos + Vector3.new(0, 8, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Material = Enum.Material.Neon, Color = color, Transparency = 0.88, CastShadow = false, Parent = m,
	})
	new("PointLight", { Color = color, Range = 14, Brightness = 1.5, Parent = ring })
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		local k = (math.sin((os.clock() - t0) * 3) + 1) / 2
		ring.Transparency = 0.2 + k * 0.3
		beam.Transparency = 0.84 + k * 0.08
	end)
	m.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return m
end

-- a bouncing arrow over a model or a point
local function pointer(target: Instance | Vector3)
	local adornee = target
	local holder
	if typeof(target) == "Vector3" then
		holder = new("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.one, CFrame = CFrame.new(target), Parent = workspace })
		adornee = holder
	end
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(60, 60), StudsOffsetWorldSpace = Vector3.new(0, 7, 0), AlwaysOnTop = true, Adornee = adornee, Parent = gui })
	local arrow = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "▼", FontFace = SANS, TextScaled = true, TextColor3 = GOLD, Parent = bb }, {
		new("UIStroke", { Color = Color3.fromRGB(40, 30, 20), Thickness = 2 }),
	})
	local t0 = os.clock()
	local conn = RunService.RenderStepped:Connect(function()
		arrow.Position = UDim2.fromOffset(0, math.sin((os.clock() - t0) * 4) * 6)
	end)
	return function()
		conn:Disconnect()
		bb:Destroy()
		if holder then
			holder:Destroy()
		end
	end
end

local function playTutorial()
	local isl = islet()
	if not isl then
		return
	end
	local circle = isl:GetAttribute("Circle") :: Vector3
	local gate = isl:GetAttribute("Gate") :: Vector3
	local GameMenu = require(script.Parent:WaitForChild("GameMenu"))

	local touch = game:GetService("UserInputService").TouchEnabled and not game:GetService("UserInputService").KeyboardEnabled
	local steps = {
		{ title = "Walk to the glowing circle", key = touch and "Move stick" or "W A S D", hint = "Your adventure starts with a few steps." },
		{ title = "Dash", key = touch and "Dash button" or "Q", hint = "A quick dash slips past any blow. Try it now." },
		{ title = "Strike the practice dummy", key = touch and "Attack button" or "Click", hint = "Land three hits. Your blade draws itself." },
		{ title = "Open your journal", key = touch and "Menu button" or "M", hint = "Bag, skills, daily quests, settings and more live here." },
		{ title = "Walk through the torii gate", key = "", hint = "Your journey begins on the other side." },
	}

	-- the guide card at the top of the screen
	local card = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -140), Size = UDim2.fromOffset(460, 104),
		BackgroundColor3 = LEATHER, BackgroundTransparency = 0.06, Parent = gui,
	}, {
		corner(14), stroke(GOLD, 1.5, 0.15),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 210)) }),
	})
	fitScale(card, 460, 160)
	local stepLbl = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -150, 0, 18), FontFace = SANS, TextSize = 15, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	local titleLbl = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 30), Size = UDim2.new(1, -150, 0, 30), FontFace = SERIF, TextSize = 23, TextColor3 = Color3.fromRGB(244, 238, 224), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	local hintLbl = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 64), Size = UDim2.new(1, -150, 0, 32), FontFace = SERIF_IT, TextSize = 15, TextWrapped = true, TextColor3 = Color3.fromRGB(196, 196, 220), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = card })
	local keyChip = new("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, -4), Size = UDim2.fromOffset(112, 40), BackgroundColor3 = LEATHER_DK, FontFace = SANS, TextSize = 19, TextColor3 = GOLD, Parent = card }, { corner(10), stroke(GOLD, 1.2, 0.3) })
	local dots = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -18, 1, -8), Size = UDim2.fromOffset(112, 8), Parent = card }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8) }),
	})
	local dotFrames = {}
	for i = 1, #steps do
		dotFrames[i] = new("Frame", { Size = UDim2.fromOffset(8, 8), BackgroundColor3 = GOLD_DK, BackgroundTransparency = 0.5, BorderSizePixel = 0, Parent = dots }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	local skipBtn = new("TextButton", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 8), Size = UDim2.fromOffset(130, 24), BackgroundTransparency = 1, Text = "Skip tutorial", FontFace = SANS, TextSize = 14, TextColor3 = Color3.fromRGB(210, 210, 230), TextTransparency = 0.25, Parent = card })
	tween(card, 0.6, { Position = UDim2.new(0.5, 0, 0, 58) }, Enum.EasingStyle.Back)

	local skipped = false
	skipBtn.Activated:Connect(function()
		skipped = true
	end)

	local function show(i)
		local s = steps[i]
		stepLbl.Text = string.format("TUTORIAL  ·  STEP %d OF %d", i, #steps)
		titleLbl.Text = s.title
		hintLbl.Text = s.hint
		keyChip.Text = s.key
		keyChip.Visible = s.key ~= ""
		for k, d in dotFrames do
			d.BackgroundColor3 = if k <= i then GOLD else GOLD_DK
			d.BackgroundTransparency = if k <= i then 0 else 0.5
		end
		card.BackgroundColor3 = Color3.fromRGB(60, 70, 120)
		tween(card, 0.5, { BackgroundColor3 = LEATHER })
	end

	local function done()
		chime()
		titleLbl.Text = "✓  " .. titleLbl.Text
		task.wait(0.9)
	end

	-- watch for a dash and for hits on the dummy
	local dashed, hits = false, 0
	local combatConn = Remotes:WaitForChild("Combat").OnClientEvent:Connect(function(kind, who)
		if kind == "dodge" and who == player then
			dashed = true
		end
	end)
	local dummyRef = isl:WaitForChild("TutorialDummy", 5) :: ObjectValue?
	local hpConn
	local function watchDummy()
		if hpConn then
			hpConn:Disconnect()
		end
		local m = dummyRef and dummyRef.Value
		if m then
			local last = m:GetAttribute("HP") or 0
			hpConn = m:GetAttributeChangedSignal("HP"):Connect(function()
				local hp = m:GetAttribute("HP") or 0
				if hp < last then
					hits += 1
				end
				last = hp
			end)
		end
	end
	if dummyRef then
		watchDummy()
		dummyRef.Changed:Connect(watchDummy)
	end

	local function near(p: Vector3, r: number): boolean
		local rp = rootPart()
		return rp ~= nil and (Vector3.new(rp.Position.X, 0, rp.Position.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < r
	end

	local checks = {
		function()
			return near(circle, 4)
		end,
		function()
			return dashed
		end,
		function()
			return hits >= 3
		end,
		function()
			return GameMenu.isOpen()
		end,
		function()
			return near(gate, 5) and not GameMenu.isOpen()
		end,
	}
	local marks = {}
	local function clearMarks()
		for _, m in marks do
			if typeof(m) == "function" then
				m()
			else
				m:Destroy()
			end
		end
		table.clear(marks)
	end

	for i = 1, #steps do
		if skipped then
			break
		end
		show(i)
		clearMarks()
		if i == 1 then
			table.insert(marks, beacon(circle, GOLD))
			table.insert(marks, pointer(circle))
		elseif i == 2 then
			dashed = false
		elseif i == 3 then
			hits = 0
			if dummyRef and dummyRef.Value then
				table.insert(marks, pointer(dummyRef.Value))
			end
		elseif i == 5 then
			table.insert(marks, beacon(gate, MOON))
			table.insert(marks, pointer(gate))
		end
		while not skipped and not checks[i]() do
			task.wait(0.1)
		end
		if i == 4 and not skipped then
			done()
			hintLbl.Text = "Close it again with M or the X when you're done looking."
			while GameMenu.isOpen() and not skipped do
				task.wait(0.1)
			end
		elseif not skipped then
			done()
		end
	end
	clearMarks()
	combatConn:Disconnect()
	if hpConn then
		hpConn:Disconnect()
	end
	if GameMenu.isOpen() then
		GameMenu.close()
	end
	stepLbl.Text = "TUTORIAL COMPLETE"
	titleLbl.Text = "Well done, Skyborn."
	hintLbl.Text = ""
	keyChip.Visible = false
	tween(card, 0.5, { Position = UDim2.new(0.5, 0, 0, -160) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.wait(0.6)
	card:Destroy()
	call("Onboard", "finish")
end

-- ------------------------------------------------------------------------------------------- title book
local BOOK_W, BOOK_H = 940, 600
local titleOpen = false

local function avatarView(parent, z)
	local vf = new("ViewportFrame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Ambient = Color3.fromRGB(170, 160, 180), LightColor = Color3.fromRGB(255, 240, 220), LightDirection = Vector3.new(-1, -1.2, -1.4), ZIndex = z, Parent = parent })
	local wm = new("WorldModel", { Parent = vf })
	local vcam = new("Camera", { FieldOfView = 30, Parent = vf })
	vf.CurrentCamera = vcam
	local char = player.Character
	if not char then
		return vf
	end
	char.Archivable = true
	local copy = char:Clone()
	if not copy then
		return vf
	end
	for _, d in copy:GetDescendants() do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = wm
	local _, size = copy:GetBoundingBox()
	local h = math.max(size.Y, 4)
	local mid = Vector3.new(0, 0, 0)
	local angle = 0.5
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if not vf.Parent then
			conn:Disconnect()
			return
		end
		angle += dt * 0.35
		copy:PivotTo(CFrame.Angles(0, angle, 0))
		vcam.CFrame = CFrame.lookAt(mid + Vector3.new(0, h * 0.08, h * 2.25), mid + Vector3.new(0, h * 0.02, 0))
	end)
	return vf
end

local function openTitle(first: boolean)
	if titleOpen then
		return
	end
	titleOpen = true
	hideHud(true)
	controls(false)
	local blur = new("BlurEffect", { Name = "TitleBlur", Size = 0, Parent = Lighting })
	tween(blur, 0.8, { Size = 14 })

	local root = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	local shade = new("Frame", { BackgroundColor3 = Color3.fromRGB(8, 8, 20), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = root }, {
		new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.4, 0) }),
	})
	tween(shade, 0.8, { BackgroundTransparency = 0.35 })

	-- the book, in design pixels, scaled to the screen
	local stage = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 18), Size = UDim2.fromOffset(BOOK_W, BOOK_H), Parent = root })
	fitScale(stage, BOOK_W, BOOK_H)
	local shadow = new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(BOOK_W * 0.3, 40), ZIndex = 1, Parent = stage }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })

	-- open pages (under the cover until it opens)
	local pages = new("Frame", { BackgroundColor3 = LEATHER_DK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 2, Parent = stage }, {
		corner(18), stroke(GOLD_DK, 2, 0.2),
	})
	local function page(left: boolean)
		local p = new("Frame", {
			BackgroundColor3 = PAGE, BorderSizePixel = 0, Position = left and UDim2.fromOffset(16, 14) or UDim2.new(0.5, 0, 0, 14), Size = UDim2.new(0.5, -16, 1, -28), ZIndex = 3, Parent = pages,
		}, {
			corner(8),
			new("UIGradient", { Rotation = 0, Color = left and ColorSequence.new(PAGE, PAGE_DK) or ColorSequence.new(PAGE_DK, PAGE),
				Transparency = NumberSequence.new(0) }),
		})
		-- the gutter's shadow
		new("Frame", { BackgroundColor3 = Color3.fromRGB(90, 70, 60), BorderSizePixel = 0, AnchorPoint = Vector2.new(left and 1 or 0, 0), Position = left and UDim2.fromScale(1, 0) or UDim2.fromScale(0, 0), Size = UDim2.new(0, 36, 1, 0), ZIndex = 3, Parent = p }, {
			new("UIGradient", { Transparency = left and NumberSequence.new(1, 0.55) or NumberSequence.new(0.55, 1) }),
		})
		-- a thin gold border inside the page
		new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 14), Size = UDim2.new(1, -28, 1, -28), ZIndex = 4, Parent = p }, { corner(4), stroke(GOLD_DK, 1, 0.35) })
		return p
	end
	local leftPage, rightPage = page(true), page(false)

	-- left page: the hero
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 34), Text = first and "Your Hero" or "Welcome back", FontFace = SERIF, TextSize = 30, TextColor3 = INK, ZIndex = 5, Parent = leftPage })
	flourish(leftPage, 70, 220, 5)
	local frame = new("Frame", { BackgroundColor3 = Color3.fromRGB(226, 214, 190), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(300, 330), ZIndex = 5, Parent = leftPage }, {
		corner(150), stroke(GOLD_DK, 2, 0.1),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(246, 236, 214), Color3.fromRGB(200, 184, 160)) }),
	})
	avatarView(frame, 6)
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 434), Size = UDim2.new(1, 0, 0, 30), Text = player.DisplayName, FontFace = SERIF, TextSize = 24, TextColor3 = INK, ZIndex = 5, Parent = leftPage })
	local lvl = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Level")
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 464), Size = UDim2.new(1, 0, 0, 22), Text = string.format("Skyborn  ·  Level %d", lvl and lvl.Value or 1), FontFace = SERIF_IT, TextSize = 17, TextColor3 = INK_SOFT, ZIndex = 5, Parent = leftPage })
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 30, 1, -62), Size = UDim2.new(1, -60, 0, 36), Text = "Change your look any time in Menu  >  Wardrobe.", TextWrapped = true, FontFace = SERIF_IT, TextSize = 14, TextColor3 = INK_SOFT, ZIndex = 5, Parent = leftPage })

	-- right page: where to begin
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 34), Text = first and "Begin your journey" or "Main Menu", FontFace = SERIF, TextSize = 30, TextColor3 = INK, ZIndex = 5, Parent = rightPage })
	flourish(rightPage, 70, 220, 5)
	local list = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(40, 96), Size = UDim2.new(1, -80, 1, -130), ZIndex = 5, Parent = rightPage }, {
		new("UIListLayout", { Padding = UDim.new(0, 12), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local foot = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -54), Size = UDim2.new(1, -80, 0, 92), ZIndex = 5, Parent = rightPage })
	flourish(foot, 0, 180, 5)
	for k = -1, 1 do
		local sz = if k == 0 then 11 else 7
		new("Frame", { BackgroundColor3 = GOLD_DK, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, k * 18, 0, 30), Size = UDim2.fromOffset(sz, sz), Rotation = 45, ZIndex = 6, Parent = foot })
	end
	new("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 0, 40), TextWrapped = true, ZIndex = 5, Parent = foot,
		Text = if first then "\"Every Skyborn's journey starts at home. Your island's Sky Gate opens the way to the wilds and beyond.\""
			else "\"The isles drift on. Your garden, your blades and your friends are waiting.\"",
		FontFace = SERIF_IT, TextSize = 14, TextColor3 = INK_SOFT,
	})
	local status = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.new(1, -60, 0, 22), Text = "", FontFace = SERIF_IT, TextSize = 15, TextColor3 = Color3.fromRGB(150, 60, 60), ZIndex = 5, Parent = rightPage })

	local busy = false
	local function choice(order: number, label: string, desc: string?, big: boolean, onClick)
		local h = big and 84 or 46
		local b = new("TextButton", {
			AutoButtonColor = false, Text = "", LayoutOrder = order, Size = UDim2.new(1, 0, 0, h),
			BackgroundColor3 = big and LEATHER or Color3.fromRGB(232, 220, 196), ZIndex = 6, Parent = list,
		}, { corner(12), stroke(big and GOLD or GOLD_DK, big and 1.6 or 1.1, big and 0.1 or 0.3) })
		if big then
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 210)), Parent = b })
		end
		new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(big and 74 or 18, big and 12 or 0), Size = UDim2.new(1, big and -90 or -36, 0, big and 30 or h), Text = label, FontFace = SERIF, TextSize = big and 22 or 18, TextColor3 = big and GOLD or INK, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 7, Parent = b })
		if desc then
			new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(74, 42), Size = UDim2.new(1, -90, 0, 34), Text = desc, TextWrapped = true, FontFace = SERIF_IT, TextSize = 14, TextColor3 = Color3.fromRGB(210, 210, 228), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 7, Parent = b })
		end
		local sc = new("UIScale", { Parent = b })
		b.MouseEnter:Connect(function()
			tween(sc, 0.15, { Scale = 1.03 })
		end)
		b.MouseLeave:Connect(function()
			tween(sc, 0.15, { Scale = 1 })
		end)
		b.Activated:Connect(function()
			if busy then
				return
			end
			sound("click", 0.5)
			onClick()
		end)
		return b
	end
	local function icon(b, kind: string)
		local holder = new("Frame", { BackgroundColor3 = LEATHER_DK, Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(52, 52), ZIndex = 7, Parent = b }, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke(GOLD, 1.3, 0.1),
		})
		if kind == "moon" then
			local m = crescent(30, holder, LEATHER_DK, 8)
			m.AnchorPoint = Vector2.new(0.5, 0.5)
			m.Position = UDim2.fromScale(0.45, 0.5)
		elseif kind == "star" then
			-- a four-point sparkle: two tapered bars and a small diamond, with a tiny twin beside it
			for _, sz in { Vector2.new(5, 30), Vector2.new(30, 5) } do
				new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.46, 0.52), Size = UDim2.fromOffset(sz.X, sz.Y), ZIndex = 8, Parent = holder }, {
					new("UICorner", { CornerRadius = UDim.new(1, 0) }),
				})
			end
			new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 240, 200), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.46, 0.52), Size = UDim2.fromOffset(10, 10), Rotation = 45, ZIndex = 8, Parent = holder })
			new("Frame", { BackgroundColor3 = GOLD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.74, 0.27), Size = UDim2.fromOffset(6, 6), Rotation = 45, ZIndex = 8, Parent = holder })
		else
			new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = kind, FontFace = SERIF, TextSize = 26, TextColor3 = GOLD, ZIndex = 8, Parent = holder })
		end
	end

	local closeTitle -- set below
	local function go(dest: string)
		busy = true
		status.TextColor3 = INK_SOFT
		status.Text = if dest == "home" then "Flying to your island..." else "Heading into the Sky Plaza..."
		local ok, err = call("Onboard", "choose", dest)
		if ok == false then
			busy = false
			status.TextColor3 = Color3.fromRGB(150, 60, 60)
			status.Text = err or "Something went wrong - try again"
			return
		end
		closeTitle()
	end

	local home = choice(1, "My Island", "Plant, build and set out on adventures through your Sky Gate.", true, function()
		go("home")
	end)
	icon(home, "moon")
	if first then
		new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, -9), Size = UDim2.fromOffset(112, 20), BackgroundColor3 = GOLD, Text = "RECOMMENDED", FontFace = SANS, TextSize = 12, TextColor3 = LEATHER_DK, ZIndex = 9, Parent = home }, { corner(10) })
	end
	local plaza = choice(2, "Sky Plaza", "Meet other Skyborn, trade, shop and forge new blades.", true, function()
		go("plaza")
	end)
	icon(plaza, "star")
	local function viaMenu(tab: string)
		local GameMenu = require(script.Parent:WaitForChild("GameMenu"))
		root.Visible = false
		blur.Enabled = false
		hideHud(false)
		GameMenu.open(tab)
		task.wait(0.2)
		while GameMenu.isOpen() do
			task.wait(0.1)
		end
		hideHud(true)
		blur.Enabled = true
		root.Visible = true
	end
	choice(3, "Settings", nil, false, function()
		viaMenu("Settings")
	end)
	choice(4, "Help", nil, false, function()
		viaMenu("Help")
	end)

	-- the closed cover on top
	local cover = new("Frame", { BackgroundColor3 = LEATHER, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 0, 0.5, 0), Size = UDim2.new(0.5, 0, 1, 0), ZIndex = 10, ClipsDescendants = true, Parent = stage }, {
		corner(18), stroke(GOLD_DK, 2.5, 0),
		new("UIGradient", { Rotation = 120, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(205, 205, 225)), ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 160, 190)) }) }),
	})
	local coverIn = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 20), Size = UDim2.new(1, -40, 1, -40), ZIndex = 11, Parent = cover }, { corner(10), stroke(GOLD, 2, 0.1) })
	new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(9, 9), Size = UDim2.new(1, -18, 1, -18), ZIndex = 11, Parent = coverIn }, { corner(6), stroke(GOLD, 1, 0.45) })
	local cm = crescent(96, coverIn, Color3.fromRGB(25, 30, 62), 12) -- the bite matches the cover's shading there
	cm.AnchorPoint = Vector2.new(0.5, 0)
	cm.Position = UDim2.new(0.5, 0, 0, 120)
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 250), Size = UDim2.new(1, 0, 0, 62), Text = "NIMBARA", FontFace = SERIF, TextSize = 52, TextColor3 = GOLD, ZIndex = 12, Parent = coverIn })
	flourish(coverIn, 318, 220, 12).ZIndex = 12
	new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, 336), Size = UDim2.new(1, 0, 0, 24), Text = "The Isles above the Clouds", FontFace = SERIF_IT, TextSize = 18, TextColor3 = Color3.fromRGB(226, 214, 190), ZIndex = 12, Parent = coverIn })
	local tap = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.new(1, 0, 0, 24), Text = "Click to open", FontFace = SANS, TextSize = 18, TextColor3 = GOLD, TextTransparency = 1, ZIndex = 12, Parent = coverIn })
	-- the spine on the cover's left edge
	new("Frame", { BackgroundColor3 = LEATHER_DK, BorderSizePixel = 0, Size = UDim2.new(0, 14, 1, 0), ZIndex = 11, Parent = cover })
	local coverBtn = new("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 13, Parent = cover })

	-- a gold glow that flares behind the book when it lands
	local halo = new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.5, 30, 1, 30), ZIndex = 1, Parent = stage }, {
		new("UICorner", { CornerRadius = UDim.new(0, 70) }),
		new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.22, 0.3), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.78, 0.3), NumberSequenceKeypoint.new(1, 1) }) }),
	})
	-- it falls onto the table, tumbling a little, lands with a thump, a puff of dust and a ring of
	-- sparkles, hops once and settles; a glint runs across the leather
	cover.Position = UDim2.new(0.25, 0, -0.9, 0)
	cover.Rotation = -10
	tween(cover, 0.5, { Position = UDim2.new(0.25, 0, 0.5, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(cover, 0.55, { Rotation = 0 }, Enum.EasingStyle.Sine)
	tween(shadow, 0.5, { BackgroundTransparency = 0.55, Size = UDim2.fromOffset(BOOK_W * 0.55, 46) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.5, function()
		if not cover.Parent then
			return
		end
		cover.Rotation = 0
		BookFx.thumpSound()
		BookFx.dust(stage, BOOK_W * 0.5, BOOK_H + 2, BOOK_W * 0.55, 9, Color3.fromRGB(226, 216, 200))
		BookFx.sparkles(stage, BOOK_W * 0.5, BOOK_H * 0.5, 14, 14, 300)
		halo.BackgroundTransparency = 0.5
		tween(halo, 1, { BackgroundTransparency = 1, Size = UDim2.new(0.5, 190, 1, 130) }, Enum.EasingStyle.Quint)
		BookFx.glint(cover, 12, 0.55, 0.3)
		-- the hop
		tween(cover, 0.13, { Position = UDim2.new(0.25, 0, 0.5, -16) }, Enum.EasingStyle.Quad).Completed:Wait()
		tween(cover, 0.16, { Position = UDim2.new(0.25, 0, 0.5, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
		BookFx.sound("land", 0.16, 1.3)
	end)
	-- the gold trim shimmers while it waits to be opened, and brightens under the cursor
	local trim = cover:FindFirstChildOfClass("UIStroke")
	local stopTrim = BookFx.shimmer(trim, 2.2)
	coverBtn.MouseEnter:Connect(function()
		tween(trim, 0.2, { Color = GOLD })
		BookFx.glint(cover, 12, 0.45, 0.18)
	end)
	coverBtn.MouseLeave:Connect(function()
		tween(trim, 0.3, { Color = GOLD_DK })
	end)
	task.delay(0.9, function()
		while tap.Parent and not pages.Visible do
			tween(tap, 0.8, { TextTransparency = 0 }, Enum.EasingStyle.Sine).Completed:Wait()
			tween(tap, 0.8, { TextTransparency = 0.6 }, Enum.EasingStyle.Sine).Completed:Wait()
		end
	end)

	local opened = false
	local function open()
		if opened then
			return
		end
		opened = true
		coverBtn:Destroy()
		stopTrim()
		sound("open", 0.5)
		-- the cover swings open from the spine: it slides right to the book's right half, then folds over to
		-- the left, darkening as it turns edge-on; the inside of the cover (a starry lining) comes down on the left
		tween(cover, 0.3, { Position = UDim2.new(0.5, 0, 0.5, 0) }, Enum.EasingStyle.Quint).Completed:Wait()
		pages.Visible = true
		leftPage.Visible = false
		local shadeF = new("Frame", { BackgroundColor3 = Color3.fromRGB(4, 5, 14), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 14, Parent = cover }, { corner(18) })
		BookFx.pageSound()
		tween(shadeF, 0.26, { BackgroundTransparency = 0.3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(cover, 0.26, { Size = UDim2.new(0, 0, 1, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
		coverIn.Visible = false
		BookFx.sparkles(stage, BOOK_W * 0.5, BOOK_H * 0.5, 14, 10, 200)
		cover.AnchorPoint = Vector2.new(1, 0.5)
		cover.Position = UDim2.new(0.5, 0, 0.5, 0)
		cover.BackgroundColor3 = LEATHER_DK
		cover.UIGradient.Enabled = false
		local rng = Random.new(3)
		for _ = 1, 34 do
			local st = rng:NextInteger(2, 5)
			new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.3, BorderSizePixel = 0, Rotation = 45, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -rng:NextInteger(30, BOOK_W // 2 - 30), 0, rng:NextInteger(40, BOOK_H - 40)), Size = UDim2.fromOffset(st, st), ZIndex = 12, Parent = cover })
		end
		tween(shadeF, 0.3, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
		tween(cover, 0.3, { Size = UDim2.new(0.5, 0, 1, 0) }, Enum.EasingStyle.Quint).Completed:Wait()
		BookFx.sound("land", 0.2, 1.35)
		leftPage.Visible = true
		-- the lining lifts away, showing the hero page
		for _, c in cover:GetChildren() do
			if c:IsA("Frame") then
				c.Visible = false
			elseif c:IsA("UIStroke") then
				tween(c, 0.2, { Transparency = 1 })
			end
		end
		tween(cover, 0.35, { BackgroundTransparency = 1 }, Enum.EasingStyle.Sine).Completed:Wait()
		cover:Destroy()
		-- the open book: gold motes drift up around it, and its trim shimmers now and then
		local stopMotes = BookFx.motes(stage, 15, 0.12)
		local stopShimmer = BookFx.shimmer(pages:FindFirstChildOfClass("UIStroke"), 4)
		stage.Destroying:Connect(function()
			stopMotes()
			stopShimmer()
		end)
	end
	coverBtn.Activated:Connect(open)
	if first then
		task.delay(1.6, open) -- after the tutorial, don't make them click twice
	end

	closeTitle = function()
		BookFx.sound("foliage", 0.3, 1.1)
		BookFx.sparkles(stage, BOOK_W * 0.5, BOOK_H * 0.5, 14, 12, 320)
		tween(stage, 0.45, { Position = UDim2.fromScale(0.5, 1.6), Rotation = 6 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		tween(shade, 0.6, { BackgroundTransparency = 1 })
		tween(blur, 0.6, { Size = 0 })
		task.wait(0.6)
		blur:Destroy()
		root:Destroy()
		hideHud(false)
		controls(true)
		titleOpen = false
	end
end

-- ------------------------------------------------------------------------------------------- flow
local running = false
local function onState()
	local state = player:GetAttribute("Onboard")
	if running or not state then
		return
	end
	running = true
	if not player.Character then
		player.CharacterAdded:Wait()
	end
	task.wait(1) -- let the world settle in
	if state == "prologue" then
		playPrologue()
		playTutorial()
		for _ = 1, 30 do
			if player:GetAttribute("Onboard") == "title" then
				break
			end
			task.wait(0.1)
		end
		openTitle(true)
	elseif state == "title" then
		openTitle(false)
	end
	running = false
end

player:GetAttributeChangedSignal("Onboard"):Connect(function()
	if not running and player:GetAttribute("Onboard") == "title" and not titleOpen then
		task.spawn(onState)
	end
end)
player:GetAttributeChangedSignal("Onboard"):Connect(function()
	if player:GetAttribute("Onboard") == "prologue" then
		task.spawn(onState)
	end
end)
task.spawn(onState)
