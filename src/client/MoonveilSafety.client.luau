-- MoonveilSafety: keeps players on Moonveil's walkable ground.
--  * Steep rock (cliffs, the rim boulders, mountain faces) can't be walked up: the character slides
--    off anything steeper than CLIMB_LIMIT degrees while on the island, and gets its usual limit back
--    when it leaves.
--  * Remembers the last spot where the player stood on safe ground and puts them back there if they get
--    wedged in a crack between rocks (falling but not moving, or pushing without getting anywhere while
--    not on proper ground) or drop below the island. Safe ground: gentle island ground (art, its Safety
--    floors and skins) or solid Terrain (the grotto's slate), never water, the rim or the notch walls, with
--    footing under the feet around the root and room to stand. The spot is checked again before use; if it
--    is gone, or rescues keep repeating, the server-checked arrival point (workspace MoonveilSafePoint) is
--    used. The server (Moonveil.luau) has its own backstop further down.
--  * No stuck rescues while swimming, climbing or seated. A teleport (travel, the crossing, respawn) resets
--    the stuck timers, holds the character still (up to 5 s) until the ground under it has streamed in, and
--    makes the arrival spot the rescue point until the player has stood somewhere safe there. Coming into
--    range (the first trip here, a new character) counts as a teleport.
-- Since 2026-12-25 Moonveil is the rebuilt island (Workspace.MoonveilNew): Terrain ground plus its structures. Trees,
-- plants and lotus pads are never safe ground.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local ORIGIN = Vector3.new(1480, 185, 1000) -- MoonveilSpec.origin
local RANGE = 470 -- horizontal reach (server Moonveil.REACH)
local CLIMB_LIMIT = 46 -- degrees; the default is 89
local SAFE_SLOPE = math.cos(math.rad(38)) -- ground this flat counts as a safe place to stand
local FLOOR_Y = ORIGIN.Y - 50 -- below every walkable surface (the lowest, the lake and pool beds, are near -12);
-- above Config.CloudSeaY (110), where players are sent home
local STEEP = math.cos(math.rad(CLIMB_LIMIT)) -- ground steeper than this can't hold anyone up
local WARP = 40 -- a move this far in one frame is a teleport, not walking or falling

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = true
rp.IgnoreWater = true -- wading: judge the bed under the water (swimming itself is skipped below)

local savedSlope: number? = nil
local humanoidOf: Humanoid? = nil
local lastSafe: CFrame? = nil
local safeTimer, stuckAir, stuckPush, grace = 0, 0, 0, 0
local pushFrom: Vector3? = nil
local lastPos: Vector3? = nil
local rescues: { number } = {}
local warpedTo: CFrame? = nil -- where the last teleport put us: the rescue spot until we've stood somewhere
local holdUntil = 0 -- after a teleport: keep still until the ground under us has streamed in
local held: BasePart? = nil

local function leave()
	if humanoidOf and savedSlope and humanoidOf.Parent then
		humanoidOf.MaxSlopeAngle = savedSlope
	end
	if held and held.Parent then
		held.Anchored = false
	end
	humanoidOf, savedSlope, lastSafe, lastPos, warpedTo, held = nil, nil, nil, nil, nil, nil
	stuckAir, stuckPush, pushFrom, holdUntil = 0, 0, nil, 0
	table.clear(rescues)
end

local function cast(from: Vector3, dir: Vector3, char: Model): RaycastResult?
	rp.FilterDescendantsInstances = { char }
	return workspace:Raycast(from, dir, rp)
end

-- ground a player may be put back on: gentle, island art / its Safety parts or solid Terrain, not water,
-- not the rim wall or a notch wall
local function safeGround(hit: RaycastResult?, island: Instance): boolean
	if not hit or hit.Normal.Y < SAFE_SLOPE or hit.Material == Enum.Material.Water then
		return false
	end
	local inst = hit.Instance
	if inst == workspace.Terrain then
		return true
	end
	-- the Moongate's dais (server Moongate) is island ground too
	local gates = workspace:FindFirstChild("Moongate")
	if not (inst:IsDescendantOf(island) or (gates and inst:IsDescendantOf(gates))) then
		return false
	end
	for _, name in { "Trees", "Plants", "Lotus" } do
		local m = island:FindFirstChild(name)
		if m and inst:IsDescendantOf(m) then
			return false -- up in a tree, on a bush or a lily pad
		end
	end
	return true
end

-- how many of four probes a stud around the root find ground the feet can stand on
local function footing(at: Vector3, char: Model): number
	local feet = 0
	for _, d in { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) } do
		local side = cast(at + d + Vector3.new(0, 1.5, 0), Vector3.new(0, -3.5, 0), char)
		if side and side.Normal.Y >= STEEP and side.Material ~= Enum.Material.Water then
			feet += 1
		end
	end
	return feet
end

-- the spot under `at` is safe: safe ground under it, footing a stud to each side, room to stand above
local function standable(at: Vector3, char: Model, island: Instance): boolean
	local hit = cast(at + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0), char)
	if not safeGround(hit, island) then
		return false
	end
	local base = (hit :: RaycastResult).Position
	if footing(base, char) < 3 then
		return false
	end
	return cast(base + Vector3.new(0, 0.2, 0), Vector3.new(0, 4, 0), char) == nil
