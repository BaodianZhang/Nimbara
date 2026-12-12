-- Nimbara shared configuration: every tunable number lives here so balance can be adjusted in one place.
local Config = {}

Config.SaveVersion = 1
Config.OfflineCapSeconds = 2 * 60 * 60 -- offline growth/production is capped at two hours
Config.AutosaveSeconds = 120
Config.StartingCoins = 60
Config.MaxLevel = 50

Config.IslandTopY = 200 -- world height of every island's grass surface
Config.CloudSeaY = 110 -- falling below this sends you home
Config.SlotRingRadius = 420 -- distance of player islands from the central plaza
Config.MaxSlots = 8
Config.GridSize = 4
Config.GroundOffset = 2 -- the sculpted lawn surface sits this far above IslandTopY; build layer 0 rests on it

-- XP needed to go from `level` to `level + 1`.
function Config.xpToNext(level: number): number
	return math.floor(30 * level ^ 1.5 + 20)
end

Config.Skills = { "Building", "Gathering", "Farming", "Crafting", "Combat" }
Config.SkillInfo = {
	Building = { color = Color3.fromRGB(240, 176, 92), desc = "Place blocks and furniture" },
	Gathering = { color = Color3.fromRGB(122, 196, 255), desc = "Mine, chop and fish" },
	Farming = { color = Color3.fromRGB(140, 214, 110), desc = "Grow crops and raise creatures" },
	Crafting = { color = Color3.fromRGB(214, 150, 240), desc = "Turn materials into gear, food and goods" },
	Combat = { color = Color3.fromRGB(250, 110, 100), desc = "Fight Mistlings and raid bosses" },
}
-- Every 5 levels in a skill grants 1 Sky Shard; every level grants coins = level * 8.
Config.LevelCoinReward = 8

-- Island tiers (expanded at the Island Heart with shards + coins).
Config.Tiers = {
	{ radius = 40, plots = 4, trees = 4, rocks = 3, maxBuild = 150 },
	{ radius = 48, plots = 6, trees = 5, rocks = 4, maxBuild = 260, shards = 5, coins = 300, level = 3 },
	{ radius = 56, plots = 8, trees = 6, rocks = 5, maxBuild = 380, shards = 12, coins = 1200, level = 8 },
	{ radius = 64, plots = 10, trees = 7, rocks = 6, maxBuild = 520, shards = 25, coins = 3500, level = 14 },
	{ radius = 72, plots = 12, trees = 8, rocks = 7, maxBuild = 680, shards = 45, coins = 8000, level = 22 },
}

