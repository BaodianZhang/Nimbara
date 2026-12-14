-- Nimbara shared configuration: every tunable number lives here so balance can be adjusted in one place.
local Config = {}

Config.SaveVersion = 1
Config.OfflineCapSeconds = 2 * 60 * 60 -- offline growth/production is capped at two hours
Config.AutosaveSeconds = 120
Config.StartingCoins = 60

-- Robux game passes: looks and convenience only, never power, and nothing random. gamePassId 0
-- means the pass hasn't been created on Roblox yet; its Buy button then explains that. In Studio,
-- the workspace attribute TestPasses = true grants every pass for testing.
Config.Passes = {
	{ id = "SkyPatron", gamePassId = 0, robux = 249, name = "Sky Patron", perks = { "Golden Sky Patron title over your head", "The shimmering Aurora cape in the Wardrobe" } },
	{ id = "WardrobePlus", gamePassId = 0, robux = 99, name = "Wardrobe Plus", perks = { "Gilded, Starlit and Ember cloth", "Midnight, Rose and Frost hair" } },
	{ id = "GrowLamp", gamePassId = 0, robux = 149, name = "Grow Lamp", perks = { "Crops and creatures keep growing offline for 4 hours instead of 2" } },
}
Config.GrowLampCapSeconds = 4 * 60 * 60

-- How long offline growth counts for this save (the Grow Lamp pass doubles it).
function Config.offlineCap(data): number
	return if data and data.longGrow then Config.GrowLampCapSeconds else Config.OfflineCapSeconds
end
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

Config.Skills = { "Building", "Gathering", "Farming", "Crafting", "Combat", "Exploring" }
Config.SkillInfo = {
	Building = { color = Color3.fromRGB(240, 176, 92), desc = "Place blocks and furniture" },
	Gathering = { color = Color3.fromRGB(122, 196, 255), desc = "Mine, chop and fish" },
	Farming = { color = Color3.fromRGB(140, 214, 110), desc = "Grow crops and raise creatures" },
	Crafting = { color = Color3.fromRGB(214, 150, 240), desc = "Turn materials into gear, food and goods" },
	Combat = { color = Color3.fromRGB(250, 110, 100), desc = "Fight Mistlings and raid bosses" },
	Exploring = { color = Color3.fromRGB(120, 220, 170), desc = "Find wayshrines, forage the wilds and dig up hidden caches" },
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
	Thornberry = { name = "Thornberry", sell = 5, color = Color3.fromRGB(200, 60, 90), heal = 12 },
	Wildroot = { name = "Wildroot", sell = 9, color = Color3.fromRGB(196, 150, 96) },
	Thornhide = { name = "Thornhide", sell = 12, color = Color3.fromRGB(110, 84, 60) },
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
	Voidrend = { name = "Voidrend", sell = 420, color = Color3.fromRGB(80, 100, 255), weapon = 44, tier = 6 },
	WoolVest = { name = "Wool Vest", sell = 40, color = Color3.fromRGB(240, 240, 250), armor = 25 },
	StoneMail = { name = "Cloudstone Mail", sell = 80, color = Color3.fromRGB(150, 156, 168), armor = 50 },
	WardenPlate = { name = "Warden Plate", sell = 200, color = Color3.fromRGB(140, 220, 250), armor = 90 },
	RootRoast = { name = "Wildroot Roast", sell = 34, color = Color3.fromRGB(200, 130, 70), heal = 50 },
	ThornCleaver = { name = "Thorn Cleaver", sell = 90, color = Color3.fromRGB(150, 200, 110), weapon = 22, tier = 4 },
	BrambleMail = { name = "Bramble Mail", sell = 110, color = Color3.fromRGB(120, 150, 80), armor = 70 },
}
for id, def in crafted do
	Config.Items[id] = def
end
Config.ItemOrder = {
	"Wood", "Stone", "Ore", "Mistfin", "Glowgill", "Stormray", "Skywheat", "Cloudberry", "Sunroot", "Starmelon", "Egg", "Wool",
	"Thornberry", "Wildroot", "Thornhide",
	"MistEssence", "WardenCore", "Bread", "FishPie", "GlowCharm", "BerryTart", "SunStew", "RootRoast",
	"Club", "StoneBlade", "GlimmerBlade", "ThornCleaver", "StormBlade", "GaleBlade", "Voidrend", "WoolVest", "StoneMail", "BrambleMail", "WardenPlate",
}

