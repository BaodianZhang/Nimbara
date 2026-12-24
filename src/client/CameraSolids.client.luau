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

local function step()
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local focus = cam.Focus.Position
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
