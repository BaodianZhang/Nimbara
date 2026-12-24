-- Sky Plaza hub: the shared space every player passes through. The Skywell fountain at its heart,
-- a daily market, a daily gift chest with a login streak, the Cloudhop Climb parkour course, the
-- Starfall event, a notice board with the server's top islanders, and the day/night sky.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local Outfit = require(ReplicatedStorage.Nimbara.Outfit)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Combat = require(script.Parent.Combat)
local Crafting = require(script.Parent.Crafting)
local Stalls = require(script.Parent.Stalls)
local CollectionService = game:GetService("CollectionService")

local Hub = {}
local Remotes
local H = Config.Hub
local CENTER = Vector3.new(0, Config.IslandTopY, 0)
local part, blob, limb, shade = Models.part, Models.blob, Models.limb, Models.shade
local rng = Random.new()
local folder: Folder
local board: { [string]: TextLabel } = {}

local function groundAt(x: number, z: number): Vector3
	return IslandService.groundAt(CENTER + Vector3.new(x, 0, z))
end
local function model(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	return m
end
local function surfaceText(p: BasePart, face: Enum.NormalId, props)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.2
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, -24, 1, -16)
	t.Position = UDim2.fromOffset(12, 8)
	t.Font = Enum.Font.Fantasy
	t.TextColor3 = Color3.fromRGB(255, 236, 190)
	t.TextScaled = true
	for k, v in props do
		t[k] = v
	end
	t.Parent = sg
	return t
end

---------------------------------------------------------------------------------------------------
-- Scenery
local STONE = Color3.fromRGB(206, 200, 190)
local DARK_STONE = Color3.fromRGB(128, 124, 120)
local WATER = Color3.fromRGB(96, 178, 228)
local GLOW = Color3.fromRGB(140, 225, 255)

-- The Skywell: a tiered stone fountain with a hovering crystal that lights the plaza at night.
-- the fountain's stone is a warm, mid-tone marble: pure white blew out in the midday sun
local MARBLE, MARBLE_SHADE = Color3.fromRGB(196, 186, 170), Color3.fromRGB(176, 166, 152)
local function buildSkywell(base: Vector3)
	local m = model("Skywell")
	local up = Vector3.yAxis
	-- stepped plinth and a rounded rim of worn stones
	limb(m, base - up * 0.6, base + up * 0.5, 8.4, { Material = Enum.Material.Slate, Color = DARK_STONE })
	limb(m, base + up * 0.4, base + up * 1.3, 7.4, { Material = Enum.Material.Slate, Color = STONE })
	for k = 0, 27 do
		local a = k / 28 * math.pi * 2
		blob(m, CFrame.new(base + Vector3.new(math.cos(a) * 7.1, 1.65, math.sin(a) * 7.1)) * CFrame.Angles(0, -a, 0), Vector3.new(1.3, 1.0, 1.9), { Material = Enum.Material.Slate, Color = shade(STONE, rng, 0.05) })
	end
	local water = limb(m, base + up * 1.2, base + up * 1.55, 6.7, { Material = Enum.Material.Glass, Color = WATER, Transparency = 0.25, Reflectance = 0.1 })
	water.CanCollide = false
	-- fluted column with a bowl on top
	limb(m, base + up * 1.3, base + up * 5.6, 1.05, { Material = Enum.Material.Marble, Color = MARBLE })
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		limb(m, base + Vector3.new(math.cos(a) * 1.0, 1.4, math.sin(a) * 1.0), base + Vector3.new(math.cos(a) * 1.0, 5.4, math.sin(a) * 1.0), 0.22, { Material = Enum.Material.Marble, Color = MARBLE_SHADE })
	end
	limb(m, base + up * 5.5, base + up * 6.1, 2.4, { Material = Enum.Material.Marble, Color = MARBLE })
	local bowlWater = limb(m, base + up * 6.05, base + up * 6.2, 2.1, { Material = Enum.Material.Glass, Color = WATER, Transparency = 0.25 })
	bowlWater.CanCollide = false
	-- the crystal: a glowing core in a glass shell, hovering above the bowl
	local crystal = blob(m, CFrame.new(base + up * 10), Vector3.new(2.2, 4.6, 2.2), { Name = "Crystal", Material = Enum.Material.Neon, Color = GLOW:Lerp(Color3.fromRGB(60, 110, 150), 0.45), Transparency = 0.2, CanCollide = false })
	crystal:SetAttribute("Hover", true)
	local shell = blob(m, CFrame.new(base + up * 10), Vector3.new(3, 5.6, 3), { Material = Enum.Material.Glass, Color = Color3.fromRGB(200, 240, 255), Transparency = 0.55, CanCollide = false })
	shell:SetAttribute("Hover", true)
	local light = Instance.new("PointLight")
	light.Color = GLOW
	light.Range = 20
	light.Brightness = 0.5
	light.Parent = crystal
	-- dim by day, a proper beacon at night (Ambience drives NightLight-tagged lights)
	light:SetAttribute("Day", 0.35)
	light:SetAttribute("Night", 1.6)
	game:GetService("CollectionService"):AddTag(light, "NightLight")
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(GLOW)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	motes.Lifetime = NumberRange.new(2, 3.5)
	motes.Rate = 6
	motes.Speed = NumberRange.new(1, 2.5)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Parent = crystal
	-- water arcing from the bowl and spray on the pool
	local spout = part(m, { Size = Vector3.one * 0.4, CFrame = CFrame.new(base + up * 6.3), Transparency = 1, CanCollide = false, CanQuery = false })
	local jets = Instance.new("ParticleEmitter")
	jets.Texture = "rbxasset://textures/particles/smoke_main.dds"
	jets.Color = ColorSequence.new(Color3.fromRGB(200, 236, 255))
	jets.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	jets.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.9) })
	jets.Lifetime = NumberRange.new(0.9, 1.2)
	jets.Rate = 70
	jets.Speed = NumberRange.new(9, 11)
	jets.SpreadAngle = Vector2.new(28, 28)
	jets.Acceleration = Vector3.new(0, -26, 0)
	jets.Parent = spout
	m.Parent = folder
end

-- Cobbled square around the fountain and paths out to each attraction, painted into the terrain
-- so the lawn's grass gives way to stone instead of poking through it.
local function buildPaving(targets: { Vector3 })
	local Terrain = workspace.Terrain
	local onlyTerrain = RaycastParams.new()
	onlyTerrain.FilterType = Enum.RaycastFilterType.Include
	onlyTerrain.FilterDescendantsInstances = { Terrain }
	local function groundAt(x: number, z: number): Vector3
		local res = workspace:Raycast(CENTER + Vector3.new(x, 60, z), Vector3.new(0, -120, 0), onlyTerrain)
		return res and res.Position or CENTER + Vector3.new(x, 0, z)
	end
	local c = groundAt(16, 0) - Vector3.new(16, 0, 0)
	Terrain:FillCylinder(CFrame.new(c - Vector3.new(0, 0.8, 0)), 1.6, 15, Enum.Material.Cobblestone)
	for _, t in targets do
		local flatT = Vector3.new(t.X, 0, t.Z)
		local dir = flatT.Unit
		-- lay the path as short slabs so it follows the lawn's gentle slopes
		local dist = flatT.Magnitude
		local d = 13
		while d < dist do
			local step = math.min(4, dist - d)
			local mid = dir * (d + step / 2)
			local g = groundAt(mid.X, mid.Z)
			Terrain:FillBlock(CFrame.lookAt(g - Vector3.new(0, 0.8, 0), g - Vector3.new(0, 0.8, 0) + dir), Vector3.new(4.5, 1.6, step + 0.6), Enum.Material.Cobblestone)
			d += step
		end
		Terrain:FillCylinder(CFrame.new(groundAt(t.X, t.Z) - Vector3.new(0, 0.8, 0)), 1.6, 4, Enum.Material.Cobblestone)
	end
end

-- Market stall reusing the island stall, signed for the plaza.
local function buildMarket(cf: CFrame)
	local m = Models.stall(folder, cf)
	m.Name = "DailyMarket"
	local sign = m:FindFirstChild("Sign", true)
	local label = sign and sign:FindFirstChildWhichIsA("SurfaceGui") and sign:FindFirstChildWhichIsA("SurfaceGui"):FindFirstChildWhichIsA("TextLabel")
	if label then
		label.Text = "DAILY DEALS"
	end
	local p = IslandService.prompt(m.PrimaryPart, "Browse", "Daily Market", 0, "HubMarket")
	p.MaxActivationDistance = 12
end