-- Crafting at the island workbench. Goods are worth roughly a third more than their raw inputs.
-- Blades (cat "Blades") are forged only at the Sky Forge in the plaza.
Config.Recipes = {
	{ out = "Bread", cost = { Skywheat = 4 }, level = 1, xp = 8, cat = "Goods" },
	{ out = "Club", cost = { Wood = 10 }, level = 1, xp = 12, cat = "Blades" },
	{ out = "BerryTart", cost = { Cloudberry = 2, Skywheat = 2, Egg = 1 }, level = 1, xp = 10, cat = "Food" },
	{ out = "StoneBlade", cost = { Wood = 6, Stone = 18 }, level = 2, xp = 20, cat = "Blades" },
	{ out = "WoolVest", cost = { Wool = 2, Wood = 6 }, level = 2, xp = 24, cat = "Gear" },
	{ out = "FishPie", cost = { Mistfin = 2, Skywheat = 2, Egg = 1 }, level = 3, xp = 14, cat = "Goods" },
	{ out = "SunStew", cost = { Sunroot = 2, Mistfin = 2 }, level = 4, xp = 18, cat = "Food" },
	{ out = "GlimmerBlade", cost = { Ore = 10, Wood = 8, Stone = 8, MistEssence = 4 }, level = 5, xp = 45, cat = "Blades" },
	{ out = "GlowCharm", cost = { Glowgill = 2, Ore = 2 }, level = 5, xp = 16, cat = "Goods" },
	{ out = "StoneMail", cost = { Stone = 40, Ore = 6, MistEssence = 6 }, level = 6, xp = 50, cat = "Gear" },
	{ out = "RootRoast", cost = { Wildroot = 2, Thornberry = 3, Egg = 1 }, level = 4, xp = 16, cat = "Food" },
	{ out = "ThornCleaver", cost = { Thornhide = 5, Ore = 12, Wood = 8, Wildroot = 3 }, level = 7, xp = 65, cat = "Blades" },
	{ out = "BrambleMail", cost = { Thornhide = 8, Wildroot = 4, Wool = 2, Stone = 20 }, level = 8, xp = 75, cat = "Gear" },
	{ out = "StormBlade", cost = { Ore = 18, Stormray = 2, Wood = 10, MistEssence = 10 }, level = 9, xp = 80, cat = "Blades" },
	{ out = "WardenPlate", cost = { WardenCore = 1, Stone = 50, Ore = 10 }, level = 11, xp = 120, cat = "Gear" },
	{ out = "GaleBlade", cost = { WardenCore = 2, Ore = 20, Glowgill = 4 }, level = 12, xp = 150, cat = "Blades" },
	{ out = "Voidrend", cost = { WardenCore = 3, Stormray = 4, Thornhide = 10, Skyglass = 3, Ore = 30 }, level = 14, xp = 220, cat = "Blades" },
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
	ComboWindow = 0.95, -- seconds after a swing in which the next one continues the chain
	ComboMult = { 1, 1.15, 1.8 }, -- third hit is the finisher
	FinisherRecovery = 0.65,
	DodgeCooldown = 0.8,
	DodgeIFrames = 0.38,
	PerfectDodgeBuff = 2.5, -- seconds: the next hit after a last-moment dodge is a guaranteed critical
	MistlingWindup = 0.5, -- enemies flash before they strike, so attacks can be dodged
	BossSwipeWindup = 0.75,
	PackSpacing = 1.1, -- seconds between Mistling attacks on the same player
}
-- Combat abilities, unlocked by Combat level. mult scales the weapon's damage.
Config.Abilities = {
	{ id = "GaleDash", name = "Gale Dash", level = 1, cooldown = 6, mult = 2.0, range = 18, desc = "Dash through enemies, cutting everything in your path" },
	{ id = "Cyclone", name = "Cyclone", level = 4, cooldown = 12, mult = 0.9, ticks = 3, radius = 11, desc = "Spin into a whirlwind that pulls in and hits nearby enemies three times" },
	{ id = "Skyfall", name = "Skyfall", level = 8, cooldown = 16, mult = 3.0, radius = 10, desc = "Leap up and crash down, striking everything where you land" },
}
-- Sword arts: every blade has its own special move, used with 4 / L1 / the Art button. mult scales
-- the blade's damage per hit. Rarer blades get bigger arts.
Config.Arts = {
	Club = { name = "Skull Bonk", kind = "bonk", cooldown = 8, mult = 2.4, range = 7, stun = 1.6, color = Color3.fromRGB(255, 214, 140), desc = "An overhead smash that stuns what it hits" },
	StoneBlade = { name = "Rockbreaker", kind = "line", cooldown = 9, mult = 1.9, range = 15, width = 4.5, color = Color3.fromRGB(210, 196, 170), desc = "Drive the blade into the ground: a fissure tears forward" },
	GlimmerBlade = { name = "Prism Arc", kind = "ring", cooldown = 10, mult = 1.7, radius = 10, color = Color3.fromRGB(150, 225, 255), desc = "A full circle of light cuts everything around you" },
	ThornCleaver = { name = "Bramble Rift", kind = "cone", cooldown = 11, mult = 1.3, range = 12, bleed = 4, bleedMult = 0.35, color = Color3.fromRGB(150, 220, 100), desc = "Thorns burst ahead in a cone and leave wounds that bleed" },
	StormBlade = { name = "Thunderclap", kind = "chain", cooldown = 12, mult = 2.6, range = 24, chains = 3, chainMult = 0.6, chainRange = 13, color = Color3.fromRGB(90, 140, 255), desc = "Lightning strikes your target and arcs on to three more" },
	GaleBlade = { name = "Skyrend", kind = "storm", cooldown = 12, mult = 0.7, range = 24, radius = 8, ticks = 5, color = Color3.fromRGB(180, 245, 255), desc = "A tornado of blades at your target, hitting five times" },
	Voidrend = { name = "Abyss Rend", kind = "void", cooldown = 14, mult = 0.5, range = 22, radius = 9, ticks = 6, finale = 2.0, color = Color3.fromRGB(70, 90, 255), desc = "Six blue-black rifts slash the target area, then collapse inwards" },
}
Config.Enemies = {
	-- small and quick, in packs. Each spawns at a random size: bigger ones have more health and hit harder.
	Mistling = { hp = 60, damage = 7, range = 5, cooldown = 1.8, speed = 11, xp = 12, coins = 3, essence = { 1, 2 }, aggro = 22, windup = 0.5, radius = 1.5, hover = 3.6, knock = 1, sizes = { 0.8, 1.35 } },
	-- big and slow: a telegraphed ground slam that hits everyone in the ring. Dodge out or through it.
	Stormhorn = { hp = 340, damage = 18, range = 7.5, cooldown = 3.6, speed = 6.5, scale = 1.3, xp = 70, coins = 18, essence = { 3, 5 }, aggro = 22, windup = 1.1, radius = 3.8, hover = 5.6, knock = 0.2, poise = true, slamRadius = 7.5 },
	-- thorn-backed boar of the Thornwild: paws the ground, marks a lane, then charges down it. Step
	-- sideways out of the lane. Wanders on the ground (hover = standing height); sizes vary a lot.
	-- straw training dummy in the plaza's Practice Yard: never fights back, mends itself, pays nothing
	Dummy = { hp = 500, damage = 0, range = 0, cooldown = 999, speed = 0, xp = 0, coins = 0, essence = { 0, 0 }, aggro = 0, windup = 1, radius = 1.4, hover = 3, knock = 0, poise = true, ground = true, dummy = true },
	Bramblehog = { hp = 150, damage = 14, range = 16, cooldown = 3.6, speed = 10.5, leash = 2.4, xp = 34, coins = 8, essence = { 0, 1 }, drop = { "Thornhide", 1, 2 }, aggro = 30, windup = 1.0, radius = 2.4, hover = 2.1, knock = 0.6, sizes = { 0.75, 1.6 }, ground = true, charge = { length = 22, width = 2.6, time = 0.5 } },
}
Config.Raid = {
	Boss = "Gale Warden",
	BaseHealth = 2200,
	HealthPerExtraPlayer = 0.65, -- +65% health per extra player present at the summon
	SlamDamage = 24,
	SlamRadius = 14,
	SlamTelegraph = 1.4,
	SlamEvery = 7,
	VolleyDamage = 15,
	VolleyRadius = 5,
	VolleyEvery = 9,
	MeleeDamage = 14,
	MeleeRange = 10,
	FirstClear = { coins = 500, shards = 8, cores = 3, xp = 250 },
	Repeat = { coins = 80, xp = 90 },
	PracticeMistlings = 4,
}