Config.Items = {
	Wood = { name = "Sky Oak Log", sell = 2, color = Color3.fromRGB(150, 104, 66) },
	Stone = { name = "Cloudstone", sell = 1, color = Color3.fromRGB(150, 156, 168) },
	Ore = { name = "Glimmer Ore", sell = 6, color = Color3.fromRGB(120, 210, 255) },
	Mistfin = { name = "Mistfin", sell = 3, color = Color3.fromRGB(190, 210, 230) },
	Glowgill = { name = "Glowgill", sell = 8, color = Color3.fromRGB(120, 240, 200) },
	Stormray = { name = "Stormray", sell = 22, color = Color3.fromRGB(110, 120, 220) },
	Skywheat = { name = "Skywheat", sell = 3, color = Color3.fromRGB(232, 200, 110) },
	Cloudberry = { name = "Cloudberry", sell = 7, color = Color3.fromRGB(170, 190, 255) },
	Sunroot = { name = "Sunroot", sell = 16, color = Color3.fromRGB(255, 150, 60) },
	Starmelon = { name = "Starmelon", sell = 62, color = Color3.fromRGB(120, 200, 120) },
	Egg = { name = "Glimmer Egg", sell = 7, color = Color3.fromRGB(255, 236, 180) },
	Wool = { name = "Cloud Wool", sell = 22, color = Color3.fromRGB(245, 245, 255) },
}
-- Crafted and combat items. weapon = damage per hit, armor = bonus max health, heal = health restored.
local crafted = {
	WardenCore = { name = "Warden Core", sell = 40, color = Color3.fromRGB(140, 230, 255) },
	MistEssence = { name = "Mist Essence", sell = 4, color = Color3.fromRGB(214, 210, 255) },
	Bread = { name = "Skywheat Bread", sell = 16, color = Color3.fromRGB(214, 160, 90) },
	FishPie = { name = "Mistfin Pie", sell = 30, color = Color3.fromRGB(226, 180, 120) },
	GlowCharm = { name = "Glow Charm", sell = 40, color = Color3.fromRGB(120, 240, 210) },
	BerryTart = { name = "Berry Tart", sell = 20, color = Color3.fromRGB(180, 150, 255), heal = 35 },
	SunStew = { name = "Sunroot Stew", sell = 50, color = Color3.fromRGB(255, 160, 70), heal = 70 },
	Club = { name = "Oak Club", sell = 8, color = Color3.fromRGB(150, 104, 66), weapon = 7, tier = 1 },
	StoneBlade = { name = "Cloudstone Blade", sell = 20, color = Color3.fromRGB(160, 166, 178), weapon = 12, tier = 2 },
	GlimmerBlade = { name = "Glimmer Blade", sell = 60, color = Color3.fromRGB(120, 210, 255), weapon = 18, tier = 3 },
	StormBlade = { name = "Storm Blade", sell = 120, color = Color3.fromRGB(110, 120, 230), weapon = 26, tier = 4 },
	GaleBlade = { name = "Gale Blade", sell = 260, color = Color3.fromRGB(150, 240, 255), weapon = 36, tier = 5 },
	WoolVest = { name = "Wool Vest", sell = 40, color = Color3.fromRGB(240, 240, 250), armor = 25 },
	StoneMail = { name = "Cloudstone Mail", sell = 80, color = Color3.fromRGB(150, 156, 168), armor = 50 },
	WardenPlate = { name = "Warden Plate", sell = 200, color = Color3.fromRGB(140, 220, 250), armor = 90 },
}
for id, def in crafted do
	Config.Items[id] = def
end
Config.ItemOrder = {
	"Wood", "Stone", "Ore", "Mistfin", "Glowgill", "Stormray", "Skywheat", "Cloudberry", "Sunroot", "Starmelon", "Egg", "Wool",
	"MistEssence", "WardenCore", "Bread", "FishPie", "GlowCharm", "BerryTart", "SunStew",
	"Club", "StoneBlade", "GlimmerBlade", "StormBlade", "GaleBlade", "WoolVest", "StoneMail", "WardenPlate",
}

-- Crafting at the island workbench. Goods are worth roughly a third more than their raw inputs.
Config.Recipes = {
	{ out = "Bread", cost = { Skywheat = 4 }, level = 1, xp = 8, cat = "Goods" },
	{ out = "Club", cost = { Wood = 10 }, level = 1, xp = 12, cat = "Gear" },
	{ out = "BerryTart", cost = { Cloudberry = 2, Skywheat = 2, Egg = 1 }, level = 1, xp = 10, cat = "Food" },
	{ out = "StoneBlade", cost = { Wood = 6, Stone = 18 }, level = 2, xp = 20, cat = "Gear" },
	{ out = "WoolVest", cost = { Wool = 2, Wood = 6 }, level = 2, xp = 24, cat = "Gear" },
	{ out = "FishPie", cost = { Mistfin = 2, Skywheat = 2, Egg = 1 }, level = 3, xp = 14, cat = "Goods" },
	{ out = "SunStew", cost = { Sunroot = 2, Mistfin = 2 }, level = 4, xp = 18, cat = "Food" },
	{ out = "GlimmerBlade", cost = { Ore = 10, Wood = 8, Stone = 8, MistEssence = 4 }, level = 5, xp = 45, cat = "Gear" },
	{ out = "GlowCharm", cost = { Glowgill = 2, Ore = 2 }, level = 5, xp = 16, cat = "Goods" },
	{ out = "StoneMail", cost = { Stone = 40, Ore = 6, MistEssence = 6 }, level = 6, xp = 50, cat = "Gear" },
	{ out = "StormBlade", cost = { Ore = 18, Stormray = 2, Wood = 10, MistEssence = 10 }, level = 9, xp = 80, cat = "Gear" },
	{ out = "WardenPlate", cost = { WardenCore = 1, Stone = 50, Ore = 10 }, level = 11, xp = 120, cat = "Gear" },
	{ out = "GaleBlade", cost = { WardenCore = 2, Ore = 20, Glowgill = 4 }, level = 12, xp = 150, cat = "Gear" },
}