-- The gift chest: banded oak with a domed lid and a glowing clasp, on a stone pedestal.
local function buildGift(cf: CFrame)
	local m = model("GiftChest")
	local wood = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 98, 58) }
	local band = { Material = Enum.Material.Metal, Color = Color3.fromRGB(196, 158, 74) }
	limb(m, (cf * CFrame.new(0, 0, 0)).Position, (cf * CFrame.new(0, 0.7, 0)).Position, 2.6, { Material = Enum.Material.Slate, Color = STONE })
	local body = part(m, { Size = Vector3.new(3.4, 1.8, 2.3), CFrame = cf * CFrame.new(0, 1.6, 0), Material = wood.Material, Color = wood.Color })
	limb(m, (cf * CFrame.new(-1.7, 2.5, 0)).Position, (cf * CFrame.new(1.7, 2.5, 0)).Position, 1.15, { Material = wood.Material, Color = Color3.fromRGB(162, 108, 64) })
	for _, x in { -1.25, 0, 1.25 } do
		part(m, { Size = Vector3.new(0.24, 1.86, 2.36), CFrame = cf * CFrame.new(x, 1.6, 0), Material = band.Material, Color = band.Color })
		limb(m, (cf * CFrame.new(x - 0.12, 2.5, 0)).Position, (cf * CFrame.new(x + 0.12, 2.5, 0)).Position, 1.2, band)
	end
	local clasp = blob(m, cf * CFrame.new(0, 2.25, -1.28), Vector3.new(0.6, 0.7, 0.3), { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 214, 120) })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 214, 140)
	l.Range = 10
	l.Brightness = 1
	l.Parent = clasp
	local sp = Instance.new("ParticleEmitter")
	sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sp.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150))
	sp.LightEmission = 1
	sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	sp.Lifetime = NumberRange.new(0.8, 1.4)
	sp.Rate = 6
	sp.Speed = NumberRange.new(1, 2)
	sp.SpreadAngle = Vector2.new(60, 60)
	sp.EmissionDirection = Enum.NormalId.Top
	sp.Parent = body
	m.PrimaryPart = body
	m.Parent = folder
	IslandService.prompt(body, "Open", "Daily Gift", 0, "HubGift")
end

-- Notice board: the Starfall timer on the left panel, the server's top islanders on the right.
local function buildBoard(cf: CFrame)
	local m = model("NoticeBoard")
	local post = { Material = Enum.Material.Wood, Color = Color3.fromRGB(96, 68, 48) }
	for _, x in { -5.4, 0, 5.4 } do
		limb(m, (cf * CFrame.new(x, 0, 0)).Position, (cf * CFrame.new(x, 7.6, 0)).Position, 0.3, post)
	end
	-- little shingled roof over the board
	for s = -1, 1, 2 do
		local w = part(m, { Size = Vector3.new(12.4, 0.3, 1.7), CFrame = cf * CFrame.new(0, 8.0, s * 0.7) * CFrame.Angles(math.rad(28 * s), 0, 0), Material = Enum.Material.Slate, Color = Color3.fromRGB(122, 74, 60) })
		w.CanCollide = false
	end
	local function panel(x: number, title: string, key: string)
		local p = part(m, { Size = Vector3.new(5, 4.6, 0.3), CFrame = cf * CFrame.new(x, 4.7, 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 106, 68) })
		surfaceText(p, Enum.NormalId.Front, { Text = title, Size = UDim2.new(1, -24, 0.22, 0), TextColor3 = Color3.fromRGB(255, 226, 150) })
		board[key] = surfaceText(p, Enum.NormalId.Front, { Text = "", Size = UDim2.new(1, -28, 0.72, 0), Position = UDim2.new(0, 14, 0.25, 0), Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(250, 244, 230), TextYAlignment = Enum.TextYAlignment.Top })
	end
	panel(-2.7, "STARFALL", "Starfall")
	panel(2.7, "TOP ISLANDERS", "Top")
	m.Parent = folder
end

-- The Wardrobe: an open-fronted tailor's pavilion with a long mirror, a rack of cloth, two dressed
-- mannequins and a counter. Its prompt opens the Wardrobe menu; the till beside it opens the Store.
local function mannequin(parent: Instance, cf: CFrame, look)
	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not ok or not rig then
		return
	end
	rig.Name = "Mannequin"
	local anim = rig:FindFirstChild("Animate")
	if anim then
		anim:Destroy()
	end
	local hum = rig:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	rig:PivotTo(cf)
	for _, d in rig:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	Outfit.apply(rig, look, { premium = true, patron = true })
	-- player-sized (see Config.PlayerScale), feet kept on the stand
	local sc = Config.PlayerScale
	rig:ScaleTo(sc)
	rig:PivotTo(cf * CFrame.new(0, -(1 - sc) * 2.95, 0))
	rig.Parent = parent
	-- a stand under its feet
	limb(parent, (cf * CFrame.new(0, -3.05, 0)).Position, (cf * CFrame.new(0, -2.85, 0)).Position, 1.3, { Material = Enum.Material.Wood, Color = Color3.fromRGB(92, 64, 44) })
end

local function buildWardrobe(cf: CFrame)
	local m = model("Wardrobe")
	local wood = { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 76, 50) }
	local canvas = { Material = Enum.Material.Fabric, Color = Color3.fromRGB(176, 64, 72) }
	local cream = { Material = Enum.Material.Fabric, Color = Color3.fromRGB(236, 226, 204) }
	-- stone floor and the four posts
	limb(m, (cf * CFrame.new(0, -0.3, -1)).Position, (cf * CFrame.new(0, 0.25, -1)).Position, 8.5, { Material = Enum.Material.Slate, Color = STONE })
	for _, p in { Vector3.new(-6.5, 0, -5), Vector3.new(6.5, 0, -5), Vector3.new(-6.5, 0, 4), Vector3.new(6.5, 0, 4) } do
		limb(m, (cf * CFrame.new(p)).Position, (cf * CFrame.new(p + Vector3.new(0, 8.4, 0))).Position, 0.35, wood)
	end
	-- striped canvas roof in two sloping halves
	for i = 0, 7 do
		local x = -6.3 + i * 1.8
		for s = -1, 1, 2 do
			local c = part(m, { Size = Vector3.new(1.8, 0.2, 5.6), CFrame = cf * CFrame.new(x, 9.3, -0.5 + s * 2.6) * CFrame.Angles(math.rad(20 * s), 0, 0), Material = Enum.Material.Fabric, Color = if i % 2 == 0 then canvas.Color else cream.Color })
			c.CanCollide = false
		end
	end
	-- scalloped valance along the front edge
	for i = 0, 13 do
		blob(m, cf * CFrame.new(-6.5 + i, 8.15, -5.7), Vector3.new(1, 0.7, 0.2), { Material = Enum.Material.Fabric, Color = if i % 2 == 0 then canvas.Color else cream.Color, CanCollide = false })
	end
	-- back wall with the long mirror
	part(m, { Size = Vector3.new(13, 8, 0.4), CFrame = cf * CFrame.new(0, 4.2, 4.2), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 110, 76) })
	part(m, { Size = Vector3.new(3.6, 6.2, 0.3), CFrame = cf * CFrame.new(0, 3.9, 3.9), Material = Enum.Material.Wood, Color = Color3.fromRGB(196, 160, 92) })
	part(m, { Size = Vector3.new(3.1, 5.7, 0.2), CFrame = cf * CFrame.new(0, 3.9, 3.78), Material = Enum.Material.Glass, Color = Color3.fromRGB(210, 226, 236), Reflectance = 0.55 })
	-- rack of cloth on the left
	limb(m, (cf * CFrame.new(-5.6, 0.2, 1)).Position, (cf * CFrame.new(-5.6, 5.4, 1)).Position, 0.15, wood)
	limb(m, (cf * CFrame.new(-2.4, 0.2, 1)).Position, (cf * CFrame.new(-2.4, 5.4, 1)).Position, 0.15, wood)
	limb(m, (cf * CFrame.new(-5.7, 5.3, 1)).Position, (cf * CFrame.new(-2.3, 5.3, 1)).Position, 0.1, { Material = Enum.Material.Metal, Color = Color3.fromRGB(180, 170, 150) })
	for i, entry in Outfit.Cloth do
		if i > 9 then
			break
		end
		local x = -5.3 + (i - 1) * 0.36
		part(m, { Size = Vector3.new(0.12, 2.6, 1.3), CFrame = cf * CFrame.new(x, 3.95, 1) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-4, 4))), Material = Enum.Material.Fabric, Color = entry.c, CanCollide = false })
	end
	-- folded stacks and the counter with its till on the right
	part(m, { Size = Vector3.new(3.2, 3, 1.6), CFrame = cf * CFrame.new(4.4, 1.7, 1.4), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(132, 92, 60) })
	for i = 0, 2 do
		local e = Outfit.Cloth[2 + i * 3]
		part(m, { Size = Vector3.new(0.9, 0.3, 0.8), CFrame = cf * CFrame.new(3.4 + i * 1, 3.35, 1.4), Material = Enum.Material.Fabric, Color = e.c })
		part(m, { Size = Vector3.new(0.86, 0.26, 0.76), CFrame = cf * CFrame.new(3.4 + i * 1, 3.63, 1.4), Material = Enum.Material.Fabric, Color = Outfit.Cloth[3 + i * 3].c })
	end
	local till = part(m, { Name = "Till", Size = Vector3.new(1, 0.7, 0.8), CFrame = cf * CFrame.new(5.5, 3.55, 1.4), Material = Enum.Material.Metal, Color = Color3.fromRGB(200, 168, 96) })
	-- two mannequins showing off outfits
	local front = cf * CFrame.new(0, 3.3, -2.5)
	mannequin(m, front * CFrame.new(3.6, 0, 0), { skin = 2, face = "Happy", hair = "Side", hairColor = 5, top = "Hoodie", topColor = 4, pants = "Trousers", pantsColor = 10 })
	mannequin(m, front * CFrame.new(-3.6, 0, 0), { skin = 6, face = "Cool", hair = "Long", hairColor = 1, top = "Tee", topColor = 9, pants = "Shorts", pantsColor = 13 })
	-- hanging sign
	local sign = part(m, { Size = Vector3.new(5.6, 1.3, 0.2), CFrame = cf * CFrame.new(0, 7.3, -5.8), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(96, 66, 44), CanCollide = false })
	surfaceText(sign, Enum.NormalId.Front, { Text = "WARDROBE" })
	local lamp = blob(m, cf * CFrame.new(0, 8.4, -1), Vector3.new(0.8, 0.8, 0.8), { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 214, 150), CanCollide = false })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 210, 150)
	l.Range = 16
	l.Brightness = 1.1
	l.Parent = lamp
	m.Parent = folder
	local spot = part(m, { Name = "PromptSpot", Size = Vector3.one, CFrame = cf * CFrame.new(0, 3, 1), Transparency = 1, CanCollide = false, CanQuery = false })
	local pp = IslandService.prompt(spot, "Change look", "Wardrobe", 0, "HubWardrobe")
	pp.MaxActivationDistance = 12
	local sp = IslandService.prompt(till, "Browse", "Patron Store", 0, "HubStore")
	sp.MaxActivationDistance = 10
