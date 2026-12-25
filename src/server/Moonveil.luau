-- Moonveil: the moonlit blossom island, hosted on Moonveil's own servers.
--
-- Since 2026-12-25 (task 019 phase 5) Moonveil is the rebuilt island, Workspace.MoonveilNew: Roblox Terrain
-- sculpted by IslandGen from tools/moonveil2/MoonveilSpec.luau and dressed by IslandDress (arrival circle, moon
-- shrine, bridges, lanterns, the kept trees and rocks, the lotus lake, the waterfall). Players arrive on its
-- arrival circle. The old imported-mesh map (Workspace.MoonveilSanctuary until then) is retired: the place file
-- keeps a copy at ServerStorage.MoonveilRetired, which is dropped at server start so it costs no memory, and any
-- copy still left in Workspace is dropped too.
--
-- This module brings the island to life: the Sky Gate destination and spawn, the waypost's way home, the fall
-- backstop, and the residents (MoonveilWildlife). Servers that don't host Moonveil drop the island.

local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Moonveil = {}

Moonveil.ISLAND = "MoonveilNew"
Moonveil.CENTRE = Vector3.new(1480, 185, 1000) -- MoonveilSpec.origin
Moonveil.REACH = 470 -- horizontal reach: the island is ~375 studs in radius, its rim wobbles out to ~435
Moonveil.SCALE = 2.5 -- MoonveilSpec.scale: island-local spec studs -> world studs
local FALLBACK_ARRIVAL = Vector3.new(1200, 195, 1025) -- MoonveilSpec.arrival in world studs (pad height)
local RESCUE_Y = Moonveil.CENTRE.Y - 65 -- the client puts players back at CENTRE.Y - 50; this is the backstop
local SAFE_SLOPE = math.cos(math.rad(38))

local guarding = false -- the fall backstop below is running

-- a spec point (island-local studs, before scaling) in world studs
function Moonveil.world(x: number, z: number): Vector3
	return Moonveil.CENTRE + Vector3.new(x * Moonveil.SCALE, 0, z * Moonveil.SCALE)
end

function Moonveil.island(): Instance?
	return workspace:FindFirstChild(Moonveil.ISLAND)
end

-- on the island's footprint (horizontally), between below its underside and well above the shrine hill
function Moonveil.inside(p: Vector3): boolean
	local c = Moonveil.CENTRE
	return ((p - c) * Vector3.new(1, 0, 1)).Magnitude <= Moonveil.REACH and p.Y > c.Y - 110 and p.Y < c.Y + 320
end

-- Moonveil's own fall backstop looks after this position (Main skips its cloud-sea rule for it)
function Moonveil.covers(p: Vector3): boolean
	return guarding and ((p - Moonveil.CENTRE) * Vector3.new(1, 0, 1)).Magnitude <= Moonveil.REACH
end

local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Exclude
ground.RespectCanCollide = true
ground.IgnoreWater = false

-- the arrival: standing on the middle of the arrival circle's pad, facing east along the main path
local function arrivalCFrame(island: Instance): CFrame
	local circle = island:FindFirstChild("ArrivalCircle")
	local pad = circle and circle:FindFirstChild("Pad")
	local at = if pad and pad:IsA("BasePart") then pad.Position else FALLBACK_ARRIVAL
	ground.FilterDescendantsInstances = {}
	local hit = workspace:Raycast(at + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), ground)
	local floor = if hit then hit.Position else at
	local stand = floor + Vector3.new(0, 3.5, 0)
	return CFrame.lookAt(stand, stand + Vector3.xAxis)
end

