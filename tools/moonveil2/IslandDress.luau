-- IslandDress: dresses an IslandGen island from its spec (task 019, scaled Moonveil).
--
-- Scatter: Poisson-disk placement with footprints. Every piece keeps clear of paths, water, terrace risers and
-- steep ground, and of every other piece's footprint (circle per piece), so nothing is placed into anything; the
-- whole result then goes through FitCheck.
-- Structures come from SliceBuild's kit; kept trees, rocks, flower groups and grass tufts are cloned from the live
-- Moonveil art. Trees stand in terrain root mounds (IslandGen.mound) so they grow out of the ground.
--
--   local Dress = require(folder.IslandDress)       -- the folder also holds SliceBuild, IslandGen, FitCheck
--   local root, report = Dress.build(spec, info)   -- info from IslandGen.build

local Dress = {}

local SB = require(script.Parent:WaitForChild("SliceBuild"))
local IslandGen = require(script.Parent:WaitForChild("IslandGen"))
local Fx = require(script.Parent:WaitForChild("IslandFx"))

local RNG = Random.new(2412)

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
terrainOnly.IgnoreWater = true

local function groundY(x: number, z: number): number?
	local hit = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), terrainOnly)
	return hit and hit.Position.Y
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

---------------------------------------------------------------------------------------------------
-- footprints and the Scatter tool

local Foot = {}
Foot.__index = Foot

function Dress.footprints()
	return setmetatable({ list = {} }, Foot)
end

function Foot:add(x: number, z: number, r: number, kind: string)
	table.insert(self.list, { x, z, r, kind })
end

function Foot:clear(x: number, z: number, r: number, ignore: { [string]: boolean }?): boolean
	for _, f in self.list do
		if not (ignore and ignore[f[4]]) then
			local dx, dz = x - f[1], z - f[2]
			if dx * dx + dz * dz < (r + f[3]) ^ 2 then
				return false
			end
		end
	end
	return true
end

-- is (x, z) good ground for something of radius r? (not path, water, riser; gentle enough; inside the rim)
local BLOCKED = { path = true, pathEdge = true, dirt = true, bed = true, bank = true, riser = true }
function Dress.goodGround(info, x: number, z: number, r: number, maxSlope: number, maxRim: number): boolean
	local h, _, tag, water, rim = info.sample(x, z)
	if not h or water or BLOCKED[tag] or rim > maxRim then
		return false
	end
	for i = 0, 5 do
		local a = i * math.pi / 3
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		local h2, _, tag2, water2 = info.sample(px, pz)
		if not h2 or water2 or BLOCKED[tag2] or math.abs(h2 - h) / r > maxSlope then
			return false
		end
	end
	return true
end

-- Poisson-disk scatter in a circle: returns up to maxN points at least minD apart, each passing accept(x, z)
function Dress.scatter(cx: number, cz: number, radius: number, minD: number, maxN: number, accept: (number, number) -> boolean)
	local pts = {}
	for _ = 1, maxN * 40 do
		if #pts >= maxN then
			break
		end
		local a = RNG:NextNumber(0, math.pi * 2)
		local d = radius * math.sqrt(RNG:NextNumber())
		local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
		local ok = true
		for _, p in pts do
			if (p[1] - x) ^ 2 + (p[2] - z) ^ 2 < minD * minD then
				ok = false
				break
			end
		end
		if ok and accept(x, z) then
			table.insert(pts, { x, z })
		end
	end
	return pts
end

---------------------------------------------------------------------------------------------------
-- kept art from the live island

local function liveIsland()
	return workspace:FindFirstChild("MoonveilSanctuary")
end

local function keptTrees(): { string }
	local skip = { T4_02 = true, T4_03 = true, T4_07 = true, T4_09 = true, T4_13 = true, T4_21 = true, T1_03 = true }
	local ids = {}
	for _, c in liveIsland():GetChildren() do
		local id = c.Name:match("^(T%d_%d+)_Bark0$")
		if id and not skip[id] then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	return ids
end

local function floraGroups(): { { BasePart } }
	local groups, order = {}, {}
	for _, c in liveIsland():GetChildren() do
		local n = c:IsA("BasePart") and c.Name:match("^Flora(%d+)_")
		if n then
			if not groups[n] then
				groups[n] = {}
				table.insert(order, n)
			end
			table.insert(groups[n], c)
		end
	end
	table.sort(order)
	local out = {}
	for _, n in order do
		table.insert(out, groups[n])
	end
	return out
end

-- clone a group of parts so its lowest point sits `sink` below the ground at (x, z), turned by yaw
local function placeGroup(parent: Instance, parts: { BasePart }, x: number, z: number, yaw: number, sink: number, name: string): Model?
	local gy = groundY(x, z)
	if not gy then
		return nil
	end
	local lo, cx, cz, n = math.huge, 0, 0, 0
	for _, p in parts do
		lo = math.min(lo, p.Position.Y - p.Size.Y / 2)
		cx += p.Position.X
		cz += p.Position.Z
		n += 1
	end
	local old = Vector3.new(cx / n, lo, cz / n)
	local move = CFrame.new(x, gy - sink, z) * CFrame.Angles(0, yaw, 0) * CFrame.new(-old)
	local m = model(parent, name)
	for _, p in parts do
		local q = p:Clone()
		q.CFrame = move * p.CFrame
		q.CanCollide = false
		q.CanTouch = false
		q.Parent = m
	end
	return m
