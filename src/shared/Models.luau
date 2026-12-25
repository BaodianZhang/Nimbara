-- Procedural visuals for Nimbara. Everything is built from tapered limbs, ellipsoids and faceted
-- wedges so that props read as organic shapes rather than plain boxes.
local Config = require(script.Parent.Config)
local CollectionService = game:GetService("CollectionService")

local Models = {}

local function part(parent: Instance?, props, class: string?)
	local p = Instance.new(class or "Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end
Models.part = part

local function shade(c: Color3, rng: Random, amt: number): Color3
	local d = (rng:NextNumber() - 0.5) * amt
	return Color3.new(math.clamp(c.R + d, 0, 1), math.clamp(c.G + d, 0, 1), math.clamp(c.B + d, 0, 1))
end
Models.shade = shade

-- Cylinder spanning two points.
local function limb(parent, a: Vector3, b: Vector3, radius: number, props)
	local dir = b - a
	local len = dir.Magnitude
	if len < 0.01 then
		return nil
	end
	local up = if math.abs(dir.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	local p = part(parent, props)
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(len, radius * 2, radius * 2)
	p.CFrame = CFrame.lookAt((a + b) / 2, b, up) * CFrame.Angles(0, math.rad(90), 0)
	return p
end
Models.limb = limb

-- Ellipsoid (sphere mesh stretched to the part size).
local function blob(parent, cf: CFrame, size: Vector3, props)
	local p = part(parent, props)
	p.Size = size
	p.CFrame = cf
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end
Models.blob = blob

local function rnd(rng: Random, a: number, b: number): number
	return rng:NextNumber(a, b)
end

local function model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Trees: tapered, slightly leaning trunk with root flares and branches, crowned with clustered leaf
-- ellipsoids. (Returns an empty list where it once returned terrain canopy balls.)
function Models.tree(parent: Instance, base: Vector3, rng: Random)
	local m = model("Tree", nil)
	local bark = { Material = Enum.Material.Wood, Color = shade(Color3.fromRGB(96, 68, 48), rng, 0.08) }
	local height = rnd(rng, 10, 14)
	local lean = Vector3.new(rnd(rng, -1.4, 1.4), 0, rnd(rng, -1.4, 1.4))
	local segs = 4
	local pts = {}
	for i = 0, segs do
		local t = i / segs
		local wobble = if i > 0 and i < segs then Vector3.new(rnd(rng, -0.4, 0.4), 0, rnd(rng, -0.4, 0.4)) else Vector3.zero
		pts[i] = base + Vector3.new(0, height * t, 0) + lean * (t * t) + wobble
	end
	for i = 1, segs do
		local r = 1.45 * (1 - (i - 1) / segs * 0.6)
		local a = pts[i - 1] - (if i == 1 then Vector3.new(0, 1.5, 0) else Vector3.zero)
		local b = pts[i] + (pts[i] - pts[i - 1]).Unit * 0.35
		limb(m, a, b, r, bark)
		if i < segs then
			-- rounded knot hides the step between tapered segments
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * (2 * r * 0.93), CFrame = CFrame.new(pts[i]), Material = bark.Material, Color = bark.Color })
		end
	end
	for k = 1, 4 do
		local ang = k * math.pi / 2 + rnd(rng, -0.5, 0.5)
		local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
		limb(m, base + Vector3.new(0, 1.8, 0), base + out * rnd(rng, 2.2, 3) - Vector3.new(0, 0.5, 0), 0.55, bark)
	end
	local top = pts[segs]
	local blobs = { { top + Vector3.new(0, 2.5, 0), rnd(rng, 5, 6) } }
	local nb = rng:NextInteger(2, 3)
	local spin = rnd(rng, 0, math.pi * 2)
	-- lumpy crown: a ring of smaller clumps around the top
	for k = 1, 4 do
		local ang = spin + k * math.pi / 2 + rnd(rng, -0.4, 0.4)
		local off = Vector3.new(math.cos(ang) * rnd(rng, 3, 4.5), rnd(rng, 0, 3.5), math.sin(ang) * rnd(rng, 3, 4.5))
		table.insert(blobs, { top + off, rnd(rng, 3.2, 4.4) })
	end
	for k = 1, nb do
		local ang = spin + (k / nb) * math.pi * 2 + rnd(rng, -0.4, 0.4)
		local from = pts[segs - 1]:Lerp(top, rnd(rng, 0.2, 0.7))
		local dir = Vector3.new(math.cos(ang), rnd(rng, 0.55, 0.95), math.sin(ang)).Unit
		local tip = from + dir * rnd(rng, 4, 5.5)
		limb(m, from, tip, 0.45, bark)
		table.insert(blobs, { tip + Vector3.new(0, 1, 0), rnd(rng, 4, 5) })
	end
	-- foliage: each crown clump is a cluster of overlapping leaf ellipsoids, darker underneath and
	-- sunlit on top, so the canopy reads soft and rounded instead of as one hard shape
	local leafBase = shade(Color3.fromRGB(78, 132, 58), rng, 0.1)
	local leaf = { CanCollide = false, CanQuery = false, CanTouch = false, Material = Enum.Material.Grass }
	for _, b in blobs do
		local c, r = b[1], b[2]
		for _ = 1, 6 do
			local u = rnd(rng, -0.35, 1) -- bias upward: clumps pile on top
			local ang = rnd(rng, 0, math.pi * 2)
			local h = math.sqrt(1 - u * u)
			local off = Vector3.new(math.cos(ang) * h, u * 0.8, math.sin(ang) * h) * r * rnd(rng, 0.3, 0.55)
			local s = r * rnd(rng, 1.2, 1.5)
			local tone = 0.78 + 0.32 * (u + 0.35) / 1.35
			local col = Color3.new(math.min(1, leafBase.R * tone), math.min(1, leafBase.G * tone), math.min(1, leafBase.B * tone))
			local p = blob(m, CFrame.new(c + off) * CFrame.Angles(rnd(rng, -0.4, 0.4), rnd(rng, 0, 6.28), rnd(rng, -0.4, 0.4)), Vector3.new(s * 1.15, s * 0.85, s * 1.15), leaf)
			p.Color = shade(col, rng, 0.04)
			p.Name = "Leaves"
		end
	end
	local hit = part(m, {
		Name = "Hitbox",
		Size = Vector3.new(4, 7, 4),
		CFrame = CFrame.new(base + Vector3.new(0, 3.5, 0)),
		Transparency = 1,
		CanCollide = false,
	})
	m.PrimaryPart = hit
	m.Parent = parent
	return m, {}
end

function Models.stump(parent: Instance, base: Vector3)
	local m = model("Stump", nil)
	local bark = { Material = Enum.Material.Wood, Color = Color3.fromRGB(96, 68, 48) }
	limb(m, base - Vector3.new(0, 1, 0), base + Vector3.new(0, 1.1, 0), 1.45, bark)
	part(m, {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, 2.6, 2.6),
		CFrame = CFrame.new(base + Vector3.new(0, 1.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(196, 160, 112),
	})
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Rocks: faceted boulders made of mixed wedges, optionally with glowing ore crystals.
function Models.rock(parent: Instance, base: Vector3, rng: Random, crystals: boolean)
	local m = model("Rock", nil)
	local col = shade(Color3.fromRGB(112, 116, 126), rng, 0.08)
	local classes = { "Part", "WedgePart", "CornerWedgePart" }
	local n = rng:NextInteger(5, 7)
	for i = 1, n do
		local s = Vector3.new(rnd(rng, 2, 3.8), rnd(rng, 1.6, 3.2), rnd(rng, 2, 3.8)) * (if i == 1 then 1.4 else 1)
		local off = if i == 1 then Vector3.zero else Vector3.new(rnd(rng, -1.8, 1.8), rnd(rng, -0.3, 0.7), rnd(rng, -1.8, 1.8))
		part(m, {
			Size = s,
			Material = Enum.Material.Slate,
			Color = shade(col, rng, 0.07),
			CFrame = CFrame.new(base + off + Vector3.new(0, s.Y * 0.32, 0))
				* CFrame.Angles(rnd(rng, -0.35, 0.35), rnd(rng, 0, math.pi * 2), rnd(rng, -0.35, 0.35)),
		}, classes[(i % 3) + 1])
	end
	if crystals then
		for i = 1, rng:NextInteger(2, 3) do
			local c = part(m, {
				Name = "Crystal",
				Size = Vector3.new(0.7, rnd(rng, 2.2, 3.4), 0.7),
				Material = Enum.Material.Glass,
				Color = Color3.fromRGB(130, 215, 255),
				Transparency = 0.15,
				CFrame = CFrame.new(base + Vector3.new(rnd(rng, -1.3, 1.3), 2.3, rnd(rng, -1.3, 1.3)))
					* CFrame.Angles(rnd(rng, -0.5, 0.5), rnd(rng, 0, 6), rnd(rng, -0.5, 0.5)),
			})
			if i == 1 then
				local l = Instance.new("PointLight")
				l.Color = Color3.fromRGB(130, 210, 255)
				l.Range = 9
				l.Brightness = 0.9
				l.Parent = c
			end
		end
	end
	local hit = part(m, {
		Name = "Hitbox",
		Size = Vector3.new(5, 4, 5),
		CFrame = CFrame.new(base + Vector3.new(0, 2, 0)),
		Transparency = 1,
		CanCollide = false,
	})
	m.PrimaryPart = hit
	m.Parent = parent
	return m
end

function Models.rubble(parent: Instance, base: Vector3, rng: Random)
	local m = model("Rubble", nil)
	for _ = 1, 4 do
		part(m, {
			Size = Vector3.new(rnd(rng, 0.6, 1.2), rnd(rng, 0.4, 0.8), rnd(rng, 0.6, 1.2)),
			Material = Enum.Material.Slate,
			Color = Color3.fromRGB(110, 114, 122),
			CanCollide = false,
			CFrame = CFrame.new(base + Vector3.new(rnd(rng, -1.5, 1.5), 0.2, rnd(rng, -1.5, 1.5)))
				* CFrame.Angles(rnd(rng, 0, 3), rnd(rng, 0, 3), rnd(rng, 0, 3)),
		}, "WedgePart")
	end
	m.Parent = parent
	return m
end

-- Small non-interactive scenery: leafy bushes, mossy stones and wildflower patches.
function Models.scenery(parent: Instance, kind: string, base: Vector3, rng: Random)
	local m = model("Scenery", nil)
	local noCol = { CanCollide = false, CanQuery = false, CastShadow = true }
	if kind == "Bush" then
		local leaf = Color3.fromRGB(70, 122, 56)
		local s = rnd(rng, 0.8, 1.25)
		for _ = 1, rng:NextInteger(5, 7) do
			local off = Vector3.new(rnd(rng, -1.4, 1.4), rnd(rng, 0.6, 1.6), rnd(rng, -1.4, 1.4)) * s
			local size = Vector3.new(rnd(rng, 1.8, 2.8), rnd(rng, 1.4, 2.1), rnd(rng, 1.8, 2.8)) * s
			local b = blob(m, CFrame.new(base + off) * CFrame.Angles(0, rnd(rng, 0, 6), rnd(rng, -0.3, 0.3)), size, noCol)
			b.Material = Enum.Material.Grass
			b.Color = shade(leaf, rng, 0.1)
		end
		if rng:NextNumber() < 0.5 then -- a few berries or blossoms
			local dot = if rng:NextNumber() < 0.5 then Color3.fromRGB(226, 84, 90) else Color3.fromRGB(250, 238, 200)
			for _ = 1, rng:NextInteger(4, 7) do
				local a = rnd(rng, 0, math.pi * 2)
				local p = base + Vector3.new(math.cos(a) * 1.9 * s, rnd(rng, 1, 2.2) * s, math.sin(a) * 1.9 * s)
				blob(m, CFrame.new(p), Vector3.one * 0.35, { CanCollide = false, CanQuery = false, Color = dot, Material = Enum.Material.SmoothPlastic })
			end
		end
	elseif kind == "Stones" then
		for i = 1, rng:NextInteger(2, 4) do
			local s = Vector3.new(rnd(rng, 1, 2.2), rnd(rng, 0.6, 1.3), rnd(rng, 1, 2.2)) * (if i == 1 then 1.3 else 1)
			local off = if i == 1 then Vector3.zero else Vector3.new(rnd(rng, -1.8, 1.8), 0, rnd(rng, -1.8, 1.8))
			part(m, {
				Size = s,
				Material = Enum.Material.Slate,
				Color = shade(Color3.fromRGB(118, 122, 128), rng, 0.08),
				CanCollide = false,
				CanQuery = false,
				CFrame = CFrame.new(base + off + Vector3.new(0, s.Y * 0.3, 0)) * CFrame.Angles(rnd(rng, -0.3, 0.3), rnd(rng, 0, 6), rnd(rng, -0.3, 0.3)),
			}, if i % 2 == 0 then "WedgePart" else "Part")
			-- moss cap
			blob(m, CFrame.new(base + off + Vector3.new(0, s.Y * 0.75, 0)), Vector3.new(s.X * 0.8, 0.35, s.Z * 0.8), {
				CanCollide = false,
				CanQuery = false,
				Material = Enum.Material.Grass,
				Color = Color3.fromRGB(96, 140, 64),
			})
		end
	elseif kind == "Glowcaps" then
		-- bioluminescent mushrooms: plain by day, the caps light up after dusk (client Ambience)
		local tint = if rng:NextNumber() < 0.5 then Color3.fromRGB(120, 230, 255) else Color3.fromRGB(196, 150, 255)
		local brightest
		for i = 1, rng:NextInteger(4, 7) do
			local s = if i == 1 then 1.5 else rnd(rng, 0.55, 1.1)
			local p = base + (if i == 1 then Vector3.zero else Vector3.new(rnd(rng, -1.6, 1.6), 0, rnd(rng, -1.6, 1.6)))
			local lean = Vector3.new(rnd(rng, -0.25, 0.25), 1, rnd(rng, -0.25, 0.25)).Unit
			local top = p + lean * (1.1 * s)
			limb(m, p - Vector3.new(0, 0.2, 0), top, 0.16 * s, { CanCollide = false, CanQuery = false, Color = Color3.fromRGB(226, 222, 206), Material = Enum.Material.SmoothPlastic })
			local cap = blob(m, CFrame.lookAt(top, top + lean) * CFrame.Angles(-math.pi / 2, 0, 0), Vector3.new(1.3 * s, 0.55 * s, 1.3 * s), { CanCollide = false, CanQuery = false, Color = tint:Lerp(Color3.fromRGB(90, 96, 120), 0.45), Material = Enum.Material.SmoothPlastic })
			cap:SetAttribute("GlowColor", tint)
			CollectionService:AddTag(cap, "NightGlow")
			if i == 1 then
				brightest = cap
			end
		end
		local l = Instance.new("PointLight")
		l.Color = tint
		l.Range = 11
		l.Brightness = 0
		l.Shadows = false
		l:SetAttribute("Night", 1.4)
		l:SetAttribute("Day", 0)
		CollectionService:AddTag(l, "NightLight")
		l.Parent = brightest
	else -- Flowers
		local palette = { Color3.fromRGB(250, 214, 92), Color3.fromRGB(236, 132, 178), Color3.fromRGB(170, 150, 240), Color3.fromRGB(252, 250, 244) }
		local col = palette[rng:NextInteger(1, #palette)]
		for _ = 1, rng:NextInteger(6, 10) do
			local p = base + Vector3.new(rnd(rng, -2, 2), 0, rnd(rng, -2, 2))
			local h = rnd(rng, 0.8, 1.5)
			local top = p + Vector3.new(rnd(rng, -0.15, 0.15), h, rnd(rng, -0.15, 0.15))
			limb(m, p, top, 0.05, { CanCollide = false, CanQuery = false, Color = Color3.fromRGB(78, 128, 56), Material = Enum.Material.SmoothPlastic })
			blob(m, CFrame.new(top) * CFrame.Angles(rnd(rng, -0.3, 0.3), 0, rnd(rng, -0.3, 0.3)), Vector3.new(0.55, 0.18, 0.55), {
				CanCollide = false,
				CanQuery = false,
				Color = shade(col, rng, 0.06),
				Material = Enum.Material.SmoothPlastic,
			})
			blob(m, CFrame.new(top + Vector3.new(0, 0.07, 0)), Vector3.one * 0.18, { CanCollide = false, CanQuery = false, Color = Color3.fromRGB(240, 180, 60), Material = Enum.Material.SmoothPlastic })
		end
	end
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Farm plot (tilled soil framed by small logs) and crops at any growth stage.
function Models.soilPlot(parent: Instance, center: Vector3)
	local m = model("Soil", nil)
	local soil = part(m, {
		Name = "Soil",
		Size = Vector3.new(6, 0.8, 6),
		CFrame = CFrame.new(center + Vector3.new(0, 0.1, 0)),
		Material = Enum.Material.Ground,
		Color = Color3.fromRGB(84, 60, 42),
	})
	for i = -1, 1 do
		part(m, {
			Size = Vector3.new(5.2, 0.35, 0.7),
			CFrame = CFrame.new(center + Vector3.new(0, 0.6, i * 1.7)),
			Material = Enum.Material.Ground,
			Color = Color3.fromRGB(70, 50, 36),
			CanCollide = false,
		}, "Part")
	end
	local log = { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 80, 56) }
	for _, d in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
		local side = Vector3.new(d.Z, 0, d.X)
		local mid = center + d * 3.1 + Vector3.new(0, 0.45, 0)
		limb(m, mid - side * 3.4, mid + side * 3.4, 0.38, log)
	end
	m.PrimaryPart = soil
	m.Parent = parent
	return m
end

function Models.crop(parent: Instance, kind: string, base: Vector3, progress: number, ready: boolean)
	local m = model("Crop", nil)
	local rng = Random.new(math.floor(base.X * 7 + base.Z * 13))
	local g = math.clamp(progress, 0.08, 1)
	local leaf = Color3.fromRGB(86, 150, 62)
	local leafProps = { Material = Enum.Material.Grass, Color = leaf, CanCollide = false }
	local soft = { CanCollide = false, CastShadow = true }
	if g < 0.15 then
		-- sprouts
		for _ = 1, 5 do
			local p0 = base + Vector3.new(rnd(rng, -2, 2), 0, rnd(rng, -2, 2))
			limb(m, p0, p0 + Vector3.new(0, 0.6, 0), 0.06, leafProps)
			for s = -1, 1, 2 do
				blob(m, CFrame.new(p0 + Vector3.new(0.25 * s, 0.65, 0)) * CFrame.Angles(0, 0, 0.5 * s), Vector3.new(0.5, 0.08, 0.3), { Color = leaf, CanCollide = false })
			end
		end
	elseif kind == "Skywheat" then
		local stalk = if ready then Color3.fromRGB(206, 174, 92) else leaf:Lerp(Color3.fromRGB(190, 180, 96), g * 0.7)
		local stalkProps = { Material = Enum.Material.SmoothPlastic, Color = stalk, CanCollide = false, CastShadow = false }
		local headColor = if ready then Color3.fromRGB(236, 202, 116) else Color3.fromRGB(170, 186, 104)
		for _ = 1, 24 do
			local p0 = base + Vector3.new(rnd(rng, -2.4, 2.4), 0, rnd(rng, -2.4, 2.4))
			local h = (0.6 + 3.4 * g) * rnd(rng, 0.85, 1.1)
			local lean = Vector3.new(rnd(rng, -0.45, 0.45), 0, rnd(rng, -0.45, 0.45))
			local mid = p0 + Vector3.new(0, h * 0.55, 0) + lean * 0.25
			local tip = p0 + Vector3.new(0, h, 0) + lean
			limb(m, p0, mid, 0.05, stalkProps)
			limb(m, mid, tip, 0.04, stalkProps)
			if g > 0.25 then
				-- a slender leaf blade peeling off the stalk
				local at = p0 + Vector3.new(0, h * 0.3, 0)
				local out = Vector3.new(rnd(rng, -1, 1), 0.6, rnd(rng, -1, 1)).Unit
				blob(m, CFrame.lookAt(at + out * 0.45, at + out * 2), Vector3.new(0.16, 0.03, 1.0), { Color = leaf:Lerp(stalk, 0.4), CanCollide = false, CastShadow = false })
			end
			if g > 0.55 then
				-- ear of grain, nodding over with its weight
				local nod = (Vector3.new(0, 1, 0) + (lean + Vector3.new(0.01, 0, 0.01)).Unit * (if ready then 0.9 else 0.35)).Unit
				blob(m, CFrame.lookAt(tip + nod * 0.45, tip + nod), Vector3.new(0.22, 0.22, 0.95), { Color = headColor, Material = Enum.Material.Fabric, CanCollide = false, CastShadow = false })
			end
		end
	elseif kind == "Cloudberry" then
		-- two low bushes built from many small, tilted leaves on woody stems
		for _, bc in { Vector3.new(-1.1, 0, 0.6), Vector3.new(1.1, 0, -0.6) } do
			local crown = base + bc + Vector3.new(0, 0.4 + 1.1 * g, 0)
			for _ = 1, 3 do
				limb(m, base + bc, crown + Vector3.new(rnd(rng, -0.6, 0.6), 0, rnd(rng, -0.6, 0.6)), 0.05, { Color = Color3.fromRGB(96, 74, 52), CanCollide = false })
			end
			for _ = 1, 16 do
				local d = Vector3.new(rnd(rng, -1, 1), rnd(rng, -0.5, 0.8), rnd(rng, -1, 1)) * (0.5 + 0.9 * g)
				blob(m, CFrame.new(crown + d) * CFrame.Angles(rnd(rng, -0.6, 0.6), rnd(rng, 0, 6), rnd(rng, -0.6, 0.6)), Vector3.new(0.75, 0.08, 0.5) * (0.6 + 0.5 * g), { Color = shade(Color3.fromRGB(70, 132, 70), rng, 0.12), CanCollide = false, CastShadow = false })
			end
		end
		if g > 0.6 then
			for _ = 1, 10 do
				local p = base + Vector3.new(rnd(rng, -2, 2), 1.2 + 0.8 * g, rnd(rng, -2, 2))
				local b = part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5, CFrame = CFrame.new(p), Color = if ready then Color3.fromRGB(168, 188, 255) else Color3.fromRGB(200, 230, 200), Material = Enum.Material.SmoothPlastic, CanCollide = false })
				if ready then
					b.Material = Enum.Material.Glass
				end
			end
		end
	elseif kind == "Sunroot" then
		for _ = 1, 4 do
			local c = base + Vector3.new(rnd(rng, -1.6, 1.6), 0, rnd(rng, -1.6, 1.6))
			for k = 1, 5 do
				local ang = k / 5 * math.pi * 2 + rnd(rng, -0.3, 0.3)
				local tip = c + Vector3.new(math.cos(ang) * 0.9, 1.2 + 1.8 * g, math.sin(ang) * 0.9)
				limb(m, c, tip, 0.09 + 0.06 * g, { Material = Enum.Material.Grass, Color = shade(leaf, rng, 0.1), CanCollide = false })
			end
			if g > 0.5 then
				limb(m, c - Vector3.new(0, 0.3, 0), c + Vector3.new(0, 0.35 + 0.3 * g, 0), 0.35 + 0.25 * g, { Material = Enum.Material.SmoothPlastic, Color = if ready then Color3.fromRGB(255, 140, 50) else Color3.fromRGB(220, 160, 90), CanCollide = false })
			end
		end
	elseif kind == "Starmelon" then
		local vine = { Material = Enum.Material.Grass, Color = Color3.fromRGB(70, 128, 58), CanCollide = false }
		local prev = base + Vector3.new(-2.2, 0.3, rnd(rng, -1, 1))
		for i = 1, 5 do
			local nxt = base + Vector3.new(-2.2 + i * 0.9, 0.3, rnd(rng, -1.8, 1.8))
			limb(m, prev, nxt, 0.1, vine)
			blob(m, CFrame.new(nxt + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, rnd(rng, 0, 6), 0), Vector3.new(1.3, 0.12, 1.1) * (0.6 + 0.6 * g), { Color = shade(leaf, rng, 0.1), CanCollide = false })
			prev = nxt
		end
		if g > 0.3 then
			for i = 1, 2 do
				local s = 0.6 + 1.3 * g
				local p = base + Vector3.new(if i == 1 then -0.8 else 1.2, s * 0.42, if i == 1 then 0.9 else -0.9)
				local cf = CFrame.new(p) * CFrame.Angles(0, rnd(rng, 0, 3), 0)
				local mel = blob(m, cf, Vector3.new(s * 1.25, s * 0.95, s), { Color = if ready then Color3.fromRGB(58, 120, 64) else Color3.fromRGB(110, 160, 90), Material = Enum.Material.SmoothPlastic, CanCollide = false })
				-- pale rind stripes running end to end
				for k = 0, 3 do
					blob(m, cf * CFrame.Angles(k * math.pi / 4, 0, 0), Vector3.new(s * 1.26, s * 0.96, s * 0.14), { Color = Color3.fromRGB(196, 226, 160), Material = Enum.Material.SmoothPlastic, CanCollide = false })
				end
				if ready and i == 1 then
					local l = Instance.new("PointLight")
					l.Color = Color3.fromRGB(255, 240, 160)
					l.Range = 6
					l.Brightness = 0.6
					l.Parent = mel
				end
			end
		end
	end
	if ready then
		local spark = part(m, { Name = "Sparkle", Size = Vector3.one * 0.2, Transparency = 1, CanCollide = false, CFrame = CFrame.new(base + Vector3.new(0, 2.5, 0)) })
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		pe.Rate = 4
		pe.Lifetime = NumberRange.new(0.8, 1.4)
		pe.Speed = NumberRange.new(0.5, 1.2)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new(0.35, 0)
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 170))
		pe.LightEmission = 0.8
		pe.Parent = spark
	end
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Creatures: an anchored invisible root with welded ellipsoid body parts, so the server can tween the root.
-- Parts built inside a bone group weld to that group's pivot, and the pivot joins the root through a
-- Motor6D named after the group, so clients can animate the group with Motor6D.Transform.
local function weldAll(m: Model, root: BasePart)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
			local g = d.Parent
			local pivot = if g and g ~= m and g:GetAttribute("Bone") then g:FindFirstChild("Pivot") else nil
			if pivot and pivot == d then
				local j = Instance.new("Motor6D")
				j.Name = g.Name
				j.Part0 = root
				j.Part1 = d
				j.C0 = root.CFrame:ToObjectSpace(d.CFrame)
				j.Parent = root
			else
				local w = Instance.new("WeldConstraint")
				w.Part0 = pivot or root
				w.Part1 = d
				w.Parent = d
			end
		end
	end
end