end

---------------------------------------------------------------------------------------------------
-- The Sky Forge: an open smithy under a slate roof. A stone kiln roars, the anvil throws sparks, the
-- quench trough steams, and a rack shows off a blade from every tier. Blades are forged only here.
local function emitter(parent: Instance, props)
	local pe = Instance.new("ParticleEmitter")
	for k, v in props do
		pe[k] = v
	end
	pe.Parent = parent
	return pe
end
local function nightLight(parent: Instance, color: Color3, range: number, day: number, night: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = day
	l.Shadows = true
	l:SetAttribute("Day", day)
	l:SetAttribute("Night", night)
	CollectionService:AddTag(l, "NightLight")
	l.Parent = parent
	return l
end

local function buildForge(cf: CFrame)
	local m = model("SkyForge")
	local timber = { Material = Enum.Material.Wood, Color = Color3.fromRGB(84, 58, 40) }
	local iron = { Material = Enum.Material.Metal, Color = Color3.fromRGB(58, 60, 66) }
	-- flagstone floor, a low back wall
	limb(m, (cf * CFrame.new(0, -0.35, 0.5)).Position, (cf * CFrame.new(0, 0.2, 0.5)).Position, 10.5, { Material = Enum.Material.Slate, Color = DARK_STONE })
	for i = 0, 7 do
		local x = -8 + i * 2.3
		part(m, { Size = Vector3.new(2.3, 2.4 + (i % 3) * 0.25, 1.1), CFrame = cf * CFrame.new(x, 1.2, 7.2) * CFrame.Angles(0, math.rad(rng:NextNumber(-3, 3)), 0), Material = Enum.Material.Cobblestone, Color = shade(Color3.fromRGB(128, 120, 112), rng, 0.06) })
	end
	-- posts with knee braces, tie beams and a two-pitch slate roof with a ridge beam
	for _, p in { Vector3.new(-8, 0, -6), Vector3.new(8, 0, -6), Vector3.new(-8, 0, 6), Vector3.new(8, 0, 6) } do
		limb(m, (cf * CFrame.new(p)).Position, (cf * CFrame.new(p + Vector3.new(0, 9.2, 0))).Position, 0.42, timber)
		local inX = if p.X > 0 then -1 else 1
		limb(m, (cf * CFrame.new(p + Vector3.new(0, 7, 0))).Position, (cf * CFrame.new(p + Vector3.new(inX * 2, 9, 0))).Position, 0.18, timber)
	end
	for _, z in { -6, 6 } do
		part(m, { Size = Vector3.new(17, 0.6, 0.6), CFrame = cf * CFrame.new(0, 9.2, z), Material = timber.Material, Color = timber.Color })
	end
	for s = -1, 1, 2 do
		for row = 0, 3 do
			local slab = part(m, { Size = Vector3.new(19, 0.28, 2.4), CFrame = cf * CFrame.new(0, 11.4 - row * 0.86, s * (1.0 + row * 1.95)) * CFrame.Angles(math.rad(24 * s), 0, 0), Material = Enum.Material.Slate, Color = shade(Color3.fromRGB(70, 74, 90), rng, 0.05) })
			slab.CanCollide = false
		end
	end
	limb(m, (cf * CFrame.new(-9.6, 11.9, 0)).Position, (cf * CFrame.new(9.6, 11.9, 0)).Position, 0.34, timber)

	-- the kiln: stone courses under a dome, a glowing mouth and a brick chimney through the roof
	local fb = cf * CFrame.new(-4.6, 0, 3.4)
	for k = 0, 3 do
		limb(m, (fb * CFrame.new(0, k * 1.1, 0)).Position, (fb * CFrame.new(0, k * 1.1 + 1.15, 0)).Position, 3.1 - k * 0.22, { Material = Enum.Material.Cobblestone, Color = shade(Color3.fromRGB(122, 112, 106), rng, 0.06) })
	end
	blob(m, fb * CFrame.new(0, 4.4, 0), Vector3.new(5.4, 3.4, 5.4), { Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(112, 104, 98) })
	limb(m, (fb * CFrame.new(0.5, 5, 0.8)).Position, (fb * CFrame.new(0.5, 14.6, 0.8)).Position, 1.0, { Material = Enum.Material.Brick, Color = Color3.fromRGB(122, 80, 64) })
	limb(m, (fb * CFrame.new(0.5, 14.4, 0.8)).Position, (fb * CFrame.new(0.5, 15, 0.8)).Position, 1.25, { Material = Enum.Material.Slate, Color = DARK_STONE })
	local flue = part(m, { Size = Vector3.one, CFrame = fb * CFrame.new(0.5, 15.2, 0.8), Transparency = 1, CanCollide = false, CanQuery = false })
	emitter(flue, { Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(90, 88, 92), Color3.fromRGB(160, 160, 166)), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4) }), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }), Lifetime = NumberRange.new(3, 5), Rate = 4, Speed = NumberRange.new(2, 4), Acceleration = Vector3.new(1.5, 1, 0), SpreadAngle = Vector2.new(10, 10) })
	blob(m, fb * CFrame.new(0, 1.7, -2.45), Vector3.new(3, 2.6, 1.3), { Material = Enum.Material.Slate, Color = Color3.fromRGB(46, 40, 38) })
	local mouth = blob(m, fb * CFrame.new(0, 1.6, -2.75), Vector3.new(2.2, 1.8, 1), { Name = "Coals", Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 118, 40), CanCollide = false })
	emitter(mouth, { Texture = "rbxasset://textures/particles/fire_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 80, 30)), LightEmission = 1, Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.1) }), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }), Lifetime = NumberRange.new(0.4, 0.8), Rate = 26, Speed = NumberRange.new(1.5, 3), SpreadAngle = Vector2.new(20, 20), EmissionDirection = Enum.NormalId.Top })
	emitter(mouth, { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 190, 90)), LightEmission = 1, Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) }), Lifetime = NumberRange.new(0.8, 1.6), Rate = 5, Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(35, 35), Acceleration = Vector3.new(0, 2, 0), EmissionDirection = Enum.NormalId.Top })
	local fire = Instance.new("PointLight")
	fire.Color = Color3.fromRGB(255, 140, 60)
	fire.Range = 20
	fire.Brightness = 2.2
	fire.Shadows = true
	fire.Parent = mouth
	-- bellows on the kiln's flank
	blob(m, fb * CFrame.new(3, 1.2, -0.6) * CFrame.Angles(0, 0, math.rad(12)), Vector3.new(1.6, 0.9, 2.2), { Material = Enum.Material.Fabric, Color = Color3.fromRGB(110, 70, 46) })
	limb(m, (fb * CFrame.new(3.2, 1.3, 0.6)).Position, (fb * CFrame.new(3.6, 1.6, 1.8)).Position, 0.1, timber)

	-- the anvil on its stump, a hammer resting on the face; sparks fly off it now and then
	local an = cf * CFrame.new(2.6, 0, -0.6)
	limb(m, an.Position, (an * CFrame.new(0, 1.8, 0)).Position, 1.1, { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 78, 52) })
	part(m, { Size = Vector3.new(1.7, 0.4, 1.15), CFrame = an * CFrame.new(0, 2.0, 0), Material = iron.Material, Color = iron.Color })
	part(m, { Size = Vector3.new(0.9, 0.6, 0.7), CFrame = an * CFrame.new(0, 2.5, 0), Material = iron.Material, Color = iron.Color })
	local face = part(m, { Name = "AnvilFace", Size = Vector3.new(2.3, 0.5, 1.0), CFrame = an * CFrame.new(-0.2, 3.05, 0), Material = iron.Material, Color = Color3.fromRGB(72, 74, 82), Reflectance = 0.08 })
	blob(m, an * CFrame.new(1.25, 3.08, 0), Vector3.new(1.6, 0.42, 0.72), { Material = iron.Material, Color = iron.Color })
	blob(m, an * CFrame.new(2.0, 3.1, 0), Vector3.new(0.5, 0.26, 0.3), { Material = iron.Material, Color = iron.Color })
	limb(m, (an * CFrame.new(-0.8, 3.36, 0.1)).Position, (an * CFrame.new(0.4, 3.36, 0.7)).Position, 0.09, timber)
	part(m, { Size = Vector3.new(0.5, 0.42, 0.42), CFrame = an * CFrame.new(-0.85, 3.5, 0.08) * CFrame.Angles(0, math.rad(-27), 0), Material = iron.Material, Color = Color3.fromRGB(90, 92, 98) })
	emitter(face, { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(255, 220, 140), Color3.fromRGB(255, 120, 40)), LightEmission = 1, Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) }), Lifetime = NumberRange.new(0.3, 0.7), Rate = 3, Speed = NumberRange.new(8, 14), SpreadAngle = Vector2.new(60, 60), Acceleration = Vector3.new(0, -40, 0), EmissionDirection = Enum.NormalId.Top })

	-- quench trough, steaming
	local q = cf * CFrame.new(6.2, 0, 2)
	for _, s in { { Vector3.new(0, 0.9, -0.9), Vector3.new(3.2, 1.8, 0.25) }, { Vector3.new(0, 0.9, 0.9), Vector3.new(3.2, 1.8, 0.25) }, { Vector3.new(-1.5, 0.9, 0), Vector3.new(0.25, 1.8, 2) }, { Vector3.new(1.5, 0.9, 0), Vector3.new(0.25, 1.8, 2) } } do
		part(m, { Size = s[2], CFrame = q * CFrame.new(s[1]), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(104, 72, 48) })
	end
	local water = part(m, { Size = Vector3.new(2.8, 0.1, 1.6), CFrame = q * CFrame.new(0, 1.55, 0), Material = Enum.Material.Glass, Color = Color3.fromRGB(70, 110, 130), Transparency = 0.2, CanCollide = false })
	emitter(water, { Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(236, 240, 244)), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2) }), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) }), Lifetime = NumberRange.new(1.5, 2.5), Rate = 3, Speed = NumberRange.new(0.6, 1.4), EmissionDirection = Enum.NormalId.Top })

	-- the rack: one blade from every tier, hanging point down
	local rackCF = cf * CFrame.new(3.4, 0, 6.1)
	for _, x in { -4.8, 4.8 } do
		limb(m, (rackCF * CFrame.new(x, 0, 0)).Position, (rackCF * CFrame.new(x, 6.4, 0)).Position, 0.2, timber)
	end
	limb(m, (rackCF * CFrame.new(-5, 6.1, 0)).Position, (rackCF * CFrame.new(5, 6.1, 0)).Position, 0.16, timber)
	for i, id in { "StoneBlade", "GlimmerBlade", "ThornCleaver", "StormBlade", "Voidrend" } do
		local ok, w = pcall(Models.weapon, id)
		if ok and w then
			for _, d in w:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			w:PivotTo(rackCF * CFrame.new(-3.6 + (i - 1) * 1.8, 5.7, -0.2) * CFrame.Angles(0, math.pi, math.pi))
			w.Name = "Display_" .. id
			w.Parent = m
		end
	end
	-- sign, lantern, and the prompt at the anvil
	local sign = part(m, { Size = Vector3.new(6, 1.3, 0.2), CFrame = cf * CFrame.new(0, 7.9, -6.45), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(70, 48, 34), CanCollide = false })
	surfaceText(sign, Enum.NormalId.Front, { Text = "SKY FORGE", TextColor3 = Color3.fromRGB(255, 200, 130) })
	for _, x in { -3.3, 3.3 } do
		limb(m, (cf * CFrame.new(x, 8.55, -6.4)).Position, (cf * CFrame.new(x, 9.2, -6.4)).Position, 0.04, iron)
	end
	local lamp = blob(m, cf * CFrame.new(-6.5, 8.2, -5.4), Vector3.new(0.7, 0.9, 0.7), { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 196, 120), CanCollide = false })
	nightLight(lamp, Color3.fromRGB(255, 190, 120), 18, 0.3, 1.6)
	m.Parent = folder
	local pp = IslandService.prompt(face, "Forge", "Sky Forge", 0, "HubForge")
	pp.MaxActivationDistance = 12
	Crafting.forgeAt = cf.Position
