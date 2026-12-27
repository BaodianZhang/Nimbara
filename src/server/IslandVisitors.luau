--!strict
-- Island visitors: Moonveil's friendly residents drop by a player's home island now and then.
--   * Blush Fox: visits any island; rests in the meadow, the grove, the orchard or (tier 4+) the Fox Shrine.
--   * Gardenback: comes once the owner has built 20 pieces; rests by the Lily Pond, the meadow or the bamboo.
-- A visit lasts about 6 minutes. The visitor arrives in a puff of petals, rests, turns to watch the nearest
-- player and now and then hops to another spot in its place. "Greet" it once per visit for a small gift;
-- the greeting also records it in the Field Journal. Templates come from ServerStorage.MoonveilCast (the
-- client's MobDress dresses them by name, as it does on Moonveil; visitors carry the "IslandVisitor" tag).
--
-- IslandVisitors.start(player, island)   called for every home island when it spawns (IslandService.onSpawned)
-- Studio tests: set the island folder's VisitNow attribute to a kind ("BlushFox") to start a visit at once

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Hunts = require(script.Parent.Hunts)
local Config = require(game:GetService("ReplicatedStorage").Nimbara.Config)
local HomeIsland = require(script.Parent.HomeIsland)

local IslandVisitors = {}

local rng = Random.new()

local VISIT_TIME = 6 * 60
local FIRST_GAP = { 75, 150 } -- the first visit comes soon after you arrive home
local GAP = { 8 * 60, 13 * 60 } -- then a quiet spell between visits
local HOP_EVERY = { 70, 110 } -- a visitor moves to another spot in its place now and then

local KINDS = {
	BlushFox = {
		name = "Blush Fox",
		zones = { "meadow", "grove", "orchard", "shrine", "shrine" }, -- it loves the Fox Shrine once there is one
		builds = 0,
		weight = 3,
		gift = { coins = { 35, 70 }, shards = 0, moon = { 1, 3 }, moonChance = 0.45 },
		petals = Color3.fromRGB(255, 186, 214),
	},
	Gardenback = {
		name = "Gardenback",
		zones = { "pond", "pond", "meadow", "bamboo" },
		builds = 20,
		weight = 2,
		gift = { coins = { 60, 110 }, shards = 1, moon = { 2, 4 }, moonChance = 0.35 },
		petals = Color3.fromRGB(196, 236, 170),
	},
}

local function cast(): Folder?
	return ServerStorage:FindFirstChild("MoonveilCast") :: Folder?
end

local function builtCount(island): number
	local b = island.folder:FindFirstChild("Builds")
	return b and #b:GetChildren() or 0
end

-- the kinds this island can host right now
local function eligible(island): { string }
	local list = {}
	local c = cast()
	for kind, def in KINDS do
		if c and c:FindFirstChild(kind) and builtCount(island) >= def.builds then
			for _ = 1, def.weight do
				table.insert(list, kind)
			end
		end
	end
	return list
end

-- solid things a visitor must not sit inside (scenery, trees and rocks, builds, the pen)
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

local function clearAt(island, p: Vector3, r: number): boolean
	local f = island.folder
	local list = {}
	for _, n in { "Scenery", "Nodes", "Builds", "Features", "Plots", "Creatures", "Visitors" } do
		local sub = f:FindFirstChild(n)
		if sub then
			table.insert(list, sub)
		end
	end
	overlapParams.FilterDescendantsInstances = list
	for _, part in workspace:GetPartBoundsInRadius(p + Vector3.new(0, 2.5, 0), r, overlapParams) do
		if part.CanCollide then
			return false
		end
	end
	return true
end

-- tall grass patches hide a small creature's face: visitors would rather sit on short lawn. Scenery markers
-- can't be found by spatial queries (CanQuery off), so their spots are listed once per scenery build.
local grassCache: { [Instance]: { Vector3 } } = setmetatable({}, { __mode = "k" }) :: any

local function grassy(island, p: Vector3): boolean
	local scenery = island.folder:FindFirstChild("Scenery")
	if not scenery then
		return false
	end
	local list = grassCache[scenery]
	if not list then
		list = {}
		for _, d in scenery:GetDescendants() do
			if d:IsA("BasePart") then
				local mesh = d:GetAttribute("Mesh")
				if type(mesh) == "string" and string.find(mesh, "Grass", 1, true) then
					table.insert(list, d.Position)
				end
			end
		end
		grassCache[scenery] = list
	end
	for _, g in list do
		local dx, dz = g.X - p.X, g.Z - p.Z
		if dx * dx + dz * dz < 4.5 * 4.5 then
			return true
		end
	end
	return false
end

-- a free spot in one of the kind's places: world position of its feet and the place's name, or nil
local function pickSpot(island, kind: string, avoid: Vector3?): (Vector3?, string?)
	local def = KINDS[kind]
	local zones = {}
	for _, id in def.zones do
		if HomeIsland.zone(island, id) then
			table.insert(zones, id)
		end
	end
	if #zones == 0 then
		return nil
	end
	for try = 1, 40 do
		local id = zones[rng:NextInteger(1, #zones)]
		local z = HomeIsland.ZONES[id]
		local at = HomeIsland.zone(island, id) :: Vector3
		local a, d = rng:NextNumber(0, math.pi * 2), z.r * math.sqrt(rng:NextNumber(0, 1)) * 0.75
		if id == "pond" then
			d = z.r + rng:NextNumber(3, 6) -- on the bank, looking over the water
		end
		local loc = at + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		if HomeIsland.reserved(island, loc) and id ~= "shrine" then
			continue -- keep off the pond water and the hilltop
		end
		local ground = IslandService.groundAt(island.center + loc)
		if math.abs(ground.Y - island.center.Y) > 30 then
			continue
		end
		local hit = workspace:Raycast(ground + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0))
		if hit and hit.Material == Enum.Material.Water then
			continue
		end
		if avoid and (ground - avoid).Magnitude < 6 then
			continue
		end
		if try <= 30 and grassy(island, ground) then
			continue
		end
		if clearAt(island, ground, 3.2) then
			return ground, z.name
		end
	end
	return nil
end

local function puff(at: Vector3, color: Color3)
	local p = Instance.new("Part")
	p.Name = "VisitorPuff"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = at + Vector3.new(0, 1.5, 0)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 0.7
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.8, 1.5)
	e.Speed = NumberRange.new(3, 7)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, 3, 0)
	e.Drag = 2.5
	e.Rate = 0
	e.Parent = p
	p.Parent = workspace
	e:Emit(34)
	task.delay(2.5, function()
		p:Destroy()
	end)
