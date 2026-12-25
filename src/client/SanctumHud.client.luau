-- SanctumHud (client): what a Moonwell Sanctum run looks like from the inside (server SanctumRun).
--
-- * The run panel (top middle, only while this player is in a run): room name, the run clock, the current goal,
--   spirit butterflies found and deaths. When the run is complete it turns into the grade card (S+ to C, with the
--   speed / skill / exploration breakdown, SkyBlock style).
-- * Hollowmasks: their shroud of smoke thins and a pale moon rim appears while moonlight touches them (the
--   Moonlantern or a lit gallery lantern), so you can see when a blade will bite. A blow that lands in the dark
--   shows "Shrouded" over the Hollowmask instead of damage.
-- * Gallery lanterns: lit by the Moonlantern's holder, each flame swells up from nothing (SanctumArt's art).
-- * Spirit butterflies flutter and drift where they hide.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local UI = require(script.Parent:WaitForChild("UI"))
local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
local Remotes = ReplicatedStorage.Nimbara:WaitForChild("Remotes")

local player = Players.LocalPlayer
local new = UI.new
local MOON = Color3.fromRGB(196, 222, 255)
local LIGHT, SCONCE_LIGHT = 18, 16

---------------------------------------------------------------------------------------------------
-- the run panel
local gui = new("ScreenGui", { Name = "SanctumHud", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 5, Enabled = false, Parent = player:WaitForChild("PlayerGui") })
local panel = new("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.fromOffset(420, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = UI.Colors.panel,
	BackgroundTransparency = 0.18,
	Parent = gui,
}, { UI.corner(12), UI.stroke(0.75, MOON), UI.pad(10), UI.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Center) })

local function label(name: string, size: number, color: Color3, bold: boolean?, order: number): TextLabel
	return new("TextLabel", {
		Name = name,
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, size + 4),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		FontFace = if bold then UI.Bold else UI.Font,
		TextSize = size,
		TextColor3 = color,
		Text = "",
		Parent = panel,
	})
end
local title = label("Title", 20, MOON, true, 1)
local clock = label("Clock", 16, UI.Colors.text, false, 2)
local goal = label("Goal", 15, UI.Colors.sub, false, 3)
local grade = label("Grade", 54, UI.Colors.gold, true, 4)
local breakdown = label("Breakdown", 15, UI.Colors.text, false, 5)
grade.Visible = false
breakdown.Visible = false

local GRADE_COLORS = { ["S+"] = Color3.fromRGB(255, 226, 150), S = Color3.fromRGB(255, 206, 92), A = Color3.fromRGB(170, 220, 255), B = Color3.fromRGB(160, 230, 170), C = Color3.fromRGB(200, 200, 210) }

local function sanctum(): Instance?
	return workspace:FindFirstChild("Sanctum")
end

local shownResult: string? = nil
local function refresh()
	local s = sanctum()
	local inRun = player:GetAttribute("SanctumRun") == true and s ~= nil and s:GetAttribute("RunActive") == true
	gui.Enabled = inRun
	if not inRun then
		shownResult = nil
		return
	end
	local start = s:GetAttribute("RunStart") or workspace:GetServerTimeNow()
	local result = s:GetAttribute("RunResult")
	local elapsed = workspace:GetServerTimeNow() - start
	local parts = if result then string.split(result, "|") else nil
	if parts then
		elapsed = tonumber(parts[6]) or elapsed
	end
	title.Text = "Moonwell Sanctum  ·  " .. (s:GetAttribute("RunRoom") or "")
	clock.Text = string.format("%d:%02d   ·   Butterflies %d/5   ·   Deaths %d", math.floor(elapsed / 60), math.floor(elapsed % 60), s:GetAttribute("RunButterflies") or 0, s:GetAttribute("RunDeaths") or 0)
	goal.Text = s:GetAttribute("RunGoal") or ""
	if parts and shownResult ~= result then
		shownResult = result
		grade.Visible = true
		breakdown.Visible = true
		grade.Text = parts[1]
		grade.TextColor3 = GRADE_COLORS[parts[1]] or UI.Colors.gold
		breakdown.Text = string.format("Score %s   ·   Speed %s   ·   Skill %s   ·   Exploration %s", parts[2], parts[3], parts[4], parts[5])
		grade.TextTransparency = 1
		grade.TextSize = 90
		TweenService:Create(grade, TweenInfo.new(0.7, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextTransparency = 0, TextSize = 54 }):Play()
	elseif not parts then
		grade.Visible = false
		breakdown.Visible = false
	end
