-- Health bars over monsters: a slanted, blade-edged bar with the monster's name, shown once it's hurt
-- or when you come close, fading out when you walk away. The Gale Warden has its own screen bar, and the
-- special beasts (Cache Warden, Gloam Mistling) carry their own nameplates, so they're skipped.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local HealthTrail = require(script.Parent:WaitForChild("HealthTrail"))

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
	-- Moonveil
	Petalwolf = { name = "Petalwolf", sub = "Meadow hunter", light = Color3.fromRGB(255, 200, 222), deep = Color3.fromRGB(214, 92, 140), frame = Color3.fromRGB(236, 140, 180) },
	Rootwarden = { name = "Rootwarden", sub = "Old grove keeper", light = Color3.fromRGB(200, 232, 170), deep = Color3.fromRGB(92, 140, 70), frame = Color3.fromRGB(140, 180, 110) },
	CamelliaMantis = { name = "Camellia Mantis", sub = "Blossom duellist", light = Color3.fromRGB(255, 186, 196), deep = Color3.fromRGB(200, 60, 90), frame = Color3.fromRGB(230, 110, 130) },
	Tidepin = { name = "Tidepin", sub = "Lotus shore stinger", light = Color3.fromRGB(180, 236, 236), deep = Color3.fromRGB(50, 150, 160), frame = Color3.fromRGB(100, 190, 200) },
	Shardbat = { name = "Shardbat", sub = "Crystal flitter", light = Color3.fromRGB(214, 200, 255), deep = Color3.fromRGB(110, 90, 220), frame = Color3.fromRGB(160, 140, 240) },
}
-- a Moonlit beast (server Hunts): silver-blue, named "Moonlit ...", whatever its kind
local MOONLIT = { sub = "Rare - drops a Moonlit Petal", light = Color3.fromRGB(226, 242, 255), deep = Color3.fromRGB(120, 170, 255), frame = Color3.fromRGB(200, 230, 255) }
local DEFAULT = { name = nil, sub = nil, light = Color3.fromRGB(255, 220, 200), deep = Color3.fromRGB(200, 70, 60), frame = Color3.fromRGB(200, 120, 100) }
local EMBER = Color3.fromRGB(240, 70, 50)

local function hasOwnPlate(m: Model): boolean
	local root = m.PrimaryPart
	-- (a boss with a BossName has the screen bar instead)
	return m.Name == "Boss" or m:GetAttribute("BossName") ~= nil or (root ~= nil and root:FindFirstChild("Nameplate") ~= nil)
end