end

-- The Practice Yard: a sanded ring fenced with logs and four straw dummies that never fight back,
-- for trying out a new blade, its art and lock-on. Hits here give no XP or loot.
local function buildYard(center: Vector3)
	local m = model("PracticeYard")
	local g = groundAt(center.X, center.Z)
	workspace.Terrain:FillCylinder(CFrame.new(g - Vector3.new(0, 0.9, 0)), 1.8, 11.5, Enum.Material.Sand)
	local toPlaza = (Vector3.new(0, g.Y, 0) - g).Unit
	local log = { Material = Enum.Material.Wood, Color = Color3.fromRGB(116, 84, 58) }
	local n = 22
	local prev
	for k = 0, n do
		local a = k / n * math.pi * 2
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local gate = dir:Dot(toPlaza) > 0.93
		local p = groundAt(center.X + dir.X * 12.5, center.Z + dir.Z * 12.5)
		if not gate then
			limb(m, p - Vector3.new(0, 0.5, 0), p + Vector3.new(0, 2.6, 0), 0.24, log)
			if prev then
				limb(m, prev + Vector3.new(0, 1.2, 0), p + Vector3.new(0, 1.2, 0), 0.13, log)
				limb(m, prev + Vector3.new(0, 2.3, 0), p + Vector3.new(0, 2.3, 0), 0.13, log)
			end
			prev = p
		else
			prev = nil
		end
	end
	-- signboard by the opening
	local sp = groundAt(center.X + toPlaza.X * 14 + toPlaza.Z * 3, center.Z + toPlaza.Z * 14 - toPlaza.X * 3)
	limb(m, sp, sp + Vector3.new(0, 5, 0), 0.2, log)
	local board = part(m, { Size = Vector3.new(5.2, 1.3, 0.2), CFrame = CFrame.lookAt(sp + Vector3.new(0, 4.3, 0), sp + Vector3.new(0, 4.3, 0) + toPlaza), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 106, 68) })
	surfaceText(board, Enum.NormalId.Front, { Text = "PRACTICE YARD" })
	m.Parent = folder
	local zone = { center = g, radius = 11 }
	Combat.Zones.Yard = zone
	local slots = {}
	for k = 1, 4 do
		local a = k / 4 * math.pi * 2 + 0.4
		local p = g + Vector3.new(math.cos(a) * 6, 0, math.sin(a) * 6)
		slots[k] = { pos = p }
	end
	task.spawn(function()
		while true do
			for _, s in slots do
				if not Combat.isAlive(s.e) then
					s.e = Combat.spawnEnemy("Dummy", s.pos, s.pos, { zone = zone })
				end
			end
			task.wait(3)
		end
	end)
end

