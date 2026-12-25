-- SanctumArt (client): dresses the Moonwell Sanctum with its Blender meshes (DUNGEON.md, milestone 2).
--
-- The server holds only invisible collision (Sanctum.luau); this script lays the art from the same SanctumLayout.
-- Each mesh kind is built once with MeshForge and baked static, then cloned for every placement, so the whole
-- temple costs a handful of meshes in memory. Built when the player comes within REACH of the sanctum, taken
-- down again when they leave. Lanterns get a warm glow and a light (MoonveilGlow makes them breathe).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local L = require(ReplicatedStorage.Nimbara.SanctumLayout)
local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)

local player = Players.LocalPlayer
local FLAME = Color3.fromRGB(255, 214, 150)

local art: Folder? = nil
local templates: { [string]: { part: BasePart, offset: Vector3 } } = {}

local function template(mesh: string)
	local t = templates[mesh]
	if t then
		return t
	end
	local data = require(ReplicatedStorage.Nimbara.Meshes:WaitForChild(mesh) :: ModuleScript)
	local part, live = BM.build(data, CFrame.new(), nil, { static = true })
	t = { part = part, offset = live.offset, data = data }
	templates[mesh] = t
	return t
end

local function lantern(parent: Instance, cf: CFrame, t, galleryIndex: number?)
	local m = Instance.new("Model")
	m.Name = "Lantern_Sanctum"
	local d = t.data
	local glow = Instance.new("Part")
	glow.Name = "Flame"
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanQuery = false
	glow.CanTouch = false
	glow.CastShadow = false
	glow.Material = Enum.Material.Neon
	glow.Color = FLAME
	glow.Size = d.lightSize or Vector3.new(0.9, 1.2, 0.9)
	glow.CFrame = cf * CFrame.new(d.light or Vector3.new(0, 4, 0))
	glow.Parent = m
	local light = Instance.new("PointLight")
	light.Color = FLAME
	light.Range = 22
	light.Brightness = 1.6
	light.Shadows = true
	light.Parent = glow
	if galleryIndex then
		-- the Gloom Gallery starts dark: SanctumHud lights each lantern when the Moonlantern's holder does
		m:SetAttribute("GalleryIndex", galleryIndex)
		m:SetAttribute("On", false)
		glow.Transparency = 1
		light.Enabled = false
	end
	m.Parent = parent
end

