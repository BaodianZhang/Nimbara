-- AnimHarness (Studio dev tool, not part of the game): paste into a ModuleScript in
-- ReplicatedStorage during a playtest to bake an AnimLib move, freeze it at any time and frame it
-- with a fixed camera for screenshots. Needs the sword drawn once before setup().
local H = {}
local Players = game:GetService("Players")
local RS = game:GetService("RunService")
local plr = Players.LocalPlayer
local AnimLib = require(game.ReplicatedStorage.Nimbara.AnimLib)
H.AnimLib = AnimLib
local current
function H.setup()
	plr:SetAttribute("Drawn", false) -- stop the held stance writing over the arms (local only)
	local char = plr.Character
	char.HumanoidRootPart.Anchored = true
	H.rig = AnimLib.rig(char)
	return H.rig ~= nil
end
function H.view(kind, dist, height)
	local char = plr.Character
	local hrp = char.HumanoidRootPart.CFrame
	local s = char:GetScale()
	dist = (dist or 9) * s
	local offs = {
		side = hrp.RightVector * dist,
		left = -hrp.RightVector * dist,
		front = hrp.LookVector * dist + hrp.RightVector * dist * 0.35,
		fl = (hrp.LookVector - hrp.RightVector).Unit * dist,
		back = (-hrp.LookVector + hrp.RightVector * 0.4).Unit * dist,
		top = Vector3.new(0, dist * 1.2, 0) + hrp.LookVector * dist * 0.4,
	}
	local camPos = hrp.Position + offs[kind] + Vector3.new(0, (height or 1) * s, 0)
	local cam = workspace.CurrentCamera
	pcall(function() RS:UnbindFromRenderStep("ShotCam") end)
	RS:BindToRenderStep("ShotCam", Enum.RenderPriority.Last.Value, function()
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(camPos, hrp.Position + Vector3.new(0, 0.6 * s, 0))
	end)
end
-- bake a move (name from the library, or a move table) and freeze it at time t
function H.show(move, t, upper)
	local char = plr.Character
	local animator = char.Humanoid.Animator
	local name = "harness"
	if type(move) == "string" then
		name = move
	else
		AnimLib.MOVES.harness = move
	end
	local ks = AnimLib.bake(name, H.rig, upper)
	local id = game:GetService("AnimationClipProvider"):RegisterAnimationClip(ks)
	if current then current:Stop(0) end
	local a = Instance.new("Animation")
	a.AnimationId = id
	current = animator:LoadAnimation(a)
	current:Play(0)
	current:AdjustSpeed(0)
	current.TimePosition = t
	return current
end
function H.play(move, speed)
	local tr = H.show(move, 0)
	tr:AdjustSpeed(speed or 1)
	return tr
end
function H.stop()
	if current then current:Stop(0) end
	pcall(function() RS:UnbindFromRenderStep("ShotCam") end)
	local char = plr.Character
	char.HumanoidRootPart.Anchored = false
	plr:SetAttribute("Drawn", nil)
end
return H