-- An animated body group. The pivot keeps the root's orientation so poses read in the monster's frame.
local function bone(m: Model, name: string, pivot: CFrame): Model
	local g = model(name, m)
	g:SetAttribute("Bone", true)
	part(g, { Name = "Pivot", Size = Vector3.one * 0.2, CFrame = pivot, Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	return g
end

-- Sculpted monster bodies. Detailed textured meshes live in ReplicatedStorage.NimbaraAssets.MobMeshes,
-- one Model per monster kind whose MeshParts are named after the animation bones (Head, LegFL, ArmL,
-- ...), facing -Z, with the Model's pivot where the monster's Root goes. meshRig clones one into the
-- same bone/Motor6D rig the procedural bodies use, so MobFx animates either kind unchanged. When the
-- assets folder is missing (a fresh place), the procedural body below is built instead.
local function meshTemplate(kind: string): Model?
	local RS = game:GetService("ReplicatedStorage")
	local assets = RS:FindFirstChild("NimbaraAssets")
	local folder = assets and assets:FindFirstChild("MobMeshes")
	return folder and folder:FindFirstChild(kind) :: Model?
end

-- where each bone turns, on its own mesh part: top = shoulder/hip, back = neck behind a head,
-- front = tail root ahead of a tail, bottom = neck under a head, center = a free-floating part
local JOINT = {
	top = Vector3.new(0, 0.42, 0),
	bottom = Vector3.new(0, -0.42, 0),
	back = Vector3.new(0, -0.1, 0.4),
	front = Vector3.new(0, 0.1, -0.42),
	center = Vector3.zero,
}

local function meshRig(kind: string, parent: Instance, cf: CFrame, scale: number?, spec): Model?
	local tpl = meshTemplate(kind)
	if not tpl then
		return nil
	end
	local m = model(spec.modelName or kind, nil)
	local root = part(m, { Name = "Root", Size = spec.rootSize, CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local pivot = tpl:GetPivot()
	for _, src in tpl:GetChildren() do
		if src:IsA("BasePart") then
			local c = src:Clone()
			c.CFrame = cf * pivot:ToObjectSpace(src.CFrame)
			c.CanCollide = false
			c.CanTouch = false
			local how = spec.bones[src.Name]
			if how then
				local at = (c.CFrame * CFrame.new(c.Size * JOINT[how])).Position
				local g = bone(m, src.Name, cf.Rotation + at)
				c.Parent = g
			else
				c.Parent = m
			end
		end
	end
	-- bones the animations drive but the sculpt has no separate piece for (a crest, a jaw) still get
	-- a joint, so poses stay in step
	for name, offset in spec.extraBones or {} do
		bone(m, name, cf * CFrame.new(offset))
	end
	if spec.decorate then
		spec.decorate(m, root)
	end
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

local function emitter(parent: Instance, props)
	local pe = Instance.new("ParticleEmitter")
	for k, v in props do
		pe[k] = v
	end
	pe.Parent = parent
	return pe
end

local MESH_SPECS = {
	Bramblehog = {
		rootSize = Vector3.new(3.4, 3.4, 6),
		bones = { Head = "back", LegFL = "top", LegFR = "top", LegBL = "top", LegBR = "top", Tail = "front" },
		extraBones = { Spines = Vector3.new(0, 1.6, 0) },
		decorate = function(m, root)
			-- pollen and seed fluff shaken loose from the brambles on its back
			emitter(root, { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(200, 230, 150)), LightEmission = 0.3, Size = NumberSequence.new(0.12, 0), Lifetime = NumberRange.new(1.5, 2.5), Rate = 3, Speed = NumberRange.new(0.2, 0.6), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 0.3, 0) })
		end,
	},
	Stormhorn = {
		rootSize = Vector3.new(7, 8, 7),
		bones = { Head = "back", ArmL = "top", ArmR = "top", LegL = "top", LegR = "top" },
		decorate = function(m, root)
			-- storm vapour curling off its shoulders, and the odd crackle of static
			emitter(root, { Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(70, 74, 92)), Size = NumberSequence.new(1.5, 3), Transparency = NumberSequence.new(0.7, 1), Lifetime = NumberRange.new(1, 1.8), Rate = 5, Speed = NumberRange.new(0.5, 1.2), Acceleration = Vector3.new(0, 1.2, 0), SpreadAngle = Vector2.new(60, 60) })
			emitter(root, { Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = ColorSequence.new(Color3.fromRGB(170, 200, 255)), LightEmission = 1, Size = NumberSequence.new(0.4, 0), Lifetime = NumberRange.new(0.08, 0.16), Rate = 3, Speed = NumberRange.new(6, 10), SpreadAngle = Vector2.new(180, 180) })
		end,
	},
	Mistling = {
		rootSize = Vector3.new(3, 3, 3),
		bones = { ClawL = "top", ClawR = "top", Tail = "top", LegL = "top", LegR = "top" },
		extraBones = { Crown = Vector3.new(0, 1, 0.4), Jaw = Vector3.new(0, -0.3, -0.35) },
		decorate = function(m, root)
			emitter(root, { Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(60, 58, 76)), Size = NumberSequence.new(0.9, 0.2), Transparency = NumberSequence.new(0.5, 1), Lifetime = NumberRange.new(0.6, 1.1), Rate = 14, Speed = NumberRange.new(0.6), EmissionDirection = Enum.NormalId.Bottom })
		end,
	},
	Warden = {
		modelName = "GaleWarden",
		rootSize = Vector3.new(8, 12, 8),
		bones = { Head = "bottom", FistL = "center", FistR = "center", LegL = "top", LegR = "top" },
		extraBones = { Mantle = Vector3.new(0, 3.5, 0) },
		decorate = function(m, root)
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(150, 200, 255)
			l.Range = 22
			l.Brightness = 1.2
			l.Parent = root
			emitter(root, { Texture = "rbxasset://textures/particles/smoke_main.dds", Color = ColorSequence.new(Color3.fromRGB(230, 236, 246)), Size = NumberSequence.new(3, 5), Transparency = NumberSequence.new(0.75, 1), Lifetime = NumberRange.new(1.5, 2.5), Rate = 4, Speed = NumberRange.new(0.5, 1), SpreadAngle = Vector2.new(180, 30) })
		end,
	},
}
Models.meshRig = meshRig

-- A living eye rather than a lamp: a shadowed socket, a wet glassy eyeball, a coloured iris, a pupil
-- (round, vertical slit, or a goat's horizontal bar) and a small catch-light, under a heavy lid.
-- c looks along its -Z; r is the eyeball radius. Nothing here glows.
local function realEye(parent: Instance, c: CFrame, r: number, opts)
	opts = opts or {}
	local iris = opts.iris or Color3.fromRGB(120, 72, 28)
	blob(parent, c * CFrame.new(0, 0, 0.2 * r), Vector3.new(2.7 * r, 2.3 * r, 1.5 * r), { Material = Enum.Material.SmoothPlastic, Color = opts.socket or Color3.fromRGB(20, 14, 12), CanCollide = false })
	blob(parent, c, Vector3.new(2 * r, 2 * r, 1.7 * r), { Material = Enum.Material.Glass, Color = opts.sclera or Color3.fromRGB(30, 24, 20), Reflectance = 0.18, CanCollide = false })
	local face = c * CFrame.new(0, 0, -0.8 * r)
	part(parent, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.02, 1.35 * r, 1.35 * r), CFrame = face * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = iris, CanCollide = false })
	-- a darker ring around the iris edge gives it depth
	part(parent, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.015, 1.5 * r, 1.5 * r), CFrame = c * CFrame.new(0, 0, -0.79 * r) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = iris:Lerp(Color3.new(0, 0, 0), 0.6), CanCollide = false })
	local pupil = Color3.fromRGB(8, 6, 6)
	local front = c * CFrame.new(0, 0, -0.82 * r)
	if opts.pupil == "slit" then
		blob(parent, front, Vector3.new(0.3 * r, 1.25 * r, 0.03), { Material = Enum.Material.SmoothPlastic, Color = pupil, CanCollide = false })
	elseif opts.pupil == "bar" then
		blob(parent, front, Vector3.new(1.15 * r, 0.32 * r, 0.03), { Material = Enum.Material.SmoothPlastic, Color = pupil, CanCollide = false })
	else
		part(parent, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.025, 0.62 * r, 0.62 * r), CFrame = front * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = pupil, CanCollide = false })
	end
	-- wet catch-light, up and to one side
	blob(parent, c * CFrame.new(-0.3 * r, 0.34 * r, -0.86 * r), Vector3.one * 0.26 * r, { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(250, 248, 240), CanCollide = false })
	-- the upper lid slants down towards the snout for a hard, wary stare
	if opts.lid then
		blob(parent, c * CFrame.new(0, 0.62 * r, -0.2 * r) * CFrame.Angles(math.rad(-12), 0, math.rad(opts.slant or 0)), Vector3.new(2.6 * r, 0.95 * r, 2 * r), { Material = opts.lidMaterial or Enum.Material.Fabric, Color = opts.lid, CanCollide = false })
	end
end
Models.realEye = realEye

function Models.creature(parent: Instance, kind: string, cf: CFrame)
	local m = model(kind, nil)
	local root = part(m, { Name = "Root", Size = Vector3.new(2, 2, 2), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local eye = { Color = Color3.fromRGB(20, 20, 24), Material = Enum.Material.SmoothPlastic, CanCollide = false }
	if kind == "Glimmerhen" then
		local plume = Color3.fromRGB(236, 196, 116)
		local fab = { Color = plume, Material = Enum.Material.Fabric }
		blob(m, at(0, 1.4, 0), Vector3.new(1.9, 1.7, 2.4), fab)
		blob(m, at(0, 1.3, -0.7), Vector3.new(1.6, 1.5, 1.4), { Color = Color3.fromRGB(250, 222, 160), Material = Enum.Material.Fabric })
		blob(m, at(0.95, 1.5, 0.1), Vector3.new(0.35, 1.1, 1.7), { Color = Color3.fromRGB(214, 168, 90), Material = Enum.Material.Fabric })
		blob(m, at(-0.95, 1.5, 0.1), Vector3.new(0.35, 1.1, 1.7), { Color = Color3.fromRGB(214, 168, 90), Material = Enum.Material.Fabric })
		blob(m, at(0, 2.55, -1.05), Vector3.new(1.05, 1.1, 1.05), fab)
		part(m, { Size = Vector3.new(0.3, 0.3, 0.5), CFrame = at(0, 2.45, -1.75) * CFrame.Angles(math.rad(-90), 0, 0), Color = Color3.fromRGB(240, 150, 50), Material = Enum.Material.SmoothPlastic }, "WedgePart")
		for s = -1, 1, 2 do
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.2, CFrame = at(0.32 * s, 2.7, -1.5) }, nil).Color = eye.Color
			limb(m, (at(0.4 * s, 0.75, 0)).Position, (at(0.4 * s, 0, -0.1)).Position, 0.08, { Color = Color3.fromRGB(230, 150, 60) })
		end
		for k = -1, 1 do
			part(m, { Size = Vector3.new(0.25, 1.3, 0.7), CFrame = at(0.3 * k, 2.1, 1.3) * CFrame.Angles(math.rad(-30), 0, math.rad(15 * k)), Color = Color3.fromRGB(120, 200, 255), Material = Enum.Material.Glass, Transparency = 0.1 }, "WedgePart")
		end
		blob(m, at(0, 3.15, -1.0), Vector3.new(0.2, 0.45, 0.6), { Color = Color3.fromRGB(220, 80, 70) })
	else -- Fluffling
		local wool = { Color = Color3.fromRGB(246, 246, 252), Material = Enum.Material.Fabric }
		blob(m, at(0, 2.1, 0), Vector3.new(3, 2.5, 3.6), wool)
		for _, o in { Vector3.new(0.9, 2.6, 0.8), Vector3.new(-0.9, 2.6, 0.8), Vector3.new(0.8, 2.6, -0.8), Vector3.new(-0.8, 2.6, -0.8), Vector3.new(0, 3, 0) } do
			blob(m, at(o.X, o.Y, o.Z), Vector3.new(1.6, 1.4, 1.6), wool)
		end
		local skin = { Color = Color3.fromRGB(86, 92, 118), Material = Enum.Material.SmoothPlastic }
		blob(m, at(0, 2.5, -2.0), Vector3.new(1.3, 1.4, 1.6), skin)
		blob(m, at(0, 3.25, -1.9), Vector3.new(1.3, 0.7, 1.1), wool)
		for s = -1, 1, 2 do
			blob(m, at(0.8 * s, 2.7, -1.8) * CFrame.Angles(0, 0, 0.6 * s), Vector3.new(0.9, 0.25, 0.5), skin)
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.22, CFrame = at(0.33 * s, 2.65, -2.75) }, nil).Color = Color3.fromRGB(240, 240, 255)
		end
		for _, o in { Vector3.new(0.8, 0, 1.1), Vector3.new(-0.8, 0, 1.1), Vector3.new(0.8, 0, -1.1), Vector3.new(-0.8, 0, -1.1) } do
			limb(m, at(o.X, 1.2, o.Z).Position, at(o.X, 0, o.Z).Position, 0.22, skin)
		end
	end
	weldAll(m, root)
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Build pieces. `cf` is the centre of the 4x4x4 cell.
local function furniture(id: string, cf: CFrame): Model
	local m = model(id, nil)
	local root = part(m, { Name = "Root", Size = Vector3.new(4, 4, 4), CFrame = cf, Transparency = 1, CanCollide = false, CanQuery = true })
	m.PrimaryPart = root
	local function at(x, y, z)
		return (cf * CFrame.new(x, y - 2, z)).Position
	end
	local wood = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 106, 68) }
	local dark = { Material = Enum.Material.Wood, Color = Color3.fromRGB(98, 70, 48) }
	if id == "Fence" then
		limb(m, at(-1.7, 0, 0), at(-1.7, 3.3, 0), 0.25, dark)
		limb(m, at(1.7, 0, 0), at(1.7, 3.3, 0), 0.25, dark)
		for _, y in { 1.2, 2.6 } do
			part(m, { Size = Vector3.new(4, 0.35, 0.22), CFrame = cf * CFrame.new(0, y - 2, 0), Material = wood.Material, Color = wood.Color })
		end
	elseif id == "Lantern" then
		local metal = { Material = Enum.Material.Metal, Color = Color3.fromRGB(50, 50, 56) }
		limb(m, at(0, 0, 0), at(0, 0.5, 0), 0.7, { Material = Enum.Material.Slate, Color = Color3.fromRGB(120, 122, 130) })
		limb(m, at(0, 0.5, 0), at(0, 5.2, 0), 0.14, metal)
		limb(m, at(0, 5.0, 0), at(0.9, 5.0, 0), 0.08, metal)
		part(m, { Size = Vector3.new(0.8, 1.0, 0.8), CFrame = CFrame.new(at(0.9, 4.3, 0)), Material = Enum.Material.Glass, Color = Color3.fromRGB(255, 230, 170), Transparency = 0.4 })
		local core = part(m, { Size = Vector3.new(0.35, 0.5, 0.35), CFrame = CFrame.new(at(0.9, 4.3, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 196, 110) })
		part(m, { Size = Vector3.new(1.0, 0.25, 1.0), CFrame = CFrame.new(at(0.9, 4.9, 0)), Material = metal.Material, Color = metal.Color })
		local l = Instance.new("PointLight")
		l.Color = Color3.fromRGB(255, 200, 130)
		l.Range = 18
		l.Brightness = 1.2
		l.Shadows = true
		l:SetAttribute("Night", 2.2)
		l:SetAttribute("Day", 0.4)
		CollectionService:AddTag(l, "NightLight")
		l.Parent = core
		-- soft halo around the glass that only shows after dark
		local halo = Instance.new("PointLight")
		halo.Name = "Halo"
		halo.Color = Color3.fromRGB(255, 176, 96)
		halo.Range = 6
		halo.Brightness = 0
		halo:SetAttribute("Night", 3)
		halo:SetAttribute("Day", 0)
		CollectionService:AddTag(halo, "NightLight")
		halo.Parent = core
	elseif id == "Bench" then
		for i = -1, 1 do
			part(m, { Size = Vector3.new(3.8, 0.2, 0.42), CFrame = cf * CFrame.new(0, -0.6, i * 0.48), Material = wood.Material, Color = wood.Color })
		end
		for _, x in { -1.6, 1.6 } do
			for _, z in { -0.5, 0.5 } do
				limb(m, at(x, 0, z), at(x, 1.3, z), 0.12, dark)
			end
			limb(m, at(x, 1.3, 0.6), at(x, 2.7, 0.85), 0.1, dark)
		end
		for _, y in { 2.0, 2.5 } do
			part(m, { Size = Vector3.new(3.8, 0.35, 0.15), CFrame = cf * CFrame.new(0, y - 2, 0.75) * CFrame.Angles(math.rad(-10), 0, 0), Material = wood.Material, Color = wood.Color })
		end
	elseif id == "Planter" then
		local box = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(128, 88, 58) }
		part(m, { Size = Vector3.new(3.6, 1.4, 0.3), CFrame = cf * CFrame.new(0, -1.3, 1.65), Material = box.Material, Color = box.Color })
		part(m, { Size = Vector3.new(3.6, 1.4, 0.3), CFrame = cf * CFrame.new(0, -1.3, -1.65), Material = box.Material, Color = box.Color })
		part(m, { Size = Vector3.new(0.3, 1.4, 3.0), CFrame = cf * CFrame.new(1.65, -1.3, 0), Material = box.Material, Color = box.Color })
		part(m, { Size = Vector3.new(0.3, 1.4, 3.0), CFrame = cf * CFrame.new(-1.65, -1.3, 0), Material = box.Material, Color = box.Color })
		part(m, { Size = Vector3.new(3.0, 1.2, 3.0), CFrame = cf * CFrame.new(0, -1.4, 0), Material = Enum.Material.Ground, Color = Color3.fromRGB(80, 58, 40) })
		local rng = Random.new(math.floor(cf.X * 3 + cf.Z * 5))
		local petals = { Color3.fromRGB(255, 120, 150), Color3.fromRGB(255, 220, 90), Color3.fromRGB(170, 140, 255), Color3.fromRGB(255, 255, 255) }
		for _ = 1, 7 do
			local p0 = at(rnd(rng, -1.2, 1.2), 1.2, rnd(rng, -1.2, 1.2))
			local tip = p0 + Vector3.new(rnd(rng, -0.2, 0.2), rnd(rng, 0.8, 1.6), rnd(rng, -0.2, 0.2))
			limb(m, p0, tip, 0.05, { Color = Color3.fromRGB(80, 140, 60) })
			blob(m, CFrame.new(tip), Vector3.new(0.6, 0.25, 0.6), { Color = petals[rng:NextInteger(1, #petals)], Material = Enum.Material.Fabric })
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.18, CFrame = CFrame.new(tip + Vector3.new(0, 0.1, 0)), Color = Color3.fromRGB(255, 200, 60) })
		end
	elseif id == "Table" then
		part(m, { Size = Vector3.new(3.8, 0.3, 3.8), CFrame = cf * CFrame.new(0, 0.6, 0), Material = wood.Material, Color = wood.Color })
		for _, x in { -1.5, 1.5 } do
			for _, z in { -1.5, 1.5 } do
				limb(m, at(x, 0, z), at(x, 2.45, z), 0.16, dark)
			end
		end
	elseif id == "Banner" then
		local metal = { Material = Enum.Material.Metal, Color = Color3.fromRGB(200, 170, 90) }
		limb(m, at(0, 0, 0), at(0, 6.5, 0), 0.14, dark)
		limb(m, at(-1.3, 6.1, 0), at(1.3, 6.1, 0), 0.08, metal)
		part(m, { Size = Vector3.new(2.4, 3.6, 0.1), CFrame = CFrame.new(at(0, 4.2, 0.18)), Material = Enum.Material.Fabric, Color = Color3.fromRGB(80, 96, 200) })
		part(m, { Size = Vector3.new(2.4, 0.9, 0.1), CFrame = CFrame.new(at(0, 1.95, 0.18)) * CFrame.Angles(0, 0, math.rad(180)), Material = Enum.Material.Fabric, Color = Color3.fromRGB(80, 96, 200) }, "WedgePart").Size = Vector3.new(0.1, 0.9, 2.4)
		part(m, { Size = Vector3.new(0.9, 0.9, 0.12), CFrame = CFrame.new(at(0, 4.6, 0.26)) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Metal, Color = Color3.fromRGB(240, 210, 120) })
	end
	return m
end

-- Pieces that count as solid wall for trim purposes (corner posts, beams, quoins).
local WALLS = { Plank = true, Cobble = true, Brick = true, Marble = true, Glass = true, Door = true, Chimney = true }
Models.Walls = WALLS
local SQ = math.sqrt(0.5)
local DARK_WOOD = { Material = Enum.Material.Wood, Color = Color3.fromRGB(84, 58, 40) }
local TRIM_WHITE = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(238, 230, 214) }

-- Detail part: never collides or blocks build raycasts, so the core stays the only target.
local function detail(parent, props, class: string?)
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	return part(parent, props, class)
end

-- CFrame on a roof wedge's slope: `s` along the slope (−2.83 low edge .. 2.83 ridge), `lift` off the surface.
local function slopeCF(cf: CFrame, s: number, lift: number): CFrame
	return cf * CFrame.new(0, (s + lift) * SQ, (s - lift) * SQ) * CFrame.Angles(math.rad(-45), 0, 0)
end

local function windowPiece(m: Model, cf: CFrame)
	-- deep painted frame with cross mullions, a glass pane and sills on both sides
	local frame = { Material = TRIM_WHITE.Material, Color = TRIM_WHITE.Color }
	for _, y in { -1.72, 1.72 } do
		detail(m, { Size = Vector3.new(4, 0.56, 4), CFrame = cf * CFrame.new(0, y, 0), Material = frame.Material, Color = frame.Color })
	end
	for _, x in { -1.72, 1.72 } do
		detail(m, { Size = Vector3.new(0.56, 2.9, 4), CFrame = cf * CFrame.new(x, 0, 0), Material = frame.Material, Color = frame.Color })
	end
	detail(m, { Size = Vector3.new(0.18, 2.9, 0.3), CFrame = cf, Material = frame.Material, Color = frame.Color })
	detail(m, { Size = Vector3.new(2.9, 0.18, 0.3), CFrame = cf, Material = frame.Material, Color = frame.Color })
	detail(m, { Size = Vector3.new(2.9, 2.9, 0.08), CFrame = cf, Material = Enum.Material.Glass, Color = Color3.fromRGB(70, 96, 116), Transparency = 0.35 })
	for _, z in { -1, 1 } do
		detail(m, { Size = Vector3.new(4.3, 0.28, 0.6), CFrame = cf * CFrame.new(0, -1.86, z * 2.2), Material = frame.Material, Color = Color3.fromRGB(214, 204, 186) })
	end
end

local function doorPiece(m: Model, cf: CFrame, rng: Random)
	-- cf is the centre of the lower cell; the door fills two cells (8 studs) of height
	local base = cf * CFrame.new(0, -2, 0)
	for _, x in { -1.7, 1.7 } do
		detail(m, { Size = Vector3.new(0.6, 8, 4), CFrame = base * CFrame.new(x, 4, 0), Material = DARK_WOOD.Material, Color = DARK_WOOD.Color })
	end
	detail(m, { Size = Vector3.new(4, 0.9, 4), CFrame = base * CFrame.new(0, 7.55, 0), Material = DARK_WOOD.Material, Color = DARK_WOOD.Color })
	detail(m, { Size = Vector3.new(4.4, 0.25, 4.4), CFrame = base * CFrame.new(0, 8.0, 0), Material = DARK_WOOD.Material, Color = DARK_WOOD.Color })
	detail(m, { Size = Vector3.new(2.8, 0.2, 4), CFrame = base * CFrame.new(0, 0.1, 0), Material = Enum.Material.Slate, Color = Color3.fromRGB(120, 116, 112) })
	-- hinged leaf: anchored hinge with welded boards so the whole leaf swings when the hinge turns
	local leaf = model("Leaf", m)
	local hingeCF = base * CFrame.new(-1.4, 3.55, 0)
	local hinge = part(leaf, { Name = "Hinge", Size = Vector3.new(0.2, 0.2, 0.2), CFrame = hingeCF, Transparency = 1, CanCollide = false, CanQuery = false })
	leaf.PrimaryPart = hinge
	local wood = Color3.fromRGB(150, 98, 60)
	local pieces = {}
	for b = 0, 3 do
		table.insert(pieces, part(leaf, {
			Size = Vector3.new(0.7, 6.9, 0.35),
			CFrame = hingeCF * CFrame.new(0.35 + b * 0.7, 0, 0),
			Material = Enum.Material.WoodPlanks,
			Color = shade(wood, rng, 0.05),
			CanQuery = false,
		}))
	end
	for _, y in { -2.4, 2.4 } do
		table.insert(pieces, part(leaf, { Size = Vector3.new(2.6, 0.3, 0.12), CFrame = hingeCF * CFrame.new(1.4, y, -0.22), Material = Enum.Material.Metal, Color = Color3.fromRGB(56, 54, 56), CanCollide = false, CanQuery = false }))
	end
	local knob = part(leaf, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.35, CFrame = hingeCF * CFrame.new(2.4, 0, -0.3), Material = Enum.Material.Metal, Color = Color3.fromRGB(200, 170, 90), CanCollide = false, CanQuery = false })
	table.insert(pieces, knob)
	for _, p in pieces do
		p.Anchored = false
		p.Massless = true
		local w = Instance.new("WeldConstraint")
		w.Part0 = hinge
		w.Part1 = p
		w.Parent = p
	end
end

local function roofPiece(m: Model, cf: CFrame, color: Color3, rng: Random)
	-- overlapping shingle courses; the lowest course overhangs the wall below as an eave
	local rows = { { -2.25, 2.0 }, { -0.85, 1.75 }, { 0.5, 1.75 }, { 1.85, 1.75 } }
	for idx, r in rows do
		detail(m, {
			Size = Vector3.new(4.36, 0.24, r[2]),
			CFrame = slopeCF(cf, r[1], 0.14 + idx * 0.015) * CFrame.Angles(math.rad(-5), 0, 0),
			Material = Enum.Material.Slate,
			Color = shade(if idx % 2 == 0 then color:Lerp(Color3.new(0, 0, 0), 0.12) else color, rng, 0.05),
		})
	end
	-- fascia board under the eave
	detail(m, { Size = Vector3.new(4.36, 0.45, 0.25), CFrame = cf * CFrame.new(0, -2.25, -2.75), Material = DARK_WOOD.Material, Color = DARK_WOOD.Color })
end

local function chimneyPiece(m: Model, cf: CFrame)
	detail(m, { Size = Vector3.new(3.3, 0.35, 3.3), CFrame = cf * CFrame.new(0, -1.2, 0), Material = Enum.Material.Slate, Color = Color3.fromRGB(110, 106, 104) })
end

