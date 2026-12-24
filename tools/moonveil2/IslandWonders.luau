-- IslandWonders: builds the interactive places of a Moonveil island in Edit (task 021).
-- Physical, collidable structures made of Parts (detailed: planks with gaps, round piles, rope wraps,
-- a lantern with a paper shade), plus invisible markers the game reads at run time:
--   Wonders/KoiPond     (Part)  where the koi swim: Radius, Count, SurfaceY attributes
--   Wonders/KoiDock     (Model) the feeding dock; FeedPoint (Attachment) is where food lands
-- The client dresses markers with MeshForge meshes (koi); the server adds the prompts.
--
--   local W = require(NimbaraDev.IslandWonders)
--   W.koiDock(root, landPoint, towardWater, waterY)
--   W.koiPond(root, centre, radius, count)
--   W.hollow(root, {centre, singing, trail, decoCount})   -- the hidden grotto's markers and lights

local W = {}

local rng = Random.new(77)
local WOOD = Color3.fromRGB(122, 88, 62)
local WOOD_DARK = Color3.fromRGB(86, 62, 46)
local WOOD_WET = Color3.fromRGB(70, 56, 46)
local ROPE = Color3.fromRGB(196, 170, 120)

local function part(parent, name, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.Wood
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function vary(c: Color3, amt: number): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV(h, math.clamp(s + rng:NextNumber(-amt, amt) * 0.5, 0, 1), math.clamp(v + rng:NextNumber(-amt, amt), 0, 1))
end

-- a round pile driven into the lake bed, with a rope wrap near the top and a darker wet band
local function pile(parent, top: Vector3, bottomY: number, r: number)
	local len = top.Y - bottomY
	local mid = Vector3.new(top.X, (top.Y + bottomY) / 2, top.Z)
	local p = part(parent, "Pile", Vector3.new(len, r * 2, r * 2), CFrame.new(mid) * CFrame.Angles(0, 0, math.pi / 2), vary(WOOD_DARK, 0.04), Enum.Material.Wood, Enum.PartType.Cylinder)
	-- the cut top, slightly paler and domed
	part(parent, "PileCap", Vector3.new(0.25, r * 2 - 0.1, r * 2 - 0.1), CFrame.new(top + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2), vary(Color3.fromRGB(150, 118, 86), 0.03), Enum.Material.Wood, Enum.PartType.Cylinder)
	-- rope: three turns of slightly thicker rings
	for k = 0, 2 do
		part(parent, "Rope", Vector3.new(0.18, r * 2 + 0.22, r * 2 + 0.22), CFrame.new(top - Vector3.new(0, 0.55 + k * 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(k * 0.3, 0, 0), ROPE, Enum.Material.Fabric, Enum.PartType.Cylinder).CanCollide = false
	end
	return p
end

-- Feeding dock: from the shore (`land`, on the ground) out over the water along `dir` (flat).
function W.koiDock(root: Instance, land: Vector3, dir: Vector3, waterY: number, length: number?)
	dir = Vector3.new(dir.X, 0, dir.Z).Unit
	local folder = root:FindFirstChild("Wonders") or Instance.new("Folder")
	folder.Name = "Wonders"
	folder.Parent = root
	local old = folder:FindFirstChild("KoiDock")
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "KoiDock"
	local deckY = waterY + 1.15
	length = length or 22
	local width = 6
	local base = CFrame.lookAt(Vector3.new(land.X, deckY, land.Z), Vector3.new(land.X, deckY, land.Z) + dir)
	-- deck planks across the dock, small gaps, each a little different
	local planks = Instance.new("Model")
	planks.Name = "Deck"
	planks.Parent = m
	local n = math.floor(length / 0.95)
	for i = 0, n - 1 do
		local z = -(i + 0.5) * (length / n)
		local cf = base * CFrame.new(rng:NextNumber(-0.05, 0.05), 0, z) * CFrame.Angles(rng:NextNumber(-0.008, 0.008), rng:NextNumber(-0.012, 0.012), 0)
		part(planks, "Plank", Vector3.new(width + rng:NextNumber(-0.15, 0.15), 0.32, length / n - 0.14), cf, vary(WOOD, 0.06))
	end
	-- two stringers under the planks
	for _, x in { -width / 2 + 0.6, width / 2 - 0.6 } do
		part(m, "Stringer", Vector3.new(0.5, 0.6, length), base * CFrame.new(x, -0.46, -length / 2), WOOD_DARK)
	end
	-- piles: pairs every 6 studs, standing in the water into the bed
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	rp.IgnoreWater = true
	for k = 1, math.floor(length / 6) do
		for _, x in { -width / 2 + 0.35, width / 2 - 0.35 } do
			local top = (base * CFrame.new(x, 0.35, -length + 0.5 + (k - 1) * 6)).Position
			local hit = workspace:Raycast(top, Vector3.new(0, -30, 0), rp)
			local bottom = if hit then hit.Position.Y - 1.5 else waterY - 6
			pile(m, top, bottom, 0.42)
		end
	end
	-- low railing along the left side with round posts and a rail, open on the right for feeding
	local rail = Instance.new("Model")
	rail.Name = "Railing"
	rail.Parent = m
	local nPost = math.floor((length - 3) / 5) + 1
	for k = 0, nPost - 1 do
		local cf = base * CFrame.new(-width / 2 + 0.3, 1.25, -1.5 - k * 5)
		part(rail, "Post", Vector3.new(2.2, 0.36, 0.36), cf * CFrame.Angles(0, 0, math.pi / 2), WOOD_DARK, Enum.Material.Wood, Enum.PartType.Cylinder)
		part(rail, "PostCap", Vector3.new(0.42, 0.42, 0.42), cf * CFrame.new(0, 1.15, 0), WOOD, Enum.Material.Wood, Enum.PartType.Ball)
	end
	local railLen = (nPost - 1) * 5 + 0.4
	part(rail, "Rail", Vector3.new(0.3, 0.3, railLen), base * CFrame.new(-width / 2 + 0.3, 2.1, -1.5 - railLen / 2 + 0.2), WOOD)
	-- end of the dock: a lantern post with a hanging paper lantern (soft, warm, not bright)
	local postCf = base * CFrame.new(width / 2 - 0.5, 0, -length + 0.6)
	part(m, "LanternPost", Vector3.new(5.6, 0.4, 0.4), postCf * CFrame.new(0, 2.8, 0) * CFrame.Angles(0, 0, math.pi / 2), WOOD_DARK, Enum.Material.Wood, Enum.PartType.Cylinder)
	part(m, "LanternArm", Vector3.new(0.26, 0.26, 2.2), postCf * CFrame.new(0, 5.3, 0.9), WOOD_DARK)
	local lanternAt = postCf * CFrame.new(0, 4.3, 1.8)
	part(m, "LanternCord", Vector3.new(0.06, 0.9, 0.06), lanternAt * CFrame.new(0, 0.6, 0), Color3.fromRGB(40, 30, 26), Enum.Material.Fabric).CanCollide = false
	local shade = part(m, "LanternShade", Vector3.new(1.05, 1.2, 1.05), lanternAt, Color3.fromRGB(255, 214, 160), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	shade.CanCollide = false
	shade.Transparency = 0.08
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 1.15, 1)
	mesh.Parent = shade
	for _, dy in { 0.62, -0.62 } do
		part(m, "LanternRim", Vector3.new(0.12, 0.62, 0.62), lanternAt * CFrame.new(0, dy, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(60, 40, 32), Enum.Material.Wood, Enum.PartType.Cylinder).CanCollide = false
	end
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 196, 140)
	glow.Range = 16
	glow.Brightness = 0.9
	glow.Shadows = true
	glow.Parent = shade
	-- a lidded wooden bucket of koi food by the open edge
	local bucketAt = base * CFrame.new(width / 2 - 1.1, 0.16 + 0.55, -length + 3.2)
	part(m, "Bucket", Vector3.new(1.1, 1.0, 1.0), bucketAt * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(140, 104, 70), Enum.Material.Wood, Enum.PartType.Cylinder)
	for _, dy in { 0.32, -0.32 } do
		part(m, "Hoop", Vector3.new(0.1, 1.07, 1.07), bucketAt * CFrame.new(0, dy, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(70, 66, 62), Enum.Material.Metal, Enum.PartType.Cylinder).CanCollide = false
	end
	local food = part(m, "Food", Vector3.new(0.12, 0.86, 0.86), bucketAt * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(196, 150, 86), Enum.Material.Sand, Enum.PartType.Cylinder)
	food.CanCollide = false
	local scoop = part(m, "Scoop", Vector3.new(0.1, 0.1, 1.2), bucketAt * CFrame.new(0.2, 0.75, 0) * CFrame.Angles(0.5, 0.4, 0), WOOD, Enum.Material.Wood)
	scoop.CanCollide = false
	-- where food is thrown: out past the end of the dock, over open, deep water clear of the piles
	local feed = Instance.new("Attachment")
	feed.Name = "FeedPoint"
	feed.Parent = food
	feed.WorldPosition = (base * CFrame.new(0, 0, -length - 5)).Position * Vector3.new(1, 0, 1) + Vector3.new(0, waterY, 0)
	m.PrimaryPart = planks:FindFirstChild("Plank")
	m.Parent = folder
	return m
end

function W.koiPond(root: Instance, centre: Vector3, radius: number, count: number)
	local folder = root:FindFirstChild("Wonders") or Instance.new("Folder")
	folder.Name = "Wonders"
	folder.Parent = root
	local old = folder:FindFirstChild("KoiPond")
	if old then
		old:Destroy()
	end
	local p = Instance.new("Part")
	p.Name = "KoiPond"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = centre
	p:SetAttribute("Radius", radius)
	p:SetAttribute("Count", count)
	p:SetAttribute("SurfaceY", centre.Y)
	p.Parent = folder
	return p
end

-------------------------------------------------------------------------------------------- lanterns
local STONE = Color3.fromRGB(150, 152, 146)
local STONE_DARK = Color3.fromRGB(112, 116, 112)
local MOSS = Color3.fromRGB(92, 120, 74)

local function cyl(parent, name, r: number, h: number, at: CFrame, col: Color3, mat, collide: boolean?)
	local p = part(parent, name, Vector3.new(h, r * 2, r * 2), at * CFrame.Angles(0, 0, math.pi / 2), col, mat or Enum.Material.Slate, Enum.PartType.Cylinder)
	p.CanCollide = collide ~= false
	return p
end

local function ellipsoid(parent, name, size: Vector3, at: CFrame, col: Color3, mat)
	local p = part(parent, name, size, at, col, mat or Enum.Material.Slate, Enum.PartType.Ball)
	local sm = Instance.new("SpecialMesh")
	sm.MeshType = Enum.MeshType.Sphere
	p.Size = Vector3.one * math.max(size.X, size.Y, size.Z)
	sm.Scale = size / p.Size.X
	sm.Parent = p
	p.CanCollide = false
	return p
end

-- A spirit lantern: weathered stone, about 6.5 studs tall, seated on the ground with a moss collar.
-- Stepped plinth, ringed shaft, a cushion platform, a firebox with corner posts, lattice and paper
-- screens on two sides (open on the others so the flame shows), a curved roof with upturned corners and
-- a jewel finial. The flame (Neon "Flame", "FlameLight") is off until it is lit.
function W.spiritLantern(parent: Instance, ground: Vector3, yaw: number, name: string)
	local m = Instance.new("Model")
	m.Name = name
	local base = CFrame.new(ground) * CFrame.Angles(0, yaw, 0)
	local function tint(c)
		return vary(c, 0.04)
	end
	-- moss collar, half sunk, then the stepped plinth (sunk 0.15 so it never floats on a slope)
	cyl(m, "Moss", 1.9, 0.3, base * CFrame.new(0, 0.02, 0), MOSS, Enum.Material.Grass, false)
	local plinth = cyl(m, "Plinth", 1.6, 0.65, base * CFrame.new(0, 0.18, 0), tint(STONE_DARK))
	cyl(m, "Step", 1.25, 0.4, base * CFrame.new(0, 0.7, 0), tint(STONE))
	-- shaft with two carved rings
	cyl(m, "Shaft", 0.46, 2.3, base * CFrame.new(0, 2.05, 0), tint(STONE))
	cyl(m, "Ring", 0.56, 0.14, base * CFrame.new(0, 1.35, 0), tint(STONE_DARK), nil, false)
	cyl(m, "Ring", 0.56, 0.14, base * CFrame.new(0, 2.75, 0), tint(STONE_DARK), nil, false)
	-- the platform the firebox stands on: a cushion with a flat slab
	ellipsoid(m, "Cushion", Vector3.new(2.3, 0.6, 2.3), base * CFrame.new(0, 3.25, 0), tint(STONE))
	part(m, "Platform", Vector3.new(1.9, 0.26, 1.9), base * CFrame.new(0, 3.5, 0), tint(STONE_DARK), Enum.Material.Slate)
	-- firebox: four corner posts, a floor, a lintel ring, lattice + paper on front and back
	local fb = base * CFrame.new(0, 4.25, 0)
	for _, c in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		part(m, "Post", Vector3.new(0.26, 1.25, 0.26), fb * CFrame.new(c[1] * 0.72, 0, c[2] * 0.72), tint(STONE), Enum.Material.Slate)
	end
	part(m, "Lintel", Vector3.new(1.8, 0.2, 1.8), fb * CFrame.new(0, 0.72, 0), tint(STONE_DARK), Enum.Material.Slate)
	for _, side in { 1, -1 } do
		local scr = part(m, "Paper", Vector3.new(1.18, 1.05, 0.05), fb * CFrame.new(0, -0.02, side * 0.7), Color3.fromRGB(244, 230, 200), Enum.Material.SmoothPlastic)
		scr.Transparency = 0.35
		scr.CanCollide = false
		-- lattice: two uprights and two bars over the paper
		for _, x in { -0.3, 0.3 } do
			part(m, "Lattice", Vector3.new(0.06, 1.05, 0.06), fb * CFrame.new(x, -0.02, side * 0.73), tint(STONE_DARK), Enum.Material.Slate).CanCollide = false
		end
		for _, y in { -0.25, 0.25 } do
			part(m, "Lattice", Vector3.new(1.18, 0.06, 0.06), fb * CFrame.new(0, y, side * 0.73), tint(STONE_DARK), Enum.Material.Slate).CanCollide = false
		end
	end
	-- the flame: a soft teardrop, unlit until a player lights it
	local flame = ellipsoid(m, "Flame", Vector3.new(0.42, 0.62, 0.42), fb * CFrame.new(0, -0.1, 0), Color3.fromRGB(255, 196, 120), Enum.Material.Neon)
	flame.Transparency = 1
	local light = Instance.new("PointLight")
	light.Name = "FlameLight"
	light.Color = Color3.fromRGB(255, 190, 130)
	light.Range = 14
	light.Brightness = 0.9
	light.Shadows = true
	light.Enabled = false
	light.Parent = flame
	-- roof: a broad curved cap with a rim, four upturned corner curls, a neck and a jewel finial
	local roof = base * CFrame.new(0, 5.1, 0)
	part(m, "RoofRim", Vector3.new(2.7, 0.18, 2.7), roof * CFrame.new(0, -0.06, 0), tint(STONE_DARK), Enum.Material.Slate)
	-- a low sweeping lower roof and a smaller upper tier: a lantern's silhouette, not a dome
	ellipsoid(m, "Roof", Vector3.new(2.9, 0.62, 2.9), roof * CFrame.new(0, 0.12, 0), tint(STONE))
	ellipsoid(m, "RoofUpper", Vector3.new(1.55, 0.55, 1.55), roof * CFrame.new(0, 0.42, 0), tint(STONE))
	for k = 0, 3 do
		local a = math.pi / 4 + k * math.pi / 2
		local at = roof * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.06, -1.72) * CFrame.Angles(math.rad(38), 0, 0)
		ellipsoid(m, "Curl", Vector3.new(0.3, 0.24, 0.66), at, tint(STONE))
	end
	cyl(m, "Neck", 0.2, 0.3, roof * CFrame.new(0, 0.78, 0), tint(STONE_DARK), nil, false)
	cyl(m, "NeckRing", 0.3, 0.1, roof * CFrame.new(0, 0.92, 0), tint(STONE), nil, false)
	ellipsoid(m, "Finial", Vector3.new(0.46, 0.66, 0.46), roof * CFrame.new(0, 1.22, 0), tint(STONE))
	m.PrimaryPart = plinth
	m:SetAttribute("Lit", false)
	m.Parent = parent
	return m
end

-- The moon altar where the Moonbloom blessing is received: a round dais with a low rim, a moonstone
-- held in a carved cradle, and a ring of small stones. The stone glows only during the Moonbloom.
function W.moonAltar(root: Instance, ground: Vector3, yaw: number)
	local folder = root:FindFirstChild("Wonders") or Instance.new("Folder")
	folder.Name = "Wonders"
	folder.Parent = root
	local old = folder:FindFirstChild("MoonAltar")
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "MoonAltar"
	local base = CFrame.new(ground) * CFrame.Angles(0, yaw, 0)
	cyl(m, "Moss", 3.9, 0.3, base * CFrame.new(0, 0.02, 0), MOSS, Enum.Material.Grass, false)
	local dais = cyl(m, "Dais", 3.5, 0.6, base * CFrame.new(0, 0.18, 0), STONE_DARK)
	cyl(m, "DaisTop", 3.2, 0.3, base * CFrame.new(0, 0.55, 0), STONE)
	for k = 0, 11 do
		local a = k * math.pi * 2 / 12
		local at = base * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.85, -2.85)
		ellipsoid(m, "RimStone", Vector3.new(0.7, 0.45, 0.55), at, vary(STONE, 0.05))
	end
	cyl(m, "Pedestal", 0.65, 1.6, base * CFrame.new(0, 1.5, 0), STONE)
	cyl(m, "PedestalRing", 0.78, 0.16, base * CFrame.new(0, 2.25, 0), STONE_DARK, nil, false)
	-- cradle: three curved prongs holding the moonstone
	for k = 0, 2 do
		local a = k * math.pi * 2 / 3
		local at = base * CFrame.Angles(0, a, 0) * CFrame.new(0, 2.65, -0.42) * CFrame.Angles(math.rad(-20), 0, 0)
		ellipsoid(m, "Prong", Vector3.new(0.22, 0.75, 0.3), at, STONE_DARK)
	end
	local stone = ellipsoid(m, "Moonstone", Vector3.new(0.85, 1.05, 0.85), base * CFrame.new(0, 3.0, 0), Color3.fromRGB(200, 214, 240), Enum.Material.Glass)
	stone.Transparency = 0.15
	local glow = Instance.new("PointLight")
	glow.Name = "StoneLight"
	glow.Color = Color3.fromRGB(196, 210, 255)
	glow.Range = 18
	glow.Brightness = 0
	glow.Parent = stone
	m.PrimaryPart = dais
	m.Parent = folder
	return m
end

---------------------------------------------------------------------------------------------- hollow
-- Moonlit Hollow: the hidden grotto behind the waterfall (cut with CaveCarve). Only invisible markers and
-- lights are made here; the client dresses them with MeshForge meshes (crystal clusters, the lotus altar)
-- and the server runs the crystal song (MoonveilWonders).
--   Wonders/Hollow (Model)
--     Zone      Part (invisible, no collision): the chamber, for the discovery and the mote particles
--     Altar     Part: invisible collision proxy, Forge = "lotusAltar"; Pearl (Attachment) at the pearl
--     Singing   Folder of Crystal1..4: collision proxies, Forge = "crystal", Palette, Seed, Size, Note
--     Glow      Folder of decorative clusters on the walls and ceiling (no collision), Forge = "crystal"
--     Trail     Folder of tiny clusters along the tunnel floor, a breadcrumb from the falls
-- Every marker's CFrame has its UpVector along the growth direction; the mesh is built with its base at
-- the marker's position.
local HOLLOW_LIGHT = Color3.fromRGB(150, 182, 255)

local function terrainParams()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { workspace.Terrain }
	p.IgnoreWater = true
	return p
end

-- a CFrame at `pos` whose UpVector is `up`, spun by `yaw` round it
local function upFrame(pos: Vector3, up: Vector3, yaw: number): CFrame
	up = up.Unit
	local ref = if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	local right = ref:Cross(up).Unit
	local back = right:Cross(up).Unit
	return CFrame.fromMatrix(pos, right, up, back) * CFrame.Angles(0, yaw, 0)
end

local function marker(parent: Instance, name: string, cf: CFrame, size: Vector3, collide: boolean)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = collide
	p.CastShadow = false
	p.Parent = parent
	return p
end

local function glowLight(parent: Instance, colour: Color3, brightness: number, range: number, shadows: boolean?)
	local l = Instance.new("PointLight")
	l.Color = colour
	l.Brightness = brightness
	l.Range = range
	l.Shadows = shadows == true
	l.Parent = parent
	return l
end

-- opts: centre (a point on the chamber floor), singing = { {Vector3, palette} x4 }, entrance (a point in
-- the tunnel mouth), decoCount, seed
function W.hollow(root: Instance, opts)
	local folder = root:FindFirstChild("Wonders") or Instance.new("Folder")
	folder.Name = "Wonders"
	folder.Parent = root
	local old = folder:FindFirstChild("Hollow")
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = "Hollow"
	m.Parent = folder
	local r = Random.new(opts.seed or 21)
	local tp = terrainParams()
	local function floorAt(p: Vector3): RaycastResult?
		return workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), tp)
	end
	local placed: { Vector3 } = {}
	local function clear(p: Vector3, d: number): boolean
		for _, q in placed do
			if (q - p).Magnitude < d then
				return false
			end
		end
		return true
	end

	-- zone: the chamber's box
	local c = opts.centre
	local zone = marker(m, "Zone", CFrame.new(c + Vector3.new(0, 7, 0)), opts.zoneSize or Vector3.new(22, 15, 28), false)
	zone.CanQuery = false
	-- the client shows the place's name when someone walks in (MoonveilWonders.client area cards)
	zone:SetAttribute("AreaName", opts.areaName or "Moonlit Hollow")
	zone:SetAttribute("AreaSub", opts.areaSub or "where the falls keep their secret")
	-- licensed library loop (Pro Sound Effects "Water Cave Trickle", reverberant) + cave reverb
	zone:SetAttribute("Ambience", opts.ambience or "rbxassetid://9120505101")
	zone:SetAttribute("AmbienceVolume", opts.ambienceVolume or 0.32)
	zone:SetAttribute("AmbientReverb", opts.reverb or "Cave")
	-- slow luminous motes drifting in the still air
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "Motes"
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Rate = 5
	motes.Lifetime = NumberRange.new(7, 11)
	motes.Speed = NumberRange.new(0.15, 0.5)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = Vector3.new(0, 0.05, 0)
	motes.Drag = 0.4
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.16), NumberSequenceKeypoint.new(0.8, 0.12), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.25), NumberSequenceKeypoint.new(0.75, 0.35), NumberSequenceKeypoint.new(1, 1) })
	motes.Color = ColorSequence.new(Color3.fromRGB(180, 214, 255), Color3.fromRGB(214, 190, 255))
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Parent = zone

	-- altar
	local hit = floorAt(c)
	local base = if hit then hit.Position else c
	local altar = marker(m, "Altar", CFrame.new(base + Vector3.new(0, 1.4, 0)), Vector3.new(3.4, 2.8, 3.4), true)
	altar:SetAttribute("Forge", "lotusAltar")
	altar:SetAttribute("Size", 4.2)
	altar:SetAttribute("BaseY", base.Y - 0.15)
	local pearl = Instance.new("Attachment")
	pearl.Name = "Pearl"
	pearl.WorldPosition = base + Vector3.new(0, 3.42 - 0.15, 0)
	pearl.Parent = altar
	local pearlLight = glowLight(altar, Color3.fromRGB(236, 230, 255), 0, 16, true)
	pearlLight.Name = "PearlLight"
	-- a soft overhead fill so the room reads even before anything is lit (not a spotlight on the altar)
	local fill = marker(m, "Fill", CFrame.new(base + Vector3.new(0, 10, 0)), Vector3.one, false)
	fill.CanQuery = false
	glowLight(fill, HOLLOW_LIGHT, 0.45, 22)
	placed[#placed + 1] = base

	-- the four singing crystals, each its own note and colour
	local singing = Instance.new("Folder")
	singing.Name = "Singing"
	singing.Parent = m
	for i, s in opts.singing do
		local h = floorAt(s[1])
		local at = if h then h.Position else s[1]
		local up = if h then (h.Normal * 0.35 + Vector3.yAxis * 0.65).Unit else Vector3.yAxis
		local size = 4.4 + r:NextNumber(-0.3, 0.4)
		local cf = upFrame(at - Vector3.new(0, 0.25, 0), up, r:NextNumber(0, math.pi * 2))
		local p = marker(singing, "Crystal" .. i, cf * CFrame.new(0, size * 0.32, 0), Vector3.new(size * 0.7, size * 0.64, size * 0.7), true)
		p:SetAttribute("Forge", "crystal")
		p:SetAttribute("Palette", s[2])
		p:SetAttribute("Seed", 100 + i * 7)
		p:SetAttribute("Size", size)
		p:SetAttribute("Note", i)
		p:SetAttribute("BaseOffset", -size * 0.32)
		local glow = W.CRYSTAL_GLOW[s[2]] or HOLLOW_LIGHT
		local l = glowLight(p, glow, 0.7, 11)
		l.Name = "Glow"
		placed[#placed + 1] = at
	end

	-- decorative clusters on walls and ceiling: rays from the middle of the room
	local glowF = Instance.new("Folder")
	glowF.Name = "Glow"
	glowF.Parent = m
	local eye = base + Vector3.new(0, 6, 0)
	local made, tries = 0, 0
	local palettes = opts.decoPalettes or { "moon", "moon", "moon", "violet", "jade" }
	while made < (opts.decoCount or 16) and tries < 400 do
		tries += 1
		local a = r:NextNumber(0, math.pi * 2)
		local el = r:NextNumber(-0.25, 1.2)
		local d = Vector3.new(math.cos(a), el, math.sin(a)).Unit
		local h = workspace:Raycast(eye, d * 40, tp)
		if h and h.Position.Y > base.Y + 1.5 and clear(h.Position, 4.2) and (h.Position - eye).Magnitude < 16 then
			local size = r:NextNumber(1.4, 3.0)
			local pal = palettes[r:NextInteger(1, #palettes)]
			local p = marker(glowF, "Cluster", upFrame(h.Position - h.Normal * 0.3, h.Normal, r:NextNumber(0, math.pi * 2)), Vector3.one * 0.5, false)
			p.CanQuery = false
			p:SetAttribute("Forge", "crystal")
			p:SetAttribute("Palette", pal)
			p:SetAttribute("Seed", 300 + made)
			p:SetAttribute("Size", size)
			-- light only some of them: enough to model the walls, few enough to stay cheap
			if made % 3 == 0 then
				glowLight(p, W.CRYSTAL_GLOW[pal] or HOLLOW_LIGHT, 0.55, 9)
			end
			placed[#placed + 1] = h.Position
			made += 1
		end
	end

	-- big clusters growing where the walls meet the floor: a crystal garden round the room's edge
	-- never in the way: keep the tunnel (the trail) clear and stay inside the chamber's zone
	for _, q in opts.trail or {} do
		placed[#placed + 1] = q
	end
	local function inZone(q: Vector3): boolean
		local lp = zone.CFrame:PointToObjectSpace(q)
		local hz = zone.Size / 2
		return math.abs(lp.X) < hz.X - 1 and math.abs(lp.Z) < hz.Z - 1
	end
	local made2, tries2 = 0, 0
	while made2 < (opts.edgeCount or 8) and tries2 < 300 do
		tries2 += 1
		local a = r:NextNumber(0, math.pi * 2)
		local d = Vector3.new(math.cos(a), -0.08, math.sin(a)).Unit
		local h = workspace:Raycast(base + Vector3.new(0, 1.6, 0), d * 30, tp)
		if h and clear(h.Position, 5) and (h.Position - base).Magnitude > 6.5 then
			-- step back from the wall onto the floor, then seat the cluster on it, leaning out of the wall
			local foot = floorAt(h.Position + h.Normal * 1.2 + Vector3.new(0, 2, 0))
			if foot and inZone(foot.Position) and clear(foot.Position, 5.5) then
				local size = r:NextNumber(3.2, 5.2)
				local pal = palettes[r:NextInteger(1, #palettes)]
				local up = (Vector3.yAxis * 0.7 + Vector3.new(h.Normal.X, 0, h.Normal.Z).Unit * 0.45).Unit
				-- big enough to walk into, so it gets a solid proxy round the crystals' core (the mesh itself
				-- never collides); the marker sits at the proxy's centre and BaseOffset leads back to the foot
				local cf = upFrame(foot.Position - Vector3.new(0, 0.3, 0), up, r:NextNumber(0, math.pi * 2))
				local p = marker(glowF, "Edge", cf * CFrame.new(0, size * 0.3, 0), Vector3.new(size * 0.62, size * 0.6, size * 0.62), true)
				p:SetAttribute("Forge", "crystal")
				p:SetAttribute("Palette", pal)
				p:SetAttribute("Seed", 400 + made2)
				p:SetAttribute("Size", size)
				p:SetAttribute("BaseOffset", -size * 0.3)
				if made2 % 2 == 0 then
					glowLight(p, W.CRYSTAL_GLOW[pal] or HOLLOW_LIGHT, 0.6, 10)
				end
				placed[#placed + 1] = foot.Position
				made2 += 1
			end
		end
	end

	-- breadcrumbs along the tunnel floor: small clusters every few studs, alternating sides
	if opts.trail then
		local tf = Instance.new("Folder")
		tf.Name = "Trail"
		tf.Parent = m
		for i, q in opts.trail do
			local h = floorAt(q)
			if h then
				local p = marker(tf, "Cluster", upFrame(h.Position - Vector3.new(0, 0.15, 0), (h.Normal + Vector3.yAxis).Unit, r:NextNumber(0, 6.28)), Vector3.one * 0.5, false)
				p.CanQuery = false
				p:SetAttribute("Forge", "crystal")
				p:SetAttribute("Palette", "moon")
				p:SetAttribute("Seed", 500 + i)
				p:SetAttribute("Size", r:NextNumber(0.9, 1.4))
				if i % 2 == 1 then
					glowLight(p, HOLLOW_LIGHT, 0.4, 7)
				end
			end
		end
	end
	return m
end

-- light colours that match MeshRecipes.CRYSTAL[...].glow (kept here so the server side needs no MeshForge)
W.CRYSTAL_GLOW = {
	moon = Color3.fromRGB(150, 182, 255),
	violet = Color3.fromRGB(196, 160, 255),
	jade = Color3.fromRGB(130, 236, 214),
	rose = Color3.fromRGB(255, 170, 206),
	amber = Color3.fromRGB(255, 206, 130),
}

return W
