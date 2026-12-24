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

return W
