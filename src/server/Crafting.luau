-- Crafting at the island workbench.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Nimbara.Config)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Crafting = {}

local byOut = {}
for _, r in Config.Recipes do
	byOut[r.out] = r
end
Crafting.ByOut = byOut

function Crafting.craft(player: Player, out, count)
	local recipe = type(out) == "string" and byOut[out]
	local data = DataService.get(player)
	if not recipe or not data then
		return false, "Unknown recipe"
	end
	if Progress.level(player, "Crafting") < recipe.level then
		return false, "Requires Crafting level " .. recipe.level
	end
	count = math.clamp(math.floor(tonumber(count) or 1), 1, 10)
	-- craft as many as the materials allow, up to the requested count
	local made = 0
	for _ = 1, count do
		if not Progress.take(player, recipe.cost) then
			break
		end
		made += 1
	end
	if made == 0 then
		return false, "Not enough materials"
	end
	local got = Progress.addItem(player, recipe.out, made * (recipe.makes or 1))
	data.stats.crafted += made
	Progress.addXP(player, "Crafting", recipe.xp * made)
	Progress.challenge(player, "craft", made)
	local def = Config.Items[recipe.out]
	Progress.notify(player, string.format("Crafted %s%s", if got > 1 then got .. "x " else "", def.name), "gain")
	-- the first weapon or armour you make is equipped automatically; better tools replace worse ones
	if def.weapon and data.gear.weapon == "" then
		data.gear.weapon = recipe.out
	elseif def.armor and data.gear.armor == "" then
		data.gear.armor = recipe.out
	elseif def.tool then
		local current = Config.Items[data.gear[def.tool]] or Config.Items[Config.ToolSlots[def.tool]]
		if def.tier > current.tier then
			data.gear[def.tool] = recipe.out
			Progress.notify(player, def.name .. " equipped", "info")
		end
	end
	Progress.push(player)
	return true
end

return Crafting