end

---------------------------------------------------------------------------------------------------
-- moonlight: where is it right now (the carried or resting Moonlantern, and lit gallery lanterns)
local function lights(): { { Vector3 | number } }
	local out = {}
	for _, m in CollectionService:GetTagged("Moonlantern") do
		if m:IsA("Model") and m.PrimaryPart and m:IsDescendantOf(workspace) then
			table.insert(out, { m.PrimaryPart.Position, m:GetAttribute("Radius") or LIGHT })
		end
	end
	local s = sanctum()
	local props = s and s:FindFirstChild("Props")
	if props then
		for _, c in props:GetChildren() do
			if c:IsA("BasePart") and c:GetAttribute("Lit") then
				table.insert(out, { c.Position, SCONCE_LIGHT })
			end
		end
	end
	return out
end

local function isLit(pos: Vector3, list): boolean
	for _, l in list do
		if ((l[1] :: Vector3) - pos).Magnitude <= (l[2] :: number) then
			return true
		end
	end
	return false
end

-- Hollowmasks: shroud thick in the dark, a moon rim in the light
local function gloomlings(list)
	for _, m in CollectionService:GetTagged("Monster") do
		if m.Name == "Hollowmask" and m:IsA("Model") and m.PrimaryPart then
			local on = isLit(m.PrimaryPart.Position, list)
			if m:GetAttribute("ClientLit") ~= on then
				m:SetAttribute("ClientLit", on)
				local shroud = m.PrimaryPart:FindFirstChild("Shroud") :: ParticleEmitter?
				if shroud then
					shroud.Rate = if on then 2 else 18
				end
				local rim = m:FindFirstChild("MoonRim") :: Highlight?
				if on and not rim then
					rim = Instance.new("Highlight")
					rim.Name = "MoonRim"
					rim.FillTransparency = 1
					rim.OutlineColor = MOON
					rim.OutlineTransparency = 1
					rim.DepthMode = Enum.HighlightDepthMode.Occluded
					rim.Parent = m
				end
				if rim then
					TweenService:Create(rim, TweenInfo.new(0.35, Enum.EasingStyle.Sine), { OutlineTransparency = if on then 0.25 else 1 }):Play()
				end
			end
		end
	end
end

-- gallery lanterns: SanctumArt's art follows the server's Sconce_i (lit or dark)
local galleryArt: { Model } = {}
local function galleryLanterns()
	local s = sanctum()
	local props = s and s:FindFirstChild("Props")
	local art = workspace:FindFirstChild("SanctumArt")
	if not (props and art) then
		table.clear(galleryArt)
		return
	end
	if #galleryArt == 0 then
		-- the art names its gallery lanterns in layout order (attribute GalleryIndex)
		for _, m in art:GetChildren() do
			local i = m:GetAttribute("GalleryIndex")
			if i then
				galleryArt[i] = m
			end
		end
	end
	for i, m in galleryArt do
		local sconce = props:FindFirstChild("Sconce_" .. i)
		local on = sconce ~= nil and sconce:GetAttribute("Lit") == true
		if m.Parent and m:GetAttribute("On") ~= on then
			m:SetAttribute("On", on)
			local flame = m:FindFirstChild("Flame") :: BasePart?
			local light = flame and flame:FindFirstChildOfClass("PointLight")
			if flame and light then
				if on then
					local size = flame.Size
					flame.Size = size * 0.2
					flame.Transparency = 0
					light.Enabled = true -- MoonveilGlow breathes its brightness
					TweenService:Create(flame, TweenInfo.new(0.8, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = size }):Play()
				else
					flame.Transparency = 1
					light.Enabled = false
				end
			end
		elseif not m.Parent then
			table.clear(galleryArt)
			break
		end
	end
end

