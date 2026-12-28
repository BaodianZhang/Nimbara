--!strict
-- Lanterns: the lanterns a player can carry, and the shrine lanterns they can set down.
--
-- Every lantern hangs from the belt with its own colour, light and effect style. The shrine lanterns (place = {...})
-- can also be set on the ground with L: a circle of light that gives everyone standing in it a buff for a while.
-- Earned only: coins and things monsters drop (Moon Shards, Moonlit Petals, Midnight Drake Scales). Nothing random.
--
-- Read by the server (src/server/Lanterns.luau: owning, crafting, placing, buffs) and the client
-- (LanternFx.client.luau draws them, LanternPage.luau is the Menu page).

local Lanterns = {}

export type Buff = { heal: number?, dealt: number?, taken: number? }

-- buffs a shrine lantern's circle gives. heal: share of max health restored per second; dealt / taken: damage
-- multipliers. The same buff from two lanterns counts once; different buffs stack (two players, two lanterns).
Lanterns.Buffs = {
	Hearth = { name = "Hearth", text = "Restores 3% health each second", heal = 0.03 },
	Ward = { name = "Ward", text = "Take 20% less damage", taken = 0.8 },
	Valor = { name = "Valor", text = "Deal 15% more damage", dealt = 1.15 },
	Moonlight = { name = "Moonlight", text = "Heal 2% a second, +10% damage, 10% less taken", heal = 0.02, dealt = 1.1, taken = 0.9 },
}

-- a placed lantern burns this long, and can be set down again this long after it was placed
Lanterns.PlaceTime = 45
Lanterns.Cooldown = 90

-- tier colours for the Menu page
Lanterns.TierColor = {
	Common = Color3.fromRGB(214, 206, 190),
	Uncommon = Color3.fromRGB(150, 226, 160),
	Rare = Color3.fromRGB(140, 196, 255),
	Epic = Color3.fromRGB(214, 160, 255),
	Legendary = Color3.fromRGB(255, 210, 120),
}

