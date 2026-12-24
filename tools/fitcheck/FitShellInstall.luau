-- FitShellInstall: puts fitshell.py cells (uploaded as a Model asset) under their meshes as invisible collision.
-- Studio tool (installed as ServerStorage.NimbaraDev.FitShellInstall). Edit mode.
--
--   local FSI = require(FitShellInstall)
--   FSI.install(model, island, folder, opts) -- model = InsertService:LoadAsset(id); cells named <Part>_<T|S>xx_yy_zz
--                                           -- opts.ground = {Instance}: cells wholly below that ground are dropped
--   FSI.remove(part)                        -- rollback one mesh: deletes its cells, restores its CanCollide
--
-- Each cell keeps the position the importer gave it relative to the model origin, which is (-cx, cy, -cz) of the
-- manifest centre, i.e. its offset in the mesh's own frame: cell.CFrame = part.CFrame * CFrame.new(cellPos).
-- The mesh keeps CanQuery (raycasts for art probes still see it) but stops colliding; attribute OrigCanCollide
-- records the old value and an ObjectValue "FitShell" points at its cells (FitCheck reads it).
local FSI = {}

function FSI.install(
	model: Instance,
	island: Instance,
	folder: Instance,
	opts: { only: { [string]: boolean }?, ground: { Instance }? }?
)
	local o = opts or {}
	local placed, parts, missing, buried = 0, 0, {}, 0
	local gp: RaycastParams? = nil
	if o.ground then
		gp = RaycastParams.new()
		gp.FilterType = Enum.RaycastFilterType.Include
		gp.FilterDescendantsInstances = o.ground
	end
	-- a cell whose top is more than a stud below the ground at its centre and all four corners is never touched
	local function underGround(c: BasePart): boolean
		if not gp then
			return false
		end
		local h = c.Size / 2
		local top = c.Position.Y + h.Y
		for _, f in { { 0, 0 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
			local x, z = c.Position.X + h.X * f[1], c.Position.Z + h.Z * f[2]
			local g = workspace:Raycast(Vector3.new(x, top + 600, z), Vector3.new(0, -600, 0), gp)
			if not g or g.Position.Y < top + 1 then
				return false
			end
		end
		return true
	end
	local byPart: { [string]: { MeshPart } } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			local owner = d.Name:match("^(.-)_[TS]%d+_%d+_%d+$")
			if owner and (not o.only or o.only[owner]) then
				byPart[owner] = byPart[owner] or {}
				table.insert(byPart[owner], d)
			end
		end
	end
	for owner, cells in byPart do
		local part = island:FindFirstChild(owner)
		if not (part and part:IsA("BasePart")) then
			table.insert(missing, owner)
			continue
		end
		local sub = folder:FindFirstChild(owner)
		if sub then
			sub:Destroy()
		end
		sub = Instance.new("Folder")
		sub.Name = owner
		sub.Parent = folder
		for _, c in cells do
			local offset = c.Position
			c.Anchored = true
			c.CFrame = part.CFrame * CFrame.new(offset)
			c.Transparency = 1
			c.CastShadow = false
			c.CanCollide = true
			c.CanQuery = true
			c.CanTouch = false
			c.Material = Enum.Material.Rock
			if underGround(c) then
				c:Destroy()
				buried += 1
				continue
			end
			c.Parent = sub
			-- set after parenting: on an unparented imported MeshPart the change is silently dropped
			c.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
			placed += 1
		end
		if part:GetAttribute("OrigCanCollide") == nil then
			part:SetAttribute("OrigCanCollide", part.CanCollide)
		end
		part.CanCollide = false
		local ref = part:FindFirstChild("FitShell") or Instance.new("ObjectValue")
		ref.Name = "FitShell"
		ref.Value = sub
		ref.Parent = part
		parts += 1
	end
	return placed, parts, missing, buried
end

function FSI.remove(part: BasePart)
	local ref = part:FindFirstChild("FitShell")
	if ref then
		if ref.Value then
			ref.Value:Destroy()
		end
		ref:Destroy()
	end
	local orig = part:GetAttribute("OrigCanCollide")
	if orig ~= nil then
		part.CanCollide = orig
		part:SetAttribute("OrigCanCollide", nil)
	end
end

return FSI