-- Combat. Player health = Base + armour + PerLevel * (Combat level - 1).
Config.Combat = {
	BaseHealth = 100,
	HealthPerLevel = 2,
	DamagePerLevel = 0.03, -- +3% damage per Combat level above 1
	FistDamage = 4,
	SwingCooldown = 0.5,
	Reach = 8,
	EatCooldown = 4,
	RegenDelay = 6, -- seconds without taking damage before regenerating
	RegenPerSecond = 0.04, -- fraction of max health
	XPPerDamage = 1 / 8,
}
Config.Enemies = {
	Mistling = { hp = 60, damage = 5, range = 5, cooldown = 1.6, speed = 11, xp = 12, coins = 3, essence = { 1, 2 }, aggro = 18 },
}
Config.Raid = {
	Boss = "Gale Warden",
	BaseHealth = 2200,
	HealthPerExtraPlayer = 0.65, -- +65% health per extra player present at the summon
	SlamDamage = 28,
	SlamRadius = 14,
	SlamTelegraph = 1.4,
	SlamEvery = 7,
	VolleyDamage = 18,
	VolleyRadius = 5,
	VolleyEvery = 9,
	MeleeDamage = 10,
	MeleeRange = 10,
	FirstClear = { coins = 500, shards = 8, cores = 3, xp = 250 },
	Repeat = { coins = 80, xp = 90 },
	PracticeMistlings = 4,
}

-- Weekly reset (Monday 00:00 UTC).
function Config.weekIndex(t: number?): number
	return math.floor(((t or os.time()) - 4 * 86400) / (7 * 86400))
end

Config.Gather = {
	Rock = { xp = 8, respawn = 60, baseHold = 1.6, minHold = 0.6, oreChance = 0.12, shardChance = 0.025 },
	Tree = { xp = 9, respawn = 75, baseHold = 1.9, minHold = 0.7, shardChance = 0.015 },
}

Config.Fishing = {
	minWait = 2.5,
	maxWait = 6.5,
	baseWindow = 1.3,
	windowPerLevel = 0.02,
	maxWindow = 2.3,
	cooldown = 1.0,
	catches = {
		{ id = "Mistfin", weight = 60, xp = 10, level = 1 },
		{ id = "Glowgill", weight = 28, xp = 16, level = 1, weightPerLevel = 0.8 },
		{ id = "Stormray", weight = 5, xp = 32, level = 8, weightPerLevel = 0.5 },
		{ id = "Shard", weight = 2, xp = 20, level = 1 },
		{ id = "Driftwood", weight = 8, xp = 5, level = 1 },
	},
}

-- Crops: planting costs coins; yield is a whole-number range. XP is per harvested plot.
Config.Crops = {
	Skywheat = { seedCost = 3, grow = 90, yield = { 2, 3 }, xp = 6, level = 1 },
	Cloudberry = { seedCost = 10, grow = 5 * 60, yield = { 3, 4 }, xp = 14, level = 2 },
	Sunroot = { seedCost = 25, grow = 15 * 60, yield = { 3, 4 }, xp = 30, level = 5 },
	Starmelon = { seedCost = 60, grow = 45 * 60, yield = { 2, 3 }, xp = 70, level = 10 },
}
Config.CropOrder = { "Skywheat", "Cloudberry", "Sunroot", "Starmelon" }

Config.Creatures = {
	Glimmerhen = { cost = 120, level = 1, item = "Egg", interval = 6 * 60, xp = 4, desc = "Lays a Glimmer Egg every 6 min" },
	Fluffling = { cost = 300, level = 4, item = "Wool", interval = 15 * 60, xp = 12, desc = "Grows Cloud Wool every 15 min" },
}
Config.CreatureOrder = { "Glimmerhen", "Fluffling" }
function Config.maxCreatures(farmLevel: number): number
	return math.min(8, 2 + math.floor(farmLevel / 5))
end

