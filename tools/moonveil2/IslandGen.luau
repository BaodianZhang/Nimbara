-- IslandGen v2: a floating island in Roblox Terrain, built from a written spec (task 019).
--
-- Terrain collision is the visible surface, so the ground can't float or leak. The same spec builds the small
-- slice (scale 1) and the full island (larger scale): positions scale with `scale`, heights with sqrt(scale),
-- and widths that a player walks (paths, streams) stay the same.
--
-- v2: Moonveil's own terrain shades in custom material slots 40-55 (Terrain:SetMaterialSlot), water in the
-- liquid channel (it shares voxels with the bed, so no gaps), rice-style terraces, several streams at their
-- own levels, painted zones (blossom meadows), a softer domain-warped coastline, terrain root mounds.
--
--   local IslandGen = require(ServerStorage.NimbaraDev.IslandGen)
--   local info = IslandGen.build(spec, origin, scale)   -- writes the terrain, returns helpers
--   info.height(x, z) -> top surface Y (world) or nil off the island
--   IslandGen.clear(spec, origin, scale)                -- air over the whole box
--   IslandGen.mound(at, radius, height)                 -- soil + moss mound that seats a tree or building
--   IslandGen.repaint(spec, origin, scale, lo, hi)      -- re-shade a box after carving (keeps its shape)
--
-- Spec (studs, island-local, before scaling):
--   radius, seed, under (underside depth), wobble (outline noise 0..0.3)
--   hills    = { { x, z, r, h } }                        soft rounded rises
--   shelves  = { { x, z, r, h, edge } }                  raised rock shelves with cliff sides `edge` wide
--   terraces = { { x, z, r, h, steps } }                 stepped hill: flat rings and short mossy risers
--   flats    = { { x, z, r } }                           levelled pads for buildings (blend 10 studs)
--   streams  = { { width, depth, level, points } }       channels at a fixed water level (local Y)
--   pools    = { { x, z, r, depth, level } }             ponds (level defaults to the first stream's; "top" = on the ground there)
--   paths    = { { width, points, kind, grade } }        kind "stone" (default) or "dirt"; grade = true cuts an even
--                                                        ramp between the ground heights at its points (up cliffs)
--   zones    = { { x, z, r, shade } }                    paint a grass shade, e.g. "Blossom"

local IslandGen = {}

local RES = 4
local M = Enum.Material

-- Moonveil's terrain shades: soft jade meadows, blossom carpets, cream stone, cool blue-grey cliffs
IslandGen.SHADES = {
	Meadow = { 40, M.Grass, Color3.fromRGB(112, 166, 106) },
	Lush = { 41, M.Grass, Color3.fromRGB(84, 146, 100) },
	Blossom = { 42, M.Grass, Color3.fromRGB(224, 182, 198) }, -- fallen petals over grass
	Moss = { 43, M.Grass, Color3.fromRGB(96, 136, 88) },
	Terrace = { 44, M.Grass, Color3.fromRGB(140, 186, 110) },
	Soil = { 45, M.Ground, Color3.fromRGB(140, 112, 88) },
	PathStone = { 46, M.Cobblestone, Color3.fromRGB(198, 188, 166) },
	PathDirt = { 47, M.Ground, Color3.fromRGB(170, 142, 110) },
	Cliff = { 48, M.Rock, Color3.fromRGB(130, 136, 156) },
	CliffDark = { 49, M.Slate, Color3.fromRGB(102, 110, 134) },
	Deep = { 50, M.Basalt, Color3.fromRGB(76, 80, 100) },
	Sand = { 51, M.Sand, Color3.fromRGB(216, 202, 168) },
	BedMud = { 52, M.Mud, Color3.fromRGB(106, 94, 82) },
	TerraceWall = { 53, M.Cobblestone, Color3.fromRGB(150, 152, 144) },
	Root = { 54, M.Ground, Color3.fromRGB(118, 92, 72) },
}

function IslandGen.setupShades()
	local T = workspace.Terrain
	for _, s in IslandGen.SHADES do
		T:SetMaterialSlot(s[1], s[2], "", s[3])
	end
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function segDist(px: number, pz: number, ax: number, az: number, bx: number, bz: number): (number, number)
	local dx, dz = bx - ax, bz - az
	local len2 = dx * dx + dz * dz
	local t = if len2 > 0 then math.clamp(((px - ax) * dx + (pz - az) * dz) / len2, 0, 1) else 0
	local qx, qz = ax + dx * t - px, az + dz * t - pz
	return math.sqrt(qx * qx + qz * qz), t
end

-- nearest point on a polyline: distance, segment index, t along it
local function lineNear(px: number, pz: number, pts): (number, number, number)
	local best, bi, bt = math.huge, 1, 0
	for i = 1, #pts - 1 do
		local d, t = segDist(px, pz, pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2])
		if d < best then
			best, bi, bt = d, i, t
		end
	end
	return best, bi, bt
