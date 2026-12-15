-- Client-owned combat movement. One driver per local character, including recovery.
local RunService = game:GetService("RunService")
local Balance = {}
local active
local falling = Enum.HumanoidStateType.FallingDown
local exempt = {}
for _, name in ipairs({"Swimming","Climbing","Seated","Dead","Physics","PlatformStanding","Ragdoll","FallingDown","GettingUp"}) do
	exempt[Enum.HumanoidStateType[name]] = true
end

local function allowed(root, hum)
	return root.Parent and hum and hum.Parent == root.Parent and hum.Health > 0
		and not root.Anchored and not hum.PlatformStand and not hum.Sit
		and not exempt[hum:GetState()] and not root.Parent:GetAttribute("IntentionalKnockdown")
end

local function release(s)
	if s.drive then
		s.drive:Destroy()
		s.attachment:Destroy()
		s.drive = nil
	end
end

local function finish(s)
	release(s)
	s.connection:Disconnect()
	if s.restore and s.hum.Parent then
		s.hum:SetStateEnabled(falling, true)
	end
	active = nil
end

local function steady(root)
	local spin = root.AssemblyAngularVelocity
	root.AssemblyAngularVelocity = Vector3.new(0, spin.Y, 0)
end

-- Sweep in the physics collision group, ignoring decorative parts and water.
local params = RaycastParams.new()
params.RespectCanCollide = true
params.IgnoreWater = true
params.FilterType = Enum.RaycastFilterType.Exclude
local filtered
local function wall(root, motion, dt)
	if motion.Magnitude < 1 then return end
	if filtered ~= root.Parent then
		filtered = root.Parent
		params.FilterDescendantsInstances = {filtered}
	end
	params.CollisionGroup = root.CollisionGroup
	local radius = math.clamp(root.Size.X * 0.48, 0.35, 1.35)
	local sweep = motion.Unit * (motion.Magnitude * math.min(dt, 0.1) + 0.15)
	for _, height in ipairs({0, -radius * 0.85}) do
		local hit = workspace:Spherecast(root.Position + Vector3.yAxis * height, radius, sweep, params)
		if hit and math.abs(hit.Normal.Y) < 0.55 then
			local normal = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
			if normal:Dot(motion) < -0.5 then return normal end
		end
	end
end

local function slide(root, normal)
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = v - normal * math.min(0, v:Dot(normal))
end

local function begin(root, duration)
	if active then finish(active) end
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if not allowed(root, hum) then return end
	local s = {hum = hum, restore = hum:GetStateEnabled(falling), elapsed = 0, duration = duration}
	active = s
	if s.restore then hum:SetStateEnabled(falling, false) end
	steady(root)
	s.connection = RunService.PreSimulation:Connect(function(dt)
		if not allowed(root, hum) then finish(s) return end
		steady(root)
		if s.drive then
			local v = root.AssemblyLinearVelocity
			local remaining = s.distance - (root.Position - s.origin):Dot(s.dir)
			local blocked = s.elapsed >= 0.035 and v:Dot(s.dir) < s.speed * 0.3
			local normal = wall(root, s.dir * s.speed, dt)
			if normal or blocked or s.elapsed >= duration or remaining <= 0.05 then
				release(s)
				if normal then
					slide(root, normal)
				else
					local m = if blocked then Vector3.zero else hum.MoveDirection * hum.WalkSpeed
					root.AssemblyLinearVelocity = Vector3.new(m.X, v.Y, m.Z)
				end
				s.duration = s.elapsed
			elseif dt > 0 then
				local speed = math.min(s.speed, remaining / dt)
				s.drive.PlaneVelocity = Vector2.new(s.dir.X, s.dir.Z) * speed
			end
		else
			local v = root.AssemblyLinearVelocity
			local flat = Vector3.new(v.X, 0, v.Z)
			if flat.Magnitude > 17 then
				local normal = wall(root, flat, dt)
				if normal then slide(root, normal) end
			end
		end
		s.elapsed += dt
		if not s.drive and s.elapsed >= s.duration + 0.14 then finish(s) end
	end)
	return s
end

function Balance.burst(root, dir, distance, duration)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if duration <= 0 or flat.Magnitude < 0.001 then return end
	local s = begin(root, duration)
	if not s then return end
	if distance < 0.5 then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = v - flat.Unit * math.max(0, v:Dot(flat.Unit))
		s.duration = 0
		return
	end
	s.origin, s.distance, s.dir, s.speed = root.Position, distance, flat.Unit, distance / duration
	local att = Instance.new("Attachment")
	att.Name, att.Parent = "BurstAttachment", root
	local drive = Instance.new("LinearVelocity")
	drive.Name = "CombatBurst"
	drive.Attachment0 = att
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	drive.PrimaryTangentAxis = Vector3.xAxis
	drive.SecondaryTangentAxis = Vector3.zAxis
	drive.PlaneVelocity = Vector2.new(s.dir.X, s.dir.Z) * s.speed
	drive.ForceLimitsEnabled = true
	drive.MaxForce = root.AssemblyMass * math.clamp(s.speed / 0.035, 900, 3500)
	s.attachment, s.drive = att, drive
	drive.Parent = root
end

function Balance.hit(root, push)
	if push.Magnitude <= 0.1 or not begin(root, 0.06) then return end
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = push.Unit * 34 + Vector3.new(0, v.Y, 0)
end

-- Watch the local player across respawns. Ordinary walking needs no queries.
function Balance.watch(player)
	return RunService.PreSimulation:Connect(function(dt)
		if active then return end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local v = root.AssemblyLinearVelocity
		local flat = Vector3.new(v.X, 0, v.Z)
		if flat.Magnitude <= 17 then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not allowed(root, hum) then return end
		local normal = wall(root, flat, dt)
		if normal and begin(root, 0) then slide(root, normal) end
	end)
end

return Balance