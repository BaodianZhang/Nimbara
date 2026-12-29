-- Floating islands: terrain sculpting, layout of set pieces, player-placed build pieces.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local HomeIsland = require(script.Parent.HomeIsland)

local Terrain = workspace.Terrain
local IslandService = {}

local islandsFolder = workspace:FindFirstChild("Islands") or Instance.new("Folder")
islandsFolder.Name = "Islands"
islandsFolder.Parent = workspace

local slots: { [number]: any } = {} -- slot -> island record
local byPlayer: { [Player]: any } = {}
-- Plain callbacks (not BindableEvents: those deep-copy tables, and the island record must stay shared).
local spawnedHandlers, expandedHandlers = {}, {}
function IslandService.onSpawned(fn)
	table.insert(spawnedHandlers, fn)
end
function IslandService.onExpanded(fn)
	table.insert(expandedHandlers, fn)
end

-- Fixed local positions (relative to the island's centre on the grass surface).
local LAYOUT = {
	spawn = Vector3.new(0, 0, 4),
	heart = Vector3.new(0, 0, -12),
	market = Vector3.new(14, 0, 9),
	sign = Vector3.new(5, 0, 12),
	pen = Vector3.new(-17, 0, -19),
	penRadius = 8,
	workbench = Vector3.new(13, 0, -13),
	gate = Vector3.new(14, 0, 24),
}
local PLOT_POSITIONS = {}
for c = 0, 3 do
	for r = 0, 2 do
		table.insert(PLOT_POSITIONS, Vector3.new(-7.5 - c * 7.5, 0, 6 + r * 7.5))
	end
end
table.sort(PLOT_POSITIONS, function(a, b)
	return a.Magnitude < b.Magnitude
end)
IslandService.PlotPositions = PLOT_POSITIONS

function IslandService.slotCenter(slot: number): Vector3
	local ang = (slot - 1) / Config.MaxSlots * math.pi * 2
	return Vector3.new(math.cos(ang) * Config.SlotRingRadius, Config.IslandTopY, math.sin(ang) * Config.SlotRingRadius)
end

---------------------------------------------------------------------------------------------------
-- Terrain
local function sculpt(center: Vector3, radius: number, seed: number)
	local rng = Random.new(seed)
	-- (capped: a big island's underside would otherwise reach the cloud sea and the terrain clears)
	local depth = math.min(radius * 1.5, 104)
	local layers = math.floor(depth / 4)
	-- body: stacked, shrinking, jittered layers give a rough inverted mountain
	for i = 1, layers do
		local t = i / layers
		local y = -7 - t * depth
		local r = radius * 0.96 * (1 - t) ^ 1.35 + 2
		local mat = if t < 0.25 then Enum.Material.Ground elseif t < 0.6 then Enum.Material.Rock else Enum.Material.Slate
		local jitter = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * r * 0.08
		Terrain:FillCylinder(CFrame.new(center + Vector3.new(0, y, 0) + jitter), 5, r, mat)
		local lumps = math.clamp(math.floor(r / 6), 1, 8)
		for k = 1, lumps do
			local a = rng:NextNumber(0, math.pi * 2)
			local lr = math.min(rng:NextNumber(3, 7), r * 0.6)
			local p = center + Vector3.new(math.cos(a) * r * 0.85, y - 1, math.sin(a) * r * 0.85)
			Terrain:FillBall(p, lr, if rng:NextNumber() < 0.3 then Enum.Material.Basalt else mat)
		end
		if i % 6 == 0 then
			task.wait()
		end
	end
	-- dangling stalactites under the rim
	for _ = 1, math.floor(radius / 4) do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(0.25, 0.8) * radius
		-- start just inside the body's underside at this distance from the centre
		local t = math.clamp(1 - (d / (radius * 0.96)) ^ (1 / 1.35), 0, 1)
		local top = center + Vector3.new(math.cos(a) * d, -7 - t * depth + 2, math.sin(a) * d)
		local len = rng:NextNumber(10, 30)
		local r0 = rng:NextNumber(3, 5)
		for s = 0, 4 do
			local f = s / 4
			Terrain:FillBall(top - Vector3.new(0, len * f, 0), math.max(1.5, r0 * (1 - f * 0.8)), Enum.Material.Rock)
		end
	end
	-- soil under the lawn, then the lawn itself
	Terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -7, 0)), 6, radius * 0.98, Enum.Material.Ground)
	Terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -2.5, 0)), 5, radius, Enum.Material.Grass)
	-- uneven coastline: earthy lumps around the rim
	local steps = math.floor(radius * 0.7)
	for k = 1, steps do
		local a = k / steps * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local rr = radius * rng:NextNumber(0.93, 1.03)
		local br = rng:NextNumber(4, 6.5)
		local p = center + Vector3.new(math.cos(a) * rr, -br - 0.5, math.sin(a) * rr)
		Terrain:FillBall(p, br, if rng:NextNumber() < 0.5 then Enum.Material.Ground else Enum.Material.Rock)
	end
