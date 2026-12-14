-- FxTextures: Nimbara's own combat effect textures (flipbooks, slash and wind streaks, rings,
-- glows, manga ink shapes). Every one is original, drawn by tools/make_fx_textures.py
-- (PNGs in assets/fx, upload record in assets/fx/UPLOADED.md). All are white on transparent
-- (except the colour aura ring, and the dark rim of smear_edge) so effects tint them.
local ContentProvider = game:GetService("ContentProvider")

local FxTextures = {}

local IDS: { [string]: number } = {
	slash_streak = 81689949345348,
	wind_streak = 94824056946660,
	smoke_flipbook = 83300347400617, -- 4x4 flipbook
	spark_flipbook = 114336787589157, -- 4x4 flipbook
	energy_ring = 119801920010271,
	shock_ring = 84179468275193,
	core_glow = 139402411404347,
	glint_star = 108952111147858,
	light_streak = 96134671539175,
	ink_slash_a = 74435070981534,
	ink_slash_b = 126702438424438,
	ink_slash_c = 125053005967829,
	focus_lines = 72522242150466,
	smear_edge = 92405269760558, -- mesh smear: streaked body, white leading edge, dark outer rim
}

local uris: { [string]: string } = {}
for name, id in IDS do
	uris[name] = "rbxassetid://" .. id
end

-- "rbxassetid://..." for a texture name (errors on a typo, so a missing texture is caught early)
function FxTextures.uri(name: string): string
	return assert(uris[name], "no FxTexture named " .. name)
end
function FxTextures.content(name: string): Content
	return Content.fromUri(FxTextures.uri(name))
end

-- warm the cache so the first big hit does not pop in untextured
task.spawn(function()
	local list = {}
	for _, uri in uris do
		local d = Instance.new("Decal")
		d.Texture = uri
		table.insert(list, d)
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
end)

return FxTextures