-- Sky Arena: co-op wave survival in the hub. Monsters grow tougher each wave; clearing a wave pays
-- everyone standing in the arena. Milestone shards pay once per day each.
Config.Arena = {
	Radius = 30,
	Countdown = 4,
	Break = 7, -- seconds between waves
	MaxWaves = 20,
	HpPerWave = 0.12,
	DmgPerWave = 0.05,
	CoinsPerWave = 10, -- coins for clearing wave n: CoinsPerWave * n
	XPPerWave = 8,
	Milestones = { [5] = 1, [10] = 2, [15] = 3, [20] = 5 }, -- wave = shards, once per day
}

-- The Thornwild: a wild, overgrown island off the plaza. Wayshrines pay once each when first found,
-- forage bushes refill per server, one hidden cache per player per day, Bramblehogs roam.
Config.Wilds = {
	Radius = 58,
	Bramblehogs = 7, -- kept alive in the wilds at once
	RespawnTime = 22,
	WardenScale = 2.6, -- the Cache Warden: a huge Bramblehog guarding the daily cache
	WardenHP = 1.8, -- x the size-scaled health (about 700)
	WardenDamage = 0.85, -- x the size-scaled damage (about 20 a gore)
	WardenStompRadius = 11, -- after each charge it rears up and stomps a ring
	WardenCoins = 60,
	WardenXP = 80,
	ShrineXP = 120,
	ShrineCoins = 40,
	ForageXP = 9,
	ForageRespawn = 75,
	ForageYield = { Thornberry = { 2, 4 }, Wildroot = { 1, 2 } },
	DoublePerLevel = 0.02, -- Exploring level x 2% chance to forage double
	CacheXP = 90,
	CacheCoins = { 60, 140 },
	CacheShardChance = 0.35,
	KillXP = 10, -- Exploring XP for defeating a Bramblehog (on top of Combat XP)
}

