-- Thornwild effects (client): wayshrine runes glow once *you* have found them, attuning raises a
-- pillar of light and rings of runes, foraging shakes the bush and pops the pickings toward you,
-- digging up the daily cache bursts gold out of the earth.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

-- Plays a tween after `delay` seconds. A tween given its delay through TweenInfo counts down from the
-- moment it is played and cancels any tween already running on the same property, so a "rise, then
-- sink later" pair would never rise; this starts the later tween only when its time comes.
local function playLater(inst: Instance, info: TweenInfo, goal, delay: number)
	task.delay(delay, function()
		if inst.Parent then
			TweenService:Create(inst, info, goal):Play()
		end
	end)
end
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
	playLater(beam, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Size = Vector3.new(60, 0.2, 0.2) }, 0.6)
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
			playLater(mote, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Size = Vector3.one * 0.1 }, 0.45)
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
		playLater(coin, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In), { Transparency = 1 }, 1.1)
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
	-- In the Thornwild the air thickens: a green-grey mist closes in, so the woods feel deep and the
	-- far side of the island is lost in haze. The server drives the Atmosphere for the day/night
	-- cycle; we blend over whatever it last set (noticing when it writes a new value).
	local Lighting = game:GetService("Lighting")
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local base = atm and { Density = atm.Density, Haze = atm.Haze, Color = atm.Color, Offset = atm.Offset }
	local wrote = {}
	local fog = 0
	local FOG = { Density = 0.72, Haze = 3.2, Color = Color3.fromRGB(172, 196, 182), Offset = 0.14 }
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		local wild = workspace:FindFirstChild("Thornwild")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local inside = false
		if wild and root then
			local c, r = wild:GetAttribute("Center"), wild:GetAttribute("Radius")
			if c and r then
				local d = Vector3.new(root.Position.X - c.X, 0, root.Position.Z - c.Z).Magnitude
				inside = d < r + 40 and math.abs(root.Position.Y - c.Y) < 150
			end
			-- the SAFE ZONE hologram bobs gently and breathes
			local holo = wild:FindFirstChild("SafeRing") and wild.SafeRing:FindFirstChild("SafeHologram")
			if holo then
				local home = holo:GetAttribute("Home") or holo.Position
				holo:SetAttribute("Home", home)
				local t = os.clock()
				holo.CFrame = CFrame.new(home + Vector3.new(0, math.sin(t * 1.3) * 0.5, 0))
				local gui = holo:FindFirstChild("Hologram")
				if gui and gui:FindFirstChild("Title") then
					gui.Title.TextTransparency = 0.08 + (math.sin(t * 2.4) * 0.5 + 0.5) * 0.18
				end
			end
		end
		-- fireflies wake at dusk and settle at dawn
		if wild then
			local clock = Lighting.ClockTime
			local night = if clock >= 19 or clock < 5 then 1 elseif clock >= 17 then (clock - 17) / 2 elseif clock < 7 then (7 - clock) / 2 else 0
			local rate = math.floor(night * 6 + 0.5)
			-- (re-applied every few seconds too, for patches that stream in later)
			if rate ~= wild:GetAttribute("FireflyRate") or os.clock() - (wild:GetAttribute("FireflyScan") or 0) > 3 then
				wild:SetAttribute("FireflyRate", rate)
				wild:SetAttribute("FireflyScan", os.clock())
				local mistModel = wild:FindFirstChild("Mist")
				if mistModel then
					for _, a in mistModel:GetChildren() do
						local e = a:FindFirstChild("Fireflies")
						if e then
							e.Rate = rate
						end
					end
				end
			end
		end
		-- (just back from another window: snap, so the fog is not seen rolling back in)
		local refocus = player:GetAttribute("SkyRefocus")
		local snap = type(refocus) == "number" and os.clock() - refocus < 0.2
		fog += ((if inside then 1 else 0) - fog) * (if snap then 1 else math.min(1, dt * 1.5))
		if atm and base then
			for k, v in base do
				if wrote[k] == nil or atm[k] ~= wrote[k] then
					base[k] = atm[k] -- the server moved it on (time of day)
				end
			end
			if fog > 0.002 or wrote.Density ~= nil then
				local d = base.Density + (FOG.Density - base.Density) * fog
				local h = base.Haze + (FOG.Haze - base.Haze) * fog
				local c = base.Color:Lerp(FOG.Color, fog * 0.8)
				local o = base.Offset + (FOG.Offset - base.Offset) * fog
				atm.Density, atm.Haze, atm.Color, atm.Offset = d, h, c, o
				wrote.Density, wrote.Haze, wrote.Color, wrote.Offset = atm.Density, atm.Haze, atm.Color, atm.Offset
				if fog <= 0.002 then
					wrote = {}
				end
			end
		end
	end)
end

return WildsFx