end
IslandService.sculpt = sculpt

-- Wipes an island's terrain. A round wipe (just past the biggest island's rim) rather than a square
-- one, so it never bites into a neighbouring island such as the Thornwild.
local function clearTerrain(center: Vector3, square: boolean?)
	if square then
		Terrain:FillBlock(CFrame.new(center + Vector3.new(0, -60, 0)), Vector3.new(200, 200, 200), Enum.Material.Air)
	else
		-- (from the cloud sea's ceiling at y 40 up to 70 above the lawn: the hill and anything left over above it)
		Terrain:FillCylinder(CFrame.new(center + Vector3.new(0, -45, 0)), 230, Config.Tiers[#Config.Tiers].radius + 18, Enum.Material.Air)
	end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { Terrain }

-- Ground height under a point, looking through tree canopies (LeafyGrass voxels).
-- LeafyGrass is both tree canopy (air underneath) and forest-floor turf (solid all the way down):
-- look down the voxel column under the hit to tell which (remembered per cell and height)
local leafyFloor = {}
local function isLeafyFloor(hit: Vector3): boolean
	local key = string.format("%d,%d,%d", math.floor(hit.X / 4), math.floor(hit.Z / 4), math.floor(hit.Y))
	local known = leafyFloor[key]
	if known ~= nil then
		return known
	end
	local top = hit.Y - 2
	local bottom = math.max(Config.IslandTopY - 6, top - 24)
	local floor = true
	if top > bottom then
		local region = Region3.new(Vector3.new(hit.X - 1, bottom, hit.Z - 1), Vector3.new(hit.X + 1, top, hit.Z + 1)):ExpandToGrid(4)
		local _, occ = Terrain:ReadVoxels(region, 4)
		for x = 1, occ.Size.X do
			for y = 1, occ.Size.Y do
				for z = 1, occ.Size.Z do
					if occ[x][y][z] < 0.3 then
						floor = false
					end
				end
			end
		end
	end
	leafyFloor[key] = floor
	return floor
end

function IslandService.groundAt(pos: Vector3): Vector3
	local from = Vector3.new(pos.X, Config.IslandTopY + 30, pos.Z)
	for _ = 1, 6 do
		local res = workspace:Raycast(from, Vector3.new(0, Config.IslandTopY - 40 - from.Y, 0), rayParams)
		if not res then
			break
		end
		if res.Material ~= Enum.Material.LeafyGrass or isLeafyFloor(res.Position) then
			return res.Position
		end
		from = res.Position - Vector3.new(0, 1, 0)
	end
	return Vector3.new(pos.X, Config.IslandTopY, pos.Z)
end

-- Repaint the lawn (grass voxels only): dirt paths, tilled farm soil and a cobbled ring around the Heart.
local function paintDisc(center: Vector3, localPos: Vector3, radius: number, mat: Enum.Material)
	local c = center + localPos
	for x = -radius, radius, 4 do
		for z = -radius, radius, 4 do
			if x * x + z * z <= radius * radius + 4 then
				local p = c + Vector3.new(x, 0, z)
				local region = Region3.new(p - Vector3.new(2, 8, 2), p + Vector3.new(2, 2, 2)):ExpandToGrid(4)
				Terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, mat)
			end
		end
	end
end

local function paintLine(center: Vector3, a: Vector3, b: Vector3, width: number, mat: Enum.Material)
	local steps = math.max(1, math.ceil((b - a).Magnitude / 3))
	for s = 0, steps do
		paintDisc(center, a:Lerp(b, s / steps), width, mat)
	end
end

local function paintGrounds(island)
	local c = island.center
	local tierDef = Config.Tiers[island.data.island.tier]
	local dirt, cobble = Enum.Material.Ground, Enum.Material.Cobblestone
	paintDisc(c, LAYOUT.heart, 7, cobble)
	paintLine(c, LAYOUT.spawn, LAYOUT.heart, 2, cobble)
	paintLine(c, LAYOUT.spawn, LAYOUT.market + Vector3.new(-4, 0, 0), 2, dirt)
	paintLine(c, LAYOUT.spawn, Vector3.new(tierDef.radius - 8, 0, -4), 2, dirt)
	paintLine(c, LAYOUT.spawn, LAYOUT.pen + Vector3.new(6, 0, 6), 2, dirt)
	paintLine(c, LAYOUT.heart + Vector3.new(6, 0, 0), LAYOUT.workbench + Vector3.new(-3, 0, 2), 2, dirt)
	paintDisc(c, LAYOUT.workbench, 5, dirt)
	for idx = 1, tierDef.plots do
		paintDisc(c, PLOT_POSITIONS[idx], 5, dirt)
	end
	-- winding paths out to each of the island's places (HomeIsland)
	for _, path in HomeIsland.paths(island) do
		local a, m, b = path[1], path[2], path[3]
		local steps = math.max(2, math.ceil(((m - a).Magnitude + (b - m).Magnitude) / 3))
		for s = 0, steps do
			local t = s / steps
			local p = a * (1 - t) ^ 2 + m * 2 * t * (1 - t) + b * t * t
			paintDisc(c, p, 1, dirt) -- one voxel wide: a footpath through the grass
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Resource node placement: fixed candidate lists per island, so nodes keep their spots on expansion.
local function inExclusion(p: Vector3, radius: number, tree: boolean?): boolean
	if p.Magnitude > radius - 7 then
		return true
	end
	if tree and p.X < 4 and p.X > -45 and p.Z > -6 and p.Z < 35 then
		return true -- keep canopies off the farm field
	end
	local checks = {
		{ LAYOUT.spawn, 8 },
		{ LAYOUT.heart, 8 },
		{ LAYOUT.market, 8 },
		{ LAYOUT.sign, 5 },
		{ LAYOUT.pen, LAYOUT.penRadius + 4 },
		{ LAYOUT.workbench, 9 },
		{ LAYOUT.gate, 9 },
	}
	for _, c in checks do
		if (p - c[1]).Magnitude < c[2] then
			return true
		end
	end
	if p.X < -3 and p.X > -38 and p.Z > 1 and p.Z < 28 then
		return true -- farm field
	end
	if p.X > 20 and math.abs(p.Z + 4) < 6 then
		return true -- dock approach
	end
	return false
end

---------------------------------------------------------------------------------------------------
local function prompt(parent: Instance, action: string, object: string, hold: number, kind: string)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = 11
	p.RequiresLineOfSight = false
	p:SetAttribute("Kind", kind)
	p.Parent = parent
	return p
end
IslandService.prompt = prompt

local function world(island, localPos: Vector3): Vector3
	return island.center + localPos
end
IslandService.world = world

-- the island's places, for its map: { { name, pos (world), key } } (only the ones its tier has unlocked)
function IslandService.places(island)
	local out = {}
	for id, z in HomeIsland.ZONES do
		local at = HomeIsland.zone(island, id)
		if at then
			table.insert(out, { name = z.name, pos = IslandService.groundAt(island.center + at), key = "home:" .. id })
		end
	end
	return out
end

function IslandService.radius(island): number
	return Config.Tiers[island.data.island.tier].radius
end

local function buildDock(island)
	local old = island.folder.Features:FindFirstChild("Dock")
	if old then
		old:Destroy()
	end
	if island.pool then -- the island grew: drain the old pool before the dock moves out
		Terrain:FillCylinder(island.pool.cf, 6, island.pool.radius + 2, Enum.Material.Air)
	end
	local r = IslandService.radius(island)
	local start = IslandService.groundAt(world(island, Vector3.new(r - 8, 0, -4)))
	local cf = CFrame.new(start + Vector3.new(0, 0.5, 0))
	local dock = Models.dock(island.folder.Features, cf, 16)
	local p = prompt(dock.PrimaryPart, "Cast Line", "Cloud Sea Fishing", 0, "Fish")
	p.MaxActivationDistance = 9
	island.dock = dock
	-- a pool of cloud water hangs below the end of the dock, cupped in billows of cloud (Models.dock)
	local poolCF = cf * CFrame.new(Models.DockPool.X, Models.DockPool.Y, Models.DockPool.Z)
	Terrain:FillCylinder(poolCF, 4, Models.DockPoolRadius, Enum.Material.Water)
	local waterParams = RaycastParams.new()
	waterParams.FilterType = Enum.RaycastFilterType.Include
	waterParams.FilterDescendantsInstances = { Terrain }
	waterParams.IgnoreWater = false
	local hit = workspace:Raycast(poolCF.Position + Vector3.new(-3, 8, 0), Vector3.new(0, -16, 0), waterParams)
	island.pool = {
		cf = poolCF,
		radius = Models.DockPoolRadius,
		surface = if hit then hit.Position else poolCF.Position + Vector3.new(0, 2, 0),
		dockCF = cf * CFrame.new(12, 3.5, 0),
	}
end

-- Cloud water: pale sky-blue, clear and calm. Roblox has no planar reflections, so the nearest thing is terrain
-- water's own reflection: small slow waves keep the mirrored sky and trees crisp instead of broken up, and a little
-- more see-through so pond floors, koi and lily stems still show (lighting pass, 2026-12-28).
Terrain.WaterColor = Color3.fromRGB(66, 124, 166) -- a deeper blue base so mirrored sky, trees and lily pads read clearly (lighting r33)
Terrain.WaterTransparency = 0.4
Terrain.WaterReflectance = 0.8
Terrain.WaterWaveSize = 0.18
Terrain.WaterWaveSpeed = 6

-- The cloud sea far below every island: an ocean of cloud water, seen through thin drifting mist.
-- Its surface (y 36) sits under every terrain clear (which reach down to y 40), so islands
-- being built or removed never cut holes in it. Falling players are rescued long before it.
local SEA_TOP, SEA_SIZE = 36, 4096
function IslandService.buildSea()
	local step = 1024
	for x = -SEA_SIZE / 2, SEA_SIZE / 2 - step, step do
		for z = -SEA_SIZE / 2, SEA_SIZE / 2 - step, step do
			Terrain:FillBlock(CFrame.new(x + step / 2, SEA_TOP - 4, z + step / 2), Vector3.new(step, 8, step), Enum.Material.Water)
			task.wait()
		end
	end
	-- the old flat cloud sheets are retired (their straight edges showed against the water)
	local sheets = workspace:FindFirstChild("CloudSea")
	if sheets then
		for _, p in sheets:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
				p.Transparency = 1
			end
		end
	end
	-- banks of cloud drifting low over the water, so the sea reads as made of sky
	local banks = Instance.new("Folder")
	banks.Name = "CloudBanks"
	local rng = Random.new(2024)
	local puff = { Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	for _ = 1, 46 do
		local a = rng:NextNumber(0, math.pi * 2)
		local d = rng:NextNumber(120, 1500)
		local c = Vector3.new(math.cos(a) * d, SEA_TOP + rng:NextNumber(4, 30), math.sin(a) * d)
		local span = rng:NextNumber(40, 110)
		for _ = 1, rng:NextInteger(4, 8) do
			local o = Vector3.new(rng:NextNumber(-0.5, 0.5) * span, rng:NextNumber(-2, 6), rng:NextNumber(-0.3, 0.3) * span)
			local w = rng:NextNumber(0.3, 0.6) * span
			local p = Models.blob(banks, CFrame.new(c + o), Vector3.new(w, w * rng:NextNumber(0.28, 0.42), w * rng:NextNumber(0.6, 0.9)), puff)
			p.Color = Color3.fromRGB(250, 252, 255):Lerp(Color3.fromRGB(206, 218, 240), rng:NextNumber() * 0.7)
		end
	end
	banks.Parent = workspace
end

-- Someone swimming in a dock pool is lifted back onto the dock.
function IslandService.poolRescue(pos: Vector3): CFrame?
	for _, island in slots do
		local pool = island.pool
		if pool then
			local d = pos - pool.cf.Position
			if Vector3.new(d.X, 0, d.Z).Magnitude < pool.radius + 3 and math.abs(d.Y) < 10 then
				return pool.dockCF
			end
		end
	end
	return nil
end

local function spawnNodes(island)
	local tierDef = Config.Tiers[island.data.island.tier]
	local trees, rocks = HomeIsland.treeSpots(island), HomeIsland.rockSpots(island)
	-- (tierDef.trees / rocks cap the count, in the order the spots are listed: the orchard and hill fill first)
	trees = table.move(trees, 1, math.min(#trees, tierDef.trees), 1, {})
	rocks = table.move(rocks, 1, math.min(#rocks, tierDef.rocks), 1, {})
	island.nodes = island.nodes or {}
	for _, t in trees do
		if not island.nodes[t.id] then
			island.nodes[t.id] = { id = t.id, kind = "Tree", rich = math.random() < Config.Gather.Tree.richChance, pos = IslandService.groundAt(world(island, t.pos)), seed = island.seed + math.round(t.pos.X * 31 + t.pos.Z * 7) }
			IslandService.growNode(island, island.nodes[t.id])
		end
	end
	for _, r in rocks do
		if not island.nodes[r.id] then
			island.nodes[r.id] = { id = r.id, kind = "Rock", ore = r.ore, rich = math.random() < Config.Gather.Rock.richChance, pos = IslandService.groundAt(world(island, r.pos)), seed = island.seed + math.round(r.pos.Z * 3 + r.pos.X * 11) }
			IslandService.growNode(island, island.nodes[r.id])
		end
	end
end

-- The island's scenery (HomeIsland.dress): Blender trees, bushes, rocks, grass, flowers and the props of each
-- place. Rebuilt on expansion; nothing lands on a built cell, the village's set pieces, a path or the farm.
local grassParams = RaycastParams.new()
grassParams.FilterType = Enum.RaycastFilterType.Include
grassParams.FilterDescendantsInstances = { Terrain }
local function decorate(island)
	local folder = island.folder:FindFirstChild("Scenery")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Scenery"
	local g = Config.GridSize
	local radius = IslandService.radius(island)
	-- free(p, r, solid): open lawn (grass, not path, soil or stone), no build piece within r, and for something
	-- solid also clear of the village's set pieces and the farm field
	local function free(p: Vector3, r: number, solid: boolean): boolean
		local hit = workspace:Raycast(island.center + p + Vector3.new(0, 30, 0), Vector3.new(0, -50, 0), grassParams)
		if not hit or (hit.Material ~= Enum.Material.Grass and hit.Material ~= Enum.Material.LeafyGrass) then
			return false
		end
		if solid and inExclusion(p, radius + 40) then
			return false
		end
		local reach = math.ceil((r + 1) / g)
		local ci, cj = math.round(p.X / g), math.round(p.Z / g)
		for di = -reach, reach do
			for dj = -reach, reach do
				if island.cells[(ci + di) .. ",0," .. (cj + dj)] then
					return false
				end
			end
		end
		return true
	end
	HomeIsland.dress(island, folder, free, IslandService.groundAt)
	folder.Parent = island.folder
end

-- Removes scenery around a build cell so pieces never clip through bushes.
local function clearSceneryAt(island, i: number, j: number)
	local folder = island.folder:FindFirstChild("Scenery")
	if not folder then
		return
	end
	for _, m in folder:GetChildren() do
		local si, sj = string.match(m:GetAttribute("Cell") or "", "^(-?%d+),(-?%d+)$")
		if si and math.abs(tonumber(si) - i) <= 1 and math.abs(tonumber(sj) - j) <= 1 then
			m:Destroy()
		end
	end
end

-- (Re)creates a node's model in its full state.
function IslandService.growNode(island, node)
	if node.model then
		node.model:Destroy()
	end
	if node.stub then
		node.stub:Destroy()
		node.stub = nil
	end
	node.depleted = false
	local rich = if node.rich then "Rich " else ""
	if node.kind == "Tree" then
		-- a Blender oak or maple (HomeIsland), drawn on each client; no terrain canopy any more
		local m = HomeIsland.treeModel(island.folder.Nodes, node.pos, Random.new(node.seed))
		node.model = m
		node.blobs = nil
		m:SetAttribute("Label", rich .. "Sky Oak")
	else
		local m = HomeIsland.rockModel(island.folder.Nodes, node.pos, Random.new(node.seed), node.ore)
		node.model = m
		m:SetAttribute("Label", rich .. (if node.ore then "Glimmer Rock" else "Cloudstone Rock"))
	end
	if node.rich then
		-- rich nodes glitter so they are worth seeking out
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 230, 140))
		pe.LightEmission = 1
		pe.Size = NumberSequence.new(0.45, 0)
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Rate = 8
		pe.Speed = NumberRange.new(0.5, 1.5)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Parent = node.model.PrimaryPart
	end
	-- cut with the sword (see Harvest): the client lights up the nearest one and shows its health
	local cfg = Config.Gather[if node.kind == "Rock" and node.ore then "OreRock" else node.kind]
	node.hp = cfg.hp
	node.model:SetAttribute("HP", cfg.hp)
	node.model:SetAttribute("MaxHP", cfg.hp)
	node.model:SetAttribute("Kind", node.kind)
	node.model:SetAttribute("NodeId", node.id)
	node.model:SetAttribute("Rich", node.rich == true)
end

function IslandService.depleteNode(island, node)
	node.depleted = true
	if node.kind == "Tree" and node.blobs then
		for _, b in node.blobs do
			Terrain:FillBall(b[1], b[2] + 1, Enum.Material.Air)
		end
		node.stub = Models.stump(island.folder.Nodes, node.pos)
	else
		node.stub = Models.rubble(island.folder.Nodes, node.pos, Random.new(7))
	end
	node.model:Destroy()
	node.model = nil
end


local function buildFeatures(island)
	local f = island.folder.Features
	local heartPos = IslandService.groundAt(world(island, LAYOUT.heart))
	local heart = Models.heart(f, CFrame.new(heartPos))
	prompt(heart.PrimaryPart, "Open", "Island Heart", 0, "Heart")

	local mPos = IslandService.groundAt(world(island, LAYOUT.market))
	local stall = Models.stall(f, CFrame.lookAt(mPos, Vector3.new(island.center.X, mPos.Y, island.center.Z)) * CFrame.Angles(0, math.rad(180), 0))
	prompt(stall.PrimaryPart, "Trade", "Market", 0, "Market")

	local sPos = IslandService.groundAt(world(island, LAYOUT.sign))
	Models.signpost(f, CFrame.lookAt(sPos, sPos + Vector3.new(0, 0, 1)), island.owner.DisplayName .. "'s Island")

	local penPos = IslandService.groundAt(world(island, LAYOUT.pen))
	Models.penFence(f, penPos, LAYOUT.penRadius)
	local hut = Models.part(f, { Name = "PenHitbox", Size = Vector3.new(3, 4, 3), CFrame = CFrame.new(penPos + Vector3.new(LAYOUT.penRadius * math.cos(3 / 14 * math.pi * 2 + 0.22), 2, LAYOUT.penRadius * math.sin(3 / 14 * math.pi * 2 + 0.22))), Transparency = 1, CanCollide = false })
	prompt(hut, "Adopt", "Creature Pen", 0, "Pen")
	local wPos = IslandService.groundAt(world(island, LAYOUT.workbench))
	local bench = Models.workbench(f, CFrame.lookAt(wPos, Vector3.new(island.center.X, wPos.Y, island.center.Z)) * CFrame.Angles(0, math.pi, 0))
	prompt(bench.PrimaryPart, "Craft", "Workbench", 0, "Workbench")
	-- the Sky Gate: the way off the island, to the Sky Plaza or a friend's island
	local gPos = IslandService.groundAt(world(island, LAYOUT.gate))
	local gate = Models.portal(f, CFrame.lookAt(gPos, Vector3.new(island.center.X, gPos.Y, island.center.Z)), Color3.fromRGB(255, 214, 140), "Sky Gate")
	gate.Name = "SkyGate"
	-- a faint sky-blue veil you can see through; at 0.6 the bloom still turned it into a white blob (lighting r25)
	for _, d in gate:GetDescendants() do
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon and d.Transparency > 0.2 then
			d.Color = Color3.fromRGB(110, 170, 255)
			d.Transparency = 0.82
		elseif d.Name == "Keystone" then
			d.Color = Color3.fromRGB(214, 168, 96) -- soft gold, so the bloom doesn't blow it out
		end
	end
	local gp = prompt(gate.PrimaryPart, "Travel", "Sky Gate", 0, "IslandGate")
	gp.MaxActivationDistance = 12
	-- a lantern post beside each landmark so the island reads at night
	for _, at in { heartPos, mPos, wPos, penPos + (island.center - penPos) * Vector3.new(1, 0, 1).Unit * (LAYOUT.penRadius - 5) } do
		local inward = ((island.center - at) * Vector3.new(1, 0, 1)).Unit
		local side = inward:Cross(Vector3.yAxis)
		local spot = IslandService.groundAt(at + inward * 5 + side * 3.5)
		local lantern = Models.buildPiece("Lantern", CFrame.lookAt(spot + Vector3.new(0, 2, 0), spot + Vector3.new(0, 2, 0) + side))
		lantern.Name = "Lantern"
		lantern.Parent = f
	end
	buildDock(island)
end

---------------------------------------------------------------------------------------------------
-- Build pieces
local function cellKey(i, k, j)
	return i .. "," .. k .. "," .. j
end

function IslandService.cellCFrame(island, i: number, k: number, j: number, r: number): CFrame
	local g = Config.GridSize
	return CFrame.new(island.center + Vector3.new(i * g, Config.GroundOffset + k * g + g / 2, j * g)) * CFrame.Angles(0, r * math.pi / 2, 0)
end

-- Floors live in their own key space ("f:i,k,j") so furniture can stand in the same cell.
local function pieceKey(id: string, i, k, j): string
	return (if Config.BuildById[id].kind == "floor" then "f:" else "") .. cellKey(i, k, j)
end

local function spawnPiece(island, id: string, i, k, j, r)
	local piece = Models.buildPiece(id, IslandService.cellCFrame(island, i, k, j, r))
	local key = pieceKey(id, i, k, j)
	piece:SetAttribute("Cell", key)
	piece:SetAttribute("R", r)
	piece:SetAttribute("K", k)
	island.cells[key] = piece
	if Config.BuildById[id].tall then
		island.cells[cellKey(i, k + 1, j)] = piece
	end
	if id == "Door" then
		local p = prompt(piece.PrimaryPart, "Open", "Door", 0, "Door")
		p.MaxActivationDistance = 8
	end
	piece.Parent = island.folder.Builds
	return piece
end

-- Rebuilds the neighbour-aware trim of the piece whose base cell is (i, k, j).
local function refreshTrim(island, i: number, k: number, j: number)
	local piece = island.cells[cellKey(i, k, j)]
	if not piece or piece:GetAttribute("Cell") ~= cellKey(i, k, j) then
		return
	end
	local r = piece:GetAttribute("R") or 0
	Models.trim(piece, piece.Name, IslandService.cellCFrame(island, i, k, j, r), r, k, function(di, dk, dj)
		local n = island.cells[cellKey(i + di, k + dk, j + dj)]
		if n and n ~= piece then
			return n.Name, n:GetAttribute("R")
		end
		return nil
	end)
end

local NEIGHBOURS = { { 0, 0, 0 }, { 1, 0, 0 }, { -1, 0, 0 }, { 0, 1, 0 }, { 0, -1, 0 }, { 0, 0, 1 }, { 0, 0, -1 } }
local function refreshAround(island, i: number, k: number, j: number, tall: boolean?)
	for h = 0, if tall then 1 else 0 do
		for _, o in NEIGHBOURS do
			refreshTrim(island, i + o[1], k + h + o[2], j + o[3])
		end
	end
end

-- Doors can be opened by anyone (visitors too).
function IslandService.toggleDoor(prompt: ProximityPrompt)
	local piece = prompt.Parent and prompt.Parent.Parent
	if piece and piece:IsA("Model") then
		local open = Models.toggleDoor(piece)
		prompt.ActionText = if open then "Close" else "Open"
	end
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include

function IslandService.place(player: Player, id: string, i: number, k: number, j: number, r: number)
	local island = byPlayer[player]
	if not island then
		return false, "No island"
	end
	local def = Config.BuildById[id]
	if not def then
		return false, "Unknown piece"
	end
	for _, v in { i, k, j, r } do
		if type(v) ~= "number" or v ~= math.floor(v) or math.abs(v) > 64 then
			return false, "Bad cell"
		end
	end
	r %= 4
	local data = island.data
	local tierDef = Config.Tiers[data.island.tier]
	if Progress.level(player, "Building") < def.level then
		return false, "Requires Building level " .. def.level
	end
	if #data.island.blocks >= tierDef.maxBuild then
		return false, "Build limit reached - expand your island"
	end
	local height = if def.tall then 2 else 1
	if k < 0 or k + height - 1 > Config.BuildMaxHeightCells then
		return false, "Too high"
	end
	local g = Config.GridSize
	if Vector2.new(i * g, j * g).Magnitude > tierDef.radius - 3 then
		return false, "Outside your island"
	end
	if HomeIsland.reserved(island, Vector3.new(i * g, 0, j * g)) then
		return false, "Keep this spot wild"
	end
	local f = island.folder
	overlap.FilterDescendantsInstances = { f.Features, f.Nodes, f.Plots, f.Creatures }
	for h = 0, height - 1 do
		if island.cells[pieceKey(id, i, k + h, j)] then
			return false, "Space taken"
		end
		local cf = IslandService.cellCFrame(island, i, k + h, j, 0)
		if #workspace:GetPartBoundsInBox(cf, Vector3.new(3.4, 3.4, 3.4), overlap) > 0 then
			return false, "Something is in the way"
		end
	end
	if not Progress.take(player, def.cost) then
		return false, "Not enough materials"
	end
	spawnPiece(island, id, i, k, j, r)
	refreshAround(island, i, k, j, def.tall)
	clearSceneryAt(island, i, j)
	table.insert(data.island.blocks, table.concat({ id, i, k, j, r }, "|"))
	data.stats.placed += 1
	Progress.addXP(player, "Building", def.xp)
	Progress.challenge(player, "place", 1)
	return true
end

function IslandService.remove(player: Player, key: string)
	local island = byPlayer[player]
	if not island or type(key) ~= "string" then
		return false, "No island"
	end
	local piece = island.cells[key]
	if not piece then
		return false, "Nothing there"
	end
	key = piece:GetAttribute("Cell") -- the base cell of tall pieces
	local blocks = island.data.island.blocks
	for idx, entry in blocks do
		local id, i, k, j = string.match(entry, "^(%w+)|(-?%d+)|(-?%d+)|(-?%d+)|")
		if id and Config.BuildById[id] and pieceKey(id, i, k, j) == key then
			table.remove(blocks, idx)
			local def = Config.BuildById[id]
			for item, n in def.cost do
				Progress.addItem(player, item, n)
			end
			break
		end
	end
	piece:Destroy()
	local bi, bk, bj = string.match(key, "(-?%d+),(-?%d+),(-?%d+)$")
	bi, bk, bj = tonumber(bi), tonumber(bk), tonumber(bj)
	local tall = Config.BuildById[piece.Name] and Config.BuildById[piece.Name].tall
	island.cells[key] = nil
	if tall then
		island.cells[cellKey(bi, bk + 1, bj)] = nil
	end
	refreshAround(island, bi, bk, bj, tall)
	Progress.push(player)
	return true
end

---------------------------------------------------------------------------------------------------
function IslandService.get(player: Player)
	return byPlayer[player]
end

function IslandService.all()
	return byPlayer
end

function IslandService.spawnCFrame(island): CFrame
	local p = IslandService.groundAt(world(island, LAYOUT.spawn)) + Vector3.new(0, 4, 0)
	return CFrame.lookAt(p, world(island, LAYOUT.heart) + Vector3.new(0, 4, 0))
end

function IslandService.create(player: Player, data)
	local slot
	for s = 1, Config.MaxSlots do
		if not slots[s] then
			slot = s
			break
		end
	end
	if not slot then
		return nil
	end
	local center = IslandService.slotCenter(slot)
	local folder = Instance.new("Folder")
	folder.Name = "Island_" .. slot
	folder:SetAttribute("OwnerId", player.UserId)
	folder:SetAttribute("OwnerName", player.DisplayName)
	folder:SetAttribute("Center", center)
	for _, n in { "Features", "Nodes", "Plots", "Creatures", "Builds" } do
		local sub = Instance.new("Folder")
		sub.Name = n
		sub.Parent = folder
	end
	local island = {
		slot = slot,
		center = center,
		owner = player,
		data = data,
		folder = folder,
		seed = player.UserId % 2147483 + 12345,
		cells = {},
		nodes = {},
	}
	slots[slot] = island
	byPlayer[player] = island
	folder.Parent = islandsFolder

	clearTerrain(center)
	sculpt(center, Config.Tiers[data.island.tier].radius, island.seed)
	HomeIsland.shape(island)
	paintGrounds(island)
	buildFeatures(island)
	spawnNodes(island)
	-- restore saved build pieces in small batches
	local count = 0
	for _, entry in data.island.blocks do
		local id, i, k, j, r = string.match(entry, "^(%w+)|(-?%d+)|(-?%d+)|(-?%d+)|(%d+)$")
		if id and Config.BuildById[id] and not island.cells[pieceKey(id, i, k, j)] then
			spawnPiece(island, id, tonumber(i), tonumber(k), tonumber(j), tonumber(r))
			count += 1
			if count % 80 == 0 then
				task.wait()
			end
		end
	end
	count = 0
	for key, piece in island.cells do
		if piece:GetAttribute("Cell") == key and piece.Name ~= "Floor" then
			local i, k, j = string.match(key, "^(-?%d+),(-?%d+),(-?%d+)$")
			refreshTrim(island, tonumber(i), tonumber(k), tonumber(j))
			count += 1
			if count % 80 == 0 then
				task.wait()
			end
		end
	end
	decorate(island)
	for _, fn in spawnedHandlers do
		fn(player, island)
	end
	return island
end

function IslandService.expand(player: Player)
	local island = byPlayer[player]
	if not island then
		return false, "Expand your island from its Island Heart, at home"
	end
	local data = island.data
	local nextTier = Config.Tiers[data.island.tier + 1]
	if not nextTier then
		return false, "Your island is fully expanded"
	end
	if Progress.level(player, "Building") < nextTier.level then
		return false, "Requires Building level " .. nextTier.level
	end
	if data.shards < nextTier.shards or data.coins < nextTier.coins then
		return false, string.format("Needs %d Sky Shards and %d coins", nextTier.shards, nextTier.coins)
	end
	data.shards -= nextTier.shards
	data.coins -= nextTier.coins
	data.island.tier += 1
	island.folder:SetAttribute("Tier", data.island.tier)
	sculpt(island.center, nextTier.radius, island.seed)
	HomeIsland.shape(island)
	paintGrounds(island)
	buildDock(island)
	spawnNodes(island)
	decorate(island)
	for _, fn in expandedHandlers do
		fn(player, island)
	end
	Progress.addXP(player, "Building", 40 * data.island.tier)
	Progress.notify(player, string.format("Your island grew! Radius %d, %d farm plots, %d build pieces.", nextTier.radius, nextTier.plots, nextTier.maxBuild), "level")
	Progress.push(player)
	return true
end

function IslandService.destroy(player: Player)
	local island = byPlayer[player]
	if not island then
		return
	end
	byPlayer[player] = nil
	island.folder:Destroy()
	clearTerrain(island.center)
	slots[island.slot] = nil
end

-- Central plaza where the game's spawn sits; the Hub module fills it with the shared attractions.
function IslandService.buildPlaza()
	local center = Vector3.new(0, Config.IslandTopY, 0)
	clearTerrain(center, true)
	sculpt(center, Config.Hub.Radius, 999)
	local folder = Instance.new("Folder")
	folder.Name = "Plaza"
	folder.Parent = workspace
	local spawn = workspace:FindFirstChildOfClass("SpawnLocation")
	if spawn then
		spawn.CFrame = CFrame.new(IslandService.groundAt(center + Vector3.new(0, 0, 18)) + Vector3.new(0, 0.5, 0))
		spawn.Transparency = 1
		spawn.CanCollide = false
		local decal = spawn:FindFirstChildOfClass("Decal")
		if decal then
			decal.Transparency = 1
		end
	end
	local sp = IslandService.groundAt(center + Vector3.new(7, 0, 24))
	Models.signpost(folder, CFrame.lookAt(sp, Vector3.new(center.X, sp.Y, center.Z)), "Sky Plaza")
	for k = 1, 6 do
		local a = k / 6 * math.pi * 2
		local p = IslandService.groundAt(center + Vector3.new(math.cos(a) * 18, 0, math.sin(a) * 18))
		Models.buildPiece("Lantern", CFrame.new(p + Vector3.new(0, 2, 0)) * CFrame.Angles(0, -a, 0)).Parent = folder
	end
	return center
end

return IslandService