-- Monsters for one arena wave: a growing Mistling pack, Stormhorns from wave 3, a Champion every 5th.
function Config.arenaWave(wave: number)
	local list = {}
	for _ = 1, math.min(2 + wave, 9) do
		table.insert(list, { kind = "Mistling" })
	end
	for _ = 1, math.min(math.floor(wave / 3), 3) do
		table.insert(list, { kind = "Stormhorn" })
	end
	if wave % 5 == 0 then
		table.insert(list, { kind = "Stormhorn", champion = true })
	end
	return list
end

-- Weekly reset (Monday 00:00 UTC).
function Config.weekIndex(t: number?): number
	return math.floor(((t or os.time()) - 4 * 86400) / (7 * 86400))
end

Config.Gather = {
	-- hp = strikes needed with a power-1 tool; rich nodes (sparkling) give double yield.
	Rock = { xp = 8, respawn = 60, hp = 4, shardChance = 0.025, gem = "Skyglass", gemChance = 0.03, richChance = 0.12 },
	OreRock = { xp = 14, respawn = 90, hp = 7, shardChance = 0.04, gem = "Skyglass", gemChance = 0.06, richChance = 0.12, tier = 2 },
	Tree = { xp = 9, respawn = 75, hp = 4, shardChance = 0.015, gem = "Amber", gemChance = 0.03, richChance = 0.12 },
}
-- Strike meter: a marker sweeps a bar; Good hits deal the tool's power, Perfect hits double it and build a combo.
Config.Strike = {
	MinInterval = 0.28, -- server-side limit between strikes
	SweepTime = 0.9, -- seconds for one pass of the marker (gets a little faster with Gathering level)
	GoodWidth = 0.26, -- fraction of the bar
	PerfectWidth = 0.07,
	MissDamage = 0.5,
	GemPerCombo = 0.01, -- extra gem chance per Perfect in the current combo
	PerfectXP = 2,
}

