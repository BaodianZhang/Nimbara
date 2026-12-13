-- Run once in Studio (command bar / MCP execute_luau) to set up the place around the scripts:
-- input actions, lighting, sky, cloud sea, terrain colours. Safe to re-run.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")

-- Input Action System -------------------------------------------------------------------------------
local inputs = ReplicatedStorage:FindFirstChild("Inputs") or Instance.new("Folder")
inputs.Name = "Inputs"
inputs.Parent = ReplicatedStorage

local function context(name, priority, sink)
	local c = inputs:FindFirstChild(name) or Instance.new("InputContext")
	c.Name = name
	c.Priority = priority
	c.Sink = sink
	c.Parent = inputs
	return c
end
local function action(ctx, name, bindings)
	local a = ctx:FindFirstChild(name) or Instance.new("InputAction")
	a.Name = name
	a.Parent = ctx
	for _, b in a:GetChildren() do
		b:Destroy()
	end
	for bname, key in bindings do
		local b = Instance.new("InputBinding")
		b.Name = bname
		if key ~= false then
			b.KeyCode = key
		end
		b.Parent = a
	end
end

local global = context("GlobalContext", 1500, false)
action(global, "ToggleBuild", { Keyboard = Enum.KeyCode.B, Gamepad = Enum.KeyCode.DPadUp })

local build = context("BuildContext", 2000, true)
build.Enabled = false
action(build, "Place", { Mouse = Enum.KeyCode.MouseLeftButton, Gamepad = Enum.KeyCode.ButtonR2, Touch = false })
action(build, "Rotate", { Keyboard = Enum.KeyCode.R, Gamepad = Enum.KeyCode.ButtonX, Touch = false })
action(build, "Delete", { Keyboard = Enum.KeyCode.X, Gamepad = Enum.KeyCode.DPadDown, Touch = false })
action(build, "Next", { Keyboard = Enum.KeyCode.C, Gamepad = Enum.KeyCode.DPadRight })
action(build, "Prev", { Keyboard = Enum.KeyCode.Z, Gamepad = Enum.KeyCode.DPadLeft })

local fish = context("FishContext", 2100, true)
fish.Enabled = false
action(fish, "Reel", { Mouse = Enum.KeyCode.MouseLeftButton, Keyboard = Enum.KeyCode.Space, Gamepad = Enum.KeyCode.ButtonA, Touch = false })

-- Strike meter for mining and chopping.
local strike = context("StrikeContext", 2050, true)
strike.Enabled = false
action(strike, "Strike", { Mouse = Enum.KeyCode.MouseLeftButton, Keyboard = Enum.KeyCode.Space, Gamepad = Enum.KeyCode.ButtonA, Touch = false })

-- Hotbar: hold out the axe, the pickaxe or the blade (out of fights; in a fight 1-3 are abilities).
local tools = context("ToolContext", 1600, false)
tools.Enabled = false
action(tools, "Tool1", { Keyboard = Enum.KeyCode.One, Gamepad = Enum.KeyCode.DPadLeft })
action(tools, "Tool2", { Keyboard = Enum.KeyCode.Two, Gamepad = Enum.KeyCode.DPadRight })
action(tools, "Tool3", { Keyboard = Enum.KeyCode.Three })