end

local function lineDist(px: number, pz: number, pts): number
	local best = math.huge
	for i = 1, #pts - 1 do
		local d = segDist(px, pz, pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2])
		if d < best then
			best = d
		end
	end
	return best
end

local function fbm(x: number, z: number, seed: number, oct: number): number
	local v, a, f = 0, 1, 1
	for _ = 1, oct do
		v += math.noise(x * f, z * f, seed) * a
		a *= 0.5
		f *= 2.03
	end
	return v
end

-- the spec in world-sized units
local function scaled(spec, scale: number)
	local hs = math.sqrt(scale)
	local function pts(list)
		local out = {}
		for i, p in list do
			out[i] = { p[1] * scale, p[2] * scale }
		end
		return out
	end
	local s = {
		radius = spec.radius * scale,
		seed = spec.seed or 1,
		under = (spec.under or 80) * hs,
		wobble = spec.wobble or 0.12,
		hills = {},
		shelves = {},
		terraces = {},
		flats = {},
		pools = {},
		paths = {},
		streams = {},
		zones = {},
		hs = hs,
		scale = scale,
	}
	for _, h in spec.hills or {} do
		table.insert(s.hills, { h[1] * scale, h[2] * scale, h[3] * scale, h[4] * hs })
	end
	for _, h in spec.shelves or {} do
		table.insert(s.shelves, { h[1] * scale, h[2] * scale, h[3] * scale, h[4] * hs, h[5] or 10 })
	end
	for _, h in spec.terraces or {} do
		table.insert(s.terraces, { h[1] * scale, h[2] * scale, h[3] * scale, h[4] * hs, h[5] or 5 })
	end
	for _, f in spec.flats or {} do
		table.insert(s.flats, { f[1] * scale, f[2] * scale, f[3] })
	end
	for _, z in spec.zones or {} do
		table.insert(s.zones, { z[1] * scale, z[2] * scale, z[3] * scale, z[4] })
	end
	for _, p in spec.paths or {} do
		table.insert(s.paths, { width = p.width, points = pts(p.points), kind = p.kind or "stone", grade = p.grade })
	end
	local streams = spec.streams or (spec.stream and { spec.stream }) or {}
	for _, st in streams do
		table.insert(s.streams, { width = st.width, depth = st.depth, level = st.level, points = pts(st.points) })
	end
	local lvl0 = s.streams[1] and s.streams[1].level or 0
	for _, p in spec.pools or {} do
		-- level "top": the pool sits on whatever ground is there (a spring on a mesa), 1.2 studs under it
		local auto = p[5] == "top"
		table.insert(s.pools, { p[1] * scale, p[2] * scale, p[3] * math.max(1, hs), p[4], if auto then nil else (p[5] or lvl0), auto = auto })
	end
	return s
end

