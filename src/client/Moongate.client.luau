-- Moongate (client): this player's own view of the Moongate (server Moongate). The gate's sigils wake one by
-- one as the player offers Moon Shards (player attribute MoongateSigils); a newly woken sigil swells from dark to
-- moonlight over a second. With all five lit the groove and bowl glow, the portal fills with slow turning light
-- and motes, and the altar's prompt becomes "Step through". The return gate (AlwaysOpen) always looks open.
-- When the server moves the player (attribute MoongateTravel) the screen fades to moonlight and back.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local SIGILS = 5
local GLOW = Color3.fromRGB(190, 214, 255)
local DIM = Color3.fromRGB(70, 76, 104)

local portals: { BasePart } = {}

local function wake(p: BasePart, on: boolean, instant: boolean)
	local want = if on then GLOW else DIM
	if on then
		p.Material = Enum.Material.Neon
	end
	if instant then
		p.Color = want
		if not on then
			p.Material = Enum.Material.SmoothPlastic
		end
	else
		TweenService:Create(p, TweenInfo.new(1.1, Enum.EasingStyle.Sine), { Color = want }):Play()
	end
end

local function motes(portal: BasePart)
	if portal:FindFirstChild("Motes") then
		return
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = "Motes"
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(220, 230, 255), Color3.fromRGB(255, 214, 236))
	e.LightEmission = 0.8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.35), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.2, 1)
	e.Lifetime = NumberRange.new(1.6, 2.6)
	e.Rate = 10
	e.Speed = NumberRange.new(0.4, 1.2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Parent = portal
end

local function show(gate: Model, instant: boolean)
	local open = gate:GetAttribute("AlwaysOpen") == true
	local n = if open then SIGILS else (player:GetAttribute("MoongateSigils") or 0)
	for _, d in gate:GetChildren() do
		local i = tonumber(d.Name:match("^Sigil(%d)$"))
		if i and d:IsA("BasePart") then
			wake(d, i <= n, instant)
		end
	end
	local done = n >= SIGILS
	for _, d in gate:GetChildren() do
		if (d.Name == "Groove" or d.Name == "AltarBowl") and d:IsA("BasePart") then
			wake(d, done, instant)
		end
	end
	local portal = gate:FindFirstChild("Portal") :: BasePart?
	if portal then
		local light = portal:FindFirstChild("PortalLight") :: PointLight?
		if done then
			if not table.find(portals, portal) then
				table.insert(portals, portal)
			end
			motes(portal)
			if instant then
				portal.Transparency = 0.35
			else
				TweenService:Create(portal, TweenInfo.new(2.2, Enum.EasingStyle.Sine), { Transparency = 0.35 }):Play()
			end
			if light then
				TweenService:Create(light, TweenInfo.new(2.2, Enum.EasingStyle.Sine), { Brightness = 1.2 }):Play()
			end
		else
			portal.Transparency = 1
			if light then
				light.Brightness = 0
			end
		end
	end
	local altar = gate:FindFirstChild("Altar")
	local prompt = altar and altar:FindFirstChild("GatePrompt") :: ProximityPrompt?
	if prompt and not open then
		prompt.ActionText = if done then "Step through" else string.format("Offer Moon Shards (%d of %d sigils)", n, SIGILS)
	end
end

local gates: { Model } = {}
local function add(gate: Instance)
	if gate:IsA("Model") and not table.find(gates, gate) then
		table.insert(gates, gate)
		-- streamed parts may arrive after the model: show again as they come
		gate.ChildAdded:Connect(function()
			show(gate, true)
		end)
		show(gate, true)
	end
end

task.spawn(function()
	local folder = workspace:WaitForChild("Moongate", 120)
	if not folder then
		return
	end
	for _, g in folder:GetChildren() do
		add(g)
	end
	folder.ChildAdded:Connect(add)
end)

player:GetAttributeChangedSignal("MoongateSigils"):Connect(function()
	for _, g in gates do
		if g.Parent then
			show(g, false)
		end
	end
end)

-- the open portal breathes: a slow swell in its light
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for i = #portals, 1, -1 do
		local p = portals[i]
		if not p.Parent then
			table.remove(portals, i)
		elseif p.Transparency < 0.9 then
			p.Transparency = 0.35 + 0.06 * math.sin(t * 1.3 + i)
		end
	end
end)

-- travelling: a soft moonlit fade
local gui = Instance.new("ScreenGui")
gui.Name = "MoongateFade"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50
gui.ResetOnSpawn = false
local veil = Instance.new("Frame")
veil.Size = UDim2.fromScale(1, 1)
veil.BackgroundColor3 = Color3.fromRGB(214, 224, 255)
veil.BackgroundTransparency = 1
veil.BorderSizePixel = 0
veil.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")
player:GetAttributeChangedSignal("MoongateTravel"):Connect(function()
	TweenService:Create(veil, TweenInfo.new(0.32, Enum.EasingStyle.Sine), { BackgroundTransparency = 0 }):Play()
	task.delay(0.6, function()
		TweenService:Create(veil, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { BackgroundTransparency = 1 }):Play()
	end)
end)
