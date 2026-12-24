-- SanctumArt (client): dresses the Moonwell Sanctum with its Blender meshes (DUNGEON.md, milestone 2).
--
-- The server holds only invisible collision (Sanctum.luau); this script lays the art from the same SanctumLayout.
-- Each mesh kind is built once with MeshForge and baked static, then cloned for every placement, so the whole
-- temple costs a handful of meshes in memory. Built when the player comes within REACH of the sanctum, taken
-- down again when they leave. Lanterns get a warm glow and a light (MoonveilGlow makes them breathe).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local GLOW = { Cyan = Color3.fromRGB(120, 226, 255), Gold = Color3.fromRGB(255, 200, 120) }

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
	l.Brightness = brightness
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
		beam.Transparency = 0.86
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
				part.Color = GLOW[colour] or Color3.new(1, 1, 1)
				part.CastShadow = false
				task.wait()
			end
		end
		setLights(set, st, man.anchors)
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
