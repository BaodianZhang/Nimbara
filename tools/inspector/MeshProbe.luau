-- MeshProbe: reads placed MeshParts' real triangles (EditableMesh) and answers vertical ray queries
-- against the visible art, so it can be compared with what the collision (workspace:Raycast) sees.
-- Studio tool (ServerStorage.NimbaraDev.WorldInspector.MeshProbe). Edit or server; read-only.
--
--   local probe = MeshProbe.new(cellSize)
--   probe:add(meshPart)                 -- loads triangles in world space, buckets them on an XZ grid
--   probe:column(x, z) -> { {y, ny, part}, ... } sorted top-down: every surface the vertical line crosses
--   probe:top(x, z, below) -> y, ny, part  the highest upward-facing surface under `below`
local AssetService = game:GetService("AssetService")

local MeshProbe = {}
MeshProbe.__index = MeshProbe

local cache: { [string]: { Vector3 } } = {} -- meshId -> flat local triangle list (a,b,c,a,b,c,...)

local function localTris(meshId: string): { Vector3 }?
	if cache[meshId] then
		return cache[meshId]
	end
	local ok, em = pcall(function()
		return AssetService:CreateEditableMeshAsync(Content.fromUri(meshId))
	end)
	if not ok or not em then
		return nil
	end
	local list = {}
	for _, f in em:GetFaces() do
		local vs = em:GetFaceVertices(f)
		if #vs == 3 then
			table.insert(list, em:GetPosition(vs[1]))
			table.insert(list, em:GetPosition(vs[2]))
			table.insert(list, em:GetPosition(vs[3]))
		end
	end
	em:Destroy()
	cache[meshId] = list
	return list
end

function MeshProbe.new(cell: number?)
	return setmetatable({ cell = cell or 8, grid = {}, tris = {}, parts = 0, count = 0 }, MeshProbe)
end

function MeshProbe:add(part: MeshPart): boolean
	local list = localTris(part.MeshId)
	if not list then
		return false
	end
	-- the mesh is scaled from its native size (MeshSize) to the part's Size
	local s = part.Size / part.MeshSize
	local cf = part.CFrame
	local cell = self.cell
	for i = 1, #list, 3 do
		local a = cf:PointToWorldSpace(list[i] * s)
		local b = cf:PointToWorldSpace(list[i + 1] * s)
		local c = cf:PointToWorldSpace(list[i + 2] * s)
		local tri = { a, b, c, part }
		self.count += 1
		local x0 = math.floor(math.min(a.X, b.X, c.X) / cell)
		local x1 = math.floor(math.max(a.X, b.X, c.X) / cell)
		local z0 = math.floor(math.min(a.Z, b.Z, c.Z) / cell)
		local z1 = math.floor(math.max(a.Z, b.Z, c.Z) / cell)
		for gx = x0, x1 do
			local col = self.grid[gx]
			if not col then
				col = {}
				self.grid[gx] = col
			end
			for gz = z0, z1 do
				local bucket = col[gz]
				if not bucket then
					bucket = {}
					col[gz] = bucket
				end
				table.insert(bucket, tri)
			end
		end
	end
	self.parts += 1
	return true
end

-- every crossing of the vertical line at (x, z), top-down; ny = |normal.Y| (slope), sy = signed normal.Y
-- (counter-clockwise winding: > 0 faces up, so single-sided art is only seen from above when sy > 0)
function MeshProbe:column(x: number, z: number)
	local col = self.grid[math.floor(x / self.cell)]
	local bucket = col and col[math.floor(z / self.cell)]
	local hits = {}
	if not bucket then
		return hits
	end
	for _, t in bucket do
		local a, b, c = t[1], t[2], t[3]
		-- barycentric in XZ
		local d = (b.Z - c.Z) * (a.X - c.X) + (c.X - b.X) * (a.Z - c.Z)
		if math.abs(d) > 1e-9 then
			local l1 = ((b.Z - c.Z) * (x - c.X) + (c.X - b.X) * (z - c.Z)) / d
			local l2 = ((c.Z - a.Z) * (x - c.X) + (a.X - c.X) * (z - c.Z)) / d
			local l3 = 1 - l1 - l2
			if l1 >= -1e-6 and l2 >= -1e-6 and l3 >= -1e-6 then
				local y = l1 * a.Y + l2 * b.Y + l3 * c.Y
				local n = (b - a):Cross(c - a)
				local m = n.Magnitude
				table.insert(hits, { y = y, ny = if m > 0 then math.abs(n.Y / m) else 0, sy = if m > 0 then n.Y / m else 0, part = t[4] })
			end
		end
	end
	table.sort(hits, function(p, q)
		return p.y > q.y
	end)
	return hits
end

function MeshProbe:top(x: number, z: number, below: number?, minNy: number?)
	for _, h in self:column(x, z) do
		if (not below or h.y <= below) and h.ny >= (minNy or 0) then
			return h.y, h.ny, h.part
		end
	end
	return nil
end

return MeshProbe