-- the set glow budget (LightMeter: bloom share under ~35%, glare p90 near the tile rooms')
local GLOW_LINE = 0.72 -- decor lines' brightness
local GLOW_LINE_T = 0.46 -- and their transparency (Neon shines less through it; rev 24b: dimmer)
local GLOW_SOFT_T = 0.93 -- big sheets: a faint veil
-- rooms with the most line glow (LightMeter 2026-12-24: median glare 110-140 against a budget of 110)
-- rev 24c (LightMeter with the player in each room: Landing/Gallery/Cistern/Bloom glare 54-81, budget 55, p90 180-209
-- over 170): every set's lines dimmer again; Bloom Court and the Mirrors join the table
local GLOW_SET_T = { SetRotunda = 0.8, SetBridge = 0.8, SetCistern = 0.8, SetHeart = 0.8, SetBloom = 0.78, SetMirrors = 0.62 }

local GLOW = {
	Cyan = Color3.fromRGB(120, 226, 255),
	Gold = Color3.fromRGB(255, 200, 120),
	Teal = Color3.fromRGB(110, 255, 220),
	Violet = Color3.fromRGB(186, 150, 255),
	Pearl = Color3.fromRGB(226, 232, 255),
	Warm = Color3.fromRGB(255, 202, 140),
	Rose = Color3.fromRGB(255, 176, 214),
	Mist = Color3.fromRGB(96, 118, 170), -- the Bloom Court's ripples and leak-window moonlight: a faint veil
}

-- the set pieces' light: a moonbeam and its pool where the room has an oculus, warm lamps, a cool fill
local function light(parent: Instance, at: Vector3, color: Color3, range: number, brightness: number, shadows: boolean?)
	local p = Instance.new("Part")
	p.Name = "Light"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = at
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness * 0.6 -- rev 24b: the set lights at 60% ("the dungeon is too bright")
	l.Shadows = shadows == true
	l.Parent = p
	p.Parent = parent
	return p
end

local function setLights(set: Model, st, anchors)
	local cf = st.cf
	if anchors.Oculus and anchors.Lantern then
		-- the column of moonlight from the oculus to the basin: a soft glowing shaft and two lights
		local top, bottom = cf * anchors.Oculus, cf * (anchors.Lantern - Vector3.new(0, 4, 0))
		local beam = Instance.new("Part")
		beam.Name = "Moonbeam"
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Shape = Enum.PartType.Cylinder
		beam.Material = Enum.Material.Neon
		beam.Color = Color3.fromRGB(170, 205, 255)
		beam.Transparency = 0.9
		local h = (top - bottom).Magnitude
		beam.Size = Vector3.new(h, 5, 5)
		beam.CFrame = CFrame.new((top + bottom) / 2) * CFrame.Angles(0, 0, math.pi / 2)
		beam.Parent = set
		light(set, bottom + Vector3.new(0, 2, 0), Color3.fromRGB(170, 215, 255), 26, 2.2, true)
		light(set, (top + bottom) / 2 + Vector3.new(0, 6, 0), Color3.fromRGB(150, 185, 255), 30, 1.2)
	end
	for name, at in anchors do
		if string.match(name, "^Lamp%d+$") then
			light(set, cf * at, Color3.fromRGB(255, 196, 120), 12, 1.4)
		elseif string.match(name, "^Moon%d+$") then
			-- the hanging crescents: a faint cool pool of light under each
			light(set, cf * at - Vector3.new(0, 1.5, 0), Color3.fromRGB(150, 200, 255), 16, 0.55)
		end
	end
end

-- a set piece's dark lantern towers (anchors Sconce1..n): flames that SanctumHud lights with the server's Sconce_i
local SET_FLAME = { data = { light = Vector3.zero, lightSize = Vector3.new(0.75, 1.1, 0.75) } }

-- a small set (a tide wheel, a lotus pad) baked into loose parts with their offsets, so it can be moved as one
local movers: { [string]: { { part: BasePart, offset: Vector3 } } } = {}
local function mover(name: string)
	local cached = movers[name]
	if cached then
		return cached
	end
	local meshes = ReplicatedStorage.Nimbara.Meshes
	local mm = meshes:FindFirstChild(name)
	if not mm then
		return nil
	end
	local man = require(mm :: ModuleScript) :: any
	local list = {}
	local function add(names, colour: Color3?)
		for _, nm in names do
			local data = require(meshes:WaitForChild(nm) :: ModuleScript)
			local part, live = BM.build(data, CFrame.new(), nil, { static = true, material = if colour then Enum.Material.Neon else nil })
			if colour then
				part.Color = colour
				part.CastShadow = false
			end
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			table.insert(list, { part = part, offset = live.offset })
		end
	end
	add(man.stone, nil)
	for colour, names in man.glow do
		add(names, GLOW[colour] or Color3.new(1, 1, 1))
	end
	movers[name] = list
	return list
end

local function cloneMover(name: string, parent: Instance): { { part: BasePart, offset: Vector3 } }?
	local t = mover(name)
	if not t then
		return nil
	end
	local out = {}
	for _, it in t do
		local c = it.part:Clone()
		c.Parent = parent
		table.insert(out, { part = c, offset = it.offset })
	end
	return out
end

local function place(list, cf: CFrame)
	for _, it in list do
		it.part.CFrame = cf * CFrame.new(it.offset)
	end
end

-- the Tidewheel Cistern's moving parts: the three wheels turn to the server's Tidewheel1..3 (a quarter turn each,
-- eased like a heavy wheel: it gathers, swings a touch past and settles), and every lotus pad glides up or down
-- after its collision part's Up attribute (rising slowly with a little bob, sinking quickly); a sunken pad leaves a
-- faint ring on the water so you can see where the roads could be
local cisternConn: RBXScriptConnection? = nil
local function buildCistern(folder: Instance, st, anchors)
	local sanctum = workspace:FindFirstChild("Sanctum")
	local wheels = {}
	for i = 1, 3 do
		local at = anchors["Wheel" .. i]
		local list = at and cloneMover("CisternWheel" .. i, folder)
		if list then
			table.insert(wheels, { list = list, cf = st.cf * CFrame.new(at), i = i, ang = 0, vel = 0, sway = math.random() * 6 })
		end
	end
	local water = (st.cf * CFrame.new(0, -7.2, 0)).Position.Y
	local pads = {}
	local function addPad(p: Instance)
		if not p:IsA("BasePart") or pads[p] then
			return
		end
		local list = cloneMover(if p:GetAttribute("Variant") == "A" then "CisternPadA" else "CisternPadB", folder)
		if not list then
			return
		end
		local ghost = Instance.new("Part")
		ghost.Name = "PadGhost"
		ghost.Anchored = true
		ghost.CanCollide = false
		ghost.CanQuery = false
		ghost.CanTouch = false
		ghost.CastShadow = false
		ghost.Shape = Enum.PartType.Cylinder
		ghost.Material = Enum.Material.Neon
		ghost.Color = GLOW.Teal
		ghost.Size = Vector3.new(0.04, 3.0, 3.0)
		ghost.Transparency = 1
		ghost.Parent = folder
		local top = p.Position.Y + p.Size.X / 2
		pads[p] = { list = list, y = top, ghost = ghost, yaw = math.rad(p:GetAttribute("Yaw") or 0), ph = math.random() * 6 }
	end
	for _, p in CollectionService:GetTagged("CisternPad") do
		addPad(p)
	end
	local addConn = CollectionService:GetInstanceAddedSignal("CisternPad"):Connect(addPad)
	if cisternConn then
		cisternConn:Disconnect()
	end
	local t0 = os.clock()
	cisternConn = RunService.RenderStepped:Connect(function(dt)
		if not folder.Parent then
			addConn:Disconnect()
			if cisternConn then
				cisternConn:Disconnect()
				cisternConn = nil
			end
			return
		end
		dt = math.min(dt, 0.1)
		local t = os.clock() - t0
		for _, w in wheels do
			local pos = (sanctum and sanctum:GetAttribute("Tidewheel" .. w.i)) or 0
			-- the target only ever grows (a wheel turns one way), so a 3 -> 0 step is one more quarter, not a spin back
			w.turns = w.turns or pos
			if pos ~= (w.turns % 4) then
				w.turns += (pos - w.turns % 4) % 4
			end
			local goal = w.turns * math.pi / 2
			-- a damped spring a little under critical: a heavy wheel that overshoots by a few degrees and settles
			local k, c = 26, 7.5
			w.vel += ((goal - w.ang) * k - w.vel * c) * dt
			w.ang += w.vel * dt
			local idle = 0.025 * math.sin(t * 0.9 + w.sway)
			place(w.list, w.cf * CFrame.Angles(w.ang + idle, 0, 0))
		end
		for p, d in pads do
			if not p.Parent then
				for _, it in d.list do
					it.part:Destroy()
				end
				d.ghost:Destroy()
				pads[p] = nil
				continue
			end
			local up = p:GetAttribute("Up") == true
			local goal = p.Position.Y + p.Size.X / 2
			-- follow the collision closely, but smoothly: the server's tween reaches us in steps
			d.y += (goal - d.y) * (1 - math.exp(-dt * (if up then 9 else 14)))
			local bob = if up then 0.04 * math.sin(t * 1.4 + d.ph) else 0
			local tilt = if up then 0.025 * math.sin(t * 1.1 + d.ph) else 0
			place(d.list, CFrame.new(p.Position.X, d.y + bob, p.Position.Z) * CFrame.Angles(0, d.yaw, 0) * CFrame.Angles(tilt, 0, tilt * 0.6))
			local gt = if up then 1 else 0.72
			d.ghost.Transparency += (gt - d.ghost.Transparency) * (1 - math.exp(-dt * 4))
			d.ghost.CFrame = CFrame.new(p.Position.X, water + 0.04, p.Position.Z) * CFrame.Angles(0, 0, math.pi / 2)
		end
	end)
end

-- the Starglass Orrery's moving parts: the orrery's rings turning (the equator group one way, the tilted zodiac band
-- the other), the five statues swinging to the server's Facing on a soft spring (a turn gathers, overshoots a hair and
-- settles), a possessed statue shuddering in a violet ring, the moonbeam drawn from the server's MirrorBeam (each new
-- segment shoots out from where the last one turned, a soft halo round a bright core, a flare where it ends), and
-- the Moon Seal's window filling with light as MirrorCharge rises
local mirrorsConn: RBXScriptConnection? = nil
local function neon(parent: Instance, color: Color3, transparency: number, name: string): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = transparency
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.1, 0.3, 0.3)
	p.Parent = parent
	return p