-- A lamp post: an iron pole with a glass lantern that glows after dusk.
local function lampPost(base: Vector3)
	local m = model("LampPost")
	local iron = { Material = Enum.Material.Metal, Color = Color3.fromRGB(46, 48, 54) }
	limb(m, base - Vector3.new(0, 0.4, 0), base + Vector3.new(0, 0.5, 0), 0.45, iron)
	limb(m, base, base + Vector3.new(0, 7.2, 0), 0.14, iron)
	limb(m, base + Vector3.new(0, 7.1, 0), base + Vector3.new(0, 7.4, 0), 0.4, iron)
	local glass = part(m, { Size = Vector3.new(0.9, 1.2, 0.9), CFrame = CFrame.new(base + Vector3.new(0, 8.05, 0)), Material = Enum.Material.Glass, Color = Color3.fromRGB(255, 236, 200), Transparency = 0.45, CanCollide = false })
	local core = blob(m, CFrame.new(base + Vector3.new(0, 8.0, 0)), Vector3.new(0.45, 0.6, 0.45), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(240, 220, 180), CanCollide = false })
	core:SetAttribute("GlowColor", Color3.fromRGB(255, 200, 120))
	CollectionService:AddTag(core, "NightGlow")
	local capTop = part(m, { Size = Vector3.new(1.3, 0.25, 1.3), CFrame = CFrame.new(base + Vector3.new(0, 8.75, 0)), Material = iron.Material, Color = iron.Color })
	part(m, { Size = Vector3.new(0.7, 0.4, 0.7), CFrame = CFrame.new(base + Vector3.new(0, 9.05, 0)) * CFrame.Angles(0, math.rad(45), 0), Material = iron.Material, Color = iron.Color })
	local l = nightLight(glass, Color3.fromRGB(255, 196, 130), 22, 0, 1.7)
	l.Shadows = false
	m.Parent = folder
	return capTop
end

-- Christmas lights: a strand of coloured bulbs on a dark wire, sagging between two points. Bulbs
-- are tagged XmasBulb (with their place along the strand) so the client can make them twinkle and
-- chase; every few carries a small coloured light that glows brighter after dusk.
local XMAS = {
	Color3.fromRGB(255, 60, 60), Color3.fromRGB(60, 230, 90), Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(70, 150, 255), Color3.fromRGB(255, 110, 210), Color3.fromRGB(255, 140, 40),
}
local bulbCount = 0
local function stringLights(a: Vector3, b: Vector3, sag: number)
	local m = model("XmasLights")
	local len = (b - a).Magnitude
	local n = math.max(2, math.floor(len / 0.95))
	local function at(t: number): Vector3
		return a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
	end
	local wire = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(30, 34, 30), CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	local segs = 8
	for i = 1, segs do
		limb(m, at((i - 1) / segs), at(i / segs), 0.045, wire)
	end
	for i = 1, n - 1 do
		bulbCount += 1
		local t = i / n
		local col = XMAS[bulbCount % #XMAS + 1]
		local p = at(t) - Vector3.new(0, 0.22, 0)
		local bulb = blob(m, CFrame.new(p), Vector3.new(0.42, 0.58, 0.42), { Name = "Bulb", Material = Enum.Material.Neon, Color = col, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
		bulb:SetAttribute("Index", bulbCount)
		CollectionService:AddTag(bulb, "XmasBulb")
		if bulbCount % 6 == 0 then
			local l = nightLight(bulb, col, 7, 0.15, 0.9)
			l.Shadows = false
		end
	end
	m.Parent = folder
end

-- A park bench: two iron sides and slatted wood.
local function bench(cf: CFrame)
	local m = model("Bench")
	local iron = { Material = Enum.Material.Metal, Color = Color3.fromRGB(46, 48, 54) }
	for _, x in { -2.1, 2.1 } do
		part(m, { Size = Vector3.new(0.25, 1.6, 1.6), CFrame = cf * CFrame.new(x, 0.8, 0), Material = iron.Material, Color = iron.Color })
		part(m, { Size = Vector3.new(0.25, 1.6, 0.25), CFrame = cf * CFrame.new(x, 2.1, 0.75) * CFrame.Angles(math.rad(-12), 0, 0), Material = iron.Material, Color = iron.Color })
	end
	for k = 0, 2 do
		part(m, { Size = Vector3.new(4.8, 0.16, 0.42), CFrame = cf * CFrame.new(0, 1.62, -0.55 + k * 0.5), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 104, 66) })
	end
	for k = 0, 1 do
		part(m, { Size = Vector3.new(4.8, 0.36, 0.14), CFrame = cf * CFrame.new(0, 2.15 + k * 0.55, 0.82 + k * 0.12) * CFrame.Angles(math.rad(-12), 0, 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 104, 66) })
	end
	m.Parent = folder
	-- freshly laid paving isn't solid to raycasts straight away, so settle the bench onto the stone
	-- once it is (otherwise it sits sunk in the cobbles)
	task.delay(2, function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		local hit = workspace:Raycast(cf.Position + Vector3.new(0, 12, 0), Vector3.new(0, -30, 0), params)
		if hit and m.Parent then
			m:PivotTo(m:GetPivot() + Vector3.new(0, hit.Position.Y - cf.Position.Y, 0))
		end
	end)
end

-- Gardens: big trees out towards the rim, flower beds and bushes between the paths, never on a path
-- or an attraction.
local function buildGardens(paths: { Vector3 }, keepClear: { Vector3 })
	local grng = Random.new(77)
	local function clear(p: Vector3, room: number): boolean
		local flatP = Vector3.new(p.X, 0, p.Z)
		for _, t in paths do
			local dir = Vector3.new(t.X, 0, t.Z)
			local along = flatP:Dot(dir.Unit)
			if along > 8 and along < dir.Magnitude + 4 and (flatP - dir.Unit * along).Magnitude < room then
				return false
			end
		end
		for _, k in keepClear do
			if (flatP - Vector3.new(k.X, 0, k.Z)).Magnitude < room + 10 then
				return false
			end
		end
		return flatP.Magnitude > 16 and flatP.Magnitude < H.Radius - 6
	end
	local placed = {}
	local function spaced(p: Vector3, d: number): boolean
		for _, q in placed do
			if (q - p).Magnitude < d then
				return false
			end
		end
		return true
	end
	local trees = 0
	for _ = 1, 400 do
		if trees >= 16 then
			break
		end
		local a = grng:NextNumber(0, math.pi * 2)
		local d = grng:NextNumber(H.Radius * 0.62, H.Radius - 9)
		local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if clear(p, 7) and spaced(p, 13) then
			table.insert(placed, p)
			Models.tree(folder, groundAt(p.X, p.Z), grng)
			trees += 1
		end
	end
	local beds = 0
	for _ = 1, 600 do
		if beds >= 34 then
			break
		end
		local a = grng:NextNumber(0, math.pi * 2)
		local d = grng:NextNumber(18, H.Radius - 8)
		local p = Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if clear(p, 4.5) and spaced(p, 6) then
			table.insert(placed, p)
			Models.scenery(folder, if grng:NextNumber() < 0.55 then "Flowers" else "Bush", groundAt(p.X, p.Z), grng)
			beds += 1
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Cloudhop Climb: stone stepping discs on puffs of cloud, spiralling up around a crystal spire.
local CLIMB_CENTER = Vector3.new(-46, 0, 42)
local climbing: { [Player]: number } = {}

local function buildClimb()
	local m = model("CloudhopClimb")
	local c = H.Climb
	local g = groundAt(CLIMB_CENTER.X, CLIMB_CENTER.Z)
	-- the spire: a tapering rock column ringed with crystals
	for k = 0, 7 do
		local t0, t1 = k / 8, (k + 1) / 8
		local r0, r1 = 3.2 * (1 - t0 * 0.6), 3.2 * (1 - t1 * 0.6)
		local a = g + Vector3.new(math.sin(k * 1.7) * 0.4, c.height * t0 - 1, math.cos(k * 1.3) * 0.4)
		local b = g + Vector3.new(math.sin((k + 1) * 1.7) * 0.4, c.height * t1 - 1, math.cos((k + 1) * 1.3) * 0.4)
		limb(m, a, b, r0, { Material = Enum.Material.Slate, Color = shade(DARK_STONE, rng, 0.05) })
		blob(m, CFrame.new(b), Vector3.one * (r1 * 2.1), { Material = Enum.Material.Slate, Color = shade(DARK_STONE, rng, 0.05) })
		if k % 2 == 1 then
			local ang = rng:NextNumber(0, math.pi * 2)
			local cp = b + Vector3.new(math.cos(ang) * r1, -1, math.sin(ang) * r1)
			local cr = blob(m, CFrame.lookAt(cp, cp + Vector3.new(math.cos(ang), 0.8, math.sin(ang))) * CFrame.Angles(math.rad(90), 0, 0), Vector3.new(0.7, 2.4, 0.7), { Material = Enum.Material.Neon, Color = GLOW })
			cr.CanCollide = false
		end
	end
	-- stepping discs: small, unevenly spaced, and every few steps a crumbling one that gives way
	-- a moment after you land. Gaps are kept within a normal jump (about 7 studs at this rise).
	local layout = Random.new(4242)
	local ang, prevTop, prevR = 0, nil, 0
	local y = 0
	for i = 1, c.steps do
		local last = i == c.steps
		local radius = if last then 4.2 else layout:NextNumber(1.6, 2.1)
		local crumble = not last and i > 2 and i % 4 == 0
		local rise = if i == 1 then 3 else layout:NextNumber(3.4, 4.6)
		y += rise
		local r = layout:NextNumber(10, 13.5)
		local step = layout:NextNumber(0.55, 0.85)
		local top
		for _ = 1, 12 do
			top = g + Vector3.new(math.cos(ang + step) * r, y, math.sin(ang + step) * r)
			if not prevTop then
				break
			end
			local gap = ((top - prevTop) * Vector3.new(1, 0, 1)).Magnitude - radius - prevR
			local most = if crumble then 4.6 else 5.4 -- a shorter hop onto discs that give way
			if gap <= most and gap >= 2.8 then
				break
			end
			step *= if gap > most then 0.88 else 1.12
		end
		ang += step
		prevTop, prevR = top, radius
		local disc = limb(m, top - Vector3.new(0, 0.9, 0), top, radius, { Material = if crumble then Enum.Material.Sandstone else Enum.Material.Slate, Color = if crumble then Color3.fromRGB(214, 200, 176) else shade(STONE, rng, 0.05) })
		local puffs = {}
		for k = 0, 3 do
			local a = k / 4 * math.pi * 2 + i
			local puff = blob(m, CFrame.new(top + Vector3.new(math.cos(a) * radius * 0.7, -1.4, math.sin(a) * radius * 0.7)), Vector3.new(radius * 1.2, 1.5, radius * 1.2), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(246, 248, 255) })
			puff.CanCollide = false
			table.insert(puffs, puff)
		end
		if crumble then
			disc.Name = "CrumbleDisc"
			local busy = false
			disc.Touched:Connect(function(hit)
				if busy or not Players:GetPlayerFromCharacter(hit.Parent) then
					return
				end
				busy = true
				-- shudder, then drop away and drift back a few seconds later
				local home = disc.CFrame
				for s = 1, 8 do
					disc.CFrame = home * CFrame.new(math.sin(s * 2.3) * 0.12, 0, math.cos(s * 1.7) * 0.12)
					task.wait(0.1)
				end
				disc.CFrame = home
				disc.CanCollide = false
				TweenService:Create(disc, TweenInfo.new(0.35), { Transparency = 1 }):Play()
				for _, p in puffs do
					TweenService:Create(p, TweenInfo.new(0.35), { Transparency = 1 }):Play()
				end
				task.wait(2.6)
				TweenService:Create(disc, TweenInfo.new(0.5), { Transparency = 0 }):Play()
				for _, p in puffs do
					TweenService:Create(p, TweenInfo.new(0.5), { Transparency = 0 }):Play()
				end
				task.wait(0.5)
				disc.CanCollide = true
				busy = false
			end)
		end
		if last then
			Hub.Summit, Hub.Spire = top, g -- for the Cloud Nest secret
			-- the summit bell under a little stone arch
			local post = { Material = Enum.Material.Slate, Color = STONE }
			limb(m, top + Vector3.new(-2, 0, 0), top + Vector3.new(-2, 5, 0), 0.35, post)
			limb(m, top + Vector3.new(2, 0, 0), top + Vector3.new(2, 5, 0), 0.35, post)
			limb(m, top + Vector3.new(-2.4, 5, 0), top + Vector3.new(2.4, 5, 0), 0.4, post)
			local bell = blob(m, CFrame.new(top + Vector3.new(0, 3.6, 0)), Vector3.new(1.9, 2.1, 1.9), { Name = "Bell", Material = Enum.Material.Metal, Color = Color3.fromRGB(214, 168, 80) })
			limb(m, top + Vector3.new(0, 2.7, 0), top + Vector3.new(0, 2.5, 0), 1.05, { Material = Enum.Material.Metal, Color = Color3.fromRGB(184, 140, 64) })
			local p = IslandService.prompt(bell, "Ring", "Summit Bell", 0, "HubClimbEnd")
			p.MaxActivationDistance = 9
		end
	end
	-- the start pad: a glowing rune circle at the spire's foot
	local startAng = 0
	local pos = groundAt(CLIMB_CENTER.X + math.cos(startAng) * 8, CLIMB_CENTER.Z + math.sin(startAng) * 8)
	local pad = limb(m, pos + Vector3.new(0, -0.1, 0), pos + Vector3.new(0, 0.2, 0), 2.6, { Name = "StartPad", Material = Enum.Material.Neon, Color = GLOW, Transparency = 0.35 })
	pad.CanCollide = false
	limb(m, pos + Vector3.new(0, -0.3, 0), pos + Vector3.new(0, 0.1, 0), 3.1, { Material = Enum.Material.Slate, Color = STONE })
	Models.signpost(m, CFrame.lookAt(pos + Vector3.new(4.5, 0, 0), pos + Vector3.new(4.5, 0, 0) + Vector3.new(1, 0, -1)), "Cloudhop Climb")
	pad.Touched:Connect(function(hit)
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if player and DataService.get(player) and not climbing[player] then
			climbing[player] = os.clock()
			Remotes.Hub:FireClient(player, "climbStart")
		end
	end)
	m.Parent = folder
	-- walking away from the spire calls the climb off, so the timer never keeps running
	local spire = g
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player in climbing do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				local away = not root or ((root.Position - spire) * Vector3.new(1, 0, 1)).Magnitude > H.Climb.leaveRadius
				if away or not player.Parent then
					climbing[player] = nil
					if player.Parent then
						Remotes.Hub:FireClient(player, "climbStop")
					end
				end
			end
		end
	end)
