-- SanctumRun (server): a party's run through the Moonwell Sanctum (tools/moonveil2/DUNGEON.md, milestone 3).
--
-- The Moonwell stands outside the Moonlit Hollow on the new island. Whoever wakes it takes the players beside it
-- (up to four) down into the sanctum; anyone else sees how long the run inside has left. A run is one party at a
-- time, at most 20 minutes, scored SkyBlock-style on speed, skill (deaths) and exploration (rooms and the five
-- hidden spirit butterflies). The grade sets which chests appear in the Heart: the Moon Chest always, the Silver
-- Chest at A, the Radiant Chest at S, and a hidden chest for all five butterflies. Rewards are earned only.
--
-- Rooms (each changes one rule, Genshin-domain style):
--   Landing  take the Moonlantern from its pedestal; the seal to the Gallery opens
--   Gallery  dark: Hollowmasks are wrapped in shadow and only the Moonlantern's light (or a lit lantern) lets a blade
--            touch them; the holder lights the gallery lanterns as they go; three waves, then the seal opens
--   Cistern  a stepwell round deep water: three tide wheels raise lotus-pad roads across it; line them up to the
--            moon gate while Koi Wraiths leap from the water (SanctumCistern)
--   Mirrors  the Starglass Orrery: turn five mirror statues to carry the orrery's moonbeam to the Moon Seal and hold
--            it there while Shardveils try to break it; a hidden star opens a secret alcove (SanctumMirrors)
--   ...      later rooms open when reached until their mechanics land (milestone 4)
--   Heart    the chests and the way home
--
-- Deaths: a fallen player gets up at the last room the party reached. If the whole party is down at once it is a
-- wipe; the third wipe ends the run. Leaving is always possible from the exit stone in the Landing.
--
-- workspace.Sanctum attributes drive the client HUD: RunActive, RunStart (server time), RunRoom, RunGoal,
-- RunButterflies, RunDeaths, RunResult (a "grade|score|speed|skill|explore|time" string once complete).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
local Combat = require(script.Parent.Combat)
local Progress = require(script.Parent.Progress)
local World = require(script.Parent.World)
local Cistern = require(script.Parent.SanctumCistern)
local Mirrors = require(script.Parent.SanctumMirrors)
local Bloom = require(script.Parent.SanctumBloom)
local Heart = require(script.Parent.SanctumHeart)

local Run = {}

Run.WELL_AT = Vector3.new(1406, 186.7, 834) -- a clear lawn just outside the Moonlit Hollow, below the falls lantern
Run.PARTY = 4
Run.GATHER = 26 -- players this close to the well join the party
Run.LIMIT = 20 * 60
Run.WIPES = 3
Run.LIGHT = 18 -- the Moonlantern's reach
Run.SCONCE_LIGHT = 16
Run.LIGHT_MIN = 6 -- the Moonlantern dims to this in the Gallery's dark (about 48 s), and refills at a lit lantern:
-- dimmed, it only lights a Hollowmask you are hugging, so the fight moves into the lantern pools. (Test-through
-- 2026-12-24: at 3 a dimmed lantern turned aside every blow even point-blank, 87 hits for 0 damage)
Run.DIM_RATE = 0.25 -- studs of reach lost per second in the dark
Run.FILL_RATE = 8

local MOON = Color3.fromRGB(196, 222, 255)
local STONE = Color3.fromRGB(150, 150, 168)
local STONE_DARK = Color3.fromRGB(104, 104, 124)
local MOSS = Color3.fromRGB(96, 128, 96)

local sanctum: Folder
local props: Folder
local well: Model
local state: any = nil -- the run in progress
local seals: { [string]: BasePart } = {}
local sconces: { BasePart } = {}
local butterflies: { Model } = {}
local lantern: Model? = nil
local pedestal: Model
local zones: { [string]: any } = {}

---------------------------------------------------------------------------------------------------
-- small builders
local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.Slate
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function disc(parent: Instance, name: string, d: number, h: number, at: Vector3, color: Color3, mat: Enum.Material?): Part
	-- a flat cylinder lying on the ground
	return part(parent, name, Vector3.new(h, d, d), CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2), color, mat, Enum.PartType.Cylinder)
end

