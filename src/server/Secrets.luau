-- Secrets: five hidden finds around the world (Config.Secrets). Each is found once per player and
-- unlocks something for good - a companion, a title, a cape, a luck charm, a sword trail - never
-- coins or shards. Plaza secrets are built where there is a plaza; the rest on island servers.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)

local Secrets = {}
local part, blob, limb = Models.part, Models.blob, Models.limb
local byId = {}
for _, s in Config.Secrets do
	byId[s.id] = s
end
local folder: Folder
local Remotes
local hooks = {} -- set by Main: onFound(player, id) for effects that live in other modules

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function ground(pos: Vector3, from: number?): RaycastResult?
	local filter = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(filter, p.Character)
		end
	end
	rayParams.FilterDescendantsInstances = filter
	return workspace:Raycast(Vector3.new(pos.X, pos.Y + (from or 30), pos.Z), Vector3.new(0, -((from or 30) + 40), 0), rayParams)
end

local function isNight(): boolean
	local t = Lighting.ClockTime
	return t >= 18.6 or t < 5.4
end

function Secrets.has(player: Player, id: string): boolean
	local data = DataService.get(player)
	return data ~= nil and data.secrets ~= nil and data.secrets[id] == true
end

-- Sky Wisp: a little glowing companion that drifts after its owner. It lives in the character,
-- so the owner's client simulates it and it follows without lag.
function Secrets.wisp(player: Player, char: Model?)
	char = char or player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not Secrets.has(player, "Wish") or char:FindFirstChild("SkyWisp") then
		return
	end
	local sc = char:GetScale()
	local m = Instance.new("Model")
	m.Name = "SkyWisp"
	local glow = Color3.fromRGB(170, 230, 255)
	local core = part(m, { Name = "Core", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.55 * sc, Material = Enum.Material.Neon, Color = glow, CFrame = root.CFrame * CFrame.new(1.4 * sc, 1.4 * sc, 1 * sc) })
	local shell = part(m, { Shape = Enum.PartType.Ball, Size = Vector3.one * 0.95 * sc, Material = Enum.Material.Glass, Color = Color3.fromRGB(220, 245, 255), Transparency = 0.6, CFrame = core.CFrame })
	for side = -1, 1, 2 do
		part(m, { Size = Vector3.new(0.09, 0.16, 0.05) * sc, Color = Color3.fromRGB(30, 40, 70), CFrame = core.CFrame * CFrame.new(side * 0.12 * sc, 0.04 * sc, -0.27 * sc) })
	end
	for _, p in m:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			if p ~= core then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = core, p
				w.Parent = p
			end
		end
	end
	local light = Instance.new("PointLight")
	light.Color = glow
	light.Range = 7
	light.Brightness = 0.9
	light.Parent = core
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(glow, Color3.fromRGB(255, 255, 255))
	motes.LightEmission = 1
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.18 * sc), NumberSequenceKeypoint.new(1, 0) })
	motes.Transparency = NumberSequence.new(0.2)
	motes.Lifetime = NumberRange.new(0.6, 1)
	motes.Rate = 8
	motes.Speed = NumberRange.new(0.2, 0.6)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Parent = core
	local a0 = Instance.new("Attachment")
	a0.Parent = core
	local a1 = Instance.new("Attachment")
	a1.Name = "WispAnchor"
	a1.Position = Vector3.new(1.3, 1.5, 1.1) * sc -- over the right shoulder, a little behind
	a1.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Attachment0, ap.Attachment1 = a0, a1
	ap.Responsiveness = 9
	ap.MaxForce = 1e5
	ap.Parent = core
	local ao = Instance.new("AlignOrientation")
	ao.Attachment0, ao.Attachment1 = a0, a1
	ao.Responsiveness = 6
	ao.MaxTorque = 1e5
	ao.Parent = core
	m.PrimaryPart = core
	m.Parent = char
	m.Destroying:Connect(function()
		a1:Destroy()
	end)
	-- a gentle bob: the anchor drifts up and down (the align lags behind it, so it floats)
	task.spawn(function()
		local t = math.random() * 6
		while m.Parent and a1.Parent do
			t += 0.25
			a1.Position = Vector3.new(1.3 + 0.15 * math.sin(t * 0.7), 1.5 + 0.25 * math.sin(t), 1.1) * sc
			task.wait(0.25)
		end
	end)
