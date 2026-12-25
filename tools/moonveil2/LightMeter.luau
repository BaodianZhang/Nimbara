--!nonstrict
-- LightMeter: measures how bright a place is in a running playtest (Client datamodel), room by room, so lighting is
-- tuned to numbers instead of by eye (Studio's 3D view can't be captured here).
--
--   local LM = require(ServerStorage.NimbaraDev.LightMeter:Clone())   -- from execute_luau on the Client
--   print(LM.sanctum())          -- every Sanctum room: light, glare, bloom share, verdict
--   print(LM.at(points, "name")) -- any list of eye points
--
-- What it measures at each eye point (1.7 studs over the floor, every 8 studs):
--   light  sum of PointLight/SpotLight reach: Brightness * (1 - d/Range)^2 (Roblox's falloff, roughly), plus the
--          ambient term; ~1 is a well-lit room, ~0.3 a moody one, >2.5 floodlit
--   glare  Neon seen from here: area * luminance * (1 - transparency) / d^2, summed (sq studs of "white" at 10 studs);
--          it's what the eye reads as glowing stuff in view
--   bloom  the share of that glare bright enough to bloom: a Neon surface whose luminance, after exposure, passes the
--          BloomEffect threshold. Bloom is the anime halo; on every line it washes the picture out.
-- Budgets (moonlit night, readable but dark): light 0.25-1.4 mean, glare median under 110 and p90 under 320,
-- bloom share under 0.35 (LM.BUDGET).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LM = {}
-- a glow room (anime set piece) may glow more than a plain one, but its median view stays calm: calibrated
-- 2026-12-24 against the tile rooms (glare ~15) and the first set pieces (median 300-600 read as "too bright")
-- recalibrated 2026-12-24b: the user still found light ~0.4-0.7 / glare ~55-107 "too bright"; the new budget is
-- about half (a dark dungeon lit by its lanterns)
LM.BUDGET = { lightLo = 0.12, lightHi = 0.7, glare = 55, glareP90 = 170, bloomShare = 0.2 }

local DIGIT = {}
for i = 1, 64 do
	DIGIT[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
end
local OFF = 131072

local areaCache = {}
-- the true surface area of a Blender mesh chunk, from its data module (a MeshPart's Size is only its box)
local function meshArea(name: string): number?
	if areaCache[name] ~= nil then
		return areaCache[name] or nil
	end
	local meshes = ReplicatedStorage:FindFirstChild("Nimbara") and ReplicatedStorage.Nimbara:FindFirstChild("Meshes")
	local mod = meshes and meshes:FindFirstChild(name)
	if not (mod and mod:IsA("ModuleScript")) then
		areaCache[name] = false
		return nil
	end
	local ok, data = pcall(require, mod)
	if not ok or type(data) ~= "table" or type(data.v) ~= "string" then
		areaCache[name] = false
		return nil
	end
	local v, t = data.v, data.t
	local byte = string.byte
	local function d3(s, i)
		local a, b, c = byte(s, i, i + 2)
		return DIGIT[a] * 4096 + DIGIT[b] * 64 + DIGIT[c]
	end
	local P = {}
	for i = 1, #v, 11 do
		P[#P + 1] = Vector3.new(d3(v, i) - OFF, d3(v, i + 3) - OFF, d3(v, i + 6) - OFF) / 100
	end
	local area = 0
	for i = 1, #t, 9 do
		local a, b, c = P[d3(t, i) + 1], P[d3(t, i + 3) + 1], P[d3(t, i + 6) + 1]
		if a and b and c then
			area += (b - a):Cross(c - a).Magnitude / 2
		end
	end
	areaCache[name] = area
	return area
end

local function lum(c: Color3): number
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

-- every glowing surface and light in the world (or under root), gathered once per measure
local function gather(root: Instance)
	local neon, lights = {}, {}
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Material == Enum.Material.Neon and d.Transparency < 0.98 and d.LocalTransparencyModifier < 0.98 then
				local area = meshArea(d.Name)
				if not area then
					-- a plain part: the two biggest faces (a thin bar shows one face side-on, a slab both)
					local s = d.Size
					local f = { s.X * s.Y, s.Y * s.Z, s.X * s.Z }
					table.sort(f)
					area = f[3] + f[2]
					if d:IsA("Part") and d.Shape == Enum.PartType.Ball then
						area = math.pi * s.X * s.X / 4
					end
				end
				table.insert(neon, { p = d.Position, a = area, l = lum(d.Color) * (1 - d.Transparency), name = d.Name })
			end
		elseif (d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight")) and d.Enabled and d.Brightness > 0 then
			local p = d.Parent
			if p and p:IsA("BasePart") then
				table.insert(lights, { p = p.Position, b = d.Brightness, r = d.Range, l = lum(d.Color) })
			elseif p and p:IsA("Attachment") then
				table.insert(lights, { p = p.WorldPosition, b = d.Brightness, r = d.Range, l = lum(d.Color) })
			end
		end
	end
	return neon, lights
end

local function settings()
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local expo = 2 ^ (Lighting.ExposureCompensation + (cc and cc.Enabled and cc.Brightness * 2 or 0))
	return {
		expo = expo,
		threshold = bloom and bloom.Enabled and bloom.Threshold or 99,
		intensity = bloom and bloom.Enabled and bloom.Intensity or 0,
		size = bloom and bloom.Enabled and bloom.Size or 0,
		ambient = lum(Lighting.Ambient) * 2 + lum(Lighting.OutdoorAmbient) * Lighting.Brightness * 0.5,
	}
end

local function pct(list, q)
	if #list == 0 then
		return 0
	end
	table.sort(list)
	return list[math.clamp(math.floor(#list * q + 0.5), 1, #list)]
end

-- measure a list of eye points; returns a summary table and a line of text
function LM.measure(points: { Vector3 }, name: string, cache)
	local neon, lights = cache and cache.neon, cache and cache.lights
	if not neon then
		neon, lights = gather(workspace)
	end
	local st = settings()
	local L, G, Bs = {}, {}, {}
	local worst = {}
	for _, eye in points do
		local light = st.ambient
		for _, l in lights do
			local d = (l.p - eye).Magnitude
			if d < l.r then
				local k = 1 - d / l.r
				light += l.b * k * k * (0.4 + 0.6 * l.l)
			end
		end
		local glare, bloomy = 0, 0
		for _, n in neon do
			local d = math.max((n.p - eye).Magnitude, 4)
			if d < 140 then
				local g = n.a * n.l * 100 / (d * d)
				glare += g
				-- Neon shows at roughly twice its colour's brightness; bloom picks up what passes the threshold
				if n.l * 2 * st.expo > st.threshold then
					bloomy += g
				end
				worst[n.name] = (worst[n.name] or 0) + g
			end
		end
		table.insert(L, light)
		table.insert(G, glare)
		table.insert(Bs, if glare > 0 then bloomy / glare else 0)
	end
	local meanL = 0
	for _, x in L do
		meanL += x
	end
	meanL /= math.max(1, #L)
	local meanB = 0
	for _, x in Bs do
		meanB += x
	end
	meanB /= math.max(1, #Bs)
	local r = {
		name = name,
		n = #points,
		light = meanL,
		lightP90 = pct(table.clone(L), 0.9),
		glare = pct(table.clone(G), 0.5),
		glareP90 = pct(table.clone(G), 0.9),
		bloomShare = meanB,
	}
	local B = LM.BUDGET
	local notes = {}
	if r.light > B.lightHi then
		table.insert(notes, "too bright (light)")
	elseif r.light < B.lightLo then
		table.insert(notes, "too dark")
	end
	if r.glare > B.glare then
		table.insert(notes, "glowing too much overall")
	end
	if r.glareP90 > B.glareP90 then
		table.insert(notes, "too much glow in view")
	end
	if r.bloomShare > B.bloomShare and r.glare > 20 then -- (a share of almost no glow is noise)
		table.insert(notes, "too much blooms")
	end
	r.ok = #notes == 0
	-- the biggest glare sources, summed over the points
	local w = {}
	for k, v in worst do
		table.insert(w, { k, v / math.max(1, #points) })
	end
	table.sort(w, function(a, b)
		return a[2] > b[2]
	end)
	local top = {}
	for i = 1, math.min(4, #w) do
		table.insert(top, string.format("%s %.0f", w[i][1], w[i][2]))
	end
	r.text = string.format(
		"%-10s light %.2f (p90 %.2f)  glare %.0f (p90 %.0f)  bloom %.0f%%  %s   [%s]",
		name, r.light, r.lightP90, r.glare, r.glareP90, r.bloomShare * 100,
		if r.ok then "OK" else table.concat(notes, ", "), table.concat(top, "; ")
	)
	return r
end

-- every Sanctum room, one line each, plus the settings it judged against
function LM.sanctum(): string
	local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
	local neon, lights = gather(workspace)
	local cache = { neon = neon, lights = lights }
	local lines = {}
	local st = settings()
	table.insert(lines, string.format("exposure x%.2f, bloom %.2f/size %d/threshold %.2f, ambient %.2f; %d neon surfaces, %d lights",
		st.expo, st.intensity, st.size, st.threshold, st.ambient, #neon, #lights))
	for _, r in L.rects do
		if r.kind == "room" then
			local pts = {}
			for x = r.x0 + 4, r.x1 - 4, 8 do
				for z = r.z0 + 4, r.z1 - 4, 8 do
					table.insert(pts, L.at(x, 1.7 + 3.3, z)) -- eye ~5 over the floor (the camera rides above the head)
				end
			end
			table.insert(lines, LM.measure(pts, r.id, cache).text)
		end
	end
	return table.concat(lines, "\n")
end

function LM.at(points: { Vector3 }, name: string): string
	return LM.measure(points, name or "points").text
end

return LM
