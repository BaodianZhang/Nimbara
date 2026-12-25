-- Loading screen: covers the screen while you join, fly between servers, or step through a portal,
-- and holds your character still until the ground under it has actually loaded - you appear in the
-- world exactly as the screen lifts, never falling through half-streamed terrain.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
ReplicatedFirst:RemoveDefaultLoadingScreen()

local TIPS = {
	"Hold a direction while you swing: your run carries straight into the combo.",
	"Press Q just as a monster strikes - a perfect dodge makes your next hit a critical.",
	"Inside a camp's green ring, nothing can hurt you.",
	"The Cache Warden guards a new hidden cache every day.",
	"Six old wayshrines are hidden in the Thornwild. Find them all for Sky Shards.",
	"Glowcaps light up after dusk - the Glowcap Hollow is best seen at night.",
	"Somewhere, a coin in the fountain at night does something special...",
	"Crops keep growing while you're away. Come back tomorrow for a full harvest!",
}

---------------------------------------------------------------------------------------------------
-- The screen: a painted sky scene, built from frames (no uploaded images). Layers, back to front: a three-stop
-- sky gradient, a star field that twinkles, the moon (or the sun) with a soft halo, two bands of cloud with
-- feathered edges, three floating island silhouettes at different depths that bob and drift (parallax), petals
-- or motes falling, a vignette, then the title, the status line, a thin comet-head progress line and the tips.
-- Its palette follows the destination:
-- Moonveil is violet moonlight and petals, the Thornwild deep green mist and fireflies, home and the Sky Plaza a
-- rose-and-gold dawn.
local THEMES = {
	dawn = {
		sky = { Color3.fromRGB(28, 34, 78), Color3.fromRGB(110, 96, 168), Color3.fromRGB(246, 178, 150) },
		orb = Color3.fromRGB(255, 226, 170), orbSize = 0.2, orbAt = Vector2.new(0.7, 0.58),
		cloud = Color3.fromRGB(255, 220, 214), island = Color3.fromRGB(42, 40, 86), rim = Color3.fromRGB(255, 196, 160),
		mote = Color3.fromRGB(255, 236, 190), accent = Color3.fromRGB(255, 214, 150), title = Color3.fromRGB(255, 246, 236),
		sub = "Across the cloud sea",
		pine = 0.35, crown = nil, spires = false, seed = 0,
		isles = { { 0.13, 0.36, 0.12, 0.25 }, { 0.88, 0.4, 0.17, 0.6 }, { 0.1, 0.78, 0.24, 1 } },
	},
	moonveil = {
		sky = { Color3.fromRGB(12, 12, 40), Color3.fromRGB(58, 48, 120), Color3.fromRGB(168, 120, 186) },
		orb = Color3.fromRGB(236, 232, 255), orbSize = 0.16, orbAt = Vector2.new(0.74, 0.24),
		cloud = Color3.fromRGB(196, 176, 236), island = Color3.fromRGB(26, 22, 62), rim = Color3.fromRGB(214, 180, 255),
		mote = Color3.fromRGB(255, 196, 226), accent = Color3.fromRGB(226, 196, 255), title = Color3.fromRGB(246, 240, 255),
		sub = "Moonveil",
		pine = 0.15, crown = Color3.fromRGB(150, 96, 150), spires = false, seed = 100,
		isles = { { 0.2, 0.3, 0.1, 0.2 }, { 0.4, 0.56, 0.08, 0.3 }, { 0.92, 0.66, 0.2, 0.7 }, { 0.12, 0.8, 0.26, 1 } },
	},
	thornwild = {
		sky = { Color3.fromRGB(10, 26, 30), Color3.fromRGB(34, 72, 66), Color3.fromRGB(122, 160, 120) },
		orb = Color3.fromRGB(226, 246, 214), orbSize = 0.12, orbAt = Vector2.new(0.26, 0.26),
		cloud = Color3.fromRGB(176, 210, 186), island = Color3.fromRGB(14, 38, 36), rim = Color3.fromRGB(170, 230, 170),
		mote = Color3.fromRGB(214, 255, 150), accent = Color3.fromRGB(190, 240, 160), title = Color3.fromRGB(236, 250, 232),
		sub = "The Thornwild",
		pine = 0.8, crown = nil, spires = true, seed = 200,
		isles = { { 0.86, 0.3, 0.13, 0.3 }, { 0.62, 0.5, 0.08, 0.2 }, { 0.9, 0.8, 0.25, 1 }, { 0.1, 0.56, 0.15, 0.55 } },
	},
}

local function themeFor(dest: string?): string
	local d = string.lower(dest or "")
	if string.find(d, "moon") then
		return "moonveil"
	elseif string.find(d, "thorn") or string.find(d, "wild") then
		return "thornwild"
	end
	if dest == nil then
		if workspace:GetAttribute("SkyMode") == "moonveil" or workspace:GetAttribute("MoonveilSky") == true then
			return "moonveil"
		end
		local m = workspace:GetAttribute("ServerMode")
		if m == "moonveil" then
			return "moonveil"
		elseif m == "wilds" or m == "thornwild" then
			return "thornwild"
		end
	end
	return "dawn"
end

local TITLE_FONT = Font.fromEnum(Enum.Font.Garamond)
local SUB_FONT = Font.fromEnum(Enum.Font.JosefinSans)

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in props do
		(f :: any)[k] = v
	end
	f.Parent = parent
	return f
end

local function round(f: GuiObject)
	Instance.new("UICorner", f).CornerRadius = UDim.new(1, 0)
end