-- island-local surface: top (local Y), underside (local Y), tag, water level, r (0..1 to the rim), shade hint
local function sampler(s)
	local R, seed = s.radius, s.seed
	local function raw(x: number, z: number): (number, string?)
		local tag = nil
		local h = fbm(x / 90, z / 90, seed, 3) * 3.2 * s.hs + fbm(x / 23, z / 23, seed + 7, 2) * 0.7
		for _, k in s.hills do
			local d = math.sqrt((x - k[1]) ^ 2 + (z - k[2]) ^ 2)
			if d < k[3] then
				h += k[4] * (0.5 + 0.5 * math.cos(math.pi * d / k[3]))
			end
		end
		for _, k in s.shelves do
			local d = math.sqrt((x - k[1]) ^ 2 + (z - k[2]) ^ 2)
			local r = k[3] * (1 + 0.16 * fbm(x / 30, z / 30, seed + 31, 2))
			-- cliff band `edge` wide, with ragged noise so it reads as rock, not a cylinder
			h += k[4] * smooth((r - d) / k[5] + 0.5) + (if d < r then fbm(x / 14, z / 14, seed + 37, 2) * 1.2 else 0)
		end
		for _, k in s.terraces do
			local d = math.sqrt((x - k[1]) ^ 2 + (z - k[2]) ^ 2)
			local r = k[3] * (1 + 0.08 * fbm(x / 40, z / 40, seed + 51, 2))
			if d < r then
				-- smooth dome, then quantised into flat rings joined by short risers
				local u = 0.5 + 0.5 * math.cos(math.pi * d / r)
				local q = u * k[5]
				local step = math.floor(q)
				local frac = q - step
				local riser = smooth((frac - 0.72) / 0.28)
				h += k[4] * (step + riser) / k[5]
				tag = if riser > 0.05 and riser < 0.95 then "riser" else "terrace"
			end
		end
		return h, tag
	end
	local function flatten(x: number, z: number, h: number): number
		for _, f in s.flats do
			local d = math.sqrt((x - f[1]) ^ 2 + (z - f[2]) ^ 2)
			if d < f[3] + 10 then
				f.y = f.y or (raw(f[1], f[2]))
				h = h + (f.y - h) * smooth((f[3] + 10 - d) / 10)
			end
		end
		return h
	end
	return function(x: number, z: number)
		-- domain-warped outline: soft bays and headlands, not a noisy circle
		local wx = x + fbm(x / 160, z / 160, seed + 61, 2) * R * 0.12
		local wz = z + fbm(x / 160 + 9, z / 160, seed + 62, 2) * R * 0.12
		local ang = math.atan2(wz, wx)
		local edgeR = R * (1 + s.wobble * fbm(math.cos(ang) * 1.4, math.sin(ang) * 1.4, seed + 3, 3))
		local r = math.sqrt(wx * wx + wz * wz) / edgeR
		if r > 1 then
			return nil
		end
		local h, tag = raw(x, z)
		h = flatten(x, z, h)
		local shade = nil
		for _, zn in s.zones do
			local zd = math.sqrt((x - zn[1]) ^ 2 + (z - zn[2]) ^ 2)
			if zd < zn[3] * (0.8 + 0.35 * (0.5 + 0.5 * math.noise(x / 18, z / 18, seed + 71))) then
				shade = zn[4]
			end
		end
		for _, p in s.paths do
			local pd, seg, t = lineNear(x, z, p.points)
			if p.grade and pd < p.width * 0.5 + 8 then
				-- graded path: the ground follows a straight ramp between the heights at its points, with soft shoulders
				if not p.hp then
					p.hp = {}
					for i, q in p.points do
						p.hp[i] = flatten(q[1], q[2], (raw(q[1], q[2])))
					end
				end
				local target = p.hp[seg] + (p.hp[seg + 1] - p.hp[seg]) * t
				h = h + (target - h) * smooth((p.width * 0.5 + 8 - pd) / 8)
			end
			if pd < p.width * 0.5 + 1.5 then
				tag = if pd < p.width * 0.5 - 0.8 then (if p.kind == "dirt" then "dirt" else "path") else "pathEdge"
			end
		end
		-- streams and pools: carve below the water line; banks never lower than the water
		local water = nil
		local bankLvl, bankD = nil, math.huge
		for _, st in s.streams do
			local sd = lineDist(x, z, st.points)
			local half = st.width * 0.5
			if sd < half then
				local bed = st.level - st.depth * (0.35 + 0.65 * smooth(1 - sd / half))
				if h > bed then
					h = bed
				end
				water = math.max(water or -math.huge, st.level)
				tag = "bed"
			elseif sd - half < bankD then
				bankD, bankLvl = sd - half, st.level
			end
		end
		for _, p in s.pools do
			if p.auto and not p[5] then
				p[5] = flatten(p[1], p[2], (raw(p[1], p[2]))) - 1.2
			end
			local pd = math.sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2)
			local pr = p[3] * (1 + 0.12 * fbm(x / 12, z / 12, seed + 41, 2))
			if pd < pr then
				local b = p[5] - p[4] * (0.3 + 0.7 * smooth(1 - pd / pr))
				if h > b then
					h = b
				end
				water = math.max(water or -math.huge, p[5])
				tag = "bed"
			elseif pd - pr < bankD then
				bankD, bankLvl = pd - pr, p[5]
			end
		end
		if not water and bankLvl and bankD < 6 then
			h = math.max(h, bankLvl + 0.6 + bankD * 0.35)
			if tag == nil or tag == "terrace" then
				tag = "bank"
			end
		end
		-- near the rim the top rolls off into the cliff
		h -= 6 * s.hs * smooth((r - 0.93) / 0.07)
		-- underside: a rough inverted cone, with a rock cliff band round the rim
		local under = -s.under * (1 - r * r) ^ 0.55 * (0.75 + 0.35 * fbm(x / 40, z / 40, seed + 11, 3))
			- (16 + 6 * fbm(x / 20, z / 20, seed + 13, 2)) * s.hs
		return h, under, tag, water, r, shade
	end