-- id, name, tier, blurb; look: the carried paper lantern's paper colour (hue 0..1, saturation and brightness
-- scales; nil = its own red), flame (light colour), fx (effect style, LanternFx), light (brightness, range);
-- place: the shrine lantern set down with L (buff, circle radius, stone tint); cost: coins and items.
Lanterns.List = {
	{
		id = "Paper", name = "Paper Lantern", tier = "Common",
		blurb = "A red paper lantern with a warm, steady glow.",
		flame = Color3.fromRGB(255, 196, 120), fx = "glow", light = { 1.3, 13 },
		cost = nil, -- everyone has it
	},
	{
		id = "Sakura", name = "Sakura Lantern", tier = "Uncommon",
		blurb = "Soft pink paper. Blossom petals drift from its light.",
		paper = { 0.93, 0.55, 1.18 }, flame = Color3.fromRGB(255, 186, 214), fx = "petals", light = { 1.3, 13 },
		cost = { coins = 1500 },
	},
	{
		id = "Firefly", name = "Firefly Lantern", tier = "Uncommon",
		blurb = "Leaf-green paper. Fireflies circle it and blink.",
		paper = { 0.3, 0.7, 1.0 }, flame = Color3.fromRGB(206, 255, 150), fx = "fireflies", light = { 1.2, 13 },
		cost = { coins = 2500, MoonShard = 10 },
	},
	{
		id = "Moonglass", name = "Moonglass Lantern", tier = "Rare",
		blurb = "Pale as moonlight. Silver motes rise around it.",
		paper = { 0.6, 0.3, 1.3 }, flame = Color3.fromRGB(190, 220, 255), fx = "moonmotes", light = { 1.5, 15 },
		cost = { MoonShard = 40, MoonlitPetal = 1 },
	},
	{
		id = "Ember", name = "Ember Lantern", tier = "Rare",
		blurb = "Smoky orange paper. Cinders float up from its flame.",
		paper = { 0.055, 0.95, 0.85 }, flame = Color3.fromRGB(255, 150, 70), fx = "cinders", light = { 1.6, 14 },
		cost = { coins = 6000, DrakeScale = 1 },
	},
	{
		id = "Hearth", name = "Hearth Lantern", tier = "Epic",
		blurb = "A stone shrine lantern with a hearth fire inside.",
		paper = { 0.08, 0.75, 1.1 }, flame = Color3.fromRGB(255, 176, 96), fx = "cinders", light = { 1.6, 15 },
		place = { buff = "Hearth", radius = 18 },
		cost = { coins = 8000, MoonShard = 60, DrakeScale = 1 },
	},
	{
		id = "Warding", name = "Warding Lantern", tier = "Epic",
		blurb = "Spirit fire that turns blows aside.",
		paper = { 0.55, 0.65, 1.1 }, flame = Color3.fromRGB(130, 210, 255), fx = "wisps", light = { 1.6, 15 },
		place = { buff = "Ward", radius = 20 },
		cost = { coins = 10000, MoonShard = 80, MoonlitPetal = 2 },
	},
	{
		id = "Valor", name = "Valor Lantern", tier = "Epic",
		blurb = "Crimson and gold. Its sparks put fight in you.",
		paper = { 0.99, 0.9, 1.0 }, flame = Color3.fromRGB(255, 120, 90), fx = "sparks", light = { 1.7, 15 },
		place = { buff = "Valor", radius = 20 },
		cost = { coins = 12000, MoonShard = 60, DrakeScale = 2, MoonlitPetal = 1 },
	},
	{
		id = "Moonlit", name = "Moonlit Shrine Lantern", tier = "Legendary",
		blurb = "Lit from the Moonwell itself. Mends, guards and strengthens.",
		paper = { 0.74, 0.35, 1.3 }, flame = Color3.fromRGB(214, 196, 255), fx = "moonmotes", light = { 1.9, 17 },
		place = { buff = "Moonlight", radius = 26, stone = { 0.74, 0.2, 1.35 } },
		cost = { coins = 25000, MoonShard = 150, DrakeScale = 4, MoonlitPetal = 4 },
	},
}

Lanterns.byId = {} :: { [string]: any }
for i, l in Lanterns.List do
	l.order = i
	Lanterns.byId[l.id] = l
end

Lanterns.Starter = "Paper"

-- the cost as short text: "1,500 coins · 10 Moon Shards"
local ITEM_NAMES = { MoonShard = "Moon Shard", MoonlitPetal = "Moonlit Petal", DrakeScale = "Drake Scale" }
local ITEM_ORDER = { "MoonShard", "MoonlitPetal", "DrakeScale" }
local function commas(n: number): string
	local s = tostring(math.floor(n))
	while true do
		local k
		s, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
		if k == 0 then
			return s
		end
	end
end
Lanterns.commas = commas

-- the cost as a list of { label, item key (or "coins"), amount } in a fixed order
function Lanterns.costParts(cost): { { any } }
	local out = {}
	if not cost then
		return out
	end
	if cost.coins then
		table.insert(out, { commas(cost.coins) .. " coins", "coins", cost.coins })
	end
	for _, k in ITEM_ORDER do
		local n = cost[k]
		if n then
			table.insert(out, { n .. " " .. ITEM_NAMES[k] .. (if n > 1 then "s" else ""), k, n })
		end
	end
	return out
end

-- Paper colours: the paper lantern's reds turned to this lantern's hue; its gold trims, dark ribs and the flame
-- glow keep their own colours. look = { hue, saturation scale, brightness scale }.
function Lanterns.recolor(look: { number }?): ((Color3) -> Color3)?
	if not look then
		return nil
	end
	local hue, sk, vk = look[1], look[2], look[3]
	return function(c: Color3): Color3
		local h, s, v = c:ToHSV()
		local red = (h < 0.05 or h > 0.9) and s > 0.3 and v > 0.25
		if not red then
			return c
		end
		return Color3.fromHSV(hue, math.clamp(s * sk, 0, 1), math.clamp(v * vk, 0, 1))
	end
end

return Lanterns