-- a triangle: a square turned 45 degrees inside a frame that clips away half of it. up = apex on top.
local function tri(parent: Instance, name: string, colour: Color3, at: UDim2, w: number, up: boolean, anchor: Vector2?): Frame
	local clip = frame(parent, { Name = name, BackgroundTransparency = 1, ClipsDescendants = true, AnchorPoint = anchor or Vector2.new(0.5, if up then 1 else 0), Position = at, Size = UDim2.fromScale(w, w / 2) })
	clip.SizeConstraint = Enum.SizeConstraint.RelativeXX
	local sq = frame(clip, { Name = "Fill", BackgroundColor3 = colour, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, if up then 1 else 0), Size = UDim2.fromScale(0.7071, 1.4142), Rotation = 45 })
	sq.SizeConstraint = Enum.SizeConstraint.RelativeXX
	sq.Size = UDim2.fromScale(0.7071, 0.7071)
	return clip
end

-- a soft-edged blob: an oval whose gradient fades its edges out (clouds, halos, mist)
local function soft(parent: Instance, name: string, colour: Color3, at: UDim2, size: UDim2, alpha: number, rot: number?): Frame
	local f = frame(parent, { Name = name, BackgroundColor3 = colour, Position = at, Size = size, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 0 })
	round(f)
	local g = Instance.new("UIGradient")
	g.Rotation = rot or 0
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.35, 1 - alpha * 0.8),
		NumberSequenceKeypoint.new(0.5, 1 - alpha),
		NumberSequenceKeypoint.new(0.65, 1 - alpha * 0.8),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	return f
end

