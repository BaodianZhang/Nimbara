-- Moonstep (client): the Moonbloom's blessing, a power only Moonveil gives (task 021).
-- While the player's MoonstepUntil attribute (server time) is ahead and they are on the island:
--   * in the air, jump again for one soaring leap (a burst of petals under the feet)
--   * hold jump while falling to glide: the fall eases to a slow drift and petals trail behind. A vertical-only
--     LinearVelocity holds the drift (ramping from the entry speed to GLIDE_FALL over GLIDE_EASE seconds), so it
--     is the same at any frame rate; setting the velocity once a frame let gravity win between frames and the
--     "drift" settled near -21 studs/s (found by tools/moonveil2/JumpSim while tuning the Petal Stair)
-- No sound on the leap (jumps are silent in Nimbara). A small timer shows how long the blessing lasts.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local ISLAND_REACH = 520
local LEAP = 44 -- upward speed of the air leap
local GLIDE_FALL = -8.5 -- slowest fall while gliding
local GLIDE_EASE = 0.3 -- seconds to ease from the fall's speed into the drift

local function islandCentre(): Vector3?
	local isl = workspace:FindFirstChild("MoonveilNew")
	local o = isl and isl:GetAttribute("Origin")
	return if typeof(o) == "Vector3" then o else nil
end

local function active(root: BasePart): boolean
	local u = player:GetAttribute("MoonstepUntil")
	if type(u) ~= "number" or workspace:GetServerTimeNow() > u then
		return false
	end
	local c = islandCentre()
	return c ~= nil and ((root.Position - c) * Vector3.new(1, 0, 1)).Magnitude < ISLAND_REACH
end

-- the timer: a crescent and minutes:seconds, bottom centre, fades in and out
local gui = Instance.new("ScreenGui")
gui.Name = "Moonstep"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
label.Position = UDim2.new(0.5, 0, 1, -96)
label.Size = UDim2.fromOffset(190, 30)
label.BackgroundColor3 = Color3.fromRGB(26, 28, 44)
label.BackgroundTransparency = 1
label.TextTransparency = 1
label.TextColor3 = Color3.fromRGB(236, 230, 255)
label.Font = Enum.Font.GothamMedium
label.TextSize = 16
label.Text = ""
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 15)
corner.Parent = label
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(214, 196, 255)
stroke.Transparency = 1
stroke.Parent = label
label.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")
local shown = false
local function show(on: boolean)
	if on == shown then
		return
	end
	shown = on
	local ti = TweenInfo.new(0.6, Enum.EasingStyle.Sine)
	TweenService:Create(label, ti, { TextTransparency = if on then 0 else 1, BackgroundTransparency = if on then 0.35 else 1 }):Play()
	TweenService:Create(stroke, ti, { Transparency = if on then 0.5 else 1 }):Play()
end

local function petalsAt(root: BasePart, n: number)
	local a = Instance.new("Attachment")
	a.Position = Vector3.new(0, -2.6, 0)
	a.Parent = root
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Color = ColorSequence.new(Color3.fromRGB(255, 200, 226), Color3.fromRGB(226, 220, 255))
	e.LightEmission = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	e.Speed = NumberRange.new(5, 11)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(70, 70)
	e.Drag = 3
	e.Acceleration = Vector3.new(0, -3, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-120, 120)
	e.Lifetime = NumberRange.new(0.7, 1.3)
	e.Rate = 0
	e.Parent = a
	e:Emit(n)
	task.delay(1.5, function()
		a:Destroy()
	end)
end

local function bind(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local root = char:WaitForChild("HumanoidRootPart") :: BasePart
	local usedLeap = false
	local airSince = 0
	local released = false -- jump let go since leaving the ground: a held key must not leap by itself
	local trail: ParticleEmitter? = nil
	-- the glide's hold on the fall: vertical only (the Humanoid still steers), strong enough to brake a
	-- long fall; off unless gliding
	local glideAt = Instance.new("Attachment")
	glideAt.Name = "MoonstepGlide"
	glideAt.Parent = root
	local hold = Instance.new("LinearVelocity")
	hold.Name = "MoonstepGlide"
	hold.Attachment0 = glideAt
	hold.RelativeTo = Enum.ActuatorRelativeTo.World
	hold.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	hold.LineDirection = Vector3.new(0, 1, 0)
	hold.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	hold.MaxForce = root.AssemblyMass * workspace.Gravity * 3
	hold.Enabled = false
	hold.Parent = root
	local glideFrom, glideStart = 0, 0
	do
		local a = Instance.new("Attachment")
		a.Name = "MoonstepTrail"
		a.Position = Vector3.new(0, -0.5, 0.6)
		a.Parent = root
		local e = Instance.new("ParticleEmitter")
		e.Texture = SPARK
		e.Color = ColorSequence.new(Color3.fromRGB(255, 210, 232))
		e.LightEmission = 0.5
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0) })
		e.Speed = NumberRange.new(0.5, 1.5)
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Rate = 22
		e.Enabled = false
		e.Parent = a
		trail = e
	end
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed or new == Enum.HumanoidStateType.Running or new == Enum.HumanoidStateType.Swimming then
			usedLeap = false
		end
		if new == Enum.HumanoidStateType.Jumping or (new == Enum.HumanoidStateType.Freefall and os.clock() - airSince > 0.5) then
			airSince = os.clock()
			released = not hum.Jump
		end
	end)
	local conn1 = UserInputService.JumpRequest:Connect(function()
		if usedLeap or hum.Health <= 0 or not active(root) then
			return
		end
		local st = hum:GetState()
		if released and (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping) and os.clock() - airSince > 0.18 then
			usedLeap = true
			hold.Enabled = false -- a leap out of a glide: let go of the fall first
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * 1.08, LEAP, v.Z * 1.08)
			petalsAt(root, 22)
		end
	end)
	local conn2 = RunService.PreSimulation:Connect(function()
		if not char.Parent or hum.Health <= 0 then
			return
		end
		local on = active(root)
		local u = player:GetAttribute("MoonstepUntil")
		if on and type(u) == "number" then
			local left = math.max(0, u - workspace:GetServerTimeNow())
			label.Text = string.format("\u{263E}  Moonstep  %d:%02d", left // 60, left % 60)
		end
		show(on)
		local st = hum:GetState()
		if not hum.Jump and (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping) then
			released = true
		end
		local gliding = false
		if on and hum:GetState() == Enum.HumanoidStateType.Freefall and hum.Jump then
			local vy = root.AssemblyLinearVelocity.Y
			if hold.Enabled or vy < GLIDE_FALL then
				if not hold.Enabled then
					-- ease from the fall's own speed into the drift (quadratic ease-out), so the catch is soft
					glideFrom, glideStart = vy, os.clock()
					hold.MaxForce = root.AssemblyMass * workspace.Gravity * 3
					hold.Enabled = true
				end
				local k = math.clamp((os.clock() - glideStart) / GLIDE_EASE, 0, 1)
				k = 1 - (1 - k) * (1 - k)
				hold.LineVelocity = glideFrom + (GLIDE_FALL - glideFrom) * k
				gliding = true
			end
		end
		if not gliding and hold.Enabled then
			hold.Enabled = false
		end
		if trail then
			trail.Enabled = gliding
		end
	end)
	char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			conn1:Disconnect()
			conn2:Disconnect()
			hold:Destroy()
			glideAt:Destroy()
		end
	end)
end

if player.Character then
	task.spawn(bind, player.Character)
end
player.CharacterAdded:Connect(bind)
