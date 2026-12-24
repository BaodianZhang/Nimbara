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
