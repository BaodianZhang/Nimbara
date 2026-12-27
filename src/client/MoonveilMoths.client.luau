-- MoonveilMoths (client): moon-moths over the rebuilt island's flowers. A few pale, softly glowing moths
-- (lilac, moon-blue, blush, cream) flutter round the flower patches near you: each loops a lazy, wandering path
-- round its patch with a little bob, flaps its oval wings, now and then glides with them held open, and
-- sometimes alights on a flower to rest with slow wing beats before lifting off again. When you walk away
-- they find new patches nearer you. Render-only and local; numbers follow graphics quality.

local Players = game:GetService("Players")
local Quality = require(script.Parent:WaitForChild("Quality"))
local RunService = game:GetService("RunService")

local CENTRE = Vector3.new(1480, 186, 1000)
local RANGE = 700
local NEAR = 55 -- patches within this many studs of the camera's focus get moths
local FAR = 75 -- a moth whose patch falls this far behind moves on

local player = Players.LocalPlayer
local rng = Random.new()

local WINGS = {
	Color3.fromRGB(214, 196, 255), -- lilac
	Color3.fromRGB(184, 222, 255), -- moon blue
	Color3.fromRGB(255, 204, 226), -- blush
	Color3.fromRGB(255, 240, 214), -- cream
}

local island: Instance? = nil
local patches = {} -- marker -> true (flower, carpet and lily markers)
local patchList = {}
local dirty = true

local function addPatch(p: Instance)
	if not p:IsA("BasePart") or p.Name ~= "Marker" or patches[p] then
		return
	end
	local mesh = p:GetAttribute("Mesh")
	if typeof(mesh) == "string" and (string.find(mesh, "Wildflower", 1, true) or string.find(mesh, "Carpet", 1, true) or string.find(mesh, "SpiderLily", 1, true)) then
		patches[p] = true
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
		addPatch(p)
		if i % 4000 == 0 then
			task.wait()
		end
	end
	isl.DescendantAdded:Connect(addPatch)
	isl.DescendantRemoving:Connect(function(p)
		if patches[p] then
			patches[p] = nil
			dirty = true
		end
	end)
end)

local function budget(): number
	local ok, level = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	if not ok or level == 0 then
		return 12
	end
	return math.floor(3 + level * 0.95) -- 4 .. 12
end

local folder: Folder? = nil
local moths = {}

local function wing(parent: Model, color: Color3): BasePart
	local w = Instance.new("Part")
	w.Name = "Wing"
	w.Material = Enum.Material.Neon -- with the bloom, a faint moonlit glow
	w.Color = color
	w.Transparency = 0.18
	w.Anchored = true
	w.CanCollide, w.CanQuery, w.CanTouch = false, false, false
	w.CastShadow = false
	w.Size = Vector3.new(0.5, 0.02, 0.4)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = w
	w.Parent = parent
	return w
end

