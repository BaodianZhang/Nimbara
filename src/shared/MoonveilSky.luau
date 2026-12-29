-- MoonveilSky: Moonveil's own sky (task 019). Moonveil never sees full day: its servers drift slowly from blue-hour
-- dusk (the sky still holds colour, lanterns already glow) to high moonlight and back, about 12 minutes each way,
-- eased at both ends so nothing ever visibly jumps. The presets are the ones from tools/moonveil2/MoonveilLook.
--
-- Server: Hub's sky loop calls MoonveilSky.run() instead of the day cycle on a "moonveil" server. It sets the
-- workspace attribute MoonveilSky, and the client's Ambience then leaves the grade, bloom, rays and grass alone.
-- Studio preview: MoonveilSky.write(0..1) sets the look at that point of the drift; MoonveilSky.at(k) reads it.

local Lighting = game:GetService("Lighting")

local MoonveilSky = {}

MoonveilSky.PERIOD = 24 * 60 -- seconds for dusk -> moonlight -> dusk

local DUSK = {
	ClockTime = 17.75, -- the sun just above the horizon: at 18.35 it had set, so no direct light, long shadows or god rays (lighting r37)
	Brightness = 2.1,
	Ambient = Color3.fromRGB(64, 66, 96),
	OutdoorAmbient = Color3.fromRGB(146, 138, 142), -- soft rose shade, not violet: sakura stays pink, oaks stay green
	ColorShift_Top = Color3.fromRGB(255, 206, 168),
	ColorShift_Bottom = Color3.fromRGB(176, 150, 170),
	EnvironmentDiffuseScale = 0.55,
	EnvironmentSpecularScale = 0.26, -- low shine: players and their clothes never glint or wash out
	ExposureCompensation = 0,
	-- atmosphere
	aDensity = 0.33,
	aOffset = 0.18,
	aColor = Color3.fromRGB(236, 204, 206),
	aDecay = Color3.fromRGB(170, 120, 140),
	aGlare = 0.35,
	aHaze = 1.7,
	-- bloom, grade, rays, depth, clouds
	bIntensity = 0.55,
	bSize = 30,
	bThreshold = 1.5,
	gBrightness = 0.02,
	gContrast = 0.07,
	gSaturation = 0.13,
	gTint = Color3.fromRGB(255, 244, 236),
	rIntensity = 0.11, -- the low dusk sun: long soft god rays through the canopy
	rSpread = 0.78,
	dFar = 0.12,
	cCover = 0.56,
	cDensity = 0.55,
	cColor = Color3.fromRGB(255, 226, 236),
}

local NIGHT = {
	ClockTime = 23.6, -- the moon well up; never past midnight so the drift back never wraps the clock
	Brightness = 1.4,
	Ambient = Color3.fromRGB(56, 62, 100),
	OutdoorAmbient = Color3.fromRGB(96, 116, 160), -- silver-blue moonlight rather than violet
	ColorShift_Top = Color3.fromRGB(200, 222, 255),
	ColorShift_Bottom = Color3.fromRGB(104, 124, 168),
	EnvironmentDiffuseScale = 0.5,
	EnvironmentSpecularScale = 0.3,
	ExposureCompensation = 0.1,
	aDensity = 0.36,
	aOffset = 0.22,
	aColor = Color3.fromRGB(146, 166, 210),
	aDecay = Color3.fromRGB(66, 86, 140),
	aGlare = 0.2,
	aHaze = 1.9,
	bIntensity = 0.7,
	bSize = 34,
	bThreshold = 1.35,
	gBrightness = 0.03,
	gContrast = 0.08,
	gSaturation = 0.06,
	gTint = Color3.fromRGB(240, 244, 255),
	rIntensity = 0.02,
	rSpread = 0.5,
	dFar = 0.14,
	cCover = 0.5,
	cDensity = 0.5,
	cColor = Color3.fromRGB(190, 200, 240),
}