end

local SH = IslandGen.SHADES
local function shadeFor(tag, shade, slope: number, depthBelowTop: number, r: number, x: number, z: number, y: number, seed: number): number
	-- the top two voxels carry the surface shade: where the top voxel is thin, smooth terrain shows the one under
	-- it, so soil or rock there would speckle the meadow brown and grey
	if depthBelowTop > 8 or r > 0.985 then
		local n = math.noise(x / 18, y / 9, z / 18 + seed)
		return if n > 0.25 then SH.Deep[1] elseif n < -0.2 then SH.CliffDark[1] else SH.Cliff[1]
	end
	-- grass holds on everything but real cliffs (user, 2026-12-24: "fill most of the map with grass"); shades
	-- change over tens of studs, never voxel by voxel, so no 4-stud checkerboard ever shows ("not pixelated")
	if slope > 1.45 then
		return if math.noise(x / 26, y / 18, z / 26) > 0 then SH.CliffDark[1] else SH.Cliff[1]
	end
	if depthBelowTop > 6.5 then
		return SH.Soil[1]
	end
	if tag == "path" then
		return if math.noise(x / 24, z / 24, seed + 5) > -0.55 then SH.PathStone[1] else SH.PathDirt[1]
	elseif tag == "dirt" then
		return SH.PathDirt[1]
	elseif tag == "pathEdge" then
		return SH.Moss[1] -- the grass runs right up to the stones
	elseif tag == "bed" then
		return if math.noise(x / 5, z / 5, seed + 8) > 0.1 then SH.Sand[1] else SH.BedMud[1]
	elseif tag == "bank" then
		return if math.noise(x / 20, z / 20, seed + 9) > 0.15 then SH.Sand[1] else SH.Moss[1]
	elseif tag == "riser" then
		return if slope > 0.55 then SH.TerraceWall[1] else SH.Moss[1]
	elseif tag == "terrace" then
		return SH.Terrace[1]
	end
	if slope > 0.7 then
		return SH.Moss[1]
	end
	if shade and SH[shade] then
		-- painted zones fade out at their edges through the meadow; blossom is a broken petal carpet, not a blanket
		if math.noise(x / 24, z / 24, seed + 72) > (if shade == "Blossom" then -0.2 else -0.45) then
			return SH[shade][1]
		end
	end
	local n = math.noise(x / 30, z / 30, seed + 12)
	return if n > 0.22 then SH.Lush[1] elseif n < -0.45 then SH.Moss[1] else SH.Meadow[1]
end

function IslandGen.box(spec, origin: Vector3, scale: number): Region3
	local s = scaled(spec, scale)
	local R = s.radius * (1 + s.wobble + 0.15) + 8
	local lo = origin + Vector3.new(-R, -s.under - 16 * s.hs - 8, -R)
	local hi = origin + Vector3.new(R, 90 * s.hs, R)
	return Region3.new(lo, hi):ExpandToGrid(RES)
end

function IslandGen.clear(spec, origin: Vector3, scale: number)
	workspace.Terrain:FillRegion(IslandGen.box(spec, origin, scale), RES, M.Air)
