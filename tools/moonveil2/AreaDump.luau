--!nonstrict
-- AreaDump: dumps one area of the island (parts, meshes, terrain heightmap) so tools/blender/area_view.py can
-- render it offline: Studio's viewport captures come back blank, so this is how an area is "seen".
-- Studio dev tool, installed as ServerStorage.NimbaraDev.AreaDump.
--
--   local AD = require(ServerStorage.NimbaraDev.AreaDump)
--   AD.upload("tea", Vector3.new(1300, 190, 1062), 60)   -- -> tools/blender/out/area_tea_1.txt, _2 ... (bridge)
--   AD.upload("all", Moonveil centre, 480, nil, { noMesh = true, step = 6 })   -- a whole-island overview
--
-- Text rows (comma separated):
--   P,shape,x,y,z,r00..r22,sx,sy,sz,r,g,b,neon,transparency      a Part (shape Block/Ball/Cylinder/Wedge)
--   M,key,x,y,z,r00..r22,kx,ky,kz,r,g,b,neon,transparency        a MeshPart (k = Size / MeshSize), mesh `key`
--   V,key,x y z;x y z;...   T,key,a b c;a b c;...                   the mesh's vertices (mesh space) and triangles
--   H,step,x0,z0,nx,nz then rows  G,j,y:r:g:b:w;...                terrain heightmap (w = 1 water, y = surface)
--   B,mesh,part;part,x,y,z,r00..r22,scale                           a Blender model (Forge = "blender" marker)
-- Up the whole area: parts whose centre is within `radius` (horizontal) of the centre, from any of `roots`.
local AssetService = game:GetService("AssetService")
local ServerStorage = game:GetService("ServerStorage")

local AD = {}

-- Moonveil cast models dressed by MobDress (src/client/MobDress.client.luau CAST): model name -> mesh kind
local CAST = {
	CamelliaMantis = "Mantis", Petalwolf = "Wolf", Rootwarden = "Warden", Shardbat = "Bat", Tidepin = "Tidepin",
	BlushFox = "Fox", Gardenback = "Garden", MidnightDrake = "Drake",
}

local function f(n: number): string
	return string.format("%.2f", n)
end

local function cfRow(cf: CFrame): string
	local x, y, z, a, b, c, d, e, g, h, i, j = cf:GetComponents()
	return table.concat({ f(x), f(y), f(z), f(a), f(b), f(c), f(d), f(e), f(g), f(h), f(i), f(j) }, ",")
end

local function colRow(p: BasePart): string
	local c = p.Color
	return table.concat({ f(c.R), f(c.G), f(c.B), if p.Material == Enum.Material.Neon then "1" else "0", f(p.Transparency) }, ",")
end

