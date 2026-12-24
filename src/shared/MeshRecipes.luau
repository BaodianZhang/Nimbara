-- MeshRecipes: the living things and props of Moonveil, made as real meshes with MeshForge (task 021).
-- Each recipe fills a MeshForge builder in model units (1 = the creature's length) and returns it with
-- the groups to build: { builder, parts = { {group, opts} }, info }.
-- Preview any recipe with tools/meshlab (MeshLab.preview in Studio -> meshview.py).

local Forge = require(script.Parent.MeshForge)

local Recipes = {}

local curve, smooth, mix = Forge.curve, Forge.smooth, Forge.mix
local C = Color3.fromRGB

-------------------------------------------------------------------------------------------------- koi
-- A koi: deep, laterally flattened body with a blunt snout, a long dorsal fin, forked tail, paired fins,
-- barbels at the mouth, domed eyes with a gold iris; the pattern is painted by noise on the back only,
-- with a pearl belly and fine scale shading. Snout at +X, back at +Y; length 1.
-- variety: "kohaku" (red on white), "sanke" (red + black on white), "ogon" (gold), "showa" (black
-- with red and white), "tancho" (white with a red crown)
local KOI = {
	kohaku = { base = C(244, 241, 234), patch = C(214, 62, 34), patch2 = nil },
	sanke = { base = C(244, 241, 234), patch = C(210, 64, 36), patch2 = C(28, 28, 32) },
	ogon = { base = C(236, 186, 84), patch = C(250, 214, 120), patch2 = nil, metallic = true },
	showa = { base = C(30, 30, 34), patch = C(214, 70, 38), patch2 = C(240, 236, 228) },
	tancho = { base = C(246, 244, 238), patch = nil, crown = C(205, 40, 34) },
}

function Recipes.koi(seed: number?, variety: string?, detail: string?)
	seed = seed or 1
	-- "high" for close previews and still koi; "swim" is a lighter mesh for koi that bend every frame
	local hi = detail ~= "swim"
	local kind = KOI[variety or "kohaku"] or KOI.kohaku
	local b = Forge.new()
	-- body profile (u = 0 snout .. 1 end of the tail stalk), half heights and half widths in lengths
	local H = curve({ { 0, 0.0 }, { 0.006, 0.03 }, { 0.022, 0.056 }, { 0.05, 0.078 }, { 0.1, 0.104 }, { 0.2, 0.128 }, { 0.34, 0.138 }, { 0.5, 0.122 }, { 0.66, 0.082 }, { 0.78, 0.048 }, { 0.86, 0.036 } })
	local HB = curve({ { 0, 0.0 }, { 0.006, 0.026 }, { 0.022, 0.05 }, { 0.05, 0.07 }, { 0.1, 0.092 }, { 0.22, 0.115 }, { 0.38, 0.122 }, { 0.54, 0.1 }, { 0.68, 0.064 }, { 0.8, 0.036 }, { 0.86, 0.031 } })
	local W = curve({ { 0, 0.0 }, { 0.006, 0.02 }, { 0.022, 0.036 }, { 0.05, 0.05 }, { 0.1, 0.063 }, { 0.2, 0.072 }, { 0.36, 0.07 }, { 0.55, 0.054 }, { 0.7, 0.032 }, { 0.8, 0.018 }, { 0.86, 0.014 } })
	local ARCH = curve({ { 0, -0.012 }, { 0.1, 0.0 }, { 0.4, 0.012 }, { 0.86, 0.004 } })
	local function X(u)
		return 0.5 - u
	end
	local ox, oy = seed * 3.1, seed * 1.7
	local function pattern(p: Vector3)
		return math.noise(p.X * 7 + ox, p.Y * 7, p.Z * 7 + oy)
	end
	local EYE_U, EYE_T = 0.075, 0.42 -- eye along the body and its angle above the side line
	local function bodyColour(u, t, p)
		local st = math.sin(t)
		local belly = smooth(-0.15, -0.75, st) -- 1 on the belly
		local col = kind.base
		-- pattern only on the back and flanks, never on the belly, softening at the edges
		if kind.patch then
			local n = pattern(p) + (if st > 0 then 0.1 else -0.25)
			local w = smooth(-0.04, 0.16, n) * smooth(-0.35, 0.1, st) * smooth(0.03, 0.12, u) * (1 - smooth(0.78, 0.86, u))
			col = mix(col, kind.patch, w)
		end
		if kind.patch2 then
			local n2 = math.noise(p.X * 11 + oy, p.Y * 11 + 5, p.Z * 11 + ox)
			col = mix(col, kind.patch2, smooth(0.22, 0.3, n2) * smooth(-0.5, 0.0, st) * smooth(0.12, 0.2, u))
		end
		if kind.crown then
			local d = Vector2.new(u - 0.07, (st - 0.95) * 0.2).Magnitude
			col = mix(col, kind.crown, 1 - smooth(0.03, 0.05, d))
		end
		col = mix(col, C(252, 250, 246), belly * 0.85)
		-- fine scales: a soft diamond lattice, a few percent darker on the back
		local sc = (math.sin(u * 150 + t * 9) * math.sin(u * 150 - t * 9))
		col = mix(col, col:Lerp(Color3.new(0, 0, 0), 0.16), math.max(0, sc) * 0.35 * (1 - belly) * smooth(0.12, 0.2, u))
		-- the head is slightly smoother and pinker, the gill cover a faint line
		local gill = 1 - smooth(0.0, 0.008, math.abs(u - 0.13 - 0.02 * st))
		col = mix(col, col:Lerp(C(120, 60, 50), 0.4), gill * 0.5)
		-- the mouth: a soft darker lip line round the front of the snout, below the centre line
		local lip = (1 - smooth(0.012, 0.03, u)) * smooth(0.1, -0.35, st)
		col = mix(col, C(150, 96, 92), lip * 0.7)
		if kind.metallic then
			col = mix(col, C(255, 236, 170), smooth(0.3, 1, st) * 0.35)
		end
		return col, 1
	end
	-- rings: dense round the head, even along the body
	local rings = {}
	local us = {}
	local nHead, nBody = if hi then 14 else 8, if hi then 46 else 24
	for i = 0, nHead do
		table.insert(us, 0.13 * (i / nHead) ^ 1.4)
	end
	for i = 1, nBody do
		table.insert(us, 0.13 + (0.86 - 0.13) * i / nBody)
	end
	for _, u in us do
		table.insert(rings, { c = Vector3.new(X(u), ARCH(u), 0), w = W(u), h = H(u), hb = HB(u), u = u })
	end
	b:setGroup("body")
	-- slight squareness to the back (koi are deep, not round) and a soft keel on the belly
	b:loft(rings, if hi then 38 else 22, bodyColour, function(t, u)
		local st = math.sin(t)
		return 1 + 0.06 * math.abs(math.cos(t)) ^ 3 - 0.05 * math.max(0, -st) ^ 4
	end)
	-- eyes: a domed lens set into the head, black pupil, gold iris ring, pale rim
	local eyeR = 0.017
	for _, sgn in { 1, -1 } do
		local u = EYE_U
		local r = rings[1]
		local w, h = W(u), H(u)
		local centre = Vector3.new(X(u), ARCH(u) + math.sin(EYE_T) * h * 0.98, sgn * math.cos(EYE_T) * w * 0.98)
		local outward = Vector3.new(0.15, math.sin(EYE_T) * 0.6, sgn * math.cos(EYE_T)).Unit
		local cf = CFrame.lookAt(centre, centre + outward) * CFrame.Angles(-math.pi / 2, 0, 0)
		b:lathe({ { eyeR * 1.05, -0.004 }, { eyeR, 0 }, { eyeR * 0.82, 0.004 }, { eyeR * 0.5, 0.0072 }, { 0.0001, 0.0085 } }, 14, function(uu)
			if uu > 0.7 then
				return C(12, 12, 16), 1
			elseif uu > 0.45 then
				return C(196, 150, 70), 1
			end
			return C(225, 215, 200), 1
		end, cf)
		local _ = r
	end
	-- barbels: two fine whiskers at the corners of the mouth, drooping and curving back
	for _, sgn in { 1, -1 } do
		local wr = {}
		for i = 0, 6 do
			local s = i / 6
			table.insert(wr, {
				c = Vector3.new(X(0.018) - s * 0.035, -0.022 - s * s * 0.03, sgn * (0.022 + s * 0.012)),
				w = 0.0035 * (1 - s * 0.7),
				h = 0.0035 * (1 - s * 0.7),
				u = 0.02,
			})
		end
		b:loft(wr, 6, function()
			return mix(kind.base, C(230, 200, 180), 0.5), 1
		end)
	end
	-- fins: translucent membranes with darker rays, their own part so they can be see-through
	b:setGroup("fins")
	local finBase = mix(kind.base, C(255, 250, 240), 0.4)
	local function rays(v, density)
		return 1 - 0.35 * math.max(0, math.sin(v * density)) ^ 6
	end
	local function finColour(tint)
		return function(u, v)
			local col = mix(finBase, tint or finBase, 0.5 * u)
			col = col:Lerp(C(90, 70, 60), (1 - rays(v, 70)) * 0.55)
			return col, 1
		end
	end
	-- tail (caudal): forked, two lobes, membrane edge thins out
	b:sheet(function(u, v)
		local vv = v * 2 - 1 -- -1 lower lobe .. 1 upper lobe
		local len = 0.13 + 0.12 * math.abs(vv) ^ 1.2 -- fork: lobes longer than the middle
		local x = X(0.84) - u * len
		local y = vv * (0.03 + 0.15 * u ^ 0.8)
		return Vector3.new(x, y + ARCH(0.84), 0)
	end, if hi then 8 else 5, if hi then 12 else 8, finColour(kind.patch), true, function(u)
		return 0.86 + u * 0.14
	end)
	-- dorsal: long, from the shoulder to near the tail stalk, tallest at the front
	b:sheet(function(u, v)
		local ub = 0.28 + u * 0.42
		local tall = 0.075 * (1 - u) ^ 0.7 * smooth(0, 0.08, u) + 0.004
		local y = ARCH(ub) + H(ub) * 0.97 + v * tall
		return Vector3.new(X(ub) - v * tall * 0.5, y, 0)
	end, if hi then 14 else 8, if hi then 4 else 2, finColour(kind.patch), true, function(u)
		return 0.28 + u * 0.42
	end)
	-- paired fins: pectorals (large, rounded fans behind the gills) and pelvics (smaller, mid-belly)
	-- a fan in its own plane: `axis` points from the root to the middle of the edge, the plane tilts
	-- outward and down from the body; the edge is rounded and the membrane cups slightly
	local function fan(ub, axis: Vector3, normal: Vector3, spread, size, sgn)
		axis = Vector3.new(axis.X, axis.Y, axis.Z * sgn).Unit
		normal = Vector3.new(normal.X, normal.Y, normal.Z * sgn).Unit
		local side = normal:Cross(axis).Unit
		local base = Vector3.new(X(ub), ARCH(ub) - HB(ub) * 0.55, sgn * W(ub) * 0.85)
		b:sheet(function(u, v)
			local a = (v - 0.5) * spread
			local r = size * u * (1 - 0.3 * (2 * v - 1) ^ 2)
			local cup = normal * (-0.18 * size * u * u * (1 - (2 * v - 1) ^ 2))
			return base + (axis * math.cos(a) + side * math.sin(a)) * r + cup
		end, if hi then 6 else 3, if hi then 12 else 6, finColour(C(236, 214, 196)), true, function(u)
			return ub + u * 0.05
		end)
	end
	for _, s in { 1, -1 } do
		fan(0.16, Vector3.new(-0.55, -0.45, 0.7), Vector3.new(0.15, 0.85, 0.5), 1.25, 0.15, s)
		fan(0.46, Vector3.new(-0.7, -0.6, 0.4), Vector3.new(0.1, 0.6, 0.8), 0.9, 0.08, s)
	end
	-- anal fin: small, under the tail stalk
	b:sheet(function(u, v)
		local ub = 0.66 + u * 0.1
		local tall = 0.04 * math.sin(u * math.pi) + 0.003
		return Vector3.new(X(ub) - v * tall * 0.4, ARCH(ub) - HB(ub) * 0.95 - v * tall, 0)
	end, if hi then 6 else 3, if hi then 3 else 2, finColour(nil), true, function(u)
		return 0.66 + u * 0.1
	end)
	return {
		builder = b,
		parts = {
			{ "body", { material = Enum.Material.SmoothPlastic } },
			{ "fins", { material = Enum.Material.SmoothPlastic, transparency = 0.32, shadow = false } },
		},
		info = { length = 1, variety = variety or "kohaku" },
	}
end

---------------------------------------------------------------------------------------------- crystals
-- A crystal cluster growing from a lump of cave rock. Every crystal is a faceted hexagonal prism (sides
-- jittered so no two match) with a pyramidal tip set a little off-axis, coloured from a deep base through
-- a clear middle to a pale, almost white tip; each facet catches the light a little differently. The rock
-- is a lumpy lathe with moss on its crown and flecks of glowing lichen. Units are studs; `size` is the
-- height of the tallest crystal. Base at y = 0, up = +Y.
-- palette = { deep = Color3, mid = Color3, tip = Color3 } (see Recipes.CRYSTAL)
Recipes.CRYSTAL = {
	moon = { deep = C(34, 44, 132), mid = C(92, 138, 238), tip = C(222, 236, 255), glow = C(150, 182, 255) },
	violet = { deep = C(62, 30, 118), mid = C(156, 104, 236), tip = C(240, 226, 255), glow = C(196, 160, 255) },
	jade = { deep = C(12, 84, 86), mid = C(70, 198, 176), tip = C(220, 255, 244), glow = C(130, 236, 214) },
	rose = { deep = C(120, 30, 84), mid = C(238, 120, 170), tip = C(255, 232, 242), glow = C(255, 170, 206) },
	amber = { deep = C(120, 64, 14), mid = C(240, 170, 70), tip = C(255, 244, 210), glow = C(255, 206, 130) },
}

local function prism(b, rng: Random, base: Vector3, dir: Vector3, len: number, rad: number, pal, sides: number?)
	dir = dir.Unit
	local side = if math.abs(dir.Y) < 0.95 then dir:Cross(Vector3.yAxis).Unit else Vector3.xAxis
	local up2 = side:Cross(dir).Unit
	local n = sides or 6
	local rot = rng:NextNumber(0, math.pi * 2)
	local shoulder = len * rng:NextNumber(0.66, 0.8)
	local tip = base + dir * len + (side * rng:NextNumber(-0.18, 0.18) + up2 * rng:NextNumber(-0.18, 0.18)) * rad
	local r0, r1 = {}, {}
	for k = 0, n - 1 do
		local t = rot + k / n * math.pi * 2 + rng:NextNumber(-0.12, 0.12)
		local off = (side * math.cos(t) + up2 * math.sin(t)) * rad * rng:NextNumber(0.84, 1.12)
		-- the foot is sunk into the rock and a touch narrower, the body tapers very slightly to the shoulder
		r0[k] = base - dir * rad * 0.8 + off * 0.92
		r1[k] = base + dir * shoulder + off * rng:NextNumber(0.84, 0.95)
	end
	local inside = base + dir * shoulder * 0.5
	local function col(p: Vector3)
		local h = math.clamp((p - base):Dot(dir) / len, 0, 1)
		-- deep colour held low, the clear middle, then a quick fade to the pale tip
		if h < 0.62 then
			return mix(pal.deep, pal.mid, smooth(0, 0.62, h)), 1
		end
		return mix(pal.mid, pal.tip, smooth(0.62, 1, h)), 1
	end
	for k = 0, n - 1 do
		local k2 = (k + 1) % n
		local lift = rng:NextNumber(0, 0.1)
		b:flatQuad(r0[k], r0[k2], r1[k2], r1[k], inside, col, lift)
		b:flatTri(r1[k], r1[k2], tip, inside, col, lift + 0.08)
	end
end

function Recipes.crystalCluster(seed: number?, palette: string?, size: number?, count: number?)
	local rng = Random.new(seed or 1)
	local pal = Recipes.CRYSTAL[palette or "moon"] or Recipes.CRYSTAL.moon
	local S = size or 5
	local R = S * 0.42
	local b = Forge.new()
	-- rock: a lumpy, low dome sunk a little into the floor
	b:setGroup("rock")
	local nz = rng:NextNumber(0, 100)
	local stone, stoneDark = C(84, 88, 104), C(52, 54, 66)
	local moss, lichen = C(76, 108, 84), pal.glow
	b:lathe({ { R * 0.86, -0.5 }, { R * 1.04, -0.1 }, { R * 1.0, R * 0.12 }, { R * 0.9, R * 0.26 }, { R * 0.74, R * 0.4 }, { R * 0.56, R * 0.5 }, { R * 0.32, R * 0.6 }, { R * 0.12, R * 0.66 }, { 0.01, R * 0.67 } }, 22,
		function(u, t, p)
			local n = math.noise(p.X * 0.9 + nz, p.Y * 0.9, p.Z * 0.9)
			local c = mix(stoneDark, stone, smooth(0, 0.5, u) * (0.75 + 0.25 * n))
			if u > 0.45 and math.noise(p.X * 1.4, p.Z * 1.4, nz) > -0.05 then
				c = mix(c, moss, 0.75)
			end
			if u > 0.3 and math.noise(p.X * 3.1, p.Y * 3.1 + nz, p.Z * 3.1) > 0.42 then
				c = mix(c, lichen, 0.55)
			end
			return c, 1
		end, nil, function(t, u)
			-- broken, knuckled rock: two noise scales round the rim and a lumpier crown
			return 1 + 0.24 * math.noise(math.cos(t) * 1.3 + nz, math.sin(t) * 1.3, u * 2.4)
				+ 0.12 * math.noise(math.cos(t) * 3.7, math.sin(t) * 3.7 + nz, u * 5) + 0.06 * math.sin(t * 3 + nz)
		end)
	-- crystals
	b:setGroup("crystal")
	local lean = Vector3.new(rng:NextNumber(-0.25, 0.25), 1, rng:NextNumber(-0.25, 0.25))
	prism(b, rng, Vector3.new(0, R * 0.4, 0), lean, S, S * 0.15, pal)
	-- a twin leaning off the main crystal gives the cluster its silhouette
	local ta = rng:NextNumber(0, math.pi * 2)
	prism(b, rng, Vector3.new(math.cos(ta) * R * 0.22, R * 0.38, math.sin(ta) * R * 0.22), lean + Vector3.new(math.cos(ta) * 0.45, 0, math.sin(ta) * 0.45), S * 0.74, S * 0.12, pal)
	local n = count or 6
	local a0 = rng:NextNumber(0, math.pi * 2)
	for i = 1, n - 1 do
		local a = a0 + i / (n - 1) * math.pi * 2 + rng:NextNumber(-0.35, 0.35)
		local rr = R * rng:NextNumber(0.35, 0.7)
		local foot = Vector3.new(math.cos(a) * rr, R * 0.3 * (1 - rr / R) + R * 0.12, math.sin(a) * rr)
		local out = Vector3.new(math.cos(a), rng:NextNumber(1.1, 2.2), math.sin(a))
		local len = S * rng:NextNumber(0.34, 0.72)
		prism(b, rng, foot, out, len, len * rng:NextNumber(0.15, 0.2), pal)
	end
	-- small shards along the rim
	for _ = 1, 4 do
		local a = rng:NextNumber(0, math.pi * 2)
		local foot = Vector3.new(math.cos(a) * R * 0.8, R * 0.12, math.sin(a) * R * 0.8)
		local out = Vector3.new(math.cos(a), rng:NextNumber(1.0, 1.8), math.sin(a))
		local len = S * rng:NextNumber(0.12, 0.22)
		prism(b, rng, foot, out, len, len * 0.22, pal, 5)
	end
	return {
		builder = b,
		parts = {
			{ "rock", { material = Enum.Material.SmoothPlastic } },
			{ "crystal", { material = Enum.Material.Glass, transparency = 0.18, shadow = false } },
		},
		info = { size = S, glow = pal.glow },
	}
end

------------------------------------------------------------------------------------------- lotus altar
-- A carved moonstone pedestal: a round, stepped plinth with a soft chamfer, a beaded stem, and a bowl of
-- stone lotus petals (two offset rows, each petal cupped and tipped up) holding a pearl. The pearl is its
-- own group so it can rise and glow. Height about `size` studs. Base at y = 0.
function Recipes.lotusAltar(size: number?)
	local S = (size or 4.2) / 4.2
	local b = Forge.new()
	local stone, shade, moss = C(206, 204, 214), C(150, 150, 166), C(92, 124, 96)
	local function stoneCol(u, t, p)
		-- darker in the hollows of the profile (u marks where on the profile we are), moss creeping at the foot
		local n = math.noise(p.X * 1.3, p.Y * 1.3, p.Z * 1.3)
		local c = mix(shade, stone, 0.6 + 0.4 * n)
		-- moss creeps up from the ground in an uneven line, never in stripes
		if p.Y < 0.06 + 0.22 * (0.5 + 0.5 * math.noise(p.X * 0.9, p.Z * 0.9, 7)) then
			c = mix(c, moss, 0.7)
		end
		return c, 1
	end
	b:setGroup("stone")
	-- plinth: two soft steps
	b:lathe({ { 2.3, -0.3 }, { 2.3, 0.18 }, { 2.22, 0.3 }, { 2.0, 0.34 }, { 1.95, 0.5 }, { 1.86, 0.6 }, { 1.5, 0.64 }, { 1.44, 0.78 }, { 1.3, 0.86 }, { 0.01, 0.87 } }, 36,
		stoneCol)
	-- beaded stem
	b:lathe({ { 0.82, 0.82 }, { 0.7, 1.0 }, { 0.6, 1.25 }, { 0.72, 1.38 }, { 0.6, 1.52 }, { 0.52, 1.9 }, { 0.5, 2.2 }, { 0.64, 2.32 }, { 0.5, 2.44 }, { 0.62, 2.6 }, { 1.0, 2.78 }, { 0.01, 2.8 } }, 28, stoneCol)
	-- bowl floor
	b:lathe({ { 0.01, 2.74 }, { 0.9, 2.76 }, { 1.2, 2.9 } }, 28, stoneCol)
	-- petals: a cupped, pointed sheet rising from the bowl rim
	-- petals: carved, so they have thickness: a lens-shaped section lofted along a spine that leaves the
	-- bowl rim, sweeps out and up, and lifts at the tip. Narrow where it joins, broad in the middle, pointed.
	local function petal(angle: number, wid: number, rise: number, out: number, row: number)
		local cf = CFrame.new(0, 2.7 + row * 0.08, 0) * CFrame.Angles(0, angle, 0)
		local function spine(u: number): Vector3
			return Vector3.new(0, rise * u ^ 1.5 + 0.1 * u + 0.16 * smooth(0.7, 1, u) * u, 0.72 + out * u + 0.06 * u * u)
		end
		local rings = {}
		for i = 0, 10 do
			local u = i / 10
			local d = (spine(math.min(1, u + 0.02)) - spine(math.max(0, u - 0.02))).Unit
			rings[#rings + 1] = {
				c = cf * spine(u),
				w = math.max(0.015, wid * math.sin(math.pi * math.min(1, u ^ 0.85 * 0.97 + 0.03)) ^ 0.65),
				h = 0.1 * (1 - u * 0.65) + 0.015,
				up = cf:VectorToWorldSpace(Vector3.new(0, d.Z, -d.Y)),
				u = u,
			}
		end
		b:loft(rings, 10, function(u, t, p)
			local edge = math.abs(math.cos(t))
			local c = mix(stone, shade, 0.2 + 0.3 * (1 - u) + 0.25 * edge ^ 3)
			c = mix(c, C(234, 226, 238), smooth(0.65, 1, u) * 0.55) -- pale, almost pearl tips
			return c, 1
		end)
	end
	for i = 0, 7 do
		petal(i / 8 * math.pi * 2, 0.48, 0.75, 0.75, 0)
	end
	for i = 0, 7 do
		petal((i + 0.5) / 8 * math.pi * 2, 0.42, 1.05, 0.45, 1)
	end
	-- pearl
	b:setGroup("pearl")
	local prof = {}
	for i = 0, 12 do
		local a = -math.pi / 2 + i / 12 * math.pi
		prof[#prof + 1] = { math.max(0.01, math.cos(a) * 0.55), 3.42 + math.sin(a) * 0.55 }
	end
	b:lathe(prof, 24, function(u, t, p)
		local n = math.noise(p.X * 2.2, p.Y * 2.2, p.Z * 2.2)
		local c = mix(C(214, 222, 246), C(248, 246, 252), u)
		c = mix(c, C(246, 214, 232), math.max(0, n) * 0.6) -- rosy sheen
		return c, 1
	end)
	if S ~= 1 then
		for i, p in b.P do
			b.P[i] = p * S
		end
	end
	return {
		builder = b,
		parts = {
			{ "stone", { material = Enum.Material.SmoothPlastic } },
			{ "pearl", { material = Enum.Material.SmoothPlastic, shadow = false } },
		},
		info = { height = 4 * S, pearlY = 3.42 * S },
	}
end

-- swim pose: sideways S-wave, small at the head, growing to the tail (carangiform), plus a slight yaw
-- of the whole body against the wave so the head doesn't wag. Returns the offset for a vertex.
function Recipes.koiWave(rest: Vector3, u: number, t: number, amp: number, freq: number): Vector3
	local a = amp * (0.12 + 0.88 * u * u)
	local z = a * math.sin(u * 5.2 - t * freq) - amp * 0.1 * math.sin(-t * freq)
	-- the body keeps its length: points move a little forward as they swing out
	local x = -math.abs(z) * 0.08
	return rest + Vector3.new(x, 0, z)
end

return Recipes
