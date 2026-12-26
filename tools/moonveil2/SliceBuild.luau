-- SliceBuild: dresses the Moonveil slice (task 019, phase 2) after IslandGen has written its terrain.
-- Every piece is seated on the real terrain surface (raycast), kept trees and rocks are cloned with their fitted
-- collision (bark cells, RockShell cells), and the result goes through FitCheck (overlaps between models,
-- floating, hitbox fit).
--
--   local SB = require(ServerStorage.NimbaraDev.SliceBuild)
--   local model = SB.build(spec)        -- workspace.MoonveilSlice (replaces an old one)

local SB = {}

local RNG = Random.new(1903)
local okFC, FitCheck = pcall(function()
	return require(script.Parent:WaitForChild("FitCheck", 2))
end)
FitCheck = if okFC then FitCheck else nil

local C = {
	slate = Color3.fromRGB(96, 104, 116),
	slateDark = Color3.fromRGB(70, 76, 88),
	stone = Color3.fromRGB(168, 166, 158),
	moss = Color3.fromRGB(92, 128, 78),
	wood = Color3.fromRGB(122, 84, 58),
	woodDark = Color3.fromRGB(86, 58, 42),
	peony = Color3.fromRGB(190, 84, 104),
	jade = Color3.fromRGB(64, 138, 118),
	jadeDark = Color3.fromRGB(44, 104, 90),
	gold = Color3.fromRGB(214, 176, 92),
	moon = Color3.fromRGB(196, 222, 255),
	lantern = Color3.fromRGB(255, 214, 150),
}

---------------------------------------------------------------------------------------------------
-- ground

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

local function groundY(x: number, z: number): number?
	local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -900, 0), terrainOnly)
	return hit and hit.Position.Y
end

-- lowest ground under a round footprint: a base set here never hangs over a dip
local function seatY(x: number, z: number, r: number): number
	local lo = groundY(x, z) or 0
	for i = 0, 7 do
		local a = i * math.pi / 4
		local y = groundY(x + math.cos(a) * r, z + math.sin(a) * r)
		if y and y < lo then
			lo = y
		end
	end
	return lo
end

---------------------------------------------------------------------------------------------------
-- part kit