local function prompt(parent: BasePart, action: string, object: string, dist: number?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.MaxActivationDistance = dist or 10
	p.RequiresLineOfSight = false
	p.HoldDuration = 0.3
	p.Parent = parent
	return p
end

-- every prompt's handler, so Studio playtests can act as a player using it (Run.devPrompt)
local handlers: { [ProximityPrompt]: (Player) -> () } = {}
local function on(p: ProximityPrompt, fn: (Player) -> ())
	handlers[p] = fn
	return p.Triggered:Connect(fn)
end

local function rootOf(pl: Player): BasePart?
	local c = pl.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if h and h.Health > 0 then
		return c:FindFirstChild("HumanoidRootPart") :: BasePart?
	end
	return nil
end

local function roomAt(pos: Vector3): string?
	local p = pos - L.ORIGIN
	if p.Y < -20 or p.Y > L.WALL_H + 10 then
		return nil
	end
	for _, r in L.rects do
		if p.X >= r.x0 - 1 and p.X <= r.x1 + 1 and p.Z >= r.z0 and p.Z < r.z1 then
			return r.id
		end
	end
	return nil
end

local ORDER = {} -- room id -> index along the run (rooms only)
for i, r in L.ROOMS do
	ORDER[r.id] = i
end
local NAMES = {
	Landing = "The Well Landing",
	Gallery = "The Gloom Gallery",
	Cistern = "The Tidewheel Cistern",
	Mirrors = "The Hall of Mirrors",
	Bloom = "The Bloom Court",
	Heart = "The Moonwell Heart",
}

---------------------------------------------------------------------------------------------------
-- the Moonwell (entrance) on the island
local function buildWell(): Model
	local m = Instance.new("Model")
	m.Name = "Moonwell"
	local at = Run.WELL_AT
	-- a low round wall of fitted stones around glowing water, a crescent arch over it, moss in the joints
	local base = disc(m, "Plinth", 13, 0.8, at + Vector3.new(0, 0.4, 0), STONE_DARK)
	base.Material = Enum.Material.Cobblestone
	disc(m, "PlinthLip", 12.2, 0.3, at + Vector3.new(0, 0.95, 0), STONE)
	local n = 14
	for i = 1, n do
		local a = (i / n) * math.pi * 2
		local r = 4.6
		local cf = CFrame.new(at + Vector3.new(math.cos(a) * r, 1.1 + 1.05, math.sin(a) * r)) * CFrame.Angles(0, -a, 0)
		local tint = if i % 3 == 0 then STONE_DARK:Lerp(STONE, 0.6) else STONE
		part(m, "Rim", Vector3.new(1.5, 2.1, 2.2), cf, tint, Enum.Material.Slate)
		part(m, "Cap", Vector3.new(1.75, 0.35, 2.4), cf * CFrame.new(0, 1.2, 0), STONE:Lerp(Color3.new(1, 1, 1), 0.12), Enum.Material.Slate)
		if i % 4 == 1 then
			part(m, "Moss", Vector3.new(1.2, 0.2, 2.0), cf * CFrame.new(0, 1.42, 0), MOSS, Enum.Material.Grass)
		end
	end
	local water = disc(m, "Water", 8.2, 0.3, at + Vector3.new(0, 2.6, 0), MOON, Enum.Material.Neon)
	water.Transparency = 0.25
	water.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = MOON
	light.Range = 20
	light.Brightness = 1.4
	light.Parent = water
	-- the crescent arch: two posts and a ring of stones curving over the water
	for _, s in { -1, 1 } do
		part(m, "Post", Vector3.new(1.2, 7.5, 1.2), CFrame.new(at + Vector3.new(5.6 * s, 4.75, 0)), STONE, Enum.Material.Slate)
		part(m, "PostFoot", Vector3.new(1.7, 0.6, 1.7), CFrame.new(at + Vector3.new(5.6 * s, 1.3, 0)), STONE_DARK, Enum.Material.Slate)
	end
	local segs = 9
	for i = 0, segs do
		local t = i / segs
		local a = math.pi * t
		local p = at + Vector3.new(-math.cos(a) * 5.6, 8.5 + math.sin(a) * 2.6, 0)
		local tangent = Vector3.new(math.sin(a) * 5.6, math.cos(a) * 2.6, 0).Unit
		part(m, "Arch", Vector3.new(1.45, 0.9, 1.0), CFrame.lookAt(p, p + Vector3.zAxis, tangent:Cross(Vector3.zAxis)), STONE, Enum.Material.Slate)
	end
	local moon = part(m, "Moon", Vector3.new(0.4, 2.4, 2.4), CFrame.new(at + Vector3.new(0, 12.6, 0)) * CFrame.Angles(0, math.pi / 2, 0), MOON, Enum.Material.Neon, Enum.PartType.Cylinder)
	moon.CanCollide = false
	local bite = part(m, "MoonBite", Vector3.new(0.5, 2.1, 2.1), CFrame.new(at + Vector3.new(0, 12.9, 0.55)) * CFrame.Angles(0, math.pi / 2, 0), STONE_DARK, Enum.Material.Slate, Enum.PartType.Cylinder)
	bite.CanCollide = false
	-- the prompt sits on the water
	local anchor = part(m, "Anchor", Vector3.new(1, 1, 1), CFrame.new(at + Vector3.new(0, 3.2, 0)), MOON)
	anchor.Transparency = 1
	anchor.CanCollide = false
	local p = prompt(anchor, "Descend", "Moonwell", 14)
	p.Name = "WellPrompt"
	p.HoldDuration = 0.8
	m.PrimaryPart = base
	return m
end

---------------------------------------------------------------------------------------------------
-- props inside the sanctum
local function sealFor(room: string): BasePart
	local r = L.room(room)
	local s = part(props, "Seal_" .. room, Vector3.new(11, 14.6, 0.4), CFrame.new(L.at(0, 7.3, r.z1 + 1.9)), MOON, Enum.Material.Neon)
	s.Transparency = 0.62 -- rev 24c: 0.45 gave the Landing seal 20 glare points on its own
	s.CastShadow = false
	s:SetAttribute("Open", false)
	return s
end

local function openSeal(room: string)
	local s = seals[room]
	if not s or s:GetAttribute("Open") then
		return
	end
	s:SetAttribute("Open", true)
	s.CanCollide = false
	TweenService:Create(s, TweenInfo.new(1.4, Enum.EasingStyle.Sine), { Transparency = 1 }):Play()
end

local function closeSeals()
	for _, s in seals do
		s:SetAttribute("Open", false)
		s.CanCollide = true
		s.Transparency = 0.62
	end
end

-- where the Moonlantern waits: in the moonbeam over the Rotunda's basin (set piece), or on the old pedestal
local function lanternHome(): Vector3
	return L.anchor("Landing", "Lantern") or (pedestal:GetPivot().Position + Vector3.new(0, 4.9, 0))
end

local function buildPedestal()
	local m = Instance.new("Model")
	m.Name = "LanternPedestal"
	local at = L.at(0, 0, 30)
	part(m, "Foot", Vector3.new(3.4, 0.5, 3.4), CFrame.new(at + Vector3.new(0, 0.25, 0)), STONE_DARK)
	part(m, "Shaft", Vector3.new(2.0, 3.0, 2.0), CFrame.new(at + Vector3.new(0, 2.0, 0)), STONE)
	part(m, "Top", Vector3.new(2.8, 0.45, 2.8), CFrame.new(at + Vector3.new(0, 3.72, 0)), STONE:Lerp(Color3.new(1, 1, 1), 0.1))
	m.Parent = props
	return m
end

-- the Moonlantern: a caged moon-orb that floats at its holder's shoulder
local function buildLantern(): Model
	local m = Instance.new("Model")
	m.Name = "Moonlantern"
	local orb = part(m, "Orb", Vector3.new(1.1, 1.1, 1.1), CFrame.new(), MOON, Enum.Material.Neon, Enum.PartType.Ball)
	orb.CanCollide = false
	orb.CanQuery = false
	orb.Massless = true
	local cageColor = Color3.fromRGB(196, 170, 120)
	local function bit(name: string, size: Vector3, cf: CFrame, shape: Enum.PartType?)
		local b = part(m, name, size, cf, cageColor, Enum.Material.Metal, shape)
		b.CanCollide = false
		b.CanQuery = false
		b.Massless = true
		b.Anchored = false
		local w = Instance.new("WeldConstraint")
		w.Part0 = orb
		w.Part1 = b
		w.Parent = b
	end
	bit("CapTop", Vector3.new(0.3, 1.3, 1.3), CFrame.new(0, 0.78, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
	bit("CapBottom", Vector3.new(0.25, 1.1, 1.1), CFrame.new(0, -0.74, 0) * CFrame.Angles(0, 0, math.pi / 2), Enum.PartType.Cylinder)
	for i = 0, 3 do
		local a = i * math.pi / 2 + math.pi / 4
		bit("Bar", Vector3.new(0.09, 1.45, 0.09), CFrame.new(math.cos(a) * 0.6, 0, math.sin(a) * 0.6))
	end
	bit("Ring", Vector3.new(0.12, 0.5, 0.5), CFrame.new(0, 1.2, 0), Enum.PartType.Cylinder)
	local light = Instance.new("PointLight")
	light.Color = MOON
	light.Range = Run.LIGHT
	light.Brightness = 2
	light.Shadows = true
	light.Parent = orb
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(MOON)
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.18), NumberSequenceKeypoint.new(1, 0) })
	motes.Lifetime = NumberRange.new(1, 1.8)
	motes.Rate = 6
	motes.Speed = NumberRange.new(0.3, 0.8)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Parent = orb
	local p = prompt(orb, "Take", "Moonlantern", 10)
	p.Name = "LanternPrompt"
	m.PrimaryPart = orb
	CollectionService:AddTag(m, "Moonlantern")
	return m