-- Slanted shapes. Roblox UI has no slanted edges, and it doesn't reliably clip turned frames, so a
-- slanted band is built from one-pixel rows, each shifted sideways by the lean: an exact, crisp
-- parallelogram at the bar's own pixel size, and each row can take its own shade, so the fill gets a
-- true light-on-top, deep-below gradient. A band covers rows y0..y1-1 between the lines
-- x + LEAN * y = c0 and x + LEAN * y = c1 (pixels, in its parent's space).
local LEAN = 0.85 -- how far the edges lean: about 40 degrees off upright
local function placeBand(f: Frame, c0: number, c1: number)
	local y0 = f:GetAttribute("Y0")
	local w = math.max(0, c1 - c0)
	for _, row in f:GetChildren() do
		local y = y0 + row.LayoutOrder
		row.Position = UDim2.fromOffset(math.floor(c0 - LEAN * (y + 0.5) + 0.5), y)
		row.Size = UDim2.fromOffset(math.floor(w + 0.5), 1)
		row.Visible = w >= 0.5
	end
end
-- colour the rows: `top` on the first row blending to `bottom` on the last (and `mid` between them)
local function paint(f: Frame, top: Color3, bottom: Color3?, mid: Color3?)
	local rows = f:GetChildren()
	local n = math.max(1, #rows - 1)
	for _, row in rows do
		local t = row.LayoutOrder / n
		local c = if not bottom then top
			elseif mid then (if t < 0.5 then top:Lerp(mid, t * 2) else mid:Lerp(bottom, (t - 0.5) * 2))
			else top:Lerp(bottom, t)
		row.BackgroundColor3 = c
	end
end
local function fade(f: Frame, transparency: number)
	for _, row in f:GetChildren() do
		row.BackgroundTransparency = transparency
	end
end
local function band(parent: Instance, y0: number, y1: number, c0: number, c1: number, color: Color3, z: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = z
	f:SetAttribute("Y0", y0)
	for k = 0, y1 - y0 - 1 do
		local row = Instance.new("Frame")
		row.LayoutOrder = k
		row.BackgroundColor3 = color
		row.BorderSizePixel = 0
		row.ZIndex = z
		row.Parent = f
	end
	placeBand(f, c0, c1)
	f.Parent = parent
	return f
end

local FONT = Font.new("rbxasset://fonts/families/Sarpanch.json", Enum.FontWeight.Bold)
local FONT_SMALL = Font.new("rbxasset://fonts/families/Sarpanch.json", Enum.FontWeight.Medium)
local INK = Color3.fromRGB(12, 10, 16)

local function label(parent: Instance, text: string, font: Font, size: number, color: Color3, pos: UDim2, sz: UDim2, align: Enum.TextXAlignment): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position, t.Size = pos, sz
	t.FontFace = font
	t.TextSize = size
	t.TextColor3 = color
	t.TextXAlignment = align
	t.Text = text
	local st = Instance.new("UIStroke")
	st.Color = INK
	st.Thickness = 1.5
	st.Transparency = 0.1
	st.Parent = t
	t.Parent = parent
	return t
end

-- Each bar: a diamond badge in the monster's colour, its name in a sharp, angular face with the
-- numbers to the right, then a slanted blade of a bar - a dark slot with a coloured edge, the fill
-- leaning with it, a pale "recent damage" sliver, slanted quarter notches - and the epithet under it
-- on a fine line that tapers to nothing.
local W, H = 168, 11 -- the bar itself
local function add(m: Instance)
	if not m:IsA("Model") or bars[m] then
		return
	end
	-- A monster far away streams in without its body; wait for it however long that takes (giving up
	-- after a few seconds left whole islands of monsters with no bar).
	local root = m.PrimaryPart or m:FindFirstChild("Root")
	while not root and m.Parent do
		task.wait(0.5)
		root = m.PrimaryPart or m:FindFirstChild("Root")
	end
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
	if m:GetAttribute("Moonlit") then
		st = table.clone(MOONLIT)
		st.name = m:GetAttribute("Title") or ("Moonlit " .. m.Name)
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "MobBar"
	bb.Adornee = root
	bb.Size = UDim2.fromOffset(196, 60)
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
	local x0 = (196 - W) / 2
	-- the badge: a small diamond, a dark core and a bright point of colour
	local badge = Instance.new("Frame")
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromOffset(x0 + 7, 12)
	badge.Size = UDim2.fromOffset(11, 11)
	badge.Rotation = 45
	badge.BackgroundColor3 = st.frame
	badge.BorderSizePixel = 0
	badge.Parent = group
	local core = Instance.new("Frame")
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.fromOffset(6, 6)
	core.BackgroundColor3 = INK
	core.BorderSizePixel = 0
	core.Parent = badge
	local gem = Instance.new("Frame")
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Position = UDim2.fromScale(0.5, 0.5)
	gem.Size = UDim2.fromOffset(3, 3)
	gem.BackgroundColor3 = st.light
	gem.BorderSizePixel = 0
	gem.Parent = core
	label(group, string.upper(st.name or m.Name), FONT, 17, st.light, UDim2.fromOffset(x0 + 17, 2), UDim2.fromOffset(110, 20), Enum.TextXAlignment.Left)
	local num = label(group, "", FONT_SMALL, 12, Color3.fromRGB(236, 236, 240), UDim2.fromOffset(x0 + W - 70, 6), UDim2.fromOffset(70, 14), Enum.TextXAlignment.Right)
	-- the blade: a coloured edge band, the dark slot two pixels inside it, then the bars
	local blade = Instance.new("Frame")
	blade.BackgroundTransparency = 1
	blade.Position = UDim2.fromOffset(x0, 23)
	blade.Size = UDim2.fromOffset(W, H)
	blade.Parent = group
	local c0, c1 = LEAN * H, W
	local edge = band(blade, 0, H, c0, c1, st.frame, 1)
	paint(edge, st.light:Lerp(st.frame, 0.4), st.frame:Lerp(INK, 0.35))
	local i0, i1 = c0 + 2.5, c1 - 2.5
	local s0, s1 = 2, H - 2 -- the slot's rows
	band(blade, s0, s1, i0, i1, Color3.fromRGB(20, 18, 26), 2)
	local lag = band(blade, s0, s1, i0, i1, Color3.fromRGB(255, 240, 214), 3)
	local fill = band(blade, s0, s1, i0, i1, st.light, 4)
	paint(fill, st.light, st.deep)
	-- quarter notches, slanted with the blade
	for q = 1, 3 do
		local c = i0 + (i1 - i0) * q / 4
		local t = band(blade, s0, s1, c - 0.5, c + 0.5, INK, 5)
		fade(t, 0.3)
	end
	-- the epithet under the bar, on a fine line that tapers away to the right
	local line = Instance.new("Frame")
	line.Position = UDim2.fromOffset(x0 + 4, 39)
	line.Size = UDim2.fromOffset(W - 4, 1)
	line.BackgroundColor3 = st.frame
	line.BorderSizePixel = 0
	local lg = Instance.new("UIGradient")
	lg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.6, 0.6), NumberSequenceKeypoint.new(1, 1) })
	lg.Parent = line
	line.Parent = group
	local sub = label(group, if st.sub then string.upper(st.sub) else "", FONT_SMALL, 10, st.light:Lerp(Color3.fromRGB(240, 240, 240), 0.55), UDim2.fromOffset(x0 + 4, 41), UDim2.fromOffset(W, 12), Enum.TextXAlignment.Left)
	sub.TextTransparency = 0.1
	bb.Parent = player:WaitForChild("PlayerGui")
	local hp0 = m:GetAttribute("HP") or 1
	local trail = HealthTrail.new(math.clamp(hp0 / math.max(m:GetAttribute("MaxHP") or 1, 1), 0, 1))
	bars[m] = { bb = bb, group = group, fill = fill, st = st, lag = lag, num = num, root = root, trail = trail, critAt = -100, hurtAt = -100, i0 = i0, i1 = i1, edge = edge, gem = gem }
	m:GetAttributeChangedSignal("HP"):Connect(function()
		local b = bars[m]
		if b then
			b.hurtAt = os.clock()
		end
	end)
	-- the body streams out and back in as you move away and return: follow the new one
	m.ChildAdded:Connect(function(c)
		local b = bars[m]
		if b and c.Name == "Root" and c:IsA("BasePart") then
			b.root = c
			b.bb.Adornee = c
		end
	end)
	m.AncestryChanged:Connect(function(_, parent)
		if not parent and bars[m] then
			bars[m].bb:Destroy()
			bars[m] = nil
		end
	end)