end

local function record(player: Player, kind: string)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.fieldJournal = data.fieldJournal or {}
	local key = "mob:" .. kind
	if not data.fieldJournal[key] then
		data.fieldJournal[key] = true
	end
end

-- each visit greeted adds to this kind's friendship (kept with the hunt counts as "friend:<kind>"); at
-- FriendAt you're friends: a title for the Menu's Hero page, and its gifts grow
local function befriend(player: Player, kind: string): (number, boolean)
	local data = DataService.get(player)
	if not data then
		return 0, false
	end
	data.hunts = data.hunts or {}
	local key = "friend:" .. kind
	local n = (data.hunts[key] or 0) + 1
	data.hunts[key] = n
	return n, n == Config.Hunts.FriendAt
end

local function hearts(n: number): string
	local max = Config.Hunts.FriendAt
	return string.rep("♥", math.min(n, max)) .. string.rep("♡", math.max(0, max - n))
end

local function giveGift(player: Player, kind: string)
	local g = KINDS[kind].gift
	local parts = {}
	local friendship, newFriend = befriend(player, kind)
	local friends = friendship >= Config.Hunts.FriendAt
	local coins = rng:NextInteger(g.coins[1], g.coins[2])
	if friends then
		coins = math.floor(coins * 1.5) -- an old friend brings more
	end
	Progress.addCoins(player, coins)
	table.insert(parts, string.format("+%d coins", coins))
	if g.shards > 0 then
		Progress.addShards(player, g.shards)
		table.insert(parts, string.format("+%d Sky Shard", g.shards))
	end
	if friends or rng:NextNumber() < g.moonChance then
		local n = rng:NextInteger(g.moon[1], g.moon[2])
		Progress.addItem(player, "MoonShard", n)
		table.insert(parts, string.format("+%d Moon Shard%s", n, if n == 1 then "" else "s"))
	end
	if newFriend then
		Progress.addShards(player, 20)
		table.insert(parts, "+20 Sky Shards")
	end
	record(player, kind)
	Progress.push(player)
	Progress.notify(player, string.format("The %s nuzzles you and leaves a gift: %s", KINDS[kind].name, table.concat(parts, "  ")), "reward")
	if newFriend then
		local title = Config.Hunts.Friends[kind]
		task.delay(1.2, function()
			Progress.notify(player, string.format("You and the %s are friends now!  New title: %s", KINDS[kind].name, title), "level")
		end)
		Hunts.applyTitle(player)
	elseif not friends then
		task.delay(1.2, function()
			Progress.notify(player, string.format("Friendship  %s  (%d/%d)", hearts(friendship), friendship, Config.Hunts.FriendAt), "info")
		end)
	end
end

-- a short happy hop in place (a few pivot steps; the client smooths the rest)
local function hop(m: Model, base: CFrame)
	for i = 1, 10 do
		local t = i / 10
		m:PivotTo(base + Vector3.new(0, math.sin(t * math.pi) * 1.1, 0))
		task.wait(1 / 30)
	end
	m:PivotTo(base)
end