-- Building catalogue. kind: block (4x4x4 cube), wedge (roof), furniture (custom model).
Config.Build = {
	{ id = "Plank", name = "Oak Planks", kind = "block", material = Enum.Material.WoodPlanks, color = Color3.fromRGB(161, 115, 72), cost = { Wood = 1 }, level = 1, xp = 2 },
	{ id = "Cobble", name = "Cobblestone", kind = "block", material = Enum.Material.Cobblestone, color = Color3.fromRGB(130, 134, 140), cost = { Stone = 1 }, level = 1, xp = 2 },
	{ id = "Floor", name = "Plank Floor", kind = "floor", color = Color3.fromRGB(172, 128, 86), cost = { Wood = 1 }, level = 1, xp = 2 },
	{ id = "Fence", name = "Fence", kind = "furniture", cost = { Wood = 2 }, level = 1, xp = 5 },
	{ id = "Roof", name = "Shingle Roof", kind = "wedge", material = Enum.Material.Slate, color = Color3.fromRGB(122, 74, 60), cost = { Wood = 1, Stone = 1 }, level = 2, xp = 3 },
	{ id = "Door", name = "Wooden Door", kind = "door", tall = true, color = Color3.fromRGB(150, 98, 60), cost = { Wood = 4 }, level = 2, xp = 8 },
	{ id = "Lantern", name = "Lantern Post", kind = "furniture", cost = { Stone = 1, Ore = 1 }, level = 2, xp = 6 },
	{ id = "Turf", name = "Turf", kind = "block", material = Enum.Material.Grass, color = Color3.fromRGB(106, 158, 74), cost = { Stone = 1 }, level = 2, xp = 2 },
	{ id = "Brick", name = "Clay Brick", kind = "block", material = Enum.Material.Brick, color = Color3.fromRGB(170, 92, 72), cost = { Stone = 2 }, level = 3, xp = 3 },
	{ id = "Bench", name = "Bench", kind = "furniture", cost = { Wood = 4 }, level = 3, xp = 8 },
	{ id = "Glass", name = "Window", kind = "window", color = Color3.fromRGB(200, 230, 255), cost = { Wood = 1, Stone = 2 }, level = 3, xp = 4 },
	{ id = "Planter", name = "Flower Planter", kind = "furniture", cost = { Stone = 2, Wood = 1 }, level = 4, xp = 8 },
	{ id = "Chimney", name = "Chimney", kind = "chimney", color = Color3.fromRGB(150, 84, 66), cost = { Stone = 4 }, level = 4, xp = 8 },
	{ id = "Table", name = "Table", kind = "furniture", cost = { Wood = 5 }, level = 6, xp = 10 },
	{ id = "Banner", name = "Wool Banner", kind = "furniture", cost = { Wool = 2, Wood = 1 }, level = 7, xp = 12 },
	{ id = "Marble", name = "Sky Marble", kind = "block", material = Enum.Material.Marble, color = Color3.fromRGB(236, 236, 240), cost = { Stone = 2, Ore = 1 }, level = 8, xp = 5 },
}
Config.BuildById = {}
for _, b in Config.Build do
	Config.BuildById[b.id] = b
end
Config.BuildMaxHeightCells = 14

-- Daily challenges: three per day, picked per player from this pool.
Config.ChallengePool = {
	{ id = "mine", text = "Mine %d rocks", goal = 12, coins = 60, shards = 1 },
	{ id = "chop", text = "Chop %d trees", goal = 10, coins = 60, shards = 1 },
	{ id = "fish", text = "Catch %d fish", goal = 6, coins = 80, shards = 1 },
	{ id = "harvest", text = "Harvest %d crop plots", goal = 8, coins = 70, shards = 1 },
	{ id = "place", text = "Place %d build pieces", goal = 25, coins = 50, shards = 1 },
	{ id = "visit", text = "Visit %d other island", goal = 1, coins = 40, shards = 1 },
	{ id = "collect", text = "Collect %d creature goods", goal = 4, coins = 60, shards = 1 },
	{ id = "sell", text = "Earn %d coins at the market", goal = 150, coins = 50, shards = 1 },
	{ id = "craft", text = "Craft %d items", goal = 5, coins = 60, shards = 1 },
	{ id = "defeat", text = "Defeat %d Mistlings", goal = 8, coins = 70, shards = 1 },
}
Config.ChallengesPerDay = 3
Config.ChallengeAllBonusShards = 2

return Config