function Models.buildPiece(id: string, cf: CFrame): Instance
	local def = Config.BuildById[id]
	if def.kind == "furniture" then
		return furniture(id, cf)
	end
	local m = model(id, nil)
	local rng = Random.new(math.floor(cf.X * 7 + cf.Y * 13 + cf.Z * 3))
	local color = shade(def.color, rng, 0.05)
	local root
	if def.kind == "door" then
		root = part(m, { Name = "Root", Size = Vector3.new(4, 8, 4), CFrame = cf * CFrame.new(0, 2, 0), Transparency = 1, CanCollide = false })
		doorPiece(model("Body", m), cf, rng)
	elseif def.kind == "chimney" then
		root = part(m, { Name = "Root", Size = Vector3.new(2.8, 4, 2.8), CFrame = cf, Material = Enum.Material.Brick, Color = color })
		chimneyPiece(m, cf)
	elseif def.kind == "floor" then
		-- thin boarded floor resting on the bottom of the cell; boards run along x
		root = part(m, { Name = "Root", Size = Vector3.new(4, 0.5, 4), CFrame = cf * CFrame.new(0, -1.75, 0), Material = Enum.Material.WoodPlanks, Color = color })
		for b = 0, 3 do
			detail(m, { Size = Vector3.new(4, 0.06, 0.94), CFrame = cf * CFrame.new(0, -1.48, -1.5 + b), Material = Enum.Material.WoodPlanks, Color = shade(color, rng, 0.08) })
		end
	elseif def.kind == "window" then
		root = part(m, { Name = "Root", Size = Vector3.new(4, 4, 4), CFrame = cf, Transparency = 1 })
		windowPiece(model("Body", m), cf)
	else
		root = part(m, {
			Name = "Root",
			Size = Vector3.new(4, 4, 4),
			CFrame = cf,
			Material = def.material,
			Color = if def.kind == "wedge" then color:Lerp(Color3.new(0, 0, 0), 0.35) else color,
			Transparency = def.transparency or 0,
		}, if def.kind == "wedge" then "WedgePart" else "Part")
		if def.kind == "wedge" then
			roofPiece(m, cf, color, rng)
		end
	end
	m.PrimaryPart = root
	return m
end

-- Neighbour-aware trim. ctx(di, dk, dj) returns the id and rotation of the piece in that world cell.
-- k is the piece's layer (0 = on the ground). Rebuilt whenever a neighbouring cell changes.
function Models.trim(piece: Model, id: string, cf: CFrame, r: number, k: number, ctx)
	local old = piece:FindFirstChild("Trim")
	if old then
		old:Destroy()
	end
	local t = model("Trim", nil)
	local function wallAt(di, dk, dj)
		local nid = ctx(di, dk, dj)
		return nid ~= nil and WALLS[nid] == true
	end
	local c = CFrame.new(cf.Position)
	local sides = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	if id == "Glass" or id == "Door" then
		-- openings turn to sit flush in whichever wall they were placed into
		local alongX = wallAt(1, 0, 0) or wallAt(-1, 0, 0)
		local alongZ = wallAt(0, 0, 1) or wallAt(0, 0, -1)
		local face = r
		if alongX and not alongZ and r % 2 == 1 then
			face = 0
		elseif alongZ and not alongX and r % 2 == 0 then
			face = 1
		end
		if face ~= (piece:GetAttribute("Face") or r) then
			local body = piece:FindFirstChild("Body")
			if body then
				body:Destroy()
			end
			piece:SetAttribute("Open", nil)
			local fcf = c * CFrame.Angles(0, face * math.pi / 2, 0)
			if id == "Glass" then
				windowPiece(model("Body", piece), fcf)
			else
				doorPiece(model("Body", piece), fcf, Random.new(math.floor(c.X * 7 + c.Z * 3)))
			end
		end
		piece:SetAttribute("Face", face)
	end
	if id == "Plank" or id == "Brick" or id == "Marble" then
		local style = if id == "Plank" then DARK_WOOD elseif id == "Brick" then { Material = Enum.Material.Limestone, Color = Color3.fromRGB(206, 196, 178) } else { Material = Enum.Material.Marble, Color = Color3.fromRGB(250, 249, 246) }
		-- outside corners
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				if not wallAt(sx, 0, 0) and not wallAt(0, 0, sz) then
					if id == "Brick" then
						detail(t, { Size = Vector3.new(1.5, 1.85, 1.0), CFrame = c * CFrame.new(sx * 1.37, -1, sz * 1.62), Material = style.Material, Color = style.Color })
						detail(t, { Size = Vector3.new(1.0, 1.85, 1.5), CFrame = c * CFrame.new(sx * 1.62, 1, sz * 1.37), Material = style.Material, Color = style.Color })
					else
						local w = if id == "Plank" then 0.9 else 1.0
						detail(t, { Size = Vector3.new(w, 4, w), CFrame = c * CFrame.new(sx * 1.85, 0, sz * 1.85), Material = style.Material, Color = style.Color })
					end
				end
			end
		end
		-- exposed faces: top beam / cornice and bottom plinth
		local topOpen = not wallAt(0, 1, 0)
		local bottomOpen = not wallAt(0, -1, 0)
		for _, s in sides do
			if not wallAt(s[1], 0, s[2]) then
				local along = if s[1] ~= 0 then Vector3.new(0.5, 0, 4.1) else Vector3.new(4.1, 0, 0.5)
				local out = Vector3.new(s[1], 0, s[2])
				if topOpen then
					local h = if id == "Marble" then 0.6 elseif id == "Plank" then 0.55 else 0.4
					detail(t, { Size = along + Vector3.new(0, h, 0), CFrame = c * CFrame.new(out * 1.95 + Vector3.new(0, 2 - h / 2, 0)), Material = style.Material, Color = style.Color })
				end
				if bottomOpen then
					if k == 0 and id ~= "Marble" then
						detail(t, { Size = along + Vector3.new(0, 1.0, 0), CFrame = c * CFrame.new(out * 1.97 + Vector3.new(0, -1.5, 0)), Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(122, 122, 126) })
					else
						detail(t, { Size = along + Vector3.new(0, 0.45, 0), CFrame = c * CFrame.new(out * 1.95 + Vector3.new(0, -1.78, 0)), Material = style.Material, Color = style.Color })
					end
				end
			end
		end
	elseif id == "Roof" then
		local a = r * math.pi / 2
		local back = Vector3.new(math.round(math.sin(a)), 0, math.round(math.cos(a)))
		local right = Vector3.new(math.round(math.cos(a)), 0, math.round(-math.sin(a)))
		local rcf = cf -- includes rotation
		for _, sx in { -1, 1 } do
			local nid, nr = ctx(right.X * sx, 0, right.Z * sx)
			if not (nid == "Roof" and nr == r) then
				-- verge (barge) board along the gable edge
				detail(t, { Size = Vector3.new(0.3, 0.6, 6.1), CFrame = slopeCF(rcf, 0, 0.2) * CFrame.new(sx * 2.2, 0, -0.2), Material = DARK_WOOD.Material, Color = DARK_WOOD.Color })
			end
		end
		local bid, br = ctx(back.X, 0, back.Z)
		if bid == "Roof" and br == (r + 2) % 4 then
			detail(t, { Size = Vector3.new(4.4, 0.75, 0.75), CFrame = rcf * CFrame.new(0, 2.02, 2) * CFrame.Angles(math.rad(45), 0, 0), Material = Enum.Material.Slate, Color = Color3.fromRGB(70, 44, 38) })
		end
	elseif id == "Chimney" then
		if ctx(0, 1, 0) ~= "Chimney" then
			detail(t, { Size = Vector3.new(3.5, 0.5, 3.5), CFrame = c * CFrame.new(0, 2.25, 0), Material = Enum.Material.Slate, Color = Color3.fromRGB(92, 88, 86) })
			local pot = detail(t, { Size = Vector3.new(1.4, 0.9, 1.4), CFrame = c * CFrame.new(0, 2.9, 0), Material = Enum.Material.Brick, Color = Color3.fromRGB(150, 90, 70) })
			local smoke = Instance.new("ParticleEmitter")
			smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
			smoke.Color = ColorSequence.new(Color3.fromRGB(220, 220, 224))
			smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
			smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3.5) })
			smoke.Lifetime = NumberRange.new(3, 5)
			smoke.Rate = 3
			smoke.Speed = NumberRange.new(2, 3)
			smoke.SpreadAngle = Vector2.new(10, 10)
			smoke.Acceleration = Vector3.new(1, 0.4, 0)
			smoke.EmissionDirection = Enum.NormalId.Top
			smoke.Parent = pot
		end
	end
	if #t:GetChildren() > 0 then
		t.Parent = piece
	else
		t:Destroy()
	end
end

-- Swings a door piece open or shut. Returns the new state.
function Models.toggleDoor(piece: Model): boolean
	local leaf = piece:FindFirstChild("Leaf", true)
	if not leaf or not leaf.PrimaryPart then
		return false
	end
	local hinge = leaf.PrimaryPart
	local closed = hinge:GetAttribute("Closed") or hinge.CFrame
	hinge:SetAttribute("Closed", closed)
	local open = not piece:GetAttribute("Open")
	piece:SetAttribute("Open", open)
	local goal = if open then closed * CFrame.Angles(0, math.rad(100), 0) else closed
	game:GetService("TweenService"):Create(hinge, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = goal }):Play()
	for _, p in leaf:GetChildren() do
		if p:IsA("BasePart") and p ~= hinge and p.Size.Y > 6 then
			p.CanCollide = not open
		end
	end
	return open
end

---------------------------------------------------------------------------------------------------
-- Island set pieces.
-- The fishing pool's centre relative to the dock's start, and its radius (IslandService fills it with water).
Models.DockPool = Vector3.new(22, -9, 0)
Models.DockPoolRadius = 9

function Models.dock(parent: Instance, cf: CFrame, length: number)
	local m = model("Dock", nil)
	local plank = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(140, 100, 66) }
	local post = { Material = Enum.Material.Wood, Color = Color3.fromRGB(86, 62, 44) }
	local n = math.floor(length / 1.1)
	local rng = Random.new(length * 17)
	for i = 0, n do
		part(m, {
			Size = Vector3.new(1.0, 0.35, 5),
			CFrame = cf * CFrame.new(i * 1.1, 0, 0) * CFrame.Angles(0, rnd(rng, -0.03, 0.03), 0),
			Material = plank.Material,
			Color = shade(plank.Color, rng, 0.06),
		})
	end
	for i = 0, math.floor(length / 5) do
		for _, z in { -2.4, 2.4 } do
			local top = (cf * CFrame.new(i * 5, 1.2, z)).Position
			limb(m, top - Vector3.new(0, 6, 0), top, 0.3, post)
		end
	end
	limb(m, (cf * CFrame.new(0, 1.1, -2.4)).Position, (cf * CFrame.new(length, 1.1, -2.4)).Position, 0.12, post)
	limb(m, (cf * CFrame.new(0, 1.1, 2.4)).Position, (cf * CFrame.new(length, 1.1, 2.4)).Position, 0.12, post)
	-- mist billowing below the end of the dock: the fishing spot in the cloud sea
	local mist = part(m, { Name = "Mist", Size = Vector3.new(14, 1, 14), CFrame = cf * CFrame.new(length + 4, -8, 0), Transparency = 1, CanCollide = false, CanQuery = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Rate = 6
	pe.Lifetime = NumberRange.new(5, 8)
	pe.Speed = NumberRange.new(0.3, 0.8)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 10) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255))
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-8, 8)
	pe.Parent = mist
	-- billows of cloud cup the pool of cloud water below the dock's end: a rim of puffs half sunk in
	-- the water and a soft belly underneath, so the pool reads as a cloud holding water
	local pool = cf * CFrame.new(Models.DockPool)
	local R = Models.DockPoolRadius
	local cloud = { Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false }
	for k = 0, 17 do
		local a = k / 18 * math.pi * 2 + rnd(rng, -0.1, 0.1)
		local rr = R + rnd(rng, 0.2, 1.4)
		local c = blob(m, pool * CFrame.new(math.cos(a) * rr, rnd(rng, 1.4, 2.4), math.sin(a) * rr), Vector3.new(rnd(rng, 4.5, 7), rnd(rng, 2.6, 3.8), rnd(rng, 4, 6)), cloud)
		c.Color = Color3.fromRGB(244, 247, 255):Lerp(Color3.fromRGB(214, 226, 246), rng:NextNumber() * 0.6)
	end
	for k = 0, 6 do
		local a = k / 7 * math.pi * 2
		local d = if k == 0 then 0 else R * 0.55
		local c = blob(m, pool * CFrame.new(math.cos(a) * d, -3.5 - rnd(rng, 0, 2), math.sin(a) * d), Vector3.new(rnd(rng, 9, 13), rnd(rng, 5, 7), rnd(rng, 9, 13)), cloud)
		c.Color = Color3.fromRGB(226, 234, 250):Lerp(Color3.fromRGB(190, 204, 232), rng:NextNumber() * 0.5)
	end
	local spot = part(m, { Name = "FishSpot", Size = Vector3.new(2, 3, 5), CFrame = cf * CFrame.new(length - 1, 1.5, 0), Transparency = 1, CanCollide = false })
	m.PrimaryPart = spot
	m.Parent = parent
	return m
end

-- opts (all optional): stripes = { colour, colour } for the awning, sign = text, crates = false
-- to leave the counter bare
-- Market stall: a timber booth under a puffed, striped canopy. Turned posts on stone footings, a
-- plank deck, a planked counter with a rounded top and a scalloped cloth drape, a framed sign
-- hung on chains, two lanterns, a back shelf of jars and sacks, a stool, and a barrel, sack and
-- crates beside it. Front is -Z. Keeps the "Counter" (PrimaryPart) and "Sign" parts other code uses.
function Models.stall(parent: Instance, cf: CFrame, opts: { [string]: any }?)
	opts = opts or {}
	local m = model("Market", nil)
	local rng = Random.new(5)
	local woodC = Color3.fromRGB(150, 106, 68)
	local darkC = Color3.fromRGB(96, 68, 48)
	local trimC = Color3.fromRGB(72, 50, 36)
	local ironC = Color3.fromRGB(52, 50, 54)
	local stripes = opts.stripes or { Color3.fromRGB(214, 84, 72), Color3.fromRGB(246, 236, 214) }
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	local function pos(x: number, y: number, z: number): Vector3
		return (cf * CFrame.new(x, y, z)).Position
	end
	-- a box spanning two points, w wide (sideways, level) and t thick
	local function slab(a: Vector3, b: Vector3, w: number, t: number, props)
		local len = (b - a).Magnitude
		local q = part(m, props)
		q.Size = Vector3.new(w, t, len)
		q.CFrame = CFrame.lookAt((a + b) / 2, b, cf.UpVector)
		return q
	end
	local function deco(q)
		q.CanCollide = false
		q.CastShadow = false
		return q
	end
	local function wood(c: Color3?, mat: Enum.Material?)
		return { Material = mat or Enum.Material.Wood, Color = shade(c or woodC, rng, 0.06) }
	end

	-- the deck the trader stands on, sunk so a slope in the paving never leaves it hovering
	for k = 0, 5 do
		part(m, { Size = Vector3.new(7.6, 1, 0.34), CFrame = at(0, -0.35, 1.32 + k * 0.36), Material = Enum.Material.WoodPlanks, Color = shade(Color3.fromRGB(128, 92, 60), rng, 0.07) })
	end

	-- posts: stone footing, turned shaft, iron bands. Front posts are lower so the canopy sheds forward
	local tops = { [-1.35] = 7.25, [2.9] = 7.8 }
	for _, x in { -3.5, 3.5 } do
		for z, top in tops do
			part(m, { Size = Vector3.new(0.62, 1.2, 0.62), CFrame = at(x, -0.3, z), Material = Enum.Material.Slate, Color = shade(Color3.fromRGB(128, 124, 118), rng, 0.05) })
			limb(m, pos(x, -0.5, z), pos(x, top, z), 0.2, wood(darkC))
			for _, y in { 0.45, 3.4, top - 0.45 } do
				deco(limb(m, pos(x, y - 0.07, z), pos(x, y + 0.07, z), 0.24, { Material = Enum.Material.Metal, Color = ironC }))
			end
			-- knee brace from the post up to the side rail
			local dz = if z < 0 then 0.9 else -0.9
			local railY = 7.1 + (7.75 - 7.1) * ((z + dz) + 1.35) / 4.25
			deco(slab(pos(x, top - 1.1, z), pos(x, railY - 0.12, z + dz), 0.16, 0.16, wood(darkC)))
		end
	end
	-- the frame the canopy rests on
	slab(pos(-3.7, 7.1, -1.35), pos(3.7, 7.1, -1.35), 0.3, 0.3, wood(darkC)).Name = "FrontBeam"
	slab(pos(-3.7, 7.75, 2.9), pos(3.7, 7.75, 2.9), 0.3, 0.3, wood(darkC))
	for _, x in { -3.5, 3.5 } do
		slab(pos(x, 7.1, -1.55), pos(x, 7.75, 3.1), 0.26, 0.26, wood(darkC))
	end

	-- the canopy: stripes running front to back, puffed up a little in the middle
	local function canopyY(z: number): number
		local t = (z - 3.3) / (-1.9 - 3.3)
		return 7.95 + (7.15 - 7.95) * t + 0.22 * math.sin(math.pi * t)
	end
	local zs = { 3.3, 2.0, 0.7, -0.6, -1.9 }
	for k = 0, 7 do
		local x = -3.5 + k
		local c = stripes[(k % 2) + 1]
		for s = 1, #zs - 1 do
			deco(slab(pos(x, canopyY(zs[s]) + 0.1, zs[s]), pos(x, canopyY(zs[s + 1]) + 0.1, zs[s + 1] - 0.02), 1.0, 0.1, { Material = Enum.Material.Fabric, Color = c }))
		end
		-- front valance: a band and a rounded scallop under each stripe
		deco(part(m, { Size = Vector3.new(1.0, 0.5, 0.06), CFrame = at(x, 6.92, -1.92), Material = Enum.Material.Fabric, Color = c }))
		deco(blob(m, at(x, 6.67, -1.92), Vector3.new(0.98, 0.56, 0.05), { Material = Enum.Material.Fabric, Color = c }))
	end
	-- side valances follow the canopy's slope
	for _, x in { -4.03, 4.03 } do
		for s = 1, #zs - 1 do
			for h = 0, 1 do
				local z0 = zs[s] + (zs[s + 1] - zs[s]) * h / 2
				local z1 = zs[s] + (zs[s + 1] - zs[s]) * (h + 1) / 2
				local zm = (z0 + z1) / 2
				local c = stripes[((s * 2 + h) % 2) + 1]
				local y = canopyY(zm)
				deco(slab(pos(x, canopyY(z0) - 0.2, z0), pos(x, canopyY(z1) - 0.2, z1), 0.06, 0.5, { Material = Enum.Material.Fabric, Color = c }))
				deco(blob(m, at(x, y - 0.45, zm) * CFrame.Angles(0, math.rad(90), 0), Vector3.new(math.abs(z1 - z0) - 0.02, 0.5, 0.05), { Material = Enum.Material.Fabric, Color = c }))
			end
		end
	end
	-- gold rope along the canopy's front edge
	local ropeC = Color3.fromRGB(214, 172, 90)
	deco(limb(m, pos(-4.05, 7.17, -1.95), pos(4.05, 7.17, -1.95), 0.06, { Material = Enum.Material.Fabric, Color = ropeC }))
	for _, x in { -4.05, 4.05 } do
		deco(limb(m, pos(x, canopyY(-1.9) + 0.02, -1.95), pos(x, canopyY(3.3) + 0.02, 3.3), 0.06, { Material = Enum.Material.Fabric, Color = ropeC }))
		deco(blob(m, at(x, 6.95, -1.95), Vector3.new(0.22, 0.34, 0.22), { Material = Enum.Material.Fabric, Color = ropeC })) -- tassel
	end

	-- the counter: plinth, body, planked front, corner posts, a thick rounded top
	part(m, { Size = Vector3.new(7.2, 0.5, 2.4), CFrame = at(0, -0.05, 0), Material = Enum.Material.Wood, Color = trimC })
	local counter = part(m, { Name = "Counter", Size = Vector3.new(6.8, 2.8, 2.0), CFrame = at(0, 1.55, 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(120, 86, 56) })
	for k = 0, 8 do
		deco(part(m, { Size = Vector3.new(0.72, 2.7, 0.12), CFrame = at(-3.04 + k * 0.76, 1.55, -1.04), Material = Enum.Material.Wood, Color = shade(woodC, rng, 0.08) }))
	end
	deco(part(m, { Size = Vector3.new(7.0, 0.22, 0.1), CFrame = at(0, 0.55, -1.12), Material = Enum.Material.Wood, Color = darkC }))
	for _, x in { -3.45, 3.45 } do
		for _, z in { -1.0, 1.0 } do
			part(m, { Size = Vector3.new(0.3, 2.9, 0.3), CFrame = at(x, 1.6, z), Material = Enum.Material.Wood, Color = darkC })
		end
	end
	part(m, { Name = "CounterTop", Size = Vector3.new(7.4, 0.25, 2.5), CFrame = at(0, 3.125, 0), Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 78, 52) })
	deco(limb(m, pos(-3.7, 3.125, -1.25), pos(3.7, 3.125, -1.25), 0.125, { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 78, 52) }))
	-- a striped drape under the counter's lip, scalloped like the canopy
	for k = 0, 6 do
		local c = stripes[(k % 2) + 1]
		deco(part(m, { Size = Vector3.new(1.0, 0.38, 0.04), CFrame = at(-3.0 + k, 2.8, -1.17), Material = Enum.Material.Fabric, Color = c }))
		deco(blob(m, at(-3.0 + k, 2.6, -1.17), Vector3.new(0.96, 0.48, 0.04), { Material = Enum.Material.Fabric, Color = c }))
	end

	-- produce crates on the counter (market stalls; trader stalls show their own goods)
	for k, c in if opts.crates == false then {} else { Color3.fromRGB(232, 200, 110), Color3.fromRGB(170, 190, 255), Color3.fromRGB(255, 150, 60) } do
		local cc = at(-2.4 + (k - 1) * 2.4, 3.7, 0.1) * CFrame.Angles(0, math.rad(rnd(rng, -6, 6)), 0)
		part(m, { Size = Vector3.new(1.6, 0.9, 1.3), CFrame = cc, Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(170, 124, 80) })
		for _, dz in { -0.66, 0.66 } do
			deco(part(m, { Size = Vector3.new(1.66, 0.14, 0.06), CFrame = cc * CFrame.new(0, 0.38, dz), Material = Enum.Material.Wood, Color = darkC }))
			deco(part(m, { Size = Vector3.new(1.66, 0.14, 0.06), CFrame = cc * CFrame.new(0, -0.1, dz), Material = Enum.Material.Wood, Color = darkC }))
		end
		for _ = 1, 7 do
			deco(part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * rnd(rng, 0.42, 0.56), CFrame = cc * CFrame.new(rnd(rng, -0.55, 0.55), 0.5 + rnd(rng, 0, 0.12), rnd(rng, -0.4, 0.4)), Color = shade(c, rng, 0.1) }))
		end
	end

	-- the sign, framed and hung on two chains from the front beam
	local board = part(m, { Name = "Sign", Size = Vector3.new(5, 1.3, 0.2), CFrame = at(0, 5.75, -1.35), Material = Enum.Material.Wood, Color = Color3.fromRGB(90, 64, 44) })
	for _, e in { { 5.28, 0.14, 0, 0.72 }, { 5.28, 0.14, 0, -0.72 }, { 0.14, 1.58, 2.57, 0 }, { 0.14, 1.58, -2.57, 0 } } do
		deco(part(m, { Size = Vector3.new(e[1], e[2], 0.28), CFrame = board.CFrame * CFrame.new(e[3], e[4], 0), Material = Enum.Material.Wood, Color = trimC }))
	end
	for _, x in { -2.0, 2.0 } do
		deco(limb(m, pos(x, 6.47, -1.35), pos(x, 6.97, -1.35), 0.035, { Material = Enum.Material.Metal, Color = ironC }))
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.PixelsPerStud = 40
	sg.Parent = board
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = opts.sign or "MARKET"
	t.TextScaled = true
	t.Font = Enum.Font.Fantasy
	t.TextColor3 = Color3.fromRGB(255, 230, 170)
	t.Parent = sg

	-- two lanterns hanging either side of the sign
	for _, x in { -2.95, 2.95 } do
		deco(limb(m, pos(x, 6.3, -1.35), pos(x, 6.97, -1.35), 0.03, { Material = Enum.Material.Metal, Color = ironC }))
		deco(limb(m, pos(x, 6.18, -1.35), pos(x, 6.32, -1.35), 0.21, { Material = Enum.Material.Metal, Color = ironC }))
		local glass = deco(limb(m, pos(x, 5.7, -1.35), pos(x, 6.18, -1.35), 0.16, { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 196, 110), Transparency = 0.1 }))
		deco(limb(m, pos(x, 5.62, -1.35), pos(x, 5.72, -1.35), 0.2, { Material = Enum.Material.Metal, Color = ironC }))
		deco(part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.14, CFrame = at(x, 6.38, -1.35), Material = Enum.Material.Metal, Color = ironC }))
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 120)
		light.Range = 9
		light.Brightness = 0.8
		light.Shadows = false
		light.Parent = glass
	end

	-- a shelf across the back: jars, pots and little sacks
	for _, y in { 3.9, 5.3 } do
		part(m, { Size = Vector3.new(6.8, 0.14, 0.62), CFrame = at(0, y, 2.6), Material = Enum.Material.Wood, Color = shade(woodC, rng, 0.05) })
		for _, x in { -3.2, 0, 3.2 } do
			deco(slab(pos(x, y - 0.5, 2.86), pos(x, y - 0.07, 2.4), 0.12, 0.12, wood(darkC)))
		end
		local x = -3.0
		while x < 2.9 do
			local kind = rng:NextInteger(1, 3)
			if kind == 1 then -- a glass jar with a cork
				local r, h = rnd(rng, 0.15, 0.22), rnd(rng, 0.38, 0.6)
				deco(limb(m, pos(x + r, y + 0.07, 2.6), pos(x + r, y + 0.07 + h, 2.6), r, { Material = Enum.Material.Glass, Transparency = 0.3, Color = shade(Color3.fromRGB(150, 200, 170), rng, 0.3) }))
				deco(limb(m, pos(x + r, y + 0.07 + h, 2.6), pos(x + r, y + 0.17 + h, 2.6), r * 0.6, { Material = Enum.Material.Wood, Color = Color3.fromRGB(180, 140, 96) }))
				x += r * 2 + 0.18
			elseif kind == 2 then -- a clay pot
				local r = rnd(rng, 0.2, 0.28)
				deco(blob(m, at(x + r, y + 0.07 + r * 0.9, 2.6), Vector3.new(r * 2, r * 1.9, r * 2), { Material = Enum.Material.Slate, Color = shade(Color3.fromRGB(176, 98, 66), rng, 0.08) }))
				deco(limb(m, pos(x + r, y + r * 1.7, 2.6), pos(x + r, y + r * 1.7 + 0.12, 2.6), r * 0.55, { Material = Enum.Material.Slate, Color = Color3.fromRGB(160, 88, 60) }))
				x += r * 2 + 0.2
			else -- a little sack
				deco(blob(m, at(x + 0.26, y + 0.3, 2.6), Vector3.new(0.52, 0.56, 0.46), { Material = Enum.Material.Fabric, Color = shade(Color3.fromRGB(184, 160, 118), rng, 0.08) }))
				x += 0.7
			end
		end
	end
	-- the trader's stool
	local sc = at(1.7, 0, 1.9)
	deco(limb(m, (sc * CFrame.new(0, 1.12, 0)).Position, (sc * CFrame.new(0, 1.24, 0)).Position, 0.38, wood(woodC)))
	for a = 0, 2 do
		local ang = a * math.pi * 2 / 3
		deco(limb(m, (sc * CFrame.new(math.cos(ang) * 0.36, -0.2, math.sin(ang) * 0.36)).Position, (sc * CFrame.new(math.cos(ang) * 0.2, 1.14, math.sin(ang) * 0.2)).Position, 0.06, wood(darkC)))
	end

	-- beside the stall: a hooped barrel of apples, a grain sack and stacked crates
	local bc = at(4.6, 0, 0.3)
	limb(m, (bc * CFrame.new(0, -0.3, 0)).Position, (bc * CFrame.new(0, 1.55, 0)).Position, 0.58, wood(Color3.fromRGB(140, 98, 60), Enum.Material.WoodPlanks))
	limb(m, (bc * CFrame.new(0, 0.3, 0)).Position, (bc * CFrame.new(0, 0.95, 0)).Position, 0.64, wood(Color3.fromRGB(140, 98, 60), Enum.Material.WoodPlanks))
	for _, y in { 0.12, 0.62, 1.32 } do
		deco(limb(m, (bc * CFrame.new(0, y - 0.05, 0)).Position, (bc * CFrame.new(0, y + 0.05, 0)).Position, if y == 0.62 then 0.67 else 0.61, { Material = Enum.Material.Metal, Color = ironC }))
	end
	for _ = 1, 6 do
		deco(part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * rnd(rng, 0.3, 0.36), CFrame = bc * CFrame.new(rnd(rng, -0.3, 0.3), 1.62, rnd(rng, -0.3, 0.3)), Color = shade(Color3.fromRGB(200, 56, 48), rng, 0.08) }))
	end
	local sk = at(-4.45, 0, -0.1)
	blob(m, sk * CFrame.new(0, 0.5, 0), Vector3.new(1.05, 1.25, 0.9), { Material = Enum.Material.Fabric, Color = Color3.fromRGB(180, 156, 112) })
	deco(limb(m, (sk * CFrame.new(0, 1.05, 0)).Position, (sk * CFrame.new(0, 1.18, 0)).Position, 0.22, { Material = Enum.Material.Fabric, Color = Color3.fromRGB(120, 96, 64) }))
	deco(blob(m, sk * CFrame.new(0, 1.3, 0), Vector3.new(0.5, 0.32, 0.44), { Material = Enum.Material.Fabric, Color = Color3.fromRGB(180, 156, 112) }))
	for n = 0, 1 do
		local cc = at(-4.5, 0.55 + n * 1.1, 2.1) * CFrame.Angles(0, math.rad(n * 17 - 4), 0)
		part(m, { Size = Vector3.new(1.2, 1.1, 1.2), CFrame = cc, Material = Enum.Material.WoodPlanks, Color = shade(Color3.fromRGB(170, 124, 80), rng, 0.06) })
		for _, dy in { -0.42, 0.42 } do
			deco(part(m, { Size = Vector3.new(1.26, 0.14, 1.26), CFrame = cc * CFrame.new(0, dy, 0), Material = Enum.Material.Wood, Color = darkC }))
		end
	end

	m.PrimaryPart = counter
	m.Parent = parent
	return m