end

function IslandGen.build(spec, origin: Vector3, scale: number)
	IslandGen.setupShades()
	local s = scaled(spec, scale)
	local sample = sampler(s)
	local T = workspace.Terrain
	local box = IslandGen.box(spec, origin, scale)
	local lo = box.CFrame.Position - box.Size / 2
	local nx, ny, nz = box.Size.X / RES, box.Size.Y / RES, box.Size.Z / RES
	local CH = 32
	local stats = { cells = 0, water = 0 }
	for cx0 = 0, nx - 1, CH do
		for cz0 = 0, nz - 1, CH do
			local sx, sz = math.min(CH, nx - cx0), math.min(CH, nz - cz0)
			local cols = {}
			local any = false
			for i = 0, sx + 1 do
				cols[i] = {}
				for k = 0, sz + 1 do
					local wx = lo.X + (cx0 + i - 0.5) * RES
					local wz = lo.Z + (cz0 + k - 0.5) * RES
					local h, u, tag, water, r, shade = sample(wx - origin.X, wz - origin.Z)
					cols[i][k] = { h = h, u = u, tag = tag, water = water, r = r, shade = shade, x = wx, z = wz }
					if h and i >= 1 and i <= sx and k >= 1 and k <= sz then
						any = true
					end
				end
			end
			if any then
				local idx, occ, liq = {}, {}, {}
				for i = 1, sx do
					idx[i], occ[i], liq[i] = {}, {}, {}
					for j = 1, ny do
						idx[i][j], occ[i][j], liq[i][j] = table.create(sz, 0), table.create(sz, 0), table.create(sz, 0)
					end
					for k = 1, sz do
						local c = cols[i][k]
						if c.h then
							local function hAt(a, b)
								local q = cols[a][b]
								return if q.h then q.h else c.h - 8
							end
							local slope = math.max(math.abs(hAt(i + 1, k) - hAt(i - 1, k)), math.abs(hAt(i, k + 1) - hAt(i, k - 1))) / (2 * RES)
							local top = origin.Y + c.h
							local bottom = origin.Y + c.u
							local waterY = c.water and origin.Y + c.water
							for j = 1, ny do
								local y0 = lo.Y + (j - 1) * RES
								local o = math.min(math.clamp((top - y0) / RES, 0, 1), math.clamp((y0 + RES - bottom) / RES, 0, 1))
								if o > 0.02 then
									idx[i][j][k] = shadeFor(c.tag, c.shade, slope, top - (y0 + RES * 0.5), c.r, c.x, c.z, y0, s.seed)
									occ[i][j][k] = o
									stats.cells += 1
								end
								if waterY and y0 < waterY and y0 + RES > top - RES then
									liq[i][j][k] = math.clamp((waterY - y0) / RES, 0, 1)
									stats.water += 1
								end
							end
						end
					end
				end
				local rlo = Vector3.new(lo.X + cx0 * RES, lo.Y, lo.Z + cz0 * RES)
				local region = Region3.new(rlo, rlo + Vector3.new(sx * RES, ny * RES, sz * RES))
				T:WriteVoxelChannels(region, RES, { SolidMaterialIndex = idx, SolidOccupancy = occ, LiquidOccupancy = liq })
			end
			task.wait()
		end
	end
	return {
		stats = stats,
		height = function(x: number, z: number): number?
			local h = sample(x - origin.X, z - origin.Z)
			return h and origin.Y + h
		end,
		sample = function(x: number, z: number)
			return sample(x - origin.X, z - origin.Z)
		end,
		spec = s,
	}
end

