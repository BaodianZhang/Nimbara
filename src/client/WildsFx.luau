-- Thornwild effects (client): wayshrine runes glow once *you* have found them, attuning raises a
-- pillar of light and rings of runes, foraging shakes the bush and pops the pickings toward you,
-- digging up the daily cache bursts gold out of the earth.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local WildsFx = {}
local deps
local player = Players.LocalPlayer
local rng = Random.new()

local JADE = Color3.fromRGB(120, 255, 190)
local DARK_RUNE = Color3.fromRGB(70, 90, 80)

local function fxPart(props, class: string?): BasePart
	local p = Instance.new(class or "Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for k, v in props do
		p[k] = v
	end
	p.Parent = deps.fxFolder
	return p
end

-- light the runes of every shrine this player has found
local lit = {}
local function relight()
	local wild = workspace:FindFirstChild("Thornwild")
	local state = deps.getState()
	if not wild or not state then
		return
	end
	local found = state.found or {}
	for _, m in wild:GetChildren() do
		local id = string.match(m.Name, "^Wayshrine_(.+)$")
		if id then
			local on = found[id] == true
			if lit[m] ~= on then
				lit[m] = on
				for _, d in m:GetDescendants() do
					if d.Name == "Rune" and d:IsA("BasePart") then
						TweenService:Create(d, TweenInfo.new(1.2), { Color = if on then JADE else DARK_RUNE }):Play()
					elseif d.Name == "RuneLight" and d:IsA("PointLight") then
						TweenService:Create(d, TweenInfo.new(1.2), { Brightness = if on then 1.6 else 0 }):Play()
					elseif d.Name == "Pool" and d:IsA("BasePart") then
						d.Material = if on then Enum.Material.Neon else Enum.Material.Glass
						d.Color = if on then Color3.fromRGB(110, 230, 200) else Color3.fromRGB(110, 200, 190)
					end
				end
			end
		end
	end
end

local function pillar(at: Vector3)
	-- a column of light pours up out of the basin, runes ring outward over the ground
	local beam = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = JADE, Transparency = 0.3, Size = Vector3.new(0.5, 3, 3), CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)) })
	TweenService:Create(beam, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Size = Vector3.new(60, 2.2, 2.2), CFrame = CFrame.new(at + Vector3.new(0, 30, 0)) * CFrame.Angles(0, 0, math.rad(90)) }):Play()
	TweenService:Create(beam, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6), { Transparency = 1, Size = Vector3.new(60, 0.2, 0.2) }):Play()
	Debris:AddItem(beam, 1.9)
	local g = at - Vector3.new(0, 2.8, 0)
	for k = 0, 2 do
		task.delay(k * 0.22, function()
			local ring = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = JADE, Transparency = 0.2, Size = Vector3.new(0.1, 2, 2), CFrame = CFrame.new(g + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)) })
			TweenService:Create(ring, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { Size = Vector3.new(0.1, 22, 22), Transparency = 1 }):Play()
			Debris:AddItem(ring, 1.2)
			-- rune glyphs riding the ring
			for i = 1, 8 do
				local a = i / 8 * math.pi * 2 + k
				local glyph = fxPart({ Material = Enum.Material.Neon, Color = JADE, Size = Vector3.new(0.7, 0.05, 0.7), CFrame = CFrame.new(g + Vector3.new(math.cos(a), 0.2, math.sin(a))) * CFrame.Angles(0, a, 0) })
				TweenService:Create(glyph, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { CFrame = CFrame.new(g + Vector3.new(math.cos(a) * 10, 0.2, math.sin(a) * 10)) * CFrame.Angles(0, a + 1.5, 0), Transparency = 1 }):Play()
				Debris:AddItem(glyph, 1.2)
			end
		end)
	end
	deps.sparksAt(at, JADE, 30)
end

local function healSwirl(at: Vector3)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for i = 1, 14 do
		task.delay(i * 0.04, function()
			local a = i / 14 * math.pi * 4
			local mote = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = JADE, Size = Vector3.one * 0.35, CFrame = CFrame.new(at) })
			local to = root.Position + Vector3.new(math.cos(a) * 1.5, -2 + i * 0.3, math.sin(a) * 1.5)
			TweenService:Create(mote, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { CFrame = CFrame.new(to) }):Play()
			TweenService:Create(mote, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.45), { Transparency = 1, Size = Vector3.one * 0.1 }):Play()
			Debris:AddItem(mote, 0.9)
		end)
	end
end

local function pickings(at: Vector3, kind: string, n: number, double: boolean, who: Player)
	local color = if kind == "Thornberry" then Color3.fromRGB(170, 30, 60) else Color3.fromRGB(176, 128, 82)
	deps.MobFx.leaves(at + Vector3.new(0, 1.2, 0), 6, 1)
	local root = who.Character and who.Character:FindFirstChild("HumanoidRootPart")
	for i = 1, math.min(n, 6) do
		local s = if kind == "Thornberry" then 0.35 else 0.55
		local p = fxPart({ Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Color = color, Size = Vector3.one * s, CFrame = CFrame.new(at + Vector3.new(rng:NextNumber(-1, 1), 1, rng:NextNumber(-1, 1))) })
		local up = p.Position + Vector3.new(rng:NextNumber(-1.2, 1.2), 2.2 + rng:NextNumber(0, 1), rng:NextNumber(-1.2, 1.2))
		TweenService:Create(p, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { CFrame = CFrame.new(up) }):Play()
		task.delay(0.25 + i * 0.04, function()
			local target = if root then root.Position else at
			TweenService:Create(p, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(target), Size = Vector3.one * 0.1 }):Play()
		end)
		Debris:AddItem(p, 0.6 + i * 0.04)
	end
	if double and who == player then
		deps.sparksAt(at + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 230, 140), 16)
	end
end

local function cacheBurst(at: Vector3?)
	if not at then
		return
	end
	deps.burstAt(at, Color3.fromRGB(120, 96, 70), 14, 1.6)
	deps.sparksAt(at + Vector3.new(0, 1, 0), Color3.fromRGB(255, 214, 110), 40)
	for _ = 1, 12 do
		local coin = fxPart({ Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal, Color = Color3.fromRGB(240, 196, 80), Reflectance = 0.3, Size = Vector3.new(0.12, 0.6, 0.6), CFrame = CFrame.new(at + Vector3.new(0, 1.2, 0)) })
		coin.Anchored = false
		coin.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(18, 26), rng:NextNumber(-8, 8))
		coin.AssemblyAngularVelocity = rng:NextUnitVector() * 15
		TweenService:Create(coin, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 1.1), { Transparency = 1 }):Play()
		Debris:AddItem(coin, 1.6)
	end
end

function WildsFx.init(d)
	deps = d
	d.Remotes.Wilds.OnClientEvent:Connect(function(kind, a, b, c, e, f)
		if kind == "shrine" then
			pillar(a)
			task.delay(0.3, relight)
		elseif kind == "heal" then
			healSwirl(a)
		elseif kind == "forage" then
			pickings(a, b, c, e, f)
		elseif kind == "cache" then
			cacheBurst(a)
		end
	end)
	task.spawn(function()
		while true do
			relight()
			task.wait(1.5)
		end
	end)
end

return WildsFx
