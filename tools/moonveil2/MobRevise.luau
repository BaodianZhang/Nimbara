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
--   MR.monster(game.ServerStorage.MoonveilCast.Rootwarden)    -- the other four monsters, each by its own map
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

-- The other four Moonveil monsters, by the same rules: each keeps its own colour (the warden's moss and bark, the
-- mantis's camellia red, the tidepin's tide blue, the bat's amethyst), the hot and harsh tones soften toward the
-- dusk palette, near-black ink lifts to deep indigo, and the glints become soft moon cyan.
MR.MONSTERS = {
	Rootwarden = {
		Bark = C(78, 70, 96), -- (was 64, 51, 79)
		Oak = C(84, 66, 78), -- (was 65, 43, 53)
		Edge = C(128, 108, 134), -- (was 114, 81, 107)
		Stone = C(104, 104, 124), -- moonstone (was 81, 73, 86)
		Moss = C(118, 176, 146), -- (was 134, 181, 126)
		Fern = C(70, 150, 140), -- (was 71, 148, 122)
		Olive = C(140, 160, 104), -- (was 130, 148, 70)
		Rose = C(240, 140, 172), -- (was 252, 83, 141)
		Pink = C(255, 200, 216), -- (was 255, 173, 204)
		Stamen = C(255, 220, 150), -- (was 255, 203, 85)
		Flash = C(170, 236, 255), -- (was 66, 245, 255)
		Aqua = C(180, 240, 255), -- (was 66, 230, 238)
		Ink = C(40, 40, 70), -- (was 14, 6, 40)
	},
	CamelliaMantis = {
		Ruby = C(214, 92, 118), -- camellia (was 226, 49, 86)
		Wine = C(112, 46, 84), -- (was 101, 20, 67)
		DarkRose = C(176, 72, 118), -- (was 174, 34, 95)
		Peony = C(236, 146, 178), -- (was 231, 105, 154)
		Flame = C(255, 180, 140), -- peach (was 255, 143, 79)
		Rose = C(240, 140, 172), -- (was 252, 83, 141)
		Stamen = C(255, 220, 150), -- (was 255, 203, 85)
		Ink = C(40, 40, 70), -- (was 14, 6, 40)
	},
	Tidepin = {
		Steel = C(84, 108, 146), -- (was 69, 88, 124)
		Cyan = C(70, 178, 206), -- (was 0, 190, 222)
		Flash = C(170, 236, 255), -- (was 66, 245, 255)
		Aqua = C(150, 236, 250), -- (was 66, 230, 238)
		Ink = C(40, 40, 70), -- (was 14, 6, 40)
	},
	Shardbat = {
		Bat = C(70, 56, 120), -- (was 50, 23, 97)
		Violet = C(124, 92, 180), -- (was 109, 55, 167)
		Amethyst = C(170, 130, 232), -- (was 158, 85, 236)
		Magic = C(236, 186, 255), -- (was 235, 145, 255)
		Lilac = C(190, 164, 224), -- (was 171, 126, 208)
		Peony = C(236, 146, 178), -- (was 231, 105, 154)
		Ink = C(40, 40, 70), -- (was 14, 6, 40)
	},
}

-- MR.monster(MoonveilCast.Shardbat) recolours any of the four by its own map
function MR.monster(model: Instance): number
	local map = MR.MONSTERS[model.Name]
	if not map then
		return 0
	end
	local n = recolour(model, map)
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