end

-- the Bloom Court's four bells (BloomBell, tools/blender/room_bloom.py): each hangs at its Bell anchor and swings
-- like a heavy bronze pendulum when the server's Bell<i>Rings count rises (a struck bell rocks hard and settles
-- over a few seconds), a rose halo and light gather on it once it counts inside the Bloom Ward, and the ward itself
-- is a slowly turning dome of petal light round the knight
local bloomConn: RBXScriptConnection? = nil
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local function buildBloom(folder: Instance, st, anchors)
	local cf = st.cf
	local list = {}
	for i = 1, 4 do
		local a = anchors["Bell" .. i]
		local parts = a and cloneMover("BloomBell", folder)
		if parts then
			local halo = neon(folder, GLOW.Rose, 1, "BellHalo")
			halo.Shape = Enum.PartType.Ball
			halo.Size = Vector3.new(3.6, 3.6, 3.6)
			local pl = Instance.new("PointLight")
			pl.Color = GLOW.Rose
			pl.Range = 14
			pl.Brightness = 0
			pl.Shadows = false
			pl.Parent = halo
			list[i] = { parts = parts, at = cf * a, ang = 0, vel = 0, yaw = 0, rings = nil, lit = 0, halo = halo, light = pl }
			place(parts, CFrame.new(cf * a))
		end
	end
	local dome = neon(folder, GLOW.Rose, 1, "BloomWard")
	dome.Shape = Enum.PartType.Ball
	dome.Material = Enum.Material.ForceField
	dome.Size = Vector3.new(11, 11, 11)
	local wardK = 0
	if bloomConn then
		bloomConn:Disconnect()
	end
	bloomConn = RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 1 / 20)
		local sanctum = workspace:FindFirstChild("Sanctum")
		local props = sanctum and sanctum:FindFirstChild("Props")
		local f = props and props:FindFirstChild("Bloom")
		for i, b in list do
			local rings = f and f:GetAttribute("Bell" .. i .. "Rings") or 0
			if b.rings == nil then
				b.rings = rings
			elseif rings > b.rings then
				b.rings = rings
				b.vel += 2.6 * (if b.ang >= 0 then 1 else -1)
				b.yaw = math.random() * 0.6 - 0.3
				Sfx.play("chime", b.at, 1.0, 0.55 + i * 0.07)
			end
			-- a damped pendulum (a bronze bell's long, slow swing)
			local acc = -9 * b.ang - 1.1 * b.vel
			b.vel += acc * dt
			b.ang += b.vel * dt
			place(b.parts, CFrame.new(b.at) * CFrame.Angles(0, b.yaw, 0) * CFrame.Angles(b.ang, 0, 0))
			local want = if f and f:GetAttribute("Bell" .. i .. "Lit") then 1 else 0
			b.lit += (want - b.lit) * (1 - math.exp(-dt * 4))
			b.halo.CFrame = CFrame.new(b.at) * CFrame.Angles(0, b.yaw, 0) * CFrame.Angles(b.ang, 0, 0) * CFrame.new(0, -1.1, 0)
			b.halo.Transparency = 1 - 0.55 * b.lit
			b.light.Brightness = 1.6 * b.lit
		end
		-- the ward dome round the knight
		local ref = sanctum and sanctum:FindFirstChild("Boss") :: ObjectValue?
		local m = ref and ref.Value :: Model?
		local want = if f and f:GetAttribute("Ward") and m and m.PrimaryPart then 1 else 0
		wardK += (want - wardK) * (1 - math.exp(-dt * (if want > wardK then 3 else 7)))
		if m and m.PrimaryPart and wardK > 0.01 then
			local t = os.clock()
			dome.CFrame = CFrame.new(m.PrimaryPart.Position) * CFrame.Angles(0, t * 0.4, 0)
			dome.Size = Vector3.one * (10 + 1.2 * wardK + 0.3 * math.sin(t * 2.2))
			dome.Transparency = 1 - 0.75 * wardK
		else
			dome.Transparency = 1
		end
	end)