-- Tools: higher power means fewer strikes; tier gates tougher nodes. Everyone starts with tier 1 tools.
Config.ToolSlots = { pick = "WornPick", axe = "WornAxe", rod = "WornRod" }
local tools = {
	WornPick = { name = "Worn Pickaxe", tool = "pick", power = 1, tier = 1, sell = 0, color = Color3.fromRGB(140, 120, 100) },
	StonePick = { name = "Cloudstone Pickaxe", tool = "pick", power = 2, tier = 2, sell = 15, color = Color3.fromRGB(160, 166, 178) },
	GlimmerPick = { name = "Glimmer Pickaxe", tool = "pick", power = 3, tier = 3, sell = 60, color = Color3.fromRGB(120, 210, 255) },
	StormPick = { name = "Storm Pickaxe", tool = "pick", power = 5, tier = 4, sell = 160, color = Color3.fromRGB(110, 120, 230) },
	WornAxe = { name = "Worn Axe", tool = "axe", power = 1, tier = 1, sell = 0, color = Color3.fromRGB(140, 120, 100) },
	StoneAxe = { name = "Cloudstone Axe", tool = "axe", power = 2, tier = 2, sell = 15, color = Color3.fromRGB(160, 166, 178) },
	GlimmerAxe = { name = "Glimmer Axe", tool = "axe", power = 3, tier = 3, sell = 60, color = Color3.fromRGB(120, 210, 255) },
	StormAxe = { name = "Storm Axe", tool = "axe", power = 5, tier = 4, sell = 160, color = Color3.fromRGB(110, 120, 230) },
	WornRod = { name = "Worn Rod", tool = "rod", power = 1, tier = 1, sell = 0, color = Color3.fromRGB(140, 120, 100) },
	WoolRod = { name = "Woolline Rod", tool = "rod", power = 2, tier = 2, sell = 40, color = Color3.fromRGB(240, 240, 250) },
	GlimmerRod = { name = "Glimmer Rod", tool = "rod", power = 3, tier = 3, sell = 90, color = Color3.fromRGB(120, 210, 255) },
}
for id, def in tools do
	def.noBag = true
	Config.Items[id] = def
end
local extra = {
	Skyglass = { name = "Skyglass Gem", sell = 45, color = Color3.fromRGB(150, 230, 255) },
	Amber = { name = "Sky Amber", sell = 30, color = Color3.fromRGB(255, 180, 70) },
	Compost = { name = "Compost", sell = 2, color = Color3.fromRGB(110, 84, 58) },
}
for id, def in extra do
	Config.Items[id] = def
end
Config.Items.WardenCore.noBag = true
for _, id in { "Skyglass", "Amber", "Compost", "StonePick", "StoneAxe", "WoolRod", "GlimmerPick", "GlimmerAxe", "GlimmerRod", "StormPick", "StormAxe" } do
	table.insert(Config.ItemOrder, id)
end
local toolRecipes = {
	{ out = "Compost", cost = { Wood = 2, Skywheat = 2 }, level = 1, xp = 4, cat = "Farming", makes = 3 },
	{ out = "StonePick", cost = { Wood = 8, Stone = 16 }, level = 1, xp = 18, cat = "Tools" },
	{ out = "StoneAxe", cost = { Wood = 10, Stone = 12 }, level = 1, xp = 18, cat = "Tools" },
	{ out = "WoolRod", cost = { Wood = 8, Wool = 2 }, level = 3, xp = 26, cat = "Tools" },
	{ out = "GlimmerPick", cost = { Ore = 12, Wood = 10, Skyglass = 1 }, level = 5, xp = 50, cat = "Tools" },
	{ out = "GlimmerAxe", cost = { Ore = 10, Wood = 14, Amber = 1 }, level = 5, xp = 50, cat = "Tools" },
	{ out = "GlimmerRod", cost = { Ore = 8, Glowgill = 4, Amber = 1 }, level = 6, xp = 55, cat = "Tools" },
	{ out = "StormPick", cost = { Ore = 24, Stormray = 2, Skyglass = 3, MistEssence = 10 }, level = 10, xp = 110, cat = "Tools" },
	{ out = "StormAxe", cost = { Ore = 20, Stormray = 2, Amber = 3, MistEssence = 10 }, level = 10, xp = 110, cat = "Tools" },
}
for i, r in toolRecipes do
	table.insert(Config.Recipes, i, r)
end