-- a floating island silhouette: a grassy cap with a lit rim, an underside of jagged rock strata narrowing to a
-- point (rows of small rotated slabs, each a little offset so the edge reads as broken stone, not a pill), pines and
-- round trees of different heights on top, a little shrine on the biggest one, roots and a thin waterfall below
local function island(parent: Instance, name: string, th, at: Vector2, w: number, depth: number, seed: number)
	local rnd = Random.new(seed)
	local holder = frame(parent, { Name = name, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(at.X, at.Y), Size = UDim2.fromScale(w, w) })
	holder.SizeConstraint = Enum.SizeConstraint.RelativeXX
	holder:SetAttribute("BaseX", at.X)
	holder:SetAttribute("BaseY", at.Y)
	holder:SetAttribute("Depth", depth)
	-- far islands sink into the sky colour (aerial perspective)
	local col = th.island:Lerp(th.sky[2], 0.42 * (1 - depth))
	local dark = col:Lerp(Color3.new(0, 0, 0), 0.25)
	-- underside: a smooth rock cone (a clipped diamond) whose edges are broken up by jutting slabs, with a
	-- lit face on the left and shadow on the right
	local cone = tri(holder, "Cone", col:Lerp(dark, 0.4), UDim2.fromScale(0.5, 0.39), 0.94, false)
	local cg = Instance.new("UIGradient")
	cg.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1):Lerp(th.rim, 0.3)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(200, 200, 210)), ColorSequenceKeypoint.new(1, Color3.fromRGB(120, 120, 140)) })
	cg.Parent = cone.Fill
	for r = 1, 9 do
		local k = (r - 0.5) / 9
		local half = 0.47 * (1 - k)
		for _, side in { -1, 1 } do
			if rnd:NextNumber() < 0.55 then
				-- a ledge lying along the slope, poking a little past it
				local sw = 0.06 + rnd:NextNumber() * 0.1
				local slab = frame(holder, { Name = "Rock", BackgroundColor3 = col:Lerp(dark, 0.3 + k * 0.5 + (if side > 0 then 0.15 else 0)), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + side * (half - 0.01), 0.4 + 0.47 * k), Size = UDim2.fromScale(sw, 0.018 + rnd:NextNumber() * 0.02), Rotation = -side * (45 + (rnd:NextNumber() - 0.5) * 16) })
				Instance.new("UICorner", slab).CornerRadius = UDim.new(0.2, 0)
			end
		end
	end
	-- a rotated square for the very tip
	-- strata lines: thin lighter cracks across the upper rock
	for i = 1, 3 do
		frame(holder, { Name = "Strata", BackgroundColor3 = th.rim, BackgroundTransparency = 0.82, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5 + (rnd:NextNumber() - 0.5) * 0.1, 0.47 + 0.07 * i), Size = UDim2.new(0.7 - 0.18 * i, 0, 0, 1), Rotation = (rnd:NextNumber() - 0.5) * 6 })
	end
	-- the cap: a flat soil band and a grassy top whose upper edge catches the light
	local soil = frame(holder, { Name = "Soil", BackgroundColor3 = col:Lerp(dark, 0.3), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.41), Size = UDim2.fromScale(0.98, 0.07) })
	Instance.new("UICorner", soil).CornerRadius = UDim.new(0.5, 0)
	local cap = frame(holder, { Name = "Cap", BackgroundColor3 = col:Lerp(th.rim, 0.12), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.375), Size = UDim2.fromScale(1, 0.06) })
	Instance.new("UICorner", cap).CornerRadius = UDim.new(0.5, 0)
	local rim = frame(holder, { Name = "Rim", BackgroundColor3 = th.rim, BackgroundTransparency = 0.35 + 0.3 * (1 - depth), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.348), Size = UDim2.new(0.9, 0, 0, 2) })
	local rg = Instance.new("UIGradient")
	rg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0), NumberSequenceKeypoint.new(0.7, 0), NumberSequenceKeypoint.new(1, 1) })
	rg.Parent = rim
	-- trees: pines (stacked narrowing tiers) and round broadleaf crowns, never two alike in a row
	local n = 4 + rnd:NextInteger(0, 3)
	for i = 1, n do
		local x = 0.1 + 0.8 * (i - 0.5) / n + (rnd:NextNumber() - 0.5) * 0.06
		local h = 0.1 + rnd:NextNumber() * 0.14
		local tc = col:Lerp(th.rim, 0.05 + rnd:NextNumber() * 0.08)
		if th.crown and rnd:NextNumber() < 0.7 then
			tc = col:Lerp(th.crown, 0.35 + 0.4 * depth) -- blossom trees, pinker up close
		end
		if th.spires and rnd:NextNumber() < 0.3 then
			-- a thorn spire: a tall thin triangle with two crooked side thorns
			local sc = col:Lerp(dark, 0.2)
			local tall = h * 1.6
			local seg = 4
			for k = 1, seg do
				local wk = 0.035 * (1 - (k - 1) / seg)
				frame(holder, { Name = "Spire", BackgroundColor3 = sc, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(x + (k - 1) * 0.003, 0.355 - tall * (k - 1) / seg), Size = UDim2.fromScale(wk, tall / seg + 0.004), Rotation = (k - 1) * 2 })
			end
			tri(holder, "SpireTip", sc, UDim2.fromScale(x + seg * 0.003, 0.355 - tall + 0.002), 0.012, true)
			for _, sd in { -1, 1 } do
				frame(holder, { Name = "Thorn", BackgroundColor3 = sc, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x + sd * 0.018, 0.355 - tall * (0.4 + 0.15 * sd)), Size = UDim2.fromScale(0.03, 0.005), Rotation = sd * -35 })
			end
		elseif rnd:NextNumber() < th.pine then
			-- a pine: a thin trunk and three overlapping triangle tiers, narrowing to the top
			frame(holder, { Name = "Trunk", BackgroundColor3 = col, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(x, 0.355), Size = UDim2.fromScale(0.006, h * 0.3) })
			for tier = 1, 3 do
				local tw = (0.09 - tier * 0.018) * (0.7 + h * 3)
				tri(holder, "Pine", tc:Lerp(th.rim, 0.03 * tier), UDim2.fromScale(x, 0.355 - h * 0.18 - (tier - 1) * h * 0.24), tw, true)
			end
		else
			frame(holder, { Name = "Trunk", BackgroundColor3 = col, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(x, 0.355), Size = UDim2.fromScale(0.008, h * 0.6) })
			for p = 1, 3 do
				local ps = h * (0.45 - p * 0.06)
				local puff = frame(holder, { Name = "Crown", BackgroundColor3 = tc:Lerp(th.rim, 0.04 * p), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x + (p - 2) * ps * 0.45, 0.355 - h * 0.6 - ps * (0.2 + 0.25 * (p % 2))), Size = UDim2.fromScale(ps, ps) })
				round(puff)
			end
		end
	end
	-- a small shrine on the near island: a roof, two posts, a warm window
	if depth >= 0.9 then
		local sx = 0.62
		frame(holder, { Name = "Post", BackgroundColor3 = col, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(sx - 0.03, 0.355), Size = UDim2.fromScale(0.008, 0.07) })
		frame(holder, { Name = "Post", BackgroundColor3 = col, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(sx + 0.03, 0.355), Size = UDim2.fromScale(0.008, 0.07) })
		local roof = frame(holder, { Name = "Roof", BackgroundColor3 = col, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(sx, 0.29), Size = UDim2.fromScale(0.12, 0.018) })
		Instance.new("UICorner", roof).CornerRadius = UDim.new(0.5, 0)
		local lamp = frame(holder, { Name = "Lamp", BackgroundColor3 = th.accent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(sx, 0.32), Size = UDim2.fromScale(0.02, 0.02) })
		round(lamp)
		local glow = frame(holder, { Name = "LampGlow", BackgroundColor3 = th.accent, BackgroundTransparency = 0.8, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(sx, 0.32), Size = UDim2.fromScale(0.07, 0.07) })
		round(glow)
	end
	-- roots and a thread of waterfall spilling off one edge
	for i = 1, 5 do
		local x = 0.25 + 0.5 * i / 6 + (rnd:NextNumber() - 0.5) * 0.04
		frame(holder, { Name = "Root", BackgroundColor3 = dark, BackgroundTransparency = 0.2, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(x, 0.5 + 0.12 * math.abs(x - 0.5)), Size = UDim2.fromScale(0.004, 0.06 + rnd:NextNumber() * 0.1), Rotation = (rnd:NextNumber() - 0.5) * 14 })
	end
	if depth > 0.4 then
		local fall = frame(holder, { Name = "Fall", BackgroundColor3 = th.cloud, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.12, 0.4), Size = UDim2.fromScale(0.022, 0.45) })
		Instance.new("UICorner", fall).CornerRadius = UDim.new(0.5, 0)
		local fg = Instance.new("UIGradient")
		fg.Rotation = 90
		fg.Transparency = NumberSequence.new(0.25, 1)
		fg.Parent = fall
	end
	return holder
end

-- the sky colour at a height (0 top, 1 bottom), matching the three-stop gradient
local function skyAt(th, y: number): Color3
	if y < 0.58 then
		return th.sky[1]:Lerp(th.sky[2], math.max(0, y) / 0.58)
	end
	return th.sky[2]:Lerp(th.sky[3], math.min(1, (y - 0.58) / 0.42))
end

