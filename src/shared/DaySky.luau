-- DaySky: the day and night look of every server except Moonveil's (Hub.skyLoop on the server; SkySync on the
-- client). It is a pure function of server time, so a client can paint exactly the server's sky from its very
-- first frame and repaint it every frame: no wrong light while the server's first write is in flight, and nothing
-- stale to blend back from after the window has been in the background.
--
-- Nimbara's sky: a painted palette per hour instead of one tint lerped day-to-night. Lilac-and-rose dawns, a clear
-- turquoise day with a bright haze along the cloud sea, amber-to-magenta sunsets with strong sun glare, and an
-- indigo-teal night under a big moon. The cloud deck takes the colour of the hour and its cover drifts slowly with
-- a weather noise, so no two evenings look the same.

local Lighting = game:GetService("Lighting")

local DaySky = {}

DaySky.DayLength = 20 * 60
DaySky.DayShare = 0.5

local rgb = Color3.fromRGB
local SKY_KEYS = {
	-- clock, horizon (Atmosphere.Color), far sky (Decay), haze, glare, density, cloud colour, outdoor ambient, sun tint (ColorShift_Top)
	-- nights are moonlit blue, not black: a bluer horizon, a lifted cool fill and a pale moon tint (lighting pass r1-r2)
	{ 0, rgb(72, 90, 150), rgb(30, 40, 92), 1.2, 0, 0.34, rgb(126, 138, 184), rgb(104, 120, 178), rgb(120, 140, 200) },
	{ 4.6, rgb(78, 88, 152), rgb(34, 40, 96), 1.3, 0, 0.34, rgb(136, 140, 188), rgb(108, 118, 176), rgb(130, 140, 200) },
	{ 5.8, rgb(214, 160, 196), rgb(112, 104, 176), 1.9, 0.5, 0.38, rgb(255, 190, 214), rgb(140, 120, 150), rgb(255, 170, 170) },
	{ 7, rgb(255, 214, 190), rgb(150, 176, 226), 1.7, 0.6, 0.34, rgb(255, 236, 228), rgb(150, 146, 160), rgb(255, 212, 180) },
	-- day: a cooler sky-blue fill in the shade and a softer warm sun, so grass reads green, not lime (r7)
	{ 9, rgb(196, 236, 244), rgb(104, 170, 230), 1.1, 0.35, 0.3, rgb(255, 255, 255), rgb(116, 130, 168), rgb(255, 232, 200) }, -- warm sun, cool shade (about 7:3), clear blue distance
	{ 15, rgb(190, 234, 246), rgb(96, 164, 228), 1.1, 0.35, 0.3, rgb(255, 255, 255), rgb(116, 130, 168), rgb(255, 232, 200) },
	{ 16.8, rgb(255, 222, 168), rgb(128, 160, 216), 1.7, 0.7, 0.33, rgb(255, 238, 210), rgb(150, 140, 140), rgb(255, 204, 150) },
	-- sunset: a gold horizon under a violet sky (not one red wash), lavender shade instead of brown (r5-r6)
	{ 17.9, rgb(255, 184, 140), rgb(118, 110, 196), 1.5, 0.9, 0.31, rgb(255, 196, 186), rgb(196, 172, 200), rgb(255, 170, 120) },
	{ 18.8, rgb(214, 132, 170), rgb(74, 66, 146), 1.6, 0.5, 0.33, rgb(220, 150, 190), rgb(150, 138, 184), rgb(210, 120, 150) },
	{ 20, rgb(76, 88, 152), rgb(32, 40, 94), 1.3, 0, 0.34, rgb(130, 136, 186), rgb(104, 118, 176), rgb(120, 140, 200) },
	{ 24, rgb(72, 90, 150), rgb(30, 40, 92), 1.2, 0, 0.34, rgb(126, 138, 184), rgb(104, 120, 178), rgb(120, 140, 200) },
}

local function skyAt(clock: number)
	for i = 1, #SKY_KEYS - 1 do
		local a, b = SKY_KEYS[i], SKY_KEYS[i + 1]
		if clock >= a[1] and clock <= b[1] then
			local t = (clock - a[1]) / (b[1] - a[1])
			t = t * t * (3 - 2 * t) -- smoothstep so hours blend without visible seams
			local out = {}
			for k = 2, #a do
				local x, y = a[k], b[k]
				out[k] = if typeof(x) == "Color3" then x:Lerp(y, t) else x + (y - x) * t
			end
			return out
		end
	end
	return SKY_KEYS[1]
end


-- the clock at server time t (Studio's FreezeClock attribute holds a time of day for screenshots)
function DaySky.clock(t: number): number
	local phase = (t % DaySky.DayLength) / DaySky.DayLength
	local clock
	if phase < DaySky.DayShare then
		clock = 6 + 12 * (phase / DaySky.DayShare)
	else
		clock = (18 + 12 * ((phase - DaySky.DayShare) / (1 - DaySky.DayShare))) % 24
	end
	local frozen = game:GetService("RunService"):IsStudio() and workspace:GetAttribute("FreezeClock")
	return if type(frozen) == "number" then frozen else clock
end

-- paint the sky for server time t onto whatever Lighting holds (never creates effects: a client that has hidden
-- its Atmosphere for a local fog keeps it hidden)
function DaySky.write(t: number)
	local clock = DaySky.clock(t)
	Lighting.ClockTime = clock
	-- sunlight: 1 at noon, 0 at night, easing through dawn (5-7) and dusk (17-19)
	local sun
	if clock >= 7 and clock <= 17 then
		sun = 1
	elseif clock > 5 and clock < 7 then
		sun = (clock - 5) / 2
	elseif clock > 17 and clock < 19 then
		sun = (19 - clock) / 2
	else
		sun = 0
	end
	local k = skyAt(clock)
	Lighting.OutdoorAmbient = k[8]
	Lighting.ShadowSoftness = 0.2 -- soft but defined shadow edges, the anime look
	Lighting.ColorShift_Top = k[9]
	-- a softer sun than it was (peak 2.15, was 2.6), no extra exposure and little shine on skin and clothes, so a
	-- player standing in daylight never reads blown out (tools/LightAudit.luau, 2026-12-28)
	Lighting.Brightness = 1 + 1.0 * sun
	-- a little more exposure as the light fades, so dusk and night stay readable (0.4 at night, ~0.12 at sunset)
	Lighting.ExposureCompensation = 0.4 * (1 - sun) ^ 1.5
	Lighting.Ambient = Color3.fromRGB(64, 66, 96):Lerp(Color3.fromRGB(70, 76, 120), 1 - sun)
	Lighting.EnvironmentSpecularScale = 0.22
	Lighting.EnvironmentDiffuseScale = 0.5
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		atm.Color = k[2]
		atm.Decay = k[3]
		atm.Haze = k[4]
		atm.Glare = k[5]
		atm.Density = k[6]
	end
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		-- slow weather: cover wanders between a clear sky and a full deck over a few in-game days
		local w = math.noise(t / 900, 3.7)
		clouds.Cover = 0.55 + w * 0.22 -- never a bare sky: from a few soft clouds to big anime cumulus (r8)
		clouds.Density = 0.5 + w * 0.2
		clouds.Color = k[7]
	end
end

return DaySky
