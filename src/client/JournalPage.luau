-- JournalPage: the Menu's Field Journal page. One card per creature: a crest (its 3D portrait when one
-- can be found), its name and where it lives, and the hunt (kills, the title earned, a bar to the next).
-- Creatures you haven't met show as a dim card with a "?" and a clue where to look. A switch at the top
-- flips to Materials (what you've gathered and what it's for). Entries met this session wear a "New" tag
-- until the page has been seen (JournalFx calls markNew when a first meeting is written).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Config"))

local JournalPage = {}

local CARD = Color3.fromRGB(36, 42, 78)
local CARD_DIM = Color3.fromRGB(30, 34, 60)
local GOLD = Color3.fromRGB(232, 198, 124)
local INK = Color3.fromRGB(236, 232, 220)
local MUTED = Color3.fromRGB(150, 156, 186)
local TRACK = Color3.fromRGB(58, 64, 104)
local ROSE = Color3.fromRGB(255, 189, 217)
local JADE = Color3.fromRGB(150, 237, 211)
local SILVER = Color3.fromRGB(205, 228, 255)
local SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local SANS = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local SANS_REG = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)

local MOBS = { "Petalwolf", "Rootwarden", "CamelliaMantis", "Tidepin", "Shardbat", "MoonDrake", "BlushFox", "Gardenback", "Mistling", "Stormhorn", "Bramblehog", "Boss" }
local ITEMS = { "Wood", "Stone", "Ore", "Mistfin", "Glowgill", "Stormray", "Skywheat", "Cloudberry", "Sunroot", "Starmelon", "Egg", "Wool", "Thornberry", "Wildroot", "Thornhide", "MistEssence", "WardenCore", "MoonlitPetal", "DrakeScale" }
local NAMES = { CamelliaMantis = "Camellia Mantis", BlushFox = "Blush Fox", Boss = "Gale Warden", MoonDrake = "Midnight Drake" }
local HINTS = {
	Petalwolf = "Moonveil - the bend beyond the flowers. Hunts in threes.",
	Rootwarden = "Moonveil - the descent to the lagoon.",
	CamelliaMantis = "Moonveil - the west shore.",
	Tidepin = "Moonveil - deep in the grotto.",
	Shardbat = "Moonveil - under the crystal arches.",
	MoonDrake = "Moonveil - asleep on the spring mesa. Wakes every 20 minutes.",
	BlushFox = "Friendly - look in the tall grass near the landing.",
	Gardenback = "Friendly - watch for the flowering shell near the lagoon.",
	Mistling = "Gale Spire - watch for its dash.",
	Stormhorn = "Gale Spire - move clear of the stomp.",
	Bramblehog = "Thornwild - step out of its charge.",
	Boss = "Gale Spire - the Storm Altar.",
}
local FRIENDLY = { BlushFox = true, Gardenback = true }

local newOnes: { [string]: boolean } = {}
function JournalPage.markNew(key: string) -- "mob:Kind" or "item:Id"
	newOnes[key] = true
end
function JournalPage.hasNew(): boolean
	return next(newOnes) ~= nil
end

local function new(class, props, children)
	local o = Instance.new(class)
	for k, v in props or {} do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if props and props.Parent then
		o.Parent = props.Parent
	end
	return o
end
local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r) })
end
local function text(parent, props)
	props.BackgroundTransparency = 1
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.Parent = parent
	return new("TextLabel", props)
end

-- a soft card in the page's list (row() comes from Client: a Frame of that height in the window's list)
local function card(row, height: number, dim: boolean?)
	local f = row(height)
	f.BackgroundColor3 = if dim then CARD_DIM else CARD
	f.BackgroundTransparency = if dim then 0.35 else 0.05
	new("UIStroke", { Color = GOLD, Transparency = if dim then 0.92 else 0.8, Thickness = 1, Parent = f })
	return f
end

