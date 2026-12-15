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

local ARRIVAL = CFrame.new(1480, 226, -625)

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
