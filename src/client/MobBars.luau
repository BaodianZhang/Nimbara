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

local NAMES = { Mistling = "Mistling", Stormhorn = "Stormhorn", Bramblehog = "Bramblehog" }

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
	local bb = Instance.new("BillboardGui")
	bb.Name = "MobBar"
	bb.Adornee = root
	bb.Size = UDim2.fromOffset(112, 30)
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
	name.Size = UDim2.new(1, 0, 0, 13)
	name.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	name.TextSize = 13
	name.TextColor3 = Color3.fromRGB(240, 236, 228)
	name.TextStrokeTransparency = 0.45
	name.Text = NAMES[m.Name] or m.Name
	name.Parent = group
	local back = Instance.new("Frame")
	back.Position = UDim2.new(0.05, 0, 0, 15)
	back.Size = UDim2.new(0.9, 0, 0, 12)
	back.BackgroundColor3 = Color3.fromRGB(28, 24, 30)
	back.BackgroundTransparency = 0.15
	back.BorderSizePixel = 0
	Instance.new("UICorner", back).CornerRadius = UDim.new(1, 0)
	back.Parent = group
	-- a pale "recent damage" bar that drains after the real one
	local lag = Instance.new("Frame")
	lag.Size = UDim2.fromScale(1, 1)
	lag.BackgroundColor3 = Color3.fromRGB(255, 236, 200)
	lag.BorderSizePixel = 0
	Instance.new("UICorner", lag).CornerRadius = UDim.new(1, 0)
	lag.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(232, 84, 72)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	fill.Parent = back
	-- the numbers, over the bar: "96 / 150"
	local num = Instance.new("TextLabel")
	num.BackgroundTransparency = 1
	num.Size = UDim2.fromScale(1, 1)
	num.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy)
	num.TextSize = 11
	num.TextColor3 = Color3.new(1, 1, 1)
	num.TextStrokeTransparency = 0.3
	num.ZIndex = 3
	num.Parent = back
	bb.Parent = player:WaitForChild("PlayerGui")
	bars[m] = { bb = bb, group = group, fill = fill, lag = lag, num = num, root = root, lagFrac = 1, hurtAt = -100, lastHP = m:GetAttribute("HP") }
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