-- the round crest on the left: a 3D portrait when one can be found, else the creature's initial
local function crest(parent, id: string, accent: Color3, dim: boolean?)
	local ring = new("Frame", { BackgroundColor3 = Color3.fromRGB(48, 52, 92), Position = UDim2.fromOffset(12, 12), Size = UDim2.fromOffset(68, 68), Parent = parent }, {
		corner(34),
		new("UIStroke", { Color = if dim then TRACK else accent, Transparency = if dim then 0.3 else 0.35, Thickness = 1.5 }),
		new("UIGradient", { Rotation = 60, Color = ColorSequence.new(Color3.new(1, 1, 1), if dim then Color3.fromRGB(150, 150, 170) else accent), Transparency = NumberSequence.new(0, 0.25) }),
	})
	if dim then
		text(ring, { Text = "?", FontFace = SERIF, TextSize = 28, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) })
		return
	end
	local art = ReplicatedStorage:FindFirstChild("MoonveilArt")
	local model = art and art:FindFirstChild(id)
	if model and not model:IsA("Model") then
		model = nil
	end
	if not model then
		for _, m in workspace:GetDescendants() do
			if m:IsA("Model") and m.Name == id and m:FindFirstChildWhichIsA("BasePart") then
				model = m
				break
			end
		end
	end
	local initial = text(ring, {
		Text = (NAMES[id] or id):sub(1, 1), FontFace = SERIF, TextSize = 30, TextColor3 = Color3.fromRGB(40, 36, 64),
		TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1),
	})
	if model then
		local ok = pcall(function()
			local vp = new("ViewportFrame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Ambient = Color3.fromRGB(197, 187, 220), LightColor = Color3.fromRGB(255, 240, 211), LightDirection = Vector3.new(-0.4, -1, -0.6), Parent = ring }, { corner(34) })
			local arch = model.Archivable
			model.Archivable = true
			local copy = model:Clone()
			model.Archivable = arch
			for _, d in copy:GetDescendants() do
				if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Humanoid") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.LocalTransparencyModifier = 0
				end
			end
			copy.Parent = vp
			local cf, size = copy:GetBoundingBox()
			local cam = new("Camera", { FieldOfView = 36, Parent = vp })
			cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0.57, 0.28, 0.82).Unit * size.Magnitude * 1.3, cf.Position)
			vp.CurrentCamera = cam
		end)
		if ok then
			initial.TextTransparency = 0.75 -- faint behind the portrait, in case it draws empty
		end
	end
end

-- a row of things laid out left to right (name, then tags), so nothing needs measuring
local function line(parent, x: number, y: number, h: number, order: number?)
	return new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.new(1, -x - 12, 0, h), LayoutOrder = order or 0, Parent = parent }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end
local function chip(parent, str: string, color: Color3, order: number?)
	return new("TextLabel", {
		Text = str, FontFace = SANS, TextSize = 12, TextColor3 = Color3.fromRGB(30, 30, 52), BackgroundColor3 = color,
		AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), LayoutOrder = order or 5, Parent = parent,
	}, { corner(9), new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }) })
end

-- the Creatures / Materials / Places switch: a pill with a sliding gold third
local TABS = { "Creatures", "Materials", "Places" }
local function switch(row, tab: number, onFlip)
	local f = row(44)
	f.BackgroundTransparency = 1
	local w = 1 / #TABS
	local pill = new("Frame", { BackgroundColor3 = Color3.fromRGB(30, 34, 64), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(372, 34), Parent = f }, {
		corner(17), new("UIStroke", { Color = GOLD, Transparency = 0.7, Thickness = 1 }),
	})
	local knob = new("Frame", { BackgroundColor3 = GOLD, Position = UDim2.new((tab - 1) * w, 3, 0, 3), Size = UDim2.new(w, -6, 1, -6), Parent = pill }, { corner(14) })
	for i, name in TABS do
		local on = i == tab
		local b = new("TextButton", {
			Text = name, FontFace = SANS, TextSize = 14, AutoButtonColor = false, BackgroundTransparency = 1,
			TextColor3 = if on then Color3.fromRGB(34, 30, 56) else MUTED, Position = UDim2.fromScale((i - 1) * w, 0), Size = UDim2.fromScale(w, 1), ZIndex = 2, Parent = pill,
		})
		if not on then
			b.MouseEnter:Connect(function()
				b.TextColor3 = INK
			end)
			b.MouseLeave:Connect(function()
				b.TextColor3 = MUTED
			end)
			b.Activated:Connect(function()
				TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad), { Position = UDim2.new((i - 1) * w, 3, 0, 3) }):Play()
				task.delay(0.12, onFlip, i)
			end)
		end
	end
end

