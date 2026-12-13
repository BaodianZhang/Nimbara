-- Client side of the Sky Arena: the wave banner, big wave announcements, monster rifts and the
-- champion aura.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local ArenaFx = {}
local player = Players.LocalPlayer
local UI, deps
local CENTER = Vector3.new(0, 200, 190)

local gui, banner, title, sub, fill, shout, shoutSub
local state = nil

local function near(): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local d = root.Position - CENTER
	return Vector3.new(d.X, 0, d.Z).Magnitude < 70 and math.abs(d.Y) < 80
end

local function buildGui()
	gui = UI.new("ScreenGui", { Name = "ArenaHUD", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
	banner = UI.panel({ Visible = false, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 64), Size = UDim2.fromOffset(300, 64), Parent = gui })
	UI.new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 150, 90), BorderSizePixel = 0, Size = UDim2.new(1, -24, 0, 2), Position = UDim2.fromOffset(12, 0), Parent = banner })
	title = UI.label({ Text = "SKY ARENA", TextSize = 20, FontFace = Font.fromEnum(Enum.Font.GothamBlack), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 6), Parent = banner })
	sub = UI.label({ Text = "", TextSize = 14, TextColor3 = Color3.fromRGB(200, 206, 220), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 30), Parent = banner })
	fill = select(2, UI.bar(Color3.fromRGB(255, 120, 80), { Size = UDim2.new(1, -32, 0, 6), Position = UDim2.fromOffset(16, 52), Parent = banner }))
	shout = UI.label({ Text = "", TextSize = 64, FontFace = Font.fromEnum(Enum.Font.GothamBlack), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(255, 236, 200), TextStrokeTransparency = 0.4, TextStrokeColor3 = Color3.fromRGB(80, 30, 20), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.34), Size = UDim2.fromOffset(800, 80), TextTransparency = 1, Parent = gui })
	shoutSub = UI.label({ Text = "", TextSize = 22, FontFace = Font.fromEnum(Enum.Font.GothamBold), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.fromRGB(255, 210, 160), TextStrokeTransparency = 0.5, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.34), Size = UDim2.fromOffset(800, 30), TextTransparency = 1, Parent = gui })
	shoutSub.Position = UDim2.new(0.5, 0, 0.34, 50)
end

-- big centred text that pops in, holds, then fades
local shoutId = 0
local function announce(text: string, small: string?, color: Color3?)
	if not near() then
		return
	end
	shoutId += 1
	local id = shoutId
	shout.Text = text
	shout.TextColor3 = color or Color3.fromRGB(255, 236, 200)
	shoutSub.Text = small or ""
	shout.TextTransparency = 1
	shoutSub.TextTransparency = 1
	shout.TextSize = 96
	TweenService:Create(shout, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextSize = 64, TextTransparency = 0 }):Play()
	TweenService:Create(shoutSub, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	task.delay(1.8, function()
		if id ~= shoutId then
			return
		end
		TweenService:Create(shout, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		TweenService:Create(shoutSub, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
	end)
end

local function render()
	if not state or not near() then
		banner.Visible = false
		return
	end
	banner.Visible = true
	if state.phase == "countdown" then
		title.Text = "SKY ARENA"
		sub.Text = string.format("Trial begins in %d", math.max(0, math.ceil(state.endsAt - os.clock())))
		fill.Size = UDim2.fromScale(1, 1)
	elseif state.phase == "break" then
		title.Text = string.format("WAVE %d CLEARED", state.wave)
		sub.Text = string.format("Next wave in %d - catch your breath", math.max(0, math.ceil(state.endsAt - os.clock())))
		fill.Size = UDim2.fromScale(0, 1)
	else
		title.Text = string.format("WAVE %d", state.wave)
		sub.Text = string.format("%d monster%s left", state.left, if state.left == 1 then "" else "s")
		fill.Size = UDim2.fromScale(if state.total > 0 then state.left / state.total else 1, 1)
	end
end

---------------------------------------------------------------------------------------------------
-- Rift: a dark swirling tear in the ground that monsters climb out of
local function fxPart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = deps.fxFolder
	return p
end

local function rift(pos: Vector3, size: number)
	local flatCF = CFrame.new(pos + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local disc = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.5, 0.5), CFrame = flatCF, Material = Enum.Material.Neon, Color = Color3.fromRGB(40, 10, 60), Transparency = 0.1 })
	local rim = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, 0.7, 0.7), CFrame = flatCF * CFrame.new(-0.02, 0, 0), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 110, 70), Transparency = 0.3 })
	local r = 3.2 * size
	TweenService:Create(disc, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = Vector3.new(0.1, r * 2, r * 2) }):Play()
	TweenService:Create(rim, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = Vector3.new(0.08, r * 2.3, r * 2.3) }):Play()
	-- jagged cracks radiating out
	local cracks = {}
	for k = 1, 7 do
		local a = k / 7 * math.pi * 2 + math.random() * 0.4
		local len = r * (1.2 + math.random() * 0.8)
		local mid = pos + Vector3.new(math.cos(a), 0, math.sin(a)) * (r * 0.6 + len / 2)
		local c = fxPart({ Size = Vector3.new(0.25, 0.08, len), CFrame = CFrame.lookAt(mid + Vector3.new(0, 0.14, 0), mid + Vector3.new(math.cos(a), 0, math.sin(a)) + Vector3.new(0, 0.14, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 120, 60), Transparency = 1 })
		TweenService:Create(c, TweenInfo.new(0.5), { Transparency = 0.2 }):Play()
		table.insert(cracks, c)
	end
	-- dark motes spiralling upward
	local emitterHolder = fxPart({ Size = Vector3.new(r * 1.6, 0.2, r * 1.6), CFrame = CFrame.new(pos + Vector3.new(0, 0.3, 0)), Transparency = 1 })
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(60, 20, 90), Color3.fromRGB(20, 6, 30))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1 * size), NumberSequenceKeypoint.new(1, 3 * size) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Speed = NumberRange.new(4, 8)
	pe.SpreadAngle = Vector2.new(12, 12)
	pe.RotSpeed = NumberRange.new(-120, 120)
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rate = 40 * size
	pe.Parent = emitterHolder
	local sparks = pe:Clone()
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 180, 100), Color3.fromRGB(255, 80, 40))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.4, 0)
	sparks.Transparency = NumberSequence.new(0)
	sparks.Rate = 30 * size
	sparks.Parent = emitterHolder
	-- the moment the monster arrives: a burst and a pillar of light
	task.delay(1.2, function()
		pe.Enabled = false
		sparks.Enabled = false
		local beam = fxPart({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(30, r * 1.2, r * 1.2), CFrame = CFrame.new(pos + Vector3.new(0, 15, 0)) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 150, 90), Transparency = 0.3 })
		TweenService:Create(beam, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = Vector3.new(30, 0.1, 0.1), Transparency = 1 }):Play()
		deps.burstAt(pos + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 140, 80), math.floor(16 * size), 1.2 * size)
		deps.sparksAt(pos + Vector3.new(0, 1, 0), Color3.fromRGB(255, 200, 120), math.floor(10 * size))
		for _, p in { disc, rim, table.unpack(cracks) } do
			TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 1 }):Play()
		end
		task.delay(1.5, function()
			beam:Destroy()
			disc:Destroy()
			rim:Destroy()
			emitterHolder:Destroy()
			for _, c in cracks do
				c:Destroy()
			end
		end)
	end)