end

function Models.heart(parent: Instance, cf: CFrame)
	local m = model("IslandHeart", nil)
	local stone = { Material = Enum.Material.Slate, Color = Color3.fromRGB(120, 124, 136) }
	limb(m, (cf * CFrame.new(0, -0.5, 0)).Position, (cf * CFrame.new(0, 0.7, 0)).Position, 2.6, stone)
	limb(m, (cf * CFrame.new(0, 0.7, 0)).Position, (cf * CFrame.new(0, 3.2, 0)).Position, 1.5, stone)
	limb(m, (cf * CFrame.new(0, 3.2, 0)).Position, (cf * CFrame.new(0, 3.8, 0)).Position, 2.0, stone)
	for k = 1, 4 do
		local ang = k * math.pi / 2 + math.pi / 4
		local p = cf * CFrame.new(math.cos(ang) * 2.2, 2.2, math.sin(ang) * 2.2)
		part(m, { Size = Vector3.new(0.5, 3.2, 0.5), CFrame = CFrame.new(p.Position) * CFrame.Angles(0, -ang, math.rad(-12)), Material = Enum.Material.Glass, Color = Color3.fromRGB(130, 215, 255), Transparency = 0.2 }, "WedgePart")
	end
	local gem = part(m, { Name = "Gem", Size = Vector3.new(1.8, 1.8, 1.8), CFrame = cf * CFrame.new(0, 6, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 210, 255), CanCollide = false })
	gem:SetAttribute("Spin", true)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(130, 210, 255)
	l.Range = 16
	l.Brightness = 1.5
	l.Parent = gem
	local hit = part(m, { Name = "Hitbox", Size = Vector3.new(5, 8, 5), CFrame = cf * CFrame.new(0, 4, 0), Transparency = 1, CanCollide = false })
	m.PrimaryPart = hit
	m.Parent = parent
	return m
end

function Models.signpost(parent: Instance, cf: CFrame, text: string)
	local m = model("Signpost", nil)
	local post = { Material = Enum.Material.Wood, Color = Color3.fromRGB(96, 68, 48) }
	limb(m, (cf * CFrame.new(-2.2, 0, 0)).Position, (cf * CFrame.new(-2.2, 4.6, 0)).Position, 0.22, post)
	limb(m, (cf * CFrame.new(2.2, 0, 0)).Position, (cf * CFrame.new(2.2, 4.6, 0)).Position, 0.22, post)
	local board = part(m, { Size = Vector3.new(5, 1.6, 0.3), CFrame = cf * CFrame.new(0, 3.7, 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 106, 68) })
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.PixelsPerStud = 40
		sg.Parent = board
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, -16, 1, -8)
		t.Position = UDim2.fromOffset(8, 4)
		t.BackgroundTransparency = 1
		t.Text = text
		t.TextScaled = true
		t.Font = Enum.Font.Fantasy
		t.TextColor3 = Color3.fromRGB(60, 38, 24)
		t.Parent = sg
	end
	m.Parent = parent
	return m
end

function Models.penFence(parent: Instance, center: Vector3, radius: number)
	local m = model("Pen", nil)
	local post = { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 80, 56) }
	local n = 14
	local prevTop
	for i = 0, n do
		local ang = i / n * math.pi * 2
		local p = center + Vector3.new(math.cos(ang) * radius, 0, math.sin(ang) * radius)
		local skip = i == 3 -- leave a gate gap
		if i < n then
			limb(m, p - Vector3.new(0, 0.6, 0), p + Vector3.new(0, 2.6, 0), 0.22, post)
		end
		if prevTop and not skip then
			limb(m, prevTop, p + Vector3.new(0, 2.2, 0), 0.12, post)
			limb(m, prevTop - Vector3.new(0, 1.1, 0), p + Vector3.new(0, 1.1, 0), 0.12, post)
		end
		prevTop = p + Vector3.new(0, 2.2, 0)
	end
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Stage 2: workbench, weapons, enemies, raid set pieces.
local IRON = { Material = Enum.Material.Metal, Color = Color3.fromRGB(70, 72, 78) }

function Models.workbench(parent: Instance, cf: CFrame)
	local m = model("Workbench", nil)
	local top = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(156, 112, 72) }
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	part(m, { Size = Vector3.new(6.4, 0.6, 3.2), CFrame = at(0, 3.1, 0), Material = top.Material, Color = top.Color })
	for _, x in { -2.8, 2.8 } do
		for _, z in { -1.2, 1.2 } do
			limb(m, at(x, 0, z).Position, at(x, 2.85, z).Position, 0.24, DARK_WOOD)
		end
		limb(m, at(x, 0.9, -1.2).Position, at(x, 0.9, 1.2).Position, 0.14, DARK_WOOD)
	end
	part(m, { Size = Vector3.new(5.4, 0.3, 2.4), CFrame = at(0, 0.9, 0), Material = top.Material, Color = Color3.fromRGB(132, 94, 60) })
	-- stacked planks on the lower shelf
	for i = 0, 2 do
		part(m, { Size = Vector3.new(3.6, 0.25, 0.7), CFrame = at(-0.6 + i * 0.15, 1.18 + i * 0.26, -0.4 + i * 0.35) * CFrame.Angles(0, math.rad(4 * i), 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(176, 130, 84) })
	end
	-- vise on the corner
	part(m, { Size = Vector3.new(0.8, 0.7, 0.9), CFrame = at(2.6, 3.75, -0.9), Material = IRON.Material, Color = IRON.Color })
	limb(m, at(2.6, 3.8, -1.45).Position, at(2.6, 3.8, -2.0).Position, 0.06, IRON)
	-- hammer and saw lying on the top
	limb(m, at(-1.8, 3.5, 0.6).Position, at(-0.4, 3.5, 0.9).Position, 0.08, DARK_WOOD)
	part(m, { Size = Vector3.new(0.35, 0.35, 0.9), CFrame = at(-0.35, 3.55, 0.92) * CFrame.Angles(0, math.rad(12), 0), Material = IRON.Material, Color = IRON.Color })
	part(m, { Size = Vector3.new(1.9, 0.06, 0.55), CFrame = at(0.9, 3.43, -0.4) * CFrame.Angles(0, math.rad(-20), 0), Material = Enum.Material.Metal, Color = Color3.fromRGB(180, 184, 190) })
	part(m, { Size = Vector3.new(0.5, 0.2, 0.6), CFrame = at(1.85, 3.47, -0.75) * CFrame.Angles(0, math.rad(-20), 0), Material = Enum.Material.Wood, Color = Color3.fromRGB(120, 70, 40) })
	-- anvil on a stump beside the bench
	limb(m, at(4.6, -0.3, 0).Position, at(4.6, 1.8, 0).Position, 0.85, { Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 78, 52) })
	part(m, { Size = Vector3.new(1.6, 0.5, 0.9), CFrame = at(4.6, 2.05, 0), Material = IRON.Material, Color = Color3.fromRGB(58, 60, 66) })
	part(m, { Size = Vector3.new(0.9, 0.6, 0.7), CFrame = at(4.6, 2.6, 0), Material = IRON.Material, Color = Color3.fromRGB(58, 60, 66) })
	part(m, { Size = Vector3.new(0.7, 0.6, 2.2), CFrame = at(5.3, 2.6, 0) * CFrame.Angles(0, math.rad(90), 0), Material = IRON.Material, Color = Color3.fromRGB(58, 60, 66) }, "WedgePart")
	part(m, { Size = Vector3.new(2.0, 0.4, 0.9), CFrame = at(4.4, 3.1, 0), Material = IRON.Material, Color = Color3.fromRGB(64, 66, 72) })
	local root = part(m, { Name = "Root", Size = Vector3.new(7, 4, 4), CFrame = at(0.8, 2, 0), Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	m.Parent = parent
	return m
end

-- A hand-held weapon: Handle (the grip) with welded parts. The blade points along the Handle's +Y.
local function seq(...)
	local pts = { ... }
	local kps = {}
	for i, v in pts do
		table.insert(kps, NumberSequenceKeypoint.new((i - 1) / (#pts - 1), v))
	end
	return NumberSequence.new(kps)
end
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
-- Signature looks for the special blades (see Models.weapon)
local SIGNATURE = {
	StormBlade = {
		-- blue-black: dark void smoke bleeding off the blade, shot through with electric arcs
		trail = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 200, 255)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(60, 110, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 24, 70)) }),
		shadow = ColorSequence.new(Color3.fromRGB(6, 8, 20), Color3.fromRGB(18, 20, 50)),
		trailLight = 0.9,
		trailLife = 0.24,
		light = Color3.fromRGB(70, 120, 255),
		emitters = {
			{ props = { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(16, 18, 44), Color3.fromRGB(4, 4, 10)), LightEmission = 0, LightInfluence = 0.2, Size = seq(0.25, 0.7, 1.0), Transparency = seq(0.6, 0.35, 1), Lifetime = NumberRange.new(0.5, 0.9), Rate = 22, Speed = NumberRange.new(0.2, 0.6), Acceleration = Vector3.new(0, 1.8, 0), RotSpeed = NumberRange.new(-90, 90), Rotation = NumberRange.new(0, 360) } },
			{ props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(190, 220, 255), Color3.fromRGB(50, 90, 255)), LightEmission = 1, Size = seq(0.35, 0.1, 0), Lifetime = NumberRange.new(0.08, 0.2), Rate = 10, Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(180, 180) } },
			{ locked = true, props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(90, 140, 255)), LightEmission = 1, Size = seq(0.18, 0.12, 0), Transparency = seq(0.2, 0.5, 1), Lifetime = NumberRange.new(0.4, 0.7), Rate = 6, Speed = NumberRange.new(0) } },
		},
	},
	Voidrend = {
		-- the abyss itself: black smoke pours off the blade and sinks, blue motes orbit it, and every
		-- swing leaves a black wake under an abyss-blue edge
		trail = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(170, 190, 255)), ColorSequenceKeypoint.new(0.25, Color3.fromRGB(70, 100, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 10, 30)) }),
		shadow = ColorSequence.new(Color3.fromRGB(0, 0, 0), Color3.fromRGB(10, 10, 26)),
		trailLight = 1,
		trailLife = 0.3,
		light = Color3.fromRGB(60, 90, 255),
		emitters = {
			{ props = { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(8, 8, 18), Color3.fromRGB(0, 0, 0)), LightEmission = 0, LightInfluence = 0.1, Size = seq(0.3, 0.9, 1.3), Transparency = seq(0.45, 0.3, 1), Lifetime = NumberRange.new(0.7, 1.2), Rate = 30, Speed = NumberRange.new(0.2, 0.5), Acceleration = Vector3.new(0, -1.2, 0), RotSpeed = NumberRange.new(-60, 60), Rotation = NumberRange.new(0, 360) } },
			{ props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(150, 180, 255), Color3.fromRGB(40, 60, 220)), LightEmission = 1, Size = seq(0.22, 0.14, 0), Lifetime = NumberRange.new(0.6, 1.1), Rate = 9, Speed = NumberRange.new(0.3, 0.8), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, 0.6, 0) } },
			{ locked = true, props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(60, 90, 255)), LightEmission = 1, Size = seq(0.3, 0.18, 0), Transparency = seq(0.3, 0.6, 1), Lifetime = NumberRange.new(0.5, 0.8), Rate = 5, Speed = NumberRange.new(0) } },
		},
	},
	GaleBlade = {
		-- a blade of bottled wind: pale streaks peel off it and curl away
		trail = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(170, 245, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 226, 150)) }),
		trailLight = 0.8,
		trailLife = 0.26,
		light = Color3.fromRGB(180, 245, 255),
		emitters = {
			{ props = { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(230, 250, 255)), LightEmission = 0.4, Size = seq(0.15, 0.5, 0.8), Transparency = seq(0.75, 0.6, 1), Lifetime = NumberRange.new(0.4, 0.7), Rate = 14, Speed = NumberRange.new(1, 2.5), SpreadAngle = Vector2.new(30, 30), Acceleration = Vector3.new(0, 0.8, 0) } },
			{ props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(255, 240, 190)), LightEmission = 1, Size = seq(0.2, 0), Lifetime = NumberRange.new(0.3, 0.6), Rate = 5, Speed = NumberRange.new(0.5, 1.5), SpreadAngle = Vector2.new(180, 180) } },
		},
	},
	GlimmerBlade = {
		trail = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 210, 255)),
		emitters = {
			{ props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(200, 240, 255)), LightEmission = 1, Size = seq(0.22, 0), Lifetime = NumberRange.new(0.4, 0.8), Rate = 4, Speed = NumberRange.new(0.2, 0.6), SpreadAngle = Vector2.new(180, 180) } },
		},
	},
	ThornCleaver = {
		trail = ColorSequence.new(Color3.fromRGB(220, 255, 180), Color3.fromRGB(70, 120, 40)),
		emitters = {
			{ props = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(170, 240, 120)), LightEmission = 0.6, Size = seq(0.14, 0.1, 0), Lifetime = NumberRange.new(1, 1.8), Rate = 5, Speed = NumberRange.new(0.2, 0.5), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -0.4, 0) } },
		},
	},
}

-- A gathering tool held in the hand: a wooden haft with a leather grip and a tiered head. The
-- handle runs along +Y like the weapons, so the same grip holds both.
local TOOL_LOOK = {
	[1] = { head = Color3.fromRGB(122, 104, 92), mat = Enum.Material.CorrodedMetal, haft = Color3.fromRGB(118, 88, 60) },
	[2] = { head = Color3.fromRGB(162, 166, 176), mat = Enum.Material.Slate, haft = Color3.fromRGB(128, 94, 62) },
	[3] = { head = Color3.fromRGB(150, 214, 245), mat = Enum.Material.Metal, haft = Color3.fromRGB(96, 70, 50), edge = Color3.fromRGB(150, 230, 255) },
	[4] = { head = Color3.fromRGB(34, 36, 60), mat = Enum.Material.Metal, haft = Color3.fromRGB(44, 40, 52), edge = Color3.fromRGB(90, 150, 255), light = true },
}
function Models.harvestTool(id: string): Model
	local def = Config.Items[id]
	local look = TOOL_LOOK[def.tier] or TOOL_LOOK[1]
	local m = model("HeldTool", nil)
	local handle = part(m, { Name = "Handle", Size = Vector3.new(0.3, 1.1, 0.3), CFrame = CFrame.new(), Material = Enum.Material.Fabric, Color = Color3.fromRGB(70, 46, 34) })
	limb(m, Vector3.new(0, -0.7, 0), Vector3.new(0, 3.3, 0), 0.12, { Material = Enum.Material.Wood, Color = look.haft })
	part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.32, CFrame = CFrame.new(0, -0.72, 0), Material = Enum.Material.Wood, Color = look.haft:Lerp(Color3.new(0, 0, 0), 0.2) })
	-- leather wraps on the grip
	for k = 0, 2 do
		part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, 0.3, 0.3), CFrame = CFrame.new(0, -0.3 + k * 0.32, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Fabric, Color = Color3.fromRGB(64, 42, 30) })
	end
	local headY = 3.05
	local metal = { Material = look.mat, Color = look.head }
	-- a collar where the head is fitted to the haft
	part(m, { Size = Vector3.new(0.4, 0.5, 0.36), CFrame = CFrame.new(0, headY, 0), Material = look.mat, Color = look.head:Lerp(Color3.new(0, 0, 0), 0.15) })
	if def.tool == "pick" then
		-- two curved, tapering picks swept down from the collar
		for s = -1, 1, 2 do
			local a = Vector3.new(0.15 * s, headY + 0.05, 0)
			local b = Vector3.new(0.85 * s, headY + 0.12, 0)
			local c = Vector3.new(1.45 * s, headY - 0.22, 0)
			limb(m, a, b, 0.13, metal)
			limb(m, b, c, 0.08, metal)
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.2, CFrame = CFrame.new(b), Material = look.mat, Color = look.head })
			if look.edge then
				limb(m, b + Vector3.new(0, 0.07, 0), c + Vector3.new(0, 0.04, 0), 0.035, { Material = Enum.Material.Neon, Color = look.edge })
			end
		end
	else
		-- a flared bit on one side, a squat poll on the other
		part(m, { Size = Vector3.new(0.75, 0.5, 0.16), CFrame = CFrame.new(0.5, headY, 0), Material = look.mat, Color = look.head })
		part(m, { Size = Vector3.new(0.16, 0.55, 0.5), CFrame = CFrame.new(0.95, headY + 0.3, 0) * CFrame.Angles(0, math.rad(90), 0), Material = look.mat, Color = look.head }, "WedgePart")
		part(m, { Size = Vector3.new(0.16, 0.55, 0.5), CFrame = CFrame.new(0.95, headY - 0.3, 0) * CFrame.Angles(math.rad(180), math.rad(90), 0), Material = look.mat, Color = look.head }, "WedgePart")
		part(m, { Size = Vector3.new(0.2, 1.15, 0.1), CFrame = CFrame.new(1.28, headY, 0), Material = look.mat, Color = look.head:Lerp(Color3.new(1, 1, 1), 0.25) })
		part(m, { Size = Vector3.new(0.36, 0.42, 0.3), CFrame = CFrame.new(-0.36, headY, 0), Material = look.mat, Color = look.head:Lerp(Color3.new(0, 0, 0), 0.1) })
		if look.edge then
			part(m, { Size = Vector3.new(0.05, 1.12, 0.12), CFrame = CFrame.new(1.4, headY, 0), Material = Enum.Material.Neon, Color = look.edge })
		end
	end
	if look.light then
		local l = Instance.new("PointLight")
		l.Color = look.edge
		l.Range = 6
		l.Brightness = 0.8
		l.Parent = handle
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.Massless = true
			if d ~= handle then
				local w = Instance.new("WeldConstraint")
				w.Part0 = handle
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	m.PrimaryPart = handle
	m:SetAttribute("Id", id)
	return m
end

