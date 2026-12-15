-- MoonveilSafety: keeps players on Moonveil's walkable ground.
--  * Steep rock (cliffs, the rim boulders, mountain faces) can't be walked up: the character slides
--    off anything steeper than CLIMB_LIMIT degrees while on the island, and gets its usual limit back
--    when it leaves.
--  * Remembers the last spot where the player stood on gentle ground, and puts them back there if
--    they get wedged in a crack between rocks (falling but not moving, or pushing without getting
--    anywhere while not on proper ground) or drop below the island.
-- The invisible lake bed and rim wall themselves are place parts (Workspace.MoonveilSanctuary.Safety,
-- built by tools/moonveil/Fix-Moonveil-Ground.luau).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local ORIGIN = Vector3.new(1480, 184.954, -990.5)
local RANGE = 1050 -- same reach the other Moonveil client scripts use
local CLIMB_LIMIT = 46 -- degrees; the default is 89
local SAFE_SLOPE = math.cos(math.rad(38)) -- ground this flat counts as a safe place to stand
local FLOOR_Y = ORIGIN.Y - 75 -- below every walkable surface on the island
local STEEP = math.cos(math.rad(CLIMB_LIMIT)) -- ground steeper than this can't hold anyone up

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = true

local savedSlope: number? = nil
local humanoidOf: Humanoid? = nil
local lastSafe: CFrame? = nil
local safeTimer, stuckAir, stuckPush = 0, 0, 0
local pushFrom: Vector3? = nil

local function leave()
	if humanoidOf and savedSlope and humanoidOf.Parent then
		humanoidOf.MaxSlopeAngle = savedSlope
	end
	humanoidOf, savedSlope, lastSafe = nil, nil, nil
	stuckAir, stuckPush, pushFrom = 0, 0, nil
end

local function groundUnder(root: BasePart, char: Model): RaycastResult?
	rp.FilterDescendantsInstances = { char }
	return workspace:Raycast(root.Position, Vector3.new(0, -7, 0), rp)
end

local function putBack(root: BasePart)
	if not lastSafe then
		return
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = lastSafe + Vector3.new(0, 3, 0)
	stuckAir, stuckPush, pushFrom = 0, 0, nil
end

RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local island = workspace:FindFirstChild("MoonveilSanctuary")
	if not (root and hum and island) or hum.Health <= 0 or (root.Position - ORIGIN).Magnitude > RANGE then
		if humanoidOf then
			leave()
		end
		return
	end
	if humanoidOf ~= hum then
		leave()
		humanoidOf, savedSlope = hum, hum.MaxSlopeAngle
	end
	hum.MaxSlopeAngle = CLIMB_LIMIT

	-- fell below the island (or through a gap we missed): straight back
	if root.Position.Y < FLOOR_Y then
		putBack(root)
		return
	end

	local hit = groundUnder(root, char)
	local onFloor = hum.FloorMaterial ~= Enum.Material.Air
	local gentle = hit ~= nil and hit.Normal.Y >= SAFE_SLOPE and hit.Instance:IsDescendantOf(island)

	safeTimer -= dt
	if onFloor and gentle and safeTimer <= 0 then
		safeTimer = 0.4
		lastSafe = CFrame.new(root.Position) * root.CFrame.Rotation
	end

	-- wedged in a crack: "falling", or propped up on rock too steep to stand on, for a while but
	-- going nowhere
	local v = root.AssemblyLinearVelocity
	local propped = onFloor and hit ~= nil and hit.Normal.Y < STEEP
	if (not onFloor or propped) and v.Magnitude < 2.5 then
		stuckAir += dt
	else
		stuckAir = 0
	end
	-- or pushing on the stick for a while without moving, while not on proper ground
	if hum.MoveDirection.Magnitude > 0.5 and not gentle then
		pushFrom = pushFrom or root.Position
		stuckPush += dt
		if (root.Position - pushFrom).Magnitude > 3 then
			pushFrom, stuckPush = root.Position, 0
		end
	else
		pushFrom, stuckPush = nil, 0
	end
	if stuckAir > 1.2 or stuckPush > 2.5 then
		putBack(root)
	end
end)
