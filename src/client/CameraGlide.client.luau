-- CameraGlide (client): on Moonveil the camera glides after you instead of being bolted to you (task 019).
-- After Roblox's camera has placed itself (RenderPriority Camera), the point it follows is eased: quickly across
-- the ground (HTAU) and softer up and down (VTAU), so jumps, steps and stairs read as a smooth glide, not a bob.
-- Only the camera's position moves by that small lag; where it looks stays exactly where you turned it, so
-- aiming never feels late. A jump in the focus of more than SNAP studs (a teleport, a respawn) is taken at once.
-- Runs before the lock-on swing (Camera + 1) and CameraSolids (Camera + 2), which still keeps the camera out of
-- the ground and trunks. Off in first person and for scripted cameras. workspace attribute CameraGlideOff stops it.

local RunService = game:GetService("RunService")

local HTAU, VTAU = 0.06, 0.14
local SNAP = 8
local RANGE = 900 -- studs from the new island's centre, for Studio's combined mode

local island: Instance? = nil
local centre: Vector3? = nil
local smooth: Vector3? = nil

task.spawn(function()
	island = workspace:WaitForChild("MoonveilNew", 60)
	if island and island:IsA("Model") then
		centre = island:GetPivot().Position
	elseif island then
		local a = island:FindFirstChild("ArrivalCircle", true)
		centre = if a and a:IsA("BasePart") then a.Position elseif a and a:IsA("Model") then a:GetPivot().Position else nil
	end
end)

local function onMoonveil(focus: Vector3): boolean
	if workspace:GetAttribute("MoonveilSky") then
		return true
	end
	return centre ~= nil and ((focus - centre :: Vector3) * Vector3.new(1, 0, 1)).Magnitude < RANGE
end

RunService:BindToRenderStep("NimbaraCameraGlide", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local cam = workspace.CurrentCamera
	if not cam or cam.CameraType ~= Enum.CameraType.Custom or workspace:GetAttribute("CameraGlideOff") then
		smooth = nil
		return
	end
	local focus = cam.Focus.Position
	if (cam.CFrame.Position - focus).Magnitude < 1 or not onMoonveil(focus) then
		smooth = nil -- first person, or elsewhere
		return
	end
	if not smooth or (focus - smooth).Magnitude > SNAP then
		smooth = focus
		return
	end
	local s = smooth :: Vector3
	local kh = 1 - math.exp(-dt / HTAU)
	local kv = 1 - math.exp(-dt / VTAU)
	s = Vector3.new(s.X + (focus.X - s.X) * kh, s.Y + (focus.Y - s.Y) * kv, s.Z + (focus.Z - s.Z) * kh)
	smooth = s
	cam.CFrame = cam.CFrame + (s - focus)
end)