function Models.weapon(id: string): Model
	local def = Config.Items[id]
	local m = model("Weapon", nil)
	local handle = part(m, { Name = "Handle", Size = Vector3.new(0.3, 1.1, 0.3), CFrame = CFrame.new(), Material = Enum.Material.Fabric, Color = Color3.fromRGB(70, 46, 34) })
	local function at(y, x, z)
		return CFrame.new(x or 0, y, z or 0)
	end
	local tipY: number? = nil
	if id == "Club" then
		handle.Material = Enum.Material.Wood
		handle.Color = Color3.fromRGB(120, 84, 54)
		limb(m, Vector3.new(0, 0.4, 0), Vector3.new(0, 2.2, 0), 0.22, { Material = Enum.Material.Wood, Color = Color3.fromRGB(132, 94, 60) })
		limb(m, Vector3.new(0, 2.0, 0), Vector3.new(0, 3.3, 0), 0.38, { Material = Enum.Material.Wood, Color = Color3.fromRGB(140, 100, 64) })
		part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.76, CFrame = at(3.3), Material = Enum.Material.Wood, Color = Color3.fromRGB(140, 100, 64) })
		for _, o in { Vector3.new(0.3, 2.7, 0.1), Vector3.new(-0.25, 3.0, -0.2) } do
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.3, CFrame = CFrame.new(o), Material = Enum.Material.Wood, Color = Color3.fromRGB(100, 72, 48) })
		end
	elseif id == "ThornCleaver" then
		-- a broad, bone-pale cleaver lashed to a dark haft with bramble, thorns down its spine and a
		-- seam of green sap glowing along the edge
		handle.Material = Enum.Material.Wood
		handle.Color = Color3.fromRGB(56, 40, 30)
		limb(m, Vector3.new(0, -0.6, 0), Vector3.new(0, 1.2, 0), 0.17, { Material = Enum.Material.Wood, Color = Color3.fromRGB(60, 44, 32) })
		part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.42, CFrame = at(-0.65), Material = Enum.Material.Wood, Color = Color3.fromRGB(80, 58, 40) })
		local bone = Color3.fromRGB(206, 196, 168)
		part(m, { Size = Vector3.new(0.95, 2.7, 0.14), CFrame = at(2.35, 0.18), Material = Enum.Material.SmoothPlastic, Color = bone })
		part(m, { Size = Vector3.new(0.14, 0.95, 0.95), CFrame = at(3.7, 0.18) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = bone }, "WedgePart").CFrame = at(4.17, 0.18) * CFrame.Angles(0, math.rad(90), 0)
		part(m, { Size = Vector3.new(0.08, 2.6, 0.16), CFrame = at(2.4, 0.66), Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 230, 110) })
		-- thorns down the back of the blade
		for k = 0, 4 do
			local y = 1.3 + k * 0.55
			limb(m, Vector3.new(-0.3, y, 0), Vector3.new(-0.62, y + 0.32, 0), 0.06, { Material = Enum.Material.Wood, Color = Color3.fromRGB(150, 126, 92) })
		end
		-- bramble lashing at the collar
		for k = 0, 3 do
			local y = 0.75 + k * 0.14
			part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.5, 0.5), CFrame = at(y) * CFrame.Angles(0, k, math.rad(90)) * CFrame.Angles(0.25, 0, 0), Material = Enum.Material.Wood, Color = Color3.fromRGB(70, 96, 50) })
		end
	else
		-- Forged blades: every tier has its own silhouette. The blade lies in the XY plane (edges on
		-- +-X, flat faces on +-Z), tapers in segments from the guard to a diamond point, and gets
		-- fancier the harder it is to forge.
		local function props(base, extra)
			local t = table.clone(base)
			for k, v in extra do
				t[k] = v
			end
			return t
		end
		-- a tapering blade body; edge = props for a bevelled cutting edge strip on both sides
		local function blade(y0, len, w0, w1, thick, body, edge, n)
			n = n or 7
			for k = 0, n - 1 do
				local tm = (k + 0.5) / n
				local w = w0 + (w1 - w0) * tm
				local y = y0 + len * tm
				part(m, props(body, { Size = Vector3.new(w, len / n + 0.03, thick), CFrame = at(y) }))
				if edge then
					for s = -1, 1, 2 do
						part(m, props(edge, { Size = Vector3.new(0.06, len / n + 0.03, thick * 0.55), CFrame = at(y, s * (w / 2 + 0.01)) }))
					end
				end
			end
			local d = w1 / math.sqrt(2)
			part(m, props(body, { Size = Vector3.new(d, d, thick * 0.9), CFrame = at(y0 + len) * CFrame.Angles(0, 0, math.rad(45)) }))
			if edge then
				-- the point's two bevels
				for s = -1, 1, 2 do
					local a = Vector3.new(s * w1 / 2, y0 + len, 0)
					local b = Vector3.new(0, y0 + len + w1 / 2 + 0.02, 0)
					part(m, props(edge, { Size = Vector3.new(0.06, (b - a).Magnitude, thick * 0.55), CFrame = CFrame.lookAt((a + b) / 2, (a + b) / 2 + Vector3.zAxis, (b - a).Unit) }))
				end
			end
			return y0 + len + w1 / 2
		end
		-- a leather-wrapped grip: one sleeve over the handle with slanted ridges where the strap overlaps
		local function wraps(color, n)
			handle.Transparency = 1
			part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.12, 0.31, 0.31), CFrame = at(0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Leather, Color = color })
			local ridge = color:Lerp(Color3.new(0, 0, 0), 0.35)
			for k = 0, (n or 4) - 1 do
				part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 0.335, 0.335), CFrame = at(-0.4 + k * 0.27) * CFrame.Angles(0.35, 0, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Leather, Color = ridge })
			end
		end
		local function light(p, color, range, bright)
			local l = Instance.new("PointLight")
			l.Color = color
			l.Range = range
			l.Brightness = bright
			l.Parent = p
		end
		if id == "StoneBlade" then
			-- knapped slate on a leather-bound grip: rough, heavy and honest
			local slate = { Material = Enum.Material.Slate, Color = Color3.fromRGB(128, 132, 140) }
			wraps(Color3.fromRGB(96, 66, 42), 4)
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.new(0.46, 0.4, 0.46), CFrame = at(-0.66), Material = Enum.Material.Slate, Color = Color3.fromRGB(104, 106, 112) })
			part(m, { Size = Vector3.new(1.2, 0.26, 0.4), CFrame = at(0.64), Material = Enum.Material.Wood, Color = Color3.fromRGB(104, 76, 50) })
			for s = -1, 1, 2 do
				part(m, { Size = Vector3.new(0.3, 0.34, 0.44), CFrame = at(0.64, s * 0.55) * CFrame.Angles(0, 0, s * 0.3), Material = Enum.Material.Slate, Color = Color3.fromRGB(110, 112, 118) })
			end
			tipY = blade(0.75, 3.0, 0.6, 0.42, 0.15, slate, { Material = Enum.Material.Slate, Color = Color3.fromRGB(176, 180, 186) }, 6)
			-- knapping chips along the edges
			for k, y in { 1.4, 2.1, 2.9, 3.4 } do
				local s = if k % 2 == 0 then 1 else -1
				part(m, { Size = Vector3.new(0.16, 0.16, 0.17), CFrame = at(y, s * 0.26) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Slate, Color = Color3.fromRGB(96, 98, 106) })
			end
		elseif id == "GlimmerBlade" then
			-- a crystal blade grown from a gilded guard; light runs up its core
			local gold = { Material = Enum.Material.Metal, Color = Color3.fromRGB(214, 180, 96) }
			wraps(Color3.fromRGB(70, 90, 140), 4)
			part(m, props(gold, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.4, CFrame = at(-0.64) }))
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.2, CFrame = at(-0.64, 0, 0.14), Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 220, 255) })
			part(m, props(gold, { Size = Vector3.new(0.6, 0.24, 0.34), CFrame = at(0.64) }))
			for s = -1, 1, 2 do
				-- quillons that curl up toward the blade
				limb(m, Vector3.new(s * 0.25, 0.64, 0), Vector3.new(s * 0.7, 0.72, 0), 0.08, gold)
				limb(m, Vector3.new(s * 0.7, 0.72, 0), Vector3.new(s * 0.82, 1.02, 0), 0.06, gold)
				part(m, props(gold, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.16, CFrame = at(1.04, s * 0.83) }))
			end
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.24, CFrame = at(0.64, 0, 0.16), Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 220, 255) })
			local crystal = { Material = Enum.Material.Glass, Color = Color3.fromRGB(170, 224, 250), Transparency = 0.18, Reflectance = 0.2 }
			tipY = blade(0.76, 3.2, 0.52, 0.3, 0.13, crystal, { Material = Enum.Material.Glass, Color = Color3.fromRGB(230, 248, 255), Transparency = 0.1 }, 7)
			local core = part(m, { Size = Vector3.new(0.07, 2.9, 0.05), CFrame = at(0.76 + 1.5), Material = Enum.Material.Neon, Color = Color3.fromRGB(150, 225, 255) })
			light(core, Color3.fromRGB(150, 220, 255), 6, 0.6)
		elseif id == "StormBlade" then
			-- blue-black steel with lightning-notched edges and two charged fullers
			local dark = { Material = Enum.Material.Metal, Color = Color3.fromRGB(26, 28, 48) }
			wraps(Color3.fromRGB(30, 32, 50), 4)
			part(m, props(dark, { Size = Vector3.new(0.34, 0.34, 0.34), CFrame = at(-0.66) * CFrame.Angles(0, 0, math.rad(45)) }))
			part(m, { Size = Vector3.new(0.12, 0.24, 0.12), CFrame = at(-0.92), Material = Enum.Material.Neon, Color = Color3.fromRGB(90, 150, 255) })
			part(m, props(dark, { Size = Vector3.new(0.62, 0.26, 0.38), CFrame = at(0.64) }))
			for s = -1, 1, 2 do
				-- swept, angular quillons with charged tips
				limb(m, Vector3.new(s * 0.26, 0.6, 0), Vector3.new(s * 0.86, 0.92, 0), 0.09, dark)
				limb(m, Vector3.new(s * 0.86, 0.92, 0), Vector3.new(s * 0.98, 1.3, 0), 0.06, dark)
				part(m, { Size = Vector3.new(0.08, 0.2, 0.08), CFrame = at(1.36, s * 0.99), Material = Enum.Material.Neon, Color = Color3.fromRGB(110, 170, 255) })
			end
			tipY = blade(0.76, 3.5, 0.58, 0.32, 0.12, props(dark, { Reflectance = 0.12 }), { Material = Enum.Material.Metal, Color = Color3.fromRGB(70, 80, 120) }, 8)
			for s = -1, 1, 2 do
				part(m, { Size = Vector3.new(0.035, 3.0, 0.13), CFrame = at(0.76 + 1.6, s * 0.12), Material = Enum.Material.Neon, Color = Color3.fromRGB(100, 160, 255) })
			end
			-- lightning notches bitten out of both edges
			for k = 0, 3 do
				local y = 1.35 + k * 0.72
				local s = if k % 2 == 0 then 1 else -1
				part(m, props(dark, { Size = Vector3.new(0.18, 0.18, 0.13), CFrame = at(y, s * 0.3) * CFrame.Angles(0, 0, math.rad(45)) }))
			end
			local core = part(m, { Size = Vector3.new(0.12, 0.3, 0.14), CFrame = at(0.64, 0, 0.14), Material = Enum.Material.Neon, Color = Color3.fromRGB(110, 170, 255) })
			light(core, Color3.fromRGB(70, 120, 255), 8, 1.2)
		elseif id == "GaleBlade" then
			-- a long pale blade on a guard of golden feathers, light as a gust
			local gold = { Material = Enum.Material.Metal, Color = Color3.fromRGB(236, 210, 120) }
			wraps(Color3.fromRGB(240, 236, 222), 4)
			part(m, props(gold, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.36, CFrame = at(-0.64) }))
			part(m, props(gold, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 0.5, 0.5), CFrame = at(-0.9) * CFrame.Angles(0, math.rad(90), 0) }))
			part(m, props(gold, { Size = Vector3.new(0.5, 0.22, 0.32), CFrame = at(0.64) }))
			for s = -1, 1, 2 do
				-- three swept feathers per side, longest on top
				for f = 0, 2 do
					local a = Vector3.new(s * 0.2, 0.58 + f * 0.05, 0)
					local b = Vector3.new(s * (0.7 + f * 0.18), 0.5 + f * 0.26, 0)
					part(m, props(gold, { Size = Vector3.new(0.14, (b - a).Magnitude, 0.06), CFrame = CFrame.lookAt((a + b) / 2, (a + b) / 2 + Vector3.zAxis, (b - a).Unit) }))
				end
			end
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.22, CFrame = at(0.64, 0, 0.15), Material = Enum.Material.Neon, Color = Color3.fromRGB(170, 245, 255) })
			tipY = blade(0.75, 3.9, 0.5, 0.26, 0.1, { Material = Enum.Material.Metal, Color = Color3.fromRGB(205, 240, 250), Reflectance = 0.22 }, { Material = Enum.Material.Metal, Color = Color3.fromRGB(255, 255, 255), Reflectance = 0.3 }, 8)
			local core = part(m, { Size = Vector3.new(0.06, 3.3, 0.11), CFrame = at(0.75 + 1.8), Material = Enum.Material.Neon, Color = Color3.fromRGB(190, 245, 255) })
			light(core, Color3.fromRGB(180, 245, 255), 8, 0.9)
		else
			-- Voidrend (and any future top blade): black voidsteel with abyss-blue edges, a guard like
			-- closing claws, and shards of the void hanging beside the blade
			local void = { Material = Enum.Material.Metal, Color = Color3.fromRGB(12, 12, 22), Reflectance = 0.1 }
			local blue = Color3.fromRGB(70, 110, 255)
			wraps(Color3.fromRGB(16, 16, 28), 4)
			part(m, props(void, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.42, CFrame = at(-0.66) }))
			part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, 0.5, 0.5), CFrame = at(-0.66) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.Neon, Color = blue })
			part(m, props(void, { Size = Vector3.new(0.64, 0.28, 0.4), CFrame = at(0.64) }))
			for s = -1, 1, 2 do
				-- claws that sweep out, then hook back toward the blade
				limb(m, Vector3.new(s * 0.26, 0.62, 0), Vector3.new(s * 0.78, 0.7, 0), 0.1, void)
				limb(m, Vector3.new(s * 0.78, 0.7, 0), Vector3.new(s * 0.92, 1.12, 0), 0.08, void)
				limb(m, Vector3.new(s * 0.92, 1.12, 0), Vector3.new(s * 0.66, 1.5, 0), 0.05, void)
				part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.1, CFrame = at(1.5, s * 0.66), Material = Enum.Material.Neon, Color = blue })
			end
			tipY = blade(0.76, 4.1, 0.64, 0.3, 0.14, void, { Material = Enum.Material.Neon, Color = blue }, 9)
			-- a rift down the middle of the blade
			part(m, { Size = Vector3.new(0.05, 3.4, 0.15), CFrame = at(0.76 + 1.95), Material = Enum.Material.Neon, Color = Color3.fromRGB(30, 50, 170) })
			-- the eye in the guard
			local eye = part(m, { Size = Vector3.new(0.3, 0.3, 0.05), CFrame = at(0.64, 0, 0.2) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Neon, Color = blue })
			light(eye, blue, 9, 1.4)
			-- void shards hanging beside the blade
			for k, o in { Vector3.new(0.72, 2.0, 0.1), Vector3.new(-0.8, 2.9, -0.1), Vector3.new(0.66, 3.8, 0) } do
				local sh = part(m, props(void, { Size = Vector3.new(0.14, 0.38 - k * 0.04, 0.1), CFrame = CFrame.new(o) * CFrame.Angles(0, k, math.rad(20 * k)) }))
				part(m, { Size = Vector3.new(0.04, sh.Size.Y * 0.8, 0.11), CFrame = sh.CFrame, Material = Enum.Material.Neon, Color = blue })
			end
		end
	end
	-- swing trail from the base of the blade to its tip
	tipY = tipY or (if id == "Club" then 3.4 elseif id == "ThornCleaver" then 4.2 else 4.2)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, if id == "Club" then 1.2 else 1.0, 0)
	a0.Parent = handle
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, tipY, 0)
	a1.Parent = handle
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	-- a plain blade leaves only a faint smear of disturbed air, brightest at the tip, gone in a blink
	trail.Lifetime = 0.11
	trail.MinLength = 0.05
	trail.LightEmission = 0
	trail.LightInfluence = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(236, 238, 240), Color3.fromRGB(200, 204, 210))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.62), NumberSequenceKeypoint.new(0.5, 0.85), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.35) })
	trail.FaceCamera = true
	trail.Enabled = false -- the client turns it on only while a swing plays
	trail.Parent = handle
	m:SetAttribute("Id", id)

	-- Signature blades carry a living aura: particles stream off an invisible sheath along the blade,
	-- and their swing leaves a two-tone trail (a dark core under a bright edge for the Storm Blade).
	local look = SIGNATURE[id]
	if look then
		local baseY = a0.Position.Y
		local sheath = part(m, { Name = "Aura", Size = Vector3.new(0.35, tipY - baseY, 0.16), CFrame = CFrame.new(0, (baseY + tipY) / 2, 0), Transparency = 1 })
		for _, e in look.emitters do
			local pe = Instance.new("ParticleEmitter")
			pe.Shape = Enum.ParticleEmitterShape.Box
			pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
			pe.LockedToPart = e.locked or false
			for k, v in e.props do
				pe[k] = v
			end
			pe.Parent = sheath
		end
		-- signature blades tint their wake, but keep it a thin, short-lived streak rather than a ribbon
		trail.Color = look.trail
		trail.LightEmission = (look.trailLight or 0.6) * 0.35
		trail.Lifetime = (look.trailLife or 0.2) * 0.6
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(0.6, 0.75), NumberSequenceKeypoint.new(1, 1) })
		if look.shadow then
			local s = trail:Clone()
			s.Name = "ShadowTrail"
			s.Color = look.shadow
			s.LightEmission = 0
			s.Lifetime = (look.trailLife or 0.2) * 0.8
			s.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
			s.Parent = handle
		end
		if look.light then
			local l = Instance.new("PointLight")
			l.Color = look.light
			l.Range = 7
			l.Brightness = 0.9
			l.Parent = sheath
		end
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.Massless = true
			if d ~= handle then
				local w = Instance.new("WeldConstraint")
				w.Part0 = handle
				w.Part1 = d
				w.Parent = d
			end
		end
	end
	m.PrimaryPart = handle
	return m
end

-- Mistling: a small, vicious storm wisp. Bruised thundercloud body, a crown of jagged dark spikes,
-- slit eyes and a fanged maw around a crackling core. scale lets packs mix runts and big ones.
function Models.mistling(parent: Instance, cf: CFrame, scale: number?)
	local rig = meshRig("Mistling", parent, cf, scale, MESH_SPECS.Mistling)
	if rig then
		return rig
	end
	local m = model("Mistling", nil)
	local rng = Random.new()
	local root = part(m, { Name = "Root", Size = Vector3.new(3, 3, 3), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local cloud = Color3.fromRGB(62, 58, 86)
	local cloudMat = Enum.Material.SmoothPlastic
	-- lumpy body, darker underneath
	blob(m, at(0, 0, 0), Vector3.new(2.7, 2.2, 2.6), { Material = cloudMat, Color = cloud })
	for _, o in { Vector3.new(1.15, 0.35, 0.4), Vector3.new(-1.15, 0.35, 0.4), Vector3.new(0.6, 0.95, 0.7), Vector3.new(-0.6, 0.95, 0.7), Vector3.new(0, 0.55, 1.1), Vector3.new(0, -0.5, 0.9) } do
		local sz = 1.3 + rng:NextNumber(0, 0.5)
		blob(m, at(o.X, o.Y, o.Z), Vector3.new(sz, sz * 0.85, sz), { Material = cloudMat, Color = shade(Color3.fromRGB(74, 70, 100), rng, 0.06) })
	end
	-- tapering storm tail
	local tailBone = bone(m, "Tail", at(0, -0.9, 0.45))
	local tail = { Vector3.new(0, -1.25, 0.6), Vector3.new(0.15, -1.95, 1.1), Vector3.new(-0.1, -2.5, 1.55), Vector3.new(0.1, -2.95, 1.95) }
	for i, o in tail do
		local sz = 1.4 - i * 0.27
		blob(tailBone, at(o.X, o.Y, o.Z), Vector3.new(sz, sz * 1.2, sz), { Material = cloudMat, Color = shade(Color3.fromRGB(58, 56, 80), rng, 0.04) })
	end
	-- crown of jagged spikes swept backwards
	local spike = Color3.fromRGB(34, 32, 48)
	local crown = bone(m, "Crown", at(0, 1.0, 0.4))
	for i = -2, 2 do
		local len = 1.5 - math.abs(i) * 0.22 + rng:NextNumber(-0.1, 0.2)
		local w = part(crown, {
			Size = Vector3.new(0.3, len, 0.8),
			CFrame = at(i * 0.42, 1.05 + len * 0.35, 0.35 + math.abs(i) * 0.12) * CFrame.Angles(math.rad(-38), 0, math.rad(-i * 16)),
			Material = Enum.Material.Slate,
			Color = shade(spike, rng, 0.04),
		}, "WedgePart")
		w.CFrame *= CFrame.Angles(0, math.rad(90), 0) -- show the triangular profile from the front
	end
	for s = -1, 1, 2 do
		part(m, { Size = Vector3.new(0.2, 0.9, 0.6), CFrame = at(1.35 * s, 0.1, 0.5) * CFrame.Angles(math.rad(-20), 0, math.rad(-70 * s)), Material = Enum.Material.Slate, Color = spike }, "WedgePart")
	end
	-- wispy clawed arms that rise during the wind-up and rake on the lunge
	local armColor = Color3.fromRGB(56, 52, 78)
	for s = -1, 1, 2 do
		local sh = at(1.05 * s, -0.25, -0.2)
		local arm = bone(m, if s < 0 then "ClawL" else "ClawR", sh)
		local a, b, c = sh.Position, at(1.6 * s, -0.95, -0.75).Position, at(1.35 * s, -1.4, -1.45).Position
		limb(arm, a, b, 0.3, { Material = cloudMat, Color = armColor })
		blob(arm, CFrame.new(b), Vector3.one * 0.6, { Material = cloudMat, Color = armColor })
		limb(arm, b, c, 0.21, { Material = cloudMat, Color = armColor })
		local dir = (c - b).Unit
		for k = -1, 1 do
			-- hooked talons curling downwards
			local base = CFrame.lookAt(c, c + dir) * CFrame.new(k * 0.14, 0, -0.1)
			blob(arm, base * CFrame.new(0, 0, -0.22), Vector3.new(0.11, 0.11, 0.5), { Material = Enum.Material.Slate, Color = spike })
			blob(arm, base * CFrame.new(0, -0.12, -0.5) * CFrame.Angles(math.rad(-50), 0, 0), Vector3.new(0.08, 0.08, 0.3), { Material = Enum.Material.Slate, Color = Color3.fromRGB(210, 200, 230) })
		end
	end
	-- glowing core showing through the cloud
	local glow = Color3.fromRGB(214, 92, 255)
	local core = blob(m, at(0, 0.05, -0.35), Vector3.new(1.3, 1.3, 1.3), { Material = Enum.Material.Neon, Color = glow, Transparency = 0.35 })
	local l = Instance.new("PointLight")
	l.Color = glow
	l.Range = 9
	l.Brightness = 1.6
	l.Parent = core
	-- a cluster of beady, glossy black eyes like a jumping spider's: two big front eyes and smaller
	-- ones fanning out above and to the sides, under a heavy brow
	local eyeSpots = { { 0.33, 0.38, 0.17 }, { 0.68, 0.6, 0.1 }, { 0.2, 0.78, 0.08 }, { 0.85, 0.25, 0.07 } }
	for s = -1, 1, 2 do
		for i, e in eyeSpots do
			local x, y, r = e[1] * s, e[2], e[3]
			realEye(m, at(x, y, -1.18 + math.abs(x) * 0.22) * CFrame.Angles(0, math.rad(-38 * x), 0), r, { iris = Color3.fromRGB(58, 30, 62), sclera = Color3.fromRGB(12, 10, 16), socket = Color3.fromRGB(30, 26, 40), lid = if i == 1 then Color3.fromRGB(50, 48, 68) else nil, lidMaterial = cloudMat, slant = 26 * s })
		end
	end
	-- fanged maw
	blob(m, at(0, -0.35, -1.18), Vector3.new(1.15, 0.42, 0.3), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(26, 12, 32) })
	local jaw = bone(m, "Jaw", at(0, -0.3, -0.35))
	blob(jaw, at(0, -0.58, -1.05), Vector3.new(1.2, 0.34, 0.62), { Material = cloudMat, Color = Color3.fromRGB(54, 50, 74) })
	for i = -2, 2 do
		local up = i % 2 == 0
		part(if up then m else jaw, {
			Size = Vector3.new(0.05, 0.22, 0.14),
			CFrame = at(i * 0.2, if up then -0.22 else -0.48, -1.3) * CFrame.Angles(if up then math.rad(180) else 0, math.rad(90), 0),
			Material = Enum.Material.SmoothPlastic,
			Color = Color3.fromRGB(236, 230, 220),
		}, "WedgePart")
	end
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(90, 86, 120))
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.2) })
	pe.Lifetime = NumberRange.new(0.6, 1.1)
	pe.Rate = 12
	pe.Speed = NumberRange.new(0.6)
	pe.Parent = root
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(glow)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.15, 0.3)
	sparks.Rate = 6
	sparks.Speed = NumberRange.new(4, 7)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- Stormhorn: a hulking brute of thundercloud and cracked stone with great curved horns, a burning
-- chest rift and stone-knuckled forearms. Root sits at its chest; it stands about 11 studs tall.
function Models.stormhorn(parent: Instance, cf: CFrame, scale: number?)
	local rig = meshRig("Stormhorn", parent, cf, scale, MESH_SPECS.Stormhorn)
	if rig then
		return rig
	end
	local m = model("Stormhorn", nil)
	local rng = Random.new(9191)
	local root = part(m, { Name = "Root", Size = Vector3.new(7, 8, 7), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local cloud = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(46, 47, 54) }
	local stone = Color3.fromRGB(64, 62, 62)
	local ivory = Color3.fromRGB(196, 184, 156)
	local fire = Color3.fromRGB(255, 96, 36)
	local classes = { "Part", "WedgePart", "CornerWedgePart" }
	local function plate(c: CFrame, size: Vector3, i: number, parent: Instance?)
		-- weathered stone shells: mostly rounded slabs, with the odd jagged wedge for a rough silhouette
		if i % 3 == 1 then
			part(parent or m, { Size = size, CFrame = c, Material = Enum.Material.Slate, Color = shade(stone, rng, 0.07) }, classes[2])
		else
			blob(parent or m, c, size * Vector3.new(1.2, 1.1, 1.2), { Material = Enum.Material.Slate, Color = shade(stone, rng, 0.07) })
		end
	end
	-- hunched mass: chest, belly and huge shoulders
	blob(m, at(0, 0.4, 0), Vector3.new(6.2, 5.4, 5.2), cloud)
	blob(m, at(0, -2.2, 0.6), Vector3.new(5, 3.8, 4.4), { Material = cloud.Material, Color = Color3.fromRGB(48, 52, 68) })
	for s = -1, 1, 2 do
		blob(m, at(3.1 * s, 1.7, 0.4), Vector3.new(3.6, 3.2, 3.6), cloud)
	end
	-- stone armour over the back and shoulders
	for i = 0, 6 do
		local a = (i / 6 - 0.5) * 2.4
		plate(at(math.sin(a) * 2.6, 2.7 + math.cos(a) * 0.6, 1.4) * CFrame.Angles(math.rad(-30), a * 0.4, 0) , Vector3.new(1.9, 1.2, 2.4), i)
	end
	for s = -1, 1, 2 do
		plate(at(3.3 * s, 3.1, 0.3) * CFrame.Angles(0, 0, math.rad(25 * s)), Vector3.new(2.6, 1, 2.8), 1)
		plate(at(3.5 * s, 2.5, -0.6) * CFrame.Angles(math.rad(20), 0, math.rad(40 * s)), Vector3.new(1.6, 0.9, 1.8), 2)
	end
	-- burning rift across the chest
	local rift = part(m, { Size = Vector3.new(0.35, 3.2, 0.3), CFrame = at(0.2, 0.5, -2.55) * CFrame.Angles(0, 0, math.rad(14)), Material = Enum.Material.Neon, Color = fire })
	part(m, { Size = Vector3.new(0.25, 1.6, 0.3), CFrame = at(-0.5, 1.3, -2.5) * CFrame.Angles(0, 0, math.rad(-40)), Material = Enum.Material.Neon, Color = fire })
	part(m, { Size = Vector3.new(0.25, 1.3, 0.3), CFrame = at(0.75, -0.5, -2.45) * CFrame.Angles(0, 0, math.rad(50)), Material = Enum.Material.Neon, Color = fire })
	local l = Instance.new("PointLight")
	l.Color = fire
	l.Range = 16
	l.Brightness = 2
	l.Parent = rift
	-- low-slung head with a heavy jaw
	local head = at(0, 1.2, -3.2)
	local headBone = bone(m, "Head", at(0, 0.9, -2.0))
	blob(headBone, head, Vector3.new(2.6, 2.2, 2.6), cloud)
	plate(head * CFrame.new(0, 0.75, -0.3) * CFrame.Angles(math.rad(-15), 0, 0), Vector3.new(2.4, 0.7, 1.8), 0, headBone)
	blob(headBone, head * CFrame.new(0, -0.9, -0.5), Vector3.new(2.2, 1, 1.8), { Material = Enum.Material.Slate, Color = shade(stone, rng, 0.05) })
	for i = -2, 2 do
		local len = if math.abs(i) == 2 then 0.7 else 0.32 + rng:NextNumber(0, 0.12) -- tusks at the corners
		part(headBone, { Size = Vector3.new(0.08, len, 0.24), CFrame = head * CFrame.new(i * 0.36, -0.2 - len * 0.3, -1.25) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = ivory }, "WedgePart")
	end
	for s = -1, 1, 2 do
		-- pale goat-like eyes with a horizontal bar pupil, sunk under a slab of stone brow
		realEye(headBone, head * CFrame.new(0.6 * s, 0.22, -1.12) * CFrame.Angles(0, math.rad(-28 * s), 0), 0.24, { iris = Color3.fromRGB(196, 170, 110), pupil = "bar", sclera = Color3.fromRGB(40, 34, 28), lid = stone, lidMaterial = Enum.Material.Slate, slant = 22 * s })
		-- great horns: a smooth sweep out from the skull that hooks forward, dark ridged horn
		-- fading from weathered tan at the root to near black at the point
		local prev = nil
		local SEG = 16
		for k = 0, SEG do
			local t = k / SEG
			local pt = (head * CFrame.new(s * (0.8 + 3.0 * math.sin(t * math.pi / 2)), 0.65 + 2.3 * t ^ 1.25, 0.4 * math.sin(t * math.pi) - 1.9 * t * t)).Position
			if prev then
				local r = 0.7 * (1 - t) ^ 0.85 + 0.13
				local c = Color3.fromRGB(112, 100, 88):Lerp(Color3.fromRGB(34, 30, 30), t ^ 1.2)
				limb(headBone, prev, pt, r, { Material = Enum.Material.Slate, Color = c })
				blob(headBone, CFrame.new(pt), Vector3.one * (r * 2), { Material = Enum.Material.Slate, Color = c })
			end
			prev = pt
		end
		-- ridged shoulder spikes for a jagged silhouette
		for k = 0, 2 do
			local w = part(m, {
				Size = Vector3.new(0.5, 1.6 - k * 0.3, 1.1),
				CFrame = at((2.6 + k * 0.7) * s, 3.7 - k * 0.35, 0.8 + k * 0.2) * CFrame.Angles(math.rad(-25), 0, math.rad(-20 * s - k * 10 * s)),
				Material = Enum.Material.Slate,
				Color = shade(stone, rng, 0.05),
			}, "WedgePart")
			w.CFrame *= CFrame.Angles(0, math.rad(90), 0)
		end
	end
	-- massive forearms with stone knuckles, hanging forward
	for s = -1, 1, 2 do
		local sh = at(3.4 * s, 1.2, -0.4).Position
		local el = at(4.0 * s, -1.6, -1.6).Position
		local fist = at(3.6 * s, -3.8, -2.6).Position
		local arm = bone(m, if s < 0 then "ArmL" else "ArmR", CFrame.new(sh) * cf.Rotation)
		limb(arm, sh, el, 1.05, cloud)
		limb(arm, el, fist, 0.9, cloud)
		blob(arm, CFrame.new(el), Vector3.one * 2, cloud)
		-- overlapping stone bracers down the forearm and a pauldron on the upper arm
		for k = 1, 3 do
			local p = el:Lerp(fist, k / 4)
			plate(CFrame.lookAt(p, fist) * CFrame.new(0.5 * s, 0.45, 0) * CFrame.Angles(0, 0, math.rad(-35 * s)), Vector3.new(1.15, 0.45, 1.05), k, arm)
		end
		plate(CFrame.lookAt(sh:Lerp(el, 0.45), el) * CFrame.new(0.7 * s, 0.3, 0) * CFrame.Angles(0, 0, math.rad(-40 * s)), Vector3.new(1.3, 0.5, 1.6), 2, arm)
		for i = 0, 3 do
			plate(CFrame.new(fist) * CFrame.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.5, 0.5)) * CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0), Vector3.new(1.4, 1.3, 1.4), i, arm)
		end
		-- glowing cracks across the knuckles
		part(arm, { Size = Vector3.new(0.14, 1.1, 0.14), CFrame = CFrame.lookAt(fist, fist + cf.LookVector) * CFrame.new(0, 0, -0.95) * CFrame.Angles(0, 0, math.rad(30 * s)), Material = Enum.Material.Neon, Color = fire })
	end
	-- storm skirt it hovers on
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		blob(m, at(math.cos(a) * 1.8, -4.3 - (k % 2) * 0.5, math.sin(a) * 1.8 + 0.6), Vector3.new(2.6, 1.8, 2.6), { Material = cloud.Material, Color = Color3.fromRGB(42, 46, 60) })
	end
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(60, 64, 82))
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0.6) })
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Rate = 14
	pe.Speed = NumberRange.new(0.8)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Parent = root
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	embers.Color = ColorSequence.new(fire)
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	embers.Lifetime = NumberRange.new(0.4, 0.8)
	embers.Rate = 8
	embers.Speed = NumberRange.new(2, 4)
	embers.SpreadAngle = Vector2.new(40, 40)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Parent = rift
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- The Thornwild props.
-- Wayshrine: a weathered stone arch over a glowing basin. The keystone runes ("Rune") stay dark
-- until the viewer has found this shrine; the client lights them from its own progress.
function Models.wayshrine(parent: Instance, cf: CFrame, seed: number)
	local m = model("Wayshrine", nil)
	local rng = Random.new(seed)
	local stone = Color3.fromRGB(122, 118, 108)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	-- base: two worn steps
	for i, r in { 3.6, 2.8 } do
		part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, r * 2, r * 2), CFrame = at(0, i * 0.6 - 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Cobblestone, Color = shade(stone, rng, 0.05) })
	end
	-- arch: two leaning posts of stacked stones, bridged by a curved lintel of five blocks
	local posts = {}
	for s = -1, 1, 2 do
		local prev = at(1.9 * s, 1.2, 0).Position
		for k = 1, 4 do
			local p = at(1.9 * s - s * 0.06 * k * k, 1.2 + k * 1.15, 0).Position
			part(m, { Size = Vector3.new(1.05 - k * 0.05, 1.12, 1.05 - k * 0.05), CFrame = CFrame.new((prev + p) / 2) * cf.Rotation * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), math.rad(rng:NextNumber(-3, 3))), Material = Enum.Material.Slate, Color = shade(stone, rng, 0.07) })
			prev = p
		end
		posts[s] = prev
	end
	for k = 0, 4 do
		local a = (k / 4 - 0.5) * math.pi * 0.7
		local p = at(math.sin(a) * 1.95, 5.9 + math.cos(a) * 0.9, 0)
		local blk = part(m, { Size = Vector3.new(0.95, 0.8, 1.0), CFrame = p * CFrame.Angles(0, 0, -a), Material = Enum.Material.Slate, Color = shade(stone, rng, 0.06) })
		if k == 2 then
			blk.Size = Vector3.new(1.1, 1.05, 1.15)
			local rune = part(m, { Name = "Rune", Size = Vector3.new(0.55, 0.55, 0.06), CFrame = p * CFrame.new(0, 0, -0.6) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Neon, Color = Color3.fromRGB(70, 90, 80) })
			part(m, { Name = "Rune", Size = Vector3.new(0.55, 0.55, 0.06), CFrame = p * CFrame.new(0, 0, 0.6) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Neon, Color = Color3.fromRGB(70, 90, 80) })
			local l = Instance.new("PointLight")
			l.Name = "RuneLight"
			l.Color = Color3.fromRGB(120, 255, 190)
			l.Range = 14
			l.Brightness = 0
			l.Parent = rune
		end
	end
	-- moss and ivy hanging off the lintel, grass tufts at the base
	for _ = 1, 6 do
		local x = rng:NextNumber(-2.2, 2.2)
		local len = rng:NextNumber(0.8, 2.2)
		limb(m, at(x, 6.2, rng:NextNumber(-0.3, 0.3)).Position, at(x + rng:NextNumber(-0.2, 0.2), 6.2 - len, rng:NextNumber(-0.4, 0.4)).Position, 0.12, { Material = Enum.Material.Grass, Color = shade(Color3.fromRGB(74, 112, 52), rng, 0.08), CanCollide = false })
	end
	for s = -1, 1, 2 do
		blob(m, at(1.9 * s, 5.2, 0), Vector3.new(1.3, 0.4, 1.3), { Material = Enum.Material.Grass, Color = Color3.fromRGB(86, 122, 60), CanCollide = false })
	end
	-- offering basin with still, glowing water
	limb(m, at(0, 1.2, 0).Position, at(0, 2.0, 0).Position, 0.35, { Material = Enum.Material.Slate, Color = stone })
	part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 1.9, 1.9), CFrame = at(0, 2.2, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Slate, Color = shade(stone, rng, 0.05) })
	part(m, { Name = "Pool", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 1.55, 1.55), CFrame = at(0, 2.46, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Glass, Color = Color3.fromRGB(110, 200, 190), Transparency = 0.25, CanCollide = false })
	local root = part(m, { Name = "Root", Size = Vector3.new(1, 1, 1), CFrame = at(0, 3, 0), Transparency = 1, CanCollide = false, CanQuery = false })
	m.PrimaryPart = root
	m.Parent = parent
	return m
