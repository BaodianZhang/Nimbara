-- Movement feel (client, own character only). The run/jump/fall clips themselves are Roblox's Rthro
-- set (swapped in by the server's Wardrobe); this layers the weight on top of them:
--   * the body leans into speed and banks into turns, the chest settles back when stopping
--   * landings drop the hips and hunch the chest in proportion to the drop, with a thud and a dust ring
--     tinted by the ground underfoot; big drops shake the camera a little
--   * running feet kick up small puffs of whatever the ground is made of
--   * a soft cloth whoosh on take-off
--   * keep moving and you build into a run: faster, leaning in, the camera widening a little.
--     Attacks, dodges and stopping break it. Moves owns the camera's field of view (run widening
--     plus short kicks from other effects).
-- 2026-12-25 movement pass (the user: "change all the movements"; tools/combat/RESEARCH.md, movement):
--   * gaits: walk -> jog (the run builds in after a moment) -> sprint (hold Shift, or keep the stick
--     pinned for a while): each faster, leaning further in, the view widening
--   * a start ramps up over ~0.22 s instead of snapping to full speed; a stop from speed carries a little
--     momentum for a moment instead of halting dead (both measured: tools/combat/movement_probe notes)
--   * the lean and bank come from the body's actual acceleration (forward/back and sideways, smoothed),
--     the way physics-driven procedural lean works, so strafes, cuts and brakes all tilt the body right
--   * a jump at full speed becomes a long, low leap with the arms swept back
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Moves = {}

local player = Players.LocalPlayer
local ctx

local BASE_FOV = 70
local RUN_AFTER = 0.6 -- seconds of moving before the run starts
local moveTime = 0
local stillTime = 0
local runBlend = 0 -- 0 walking .. 1 running
local bindCount = 0
-- the player's own keys/stick. The Humanoid's MoveDirection also holds the carry steer, so it can't
-- tell a let-go from our own steering; this place has no PlayerModule (the engine runs the controls),
-- so read the keyboard and the gamepad stick directly, and on touch fall back to MoveDirection unless
-- it is still exactly the steer we gave it
local MOVE_KEYS = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right }
local lastSteer: Vector3? = nil
local function rawInput(): number
	if not UserInputService:GetFocusedTextBox() then
		for _, k in MOVE_KEYS do
			if UserInputService:IsKeyDown(k) then
				return 1
			end
		end
	end
	for _, io in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if io.KeyCode == Enum.KeyCode.Thumbstick1 and io.Position.Magnitude > 0.25 then
			return math.min(1, io.Position.Magnitude)
		end
	end
	if UserInputService.TouchEnabled then
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			local md = hum.MoveDirection
			if lastSteer and (md - lastSteer).Magnitude < 1e-3 then
				return 0
			end
			return md.Magnitude
		end
	end
	return 0
end
local sprintBlend = 0 -- 0 .. 1 sprinting (Shift, or a long straight run on a stick)
local SPRINT_BONUS = 5 -- studs/s on top of the run
local LEAP = { dur = 0.6, noIK = true, keys = {
	{ 0, {} },
	{ 0.25, { rp = -0.7, rr = 0.25, re = 0.3, lp = -0.7, lr = 0.25, le = 0.3, wx = -0.18, bx = -0.22, kt = 0.4 }, "out" },
	{ 0.7, { rp = -0.45, re = 0.5, lp = -0.45, le = 0.5, wx = -0.1, bx = -0.12, kt = 0.25 }, "smooth" },
	{ 1, {}, "smooth" },
} }
local kick = 0 -- extra field of view, decays

