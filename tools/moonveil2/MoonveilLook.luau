-- MoonveilLook: the lighting and sky for the rebuilt island (task 019), from the style guide in PLAN.md.
--   Genshin-like: one colour story (moonlit blue-violet sky, jade ground, blossom pink, warm lantern gold), a soft
--   watercolour grade, layered haze so distant hills fade instead of ending.
--   Wukong-like: real depth: near detail sharp, the far island softened by haze and a gentle far blur.
-- Blue-hour dusk by default (the sky still holds colour, lanterns already glow); `night = true` for full moonlight.
--
--   local Look = require(folder.MoonveilLook)
--   local restore = Look.apply({ night = false })   -- returns a function that puts everything back exactly
--   restore()
-- Apply it in Edit only for previews; in game, the Moonveil client applies it on arrival and restores on leaving.

local Lighting = game:GetService("Lighting")

local Look = {}

Look.dusk = {
	lighting = {
		ClockTime = 18.35,
		GeographicLatitude = 28,
		Brightness = 2.1,
		Ambient = Color3.fromRGB(64, 66, 96),
		OutdoorAmbient = Color3.fromRGB(118, 116, 150),
		ColorShift_Top = Color3.fromRGB(255, 212, 186),
		ColorShift_Bottom = Color3.fromRGB(150, 140, 200),
		EnvironmentDiffuseScale = 0.55,
		EnvironmentSpecularScale = 0.45,
		ShadowSoftness = 0.35,
		ExposureCompensation = 0.1,
	},
	atmosphere = {
		Density = 0.33,
		Offset = 0.18,
		Color = Color3.fromRGB(204, 192, 232),
		Decay = Color3.fromRGB(112, 108, 168),
		Glare = 0.35,
		Haze = 1.7,
	},
	bloom = { Intensity = 0.55, Size = 30, Threshold = 1.35 },
	grade = { Brightness = 0.02, Contrast = 0.07, Saturation = 0.1, TintColor = Color3.fromRGB(255, 246, 250) },
	rays = { Intensity = 0.05, Spread = 0.55 },
	depth = { FarIntensity = 0.12, FocusDistance = 90, InFocusRadius = 120, NearIntensity = 0 },
	clouds = { Cover = 0.56, Density = 0.55, Color = Color3.fromRGB(255, 226, 236) },
}

Look.night = {
	lighting = {
		ClockTime = 0.3,
		GeographicLatitude = 28,
		Brightness = 1.4,
		Ambient = Color3.fromRGB(56, 62, 100),
		OutdoorAmbient = Color3.fromRGB(96, 108, 160),
		ColorShift_Top = Color3.fromRGB(196, 214, 255),
		ColorShift_Bottom = Color3.fromRGB(120, 110, 180),
		EnvironmentDiffuseScale = 0.5,
		EnvironmentSpecularScale = 0.55,
		ShadowSoftness = 0.4,
		ExposureCompensation = 0.25,
	},
	atmosphere = {
		Density = 0.36,
		Offset = 0.22,
		Color = Color3.fromRGB(150, 160, 214),
		Decay = Color3.fromRGB(78, 84, 140),
		Glare = 0.2,
		Haze = 1.9,
	},
	bloom = { Intensity = 0.7, Size = 34, Threshold = 1.2 },
	grade = { Brightness = 0.03, Contrast = 0.08, Saturation = 0.06, TintColor = Color3.fromRGB(240, 244, 255) },
	rays = { Intensity = 0.02, Spread = 0.4 },
	depth = { FarIntensity = 0.14, FocusDistance = 90, InFocusRadius = 120, NearIntensity = 0 },
	clouds = { Cover = 0.5, Density = 0.5, Color = Color3.fromRGB(190, 200, 240) },
}

local TAG = "MoonveilLook"

local function set(inst: Instance, props, saved)
	local before = {}
	for k, v in props do
		before[k] = (inst :: any)[k]
		;(inst :: any)[k] = v
	end
	table.insert(saved, function()
		for k, v in before do
			(inst :: any)[k] = v
		end
	end)
end

-- apply the look; every effect it needs is found or made (made ones are tagged and removed by restore)
function Look.apply(opts: { night: boolean? }?)
	local preset = if opts and opts.night then Look.night else Look.dusk
	local saved = {}
	set(Lighting, preset.lighting, saved)
	local function effect(class: string, props, own: boolean?)
		-- reuse the place's own effect of that class (one bloom, one atmosphere), or add our own
		local e = if own then nil else Lighting:FindFirstChildOfClass(class)
		if not e then
			e = Instance.new(class)
			e.Name = TAG .. class
			e.Parent = Lighting
			table.insert(saved, function()
				e:Destroy()
			end)
		end
		set(e, props, saved)
	end
	effect("Atmosphere", preset.atmosphere)
	effect("BloomEffect", preset.bloom)
	effect("ColorCorrectionEffect", preset.grade, true) -- the place has several gameplay tints; never borrow one
	effect("SunRaysEffect", preset.rays)
	effect("DepthOfFieldEffect", preset.depth)
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if not clouds then
		clouds = Instance.new("Clouds")
		clouds.Name = TAG .. "Clouds"
		clouds.Parent = workspace.Terrain
		table.insert(saved, function()
			clouds:Destroy()
		end)
	end
	set(clouds, preset.clouds, saved)
	return function()
		for i = #saved, 1, -1 do
			saved[i]()
		end
	end
end

return Look
