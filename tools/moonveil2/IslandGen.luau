-- IslandGen: a floating island in Roblox Terrain, built from a written spec (task 019).
--
-- Terrain collision is the visible surface, so nothing here can float or leak. The same spec builds the small
-- slice (scale 1) and the full island (larger scale): positions scale with `scale`, heights with sqrt(scale),
-- and widths that a player walks (paths, the stream) stay the same.
--
--   local IslandGen = require(ServerStorage.NimbaraDev.IslandGen)
--   local info = IslandGen.build(spec, origin, scale)   -- writes the terrain, returns helpers
--   info.height(x, z) -> top surface Y (world) or nil off the island
--   IslandGen.clear(spec, origin, scale)                -- air over the whole box
--
-- Spec (studs, island-local, before scaling):
--   radius, seed, under (underside depth), wobble (outline noise 0..0.3)
--   hills   = { { x, z, r, h } }                          soft rounded rises
--   shelves = { { x, z, r, h, edge } }                    raised rock shelves with cliff sides `edge` wide
--   flats   = { { x, z, r } }                             levelled pads for buildings (blend 10 studs)
--   stream  = { width, depth, level, points = { {x,z} } } channel at a fixed water level (local Y)
--   pools   = { { x, z, r, depth } }                      ponds at the stream's water level
--   paths   = { { width, points = { {x,z} } } }           walking paths (cobble edges, level)

local IslandGen = {}

local RES = 4
local M = Enum.Material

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
		flats = {},
		pools = {},
		paths = {},
		hs = hs,
		scale = scale,
	}
	for _, h in spec.hills or {} do
		table.insert(s.hills, { h[1] * scale, h[2] * scale, h[3] * scale, h[4] * hs })
	end
	for _, h in spec.shelves or {} do
		table.insert(s.shelves, { h[1] * scale, h[2] * scale, h[3] * scale, h[4] * hs, h[5] or 10 })
	end
	for _, f in spec.flats or {} do
		table.insert(s.flats, { f[1] * scale, f[2] * scale, f[3] })
	end
	for _, p in spec.pools or {} do
		table.insert(s.pools, { p[1] * scale, p[2] * scale, p[3] * math.max(1, hs), p[4] })
	end
	for _, p in spec.paths or {} do
		table.insert(s.paths, { width = p.width, points = pts(p.points) })
	end
	if spec.stream then
		s.stream = {
			width = spec.stream.width,
			depth = spec.stream.depth,
			level = spec.stream.level,
			points = pts(spec.stream.points),
		}
	end
	return s
end

-- island-local surface: returns top (local Y), underside (local Y) and feature tags, or nil off the island
local function sampler(s)
	local R, seed = s.radius, s.seed
	local function raw(x: number, z: number): number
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
		return h
	end
	local function flatten(x: number, z: number, h: number): number
		for _, f in s.flats do
			local d = math.sqrt((x - f[1]) ^ 2 + (z - f[2]) ^ 2)
			if d < f[3] + 10 then
				f.y = f.y or raw(f[1], f[2])
				h = h + (f.y - h) * smooth((f[3] + 10 - d) / 10)
			end
		end
		return h
	end
	return function(x: number, z: number)
		local d = math.sqrt(x * x + z * z)
		local ang = math.atan2(z, x)
		local edgeR = R * (1 + s.wobble * fbm(math.cos(ang) * 1.6, math.sin(ang) * 1.6, seed + 3, 3))
		local r = d / edgeR
		if r > 1 then
			return nil
		end
		local h = flatten(x, z, raw(x, z))
		local tag = nil
		-- paths: level them a little and mark them
		for _, p in s.paths do
			local pd = lineDist(x, z, p.points)
			if pd < p.width * 0.5 + 1.5 then
				tag = if pd < p.width * 0.5 - 0.8 then "path" else "pathEdge"
			end
		end
		-- the stream and pools: carve to below the water line, keep banks above it
		local water = nil
		if s.stream then
			local lvl = s.stream.level
			local bed = nil
			local sd = lineDist(x, z, s.stream.points)
			local half = s.stream.width * 0.5
			if sd < half then
				bed = lvl - s.stream.depth * (0.35 + 0.65 * smooth(1 - sd / half))
			end
			for _, p in s.pools do
				local pd = math.sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2)
				local pr = p[3] * (1 + 0.12 * fbm(x / 12, z / 12, seed + 41, 2))
				if pd < pr then
					local b = lvl - p[4] * (0.3 + 0.7 * smooth(1 - pd / pr))
					bed = if bed then math.min(bed, b) else b
				elseif pd < pr + 6 then
					sd = math.min(sd, half + (pd - pr))
				end
			end
			if bed then
				h = math.min(h, bed)
				water = lvl
				tag = "bed"
			elseif sd < half + 6 then
				-- banks: never lower than the water, sloping up out of it
				h = math.max(h, lvl + 0.6 + (sd - half) * 0.35)
				if tag == nil then
					tag = "bank"
				end
			end
		end
		-- near the rim the top rolls off into the cliff
		h -= 6 * s.hs * smooth((r - 0.93) / 0.07)
		-- underside: a rough inverted cone, with a rock cliff band round the rim (about 16 studs deep at scale 1)
		local under = -s.under * (1 - r * r) ^ 0.55 * (0.75 + 0.35 * fbm(x / 40, z / 40, seed + 11, 3))
			- (16 + 6 * fbm(x / 20, z / 20, seed + 13, 2)) * s.hs
		return h, under, tag, water, r
	end