-- which footstep layer each floor plays (anything else gets just the heel strike)
local M = Enum.Material
local STEP_SURFACE = {
	[M.Grass] = "stepGrass", [M.LeafyGrass] = "stepGrass",
	[M.Ground] = "stepDirt", [M.Mud] = "stepDirt", [M.Sand] = "stepDirt", [M.Snow] = "stepDirt", [M.Salt] = "stepDirt",
	[M.Rock] = "stepStone", [M.Slate] = "stepStone", [M.Cobblestone] = "stepStone", [M.Concrete] = "stepStone",
	[M.Pavement] = "stepStone", [M.Brick] = "stepStone", [M.Basalt] = "stepStone", [M.Limestone] = "stepStone",
	[M.Sandstone] = "stepStone", [M.Marble] = "stepStone", [M.Granite] = "stepStone", [M.SmoothPlastic] = "stepStone",
	[M.Plastic] = "stepStone", [M.Glacier] = "stepStone", [M.Ice] = "stepStone", [M.Metal] = "stepStone",
	[M.Wood] = "stepWood", [M.WoodPlanks] = "stepWood",
}
Moves.running = false

-- break the run (an attack, a dodge): it builds up again after RUN_AFTER of moving
function Moves.breakRun()
	moveTime = 0
end
-- widen the view for a moment (a perfect dodge, a big hit)
-- a short punch-in (negative degrees narrow the view; the killing blow uses it)
function Moves.zoom(degrees: number)
	kick = math.min(kick, degrees)
end

function Moves.kick(degrees: number)
	kick = math.max(kick, degrees)
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true

-- colour and position of the ground under a point, or nil in the air
local function ground(char: Model, at: Vector3, depth: number): (Vector3?, Color3?)
	params.FilterDescendantsInstances = { char, ctx.fxFolder }
	local hit = workspace:Raycast(at, Vector3.new(0, -depth, 0), params)
	if not hit then
		return nil, nil
	end
	local color = Color3.fromRGB(190, 180, 160)
	if hit.Instance == workspace.Terrain then
		local ok, c = pcall(function()
			return workspace.Terrain:GetMaterialColor(hit.Material)
		end)
		if ok then
			color = c
		end
	elseif hit.Instance:IsA("BasePart") then
		color = hit.Instance.Color
	end
	-- dust is the ground's colour, lifted and greyed a little the way loose dirt reads in light
	local h, s, v = color:ToHSV()
	return hit.Position, Color3.fromHSV(h, s * 0.55, math.clamp(v * 1.1 + 0.12, 0, 1))
end

local function dust(pos: Vector3, color: Color3, count: number, spread: number, speed: number, size: number)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(spread, 0.2, spread)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.15, 0))
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = require(script.Parent.FxTextures).uri("smoke_flipbook")
	pe.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	pe.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	pe.Rotation = NumberRange.new(0, 360)
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 0
	pe.LightInfluence = 1
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5),
		NumberSequenceKeypoint.new(0.4, size),
		NumberSequenceKeypoint.new(1, size * 1.4),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.3, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Speed = NumberRange.new(speed * 0.6, speed)
	pe.SpreadAngle = Vector2.new(80, 8)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Acceleration = Vector3.new(0, -2, 0)
	pe.Drag = 4
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-40, 40)
	pe.Shape = Enum.ParticleEmitterShape.Disc
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	pe.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	pe.Rate = 0
	pe.Parent = p
	p.Parent = ctx.fxFolder
	pe:Emit(count)
	Debris:AddItem(p, 1.2)
end