local function part(parent: Instance, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = true
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function wedge(parent: Instance, props)
	local p = Instance.new("WedgePart")
	p.Anchored = true
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function cyl(parent: Instance, cf: CFrame, len: number, dia: number, props)
	-- a cylinder standing upright along cf's Y axis
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(len, dia, dia)
	props.CFrame = cf * CFrame.Angles(0, 0, math.pi / 2)
	return part(parent, props)
end

local function ball(parent: Instance, pos: Vector3, d: number, props)
	props.Shape = Enum.PartType.Ball
	props.Size = Vector3.new(d, d, d)
	props.CFrame = CFrame.new(pos)
	return part(parent, props)
end

local function light(p: BasePart, range: number, brightness: number, color: Color3?)
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color or C.lantern
	l.Shadows = false
	l.Parent = p
	return l
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- stone lantern (toro): base, post, fire box with light, curved cap, finial

function SB.stoneLantern(parent: Instance, x: number, z: number, h: number?, yaw: number?): Model
	local m = model(parent, "StoneLantern")
	local s = (h or 6) / 6
	local y = seatY(x, z, 1.4 * s) - 0.3
	local base = CFrame.new(x, y, z) * CFrame.Angles(0, yaw or RNG:NextNumber(0, math.pi), 0)
	local stone = { Material = Enum.Material.Slate, Color = C.stone }
	local function at(dy)
		return base * CFrame.new(0, dy * s, 0)
	end
	part(m, { Name = "Foot", Size = Vector3.new(2.6, 0.7, 2.6) * s, CFrame = at(0.35), Material = stone.Material, Color = C.slateDark })
	part(m, { Name = "FootCap", Size = Vector3.new(2.1, 0.35, 2.1) * s, CFrame = at(0.87), Material = stone.Material, Color = stone.Color })
	cyl(m, at(2.2), 2.4 * s, 0.9 * s, { Name = "Post", Material = stone.Material, Color = stone.Color })
	cyl(m, at(1.15), 0.3 * s, 1.25 * s, { Name = "PostRing", Material = stone.Material, Color = C.slateDark, CanCollide = false })
	part(m, { Name = "Saddle", Size = Vector3.new(2.0, 0.45, 2.0) * s, CFrame = at(3.6), Material = stone.Material, Color = stone.Color })
	-- fire box: four corner pillars and a glowing paper screen inside
	for _, c in { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
		part(m, {
			Name = "Pillar",
			Size = Vector3.new(0.35, 1.3, 0.35) * s,
			CFrame = at(4.45) * CFrame.new(c[1] * 0.72 * s, 0, c[2] * 0.72 * s),
			Material = stone.Material,
			Color = stone.Color,
		})
	end
	local glow = part(m, {
		Name = "Glow",
		Size = Vector3.new(1.15, 1.05, 1.15) * s,
		CFrame = at(4.45),
		Material = Enum.Material.Neon,
		Color = C.lantern,
		Transparency = 0.15,
		CanCollide = false,
		CastShadow = false,
	})
	light(glow, 16 * s, 1.4)
	-- cap: a low pyramid of two tiers with flared corners
	part(m, { Name = "CapBase", Size = Vector3.new(2.9, 0.3, 2.9) * s, CFrame = at(5.25), Material = stone.Material, Color = stone.Color })
	for r = 0, 3 do
		wedge(m, {
			Name = "Cap",
			Size = Vector3.new(2.9 * s, 0.7 * s, 1.45 * s),
			CFrame = at(5.75) * CFrame.Angles(0, r * math.pi / 2, 0) * CFrame.new(0, 0, -0.725 * s), -- high edge (+Z) to the middle
			Material = stone.Material,
			Color = stone.Color,
		})
		part(m, {
			Name = "Flare",
			Size = Vector3.new(0.35, 0.3, 0.35) * s,
			CFrame = at(5.5) * CFrame.Angles(0, r * math.pi / 2 + math.pi / 4, 0) * CFrame.new(0, 0, -1.95 * s) * CFrame.Angles(math.rad(-25), 0, 0),
			Material = stone.Material,
			Color = stone.Color,
			CanCollide = false,
		})
	end
	ball(m, at(6.35).Position, 0.55 * s, { Name = "Finial", Material = stone.Material, Color = stone.Color, CanCollide = false })
	-- moss on the cap's windward side
	part(m, {
		Name = "Moss",
		Size = Vector3.new(1.6, 0.12, 0.9) * s,
		CFrame = at(5.98) * CFrame.new(0.3 * s, 0, 0.35 * s) * CFrame.Angles(math.rad(-18), 0.4, 0),
		Material = Enum.Material.Grass,
		Color = C.moss,
		CanCollide = false,
	})
	return m
end

---------------------------------------------------------------------------------------------------
-- arched footbridge between two points over the stream

function SB.bridge(parent: Instance, a: Vector3, b: Vector3): Model
	local m = model(parent, "StreamBridge")
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local len = flat.Magnitude
	local dir = flat.Unit
	local yA = seatY(a.X, a.Z, 2.5)
	local yB = seatY(b.X, b.Z, 2.5)
	local deckY0 = math.max(yA, yB) + 0.4
	local rise = math.max(2.2, len * 0.11)
	local W = 6
	local frame = CFrame.lookAt(Vector3.new(a.X, 0, a.Z), Vector3.new(b.X, 0, b.Z))
	local function arc(t: number): CFrame
		-- point on the deck centre line, facing along the slope
		local y = deckY0 + rise * math.sin(math.pi * t)
		local dy = rise * math.pi * math.cos(math.pi * t) / len
		return CFrame.new(frame.Position + dir * (t * len) + Vector3.new(0, y, 0)) * frame.Rotation * CFrame.Angles(math.atan(dy), 0, 0)
	end
	-- stone abutments at both ends, sunk into the bank
	for i, end_ in { { 0, yA }, { 1, yB } } do
		local cf = arc(end_[1])
		local base = CFrame.new(cf.Position.X, end_[2] - 1.5, cf.Position.Z) * frame.Rotation
		part(m, { Name = "Abutment", Size = Vector3.new(W + 2.2, deckY0 - end_[2] + 2.2, 3.2), CFrame = base * CFrame.new(0, (deckY0 - end_[2] + 2.2) / 2 - 0.8, 0), Material = Enum.Material.Slate, Color = C.slate })
		part(m, { Name = "AbutmentCap", Size = Vector3.new(W + 2.6, 0.5, 3.6), CFrame = CFrame.new(cf.Position.X, deckY0 - 0.25, cf.Position.Z) * frame.Rotation, Material = Enum.Material.Slate, Color = C.stone })
		for _, sx in { -1, 1 } do
			-- newel posts with lantern caps
			local p = CFrame.new(cf.Position.X, deckY0, cf.Position.Z) * frame.Rotation * CFrame.new(sx * (W / 2 + 0.4), 0, (i == 1 and 1 or -1) * 0.8)
			part(m, { Name = "Newel", Size = Vector3.new(0.9, 4.2, 0.9), CFrame = p * CFrame.new(0, 2.1, 0), Material = Enum.Material.Wood, Color = C.peony })
			part(m, { Name = "NewelCap", Size = Vector3.new(1.3, 0.35, 1.3), CFrame = p * CFrame.new(0, 4.35, 0), Material = Enum.Material.Wood, Color = C.woodDark, CanCollide = false })
			local g = part(m, { Name = "NewelGlow", Size = Vector3.new(0.8, 0.8, 0.8), CFrame = p * CFrame.new(0, 4.95, 0), Material = Enum.Material.Neon, Color = C.lantern, CanCollide = false, CastShadow = false })
			light(g, 14, 1.2)
			ball(m, (p * CFrame.new(0, 5.6, 0)).Position, 0.5, { Name = "NewelFinial", Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
		end
	end
	-- planks along the arc, with a little variation
	local n = math.max(10, math.floor(len / 1.5))
	for i = 0, n - 1 do
		local t = (i + 0.5) / n
		local cf = arc(t)
		local shade = RNG:NextNumber(-0.06, 0.06)
		part(m, {
			Name = "Plank",
			Size = Vector3.new(W + RNG:NextNumber(-0.15, 0.15), 0.4, len / n * 1.04),
			CFrame = cf * CFrame.new(RNG:NextNumber(-0.08, 0.08), 0, 0),
			Material = Enum.Material.WoodPlanks,
			Color = C.wood:Lerp(if shade > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(shade)),
		})
		-- two stringers under the planks, and rails on the sides
		for _, sx in { -1, 1 } do
			part(m, { Name = "Stringer", Size = Vector3.new(0.6, 0.9, len / n * 1.06), CFrame = cf * CFrame.new(sx * (W / 2 - 0.7), -0.65, 0), Material = Enum.Material.Wood, Color = C.woodDark, CanCollide = false })
			part(m, { Name = "Rail", Size = Vector3.new(0.4, 0.35, len / n * 1.06), CFrame = cf * CFrame.new(sx * (W / 2 + 0.2), 3.1, 0), Material = Enum.Material.Wood, Color = C.peony })
			part(m, { Name = "RailLow", Size = Vector3.new(0.25, 0.25, len / n * 1.06), CFrame = cf * CFrame.new(sx * (W / 2 + 0.2), 1.6, 0), Material = Enum.Material.Wood, Color = C.peony, CanCollide = false })
			if i % 3 == 1 then
				part(m, { Name = "Baluster", Size = Vector3.new(0.45, 3.1, 0.45), CFrame = cf * CFrame.new(sx * (W / 2 + 0.2), 1.55, 0), Material = Enum.Material.Wood, Color = C.peony })
			end
		end
	end
	-- an invisible rail wall so nobody slips through between balusters
	for _, sx in { -1, 1 } do
		for i = 0, 3 do
			local cf = arc((i + 0.5) / 4)
			part(m, { Name = "RailBlock", Size = Vector3.new(0.4, 3.0, len / 4 * 1.05), CFrame = cf * CFrame.new(sx * (W / 2 + 0.2), 1.6, 0), Transparency = 1, CanCollide = true, CastShadow = false })
		end
	end
	return m
end

---------------------------------------------------------------------------------------------------
-- moon shrine: stepped stone platform, peony columns, two-tier jade roof, moon orb on an offering stone

function SB.shrine(parent: Instance, x: number, z: number, faceTo: Vector3): Model
	local m = model(parent, "MoonShrine")
	local y = seatY(x, z, 9) - 0.4
	local base = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(faceTo.X, y, faceTo.Z))
	local function at(dx, dy, dz)
		return base * CFrame.new(dx, dy, dz)
	end
	-- platform in three tiers (front steps are the tier edges)
	local tiers = { { 18, 0.9 }, { 16.2, 0.9 }, { 14.4, 0.9 } }
	local top = 0
	for i, t in tiers do
		part(m, { Name = "Tier" .. i, Size = Vector3.new(t[1], t[2] + (i == 1 and 1.2 or 0), t[1]), CFrame = at(0, top + (t[2] - (i == 1 and 1.2 or 0)) / 2, 0), Material = Enum.Material.Slate, Color = if i == 3 then C.stone else C.slate })
		-- trim band on each tier
		part(m, { Name = "TierTrim", Size = Vector3.new(t[1] + 0.2, 0.18, t[1] + 0.2), CFrame = at(0, top + t[2] - 0.09, 0), Material = Enum.Material.Slate, Color = C.slateDark, CanCollide = false })
		top += t[2]
	end
	-- columns with stone footings and gold collars
	local H = 9
	for _, c in { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
		local px, pz = c[1] * 5.4, c[2] * 5.4
		part(m, { Name = "Footing", Size = Vector3.new(1.8, 0.7, 1.8), CFrame = at(px, top + 0.35, pz), Material = Enum.Material.Slate, Color = C.slateDark })
		cyl(m, at(px, top + 0.7 + H / 2, pz), H, 1.1, { Name = "Column", Material = Enum.Material.Wood, Color = C.peony })
		cyl(m, at(px, top + 1.2, pz), 0.3, 1.35, { Name = "Collar", Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
		cyl(m, at(px, top + H - 0.2, pz), 0.3, 1.35, { Name = "Collar", Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
	end
	local beamY = top + 0.7 + H
	for _, s in { -1, 1 } do
		part(m, { Name = "Beam", Size = Vector3.new(13.4, 0.9, 0.9), CFrame = at(0, beamY + 0.45, s * 5.4), Material = Enum.Material.Wood, Color = C.woodDark })
		part(m, { Name = "Beam", Size = Vector3.new(0.9, 0.9, 13.4), CFrame = at(s * 5.4, beamY + 0.45, 0), Material = Enum.Material.Wood, Color = C.woodDark })
		-- lintel with gold inlay on the front and back
		part(m, { Name = "Lintel", Size = Vector3.new(11.6, 0.55, 0.3), CFrame = at(0, beamY - 0.6, s * 5.55), Material = Enum.Material.Wood, Color = C.peony, CanCollide = false })
		part(m, { Name = "Inlay", Size = Vector3.new(8, 0.12, 0.1), CFrame = at(0, beamY - 0.6, s * 5.73), Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
	end
	-- two-tier roof: slopes are wedges round a square, corners lifted with small upturned tips
	local function roof(y0: number, half: number, rise: number, color: Color3)
		for r = 0, 3 do
			local rot = at(0, y0, 0) * CFrame.Angles(0, r * math.pi / 2, 0)
			wedge(m, { Name = "Roof", Size = Vector3.new(half * 2, rise, half), CFrame = rot * CFrame.new(0, rise / 2, -half / 2), Material = Enum.Material.Slate, Color = color })
			part(m, { Name = "Eave", Size = Vector3.new(half * 2 + 0.6, 0.3, 0.5), CFrame = rot * CFrame.new(0, 0.05, -half - 0.05), Material = Enum.Material.Wood, Color = C.woodDark, CanCollide = false })
			local tip = rot * CFrame.Angles(0, math.pi / 4, 0) * CFrame.new(0, 0.35, -half * math.sqrt(2) - 0.3) * CFrame.Angles(math.rad(-35), 0, 0)
			wedge(m, { Name = "Tip", Size = Vector3.new(0.5, 0.9, 1.4), CFrame = tip, Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
		end
	end
	roof(beamY + 0.9, 8.2, 3.2, C.jade)
	part(m, { Name = "Drum", Size = Vector3.new(6, 1.6, 6), CFrame = at(0, beamY + 4.6, 0), Material = Enum.Material.Wood, Color = C.peony })
	roof(beamY + 5.4, 4.4, 2.6, C.jadeDark)
	cyl(m, at(0, beamY + 8.4, 0), 0.8, 0.9, { Name = "FinialBase", Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
	ball(m, at(0, beamY + 9.2, 0).Position, 1.0, { Name = "FinialMoon", Material = Enum.Material.Metal, Color = C.gold, CanCollide = false })
	-- offering stone and the moon orb inside
	part(m, { Name = "Altar", Size = Vector3.new(3.4, 2.2, 2.4), CFrame = at(0, top + 1.1, 1.6), Material = Enum.Material.Slate, Color = C.stone })
	part(m, { Name = "AltarTop", Size = Vector3.new(3.8, 0.3, 2.8), CFrame = at(0, top + 2.35, 1.6), Material = Enum.Material.Slate, Color = C.slateDark })
	local orb = ball(m, at(0, top + 3.3, 1.6).Position, 1.6, { Name = "MoonOrb", Material = Enum.Material.Neon, Color = C.moon, CanCollide = false, CastShadow = false })
	orb:SetAttribute("Floats", true) -- the shrine's moon hangs in the air on purpose
	light(orb, 22, 1.6, C.moon)
	-- hanging lantern under the roof
	part(m, { Name = "Cord", Size = Vector3.new(0.1, 2.4, 0.1), CFrame = at(0, beamY - 0.3, -1.8), Material = Enum.Material.Fabric, Color = C.woodDark, CanCollide = false })
	local lamp = part(m, { Name = "Lamp", Size = Vector3.new(1.2, 1.6, 1.2), CFrame = at(0, beamY - 2.2, -1.8), Material = Enum.Material.Neon, Color = C.lantern, Transparency = 0.1, CanCollide = false, CastShadow = false })
	light(lamp, 18, 1.2)
	-- the shrine's two stone lanterns flank the front steps
	local front = base * CFrame.new(0, 0, -11.5)
	for _, s in { -1, 1 } do
		local p = front * CFrame.new(s * 6.5, 0, 0)
		SB.stoneLantern(m, p.Position.X, p.Position.Z, 6.5, 0)
	end
	return m
end

---------------------------------------------------------------------------------------------------
-- arrival circle: a round stone pad with a glowing moon ring and standing stones round it

function SB.arrival(parent: Instance, x: number, z: number): Model
	local m = model(parent, "ArrivalCircle")
	local y = seatY(x, z, 10) - 0.2
	local c = CFrame.new(x, y, z)
	cyl(m, c * CFrame.new(0, 0.3, 0), 1.6, 20, { Name = "Pad", Material = Enum.Material.Slate, Color = C.stone })
	cyl(m, c * CFrame.new(0, 0.2, 0), 1.6, 21.2, { Name = "PadRim", Material = Enum.Material.Slate, Color = C.slateDark })
	-- neon ring segments (a ring can't be one part) and 8 rune notches
	local R = 7
	for i = 0, 23 do
		local a = i * math.pi * 2 / 24
		part(m, {
			Name = "MoonRing",
			Size = Vector3.new(0.35, 0.06, R * 2 * math.pi / 24 * 1.02),
			CFrame = c * CFrame.Angles(0, a, 0) * CFrame.new(R, 1.12, 0),
			Material = Enum.Material.Neon,
			Color = C.moon,
			CanCollide = false,
			CastShadow = false,
		})
	end
	for i = 0, 7 do
		local a = i * math.pi / 4 + math.pi / 8
		part(m, { Name = "Rune", Size = Vector3.new(0.9, 0.06, 0.25), CFrame = c * CFrame.Angles(0, a, 0) * CFrame.new(R - 1.6, 1.12, 0) * CFrame.Angles(0, math.rad(30), 0), Material = Enum.Material.Neon, Color = C.gold, CanCollide = false, CastShadow = false })
	end
	local core = part(m, { Name = "Core", Size = Vector3.new(0.2, 0.05, 0.2), CFrame = c * CFrame.new(0, 1.1, 0), Transparency = 1, CanCollide = false })
	light(core, 26, 1.0, C.moon)
	-- standing stones: tapered, leaning a little, moss on top
	for i = 0, 5 do
		local a = i * math.pi / 3 + 0.25
		local sx, sz = x + math.cos(a) * 13.5, z + math.sin(a) * 13.5
		local h = RNG:NextNumber(6, 9.5)
		local sy = seatY(sx, sz, 1.4) - 1.2
		local cf = CFrame.new(sx, sy, sz) * CFrame.Angles(0, -a, 0) * CFrame.Angles(RNG:NextNumber(-0.06, 0.06), 0, RNG:NextNumber(-0.08, 0.08))
		part(m, { Name = "Monolith", Size = Vector3.new(2.6, h, 1.8), CFrame = cf * CFrame.new(0, h / 2, 0), Material = Enum.Material.Rock, Color = C.slate })
		part(m, { Name = "MonolithTop", Size = Vector3.new(2.0, 1.0, 1.4), CFrame = cf * CFrame.new(0, h + 0.5, 0) * CFrame.Angles(0, 0, 0.12), Material = Enum.Material.Rock, Color = C.slate })
		part(m, { Name = "Moss", Size = Vector3.new(2.1, 0.2, 1.5), CFrame = cf * CFrame.new(0, h + 1.05, 0) * CFrame.Angles(0, 0, 0.12), Material = Enum.Material.Grass, Color = C.moss, CanCollide = false })
		part(m, { Name = "Glyph", Size = Vector3.new(0.6, 1.6, 0.06), CFrame = cf * CFrame.new(0, h * 0.6, -0.93), Material = Enum.Material.Neon, Color = C.moon, CanCollide = false, CastShadow = false })
	end
	-- a waypost at the pad's edge facing the path
	local wp = CFrame.new(x + 10.5, seatY(x + 10.5, z - 3, 0.6) - 1, z - 3)
	part(m, { Name = "WayPost", Size = Vector3.new(0.6, 6.5, 0.6), CFrame = wp * CFrame.new(0, 3.25, 0), Material = Enum.Material.Wood, Color = C.woodDark })
	part(m, { Name = "WaySign", Size = Vector3.new(0.2, 1.1, 3.6), CFrame = wp * CFrame.new(0.4, 5.3, 1.2) * CFrame.Angles(0, 0, 0.04), Material = Enum.Material.Wood, Color = C.wood, CanCollide = false })
	part(m, { Name = "WaySign", Size = Vector3.new(0.2, 1.0, 3.0), CFrame = wp * CFrame.new(0.4, 4.0, -1.0) * CFrame.Angles(0, 0, -0.05), Material = Enum.Material.Wood, Color = C.wood, CanCollide = false })
	return m
end

---------------------------------------------------------------------------------------------------
-- kept models: trees (with their bark cells) and Outcrop rocks (with their RockShell cells)

local function island()
	return workspace:FindFirstChild("MoonveilSanctuary")
end

-- clone a kept tree onto the slice: base of the bark sits in the ground, randomly turned
function SB.tree(parent: Instance, id: string, x: number, z: number, yaw: number): Model?
	local isl = island()
	if not isl then
		return nil
	end
	local parts, cells = {}, {}
	for _, c in isl:GetChildren() do
		if c:IsA("BasePart") and c.Name:sub(1, #id + 1) == id .. "_" then
			table.insert(parts, c)
		end
	end
	local bark = isl:FindFirstChild(id .. "_Bark0")
	local tb = isl:FindFirstChild("Safety") and isl.Safety:FindFirstChild("TreePilot") and isl.Safety.TreePilot:FindFirstChild("TreeBark")
	if tb then
		for _, c in tb:GetDescendants() do
			if c:IsA("BasePart") and (c.Name:sub(1, #id + 1) == id .. "_" or (c.Parent and c.Parent.Name:sub(1, #id + 1) == id .. "_")) then
				table.insert(cells, c)
			end
		end
	end
	if not bark or #parts == 0 then
		return nil
	end
	-- the trunk's foot: the bark mesh's lowest vertices (the bounding box centre is off the trunk on leaning trees)
	local old = Vector3.new(bark.Position.X, bark.Position.Y - bark.Size.Y / 2, bark.Position.Z)
	local trunkR = 2
	local tris = FitCheck and FitCheck.tris(bark)
	if tris then
		local lo = math.huge
		for _, v in tris do
			lo = math.min(lo, v.Y)
		end
		local sum, n, far = Vector3.zero, 0, 0
		for _, v in tris do
			if v.Y < lo + 1.5 then
				sum += v
				n += 1
			end
		end
		old = Vector3.new(sum.X / n, lo, sum.Z / n)
		for _, v in tris do
			if v.Y < lo + 1.5 then
				far = math.max(far, Vector3.new(v.X - old.X, 0, v.Z - old.Z).Magnitude)
			end
		end
		trunkR = math.max(1, far)
	end
	local y = seatY(x, z, trunkR) - 1.2
	local move = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.new(-old)
	local m = model(parent, "Tree_" .. id)
	for _, p in parts do
		local q = p:Clone()
		q.CFrame = move * p.CFrame
		q.Parent = m
	end
	if #cells > 0 then
		local f = Instance.new("Folder")
		f.Name = "BarkCells"
		f.Parent = m
		for _, p in cells do
			local q = p:Clone()
			q.CFrame = move * p.CFrame
			q.Parent = f
		end
	end
	m:SetAttribute("Kept", id)
	return m
end

-- clone a kept Outcrop rock with its fitted shell, sunk a fraction of its height into the ground
function SB.rock(parent: Instance, rock: BasePart, x: number, z: number, yaw: number, sink: number): Model
	local m = model(parent, "Rock_" .. rock.Name)
	local bottom = rock.Position.Y - rock.Size.Y / 2
	local old = Vector3.new(rock.Position.X, bottom, rock.Position.Z)
	local y = seatY(x, z, math.min(rock.Size.X, rock.Size.Z) * 0.35) - rock.Size.Y * sink
	local move = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, 0) * CFrame.new(-old)
	local q = rock:Clone()
	for _, c in q:GetChildren() do
		c:Destroy() -- drop the FitShell pointer to the live island's cells
	end
	q.CFrame = move * rock.CFrame
	q.Parent = m
	local shell = island().Safety.RockShell:FindFirstChild(rock.Name)
	if shell then
		local f = shell:Clone()
		f.Name = "Shell"
		for _, c in f:GetChildren() do
			if c:IsA("BasePart") then
				c.CFrame = move * c.CFrame
			end
		end
		f.Parent = m
		for _, c in f:GetChildren() do
			if c:IsA("BasePart") then
				c.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
			end
		end
	end
	m:SetAttribute("Kept", rock.Name)
	return m
end

---------------------------------------------------------------------------------------------------

function SB.build(spec)
	local o = spec.origin
	local old = workspace:FindFirstChild("MoonveilSlice")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Model")
	root.Name = "MoonveilSlice"
	root:SetAttribute("Origin", o)
	root.Parent = workspace
	local function w(p)
		return o.X + p[1], o.Z + p[2]
	end
	local ax, az = w(spec.arrival)
	SB.arrival(root, ax, az)
	local sx, sz = w(spec.shrine)
	SB.shrine(root, sx, sz, Vector3.new(o.X + 40, 0, o.Z - 20))
	local b1x, b1z = w(spec.bridge.from)
	local b2x, b2z = w(spec.bridge.to)
	SB.bridge(root, Vector3.new(b1x, 0, b1z), Vector3.new(b2x, 0, b2z))
	-- lanterns along the main path, alternating sides, skipping the bridge
	local pts = spec.paths[1].points
	local lanterns = model(root, "PathLanterns")
	local side = 1
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local d = Vector3.new(b[1] - a[1], 0, b[2] - a[2])
		local steps = math.floor(d.Magnitude / 22)
		for s = 1, steps do
			local t = s / (steps + 1)
			local px, pz = a[1] + d.X * t, a[2] + d.Z * t
			local nrm = Vector3.new(-d.Z, 0, d.X).Unit * side * 5.8
			local lx, lz = px + nrm.X, pz + nrm.Z
			if math.abs(lx) + math.abs(lz) > 18 then -- not at the bridge
				SB.stoneLantern(lanterns, o.X + lx, o.Z + lz, 5)
			end
			side = -side
		end
	end
	-- kept trees: a mix of the five families, skipping the wide leaning ones
	local ids = { "T1_02", "T2_03", "T3_05", "T4_04", "T5_02", "T1_06", "T2_09", "T3_12", "T4_10", "T5_04", "T3_17", "T2_12", "T1_08", "T4_16" }
	local trees = model(root, "Trees")
	for i, p in spec.trees do
		local tx, tz = w(p)
		SB.tree(trees, ids[(i - 1) % #ids + 1], tx, tz, RNG:NextNumber(0, math.pi * 2))
	end
	-- kept rocks with shells: mid-sized ones round the mesa foot, the pond and the rim
	local rocks = model(root, "Rocks")
	local pool = {}
	for _, f in island().Safety.RockShell:GetChildren() do
		local r = island():FindFirstChild(f.Name)
		if r and r:IsA("BasePart") and r.Size.Y > 4 and r.Size.Y < 14 and r.Size.X < 26 and r.Size.Z < 26 then
			table.insert(pool, r)
		end
	end
	table.sort(pool, function(a, b)
		return a.Name < b.Name
	end)
	for i, p in spec.rocks or {} do
		local r = pool[(i * 7) % #pool + 1]
		local rx, rz = w(p)
		SB.rock(rocks, r, rx, rz, RNG:NextNumber(0, math.pi * 2), p[3] or 0.3)
	end
	return root
end

return SB