-- a cloud: a flat-bottomed cluster of round puffs. Puffs are opaque, coloured as the cloud colour blended into the
-- sky behind it (so overlaps never show rings), lighter on top where the light catches them.
local function cloud(parent: Instance, th, at: UDim2, w: number, alpha: number, seed: number): Frame
	local rnd = Random.new(seed)
	local c = frame(parent, { Name = "Cloud", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = at, Size = UDim2.fromScale(w, w * 0.3) })
	c.SizeConstraint = Enum.SizeConstraint.RelativeXX
	local behind = skyAt(th, at.Y.Scale)
	local body = behind:Lerp(th.cloud, alpha)
	local lit = behind:Lerp(th.cloud:Lerp(Color3.new(1, 1, 1), 0.35), alpha * 1.15)
	local puffs = 6 + rnd:NextInteger(0, 3)
	for i = 1, puffs do
		local k = (i - 0.5) / puffs
		local size = (0.14 + 0.26 * math.sin(k * math.pi)) * (0.75 + rnd:NextNumber() * 0.45)
		local puff = frame(c, { Name = "Puff", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.06 + 0.88 * k, 0.9), Size = UDim2.fromScale(size, size) })
		puff.SizeConstraint = Enum.SizeConstraint.RelativeXX
		round(puff)
		local g = Instance.new("UIGradient")
		g.Rotation = 90
		g.Color = ColorSequence.new(lit, body)
		g.Parent = puff
	end
	local base = frame(c, { Name = "Base", BackgroundColor3 = body, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 0.95), Size = UDim2.fromScale(0.96, 0.28) })
	Instance.new("UICorner", base).CornerRadius = UDim.new(0.5, 0)
	return c
end