local function bind(char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid
	local root = char:WaitForChild("HumanoidRootPart", 10) :: BasePart
	local lower = char:WaitForChild("LowerTorso", 10)
	local upper = char:WaitForChild("UpperTorso", 10)
	if not (hum and root and lower and upper) then
		return
	end
	local rootJoint = lower:WaitForChild("Root", 5) :: Motor6D
	local waist = upper:WaitForChild("Waist", 5) :: Motor6D
	if not (rootJoint and waist) then
		return
	end

	local minVy = 0
	local dip = 0 -- landing squash, studs, springs back to 0
	local dipVel = 0
	local lean, bank = 0, 0
	local lastYaw = 0
	local prevFlat = Vector3.zero
	local acc = Vector3.zero -- smoothed horizontal acceleration
	local startK = 1 -- 0..1 through the start-up ramp
	local carry, carryT = Vector3.zero, 0 -- momentum kept for a moment after letting go
	local lastMove = Vector3.zero
	local leapBoost, leapAt = 0, 0
	local stepClock = 0
	local footClock = 0
	local baseRoot, baseWaist = CFrame.identity, CFrame.identity
	local wroteRoot, wroteWaist = CFrame.identity, CFrame.identity
	local conns = {}

	table.insert(conns, hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			-- at full speed the jump is a leap: a push along the way you run, arms swept back
			local v = root.AssemblyLinearVelocity
			local f = Vector3.new(v.X, 0, v.Z)
			if f.Magnitude > ctx.Config.RunSpeed - 1.5 then
				-- the Humanoid holds air speed to its WalkSpeed, so the leap raises that until landing
				leapBoost, leapAt = 8, os.clock()
				root.AssemblyLinearVelocity = v + f.Unit * 8
				local ok, Poses = pcall(require, script.Parent.Poses)
				if ok and Poses and not Poses.playing(char) then
					Poses.play(char, LEAP)
				end
			end
			ctx.Sfx.play("jump", root)
			local at, color = ground(char, root.Position, 4)
			if at and color then
				dust(at, color, 5, 2, 5, 1.2)
			end
		elseif new == Enum.HumanoidStateType.Landed then
			local drop = -minVy
			minVy = 0
			if drop < 20 then
				return
			end
			-- an ordinary jump lands at about 50 studs/s: k is 0 there and grows with real drops
			local k = math.clamp((drop - 50) / 80, 0, 1)
			dipVel = -(1.4 + k * 4.5) -- push down; the spring below brings it back
			-- a soft footfall for an ordinary jump, a heavier thud the further you fell
			ctx.Sfx.play("land", root, 0.35 + k * 1.1, 1.25 - k * 0.35)
			ctx.Sfx.play(STEP_SURFACE[hum.FloorMaterial] or "step", root, 0.8 + k)
			if k > 0.5 then
				ctx.Sfx.play("smash", root, k * 0.5, 1.2)
			end
			local at, color = ground(char, root.Position, 5)
			if at and color then
				dust(at, color, math.floor(4 + k * 26), 1.6 + k * 3.4, 5 + k * 14, 1.3 + k * 1.9)
			end
			if k > 0.35 then
				ctx.addShake(0.1 + (k - 0.35) * 0.5)
			end
		end
	end))

	-- the carry has to steer in the render step, right after the control script sets the move: a move
	-- given later in the frame (PreSimulation) is not picked up by the Humanoid this engine version
	bindCount += 1
	local bindName = "NimbaraCarry" .. bindCount
	RunService:BindToRenderStep(bindName, Enum.RenderPriority.Input.Value + 1, function()
		-- start the carry on the very frame the stick or key is let go (else one frame drops to a halt)
		if carryT == 0 and lastMove.Magnitude > 12 and rawInput() < 0.5 and not hum.Sit and hum.FloorMaterial ~= Enum.Material.Air then
			carry = lastMove
			carryT = 0.2
			lastMove = Vector3.zero
		end
		if carry.Magnitude > 2 and rawInput() < 0.5 and hum.Health > 0 then
			local d = carry.Unit
			hum:Move(d)
			lastSteer = hum.MoveDirection
			hum.WalkSpeed = carry.Magnitude
		end
	end)
	table.insert(conns, { Disconnect = function()
		pcall(RunService.UnbindFromRenderStep, RunService, bindName)
	end })

	table.insert(conns, RunService.PreSimulation:Connect(function(dt)
		if not char.Parent or hum.Health <= 0 then
			return
		end
		local vel = root.AssemblyLinearVelocity
		local state = hum:GetState()
		if state == Enum.HumanoidStateType.Freefall then
			minVy = math.min(minVy, vel.Y)
		end
		local flat = Vector3.new(vel.X, 0, vel.Z)
		local speed = flat.Magnitude
		local grounded = hum.FloorMaterial ~= Enum.Material.Air

		-- the run: holding a direction builds into it; it eases in and drops out quicker
		-- (a moment's grace: flicking the stick through the middle doesn't drop the run)
		local input = rawInput()
		if input < 0.5 or hum.Sit then
			stillTime += dt
			if stillTime > 0.15 then
				moveTime = 0
				startK = 0 -- the next start ramps up again
			end
		else
			stillTime = 0
			if grounded then
				moveTime += dt
			end
		end
		local wantRun = if moveTime > RUN_AFTER then 1 else 0
		runBlend += (wantRun - runBlend) * (1 - math.exp(-dt * (if wantRun > runBlend then 5 else 12)))
		-- sprint: Shift while moving, or a long run with the stick pinned (pads and phones)
		local wantSprint = if input > 0.5 and (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or (input > 0.95 and moveTime > 2.2 and UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse)) and not hum:GetAttribute("NoSprint") then 1 else 0
		sprintBlend += (wantSprint - sprintBlend) * (1 - math.exp(-dt * (if wantSprint > sprintBlend then 4 else 10)))
		Moves.running = runBlend > 0.6
		Moves.sprinting = sprintBlend > 0.6
		-- the start-up ramp: 45% of the speed at once, the rest over ~0.22 s (eased)
		if input >= 0.5 then
			startK = math.min(1, startK + dt / 0.22)
		end
		local ramp = 0.45 + 0.55 * (1 - (1 - startK) ^ 2)
		local walk = ctx.Config.WalkSpeed
		local ws = (walk + (ctx.Config.RunSpeed - walk) * runBlend + SPRINT_BONUS * sprintBlend) * ramp
		-- a stop from speed keeps a little momentum: the Humanoid halts dead and overwrites any velocity
		-- set on it, so for ~0.2 s it is steered on along the last heading with a fading speed instead
		-- (the control script sets its move each frame before this runs, so real input always wins)
		if input >= 0.5 then
			if grounded then
				lastMove = flat
			end
			carryT = 0
		elseif carryT == 0 and grounded and lastMove.Magnitude > 12 and not hum.Sit then
			carry = lastMove
			carryT = 0.2
			lastMove = Vector3.zero
		end
		if carryT > 0 and input < 0.5 then
			carryT = math.max(0, carryT - dt)
			carry *= math.exp(-dt * 9)
			if not (carry.Magnitude > 2 and carryT > 0 and grounded) then
				carryT = 0
				carry = Vector3.zero
			end
		elseif input >= 0.5 then
			carry = Vector3.zero
		end
		if leapBoost > 0 then
			if grounded and os.clock() - leapAt > 0.2 then
				leapBoost *= math.exp(-dt * 10) -- landed: ease back to running speed
				if leapBoost < 0.3 then
					leapBoost = 0
				end
			end
			ws += leapBoost
		end
		if carry.Magnitude > 2 then
			ws = carry.Magnitude -- the carry's fading speed holds through this physics step
		end
		if math.abs(hum.WalkSpeed - ws) > 0.05 then
			hum.WalkSpeed = ws
		end
		kick *= math.exp(-dt * 5)
		local cam = workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Custom then
			cam.FieldOfView = BASE_FOV + runBlend * 6 + sprintBlend * 4 + kick
		end

		-- lean forward with speed (relative to the way the body faces), bank into turns
		local look = root.CFrame.LookVector
		local fwd = if speed > 0.1 then flat:Dot(Vector3.new(look.X, 0, look.Z).Unit) / math.max(ctx.Config.WalkSpeed, 1) else 0
		local yaw = math.atan2(-look.X, -look.Z)
		local dYaw = (yaw - lastYaw + math.pi) % (2 * math.pi) - math.pi
		lastYaw = yaw
		local turnRate = if dt > 0 then dYaw / dt else 0
		-- the body's real acceleration, smoothed: forward/back tips the chest, sideways banks the body
		if dt > 0 then
			local raw = (flat - prevFlat) / dt
			if raw.Magnitude > 400 then
				raw = raw.Unit * 400 -- a teleport or a knock: not a lean
			end
			acc = acc:Lerp(raw, 1 - math.exp(-dt * 10))
		end
		prevFlat = flat
		local fl = Vector3.new(look.X, 0, look.Z)
		fl = if fl.Magnitude > 1e-3 then fl.Unit else Vector3.new(0, 0, -1)
		local right = fl:Cross(Vector3.yAxis)
		local fwdAcc, latAcc = acc:Dot(fl), acc:Dot(right)
		local wantLean = if grounded then math.clamp(fwd, -0.5, 1.2) * math.rad(5) + runBlend * math.rad(4) + sprintBlend * math.rad(2.5) + math.clamp(fwdAcc / 90, -1, 1) * math.rad(6) else math.rad(-2)
		local wantBank = if grounded and speed > 3 then math.clamp(-latAcc / 45 + turnRate * 0.035, -1, 1) * math.rad(11) else 0
		local a = 1 - math.exp(-dt * 8)
		lean += (wantLean - lean) * a
		bank += (wantBank - bank) * a

		-- landing spring (critically damped-ish)
		dipVel += (-dip * 120 - dipVel * 16) * dt
		dip += dipVel * dt
		dip = math.clamp(dip, -0.3, 0.08)

		-- layer on top of this frame's animated pose; if the animator left a joint alone this
		-- frame, start from last frame's pose so the offset never stacks up
		local rt, wt = rootJoint.Transform, waist.Transform
		if rt ~= wroteRoot then
			baseRoot = rt
		end
		if wt ~= wroteWaist then
			baseWaist = wt
		end
		wroteRoot = CFrame.new(0, dip * char:GetScale(), 0) * CFrame.Angles(0, 0, bank) * baseRoot
		wroteWaist = CFrame.Angles(-lean + dip * 1.2, 0, 0) * baseWaist
		rootJoint.Transform = wroteRoot
		waist.Transform = wroteWaist

		-- soft footsteps in time with the stride (about 0.31 s a step at a full run)
		if grounded and speed > 3 and state ~= Enum.HumanoidStateType.Jumping then
			footClock += dt * speed / 6.5
			if footClock > 1 then
				footClock = 0
				-- a heel strike, then the surface: grass swishes, dirt crunches, stone clicks
				local v = 0.6 + runBlend * 0.6
				ctx.Sfx.play("step", root, v)
				local surface = STEP_SURFACE[hum.FloorMaterial]
				if surface then
					ctx.Sfx.play(surface, root, v)
				end
			end
		else
			footClock = 0.7 -- the first step after landing or starting comes quickly
		end

		-- running dust at each footfall's rhythm
		if grounded and speed > 11 then
			stepClock += dt * speed / 14
			if stepClock > 0.34 then
				stepClock = 0
				local at, color = ground(char, root.Position, 4)
				if at and color then
					dust(at - flat.Unit * 0.6, color, 2, 1, 2.5, 0.9)
				end
			end
		end
	end))

	hum.Died:Once(function()
		for _, c in conns do
			c:Disconnect()
		end
	end)
	char.AncestryChanged:Connect(function(_, parent)
		if not parent then
			for _, c in conns do
				c:Disconnect()
			end
		end
	end)
end

-- the player is smaller than the world (Config.PlayerScale): start the camera in close to match
local function frameCamera()
	local zoom = ctx.Config and ctx.Config.CameraZoom or 9
	player.CameraMinZoomDistance = zoom
	player.CameraMaxZoomDistance = zoom
	task.wait(0.2)
	player.CameraMinZoomDistance = 2
	player.CameraMaxZoomDistance = 60
end

function Moves.init(c)
	ctx = c
	player.CharacterAdded:Connect(function(char)
		task.spawn(bind, char)
		task.spawn(frameCamera)
	end)
	task.spawn(frameCamera)
	if player.Character then
		task.spawn(bind, player.Character)
	end
end

return Moves