-- opts.noMesh: MeshParts as boxes (fast, for whole-island overviews); opts.step: terrain grid step
function AD.dump(centre: Vector3, radius: number, roots: { Instance }?, opts: any?): { string }
	roots = roots or { workspace.MoonveilNew }
	opts = opts or {}
	local rows = {}
	local meshKeys = {}
	local nMesh = 0
	local Meshes = game:GetService("ReplicatedStorage").Nimbara.Meshes
	for _, root in roots :: { Instance } do
		for _, p in root:GetDescendants() do
			local castModel = p:IsA("BasePart") and p.Parent and CAST[p.Parent.Name] and p.Parent
			if castModel then
				-- a Moonveil creature: MobDress dresses its Root/Bone parts on the client with Blender meshes
				-- (<Kind><Bone>, chunks 2..5, Glow) modelled in the bone's frame; draw those, never its old meshes
				local bn = if p.Name == "Root" then "Body" elseif p.Name:sub(1, 4) == "Bone" then p.Name:sub(5) else nil
				local d = (p.Position - centre) * Vector3.new(1, 0, 1)
				if bn and d.Magnitude <= radius then
					for _, v in { "", "2", "3", "4", "5", "Glow" } do
						local name = CAST[castModel.Name] .. bn .. v
						if Meshes:FindFirstChild(name) then
							table.insert(rows, table.concat({ "B", name, "", cfRow(p.CFrame), f(castModel:GetScale()) }, ","))
						end
					end
				end
			elseif p:IsA("BasePart") and p:GetAttribute("Forge") == "blender" then
				-- a Blender-made model drawn on the client: area_view.py loads its mesh data from the repo
				local d = (p.Position - centre) * Vector3.new(1, 0, 1)
				if d.Magnitude <= radius then
					local cf = p.CFrame * CFrame.new(0, p:GetAttribute("BaseOffset") or 0, 0)
					local partsList = string.gsub(p:GetAttribute("Parts") or "", ",", ";")
					table.insert(rows, table.concat({ "B", p:GetAttribute("Mesh"), partsList, cfRow(cf), f(p:GetAttribute("Scale") or 1) }, ","))
				end
			elseif p:IsA("BasePart") and p.Transparency < 0.99 then
				local d = (p.Position - centre) * Vector3.new(1, 0, 1)
				if d.Magnitude <= radius then
					if p:IsA("MeshPart") then
						local key = if opts.noMesh then "box" else meshKeys[p.MeshId]
						if not key then
							local ok, em = pcall(function()
								return AssetService:CreateEditableMeshAsync(Content.fromUri(p.MeshId))
							end)
							if ok and em then
								nMesh += 1
								key = "m" .. nMesh
								local vid, vs = {}, {}
								for k, v in em:GetVertices() do
									vid[v] = k
									local q = em:GetPosition(v)
									table.insert(vs, f(q.X) .. " " .. f(q.Y) .. " " .. f(q.Z))
								end
								local ts = {}
								for _, t in em:GetFaces() do
									local a = em:GetFaceVertices(t)
									table.insert(ts, vid[a[1]] .. " " .. vid[a[2]] .. " " .. vid[a[3]])
								end
								em:Destroy()
								table.insert(rows, "V," .. key .. "," .. table.concat(vs, ";"))
								table.insert(rows, "T," .. key .. "," .. table.concat(ts, ";"))
							else
								key = "box"
							end
							meshKeys[p.MeshId] = key
						end
						local ms = p.MeshSize
						local k = if key == "box" then p.Size else Vector3.new(p.Size.X / math.max(ms.X, 1e-3), p.Size.Y / math.max(ms.Y, 1e-3), p.Size.Z / math.max(ms.Z, 1e-3))
						table.insert(rows, table.concat({ "M", key, cfRow(p.CFrame), f(k.X), f(k.Y), f(k.Z), colRow(p) }, ","))
					else
						local shape = "Block"
						if p:IsA("WedgePart") then
							shape = "Wedge"
						elseif p:IsA("Part") then
							shape = p.Shape.Name
						end
						local sm = p:FindFirstChildOfClass("SpecialMesh")
						local size = p.Size
						if sm and sm.MeshType == Enum.MeshType.Sphere then
							shape = "Ball"
							size = p.Size * sm.Scale
						end
						table.insert(rows, table.concat({ "P", shape, cfRow(p.CFrame), f(size.X), f(size.Y), f(size.Z), colRow(p) }, ","))
					end
				end
			end
		end
	end
	-- terrain heightmap
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	rp.IgnoreWater = false
	local rpDry = RaycastParams.new()
	rpDry.FilterType = Enum.RaycastFilterType.Include
	rpDry.FilterDescendantsInstances = { workspace.Terrain }
	rpDry.IgnoreWater = true
	local step = opts.step or (if radius > 90 then 3 else 2)
	local r = radius + 40 -- terrain reaches beyond the dumped parts so the frame isn't cut off
	local n = math.floor(2 * r / step) + 1
	local x0, z0 = centre.X - r, centre.Z - r
	table.insert(rows, table.concat({ "H", step, f(x0), f(z0), n, n }, ","))
	local colours = {}
	for j = 0, n - 1 do
		local cells = {}
		for i = 0, n - 1 do
			local x, z = x0 + i * step, z0 + j * step
			local h = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), rp)
			if h then
				local wet = h.Material == Enum.Material.Water
				local mat = h.Material
				if wet then
					local dry = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -1000, 0), rpDry)
					mat = if dry then dry.Material else mat
				end
				local col = colours[mat]
				if not col then
					local ok, c = pcall(function()
						return workspace.Terrain:GetMaterialColor(mat)
					end)
					col = if ok then c else Color3.fromRGB(120, 140, 100)
					colours[mat] = col
				end
				table.insert(cells, table.concat({ f(h.Position.Y), f(col.R), f(col.G), f(col.B), if wet then "1" else "0" }, ":"))
			else
				table.insert(cells, "n")
			end
		end
		table.insert(rows, "G," .. j .. "," .. table.concat(cells, ";"))
		if j % 20 == 0 then
			task.wait()
		end
	end
	return rows
end

-- dump and hand it to the Nimbara Builder plugin's bridge in files of at most ~150k characters
function AD.upload(name: string, centre: Vector3, radius: number, roots: { Instance }?, opts: any?): string
	local rows = AD.dump(centre, radius, roots, opts)
	local uploads = ServerStorage.NimbaraDev:FindFirstChild("Uploads")
	assert(uploads, "NimbaraDev.Uploads missing (the Builder plugin's bridge)")
	local files, buf, size = {}, {}, 0
	local function flush()
		if #buf > 0 then
			local sv = Instance.new("StringValue")
			sv.Name = ("area_%s_%d.txt"):format(name, #files + 1)
			sv.Value = table.concat(buf, "\n")
			table.insert(files, sv)
			buf, size = {}, 0
		end
	end
	for _, row in rows do
		if size + #row > 150000 and #buf > 0 then
			flush()
		end
		if #row > 190000 then
			-- a huge mesh row: split its list across continuation rows (+ prefix)
			local head, body = row:match("^(%a,[^,]+,)(.*)$")
			local i = 1
			while i <= #body do
				local piece = body:sub(i, i + 140000)
				local cut = piece:find(";[^;]*$")
				if cut and i + 140000 < #body then
					piece = piece:sub(1, cut - 1)
				end
				table.insert(buf, (if i == 1 then head else "+" .. head) .. piece)
				size += #piece
				flush()
				i += #piece + 1
			end
		else
			table.insert(buf, row)
			size += #row
		end
	end
	flush()
	for _, sv in files do
		sv.Parent = uploads
	end
	return ("%d rows in %d files: %s .. %s"):format(#rows, #files, files[1] and files[1].Name or "-", files[#files] and files[#files].Name or "-")
end

return AD