-- Server backstop for falls: remembers where each player last stood on gentle island ground (solid Terrain,
-- never water, or one of the island's own structures), checked here with room to stand, and puts anyone found
-- well below the island back there, or on the arrival circle if they never stood anywhere yet. Normally the
-- MoonveilSafety client rescues long before this; this covers a client that didn't (lag, a fresh arrival).
local function guardFalls(island: Instance, arrival: CFrame)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.RespectCanCollide = true
	rp.IgnoreWater = false
	local trees = island:FindFirstChild("Trees")

	local function standable(at: Vector3, ignore: { Instance }): Vector3?
		rp.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), rp)
		if not hit or hit.Normal.Y < SAFE_SLOPE or hit.Material == Enum.Material.Water then
			return nil
		end
		local inst = hit.Instance
		local gates = workspace:FindFirstChild("Moongate")
		local ok = inst == workspace.Terrain or inst:IsDescendantOf(island) or (gates ~= nil and inst:IsDescendantOf(gates))
		if not ok or (trees and inst:IsDescendantOf(trees)) then
			return nil -- not the island, or up in a tree (bark cells)
		end
		if workspace:Raycast(hit.Position + Vector3.new(0, 0.2, 0), Vector3.new(0, 4, 0), rp) then
			return nil -- no room to stand
		end
		return hit.Position
	end

	guarding = true
	local safe = standable(arrival.Position, {}) or arrival.Position
	workspace:SetAttribute("MoonveilSafePoint", safe) -- the client's fallback before its first safe spot

	local lastSafe: { [Player]: Vector3 } = {}
	local rescuing: { [Player]: boolean } = {}
	Players.PlayerRemoving:Connect(function(pl)
		lastSafe[pl] = nil
		rescuing[pl] = nil
	end)
	task.spawn(function()
		while island.Parent do
			task.wait(0.5)
			for _, pl in Players:GetPlayers() do
				local char = pl.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if not root or not hum or hum.Health <= 0 then
					lastSafe[pl] = nil
					continue
				end
				if not Moonveil.covers(root.Position) then
					lastSafe[pl] = nil -- elsewhere (the Moonwell Sanctum, travelled away): start fresh next visit
					continue
				end
				if root.Position.Y < RESCUE_Y then
					if not rescuing[pl] then
						rescuing[pl] = true
						local to = lastSafe[pl] or safe
						task.spawn(function()
							pcall(function()
								pl:RequestStreamAroundAsync(to, 4) -- the ground there must be loaded first
							end)
							if char.Parent and root.Parent then
								root.AssemblyLinearVelocity = Vector3.zero
								char:PivotTo(CFrame.new(to + Vector3.new(0, 3.5, 0)) * root.CFrame.Rotation)
							end
							rescuing[pl] = nil
						end)
					end
				elseif hum.FloorMaterial ~= Enum.Material.Air then
					local spot = standable(root.Position, { char })
					if spot then
						lastSafe[pl] = spot
					end
				end
			end
		end
	end)
end

local function nearPrompt(player: Player, prompt: ProximityPrompt, range: number): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = prompt.Parent
	return root ~= nil and at ~= nil and at:IsA("BasePart") and (root.Position - at.Position).Magnitude <= range
end

-- the old imported-mesh map is out of play everywhere: the place keeps its copy, servers drop it
local function retireOldMap()
	for _, old in { workspace:FindFirstChild("MoonveilSanctuary"), ServerStorage:FindFirstChild("MoonveilRetired"), workspace:FindFirstChild("MoonveilSlice") } do
		if old then
			old:Destroy()
		end
	end
end

function Moonveil.init(Combat, onAdventureServer: boolean)
	retireOldMap()
	local island = Moonveil.island()
	if not island then
		return
	end
	if not onAdventureServer then
		island:Destroy()
		return
	end

	local arrival = arrivalCFrame(island)
	Moonveil.ARRIVAL = arrival
	require(script.Parent.MoonveilWildlife)(Combat, Moonveil)
	guardFalls(island, arrival)

	-- the arrival waypost: the way home
	local post = island:FindFirstChild("ArrivalCircle") and island.ArrivalCircle:FindFirstChild("WayPost")
	if post and post:IsA("BasePart") then
		local home = Instance.new("ProximityPrompt")
		home.Name = "MoonveilHome"
		home.ActionText = "Travel home"
		home.ObjectText = "Waypost"
		home.HoldDuration = 0.5
		home.MaxActivationDistance = 9
		home.RequiresLineOfSight = false
		home.Parent = post
		home.Triggered:Connect(function(pl)
			if nearPrompt(pl, home, 12) then
				Combat.travel(pl, "Home")
			end
		end)
	end

	Combat.destinations.Moonveil = {
		cf = arrival,
		text = "Moonveil. Follow the lanterns east to the moon shrine.",
	}
	workspace:SetAttribute("MoonveilOpen", true) -- shows Moonveil in the Sky Gate list
end

return Moonveil