end

-- Forage plants. "Thornberry": a thorny bramble bush heavy with dark red berries. "Wildroot": a
-- leafy tuft over a thick knobbly root showing above the soil. Parts named "Fruit" hide once picked.
function Models.forage(parent: Instance, kind: string, base: Vector3, seed: number)
	local m = model(kind, nil)
	local rng = Random.new(seed)
	local noCol = { CanCollide = false, CanQuery = false }
	if kind == "Thornberry" then
		local s = rnd(rng, 0.9, 1.2)
		for _ = 1, 6 do
			local off = Vector3.new(rnd(rng, -1.1, 1.1), rnd(rng, 0.5, 1.4), rnd(rng, -1.1, 1.1)) * s
			local b = blob(m, CFrame.new(base + off) * CFrame.Angles(0, rnd(rng, 0, 6), 0), Vector3.new(rnd(rng, 1.6, 2.3), rnd(rng, 1.2, 1.7), rnd(rng, 1.6, 2.3)) * s, noCol)
			b.Material = Enum.Material.Grass
			b.Color = shade(Color3.fromRGB(54, 92, 46), rng, 0.08)
		end
		-- arching thorny canes poking out of the bush
		for _ = 1, 7 do
			local a = rnd(rng, 0, math.pi * 2)
			local p0 = base + Vector3.new(math.cos(a) * 0.5, 0.3, math.sin(a) * 0.5)
			local p1 = base + Vector3.new(math.cos(a) * 1.6 * s, rnd(rng, 1.8, 2.6) * s, math.sin(a) * 1.6 * s)
			local p2 = base + Vector3.new(math.cos(a) * 2.3 * s, rnd(rng, 1.0, 1.6) * s, math.sin(a) * 2.3 * s)
			limb(m, p0, p1, 0.07, { CanCollide = false, CanQuery = false, Material = Enum.Material.Wood, Color = Color3.fromRGB(86, 50, 44) })
			limb(m, p1, p2, 0.05, { CanCollide = false, CanQuery = false, Material = Enum.Material.Wood, Color = Color3.fromRGB(96, 56, 48) })
		end
		for _ = 1, 14 do
			local a = rnd(rng, 0, math.pi * 2)
			local r = rnd(rng, 1.1, 1.8) * s
			local p = base + Vector3.new(math.cos(a) * r, rnd(rng, 0.9, 2.1) * s, math.sin(a) * r)
			for k = 0, 2 do -- clusters of three
				local f = blob(m, CFrame.new(p + Vector3.new(rnd(rng, -0.15, 0.15), -k * 0.16, rnd(rng, -0.15, 0.15))), Vector3.one * 0.3, { CanCollide = false, CanQuery = false, Material = Enum.Material.SmoothPlastic, Color = shade(Color3.fromRGB(150, 28, 56), rng, 0.08), Reflectance = 0.08 })
				f.Name = "Fruit"
			end
		end
	else -- Wildroot
		for _ = 1, 9 do
			local a = rnd(rng, 0, math.pi * 2)
			local lean = Vector3.new(math.cos(a) * rnd(rng, 0.4, 0.9), 1, math.sin(a) * rnd(rng, 0.4, 0.9))
			local h = rnd(rng, 1.2, 2)
			local top = base + Vector3.new(0, 0.4, 0) + lean.Unit * h
			limb(m, base + Vector3.new(0, 0.4, 0), top, 0.05, { CanCollide = false, CanQuery = false, Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(96, 140, 60) })
			blob(m, CFrame.lookAt(top, top + lean) * CFrame.new(0, 0, -0.2), Vector3.new(0.5, 0.08, 1.1), { CanCollide = false, CanQuery = false, Material = Enum.Material.Grass, Color = shade(Color3.fromRGB(110, 160, 70), rng, 0.08) })
		end
		-- the knobbly root crown, half out of the soil
		local f = blob(m, CFrame.new(base + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, 0.3), Vector3.new(1.1, 0.8, 0.95), { CanCollide = false, CanQuery = false, Material = Enum.Material.Wood, Color = Color3.fromRGB(176, 128, 82) })
		f.Name = "Fruit"
		for k = 1, 3 do
			local a = k * 2.1
			local g = blob(m, CFrame.new(base + Vector3.new(math.cos(a) * 0.45, 0.15, math.sin(a) * 0.45)), Vector3.new(0.5, 0.45, 0.5), { CanCollide = false, CanQuery = false, Material = Enum.Material.Wood, Color = Color3.fromRGB(160, 116, 74) })
			g.Name = "Fruit"
		end
		blob(m, CFrame.new(base + Vector3.new(0, 0.02, 0)), Vector3.new(2, 0.2, 2), { CanCollide = false, CanQuery = false, Material = Enum.Material.Ground, Color = Color3.fromRGB(92, 70, 50) })
	end
	local root = part(m, { Name = "Root", Size = Vector3.new(2.5, 2, 2.5), CFrame = CFrame.new(base + Vector3.new(0, 1, 0)), Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	m.Parent = parent
	return m
end

-- A hidden cache: an old iron-banded chest half sunk in the earth under moss, with a faint glint.
function Models.cache(parent: Instance, cf: CFrame)
	local m = model("Cache", nil)
	local wood = Color3.fromRGB(96, 66, 44)
	local iron = Color3.fromRGB(64, 62, 60)
	local body = cf * CFrame.new(0, 0.1, 0) * CFrame.Angles(math.rad(8), 0, math.rad(-6))
	part(m, { Size = Vector3.new(2.6, 1.3, 1.6), CFrame = body, Material = Enum.Material.WoodPlanks, Color = wood })
	part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.6, 1.6, 1.6), CFrame = body * CFrame.new(0, 0.65, 0), Material = Enum.Material.WoodPlanks, Color = wood })
	for x = -1, 1, 2 do
		part(m, { Size = Vector3.new(0.18, 1.35, 1.66), CFrame = body * CFrame.new(x * 0.9, 0, 0), Material = Enum.Material.Metal, Color = iron })
		part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, 1.66, 1.66), CFrame = body * CFrame.new(x * 0.9, 0.65, 0), Material = Enum.Material.Metal, Color = iron })
	end
	part(m, { Size = Vector3.new(0.35, 0.45, 0.12), CFrame = body * CFrame.new(0, 0.35, -0.84), Material = Enum.Material.Metal, Color = Color3.fromRGB(180, 150, 80) })
	-- moss over the lid and earth piled round it
	blob(m, body * CFrame.new(0.3, 1.35, 0.1), Vector3.new(1.6, 0.3, 1.1), { Material = Enum.Material.Grass, Color = Color3.fromRGB(86, 122, 60), CanCollide = false })
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		blob(m, cf * CFrame.new(math.cos(a) * 1.5, -0.3, math.sin(a) * 1.1), Vector3.new(1.6, 0.8, 1.3), { Material = Enum.Material.Ground, Color = Color3.fromRGB(96, 74, 52), CanCollide = false })
	end
	local root = part(m, { Name = "Root", Size = Vector3.new(3, 2, 2.4), CFrame = cf * CFrame.new(0, 0.6, 0), Transparency = 1, CanCollide = false })
	local sp = Instance.new("ParticleEmitter")
	sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sp.Color = ColorSequence.new(Color3.fromRGB(255, 230, 150))
	sp.LightEmission = 1
	sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sp.Lifetime = NumberRange.new(0.6, 1)
	sp.Rate = 3
	sp.Speed = NumberRange.new(0.5, 1.5)
	sp.SpreadAngle = Vector2.new(40, 40)
	sp.Parent = root
	m.PrimaryPart = root
	m.Parent = parent
	return m
end

-- Training dummy for the Practice Yard: a burlap-and-straw figure lashed to a post on a wooden
-- cross-stand. Everything above the stand hangs from a "Body" bone pivoting at the base, so the
-- client can make it rock back when struck. Root sits at hover height (3) above the ground.
function Models.dummy(parent: Instance, cf: CFrame, scale: number?)
	local m = model("Dummy", nil)
	local root = part(m, { Name = "Root", Size = Vector3.new(2.4, 5, 2.4), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local g = cf * CFrame.new(0, -3, 0) -- ground
	local wood = { Material = Enum.Material.Wood, Color = Color3.fromRGB(116, 84, 56) }
	local straw = Color3.fromRGB(214, 182, 104)
	local burlap = Color3.fromRGB(170, 140, 96)
	local rope = Color3.fromRGB(128, 100, 66)
	-- the stand stays put
	for k = 0, 1 do
		local r = g * CFrame.Angles(0, k * math.pi / 2 + 0.4, 0)
		part(m, { Size = Vector3.new(3.4, 0.32, 0.42), CFrame = r * CFrame.new(0, 0.16, 0), Material = Enum.Material.Wood, Color = Color3.fromRGB(98, 72, 48) })
	end
	local body = bone(m, "Body", g * CFrame.new(0, 0.3, 0))
	limb(body, (g * CFrame.new(0, 0.2, 0)).Position, (g * CFrame.new(0, 5.4, 0)).Position, 0.2, wood)
	-- straw-stuffed torso bound with rope
	blob(body, g * CFrame.new(0, 3.3, 0), Vector3.new(1.9, 2.5, 1.5), { Material = Enum.Material.Fabric, Color = burlap })
	for _, y in { 2.4, 3.3, 4.1 } do
		part(body, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.14, 1.85 - math.abs(y - 3.3) * 0.5, 1.6 - math.abs(y - 3.3) * 0.45), CFrame = g * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Fabric, Color = rope })
	end
	-- a painted target on the chest
	for k, c in { { 0.9, Color3.fromRGB(200, 60, 50) }, { 0.62, Color3.fromRGB(236, 226, 200) }, { 0.32, Color3.fromRGB(200, 60, 50) } } do
		part(body, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.04, c[1], c[1]), CFrame = g * CFrame.new(0, 3.45, -0.74 - k * 0.012) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = c[2] })
	end
	-- crossbar arms with straw bursting from the cuffs
	limb(body, (g * CFrame.new(-1.9, 4.0, 0)).Position, (g * CFrame.new(1.9, 4.0, 0)).Position, 0.13, wood)
	for s = -1, 1, 2 do
		blob(body, g * CFrame.new(s * 1.35, 4.0, 0), Vector3.new(1.0, 0.55, 0.55), { Material = Enum.Material.Fabric, Color = burlap })
		for k = 0, 4 do
			local a = k / 5 * math.pi * 2
			limb(body, (g * CFrame.new(s * 1.8, 4.0, 0)).Position, (g * CFrame.new(s * 2.25, 4.0 + math.cos(a) * 0.3, math.sin(a) * 0.3)).Position, 0.04, { Material = Enum.Material.Grass, Color = straw })
		end
	end
	-- burlap head with a stitched face and a straw tuft
	blob(body, g * CFrame.new(0, 5.25, 0), Vector3.new(1.15, 1.2, 1.1), { Material = Enum.Material.Fabric, Color = burlap })
	for s = -1, 1, 2 do
		for d = -1, 1, 2 do
			part(body, { Size = Vector3.new(0.05, 0.26, 0.04), CFrame = g * CFrame.new(s * 0.22, 5.35, -0.55) * CFrame.Angles(0, 0, d * math.rad(45)), Material = Enum.Material.Fabric, Color = Color3.fromRGB(60, 40, 30) })
		end
	end
	part(body, { Size = Vector3.new(0.4, 0.04, 0.04), CFrame = g * CFrame.new(0, 5.0, -0.56), Material = Enum.Material.Fabric, Color = Color3.fromRGB(60, 40, 30) })
	for k = 0, 6 do
		local a = k / 7 * math.pi * 2
		limb(body, (g * CFrame.new(0, 5.7, 0)).Position, (g * CFrame.new(math.cos(a) * 0.4, 6.15, math.sin(a) * 0.4)).Position, 0.04, { Material = Enum.Material.Grass, Color = straw })
	end
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- Bramblehog: a thorn-backed boar of the Thornwild. A heavy shoulder hump under bark armour grown
-- through with moss, a ridge of thorns that bristles before it charges, curling tusks and ember
-- eyes under a bark brow. Walks on four jointed legs. Root sits in the barrel of its body.
function Models.bramblehog(parent: Instance, cf: CFrame, scale: number?)
	local rig = meshRig("Bramblehog", parent, cf, scale, MESH_SPECS.Bramblehog)
	if rig then
		return rig
	end
	local m = model("Bramblehog", nil)
	local rng = Random.new(4471)
	local root = part(m, { Name = "Root", Size = Vector3.new(3.4, 3.4, 6), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local function P(x, y, z)
		return at(x, y, z).Position
	end
	local hide = { Material = Enum.Material.Fabric, Color = Color3.fromRGB(78, 56, 42) }
	local bellyC = Color3.fromRGB(104, 80, 60)
	local bark = Color3.fromRGB(60, 46, 36)
	local moss = Color3.fromRGB(82, 108, 54)
	local ivory = Color3.fromRGB(214, 200, 170)
	local ember = Color3.fromRGB(255, 104, 36)
	-- body: a deep chest and high shoulder hump tapering to lean haunches
	blob(m, at(0, 0.15, 0.1), Vector3.new(3.1, 2.7, 5.2), hide)
	blob(m, at(0, 0.6, -1.05), Vector3.new(3.3, 2.6, 3.2), hide)
	blob(m, at(0, 0.1, 1.8), Vector3.new(2.7, 2.4, 2.3), hide)
	blob(m, at(0, -0.65, -0.1), Vector3.new(2.5, 1.5, 4.2), { Material = Enum.Material.Fabric, Color = bellyC })
	-- coarse bristles: a dark crest down the neck and shoulders, combed back
	for i = 0, 26 do
		local u = i / 26
		local z = -2.6 + u * 2.4
		local side = (i % 3 - 1) * 0.45 + rng:NextNumber(-0.15, 0.15)
		local surf = 1.95 - (z + 1.15) ^ 2 * 0.18 - side * side * 0.5
		local root0 = P(side, surf, z)
		local len = rng:NextNumber(0.7, 1.25) * (1 - math.abs(u - 0.45) * 0.6)
		local tip = root0 + cf.UpVector * len * 0.7 - cf.LookVector * len * 0.75 + cf.RightVector * side * 0.5
		limb(m, root0, tip, rng:NextNumber(0.05, 0.08), { Material = Enum.Material.Fabric, Color = shade(Color3.fromRGB(40, 30, 24), rng, 0.04) })
	end
	-- bark armour grown into the hide over the back: rough, overlapping slabs set at odd angles,
	-- with moss in the seams
	local classes = { "Part", "WedgePart" }
	for k = 0, 5 do
		local z = -1.4 + k * 0.7
		local lift = 1.85 - math.abs(z + 0.5) * 0.3
		for s = -1, 1, 2 do
			local slab = part(m, { Size = Vector3.new(1.3, 0.5, 0.95) * rng:NextNumber(0.85, 1.1), CFrame = at(0.6 * s, lift - 0.1, z) * CFrame.Angles(math.rad(-14 + rng:NextNumber(-8, 8)), rng:NextNumber(-0.3, 0.3), math.rad(-28 * s + rng:NextNumber(-6, 6))), Material = Enum.Material.Wood, Color = shade(bark, rng, 0.07) }, classes[(k + (if s > 0 then 1 else 0)) % 2 + 1])
			if slab:IsA("WedgePart") then
				slab.CFrame *= CFrame.Angles(0, math.rad(180), 0)
			end
		end
		if k % 2 == 1 then
			blob(m, at(rng:NextNumber(-0.6, 0.6), lift + 0.1, z + 0.3), Vector3.new(0.8, 0.25, 0.7), { Material = Enum.Material.Grass, Color = shade(moss, rng, 0.06) })
		end
	end
	-- ridge of thorns (bristles on the wind-up): a crooked double row, darker at the root, pale tips,
	-- a seam of glowing sap between the rows
	local spines = bone(m, "Spines", at(0, 1.9, 0.2))
	for k = 0, 6 do
		local z = -1.9 + k * 0.62
		local lift = 2.05 - math.abs(z + 0.6) * 0.32
		for s = -1, 1, 2 do
			if (k + (if s > 0 then 1 else 0)) % 2 == 0 or k < 2 then
				-- each thorn: a swollen dark root, then three ever-thinner segments that hook backward,
				-- fading to a pale point
				local base = P(0.38 * s, lift - 0.05, z)
				local h = (1.5 - math.abs(k - 2) * 0.16) * rng:NextNumber(0.85, 1.15)
				local up, back, out = cf.UpVector, -cf.LookVector, cf.RightVector * s
				local pts = {
					base,
					base + up * h * 0.4 + back * h * 0.08 + out * h * 0.12,
					base + up * h * 0.72 + back * h * 0.3 + out * h * 0.22,
					base + up * h * 0.95 + back * h * 0.52 + out * h * 0.26,
					base + up * h * 1.05 + back * h * 0.78 + out * h * 0.28,
				}
				blob(spines, CFrame.new(base + up * 0.1), Vector3.new(0.6, 0.4, 0.6), { Material = Enum.Material.Wood, Color = Color3.fromRGB(52, 38, 30) })
				local radii = { 0.22, 0.15, 0.095, 0.045 }
				local cols = { Color3.fromRGB(58, 42, 32), Color3.fromRGB(78, 60, 46), Color3.fromRGB(116, 96, 72), Color3.fromRGB(170, 150, 114) }
				for i = 1, 4 do
					limb(spines, pts[i], pts[i + 1], radii[i], { Material = Enum.Material.Wood, Color = cols[i] })
					if i < 4 then
						blob(spines, CFrame.new(pts[i + 1]), Vector3.one * radii[i] * 1.9, { Material = Enum.Material.Wood, Color = cols[i] })
					end
				end
			end
		end
	end
	-- hidden anchor along the spine for its glow and drifting spores
	local sap = part(spines, { Size = Vector3.new(0.1, 0.1, 3.2), CFrame = at(0, 2.0, -0.3), Transparency = 1 })
	-- head: long wedge skull, bark brow, ember eyes, flat snout, curling tusks
	local headBone = bone(m, "Head", at(0, 0.55, -2.4))
	local skull = at(0, 0.2, -3.25)
	blob(headBone, skull, Vector3.new(1.95, 1.85, 2.3), hide)
	limb(headBone, P(0, 0.05, -3.6), P(0, -0.3, -4.75), 0.55, hide)
	blob(headBone, at(0, -0.62, -3.9), Vector3.new(1.3, 0.75, 1.8), { Material = Enum.Material.Fabric, Color = bellyC }) -- jaw
	local nose = at(0, -0.32, -4.95)
	part(headBone, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 1.05, 0.95), CFrame = nose * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(88, 60, 54) })
	for s = -1, 1, 2 do
		blob(headBone, nose * CFrame.new(0.2 * s, 0, -0.14), Vector3.new(0.2, 0.26, 0.1), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(30, 22, 20) })
		-- brow ridge and eyes
		blob(headBone, at(0.55 * s, 0.75, -3.75) * CFrame.Angles(math.rad(-15), 0, math.rad(-20 * s)), Vector3.new(0.9, 0.35, 0.8), { Material = Enum.Material.Wood, Color = bark })
		-- small, deep-set boar eyes: dark amber iris, wet glint, half-hidden under the bark brow
		realEye(headBone, at(0.62 * s, 0.47, -3.9) * CFrame.Angles(0, math.rad(-35 * s), 0), 0.14, { iris = Color3.fromRGB(104, 58, 22), lid = Color3.fromRGB(70, 48, 38), slant = 14 * s })
		-- torn ears swept back
		local ear = part(headBone, { Size = Vector3.new(0.12, 0.75, 0.9), CFrame = at(0.82 * s, 0.95, -2.75) * CFrame.Angles(math.rad(25), math.rad(-25 * s), math.rad(-40 * s)), Material = Enum.Material.Fabric, Color = Color3.fromRGB(70, 48, 38) }, "WedgePart")
		ear.CFrame *= CFrame.Angles(0, math.rad(180), 0)
		-- tusks: out of the jaw, sweeping out, up and back in a smooth curl
		local prev
		local SEG = 8
		for k = 0, SEG do
			local t = k / SEG
			local pt = P(s * (0.42 + 0.55 * math.sin(t * math.pi * 0.6)), -0.45 + 1.3 * t ^ 1.3, -4.25 - 0.55 * math.sin(t * math.pi) + 0.5 * t * t)
			if prev then
				local r = 0.14 * (1 - t) + 0.035
				limb(headBone, prev, pt, r, { Material = Enum.Material.SmoothPlastic, Color = ivory:Lerp(Color3.fromRGB(150, 132, 104), (1 - t) * 0.5) })
				blob(headBone, CFrame.new(pt), Vector3.one * r * 2, { Material = Enum.Material.SmoothPlastic, Color = ivory })
			end
			prev = pt
		end
	end
	-- legs: thick upper legs, slim shanks, cloven hooves; hind legs bend back at the hock
	local legs = {
		{ "LegFL", -1, -1.45, true }, { "LegFR", 1, -1.45, true },
		{ "LegBL", -1, 1.7, false }, { "LegBR", 1, 1.7, false },
	}
	for _, L in legs do
		local s, z, front = L[2], L[3], L[4]
		local hip = P(1.05 * s, -0.2, z)
		local knee = if front then P(1.12 * s, -1.2, z + 0.12) else P(1.1 * s, -1.05, z + 0.45)
		local ankle = if front then P(1.12 * s, -1.8, z - 0.02) else P(1.1 * s, -1.8, z + 0.15)
		local g = bone(m, L[1], CFrame.new(hip) * cf.Rotation)
		blob(g, CFrame.new(hip:Lerp(knee, 0.35)) * cf.Rotation, Vector3.new(1.05, 1.7, 1.3), hide)
		limb(g, hip, knee, 0.42, hide)
		limb(g, knee, ankle, 0.24, { Material = Enum.Material.Fabric, Color = Color3.fromRGB(60, 42, 32) })
		blob(g, CFrame.new(knee), Vector3.one * 0.55, { Material = Enum.Material.Fabric, Color = Color3.fromRGB(64, 46, 34) })
		for h = -1, 1, 2 do
			blob(g, CFrame.new(ankle + cf.RightVector * 0.11 * h + Vector3.new(0, -0.18, 0)) * cf.Rotation * CFrame.new(0, 0, -0.08), Vector3.new(0.24, 0.34, 0.5), { Material = Enum.Material.Slate, Color = Color3.fromRGB(34, 28, 26) })
		end
		-- a thorn spur on each foreleg
		if front then
			limb(g, knee + cf.LookVector * 0.15, knee + cf.LookVector * 0.15 + (cf.UpVector * 0.3 - cf.LookVector * 0.45 + cf.RightVector * s * 0.25), 0.08, { Material = Enum.Material.Wood, Color = Color3.fromRGB(140, 120, 90) })
		end
	end
	-- stub tail with a thorn tuft
	local tail = bone(m, "Tail", at(0, 0.6, 2.85))
	limb(tail, P(0, 0.6, 2.85), P(0, 0.2, 3.45), 0.14, hide)
	for i = -1, 1 do
		limb(tail, P(0, 0.2, 3.45), P(i * 0.25, -0.05, 3.85), 0.06, { Material = Enum.Material.Wood, Color = Color3.fromRGB(120, 100, 76) })
	end
	-- drifting spores and torn leaves around it
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(170, 220, 120))
	pe.LightEmission = 0.6
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new(0.3)
	pe.Lifetime = NumberRange.new(1, 2)
	pe.Rate = 4
	pe.Speed = NumberRange.new(0.4, 1)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Parent = sap
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- The Gale Warden: a hovering stone colossus wrapped in a cloud mantle. Root sits at its chest.
function Models.warden(parent: Instance, cf: CFrame)
	local rig = meshRig("Warden", parent, cf, nil, MESH_SPECS.Warden)
	if rig then
		return rig, rig.PrimaryPart
	end
	local m = model("GaleWarden", nil)
	local root = part(m, { Name = "Root", Size = Vector3.new(8, 12, 8), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	local rng = Random.new(4040)
	local stone = Color3.fromRGB(96, 102, 116)
	local classes = { "Part", "WedgePart", "CornerWedgePart" }
	local function chunk(center: CFrame, scale: number, count: number, parent: Instance?)
		for i = 1, count do
			local s = Vector3.new(rnd(rng, 2, 3.6), rnd(rng, 2, 3.4), rnd(rng, 2, 3.6)) * scale
			local off = if i == 1 then Vector3.zero else Vector3.new(rnd(rng, -1, 1), rnd(rng, -1, 1), rnd(rng, -1, 1)) * scale
			part(parent or m, {
				Size = s,
				Material = Enum.Material.Slate,
				Color = shade(stone, rng, 0.08),
				CFrame = center * CFrame.new(off) * CFrame.Angles(rnd(rng, -0.4, 0.4), rnd(rng, 0, 6.28), rnd(rng, -0.4, 0.4)),
			}, classes[(i % 3) + 1])
		end
	end
	local glow = Color3.fromRGB(120, 230, 255)
	-- torso, hips and head
	chunk(cf * CFrame.new(0, 0.5, 0), 1.7, 7)
	chunk(cf * CFrame.new(0, -3.6, 0), 1.2, 5)
	local headBone = bone(m, "Head", cf * CFrame.new(0, 4.2, 0))
	chunk(cf * CFrame.new(0, 5.4, 0), 0.9, 4, headBone)
	-- cloud mantle around the shoulders and a cloud tail below
	local mantle = bone(m, "Mantle", cf * CFrame.new(0, 3.4, 0))
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		blob(mantle, cf * CFrame.new(math.cos(a) * 4.6, 3.4 + math.sin(a * 2) * 0.4, math.sin(a) * 4.6), Vector3.new(4, 2.8, 4), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(236, 238, 248) })
	end
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		blob(m, cf * CFrame.new(math.cos(a) * 2.2, -6.5 - k % 2, math.sin(a) * 2.2), Vector3.new(3.2, 2.4, 3.2), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(214, 218, 236) })
	end
	-- floating fists
	for s = -1, 1, 2 do
		local arm = bone(m, if s < 0 then "FistL" else "FistR", cf * CFrame.new(5 * s, 2.5, 0))
		chunk(cf * CFrame.new(7.8 * s, -1.5, -1.5), 0.95, 4, arm)
		limb(arm, (cf * CFrame.new(5 * s, 2.5, 0)).Position, (cf * CFrame.new(7.2 * s, 0, -1)).Position, 0.25, { Material = Enum.Material.Neon, Color = glow, Transparency = 0.4 })
		blob(arm, cf * CFrame.new(7.8 * s, -1.5, -2.9), Vector3.new(1.3, 1.3, 0.5), { Material = Enum.Material.Neon, Color = glow })
	end
	-- glowing core, rune lines and eyes
	local core = blob(m, cf * CFrame.new(0, 1, -2.9), Vector3.new(2.4, 2.4, 1.4), { Material = Enum.Material.Neon, Color = glow })
	local l = Instance.new("PointLight")
	l.Color = glow
	l.Range = 26
	l.Brightness = 2
	l.Parent = core
	for _, y in { -1.4, 3.2 } do
		part(m, { Size = Vector3.new(5.5, 0.22, 0.22), CFrame = cf * CFrame.new(0, y, -3.1), Material = Enum.Material.Neon, Color = glow })
	end
	for s = -1, 1, 2 do
		-- deep stone sockets with cold, pale slit eyes that track you; no glow
		realEye(headBone, cf * CFrame.new(0.68 * s, 5.6, -2.25) * CFrame.Angles(0, math.rad(-20 * s), 0), 0.34, { iris = Color3.fromRGB(170, 190, 200), pupil = "slit", sclera = Color3.fromRGB(26, 26, 30), socket = Color3.fromRGB(14, 14, 18), lid = Color3.fromRGB(70, 70, 78), lidMaterial = Enum.Material.Slate, slant = 16 * s })
	end
	weldAll(m, root)
	m.Parent = parent
	return m, core
