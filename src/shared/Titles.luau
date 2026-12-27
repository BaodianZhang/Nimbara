--!strict
-- The titles a player has earned, worked out from their hunt counts (the save's `hunts` table, which the
-- client also gets in its state). Shared by the Wardrobe (where titles are chosen) and the Menu's Hero page.
--   Titles.earned(hunts) -> { { title, rank, note?, moon? } }, best first

local Config = require(script.Parent.Config)

local Titles = {}

function Titles.earned(hunts: { [string]: any }?): { { title: string, rank: number, note: string?, moon: boolean? } }
	local HC = Config.Hunts
	local list = {}
	hunts = hunts or {}
	local h = hunts :: { [string]: any }
	for kind in HC.Names do
		local n = h[kind] or 0
		for i, m in HC.Milestones do
			if n >= m then
				table.insert(list, { title = HC.Names[kind] .. " " .. HC.Ranks[i], rank = i, note = string.format("Defeated %d", m) })
			end
		end
	end
	for k, v in h do
		if type(k) == "string" and string.sub(k, 1, 8) == "moonlit:" and type(v) == "number" and v > 0 then
			table.insert(list, { title = "Moonlit Hunter", rank = 0, moon = true, note = "Felled a Moonlit beast" })
			break
		end
	end
	table.sort(list, function(a, b)
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.title < b.title
	end)
	return list
end

return Titles
