-- Procedural visuals for Nimbara. Everything is built from tapered limbs, ellipsoids and faceted
-- wedges so that props read as organic shapes rather than plain boxes.
local Config = require(script.Parent.Config)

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
-- Trees: tapered, slightly leaning trunk with root flares and branches. Returns canopy blobs that the
-- island service fills with LeafyGrass terrain so the foliage is soft and irregular.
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
	local hit = part(m, {
		Name = "Hitbox",
		Size = Vector3.new(4, 7, 4),
		CFrame = CFrame.new(base + Vector3.new(0, 3.5, 0)),
		Transparency = 1,
		CanCollide = false,
	})
	m.PrimaryPart = hit
	m.Parent = parent
	return m, blobs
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
local function weldAll(m: Model, root: BasePart)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d ~= root then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
		end
	end
end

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
		l.Parent = core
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

function Models.buildPiece(id: string, cf: CFrame): Instance
	local def = Config.BuildById[id]
	if def.kind == "block" or def.kind == "wedge" then
		local p = part(nil, {
			Name = id,
			Size = Vector3.new(4, 4, 4),
			CFrame = cf,
			Material = def.material,
			Color = def.color,
			Transparency = def.transparency or 0,
		}, if def.kind == "wedge" then "WedgePart" else "Part")
		return p
	end
	return furniture(id, cf)
end

---------------------------------------------------------------------------------------------------
-- Island set pieces.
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
	local spot = part(m, { Name = "FishSpot", Size = Vector3.new(2, 3, 5), CFrame = cf * CFrame.new(length - 1, 1.5, 0), Transparency = 1, CanCollide = false })
	m.PrimaryPart = spot
	m.Parent = parent
	return m
end

function Models.stall(parent: Instance, cf: CFrame)
	local m = model("Market", nil)
	local wood = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(150, 106, 68) }
	local post = { Material = Enum.Material.Wood, Color = Color3.fromRGB(96, 68, 48) }
	local counter = part(m, { Name = "Counter", Size = Vector3.new(7, 3, 2.2), CFrame = cf * CFrame.new(0, 1.5, 0), Material = wood.Material, Color = wood.Color })
	part(m, { Size = Vector3.new(7.4, 0.3, 2.6), CFrame = cf * CFrame.new(0, 3.1, 0), Material = Enum.Material.Wood, Color = Color3.fromRGB(110, 78, 52) })
	for _, x in { -3.4, 3.4 } do
		for _, z in { -1.2, 2.8 } do
			limb(m, (cf * CFrame.new(x, 0, z)).Position, (cf * CFrame.new(x, 7.2 - (z > 0 and 0.8 or 0), z)).Position, 0.22, post)
		end
	end
	local stripes = { Color3.fromRGB(214, 84, 72), Color3.fromRGB(246, 236, 214) }
	for i = 0, 6 do
		local w = part(m, {
			Size = Vector3.new(1.05, 1.2, 4.8),
			CFrame = cf * CFrame.new(-3.15 + i * 1.05, 7.3, 0.8) * CFrame.Angles(0, math.rad(180), 0),
			Material = Enum.Material.Fabric,
			Color = stripes[(i % 2) + 1],
		}, "WedgePart")
		w.CanCollide = false
	end
	local rng = Random.new(5)
	for k, c in { Color3.fromRGB(232, 200, 110), Color3.fromRGB(170, 190, 255), Color3.fromRGB(255, 150, 60) } do
		local crate = part(m, { Size = Vector3.new(1.6, 1.0, 1.4), CFrame = cf * CFrame.new(-2.6 + (k - 1) * 2.4, 3.75, 0.1), Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(170, 124, 80) })
		for _ = 1, 5 do
			part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * rnd(rng, 0.45, 0.6), CFrame = crate.CFrame * CFrame.new(rnd(rng, -0.5, 0.5), 0.6, rnd(rng, -0.4, 0.4)), Color = c, CanCollide = false })
		end
	end
	local board = part(m, { Name = "Sign", Size = Vector3.new(5, 1.3, 0.2), CFrame = cf * CFrame.new(0, 6.0, -1.3), Material = Enum.Material.Wood, Color = Color3.fromRGB(90, 64, 44) })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.PixelsPerStud = 40
	sg.Parent = board
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "MARKET"
	t.TextScaled = true
	t.Font = Enum.Font.Fantasy
	t.TextColor3 = Color3.fromRGB(255, 230, 170)
	t.Parent = sg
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

return Models