end

-- The boss bar: pinned to the top of the screen and built to feel heavier than the field bars. The
-- name in a blackletter face over a long slanted blade with a gold rim, diamond caps at both ends,
-- gold notches where the fight changes phase (two thirds and one third), a pale "recent damage"
-- sliver, a light glint that sweeps along the fill, and below it the numbers. Under a quarter the
-- fill turns to embers and the rim and caps pulse red.
local BOSS_FONT = Font.new("rbxasset://fonts/families/GrenzeGotisch.json", Enum.FontWeight.Bold)
local GOLD = Color3.fromRGB(232, 198, 120)
local GOLD_DEEP = Color3.fromRGB(120, 86, 40)
local STORM_LIGHT = Color3.fromRGB(196, 238, 255)
local STORM_DEEP = Color3.fromRGB(52, 108, 196)
local function diamond(parent: Instance, pos: UDim2, size: number, color: Color3, inner: Color3?): Frame
	local d = Instance.new("Frame")
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Position = pos
	d.Size = UDim2.fromOffset(size, size)
	d.Rotation = 45
	d.BackgroundColor3 = color
	d.BorderSizePixel = 0
	d.ZIndex = 6
	d.Parent = parent
	if inner then
		local c = Instance.new("Frame")
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		c.Position = UDim2.fromScale(0.5, 0.5)
		c.Size = UDim2.fromScale(0.5, 0.5)
		c.BackgroundColor3 = inner
		c.BorderSizePixel = 0
		c.ZIndex = 7
		c.Parent = d
	end
	return d
end