local function newMoth(): any
	local model = Instance.new("Model")
	model.Name = "MoonMoth"
	local color = WINGS[rng:NextInteger(1, #WINGS)]
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Material = Enum.Material.SmoothPlastic
	body.Color = Color3.fromRGB(92, 80, 120)
	body.Anchored = true
	body.CanCollide, body.CanQuery, body.CanTouch = false, false, false
	body.CastShadow = false
	body.Size = Vector3.new(0.09, 0.09, 0.34)
	local bm = Instance.new("SpecialMesh")
	bm.MeshType = Enum.MeshType.Sphere
	bm.Parent = body
	body.Parent = model
	local size = rng:NextNumber(0.85, 1.25)
	local l, r = wing(model, color), wing(model, color)
	l.Size *= size
	r.Size *= size
	model.Parent = folder
	return {
		model = model,
		body = body,
		left = l,
		right = r,
		span = 0.5 * size,
		patch = nil,
		centre = Vector3.zero,
		pos = nil,
		t = rng:NextNumber(0, 100),
		speed = rng:NextNumber(0.35, 0.6),
		radius = rng:NextNumber(2.5, 5),
		flap = rng:NextNumber(9, 12),
		phase = 0,
		rest = 0, -- > 0 while sitting on a flower
		nextRest = rng:NextNumber(6, 16),
		glide = 0,
		heading = Vector3.zAxis,
	}
end

local function choosePatch(m, focus: Vector3)
	local near = {}
	local reach = if Quality.extras() then NEAR else 0 -- Graphics: Low lets the moths rest
	for _, p in patchList do
		if ((p.Position - focus) * Vector3.new(1, 0, 1)).Magnitude < reach then
			table.insert(near, p)
		end
	end
	if #near == 0 then
		m.patch = nil
		return
	end
	m.patch = near[rng:NextInteger(1, #near)]
	m.centre = m.patch.Position
end

local parts, cframes = {}, {}
local clock = 0
local groundRay = RaycastParams.new()
groundRay.FilterType = Enum.RaycastFilterType.Include
groundRay.IgnoreWater = false
local function groundAt(p: Vector3): number?
	groundRay.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(p + Vector3.new(0, 8, 0), Vector3.new(0, -30, 0), groundRay)
	return hit and hit.Position.Y
end
RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.05)
	clock += dt
	local cam = workspace.CurrentCamera
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local on = island and island.Parent and cam and root and ((root.Position - CENTRE) * Vector3.new(1, 0, 1)).Magnitude < RANGE
	if not on then
		for _, m in moths do
			m.model:Destroy()
		end
		table.clear(moths)
		return
	end
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "MoonveilMoths"
		folder.Parent = workspace
	end
	if dirty then
		dirty = false
		table.clear(patchList)
		for p in patches do
			if p.Parent then
				table.insert(patchList, p)
			end
		end
	end
	local focus = cam.Focus.Position
	local cap = budget()
	while #moths < cap do
		table.insert(moths, newMoth())
	end
	while #moths > cap do
		table.remove(moths).model:Destroy()
	end
	table.clear(parts)
	table.clear(cframes)
	for _, m in moths do
		if not m.patch or not m.patch.Parent or ((m.centre - focus) * Vector3.new(1, 0, 1)).Magnitude > FAR then
			choosePatch(m, focus)
			if not m.patch then
				m.model.Parent = nil
				continue
			end
			m.model.Parent = folder
			m.pos = nil
			m.rest = 0
		end
		m.t += dt
		local cf
		local beat
		if m.rest > 0 then
			-- sitting on a flower: wings held up, slow lazy beats
			m.rest -= dt
			beat = 0.75 + 0.35 * math.sin(m.t * 2.2)
			cf = CFrame.lookAt(m.pos, m.pos + m.heading)
		else
			-- a wandering loop round the patch: two circles of different speed, plus a bob
			local t = m.t * m.speed
			local c = m.centre
			local goal = c
				+ Vector3.new(
					math.cos(t) * m.radius + math.sin(t * 1.7) * 1.2,
					1.6 + math.sin(t * 2.3) * 0.7 + math.sin(m.t * 5.1) * 0.12,
					math.sin(t * 0.9) * m.radius + math.cos(t * 1.3) * 1.2
				)
			local pos = m.pos or (goal + Vector3.new(0, 6, 0))
			local nextPos = pos + (goal - pos) * (1 - math.exp(-dt * 2.4))
			-- the loop is flat but the ground is not: check the grass under it a few times a second
			m.probe = (m.probe or 0) - dt
			if m.probe <= 0 then
				m.probe = 0.25
				m.floor = groundAt(nextPos)
			end
			if m.floor and nextPos.Y < m.floor + 0.7 then
				nextPos = Vector3.new(nextPos.X, m.floor + 0.7, nextPos.Z)
			end
			local v = nextPos - pos
			if v.Magnitude > 1e-3 then
				m.heading = m.heading:Lerp(v.Unit, 1 - math.exp(-dt * 5)).Unit
			end
			m.pos = nextPos
			-- now and then: hold the wings open and glide for a moment
			m.glide -= dt
			if m.glide < -rng:NextNumber(2, 5) then
				m.glide = rng:NextNumber(0.4, 0.9)
			end
			if m.glide > 0 then
				beat = 0.15
			else
				m.phase += dt * m.flap * math.pi * 2
				beat = (math.sin(m.phase) + 1) * 0.5
			end
			-- and now and then alight on the patch
			m.nextRest -= dt
			if m.nextRest <= 0 then
				m.nextRest = rng:NextNumber(8, 18)
				m.rest = rng:NextNumber(2.5, 5)
				local spot = m.centre + Vector3.new(rng:NextNumber(-0.6, 0.6), 0, rng:NextNumber(-0.6, 0.6))
				m.pos = Vector3.new(spot.X, (groundAt(spot) or spot.Y) + 0.9, spot.Z)
				local flat = m.heading * Vector3.new(1, 0, 1)
				m.heading = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
			end
			local tilt = math.clamp(v.Y / math.max(dt, 1e-3) * 0.06, -0.4, 0.4)
			cf = CFrame.lookAt(m.pos, m.pos + m.heading) * CFrame.Angles(tilt, 0, 0)
		end
		-- wings hinge at the body's sides: beat 0 = flat out, 1 = raised high
		local lift = -0.25 + beat * 1.35
		local half = m.span * 0.5
		local lw = cf * CFrame.new(-0.04, 0, 0) * CFrame.Angles(0, 0, -lift) * CFrame.new(-half, 0, 0)
		local rw = cf * CFrame.new(0.04, 0, 0) * CFrame.Angles(0, 0, lift) * CFrame.new(half, 0, 0)
		table.insert(parts, m.body)
		table.insert(cframes, cf)
		table.insert(parts, m.left)
		table.insert(cframes, lw)
		table.insert(parts, m.right)
		table.insert(cframes, rw)
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
