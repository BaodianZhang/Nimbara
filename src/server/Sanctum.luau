-- Sanctum (server): the Moonwell Sanctum's body (tools/moonveil2/DUNGEON.md, milestone 2).
--
-- Builds the solid sanctum from SanctumLayout: invisible collision boxes for every Blender piece (the boxes each
-- piece's script exported, FitChecked against its mesh), one floor slab per room and corridor, and the dark stone
-- ceilings with their moon openings. The art itself is client-only (SanctumArt). Only on the Moonveil server.
--
-- Monsters inside find their footing on the sanctum floor (Combat's Moonveil ground hooks are wrapped).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)
local Combat = require(script.Parent.Combat)

local Sanctum = {}

local folder: Folder
local solid: Folder
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.RespectCanCollide = true

local CEILING = Color3.fromRGB(46, 48, 66)

local function build()
	folder = Instance.new("Folder")
	folder.Name = "Sanctum"
	solid = Instance.new("Folder")
	solid.Name = "Solid"
	solid.Parent = folder
	-- the pieces' own collision (floor tiles are covered by the slabs below)
	local meshes = ReplicatedStorage.Nimbara.Meshes
	local data = {}
	for _, p in L.pieces() do
		if p.mesh ~= "SanctumFloor" then
			local d = data[p.mesh]
			if not d then
				d = require(meshes:FindFirstChild(p.mesh) :: ModuleScript)
				data[p.mesh] = d
			end
			local f = BM.collision(d, p.cf, solid)
			f.Name = p.mesh
			f:SetAttribute("Room", p.room)
		end
	end
	-- floors: one slab per room and corridor, reaching under the walls (a set piece brings its own floor, which
	-- need not be flat: the Bridge of Lanterns' water garden lies 4 studs under its deck)
	local floors = {}
	for _, r in L.rects do
		if r.def and r.def.set then
			continue
		end
		local s = Instance.new("Part")
		s.Name = "Floor_" .. r.id
		s.Anchored = true
		s.Transparency = 1
		s.CastShadow = false
		s.CanTouch = false
		s.Size = Vector3.new(r.x1 - r.x0 + 2, 1, r.z1 - r.z0 + 2)
		s.CFrame = CFrame.new(L.at((r.x0 + r.x1) / 2, -0.5, (r.z0 + r.z1) / 2))
		s.Parent = solid
		table.insert(floors, s)
	end
	-- Blender set pieces (whole rooms): their own collision boxes, which monsters may also stand on
	for _, st in L.sets() do
		local man = require(meshes:FindFirstChild(st.manifest) :: ModuleScript) :: any
		local f = BM.collision({ name = st.manifest, boxes = man.boxes }, st.cf, solid)
		f:SetAttribute("Room", st.room)
		for _, b in f:GetChildren() do
			table.insert(floors, b)
		end
	end
	-- ceilings: dark stone, solid, with the moon openings left clear
	for i, c in L.ceilings() do
		local s = Instance.new("Part")
		s.Name = "Ceiling"
		s.Anchored = true
		s.Material = Enum.Material.Slate
		s.Color = CEILING
		s.CanTouch = false
		s.Size = c.size
		s.CFrame = c.cf
		s.Parent = folder
	end
	folder.Parent = workspace
	rayParams.FilterDescendantsInstances = floors -- monsters stand on the floor, never on a lantern
end

-- where a player lands at the start of a run (and where the exit stone sends nobody: that is the island)
function Sanctum.landing(): CFrame
	local r = L.room("Landing")
	local spawn = L.anchor("Landing", "Spawn")
	if spawn then
		return CFrame.new(spawn + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0)
	end
	return CFrame.new(L.at(0, 4, (r.z0 + r.z1) / 2 - 6)) * CFrame.Angles(0, math.pi, 0)
end

function Sanctum.enter(player: Player): boolean
	local char = player.Character
	if not char then
		return false
	end
	char:PivotTo(Sanctum.landing())
	return true
end

function Sanctum.inside(pos: Vector3): boolean
	return L.inside(pos)
end

function Sanctum.init(hosted: boolean)
	if not hosted then
		return
	end
	build()
	-- monsters in the sanctum stand on its floor, not on the island far above it
	local prevOn, prevGround = Combat.onMoonveil, Combat.MoonveilGround
	Combat.onMoonveil = function(p: Vector3): boolean
		if L.inside(p) then
			return true
		end
		return prevOn ~= nil and prevOn(p)
	end
	Combat.MoonveilGround = function(p: Vector3): Vector3?
		if L.inside(p) then
			local hit = workspace:Raycast(Vector3.new(p.X, L.ORIGIN.Y + 12, p.Z), Vector3.new(0, -30, 0), rayParams)
			return if hit then hit.Position else Vector3.new(p.X, L.ORIGIN.Y, p.Z)
		end
		return if prevGround then prevGround(p) else nil
	end
end

return Sanctum