end

local function lanternRest(at: Vector3)
	-- the lantern sits still (on the pedestal or where its holder fell)
	local m = lantern :: Model
	for _, d in m:GetDescendants() do
		if d:IsA("Weld") and d.Name == "Carry" then
			d:Destroy()
		end
	end
	m.PrimaryPart.Anchored = true
	m:PivotTo(CFrame.new(at))
	m.Parent = props
	m:SetAttribute("Holder", 0)
	if state then
		state.holder = nil
	end
end

local function lanternGive(pl: Player)
	local root = rootOf(pl)
	if not (root and lantern) then
		return
	end
	local m = lantern :: Model
	for _, d in m:GetDescendants() do
		if d:IsA("Weld") and d.Name == "Carry" then
			d:Destroy()
		end
	end
	local orb = m.PrimaryPart :: BasePart
	m.Parent = pl.Character
	orb.Anchored = false
	m:PivotTo(root.CFrame * CFrame.new(2.1, 2.2, 0.6))
	local w = Instance.new("Weld")
	w.Name = "Carry"
	w.Part0 = root
	w.Part1 = orb
	w.C0 = CFrame.new(2.1, 2.2, 0.6)
	w.Parent = orb
	m:SetAttribute("Holder", pl.UserId)
	state.holder = pl
end

-- is this spot touched by moonlight: the Moonlantern or a lit gallery lantern
local function lit(pos: Vector3): boolean
	local reach = if state then state.lightR else Run.LIGHT
	if state and state.holder then
		local r = rootOf(state.holder)
		if r and (r.Position - pos).Magnitude <= reach then
			return true
		end
	end
	if lantern and lantern.Parent == props and (lantern:GetPivot().Position - pos).Magnitude <= reach then
		return true
	end
	for _, s in sconces do
		if s:GetAttribute("Lit") and (s.Position - pos).Magnitude <= Run.SCONCE_LIGHT then
			return true
		end
	end
	return false
end
Run.lit = lit

local function buildSconces()
	-- invisible anchors at the gallery's lanterns (SanctumArt dims or lights its art to match): the Bridge of
	-- Lanterns' towers (set anchors Sconce1..8), or the old kit lanterns
	local spots = {}
	for k = 1, 16 do
		local at = L.anchor("Gallery", "Sconce" .. k)
		if not at then
			break
		end
		table.insert(spots, CFrame.new(at))
	end
	if #spots == 0 then
		for _, p in L.pieces() do
			if p.mesh == "SanctumLantern" and p.room == "Gallery" then
				table.insert(spots, p.cf * CFrame.new(0, 4.2, 0))
			end
		end
	end
	local i = 0
	for _, cf in spots do
		do
			i += 1
			local s = part(props, "Sconce_" .. i, Vector3.new(1.2, 1.2, 1.2), cf, MOON)
			s.Transparency = 1
			s.CanCollide = false
			s:SetAttribute("Lit", false)
			local pr = prompt(s, "Light", "Gallery lantern", 9)
			pr.Name = "SconcePrompt"
			pr.Enabled = false
			table.insert(sconces, s)
		end
	end
end

-- the five spirit butterflies, tucked off the main path
local BUTTERFLY_SPOTS = {
	{ "Landing", Vector3.new(-20.6, 1.8, 30) }, -- behind the arcade, under a lancet window
	{ "Gallery", Vector3.new(20.5, 1.6, 186) }, -- the darkest corner of the gallery
	{ "Cistern", Vector3.new(-37, 1.6, 228) },
	{ "Mirrors", Vector3.new(-34, 1.6, 382) }, -- beside the west planter, under a mirror
	{ "Bloom", Vector3.new(-37, 1.6, 524) },
}
local function buildButterflies()
	for i, spot in BUTTERFLY_SPOTS do
		local m = Instance.new("Model")
		m.Name = "SpiritButterfly_" .. i
		local at = L.at(spot[2].X, spot[2].Y, spot[2].Z)
		local body = part(m, "Body", Vector3.new(0.14, 0.14, 0.7), CFrame.new(at), Color3.fromRGB(60, 62, 90), Enum.Material.SmoothPlastic)
		body.CanCollide = false
		for _, s in { -1, 1 } do
			local w = part(m, if s < 0 then "WingL" else "WingR", Vector3.new(0.9, 0.05, 0.75), CFrame.new(at + Vector3.new(0.48 * s, 0, 0)), Color3.fromRGB(170, 220, 255), Enum.Material.Neon)
			w.Transparency = 0.2
			w.CanCollide = false
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(170, 220, 255)
		light.Range = 6
		light.Brightness = 0.8
		light.Parent = body
		local pr = prompt(body, "Catch", "Spirit butterfly", 8)
		pr.Name = "ButterflyPrompt"
		pr.HoldDuration = 0
		m.PrimaryPart = body
		m:SetAttribute("Room", spot[1])
		CollectionService:AddTag(m, "SpiritButterfly")
		m.Parent = props
		table.insert(butterflies, m)
	end
end

-- the exit stone in the Landing
local function buildExit()
	local m = Instance.new("Model")
	m.Name = "ExitStone"
	local at = L.at(-9, 0, 10)
	part(m, "Base", Vector3.new(3.2, 0.6, 3.2), CFrame.new(at + Vector3.new(0, 0.3, 0)), STONE_DARK)
	local stone = part(m, "Stone", Vector3.new(2.2, 4.6, 1.2), CFrame.new(at + Vector3.new(0, 2.9, 0)) * CFrame.Angles(0, math.rad(20), math.rad(3)), STONE)
	local rune = part(m, "Rune", Vector3.new(0.9, 0.9, 0.08), stone.CFrame * CFrame.new(0, 0.8, -0.62), MOON, Enum.Material.Neon)
	rune.CanCollide = false
	local pr = prompt(stone, "Leave", "Exit stone", 9)
	pr.Name = "ExitPrompt"
	pr.HoldDuration = 1
	m.Parent = props
	return m
