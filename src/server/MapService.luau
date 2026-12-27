--!strict
-- MapService: reads the island as it really is and hands it to clients to paint as a map (client MapData).
-- Nothing is drawn by hand, so whatever is added to the island (in Studio or while the game runs) is on
-- the map: the ground is sampled from the Terrain when the server starts, and the things standing on it
-- (trees, bushes, flowers, rocks, lanterns, gates and any visible part) are re-read a moment after anything
-- under the island is added or removed, then sent to every player.
--
-- Data (one RemoteFunction "MapData", one RemoteEvent "MapPatch" in the Remotes folder):
--   ground: buffer, 2 bytes a cell (class, value): class 0 = nothing (sky), 1..n = a terrain material
--           (MATERIALS below), value = height 0..255 between lo and hi, or for water its depth (studs * 10)
--   things: buffer, 8 bytes each: x u16, z u16 (cells * 8), kind u8, radius u8 (studs * 8), yaw u8, extra u8
--   parts:  buffer, 12 bytes each: x u16, z u16 (cells * 8), sx u8, sz u8 (studs * 2), yaw u8, r g b u8, top u8, round u8
--   places: { { name, x, z } } in cells

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MapService = {}

local MAX_CELLS = 400 -- the longer side of the map, in cells
local MATERIALS = {
	Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground, Enum.Material.Mud, Enum.Material.Sand,
	Enum.Material.Rock, Enum.Material.Slate, Enum.Material.Basalt, Enum.Material.Limestone, Enum.Material.Cobblestone,
	Enum.Material.Pavement, Enum.Material.Brick, Enum.Material.Snow, Enum.Material.Water, Enum.Material.Sandstone,
	Enum.Material.Granite, Enum.Material.Marble, Enum.Material.CrackedLava, Enum.Material.Salt, Enum.Material.Glacier,
	Enum.Material.Ice, Enum.Material.WoodPlanks,
}
local MAT_INDEX: { [Enum.Material]: number } = {}
for i, m in MATERIALS do
	MAT_INDEX[m] = i
end

-- what the map draws of each marker kind (its Mesh attribute without the trailing number), and its size in
-- studs before the marker's Scale; kinds not listed (ferns, moss, mushrooms) are too small to show
MapService.KINDS = {
	TreeSakura = 11, TreeMoonoak = 13, TreeMaple = 10, TreeWisteria = 11,
	BushCamellia = 2.6, BushMoonbell = 2.4, BushAzalea = 2.6,
	PropRock = 3, PropBamboo = 1.4, PropToro = 1.6, PropTorii = 7, PropPavilion = 12, PropHokora = 2.5,
	PropFestPole = 0.9, PropLilyPad = 1.6, PropReeds = 1.4, PropTeaSet = 1.4, PropOffering = 0.7,
	PropWildflowerGold = 0.8, PropWildflowerWhite = 0.8, PropWildflowerLilac = 0.8, PropWildflowerBlue = 0.8,
	PropWildflowerPink = 0.8, PropSpiderLily = 0.9,
	PropCarpetWhite = 2.4, PropCarpetBlue = 2.4, PropCarpetPink = 2.4, PropCarpetGold = 2.4, PropCarpetLilac = 2.4,
}
local KIND_LIST: { string } = {}
local KIND_INDEX: { [string]: number } = {}
for k in MapService.KINDS do
	table.insert(KIND_LIST, k)
end
table.sort(KIND_LIST)
for i, k in KIND_LIST do
	KIND_INDEX[k] = i
end

local root: Instance? = nil
local box = { x0 = 0, z0 = 0, cell = 1, w = 1, h = 1, lo = 0, hi = 1, top = 0, bottom = 0 }
local ground: buffer? = nil
local things: buffer? = nil
local parts: buffer? = nil
local places: { any } = {}
local version = 0
local lastSig = -1

local function toCell(x: number, z: number): (number, number)
	return (x - box.x0) / box.cell, (z - box.z0) / box.cell
end
local function yawOf(cf: CFrame): number
	local _, y = cf:ToOrientation()
	return math.floor(((y % (2 * math.pi)) / (2 * math.pi)) * 255 + 0.5) % 256
end