end

-- champions get a smouldering red aura
local function decorateChampion(m: Instance)
	if not m:IsA("Model") or not m:GetAttribute("Champion") or m:FindFirstChild("ChampionAura") then
		return
	end
	local h = Instance.new("Highlight")
	h.Name = "ChampionAura"
	h.FillColor = Color3.fromRGB(255, 70, 40)
	h.FillTransparency = 0.82
	h.OutlineColor = Color3.fromRGB(255, 140, 60)
	h.OutlineTransparency = 0.1
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = m
	if m.PrimaryPart then
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/fire_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 120, 50), Color3.fromRGB(160, 30, 20))
		pe.LightEmission = 0.8
		pe.Size = NumberSequence.new(2.5, 0)
		pe.Transparency = NumberSequence.new(0.4, 1)
		pe.Lifetime = NumberRange.new(0.5, 0.9)
		pe.Rate = 24
		pe.Speed = NumberRange.new(2, 4)
		pe.SpreadAngle = Vector2.new(40, 40)
		pe.Parent = m.PrimaryPart
	end
end

function ArenaFx.init(d)
	deps = d
	UI = d.UI
	buildGui()
	local remote = d.Remotes:WaitForChild("Arena")
	remote.OnClientEvent:Connect(function(kind, a, b)
		if kind == "state" then
			if a then
				state = { wave = a.wave, phase = a.phase, left = a.left, total = a.total, endsAt = os.clock() + (a.at or 0) }
			else
				state = nil
			end
			render()
		elseif kind == "start" then
			announce("TRIAL BEGINS", tostring(a) .. " touched the Wave Stone", Color3.fromRGB(255, 220, 170))
		elseif kind == "wave" then
			if b then
				announce("WAVE " .. a, "A Champion approaches!", Color3.fromRGB(255, 120, 90))
			else
				announce("WAVE " .. a, nil, nil)
			end
		elseif kind == "cleared" then
			announce("WAVE CLEARED", "Next wave soon", Color3.fromRGB(170, 255, 190))
		elseif kind == "over" then
			announce(if b == "victory" then "ARENA CONQUERED" else "TRIAL OVER", string.format("Waves cleared: %d", a), if b == "victory" then Color3.fromRGB(255, 220, 120) else Color3.fromRGB(220, 220, 230))
		elseif kind == "rift" then
			rift(a, b or 1)
		end
	end)
	for _, m in CollectionService:GetTagged("Monster") do
		task.defer(decorateChampion, m)
	end
	CollectionService:GetInstanceAddedSignal("Monster"):Connect(function(m)
		task.delay(0.1, decorateChampion, m)
	end)
	-- banner countdown text ticks every frame-ish
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc > 0.2 then
			acc = 0
			render()
		end
	end)
	-- banners on the arena sway in the wind
	task.spawn(function()
		local arena = workspace:WaitForChild("Arena", 30)
		if not arena then
			return
		end
		local cloths = {}
		for _, p in arena:GetDescendants() do
			if p:IsA("BasePart") and p:GetAttribute("Sway") then
				table.insert(cloths, { part = p, base = p.CFrame, i = p:GetAttribute("Sway"), side = math.sign(p.Position.X - CENTER.X) })
			end
		end
		RunService.Heartbeat:Connect(function()
			if not near() then
				return
			end
			local t = os.clock()
			for _, c in cloths do
				-- lower panels lag and swing further, like cloth in a breeze
				local swing = math.sin(t * 1.9 - c.i * 0.55 + c.side) * 0.07 * c.i
				c.part.CFrame = c.base * CFrame.new(0, 0, swing * 2) * CFrame.Angles(swing, 0, 0)
			end
		end)
	end)
end

return ArenaFx
