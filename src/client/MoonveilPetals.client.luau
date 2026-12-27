-- MoonveilPetals (client): on the rebuilt island (Workspace.MoonveilNew) petals drift off the blossom trees
-- near you on a slow, turning breeze: sakura petals in soft pinks, maple leaves in red, orange and gold. Each
-- one flutters (a sideways sway and a tumbling spin) as it falls, settles flat on the grass, rests a moment and
-- fades. Render-only and local: a small pool of tiny parts moved with BulkMoveTo, sized by graphics quality.
-- (MoonveilBreeze's petals belong to the retired map and stay off here.)

local Players = game:GetService("Players")
local Quality = require(script.Parent:WaitForChild("Quality"))
local RunService = game:GetService("RunService")

local CENTRE = Vector3.new(1480, 186, 1000) -- the island's centre on the map (the model streams in empty)
local RANGE = 700
local NEAR = 70 -- trees within this many studs of the camera's focus shed petals
local LIFE = 26
local REST = 2.6 -- seconds a fallen petal lies on the grass before fading

local player = Players.LocalPlayer
local rng = Random.new()

local SAKURA = {
	Color3.fromRGB(255, 196, 222),
	Color3.fromRGB(255, 214, 232),
	Color3.fromRGB(250, 178, 210),
	Color3.fromRGB(255, 232, 240),
}
local MAPLE = {
	Color3.fromRGB(226, 82, 58),
	Color3.fromRGB(240, 128, 52),
	Color3.fromRGB(246, 182, 70),
}

local island: Instance? = nil
local trees = {} -- marker -> { kind, height }
local treeList = {}
local dirty = true

local function addTree(p: Instance)
	if not p:IsA("BasePart") or p.Name ~= "Marker" or trees[p] then
		return
	end
	local mesh = p:GetAttribute("Mesh")
	if typeof(mesh) ~= "string" then
		return
	end
	local kind = if string.sub(mesh, 1, 10) == "TreeSakura" then "sakura" elseif string.sub(mesh, 1, 9) == "TreeMaple" then "maple" else nil
	if not kind then
		return
	end
	local scale = p:GetAttribute("Scale") or 1
	trees[p] = { kind = kind, height = (if kind == "sakura" then 44 else 34) * scale }
	dirty = true
end
local function removeTree(p: Instance)
	if trees[p] then
		trees[p] = nil
		dirty = true
	end
end

task.spawn(function()
	local isl = workspace:WaitForChild("MoonveilNew", 120)
	if not isl then
		return
	end
	island = isl
	for i, p in isl:GetDescendants() do
		addTree(p)
		if i % 4000 == 0 then
			task.wait()
		end
	end
	isl.DescendantAdded:Connect(addTree)
	isl.DescendantRemoving:Connect(removeTree)
end)

-- how many petals at once: by the player's graphics level (Automatic counts as high on desktop)
local function budget(): number
	local ok, level = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	if not ok or level == 0 then
		return 54
	end
	return math.floor(14 + level * 4.6) -- 18 .. 60
end

local folder: Folder? = nil
local petals = {}
local pool = {}
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.IgnoreWater = false

local function makePart(): BasePart
	local p = table.remove(pool)
	if p then
		return p
	end
	p = Instance.new("Part")
	p.Name = "Petal"
	p.Material = Enum.Material.SmoothPlastic
	-- a sphere mesh fills the thin block as a flat oval: a soft petal, never a little box (Ball parts stay round)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local function spawnPetal(focus: Vector3)
	local near = {}
	local reach = if Quality.extras() then NEAR else 0 -- Graphics: Low stills the petals
	for _, m in treeList do
		local d = ((m.Position - focus) * Vector3.new(1, 0, 1)).Magnitude
		if d < reach then
			table.insert(near, m)
		end
	end
	if #near == 0 then
		return
	end
	local m = near[rng:NextInteger(1, #near)]
	local t = trees[m]
	if not t then
		return
	end
	local h = t.height
	local a = rng:NextNumber(0, math.pi * 2)
	local r = rng:NextNumber(0.1, 0.34) * h
	local start = m.Position + Vector3.new(math.cos(a) * r, rng:NextNumber(0.42, 0.72) * h, math.sin(a) * r)
	ground.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(start, Vector3.new(0, -h * 1.2, 0), ground)
	local floorY = if hit then hit.Position.Y + 0.06 else start.Y - h
	local maple = t.kind == "maple"
	local p = makePart()
	local s = if maple then rng:NextNumber(0.42, 0.6) else rng:NextNumber(0.26, 0.38)
	p.Size = Vector3.new(s, 0.035, s * (if maple then 0.9 else 0.72))
	local pal = if maple then MAPLE else SAKURA
	p.Color = pal[rng:NextInteger(1, #pal)]
	p.Transparency = 1
	table.insert(petals, {
		part = p,
		pos = start,
		age = 0,
		floor = floorY,
		fall = if maple then rng:NextNumber(1.9, 2.6) else rng:NextNumber(1.3, 1.9),
		sway = rng:NextNumber(0.6, 1.3),
		freq = rng:NextNumber(1.1, 1.9),
		phase = rng:NextNumber(0, math.pi * 2),
		spin = Vector3.new(rng:NextNumber(1.2, 2.6), rng:NextNumber(-1, 1), rng:NextNumber(0.8, 2.2)),
		landed = nil,
		yaw = rng:NextNumber(0, math.pi * 2),
	})
end

local function release(i: number)
	local v = petals[i]
	v.part.Transparency = 1
	v.part.CFrame = CFrame.new(0, -500, 0)
	table.insert(pool, v.part)
	petals[i] = petals[#petals]
	petals[#petals] = nil
end

local function clearAll()
	for i = #petals, 1, -1 do
		release(i)
	end
end

local since = 0
local clock = 0
local parts, cframes = {}, {}
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.05)
	clock += dt
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not island or not island.Parent or not cam or not root or ((root.Position - CENTRE) * Vector3.new(1, 0, 1)).Magnitude > RANGE then
		if #petals > 0 then
			clearAll()
		end
		return
	end
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "MoonveilPetals"
		folder.Parent = workspace
	end
	if dirty then
		dirty = false
		table.clear(treeList)
		for m in trees do
			if m.Parent then
				table.insert(treeList, m)
			end
		end
	end
	-- the breeze: a slow wander of direction and strength, shared by every petal so they drift together
	local heading = 0.6 + math.sin(clock * 0.05) * 0.9 + math.sin(clock * 0.13) * 0.3
	local gust = 1.1 + 0.6 * math.sin(clock * 0.31) * math.sin(clock * 0.07)
	local wind = Vector3.new(math.cos(heading), 0, math.sin(heading)) * gust
	since -= dt
	local cap = budget()
	while since <= 0 do
		since += 0.9 / cap * 6
		if #petals < cap then
			spawnPetal(cam.Focus.Position)
		end
	end
	table.clear(parts)
	table.clear(cframes)
	for i = #petals, 1, -1 do
		local v = petals[i]
		v.age += dt
		local tr
		if v.landed then
			local rest = v.age - v.landed
			if rest > REST + 1.2 then
				release(i)
				continue
			end
			tr = math.clamp((rest - REST) / 1.2, 0, 1) * 0.85 + 0.15
			v.part.Transparency = tr
			continue -- lying still: no move needed
		end
		if v.age > LIFE then
			release(i)
			continue
		end
		local a = v.age
		local side = Vector3.new(-wind.Z, 0, wind.X)
		-- falls, drifts with the breeze, sways side to side (slower as it nears the end of its swing)
		v.pos += (wind * 1.6 + Vector3.new(0, -v.fall, 0)) * dt
		local swing = math.sin(a * v.freq + v.phase)
		local p = v.pos + side * swing * v.sway + Vector3.new(0, math.abs(swing) * 0.25, 0)
		local cf
		if p.Y <= v.floor then
			v.landed = v.age
			cf = CFrame.new(p.X, v.floor, p.Z) * CFrame.Angles(0, v.yaw + a, 0)
		else
			local s = v.spin
			cf = CFrame.new(p) * CFrame.Angles(s.X * a + swing * 0.6, v.yaw + s.Y * a, s.Z * a)
		end
		-- fade in over the first second, and out before a long fall times out
		tr = math.max(math.clamp(1 - a * 1.4, 0.12, 1), math.clamp((a - (LIFE - 1.5)) / 1.5, 0, 1))
		v.part.Transparency = tr
		table.insert(parts, v.part)
		table.insert(cframes, cf)
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