-- Combat is only enabled while the player stands on the combat islands.
local combat = context("CombatContext", 1800, false)
combat.Enabled = false
action(combat, "Attack", { Mouse = Enum.KeyCode.MouseLeftButton, Gamepad = Enum.KeyCode.ButtonR2, Touch = false })
action(combat, "Eat", { Keyboard = Enum.KeyCode.F, Gamepad = Enum.KeyCode.DPadDown, Touch = false })
action(combat, "Dodge", { Keyboard = Enum.KeyCode.Q, Gamepad = Enum.KeyCode.ButtonB, Touch = false })
action(combat, "Ability1", { Keyboard = Enum.KeyCode.One, Gamepad = Enum.KeyCode.ButtonX, Touch = false })
action(combat, "Ability2", { Keyboard = Enum.KeyCode.Two, Gamepad = Enum.KeyCode.ButtonY, Touch = false })
action(combat, "Ability3", { Keyboard = Enum.KeyCode.Three, Gamepad = Enum.KeyCode.ButtonR1, Touch = false })
-- the equipped blade's own sword art, drawing/sheathing the blade, and locking on to a monster
action(combat, "Art", { Keyboard = Enum.KeyCode.Four, Gamepad = Enum.KeyCode.ButtonL1, Touch = false })
action(combat, "Draw", { Keyboard = Enum.KeyCode.R, Gamepad = Enum.KeyCode.DPadLeft, Touch = false })
action(combat, "Lock", { Keyboard = Enum.KeyCode.T, Mouse = Enum.KeyCode.MouseMiddleButton, Gamepad = Enum.KeyCode.ButtonR3, Touch = false })

-- Lighting & sky ----------------------------------------------------------------------------------
-- Lighting.Technology can't be set from a plugin/MCP context: set it to Future by hand in Properties.
Lighting.ClockTime = 14.5
Lighting.GeographicLatitude = 35
Lighting.Brightness = 2.6
Lighting.EnvironmentDiffuseScale = 1
Lighting.EnvironmentSpecularScale = 1
Lighting.Ambient = Color3.fromRGB(70, 80, 100)
Lighting.OutdoorAmbient = Color3.fromRGB(130, 140, 160)
Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 226)

local atmo = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere", Lighting)
atmo.Density = 0.32
atmo.Offset = 0.15
atmo.Color = Color3.fromRGB(198, 222, 255)
atmo.Decay = Color3.fromRGB(120, 150, 200)
atmo.Glare = 0.4
atmo.Haze = 1.4

local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
if bloom then
	bloom.Intensity = 0.6
	bloom.Size = 28
	bloom.Threshold = 1.6
end
local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
if dof then
	dof.Enabled = false
end
local cc = Lighting:FindFirstChild("NimbaraGrade") or Instance.new("ColorCorrectionEffect")
cc.Name = "NimbaraGrade"
cc.Saturation = 0.12
cc.Contrast = 0.06
cc.TintColor = Color3.fromRGB(255, 250, 244)
cc.Parent = Lighting

-- Terrain look ------------------------------------------------------------------------------------
local terrain = workspace.Terrain
terrain.Decoration = true
terrain.GrassLength = 0.35 -- short lawn so plots and paths stay visible
terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(104, 156, 72))
terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(78, 132, 60))
terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(112, 86, 62))
terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(128, 126, 132))
terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(96, 100, 112))
terrain:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(80, 82, 92))

local clouds = terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds", terrain)
clouds.Cover = 0.42
clouds.Density = 0.45
clouds.Color = Color3.fromRGB(255, 255, 255)

-- Cloud sea far below the islands -------------------------------------------------------------------
local sea = workspace:FindFirstChild("CloudSea") or Instance.new("Folder")
sea.Name = "CloudSea"
sea.Parent = workspace
sea:ClearAllChildren()
local layers = {
	{ y = 96, t = 0.0, c = Color3.fromRGB(236, 242, 252) },
	{ y = 100, t = 0.35, c = Color3.fromRGB(246, 249, 255) },
	{ y = 104, t = 0.65, c = Color3.fromRGB(255, 255, 255) },
}
for _, l in layers do
	for x = -1, 1 do
		for z = -1, 1 do
			local p = Instance.new("Part")
			p.Name = "CloudLayer"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CastShadow = false
			p.Material = Enum.Material.SmoothPlastic
			p.Color = l.c
			p.Transparency = l.t
			p.Size = Vector3.new(2048, 1, 2048)
			p.Position = Vector3.new(x * 2048, l.y, z * 2048)
			p.Parent = sea
		end
	end
end

-- Keep the original Baseplate, just out of the way (not deleted).
local baseplate = workspace:FindFirstChild("Baseplate")
if baseplate then
	baseplate.Parent = ServerStorage
end
workspace.FallenPartsDestroyHeight = -200

return "setup done"