end

local function buildMirrors(folder: Instance, st, anchors)
	local sanctum = workspace:FindFirstChild("Sanctum")
	local cf = st.cf
	local BEAM_Y = 3.2
	local core = cf * (anchors.Core or Vector3.new(0, 8.6, 40))
	local ringA = cloneMover("MirrorOrreryA", folder)
	local ringB = cloneMover("MirrorOrreryB", folder)
	local statues = {}
	for i = 1, 5 do
		local at = anchors["Statue" .. i]
		local list = at and cloneMover("MirrorStatue" .. i, folder)
		if list then
			local ring = neon(folder, GLOW.Violet, 1, "PossessRing")
			ring.Size = Vector3.new(0.08, 3.4, 3.4)
			local glint = Instance.new("PointLight")
			glint.Color = GLOW.Pearl
			glint.Range = 10
			glint.Brightness = 0
			glint.Shadows = false
			local gp = neon(folder, GLOW.Pearl, 1, "MirrorGlint")
			gp.Shape = Enum.PartType.Ball
			gp.Size = Vector3.new(1.1, 1.1, 1.1)
			glint.Parent = gp
			statues[i] = { list = list, at = cf * at, yaw = nil, vel = 0, ring = ring, glint = gp, light = glint, ph = math.random() * 6, lit = 0 }
		end
	end
	local function serverStatue(i: number): BasePart?
		local props = sanctum and sanctum:FindFirstChild("Props")
		local f = props and props:FindFirstChild("Mirrors")
		return f and f:FindFirstChild("MirrorStatue" .. i) :: BasePart?
	end
	-- the beam's pool of segments: a bright core and a soft halo each
	local segs = {}
	local function seg(i: number)
		local sg = segs[i]
		if not sg then
			sg = { core = neon(folder, Color3.fromRGB(246, 248, 255), 0.05, "BeamCore"), halo = neon(folder, GLOW.Violet, 0.78, "BeamHalo"), len = 0, a = nil }
			segs[i] = sg
		end
		return sg
	end
	local flare = neon(folder, GLOW.Pearl, 1, "BeamFlare")
	flare.Shape = Enum.PartType.Ball
	local flareLight = Instance.new("PointLight")
	flareLight.Color = GLOW.Pearl
	flareLight.Range = 12
	flareLight.Brightness = 0
	flareLight.Parent = flare
	-- the Moon Seal: a disc of light laid over the window's moon, and the crystal's own light
	local seal = anchors.Seal and neon(folder, GLOW.Pearl, 1, "SealLight")
	if seal then
		seal.Size = Vector3.new(0.06, 2.7, 2.7)
		local sp = cf * anchors.Seal
		-- the window faces south into the room
		seal.CFrame = CFrame.new(sp) * CFrame.Angles(0, math.pi / 2, 0)
	end
	local crystalLight = Instance.new("PointLight")
	crystalLight.Color = GLOW.Violet
	crystalLight.Range = 14
	crystalLight.Brightness = 0.4
	local cl = neon(folder, GLOW.Violet, 1, "SealCrystalGlow")
	cl.Shape = Enum.PartType.Ball
	cl.Size = Vector3.new(1.4, 1.4, 1.4)
	cl.Position = cf * ((anchors.Receiver or Vector3.new(0, 3.2, 75.6)) + Vector3.new(0, 0.3, 0))
	crystalLight.Parent = cl
	-- the core's light
	light(folder, core, Color3.fromRGB(200, 210, 255), 22, 1.6, true)

	if mirrorsConn then
		mirrorsConn:Disconnect()
	end
	local t0 = os.clock()
	local charge = 0
	mirrorsConn = RunService.RenderStepped:Connect(function(dt)
		if not folder.Parent then
			if mirrorsConn then
				mirrorsConn:Disconnect()
				mirrorsConn = nil
			end
			return
		end
		dt = math.min(dt, 0.1)
		local t = os.clock() - t0
		if ringA then
			place(ringA, CFrame.new(core) * CFrame.Angles(0, t * 0.09, 0))
		end
		if ringB then
			place(ringB, CFrame.new(core) * CFrame.Angles(0, -t * 0.14 + 0.6, 0))
		end
		-- the beam's points and the statues it lights
		local str = sanctum and sanctum:GetAttribute("MirrorBeam")
		local pts = {}
		local ending = ""
		if typeof(str) == "string" then
			local path, e = string.match(str, "^(.*)|(.*)$")
			ending = e or ""
			for x, z in string.gmatch(path or "", "([%-%d%.]+),([%-%d%.]+)") do
				table.insert(pts, (cf * Vector3.new(tonumber(x) :: number, BEAM_Y, tonumber(z) :: number)))
			end
		end
		local litSet = {}
		for i = 1, 5 do
			local sv = serverStatue(i)
			local d = statues[i]
			if d and sv then
				local f = sv:GetAttribute("Facing") or 0
				local want = math.pi / 2 - f * math.pi / 4
				if not d.yaw then
					d.yaw = want
				end
				-- the nearest turn to the new facing (never the long way round)
				local diff = (want - d.yaw + math.pi) % (2 * math.pi) - math.pi
				local goal = d.yaw + diff
				d.vel += ((goal - d.yaw) * 60 - d.vel * 13) * dt
				d.yaw += d.vel * dt
				local possessed = sv:GetAttribute("Possessed") == true
				local shake = if possessed then 0.05 * math.sin(t * 31 + d.ph) else 0
				place(d.list, CFrame.new(d.at) * CFrame.Angles(0, d.yaw + shake, 0))
				local rt = if possessed then 0.25 + 0.15 * math.sin(t * 6) else 1
				d.ring.Transparency += (rt - d.ring.Transparency) * (1 - math.exp(-dt * 8))
				d.ring.CFrame = CFrame.new(d.at + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, 0, math.pi / 2)
				local mirror = d.at + Vector3.new(math.sin(d.yaw), 0, math.cos(d.yaw)) * 0.75 + Vector3.new(0, BEAM_Y, 0)
				d.mirror = mirror
				for _, p in pts do
					if (p - (d.at + Vector3.new(0, BEAM_Y, 0))).Magnitude < 0.5 then
						litSet[i] = true
					end
				end
				d.lit += ((if litSet[i] then 1 else 0) - d.lit) * (1 - math.exp(-dt * 10))
				d.glint.Position = mirror
				d.glint.Transparency = 1 - 0.55 * d.lit
				d.light.Brightness = 2.2 * d.lit
			end
		end
		-- draw the segments: a new or changed segment shoots out from its start
		for i = 1, math.max(#pts - 1, #segs) do
			local a, b = pts[i], pts[i + 1]
			local sg = seg(i)
			if a and b then
				local full = (b - a).Magnitude
				if not sg.a or (sg.a - a).Magnitude > 0.05 or not sg.b or (sg.b - b).Magnitude > 0.05 then
					if not sg.a or (sg.a - a).Magnitude > 0.05 or (sg.b and ((sg.b - a).Unit - (b - a).Unit).Magnitude > 0.01) then
						sg.len = 0
					end
					sg.a, sg.b = a, b
				end
				sg.len = math.min(full, sg.len + dt * 140)
				local dir = (b - a).Unit
				local mid = a + dir * (sg.len / 2)
				local pulse = 0.06 * math.sin(t * 9 + i)
				local look = CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.pi / 2, 0)
				sg.core.Size = Vector3.new(math.max(sg.len, 0.05), 0.32 + pulse, 0.32 + pulse)
				sg.core.CFrame = look
				sg.core.Transparency = 0.05
				sg.halo.Size = Vector3.new(math.max(sg.len, 0.05), 1.0 + pulse * 3, 1.0 + pulse * 3)
				sg.halo.CFrame = look
				sg.halo.Transparency = 0.8
			else
				sg.core.Transparency = 1
				sg.halo.Transparency = 1
				sg.a, sg.b, sg.len = nil, nil, 0
			end
		end
		local last = pts[#pts]
		if last and #pts >= 2 then
			flare.Size = Vector3.one * (1.2 + 0.25 * math.sin(t * 12))
			flare.Position = last
			flare.Transparency = 0.25
			flareLight.Brightness = 2
		else
			flare.Transparency = 1
			flareLight.Brightness = 0
		end
		-- the seal
		local want = (sanctum and sanctum:GetAttribute("MirrorCharge")) or 0
		charge += (want - charge) * (1 - math.exp(-dt * 5))
		if seal then
			seal.Transparency = 1 - 0.85 * charge
		end
		cl.Transparency = 1 - 0.6 * charge - (if ending == "seal" then 0.15 + 0.1 * math.sin(t * 14) else 0)
		crystalLight.Brightness = 0.4 + 3 * charge
	end)
end

local function build()
	local folder = Instance.new("Folder")
	folder.Name = "SanctumArt"
	local n, gallery = 0, 0
	for _, p in L.pieces() do
		local t = template(p.mesh)
		local part = t.part:Clone()
		part.CFrame = p.cf * CFrame.new(t.offset)
		part.Parent = folder
		if p.mesh == "SanctumLantern" then
			if p.room == "Gallery" then
				gallery += 1
			end
			lantern(folder, p.cf, t, if p.room == "Gallery" then gallery else nil)
		end
		n += 1
		if n % 40 == 0 then
			task.wait() -- spread the work over frames
		end
	end
	-- Blender set pieces: stone chunks (vertex colour), glow chunks drawn in Neon, lights at the anchors
	for _, st in L.sets() do
		local meshes = ReplicatedStorage.Nimbara.Meshes
		local man = require(meshes:WaitForChild(st.manifest) :: ModuleScript) :: any
		local set = Instance.new("Model")
		set.Name = st.manifest
		for _, name in man.stone do
			local data = require(meshes:WaitForChild(name) :: ModuleScript)
			local part = BM.build(data, st.cf, set, { static = true })
			part.CastShadow = true
			task.wait()
		end
		for colour, names in man.glow do
			for _, name in names do
				local data = require(meshes:WaitForChild(name) :: ModuleScript)
				local part = BM.build(data, st.cf, set, { static = true, material = Enum.Material.Neon })
				-- glow budget (tools/moonveil2/LightMeter): decor lines sit just under the bloom threshold, big
				-- sheets (mist, water light, pools: "<colour>Soft") are a faint veil; only focal lights bloom
				local base = string.gsub(colour, "Soft$", "")
				local soft = base ~= colour or base == "Mist" -- Bloom Court's mist ribbons are big sheets too
				local c = GLOW[base] or Color3.new(1, 1, 1)
				local h, sat, val = c:ToHSV()
				part.Color = Color3.fromHSV(h, math.min(1, sat * 1.12), val * (if soft then 0.62 else GLOW_LINE))
				part.Transparency = if soft then GLOW_SOFT_T else (GLOW_SET_T[st.manifest] or GLOW_LINE_T)
				part.CastShadow = false
				task.wait()
			end
		end
		setLights(set, st, man.anchors)
		if st.manifest == "SetCistern" then
			buildCistern(folder, st, man.anchors)
		elseif st.manifest == "SetMirrors" then
			buildMirrors(folder, st, man.anchors)
		elseif st.manifest == "SetBloom" then
			buildBloom(folder, st, man.anchors)
		end
		for i = 1, 16 do
			local at = man.anchors["Sconce" .. i]
			if not at then
				break
			end
			lantern(folder, st.cf * CFrame.new(at), SET_FLAME, i)
		end
		set.Parent = folder
	end
	folder.Parent = workspace
	art = folder
end

task.spawn(function()
	local middle = L.at(0, 10, L.LENGTH / 2)
	while true do
		task.wait(1)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local d = (root.Position - middle).Magnitude
			if not art and d < L.REACH then
				build()
			elseif art and d > L.REACH + 200 then
				art:Destroy()
				art = nil
			end
		end
	end
end)