function MobBars.boss(parent: Instance)
	local BW, BH = 520, 22
	local root = Instance.new("Frame")
	root.Name = "BossBar"
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0, 8)
	root.Size = UDim2.fromOffset(BW + 40, 84)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = parent
	local x0 = 20
	local name = label(root, "", BOSS_FONT, 32, Color3.fromRGB(248, 244, 236), UDim2.fromOffset(0, -4), UDim2.new(1, 0, 0, 34), Enum.TextXAlignment.Center)
	name.ZIndex = 6
	-- fine gold rules either side of the name, fading outwards
	for side = -1, 1, 2 do
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5)
		r.Position = UDim2.new(0.5, side * 138, 0, 14)
		r.Size = UDim2.fromOffset(130, 1)
		r.BackgroundColor3 = GOLD
		r.BorderSizePixel = 0
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new(if side < 0 then 1 else 0.1, if side < 0 then 0.1 else 1)
		g.Parent = r
		r.Parent = root
		diamond(root, UDim2.new(0.5, side * 134, 0, 14), 6, GOLD)
	end
	-- the blade
	local blade = Instance.new("Frame")
	blade.BackgroundTransparency = 1
	blade.Position = UDim2.fromOffset(x0, 34)
	blade.Size = UDim2.fromOffset(BW, BH)
	blade.ZIndex = 2
	blade.Parent = root
	local c0, c1 = LEAN * BH, BW
	local rim = band(blade, 0, BH, c0, c1, GOLD, 1)
	paint(rim, Color3.fromRGB(255, 240, 200), GOLD_DEEP, GOLD)
	local i0, i1 = c0 + 4, c1 - 4
	local s0, s1 = 4, BH - 4
	band(blade, s0, s1, i0, i1, Color3.fromRGB(16, 14, 22), 2)
	local lag = band(blade, s0, s1, i0, i1, Color3.fromRGB(255, 244, 222), 3)
	local fill = band(blade, s0, s1, i0, i1, STORM_LIGHT, 4)
	paint(fill, STORM_LIGHT, STORM_DEEP)
	-- a glint that sweeps along the fill
	local glint = band(blade, s0, s1, i0, i0 + 18, Color3.new(1, 1, 1), 5)
	fade(glint, 1)
	-- phase notches: a gold slash through the bar with an ink border, and a small diamond above it
	for _, f in { 2 / 3, 1 / 3 } do
		local c = i0 + (i1 - i0) * f
		band(blade, 0, BH, c - 2, c + 2, INK, 6)
		band(blade, 1, BH - 1, c - 0.8, c + 0.8, GOLD, 7)
		diamond(root, UDim2.fromOffset(x0 + c + 0.5, 30), 9, GOLD, INK)
	end
	-- diamond caps at both ends of the blade
	-- (centred on the slanted ends at mid-height, where the ends sit LEAN * BH / 2 in from their tops)
	local capL = diamond(root, UDim2.fromOffset(x0 + c0 - LEAN * BH / 2 - 1, 34 + BH / 2), 26, GOLD, INK)
	local capR = diamond(root, UDim2.fromOffset(x0 + c1 - LEAN * BH / 2 + 1, 34 + BH / 2), 26, GOLD, INK)
	local gemL = capL:FindFirstChildWhichIsA("Frame")
	local gemR = capR:FindFirstChildWhichIsA("Frame")
	local num = label(root, "", FONT, 16, Color3.fromRGB(240, 240, 244), UDim2.fromOffset(x0, 60), UDim2.fromOffset(BW - 14, 18), Enum.TextXAlignment.Right)
	local sub = label(root, "", FONT, 14, GOLD, UDim2.fromOffset(x0 + 18, 60), UDim2.fromOffset(BW / 2, 18), Enum.TextXAlignment.Left)

	local trail = HealthTrail.new(1)
	local lastModel, lastHP, hurtAt, lastStep = nil, nil, -100, os.clock()
	local wasEnraged = false
	local api = { root = root }
	function api.update(model: Model?, show: boolean)
		root.Visible = show
		if not show or not model then
			lastHP, lastModel = nil, nil
			return
		end
		local hp = model:GetAttribute("HP") or 0
		local max = math.max(1, model:GetAttribute("MaxHP") or 1)
		local frac = math.clamp(hp / max, 0, 1)
		local now = os.clock()
		local dt = math.min(now - lastStep, 0.1)
		lastStep = now
		if model ~= lastModel then
			lastModel = model -- a new boss, or back in sight: no animation from stale values
			trail:reset(frac)
		elseif lastHP and hp < lastHP then
			hurtAt = now
		end
		lastHP = hp
		name.Text = model:GetAttribute("BossName") or "Boss"
		sub.Text = if frac <= 1 / 3 then "FINAL PHASE" elseif frac <= 2 / 3 then "PHASE II" else "PHASE I"
		num.Text = string.format("%s / %s", tostring(math.max(0, math.ceil(hp))), tostring(math.floor(max)))
		-- the fill eases to its new length; the pale sliver waits a moment, then drains after it
		trail:set(frac, now)
		local shown, lagFrac = trail:step(now, dt)
		placeBand(fill, i0, i0 + (i1 - i0) * shown)
		placeBand(lag, i0, i0 + (i1 - i0) * lagFrac)
		-- the glint runs along the filled part every 2.4 s
		local t = (now % 2.4) / 1.1
		local fillEnd = i0 + (i1 - i0) * shown
		if t <= 1 and fillEnd - i0 > 20 then
			local gx = i0 + (fillEnd - i0 - 18) * t
			placeBand(glint, gx, gx + 18)
			fade(glint, 0.5 + 0.45 * math.abs(t * 2 - 1))
		else
			fade(glint, 1)
		end
		-- enraged under a quarter: ember fill, the rim and caps pulse red
		local enraged = frac < 0.25
		local pulse = if enraged then 0.5 + 0.5 * math.sin(now * 7) else 0
		if enraged ~= wasEnraged or enraged then
			wasEnraged = enraged
			if enraged then
				paint(fill, Color3.fromRGB(255, 196, 150), EMBER)
			else
				paint(fill, STORM_LIGHT, STORM_DEEP)
			end
			paint(rim, Color3.fromRGB(255, 240, 200):Lerp(EMBER, pulse * 0.6), GOLD_DEEP:Lerp(EMBER, pulse * 0.8), GOLD:Lerp(EMBER, pulse * 0.8))
		end
		local rimC = GOLD:Lerp(EMBER, pulse * 0.8)
		capL.BackgroundColor3, capR.BackgroundColor3 = rimC, rimC
		gemL.BackgroundColor3 = INK:Lerp(EMBER, pulse)
		gemR.BackgroundColor3 = gemL.BackgroundColor3
		sub.TextColor3 = if enraged then EMBER:Lerp(Color3.new(1, 1, 1), 0.3) else GOLD
		-- a short shake when struck hard
		local k = math.max(0, 1 - (now - hurtAt) / 0.18)
		root.Position = UDim2.new(0.5, (math.random() - 0.5) * 4 * k, 0, 8 + (math.random() - 0.5) * 3 * k)
	end
	return api
