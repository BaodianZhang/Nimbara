-- Moonveil: Moonveil Sanctuary, the blossom valley island (from the Moonveil package, integrated).
--
-- The island itself is imported mesh placed in the place file as Workspace.MoonveilSanctuary (see
-- tools/moonveil). This module brings it to life on island servers: the Sky Gate destination, the
-- return prompt by the arrival point, the village's last lamplighter and the sealed cellar, the two
-- Moonveil Crossing stations (find both, then travel between them), and the residents
-- (MoonveilWildlife). On the hub the island isn't used, so it's removed to save memory.

local Players = game:GetService("Players")

local Progress = require(script.Parent.Progress)

local Moonveil = {}

local guarding = false -- the fall backstop below is running (an adventure server with the island)

local ARRIVAL = CFrame.new(1480, 226, -625)
local ORIGIN = Vector3.new(1480, 184.954, -990.5)
local REACH = 1050 -- horizontal reach of the island (same as the Moonveil client scripts)
local RESCUE_Y = ORIGIN.Y - 65 -- the client puts players back at ORIGIN.Y - 50; this is the backstop (Main's
-- cloud-sea rule, which sends players home below Config.CloudSeaY = 110, leaves Moonveil to this)
local SAFE_SLOPE = math.cos(math.rad(38))

