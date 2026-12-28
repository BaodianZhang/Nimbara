--!strict
-- MoveGuard: a lenient server-side check against speed, teleport and fly hacks. Characters move on the
-- player's own device, so the server watches where each one actually goes and, when a move is clearly
-- impossible, puts the character back where it last stood legitimately. It never kicks and never
-- punishes: an honest player should never notice it. Every catch is logged and counted on the player
-- ("MoveGuardCatches") so a pattern can be looked into.
--
-- Leniency, so normal play is never caught:
--  * a distance budget refills at FAST studs a second, with a BURST bank on top for dodges, dashes,
--    leaps and the ultimate's landing;
--  * the server's own teleports reset the baseline (any CFrame the server sets on the root fires its
--    changed signal; physics coming in from the client does not), and MoveGuard.allow() opens a window
--    for anything else;
--  * a jump back to a spot the player stood on in the last minute (the client's fall rescue) or to the
--    island's safe point is allowed;
--  * falling is never limited; only rising or hanging high in the air with nothing below is.
--  * seated players (boats, rides) are skipped.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MoveGuard = {}

local STEP = 0.25 -- seconds between samples
local FAST = 46 -- studs/s of horizontal travel the budget refills at (running is ~21, with boosts ~30)
local BURST = 130 -- studs of extra travel banked for dodges, dashes and leaps
local AIR_LIMIT = 4 -- seconds hanging in the air with no ground under you and not falling
local HISTORY = 60 -- seconds of grounded spots remembered for "back to where you were" moves

type Track = {
	last: Vector3,
	prev: Vector3, -- the sample before last: a wall check spans both, so a sample that lands inside a wall still counts
	good: CFrame, -- the last legitimate place, to put the character back to
	goodPrev: CFrame, -- the one before it (a wall catch goes back here: the latest may already be inside the wall)
	bank: number,
	airTime: number,
	grantUntil: number,
	history: { { p: Vector3, t: number } },
	lastHist: number,
	conn: RBXScriptConnection?,
	selfMove: boolean, -- our own put-back is under way: its changed signal isn't a server teleport
}

local tracks: { [Player]: Track } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false
-- walls: only solid (CanCollide) parts count, so plants, glows and walk-through decor never block
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = true
wallParams.IgnoreWater = true

-- did the body pass straight through a solid, anchored wall between two samples? Three rays (there and
-- back at waist height, and once higher) must all hit the same kind of wall, so stairs, slopes, terrain
-- hills and anything that moves never count.
local function throughWall(char: Model, from: Vector3, to: Vector3): BasePart?
	local d = to - from
	if d.Magnitude < 1.5 then
		return nil
	end
	wallParams.FilterDescendantsInstances = { char }
	local function solid(a: Vector3, b: Vector3): BasePart?
		local hit = workspace:Raycast(a, b - a, wallParams)
		local part = hit and hit.Instance
		if part and part:IsA("BasePart") and part ~= workspace.Terrain and part.Anchored and part.Transparency < 1 then
			local m = part:FindFirstAncestorOfClass("Model")
			if m and m:FindFirstChildOfClass("Humanoid") then
				return nil -- a creature or another player, not a wall
			end
			return part
		end
		return nil
	end
	local up = Vector3.new(0, 1.5, 0)
	local wall = solid(from, to)
	if wall and solid(to, from) and solid(from + up, to + up) then
		return wall
	end
	return nil
end

-- let a player move freely for a moment (a server-driven move the changed signal can't see)
function MoveGuard.allow(player: Player, seconds: number)
	local t = tracks[player]
	if t then
		t.grantUntil = math.max(t.grantUntil, os.clock() + seconds)
	end
end

local function reset(t: Track, root: BasePart)
	t.last = root.Position
	t.prev = root.Position
	t.good = root.CFrame
	t.goodPrev = root.CFrame
	t.bank = BURST
	t.airTime = 0
end

local function watch(player: Player, char: Model)
	local root = char:WaitForChild("HumanoidRootPart", 15) :: BasePart?
	if not root or not root:IsDescendantOf(workspace) then
		return
	end
	local old = tracks[player]
	if old and old.conn then
		old.conn:Disconnect()
	end
	local t: Track = {
		last = root.Position,
		prev = root.Position,
		good = root.CFrame,
		goodPrev = root.CFrame,
		bank = BURST,
		airTime = 0,
		grantUntil = os.clock() + 4, -- arriving and loading in
		history = {},
		lastHist = 0,
		conn = nil,
		selfMove = false,
	}
	-- the server set the root's CFrame (a teleport, a respawn spot, a cutscene): start fresh from there
	t.conn = root:GetPropertyChangedSignal("CFrame"):Connect(function()
		if t.selfMove then
			t.selfMove = false
			t.last = root.Position
			t.prev = root.Position
			return
		end
		reset(t, root)
		t.grantUntil = math.max(t.grantUntil, os.clock() + 1)
	end)
	tracks[player] = t
end

local function returning(t: Track, p: Vector3, now: number): boolean
	local safe = workspace:GetAttribute("MoonveilSafePoint")
	if typeof(safe) == "Vector3" and (p - safe).Magnitude < 14 then
		return true
	end
	for _, h in t.history do
		if now - h.t < HISTORY and (h.p - p).Magnitude < 12 then
			return true
		end
	end
	return false
end

local function catch(player: Player, t: Track, root: BasePart, why: string, amount: number, back: CFrame?)
	player:SetAttribute("MoveGuardCatches", (player:GetAttribute("MoveGuardCatches") or 0) + 1)
	warn(string.format("[MoveGuard] %s: %s (%.0f), put back", player.Name, why, amount))
	require(script.Parent.Security).flag(player, "movement: " .. why, 10)
	t.selfMove = true
	root.AssemblyLinearVelocity = Vector3.zero
	t.good = back or t.good
	t.goodPrev = t.good
	root.CFrame = t.good
	t.last = t.good.Position
	t.prev = t.last
	t.airTime = 0
	t.bank = 0 -- no saved-up burst straight after a catch
end

local acc = 0
local function step()
	local now = os.clock()
	for player, t in tracks do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 or not root:IsDescendantOf(workspace) then
			continue
		end
		local p = root.Position
		if now < t.grantUntil or hum.SeatPart or root.Anchored then
			reset(t, root)
			continue
		end
		local flat = Vector3.new(p.X - t.last.X, 0, p.Z - t.last.Z).Magnitude
		-- the bank fills with whatever of this step's FAST allowance went unused, and pays for any extra
		local left = t.bank + FAST * STEP - flat
		if left < 0 then
			if returning(t, p, now) then
				reset(t, root)
			else
				catch(player, t, root, "moved too far", flat)
			end
			continue
		end
		t.bank = math.min(BURST, left)
		local wall = throughWall(char :: Model, t.last, p) or throughWall(char :: Model, t.prev, p)
		if wall then
			catch(player, t, root, "through " .. wall.Name, (p - t.last).Magnitude, t.goodPrev)
			continue
		end
		-- in the air with nothing under you for a while, and not falling: flying
		local grounded = hum.FloorMaterial ~= Enum.Material.Air
		if grounded then
			t.airTime = 0
		else
			rayParams.FilterDescendantsInstances = { char }
			local below = workspace:Raycast(p, Vector3.new(0, -90, 0), rayParams)
			local vy = root.AssemblyLinearVelocity.Y
			if below or vy < -8 then
				t.airTime = math.max(0, t.airTime - STEP)
			else
				t.airTime += STEP
			end
			if t.airTime > AIR_LIMIT then
				catch(player, t, root, "hanging in the air", t.airTime)
				continue
			end
		end
		t.prev = t.last
		t.last = p
		if grounded then
			t.goodPrev = t.good
			t.good = root.CFrame
			if now - t.lastHist > 2 then
				t.lastHist = now
				table.insert(t.history, { p = p, t = now })
				if #t.history > HISTORY / 2 then
					table.remove(t.history, 1)
				end
			end
		end
	end
end

function MoveGuard.init()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(char)
			watch(player, char)
		end)
		if player.Character then
			task.spawn(watch, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		local t = tracks[p]
		if t and t.conn then
			t.conn:Disconnect()
		end
		tracks[p] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= STEP then
			acc = 0
			step()
		end
	end)
end

return MoveGuard
