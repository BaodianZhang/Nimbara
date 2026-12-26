-- CastDump: one Moonveil cast model (ServerStorage.MoonveilCast.<Name>) written out for Blender, so its bodies can
-- be remade bone by bone (tools/blender/mob_moonveil.py). Rows (one file set via NimbaraDev.Uploads, like AreaDump):
--   R,<rootSize>                                   the Root part
--   J,<bone>,<cframe rel Root>                     each Bone* part (the Motor6D joints the poses turn)
--   P,<name>,<bone>,<key>,<cframe rel bone>,<sx,sy,sz>,<r,g,b>   each welded MeshPart (scale = Size / MeshSize)
--   V,<key>,x y z;...   T,<key>,a b c;...          mesh vertices and triangles, once per mesh id
--   require(ServerStorage.NimbaraDev.CastDump:Clone()).upload("CamelliaMantis")
local AssetService = game:GetService("AssetService")
local ServerStorage = game:GetService("ServerStorage")

local CD = {}

local function f(n: number): string
	return string.format("%.3f", n)
end
local function cfRow(cf: CFrame): string
	local c = { cf:GetComponents() }
	for i, v in c do
		c[i] = f(v)
	end
	return table.concat(c, ",")
end

function CD.dump(name: string): { string }
	local m = ServerStorage.MoonveilCast[name]
	local root = m:FindFirstChild("Root") :: BasePart
	local rows = { "R," .. f(root.Size.X) .. "," .. f(root.Size.Y) .. "," .. f(root.Size.Z) }
	local boneOf = {}
	for _, w in m:GetDescendants() do
		if w:IsA("WeldConstraint") and w.Part0 and w.Part1 then
			local a, b = w.Part0, w.Part1
			if b.Name == "Root" or string.sub(b.Name, 1, 4) == "Bone" then
				a, b = b, a
			end
			if a.Name == "Root" or string.sub(a.Name, 1, 4) == "Bone" then
				boneOf[b] = a
			end
		end
	end
	for _, b in m:GetChildren() do
		if b:IsA("BasePart") and string.sub(b.Name, 1, 4) == "Bone" then
			table.insert(rows, "J," .. b.Name .. "," .. cfRow(root.CFrame:ToObjectSpace(b.CFrame)))
		end
	end
	local keys, n = {}, 0
	for _, p in m:GetDescendants() do
		if p:IsA("MeshPart") then
			local bone = boneOf[p] or root
			local key = keys[p.MeshId]
			if not key then
				local ok, em = pcall(function()
					return AssetService:CreateEditableMeshAsync(Content.fromUri(p.MeshId))
				end)
				if ok and em then
					n += 1
					key = "k" .. n
					local vid, vs = {}, {}
					for i, v in em:GetVertices() do
						vid[v] = i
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
					key = "none"
				end
				keys[p.MeshId] = key
			end
			local ms = p.MeshSize
			local k = Vector3.new(p.Size.X / math.max(ms.X, 1e-3), p.Size.Y / math.max(ms.Y, 1e-3), p.Size.Z / math.max(ms.Z, 1e-3))
			table.insert(rows, table.concat({
				"P", p.Name, bone.Name, key, cfRow(bone.CFrame:ToObjectSpace(p.CFrame)),
				f(k.X), f(k.Y), f(k.Z),
				f(p.Color.R), f(p.Color.G), f(p.Color.B),
			}, ","))
		end
	end
	return rows
end

function CD.upload(name: string): string
	local rows = CD.dump(name)
	local uploads = ServerStorage.NimbaraDev:FindFirstChild("Uploads")
	assert(uploads, "NimbaraDev.Uploads missing")
	local files, buf, size = {}, {}, 0
	local function flush()
		if #buf > 0 then
			local sv = Instance.new("StringValue")
			sv.Name = ("cast_%s_%d.txt"):format(name, #files + 1)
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
	return ("%d rows in %d files"):format(#rows, #files)
end

return CD