end

-- a true critical on this monster: its bar's edge lights up once (the caller checks Flashes)
function MobBars.crit(m: Instance?)
	local b = m and bars[m :: any]
	if b then
		b.critAt = os.clock()
	end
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
			-- the fill eases to the confirmed health and the pale bar shows the recent loss, then
			-- drains after it (HealthTrail: 120 ms ease, 180 ms hold, 280 ms drain)
			b.trail:set(frac, now)
			local shown, behind = b.trail:step(now, dt)
			if b.fillAt ~= shown then -- rows are only moved when the value changes
				b.fillAt = shown
				placeBand(b.fill, b.i0, b.i0 + (b.i1 - b.i0) * shown)
			end
			-- below a third, the colour bleeds to ember red
			-- a critical lights the bar's edge once, briefly (crit(); skipped with Flashes off)
			local glow = math.clamp(1 - (now - b.critAt) / 0.22, 0, 1)
			local low = math.clamp((0.34 - frac) / 0.2, 0, 1)
			if b.low ~= low or glow > 0 or b.glowing then
				b.low = low
				b.glowing = glow > 0
				paint(b.fill, b.st.light:Lerp(EMBER:Lerp(Color3.new(1, 1, 1), 0.3), low), b.st.deep:Lerp(EMBER, low))
				-- the edge and the badge burn red with it
				local fr = b.st.frame:Lerp(EMBER, low)
				local hot = Color3.fromRGB(255, 214, 150)
				paint(b.edge, b.st.light:Lerp(fr, 0.4):Lerp(EMBER, low * 0.5):Lerp(hot, glow * 0.8), fr:Lerp(INK, 0.35):Lerp(hot, glow * 0.5))
				b.gem.BackgroundColor3 = b.st.light:Lerp(EMBER, low)
			end
			b.num.Text = string.format("%d/%d", math.max(0, math.ceil(hp)), max)
			if b.lagAt ~= behind then
				b.lagAt = behind
				placeBand(b.lag, b.i0, b.i0 + (b.i1 - b.i0) * behind)
			end
			local dist = if me then (b.root.Position - me.Position).Magnitude else math.huge
			local want = if (dist < SHOW_NEAR or (frac < 1 and dist < 60) or now - b.hurtAt < 4) and hp > 0 then 0 else 1
			b.group.GroupTransparency += (want - b.group.GroupTransparency) * math.min(1, dt * 8)
			b.bb.Enabled = b.group.GroupTransparency < 0.99
		end
	end)
end

return MobBars