end

local function finishClimb(player: Player)
	local data = DataService.get(player)
	local started = climbing[player]
	if not data then
		return
	end
	if not started then
		Progress.notify(player, "Step on the glowing pad at the spire's foot to start the climb timer.", "info")
		return
	end
	climbing[player] = nil
	local t = os.clock() - started
	if t < 14 then
		return -- too fast to be a real climb
	end
	local hub = data.hub
	local best = hub.climbBest
	local newBest = best <= 0 or t < best
	if newBest then
		hub.climbBest = math.floor(t * 10) / 10
	end
	local day = Config.dayIndex()
	local text = string.format("Summit in %.1fs%s", t, if newBest then " - new best!" else string.format(" (best %.1fs)", best))
	if hub.climbDay ~= day then
		hub.climbDay = day
		Progress.addCoins(player, H.Climb.coins)
		Progress.addShards(player, H.Climb.shards)
		text ..= string.format("  Daily reward: +%d coins, +%d Sky Shard", H.Climb.coins, H.Climb.shards)
	end
	Progress.notify(player, text, "reward")
	Remotes.Hub:FireClient(player, "climbEnd", t, hub.climbBest)
	Progress.push(player)
end

---------------------------------------------------------------------------------------------------
-- Daily gift and market
function Hub.claimGift(player: Player)
	local data = DataService.get(player)
	local hub = data.hub
	local day = Config.dayIndex()
	if hub.giftDay == day then
		local left = (day + 1) * 86400 - os.time()
		Progress.notify(player, string.format("Already opened today. The next gift is ready in %dh %dm.", left // 3600, (left % 3600) // 60), "info")
		return false
	end
	hub.streak = if hub.giftDay == day - 1 then hub.streak + 1 else 1
	hub.giftDay = day
	local g = H.Gift
	local coins = g.base + g.perDay * (math.min(hub.streak, g.maxDay) - 1)
	Progress.addCoins(player, coins)
	local text = string.format("Daily gift: +%d coins  (day %d streak)", coins, hub.streak)
	if hub.streak % g.shardsEvery == 0 then
		Progress.addShards(player, g.shards)
		text ..= string.format(" and +%d Sky Shards!", g.shards)
	end
	Progress.notify(player, text, "reward")
	Remotes.Hub:FireClient(player, "gift", coins)
	return true
end

function Hub.buy(player: Player, slot)
	local data = DataService.get(player)
	local day = Config.dayIndex()
	local offers = Config.marketOffers(day)
	local idx = offers[tonumber(slot) or 0]
	if not idx then
		return false, "That deal isn't available"
	end
	local offer = H.MarketPool[idx]
	local hub = data.hub
	if hub.marketDay ~= day then
		hub.marketDay = day
		hub.bought = {}
	end
	local key = "i" .. idx
	local n = hub.bought[key] or 0
	if n >= offer.limit then
		return false, "Sold out for you today - new deals tomorrow"
	end
	if data.coins < offer.price then
		return false, "Not enough coins"
	end
	local def = Config.Items[offer.item]
	if def and not def.noBag and not def.weapon and not def.armor then
		if Progress.bagSize(player) - Config.bagUsed(data.inv) < offer.amount then
			return false, "Your bag is full"
		end
	end
	data.coins -= offer.price
	hub.bought[key] = n + 1
	Progress.addItem(player, offer.item, offer.amount)
	Progress.push(player)
	return true
end

---------------------------------------------------------------------------------------------------
-- Starfall: stars streak down over the plaza; touching one pays out.
local function spawnStar()
	local a = rng:NextNumber(0, math.pi * 2)
	local d = math.sqrt(rng:NextNumber()) * (H.Radius - 8)
	local g = groundAt(math.cos(a) * d, math.sin(a) * d)
	local star = part(folder, { Name = "Star", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, CFrame = CFrame.new(g + Vector3.new(rng:NextNumber(-20, 20), 70, rng:NextNumber(-20, 20))), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 226, 120), CanCollide = false, CanTouch = false })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 220, 140)
	l.Range = 12
	l.Brightness = 2
	l.Parent = star
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.6, 0)
	a0.Parent = star
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.6, 0)
	a1.Parent = star
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.5
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 240, 180), Color3.fromRGB(255, 160, 80))
	trail.Transparency = NumberSequence.new(0, 1)
	trail.Parent = star
	local landAt = g + Vector3.new(0, 1.2, 0)
	TweenService:Create(star, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(landAt) }):Play()
	task.delay(1.3, function()
		if not star.Parent then
			return
		end
		Remotes.Hub:FireAllClients("starLand", landAt)
		star.CanTouch = true
		star.Size = Vector3.one * 2.2
		local taken = false
		star.Touched:Connect(function(hit)
			local player = Players:GetPlayerFromCharacter(hit.Parent)
			if taken or not player or not DataService.get(player) then
				return
			end
			taken = true
			local coins = rng:NextInteger(H.Starfall.coins[1], H.Starfall.coins[2])
			Progress.addCoins(player, coins)
			local text = "+" .. coins .. " coins"
			if rng:NextNumber() < H.Starfall.shardChance then
				Progress.addShards(player, 1)
				text ..= "  +1 Sky Shard!"
			end
			Remotes.Hub:FireAllClients("starTaken", star.Position, if player then player.UserId else 0, text)
			star:Destroy()
		end)
		task.delay(14, function()
			if star.Parent then
				TweenService:Create(star, TweenInfo.new(0.6), { Transparency = 1, Size = Vector3.one * 0.2 }):Play()
				task.delay(0.7, function()
					star:Destroy()
				end)
			end
		end)
	end)