end

local function material(tag, slope: number, depthBelowTop: number, r: number, x: number, z: number, y: number, seed: number)
	if depthBelowTop > 5 or r > 0.985 then
		local n = math.noise(x / 18, y / 9, z / 18 + seed)
		return if n > 0.25 then M.Basalt elseif n < -0.2 then M.Slate else M.Rock
	end
	if slope > 1.1 then
		return if math.noise(x / 9, y / 9, z / 9) > 0 then M.Slate else M.Rock
	end
	if depthBelowTop > 2.5 then
		return M.Ground
	end
	if tag == "path" then
		return if math.noise(x / 6, z / 6, seed + 5) > -0.3 then M.Cobblestone else M.Ground
	elseif tag == "pathEdge" then
		return if math.noise(x / 4, z / 4, seed + 6) > 0 then M.Ground else M.LeafyGrass
	elseif tag == "bed" then
		return if math.noise(x / 5, z / 5, seed + 8) > 0.1 then M.Sand else M.Mud
	elseif tag == "bank" then
		return if math.noise(x / 5, z / 5, seed + 9) > -0.1 then M.Mud else M.Ground
	end
	if slope > 0.7 then
		return M.Ground
	end
	local n = math.noise(x / 30, z / 30, seed + 12)
	return if n > 0.22 then M.LeafyGrass elseif n < -0.5 then M.Ground else M.Grass
end

function IslandGen.box(spec, origin: Vector3, scale: number): Region3
	local s = scaled(spec, scale)
	local R = s.radius * (1 + s.wobble) + 8
	local lo = origin + Vector3.new(-R, -s.under - 16, -R)
	local hi = origin + Vector3.new(R, 80 * s.hs, R)
	return Region3.new(lo, hi):ExpandToGrid(RES)
end

function IslandGen.clear(spec, origin: Vector3, scale: number)
	workspace.Terrain:FillRegion(IslandGen.box(spec, origin, scale), RES, M.Air)
end

function IslandGen.build(spec, origin: Vector3, scale: number)
	local s = scaled(spec, scale)
	local sample = sampler(s)
	local T = workspace.Terrain
	local box = IslandGen.box(spec, origin, scale)
	local lo, hi = box.CFrame.Position - box.Size / 2, box.CFrame.Position + box.Size / 2
	local nx, ny, nz = box.Size.X / RES, box.Size.Y / RES, box.Size.Z / RES
	local CH = 32
	local stats = { cells = 0, water = 0 }
	for cx0 = 0, nx - 1, CH do
		for cz0 = 0, nz - 1, CH do
			local sx, sz = math.min(CH, nx - cx0), math.min(CH, nz - cz0)
			local mats, occ = {}, {}
			local any = false
			-- column samples on a (sx+1) x (sz+1) grid of cell centres, for slope too
			local cols = {}
			for i = 0, sx + 1 do
				cols[i] = {}
				for k = 0, sz + 1 do
					local wx = lo.X + (cx0 + i - 0.5) * RES
					local wz = lo.Z + (cz0 + k - 0.5) * RES
					local h, u, tag, water, r = sample(wx - origin.X, wz - origin.Z)
					cols[i][k] = { h = h, u = u, tag = tag, water = water, r = r, x = wx, z = wz }
				end
			end
			for i = 1, sx do
				mats[i], occ[i] = {}, {}
				for j = 1, ny do
					mats[i][j], occ[i][j] = {}, {}
					for k = 1, sz do
						mats[i][j][k] = M.Air
						occ[i][j][k] = 0
					end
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
								mats[i][j][k] = material(c.tag, slope, top - (y0 + RES * 0.5), c.r, c.x, c.z, y0, s.seed)
								occ[i][j][k] = o
								any = true
								stats.cells += 1
							end
							if waterY and o < 0.5 and y0 < waterY then
								mats[i][j][k] = M.Water
								occ[i][j][k] = math.clamp((waterY - y0) / RES, 0, 1)
								stats.water += 1
								any = true
							end
						end
					end
				end
			end
			if any then
				local rlo = Vector3.new(lo.X + cx0 * RES, lo.Y, lo.Z + cz0 * RES)
				local region = Region3.new(rlo, rlo + Vector3.new(sx * RES, ny * RES, sz * RES))
				T:WriteVoxels(region, RES, mats, occ)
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

return IslandGen