end

-- Ground telegraph for area attacks: a flat glowing ring that fills in before the hit.
function Models.telegraph(parent: Instance, pos: Vector3, radius: number): BasePart
	local d = part(parent, {
		Name = "Telegraph",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.12, radius * 2, radius * 2),
		CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 90, 70),
		Transparency = 0.65,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	return d
end

-- Stone archway with a swirling cloud gate.
function Models.portal(parent: Instance, cf: CFrame, color: Color3, label: string?)
	local m = model("Portal", nil)
	local rng = Random.new(77)
	local stone = Color3.fromRGB(150, 152, 160)
	for s = -1, 1, 2 do
		for i = 0, 3 do
			part(m, { Size = Vector3.new(2.2, 2.2, 2.2), CFrame = cf * CFrame.new(5 * s, 1.1 + i * 2.15, 0) * CFrame.Angles(0, rnd(rng, -0.2, 0.2), 0), Material = Enum.Material.Slate, Color = shade(stone, rng, 0.06) })
		end
	end
	for i = 0, 6 do
		local a = math.pi - i / 6 * math.pi
		local p = cf * CFrame.new(math.cos(a) * 5, 9.3 + math.sin(a) * 2.6, 0)
		part(m, { Size = Vector3.new(2.3, 1.9, 2.2), CFrame = p * CFrame.Angles(0, 0, a - math.pi / 2), Material = Enum.Material.Slate, Color = shade(stone, rng, 0.06) })
	end
	part(m, { Name = "Keystone", Size = Vector3.new(1.2, 1.2, 1.2), CFrame = cf * CFrame.new(0, 12.2, -1.2) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Neon, Color = color })
	local gate = part(m, {
		Name = "Gate",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 8.6, 8.6),
		CFrame = cf * CFrame.new(0, 5.6, 0) * CFrame.Angles(0, math.rad(90), 0),
		Material = Enum.Material.Neon,
		Color = color,
		Transparency = 0.45,
		CanCollide = false,
	})
	part(m, { Size = Vector3.new(8, 6.2, 0.3), CFrame = cf * CFrame.new(0, 3.1, 0), Material = Enum.Material.Neon, Color = color, Transparency = 0.45, CanCollide = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.new(1, 1, 1), color)
	pe.LightEmission = 0.8
	pe.Size = NumberSequence.new(0.5, 0)
	pe.Lifetime = NumberRange.new(1, 2)
	pe.Rate = 18
	pe.Speed = NumberRange.new(1, 2)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = gate
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = 16
	l.Brightness = 1.4
	l.Parent = gate
	for s = -1, 1, 2 do
		part(m, { Size = Vector3.new(3.4, 0.6, 3.4), CFrame = cf * CFrame.new(5 * s, 0.1, 0), Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(120, 122, 128) })
	end
	local root = part(m, { Name = "Root", Size = Vector3.new(8, 8, 3), CFrame = cf * CFrame.new(0, 4, 0), Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	-- the destination's name, floating over the arch so it reads from across the plaza
	if label then
		local bb = Instance.new("BillboardGui")
		bb.Name = "PortalName"
		bb.Size = UDim2.fromScale(12, 2.2)
		bb.StudsOffsetWorldSpace = Vector3.new(0, 11.6, 0)
		bb.MaxDistance = 110
		bb.LightInfluence = 0
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Text = label
		t.TextScaled = true
		t.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
		t.TextColor3 = Color3.new(1, 1, 1):Lerp(color, 0.35)
		t.TextStrokeColor3 = Color3.fromRGB(20, 22, 30)
		t.TextStrokeTransparency = 0.25
		t.Parent = bb
		bb.Parent = root
	end
	m.Parent = parent
	return m
end

-- Summoning altar: stepped round dais with a hovering storm crystal.
function Models.altar(parent: Instance, cf: CFrame)
	local m = model("Altar", nil)
	local stone = { Material = Enum.Material.Slate, Color = Color3.fromRGB(128, 132, 142) }
	for i, r in { 6, 4.6, 3.2 } do
		part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, r * 2, r * 2), CFrame = cf * CFrame.new(0, i * 0.8 - 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = stone.Material, Color = shade(stone.Color, Random.new(i), 0.05) })
	end
	limb(m, (cf * CFrame.new(0, 2.4, 0)).Position, (cf * CFrame.new(0, 4.2, 0)).Position, 0.7, stone)
	local gem = part(m, { Name = "Gem", Size = Vector3.new(1.4, 2.4, 1.4), CFrame = cf * CFrame.new(0, 6, 0) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 230, 255) })
	gem:SetAttribute("Spin", 1)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(120, 230, 255)
	l.Range = 18
	l.Parent = gem
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		part(m, { Size = Vector3.new(0.3, 0.06, 1.6), CFrame = cf * CFrame.new(math.cos(a) * 5.2, 0.82, math.sin(a) * 5.2) * CFrame.Angles(0, -a, 0), Material = Enum.Material.Neon, Color = Color3.fromRGB(120, 230, 255) })
	end
	local root = part(m, { Name = "Root", Size = Vector3.new(4, 5, 4), CFrame = cf * CFrame.new(0, 3, 0), Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	m.Parent = parent
	return m
end

-- Broken column for ruins: stacked, slightly offset drums with a cracked top.
function Models.ruinPillar(parent: Instance, base: Vector3, rng: Random, height: number)
	local m = model("Pillar", nil)
	local col = Color3.fromRGB(196, 194, 186)
	local y = 0
	part(m, { Size = Vector3.new(3.6, 0.8, 3.6), CFrame = CFrame.new(base + Vector3.new(0, 0.4, 0)), Material = Enum.Material.Limestone, Color = shade(col, rng, 0.05) })
	y = 0.8
	while y < height do
		local h = rnd(rng, 1.6, 2.4)
		part(m, {
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, 2.6, 2.6),
			CFrame = CFrame.new(base + Vector3.new(rnd(rng, -0.1, 0.1), y + h / 2, rnd(rng, -0.1, 0.1))) * CFrame.Angles(0, rnd(rng, 0, 6), math.rad(90)),
			Material = Enum.Material.Limestone,
			Color = shade(col, rng, 0.05),
		})
		y += h
	end
	part(m, { Size = Vector3.new(2.4, 1.2, 2.4), CFrame = CFrame.new(base + Vector3.new(0, y + 0.3, 0)) * CFrame.Angles(rnd(rng, -0.3, 0.3), rnd(rng, 0, 6), rnd(rng, -0.3, 0.3)), Material = Enum.Material.Limestone, Color = shade(col, rng, 0.05) }, "WedgePart")
	-- ivy creeping up one side
	for i = 1, 4 do
		blob(m, CFrame.new(base + Vector3.new(1.2, i * 0.9, rnd(rng, -0.6, 0.6))), Vector3.new(0.4, 1.2, 0.9), { Material = Enum.Material.Grass, Color = Color3.fromRGB(80, 130, 60), CanCollide = false })
	end
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- Old-growth redwood: a towering, gently tapering red trunk on flared buttress roots, bare for its
-- lower half, then tiers of drooping dark boughs that narrow to a spire. Players stand about a tenth
-- of its height. Not choppable; the trunk collides, the foliage does not.
function Models.redwood(parent: Instance, base: Vector3, rng: Random, scale: number?)
	local k = scale or 1
	local m = model("Redwood", nil)
	local barkCol = shade(Color3.fromRGB(132, 66, 44), rng, 0.06)
	local bark = { Material = Enum.Material.Wood, Color = barkCol }
	local H = rnd(rng, 50, 70) * k
	local r0 = rnd(rng, 2.6, 3.4) * k
	m:SetAttribute("TrunkRadius", r0)
	local lean = Vector3.new(rnd(rng, -1, 1), 0, rnd(rng, -1, 1)) * k
	local segs = 6
	local pts = {}
	for i = 0, segs do
		local t = i / segs
		local wob = if i > 0 and i < segs then Vector3.new(rnd(rng, -0.35, 0.35), 0, rnd(rng, -0.35, 0.35)) * k else Vector3.zero
		pts[i] = base + Vector3.new(0, H * t, 0) + lean * (t * t) + wob
	end
	local function radiusAt(t: number): number
		return r0 * (1 - 0.72 * t ^ 0.85)
	end
	for i = 1, segs do
		local r = radiusAt((i - 1) / segs)
		local a = pts[i - 1] - (if i == 1 then Vector3.new(0, 2, 0) else Vector3.zero)
		local b = pts[i] + (pts[i] - pts[i - 1]).Unit * 0.4
		local c = limb(m, a, b, r, bark)
		if c then
			c.Color = shade(barkCol, rng, 0.04)
			c.CanCollide = i <= 3
		end
		if i < segs then
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * (2 * radiusAt(i / segs) * 1.02), CFrame = CFrame.new(pts[i]), Material = bark.Material, Color = barkCol, CanCollide = false })
		end
	end
	-- deep vertical furrows: darker strips down the lower trunk
	local spin0 = rnd(rng, 0, math.pi * 2)
	for j = 1, 5 do
		local ang = spin0 + j / 5 * math.pi * 2
		local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local len = H * rnd(rng, 0.28, 0.42)
		limb(m, base + out * r0 * 0.93 + Vector3.new(0, 1, 0), pts[0]:Lerp(pts[segs], len / H) + out * radiusAt(len / H) * 0.9, 0.32 * k, { Material = Enum.Material.Wood, Color = shade(Color3.fromRGB(92, 44, 32), rng, 0.04), CanCollide = false, CanQuery = false })
	end
	-- buttress roots flaring into the ground
	for j = 1, 6 do
		local ang = spin0 + (j + 0.5) / 6 * math.pi * 2 + rnd(rng, -0.2, 0.2)
		local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local reach = r0 * rnd(rng, 1.7, 2.3)
		-- (solid: you walk round the roots, not through them)
		limb(m, base + out * r0 * 0.6 + Vector3.new(0, r0 * 1.3, 0), base + out * reach - Vector3.new(0, 0.6, 0), r0 * 0.42, { Material = Enum.Material.Wood, Color = barkCol, CanCollide = true })
		blob(m, CFrame.new(base + out * reach * 0.8 + Vector3.new(0, 0.2, 0)), Vector3.new(2.6, 0.8, 2.6) * k, { Material = Enum.Material.Grass, Color = shade(Color3.fromRGB(70, 112, 52), rng, 0.08), CanCollide = false, CanQuery = false })
	end
	-- a few dead stubs on the bare lower trunk
	for _ = 1, 3 do
		local t = rnd(rng, 0.3, 0.48)
		local ang = rnd(rng, 0, math.pi * 2)
		local out = Vector3.new(math.cos(ang), rnd(rng, -0.1, 0.25), math.sin(ang)).Unit
		local at = pts[0]:Lerp(pts[segs], t)
		limb(m, at, at + out * (radiusAt(t) + rnd(rng, 1.5, 3) * k), 0.28 * k, { Material = Enum.Material.Wood, Color = Color3.fromRGB(86, 62, 48), CanCollide = false, CanQuery = false })
	end
	-- the crown: tiers of drooping boughs, widest low, narrowing to a spire
	local leafCol = shade(Color3.fromRGB(48, 90, 52), rng, 0.05)
	local leaf = { Material = Enum.Material.Grass, CanCollide = false, CanQuery = false, CanTouch = false }
	local tiers = 7
	for i = 0, tiers - 1 do
		local t = 0.46 + i / tiers * 0.5
		local at = pts[0]:Lerp(pts[segs], t) + lean * (t * t - t)
		local span = (r0 * 3.2 + 3 * k) * (1 - (i / tiers) * 0.75)
		local nb = if i < 4 then 4 else 3
		local spin = rnd(rng, 0, math.pi * 2)
		local tone = 0.8 + 0.3 * i / tiers
		for j = 1, nb do
			local ang = spin + j / nb * math.pi * 2 + rnd(rng, -0.3, 0.3)
			local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
			local tip = at + out * span + Vector3.new(0, -span * 0.18, 0)
			limb(m, at, tip, 0.3 * k, { Material = Enum.Material.Wood, Color = Color3.fromRGB(96, 56, 40), CanCollide = false, CanQuery = false })
			local b = blob(m, CFrame.lookAt(at:Lerp(tip, 0.62), tip) * CFrame.Angles(math.rad(14), 0, 0), Vector3.new(span * 0.62, 2.4 * k, span * 0.95), leaf)
			b.Color = shade(Color3.new(leafCol.R * tone, leafCol.G * tone, leafCol.B * tone), rng, 0.03)
			b.Name = "Leaves"
		end
		local core = blob(m, CFrame.new(at + Vector3.new(0, 0.6 * k, 0)), Vector3.new(span * 0.9, 3 * k, span * 0.9), leaf)
		core.Color = shade(Color3.new(leafCol.R * tone * 0.9, leafCol.G * tone * 0.9, leafCol.B * tone * 0.9), rng, 0.03)
		core.Name = "Leaves"
	end
	local spire = pts[segs]
	for j = 0, 2 do
		local b = blob(m, CFrame.new(spire + Vector3.new(0, j * 2.2 * k, 0)), Vector3.new(3.4 - j, 3.2, 3.4 - j) * k, leaf)
		b.Color = shade(leafCol, rng, 0.03)
		b.Name = "Leaves"
	end
	m.Parent = parent
	return m
end

-- Fern: a fountain of long arching fronds, for the forest floor.
function Models.fern(parent: Instance, base: Vector3, rng: Random)
	local m = model("Fern", nil)
	local col = shade(Color3.fromRGB(84, 140, 62), rng, 0.08)
	local s = rnd(rng, 0.8, 1.4)
	local n = rng:NextInteger(6, 9)
	local spin = rnd(rng, 0, math.pi * 2)
	for j = 1, n do
		local ang = spin + j / n * math.pi * 2 + rnd(rng, -0.2, 0.2)
		local tilt = rnd(rng, 0.7, 1.1)
		local cf = CFrame.new(base) * CFrame.Angles(0, ang, 0) * CFrame.Angles(-tilt, 0, 0) * CFrame.new(0, 0, -1.6 * s)
		local f = blob(m, cf, Vector3.new(0.9 * s, 0.15, 3.4 * s), { Material = Enum.Material.Grass, Color = shade(col, rng, 0.05), CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
		f.Name = "Leaves"
	end
	m.Parent = parent
	return m
end

-- A fallen giant: a long mossy log on its side with a splintered end and a root plate.
function Models.fallenLog(parent: Instance, base: Vector3, rng: Random, groundAt: ((Vector3) -> Vector3)?)
	local m = model("FallenLog", nil)
	local len = rnd(rng, 16, 26)
	local r = rnd(rng, 1.6, 2.3)
	local yaw = rnd(rng, 0, math.pi * 2)
	local dir = Vector3.new(math.cos(yaw), rnd(rng, -0.04, 0.04), math.sin(yaw))
	local a = base + Vector3.new(0, r * 0.75, 0) - dir * len / 2
	local b = a + dir * len
	if groundAt then
		-- rest each end on the ground beneath it, a little sunk in, so it lies along slopes
		a = Vector3.new(a.X, groundAt(a).Y + r * 0.6, a.Z)
		b = Vector3.new(b.X, groundAt(b).Y + r * 0.6, b.Z)
		dir = (b - a).Unit
	end
	local bark = { Material = Enum.Material.Wood, Color = shade(Color3.fromRGB(110, 62, 44), rng, 0.05) }
	limb(m, a, b, r, bark)
	part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, r * 1.9, r * 1.9), CFrame = CFrame.lookAt(b, b + dir) * CFrame.Angles(0, math.rad(90), 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(196, 140, 96), CanCollide = false })
	-- root plate torn up at the far end
	for j = 1, 5 do
		local ang = j / 5 * math.pi * 2
		local off = (CFrame.lookAt(a, a + dir) * CFrame.Angles(0, 0, ang)).UpVector
		limb(m, a, a - dir * rnd(rng, 0.5, 1.5) + off * r * rnd(rng, 1.6, 2.4), r * 0.3, bark)
	end
	for _ = 1, 5 do
		local t = rnd(rng, 0.15, 0.95)
		blob(m, CFrame.new(a:Lerp(b, t) + Vector3.new(0, r * 0.85, 0)), Vector3.new(rnd(rng, 2, 3.5), 0.6, rnd(rng, 1.6, 2.4)), { Material = Enum.Material.Grass, Color = shade(Color3.fromRGB(80, 124, 56), rng, 0.08), CanCollide = false, CanQuery = false })
	end
	m.Parent = parent
	return m
end