end

-- Mark a secret found and hand over what it unlocks.
function Secrets.find(player: Player, id: string): boolean
	local def = byId[id]
	local data = DataService.get(player)
	if not def or not data then
		return false
	end
	data.secrets = data.secrets or {}
	if data.secrets[id] then
		return false
	end
	data.secrets[id] = true
	local count = 0
	for _, s in Config.Secrets do
		if data.secrets[s.id] then
			count += 1
		end
	end
	Progress.notify(player, string.format("Secret found: %s!  Unlocked %s.  (%d of %d)", def.name, def.reward, count, #Config.Secrets), "reward")
	Remotes.Hub:FireClient(player, "secret", id)
	Progress.push(player)
	if id == "Wish" then
		Secrets.wisp(player)
	end
	if hooks.onFound then
		task.spawn(hooks.onFound, player, id)
	end
	return true
end

local function prompt(parent: BasePart, action: string, object: string, dist: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0.4
	p.MaxActivationDistance = dist
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function glint(at: BasePart, color: Color3, rate: number)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(0.5, 0.9)
	pe.Rate = rate
	pe.Speed = NumberRange.new(0.3, 1)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Parent = at
	return pe
end

---------------------------------------------------------------------------------------------------
-- The Skywell's Wish: a coin glints at the bottom of the fountain, but only under the stars.
local function buildWish(base: Vector3)
	local m = Instance.new("Model")
	m.Name = "WishingCoin"
	local coin = part(m, { Name = "Coin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 0.7, 0.7), Material = Enum.Material.Foil, Color = Color3.fromRGB(240, 200, 90), CFrame = CFrame.new(base + Vector3.new(3.6, 1.25, 2.2)) * CFrame.Angles(0, 0.4, math.rad(90)), CanCollide = false })
	local sparkle = glint(coin, Color3.fromRGB(255, 230, 140), 3)
	local p = prompt(coin, "Make a wish", "A glinting coin", 11)
	m.Parent = folder
	p.Triggered:Connect(function(player)
		if isNight() then
			Secrets.find(player, "Wish")
		end
	end)
	-- it only shows (and only answers) at night
	local function update()
		local night = isNight()
		coin.Transparency = if night then 0 else 1
		sparkle.Enabled = night
		p.Enabled = night
	end
	update()
	Lighting:GetPropertyChangedSignal("ClockTime"):Connect(update)
end

-- The Cloud Nest: a small cloud off the side of the Cloudhop summit, with a nest and an egg.
local function buildNest(summit: Vector3, spire: Vector3)
	local out = (summit - spire) * Vector3.new(1, 0, 1)
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
	local side = Vector3.new(-out.Z, 0, out.X)
	local at = summit + (out * 0.55 + side * 0.85).Unit * (4.2 + 3.6 + 1.9) - Vector3.new(0, 0.8, 0)
	local m = Instance.new("Model")
	m.Name = "CloudNest"
	local disc = limb(m, at - Vector3.new(0, 0.9, 0), at, 1.9, { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(246, 248, 255) })
	for k = 0, 4 do
		local a = k / 5 * math.pi * 2
		blob(m, CFrame.new(at + Vector3.new(math.cos(a) * 1.5, -1.1, math.sin(a) * 1.5)), Vector3.new(2.2, 1.4, 2.2), { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(240, 244, 255), CanCollide = false })
	end
	-- a twig nest and a pale blue egg
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		local p1 = at + Vector3.new(math.cos(a) * 0.75, 0.2, math.sin(a) * 0.75)
		local p2 = at + Vector3.new(math.cos(a + 0.9) * 0.75, 0.35, math.sin(a + 0.9) * 0.75)
		limb(m, p1, p2, 0.09, { Material = Enum.Material.Wood, Color = Color3.fromRGB(120, 86, 52), CanCollide = false })
	end
	local egg = blob(m, CFrame.new(at + Vector3.new(0, 0.45, 0)), Vector3.new(0.55, 0.7, 0.55), { Name = "Egg", Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(190, 225, 245), CanCollide = false })
	glint(egg, Color3.fromRGB(200, 235, 255), 2)
	m.Parent = folder
	prompt(egg, "Look closer", "A cloud nest", 7).Triggered:Connect(function(player)
		Secrets.find(player, "Nest")
	end)
	disc.Anchored = true
end

-- The Fairy Ring: seven glowing mushrooms in a circle in the Thornwild. Step inside.
local function buildRing(center: Vector3, radius: number)
	local spots = {}
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2 + 0.3
		table.insert(spots, Vector2.new(math.cos(a), math.sin(a)) * radius * 0.62)
	end
	local at
	for _, s in spots do
		local hit = ground(center + Vector3.new(s.X, 0, s.Y))
		if hit and hit.Instance == workspace.Terrain then
			local clear = true
			local box = OverlapParams.new()
			box.FilterType = Enum.RaycastFilterType.Exclude
			box.FilterDescendantsInstances = { workspace.Terrain }
			for _, p in workspace:GetPartBoundsInRadius(hit.Position, 6, box) do
				if p.CanCollide then
					clear = false
					break
				end
			end
			if clear then
				at = hit.Position
				break
			end
		end
	end
	if not at then
		return
	end
	local m = Instance.new("Model")
	m.Name = "FairyRing"
	local cap = Color3.fromRGB(150, 230, 255)
	for k = 0, 6 do
		local a = k / 7 * math.pi * 2
		local p = at + Vector3.new(math.cos(a) * 2.6, 0, math.sin(a) * 2.6)
		local h = 0.5 + (k % 3) * 0.15
		limb(m, p, p + Vector3.new(0, h, 0), 0.12, { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(236, 230, 214), CanCollide = false })
		local c = blob(m, CFrame.new(p + Vector3.new(0, h, 0)), Vector3.new(0.6, 0.32, 0.6), { Material = Enum.Material.Neon, Color = cap, CanCollide = false })
		if k % 2 == 0 then
			glint(c, cap, 1)
		end
	end
	local zone = part(m, { Name = "RingZone", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4, 4.4, 4.4), CFrame = CFrame.new(at + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, 0, math.rad(90)), Transparency = 1, CanCollide = false })
	zone.CanTouch = true
	m.Parent = folder
	zone.Touched:Connect(function(hit)
		local player = Players:GetPlayerFromCharacter(hit.Parent)
		if player and Secrets.find(player, "Ring") then
			Remotes.Wilds:FireAllClients("ring", at)
		end
	end)
end

-- The Last Lantern: an old lantern on a post at the edge of the Mistling isle.
local function buildLantern(center: Vector3, radius: number)
	local at
	for k = 0, 15 do
		local a = 2.4 + k * 0.4
		for r = radius - 4, radius - 14, -2 do
			local hit = ground(center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			if hit then
				at = hit.Position
				break
			end
		end
		if at then
			break
		end
	end
	if not at then
		return
	end
	local m = Instance.new("Model")
	m.Name = "LastLantern"
	local wood = { Material = Enum.Material.Wood, Color = Color3.fromRGB(84, 62, 44) }
	limb(m, at, at + Vector3.new(0, 3.2, 0), 0.22, wood)
	limb(m, at + Vector3.new(0, 3.1, 0), at + Vector3.new(0.9, 3.1, 0), 0.12, wood)
	local lamp = part(m, { Name = "Lamp", Size = Vector3.new(0.55, 0.7, 0.55), CFrame = CFrame.new(at + Vector3.new(0.9, 2.55, 0)), Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 196, 110), CanCollide = false })
	part(m, { Size = Vector3.new(0.7, 0.12, 0.7), CFrame = CFrame.new(at + Vector3.new(0.9, 2.95, 0)), Material = Enum.Material.Metal, Color = Color3.fromRGB(60, 56, 52), CanCollide = false })
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 190, 110)
	l.Range = 10
	l.Brightness = 1.2
	l.Parent = lamp
	-- a four-leaf clover pressed against the glass
	part(m, { Size = Vector3.new(0.3, 0.3, 0.03), CFrame = CFrame.new(at + Vector3.new(0.9, 2.55, -0.3)) * CFrame.Angles(0, 0, math.rad(45)), Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(70, 160, 70), CanCollide = false })
	m.Parent = folder
	prompt(lamp, "Open the lantern", "An old lantern", 8).Triggered:Connect(function(player)
		Secrets.find(player, "Lantern")
	end)
end

-- The Fallen Star: a star lodged on a little rock just over the rim of each home island. An updraft
-- on the rock lifts you back up.
local starBuilt = {}
local function buildStar(island: Folder)
	local center = island:GetAttribute("Center")
	if typeof(center) ~= "Vector3" then
		return
	end
	local a = 3.9 + (tonumber(string.match(island.Name, "%d+")) or 0) * 0.37
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local rim
	for r = 18, 90, 1.5 do
		local hit = ground(center + dir * r, 20)
		if not hit or hit.Position.Y < center.Y - 6 then
			rim = r
			break
		end
	end
	if not rim then
		return
	end
	local at = center + dir * (rim + 3.2) - Vector3.new(0, 3.2, 0)
	local m = Instance.new("Model")
	m.Name = "FallenStar"
	local rock = blob(m, CFrame.new(at - Vector3.new(0, 0.9, 0)), Vector3.new(4.4, 1.8, 4.4), { Material = Enum.Material.Slate, Color = Color3.fromRGB(110, 104, 98) })
	blob(m, CFrame.new(at - Vector3.new(0, 2.1, 0)), Vector3.new(2.8, 2, 2.8), { Material = Enum.Material.Slate, Color = Color3.fromRGB(96, 90, 86), CanCollide = false })
	local star = blob(m, CFrame.new(at + Vector3.new(0.6, 0.55, 0.3)) * CFrame.Angles(0.5, 0.3, 0.7), Vector3.new(0.7, 1.1, 0.7), { Name = "Star", Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 240, 180), CanCollide = false })
	glint(star, Color3.fromRGB(255, 245, 200), 4)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 236, 170)
	l.Range = 9
	l.Brightness = 1.4
	l.Parent = star
	-- the updraft: a ring of drifting wisps; touching the rock's far side lifts you home
	local lift = part(m, { Name = "Updraft", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2.2, 2.2), CFrame = CFrame.new(at - dir * 1.1 + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90)), Material = Enum.Material.Neon, Color = Color3.fromRGB(220, 240, 255), Transparency = 0.6, CanCollide = false })
	lift.CanTouch = true
	-- the client moves its own character, so it applies the push when it touches this
	lift:SetAttribute("Push", -dir * 26 + Vector3.new(0, 74, 0))
	m.Parent = island
	rock.Anchored = true
	prompt(star, "Take the star", "A fallen star", 8).Triggered:Connect(function(player)
		Secrets.find(player, "Star")
	end)
end

function Secrets.init(remotes, opts)
	Remotes = remotes
	hooks.onFound = opts.onFound
	folder = Instance.new("Folder")
	folder.Name = "Secrets"
	folder.Parent = workspace
	task.spawn(function()
		task.wait(4) -- let the plaza, the wilds and the raid isle finish building their ground
		if opts.skywell then
			buildWish(opts.skywell)
		end
		if opts.summit and opts.spire then
			buildNest(opts.summit, opts.spire)
		end
		if opts.wilds then
			buildRing(opts.wilds, opts.wildsRadius)
		end
		if opts.raid then
			buildLantern(opts.raid, opts.raidRadius)
		end
	end)
	if opts.islands then
		-- islands load as their owners join: look for new ones now and then
		task.spawn(function()
			while true do
				for _, isl in opts.islands:GetChildren() do
					if not starBuilt[isl] and isl:GetAttribute("Center") and isl:FindFirstChild("Features") then
						starBuilt[isl] = true
						task.delay(3, buildStar, isl) -- give the terrain a moment
					end
				end
				task.wait(5)
			end
		end)
	end
end

return Secrets
