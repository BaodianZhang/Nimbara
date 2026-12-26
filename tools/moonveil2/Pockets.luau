--!nonstrict
-- Pockets: dense, hand-dressed corners for Moonveil (task 019 phase 5; user 2026-12-25: "make some part of the
-- island not empty ... like anime style"). Studio dev tool, installed as ServerStorage.NimbaraDev.Pockets.
--
--   local P = require(ServerStorage.NimbaraDev.Pockets)
--   P.build(workspace.MoonveilNew)   -- builds MoonveilNew.Pockets (replaces an earlier copy); returns a report
--   P.clear(workspace.MoonveilNew)   -- removes it
--
-- Three pockets, each on a path players already walk:
--   ShrineApproach  vermilion torii gates marching up the moon hill path to the shrine, hydrangea bushes and
--                   offering stones at their feet
--   TeaGarden       a moon-viewing pavilion (curved jade roof, hanging lantern, low table and cushions) on a
--                   stone plinth between the main path and the terrace path; stepping stones, stone lanterns,
--                   two blossom saplings, cloud bushes, flower beds and a bench
--   LakeDock        a stepping-stone trail from the end of the lake path to a plank dock on the lotus lake, a
--                   lantern pole at its end, a moored skiff, reeds and cattails along the shore
-- Style: anime cel look: flat pastel colours on SmoothPlastic, rounded silhouettes (ball-cluster bushes, curved
-- eaves and beams), small bright accents (gold, lantern glow), so it reads as one picture with the moonlit sky.
-- Everything is seated on the real terrain (lowest ground under its footprint, sunk a little) and kept clear of
-- the island's existing parts; run IslandCheck afterwards. Soft plants have no collision. Parts that float on
-- the water by design carry the attribute Floats (IslandCheck skips them in its floating pass).
local P = {}

local C = {
	vermilion = Color3.fromRGB(222, 78, 62),
	vermilionDeep = Color3.fromRGB(176, 52, 50),
	ink = Color3.fromRGB(44, 38, 52),
	gold = Color3.fromRGB(238, 196, 112),
	wood = Color3.fromRGB(150, 104, 74),
	woodDark = Color3.fromRGB(96, 66, 54),
	stone = Color3.fromRGB(164, 170, 192),
	stoneDark = Color3.fromRGB(112, 118, 144),
	stoneLight = Color3.fromRGB(204, 206, 222),
	moss = Color3.fromRGB(104, 150, 98),
	jade = Color3.fromRGB(62, 134, 118),
	jadeLight = Color3.fromRGB(104, 176, 148),
	leaf = Color3.fromRGB(78, 150, 104),
	leafLight = Color3.fromRGB(132, 196, 136),
	pink = Color3.fromRGB(255, 184, 208),
	pinkDeep = Color3.fromRGB(236, 132, 176),
	blush = Color3.fromRGB(255, 222, 234),
	lilac = Color3.fromRGB(178, 156, 236),
	sky = Color3.fromRGB(150, 196, 255),
	cream = Color3.fromRGB(255, 244, 222),
	glow = Color3.fromRGB(255, 214, 150),
	moon = Color3.fromRGB(196, 218, 255),
	reed = Color3.fromRGB(116, 148, 84),
	reedDry = Color3.fromRGB(168, 160, 102),
	cattail = Color3.fromRGB(110, 74, 52),
	cushion = Color3.fromRGB(110, 92, 176),
}
local SMOOTH = Enum.Material.SmoothPlastic

local RNG = Random.new(1225)

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true
local withWater = RaycastParams.new()
withWater.FilterType = Enum.RaycastFilterType.Include
withWater.FilterDescendantsInstances = { workspace.Terrain }
withWater.IgnoreWater = false

local function gy(x: number, z: number): number
	local h = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), terrainOnly)
	return if h then h.Position.Y else 185
end
local function surface(x: number, z: number): (number, boolean)
	local h = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), withWater)
	return if h then h.Position.Y else 185, h ~= nil and h.Material == Enum.Material.Water
end
-- lowest ground under a circle (so a footing beds into a slope instead of floating over its low side)
local function seat(x: number, z: number, r: number): number
	local low = gy(x, z)
	for i = 0, 7 do
		local a = i * math.pi / 4
		low = math.min(low, gy(x + math.cos(a) * r, z + math.sin(a) * r))
	end
	return low
end

-- on a path (the island's paths are Cobblestone underneath their custom look)
local function onPath(x: number, z: number): boolean
	local h = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), terrainOnly)
	return h ~= nil and h.Material == Enum.Material.Cobblestone
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function part(m: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, props: any?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	p.Parent = m
	return p
end
local function ball(m, name, d, pos, color, props)
	local q = props or {}
	q.Shape = Enum.PartType.Ball
	if q.CanCollide == nil then
		q.CanCollide = false
	end
	return part(m, name, Vector3.new(d, d, d), CFrame.new(pos), color, q)
end
-- cylinder standing up (axis Y) with its foot at `foot`
local function post(m, name, d, h, foot, color, props)
	local q = props or {}
	q.Shape = Enum.PartType.Cylinder
	return part(m, name, Vector3.new(h, d, d), CFrame.new(foot + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, q)
end
-- cylinder from a to b
local function rod(m, name, d, a, b, color, props)
	local q = props or {}
	q.Shape = Enum.PartType.Cylinder
	local len = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	return part(m, name, Vector3.new(len, d, d), cf, color, q)
end
local function light(p: BasePart, range: number, brightness: number, color: Color3)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color
	l.Shadows = false
	l.Parent = p
end

-- a flat triangle a-b-c of thickness `th` from two wedges (the classic two-wedge triangle)
local function triangle(m, name, a: Vector3, b: Vector3, c: Vector3, th: number, color: Color3, props: any?)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local q = table.clone(props or {})
	q.CanCollide = if q.CanCollide == nil then false else q.CanCollide
	local function wedge(size, cf)
		local w = Instance.new("WedgePart")
		w.Name = name
		w.Anchored = true
		w.Size = size
		w.CFrame = cf
		w.Color = color
		w.Material = SMOOTH
		w.TopSurface = Enum.SurfaceType.Smooth
		w.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in q do
			w[k] = v
		end
		w.Parent = m
		return w
	end
	wedge(Vector3.new(th, height, math.abs(ab:Dot(back))), CFrame.fromMatrix((a + b) / 2, right, up, back))
	wedge(Vector3.new(th, height, math.abs(ac:Dot(back))), CFrame.fromMatrix((a + c) / 2, -right, up, -back))
end

-- a moss cushion where a hard object meets the ground: soft moss mounds and a grass fan, so the object grows out
-- of the meadow instead of standing on it. Put it in the object's own model (it is part of the object).
local function mossFoot(m, pos: Vector3, r: number)
	local a0 = RNG:NextNumber(0, math.pi * 2)
	for i = 1, 3 do
		local a = a0 + i * 2.1 + RNG:NextNumber(-0.3, 0.3)
		local d = r * RNG:NextNumber(0.75, 1.1)
		local px, pz = pos.X + math.cos(a) * r * 0.85, pos.Z + math.sin(a) * r * 0.85
		local g = gy(px, pz)
		ball(m, "Moss", d, Vector3.new(px, g - d * 0.3, pz), C.moss:Lerp(C.leafLight, RNG:NextNumber(0, 0.35)), { Material = Enum.Material.Grass, CastShadow = false })
	end
	local fa = a0 + 1.0
	local fx, fz = pos.X + math.cos(fa) * r * 1.1, pos.Z + math.sin(fa) * r * 1.1
	local foot = Vector3.new(fx, gy(fx, fz) - 0.15, fz)
	for k = 1, 3 do
		local la = fa + (k - 2) * 0.55
		local out = Vector3.new(math.cos(la), 0, math.sin(la))
		local wide = Vector3.new(-out.Z, 0, out.X) * 0.18
		triangle(m, "Blade", foot + wide, foot - wide, foot + out * 0.7 + Vector3.new(0, 1.2 + k * 0.15, 0), 0.06, C.leafLight, { CastShadow = false })
	end
end

-- a stepping stone: a low slate disc with a softened, slightly domed top and a fleck of moss at its rim
local function steppingStone(m, x, z, d)
	local st = model(m, "SteppingStone")
	local y = gy(x, z)
	local yaw = RNG:NextNumber(0, 3)
	part(st, "Stone", Vector3.new(0.45, d, d), CFrame.new(x, y + 0.02, z) * CFrame.Angles(0, yaw, math.rad(90)), C.stone:Lerp(C.stoneLight, 0.6), { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Slate })
	part(st, "Dome", Vector3.new(0.22, d * 0.8, d * 0.8), CFrame.new(x, y + 0.32, z) * CFrame.Angles(0, yaw, math.rad(90)), C.stoneLight, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Slate })
	local a = RNG:NextNumber(0, math.pi * 2)
	ball(st, "Moss", d * 0.28, Vector3.new(x + math.cos(a) * d * 0.46, y + 0.12, z + math.sin(a) * d * 0.46), C.moss, { Material = Enum.Material.Grass, CastShadow = false })
	return st
end

-- footprint register: things this tool placed, plus the island's existing visible parts
local Foot = {}
Foot.__index = Foot
local function footprints(island: Instance)
	-- the island's own visible parts near the ground, as XZ boxes (spatial queries skip the plants and tree art,
	-- which have CanQuery off, so they are listed here directly); crowns and roofs high overhead don't count
	local boxes = {}
	for _, d in island:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.99 and not d:FindFirstAncestor("Pockets") then
			local ex = Vector3.new(
				math.abs(d.CFrame.RightVector.X) * d.Size.X + math.abs(d.CFrame.UpVector.X) * d.Size.Y + math.abs(d.CFrame.LookVector.X) * d.Size.Z,
				math.abs(d.CFrame.RightVector.Y) * d.Size.X + math.abs(d.CFrame.UpVector.Y) * d.Size.Y + math.abs(d.CFrame.LookVector.Y) * d.Size.Z,
				math.abs(d.CFrame.RightVector.Z) * d.Size.X + math.abs(d.CFrame.UpVector.Z) * d.Size.Y + math.abs(d.CFrame.LookVector.Z) * d.Size.Z
			) / 2
			local p = d.Position
			if p.Y - ex.Y < gy(p.X, p.Z) + 9 then
				local g = d
				while g.Parent and g.Parent ~= island do
					g = g.Parent
				end
				table.insert(boxes, { p.X - ex.X, p.X + ex.X, p.Z - ex.Z, p.Z + ex.Z, g.Name == "Plants" })
			end
		end
	end
	return setmetatable({ list = {}, boxes = boxes }, Foot)
end
function Foot:add(x, z, r)
	table.insert(self.list, { x, z, r })
end
-- clear of everything placed so far and (unless ignoreIsland) of the island's own parts near the ground; a soft
-- thing (a bush, a flower clump, reeds) may grow into the island's own plants, as IslandCheck allows
function Foot:clear(x, z, r, ignoreIsland: boolean?, soft: boolean?)
	for _, f in self.list do
		if (f[1] - x) ^ 2 + (f[2] - z) ^ 2 < (f[3] + r) ^ 2 then
			return false
		end
	end
	if not ignoreIsland then
		for _, b in self.boxes do
			if not (soft and b[5]) and x + r > b[1] and x - r < b[2] and z + r > b[3] and z - r < b[4] then
				return false
			end
		end
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- kit pieces