-- Bag: everything you carry except tools, gear and Warden Cores shares one capacity.
Config.Bag = {
	{ size = 80 },
	{ size = 150, coins = 250, cost = {} },
	{ size = 250, coins = 800, cost = { Wool = 3 } },
	{ size = 400, coins = 2000, cost = { Wool = 8, Skyglass = 2 } },
	{ size = 600, coins = 5500, cost = { Wool = 12, Amber = 4, Skyglass = 4 } },
	{ size = 900, coins = 14000, cost = { Wool = 20, WardenCore = 2 } },
}
function Config.bagUsed(inv): number
	local n = 0
	for id, c in inv do
		local def = Config.Items[id]
		if def and not def.noBag and not def.weapon and not def.armor then
			n += c
		end
	end
	return n
end

-- Crop care: watering once per crop skips part of its growth; compost is used automatically at planting.
Config.Farm = {
	WaterSkip = 0.3, -- fraction of the grow time removed by watering
	SilverChance = 0.18,
	GoldChance = 0.03,
	PerLevel = 0.004, -- extra silver and gold chance per Farming level
	WaterBonus = 0.12,
	CompostBonus = 0.15,
	SilverMult = 1.5,
	GoldMult = 2.5,
	CompostYield = 1,
}

Config.Fishing = {
	minWait = 2.5,
	maxWait = 6.5,
	baseWindow = 1.3,
	windowPerLevel = 0.02,
	maxWindow = 2.3,
	cooldown = 1.0,
	-- after the hook, a reel bar: { zone width (share of the bar), seconds per sweep }. Rarer catches
	-- fight harder: a narrower zone and a faster marker. Each rod tier widens the zone a little.
	reel = {
		Mistfin = { 0.28, 1.15 },
		Glowgill = { 0.2, 0.95 },
		Stormray = { 0.12, 0.72 },
		Shard = { 0.16, 0.85 },
		Driftwood = { 0.34, 1.3 },
	},
	reelPerRod = 0.03,
	doubleOnPerfect = 0.25,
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

-- Sky Plaza hub: a daily market, a daily gift with a login streak, the Cloudhop Climb and Starfall.
Config.Hub = {
	Radius = 88,
	-- Each day the market offers MarketOffers deals from this pool, the same for everyone. Prices
	-- sit well above the sell value, so buying is a shortcut to a goal and never a coin loop.
	MarketPool = {
		{ item = "Skyglass", amount = 1, price = 140, limit = 2 },
		{ item = "Amber", amount = 1, price = 95, limit = 2 },
		{ item = "Wool", amount = 2, price = 70, limit = 3 },
		{ item = "Ore", amount = 5, price = 55, limit = 4 },
		{ item = "MistEssence", amount = 3, price = 30, limit = 4 },
		{ item = "Compost", amount = 6, price = 20, limit = 5 },
		{ item = "BerryTart", amount = 2, price = 70, limit = 3 },
		{ item = "SunStew", amount = 1, price = 120, limit = 2 },
		{ item = "Glowgill", amount = 3, price = 40, limit = 3 },
		{ item = "Stormray", amount = 1, price = 90, limit = 1 },
		{ item = "Egg", amount = 3, price = 32, limit = 3 },
	},
	MarketOffers = 4,
	-- Daily gift: coins grow with the streak of consecutive days (capped), Sky Shards on every 7th day.
	Gift = { base = 40, perDay = 20, maxDay = 7, shardsEvery = 7, shards = 3 },
	-- Cloudhop Climb: a floating parkour course; the first finish each day pays out.
	Climb = { coins = 80, shards = 1, steps = 22, height = 90 },
	-- Starfall: every few minutes stars rain over the plaza for everyone to catch.
	Starfall = { every = 10 * 60, duration = 50, interval = 1.1, coins = { 4, 9 }, shardChance = 0.04 },
}

function Config.dayIndex(t: number?): number
	return math.floor((t or os.time()) / 86400)
end

-- The market's offers for a day: indices into Config.Hub.MarketPool, identical on server and client.
function Config.marketOffers(day: number): { number }
	local rng = Random.new(day * 7919 + 17)
	local pool = {}
	for i = 1, #Config.Hub.MarketPool do
		table.insert(pool, i)
	end
	local list = {}
	for _ = 1, Config.Hub.MarketOffers do
		table.insert(list, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	return list
end

-- Day/night cycle: one full day every DayLength seconds, with daylight lasting DayShare of it.
Config.Sky = { DayLength = 20 * 60, DayShare = 0.7 }

return Config
