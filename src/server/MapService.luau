--!strict
-- MapService: reads islands as they really are and hands them to clients to paint as maps (client MapData).
-- Nothing is drawn by hand, so whatever is added to an island (in Studio or while the game runs) is on its
-- map: the ground is sampled from the Terrain when the map is registered (and again when an island grows),
-- and the things standing on it (trees, bushes, flowers, rocks, lanterns, gates, build pieces and any
-- visible part) are re-read a moment after anything under the island is added or removed.
--
-- Several maps can live on one server (Moonveil, the Thornwild, the Sky Plaza, every player's island);
-- each client loads the one it's standing on.
--
-- Remotes (in the Remotes folder):
--   MapData  (RemoteFunction)  "list" -> { { id, name, sub, x0, z0, w, h, cell } }; "get", id -> payload
--   MapPatch (RemoteEvent)     ("list") when maps come or go; (id, payload) when a map's things change
-- Payload:
--   ground: buffer, 2 bytes a cell (class, value): class 0 = nothing (sky), 1..n = a terrain material
--           (MATERIALS below), value = height 0..255 between lo and hi, or for water its depth (studs * 10)
--   things: buffer, 8 bytes each: x u16, z u16 (cells * 8), kind u8, radius u8 (studs * 8), yaw u8, extra u8
--   parts:  buffer, 12 bytes each: x u16, z u16 (cells * 8), sx u8, sz u8 (studs * 2), yaw u8, r g b u8, top u8, round u8
--   places: { { name, x, z, key, kind } } in cells. Only significant places are listed; key says how the
--           client knows the player has found it ("place:<name>", "shrine:<id>", or "known" for always shown)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MapService = {}

local MAX_CELLS = 400 -- the longer side of a map, in cells, at most
local MIN_CELL = 1.6 -- studs a cell, at least (small islands get a sharper map, not a huge one)
local MATERIALS = {
	Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground, Enum.Material.Mud, Enum.Material.Sand,
	Enum.Material.Rock, Enum.Material.Slate, Enum.Material.Basalt, Enum.Material.Limestone, Enum.Material.Cobblestone,
	Enum.Material.Pavement, Enum.Material.Brick, Enum.Material.Snow, Enum.Material.Water, Enum.Material.Sandstone,
	Enum.Material.Granite, Enum.Material.Marble, Enum.Material.CrackedLava, Enum.Material.Salt, Enum.Material.Glacier,
	Enum.Material.Ice, Enum.Material.WoodPlanks,
}
local MAT_INDEX: { [Enum.Material]: number } = {}
local MAT_NAMES: { string } = {}
for i, m in MATERIALS do
	MAT_INDEX[m] = i
	MAT_NAMES[i] = m.Name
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

export type Options = {
	name: string, -- shown on the map
	sub: string?, -- a line under the name
	center: Vector3?, -- with radius: the map covers this disc (for Terrain islands whose parts don't span them)
	radius: number?,
	places: (() -> { { any } })?, -- significant places, as { name, worldPos, key, kind }
	significant: { [string]: boolean }?, -- without places: only area zones with these names are shown
	fog: boolean?, -- covered in cloud until each player has walked there (kept in their save)
	organic: boolean?, -- a wild place: every part is drawn as a soft rounded shape, never a hard block
}

type Map = {
	id: string,
	root: Instance,
	opts: Options,
	box: { x0: number, z0: number, cell: number, w: number, h: number, lo: number, hi: number, top: number, bottom: number },
	ground: buffer?,
	things: buffer?,
	parts: buffer?,
	places: { any },
	version: number,
	lastSig: number,
	ready: boolean,
	conns: { RBXScriptConnection },
}

local maps: { [string]: Map } = {}

---------------------------------------------------------------------------------------------------
-- fog of war: each fog map is split into FOG-stud squares; a square clears for a player once they've been
-- within REVEAL studs of it. Kept per player per map as a string of base64 digits (6 squares a digit).
local FOG = 12
local REVEAL = 52
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_INDEX: { [number]: number } = {}
for i = 1, 64 do
	B64_INDEX[string.byte(B64, i)] = i - 1
end
local function fogSize(m: Map): (number, number)
	return math.ceil(m.box.w * m.box.cell / FOG), math.ceil(m.box.h * m.box.cell / FOG)
end
local function fogDecode(s: string?, n: number): buffer
	local b = buffer.create(n)
	if type(s) == "string" then
		for i = 1, math.min(#s, math.ceil(n / 6)) do
			local v = B64_INDEX[string.byte(s, i)] or 0
			for k = 0, 5 do
				local idx = (i - 1) * 6 + k
				if idx < n and bit32.extract(v, k) == 1 then
					buffer.writeu8(b, idx, 1)
				end
			end
		end
	end
	return b
end
local function fogEncode(b: buffer): string
	local n = buffer.len(b)
	local out = table.create(math.ceil(n / 6), "")
	for i = 0, math.ceil(n / 6) - 1 do
		local v = 0
		for k = 0, 5 do
			local idx = i * 6 + k
			if idx < n and buffer.readu8(b, idx) == 1 then
				v += bit32.lshift(1, k)
			end
		end
		out[i + 1] = string.sub(B64, v + 1, v + 1)
	end
	return table.concat(out)
end
-- the player's fog for a map, read from their save the first time
local fogOf: { [Player]: { [string]: { buf: buffer, dirty: boolean } } } = {}
local DataService = nil
local function playerFog(player: Player, m: Map)
	DataService = DataService or require(script.Parent.DataService)
	local data = DataService.get(player)
	if not data then
		return nil
	end
	local per = fogOf[player]
	if not per then
		per = {}
		fogOf[player] = per
	end
	local f = per[m.id]
	if not f then
		local fw, fh = fogSize(m)
		if type(data.fog) ~= "table" then
			data.fog = {}
		end
		f = { buf = fogDecode(data.fog[m.id], fw * fh), dirty = false }
		per[m.id] = f
	end
	return f, data
end
local fn: RemoteFunction? = nil
local patch: RemoteEvent? = nil

local function yawOf(cf: CFrame): number
	local _, y = cf:ToOrientation()
	return math.floor(((y % (2 * math.pi)) / (2 * math.pi)) * 255 + 0.5) % 256
end

-- where the island is, squared up into cells
local function measure(m: Map)
	local cf, size
	if m.opts.center and m.opts.radius then
		cf, size = CFrame.new(m.opts.center), Vector3.new(m.opts.radius * 2, 120, m.opts.radius * 2)
	elseif m.root:IsA("Model") then
		cf, size = m.root:GetBoundingBox()
	else
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), -Vector3.new(math.huge, math.huge, math.huge)
		for _, d in m.root:GetDescendants() do
			if d:IsA("BasePart") then
				lo, hi = lo:Min(d.Position), hi:Max(d.Position)
			end
		end
		if lo.X == math.huge then
			lo, hi = Vector3.zero, Vector3.one
		end
		cf, size = CFrame.new((lo + hi) / 2), hi - lo
	end
	local pad = 24
	local w, d = size.X + pad * 2, size.Z + pad * 2
	local b = m.box
	b.cell = math.max(math.max(w, d) / MAX_CELLS, MIN_CELL)
	b.w = math.max(1, math.ceil(w / b.cell))
	b.h = math.max(1, math.ceil(d / b.cell))
	b.x0 = cf.X - w / 2
	b.z0 = cf.Z - d / 2
	b.top = cf.Y + size.Y / 2 + 60
	b.bottom = cf.Y - size.Y / 2 - 120
end

local function toCell(m: Map, x: number, z: number): (number, number)
	return (x - m.box.x0) / m.box.cell, (z - m.box.z0) / m.box.cell
end

-- the ground: one ray down per cell onto the Terrain (and a second under water, for its depth)
local function sampleGround(m: Map)
	local b = m.box
	local w, h = b.w, b.h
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
	local down = Vector3.new(0, b.bottom - b.top, 0)
	local lo, hi = math.huge, -math.huge
	local n = 0
	for j = 0, h - 1 do
		for i = 0, w - 1 do
			local x, z = b.x0 + (i + 0.5) * b.cell, b.z0 + (j + 0.5) * b.cell
			local hit = workspace:Raycast(Vector3.new(x, b.top, z), down, rp)
			local idx = j * w + i
			if hit then
				buffer.writeu8(classes, idx * 2, MAT_INDEX[hit.Material] or 1)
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
	b.lo, b.hi = lo, math.max(hi, lo + 1)
	for idx = 0, w * h - 1 do
		local y = heights[idx + 1]
		if y ~= math.huge then
			buffer.writeu8(classes, idx * 2 + 1, math.clamp(math.floor((y - b.lo) / (b.hi - b.lo) * 255 + 0.5), 0, 255))
		end
	end
	m.ground = classes
end

-- monsters and residents move about: they're not part of the map
local function isCreature(d: Instance): boolean
	local mdl = d:FindFirstAncestorWhichIsA("Model")
	while mdl do
		if mdl:FindFirstChildOfClass("Humanoid") or mdl:GetAttribute("MobKind") or mdl:GetAttribute("Kind") then
			return true
		end
		mdl = mdl:FindFirstAncestorWhichIsA("Model")
	end
	return false
end

-- the significant places: given by the map's options, or else the area zones (AreaName parts) that are
-- named in opts.significant
local function readPlaces(m: Map)
	local out = {}
	if m.opts.places then
		for _, p in m.opts.places() do
			local cx, cz = toCell(m, p[2].X, p[2].Z)
			table.insert(out, { p[1], cx, cz, p[3] or "known", p[4] or "place" })
		end
		return out
	end
	local sig = m.opts.significant
	for _, d in m.root:GetDescendants() do
		if d:IsA("BasePart") and type(d:GetAttribute("AreaName")) == "string" then
			local name = d:GetAttribute("AreaName") :: string
			if not sig or sig[name] then
				local cx, cz = toCell(m, d.Position.X, d.Position.Z)
				table.insert(out, { name, cx, cz, "place:" .. name, "place" })
			end
		end
	end
	return out
end

-- the things standing on the ground: markers (trees, bushes, flowers, props) and visible parts
local function readThings(m: Map): boolean
	local b = m.box
	local list, plist = {}, {}
	for _, d in m.root:GetDescendants() do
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
				local cx, cz = toCell(m, d.Position.X, d.Position.Z)
				local scale = tonumber(d:GetAttribute("Scale")) or 1
				table.insert(list, { cx, cz, k, MapService.KINDS[kind] * scale, yawOf(d.CFrame), (string.byte(mesh, -1) or 0) % 8 })
			end
		elseif d.Transparency < 0.5 and d.Size.X * d.Size.Z >= 0.5 and d.Anchored and not string.find(d.Name, "Grass") and not isCreature(d) then
			local cx, cz = toCell(m, d.Position.X, d.Position.Z)
			if cx >= 0 and cz >= 0 and cx < b.w and cz < b.h then
				-- the part's footprint seen from above (its size along the world's X and Z)
				local cf, s = d.CFrame, d.Size
				local rx, uy, lz = cf.RightVector, cf.UpVector, cf.LookVector
				local fx = math.abs(rx.X) * s.X + math.abs(uy.X) * s.Y + math.abs(lz.X) * s.Z
				local fz = math.abs(rx.Z) * s.X + math.abs(uy.Z) * s.Y + math.abs(lz.Z) * s.Z
				local top = (d.Position.Y + s.Y / 2 - b.lo) / (b.hi - b.lo)
				-- meshes and round parts are drawn as soft rounded shapes, plain blocks as blocks
				-- (leaves too, even block ones: a canopy reads as a crown, not a tile)
				local leafy = d.Name == "Leaves" or d.Material == Enum.Material.Grass or d.Material == Enum.Material.LeafyGrass
				local roundish = m.opts.organic or leafy or d:IsA("MeshPart") or (d:IsA("Part") and d.Shape ~= Enum.PartType.Block)
				table.insert(plist, { cx, cz, math.min(fx, 127), math.min(fz, 127), d.Color, math.clamp(top, 0, 1), if roundish then 1 else 0 })
			end
		end
	end
	-- only a real change counts as a new version (things moving about don't)
	local sig = #list * 7919 + #plist
	for _, t in list do
		sig = (sig + t[1] * 3 + t[2] * 5 + t[3]) % 1e9
	end
	for _, p in plist do
		sig = (sig + p[1] * 7 + p[2] * 11) % 1e9
	end
	if sig == m.lastSig and m.things then
		return false
	end
	m.lastSig = sig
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
	m.things, m.parts = tb, pb
	m.places = readPlaces(m)
	m.version += 1
	return true
end

local function payload(m: Map, withGround: boolean)
	local b = m.box
	return {
		id = m.id, name = m.opts.name, sub = m.opts.sub or "", version = m.version,
		w = b.w, h = b.h, x0 = b.x0, z0 = b.z0, cell = b.cell, lo = b.lo, hi = b.hi,
		ground = if withGround then m.ground else nil,
		things = m.things, parts = m.parts, places = m.places, kinds = KIND_LIST, materials = MAT_NAMES,
	}
end

local function listing()
	local out = {}
	for id, m in maps do
		if m.ready then
			local b = m.box
			table.insert(out, { id = id, name = m.opts.name, sub = m.opts.sub or "", x0 = b.x0, z0 = b.z0, w = b.w, h = b.h, cell = b.cell })
		end
	end
	return out
end

local function setup()
	if fn then
		return
	end
	local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")
	local f = Instance.new("RemoteFunction")
	f.Name = "MapData"
	local p = Instance.new("RemoteEvent")
	p.Name = "MapPatch"
	p.Parent = remotes
	-- each map payload takes real work to build, so a player gets a small allowance of requests
	-- (a token bucket: 6 at once, one more every 2 seconds) and a flood is refused and noted
	local buckets: { [Player]: { n: number, at: number } } = {}
	Players.PlayerRemoving:Connect(function(pl)
		buckets[pl] = nil
	end)
	f.OnServerInvoke = function(player: Player, what, id)
		local now = os.clock()
		local b = buckets[player] or { n = 6, at = now }
		buckets[player] = b
		b.n = math.min(6, b.n + (now - b.at) / 2)
		b.at = now
		if b.n < 1 then
			require(script.Parent.Security).flag(player, "map request flood", 2)
			return nil
		end
		b.n -= 1
		if what == "list" then
			return listing()
		elseif what == "get" and type(id) == "string" then
			local m = maps[id]
			if not m then
				return nil
			end
			local t = 0
			while not m.ready and t < 60 do
				t += task.wait(0.2)
			end
			if not m.ready then
				return nil
			end
			local p = payload(m, true)
			if m.opts.fog then
				local f = playerFog(player, m)
				local fw, fh = fogSize(m)
				p.fog = { w = fw, h = fh, size = FOG, bits = if f then fogEncode(f.buf) else "" }
			end
			return p
		end
		return nil
	end
	f.Parent = remotes
	fn, patch = f, p

	-- the party a player joined with (PartyId is only readable here), for the maps to show together
	local function watchParty(pl: Player)
		local function set()
			pl:SetAttribute("PartyId", if pl.PartyId ~= "" then pl.PartyId else nil)
		end
		pcall(set)
		pcall(function()
			pl:GetPropertyChangedSignal("PartyId"):Connect(set)
		end)
	end
	for _, pl in Players:GetPlayers() do
		watchParty(pl)
	end
	Players.PlayerAdded:Connect(watchParty)
	Players.PlayerRemoving:Connect(function(pl)
		fogOf[pl] = nil
	end)

	-- clear the fog where each player walks, and send them what cleared every couple of seconds
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(0.5)
			tick += 1
			for _, pl in Players:GetPlayers() do
				local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root then
					continue
				end
				for id, m in maps do
					if not (m.ready and m.opts.fog) then
						continue
					end
					local b = m.box
					local u, v = (root.Position.X - b.x0) / FOG, (root.Position.Z - b.z0) / FOG
					local fw, fh = fogSize(m)
					if u < -2 or v < -2 or u > fw + 2 or v > fh + 2 then
						continue
					end
					local f, data = playerFog(pl, m)
					if not f then
						continue
					end
					local r = REVEAL / FOG
					for j = math.max(0, math.floor(v - r)), math.min(fh - 1, math.ceil(v + r)) do
						for i = math.max(0, math.floor(u - r)), math.min(fw - 1, math.ceil(u + r)) do
							local dx, dz = i + 0.5 - u, j + 0.5 - v
							if dx * dx + dz * dz <= r * r and buffer.readu8(f.buf, j * fw + i) == 0 then
								buffer.writeu8(f.buf, j * fw + i, 1)
								f.dirty = true
							end
						end
					end
					if f.dirty and tick % 4 == 0 then
						f.dirty = false
						local bits = fogEncode(f.buf)
						data.fog[id] = bits
						p:FireClient(pl, "fog", id, bits)
					end
				end
			end
		end
	end)
end

-- id: a name for this map; root: the island's model or folder. Adding an id again replaces its map.
function MapService.add(id: string, root: Instance, opts: Options)
	setup()
	MapService.remove(id)
	local m: Map = {
		id = id, root = root, opts = opts,
		box = { x0 = 0, z0 = 0, cell = 1, w = 1, h = 1, lo = 0, hi = 1, top = 0, bottom = 0 },
		places = {}, version = 0, lastSig = -1, ready = false, conns = {},
	}
	maps[id] = m
	task.spawn(function()
		measure(m)
		sampleGround(m)
		if maps[id] ~= m then
			return -- replaced or removed while sampling
		end
		readThings(m)
		m.ready = true
		;(patch :: RemoteEvent):FireAllClients("list", id)
		-- anything added to or taken from the island: re-read the things on it and send them out
		local pending = false
		local function changed(d: Instance)
			if pending or not (d:IsA("BasePart") or d:IsA("Model")) then
				return
			end
			pending = true
			task.delay(1.5, function()
				pending = false
				if maps[id] == m and readThings(m) then
					(patch :: RemoteEvent):FireAllClients(id, payload(m, false))
				end
			end)
		end
		table.insert(m.conns, root.DescendantAdded:Connect(changed))
		table.insert(m.conns, root.DescendantRemoving:Connect(changed))
		table.insert(m.conns, root.AncestryChanged:Connect(function()
			if not root.Parent then
				MapService.remove(id)
			end
		end))
	end)
end

-- the ground changed (an island grew): sample it again and send the whole map
function MapService.refresh(id: string, opts: Options?)
	local m = maps[id]
	if m then
		MapService.add(id, m.root, opts or m.opts)
	end
end

function MapService.remove(id: string)
	local m = maps[id]
	if not m then
		return
	end
	maps[id] = nil
	for _, c in m.conns do
		c:Disconnect()
	end
	if patch and m.ready then
		patch:FireAllClients("list")
	end
end

return MapService