-- a cloud bush: a ball cluster, darker and wider at the bottom, lighter puffs on top, optional blossom dots
local function bush(m, x, z, r, tone, blossom)
	local b = model(m, "Bush")
	local y = seat(x, z, r * 0.6) - r * 0.25
	local dark = if tone == "pink" then C.pinkDeep else C.leaf
	local lite = if tone == "pink" then C.pink else C.leafLight
	ball(b, "Puff", r * 2, Vector3.new(x, y + r * 0.7, z), dark)
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2 + RNG:NextNumber(-0.3, 0.3)
		local s = r * RNG:NextNumber(1.0, 1.35)
		ball(b, "Puff", s, Vector3.new(x + math.cos(a) * r * 0.75, y + r * 0.55, z + math.sin(a) * r * 0.75), dark:Lerp(lite, 0.3), { CastShadow = false })
	end
	for i = 1, 3 do
		local a = i / 3 * math.pi * 2 + 0.6
		ball(b, "PuffTop", r * RNG:NextNumber(0.9, 1.15), Vector3.new(x + math.cos(a) * r * 0.35, y + r * 1.25, z + math.sin(a) * r * 0.35), lite, { CastShadow = false })
	end
	if blossom then
		for i = 1, 7 do
			local a = RNG:NextNumber(0, math.pi * 2)
			local up = RNG:NextNumber(0.3, 1.0)
			local rr = r * (1.05 - up * 0.35)
			local p = Vector3.new(x + math.cos(a) * rr, y + r * (0.5 + up * 0.95), z + math.sin(a) * rr)
			ball(b, "Bloom", r * 0.28, p, if blossom == "lilac" then C.lilac elseif blossom == "sky" then C.sky else C.blush, { Material = Enum.Material.Neon, Transparency = 0.15, CastShadow = false })
		end
	end
	return b
end

