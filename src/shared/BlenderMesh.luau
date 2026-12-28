-- BlenderMesh: models made in Blender (tools/blender, DUNGEON.md) brought into the game with no asset uploads.
--
-- A Blender script exports a data module (src/shared/Meshes/<Name>.luau):
--   { name, size, enc = "b64", pal = "rrggbb;...", v = ..., t = ..., boxes = "cx,cy,cz,sx,sy,sz;..." }
-- n (optional): 6 digits per vertex, the model's own normals (stylised foliage shading), used as given.
-- v: 11 base-64 digits per vertex (x, y, z: 3 digits each, hundredths of a stud + 131072; palette index: 2),
-- t: 9 digits per triangle (three 1-based vertex indices). Boxes in studs. Roblox axes, origin at the bottom
-- middle of the model. (Fixed-width base 64 keeps a big model under Studio's 200000-character script cap.) The client turns v/t into a MeshForge mesh
-- (vertex colours carry the whole look); the server makes the invisible collision boxes, which FitCheck compares
-- with the art (the `FitShell` link).
--
--   local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)
--   local part = BM.build(data, cf, parent)        -- client: the visible mesh, baked static
--   local folder = BM.collision(data, cf, parent)  -- server: anchored invisible boxes

local Forge = require(script.Parent.MeshForge)

local BM = {}

local cache = {}

local OFF = 131072
local DIGIT = {}
for i = 1, 64 do
	DIGIT[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
end

-- data -> MeshForge builder (parsed once per data module). recolor (optional) turns each palette colour into
-- another: one model in several colours (the lanterns, LanternFx).
function BM.forge(data, recolor: ((Color3) -> Color3)?)
	local f = Forge.new()
	local pal = {}
	for hex in string.gmatch(data.pal, "%x+") do
		local c = Color3.fromHex(hex)
		pal[#pal + 1] = if recolor then recolor(c) else c
	end
	local v, t = data.v, data.t
	local byte = string.byte
	local function d3(s, i)
		local a, b, c = byte(s, i, i + 2)
		return DIGIT[a] * 4096 + DIGIT[b] * 64 + DIGIT[c]
	end
	-- optional per-vertex alpha (one digit 0..63 each; the telegraph meshes from tools/telegraph use it)
	local al = data.a
	local k = 0
	for i = 1, #v, 11 do
		local a, b = byte(v, i + 9, i + 10)
		k += 1
		f:vertex(
			Vector3.new((d3(v, i) - OFF) / 100, (d3(v, i + 3) - OFF) / 100, (d3(v, i + 6) - OFF) / 100),
			pal[DIGIT[a] * 64 + DIGIT[b]],
			if al then DIGIT[byte(al, k)] / 63 else nil
		)
	end
	for i = 1, #t, 9 do
		f:tri(d3(t, i), d3(t, i + 3), d3(t, i + 6))
	end
	-- optional custom normals (6 digits per vertex: x, y, z, 2 digits each, 0..4095 -> -1..1), see nimlib.export_luau
	local n = data.n
	if n then
		local NC = table.create(k)
		local function d2(i)
			local a, b = byte(n, i, i + 1)
			return (DIGIT[a] * 64 + DIGIT[b]) / 4095 * 2 - 1
		end
		local j = 0
		for i = 1, #n, 6 do
			j += 1
			local v = Vector3.new(d2(i), d2(i + 2), d2(i + 4))
			NC[j] = if v.Magnitude > 1e-6 then v.Unit else Vector3.yAxis
		end
		f.NC = NC
	end
	return f
end

-- The visible mesh, placed so its bottom middle sits at `cf`. opts go to Forge:build (static by default);
-- opts.recolor with opts.tintKey builds a recoloured copy (cached under that key).
local tinted = {}
function BM.build(data, cf: CFrame, parent: Instance?, opts: any?)
	opts = opts or {}
	local f
	if opts.recolor and opts.tintKey then
		local key = data.name .. "|" .. opts.tintKey
		f = tinted[key]
		if not f then
			f = BM.forge(data, opts.recolor)
			tinted[key] = f
		end
		opts.recolor, opts.tintKey = nil, nil
	else
		f = cache[data]
		if not f then
			f = BM.forge(data)
			cache[data] = f
		end
	end
	if opts.static == nil then
		opts.static = true
	end
	local part, live = f:build(nil, opts)
	part.Name = data.name
	part.CFrame = cf * CFrame.new(live.offset)
	part.Parent = parent
	return part, live
end

-- Invisible anchored collision boxes, as the Blender script laid them out.
function BM.collision(data, cf: CFrame, parent: Instance?): Folder
	local folder = Instance.new("Folder")
	folder.Name = data.name .. "Collision"
	local i = 0
	for row in string.gmatch(data.boxes or "", "[^;]+") do
		-- cx,cy,cz,sx,sy,sz[,yaw degrees] (a turned box follows a curved wall)
		local n = {}
		for x in string.gmatch(row, "[%-%d%.]+") do
			n[#n + 1] = tonumber(x)
		end
		local cx, cy, cz, sx, sy, sz, yaw = n[1], n[2], n[3], n[4], n[5], n[6], n[7] or 0
		i += 1
		local p = Instance.new("Part")
		p.Name = "Box" .. i
		p.Anchored = true
		p.CanCollide = true
		p.CanTouch = false
		p.CanQuery = true
		p.Transparency = 1
		p.CastShadow = false
		p.Size = Vector3.new(sx, sy, sz)
		p.CFrame = cf * CFrame.new(cx, cy, cz) * CFrame.Angles(0, math.rad(yaw), 0)
		p.Parent = folder
	end
	folder.Parent = parent
	return folder
end

return BM
