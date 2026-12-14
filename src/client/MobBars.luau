-- Health bars over monsters: a slim bar with the monster's name, shown once it's hurt or when you
-- come close, fading out when you walk away. The Gale Warden has its own screen bar, and the
-- special beasts (Cache Warden, Gloam Mistling) carry their own nameplates, so they're skipped.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local MobBars = {}

local player = Players.LocalPlayer
local SHOW_NEAR = 22 -- studs: closer than this, the bar shows even at full health
local bars: { [Model]: any } = {}

-- each kind of monster wears its own colours: a name tinted to match, an epithet under it, and a
-- framed bar filled with that colour (shifting to an ember red as it nears death)
local STYLE = {
	Bramblehog = { name = "Bramblehog", sub = "Thornwild boar", light = Color3.fromRGB(196, 236, 130), deep = Color3.fromRGB(86, 140, 44), frame = Color3.fromRGB(120, 170, 70) },
	Mistling = { name = "Mistling", sub = "Spire stalker", light = Color3.fromRGB(214, 188, 255), deep = Color3.fromRGB(122, 82, 220), frame = Color3.fromRGB(160, 120, 240) },
	Stormhorn = { name = "Stormhorn", sub = "Storm brute", light = Color3.fromRGB(170, 214, 255), deep = Color3.fromRGB(56, 112, 222), frame = Color3.fromRGB(100, 160, 240) },
}
local DEFAULT = { name = nil, sub = nil, light = Color3.fromRGB(255, 220, 200), deep = Color3.fromRGB(200, 70, 60), frame = Color3.fromRGB(200, 120, 100) }
local EMBER = Color3.fromRGB(240, 70, 50)

local function hasOwnPlate(m: Model): boolean
	local root = m.PrimaryPart
	return m.Name == "Boss" or (root ~= nil and root:FindFirstChild("Nameplate") ~= nil)
end

local function add(m: Instance)
	if not m:IsA("Model") or bars[m] then
		return
	end
	local root = m.PrimaryPart or m:WaitForChild("Root", 5)
	if not root or not m.Parent then
		return
	end
	task.wait() -- the server adds a special beast's nameplate in the same frame it spawns
	if hasOwnPlate(m) or m:GetAttribute("Dummy") then
		return
	end
	local scale = m:GetAttribute("Scale") or 1
	local radius = m:GetAttribute("Radius") or 1.5
	local st = STYLE[m.Name] or DEFAULT
	local bb = Instance.new("BillboardGui")
	bb.Name = "MobBar"
	bb.Adornee = root
	bb.Size = UDim2.fromOffset(170, 52)
	bb.StudsOffsetWorldSpace = Vector3.new(0, radius * 1.4 + 1.6 * scale, 0)
	bb.MaxDistance = 70
	bb.LightInfluence = 0
	bb.AlwaysOnTop = false
	bb.ResetOnSpawn = false
	local group = Instance.new("CanvasGroup")
	group.BackgroundTransparency = 1
	group.Size = UDim2.fromScale(1, 1)
	group.GroupTransparency = 1
	group.Parent = bb
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 18)
	name.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	name.TextSize = 17
	name.TextColor3 = st.light
	name.Text = st.name or m.Name
	local ns = Instance.new("UIStroke")
	ns.Color = Color3.fromRGB(16, 14, 20)
	ns.Thickness = 1.6
	ns.Transparency = 0.15
	ns.Parent = name
	name.Parent = group
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(0, 18)
	sub.Size = UDim2.new(1, 0, 0, 12)
	sub.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
	sub.TextSize = 11
	sub.TextColor3 = st.light:Lerp(Color3.fromRGB(240, 240, 240), 0.55)
	sub.TextTransparency = 0.15
	sub.Text = if st.sub then string.upper(st.sub) else ""
	local ss = Instance.new("UIStroke")
	ss.Color = Color3.fromRGB(16, 14, 20)
	ss.Thickness = 1.3
	ss.Transparency = 0.1
	ss.Parent = sub
	sub.Parent = group
	-- the bar: a dark slot in a thin coloured frame, slightly squared off
	local back = Instance.new("Frame")
	back.Position = UDim2.new(0.06, 0, 0, 33)
	back.Size = UDim2.new(0.88, 0, 0, 14)
	back.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
	back.BackgroundTransparency = 0.1
	back.BorderSizePixel = 0
	back.ClipsDescendants = true
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 3)
	local frame = Instance.new("UIStroke")
	frame.Color = st.frame
	frame.Thickness = 1.2
	frame.Transparency = 0.2
	frame.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	frame.Parent = back
	back.Parent = group
	-- a pale "recent damage" bar that drains after the real one
	local lag = Instance.new("Frame")
	lag.Size = UDim2.fromScale(1, 1)
	lag.BackgroundColor3 = Color3.fromRGB(255, 240, 214)
	lag.BackgroundTransparency = 0.15
	lag.BorderSizePixel = 0
	Instance.new("UICorner", lag).CornerRadius = UDim.new(0, 3)
	lag.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(st.light, st.deep)
	grad.Parent = fill
	fill.Parent = back
	-- quarter marks across the bar, so a big hit reads at a glance
	for q = 1, 3 do
		local tick = Instance.new("Frame")
		tick.Position = UDim2.fromScale(q / 4, 0)
		tick.Size = UDim2.new(0, 1, 1, 0)
		tick.BackgroundColor3 = Color3.fromRGB(14, 12, 16)
		tick.BackgroundTransparency = 0.45
		tick.BorderSizePixel = 0
		tick.ZIndex = 2
		tick.Parent = back
	end
	-- the numbers, over the bar: "96 / 150"
	local num = Instance.new("TextLabel")
	num.BackgroundTransparency = 1
	num.Size = UDim2.fromScale(1, 1)
	num.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	num.TextSize = 11
	num.TextColor3 = Color3.new(1, 1, 1)
	num.ZIndex = 3
	local nst = Instance.new("UIStroke")
	nst.Color = Color3.fromRGB(10, 10, 12)
	nst.Thickness = 1
	nst.Transparency = 0.2
	nst.Parent = num
	num.Parent = back
	bb.Parent = player:WaitForChild("PlayerGui")
	bars[m] = { bb = bb, group = group, fill = fill, grad = grad, st = st, lag = lag, num = num, root = root, lagFrac = 1, hurtAt = -100, lastHP = m:GetAttribute("HP") }
	m:GetAttributeChangedSignal("HP"):Connect(function()
		local b = bars[m]
		if b then
			b.hurtAt = os.clock()
		end
	end)
	m.AncestryChanged:Connect(function(_, parent)
		if not parent and bars[m] then
			bars[m].bb:Destroy()
			bars[m] = nil
		end
	end)
