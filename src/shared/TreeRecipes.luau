-- TreeRecipes: MeshForge details that dress Moonveil's kept trees (task 019, phase 3).
-- Same contract as MeshRecipes ({ builder, parts = { {group, opts} }, info }), kept in its own module so tree
-- work and prop work don't collide. Built on the client by ForgeDress from invisible markers that
-- tools/moonveil2/TreeDress.luau places in Edit.
--
--   mossCollar(seed, r, h, ground)  a ring of moss hugging a trunk's foot (inner radius r, the trunk; spreads
--                           to ~2r), sunk into its root mound, with a few small moon mushrooms that glow faintly.
--                           Model origin = the ground at the trunk's centre. ground (optional) drapes it over
--                           the real mound: "i1,..,i16,o1,..,o16", ground heights relative to the origin at
--                           radius r (i) and 2.15 r (o), 16 bearings from +X toward +Z.
--   wisteria(seed, len, palette, count)  a cluster of hanging flower racemes (count of them, up to len long)
--                           under a crown. Model origin = the hanging point (top); strands fall along -Y.
--                           info.sway: pendulum settings for ForgeDress (pivot at the origin).

local Forge = require(script.Parent.MeshForge)

local Recipes = {}

local mix = Forge.mix
local C = Color3.fromRGB

-------------------------------------------------------------------------------------------- moss collar
local function groundAt(g, R: number, x: number, z: number): number
	local a = math.atan2(z, x) % (math.pi * 2)
	local f = a / (math.pi * 2) * 16
	local i0 = math.floor(f) % 16
	local i1 = (i0 + 1) % 16
	local w = f - math.floor(f)
	local gin = g[i0 + 1] * (1 - w) + g[i1 + 1] * w
	local gout = g[i0 + 17] * (1 - w) + g[i1 + 17] * w
	local r = math.sqrt(x * x + z * z)
	local k = math.clamp((r - R) / (1.15 * R), 0, 1)
	return gin + (gout - gin) * k
end

function Recipes.mossCollar(seed: number?, r: number?, h: number?, ground: string?)
	seed = seed or 1
	local R = r or 2
	local H = h or 0.9
	local rng = Random.new(seed)
	local b = Forge.new()
	local deep, moss, light, fleck = C(34, 62, 56), C(58, 96, 76), C(104, 138, 100), C(170, 190, 146)
	local o = rng:NextNumber(0, 100)
	-- profile from inside the bark (hidden) over a soft shoulder down into the mound
	local prof = {
		{ R * 0.82, -0.5 },
		{ R * 0.86, H * 0.55 },
		{ R * 0.98, H * 0.95 },
		{ R * 1.18, H * 0.82 },
		{ R * 1.45, H * 0.5 },
		{ R * 1.75, H * 0.2 },
		{ R * 2.05, -0.1 },
		{ R * 2.15, -0.45 },
	}
	b:setGroup("moss")
	local first = #b.P + 1
	b:lathe(prof, 48, function(u, t, p)
		local n = math.noise(p.X * 0.9 + o, p.Z * 0.9, p.Y * 0.9)
		local c = mix(deep, moss, math.clamp(0.5 + 0.7 * n, 0, 1))
		-- lighter where the moss catches the moon on its shoulder, darker in the pools
		c = mix(c, light, math.clamp((p.Y / H) * 0.55 + 0.3 * n, 0, 0.55))
		if math.noise(p.X * 3.1, p.Z * 3.1, o) > 0.45 then
			c = mix(c, fleck, 0.4)
		end
		return c, 1
	end, nil, function(t, u)
		-- lumpy rim: moss pools between roots, never a perfect ring
		return 1 + 0.12 * math.noise(math.cos(t) * 2.4 + o, math.sin(t) * 2.4, u * 2) + 0.05 * math.noise(math.cos(t) * 7, math.sin(t) * 7, o)
	end)
	-- cushions: the top surface rises and falls in soft clumps
	for i = first, #b.P do
		local p = b.P[i]
		if p.Y > -0.05 then
			local bump = 0.5 + 0.5 * math.noise(p.X * 0.8 + o, p.Z * 0.8, 7)
			b.P[i] = p + Vector3.new(0, H * 0.45 * bump * math.clamp(p.Y / H + 0.3, 0, 1), 0)
		end
	end
	local g
	if ground then
		g = {}
		for v in string.gmatch(ground, "[^,]+") do
			table.insert(g, tonumber(v) or 0)
		end
		if #g ~= 32 then
			g = nil
		end
	end
	if g then
		for i = first, #b.P do
			local p = b.P[i]
			b.P[i] = p + Vector3.new(0, groundAt(g, R, p.X, p.Z), 0)
		end
	end
	-- moon mushrooms: 2-4 small caps on the moss shoulder, pale with a soft glow under the gills
	local caps = rng:NextInteger(2, 4)
	b:setGroup("caps")
	local stem, cap, gill = C(226, 222, 210), C(196, 214, 236), C(150, 232, 255)
	local a0 = rng:NextNumber(0, math.pi * 2)
	for i = 1, caps do
		local a = a0 + i * (math.pi * 2 / caps) + rng:NextNumber(-0.5, 0.5)
		local d = R * rng:NextNumber(1.1, 1.45)
		local s = rng:NextNumber(0.45, 0.75) * math.clamp(R / 2, 0.7, 1.4)
		local base = Vector3.new(math.cos(a) * d, H * 0.7, math.sin(a) * d)
		if g then
			base += Vector3.new(0, groundAt(g, R, base.X, base.Z), 0)
		end
		local cf = CFrame.new(base) * CFrame.Angles(rng:NextNumber(-0.15, 0.15), 0, rng:NextNumber(-0.15, 0.15))
		b:lathe({ { 0.12 * s, -0.3 * s }, { 0.1 * s, 0.6 * s }, { 0.09 * s, 1.0 * s } }, 8, function()
			return stem, 1
		end, cf)
		b:lathe({ { 0.05 * s, 0.95 * s }, { 0.55 * s, 1.0 * s }, { 0.62 * s, 1.12 * s }, { 0.5 * s, 1.32 * s }, { 0.22 * s, 1.45 * s }, { 0.01, 1.48 * s } }, 14, function(u)
			return if u < 0.25 then gill else mix(cap, C(236, 240, 250), u * 0.5), 1
		end, cf)
	end
	return {
		builder = b,
		parts = {
			{ "moss", { material = Enum.Material.SmoothPlastic, shadow = false } },
			{ "caps", { material = Enum.Material.SmoothPlastic, shadow = false } },
		},
		info = { height = H, glow = "caps" },
	}