-- the look at k (0 = dusk, 1 = moonlight)
function MoonveilSky.at(k: number)
	local out = {}
	for key, a in DUSK do
		local b = NIGHT[key]
		out[key] = if typeof(a) == "Color3" then a:Lerp(b, k) else a + (b - a) * k
	end
	return out
end

-- where in the drift we are at server time `t`: a smootherstep ping-pong, so it lingers at both ends
function MoonveilSky.phase(t: number): number
	local x = (t % MoonveilSky.PERIOD) / MoonveilSky.PERIOD
	x = if x < 0.5 then x * 2 else (1 - x) * 2
	return x * x * x * (x * (x * 6 - 15) + 10)
end

local fx: { [string]: Instance } = {}

local noCreate = false -- the client (SkySync) paints only what Lighting holds; the server makes what is missing
local function effect(class: string, name: string?): any
	local key = name or class
	local e = fx[key]
	if e and e.Parent then
		return e
	end
	e = if name then Lighting:FindFirstChild(name) else Lighting:FindFirstChildOfClass(class)
	if noCreate and not (e and e:IsA(class)) then
		return nil
	end
	if not e or not e:IsA(class) then
		e = Instance.new(class)
		e.Name = name or ("MoonveilSky" .. class)
		e.Parent = Lighting
	end
	fx[key] = e
	return e
end

function MoonveilSky.write(k: number, clientSide: boolean?)
	noCreate = clientSide == true
	local s = MoonveilSky.at(k)
	Lighting.ClockTime = s.ClockTime
	Lighting.GeographicLatitude = 28
	Lighting.Brightness = s.Brightness
	Lighting.Ambient = s.Ambient
	Lighting.OutdoorAmbient = s.OutdoorAmbient
	Lighting.ColorShift_Top = s.ColorShift_Top
	Lighting.ColorShift_Bottom = s.ColorShift_Bottom
	Lighting.EnvironmentDiffuseScale = s.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = s.EnvironmentSpecularScale
	Lighting.ExposureCompensation = s.ExposureCompensation
	Lighting.ShadowSoftness = 0.2 -- crisper dappled light under the canopy (lighting r39)
	local atm = effect("Atmosphere")
	if atm then
		atm.Density, atm.Offset, atm.Color, atm.Decay, atm.Glare, atm.Haze =
			s.aDensity, s.aOffset, s.aColor, s.aDecay, s.aGlare, s.aHaze
	end
	local bloom = effect("BloomEffect")
	if bloom then
		bloom.Intensity, bloom.Size, bloom.Threshold = s.bIntensity, s.bSize, s.bThreshold
	end
	-- the place's day grade is the one Ambience drives elsewhere; here it carries Moonveil's grade
	local grade = effect("ColorCorrectionEffect", "NimbaraGrade")
	if grade then
		grade.Brightness, grade.Contrast, grade.Saturation, grade.TintColor =
			s.gBrightness, s.gContrast, s.gSaturation, s.gTint
	end
	local rays = effect("SunRaysEffect")
	if rays then
		rays.Intensity, rays.Spread = s.rIntensity, s.rSpread
	end
	local depth = effect("DepthOfFieldEffect")
	if depth then
		depth.FarIntensity, depth.FocusDistance, depth.InFocusRadius, depth.NearIntensity = s.dFar, 90, 120, 0
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		clouds.Cover, clouds.Density, clouds.Color = s.cCover, s.cDensity, s.cColor
	end
end

-- the server loop (never returns)
function MoonveilSky.run()
	workspace:SetAttribute("MoonveilSky", true)
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.MoonAngularSize = 18
		sky.StarCount = 6000
	end
	while true do
		local frozen = game:GetService("RunService"):IsStudio() and workspace:GetAttribute("FreezeMoonveil")
		MoonveilSky.write(if type(frozen) == "number" then frozen else MoonveilSky.phase(workspace:GetServerTimeNow()))
		task.wait(0.5)
	end
end

return MoonveilSky