end

local function nextStarfall(now: number): number
	return (math.floor(now / H.Starfall.every) + 1) * H.Starfall.every
end

local function starfallLoop()
	local at = nextStarfall(os.time())
	folder:SetAttribute("StarfallAt", at)
	while true do
		local now = os.time()
		local left = at - now
		if left <= 0 then
			folder:SetAttribute("StarfallEnd", at + H.Starfall.duration)
			for _, p in Players:GetPlayers() do
				Progress.notify(p, "Starfall over the Sky Plaza! Catch the falling stars for coins.", "challenge")
			end
			Remotes.Hub:FireAllClients("starfall", at + H.Starfall.duration)
			local t0 = os.clock()
			while os.clock() - t0 < H.Starfall.duration do
				spawnStar()
				if #Players:GetPlayers() > 2 then
					spawnStar()
				end
				task.wait(H.Starfall.interval)
			end
			at = nextStarfall(os.time())
			folder:SetAttribute("StarfallAt", at)
		else
			if board.Starfall then
				board.Starfall.Text = string.format("Stars fall over the plaza every %d minutes.\n\nNext shower in\n%d:%02d", H.Starfall.every // 60, left // 60, left % 60)
			end
			task.wait(1)
		end
	end
end

local function leaderboardLoop()
	while true do
		local list = {}
		for _, p in Players:GetPlayers() do
			local data = DataService.get(p)
			if data then
				local total = 0
				for _, s in Config.Skills do
					total += data.skills[s].level
				end
				table.insert(list, { name = p.DisplayName, total = total })
			end
		end
		table.sort(list, function(a, b)
			return a.total > b.total
		end)
		local lines = {}
		for i = 1, math.min(5, #list) do
			table.insert(lines, string.format("%d. %s  -  Lv %d", i, list[i].name, list[i].total))
		end
		if board.Top then
			board.Top.Text = if #lines > 0 then table.concat(lines, "\n") else "Nobody yet!"
		end
		task.wait(10)
	end
end

---------------------------------------------------------------------------------------------------
-- Day and night: the server turns the clock; colours follow the sun so dusk and night read clearly.
-- Nimbara's sky: a painted palette per hour instead of one tint lerped day-to-night. Lilac-and-rose
-- dawns, a clear turquoise day with a bright haze along the cloud sea, amber-to-magenta sunsets with
-- strong sun glare, and an indigo-teal night under a big moon. The cloud deck takes the colour of
-- the hour and its cover drifts slowly with a weather noise, so no two evenings look the same.
local rgb = Color3.fromRGB
local SKY_KEYS = {
	-- clock, horizon (Atmosphere.Color), far sky (Decay), haze, glare, density, cloud colour, outdoor ambient, sun tint (ColorShift_Top)
	{ 0, rgb(46, 58, 104), rgb(18, 26, 58), 1.2, 0, 0.36, rgb(92, 104, 148), rgb(66, 76, 118), rgb(0, 0, 0) },
	{ 4.6, rgb(58, 66, 116), rgb(26, 30, 70), 1.3, 0, 0.36, rgb(110, 114, 160), rgb(74, 80, 124), rgb(0, 0, 0) },
	{ 5.8, rgb(214, 160, 196), rgb(112, 104, 176), 1.9, 0.5, 0.38, rgb(255, 190, 214), rgb(140, 120, 150), rgb(255, 170, 170) },
	{ 7, rgb(255, 214, 190), rgb(150, 176, 226), 1.7, 0.6, 0.34, rgb(255, 236, 228), rgb(150, 146, 160), rgb(255, 212, 180) },
	{ 9, rgb(196, 236, 244), rgb(104, 170, 230), 1.4, 0.35, 0.3, rgb(255, 255, 255), rgb(132, 144, 164), rgb(255, 244, 226) },
	{ 15, rgb(190, 234, 246), rgb(96, 164, 228), 1.4, 0.35, 0.3, rgb(255, 255, 255), rgb(132, 144, 164), rgb(255, 244, 226) },
	{ 16.8, rgb(255, 222, 168), rgb(128, 160, 216), 1.7, 0.7, 0.33, rgb(255, 238, 210), rgb(150, 140, 140), rgb(255, 204, 150) },
	{ 17.9, rgb(255, 150, 110), rgb(150, 100, 170), 2.2, 1.1, 0.38, rgb(255, 168, 150), rgb(150, 112, 126), rgb(255, 140, 96) },
	{ 18.8, rgb(196, 98, 140), rgb(70, 54, 120), 2.0, 0.6, 0.38, rgb(210, 128, 170), rgb(110, 88, 128), rgb(200, 90, 120) },
	{ 20, rgb(54, 62, 112), rgb(22, 28, 64), 1.3, 0, 0.36, rgb(100, 108, 156), rgb(68, 78, 120), rgb(0, 0, 0) },
	{ 24, rgb(46, 58, 104), rgb(18, 26, 58), 1.2, 0, 0.36, rgb(92, 104, 148), rgb(66, 76, 118), rgb(0, 0, 0) },
}

local function skyAt(clock: number)
	for i = 1, #SKY_KEYS - 1 do
		local a, b = SKY_KEYS[i], SKY_KEYS[i + 1]
		if clock >= a[1] and clock <= b[1] then
			local t = (clock - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t) -- smoothstep so hours blend without visible seams
			local out = {}
			for k = 2, #a do
				local x, y = a[k], b[k]
				out[k] = if typeof(x) == "Color3" then x:Lerp(y, t) else x + (y - x) * t
			end
			return out
		end
	end
	return SKY_KEYS[1]
end

local function skyLoop()
	local S = Config.Sky
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if sky then
		sky.MoonAngularSize = 15
		sky.SunAngularSize = 14
		sky.StarCount = 5000
	end
	while true do
		local phase = (workspace:GetServerTimeNow() % S.DayLength) / S.DayLength
		local clock
		if phase < S.DayShare then
			clock = 6 + 12 * (phase / S.DayShare)
		else
			clock = (18 + 12 * ((phase - S.DayShare) / (1 - S.DayShare))) % 24
		end
		local frozen = game:GetService("RunService"):IsStudio() and workspace:GetAttribute("FreezeClock")
		if type(frozen) == "number" then
			clock = frozen -- Studio testing: hold a time of day for screenshots
		end
		Lighting.ClockTime = clock
		-- sunlight: 1 at noon, 0 at night, easing through dawn (5-7) and dusk (17-19)
		local sun
		if clock >= 7 and clock <= 17 then
			sun = 1
		elseif clock > 5 and clock < 7 then
			sun = (clock - 5) / 2
		elseif clock > 17 and clock < 19 then
			sun = (19 - clock) / 2
		else
			sun = 0
		end
		local k = skyAt(clock)
		Lighting.OutdoorAmbient = k[8]
		Lighting.ColorShift_Top = k[9]
		Lighting.Brightness = 1 + 1.6 * sun
		if atm then
			atm.Color = k[2]
			atm.Decay = k[3]
			atm.Haze = k[4]
			atm.Glare = k[5]
			atm.Density = k[6]
		end
		if clouds then
			-- slow weather: cover wanders between a clear sky and a full deck over a few in-game days
			local w = math.noise(workspace:GetServerTimeNow() / 900, 3.7)
			clouds.Cover = 0.5 + w * 0.35
			clouds.Density = 0.5 + w * 0.2
			clouds.Color = k[7]
		end
		task.wait(0.25)
	end
end

---------------------------------------------------------------------------------------------------
function Hub.onPrompt(prompt: ProximityPrompt, player: Player)
	local kind = prompt:GetAttribute("Kind")
	if kind == "HubMarket" then
		Remotes.OpenMenu:FireClient(player, "DailyMarket")
	elseif kind == "HubGift" then
		Hub.claimGift(player)
	elseif kind == "HubClimbEnd" then
		finishClimb(player)
	elseif kind == "HubWardrobe" then
		Remotes.OpenMenu:FireClient(player, "Wardrobe")
	elseif kind == "HubStore" then
		Remotes.OpenMenu:FireClient(player, "Store")
	elseif kind == "HubForge" then
		Remotes.OpenMenu:FireClient(player, "Forge")
	end
end

function Hub.init(remotes)
	Remotes = remotes
	folder = workspace:WaitForChild("Plaza")
	Hub.Skywell = groundAt(0, 0) - Vector3.new(0, 0.4, 0)
	buildSkywell(Hub.Skywell)
	-- where everything stands; paths of cobbles run out from the fountain to each
	local SPOTS = {
		market = Vector3.new(36, 0, -14),
		gift = Vector3.new(22, 0, 28),
		board = Vector3.new(-30, 0, -14),
		wardrobe = Vector3.new(54, 0, 22),
		islandGate = Vector3.new(40, 0, -50),
		forge = Vector3.new(-22, 0, -60),
		climb = CLIMB_CENTER,
		traders = Vector3.new(-50, 0, 4), -- Traders' Row: player stalls in an arc on the west side
	}
	-- the plaza is peaceful: no practice dummies and no gates to the wilds, the arena or the raid -
	-- those are reached from the Sky Gate on your own island
	local paths = {}
	for _, p in SPOTS do
		table.insert(paths, p)
	end
	table.insert(paths, Vector3.new(0, 0, 18)) -- the spawn
	buildPaving(paths)
	local function facing(x: number, z: number): CFrame
		local p = groundAt(x, z)
		return CFrame.lookAt(p, Vector3.new(0, p.Y, 0))
	end
	buildMarket(facing(SPOTS.market.X, SPOTS.market.Z))
	buildGift(facing(SPOTS.gift.X, SPOTS.gift.Z))
	buildBoard(facing(SPOTS.board.X, SPOTS.board.Z))
	buildWardrobe(facing(SPOTS.wardrobe.X, SPOTS.wardrobe.Z))
	buildForge(facing(SPOTS.forge.X, SPOTS.forge.Z))
	buildClimb()
	-- Traders' Row: stalls in a gentle arc round the end of the west path, all facing the fountain.
	-- A cobbled lane is laid first, wide enough to run under every stall, so they stand on stone.
	local stallSpots, stallCfs = {}, {}
	local half = (Config.Stalls.Count - 1) / 2 * 13 + 6
	for deg = 175 - half, 175 + half, 2.5 do
		local a = math.rad(deg)
		local g = groundAt(math.cos(a) * 52, math.sin(a) * 52)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		workspace.Terrain:FillBlock(CFrame.lookAt(g - Vector3.new(0, 0.8, 0), g - Vector3.new(0, 0.8, 0) + out), Vector3.new(3.2, 1.6, 13), Enum.Material.Cobblestone)
	end
	for k = 1, Config.Stalls.Count do
		local a = math.rad(175 + (k - (Config.Stalls.Count + 1) / 2) * 13)
		table.insert(stallSpots, Vector3.new(math.cos(a) * 56, 0, math.sin(a) * 56))
	end
	Stalls.init(Remotes)
	task.spawn(function()
		task.wait() -- fresh terrain only shows up to raycasts on the next frame: wait for the cobbles
		for _, s in stallSpots do
			local p = groundAt(s.X, s.Z)
			table.insert(stallCfs, CFrame.lookAt(p, Vector3.new(0, p.Y, 0)))
		end
		Stalls.build(folder, stallCfs)
	end)
	-- the plaza's own paving: a warm, mid-tone stone (the pale default glared in the midday sun)
	workspace.Terrain:SetMaterialColor(Enum.Material.Cobblestone, Color3.fromRGB(122, 112, 100))
	-- lamp posts along every path, alternating sides, and benches round the fountain; Christmas
	-- lights zig-zag between the lamps down every path, and strands fan out from the Skywell's
	-- crystal to the first lamp of each path like a maypole
	local crown = Hub.Skywell + Vector3.new(0, 16, 0)
	-- a gold star hangs where the strands meet, high over the crystal
	for k = 0, 1 do
		blob(folder, CFrame.new(crown + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, k * math.rad(90), math.rad(45)), Vector3.new(1.3, 1.3, 0.3), { Name = "XmasStar", Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 210, 90), CanCollide = false, CanQuery = false })
	end
	for _, t in paths do
		local flatT = Vector3.new(t.X, 0, t.Z)
		local dir = flatT.Unit
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local k = 0
		local prevTop
		for d = 22, flatT.Magnitude - 9, 15 do
			local p = dir * d + side * (if k % 2 == 0 then 3.6 else -3.6)
			local g = groundAt(p.X, p.Z)
			lampPost(g)
			-- a slim mast above each lamp carries the strands well over everyone's heads
			local top = g + Vector3.new(0, 12, 0)
			limb(folder, g + Vector3.new(0, 7.2, 0), top, 0.09, { Material = Enum.Material.Metal, Color = Color3.fromRGB(40, 42, 48), CanCollide = false })
			blob(folder, CFrame.new(top + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(45)), Vector3.new(0.5, 0.5, 0.18), { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 214, 110), CanCollide = false, CanQuery = false })
			stringLights(prevTop or crown, top, if prevTop then 0.9 else 1.2)
			prevTop = top
			k += 1
		end
	end
	for _, deg in { 0, 114, 189, 290 } do -- the gaps between the paths
		local a = math.rad(deg)
		local p = groundAt(math.cos(a) * 12.5, math.sin(a) * 12.5)
		bench(CFrame.lookAt(p, Vector3.new(0, p.Y, 0))) -- facing the fountain, backrest outwards
	end
	local keep = { SPOTS.market, SPOTS.gift, SPOTS.board, SPOTS.wardrobe, SPOTS.forge, SPOTS.climb, SPOTS.islandGate }
	for _, p in stallSpots do
		table.insert(keep, p)
	end
	buildGardens(paths, keep)
	-- the Island Gate: fly home to your private island, or join a friend's
	local gate = Models.portal(folder, facing(SPOTS.islandGate.X, SPOTS.islandGate.Z), Color3.fromRGB(255, 214, 140), "Home Islands")
	gate.Name = "IslandGate"
	local gp = IslandService.prompt(gate.PrimaryPart, "Travel", "Home Islands", 0, "IslandGate")
	gp.MaxActivationDistance = 12
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt, player)
		if prompt:IsDescendantOf(folder) then
			Hub.onPrompt(prompt, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		climbing[p] = nil
	end)
	task.spawn(starfallLoop)
	task.spawn(leaderboardLoop)
	Hub.startSky()
end

-- The day and night cycle runs on every server, private islands included. Moonveil's own servers
-- (moonveil = true) get MoonveilSky instead: a slow drift between blue-hour dusk and moonlight.
local skyStarted = false
function Hub.startSky(moonveil: boolean?)
	if not skyStarted then
		skyStarted = true
		if moonveil then
			task.spawn(require(ReplicatedStorage.Nimbara.MoonveilSky).run)
		else
			task.spawn(skyLoop)
		end
	end
end

return Hub