-- Server backstop for falls: remembers where each player last stood on real island ground (or solid
-- Terrain, never water), checked here on the server with room to stand, and puts anyone found well below the
-- island back there, or at the arrival point if they never stood anywhere yet. Normally the MoonveilSafety
-- client rescues long before this; this covers a client that didn't (lag, a missed frame, a fresh arrival).
local function guardFalls(sanctuary: Instance)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.RespectCanCollide = true
	rp.IgnoreWater = false
	local notches = sanctuary:FindFirstChild("Safety") and sanctuary.Safety:FindFirstChild("Notches")

	-- where a player may safely be put: ground under `at` that is island art, its Safety floors or solid
	-- Terrain, gentle, not a notch wall or the rim, with headroom; returns the spot to stand on
	local function standable(at: Vector3, ignore: { Instance }): Vector3?
		rp.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), rp)
		if not hit or hit.Normal.Y < SAFE_SLOPE or hit.Material == Enum.Material.Water then
			return nil
		end
		local inst = hit.Instance
		local ok = inst == workspace.Terrain or inst:IsDescendantOf(sanctuary)
		if not ok or inst.Name == "Rim" or (notches and inst:IsDescendantOf(notches)) then
			return nil
		end
		if workspace:Raycast(hit.Position + Vector3.new(0, 0.2, 0), Vector3.new(0, 4, 0), rp) then
			return nil -- no room to stand
		end
		return hit.Position
	end

	guarding = true
	local arrival = standable(ARRIVAL.Position + Vector3.new(0, 4, 0), {}) or ARRIVAL.Position
	workspace:SetAttribute("MoonveilSafePoint", arrival) -- the client's fallback before its first safe spot

	local lastSafe: { [Player]: Vector3 } = {}
	local rescuing: { [Player]: boolean } = {}
	Players.PlayerRemoving:Connect(function(pl)
		lastSafe[pl] = nil
		rescuing[pl] = nil
	end)
	task.spawn(function()
		while sanctuary.Parent do
			task.wait(0.5)
			for _, pl in Players:GetPlayers() do
				local char = pl.Character
				local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if not root or not hum or hum.Health <= 0 then
					lastSafe[pl] = nil
					continue
				end
				local flat = (root.Position - ORIGIN) * Vector3.new(1, 0, 1)
				if flat.Magnitude > REACH then
					lastSafe[pl] = nil -- elsewhere (travelled away): start fresh next visit
					continue
				end
				if root.Position.Y < RESCUE_Y then
					if not rescuing[pl] then
						rescuing[pl] = true
						local to = lastSafe[pl] or arrival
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

-- Moonveil's own fall backstop looks after this position (Main skips its cloud-sea rule for it)
function Moonveil.covers(p: Vector3): boolean
	return guarding and ((p - ORIGIN) * Vector3.new(1, 0, 1)).Magnitude <= REACH
end

local function nearPrompt(player: Player, prompt: ProximityPrompt, range: number): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local at = prompt.Parent
	return root ~= nil and at ~= nil and at:IsA("BasePart") and (root.Position - at.Position).Magnitude <= range
end

function Moonveil.init(Combat, onAdventureServer: boolean)
	local sanctuary = workspace:FindFirstChild("MoonveilSanctuary")
	if not sanctuary then
		return
	end
	if not onAdventureServer then
		sanctuary:Destroy()
		return
	end

	require(script.Parent.MoonveilWildlife)(Combat)
	guardFalls(sanctuary)

	-- the last lamplighter paces the village street; he and the cellar door each have a line
	local keeper = sanctuary:FindFirstChild("VillageKeeper")
	local cellar = sanctuary:FindFirstChild("SealedCellar", true)
	local lines = {
		[keeper or false] = "We left the lamps burning for the families across the river. The last ferry never came.",
		[cellar or false] = "The lock is rusted shut. Someone carved a ferry into the wood.",
	}
	for obj, line in lines do
		local prompt = obj and obj:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt then
			prompt.Triggered:Connect(function(pl)
				if nearPrompt(pl, prompt, 14) then
					Progress.notify(pl, line, "info")
				end
			end)
		end
	end
	if keeper then
		local start = keeper:GetPivot()
		task.spawn(function()
			while keeper.Parent do
				local t = workspace:GetServerTimeNow() * 0.28
				keeper:PivotTo(start + Vector3.new(2.4 * math.sin(t), 0.07 * math.sin(t * 11), 0))
				task.wait(0.12)
			end
		end)
	end

	-- Moonveil Crossing: discover both stations on foot, then either one carries you to the other.
	-- Discoveries last for this server visit.
	local stops = { sanctuary:FindFirstChild("Lunar Observatory"), sanctuary:FindFirstChild("Camellia Crossing") }
	if stops[1] and stops[2] then
		local visits = {}
		Players.PlayerRemoving:Connect(function(pl)
			visits[pl] = nil
		end)
		for i, stop in stops do
			local other = stops[3 - i]
			local prompt = stop:FindFirstChild("Crossing")
			if not prompt then
				continue
			end
			prompt.Triggered:Connect(function(pl)
				local char = pl.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if not root or not hum or hum.Health <= 0 or hum.Sit or (root.Position - stop.Position).Magnitude > 12 then
					return
				end
				local v = visits[pl] or { ready = 0 }
				if os.clock() < v.ready then
					return
				end
				visits[pl] = v
				v.ready = os.clock() + 1.5
				if not v[i] then
					v[i] = true
					Progress.notify(pl, if v[3 - i] then "Both stations found! Use the crossing again to travel." else "Station found! Find " .. other.Name .. (if i == 1 then " southwest of the lake." else " on the eastern hillside."), "info")
					return
				end
				if not v[3 - i] then
					Progress.notify(pl, "Discover " .. other.Name .. " first.", "info")
					return
				end
				-- let the far station's ground stream in first, or the player drops through unloaded ground
				pcall(function()
					pl:RequestStreamAroundAsync(other.Position, 4)
				end)
				if not char.Parent then
					return
				end
				char:PivotTo(CFrame.lookAt(other.Position + Vector3.new(0, 2, 7), other.Position + Vector3.new(0, 2, 15)))
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end)
		end
	end

	Combat.destinations.Moonveil = {
		cf = ARRIVAL,
		text = "Moonveil Sanctuary. Follow the water to the crystal grotto.",
	}
	workspace:SetAttribute("MoonveilOpen", true) -- shows Moonveil in the Sky Gate list
	local home = sanctuary:FindFirstChild("MoonveilHome", true)
	if home and home:IsA("ProximityPrompt") then
		home.Triggered:Connect(function(pl)
			if nearPrompt(pl, home, 10) then
				Combat.travel(pl, "Home")
			end
		end)
	end
end

return Moonveil
