-- BlenderMesh: models made in Blender (tools/blender, DUNGEON.md) brought into the game with no asset uploads.
--
-- A Blender script exports a data module (src/shared/Meshes/<Name>.luau):
--   { name, size, pal = "rrggbb;...", v = "x,y,z,ci;...", t = "a,b,c;...", boxes = "cx,cy,cz,sx,sy,sz;..." }
-- positions in hundredths of a stud, ci a 1-based palette index, boxes in studs; Roblox axes, origin at the
-- bottom middle of the model. The client turns v/t into a MeshForge mesh
-- (vertex colours carry the whole look); the server makes the invisible collision boxes, which FitCheck compares
-- with the art (the `FitShell` link).
--
--   local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)
--   local part = BM.build(data, cf, parent)        -- client: the visible mesh, baked static
--   local folder = BM.collision(data, cf, parent)  -- server: anchored invisible boxes

local Forge = require(script.Parent.MeshForge)

local BM = {}

local cache = {}

-- data -> MeshForge builder (parsed once per data module)
function BM.forge(data)
	local f = Forge.new()
	local pal = {}
	for hex in string.gmatch(data.pal, "%x+") do
		pal[#pal + 1] = Color3.fromHex(hex)
	end
	for x, y, z, ci in string.gmatch(data.v, "(%-?%d+),(%-?%d+),(%-?%d+),(%d+)") do
		f:vertex(
			Vector3.new(tonumber(x) :: number / 100, tonumber(y) :: number / 100, tonumber(z) :: number / 100),
			pal[tonumber(ci) :: number]
		)
	end
	for a, b, c in string.gmatch(data.t, "(%d+),(%d+),(%d+)") do
		f:tri(tonumber(a) :: number, tonumber(b) :: number, tonumber(c) :: number)
	end
	return f
end

-- The visible mesh, placed so its bottom middle sits at `cf`. opts go to Forge:build (static by default).
function BM.build(data, cf: CFrame, parent: Instance?, opts: any?)
	local f = cache[data]
	if not f then
		f = BM.forge(data)
		cache[data] = f
	end
	opts = opts or {}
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
	for cx, cy, cz, sx, sy, sz in
		string.gmatch(data.boxes or "", "([%-%d%.]+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+),([%-%d%.]+)")
	do
		i += 1
		local p = Instance.new("Part")
		p.Name = "Box" .. i
		p.Anchored = true
		p.CanCollide = true
		p.CanTouch = false
		p.CanQuery = true
		p.Transparency = 1
		p.CastShadow = false
		p.Size = Vector3.new(tonumber(sx) :: number, tonumber(sy) :: number, tonumber(sz) :: number)
		p.CFrame = cf * CFrame.new(tonumber(cx) :: number, tonumber(cy) :: number, tonumber(cz) :: number)
		p.Parent = folder
	end
	folder.Parent = parent
	return folder
end

return BM
