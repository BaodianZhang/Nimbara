--!strict
-- UltimateHud: the Resolve meter and the ultimate itself (Config.Resolve, Config.Ultimates).
-- The meter sits above the ability bar: a slanted blade-shaped gauge in the drawn sword's colours that
-- fills as cuts land, with five notches. Full, it brightens, a light runs along it and the key hint pulses.
-- G / L3 / tapping the gauge unleashes the ultimate; V / L2 switches between the blade's two ultimates
-- (the server remembers the choice per blade). The "ult" event from the server plays the effect for
-- every client (UltimateFx).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local Config = require(Nimbara:WaitForChild("Config"))
local Remotes = Nimbara:WaitForChild("Remotes")
local Request = Remotes:WaitForChild("Request")
local UltimateFx = require(script.Parent:WaitForChild("UltimateFx"))
local Slash3D = require(script.Parent:WaitForChild("Slash3D"))

UltimateFx.init()

Remotes:WaitForChild("Combat").OnClientEvent:Connect(function(kind, a, b, c, d)
	if kind == "ult" and typeof(a) == "Instance" then
		UltimateFx.play(a, b, c, d)
	end
end)

local function call(action: string, ...): (any, any)
	local ok, r1, r2 = pcall(Request.InvokeServer, Request, action, ...)
	if not ok then
		return false, "Connection problem"
	end
	return r1, r2
end

local function weaponId(): string?
	local char = player.Character
	local w = char and char:FindFirstChild("Weapon")
	local id = w and w:GetAttribute("Id")
	return if type(id) == "string" then id else nil
end

local function currentDef(): (string?, any)
	local w = weaponId()
	local list = w and Config.Ultimates[w]
	if not list then
		return w, nil
	end
	local pick = player:GetAttribute("Ult_" .. w)
	return w, list[if pick == 2 then 2 else 1]
end

---------------------------------------------------------------------------------------------------
-- the gauge
local gui = Instance.new("ScreenGui")
gui.Name = "UltimateHud"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local holder = Instance.new("TextButton")
holder.Name = "Gauge"
holder.Text = ""
holder.AutoButtonColor = false
holder.BackgroundTransparency = 1
holder.AnchorPoint = Vector2.new(1, 1)
holder.Position = UDim2.new(1, -24, 1, -24 - 70 - 14)
holder.Size = UDim2.fromOffset(390, 34)
holder.Visible = false
holder.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = holder

local back = Instance.new("Frame")
back.BorderSizePixel = 0
back.BackgroundColor3 = Color3.fromRGB(14, 16, 28)
back.BackgroundTransparency = 0.15
back.AnchorPoint = Vector2.new(1, 1)
back.Position = UDim2.fromScale(1, 1)
back.Size = UDim2.new(1, 0, 0, 16)
back.Parent = holder
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 3)
corner.Parent = back
local edge = Instance.new("UIStroke")
edge.Thickness = 1.5
edge.Transparency = 0.35
edge.Color = Color3.fromRGB(120, 130, 170)
edge.Parent = back

local fill = Instance.new("Frame")
fill.BorderSizePixel = 0
fill.BackgroundColor3 = Color3.new(1, 1, 1)
fill.Size = UDim2.fromScale(0, 1)
fill.Parent = back
local fc = Instance.new("UICorner")
fc.CornerRadius = UDim.new(0, 3)
fc.Parent = fill
local grad = Instance.new("UIGradient")
grad.Parent = fill

-- a light that runs along a full gauge
local shine = Instance.new("Frame")
shine.BorderSizePixel = 0
shine.BackgroundColor3 = Color3.new(1, 1, 1)
shine.BackgroundTransparency = 0.2
shine.Size = UDim2.new(0, 36, 1, 0)
shine.Visible = false
shine.Parent = back
local sg = Instance.new("UIGradient")
sg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
sg.Parent = shine
back.ClipsDescendants = true

for i = 1, 4 do
	local notch = Instance.new("Frame")
	notch.BorderSizePixel = 0
	notch.BackgroundColor3 = Color3.fromRGB(10, 10, 18)
	notch.BackgroundTransparency = 0.3
	notch.Position = UDim2.new(i / 5, -1, 0, 0)
	notch.Size = UDim2.new(0, 2, 1, 0)
	notch.ZIndex = 3
	notch.Parent = back
end

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.AnchorPoint = Vector2.new(1, 0)
title.Position = UDim2.new(1, -2, 0, -2)
title.Size = UDim2.new(1, -60, 0, 18)
title.FontFace = Font.new("rbxasset://fonts/families/PermanentMarker.json")
title.TextSize = 16
title.TextXAlignment = Enum.TextXAlignment.Right
title.TextColor3 = Color3.new(1, 1, 1)
title.Text = ""
title.Parent = holder
local ts = Instance.new("UIStroke")
ts.Thickness = 1.5
ts.Color = Color3.fromRGB(10, 10, 20)
ts.Parent = title

local keyHint = Instance.new("TextLabel")
keyHint.BackgroundTransparency = 1
keyHint.Position = UDim2.fromOffset(2, -2)
keyHint.Size = UDim2.fromOffset(120, 18)
keyHint.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
keyHint.TextSize = 13
keyHint.TextXAlignment = Enum.TextXAlignment.Left
keyHint.TextColor3 = Color3.fromRGB(255, 215, 130)
keyHint.Text = ""
keyHint.Parent = holder

local shown = 0
local pending = false
local warningUntil, warningText = 0, ""