end

local function putBack(root: BasePart, char: Model, island: Instance, why: string)
	local now = os.clock()
	table.insert(rescues, now)
	while rescues[1] and now - rescues[1] > 20 do -- 3 rescues in 20 s: the spot is no good, use the fallback
		table.remove(rescues, 1)
	end
	local to: CFrame? = nil
	-- the remembered spot, if it still holds up and we aren't bouncing back to it over and over
	if lastSafe and #rescues < 3 and standable(lastSafe.Position, char, island) then
		to = lastSafe
	elseif warpedTo and #rescues < 3 then
		to = warpedTo -- just arrived and fell: back to the arrival spot (the ground there loads meanwhile)
		holdUntil = os.clock() + 5
	else
		local fallback = workspace:GetAttribute("MoonveilSafePoint")
		if typeof(fallback) == "Vector3" then
			to = CFrame.new(fallback + Vector3.new(0, 0.5, 0)) * root.CFrame.Rotation
			lastSafe = nil
		end
	end
	if not to then
		return
	end
	-- for playtests: how many rescues, and the last one's cause and destination
	char:SetAttribute("MoonveilRescues", (char:GetAttribute("MoonveilRescues") or 0) + 1)
	char:SetAttribute("MoonveilRescue", why .. " -> " .. (if to == lastSafe then "last safe" elseif to == warpedTo then "arrival spot" else "fallback"))
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = to + Vector3.new(0, 3, 0)
	stuckAir, stuckPush, pushFrom = 0, 0, nil
	grace = 1.5
	lastPos = root.Position
end

RunService.Heartbeat:Connect(function(dt)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local island = workspace:FindFirstChild("MoonveilNew")
	if not (char and root and hum and island) or hum.Health <= 0 then
		if humanoidOf then
			leave()
		end
		return
	end
	-- horizontal reach: dropping below the island never counts as leaving it
	if ((root.Position - ORIGIN) * Vector3.new(1, 0, 1)).Magnitude > RANGE then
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

	-- teleported (travel, a crossing, a respawn on the island): start the stuck checks over; the spot we
	-- left is somewhere else now, so the arrival spot stands in for it until we've stood somewhere here.
	-- No lastPos means we've only just come into range (travel from another island, a new character):
	-- that is an arrival too, or the first trip here would skip the wait for the ground to load.
	if not lastPos or (root.Position - lastPos).Magnitude > WARP then
		stuckAir, stuckPush, pushFrom = 0, 0, nil
		grace = 1.0
		lastSafe = nil
		warpedTo = root.CFrame
		holdUntil = os.clock() + 5
	end
	lastPos = root.Position
	grace = math.max(0, grace - dt)

	-- hold still over ground that hasn't streamed in yet (at most 5 s), so we don't drop through it
	if os.clock() < holdUntil then
		local below = cast(root.Position, Vector3.new(0, -60, 0), char)
		if not below then
			if not root.Anchored then
				root.Anchored = true
				held = root
			end
			stuckAir, stuckPush, pushFrom = 0, 0, nil
			return
		end
		holdUntil = 0
	end
	if held then
		if held.Parent then
			held.Anchored = false
		end
		held = nil
	end

	-- fell below the island (or through a gap we missed): straight back
	if root.Position.Y < FLOOR_Y then
		putBack(root, char, island, "fell")
		return
	end

	local state = hum:GetState()
	local busy = state == Enum.HumanoidStateType.Swimming
		or state == Enum.HumanoidStateType.Climbing
		or state == Enum.HumanoidStateType.Seated
		or hum.Sit
	local hit = cast(root.Position, Vector3.new(0, -7, 0), char)
	local onFloor = hum.FloorMaterial ~= Enum.Material.Air
	local gentle = safeGround(hit, island)

	safeTimer -= dt
	if onFloor and gentle and not busy and safeTimer <= 0 then
		safeTimer = 0.4
		if standable(root.Position, char, island) then
			lastSafe = CFrame.new(root.Position) * root.CFrame.Rotation
			warpedTo = nil
		end
	end

	if busy or grace > 0 then
		stuckAir, stuckPush, pushFrom = 0, 0, nil
		return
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
	-- or pushing on the stick for a while without moving, while not on proper ground (standing at a wall or a
	-- ledge's edge with solid footing isn't stuck: the root ray can miss the ground right at an edge)
	if hum.MoveDirection.Magnitude > 0.5 and not gentle and not (onFloor and footing(root.Position - Vector3.new(0, 1.5, 0), char) >= 2) then
		pushFrom = pushFrom or root.Position
		stuckPush += dt
		if (root.Position - pushFrom).Magnitude > 3 then
			pushFrom, stuckPush = root.Position, 0
		end
	else
		pushFrom, stuckPush = nil, 0
	end
	if stuckAir > 1.2 or stuckPush > 2.5 then
		putBack(root, char, island, if stuckAir > 1.2 then "wedged" else "pushing")
	end
end)