---------------------------------------------------------------------------------------------------
-- spirit butterflies: wings beat, the body bobs and turns slowly
local flutter: { [Model]: { base: { [BasePart]: CFrame }, seed: number } } = {}
local function addButterfly(m: Instance)
	if not m:IsA("Model") then
		return
	end
	local base = {}
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") then
			base[p] = p.CFrame
		end
	end
	flutter[m] = { base = base, seed = math.random() * 10 }
end
CollectionService:GetInstanceAddedSignal("SpiritButterfly"):Connect(addButterfly)
CollectionService:GetInstanceRemovedSignal("SpiritButterfly"):Connect(function(m)
	flutter[m] = nil
end)
for _, m in CollectionService:GetTagged("SpiritButterfly") do
	addButterfly(m)
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for m, f in flutter do
		if not m.Parent then
			continue
		end
		local body = m.PrimaryPart
		if not body or not f.base[body] then
			continue
		end
		local s = t + f.seed
		local centre = f.base[body] * CFrame.new(math.sin(s * 0.7) * 0.6, math.sin(s * 1.3) * 0.35, math.cos(s * 0.5) * 0.6) * CFrame.Angles(0, math.sin(s * 0.4) * 0.8, 0)
		body.CFrame = centre
		local flap = math.sin(s * 14) * math.rad(55) + math.rad(15)
		for p, cf in f.base do
			if p ~= body then
				local side = if p.Name == "WingL" then -1 else 1
				local off = f.base[body]:ToObjectSpace(cf)
				p.CFrame = centre * CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, flap * side) * CFrame.new(off.Position.X, 0, 0)
			end
		end
	end
end)

---------------------------------------------------------------------------------------------------
-- a blow that lands in the dark
local lastShroud = 0
Remotes:WaitForChild("Combat").OnClientEvent:Connect(function(kind, pos, model, who, why)
	if kind ~= "guard" or who ~= player or typeof(pos) ~= "Vector3" then
		return
	end
	if os.clock() - lastShroud < 0.6 then
		return
	end
	lastShroud = os.clock()
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = pos
	anchor.Parent = workspace
	local bb = new("BillboardGui", { Size = UDim2.fromOffset(260, 50), AlwaysOnTop = true, StudsOffset = Vector3.new(0, 1, 0), Parent = anchor })
	local text = new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		FontFace = UI.Bold,
		TextSize = 20,
		TextColor3 = Color3.fromRGB(190, 190, 220),
		TextStrokeTransparency = 0.4,
		Text = if why == "dark" then "Shrouded: bring it into the moonlight" elseif why == "deep" then "Under the water: strike when it lands" elseif why == "mirror" then "Its mirror turns your blade: strike from behind, or burn it in the beam" elseif why == "inside" then "It hides in the statue: turn the statue to throw it out" elseif why == "petal" then "The Petal Shield turns your blade: strike from behind, or when its guard drops" elseif why == "ward" then "The Bloom Ward holds: ring the four bells!" else "Guarded",
		Parent = bb,
	})
	TweenService:Create(bb, TweenInfo.new(1.1, Enum.EasingStyle.Sine), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(text, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.2, function()
		anchor:Destroy()
	end)
end)