-- a terrain root mound under a kept tree or a structure: Root soil with a Moss skirt, so nothing stands on bare
-- ground (the style guide's "seated in plants or a mound" rule). Only adds ground, never cuts it.
function IslandGen.mound(at: Vector3, radius: number, height: number)
	local T = workspace.Terrain
	local region = Region3.new(at - Vector3.new(radius + 4, height + 6, radius + 4), at + Vector3.new(radius + 4, height + 2, radius + 4)):ExpandToGrid(RES)
	local ch = T:ReadVoxelChannels(region, RES, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local size = ch.Size
	local lo = region.CFrame.Position - region.Size / 2
	for i = 1, size.X do
		for k = 1, size.Z do
			local x = lo.X + (i - 0.5) * RES
			local z = lo.Z + (k - 0.5) * RES
			local d = Vector3.new(x - at.X, 0, z - at.Z).Magnitude
			if d <= radius then
				local hTop = at.Y + height * (0.5 + 0.5 * math.cos(math.pi * d / radius))
				for j = 1, size.Y do
					local y0 = lo.Y + (j - 1) * RES
					local want = math.clamp((hTop - y0) / RES, 0, 1)
					if want > ch.SolidOccupancy[i][j][k] and ch.LiquidOccupancy[i][j][k] < 0.1 then
						ch.SolidOccupancy[i][j][k] = want
						ch.SolidMaterialIndex[i][j][k] = if d < radius * 0.55 then SH.Root[1] else SH.Moss[1]
					end
				end
			end
		end
	end
	T:WriteVoxelChannels(region, RES, { SolidMaterialIndex = ch.SolidMaterialIndex, SolidOccupancy = ch.SolidOccupancy })
end

-- Repaint a box with the island's own shades, keeping the solid shape that is there now (carved caves, a
-- deepened lake, mounds). Use it after any edit that went through ReadVoxels/WriteVoxels: those only know
-- Enum materials, so they flatten the custom slots 40-55 back to stock Grass/Rock and drop water that shares a
-- voxel with the bed. Materials come from shadeFor with the column's *current* top, so a cave cut deep under a
-- hill gets the dark cliff mix on its walls, and a deepened lake bed keeps sand and mud. Water is refilled up to
-- the spec's level in every water column, in the top voxels only as IslandGen.build does, so a cave under a
-- pool never fills (opts.keepLiquid = true leaves liquid alone).
--   IslandGen.repaint(spec, origin, scale, lo, hi) -> {solid = n, liquid = n}
function IslandGen.repaint(spec, origin: Vector3, scale: number, lo: Vector3, hi: Vector3, opts: any?)
	IslandGen.setupShades()
	local s = scaled(spec, scale)
	local sample = sampler(s)
	local T = workspace.Terrain
	local region = Region3.new(lo, hi):ExpandToGrid(RES)
	local ch = T:ReadVoxelChannels(region, RES, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local size = ch.Size
	local b = region.CFrame.Position - region.Size / 2
	local SO, SM, LQ = ch.SolidOccupancy, ch.SolidMaterialIndex, ch.LiquidOccupancy
	-- current top of every column (highest solid voxel), with a one-column border for slopes
	local tops = {}
	for i = 1, size.X do
		tops[i] = {}
		for k = 1, size.Z do
			local t = nil
			for j = size.Y, 1, -1 do
				if SO[i][j][k] > 0.02 then
					t = b.Y + (j - 1) * RES + SO[i][j][k] * RES
					break
				end
			end
			tops[i][k] = t
		end
	end
	local function topAt(i, k, fallback)
		local r = tops[math.clamp(i, 1, size.X)][math.clamp(k, 1, size.Z)]
		return r or fallback - 8
	end
	local stats = { solid = 0, liquid = 0 }
	for i = 1, size.X do
		for k = 1, size.Z do
			local x = b.X + (i - 0.5) * RES
			local z = b.Z + (k - 0.5) * RES
			local h, _, tag, water, r, shade = sample(x - origin.X, z - origin.Z)
			local top = tops[i][k]
			if h and top then
				local slope = math.max(math.abs(topAt(i + 1, k, top) - topAt(i - 1, k, top)), math.abs(topAt(i, k + 1, top) - topAt(i, k - 1, top))) / (2 * RES)
				local waterY = water and origin.Y + water
				for j = 1, size.Y do
					local y0 = b.Y + (j - 1) * RES
					if SO[i][j][k] > 0.02 then
						SM[i][j][k] = shadeFor(tag, shade, slope, top - (y0 + RES * 0.5), r, x, z, y0, s.seed)
						stats.solid += 1
					end
					if waterY and not (opts and opts.keepLiquid) and y0 < waterY and y0 + RES > top - RES then
						local want = math.clamp((waterY - y0) / RES, 0, 1)
						if want > LQ[i][j][k] then
							LQ[i][j][k] = want
							stats.liquid += 1
						end
					end
				end
			end
		end
	end
	T:WriteVoxelChannels(region, RES, { SolidMaterialIndex = SM, SolidOccupancy = SO, LiquidOccupancy = LQ })
	return stats
end

-- The island's generated surface height at any world x,z (nil past the rim), straight from the spec: what the
-- ground was before any later edit. Tools use it to tell real hillside from stone added on top (pillars, props).
function IslandGen.heights(spec, origin: Vector3, scale: number): (number, number) -> number?
	local sample = sampler(scaled(spec, scale))
	return function(x: number, z: number): number?
		local h = sample(x - origin.X, z - origin.Z)
		return h and origin.Y + h
	end
end

-- Regenerate a box exactly as IslandGen.build made it, from the spec alone: every column in the box is
-- rewritten, including air above the ground and columns past the rim (so stone added later, a test carve or
-- a pillar, is removed). The undo when no terrain backup exists. Anything later edits put in the box (mounds,
-- caves, lake deepening) is lost too, so keep the box tight around what you are undoing.
--   IslandGen.regenerate(spec, origin, scale, lo, hi) -> {cells = n, water = n}
function IslandGen.regenerate(spec, origin: Vector3, scale: number, lo: Vector3, hi: Vector3)
	IslandGen.setupShades()
	local s = scaled(spec, scale)
	local sample = sampler(s)
	local island = IslandGen.box(spec, origin, scale)
	local ilo = island.CFrame.Position - island.Size / 2
	local ihi = island.CFrame.Position + island.Size / 2
	-- the whole island's height range, so nothing above the ground in the box survives
	local region = Region3.new(Vector3.new(lo.X, ilo.Y, lo.Z), Vector3.new(hi.X, ihi.Y, hi.Z)):ExpandToGrid(RES)
	local b = region.CFrame.Position - region.Size / 2
	local nx, ny, nz = region.Size.X / RES, region.Size.Y / RES, region.Size.Z / RES
	local cols = {}
	for i = 0, nx + 1 do
		cols[i] = {}
		for k = 0, nz + 1 do
			local wx = b.X + (i - 0.5) * RES
			local wz = b.Z + (k - 0.5) * RES
			local h, u, tag, water, r, shade = sample(wx - origin.X, wz - origin.Z)
			cols[i][k] = { h = h, u = u, tag = tag, water = water, r = r, shade = shade, x = wx, z = wz }
		end
	end
	local idx, occ, liq = {}, {}, {}
	local stats = { cells = 0, water = 0 }
	for i = 1, nx do
		idx[i], occ[i], liq[i] = {}, {}, {}
		for j = 1, ny do
			idx[i][j], occ[i][j], liq[i][j] = table.create(nz, 0), table.create(nz, 0), table.create(nz, 0)
		end
		for k = 1, nz do
			local c = cols[i][k]
			if c.h then
				local function hAt(a, q)
					local w = cols[a][q]
					return if w.h then w.h else c.h - 8
				end
				local slope = math.max(math.abs(hAt(i + 1, k) - hAt(i - 1, k)), math.abs(hAt(i, k + 1) - hAt(i, k - 1))) / (2 * RES)
				local top = origin.Y + c.h
				local bottom = origin.Y + c.u
				local waterY = c.water and origin.Y + c.water
				for j = 1, ny do
					local y0 = b.Y + (j - 1) * RES
					local o = math.min(math.clamp((top - y0) / RES, 0, 1), math.clamp((y0 + RES - bottom) / RES, 0, 1))
					if o > 0.02 then
						idx[i][j][k] = shadeFor(c.tag, c.shade, slope, top - (y0 + RES * 0.5), c.r, c.x, c.z, y0, s.seed)
						occ[i][j][k] = o
						stats.cells += 1
					end
					if waterY and y0 < waterY and y0 + RES > top - RES then
						liq[i][j][k] = math.clamp((waterY - y0) / RES, 0, 1)
						stats.water += 1
					end
				end
			end
		end
	end
	workspace.Terrain:WriteVoxelChannels(region, RES, { SolidMaterialIndex = idx, SolidOccupancy = occ, LiquidOccupancy = liq })
	return stats
end

return IslandGen