local function hints(): (string, string)
	local input = UserInputService.PreferredInput
	if input == Enum.PreferredInput.Gamepad then
		return "L3", "L2"
	elseif input == Enum.PreferredInput.Touch then
		return "TAP", "HOLD"
	end
	return "G", "V"
end

local function unleash()
	local w, def = currentDef()
	if not def or pending then
		return
	end
	if (player:GetAttribute("Resolve") or 0) < Config.Resolve.Max - 0.01 then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local dir = root.CFrame.LookVector
	local target = nil
	local ok, SwordArts = pcall(require, script.Parent:FindFirstChild("SwordArts") :: ModuleScript)
	if ok and SwordArts and SwordArts.target then
		local t = SwordArts.target()
		if t and t.PrimaryPart then
			target = t
			local to = (t.PrimaryPart.Position - root.Position) * Vector3.new(1, 0, 1)
			if to.Magnitude > 0.5 then
				dir = to.Unit
				root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			end
		end
	end
	pending = true
	task.spawn(function()
		local r, msg = call("Ultimate", dir, target)
		pending = false
		if not r and type(msg) == "string" and msg ~= "busy" then
			warningUntil, warningText = os.clock()+1.7,msg
		end
		local _ = w
	end)
end

local function swap()
	local w = weaponId()
	local list = w and Config.Ultimates[w]
	if not list then
		return
	end
	local cur = player:GetAttribute("Ult_" .. w)
	local nextIdx = if cur == 2 then 1 else 2
	player:SetAttribute("Ult_" .. w, nextIdx) -- shown at once; the server confirms and saves it
	task.spawn(call, "UltPick", nextIdx)
end

local pressStart: number? = nil
holder.MouseButton1Down:Connect(function()
	pressStart = os.clock()
end)
holder.Activated:Connect(function(input)
	local started = pressStart
	pressStart = nil
	if input and input.UserInputType == Enum.UserInputType.Touch and started and os.clock()-started >= .6 then
		swap()
	else
		unleash()
	end
end)

-- the keys: InputActions alongside the other combat actions, so they follow the same enabling rules
local function bindAction(name: string, keys: { Enum.KeyCode }, fn: () -> ())
	local inputs = ReplicatedStorage:FindFirstChild("Inputs")
	local ctx = inputs and inputs:FindFirstChild("CombatContext")
	if ctx and ctx:IsA("InputContext") then
		local a = ctx:FindFirstChild(name)
		if not a then
			local ok = pcall(function()
				local act = Instance.new("InputAction")
				act.Name = name
				for _, k in keys do
					local b = Instance.new("InputBinding")
					b.KeyCode = k
					b.Parent = act
				end
				act.Parent = ctx
				a = act
			end)
			if not ok then
				a = nil
			end
		end
		if a and a:IsA("InputAction") then
			a.Pressed:Connect(fn)
			return
		end
	end
	UserInputService.InputBegan:Connect(function(io, gp)
		if gp then
			return
		end
		for _, k in keys do
			if io.KeyCode == k then
				fn()
			end
		end
	end)
end
bindAction("Ultimate", { Enum.KeyCode.G, Enum.KeyCode.ButtonL3 }, unleash)
bindAction("UltSwap", { Enum.KeyCode.V, Enum.KeyCode.ButtonL2 }, swap)

RunService.RenderStepped:Connect(function(dt)
	local w, def = currentDef()
	local armed = player:GetAttribute("Armed") == true
	local show = def ~= nil and (player:GetAttribute("InRaid") == true or (armed and player:GetAttribute("Drawn") == true))
	holder.Visible = show
	if not show then
		return
	end
	local cam = workspace.CurrentCamera
	scale.Scale = if cam and cam.ViewportSize.X < 900 then 0.8 else 1
	local max = Config.Resolve.Max
	local v = math.clamp((player:GetAttribute("Resolve") or 0) / max, 0, 1)
	shown += (v - shown) * (1 - math.exp(-dt * 10))
	fill.Size = UDim2.fromScale(shown, 1)
	local pal = Slash3D.PALETTES[w or ""]
	local c1 = if pal then pal[1]:Lerp(pal[2], 0.4) else def.color:Lerp(Color3.new(0, 0, 0), 0.4)
	local c2 = if pal then pal[2] else def.color
	local c3 = if pal then pal[3] else Color3.new(1, 1, 1)
	local full = v >= 0.999
	local t = os.clock()
	grad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, c1), ColorSequenceKeypoint.new(0.75, c2), ColorSequenceKeypoint.new(1, if full then c3 else c2) })
	shine.Visible = full
	if full then
		shine.Position = UDim2.new(((t * 0.9) % 1.4) - 0.2, 0, 0, 0)
		edge.Color = c2:Lerp(Color3.new(1, 1, 1), 0.3 + 0.3 * math.sin(t * 6))
		edge.Transparency = 0
	else
		edge.Color = Color3.fromRGB(120, 130, 170)
		edge.Transparency = 0.35
	end
	local useKey, swapKey = hints()
	title.Text = if os.clock()<warningUntil then warningText else string.upper(def.name)
	title.TextColor3 = if full then Color3.new(1, 1, 1) else c2:Lerp(Color3.new(1, 1, 1), 0.4)
	keyHint.Text = if full then ("[" .. useKey .. "] UNLEASH") else (tostring(math.floor(v*100)) .. "%  [" .. swapKey .. "] switch")
	keyHint.TextTransparency = if full then 0.15 * (1 + math.sin(t * 8)) else 0.35
end)
