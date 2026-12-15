-- SkinMesh: exact invisible collision for the parts of an island ground mesh whose collision is missing.
--
-- Why: Highland00_280's PreciseConvexDecomposition drops a large area of its north side (the lagoon's north
-- shore and the hills behind it, rel x -160..190, z -340..-230). Players there fell through or sank onto the
-- old Bed strips 5-23 studs under the grass. Default fidelity floats ~3 studs over it and Hull is useless, so
-- the art is skinned instead: each triangle whose own collision is missing becomes two WedgeParts lying flush
-- with the drawn surface, THICK studs deep, extruded into the ground (along the inward normal).
--
-- A triangle is skinned when any of 7 sample points (centroid, and 92% of the way to each corner and to each
-- edge's midpoint) finds no
-- ground collision from FLOAT studs above it to TOL studs below it, along its normal. Triangles buried under
-- another ground layer, or under anything less than 3 studs above, and the deep lagoon bed are skipped. Ground collision = the island's collidable Highland,
-- Ledge, Outcrop and Belvedere meshes, Terrain and Safety (Bed strips count, so a Bed far below still means
-- "missing"). Re-running rebuilds Safety.<Folder> for that mesh only; nothing else is touched.
--
-- Usage (Studio, Edit mode): installed as ServerStorage.NimbaraDev.SkinMesh;
--   require(SkinMesh)("Highland00_280", true)   -- dry run: counts only
--   require(SkinMesh)("Highland00_280", false)  -- build Safety.Skin_Highland00_280
local THICK = 2
local TOL = 1.5
local FLOAT = 2.5

local ORIGIN_Y = 184.954 -- Moonveil's island origin height (MAP-PATCHES.md coordinates)
local HIDE = 25 -- a triangle with upward-facing ground 1..HIDE studs above it is buried: no skin needed

local AssetService = game:GetService("AssetService")
local MeshProbe = require(script.Parent.WorldInspector.MeshProbe)

return function(MESH: string, DRY: boolean): string
	local island = workspace.MoonveilSanctuary
	local safety = island.Safety
	local mesh = island[MESH] :: MeshPart
	local folderName = "Skin_" .. MESH

	local old = safety:FindFirstChild(folderName)
	if old and not DRY then
		old:Destroy()
	end

	local include = { workspace.Terrain }
	for _, d in island:GetChildren() do
		if d:IsA("BasePart") and d.CanCollide and (d.Name:match("^Highland") or d.Name:match("^Ledge") or d.Name:match("^Outcrop") or d.Name:match("^Belvedere")) then
			table.insert(include, d)
		end
	end
	for _, d in safety:GetChildren() do
		if d.Name ~= folderName and d.Name ~= "Rim" then
			table.insert(include, d)
		end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = include
	rp.IgnoreWater = true
	rp.RespectCanCollide = true

	local function covered(p: Vector3, n: Vector3): boolean
		-- collision up to FLOAT studs over the art still holds a player up; a rock hull overhanging higher
		-- than that leaves room to walk under it, so it doesn't count (a start inside a hull only adds a
		-- harmless extra skin inside it)
		if workspace:Raycast(p + n * FLOAT, -n * (FLOAT + TOL), rp) then
			return true
		end
		-- room to stand right above the art (under an overhang): not held up; a gap lower than a player
		-- (scaled to 1/1.7, about 3 studs) under a hull that floats over the art can't be entered
		local above = workspace:Raycast(p + n * 0.1, n * 40, rp)
		if above then
			return above.Distance < 3
		end
		-- otherwise the art sits inside a hull that floats over it: held up (a little high)
		return workspace:Raycast(p + n * 40, -n * (40 - FLOAT), rp) ~= nil
	end

	local function wedge(parent: Instance, size: Vector3, cf: CFrame)
		local w = Instance.new("WedgePart")
		w.Name = "Skin"
		w.Anchored = true
		w.CanCollide = true
		w.CanQuery = true
		w.CanTouch = false
		w.CastShadow = false
		w.Transparency = 1
		w.Material = Enum.Material.SmoothPlastic
		w.Size = size
		w.CFrame = cf
		w.Parent = parent
	end

	-- two wedges filling triangle a,b,c; the slab sits under the surface (opposite `out`)
	local function triangle(parent: Instance, a: Vector3, b: Vector3, c: Vector3, out: Vector3)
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
		local shift = -out * (THICK / 2)
		local w1 = math.abs(ab:Dot(back))
		local w2 = math.abs(ac:Dot(back))
		if height < 0.05 then
			return 0
		end
		local made = 0
		if w1 > 0.05 then
			wedge(parent, Vector3.new(THICK, height, w1), CFrame.fromMatrix((a + b) / 2 + shift, right, up, back))
			made += 1
		end
		if w2 > 0.05 then
			wedge(parent, Vector3.new(THICK, height, w2), CFrame.fromMatrix((a + c) / 2 + shift, -right, up, -back))
			made += 1
		end
		return made
	end

	-- the island's other visible ground around this mesh (cave shells excluded: they face inward)
	local probe = MeshProbe.new(8)
	do
		local function box(d: BasePart)
			local c, h = d.CFrame, d.Size / 2
			return c.Position,
				math.abs(c.RightVector.X) * h.X + math.abs(c.UpVector.X) * h.Y + math.abs(c.LookVector.X) * h.Z,
				math.abs(c.RightVector.Z) * h.X + math.abs(c.UpVector.Z) * h.Y + math.abs(c.LookVector.Z) * h.Z
		end
		local mp, mx, mz = box(mesh)
		for _, d in island:GetChildren() do
			if d:IsA("MeshPart") and (d.Name:match("^Highland") or d.Name:match("^Ledge") or d.Name:match("^Outcrop") or d.Name:match("^Belvedere")) then
				local p, x, z = box(d)
				if math.abs(p.X - mp.X) < x + mx and math.abs(p.Z - mp.Z) < z + mz then
					probe:add(d)
				end
			end
		end
	end
	-- deep lake bed: swimmers never stand there and the lake's Bed strips already catch them
	local function deepWater(g: Vector3): boolean
		if g.Y > ORIGIN_Y - 7 then -- the lagoon's surface is at ORIGIN_Y - 0.9
			return false
		end
		local p = g + Vector3.new(0, 3, 0)
		local lo = Vector3.new(math.floor(p.X / 4) * 4, math.floor(p.Y / 4) * 4, math.floor(p.Z / 4) * 4)
		local mats = workspace.Terrain:ReadVoxels(Region3.new(lo, lo + Vector3.new(4, 4, 4)), 4)
		return mats[1][1][1] == Enum.Material.Water
	end
	local function buried(g: Vector3): boolean
		if deepWater(g) then
			return true
		end
		for _, h in probe:column(g.X, g.Z) do
			-- under another ground layer (Highland over Highland), or under anything too low to stand under
			local layer = h.part.Name:match("^Highland") or h.part.Name:match("^Ledge")
			if h.part ~= mesh and h.y > g.Y + 1 and h.sy > 0.2 and (h.y < g.Y + 3 or (layer and h.y < g.Y + HIDE)) then
				return true
			end
		end
		return false
	end

	local em = AssetService:CreateEditableMeshAsync(Content.fromUri(mesh.MeshId))
	local scale = mesh.Size / mesh.MeshSize
	local cf = mesh.CFrame
	local folder = Instance.new("Folder")
	folder.Name = folderName
	folder:SetAttribute("Source", MESH)
	folder:SetAttribute("Why", "PreciseConvexDecomposition drops this mesh's collision here; exact wedge skin, flush with the art")
	local need, total, parts, gentle, hidden = 0, 0, 0, 0, 0
	local where = {} -- centroids of the skinned triangles (second return value)
	local batch = Instance.new("Folder")
	for i, f in em:GetFaces() do
		local vs = em:GetFaceVertices(f)
		local a = cf:PointToWorldSpace(em:GetPosition(vs[1]) * scale)
		local b = cf:PointToWorldSpace(em:GetPosition(vs[2]) * scale)
		local c = cf:PointToWorldSpace(em:GetPosition(vs[3]) * scale)
		local n = (b - a):Cross(c - a)
		if n.Magnitude > 0.01 then
			n = n.Unit -- outward (this mesh is wound counter-clockwise, facing up)
			total += 1
			local g = (a + b + c) / 3
			if buried(g) then
				hidden += 1
			elseif not (covered(g, n) and covered(g + (a - g) * 0.92, n) and covered(g + (b - g) * 0.92, n) and covered(g + (c - g) * 0.92, n)
				and covered(g + ((a + b) / 2 - g) * 0.92, n) and covered(g + ((b + c) / 2 - g) * 0.92, n) and covered(g + ((c + a) / 2 - g) * 0.92, n)) then
				need += 1
				table.insert(where, g)
				if n.Y > 0.69 then
					gentle += 1
				end
				if not DRY then
					parts += triangle(batch, a, b, c, n)
				end
			end
		end
		if i % 400 == 0 then
			if not DRY then
				for _, p in batch:GetChildren() do
					p.Parent = folder
				end
				if not folder.Parent then
					folder.Parent = safety
				end
			end
			task.wait()
		end
	end
	for _, p in batch:GetChildren() do
		p.Parent = folder
	end
	if not DRY and not folder.Parent then
		folder.Parent = safety
	end
	em:Destroy()
	return string.format("%s: %d triangles, %d buried, %d need skin (%d walkable), %d wedges made%s", MESH, total, hidden, need, gentle, parts, DRY and " (dry run)" or ""), where
end