---------------------------------------------------------------------------------------------------
-- the sanctum grade: below, the scene is lit by its own glow. A dark blue ambient, bloom kept for the focal lights
-- (the beam, seals, the moon; LightMeter budgets it so decor lines don't wash the picture out), a saturation lift, a thin haze. Moonveil's sky loop rewrites Lighting from the server
-- every half second, so this is reapplied each frame while inside, and the sky's own look is written back on leaving.
local Lighting = game:GetService("Lighting")
local inSanctum = false
local function fx(class: string, name: string): any
	local e = Lighting:FindFirstChild(name)
	if not (e and e:IsA(class)) then
		e = Lighting:FindFirstChildOfClass(class)
	end
	if not e then
		e = Instance.new(class)
		e.Name = name
		e.Parent = Lighting
	end
	return e
end
local function grade()
	-- rev 2026-12-24b (user: "the dungeon is too bright"): about half the ambient and brightness, lower exposure, a
	-- weaker and later bloom; the lantern, braziers and attacks keep their light and read stronger against it
	Lighting.Ambient = Color3.fromRGB(18, 20, 44)
	Lighting.OutdoorAmbient = Color3.fromRGB(16, 18, 40)
	Lighting.Brightness = 0.32
	Lighting.ClockTime = 0
	Lighting.EnvironmentDiffuseScale = 0.12
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.ExposureCompensation = -0.5
	Lighting.ColorShift_Top = Color3.fromRGB(150, 180, 255)
	Lighting.ColorShift_Bottom = Color3.fromRGB(20, 24, 60)
	local bloom = fx("BloomEffect", "MoonveilSkyBloomEffect")
	bloom.Intensity, bloom.Size, bloom.Threshold = 0.42, 20, 1.05
	local cc = fx("ColorCorrectionEffect", "NimbaraGrade")
	cc.Brightness, cc.Contrast, cc.Saturation, cc.TintColor = -0.05, 0.18, 0.12, Color3.fromRGB(214, 220, 255)
	-- Nocturne's Eclipse (NocturneFx eases EclipseK): the room sinks toward black and violet, so the pools of
	-- moonlight and the brazier fire are what you see
	local ek = player:GetAttribute("EclipseK")
	if type(ek) == "number" and ek > 0.001 then
		Lighting.Ambient = Lighting.Ambient:Lerp(Color3.fromRGB(8, 6, 20), ek)
		Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(Color3.fromRGB(6, 4, 16), ek)
		Lighting.Brightness = 0.32 * (1 - 0.8 * ek)
		cc.Brightness = -0.05 - 0.08 * ek
		cc.Saturation = 0.14 - 0.25 * ek
		cc.TintColor = cc.TintColor:Lerp(Color3.fromRGB(170, 150, 230), ek)
	end
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		atm.Density, atm.Offset, atm.Color, atm.Decay, atm.Glare, atm.Haze = 0.3, 0, Color3.fromRGB(42, 52, 96), Color3.fromRGB(20, 22, 50), 0, 1.2
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = 0
	end
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof then
		dof.FarIntensity, dof.FocusDistance, dof.InFocusRadius, dof.NearIntensity = 0.18, 50, 70, 0
	end
end
RunService.RenderStepped:Connect(function()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local now = root ~= nil and L.inside(root.Position, 20)
	if now then
		grade()
	elseif inSanctum then
		-- back up on the island: hand Lighting back to Moonveil's sky
		local ok, Sky = pcall(require, ReplicatedStorage.Nimbara:FindFirstChild("MoonveilSky"))
		if ok and Sky and workspace:GetAttribute("MoonveilSky") then
			Sky.write(Sky.phase(workspace:GetServerTimeNow()), true)
		end
	end
	if now ~= inSanctum then
		player:SetAttribute("SkyOverride", if now then "sanctum" else nil) -- SkySync stands aside while the grade rules
	end
	inSanctum = now
end)
-- the server's island sky loop (MoonveilSky.run) replicates its Lighting every half second; down here that flashed
-- the room back to island daylight for a frame twice a second (LightMeter caught it: 1.48 / 0.32 alternating).
-- Re-grade the moment anything else writes Lighting while we are below.
local regrading = false
local function hold()
	if inSanctum and not regrading then
		regrading = true
		grade()
		regrading = false
	end
end
for _, prop in { "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation", "ClockTime", "EnvironmentDiffuseScale" } do
	Lighting:GetPropertyChangedSignal(prop):Connect(hold)
end

---------------------------------------------------------------------------------------------------
task.spawn(function()
	while true do
		refresh()
		local near = false
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and L.inside(root.Position, 60) then
			near = true
		end
		if near then
			local list = lights()
			gloomlings(list)
			galleryLanterns()
		end
		task.wait(0.15)
	end
end)

---------------------------------------------------------------------------------------------------
-- the Moonlantern's "Take" prompt rides on the lantern, so once you carry it the prompt followed you round with
-- its E still showing. Hide it locally for the holder only; teammates still see it and can take the light.
local myId = Players.LocalPlayer.UserId
RunService.Heartbeat:Connect(function()
	for _, m in CollectionService:GetTagged("Moonlantern") do
		local orb = m:IsA("Model") and m.PrimaryPart
		local pr = orb and orb:FindFirstChild("LanternPrompt") :: ProximityPrompt?
		if pr then
			local mine = m:GetAttribute("Holder") == myId
			if pr.Enabled == mine then
				pr.Enabled = not mine
			end
		end
	end
end)
