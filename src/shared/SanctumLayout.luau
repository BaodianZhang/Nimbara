-- SanctumLayout: where every temple piece of the Moonwell Sanctum stands (tools/moonveil2/DUNGEON.md).
--
-- Shared by the server (Sanctum.luau: invisible collision from each piece's boxes, ceilings, room logic) and the
-- client (SanctumArt: the Blender meshes, built once per kind and cloned), so the art never has to replicate.
-- Everything sits on a 16-stud grid. Rooms are an odd number of tiles wide so each doorway is a centred slot.
--
--   local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
--   for _, p in L.pieces() do -- { mesh = "SanctumWall", cf = CFrame, room = "Gallery" }

local L = {}

L.ORIGIN = Vector3.new(1480, 300, 2900) -- the floor's walking surface at the Landing's south edge, centred
L.TILE = 16
L.WALL_H = 22
L.CEIL_T = 3
L.REACH = 760 -- clients build the art within this distance of the middle

-- rooms from south (the well) to north (the heart): tiles wide, tiles deep; `oculus` opens the ceiling to the
-- moon (studs across); corridors of `gap` tiles join each room to the next
L.ROOMS = {
	{ id = "Landing", w = 3, d = 3, oculus = 16, lanterns = 4, set = "SetRotunda" },
	{ id = "Gallery", w = 3, d = 7, lanterns = 8, dark = true, set = "SetBridge" },
	{ id = "Cistern", w = 5, d = 5, lanterns = 8, set = "SetCistern" },
	{ id = "Mirrors", w = 5, d = 5, lanterns = 4, set = "SetMirrors" },
	{ id = "Bloom", w = 5, d = 5, oculus = 32, lanterns = 8, set = "SetBloom" },
	{ id = "Heart", w = 7, d = 7, oculus = 64, lanterns = 8, set = "SetHeart" },
}
L.GAP = 2
-- Rooms with `set` are whole Blender set pieces (tools/blender/room_*.py, "Redesign v2" in DUNGEON.md): one manifest
-- module in Meshes names the stone and glow chunks, the collision boxes and the anchors, all in the room's own
-- frame (origin at the room's south edge, centred, on the floor). The tile kit skips those rooms.

-- room and corridor rectangles in world studs: { id, x0, x1, z0, z1, kind = "room"|"hall", def }
local rects = {}
do
	local z = 0
	for i, r in L.ROOMS do
		local w, d = r.w * L.TILE, r.d * L.TILE
		table.insert(rects, { id = r.id, kind = "room", x0 = -w / 2, x1 = w / 2, z0 = z, z1 = z + d, def = r, index = i })
		z += d
		if i < #L.ROOMS then
			table.insert(rects, {
				id = r.id .. "Hall",
				kind = "hall",
				x0 = -L.TILE / 2,
				x1 = L.TILE / 2,
				z0 = z,
				z1 = z + L.GAP * L.TILE,
			})
			z += L.GAP * L.TILE
		end
	end
	L.LENGTH = z
end
L.rects = rects

function L.room(id: string)
	for _, r in rects do
		if r.id == id then
			return r
		end
	end
	return nil
end

-- world position of a point in sanctum coordinates (x across, y up from the floor, z along)
function L.at(x: number, y: number, z: number): Vector3
	return L.ORIGIN + Vector3.new(x, y, z)
end

function L.centre(id: string): Vector3
	local r = L.room(id)
	return L.at((r.x0 + r.x1) / 2, 0, (r.z0 + r.z1) / 2)
end

-- a stable little hash so every client lays the same tiles the same way
local function hash(a: number, b: number): number
	local h = bit32.bxor(math.floor(a * 7919 + 104729) % 4294967296, math.floor(b * 15485863 + 7) % 4294967296)
	return (h % 1000003) / 1000003
end

local function face(pos: Vector3, inward: Vector3): CFrame
	-- the kit's front faces local -Z (Blender +Y); turn it to face into the room
	return CFrame.lookAt(pos, pos + inward)
end

-- wall panels: mostly ivy (A), some wet-streaked (C); rooms also get the odd moon niche (B)
local function wallKind(x: number, z: number, room: boolean): string
	local h = hash(x + 0.5, z + 0.25)
	if room and h < 0.18 then
		return "SanctumWallB"
	elseif h < 0.5 then
		return "SanctumWallC"
	end
	return "SanctumWall"
end

local cache: { any }? = nil

-- Every piece: { mesh, cf (bottom middle of the piece), room }
function L.pieces(): { any }
	if cache then
		return cache
	end
	local out = {}
	local T = L.TILE
	local function add(mesh: string, cf: CFrame, room: string)
		table.insert(out, { mesh = mesh, cf = cf, room = room })
	end
	for _, r in rects do
		if r.def and r.def.set then
			continue -- a Blender set piece dresses this room
		end
		-- floor: one flagstone tile per cell, turned a random quarter so the joints don't repeat
		for x = r.x0, r.x1 - T, T do
			for z = r.z0, r.z1 - T, T do
				local turn = math.floor(hash(x, z) * 4) * math.pi / 2
				add("SanctumFloor", CFrame.new(L.at(x + T / 2, -1, z + T / 2)) * CFrame.Angles(0, turn, 0), r.id)
			end
		end
		if r.kind == "hall" then
			-- side walls only: the ends open into the rooms' doorways
			for z = r.z0, r.z1 - T, T do
				add(wallKind(r.x0, z, false), face(L.at(r.x0, 0, z + T / 2), Vector3.xAxis), r.id)
				add(wallKind(r.x1, z, false), face(L.at(r.x1, 0, z + T / 2), -Vector3.xAxis), r.id)
			end
		else
			local def = r.def
			local first, last = r.index == 1, r.index == #L.ROOMS
			-- south and north walls: the middle slot is a doorway where a corridor joins (the Landing's south
			-- wall is whole: you come down the well)
			local mid = 0 -- doorways are centred on x = 0
			for _, side in { { z = r.z0, inward = Vector3.zAxis, door = not first }, { z = r.z1, inward = -Vector3.zAxis, door = not last } } do
				for x = r.x0, r.x1 - T, T do
					local cx = x + T / 2
					local pos = L.at(cx, 0, side.z)
					if side.door and math.abs(cx - mid) < 1 then
						add("SanctumArch", face(pos, side.inward), r.id)
					else
						add(wallKind(cx, side.z, true), face(pos, side.inward), r.id)
					end
				end
			end
			for _, side in { { x = r.x0, inward = Vector3.xAxis }, { x = r.x1, inward = -Vector3.xAxis } } do
				for z = r.z0, r.z1 - T, T do
					add(wallKind(side.x, z, true), face(L.at(side.x, 0, z + T / 2), side.inward), r.id)
				end
			end
			-- pillars: the four corners, and every other joint along the walls, never beside a doorway
			local function pillar(x: number, z: number)
				add("SanctumPillar", CFrame.new(L.at(x, 0, z)), r.id)
			end
			pillar(r.x0, r.z0)
			pillar(r.x1, r.z0)
			pillar(r.x0, r.z1)
			pillar(r.x1, r.z1)
			-- joints at odd half-tiles from the middle: +-24, +-56, ... studs (never +-8, beside the doorway)
			local cx, cz = (r.x0 + r.x1) / 2, (r.z0 + r.z1) / 2
			local function every(half: number, fn)
				local k = 1
				while k * T + T / 2 < half - 1 do
					fn(k * T + T / 2)
					fn(-(k * T + T / 2))
					k += 2
				end
			end
			every((r.x1 - r.x0) / 2, function(dx)
				pillar(cx + dx, r.z0)
				pillar(cx + dx, r.z1)
			end)
			every((r.z1 - r.z0) / 2, function(dz)
				pillar(r.x0, cz + dz)
				pillar(r.x1, cz + dz)
			end)
			-- lanterns: free-standing, 5 studs in from the side walls, spaced along the room
			local n = def.lanterns or 0
			local perSide = math.max(1, n // 2)
			for i = 1, perSide do
				local z = r.z0 + (r.z1 - r.z0) * (i - 0.5) / perSide
				for _, sx in { r.x0 + 5, r.x1 - 5 } do
					add("SanctumLantern", face(L.at(sx, 0, z), Vector3.new(-math.sign(sx), 0, 0)), r.id)
				end
			end
		end
	end
	cache = out
	return out
end

-- ceiling slabs (server parts): over each room and corridor, with the oculus left open
function L.ceilings(): { { cf: CFrame, size: Vector3 } }
	local out = {}
	local y = L.WALL_H + L.CEIL_T / 2
	for _, r in rects do
		if r.def and r.def.set then
			continue -- the set piece has its own dome
		end
		local x0, x1, z0, z1 = r.x0 - 1, r.x1 + 1, r.z0 - 1, r.z1 + 1
		local o = r.def and r.def.oculus
		local function slab(a0: number, a1: number, b0: number, b1: number)
			if a1 - a0 > 0.1 and b1 - b0 > 0.1 then
				table.insert(out, {
					cf = CFrame.new(L.at((a0 + a1) / 2, y, (b0 + b1) / 2)),
					size = Vector3.new(a1 - a0, L.CEIL_T, b1 - b0),
				})
			end
		end
		if o then
			local cx, cz = (r.x0 + r.x1) / 2, (r.z0 + r.z1) / 2
			slab(x0, x1, z0, cz - o / 2)
			slab(x0, x1, cz + o / 2, z1)
			slab(x0, cx - o / 2, cz - o / 2, cz + o / 2)
			slab(cx + o / 2, x1, cz - o / 2, cz + o / 2)
		else
			slab(x0, x1, z0, z1)
		end
	end
	return out
end

-- the set pieces: { room, manifest (module name), cf (the room frame) }
function L.sets(): { { room: string, manifest: string, cf: CFrame } }
	local out = {}
	for _, r in rects do
		if r.def and r.def.set then
			table.insert(out, { room = r.id, manifest = r.def.set, cf = CFrame.new(L.at(0, 0, r.z0)) })
		end
	end
	return out
end

-- a set piece's named point in world space (or nil when the room is still tile kit)
function L.anchor(room: string, name: string): Vector3?
	local r = L.room(room)
	if not (r and r.def and r.def.set) then
		return nil
	end
	local meshes = script.Parent:FindFirstChild("Meshes")
	local m = meshes and meshes:FindFirstChild(r.def.set)
	if not m then
		return nil
	end
	local a = (require(m :: ModuleScript) :: any).anchors[name]
	return if a then L.at(0, 0, r.z0) + a else nil
end

-- a room's floor rectangle in world studs, pulled in by `inset` (monster zones use it as their walls)
function L.rect(id: string, inset: number?): { x0: number, x1: number, z0: number, z1: number }?
	local r = L.room(id)
	if not r then
		return nil
	end
	local k = inset or 0
	return { x0 = L.ORIGIN.X + r.x0 + k, x1 = L.ORIGIN.X + r.x1 - k, z0 = L.ORIGIN.Z + r.z0 + k, z1 = L.ORIGIN.Z + r.z1 - k }
end

function L.inside(pos: Vector3, pad: number?): boolean
	local p = pos - L.ORIGIN
	pad = pad or 0
	return p.Y > -40 and p.Y < L.WALL_H + 60 and p.Z > -pad - 4 and p.Z < L.LENGTH + pad + 4
		and math.abs(p.X) < 7 * L.TILE / 2 + pad + 4
end

return L