end

---------------------------------------------------------------------------------------------------

-- spring blossom: the kept trees' crowns are split by colour (Jade, Teal, Sea, Night, Aqua glow, Bud), so a
-- blossom tree is the same model with its crown recoloured, light pink on top to plum in the shadows
local BLOSSOM = {
	Jade = Color3.fromRGB(214, 120, 158),
	Teal = Color3.fromRGB(240, 160, 192),
	Sea = Color3.fromRGB(255, 200, 220),
	Night = Color3.fromRGB(122, 70, 112),
	Aqua = Color3.fromRGB(255, 186, 214),
	Bud = Color3.fromRGB(255, 236, 244),
}
local function blossomize(m: Model)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local key = d.Name:match("_(%a+)%d*$")
			if key and BLOSSOM[key] then
				d.Color = BLOSSOM[key]
			end
		end
	end
	m:SetAttribute("Blossom", true)
end

local function segCross(a, b, c, d)
	-- intersection of segments ab and cd (2D), or nil
	local r = { b[1] - a[1], b[2] - a[2] }
	local s = { d[1] - c[1], d[2] - c[2] }
	local den = r[1] * s[2] - r[2] * s[1]
	if math.abs(den) < 1e-9 then
		return nil
	end
	local t = ((c[1] - a[1]) * s[2] - (c[2] - a[2]) * s[1]) / den
	local u = ((c[1] - a[1]) * r[2] - (c[2] - a[2]) * r[1]) / den
	if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
		return { a[1] + r[1] * t, a[2] + r[2] * t }, r
	end
	return nil
end