local function huntLine(id: string, hunts)
	local HC = Config.Hunts
	if not HC.Names[id] then
		return nil
	end
	local kills = hunts[id] or 0
	local lit = hunts["moonlit:" .. id] or 0
	local rank, nextAt = 0, nil
	for i, m in HC.Milestones do
		if kills >= m then
			rank = i
		elseif not nextAt then
			nextAt = i
		end
	end
	local frac, toGo = 1, 0
	if nextAt then
		local prev = if nextAt > 1 then HC.Milestones[nextAt - 1] else 0
		frac = math.clamp((kills - prev) / (HC.Milestones[nextAt] - prev), 0, 1)
		toGo = HC.Milestones[nextAt] - kills
	end
	return {
		kills = kills, lit = lit, frac = frac,
		title = if rank > 0 then HC.Names[id] .. " " .. HC.Ranks[rank] else nil,
		nextText = if nextAt then string.format("%d more for %s %s", toGo, HC.Names[id], HC.Ranks[nextAt]) else "Every title earned",
	}
end

-- deps: row, state, windowTitle, windowSub, openWindow
function JournalPage.render(page: string?, deps)
	local row, state = deps.row, deps.state
	local tab = if page == "Resources" then 2 elseif page == "Places" then 3 else 1
	local bestiary = tab == 1
	local seen = state.fieldJournal or {}
	local hunts = state.hunts or {}
	deps.windowTitle.Text = "Field Journal"
	switch(row, tab, function(i)
		deps.openWindow("Journal", ({ "Mobs", "Resources", "Places" })[i])
	end)
	local found, count = 0, 0
	if tab == 3 then
		-- Moonveil's named places: found ones lit, the rest a clue
		local places = state.places or {}
		for _, l in Config.Landmarks or {} do
			count += 1
			local got = places[l.name] == true
			local f = card(row, 58, not got)
			new("Frame", { BackgroundColor3 = if got then GOLD else TRACK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(27, 29), Size = UDim2.fromOffset(14, 14), Rotation = 45, Parent = f }, {
				corner(3), if got then new("UIStroke", { Color = Color3.fromRGB(255, 240, 200), Transparency = 0.4, Thickness = 1 }) else nil,
			})
			if got then
				found += 1
				local pl = line(f, 50, 7, 24)
				text(pl, { Text = l.name, FontFace = SERIF, TextSize = 15, TextColor3 = INK, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), LayoutOrder = 1 })
				if newOnes["place:" .. l.name] then
					chip(pl, "New", GOLD, 2)
				end
				text(f, { Text = "Found", FontFace = SANS_REG, TextSize = 12, TextColor3 = GOLD, Position = UDim2.fromOffset(50, 32), Size = UDim2.new(1, -66, 0, 16) })
			else
				text(f, { Text = "Undiscovered place", FontFace = SERIF, TextSize = 15, TextColor3 = MUTED, Position = UDim2.fromOffset(50, 9), Size = UDim2.new(1, -66, 0, 20) })
				text(f, { Text = l.hint, FontFace = SANS_REG, TextSize = 12, TextColor3 = MUTED, TextTransparency = 0.2, Position = UDim2.fromOffset(50, 32), Size = UDim2.new(1, -66, 0, 16) })
			end
		end
		text(row(30), {
			Text = string.format("Each new place +%d Sky Shards; all of them +%d more", Config.LandmarkShards or 0, Config.LandmarkAllShards or 0),
			FontFace = SANS_REG, TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1),
		}).Parent.BackgroundTransparency = 1
	elseif bestiary then
		for _, id in MOBS do
			count += 1
			local key = "mob:" .. id
			if not seen[key] then
				local f = card(row, 92, true)
				crest(f, id, MUTED, true)
				text(f, { Text = "Undiscovered", FontFace = SERIF, TextSize = 16, TextColor3 = MUTED, Position = UDim2.fromOffset(94, 16), Size = UDim2.new(1, -110, 0, 22) })
				text(f, { Text = HINTS[id] or "Somewhere out there...", FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, TextTransparency = 0.2, Position = UDim2.fromOffset(94, 42), Size = UDim2.new(1, -110, 0, 18) })
				continue
			end
			found += 1
			local accent = if FRIENDLY[id] then JADE else ROSE
			local h = huntLine(id, hunts)
			local f = card(row, if h then 112 else 92)
			crest(f, id, accent, false)
			local head = line(f, 94, 11, 24)
			text(head, { Text = NAMES[id] or id, FontFace = SERIF, TextSize = 17, TextColor3 = accent, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 22), LayoutOrder = 1 })
			if newOnes[key] then
				chip(head, "New", GOLD, 2)
			end
			if FRIENDLY[id] then
				chip(head, "Friendly", JADE, 3)
			end
			text(f, { Text = HINTS[id] or "", FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(94, 37), Size = UDim2.new(1, -110, 0, 34) })
			if h then
				-- kills, the earned title (and Moonlit count), and a bar to the next title
				local hl = line(f, 94, 68, 20)
				text(hl, { Text = string.format("Defeated %d", h.kills), FontFace = SANS, TextSize = 13, TextColor3 = INK, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 16), LayoutOrder = 1 })
				if h.title then
					chip(hl, h.title, GOLD, 2)
				end
				if h.lit > 0 then
					chip(hl, string.format("%d Moonlit", h.lit), SILVER, 3)
				end
				local track = new("Frame", { BackgroundColor3 = TRACK, BorderSizePixel = 0, Position = UDim2.new(0, 94, 0, 94), Size = UDim2.new(0.55, -94, 0, 4), Parent = f }, { corner(2) })
				new("Frame", { BackgroundColor3 = if h.lit > 0 then SILVER else GOLD, BorderSizePixel = 0, Size = UDim2.fromScale(h.frac, 1), Parent = track }, { corner(2) })
				text(f, { Text = h.nextText, FontFace = SANS_REG, TextSize = 12, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 87), Size = UDim2.new(0.45, -10, 0, 16) })
			end
		end
	else
		for _, id in ITEMS do
			local def = Config.Items[id]
			if not def then
				continue
			end
			count += 1
			local have = (state.inv[id] or 0) > 0
			if not (seen["item:" .. id] or have) then
				local f = card(row, 54, true)
				new("Frame", { BackgroundColor3 = TRACK, Position = UDim2.fromOffset(17, 16), Size = UDim2.fromOffset(20, 20), Rotation = 45, Parent = f }, { corner(5) })
				text(f, { Text = "Undiscovered material", FontFace = SANS, TextSize = 14, TextColor3 = MUTED, Position = UDim2.fromOffset(54, 0), Size = UDim2.new(1, -66, 1, 0) })
				continue
			end
			found += 1
			local uses = {}
			for _, recipe in Config.Recipes do
				if recipe.cost and recipe.cost[id] and Config.Items[recipe.out] then
					table.insert(uses, Config.Items[recipe.out].name)
				end
			end
			local purpose = if #uses > 0 then "Used in " .. table.concat(uses, ", ") elseif (def.sell or 0) > 0 then "Sells for " .. def.sell .. " coins" else "Collected on your travels"
			local lines = math.ceil(#purpose / 86) -- ~86 characters fit on a line of the page
			local f = card(row, 46 + lines * 16)
			new("Frame", { BackgroundColor3 = def.color or GOLD, Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(22, 22), Rotation = 45, Parent = f }, {
				corner(5), new("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.6, Thickness = 1 }),
			})
			local ml = line(f, 54, 8, 22)
			text(ml, { Text = def.name, FontFace = SERIF, TextSize = 15, TextColor3 = INK, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), LayoutOrder = 1 })
			text(ml, { Text = "x" .. tostring(state.inv[id] or 0), FontFace = SANS, TextSize = 13, TextColor3 = GOLD, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 18), LayoutOrder = 2 })
			if newOnes["item:" .. id] then
				chip(ml, "New", GOLD, 3)
			end
			text(f, { Text = purpose, FontFace = SANS_REG, TextSize = 13, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(54, 31), Size = UDim2.new(1, -70, 0, lines * 16) })
		end
	end
	deps.windowSub.Text = string.format("%d of %d discovered", found, count)
	-- seen now: the New tags clear next time the page is drawn
	local prefix = ({ "mob:", "item:", "place:" })[tab]
	task.delay(0.5, function()
		for k in newOnes do
			if k:sub(1, #prefix) == prefix then
				newOnes[k] = nil
			end
		end
	end)
end

return JournalPage
