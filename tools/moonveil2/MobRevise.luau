-- MobRevise: phase 3 revision of the kept Moonveil monsters (task 019). Installed as
-- ServerStorage.NimbaraDev.MobRevise. The rigs, meshes and MobFx animations stay; this changes their look.
--
-- Petalwolf, "moonlit": the near-black navy body and hot pink spikes became a moonlit slate-indigo with blossom
-- pink petals, a pale jade ruff and soft moon-cyan glints, so the pack reads calm and lovely in the dusk
-- palette instead of harsh (tried offline first: tools/moonveil2/palettes/petalwolf_moonlit.json with
-- meshview.py --recolor). Colours go by the part's name suffix (Body_Fur, LegFL_Rose ...), so the template
-- and every clone change the same way; the template's previous colours are kept as OldColor attributes.
--
--   local MR = require(NimbaraDev.MobRevise)
--   MR.petalwolf(game.ServerStorage.MoonveilCast.Petalwolf)  -- -> number of parts recoloured
--   MR.undo(model)                                            -- back to OldColor

local MR = {}

local C = Color3.fromRGB

MR.PETALWOLF = {
	Fur = C(58, 72, 112), -- body: moonlit slate indigo (was 16, 33, 53)
	Tuft = C(92, 112, 156), -- fur tufts catch the moon (was 40, 62, 91)
	Ruff = C(150, 168, 206), -- paw ruffs (was 64, 87, 126)
	Jade = C(70, 150, 150), -- jade ruff (was 17, 81, 98)
	Rose = C(244, 158, 184), -- petals: blossom pink (was 252, 83, 141)
	DarkRose = C(214, 112, 150), -- petal shadows (was 174, 34, 95)
	Blush = C(255, 214, 224), -- petal tips (was 255, 161, 186)
	Flash = C(170, 236, 255), -- claws: soft moon cyan (was 66, 245, 255)
	Aqua = C(180, 240, 255), -- eyes (was 66, 230, 238)
	Ink = C(40, 40, 70), -- face mask (was 14, 6, 40)
}

local function recolour(model: Instance, map): number
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local key = d.Name:match("_(%a+)%d*$")
			local col = key and map[key]
			if col then
				if typeof(d:GetAttribute("OldColor")) ~= "Color3" then
					d:SetAttribute("OldColor", d.Color)
				end
				d.Color = col
				n += 1
			end
		end
	end
	return n
end

function MR.petalwolf(model: Instance): number
	local n = recolour(model, MR.PETALWOLF)
	model:SetAttribute("Revision", "moonlit 2026-12-24")
	return n
end

function MR.undo(model: Instance): number
	local n = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and typeof(d:GetAttribute("OldColor")) == "Color3" then
			d.Color = d:GetAttribute("OldColor")
			d:SetAttribute("OldColor", nil)
			n += 1
		end
	end
	model:SetAttribute("Revision", nil)
	return n
end

return MR