end

function MobBars.init()
	for _, m in CollectionService:GetTagged("Monster") do
		task.spawn(add, m)
	end
	CollectionService:GetInstanceAddedSignal("Monster"):Connect(function(m)
		task.spawn(add, m)
	end)
	RunService.RenderStepped:Connect(function(dt)
		local char = player.Character
		local me = char and char:FindFirstChild("HumanoidRootPart")
		local now = os.clock()
		for m, b in bars do
			local hp, max = m:GetAttribute("HP") or 1, m:GetAttribute("MaxHP") or 1
			local frac = math.clamp(hp / math.max(max, 1), 0, 1)
			b.fill.Size = UDim2.fromScale(frac, 1)
			-- below a third, the colour bleeds to ember red
			local low = math.clamp((0.34 - frac) / 0.2, 0, 1)
			if b.low ~= low then
				b.low = low
				b.grad.Color = ColorSequence.new(b.st.light:Lerp(EMBER:Lerp(Color3.new(1, 1, 1), 0.3), low), b.st.deep:Lerp(EMBER, low))
			end
			b.num.Text = string.format("%d / %d", math.max(0, math.ceil(hp)), max)
			-- the pale bar waits a moment, then drains down to the real one
			if b.lagFrac < frac then
				b.lagFrac = frac
			elseif now - b.hurtAt > 0.35 then
				b.lagFrac = math.max(frac, b.lagFrac - dt * 1.2)
			end
			b.lag.Size = UDim2.fromScale(b.lagFrac, 1)
			local dist = if me then (b.root.Position - me.Position).Magnitude else math.huge
			local want = if (dist < SHOW_NEAR or (frac < 1 and dist < 60) or now - b.hurtAt < 4) and hp > 0 then 0 else 1
			b.group.GroupTransparency += (want - b.group.GroupTransparency) * math.min(1, dt * 8)
			b.bb.Enabled = b.group.GroupTransparency < 0.99
		end
	end)
end

return MobBars