-- The explorers' camp by the Thornwild portal: a crackling fire in a stone ring, log benches, a
-- canvas tent, a supply crate and a lantern. `cf` is the fire pit, facing into the island.
function Models.camp(parent: Instance, cf: CFrame)
	local m = model("Camp", nil)
	local stone = Color3.fromRGB(118, 114, 108)
	local logCol = Color3.fromRGB(104, 70, 48)
	local function at(x: number, y: number, z: number): Vector3
		return (cf * CFrame.new(x, y, z)).Position
	end
	-- fire pit
	for j = 0, 9 do
		local a = j / 10 * math.pi * 2
		blob(m, cf * CFrame.new(math.cos(a) * 2.3, 0.25, math.sin(a) * 2.3) * CFrame.Angles(0, a, 0), Vector3.new(1.2, 0.8, 1), { Material = Enum.Material.Slate, Color = shade(stone, Random.new(j), 0.08) })
	end
	part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 4, 4), CFrame = cf * CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Slate, Color = Color3.fromRGB(46, 40, 38), CanCollide = false })
	for j = 0, 3 do
		local a = j / 4 * math.pi * 2 + 0.4
		limb(m, at(math.cos(a) * 1.4, 0.2, math.sin(a) * 1.4), at(math.cos(a) * 0.2, 1.6, math.sin(a) * 0.2), 0.22, { Material = Enum.Material.Wood, Color = Color3.fromRGB(70, 44, 30), CanCollide = false })
	end
	local core = part(m, { Name = "Fire", Size = Vector3.new(1.6, 0.4, 1.6), CFrame = cf * CFrame.new(0, 0.5, 0), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 140, 50), CanCollide = false, CanQuery = false, Transparency = 0.2 })
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 9
	fire.Color = Color3.fromRGB(255, 150, 60)
	fire.SecondaryColor = Color3.fromRGB(255, 70, 20)
	fire.Parent = core
	local light = Instance.new("PointLight")
	light.Name = "FireLight"
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 28
	light.Brightness = 1.6
	light.Shadows = true
	light.Parent = core
	local emb = Instance.new("ParticleEmitter")
	emb.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emb.Color = ColorSequence.new(Color3.fromRGB(255, 180, 90), Color3.fromRGB(255, 90, 30))
	emb.LightEmission = 1
	emb.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18), NumberSequenceKeypoint.new(1, 0) })
	emb.Lifetime = NumberRange.new(1.2, 2.2)
	emb.Rate = 8
	emb.Speed = NumberRange.new(2, 4)
	emb.SpreadAngle = Vector2.new(20, 20)
	emb.Acceleration = Vector3.new(0.6, 0.5, 0)
	emb.Parent = core
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(120, 116, 112))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 1) })
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 5) })
	smoke.Lifetime = NumberRange.new(3, 5)
	smoke.Rate = 2
	smoke.Speed = NumberRange.new(2, 3)
	smoke.Acceleration = Vector3.new(0.4, 0.3, 0)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.Parent = core
	-- log benches around the fire
	for j, a in { -0.5, 1.3, 2.9 } do
		local c = at(math.cos(a) * 5.2, 0.55, math.sin(a) * 5.2)
		local side = Vector3.new(-math.sin(a), 0, math.cos(a))
		limb(m, c - side * 2.4, c + side * 2.4, 0.6, { Material = Enum.Material.Wood, Color = shade(logCol, Random.new(j), 0.06) })
	end
	-- the tent, behind the fire
	local tcf = cf * CFrame.new(0, 0, 9) * CFrame.Angles(0, math.pi, 0)
	local canvas = Color3.fromRGB(196, 174, 132)
	for s = -1, 1, 2 do
		part(m, { Size = Vector3.new(0.15, 4.4, 6), CFrame = tcf * CFrame.new(s * 1.55, 1.7, 0) * CFrame.Angles(0, 0, s * math.rad(38)), Material = Enum.Material.Fabric, Color = canvas })
	end
	part(m, { Size = Vector3.new(0.15, 0.15, 3.4), CFrame = tcf * CFrame.new(0, 3.5, -2.6) * CFrame.Angles(math.rad(90), 0, 0), Material = Enum.Material.Wood, Color = logCol })
	limb(m, (tcf * CFrame.new(0, 0, -3.2)).Position, (tcf * CFrame.new(0, 3.6, -3.2)).Position, 0.12, { Material = Enum.Material.Wood, Color = logCol })
	limb(m, (tcf * CFrame.new(0, 0, 3.2)).Position, (tcf * CFrame.new(0, 3.6, 3.2)).Position, 0.12, { Material = Enum.Material.Wood, Color = logCol })
	limb(m, (tcf * CFrame.new(0, 3.55, -3.2)).Position, (tcf * CFrame.new(0, 3.55, 3.2)).Position, 0.1, { Material = Enum.Material.Wood, Color = logCol })
	part(m, { Size = Vector3.new(2.2, 0.25, 5), CFrame = tcf * CFrame.new(0, 0.12, 0.2), Material = Enum.Material.Fabric, Color = Color3.fromRGB(150, 64, 54), CanCollide = false })
	-- supply crate and a lantern on a post
	part(m, { Size = Vector3.new(2, 1.6, 1.6), CFrame = cf * CFrame.new(5.5, 0.8, 6.5) * CFrame.Angles(0, 0.4, 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 110, 72) })
	part(m, { Size = Vector3.new(1.3, 1, 1.1), CFrame = cf * CFrame.new(5.3, 2.1, 6.4) * CFrame.Angles(0, 0.9, 0), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(140, 100, 66) })
	local post = at(-5.5, 0, 6.5)
	limb(m, post - Vector3.new(0, 0.5, 0), post + Vector3.new(0, 5, 0), 0.16, { Material = Enum.Material.Wood, Color = logCol })
	limb(m, post + Vector3.new(0, 4.8, 0), post + Vector3.new(0.9, 4.8, 0), 0.08, { Material = Enum.Material.Wood, Color = logCol })
	local lamp = part(m, { Size = Vector3.new(0.5, 0.7, 0.5), CFrame = CFrame.new(post + Vector3.new(0.9, 4.2, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 210, 130), CanCollide = false })
	local ll = Instance.new("PointLight")
	ll.Color = Color3.fromRGB(255, 200, 130)
	ll.Range = 14
	ll.Brightness = 0.9
	ll.Parent = lamp
	m.PrimaryPart = core
	m.Parent = parent
	return m
end

-- Ward stone: a short mossy standing stone with a softly glowing rune, ringing a safe camp.
function Models.wardStone(parent: Instance, base: Vector3, face: Vector3, rng: Random)
	local m = model("WardStone", nil)
	local h = rnd(rng, 2.6, 3.6)
	local cf = CFrame.lookAt(base, Vector3.new(face.X, base.Y, face.Z)) * CFrame.Angles(rnd(rng, -0.08, 0.08), 0, rnd(rng, -0.08, 0.08))
	part(m, { Size = Vector3.new(1.5, h, 0.9), CFrame = cf * CFrame.new(0, h / 2 - 0.3, 0), Material = Enum.Material.Slate, Color = shade(Color3.fromRGB(120, 124, 120), rng, 0.06) })
	part(m, { Size = Vector3.new(1.1, 0.7, 0.75), CFrame = cf * CFrame.new(0, h - 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Slate, Color = shade(Color3.fromRGB(110, 114, 110), rng, 0.06) }, "WedgePart")
	local rune = part(m, { Name = "Rune", Size = Vector3.new(0.5, 1.2, 0.05), CFrame = cf * CFrame.new(0, h * 0.55, -0.47), Material = Enum.Material.Neon, Color = Color3.fromRGB(140, 230, 200), CanCollide = false })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(140, 230, 200)
	l.Range = 7
	l.Brightness = 0.7
	l.Parent = rune
	blob(m, cf * CFrame.new(0.3, 0.3, 0.1), Vector3.new(1.8, 0.6, 1.4), { Material = Enum.Material.Grass, Color = Color3.fromRGB(78, 122, 58), CanCollide = false, CanQuery = false })
	m.Parent = parent
	return m
end

-- Mossy boulder: two or three weathered stones leaning together under a cap of moss.
function Models.boulder(parent: Instance, base: Vector3, rng: Random)
	local m = model("Boulder", nil)
	local s = rnd(rng, 1.2, 2.6)
	local stone = shade(Color3.fromRGB(120, 122, 116), rng, 0.06)
	for i = 1, rng:NextInteger(2, 3) do
		local off = if i == 1 then Vector3.zero else Vector3.new(rnd(rng, -1.6, 1.6), 0, rnd(rng, -1.6, 1.6)) * s
		local size = Vector3.new(rnd(rng, 2.6, 3.6), rnd(rng, 1.8, 2.8), rnd(rng, 2.4, 3.4)) * s * (if i == 1 then 1 else 0.6)
		blob(m, CFrame.new(base + off + Vector3.new(0, size.Y * 0.3, 0)) * CFrame.Angles(rnd(rng, -0.3, 0.3), rnd(rng, 0, 6.3), rnd(rng, -0.3, 0.3)), size, { Material = Enum.Material.Slate, Color = shade(stone, rng, 0.04) })
		if i == 1 then
			blob(m, CFrame.new(base + off + Vector3.new(rnd(rng, -0.3, 0.3), size.Y * 0.68, 0)), Vector3.new(size.X * 0.8, size.Y * 0.32, size.Z * 0.75), { Material = Enum.Material.Grass, Color = shade(Color3.fromRGB(78, 120, 56), rng, 0.06), CanCollide = false, CanQuery = false })
		end
	end
	m.Parent = parent
	return m
end

-- Giant mushroom for the Glowcap Hollow: a pale, gently curving stem under a broad cap, gills
-- underneath, pale spots on top; the cap glows after dusk (tagged NightGlow) with a soft light.
function Models.giantMushroom(parent: Instance, base: Vector3, rng: Random, scale: number?)
	local m = model("GiantMushroom", nil)
	local k = scale or 1
	local h = rnd(rng, 6, 10) * k
	local tint = if rng:NextNumber() < 0.55 then Color3.fromRGB(110, 220, 255) else Color3.fromRGB(190, 140, 255)
	local lean = Vector3.new(rnd(rng, -0.25, 0.25), 1, rnd(rng, -0.25, 0.25)).Unit
	local stem = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(230, 224, 206) }
	local mid = base + Vector3.new(0, h * 0.5, 0) + Vector3.new(lean.X, 0, lean.Z) * h * 0.25
	local top = base + lean * h
	limb(m, base - Vector3.new(0, 0.5, 0), mid, 0.55 * k, stem)
	limb(m, mid, top, 0.45 * k, stem)
	part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.95 * k, CFrame = CFrame.new(mid), Material = stem.Material, Color = stem.Color })
	blob(m, CFrame.new(base + Vector3.new(0, 0.2, 0)), Vector3.new(2.2, 0.8, 2.2) * k, { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(214, 206, 186) })
	-- skirt ring part way up
	blob(m, CFrame.new(mid:Lerp(top, 0.55)), Vector3.new(1.6, 0.25, 1.6) * k, { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(240, 236, 222), CanCollide = false })
	local capR = rnd(rng, 3.2, 4.6) * k
	local capCF = CFrame.lookAt(top, top + lean) * CFrame.Angles(-math.pi / 2, 0, 0)
	-- a muted cap; after dusk only its spots glow, so the grove shimmers instead of blazing
	local cap = blob(m, capCF * CFrame.new(0, 0.5 * k, 0), Vector3.new(capR * 2, capR * 0.85, capR * 2), { Name = "Cap", Material = Enum.Material.SmoothPlastic, Color = tint:Lerp(Color3.fromRGB(58, 56, 82), 0.68) })
	blob(m, capCF * CFrame.new(0, -0.05 * k, 0), Vector3.new(capR * 1.8, capR * 0.25, capR * 1.8), { Material = Enum.Material.SmoothPlastic, Color = tint:Lerp(Color3.fromRGB(40, 36, 60), 0.7), CanCollide = false })
	for _ = 1, rng:NextInteger(5, 9) do
		local a, d = rnd(rng, 0, math.pi * 2), rnd(rng, 0.2, 0.75) * capR
		local y = math.sqrt(math.max(0, 1 - (d / capR) ^ 2)) * capR * 0.42 + 0.5 * k
		local dot = blob(m, capCF * CFrame.new(math.cos(a) * d, y, math.sin(a) * d), Vector3.new(0.6, 0.2, 0.6) * k * rnd(rng, 0.7, 1.4), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(226, 230, 236), CanCollide = false, CanQuery = false })
		dot:SetAttribute("GlowColor", tint)
		CollectionService:AddTag(dot, "NightGlow")
	end
	local l = Instance.new("PointLight")
	l.Color = tint
	l.Range = 8 * k
	l.Brightness = 0.3
	l:SetAttribute("Day", 0)
	l:SetAttribute("Night", 0.45)
	CollectionService:AddTag(l, "NightLight")
	l.Parent = cap
	m.Parent = parent
	return m
end

-- A lily pad floating on still water (some with a pink flower). `base` is on the water surface.
function Models.lilyPad(parent: Instance, base: Vector3, rng: Random)
	local m = model("LilyPad", nil)
	local r = rnd(rng, 0.8, 1.6)
	part(m, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, r * 2, r * 2), CFrame = CFrame.new(base + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, rnd(rng, 0, 6.3), math.rad(90)), Material = Enum.Material.SmoothPlastic, Color = shade(Color3.fromRGB(70, 132, 60), rng, 0.08), CanCollide = false, CanQuery = false })
	if rng:NextNumber() < 0.3 then
		local c = base + Vector3.new(rnd(rng, -0.3, 0.3), 0.25, rnd(rng, -0.3, 0.3))
		for j = 1, 6 do
			local a = j / 6 * math.pi * 2
			blob(m, CFrame.new(c) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(35), 0, 0) * CFrame.new(0, 0.12, -0.18), Vector3.new(0.22, 0.08, 0.45), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(255, 176, 210), CanCollide = false, CanQuery = false })
		end
		blob(m, CFrame.new(c + Vector3.new(0, 0.12, 0)), Vector3.new(0.2, 0.15, 0.2), { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 226, 120), CanCollide = false, CanQuery = false })
	end
	m.Parent = parent
	return m
end

-- A clump of reeds and cattails for a lake shore.
function Models.reeds(parent: Instance, base: Vector3, rng: Random)
	local m = model("Reeds", nil)
	local green = shade(Color3.fromRGB(96, 140, 70), rng, 0.08)
	for _ = 1, rng:NextInteger(7, 12) do
		local off = Vector3.new(rnd(rng, -1, 1), 0, rnd(rng, -1, 1))
		local h = rnd(rng, 2.5, 4.5)
		local tip = base + off + Vector3.new(rnd(rng, -0.4, 0.4), h, rnd(rng, -0.4, 0.4))
		limb(m, base + off, tip, 0.06, { Material = Enum.Material.Grass, Color = shade(green, rng, 0.05), CanCollide = false, CanQuery = false })
		if rng:NextNumber() < 0.35 then
			local d = (tip - base - off).Unit
			limb(m, tip - d * 0.9, tip - d * 0.1, 0.13, { Material = Enum.Material.Fabric, Color = Color3.fromRGB(110, 72, 44), CanCollide = false, CanQuery = false })
		end
	end
	m.Parent = parent
	return m
end

-- A broken stone arch: two worn columns and a fallen lintel, half reclaimed by moss.
function Models.ruinArch(parent: Instance, cf: CFrame, rng: Random)
	local m = model("RuinArch", nil)
	local col = Color3.fromRGB(196, 194, 186)
	local stone = { Material = Enum.Material.Limestone }
	for _, x in { -5, 5 } do
		local h = if x < 0 then 12 else 8.5
		part(m, { Size = Vector3.new(3.4, 1, 3.4), CFrame = cf * CFrame.new(x, 0.3, 0), Material = stone.Material, Color = shade(col, rng, 0.04) })
		local y = 0.8
		while y < h do
			local sh = rnd(rng, 1.4, 2.2)
			part(m, { Size = Vector3.new(2.6, sh, 2.6), CFrame = cf * CFrame.new(x + rnd(rng, -0.08, 0.08), y + sh / 2, rnd(rng, -0.08, 0.08)) * CFrame.Angles(0, rnd(rng, -0.05, 0.05), 0), Material = stone.Material, Color = shade(col, rng, 0.05) })
			y += sh
		end
		for i = 1, 4 do
			blob(m, cf * CFrame.new(x + 1.35, i * 1.6, rnd(rng, -0.8, 0.8)), Vector3.new(0.45, 1.6, 1.1), { Material = Enum.Material.Grass, Color = Color3.fromRGB(80, 130, 60), CanCollide = false, CanQuery = false })
		end
	end
	-- the lintel still spans from the tall column, cracked, its far end resting on the ground
	part(m, { Size = Vector3.new(13, 1.8, 2.8), CFrame = cf * CFrame.new(0.5, 6.4, 0) * CFrame.Angles(0, 0, math.rad(-32)), Material = stone.Material, Color = shade(col, rng, 0.05) })
	for i = 1, 5 do
		part(m, { Size = Vector3.new(rnd(rng, 0.8, 1.6), rnd(rng, 0.6, 1.2), rnd(rng, 0.8, 1.6)), CFrame = cf * CFrame.new(rnd(rng, -6, 8), 0.4, rnd(rng, -3, 3)) * CFrame.Angles(rnd(rng, -0.5, 0.5), rnd(rng, 0, 6), rnd(rng, -0.5, 0.5)), Material = stone.Material, Color = shade(col, rng, 0.06) })
	end
	m.Parent = parent
	return m
end

-- Gloomling (Moonwell Sanctum): a Mistling steeped in the sanctum's dark. Ink-blue shadow with a cold moon core;
-- it wears a shroud of dark smoke that the client thins away whenever moonlight touches it (attribute Lit).
function Models.gloomling(parent: Instance, cf: CFrame, scale: number?)
	local m = Models.mistling(parent, cf, scale)
	m.Name = "Gloomling"
	local ink = Color3.fromRGB(30, 32, 52)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 then
			if d.Material == Enum.Material.Neon then
				d.Color = Color3.fromRGB(176, 214, 255)
			else
				local h, sat, v = d.Color:ToHSV()
				d.Color = ink:Lerp(Color3.fromHSV(0.66, math.min(sat, 0.35), v * 0.55), 0.35)
			end
		elseif d:IsA("ParticleEmitter") then
			d.Color = ColorSequence.new(Color3.fromRGB(22, 22, 38))
		end
	end
	local root = m.PrimaryPart
	if root then
		local shroud = Instance.new("ParticleEmitter")
		shroud.Name = "Shroud"
		shroud.Texture = "rbxasset://textures/particles/smoke_main.dds"
		shroud.Color = ColorSequence.new(Color3.fromRGB(14, 14, 26))
		shroud.Size = NumberSequence.new(2.2 * (scale or 1), 3.2 * (scale or 1))
		shroud.Transparency = NumberSequence.new(0.35, 1)
		shroud.Lifetime = NumberRange.new(0.8, 1.3)
		shroud.Rate = 18
		shroud.Speed = NumberRange.new(0.3, 0.8)
		shroud.SpreadAngle = Vector2.new(180, 180)
		shroud.Parent = root
	end
	return m
end

-- Hollowmask (Moonwell Sanctum, DUNGEON.md "Redesign v2"): a shadow yokai, a porcelain kitsune mask over a
-- hooded cloak of ink ribbons, two clawed hands and two fox tails, modelled in Blender
-- (tools/blender/mob_hollowmask.py). The server holds only the rig: an invisible Root and one bone per piece
-- (Mask, Cloak, HandL, HandR, TailL, TailR) whose Pivot sits at the piece's joint. The client (MobDress) welds
-- the Blender meshes to the pivots, because EditableMesh content does not replicate; MobFx animates the bones.
-- Root at the body's centre; the art spans about 2.3 studs below it to 3.2 above (scale 1). Moon rim and
-- shroud as the Gloomling had (attribute Lit, SanctumHud).
Models.HOLLOWMASK_JOINTS = {
	-- Blender (x, y, z) -> Roblox (x, z, -y)
	Mask = Vector3.new(0, 1.05, -0.35),
	Cloak = Vector3.new(0, 0.95, 0),
	HandL = Vector3.new(-1.55, 0.25, -0.55),
	HandR = Vector3.new(1.55, 0.25, -0.55),
	TailL = Vector3.new(-0.35, 0.1, 0.65),
	TailR = Vector3.new(0.35, 0.1, 0.65),
}
function Models.hollowmask(parent: Instance, cf: CFrame, scale: number?)
	local m = model("Hollowmask", nil)
	-- the hitbox: the cloak and mask column, hem to ear tips (the hands reach past it; Config radius 1.6 covers them)
	local root = part(m, { Name = "Root", Size = Vector3.new(2.6, 6.3, 2.4), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	for name, j in Models.HOLLOWMASK_JOINTS do
		bone(m, name, cf * CFrame.new(j))
	end
	m:SetAttribute("Dress", "Hollowmask")
	local mask = m:FindFirstChild("Mask")
	local light = Instance.new("PointLight")
	light.Name = "FoxFire"
	light.Color = Color3.fromRGB(120, 226, 255)
	light.Range = 10
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = mask and mask:FindFirstChild("Pivot") or root
	-- ink wisps shed from the cloak's hem, and the shroud the moonlight burns away
	local wisp = Instance.new("ParticleEmitter")
	wisp.Name = "Wisps"
	wisp.Texture = "rbxasset://textures/particles/smoke_main.dds"
	wisp.Color = ColorSequence.new(Color3.fromRGB(26, 22, 44), Color3.fromRGB(60, 52, 110))
	wisp.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	wisp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0.2) })
	wisp.Lifetime = NumberRange.new(0.9, 1.5)
	wisp.Rate = 10
	wisp.Speed = NumberRange.new(0.4, 1)
	wisp.Acceleration = Vector3.new(0, -0.6, 0)
	wisp.SpreadAngle = Vector2.new(60, 60)
	wisp.EmissionDirection = Enum.NormalId.Bottom
	wisp.Parent = root
	local s = scale or 1
	local shroud = Instance.new("ParticleEmitter")
	shroud.Name = "Shroud"
	shroud.Texture = "rbxasset://textures/particles/smoke_main.dds"
	shroud.Color = ColorSequence.new(Color3.fromRGB(14, 14, 26))
	shroud.Size = NumberSequence.new(2.2 * s, 3.2 * s)
	shroud.Transparency = NumberSequence.new(0.35, 1)
	shroud.Lifetime = NumberRange.new(0.8, 1.3)
	shroud.Rate = 18
	shroud.Speed = NumberRange.new(0.3, 0.8)
	shroud.SpreadAngle = Vector2.new(180, 180)
	shroud.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- Koi Wraith (the Tidewheel Cistern, tools/blender/mob_koiwraith.py): a ghost koi, porcelain and vermillion with
-- veil fins. Bones only; MobDress puts the Blender pieces on, MobFx swims and flops them, SanctumCistern moves it.
Models.SHARDVEIL_JOINTS = {
	-- Blender (x, y, z) -> Roblox (x, z, -y)
	Body = Vector3.new(0, 0, 0),
	Head = Vector3.new(0, 1.62, -0.05),
	Halo = Vector3.new(0, 1.85, 0.42),
	ArmL = Vector3.new(-0.52, 1.18, 0),
	ArmR = Vector3.new(0.52, 1.18, 0),
	Ribbon = Vector3.new(0, 1.05, 0.32),
}
function Models.shardveil(parent: Instance, cf: CFrame, scale: number?)
	local m = model("Shardveil", nil)
	-- the hitbox: the shard skirt's tips to the crown, the shoulders' width
	local root = part(m, { Name = "Root", Size = Vector3.new(2.2, 4.6, 1.8), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	for name, j in Models.SHARDVEIL_JOINTS do
		bone(m, name, cf * CFrame.new(j))
	end
	m:SetAttribute("Dress", "Shardveil")
	local head = m:FindFirstChild("Head")
	local light = Instance.new("PointLight")
	light.Name = "SpiritGlow"
	light.Color = Color3.fromRGB(190, 150, 255)
	light.Range = 11
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = head and head:FindFirstChild("Pivot") or root
	-- glints falling from the shard skirt as it drifts
	local glint = Instance.new("ParticleEmitter")
	glint.Name = "Glint"
	glint.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	glint.Color = ColorSequence.new(Color3.fromRGB(230, 220, 255), Color3.fromRGB(190, 140, 255))
	glint.LightEmission = 0.9
	glint.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	glint.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.02) })
	glint.Lifetime = NumberRange.new(0.8, 1.4)
	glint.Rate = 6
	glint.Speed = NumberRange.new(0.2, 0.8)
	glint.Acceleration = Vector3.new(0, -3, 0)
	glint.SpreadAngle = Vector2.new(180, 180)
	glint.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- Lotus Knight (the Bloom Court's mini-boss, tools/blender/mob_lotusknight.py): porcelain-and-lotus armour, the
-- Petal Shield on the left arm, a crescent glaive in the right. Bones only; MobDress dresses it, MobFx moves it
-- from the "Knight" attribute SanctumBloom sets (idle / guard / sweep / thrust / step / ward / broken / dead).
-- The joints sit 4 studs under the root's middle: the root is the hitbox from the boots to the crest.
Models.LOTUSKNIGHT_JOINTS = {
	-- Blender (x, y, z) -> Roblox (x, z - 4, -y)
	Body = Vector3.new(0, -4, 0),
	Head = Vector3.new(0, 1.55, -0.06),
	ArmL = Vector3.new(-1.08, 1.0, 0),
	ArmR = Vector3.new(1.08, 1.0, 0),
	LegL = Vector3.new(-0.46, -0.95, 0),
	LegR = Vector3.new(0.46, -0.95, 0),
	Cape = Vector3.new(0, 1.15, 0.55),
}
function Models.lotusknight(parent: Instance, cf: CFrame, scale: number?)
	local m = model("LotusKnight", nil)
	local root = part(m, { Name = "Root", Size = Vector3.new(3.4, 8, 2.8), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	for name, j in Models.LOTUSKNIGHT_JOINTS do
		bone(m, name, cf * CFrame.new(j))
	end
	m:SetAttribute("Dress", "LotusKnight")
	m:SetAttribute("BossName", "The Lotus Knight")
	local head = m:FindFirstChild("Head")
	local light = Instance.new("PointLight")
	light.Name = "VisorGlow"
	light.Color = Color3.fromRGB(255, 180, 215)
	light.Range = 10
	light.Brightness = 0.9
	light.Shadows = false
	light.Parent = head and head:FindFirstChild("Pivot") or root
	-- petals shed from the armour as it moves
	local petals = Instance.new("ParticleEmitter")
	petals.Name = "Petals"
	petals.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	petals.Color = ColorSequence.new(Color3.fromRGB(255, 200, 225), Color3.fromRGB(255, 150, 200))
	petals.LightEmission = 0.6
	petals.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	petals.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0.08) })
	petals.Lifetime = NumberRange.new(1.4, 2.4)
	petals.Rate = 5
	petals.Speed = NumberRange.new(0.4, 1.2)
	petals.Acceleration = Vector3.new(0, -1.2, 0)
	petals.RotSpeed = NumberRange.new(-90, 90)
	petals.SpreadAngle = Vector2.new(180, 180)
	petals.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- Nocturne (the Moonwell Heart's boss, tools/blender/mob_nocturne.py): a great luna-style moon moth, 21 studs from
-- wingtip to wingtip. The bones are the body and four wings; MobFx beats the wings round the body's long axis.
Models.NOCTURNE_JOINTS = {
	-- Blender (x, y, z) -> Roblox (x, z, -y)
	Body = Vector3.new(0, 0, 0),
	WingFL = Vector3.new(-0.75, 0.35, -0.55),
	WingFR = Vector3.new(0.75, 0.35, -0.55),
	WingHL = Vector3.new(-0.7, 0.2, 0.45),
	WingHR = Vector3.new(0.7, 0.2, 0.45),
}
function Models.nocturne(parent: Instance, cf: CFrame, scale: number?)
	local m = model("Nocturne", nil)
	-- the hitbox: the body and the inner wings (blades reach it from below and beside)
	local root = part(m, { Name = "Root", Size = Vector3.new(11, 4.5, 9), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	for name, j in Models.NOCTURNE_JOINTS do
		bone(m, name, cf * CFrame.new(j))
	end
	m:SetAttribute("Dress", "Nocturne")
	m:SetAttribute("BossName", "Nocturne, the Moon Moth")
	local light = Instance.new("PointLight")
	light.Name = "MoonGlow"
	light.Color = Color3.fromRGB(214, 204, 255)
	light.Range = 26
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = root
	-- moonscale dust shed from the wings as they beat
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Scales"
	dust.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(235, 228, 255), Color3.fromRGB(180, 160, 255))
	dust.LightEmission = 0.8
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
	dust.Lifetime = NumberRange.new(2, 3.5)
	dust.Rate = 14
	dust.Speed = NumberRange.new(0.5, 1.5)
	dust.Acceleration = Vector3.new(0, -1.5, 0)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Shape = Enum.ParticleEmitterShape.Box
	dust.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

-- Duskmoth (Nocturne's brood, the same script with "dusk"): small indigo moths with amber eye-spots
Models.DUSKMOTH_JOINTS = {
	Body = Vector3.new(0, 0, 0),
	WingFL = Vector3.new(-0.195, 0.091, -0.143),
	WingFR = Vector3.new(0.195, 0.091, -0.143),
}
function Models.duskmoth(parent: Instance, cf: CFrame, scale: number?)
	local m = model("Duskmoth", nil)
	local root = part(m, { Name = "Root", Size = Vector3.new(3.2, 1.6, 2.6), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	for name, j in Models.DUSKMOTH_JOINTS do
		bone(m, name, cf * CFrame.new(j))
	end
	m:SetAttribute("Dress", "Duskmoth")
	local light = Instance.new("PointLight")
	light.Name = "EyeGlow"
	light.Color = Color3.fromRGB(255, 180, 100)
	light.Range = 7
	light.Brightness = 0.7
	light.Shadows = false
	light.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

Models.KOIWRAITH_JOINTS = {
	-- Blender (x, y, z) -> Roblox (x, z, -y)
	Body = Vector3.new(0, 0, 0),
	Head = Vector3.new(0, 0.05, -1.5),
	Tail = Vector3.new(0, 0, 1.5),
	FinL = Vector3.new(-0.75, -0.35, -0.75),
	FinR = Vector3.new(0.75, -0.35, -0.75),
	Veil = Vector3.new(0, 0.85, -0.2),
}
function Models.koiwraith(parent: Instance, cf: CFrame, scale: number?)
	local m = model("KoiWraith", nil)
	-- the hitbox: snout to the tail's root and a little of the fan, the body's depth
	local root = part(m, { Name = "Root", Size = Vector3.new(2.2, 2.4, 7.4), CFrame = cf, Transparency = 1, CanCollide = false })
	m.PrimaryPart = root
	for name, j in Models.KOIWRAITH_JOINTS do
		bone(m, name, cf * CFrame.new(j))
	end
	m:SetAttribute("Dress", "KoiWraith")
	local head = m:FindFirstChild("Head")
	local light = Instance.new("PointLight")
	light.Name = "SpiritGlow"
	light.Color = Color3.fromRGB(140, 236, 255)
	light.Range = 12
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = head and head:FindFirstChild("Pivot") or root
	-- spray shed from the fins when it leaves the water (MobFx turns it up in the air)
	local spray = Instance.new("ParticleEmitter")
	spray.Name = "Spray"
	spray.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spray.Color = ColorSequence.new(Color3.fromRGB(170, 240, 255), Color3.fromRGB(110, 255, 220))
	spray.LightEmission = 0.8
	spray.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	spray.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
	spray.Lifetime = NumberRange.new(0.5, 0.9)
	spray.Rate = 0
	spray.Speed = NumberRange.new(1, 3)
	spray.Acceleration = Vector3.new(0, -14, 0)
	spray.SpreadAngle = Vector2.new(70, 70)
	spray.Parent = root
	weldAll(m, root)
	if scale and scale ~= 1 then
		m:ScaleTo(scale)
	end
	m.Parent = parent
	return m
end

return Models
