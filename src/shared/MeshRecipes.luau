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
