-- SkySync: paints this server's sky on the client from the very first frame, and every frame after.
--
-- Both skies are pure functions of server time (DaySky for the hub, islands and the Thornwild; MoonveilSky for
-- Moonveil), so the client needs nothing from the server but which one and the clock. Two things this fixes:
--   * arriving: the place file's saved Lighting is the Sky Plaza at 2 pm; without this the first seconds on a new
--     island showed that, then the server's sky replicated in. Now the right light is there before the loading
--     screen lifts (it waits for the SkyApplied player attribute).
--   * tabbing out and back: a backgrounded window draws few or no frames while the server's half-second writes keep
--     replicating, and every local look built on top of them had to blend back on return. Painting the whole sky
--     absolutely from server time before anything else each frame means the first frame back is exactly the frame
--     it would have been: nothing to reload.
-- Region looks (Moonveil's mist, the Thornwild fog, the sanctum grade) still lay themselves over this later in the
-- frame. Nothing is created here: a client that has hidden its Atmosphere for a local fog keeps it hidden.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local nimbara = ReplicatedStorage:WaitForChild("Nimbara", 60)
if not nimbara then
	player:SetAttribute("SkyApplied", true) -- never hold the loading screen on a missing module
	return
end
local DaySky = require(nimbara:WaitForChild("DaySky") :: ModuleScript)
local MoonveilSky = require(nimbara:WaitForChild("MoonveilSky") :: ModuleScript)
local okConfig, Config = pcall(function()
	return require(nimbara:WaitForChild("Config") :: ModuleScript)
end)
if okConfig and Config and Config.Sky then
	DaySky.DayLength, DaySky.DayShare = Config.Sky.DayLength, Config.Sky.DayShare
end

-- which sky: the server says at start (workspace SkyMode); older servers only set MoonveilSky
local function mode(): string?
	local m = workspace:GetAttribute("SkyMode")
	if type(m) == "string" then
		return m
	end
	if workspace:GetAttribute("MoonveilSky") == true then
		return "moonveil"
	end
	return nil
end

local t0 = os.clock()
while not mode() and os.clock() - t0 < 12 do
	task.wait(0.05)
end

local function paint()
	local m = mode()
	if not m or player:GetAttribute("SkyOverride") then
		return false
	end
	local t = workspace:GetServerTimeNow()
	if m == "moonveil" then
		local frozen = RunService:IsStudio() and workspace:GetAttribute("FreezeMoonveil")
		MoonveilSky.write(if type(frozen) == "number" then frozen else MoonveilSky.phase(t), true)
	else
		DaySky.write(t)
	end
	return true
end

-- the very first paint happens now, before the first frame this script sees; then before every frame
paint()
RunService:BindToRenderStep("NimbaraSkySync", Enum.RenderPriority.First.Value, function()
	paint()
end)
-- tabbing back in: paint at once, before the first frame back, and tell the region looks (fog, mist, sanctum grade)
-- to snap to their targets instead of blending back in over a second (SkyRefocus = os.clock() of the refocus)
game:GetService("UserInputService").WindowFocused:Connect(function()
	paint()
	player:SetAttribute("SkyRefocus", os.clock())
end)
player:SetAttribute("SkyApplied", true)