end

---------------------------------------------------------------------------------------------------
-- chests in the Heart
local CHESTS = {
	{ id = "Moon", name = "Moon Chest", color = Color3.fromRGB(150, 176, 220), x = -12, reward = { coins = 150, xp = 300, items = { MoonShard = 5, Moonsilver = 2 } } },
	{ id = "Silver", name = "Silver Chest", color = Color3.fromRGB(214, 222, 236), x = -4, grade = "A", reward = { coins = 300, xp = 500, items = { MoonShard = 8, Moonsilver = 4 } } },
	{ id = "Radiant", name = "Radiant Chest", color = Color3.fromRGB(255, 226, 150), x = 4, grade = "S", reward = { coins = 600, xp = 800, items = { Moonsilver = 8 }, rare = { NocturneScale = 0.3 } } },
	{ id = "Secret", name = "Butterfly Chest", color = Color3.fromRGB(170, 220, 255), x = 12, secret = true, reward = { coins = 200, xp = 300, items = { Moonsilver = 3, MoonShard = 5 } } },
}
local GRADES = { "S+", "S", "A", "B", "C" }
local function gradeRank(g: string): number
	return table.find(GRADES, g) or 99
end

local function buildChest(def, at: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "Chest_" .. def.id
	local wood = Color3.fromRGB(92, 70, 64)
	part(m, "Box", Vector3.new(4.2, 2.4, 2.8), CFrame.new(at + Vector3.new(0, 1.2, 0)), wood, Enum.Material.WoodPlanks)
	part(m, "Lid", Vector3.new(4.4, 0.9, 3.0), CFrame.new(at + Vector3.new(0, 2.85, 0)), wood:Lerp(def.color, 0.15), Enum.Material.WoodPlanks)
	for _, x in { -1.6, 1.6 } do
		part(m, "Band", Vector3.new(0.35, 3.5, 3.1), CFrame.new(at + Vector3.new(x, 1.75, 0)), def.color, Enum.Material.Metal)
	end
	local gem = part(m, "Gem", Vector3.new(0.5, 0.6, 0.2), CFrame.new(at + Vector3.new(0, 2.1, -1.45)), def.color, Enum.Material.Neon)
	gem.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = def.color
	light.Range = 9
	light.Brightness = 1.2
	light.Parent = gem
	local pr = prompt(m:FindFirstChild("Box") :: BasePart, "Open", def.name, 9)
	pr.Name = "ChestPrompt"
	m.Parent = props
	return m
end

---------------------------------------------------------------------------------------------------
-- the Gallery: Hollowmasks in the dark
local GALLERY_WAVES = { 4, 5, 6 }

local function galleryZone()
	if not zones.Gallery then
		local r = L.room("Gallery")
		zones.Gallery = { center = L.centre("Gallery"), radius = (r.z1 - r.z0) / 2 + 4, leash = 80, arena = true, rect = L.rect("Gallery", 1.5) }
		-- the lantern towers in the bays (set anchors Sconce1..8): obstacles they go round, not over (DungeonProbe
		-- found Hollowmasks riding up over the towers, 5 studs off the floor)
		local obstacles = {}
		for k = 1, 16 do
			local at = L.anchor("Gallery", "Sconce" .. k)
			if not at then
				break
			end
			table.insert(obstacles, { at = at, r = 1.8 })
		end
		zones.Gallery.obstacles = if #obstacles > 0 then obstacles else nil
		Combat.Zones.SanctumGallery = zones.Gallery
	end
	return zones.Gallery
end

local function spawnWave(n: number, big: boolean)
	local r = L.room("Gallery")
	local zone = galleryZone()
	local list = {}
	for i = 1, n do
		local x = (math.random() - 0.5) * (r.x1 - r.x0 - 14)
		local z = r.z0 + 30 + math.random() * (r.z1 - r.z0 - 40)
		local pos = L.at(x, 0, z)
		local e = Combat.spawnEnemy("Hollowmask", pos, pos, { zone = zone, scale = if big and i == 1 then 1.7 else nil, hp = if big and i == 1 then 3 else nil })
		e.guard = function(_, _player)
			if lit(e.root.Position) then
				return nil
			end
			return "dark"
		end
		table.insert(list, e)
	end
	return list
end

-- the Moonlantern gutters in the Gallery's dark and drinks light back from a lit lantern
local function dimLantern(dt: number)
	local g = state.gallery
	if g and not g.done then
		local at = if state.holder and rootOf(state.holder) then (rootOf(state.holder) :: BasePart).Position elseif lantern then lantern:GetPivot().Position else nil
		local fed = false
		if at then
			for _, s in sconces do
				if s:GetAttribute("Lit") and (s.Position - at).Magnitude <= Run.SCONCE_LIGHT then
					fed = true
					break
				end
			end
		end
		state.lightR = if fed then math.min(Run.LIGHT, state.lightR + Run.FILL_RATE * dt) else math.max(Run.LIGHT_MIN, state.lightR - Run.DIM_RATE * dt)
	else
		state.lightR = math.min(Run.LIGHT, state.lightR + Run.FILL_RATE * dt)
	end
	if lantern and math.abs((lantern:GetAttribute("Radius") or 0) - state.lightR) > 0.01 then
		lantern:SetAttribute("Radius", state.lightR)
		local l = lantern.PrimaryPart:FindFirstChildOfClass("PointLight")
		if l then
			l.Range = state.lightR
			l.Brightness = 1 + state.lightR / Run.LIGHT
		end
	end
end

local function galleryTick()
	local g = state.gallery
	if not g then
		g = { wave = 0, alive = {} }
		state.gallery = g
	end
	if g.done then
		return
	end
	for i = #g.alive, 1, -1 do
		if not Combat.isAlive(g.alive[i]) then
			table.remove(g.alive, i)
		end
	end
	if #g.alive == 0 then
		if g.wave >= #GALLERY_WAVES then
			g.done = true
			openSeal("Gallery")
			state.cleared.Gallery = true
			Run.say("The last Hollowmask fades. The way to the Cistern opens.")
			return
		end
		g.wave += 1
		g.alive = spawnWave(GALLERY_WAVES[g.wave], g.wave == #GALLERY_WAVES)
		if g.wave == 1 then
			Run.say("Shadows stir. Hollowmasks can only be hurt inside the Moonlantern's light.")
		else
			Run.say(string.format("Wave %d of %d.", g.wave, #GALLERY_WAVES))
		end
	end
	local litCount = 0
	for _, s in sconces do
		if s:GetAttribute("Lit") then
			litCount += 1
		end
	end
	g.lit = litCount
	sanctum:SetAttribute("RunGoal", string.format("Hollowmasks only bleed in moonlight: wave %d/%d, %d left. Lanterns lit %d/%d. Moonlantern %d%%", g.wave, #GALLERY_WAVES, #g.alive, litCount, #sconces, math.floor(state.lightR / Run.LIGHT * 100 + 0.5)))
end

---------------------------------------------------------------------------------------------------
-- the run
function Run.say(text: string)
	if not state then
		return
	end
	for _, pl in state.party do
		Progress.notify(pl, text, "info")
	end
end

local function inParty(pl: Player): boolean
	return state ~= nil and table.find(state.party, pl) ~= nil
end
Run.inParty = inParty

local function checkpoint(): CFrame
	-- the south end of the furthest room the party has reached
	local id = state and state.reached or "Landing"
	local r = L.room(id)
	if id == "Landing" then
		local spawn = L.anchor("Landing", "Spawn")
		return CFrame.new((spawn or L.at(0, 0, 20)) + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0)
	end
	return CFrame.new(L.at(0, 4, r.z0 + 7)) * CFrame.Angles(0, math.pi, 0)
end

local function travel(pl: Player, to: CFrame)
	local char = pl.Character
	if not (char and char:FindFirstChild("HumanoidRootPart")) then
		return
	end
	pl:SetAttribute("MoongateTravel", workspace:GetServerTimeNow()) -- the client fades to moonlight and back
	task.wait(0.35)
	if char.Parent then
		char:PivotTo(to)
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

local function wellExit(): CFrame
	return CFrame.lookAt(Run.WELL_AT + Vector3.new(0, 4, 9), Run.WELL_AT + Vector3.new(0, 4, 0))
end

local function score()
	local elapsed = (state.finished or workspace:GetServerTimeNow()) - state.started
	local speed = math.clamp(100 - math.max(0, elapsed - 12 * 60) / (8 * 60) * 100, 0, 100)
	local skill = math.max(0, 100 - state.deaths * 15 - state.fails * 10)
	local rooms = 0
	for _ in state.cleared do
		rooms += 1
	end
	local explore = math.min(100, rooms / #L.ROOMS * 60 + state.butterflies * 8 + (state.secrets or 0) * 8)
	local total = math.floor(speed + skill + explore + 0.5)
	local grade = if total >= 270 then "S+" elseif total >= 240 then "S" elseif total >= 200 then "A" elseif total >= 150 then "B" else "C"
	return grade, total, math.floor(speed), math.floor(skill), math.floor(explore), elapsed
end
Run.score = function()
	return if state then table.pack(score()) else nil
end

local endRun -- forward

local function complete()
	if state.complete then
		return
	end
	state.complete = true
	state.finished = workspace:GetServerTimeNow()
	state.cleared.Heart = true
	local grade, total, speed, skill, explore, elapsed = score()
	state.grade = grade
	sanctum:SetAttribute("RunResult", string.format("%s|%d|%d|%d|%d|%d", grade, total, speed, skill, explore, math.floor(elapsed)))
	sanctum:SetAttribute("RunGoal", "The Moonwell Heart is calm. Open your chests, then step into the moonbeam to go home.")
	-- chests: one set for the party, each member opens each chest once
	local centre = L.centre("Heart")
	for _, def in CHESTS do
		local earned = if def.secret then state.butterflies >= #BUTTERFLY_SPOTS elseif def.grade then gradeRank(grade) <= gradeRank(def.grade) else true
		if earned then
			local chest = buildChest(def, centre + Vector3.new(def.x, 0, 14))
			local opened: { [Player]: boolean } = {}
			table.insert(state.chests, chest)
			on((chest:FindFirstChild("Box") :: BasePart).ChestPrompt, function(pl)
				if not inParty(pl) or opened[pl] then
					return
				end
				opened[pl] = true
				local rw = def.reward
				Progress.addCoins(pl, rw.coins)
				Progress.addXP(pl, "Combat", rw.xp)
				local got = {}
				for item, n in rw.items do
					Progress.addItem(pl, item, n)
					table.insert(got, string.format("%d %s", n, item))
				end
				for item, chance in rw.rare or {} do
					if math.random() < chance then
						Progress.addItem(pl, item, 1)
						table.insert(got, "a " .. item .. "!")
					end
				end
				Progress.notify(pl, string.format("%s: %d coins, %s", def.name, rw.coins, table.concat(got, ", ")), "reward")
			end)
		end
	end
	-- the moonbeam home
	local beam = part(props, "Moonbeam", Vector3.new(0.4, 9, 9), CFrame.new(centre + Vector3.new(0, 0.2, -10)) * CFrame.Angles(0, 0, math.pi / 2), MOON, Enum.Material.Neon, Enum.PartType.Cylinder)
	beam.Transparency = 0.4
	beam.CanCollide = false
	local pr = prompt(beam, "Go home", "Moonbeam", 10)
	on(pr, function(pl)
		if inParty(pl) then
			Run.leave(pl)
		end
	end)
	table.insert(state.chests, beam)
	Run.say(string.format("Run complete! Grade %s (%d points) in %d:%02d.", grade, total, math.floor(elapsed / 60), math.floor(elapsed % 60)))
	-- the sanctum resets a while after the party is done
	task.delay(150, function()
		if state and state.complete then
			endRun("done")
		end
	end)
end

local function reach(id: string)
	-- the party has walked into a new room
	if ORDER[id] <= ORDER[state.reached] then
		return
	end
	state.reached = id
	sanctum:SetAttribute("RunRoom", NAMES[id])
	if id == "Gallery" then
		state.cleared.Landing = true
		for _, s in sconces do
			(s:FindFirstChild("SconcePrompt") :: ProximityPrompt).Enabled = true
		end
	elseif id == "Heart" then
		-- the last trial: Nocturne. The chests and the moonbeam home come when it falls (complete)
		Heart.begin(state.party)
		sanctum:SetAttribute("RunGoal", Heart.goal())
		Run.say("The Moonwell Heart. Above the well, something vast unfolds its wings and the moonlight bends toward it: Nocturne, the Moon Moth.")
	elseif id == "Cistern" then
		Cistern.begin(state.party)
		sanctum:SetAttribute("RunGoal", Cistern.goal())
		Run.say("The Tidewheel Cistern. Three wheels turn the lotus roads; something large moves under the water.")
	elseif id == "Mirrors" then
		Mirrors.begin(state.party)
		sanctum:SetAttribute("RunGoal", Mirrors.goal())
		Run.say("The Starglass Orrery. The moon's light waits in the lens; the attendants hold their mirrors. Something made of glass is dancing.")
	elseif id == "Bloom" then
		Bloom.begin(state.party)
		sanctum:SetAttribute("RunGoal", Bloom.goal())
		Run.say("The Bloom Court. Under the moon, a knight in porcelain and lotus rises from its knee and lifts its glaive.")
	elseif id ~= "Landing" then
		-- rooms whose puzzles are still being built (milestone 4): they open for you
		local room = id
		sanctum:SetAttribute("RunGoal", NAMES[id] .. ": its trial is still being carved. The seal will open.")
		task.delay(4, function()
			if state and state.reached == room then
				state.cleared[room] = true
				openSeal(room)
			end
		end)
	end
end

local function resetProps()
	closeSeals()
	for _, s in sconces do
		s:SetAttribute("Lit", false)
		;(s:FindFirstChild("SconcePrompt") :: ProximityPrompt).Enabled = false
	end
	for _, b in butterflies do
		b.Parent = props
	end
	if lantern then
		lanternRest(lanternHome())
		lantern:SetAttribute("Radius", Run.LIGHT)
		local l = lantern.PrimaryPart:FindFirstChildOfClass("PointLight")
		if l then
			l.Range = Run.LIGHT
			l.Brightness = 2
		end
	end
	if zones.Gallery then
		Combat.clearZone(zones.Gallery)
	end
	Cistern.reset()
	Mirrors.reset()
	Bloom.reset()
	Heart.reset()
end

function Run.leave(pl: Player, quiet: boolean?)
	if not state then
		return
	end
	local i = table.find(state.party, pl)
	if not i then
		return
	end
	table.remove(state.party, i)
	pl:SetAttribute("SanctumRun", nil)
	if state.holder == pl and lantern then
		local r = rootOf(pl)
		lanternRest(if r then r.Position + Vector3.new(0, 1, 0) else lanternHome())
	end
	if pl.Parent and not quiet then
		task.spawn(travel, pl, wellExit())
	end
	if #state.party == 0 then
		endRun("empty")
	end
end

endRun = function(why: string)
	if not state then
		return
	end
	local s = state
	for _, pl in table.clone(s.party) do
		pl:SetAttribute("SanctumRun", nil)
		if pl.Parent then
			if why == "wipe" or why == "time" then
				Progress.notify(pl, if why == "wipe" then "The party fell for the third time. The Moonwell lifts you home." else "The Moonwell's light runs out. It lifts you home.", "info")
			end
			task.spawn(travel, pl, wellExit())
		end
	end
	for _, c in s.chests do
		for _, d in c:GetDescendants() do
			if d:IsA("ProximityPrompt") then
				handlers[d] = nil
			end
		end
		c:Destroy()
	end
	for _, conn in s.conns do
		conn:Disconnect()
	end
	state = nil
	resetProps()
	for _, a in { "RunActive", "RunStart", "RunRoom", "RunGoal", "RunButterflies", "RunDeaths", "RunResult" } do
		sanctum:SetAttribute(a, nil)
	end
	well:SetAttribute("BusyUntil", nil)
end

local function watchDeath(pl: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	table.insert(state.conns, hum.Died:Connect(function()
		if not (state and inParty(pl)) or state.complete then
			return
		end
		state.deaths += 1
		sanctum:SetAttribute("RunDeaths", state.deaths)
		if state.holder == pl and lantern then
			local r = char:FindFirstChild("HumanoidRootPart") :: BasePart?
			local at = if r then Vector3.new(r.Position.X, L.ORIGIN.Y + 4, r.Position.Z) else lanternHome()
			lanternRest(at)
			Run.say("The Moonlantern falls where its holder fell. Someone take it up!")
		end
		-- a wipe: nobody left standing
		local standing = 0
		for _, o in state.party do
			if rootOf(o) then
				standing += 1
			end
		end
		if standing == 0 then
			state.wipes += 1
			if state.wipes >= Run.WIPES then
				endRun("wipe")
			else
				Run.say(string.format("The party has fallen (%d of %d). You rise again at %s.", state.wipes, Run.WIPES, NAMES[state.reached]))
			end
		end
	end))
end

local function start(party: { Player })
	state = {
		party = party,
		started = workspace:GetServerTimeNow(),
		reached = "Landing",
		cleared = {},
		deaths = 0,
		wipes = 0,
		fails = 0,
		secrets = 0,
		butterflies = 0,
		chests = {},
		conns = {},
		holder = nil,
		lightR = Run.LIGHT,
	}
	resetProps()
	sanctum:SetAttribute("RunActive", true)
	sanctum:SetAttribute("RunStart", state.started)
	sanctum:SetAttribute("RunRoom", NAMES.Landing)
	sanctum:SetAttribute("RunGoal", "Take the Moonlantern from the moonbeam.")
	sanctum:SetAttribute("RunButterflies", 0)
	sanctum:SetAttribute("RunDeaths", 0)
	well:SetAttribute("BusyUntil", state.started + Run.LIMIT)
	for i, pl in party do
		pl:SetAttribute("SanctumRun", true)
		if pl.Character then
			task.spawn(watchDeath, pl, pl.Character)
		end
		table.insert(state.conns, pl.CharacterAdded:Connect(function(char)
			if state and inParty(pl) then
				watchDeath(pl, char)
			end
		end))
		local cf = checkpoint() * CFrame.new((i - (#party + 1) / 2) * 4, 0, 0)
		task.spawn(travel, pl, cf)
	end
	local names = {}
	for _, pl in party do
		table.insert(names, pl.DisplayName)
	end
	Run.say("The Moonwell takes you down: " .. table.concat(names, ", ") .. ". Find the Moonlantern.")
	-- the run's heartbeat
	local myState = state
	task.spawn(function()
		while state == myState do
			task.wait(0.25)
			if state ~= myState then
				break
			end
			local now = workspace:GetServerTimeNow()
			if not state.complete and now - state.started > Run.LIMIT then
				endRun("time")
				break
			end
			for _, pl in table.clone(state.party) do
				if not pl.Parent then
					Run.leave(pl, true)
				else
					local r = rootOf(pl)
					if r then
						local id = roomAt(r.Position)
						if id and ORDER[id] then
							reach(id)
						elseif not L.inside(r.Position, 30) and not state.complete and now - state.started > 3 then
							-- fell out or wandered off: back to the checkpoint
							pl.Character:PivotTo(checkpoint())
							r.AssemblyLinearVelocity = Vector3.zero
						end
					end
				end
			end
			if state ~= myState then
				break
			end
			if state.reached ~= "Landing" and ORDER[state.reached] >= ORDER.Gallery then
				galleryTick()
			end
			if state and ORDER[state.reached] >= ORDER.Cistern then
				Cistern.tick(0.25, function(pl, text)
					Progress.notify(pl, text, "info")
				end)
				if state.reached == "Cistern" and not state.cleared.Cistern then
					sanctum:SetAttribute("RunGoal", Cistern.goal())
				end
			end
			if state then
				dimLantern(0.25)
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
function Run.init(hosted: boolean)
	if not hosted then
		return
	end
	sanctum = workspace:WaitForChild("Sanctum") :: Folder
	props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = sanctum
	for _, r in L.ROOMS do
		if r.id ~= "Heart" then
			seals[r.id] = sealFor(r.id)
		end
	end
	pedestal = buildPedestal()
	if L.anchor("Landing", "Lantern") then
		-- the Rotunda's glowing basin is the pedestal now
		for _, d in pedestal:GetChildren() do
			if d:IsA("BasePart") then
				d.Transparency = 1
				d.CanCollide = false
			end
		end
	end
	lantern = buildLantern()
	lanternRest(lanternHome())
	buildSconces()
	buildButterflies()
	local exit = buildExit()
	well = buildWell()
	well.Parent = workspace

	-- a fallen player rises at the party's last room
	local prevHook = World.spawnHook
	World.spawnHook = function(pl: Player): CFrame?
		if state and inParty(pl) and not state.complete then
			return checkpoint()
		end
		return if prevHook then prevHook(pl) else nil
	end

	on(well.Anchor.WellPrompt, function(pl)
		if state then
			local left = math.max(0, (state.started + Run.LIMIT) - workspace:GetServerTimeNow())
			Progress.notify(pl, string.format("A party is inside the sanctum. The Moonwell wakes again within %d:%02d.", math.floor(left / 60), math.floor(left % 60)), "info")
			return
		end
		local party = { pl }
		for _, o in Players:GetPlayers() do
			local r = rootOf(o)
			if o ~= pl and r and #party < Run.PARTY and ((r.Position - Run.WELL_AT) * Vector3.new(1, 0, 1)).Magnitude < Run.GATHER then
				table.insert(party, o)
			end
		end
		start(party)
	end)

	on(lantern.Orb.LanternPrompt, function(pl)
		if not inParty(pl) or state.holder == pl then
			return
		end
		local had = state.holder
		lanternGive(pl)
		if had then
			Progress.notify(had, pl.DisplayName .. " takes the Moonlantern.", "info")
		end
		if not state.cleared.Landing then
			openSeal("Landing")
			state.cleared.Landing = true
			sanctum:SetAttribute("RunGoal", "Carry the light north into the Gloom Gallery.")
			Run.say("The Moonlantern wakes in your hands, and the seal to the Gallery thins to nothing.")
		end
	end)

	for _, s in sconces do
		on(s:FindFirstChild("SconcePrompt") :: ProximityPrompt, function(pl)
			if not inParty(pl) or s:GetAttribute("Lit") then
				return
			end
			if state.holder ~= pl then
				Progress.notify(pl, "Only the Moonlantern's flame can light it.", "info")
				return
			end
			s:SetAttribute("Lit", true)
			;(s:FindFirstChild("SconcePrompt") :: ProximityPrompt).Enabled = false
			state.lightR = Run.LIGHT -- lighting a lantern rekindles the Moonlantern
		end)
	end

	Cistern.init(sanctum, props)
	for i, crank in Cistern.cranks do
		on(crank:FindFirstChild("CrankPrompt") :: ProximityPrompt, function(pl)
			if not inParty(pl) or not Cistern.active() then
				return
			end
			if Cistern.turn(i, pl) then
				state.cleared.Cistern = true
				task.delay(Cistern.TURN_TIME, function()
					if state and state.cleared.Cistern then
						openSeal("Cistern")
						sanctum:SetAttribute("RunGoal", Cistern.goal())
						Run.say(pl.DisplayName .. " turns the last wheel. The lotus road reaches the moon gate, and the gate opens.")
					end
				end)
			end
		end)
	end

	Mirrors.init(sanctum, props)
	Mirrors.say = function(text: string)
		Run.say(text)
	end
	Mirrors.damage = function(e, amount: number, pl: Player)
		Combat.damageEnemy(e, amount, pl, false, false)
	end
	for i, st in Mirrors.statues do
		for _, spec in { { "TurnRight", -1 }, { "TurnLeft", 1 } } do
			on(st:FindFirstChild(spec[1]) :: ProximityPrompt, function(pl)
				if inParty(pl) and Mirrors.active() then
					Mirrors.turn(i, spec[2], pl)
				end
			end)
		end
	end
	-- the beam is traced ten times a second while the party is in the hall (the run's own loop is slower)
	task.spawn(function()
		while true do
			task.wait(0.1)
			if state and ORDER[state.reached] >= ORDER.Mirrors and not state.complete then
				local ev = Mirrors.tick(0.1)
				if ev == "solved" then
					state.cleared.Mirrors = true
					openSeal("Mirrors")
					Run.say("The Moon Seal fills with light. The glass dancers shatter, and the north door opens.")
				elseif ev == "secret" then
					state.secrets += 1
					Run.say("The hidden star blazes! A mirror door sinks into the floor of the south-east wall.")
					for _, pl in state.party do
						if pl.Parent then
							Progress.addItem(pl, "MoonShard", 3)
							Progress.addCoins(pl, 60)
							Progress.notify(pl, "Secret: the Starglass alcove. 3 Moon Shards, 60 coins.", "reward")
						end
					end
				end
				if state and state.reached == "Mirrors" and not state.cleared.Mirrors then
					local g = Mirrors.goal()
					if sanctum:GetAttribute("RunGoal") ~= g then
						sanctum:SetAttribute("RunGoal", g)
					end
				end
			end
		end
	end)

	-- the Bloom Court: the Lotus Knight and its four bells
	Bloom.init(sanctum, props)
	Bloom.say = function(text: string)
		Run.say(text)
	end
	for i, bell in Bloom.bells do
		on(bell:FindFirstChild("RingPrompt") :: ProximityPrompt, function(pl)
			if inParty(pl) then
				Bloom.ring(i, pl)
			end
		end)
	end
	task.spawn(function()
		while true do
			task.wait(0.2)
			if state and state.reached == "Bloom" and not state.cleared.Bloom then
				if Bloom.tick() == "defeated" then
					state.cleared.Bloom = true
					openSeal("Bloom")
					Run.say("The Lotus Knight kneels one last time and scatters into petals. The vase door opens to the Heart.")
					for _, pl in state.party do
						if pl.Parent then
							Progress.addItem(pl, "MoonShard", 4)
							Progress.addCoins(pl, 120)
							Progress.notify(pl, "The Lotus Knight falls: 4 Moon Shards, 120 coins.", "reward")
						end
					end
				else
					local g = Bloom.goal()
					if sanctum:GetAttribute("RunGoal") ~= g then
						sanctum:SetAttribute("RunGoal", g)
					end
				end
			end
		end
	end)

	-- the Moonwell Heart: Nocturne and its four Moonfire braziers
	Heart.init(sanctum, props, sanctum:FindFirstChild("Boss") :: ObjectValue?)
	Heart.say = function(text: string)
		Run.say(text)
	end
	for i, b in Heart.braziers do
		on(b:FindFirstChild("LightPrompt") :: ProximityPrompt, function(pl)
			if inParty(pl) then
				Heart.light(i, pl)
			end
		end)
	end
	task.spawn(function()
		while true do
			task.wait(0.2)
			if state and state.reached == "Heart" and not state.complete then
				if Heart.tick() == "defeated" then
					Run.say("Nocturne folds its wings and falls into the moonwell. The light comes back to the Heart.")
					for _, pl in state.party do
						if pl.Parent then
							Progress.addItem(pl, "MoonShard", 6)
							Progress.addItem(pl, "NocturneScale", 1)
							Progress.addCoins(pl, 250)
							Progress.notify(pl, "Nocturne falls: 6 Moon Shards, a Nocturne Scale, 250 coins.", "reward")
						end
					end
					complete()
				elseif Heart.active() then
					local g = Heart.goal()
					if sanctum:GetAttribute("RunGoal") ~= g then
						sanctum:SetAttribute("RunGoal", g)
					end
				end
			end
		end
	end)

	for _, b in butterflies do
		on((b.PrimaryPart :: BasePart).ButterflyPrompt, function(pl)
			if not inParty(pl) or b.Parent ~= props then
				return
			end
			b.Parent = nil
			state.butterflies += 1
			sanctum:SetAttribute("RunButterflies", state.butterflies)
			Run.say(string.format("%s caught a spirit butterfly! (%d of %d)", pl.DisplayName, state.butterflies, #BUTTERFLY_SPOTS))
		end)
	end

	on((exit:FindFirstChild("Stone") :: BasePart).ExitPrompt, function(pl)
		if inParty(pl) then
			Run.leave(pl)
		end
	end)

	Players.PlayerRemoving:Connect(function(pl)
		if state and inParty(pl) then
			Run.leave(pl, true)
		end
	end)

	-- Studio playtests drive the live run through this (a fresh require in a test is a different copy)
	if game:GetService("RunService"):IsStudio() then
		local dev = Instance.new("BindableFunction")
		dev.Name = "SanctumDev"
		dev.OnInvoke = function(cmd: string, ...)
			local fn = Run[cmd]
			return if fn then fn(...) else nil
		end
		dev.Parent = game:GetService("ServerStorage")
	end
end

-- dev hook for playtests: start a run for these players at once
Run.devStart = function(party: { Player })
	if state then
		endRun("dev")
	end
	start(party)
end
Run.devClear = function()
	if zones.Gallery then
		Combat.clearZone(zones.Gallery)
	end
end
Run.cistern = function()
	return Cistern.stats()
end
Run.cisternSet = function(a: number, b: number, c: number)
	Cistern.devSet(a, b, c)
end
Run.devEnd = function()
	endRun("dev")
end
-- dev (the Bloom Court): set the knight's health to a fraction, ring bell i as this player, read the fight
Run.bloomHp = function(frac: number)
	return Bloom.devHp(frac)
end
Run.bloomRing = function(pl: Player, i: number)
	return Bloom.ring(i, pl)
end
Run.bloom = function()
	return Bloom.stats()
end
Run.bloomKill = function(pl: Player)
	return Bloom.devKill(pl)
end
-- dev (the Moonwell Heart): Nocturne's health, light brazier i as this player, read the fight, kill it
Run.heartHp = function(frac: number)
	return Heart.devHp(frac)
end
Run.heartLight = function(pl: Player, i: number)
	return Heart.light(i, pl)
end
Run.heart = function()
	return Heart.stats()
end
Run.heartKill = function(pl: Player)
	return Heart.devKill(pl)
end
Run.mirrors = function()
	return Mirrors.stats()
end
Run.mirrorsSet = function(facings: { number })
	Mirrors.devSet(facings)
end
Run.mirrorsTurn = function(pl: Player, i: number, dir: number)
	return Mirrors.turn(i, dir, pl)
end
Run.state = function()
	if not state then
		return nil
	end
	local party = {}
	for _, pl in state.party do
		table.insert(party, pl.Name)
	end
	return { party = party, reached = state.reached, deaths = state.deaths, wipes = state.wipes, butterflies = state.butterflies, holder = state.holder and state.holder.Name, complete = state.complete, grade = state.grade, gallery = state.gallery and { wave = state.gallery.wave, alive = #state.gallery.alive, done = state.gallery.done, lit = state.gallery.lit } }
end
-- dev: act as if this player used a prompt ("lantern", "sconce" i, "butterfly" i, "exit", "chest" id)
Run.devPrompt = function(pl: Player, what: string, i: any)
	local target: ProximityPrompt? = nil
	if what == "lantern" then
		target = lantern and lantern.Orb.LanternPrompt
	elseif what == "sconce" then
		target = sconces[i] and sconces[i]:FindFirstChild("SconcePrompt") :: ProximityPrompt
	elseif what == "butterfly" then
		target = butterflies[i] and butterflies[i].PrimaryPart:FindFirstChild("ButterflyPrompt") :: ProximityPrompt
	elseif what == "exit" then
		target = props.ExitStone.Stone.ExitPrompt
	elseif what == "chest" then
		local c = props:FindFirstChild("Chest_" .. i)
		target = c and c.Box.ChestPrompt
	elseif what == "well" then
		target = well.Anchor.WellPrompt
	elseif what == "crank" then
		local c = Cistern.cranks[i]
		target = c and c:FindFirstChild("CrankPrompt") :: ProximityPrompt
	end
	local fn = target and handlers[target]
	if not fn then
		return false
	end
	fn(pl)
	return true
end

return Run