-- a flower clump: stems with round heads in one colour family
local function flowers(m, x, z, colors)
	local f = model(m, "Flowers")
	for i = 1, 6 do
		local a = RNG:NextNumber(0, math.pi * 2)
		local r = RNG:NextNumber(0, 1.3)
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		local h = RNG:NextNumber(0.9, 1.7)
		local foot = Vector3.new(px, gy(px, pz) - 0.2, pz)
		post(f, "Stem", 0.12, h, foot, C.leaf, { CanCollide = false, CastShadow = false })
		local col = colors[(i % #colors) + 1]
		ball(f, "Head", 0.55, foot + Vector3.new(0, h + 0.1, 0), col)
		ball(f, "Eye", 0.22, foot + Vector3.new(0, h + 0.38, 0), C.cream, { CastShadow = false })
	end
	return f
end

-- a stone lantern (toro): footing, shaft with a ring, firebox with glowing windows, a roof with upturned corners
local function stoneLantern(m, x, z, yaw)
	local l = model(m, "StoneLantern")
	local y = seat(x, z, 1.1) - 0.25
	local cf = CFrame.new(x, y, z) * CFrame.Angles(0, yaw or 0, 0)
	part(l, "Foot", Vector3.new(2.2, 0.6, 2.2), cf * CFrame.new(0, 0.3, 0), C.stoneDark, { Material = Enum.Material.Slate })
	post(l, "Shaft", 0.9, 2.2, (cf * CFrame.new(0, 0.6, 0)).Position, C.stone, { Material = Enum.Material.Slate })
	post(l, "Ring", 1.25, 0.3, (cf * CFrame.new(0, 1.6, 0)).Position, C.stoneLight, { Material = Enum.Material.Slate })
	part(l, "Saucer", Vector3.new(1.9, 0.4, 1.9), cf * CFrame.new(0, 3.0, 0), C.stone, { Material = Enum.Material.Slate })
	local box = part(l, "Firebox", Vector3.new(1.3, 1.2, 1.3), cf * CFrame.new(0, 3.8, 0), C.stone, { Material = Enum.Material.Slate })
	for _, side in { 0, 1, 2, 3 } do
		local w = cf * CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 3.8, -0.66)
		part(l, "Window", Vector3.new(0.6, 0.6, 0.06), w, C.glow, { Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	end
	light(box, 14, 1.1, C.glow)
	part(l, "Roof", Vector3.new(2.5, 0.35, 2.5), cf * CFrame.new(0, 4.58, 0), C.stoneDark, { Material = Enum.Material.Slate })
	for i = 0, 3 do -- upturned corners
		local c = cf * CFrame.Angles(0, i * math.pi / 2 + math.pi / 4, 0) * CFrame.new(0, 4.72, -1.62) * CFrame.Angles(math.rad(-18), 0, 0)
		part(l, "Corner", Vector3.new(0.45, 0.22, 0.6), c, C.stoneDark, { Material = Enum.Material.Slate, CanCollide = false })
	end
	part(l, "RoofCap", Vector3.new(1.5, 0.4, 1.5), cf * CFrame.new(0, 4.95, 0), C.stone, { Material = Enum.Material.Slate })
	ball(l, "Finial", 0.6, (cf * CFrame.new(0, 5.4, 0)).Position, C.stoneLight, { Material = Enum.Material.Slate })
	mossFoot(l, Vector3.new(x, y, z), 1.3)
	return l
end

-- a torii gate between two pillar feet on the ground (each pillar seated on its own ground), facing along `dir`
local function torii(m, centre: Vector3, across: Vector3, half: number, h: number)
	local t = model(m, "Torii")
	local feet = {}
	for _, s in { -1, 1 } do
		local p = centre + across * half * s
		table.insert(feet, Vector3.new(p.X, seat(p.X, p.Z, 1.2) - 0.6, p.Z))
	end
	local top = math.max(feet[1].Y, feet[2].Y) + h
	for _, f in feet do
		post(t, "Pillar", 1.6, top - f.Y, f, C.vermilion, { CanCollide = true })
		post(t, "Sleeve", 2.05, 1.6, f, C.ink) -- kamaki: the black foot sleeve
		post(t, "SleeveRing", 2.25, 0.25, f + Vector3.new(0, 1.6, 0), C.gold, { CanCollide = false })
		post(t, "Cap", 1.9, 0.35, Vector3.new(f.X, top - 0.35, f.Z), C.vermilionDeep)
		mossFoot(t, f, 1.4)
	end
	local mid = (feet[1] + feet[2]) / 2
	local fwd = across:Cross(Vector3.yAxis).Unit
	local span = half * 2
	local function beam(name, y, len, th, dep, color, lift)
		-- a beam across the pillars at height y; lift > 0 sweeps its ends upward (kasagi)
		local n = if lift > 0 then 9 else 1
		for i = 0, n - 1 do
			local u0, u1 = i / n * 2 - 1, (i + 1) / n * 2 - 1
			local y0, y1 = y + lift * u0 * u0 * math.abs(u0), y + lift * u1 * u1 * math.abs(u1)
			local a = Vector3.new(mid.X, y0, mid.Z) + across * (u0 * len / 2)
			local b = Vector3.new(mid.X, y1, mid.Z) + across * (u1 * len / 2)
			local c = (a + b) / 2
			local cf = CFrame.fromMatrix(c, (b - a).Unit, ((b - a).Unit):Cross(fwd).Unit * -1)
			-- fromMatrix(pos, right, up): right along the beam, up perpendicular in the gate's plane
			part(t, name, Vector3.new((b - a).Magnitude + (if n > 1 then 0.12 else 0), th, dep), cf, color, { CanCollide = false })
		end
	end
	beam("Nuki", top - 2.6, span + 3.2, 0.9, 1.0, C.vermilion, 0)
	beam("Shimaki", top + 0.45, span + 5.0, 0.8, 1.5, C.vermilion, 0.55)
	beam("Kasagi", top + 1.2, span + 6.2, 0.7, 1.8, C.ink, 0.8)
	-- gakuzuka: centre strut with a plaque bearing a moon glyph
	part(t, "Strut", Vector3.new(0.8, 2.2, 0.8), CFrame.new(Vector3.new(mid.X, top - 1.0, mid.Z)), C.vermilion, { CanCollide = false })
	local plaque = CFrame.lookAt(Vector3.new(mid.X, top - 0.9, mid.Z), Vector3.new(mid.X, top - 0.9, mid.Z) + fwd)
	part(t, "Plaque", Vector3.new(1.8, 2.4, 0.4), plaque, C.ink, { CanCollide = false })
	part(t, "PlaqueGlyph", Vector3.new(0.9, 0.9, 0.08), plaque * CFrame.new(0, 0.1, -0.24), C.gold, { Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	part(t, "PlaqueGlyph", Vector3.new(0.9, 0.9, 0.08), plaque * CFrame.new(0, 0.1, 0.24), C.gold, { Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	return t, feet
end

-- a blossom sapling: a curving trunk of tapered segments and a crown of pink cloud puffs
local function sapling(m, x, z, s)
	local t = model(m, "BlossomSapling")
	local y = seat(x, z, 0.8 * s) - 0.4
	local pts = { Vector3.new(x, y, z) }
	local lean = RNG:NextNumber(0, math.pi * 2)
	for i = 1, 4 do
		local prev = pts[i]
		local bend = Vector3.new(math.cos(lean + i * 0.7), 0, math.sin(lean + i * 0.7)) * 0.7 * s
		table.insert(pts, prev + Vector3.new(0, 2.0 * s, 0) + bend)
	end
	for i = 1, 4 do
		rod(t, "Trunk", (1.1 - i * 0.18) * s, pts[i], pts[i + 1] + (pts[i + 1] - pts[i]).Unit * 0.25, C.woodDark, { CanCollide = i == 1 })
	end
	local crown = pts[5]
	for i = 1, 9 do
		local a = i / 9 * math.pi * 2
		local r = (if i % 2 == 0 then 2.4 else 1.6) * s
		local p = crown + Vector3.new(math.cos(a) * r, RNG:NextNumber(-0.6, 0.9) * s, math.sin(a) * r)
		ball(t, "Crown", RNG:NextNumber(2.4, 3.2) * s, p, if i % 3 == 0 then C.pinkDeep else C.pink)
	end
	ball(t, "CrownTop", 3.4 * s, crown + Vector3.new(0, 1.3 * s, 0), C.blush)
	return t, y
end

-- a bamboo clump: tall jointed stalks leaning a little outward, node rings, leaf sprays at the top
local function bamboo(m, x, z, n, tall)
	local b = model(m, "Bamboo")
	local y = seat(x, z, 1.2) - 0.4
	mossFoot(b, Vector3.new(x, y, z), 1.6)
	for k = 1, n do
		local a = k / n * math.pi * 2 + RNG:NextNumber(-0.4, 0.4)
		local r = RNG:NextNumber(0.2, 1.0)
		local foot = Vector3.new(x + math.cos(a) * r, y, z + math.sin(a) * r)
		local h = tall * RNG:NextNumber(0.75, 1.1)
		local top = foot + Vector3.new(math.cos(a) * h * 0.08, h, math.sin(a) * h * 0.08)
		local d = RNG:NextNumber(0.42, 0.6)
		local col = if k % 3 == 0 then C.jadeLight else C.leaf:Lerp(C.jade, 0.4)
		rod(b, "Stalk", d, foot, top, col, { CanCollide = k == 1 })
		local segs = math.floor(h / 2.6)
		for sgm = 1, segs do
			local p = foot:Lerp(top, sgm / (segs + 1))
			post(b, "Node", d + 0.12, 0.16, p, col:Lerp(C.cream, 0.25), { CanCollide = false, CastShadow = false })
		end
		-- two sprays of slim pointed leaves, fanned and drooping, near the top
		for l = 1, 2 do
			local at = foot:Lerp(top, 1 - l * 0.12)
			for k2 = 1, 4 do
				local la = a + l * 2.4 + k2 * 0.55
				local out = Vector3.new(math.cos(la), 0, math.sin(la))
				local tip = at + out * 2.4 + Vector3.new(0, -0.9 - k2 * 0.15, 0)
				local wide = Vector3.new(-out.Z, 0, out.X) * 0.32
				triangle(b, "Leaf", at + wide, at - wide, tip, 0.1, if k2 % 2 == 0 then C.leafLight else C.leaf:Lerp(C.leafLight, 0.5), { CastShadow = false })
			end
		end
	end
	return b
end

-- a low bamboo fence from a to b: posts every ~2.4 studs with caps, two rails, black twine ties
local function fence(m, a: Vector3, b: Vector3)
	local f = model(m, "BambooFence")
	local len = ((b - a) * Vector3.new(1, 0, 1)).Magnitude
	local n = math.max(1, math.floor(len / 2.4))
	local tops = {}
	for i = 0, n do
		local q = a:Lerp(b, i / n)
		local y = gy(q.X, q.Z) - 0.4
		local foot = Vector3.new(q.X, y, q.Z)
		post(f, "Post", 0.42, 3.4, foot, C.reedDry, { CanCollide = true })
		post(f, "PostCap", 0.5, 0.14, foot + Vector3.new(0, 3.4, 0), C.reedDry:Lerp(C.cream, 0.3), { CanCollide = false })
		table.insert(tops, foot)
	end
	for i = 1, #tops - 1 do
		for _, hgt in { 1.4, 2.8 } do
			rod(f, "Rail", 0.26, tops[i] + Vector3.new(0, hgt, 0), tops[i + 1] + Vector3.new(0, hgt, 0), C.reed:Lerp(C.reedDry, 0.5), { CanCollide = false })
		end
		post(f, "Tie", 0.5, 0.22, tops[i] + Vector3.new(0, 2.7, 0), C.ink, { CanCollide = false, CastShadow = false })
	end
	return f
end

---------------------------------------------------------------------------------------------------
-- the pockets

local function shrineApproach(root, island, foot, report)
	local m = model(root, "ShrineApproach")
	-- the shrine path: spec points (34,-22) -> (56,-40) -> (78,-58) at scale 2.5 about (1480, 185, 1000)
	local A, B, Cc = Vector3.new(1565, 0, 945), Vector3.new(1620, 0, 900), Vector3.new(1675, 0, 855)
	local lanterns = {}
	local pl = island:FindFirstChild("PathLanterns")
	if pl then
		for _, l in pl:GetChildren() do
			if l:IsA("Model") then
				table.insert(lanterns, l:GetPivot().Position)
			end
		end
	end
	local total = (B - A).Magnitude + (Cc - B).Magnitude
	local function at(d)
		local l1 = (B - A).Magnitude
		if d <= l1 then
			return A + (B - A).Unit * d, (B - A).Unit
		end
		return B + (Cc - B).Unit * (d - l1), (Cc - B).Unit
	end
	-- the path's half width there: walk out sideways until the ground stops being path stone
	local function halfWidth(p, across)
		for w = 4, 20, 0.5 do
			local q = p + across * w
			local h = workspace:Raycast(Vector3.new(q.X, 700, q.Z), Vector3.new(0, -1000, 0), terrainOnly)
			if h and h.Material ~= Enum.Material.Cobblestone then
				return w
			end
		end
		return 10
	end
	local n = 0
	local d = 16
	while d < total - 34 do
		local p, dir = at(d)
		local across = Vector3.new(-dir.Z, 0, dir.X)
		local half = halfWidth(p, across) + 1.6
		local ok = true
		for _, s in { -1, 1 } do
			local q = p + across * half * s
			for _, lp in lanterns do
				if ((lp - q) * Vector3.new(1, 0, 1)).Magnitude < 4.2 then
					ok = false
				end
			end
			if not foot:clear(q.X, q.Z, 1.3) then
				ok = false
			end
		end
		local tunnel = d > total - 82 -- the last stretch before the shrine: a tunnel of close-set gates
		if ok then
			local _, feet = torii(m, p, across, half, if tunnel then 11 else 13)
			n += 1
			for _, f in feet do
				foot:add(f.X, f.Z, 1.6)
				-- hydrangea bushes and an offering stone outside each pillar
				local out = (Vector3.new(f.X, 0, f.Z) - Vector3.new(p.X, 0, p.Z)).Unit
				local bx = f + out * 3.0 - dir * 1.2
				if foot:clear(bx.X, bx.Z, 1.6, false, true) then
					bush(m, bx.X, bx.Z, 1.3, "leaf", if n % 2 == 0 then "lilac" else "sky")
					foot:add(bx.X, bx.Z, 1.6)
				end
				local sx = f + out * 2.6 + dir * 1.6
				if foot:clear(sx.X, sx.Z, 0.8) then
					local sy = seat(sx.X, sx.Z, 0.6) - 0.3
					part(m, "OfferingStone", Vector3.new(1.3, 0.9, 1.1), CFrame.new(sx.X, sy + 0.45, sx.Z) * CFrame.Angles(0, RNG:NextNumber(0, 3), 0), C.stone, { Material = Enum.Material.Slate })
					ball(m, "Offering", 0.5, Vector3.new(sx.X, sy + 1.1, sx.Z), C.glow, { Material = Enum.Material.Neon })
					foot:add(sx.X, sx.Z, 0.8)
				end
			end
			d += if tunnel then 4.8 elseif d + 19 > total - 82 then math.max(6, total - 82 - d + 1) else 19
		else
			d += if tunnel then 1.5 else 3
		end
	end
	report.torii = n
	return m
end

local function teaGarden(root, island, foot, report)
	local m = model(root, "TeaGarden")
	local cx, cz = 1300, 1062
	-- plinth and pavilion
	local py = seat(cx, cz, 7.5) - 0.3
	local base = CFrame.new(cx, py, cz) * CFrame.Angles(0, math.rad(-15), 0)
	local plinth = part(m, "Plinth", Vector3.new(1.4, 15, 15), base * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)), C.stoneDark, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Slate })
	part(m, "PlinthTop", Vector3.new(0.3, 13.6, 13.6), base * CFrame.new(0, 1.55, 0) * CFrame.Angles(0, 0, math.rad(90)), C.stoneLight, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Slate })
	local floorY = 1.7
	-- a stone entry step where the stepping stones arrive, halving the climb onto the plinth
	do
		local e = (base * CFrame.new(0, 0, -8.3)).Position
		local g = gy(e.X, e.Z)
		local topY = py + 1.7
		if topY - g > 0.7 then
			local stepTop = (g + topY) / 2
			local h = stepTop - (g - 0.6)
			part(m, "EntryStep", Vector3.new(4.4, h, 1.8), base * CFrame.new(0, 0, -8.3) + Vector3.new(0, stepTop - h / 2 - py, 0), C.stone, { Material = Enum.Material.Slate })
		end
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local f = (base * CFrame.new(sx * 4.6, floorY, sz * 4.6)).Position
			post(m, "PostFoot", 1.2, 0.5, f, C.stone, { Material = Enum.Material.Slate })
			post(m, "Post", 0.8, 6.4, f + Vector3.new(0, 0.5, 0), C.vermilion)
			part(m, "Bracket", Vector3.new(1.6, 0.5, 0.5), base * CFrame.new(sx * 4.6, floorY + 6.6, sz * 4.6) * CFrame.Angles(0, math.rad(45 * sx * sz), 0), C.gold, { CanCollide = false })
		end
	end
	-- ring beam, then the jade hip roof: a shallow skirt flaring out over a steep cap (the concave anime curve),
	-- gold ridges on the four hips, upturned gold tips at the corners, a ridge cap and a glowing finial
	local eaveY, kneeY, apexY = floorY + 7.55, floorY + 8.75, floorY + 12.4
	local eaveH, kneeH = 7.6, 5.0
	for i = 0, 3 do
		local side = base * CFrame.Angles(0, i * math.pi / 2, 0)
		part(m, "Beam", Vector3.new(10.4, 0.7, 0.7), side * CFrame.new(0, floorY + 7.2, -4.6), C.vermilionDeep, { CanCollide = false })
	end
	local function corner(h, y, k)
		local a = k * math.pi / 2
		return (base * CFrame.Angles(0, a, 0) * CFrame.new(h, y, -h)).Position
	end
	local apex = (base * CFrame.new(0, apexY, 0)).Position
	for k = 0, 3 do
		local e0, e1 = corner(eaveH, eaveY, k), corner(eaveH, eaveY, k + 1)
		local k0, k1 = corner(kneeH, kneeY, k), corner(kneeH, kneeY, k + 1)
		-- skirt (a trapezoid: two triangles) and cap
		triangle(m, "RoofSkirt", e0, e1, k1, 0.4, C.jade)
		triangle(m, "RoofSkirt", e0, k1, k0, 0.4, C.jade)
		triangle(m, "RoofCap", k0, k1, apex, 0.4, C.jade:Lerp(C.jadeLight, 0.35))
		-- hip ridges and the eave's fascia board
		rod(m, "HipRidge", 0.35, e0, k0, C.gold, { CanCollide = false })
		rod(m, "HipRidge", 0.35, k0, apex, C.gold, { CanCollide = false })
		rod(m, "Fascia", 0.3, e0, e1, C.vermilionDeep, { CanCollide = false })
		-- the corner's upturned tip, curling out along the diagonal
		local out = ((e0 - apex) * Vector3.new(1, 0, 1)).Unit
		local tipEnd = e0 + out * 0.8 + Vector3.new(0, 0.75, 0)
		rod(m, "EaveTip", 0.32, e0, tipEnd, C.gold, { CanCollide = false })
		ball(m, "EaveBell", 0.38, e0 + out * 0.25 - Vector3.new(0, 0.45, 0), C.gold)
	end
	local ridge = apex
	post(m, "RidgeCap", 1.2, 0.6, ridge - Vector3.new(0, 0.35, 0), C.jade:Lerp(C.ink, 0.3), { CanCollide = false })
	ball(m, "Finial", 1.0, ridge + Vector3.new(0, 0.6, 0), C.gold, { Material = Enum.Material.Neon })
	post(m, "FinialSpire", 0.25, 1.4, ridge + Vector3.new(0, 1.0, 0), C.gold, { CanCollide = false })
	-- hanging paper lantern
	local hang = (base * CFrame.new(0, floorY + 6.9, 0)).Position
	-- hangs from the ceiling of the Blender pavilion that replaces the old roof (render-only, so FitCheck can't see it)
	rod(m, "Cord", 0.08, hang, hang - Vector3.new(0, 1.2, 0), C.ink, { CanCollide = false }):SetAttribute("OnMesh", true)
	local paper = ball(m, "PaperLantern", 1.6, hang - Vector3.new(0, 2.0, 0), C.cream, { Material = Enum.Material.Neon, Transparency = 0.1 })
	post(m, "LanternRim", 1.0, 0.18, hang - Vector3.new(0, 1.3, 0), C.vermilionDeep, { CanCollide = false })
	post(m, "LanternRim", 1.0, 0.18, hang - Vector3.new(0, 2.9, 0), C.vermilionDeep, { CanCollide = false })
	light(paper, 22, 1.3, C.glow)
	-- low table and cushions
	part(m, "TableTop", Vector3.new(3.4, 0.3, 2.2), base * CFrame.new(0, floorY + 1.15, 0), C.woodDark)
	for _, sx in { -1.4, 1.4 } do
		for _, sz in { -0.8, 0.8 } do
			part(m, "TableLeg", Vector3.new(0.3, 1.0, 0.3), base * CFrame.new(sx, floorY + 0.5, sz), C.woodDark)
		end
	end
	post(m, "Teapot", 0.7, 0.6, (base * CFrame.new(0.4, floorY + 1.3, 0)).Position, C.jadeLight, { CanCollide = false })
	post(m, "Cup", 0.35, 0.3, (base * CFrame.new(-0.7, floorY + 1.3, 0.4)).Position, C.cream, { CanCollide = false })
	for _, sz in { -2.4, 2.4 } do
		part(m, "Cushion", Vector3.new(1.8, 0.45, 1.8), base * CFrame.new(0, floorY + 0.23, sz), C.cushion, { CanCollide = false })
		ball(m, "Tassel", 0.3, (base * CFrame.new(0.9, floorY + 0.3, sz + 0.9)).Position, C.gold)
	end
	foot:add(cx, cz, 7.8)
	-- stepping stones from the main path (north, toward z ~1030) to the plinth's edge
	local from, to = Vector3.new(1296, 0, 1034), (base * CFrame.new(0, 0, -10.6)).Position
	local steps = 0
	local len = ((to - from) * Vector3.new(1, 0, 1)).Magnitude
	for s = 0, len, 3.3 do
		local q = from + ((to - from) * Vector3.new(1, 0, 1)).Unit * s
		q += Vector3.new(-(to.Z - from.Z), 0, to.X - from.X).Unit * (if steps % 2 == 0 then 0.6 else -0.6)
		if foot:clear(q.X, q.Z, 1.4, true) then
			steppingStone(m, q.X, q.Z, RNG:NextNumber(2.4, 3.0))
			foot:add(q.X, q.Z, 1.4)
			steps += 1
		end
	end
	-- stone lanterns either side of the stepping stones' end, saplings, bushes, flower beds, a bench
	local fwd = (to - from) * Vector3.new(1, 0, 1)
	fwd = fwd.Unit
	local side = Vector3.new(-fwd.Z, 0, fwd.X)
	for _, s in { -1, 1 } do
		local q = to - fwd * 3 + side * 3.6 * s
		if foot:clear(q.X, q.Z, 1.4) then
			stoneLantern(m, q.X, q.Z, math.atan2(fwd.X, fwd.Z))
			foot:add(q.X, q.Z, 1.4)
		end
	end
	local saplings = 0
	for _, off in { Vector3.new(-15.5, 0, 8), Vector3.new(14.5, 0, 11) } do
		local q = Vector3.new(cx, 0, cz) + off
		if foot:clear(q.X, q.Z, 4) then
			sapling(m, q.X, q.Z, 1.15)
			foot:add(q.X, q.Z, 4)
			saplings += 1
		end
	end
	-- a bench facing the pavilion (placed first so the planting grows around it)
	local bq = Vector3.new(cx, 0, cz) + side * 12
	if foot:clear(bq.X, bq.Z, 2.6) then
		local by = seat(bq.X, bq.Z, 1.8)
		local bcf = CFrame.lookAt(Vector3.new(bq.X, by, bq.Z), Vector3.new(cx, by, cz))
		part(m, "BenchSeat", Vector3.new(4.4, 0.35, 1.4), bcf * CFrame.new(0, 1.5, 0), C.wood)
		part(m, "BenchBack", Vector3.new(4.4, 1.1, 0.25), bcf * CFrame.new(0, 2.4, 0.75) * CFrame.Angles(math.rad(-10), 0, 0), C.wood)
		for _, sx in { -1.8, 1.8 } do
			part(m, "BenchLeg", Vector3.new(0.35, 1.5, 1.2), bcf * CFrame.new(sx, 0.75, 0), C.woodDark)
		end
		foot:add(bq.X, bq.Z, 2.6)
	end
	local toPath = (Vector3.new(1296, 0, 1034) - Vector3.new(cx, 0, cz)).Unit
	local function openWay(a)
		return Vector3.new(math.cos(a), 0, math.sin(a)):Dot(toPath) > 0.8
	end
	-- a big old blossom tree behind the pavilion
	local bigTree = 0
	for _, off in { Vector3.new(4, 0, 17), Vector3.new(-6, 0, 18), Vector3.new(14, 0, 14) } do
		local q = Vector3.new(cx, 0, cz) + off
		if bigTree == 0 and foot:clear(q.X, q.Z, 6) then
			sapling(m, q.X, q.Z, 2.3)
			foot:add(q.X, q.Z, 6)
			bigTree = 1
		end
	end
	-- a hedge ring round the plinth, open toward the path
	local bushes, beds = 0, 0
	for i = 0, 15 do
		local a = i / 16 * math.pi * 2
		if not openWay(a) then
			local r = RNG:NextNumber(9.3, 10.1)
			local q = Vector3.new(cx + math.cos(a) * r, 0, cz + math.sin(a) * r)
			local rr = RNG:NextNumber(1.1, 1.5)
			if foot:clear(q.X, q.Z, rr, false, true) then
				bush(m, q.X, q.Z, rr, if i % 5 == 2 then "pink" else "leaf", if i % 3 == 0 then (if i % 2 == 0 then "lilac" else "sky") else nil)
				foot:add(q.X, q.Z, rr)
				bushes += 1
			end
		end
	end
	-- the wider garden: bushes and flower beds
	for i = 1, 64 do
		local a = i / 64 * math.pi * 2 + RNG:NextNumber(-0.05, 0.05)
		local r = RNG:NextNumber(12.5, 24)
		local q = Vector3.new(cx + math.cos(a) * r, 0, cz + math.sin(a) * r)
		if not openWay(a) and not onPath(q.X, q.Z) then
			if i % 3 == 0 then
				if foot:clear(q.X, q.Z, 1.6, false, true) then
					flowers(m, q.X, q.Z, if i % 2 == 0 then { C.pink, C.blush, C.pinkDeep } else { C.lilac, C.sky, C.cream })
					foot:add(q.X, q.Z, 1.6)
					beds += 1
				end
			else
				local rr = RNG:NextNumber(1.1, 2.0)
				if foot:clear(q.X, q.Z, rr + 0.3, false, true) then
					bush(m, q.X, q.Z, rr, if i % 4 == 1 then "pink" else "leaf", if i % 2 == 0 then "pink" else nil)
					foot:add(q.X, q.Z, rr + 0.3)
					bushes += 1
				end
			end
		end
	end
	-- a bamboo fence on the far side, bamboo clumps behind it
	local back = -toPath
	local fenceBits, clumps = 0, 0
	for k = -3, 2 do
		local a0 = math.atan2(back.Z, back.X) + k * 0.26
		local a1 = a0 + 0.26
		local p0 = Vector3.new(cx + math.cos(a0) * 27, 0, cz + math.sin(a0) * 27)
		local p1 = Vector3.new(cx + math.cos(a1) * 27, 0, cz + math.sin(a1) * 27)
		local mid = (p0 + p1) / 2
		if foot:clear(mid.X, mid.Z, 3.6) then
			fence(m, p0, p1)
			foot:add(mid.X, mid.Z, 3.6)
			fenceBits += 1
		end
		local bc = Vector3.new(cx + math.cos(a0 + 0.13) * 31.5, 0, cz + math.sin(a0 + 0.13) * 31.5)
		if foot:clear(bc.X, bc.Z, 2.2) then
			bamboo(m, bc.X, bc.Z, 5, 17)
			foot:add(bc.X, bc.Z, 2.2)
			clumps += 1
		end
	end
	report.teaGarden = { steps = steps, saplings = saplings + bigTree, bushes = bushes, beds = beds, fence = fenceBits, bamboo = clumps }
	return m
end

local function lakeDock(root, island, foot, report)
	local m = model(root, "LakeDock")
	local lake = Vector3.new(1654, 0, 1209)
	local pathEnd = Vector3.new(1605, 0, 1150)
	-- the island's own koi dock (Wonders.KoiDock) already reaches into the lake: lead the walk to its land end
	local koi = island:FindFirstChild("Wonders") and island.Wonders:FindFirstChild("KoiDock")
	local dockCf, dockSize
	if koi then
		dockCf, dockSize = koi:GetBoundingBox()
	end
	local landEnd = Vector3.new(1655, 0, 1172)
	local along = Vector3.new(0, 0, 1)
	if dockCf then
		-- the dock's long axis and its end nearest the path
		local axis = if dockSize.X > dockSize.Z then dockCf.RightVector else dockCf.LookVector
		axis = (axis * Vector3.new(1, 0, 1)).Unit
		local half = math.max(dockSize.X, dockSize.Z) / 2
		local c = dockCf.Position * Vector3.new(1, 0, 1)
		local e1, e2 = c + axis * half, c - axis * half
		landEnd = if (e1 - pathEnd).Magnitude < (e2 - pathEnd).Magnitude then e1 else e2
		along = (c - landEnd).Unit
	end
	local stop = landEnd - along * 2.5
	local dir = ((stop - pathEnd) * Vector3.new(1, 0, 1)).Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local waterY = surface(lake.X, lake.Z)
	-- stepping-stone trail from the path end to the koi dock, swinging gently
	local trail = 0
	local len = ((stop - pathEnd) * Vector3.new(1, 0, 1)).Magnitude
	for s = 2, len, 3.2 do
		local q = pathEnd + dir * s + side * (math.sin(s / 9) * 2.2 * math.min(1, (len - s) / 8) + (if trail % 2 == 0 then 0.5 else -0.5))
		local _, wet = surface(q.X, q.Z)
		if not wet and foot:clear(q.X, q.Z, 1.4, true) then
			steppingStone(m, q.X, q.Z, RNG:NextNumber(2.4, 3.1))
			foot:add(q.X, q.Z, 1.4)
			trail += 1
		end
	end
	if dockCf then
		local c = dockCf.Position * Vector3.new(1, 0, 1)
		local half = math.max(dockSize.X, dockSize.Z) / 2
		for k = -1, 1 do
			foot:add(c.X + along.X * half * k * 0.7, c.Z + along.Z * half * k * 0.7, math.min(dockSize.X, dockSize.Z) / 2 + 1)
		end
	end
	-- a moored skiff floating beside the koi dock (Floats: it rides on the water)
	local skiff = 0
	if dockCf then
		local across = Vector3.new(-along.Z, 0, along.X)
		local c = dockCf.Position * Vector3.new(1, 0, 1)
		local w = math.min(dockSize.X, dockSize.Z) / 2
		local tries = {}
		for _, off in { 5, 7, 3, 9 } do
			for _, sgn in { -1, 1 } do
				table.insert(tries, { off, sgn })
			end
		end
		for _, t in tries do
			local off, sgn = t[1], t[2]
			local at = c + along * off + across * sgn * (w + 2.4)
			local _, wet = surface(at.X, at.Z)
			local _, wetA = surface(at.X + along.X * 3.2, at.Z + along.Z * 3.2)
			local _, wetB = surface(at.X - along.X * 3.2, at.Z - along.Z * 3.2)
			if skiff == 0 and wet and wetA and wetB then
				local bcf = CFrame.lookAt(Vector3.new(at.X, waterY + 0.2, at.Z), Vector3.new(at.X, waterY + 0.2, at.Z) + along) * CFrame.Angles(0, math.rad(4 * sgn), 0)
				local boat = model(m, "Skiff")
				boat:SetAttribute("Floats", true)
				part(boat, "Hull", Vector3.new(2.6, 0.7, 5.2), bcf, C.wood)
				for _, e in { -1, 1 } do
					local l = (bcf * CFrame.new(-1.3, 0, e * 2.6)).Position
					local r = (bcf * CFrame.new(1.3, 0, e * 2.6)).Position
					local tip = (bcf * CFrame.new(0, 0.25, e * 4.3)).Position
					triangle(boat, "Bow", l, r, tip, 0.7, C.wood)
					rod(boat, "Gunwale", 0.28, l + Vector3.new(0, 0.45, 0), tip + Vector3.new(0, 0.5, 0), C.woodDark)
					rod(boat, "Gunwale", 0.28, r + Vector3.new(0, 0.45, 0), tip + Vector3.new(0, 0.5, 0), C.woodDark)
				end
				for _, sx in { -1, 1 } do
					part(boat, "Gunwale", Vector3.new(0.28, 0.28, 5.3), bcf * CFrame.new(sx * 1.3, 0.45, 0), C.woodDark)
				end
				part(boat, "Thwart", Vector3.new(2.5, 0.22, 0.8), bcf * CFrame.new(0, 0.42, 0.6), C.woodDark)
				rod(boat, "Oar", 0.18, (bcf * CFrame.new(-1.0, 0.62, -1.9)).Position, (bcf * CFrame.new(1.1, 0.62, 1.4)).Position, C.wood)
				part(boat, "OarBlade", Vector3.new(0.5, 0.1, 1.1), CFrame.lookAt((bcf * CFrame.new(1.25, 0.62, 1.75)).Position, (bcf * CFrame.new(1.6, 0.62, 2.3)).Position), C.wood)
				local lamp = ball(boat, "BowLantern", 0.7, (bcf * CFrame.new(0, 1.1, 3.9)).Position, C.glow, { Material = Enum.Material.Neon })
				light(lamp, 10, 0.8, C.glow)
				post(boat, "LanternStick", 0.12, 0.6, (bcf * CFrame.new(0, 0.4, 3.9)).Position, C.woodDark)
				local tie = c + along * off + across * sgn * w
				rod(boat, "MooringLine", 0.1, (bcf * CFrame.new(-sgn * 1.2, 0.6, 0)).Position, Vector3.new(tie.X, waterY + 1.4, tie.Z), C.cream)
				for _, pp in boat:GetDescendants() do
					if pp:IsA("BasePart") then
						pp.CanCollide = false
					end
				end
				foot:add(at.X, at.Z, 3)
				skiff = 1
			end
		end
	end
	-- reeds and cattails along the bank (land side of the waterline), clear of the dock and the trail
	local reeds = 0
	for i = 1, 60 do
		local a = i / 60 * math.pi * 2 + RNG:NextNumber(-0.04, 0.04)
		local probe = nil
		for r = 16, 40, 0.75 do
			local q = lake + Vector3.new(math.cos(a), 0, math.sin(a)) * r
			local _, wet = surface(q.X, q.Z)
			if not wet then
				probe = lake + Vector3.new(math.cos(a), 0, math.sin(a)) * (r + RNG:NextNumber(0.4, 1.8))
				break
			end
		end
		if probe and i % 2 == 1 and not onPath(probe.X, probe.Z) and foot:clear(probe.X, probe.Z, 1.2, false, true) then
			local q = probe
			local clump = model(m, "Reeds")
			local bed = gy(q.X, q.Z)
			for k = 1, 7 do
				local o = Vector3.new(RNG:NextNumber(-0.9, 0.9), 0, RNG:NextNumber(-0.9, 0.9))
				local h = RNG:NextNumber(3.0, 5.2)
				local tilt = CFrame.Angles(RNG:NextNumber(-0.15, 0.15), RNG:NextNumber(0, 3), RNG:NextNumber(-0.15, 0.15))
				local base = CFrame.new(q + o + Vector3.new(0, gy(q.X + o.X, q.Z + o.Z) - 0.3, 0)) * tilt
				part(clump, "Reed", Vector3.new(0.18, h, 0.18), base * CFrame.new(0, h / 2, 0), if k % 3 == 0 then C.reedDry else C.reed, { CanCollide = false, CastShadow = false })
				if k % 3 == 1 then
					local head = base * CFrame.new(0, h + 0.5, 0)
					part(clump, "Cattail", Vector3.new(1.1, 0.36, 0.36), head * CFrame.Angles(0, 0, math.rad(90)), C.cattail, { Shape = Enum.PartType.Cylinder, CanCollide = false })
				end
			end
			foot:add(q.X, q.Z, 1.2)
			reeds += 1
		end
	end
	-- a pair of stone lanterns where the trail leaves the lake path
	for _, s in { -1, 1 } do
		local q = pathEnd + dir * 1 + side * 4.5 * s
		if foot:clear(q.X, q.Z, 1.4) then
			stoneLantern(m, q.X, q.Z, math.atan2(dir.X, dir.Z))
			foot:add(q.X, q.Z, 1.4)
		end
	end
	report.lakeDock = { trail = trail, reeds = reeds, skiff = skiff, waterY = waterY, landEnd = landEnd }
	return m
end

---------------------------------------------------------------------------------------------------
-- roadside pieces for the quieter stretches

-- the island's paths (MoonveilSpec.paths, spec units x2.5 about the centre)
local CENTRE = Vector3.new(1480, 185, 1000)
local PATHS = {
	{ { -112, 10 }, { -84, 8 }, { -56, 12 }, { -26, 8 }, { -6, 2 }, { 10, -4 }, { 34, -22 }, { 56, -40 }, { 78, -58 } },
	{ { -56, 12 }, { -62, 40 }, { -70, 62 } },
	{ { 10, -4 }, { 30, 22 }, { 44, 46 }, { 50, 60 } },
	{ { 34, -22 }, { 70, 0 }, { 104, 22 } },
	{ { -26, 8 }, { -24, -30 }, { -16, -56 }, { -14, -72 } },
	{ { -14, -72 }, { -18, -92 }, { -28, -106 } },
}
local function W(x: number, z: number): Vector3
	return Vector3.new(CENTRE.X + x * 2.5, 0, CENTRE.Z + z * 2.5)
end
local function pathDistance(x: number, z: number): number
	local best = math.huge
	local q = Vector3.new(x, 0, z)
	for _, pl in PATHS do
		for i = 1, #pl - 1 do
			local a, b = W(pl[i][1], pl[i][2]), W(pl[i + 1][1], pl[i + 1][2])
			local ab = b - a
			local t = math.clamp((q - a):Dot(ab) / ab:Dot(ab), 0, 1)
			best = math.min(best, (q - (a + ab * t)).Magnitude)
		end
	end
	return best
end

-- a wildflower clump: a few stems with round heads (lighter than flowers(), for big fields)
local function wildflowers(m, x, z, colors)
	local f = model(m, "Wildflowers")
	for i = 1, 5 do
		local a = RNG:NextNumber(0, math.pi * 2)
		local r = RNG:NextNumber(0, 1.1)
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		local h = RNG:NextNumber(0.8, 1.5)
		local foot = Vector3.new(px, gy(px, pz) - 0.2, pz)
		post(f, "Stem", 0.1, h, foot, C.leaf, { CanCollide = false, CastShadow = false })
		ball(f, "Head", RNG:NextNumber(0.45, 0.65), foot + Vector3.new(0, h + 0.12, 0), colors[(i % #colors) + 1], { CastShadow = false })
	end
	return f
end

-- a bloom carpet: a low drift of round flower mounds hugging the ground, a few lighter ones on top
local function carpet(m, x, z, col)
	local f = model(m, "Carpet")
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2 + RNG:NextNumber(-0.4, 0.4)
		local r = if i == 1 then 0 else RNG:NextNumber(0.8, 1.5)
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		local d = RNG:NextNumber(1.3, 1.9)
		local tint = if i % 2 == 0 then col:Lerp(C.cream, 0.3) else col
		local my = gy(px, pz) - d * 0.22
		ball(f, "Mound", d, Vector3.new(px, my, pz), tint, { CastShadow = false })
		if i <= 3 then
			-- a bright bud sitting in the mound's top, so the drift reads as flowers, not pebbles
			ball(f, "Bud", 0.42, Vector3.new(px + RNG:NextNumber(-0.2, 0.2), my + d * 0.42, pz + RNG:NextNumber(-0.2, 0.2)), if i == 2 then C.gold else C.cream, { CastShadow = false })
		end
	end
	return f
end

-- a spider lily clump (pastel coral): stems, each crowned with thin rays curving up and out
local CORAL = Color3.fromRGB(255, 132, 140)
local function lilies(m, x, z)
	local f = model(m, "Lilies")
	for i = 1, 3 do
		local a = RNG:NextNumber(0, math.pi * 2)
		local r = RNG:NextNumber(0, 0.8)
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		local h = RNG:NextNumber(0.9, 1.3)
		local foot = Vector3.new(px, gy(px, pz) - 0.2, pz)
		post(f, "Stem", 0.14, h, foot, C.leaf, { CanCollide = false, CastShadow = false })
		for k = 1, 2 do
			local la = a + k * math.pi
			local out = Vector3.new(math.cos(la), 0, math.sin(la))
			local wide = Vector3.new(-out.Z, 0, out.X) * 0.2
			triangle(f, "Leaf", foot + wide, foot - wide, foot + out * 0.9 + Vector3.new(0, 0.8, 0), 0.08, C.leafLight, { CastShadow = false })
		end
		local top = foot + Vector3.new(0, h, 0)
		for k = 1, 6 do
			local ra = k / 6 * math.pi * 2 + a
			local tip = top + Vector3.new(math.cos(ra) * 0.6, 0.5, math.sin(ra) * 0.6)
			rod(f, "Ray", 0.13, top, tip, if k % 2 == 0 then CORAL else CORAL:Lerp(C.blush, 0.35), { CanCollide = false, CastShadow = false })
		end
		ball(f, "Heart", 0.22, top + Vector3.new(0, 0.05, 0), C.gold, { Material = Enum.Material.Neon, CastShadow = false })
	end
	return f
end

-- a little stone fox (kitsune) statue on a plinth, with a red bib; `cf` stands on the ground, facing its look
local function foxStatue(m, cf: CFrame)
	local f = model(m, "FoxStatue")
	local stone = C.stoneLight
	part(f, "Plinth", Vector3.new(1.2, 0.8, 1.2), cf * CFrame.new(0, 0.4, 0), C.stoneDark, { Material = Enum.Material.Slate, CanCollide = true })
	ball(f, "Body", 1.0, (cf * CFrame.new(0, 1.2, 0.12)).Position, stone, { Material = Enum.Material.Slate })
	ball(f, "Chest", 0.78, (cf * CFrame.new(0, 1.55, -0.18)).Position, stone, { Material = Enum.Material.Slate })
	ball(f, "Head", 0.7, (cf * CFrame.new(0, 2.1, -0.3)).Position, stone, { Material = Enum.Material.Slate })
	part(f, "Snout", Vector3.new(0.3, 0.28, 0.45), cf * CFrame.new(0, 2.02, -0.66), stone, { Material = Enum.Material.Slate, CanCollide = false })
	for _, sx in { -1, 1 } do
		local b0 = (cf * CFrame.new(sx * 0.08, 2.32, -0.3)).Position
		local b1 = (cf * CFrame.new(sx * 0.36, 2.28, -0.3)).Position
		local tip = (cf * CFrame.new(sx * 0.26, 2.72, -0.34)).Position
		triangle(f, "Ear", b0, b1, tip, 0.12, stone, { Material = Enum.Material.Slate })
	end
	ball(f, "Tail", 0.6, (cf * CFrame.new(0, 1.35, 0.6)).Position, stone, { Material = Enum.Material.Slate })
	ball(f, "TailTip", 0.46, (cf * CFrame.new(0, 1.78, 0.76)).Position, C.cream, { Material = Enum.Material.Slate })
	part(f, "Bib", Vector3.new(0.72, 0.42, 0.1), cf * CFrame.new(0, 1.62, -0.56) * CFrame.Angles(math.rad(-14), 0, 0), C.vermilion, { CanCollide = false })
	return f
end

-- a roadside hokora: a tiny wooden shrine on a stone base, gabled roof, bell rope, offerings, two foxes
local function hokora(m, x, z, yaw)
	local h = model(m, "Hokora")
	local y = seat(x, z, 2.3) - 0.3
	local cf = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0)
	local slate = { Material = Enum.Material.Slate, CanCollide = true }
	part(h, "Base", Vector3.new(4.4, 1.1, 3.8), cf * CFrame.new(0, 0.55, 0.2), C.stoneDark, slate)
	part(h, "Step", Vector3.new(3.0, 0.55, 1.3), cf * CFrame.new(0, 0.28, -2.3), C.stone, slate)
	part(h, "Body", Vector3.new(2.4, 2.0, 2.0), cf * CFrame.new(0, 2.1, 0.4), C.wood)
	part(h, "Doors", Vector3.new(1.7, 1.55, 0.12), cf * CFrame.new(0, 2.05, -0.64), C.vermilion, { CanCollide = false })
	part(h, "DoorSeam", Vector3.new(0.08, 1.55, 0.14), cf * CFrame.new(0, 2.05, -0.66), C.ink, { CanCollide = false })
	part(h, "Glyph", Vector3.new(0.5, 0.5, 0.06), cf * CFrame.new(0, 2.25, -0.72), C.gold, { Material = Enum.Material.Neon, CanCollide = false, CastShadow = false })
	for _, sx in { -1, 1 } do
		post(h, "Post", 0.3, 2.0, (cf * CFrame.new(sx * 1.15, 1.1, -0.62)).Position, C.vermilion, { CanCollide = false })
	end
	-- gable roof: two pitched slabs meeting at a ridge, filled gables, upturned ridge ends
	for _, sx in { -1, 1 } do
		part(h, "Roof", Vector3.new(1.9, 0.25, 3.5), cf * CFrame.new(sx * 0.8, 3.55, 0.35) * CFrame.Angles(0, 0, math.rad(-32 * sx)), C.jade:Lerp(C.ink, 0.15), { CanCollide = false })
	end
	part(h, "Ridge", Vector3.new(0.36, 0.36, 3.8), cf * CFrame.new(0, 4.06, 0.35), C.ink, { CanCollide = false })
	for _, ez in { -1, 1 } do
		local zz = 0.4 + ez * 1.0
		triangle(h, "Gable", (cf * CFrame.new(-1.2, 3.1, zz)).Position, (cf * CFrame.new(1.2, 3.1, zz)).Position, (cf * CFrame.new(0, 3.85, zz)).Position, 0.12, C.woodDark)
	end
	for _, sx in { -1, 1 } do
		mossFoot(h, (cf * CFrame.new(sx * 2.2, 0, 1.9)).Position, 1.2)
	end
	-- bell and rope
	ball(h, "Bell", 0.5, (cf * CFrame.new(0, 2.9, -1.05)).Position, C.gold)
	rod(h, "BellRope", 0.12, (cf * CFrame.new(0, 2.7, -1.05)).Position, (cf * CFrame.new(0, 1.25, -1.15)).Position, C.vermilion, { CanCollide = false })
	-- offerings on the step: a glowing dish and two little bottles
	post(h, "Dish", 0.7, 0.12, (cf * CFrame.new(0, 1.1, -1.25)).Position, C.cream, { CanCollide = false })
	ball(h, "Offering", 0.36, (cf * CFrame.new(0, 1.33, -1.25)).Position, C.glow, { Material = Enum.Material.Neon })
	for _, sx in { -0.75, 0.75 } do
		post(h, "Bottle", 0.28, 0.5, (cf * CFrame.new(sx, 1.1, -1.3)).Position, C.cream, { CanCollide = false })
	end
	-- the two foxes either side of the step, turned a little toward the walker
	for _, sx in { -1, 1 } do
		local fx = cf * CFrame.new(sx * 2.9, 0, -1.9) * CFrame.Angles(0, math.rad(-18 * sx), 0)
		local p = fx.Position
		foxStatue(h, CFrame.new(p.X, seat(p.X, p.Z, 0.6) - 0.15, p.Z) * (fx - fx.Position))
	end
	return h
end

-- a wooden signpost with two pointed boards
local function signpost(m, x, z, yawA, yawB)
	local s = model(m, "Signpost")
	local y = gy(x, z) - 0.6
	post(s, "Post", 0.5, 5.2, Vector3.new(x, y, z), C.woodDark, { CanCollide = true })
	post(s, "Cap", 0.65, 0.25, Vector3.new(x, y + 5.2, z), C.wood, { CanCollide = false })
	mossFoot(s, Vector3.new(x, y, z), 0.9)
	for k, yaw in { yawA, yawB } do
		local hy = y + 4.3 - k * 0.95
		local cf = CFrame.new(x, hy, z) * CFrame.Angles(0, yaw, 0)
		part(s, "Board", Vector3.new(2.4, 0.7, 0.16), cf * CFrame.new(1.35, 0, 0), C.wood, { CanCollide = false })
		triangle(s, "BoardTip", (cf * CFrame.new(2.55, 0.35, 0)).Position, (cf * CFrame.new(2.55, -0.35, 0)).Position, (cf * CFrame.new(3.05, 0, 0)).Position, 0.16, C.wood)
		part(s, "Stripe", Vector3.new(1.6, 0.14, 0.18), cf * CFrame.new(1.3, 0, 0), C.cream, { CanCollide = false })
	end
	return s
end

-- the fox shrine beside the path to the mesa foot, ringed with spider lilies
local function foxShrine(root, island, foot, report)
	local m = model(root, "FoxShrine")
	local a, b = W(-24, -30), W(-16, -56)
	local placed = nil
	for _, t in { 0.35, 0.5, 0.2, 0.65 } do
		local c = a:Lerp(b, t)
		local dir = (b - a).Unit
		local across = Vector3.new(-dir.Z, 0, dir.X)
		for _, sgn in { 1, -1 } do
			local q = c + across * sgn * 11
			local spread = 0
			local lo, hi = math.huge, -math.huge
			for i = 0, 7 do
				local ang = i * math.pi / 4
				local g = gy(q.X + math.cos(ang) * 3, q.Z + math.sin(ang) * 3)
				lo, hi = math.min(lo, g), math.max(hi, g)
			end
			spread = hi - lo
			if not placed and spread < 1.6 and not onPath(q.X, q.Z) and foot:clear(q.X, q.Z, 4.5) then
				placed = { q = q, face = -across * sgn }
			end
		end
	end
	if not placed then
		report.foxShrine = "no site"
		return m
	end
	local q, face = placed.q, placed.face
	hokora(m, q.X, q.Z, math.atan2(-face.X, -face.Z))
	foot:add(q.X, q.Z, 4.5)
	local lil = 0
	for i = 1, 14 do
		local ang = i / 14 * math.pi * 2
		local r = RNG:NextNumber(5.5, 8.5)
		local p = q + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
		-- keep the front (toward the path) open
		if Vector3.new(math.cos(ang), 0, math.sin(ang)):Dot(face) < 0.6 and not onPath(p.X, p.Z) and foot:clear(p.X, p.Z, 1.0, false, true) then
			lilies(m, p.X, p.Z)
			foot:add(p.X, p.Z, 1.0)
			lil += 1
		end
	end
	for _, off in { -1, 1 } do
		local side = Vector3.new(-face.Z, 0, face.X)
		local p = q - face * 3.5 + side * off * 6.5
		if foot:clear(p.X, p.Z, 1.8, false, true) then
			bush(m, p.X, p.Z, 1.5, "pink", "blush")
			foot:add(p.X, p.Z, 1.8)
		end
	end
	report.foxShrine = { at = q, lilies = lil }
	return m
end

-- a wildflower field along the dirt path to the wolf meadow, with a signpost where it leaves the shrine path
local function flowerField(root, island, foot, report)
	local m = model(root, "FlowerField")
	local pts = { W(34, -22), W(70, 0), W(104, 22) }
	local palettes = {
		{ C.pink, C.blush, C.cream },
		{ C.lilac, C.sky, C.cream },
		{ C.gold, C.cream, C.blush },
	}
	local n, nb, nc = 0, 0, 0
	local drift = {
		Color3.fromRGB(255, 160, 200), -- sakura pink
		Color3.fromRGB(176, 146, 255), -- lavender
		Color3.fromRGB(255, 206, 84), -- buttercup
		Color3.fromRGB(128, 192, 255), -- forget-me-not
	}
	local run = 0
	for seg = 1, 2 do
		local a, b = pts[seg], pts[seg + 1]
		local dir = (b - a).Unit
		local across = Vector3.new(-dir.Z, 0, dir.X)
		local len = (b - a).Magnitude
		for d = 8, len - 4, 3.6 do
			run += 3.6
			local band = drift[math.floor(run / 30) % #drift + 1]
			for _, sgn in { -1, 1 } do
				for off = 4.2, 17, 3.6 do
					-- thicker near the path, thinning out into the meadow
					if RNG:NextNumber() < 1.15 - off / 20 then
						local q = a + dir * (d + RNG:NextNumber(-1.2, 1.2)) + across * sgn * (off + RNG:NextNumber(-1, 1))
						if not onPath(q.X, q.Z) then
							local _, wet = surface(q.X, q.Z)
							local roll = RNG:NextNumber()
							if wet then
								-- nothing on the water
							elseif roll < 0.07 then
								local rr = RNG:NextNumber(1.1, 1.6)
								if foot:clear(q.X, q.Z, rr * 1.4, false, true) then
									bush(m, q.X, q.Z, rr, if RNG:NextNumber() < 0.5 then "pink" else "leaf", "blush")
									foot:add(q.X, q.Z, rr * 1.4)
									nb += 1
								end
							elseif roll < 0.3 then
								if foot:clear(q.X, q.Z, 1.1, false, true) then
									wildflowers(m, q.X, q.Z, { band, band:Lerp(C.cream, 0.4), C.cream })
									foot:add(q.X, q.Z, 1.1)
									n += 1
								end
							elseif foot:clear(q.X, q.Z, 1.7, false, true) then
								carpet(m, q.X, q.Z, band)
								foot:add(q.X, q.Z, 1.7)
								nc += 1
							end
						end
					end
				end
			end
		end
	end
	-- the signpost at the fork
	local fork = pts[1]
	local toWolf = (pts[2] - pts[1]).Unit
	local toShrine = (W(56, -40) - pts[1]).Unit
	local sp = fork + Vector3.new(-toWolf.Z, 0, toWolf.X) * -6
	if foot:clear(sp.X, sp.Z, 1.2) and not onPath(sp.X, sp.Z) then
		signpost(m, sp.X, sp.Z, math.atan2(toWolf.Z, toWolf.X) * -1, math.atan2(toShrine.Z, toShrine.X) * -1)
		foot:add(sp.X, sp.Z, 1.2)
	end
	report.flowerField = { clumps = n, bushes = nb, carpets = nc }
	return m
end

-- a small mossy rock pile with ferns and glowing mushrooms
local function rockNook(m, x, z)
	local r = model(m, "RockNook")
	for i = 1, 3 do
		local a = i / 3 * math.pi * 2 + RNG:NextNumber(-0.5, 0.5)
		local d = RNG:NextNumber(1.2, 2.6) * (if i == 1 then 1.3 else 1)
		local px, pz = x + math.cos(a) * (if i == 1 then 0 else 1.6), z + math.sin(a) * (if i == 1 then 0 else 1.6)
		local y = gy(px, pz)
		ball(r, "Rock", d, Vector3.new(px, y + d * 0.18, pz), C.stone:Lerp(C.stoneDark, RNG:NextNumber(0, 0.6)), { Material = Enum.Material.Slate })
		ball(r, "Moss", d * 0.72, Vector3.new(px, y + d * 0.42, pz), C.moss, { Material = Enum.Material.Grass })
	end
	for i = 1, 4 do
		local a = RNG:NextNumber(0, math.pi * 2)
		local px, pz = x + math.cos(a) * 2.6, z + math.sin(a) * 2.6
		local foot = Vector3.new(px, gy(px, pz) - 0.1, pz)
		for k = 1, 3 do
			local fa = a + (k - 2) * 0.6
			local out = Vector3.new(math.cos(fa), 0, math.sin(fa))
			local wide = Vector3.new(-out.Z, 0, out.X) * 0.25
			triangle(r, "Fern", foot + wide, foot - wide, foot + out * 1.4 + Vector3.new(0, 1.1, 0), 0.08, C.leafLight, { CastShadow = false })
		end
	end
	for i = 1, 3 do
		local a = RNG:NextNumber(0, math.pi * 2)
		local px, pz = x + math.cos(a) * 2.2, z + math.sin(a) * 2.2
		local foot = Vector3.new(px, gy(px, pz) - 0.1, pz)
		local h = RNG:NextNumber(0.4, 0.8)
		post(r, "MushStem", 0.18, h, foot, C.cream, { CanCollide = false, CastShadow = false })
		ball(r, "MushCap", 0.5, foot + Vector3.new(0, h, 0), if i % 2 == 0 then C.lilac else C.sky, { Material = Enum.Material.Neon, Transparency = 0.1, CastShadow = false })
	end
	return r
end

-- vignettes: small dressed corners scattered over the empty grass near the paths
local function vignettes(root, island, foot, report)
	local m = model(root, "Vignettes")
	-- how full each 36-stud cell already is
	local CELL = 36
	local fill = {}
	local function key(x, z)
		return math.floor(x / CELL) .. ":" .. math.floor(z / CELL)
	end
	for _, d in island:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.99 then
			local k = key(d.Position.X, d.Position.Z)
			fill[k] = (fill[k] or 0) + 1
		end
	end
	local cands = {}
	for gx = CENTRE.X - 460, CENTRE.X + 460, CELL do
		for gz = CENTRE.Z - 460, CENTRE.Z + 460, CELL do
			local x, z = gx + CELL / 2 + RNG:NextNumber(-8, 8), gz + CELL / 2 + RNG:NextNumber(-8, 8)
			if (fill[key(x, z)] or 0) < 6 then
				local h = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), withWater)
				if h and h.Material ~= Enum.Material.Water and h.Position.Y > CENTRE.Y - 40 and h.Normal.Y > 0.88 and not onPath(x, z) then
					local pd = pathDistance(x, z)
					if pd < 75 and pd > 7 then
						table.insert(cands, { x = x, z = z, pd = pd })
					end
				end
			end
		end
	end
	table.sort(cands, function(a, b)
		return a.pd < b.pd
	end)
	local made, kinds = 0, { bloom = 0, rocks = 0, grove = 0 }
	for _, c in cands do
		if made >= 70 then
			break
		end
		if foot:clear(c.x, c.z, 6, false, true) then
			local roll = RNG:NextNumber()
			local kind = if roll < 0.5 then "bloom" elseif roll < 0.78 then "rocks" else "grove"
			local v = model(m, "Vignette")
			local function scatterBushes(nb)
				for i = 1, nb do
					local a = i / nb * math.pi * 2 + RNG:NextNumber(-0.4, 0.4)
					local r = RNG:NextNumber(1.5, 4.5)
					local px, pz = c.x + math.cos(a) * r, c.z + math.sin(a) * r
					if not onPath(px, pz) then
						local tone = if RNG:NextNumber() < 0.4 then "pink" else "leaf"
						local bl = ({ "blush", "lilac", "sky", nil })[RNG:NextInteger(1, 4)]
						bush(v, px, pz, RNG:NextNumber(1.0, 1.7), tone, bl)
					end
				end
			end
			local function scatterFlowers(nf)
				for i = 1, nf do
					local a = RNG:NextNumber(0, math.pi * 2)
					local r = RNG:NextNumber(3.5, 6.5)
					local px, pz = c.x + math.cos(a) * r, c.z + math.sin(a) * r
					if not onPath(px, pz) then
						local pal = ({ { C.pink, C.blush, C.cream }, { C.lilac, C.sky, C.cream }, { C.gold, C.cream, C.blush } })[RNG:NextInteger(1, 3)]
						wildflowers(v, px, pz, pal)
					end
				end
			end
			if kind == "bloom" then
				scatterBushes(RNG:NextInteger(3, 5))
				scatterFlowers(RNG:NextInteger(2, 4))
			elseif kind == "rocks" then
				rockNook(v, c.x, c.z)
				scatterFlowers(2)
			else
				sapling(v, c.x, c.z, RNG:NextNumber(1.0, 1.4))
				scatterBushes(2)
				scatterFlowers(2)
			end
			foot:add(c.x, c.z, 7)
			kinds[kind] += 1
			made += 1
			if made % 8 == 0 then
				task.wait()
			end
		end
	end
	report.vignettes = { made = made, candidates = #cands, bloom = kinds.bloom, rocks = kinds.rocks, grove = kinds.grove }
	return m
end

-- the path's half width at p: walk out sideways until the ground stops being path stone
local function pathHalfWidth(p: Vector3, across: Vector3): number
	for w = 2, 20, 0.5 do
		local q = p + across * w
		local h = workspace:Raycast(Vector3.new(q.X, 700, q.Z), Vector3.new(0, -1000, 0), terrainOnly)
		if h and h.Material ~= Enum.Material.Cobblestone then
			return w
		end
	end
	return 8
end

local function islandLanterns(island)
	local out = {}
	local pl = island:FindFirstChild("PathLanterns")
	if pl then
		for _, l in pl:GetChildren() do
			if l:IsA("Model") then
				table.insert(out, l:GetPivot().Position)
			end
		end
	end
	return out
end

-- tea terraces: rounded tea hedges following the flat rings of the south-west terraces, on the side that faces
-- the arrival and the tea garden (MoonveilSpec.terraces: centre (-70, 78), radius 46, 6 steps)
local function teaTerraces(root, island, foot, report)
	local m = model(root, "TeaTerraces")
	local c = W(-70, 78)
	local R0 = 46 * 2.5
	local face = (W(-112, 10) - c).Unit
	local faceA = math.atan2(face.Z, face.X)
	local rows, segs = 0, 0
	-- ring middles: the flat part of step k is q in [k, k + 0.72] with q = 6 * (0.5 + 0.5 cos(pi d / R))
	for k = 1, 4 do
		local qm = k + 0.36
		local u = qm / 6
		local dMid = R0 / math.pi * math.acos(2 * u - 1)
		for _, dd in { -2.2, 2.2 } do
			local d = dMid + dd
			local row = model(m, "TeaRow")
			local made = 0
			local arc = math.rad(150)
			local stepA = 4.0 / d
			local prev = nil
			for a = faceA - arc / 2, faceA + arc / 2, stepA do
				-- a gently wavering line, not a compass arc
				local w0 = d + math.sin(a * 9 + k * 1.7) * 0.7 + math.sin(a * 23 + dd) * 0.25
				local w1 = d + math.sin((a + stepA) * 9 + k * 1.7) * 0.7 + math.sin((a + stepA) * 23 + dd) * 0.25
				local q = c + Vector3.new(math.cos(a) * w0, 0, math.sin(a) * w0)
				local q2 = c + Vector3.new(math.cos(a + stepA) * w1, 0, math.sin(a + stepA) * w1)
				local mid = (q + q2) / 2
				-- only on the flat ring (not on a riser), off the path, clear of what stands there
				local lo, hi = math.huge, -math.huge
				for _, o in { Vector3.new(0, 0, 0), Vector3.new(1.6, 0, 0), Vector3.new(-1.6, 0, 0), Vector3.new(0, 0, 1.6), Vector3.new(0, 0, -1.6) } do
					local g = gy(mid.X + o.X, mid.Z + o.Z)
					lo, hi = math.min(lo, g), math.max(hi, g)
				end
				if hi - lo < 0.7 and not onPath(mid.X, mid.Z) and foot:clear(mid.X, mid.Z, 1.4, false, true) then
					local y = lo - 0.45
					local a3, b3 = Vector3.new(q.X, y + 1.05, q.Z), Vector3.new(q2.X, y + 1.05, q2.Z)
					local thick = 2.1 + math.sin(a * 13 + k) * 0.25
					local tone = C.leaf:Lerp(C.leafLight, 0.2 + 0.25 * math.sin(a * 5 + dd))
					rod(row, "Hedge", thick, a3, b3, tone, { CanCollide = false })
					-- round joints so the hedge reads as one soft row
					ball(row, "HedgeJoint", thick + 0.12, a3, tone, {})
					-- a few new-leaf tips along the top
					if segs % 2 == 0 then
						ball(row, "Tips", 1.1, (a3 + b3) / 2 + Vector3.new(0, 1.0, 0), C.leafLight, { CastShadow = false })
					end
					prev = b3
					made += 1
					segs += 1
				else
					if prev then
						ball(row, "HedgeEnd", 2.3, prev, C.leaf, {})
					end
					prev = nil
				end
			end
			if prev then
				ball(row, "HedgeEnd", 2.3, prev, C.leaf, {})
			end
			if made == 0 then
				row:Destroy()
			else
				rows += 1
			end
		end
		task.wait()
	end
	-- the hedges own their rings now: reserve them so the vignettes stay off
	for k = 1, 4 do
		local u = (k + 0.36) / 6
		local dMid = R0 / math.pi * math.acos(2 * u - 1)
		for a = faceA - math.rad(75), faceA + math.rad(75), 6 / dMid do
			foot:add(c.X + math.cos(a) * dMid, c.Z + math.sin(a) * dMid, 4)
		end
	end
	report.teaTerraces = { rows = rows, segments = segs }
	return m
end

-- festival lanterns: strings of paper lanterns sagging across the lotus-lake path between pairs of posts
local function festivalLanterns(root, island, foot, report)
	local m = model(root, "FestivalLanterns")
	local pts = { W(10, -4), W(30, 22), W(44, 46), W(50, 60) }
	local lamps = islandLanterns(island)
	local crossings = 0
	local run = 0
	for seg = 1, #pts - 1 do
		local a, b = pts[seg], pts[seg + 1]
		local dir = (b - a).Unit
		local across = Vector3.new(-dir.Z, 0, dir.X)
		local len = (b - a).Magnitude
		local d = if seg == 1 then 14 else 4
		while d < len - 4 do
			local p = a + dir * d
			local hw = math.max(pathHalfWidth(p, across), pathHalfWidth(p, -across)) + 1.4
			local feet = { p + across * hw, p - across * hw }
			local ok = true
			for _, f in feet do
				for _, l in lamps do
					if ((l - f) * Vector3.new(1, 0, 1)).Magnitude < 4.5 then
						ok = false
					end
				end
				if not foot:clear(f.X, f.Z, 1.0) then
					ok = false
				end
			end
			if ok then
				local x = model(m, "LanternString")
				local tops = {}
				for _, f in feet do
					local fy = gy(f.X, f.Z) - 0.6
					-- tall enough that the lowest lantern clears a 1.7x player (~9 studs)
					post(x, "Pole", 0.5, 13.2, Vector3.new(f.X, fy, f.Z), C.woodDark, { CanCollide = true })
					post(x, "PoleCap", 0.65, 0.3, Vector3.new(f.X, fy + 13.2, f.Z), C.vermilionDeep, { CanCollide = false })
					table.insert(tops, Vector3.new(f.X, fy + 12.7, f.Z))
					mossFoot(x, Vector3.new(f.X, fy, f.Z), 0.9)
					foot:add(f.X, f.Z, 1.0)
				end
				-- the rope: a sagging curve in 8 pieces, lanterns hanging at 5 points along it
				local N = 8
				local function at(t)
					return tops[1]:Lerp(tops[2], t) - Vector3.new(0, 1.5 * 4 * t * (1 - t), 0)
				end
				for i = 0, N - 1 do
					rod(x, "Rope", 0.1, at(i / N), at((i + 1) / N), C.cream, { CanCollide = false, CastShadow = false })
				end
				for i = 1, 5 do
					local t = i / 6
					local hang = at(t)
					local col = if (i + crossings) % 3 == 0 then C.pink else C.cream
					rod(x, "Cord", 0.06, hang, hang - Vector3.new(0, 0.5, 0), C.ink, { CanCollide = false, CastShadow = false })
					local lamp = ball(x, "Lantern", 1.05, hang - Vector3.new(0, 1.0, 0), col, { Material = Enum.Material.Neon, Transparency = 0.05, CastShadow = false })
					post(x, "Rim", 0.7, 0.14, hang - Vector3.new(0, 0.57, 0), C.vermilionDeep, { CanCollide = false, CastShadow = false })
					post(x, "Rim", 0.7, 0.14, hang - Vector3.new(0, 1.57, 0), C.vermilionDeep, { CanCollide = false, CastShadow = false })
					if i == 3 then
						light(lamp, 16, 0.9, C.glow)
					end
				end
				crossings += 1
				d += 17
			else
				d += 3
			end
		end
		run += len
	end
	report.festival = { strings = crossings }
	return m
end

-- pillar crowns: the island's tall moss rock stacks get a little blossom tree and bushes on top and vines with
-- leaves trailing down their cliff edges (found from the terrain: a top standing 12+ studs over its surroundings)
local function pillarCrowns(root, island, foot, report)
	local m = model(root, "PillarCrowns")
	local tops = {}
	local S = 6
	for x = CENTRE.X - 460, CENTRE.X + 460, S do
		for z = CENTRE.Z - 460, CENTRE.Z + 460, S do
			local h = gy(x, z)
			if h > CENTRE.Y + 10 then
				local lowest = h
				for i = 0, 7 do
					local a = i * math.pi / 4
					lowest = math.min(lowest, gy(x + math.cos(a) * 16, z + math.sin(a) * 16))
				end
				if h - lowest > 12 then
					-- keep only the highest sample per stack
					local merged = false
					for _, t in tops do
						if (Vector3.new(t.x - x, 0, t.z - z)).Magnitude < 22 then
							merged = true
							if h > t.h then
								t.x, t.z, t.h = x, z, h
							end
							break
						end
					end
					if not merged then
						table.insert(tops, { x = x, z = z, h = h })
					end
				end
			end
		end
		task.wait()
	end
	local crowns, vines = 0, 0
	for _, t in tops do
		-- not the shrine hill's flat top (it has the shrine) and not a path
		local shrine = W(78, -58)
		if (Vector3.new(t.x, 0, t.z) - shrine).Magnitude > 30 and not onPath(t.x, t.z) then
			local c = model(m, "Crown")
			-- how far the flat top reaches in each direction (where the ground drops away)
			local reach = {}
			for i = 0, 7 do
				local a = i * math.pi / 4 + 0.2
				local r = 2
				while r < 30 and gy(t.x + math.cos(a) * r, t.z + math.sin(a) * r) > t.h - 3 do
					r += 1
				end
				reach[i] = r
			end
			local minR = math.huge
			for i = 0, 7 do
				minR = math.min(minR, reach[i])
			end
			if minR >= 4 and foot:clear(t.x, t.z, 3) then
				sapling(c, t.x, t.z, math.clamp(minR / 6, 0.9, 1.5))
				foot:add(t.x, t.z, 3)
				for i = 1, 3 do
					local a = i * 2.1 + RNG:NextNumber(-0.4, 0.4)
					local r = math.min(minR - 1.5, 4 + i)
					local bx, bz = t.x + math.cos(a) * r, t.z + math.sin(a) * r
					if gy(bx, bz) > t.h - 2 then
						bush(c, bx, bz, RNG:NextNumber(1.0, 1.5), if i == 2 then "pink" else "leaf", if i == 1 then "blush" else nil)
					end
				end
				-- vines over the edge, each a few rods with leaf puffs
				for i = 0, 7 do
					if i % 2 == 0 or RNG:NextNumber() < 0.4 then
						local a = i * math.pi / 4 + 0.2 + RNG:NextNumber(-0.15, 0.15)
						local out = Vector3.new(math.cos(a), 0, math.sin(a))
						local r = reach[i] - 1
						local edge = Vector3.new(t.x, 0, t.z) + out * r
						local topY = gy(edge.X, edge.Z) - 0.2
						local vine = model(c, "Vine")
						local prev = Vector3.new(edge.X, topY, edge.Z)
						local L = RNG:NextNumber(6, 12)
						local segs = 4
						for k = 1, segs do
							local nxt = Vector3.new(edge.X, topY, edge.Z) + out * (0.9 + 0.25 * k) + Vector3.new(math.sin(k * 1.3 + i) * 0.35, -L * k / segs, 0)
							rod(vine, "Strand", 0.22, prev, nxt, C.leaf:Lerp(C.moss, 0.4), { CanCollide = false, CastShadow = false })
							ball(vine, "Leaf", RNG:NextNumber(0.55, 0.85), nxt, if k % 2 == 0 then C.leafLight else C.leaf, { CastShadow = false })
							if k == segs and RNG:NextNumber() < 0.5 then
								ball(vine, "Bloom", 0.45, nxt - Vector3.new(0, 0.4, 0), C.blush, { Material = Enum.Material.Neon, Transparency = 0.15, CastShadow = false })
							end
							prev = nxt
						end
						vines += 1
					end
				end
				crowns += 1
			else
				c:Destroy()
			end
		end
	end
	report.pillarCrowns = { tops = #tops, crowns = crowns, vines = vines }
	return m
end

function P.clear(island: Instance)
	local old = island:FindFirstChild("Pockets")
	if old then
		old:Destroy()
	end
end

function P.build(island: Instance)
	P.clear(island)
	RNG = Random.new(1225)
	local root = Instance.new("Model")
	root.Name = "Pockets"
	root.Parent = island
	local foot = footprints(island)
	local report = {}
	shrineApproach(root, island, foot, report)
	task.wait()
	teaGarden(root, island, foot, report)
	task.wait()
	lakeDock(root, island, foot, report)
	task.wait()
	foxShrine(root, island, foot, report)
	flowerField(root, island, foot, report)
	task.wait()
	teaTerraces(root, island, foot, report)
	festivalLanterns(root, island, foot, report)
	task.wait()
	pillarCrowns(root, island, foot, report)
	task.wait()
	vignettes(root, island, foot, report)
	local n = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	report.parts = n
	return report
end

return P
