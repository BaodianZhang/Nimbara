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

return W