local function build(themeName: string?): ScreenGui
	local th = THEMES[themeName or "dawn"] or THEMES.dawn
	local gui = Instance.new("ScreenGui")
	gui.Name = "NimbaraLoading"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 1000
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui:SetAttribute("Theme", themeName or "dawn")
	-- Bg holds the text and the progress line; its child Scene holds the painting. (Not a CanvasGroup: tested in
	-- Studio, a CanvasGroup renders everything inside it washed out and dark.) Fades scale each element instead.
	local bg = frame(gui, { Name = "Bg", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local scene = frame(bg, { Name = "Scene", BackgroundColor3 = Color3.new(1, 1, 1), Size = UDim2.fromScale(1, 1), ZIndex = 0 })
	local grad = Instance.new("UIGradient")
	grad.Name = "Sky"
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, th.sky[1]),
		ColorSequenceKeypoint.new(0.58, th.sky[2]),
		ColorSequenceKeypoint.new(1, th.sky[3]),
	})
	grad.Parent = scene
	-- stars, denser near the top
	local stars = frame(scene, { Name = "Stars", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local rnd = Random.new(7)
	for i = 1, 90 do
		local y = rnd:NextNumber() ^ 1.8 * 0.7
		local sz = if rnd:NextNumber() < 0.12 then 3 else 2
		local st = frame(stars, { Name = "Star", BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromScale(rnd:NextNumber(), y), Size = UDim2.fromOffset(sz, sz), BackgroundTransparency = 0.2 + y })
		round(st)
		st:SetAttribute("Phase", rnd:NextNumber() * 6.28)
		st:SetAttribute("Base", 0.2 + y)
	end
	-- the orb and its halo: many faint discs, so the glow falls off smoothly
	local o = th.orbAt
	for i = 1, 22 do
		local k = 0.75 + ((i - 1) / 21) ^ 1.7 * 3.4
		local h = frame(scene, { Name = "Halo", BackgroundColor3 = th.orb, BackgroundTransparency = 0.968, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(o.X, o.Y), Size = UDim2.fromScale(th.orbSize * k, th.orbSize * k) })
		h.SizeConstraint = Enum.SizeConstraint.RelativeYY
		round(h)
	end
	local orb = frame(scene, { Name = "Orb", BackgroundColor3 = th.orb, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(o.X, o.Y), Size = UDim2.fromScale(th.orbSize * 0.62, th.orbSize * 0.62) })
	orb.SizeConstraint = Enum.SizeConstraint.RelativeYY
	round(orb)
	if themeName == "moonveil" then
		-- a crescent: a sky-coloured disc bites the moon
		-- (coloured as the halo-lit sky behind it, so only the crescent reads)
		local bite = frame(orb, { Name = "Bite", BackgroundColor3 = skyAt(th, o.Y):Lerp(th.orb, 1 - 0.968 ^ 21), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.72, 0.36), Size = UDim2.fromScale(0.9, 0.9) })
		round(bite)
	end
	-- clouds in two layers that drift at different speeds: a slow, faint far bank and a nearer, brighter one
	local clouds = frame(scene, { Name = "Clouds", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	for i = 1, 11 do
		local layer = if i <= 6 then 1 else 2
		local y = if layer == 1 then 0.6 + 0.05 * ((i * 37) % 4) / 3 else 0.76 + 0.07 * (i % 2)
		local c = cloud(clouds, th, UDim2.fromScale(((i * 0.37) % 1.4) - 0.2, y), if layer == 1 then 0.1 + 0.04 * (i % 3) else 0.16 + 0.05 * (i % 2), if layer == 1 then 0.35 else 0.6, i * 13)
		c:SetAttribute("Speed", if layer == 1 then 0.004 + 0.0015 * (i % 3) else 0.011 + 0.003 * (i % 2))
	end
	-- islands: far, middle, near
	local isles = frame(scene, { Name = "Islands", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	-- each destination has its own layout, back to front
	local order = table.clone(th.isles)
	table.sort(order, function(p, q)
		return p[4] < q[4]
	end)
	for i, d in order do
		island(isles, "Isle" .. i, th, Vector2.new(d[1], d[2]), d[3], d[4], th.seed + i * 11)
	end
	-- a low mist over the bottom edge
	soft(scene, "Mist", th.cloud, UDim2.fromScale(0.5, 1.02), UDim2.fromScale(1.6, 0.34), 0.45, 90)
	-- falling motes (petals on Moonveil, fireflies in the Thornwild, sparks of dawn at home)
	local motes = frame(scene, { Name = "Motes", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	for i = 1, 26 do
		local sz = 3 + (i % 4)
		local m = frame(motes, { Name = "Mote", BackgroundColor3 = th.mote, Position = UDim2.fromScale(rnd:NextNumber(), rnd:NextNumber()), Size = UDim2.fromOffset(sz * (if themeName == "moonveil" then 1.6 else 1), sz), BackgroundTransparency = 0.25, Rotation = rnd:NextNumber() * 360 })
		round(m)
		m:SetAttribute("Fall", 0.012 + rnd:NextNumber() * 0.02)
		m:SetAttribute("Sway", rnd:NextNumber() * 6.28)
	end
	-- vignette: four edge gradients
	for _, side in { { 90, Vector2.new(0, 0), UDim2.fromScale(1, 0.25) }, { 270, Vector2.new(0, 1), UDim2.fromScale(1, 0.3) }, { 0, Vector2.new(0, 0), UDim2.fromScale(0.18, 1) }, { 180, Vector2.new(1, 0), UDim2.fromScale(0.18, 1) } } do
		local v = frame(scene, { Name = "Vignette", BackgroundColor3 = Color3.new(0, 0, 0), AnchorPoint = side[2], Position = UDim2.fromScale(side[2].X, side[2].Y), Size = side[3] })
		local g = Instance.new("UIGradient")
		g.Rotation = side[1]
		g.Transparency = NumberSequence.new(0.35, 1)
		g.Parent = v
	end
	-- a dark band behind the status and tips at the bottom
	local band = frame(scene, { Name = "TextBand", BackgroundColor3 = th.sky[1], AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(1, 0.3) })
	local bandG = Instance.new("UIGradient")
	bandG.Rotation = 270
	bandG.Transparency = NumberSequence.new(0.35, 1)
	bandG.Parent = band
	-- the title block
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.34)
	title.Size = UDim2.fromScale(0.7, 0.13)
	title.FontFace = TITLE_FONT
	title.TextScaled = true
	title.Text = "N I M B A R A"
	title.TextColor3 = th.title
	local ts = Instance.new("UIStroke")
	ts.Color = th.accent
	ts.Thickness = 1
	ts.Transparency = 0.7
	ts.Parent = title
	-- a soft glow band behind the title so it reads on any sky
	-- (stacked faint ovals, so it has no visible edge)
	for i = 1, 8 do
		local k = 0.4 + 0.6 * i / 8
		local tglow = frame(scene, { Name = "TitleGlow", BackgroundColor3 = th.sky[1], BackgroundTransparency = 0.955, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.37), Size = UDim2.fromScale(0.7 * k, 0.32 * k) })
		round(tglow)
	end
	title.Parent = bg
	-- a fine ornament under the title: two lines meeting a small diamond
	for _, sx in { -1, 1 } do
		local ln = frame(bg, { Name = "Rule", BackgroundColor3 = th.accent, AnchorPoint = Vector2.new(if sx < 0 then 1 else 0, 0.5), Position = UDim2.new(0.5, sx * 12, 0.425, 0), Size = UDim2.new(0.16, 0, 0, 1) })
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new(if sx < 0 then 1 else 0, if sx < 0 then 0 else 1)
		g.Parent = ln
	end
	frame(bg, { Name = "Diamond", BackgroundColor3 = th.accent, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.425), Size = UDim2.fromOffset(7, 7), Rotation = 45 })
	local place = Instance.new("TextLabel")
	place.Name = "Place"
	place.BackgroundTransparency = 1
	place.AnchorPoint = Vector2.new(0.5, 0.5)
	place.Position = UDim2.fromScale(0.5, 0.465)
	place.Size = UDim2.fromScale(0.5, 0.035)
	place.FontFace = SUB_FONT
	place.TextScaled = true
	place.Text = string.upper(th.sub)
	place.TextColor3 = th.accent
	place.TextTransparency = 0.1
	place.Parent = bg
	-- status, progress line, percentage
	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.AnchorPoint = Vector2.new(0.5, 0.5)
	sub.Position = UDim2.fromScale(0.5, 0.8)
	sub.Size = UDim2.fromScale(0.5, 0.03)
	sub.FontFace = SUB_FONT
	sub.TextScaled = true
	sub.Text = "Loading..."
	sub.TextColor3 = Color3.fromRGB(236, 236, 250)
	sub.Parent = bg
	local barBack = frame(bg, { Name = "BarBack", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.835), Size = UDim2.new(0.3, 0, 0, 2), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.78 })
	local fill = frame(barBack, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = th.accent })
	local fg = Instance.new("UIGradient")
	fg.Transparency = NumberSequence.new(0.7, 0)
	fg.Parent = fill
	local head = frame(fill, { Name = "Head", BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(8, 8) })
	round(head)
	local hs = Instance.new("UIStroke")
	hs.Color = th.accent
	hs.Thickness = 3
	hs.Transparency = 0.4
	hs.Parent = head
	local pct = Instance.new("TextLabel")
	pct.Name = "Pct"
	pct.BackgroundTransparency = 1
	pct.AnchorPoint = Vector2.new(0, 0.5)
	pct.Position = UDim2.new(1, 12, 0.5, 0)
	pct.Size = UDim2.fromOffset(48, 16)
	pct.FontFace = SUB_FONT
	pct.TextSize = 14
	pct.TextXAlignment = Enum.TextXAlignment.Left
	pct.Text = "0%"
	pct.TextColor3 = th.accent
	pct.Parent = barBack
	-- the tip, with a small star
	local tip = Instance.new("TextLabel")
	tip.Name = "Tip"
	tip.BackgroundTransparency = 1
	tip.AnchorPoint = Vector2.new(0.5, 1)
	tip.Position = UDim2.fromScale(0.5, 0.94)
	tip.Size = UDim2.fromScale(0.62, 0.03)
	tip.FontFace = SUB_FONT
	tip.TextScaled = true
	tip.Text = "\u{2726}  " .. TIPS[math.random(1, #TIPS)]
	tip.TextColor3 = Color3.fromRGB(240, 236, 250)
	tip.TextTransparency = 0.15
	tip.Parent = bg
	-- remember each item's own transparency, so a fade can scale it
	for _, d in bg:GetDescendants() do
		if d:IsA("TextLabel") then
			d:SetAttribute("BaseT", d.TextTransparency)
		end
		if d:IsA("GuiObject") then
			d:SetAttribute("BaseB", d.BackgroundTransparency)
		elseif d:IsA("UIStroke") then
			d:SetAttribute("BaseS", d.Transparency)
		end
	end
	return gui
end

local gui = build(themeFor(nil))
-- the same screen shows while a teleport to another server is in flight
pcall(function()
	TeleportService:SetTeleportGui(build("dawn"))
end)
gui.Parent = player:WaitForChild("PlayerGui")
local bg = gui.Bg :: Frame
local fill = bg.BarBack.Fill

-- set a screen's fade instantly (used when swapping in a re-themed screen mid-fade)
local function applyAlpha(root: Instance, a: number)
	root:SetAttribute("Alpha", a)
	for _, d in root:GetDescendants() do
		local bt, bb, bs = d:GetAttribute("BaseT"), d:GetAttribute("BaseB"), d:GetAttribute("BaseS")
		if bt then
			(d :: any).TextTransparency = bt + (1 - bt) * a
		end
		if bb then
			(d :: any).BackgroundTransparency = bb + (1 - bb) * a
		end
		if bs then
			(d :: any).Transparency = bs + (1 - bs) * a
		end
	end
end

-- re-skin for a destination (a portal to Moonveil shows Moonveil's sky)
local function retheme(name: string)
	if gui:GetAttribute("Theme") == name then
		return
	end
	local fresh = build(name)
	local nb = fresh.Bg
	nb.Sub.Text = bg.Sub.Text
	applyAlpha(nb, bg:GetAttribute("Alpha") or 0)
	nb.Parent = gui
	bg:Destroy()
	fresh:Destroy()
	bg = nb
	fill = bg.BarBack.Fill
	gui:SetAttribute("Theme", name)
end

local shown = true
local progress, shownProgress = 0, 0
local tipAt = os.clock()
local anim = RunService.RenderStepped:Connect(function(dt)
	if not gui.Enabled then
		return
	end
	dt = math.min(dt, 0.1)
	local t = os.clock()
	shownProgress += (progress - shownProgress) * (1 - math.exp(-dt * 5))
	fill.Size = UDim2.fromScale(shownProgress, 1)
	local pct = bg.BarBack:FindFirstChild("Pct") :: TextLabel?
	if pct then
		pct.Text = string.format("%d%%", math.floor(shownProgress * 100 + 0.5))
	end
	for _, c in bg.Scene.Clouds:GetChildren() do
		local x = c.Position.X.Scale + (c:GetAttribute("Speed") or 0.01) * dt
		if x > 1.4 then
			x = -0.4
		end
		c.Position = UDim2.fromScale(x, c.Position.Y.Scale)
	end
	for _, st in bg.Scene.Stars:GetChildren() do
		st.BackgroundTransparency = math.clamp((st:GetAttribute("Base") or 0.3) + 0.35 * math.sin(t * 1.3 + (st:GetAttribute("Phase") or 0)), 0, 1)
	end
	for _, isle in bg.Scene.Islands:GetChildren() do
		local d = isle:GetAttribute("Depth") or 0.5
		local bx, by = isle:GetAttribute("BaseX") or 0.5, isle:GetAttribute("BaseY") or 0.5
		isle.Position = UDim2.fromScale(bx + 0.012 * d * math.sin(t * 0.12 + d * 3), by + (0.006 + 0.008 * d) * math.sin(t * (0.5 + 0.2 * d) + d * 5))
	end
	for _, m in bg.Scene.Motes:GetChildren() do
		local y = m.Position.Y.Scale + (m:GetAttribute("Fall") or 0.02) * dt
		local sway = m:GetAttribute("Sway") or 0
		if y > 1.05 then
			y = -0.05
		end
		m.Position = UDim2.fromScale((m.Position.X.Scale + 0.004 * math.sin(t * 0.9 + sway) * dt * 10) % 1, y)
		m.Rotation += dt * 30
	end
	local head = fill:FindFirstChild("Head") :: Frame?
	if head then
		local k = 0.5 + 0.5 * math.sin(t * 4)
		head.Size = UDim2.fromOffset(7 + 3 * k, 7 + 3 * k)
	end
	-- a new tip every seven seconds, crossfaded
	if t - tipAt > 7 then
		tipAt = t
		local tip = bg.Tip :: TextLabel
		local out = TweenService:Create(tip, TweenInfo.new(0.5), { TextTransparency = 1 })
		out:Play()
		out.Completed:Once(function()
			tip.Text = "\u{2726}  " .. TIPS[math.random(1, #TIPS)]
			TweenService:Create(tip, TweenInfo.new(0.6), { TextTransparency = 0.15 }):Play()
		end)
	end
end)


local function setAlpha(a: number, time: number)
	-- a = 0 fully shown, 1 fully hidden: every item fades from its own transparency, and the title lifts a little
	local info = TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	bg:SetAttribute("Alpha", a)
	for _, d in bg:GetDescendants() do
		local goal = {}
		local bt, bb, bs = d:GetAttribute("BaseT"), d:GetAttribute("BaseB"), d:GetAttribute("BaseS")
		if bt then
			goal.TextTransparency = bt + (1 - bt) * a
		end
		if bb then
			goal.BackgroundTransparency = bb + (1 - bb) * a
		end
		if bs then
			goal.Transparency = bs + (1 - bs) * a
		end
		if next(goal) then
			TweenService:Create(d, info, goal):Play()
		end
	end
	local title = bg:FindFirstChild("Title") :: TextLabel?
	if title then
		TweenService:Create(title, info, { Position = UDim2.fromScale(0.5, if a >= 1 then 0.31 else 0.34) }):Play()
	end
	task.wait(time)
end

---------------------------------------------------------------------------------------------------
-- Holding the character still until its ground is there
local held: BasePart? = nil
local function root(): BasePart?
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end
local function hold()
	local r = root()
	if r then
		r.Anchored = true
		r.AssemblyLinearVelocity = Vector3.zero
		held = r
	end
end
local function release()
	if held and held.Parent then
		held.Anchored = false
		held.AssemblyLinearVelocity = Vector3.zero
	end
	held = nil
end
local function groundLoaded(r: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	params.RespectCanCollide = true
	return workspace:Raycast(r.Position, Vector3.new(0, -60, 0), params) ~= nil
end
-- Region lighting blends in over a second or two after you arrive (the Thornwild's mist thickens, the
-- Moonveil fog closes in). Watch the fog, atmosphere and colour grades and call the light settled only
-- once they have stopped moving for a moment, so the screen never lifts onto the wrong sky. Values are
-- compared a few tenths of a second apart: the hub's ambience jitters every frame but goes nowhere.
local Lighting = game:GetService("Lighting")
local lightChangedAt = os.clock()
local LIGHT_RATE = { 0.05, 0.25, 0.25, 0.05, 0.08, 0.03 } -- per second: density, haze, fog end / 400, grades, brightness, ambient
local lastLight: { number }? = nil
local lastLightAt = 0
local function lightNow(): { number }
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local grade = 0
	for _, c in Lighting:GetChildren() do
		if c:IsA("ColorCorrectionEffect") and c.Enabled then
			grade += c.Brightness + c.Contrast + math.abs(c.Saturation)
		end
	end
	local amb = Lighting.OutdoorAmbient
	return { if atm then atm.Density else 0, if atm then atm.Haze else 0, math.min(Lighting.FogEnd, 4000) / 400, grade, Lighting.Brightness + Lighting.ExposureCompensation, (amb.R + amb.G + amb.B) / 3 }
end
task.spawn(function()
	while true do
		local now = lightNow()
		local t = os.clock()
		if lastLight then
			local dt = math.max(0.05, t - lastLightAt)
			for i, v in now do
				if math.abs(v - lastLight[i]) / dt > LIGHT_RATE[i] then
					lightChangedAt = t
					break
				end
			end
		end
		lastLight, lastLightAt = now, t
		task.wait(0.15)
	end
end)
local function lightSettled(): boolean
	return os.clock() - lightChangedAt > 0.45
end

-- Gate the reveal on the destination, local lighting and nearby art, with bounded waits.
local function waitForGround(limit: number, from: number, to: number)
	local t0 = os.clock()
	local target = nil
	local streamed, warmed = false, false
	local lastCount, stableAt = -1, t0
	local overlap = OverlapParams.new()
	overlap.MaxParts = 256
	while os.clock() - t0 < limit do
		local r = root()
		if r then
			if not r.Anchored then hold() end
			if not target or (target - r.Position).Magnitude > 24 then
				target = r.Position
				local at = target
				streamed, warmed, lastCount = not workspace.StreamingEnabled, false, -1
				overlap.FilterDescendantsInstances = {player.Character}
				if not streamed then
					task.spawn(function()
						local ok = pcall(function() player:RequestStreamAroundAsync(at, 6) end)
						if target == at then streamed = ok end
					end)
				end
			end
			local parts = workspace:GetPartBoundsInRadius(r.Position, 95, overlap)
			local visible = {}
			for _,part in parts do
				if part.Anchored and part.Transparency < 1 then table.insert(visible,part) end
			end
			if #visible ~= lastCount then
				lastCount = #visible
				stableAt = os.clock()
			end
			-- the sky painted from server time (SkySync), the local looks started, and any region blend settled
			local lit = player:GetAttribute("SkyApplied") == true and player:GetAttribute("LocalAmbienceReady") == true and lightSettled()
			local elapsed = os.clock() - t0
			if not groundLoaded(r) then
				bg.Sub.Text = "Loading ground..."
				stableAt = os.clock()
			elseif not lit then
				bg.Sub.Text = "Setting the lighting..."
			elseif not streamed or (#visible == 0 and elapsed < 4) or (os.clock()-stableAt < .6 and elapsed < 6) then
				bg.Sub.Text = "Loading nearby scenery..."
			else
				bg.Sub.Text = "Finishing the view..."
				local at = target
				local assets = {game:GetService("Lighting")}
				table.sort(visible, function(a,b)
					return (a.Position-at).Magnitude < (b.Position-at).Magnitude
				end)
				for _,part in visible do
					if part:IsA("MeshPart") or part:FindFirstChildOfClass("SpecialMesh") then table.insert(assets,part) end
					if #assets >= 65 then break end
				end
				task.spawn(function()
					local ok = pcall(function() game:GetService("ContentProvider"):PreloadAsync(assets) end)
					if target == at then warmed = ok end
				end)
				repeat task.wait(.1) until warmed or os.clock()-t0 >= limit
				RunService.RenderStepped:Wait()
				RunService.RenderStepped:Wait()
				if warmed and root() == r and (r.Position-at).Magnitude < 24 and groundLoaded(r) then return true end
			end
		end
		progress = from + (to-from)*math.min(.98,(os.clock()-t0)/limit)
		task.wait(.18)
	end
	warn("Nimbara loading deadline reached",target,streamed,warmed,lastCount)
	bg.Sub.Text = "Still streaming nearby scenery..."
	return false
end

local function lift()
	if root() and not groundLoaded(root()) then
		bg.Sub.Text = "Waiting for a safe landing..."
		-- Release the root so island rescue can act. Keep the overlay up during recovery.
		release()
		local deadline = os.clock()+8
		repeat task.wait(.2) until (root() and groundLoaded(root())) or os.clock() >= deadline
	end
	progress = 1
	task.wait(0.25)
	release()
	setAlpha(1, 0.6)
	gui.Enabled = false
	shown = false
end

---------------------------------------------------------------------------------------------------
-- Joining
local start = os.clock()
bg.Sub.Text = if workspace:GetAttribute("ServerMode") == "island" then "Loading your island..." else "Loading the Sky Plaza..."
if not game:IsLoaded() then
	progress = 0.15
	game.Loaded:Wait()
end
progress = 0.45
retheme(themeFor(nil))
-- the server's mode attributes can land a moment after the game loads: re-skin when they do
for _, key in { "ServerMode", "SkyMode" } do
	workspace:GetAttributeChangedSignal(key):Connect(function()
		if shown then
			retheme(themeFor(nil))
		end
	end)
end
bg.Sub.Text = if workspace:GetAttribute("SkyMode") == "moonveil" then "Arriving on Moonveil..." elseif workspace:GetAttribute("ServerMode") == "island" then "Loading your island..." else "Loading the Sky Plaza..."
local t0 = os.clock()
while not root() and os.clock() - t0 < 30 do
	progress = 0.45 + 0.2 * math.min(1, (os.clock() - t0) / 10)
	task.wait(0.1)
end
hold()
-- The character appears on a waiting pad before the save has loaded (a few seconds after a teleport,
-- while the last server lets go of it); the server moves it to its real spot only then. Wait for that
-- move, or the screen lifts over the pad and the world loads in around the player.
if player:GetAttribute("Loaded") ~= true then
	bg.Sub.Text = "Loading your save..."
	local t1 = os.clock()
	while player:GetAttribute("Loaded") ~= true and os.clock() - t1 < 45 do
		progress = 0.55 + 0.1 * math.min(1, (os.clock() - t1) / 15)
		task.wait(0.1)
	end
	-- the server places the character a frame or two after marking the save loaded
	local r = root()
	local from = r and r.Position
	local t2 = os.clock()
	while os.clock() - t2 < 1.5 do
		r = root()
		if r and from and (r.Position - from).Magnitude > 4 then
			break
		end
		task.wait(0.05)
	end
	if root() and not root().Anchored then
		hold()
	end
end
bg.Sub.Text = "Landing..."
waitForGround(20, 0.65, 0.95)
-- a moment longer, so the first look at the world isn't half-drawn
while os.clock() - start < 2.5 do
	task.wait(0.1)
end
lift()

-- a fresh character (respawn) appears where it should, so nothing more is needed there; but if it
-- spawns over unloaded ground, hold it until the ground is in
player.CharacterAdded:Connect(function(char)
	if shown then
		return
	end
	local r = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if r and not groundLoaded(r) then
		gui.Enabled = true
		bg.Sub.Text = "Loading..."
		progress, shownProgress = 0.3, 0.3
		setAlpha(0, 0.01)
		shown = true
		waitForGround(15, 0.3, 0.95)
		lift()
	end
end)

---------------------------------------------------------------------------------------------------
-- Portals: the server says "show" before it moves you and "arrive" once you're there
local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")
local loading = remotes:WaitForChild("Loading", 30)
if loading then
	loading.OnClientEvent:Connect(function(kind: string, a: any)
		if kind == "show" then
			gui.Enabled = true
			shown = true
			retheme(themeFor(if type(a) == "string" then a else "home"))
			bg.Sub.Text = if type(a) == "string" then "Travelling to " .. a .. "..." else "Travelling..."
			bg.Tip.Text = "\u{2726}  " .. TIPS[math.random(1, #TIPS)]
			progress, shownProgress = 0.1, 0
			setAlpha(0, 0.35)
			hold()
		elseif kind == "arrive" then
			local t = os.clock()
			local r = root()
			if r and typeof(a) == "CFrame" then
				r.CFrame = a
			end
			progress = 0.55
			waitForGround(12, 0.55, 0.95)
			while os.clock() - t < 0.8 do
				task.wait(0.05)
			end
			lift()
		end
	end)
end