local function visit(island, kind: string)
	local c = cast()
	local template = c and c:FindFirstChild(kind) :: Model?
	if not template then
		return
	end
	local feet, place = pickSpot(island, kind)
	if not feet then
		return
	end
	local folder = island.folder:FindFirstChild("Visitors")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Visitors"
		folder.Parent = island.folder
	end

	local m = template:Clone()
	-- seated like the residents on Moonveil: the lowest point of its box on the ground
	local pivot = m:GetPivot()
	local cf, size = m:GetBoundingBox()
	local lift = pivot.Position.Y - (cf.Position.Y - size.Y / 2)
	local face = rng:NextNumber(0, math.pi * 2)
	local home = feet + Vector3.new(0, lift - 0.15, 0)
	local rest = CFrame.lookAt(home, home + Vector3.new(math.cos(face), 0, math.sin(face)))
	m:PivotTo(rest)
	m:SetAttribute("Visitor", true)
	m:SetAttribute("Place", place)
	m:SetAttribute("Display", KINDS[kind].name)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	CollectionService:AddTag(m, "IslandVisitor")
	m.Parent = folder
	puff(feet, KINDS[kind].petals)

	local owner = island.owner
	if owner and owner.Parent then
		Progress.notify(owner, string.format("A %s is visiting your island! It's resting by the %s.", KINDS[kind].name, place or "lawn"), "challenge")
	end

	-- greet it once per visit for a gift
	local root = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart")
	local greeted: { [Player]: boolean } = {}
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Greet"
	prompt.ObjectText = KINDS[kind].name
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Default
	prompt.Parent = root
	local busy = false
	prompt.Triggered:Connect(function(player: Player)
		if greeted[player] or busy then
			if greeted[player] then
				Progress.notify(player, "The " .. KINDS[kind].name .. " is already happy to see you.", "info")
			end
			return
		end
		greeted[player] = true
		busy = true
		puff(m:GetPivot().Position - Vector3.new(0, lift, 0), KINDS[kind].petals)
		giveGift(player, kind)
		hop(m, m:GetPivot())
		busy = false
	end)

	-- rest, watch the nearest player, now and then move to another spot in its places
	local stay = if RunService:IsStudio() and workspace:GetAttribute("VisitShort") then 25 else VISIT_TIME -- Studio tests
	local leaveAt = os.clock() + stay
	local nextHop = os.clock() + (if stay < 60 then 10 else rng:NextNumber(HOP_EVERY[1], HOP_EVERY[2]))
	while m.Parent and island.folder.Parent and os.clock() < leaveAt do
		if os.clock() > nextHop and not busy then
			nextHop = os.clock() + rng:NextNumber(HOP_EVERY[1], HOP_EVERY[2])
			local nfeet, nplace = pickSpot(island, kind, home)
			if nfeet then
				puff(home - Vector3.new(0, lift, 0), KINDS[kind].petals)
				home = nfeet + Vector3.new(0, lift - 0.15, 0)
				local a = rng:NextNumber(0, math.pi * 2)
				rest = CFrame.lookAt(home, home + Vector3.new(math.cos(a), 0, math.sin(a)))
				m:PivotTo(rest)
				m:SetAttribute("Place", nplace)
				puff(nfeet, KINDS[kind].petals)
			end
		end
		local nearest, dist = nil, 16
		for _, pl in Players:GetPlayers() do
			local r = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if r then
				local offset = r.Position - home
				if offset.Magnitude < dist then
					nearest, dist = offset, offset.Magnitude
				end
			end
		end
		if not busy then
			local dir = nearest and Vector3.new(nearest.X, 0, nearest.Z)
			local target = if dir and dir.Magnitude > 0.1 then CFrame.lookAt(home, home + dir) else rest
			m:PivotTo(m:GetPivot():Lerp(target, 0.19))
		end
		task.wait(0.12)
	end

	if m.Parent then
		local at = m:GetPivot().Position - Vector3.new(0, lift, 0)
		puff(at, KINDS[kind].petals)
		m:Destroy()
		if owner and owner.Parent and island.folder.Parent then
			Progress.notify(owner, "The " .. KINDS[kind].name .. " wandered home to Moonveil.", "info")
		end
	end
end

local running: { [any]: boolean } = {}

function IslandVisitors.start(_player: Player, island)
	if running[island] or not cast() then
		return
	end
	running[island] = true
	task.spawn(function()
		local wait = rng:NextNumber(FIRST_GAP[1], FIRST_GAP[2])
		if RunService:IsStudio() and workspace:GetAttribute("VisitorSoon") then
			wait = 8
		end
		local t0 = os.clock()
		while island.folder.Parent do
			local asked = island.folder:GetAttribute("VisitNow") -- Studio tests: set to a kind's name
			if asked and not RunService:IsStudio() then
				asked = nil
			end
			if asked or os.clock() - t0 >= wait then
				island.folder:SetAttribute("VisitNow", nil)
				local list = eligible(island)
				local kind = (asked and KINDS[asked] and asked) or (#list > 0 and list[rng:NextInteger(1, #list)]) or nil
				if kind then
					visit(island, kind)
				end
				t0 = os.clock()
				wait = rng:NextNumber(GAP[1], GAP[2])
			end
			task.wait(1)
		end
		running[island] = nil
	end)
end

return IslandVisitors