function Dress.build(spec, info)
	local o, k = spec.origin, spec.scale or 1
	local function W(p)
		return o.X + p[1] * k, o.Z + p[2] * k
	end
	local old = workspace:FindFirstChild("MoonveilNew")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Model")
	root.Name = "MoonveilNew"
	root:SetAttribute("Origin", o)
	root:SetAttribute("Scale", k)
	root.Parent = workspace
	local feet = Dress.footprints()
	local report = {}

	-- landmarks
	local ax, az = W(spec.arrival)
	SB.arrival(root, ax, az)
	feet:add(ax, az, 17, "structure")
	local sx, sz = W(spec.shrine)
	local fx, fz = W(spec.shrineFace)
	SB.shrine(root, sx, sz, Vector3.new(fx, 0, fz))
	feet:add(sx, sz, 16, "structure")

	-- bridges where a stone path crosses a stream
	local bridges = model(root, "Bridges")
	for _, p in spec.paths do
		if (p.kind or "stone") == "stone" then
			for i = 1, #p.points - 1 do
				for _, st in spec.streams or {} do
					for j = 1, #st.points - 1 do
						local hit, dir = segCross(p.points[i], p.points[i + 1], st.points[j], st.points[j + 1])
						if hit then
							local cx, cz = W(hit)
							local u = Vector3.new(dir[1], 0, dir[2]).Unit
							local half = st.width * 0.5 + 8
							SB.bridge(bridges, Vector3.new(cx, 0, cz) - u * half, Vector3.new(cx, 0, cz) + u * half)
							feet:add(cx, cz, half + 2, "structure")
						end
					end
				end
			end
		end
	end
	report.bridges = #bridges:GetChildren()

	-- stone lanterns along every stone path, alternating sides, every ~28 studs
	local lanterns = model(root, "PathLanterns")
	for _, p in spec.paths do
		if (p.kind or "stone") == "stone" then
			local side = 1
			for i = 1, #p.points - 1 do
				local ax2, az2 = W(p.points[i])
				local bx, bz = W(p.points[i + 1])
				local d = Vector3.new(bx - ax2, 0, bz - az2)
				local steps = math.floor(d.Magnitude / 28)
				for s = 1, steps do
					local t = s / (steps + 1)
					local n = Vector3.new(-d.Z, 0, d.X).Unit * side * (p.width * 0.5 + 2.2)
					local lx, lz = ax2 + d.X * t + n.X, az2 + d.Z * t + n.Z
					if feet:clear(lx, lz, 2, { lantern = true }) and info.sample(lx, lz) then
						local _, _, tag, water = info.sample(lx, lz)
						if not water and tag ~= "bed" then
							SB.stoneLantern(lanterns, lx, lz, 5)
							feet:add(lx, lz, 1.8, "lantern")
						end
					end
					side = -side
				end
			end
		end
	end
	report.lanterns = #lanterns:GetChildren()

	-- groves of kept trees, each in a root mound
	local ids = keptTrees()
	local trees = model(root, "Trees")
	local ti = 0
	-- canopies: each placed tree's real crown (its bounding box seen from above, as a circle); a new tree whose
	-- crown would cut into another's is taken away again, so crowns may touch but never pass through each other
	local crowns = {}
	local function crownOf(m: Model)
		local cf, size = m:GetBoundingBox()
		return { cf.Position.X, cf.Position.Z, math.max(size.X, size.Z) * 0.5 * 0.92 }
	end
	report.treesRejected = 0
	for _, g in spec.groves or {} do
		local gx, gz = W(g)
		local pts = Dress.scatter(gx, gz, g[3] * k, g[4], g[5] * 2, function(x, z)
			return feet:clear(x, z, 12) and Dress.goodGround(info, x, z, 6, 0.45, 0.9)
		end)
		local placed = 0
		for _, p in pts do
			if placed >= g[5] then
				break
			end
			ti += 1
			local gy = groundY(p[1], p[2])
			if gy then
				local m = SB.tree(trees, ids[(ti * 7) % #ids + 1], p[1], p[2], RNG:NextNumber(0, math.pi * 2))
				if m then
					local c = crownOf(m)
					local clash = false
					for _, o2 in crowns do
						if (c[1] - o2[1]) ^ 2 + (c[2] - o2[2]) ^ 2 < (c[3] + o2[3]) ^ 2 then
							clash = true
							break
						end
					end
					if clash then
						m:Destroy()
						report.treesRejected += 1
					else
						if g.blossom then
							blossomize(m)
						end
						table.insert(crowns, c)
						IslandGen.mound(Vector3.new(p[1], gy - 0.4, p[2]), 7, 2.2)
						feet:add(p[1], p[2], 12, "tree")
						placed += 1
					end
				end
			end
		end
	end
	report.trees = #trees:GetChildren()

	-- kept rocks with their fitted shells, in bands (mesa foot, hill skirt, rim)
	local rocks = model(root, "Rocks")
	local pool = {}
	for _, f in liveIsland().Safety.RockShell:GetChildren() do
		local r = liveIsland():FindFirstChild(f.Name)
		if r and r:IsA("BasePart") and r.Size.Y > 4 and r.Size.Y < 16 and r.Size.X < 28 and r.Size.Z < 28 then
			table.insert(pool, r)
		end
	end
	table.sort(pool, function(a, b)
		return a.Name < b.Name
	end)
	local ri = 0
	for _, band in spec.rockBands or {} do
		local bx, bz = W(band)
		local br = band[3] * k
		for _ = 1, 10 do
			local a = RNG:NextNumber(0, math.pi * 2)
			local d = br * RNG:NextNumber(0.86, 1.04)
			local x, z = bx + math.cos(a) * d, bz + math.sin(a) * d
			ri += 1
			local rock = pool[(ri * 11) % #pool + 1]
			local rr = math.max(rock.Size.X, rock.Size.Z) * 0.5
			if feet:clear(x, z, rr) and Dress.goodGround(info, x, z, math.max(2, rr * 0.6), 0.9, 0.97) then
				SB.rock(rocks, rock, x, z, RNG:NextNumber(0, math.pi * 2), 0.3)
				feet:add(x, z, rr, "rock")
			end
		end
	end
	report.rocks = #rocks:GetChildren()

	-- meadows: kept flower groups and grass tufts (no collision; they may brush each other, not the solids)
	local flora = floraGroups()
	local grass = {}
	for _, c in liveIsland():GetChildren() do
		if c.Name == "MeadowGrass" and c:IsA("BasePart") and #grass < 24 then
			table.insert(grass, c)
		end
	end
	local plants = model(root, "Plants")
	local fi = 0
	for _, mdw in spec.meadows or {} do
		local mx, mz = W(mdw)
		local pts = Dress.scatter(mx, mz, mdw[3] * k, 7, 40, function(x, z)
			return feet:clear(x, z, 2.5, { plant = true }) and Dress.goodGround(info, x, z, 2, 0.8, 0.95)
		end)
		for i, p in pts do
			fi += 1
			if i % 3 == 0 and #grass > 0 then
				placeGroup(plants, { grass[fi % #grass + 1] }, p[1], p[2], RNG:NextNumber(0, math.pi * 2), 0.3, "Tuft")
			else
				placeGroup(plants, flora[(fi * 5) % #flora + 1], p[1], p[2], RNG:NextNumber(0, math.pi * 2), 0.25, "Flowers")
			end
			feet:add(p[1], p[2], 1.5, "plant")
		end
	end
	report.plants = #plants:GetChildren()

	-- habitat marker for the Petalwolf pack (for the Habitat/Wildlife switch in phase 5)
	local hx, hz = W(spec.wolfMeadow)
	local den = Instance.new("Part")
	den.Name = "Habitat_Petalwolf"
	den.Anchored, den.CanCollide, den.CanQuery, den.CanTouch = true, false, false, false
	den.Transparency = 1
	den.Size = Vector3.new(2, 2, 2)
	den.Position = Vector3.new(hx, (groundY(hx, hz) or o.Y) + 3, hz)
	den:SetAttribute("Radius", spec.wolfMeadow[3] * k)
	den.Parent = root
	-- the living layer: waterfall, stepping stones, fireflies, petals, mist
	report.fx = Fx.build(root, spec, info)
	return root, report
end

return Dress