end

-------------------------------------------------------------------------------------------- wisteria
local WISTERIA = {
	-- top of the raceme, middle, tip (paler, almost glowing in moonlight)
	moon = { C(118, 110, 190), C(170, 158, 226), C(232, 228, 255) },
	blossom = { C(214, 132, 172), C(244, 184, 210), C(255, 236, 244) },
	jade = { C(92, 150, 150), C(150, 206, 196), C(220, 250, 238) },
}

function Recipes.wisteria(seed: number?, len: number?, palette: string?, count: number?)
	seed = seed or 1
	local L = len or 4
	local pal = WISTERIA[palette or "moon"] or WISTERIA.moon
	local rng = Random.new(seed)
	local b = Forge.new()
	b:setGroup("flowers")
	local n = count or rng:NextInteger(3, 5)
	local leaf = C(70, 118, 92)
	for i = 1, n do
		local a = (i / n) * math.pi * 2 + rng:NextNumber(-0.6, 0.6)
		local off = if i == 1 then 0 else rng:NextNumber(0.4, 1.2)
		local top = Vector3.new(math.cos(a) * off, rng:NextNumber(0, 0.25), math.sin(a) * off)
		local len = L * rng:NextNumber(0.55, 1)
		local w = math.clamp(len * 0.09, 0.18, 0.45)
		local lean = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * 0.12 * len
		local function spine(u)
			return top + Vector3.new(0, -len * u, 0) + lean * (u * u)
		end
		-- a thin green stem down the middle
		local rings = {}
		for k = 0, 6 do
			local u = k / 6
			rings[#rings + 1] = { c = spine(u * 0.97), w = 0.05, h = 0.05, up = Vector3.zAxis, u = u }
		end
		b:loft(rings, 5, function()
			return leaf, 1
		end)
		-- florets: small cups on a spiral round the stem, opening outward and down, fuller near the top,
		-- smaller and paler toward the tip
		local count = math.floor(10 + len * 3)
		local spin = rng:NextNumber(0, math.pi * 2)
		for k = 1, count do
			local u = (k - 0.5) / count
			local ang = spin + k * 2.4
			local reach = w * (1 - 0.7 * u) + 0.06
			local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
			local base = spine(u) + out * reach * 0.6
			local fs = (0.16 + 0.2 * (1 - u)) * math.clamp(len / 4, 0.7, 1.3)
			local col = if u < 0.5 then mix(pal[1], pal[2], u * 2) else mix(pal[2], pal[3], (u - 0.5) * 2)
			col = mix(col, pal[3], rng:NextNumber(0, 0.25))
			local axis = (out * 0.8 + Vector3.new(0, -0.6, 0)).Unit
			local cf = CFrame.lookAt(base, base + axis) * CFrame.Angles(-math.pi / 2, 0, 0)
			b:lathe({ { 0.02, 0 }, { fs * 0.62, fs * 0.45 }, { fs * 0.4, fs * 0.95 } }, 5, function(uu)
				return mix(col, pal[3], uu * 0.3), 1
			end, cf)
		end
		-- two small leaves where it hangs
		for s2 = -1, 1, 2 do
			local la = a + s2 * 1.1
			local dir = Vector3.new(math.cos(la), 0, math.sin(la))
			b:sheet(function(u, v)
				local along = u * 0.9
				local half = 0.22 * math.sin(math.pi * u) * (v * 2 - 1)
				local side = dir:Cross(Vector3.yAxis)
				return top + dir * along + side * half + Vector3.new(0, -0.35 * u * u, 0)
			end, 4, 2, function()
				return leaf, 1
			end, true)
		end
	end
	return {
		builder = b,
		parts = { { "flowers", { material = Enum.Material.SmoothPlastic, shadow = false } } },
		info = { length = L, sway = { amp = math.rad(4), speed = 0.55 + (seed % 7) * 0.04, phase = seed * 1.7 } },
	}
end

return Recipes