-- where the island is: the bounding box of its contents, squared up into cells
local function measure(r: Instance)
	local cf, size
	if r:IsA("Model") then
		cf, size = r:GetBoundingBox()
	else
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), -Vector3.new(math.huge, math.huge, math.huge)
		for _, d in r:GetDescendants() do
			if d:IsA("BasePart") then
				lo, hi = lo:Min(d.Position), hi:Max(d.Position)
			end
		end
		cf, size = CFrame.new((lo + hi) / 2), hi - lo
	end
	local pad = 24
	local w, d = size.X + pad * 2, size.Z + pad * 2
	box.cell = math.max(w, d) / MAX_CELLS
	box.w = math.max(1, math.ceil(w / box.cell))
	box.h = math.max(1, math.ceil(d / box.cell))
	box.x0 = cf.X - w / 2
	box.z0 = cf.Z - d / 2
	box.top = cf.Y + size.Y / 2 + 60
	box.bottom = cf.Y - size.Y / 2 - 120
end

-- the ground: one ray down per cell onto the Terrain (and a second under water, for its depth)
local function sampleGround()
	local w, h = box.w, box.h
	local heights = table.create(w * h, 0)
	local classes = buffer.create(w * h * 2)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	rp.IgnoreWater = false
	local dry = RaycastParams.new()
	dry.FilterType = Enum.RaycastFilterType.Include
	dry.FilterDescendantsInstances = { workspace.Terrain }
	dry.IgnoreWater = true
	local down = Vector3.new(0, box.bottom - box.top, 0)
	local lo, hi = math.huge, -math.huge
	local n = 0
	for j = 0, h - 1 do
		for i = 0, w - 1 do
			local x, z = box.x0 + (i + 0.5) * box.cell, box.z0 + (j + 0.5) * box.cell
			local hit = workspace:Raycast(Vector3.new(x, box.top, z), down, rp)
			local idx = j * w + i
			if hit then
				local c = MAT_INDEX[hit.Material] or 1
				buffer.writeu8(classes, idx * 2, c)
				if hit.Material == Enum.Material.Water then
					local bed = workspace:Raycast(hit.Position, Vector3.new(0, -40, 0), dry)
					local depth = if bed then hit.Position.Y - bed.Position.Y else 40
					buffer.writeu8(classes, idx * 2 + 1, math.clamp(math.floor(depth * 10), 0, 255))
					heights[idx + 1] = math.huge
				else
					heights[idx + 1] = hit.Position.Y
					lo, hi = math.min(lo, hit.Position.Y), math.max(hi, hit.Position.Y)
				end
			else
				heights[idx + 1] = math.huge
			end
			n += 1
			if n % 2500 == 0 then
				RunService.Heartbeat:Wait() -- spread the work over frames
			end
		end
	end
	if lo == math.huge then
		lo, hi = 0, 1
	end
	box.lo, box.hi = lo, math.max(hi, lo + 1)
	for idx = 0, w * h - 1 do
		local y = heights[idx + 1]
		if y ~= math.huge then
			buffer.writeu8(classes, idx * 2 + 1, math.clamp(math.floor((y - box.lo) / (box.hi - box.lo) * 255 + 0.5), 0, 255))
		end
	end
	ground = classes
end

-- monsters and residents move about: they're not part of the map
local function isCreature(d: Instance): boolean
	local m = d:FindFirstAncestorWhichIsA("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") or m:GetAttribute("MobKind") or m:GetAttribute("Kind") then
			return true
		end
		m = m:FindFirstAncestorWhichIsA("Model")
	end
	return false
end

