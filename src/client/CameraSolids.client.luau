-- CameraSolids: keeps the camera out of Moonveil's ground, trunks, buildings and rocky underside.
-- Roblox's camera (Popper) only stops at parts that are both collidable and visible. On Moonveil the
-- two are split: the visible ground meshes and tree trunks have collision off, and invisible stand-ins
-- carry it (Safety.GroundTiles_*, Safety.TreePilot.TreeBark); the village buildings, ruins, cave teeth
-- and the island's underside (Undercroft, Underpeak) are art with no collision at all. So the camera
-- slid under the ground, into trunks and walls, and up through the island from below.
-- This pass runs every frame after the camera and the lock-on swing, and pulls the camera in front of
-- the first of those surfaces between the player and the camera, keeping its direction. The art parts
-- carry the CameraSolid tag and sit in the CameraOnly collision group, which collides with nothing and
-- is invisible to every other raycast in the game (see tools/moonveil/MAP-PATCHES.md).
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local ORIGIN = Vector3.new(1480, 184.954, -990.5)
local RANGE = 1150 -- horizontal reach of Moonveil, a little past its rim
local MARGIN = 0.6 -- studs kept between the camera and the surface, so the near plane never cuts into it
local REBUILD = 5 -- seconds between refreshes of the collision folders (they appear with the island)

-- invisible collision that stands in for visible ground and bark (Default group)
local standIns = RaycastParams.new()
standIns.FilterType = Enum.RaycastFilterType.Include
standIns.IgnoreWater = true

-- tagged art (CameraOnly group, collision off)
local art = RaycastParams.new()
art.FilterType = Enum.RaycastFilterType.Include
art.CollisionGroup = "CameraOnly"
art.IgnoreWater = true

local folders = {}
local builtAt = -math.huge
local function rebuild()
	builtAt = os.clock()
	table.clear(folders)
	local island = workspace:FindFirstChild("MoonveilSanctuary")
	local safety = island and island:FindFirstChild("Safety")
	if safety then
		for _, c in safety:GetChildren() do
			if string.sub(c.Name, 1, 12) == "GroundTiles_" then
				table.insert(folders, c)
			end
		end
		local pilot = safety:FindFirstChild("TreePilot")
		local bark = pilot and pilot:FindFirstChild("TreeBark")
		if bark then
			table.insert(folders, bark)
		end
		-- fitted rock collision (FitShell cells); the rocks themselves no longer collide
		local rocks = safety:FindFirstChild("RockShell")
		if rocks then
			table.insert(folders, rocks)
		end
	end
	standIns.FilterDescendantsInstances = folders
end

local tagged = {}
local function retag()
	tagged = CollectionService:GetTagged("CameraSolid")
	art.FilterDescendantsInstances = tagged
end
CollectionService:GetInstanceAddedSignal("CameraSolid"):Connect(retag)
CollectionService:GetInstanceRemovedSignal("CameraSolid"):Connect(retag)
retag()

-- the rebuilt island (MoonveilNew, since 2026-12-25): trunks, boulders, bamboo and the hidden structural parts
-- the Blender props stand on all collide through invisible boxes (the visible models are render-only, built by
-- ForgeDress), so Popper passes straight through them too. Collect those invisible collidable parts once and
-- keep the list current as the island streams in.
local NEW_RANGE = 900
local newIsland: Instance? = nil
local newCentre: Vector3? = nil
local newSolids = {}
local newIndex = {}
local newParams = RaycastParams.new()
newParams.FilterType = Enum.RaycastFilterType.Include
newParams.IgnoreWater = true
local newDirty = false
local function isStandIn(p: Instance): boolean
	-- trunks (stacked short boxes), rocks, walls. Bush boxes (Grass) are lower than the camera ever needs and
	-- would only make it twitch as you walk past
	return p:IsA("BasePart")
		and p.CanCollide
		and p.Transparency >= 0.95
		and p.Material ~= Enum.Material.Grass
		and p.Size.Magnitude > 2.5
end
local function addNew(p: Instance)
	if isStandIn(p) and not newIndex[p] then
		newIndex[p] = true
		table.insert(newSolids, p)
		newDirty = true
	end
end
task.spawn(function()
	local isl = workspace:WaitForChild("MoonveilNew", 60)
	if not isl then
		return
	end
	newIsland = isl
	-- the island's centre on the map: with streaming the model is still empty when this runs, so its pivot
	-- reads as the world origin
	newCentre = Vector3.new(1480, 186, 1000)
	for i, p in isl:GetDescendants() do
		addNew(p)
		if i % 4000 == 0 then
			task.wait()
		end
	end
	isl.DescendantAdded:Connect(addNew)
	isl.DescendantRemoving:Connect(function(p)
		if newIndex[p] then
			newIndex[p] = nil
			local k = table.find(newSolids, p)
			if k then
				table.remove(newSolids, k)
			end
			newDirty = true
		end
	end)
end)

local function stepNew(cam: Camera, focus: Vector3)
	if newDirty then
		newDirty = false
		newParams.FilterDescendantsInstances = newSolids
	end
	local cf = cam.CFrame
	local offset = cf.Position - focus
	local dist = offset.Magnitude
	if dist < 1 or #newSolids == 0 then
		return
	end
	local unit = offset.Unit
	local hit = workspace:Raycast(focus, offset, newParams)
	-- a box touching the focus (standing hard against a trunk or its root flare) is not between you and the
	-- camera: look past it, or the camera would jam into first person
	local start = 0
	while hit and hit.Distance + start < 1.2 and start < dist do
		start += hit.Distance + 0.6
		hit = workspace:Raycast(focus + unit * start, unit * (dist - start), newParams)
	end
	if hit then
		local d = math.max(1.2, start + hit.Distance - MARGIN)
		cam.CFrame = cf.Rotation + (focus + unit * d)
	end
end

local function step()
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local focus = cam.Focus.Position
	if newIsland and newIsland.Parent and newCentre and ((focus - newCentre) * Vector3.new(1, 0, 1)).Magnitude < NEW_RANGE then
		stepNew(cam, focus)
		return
	end
	if ((focus - ORIGIN) * Vector3.new(1, 0, 1)).Magnitude > RANGE then
		return
	end
	if os.clock() - builtAt > REBUILD then
		rebuild()
	end
	if #folders == 0 and #tagged == 0 then
		return
	end
	local cf = cam.CFrame
	local offset = cf.Position - focus
	local dist = offset.Magnitude
	if dist < 1 then
		return -- first person
	end
	local hit = if #folders > 0 then workspace:Raycast(focus, offset, standIns) else nil
	local hit2 = if #tagged > 0 then workspace:Raycast(focus, offset, art) else nil
	if hit2 and (not hit or hit2.Distance < hit.Distance) then
		hit = hit2
	end
	if hit then
		local d = math.max(0.5, hit.Distance - MARGIN)
		cam.CFrame = cf.Rotation + (focus + offset.Unit * d)
	end
end

-- after the camera (Camera) and the lock-on swing (Camera + 1)
RunService:BindToRenderStep("NimbaraCameraSolids", Enum.RenderPriority.Camera.Value + 2, step)