-- the things standing on the ground: markers (trees, bushes, flowers, props) and visible parts
local function readThings()
	local r = root
	if not r then
		return
	end
	local list, plist = {}, {}
	for _, d in r:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		if d.Name == "Marker" then
			local mesh = d:GetAttribute("Mesh")
			if type(mesh) ~= "string" then
				continue
			end
			local kind = string.gsub(mesh, "%d+$", "")
			local k = KIND_INDEX[kind]
			if k then
				local cx, cz = toCell(d.Position.X, d.Position.Z)
				local scale = tonumber(d:GetAttribute("Scale")) or 1
				table.insert(list, { cx, cz, k, MapService.KINDS[kind] * scale, yawOf(d.CFrame), (string.byte(mesh, -1) or 0) % 8 })
			end
		elseif d.Transparency < 0.5 and d.Size.X * d.Size.Z >= 0.5 and d.Anchored and not string.find(d.Name, "Grass") and not isCreature(d) then
			local cx, cz = toCell(d.Position.X, d.Position.Z)
			if cx >= 0 and cz >= 0 and cx < box.w and cz < box.h then
				-- the part's footprint seen from above (its size along the world's X and Z)
				local cf, s = d.CFrame, d.Size
				local rx, uy, lz = cf.RightVector, cf.UpVector, cf.LookVector
				local fx = math.abs(rx.X) * s.X + math.abs(uy.X) * s.Y + math.abs(lz.X) * s.Z
				local fz = math.abs(rx.Z) * s.X + math.abs(uy.Z) * s.Y + math.abs(lz.Z) * s.Z
				local c = d.Color
				local top = (d.Position.Y + s.Y / 2 - box.lo) / (box.hi - box.lo)
				-- meshes and round parts are drawn as soft rounded shapes, plain blocks as blocks
				local roundish = d:IsA("MeshPart") or (d:IsA("Part") and d.Shape ~= Enum.PartType.Block)
				table.insert(plist, { cx, cz, math.min(fx, 127), math.min(fz, 127), c, math.clamp(top, 0, 1), if roundish then 1 else 0 })
			end
		end
	end
	local tb = buffer.create(#list * 8)
	for i, t in list do
		local o = (i - 1) * 8
		buffer.writeu16(tb, o, math.clamp(math.floor(t[1] * 8), 0, 65535))
		buffer.writeu16(tb, o + 2, math.clamp(math.floor(t[2] * 8), 0, 65535))
		buffer.writeu8(tb, o + 4, t[3])
		buffer.writeu8(tb, o + 5, math.clamp(math.floor(t[4] * 8), 1, 255))
		buffer.writeu8(tb, o + 6, t[5])
		buffer.writeu8(tb, o + 7, t[6])
	end
	local pb = buffer.create(#plist * 12)
	for i, p in plist do
		local o = (i - 1) * 12
		buffer.writeu16(pb, o, math.floor(p[1] * 8))
		buffer.writeu16(pb, o + 2, math.floor(p[2] * 8))
		buffer.writeu8(pb, o + 4, math.clamp(math.floor(p[3] * 2), 1, 255))
		buffer.writeu8(pb, o + 5, math.clamp(math.floor(p[4] * 2), 1, 255))
		buffer.writeu8(pb, o + 6, 0)
		buffer.writeu8(pb, o + 7, math.floor(p[5].R * 255))
		buffer.writeu8(pb, o + 8, math.floor(p[5].G * 255))
		buffer.writeu8(pb, o + 9, math.floor(p[5].B * 255))
		buffer.writeu8(pb, o + 10, math.floor(p[6] * 255))
		buffer.writeu8(pb, o + 11, p[7])
	end
	-- only a real change counts as a new version (things moving about don't)
	local sig = #list * 7919 + #plist
	for _, t in list do
		sig = (sig + t[1] * 3 + t[2] * 5 + t[3]) % 1e9
	end
	for _, p in plist do
		sig = (sig + p[1] * 7 + p[2] * 11) % 1e9
	end
	if sig == lastSig and things then
		return false
	end
	lastSig = sig
	things, parts = tb, pb
	-- named places: the area zones (the area card's AreaName parts)
	places = {}
	for _, d in r:GetDescendants() do
		if d:IsA("BasePart") and type(d:GetAttribute("AreaName")) == "string" then
			local cx, cz = toCell(d.Position.X, d.Position.Z)
			table.insert(places, { d:GetAttribute("AreaName"), cx, cz })
		end
	end
	version += 1
	return true
end

local function payload(withGround: boolean)
	return {
		version = version,
		w = box.w, h = box.h, x0 = box.x0, z0 = box.z0, cell = box.cell, lo = box.lo, hi = box.hi,
		ground = if withGround then ground else nil,
		things = things, parts = parts, places = places, kinds = KIND_LIST, materials = (function()
			local names = {}
			for i, m in MATERIALS do
				names[i] = m.Name
			end
			return names
		end)(),
	}
end

-- r: the island's model or folder. Call once per server, where there's an island to map.
function MapService.start(r: Instance)
	if root then
		return
	end
	root = r
	local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")
	local fn = Instance.new("RemoteFunction")
	fn.Name = "MapData"
	local patch = Instance.new("RemoteEvent")
	patch.Name = "MapPatch"
	patch.Parent = remotes
	local ready = false
	fn.OnServerInvoke = function()
		while not ready do
			task.wait(0.2)
		end
		return payload(true)
	end
	fn.Parent = remotes

	task.spawn(function()
		measure(r)
		sampleGround()
		readThings()
		ready = true
		-- anything added to or taken from the island: re-read the things on it and send them out
		local pending = false
		local function changed(d: Instance)
			if pending or not (d:IsA("BasePart") or d:IsA("Model")) then
				return
			end
			pending = true
			task.delay(1.5, function()
				pending = false
				if readThings() then
					patch:FireAllClients(payload(false))
				end
			end)
		end
		r.DescendantAdded:Connect(changed)
		r.DescendantRemoving:Connect(changed)
	end)
end

return MapService
