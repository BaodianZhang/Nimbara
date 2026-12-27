-- MobDress (client): puts Blender-made bodies on monster rigs whose server model holds only bones.
-- A monster with attribute Dress = "<Kind>" (Models.hollowmask) gets, for each bone group that has a Pivot,
-- the mesh <Kind><Bone> (vertex colours) and, if it exists, <Kind><Bone>Glow (drawn in Neon), welded to that
-- pivot, so MobFx's poses carry them. Each piece is exported in its bone's frame with the joint at the origin
-- (tools/blender/mob_*.py), so it sits at pivot * offset, scaled with the monster.
-- Meshes are baked once (static content) and cloned for every monster after that: a wave of six costs one bake
-- per piece, not six, and the client's EditableMesh budget is never held.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Nimbara = ReplicatedStorage:WaitForChild("Nimbara")
local BM = require(Nimbara:WaitForChild("BlenderMesh"))
local Meshes = Nimbara:WaitForChild("Meshes")

local GLOW = {
	Hollowmask = Color3.fromRGB(150, 232, 255),
	KoiWraith = Color3.fromRGB(160, 240, 255),
	Shardveil = Color3.fromRGB(200, 160, 255),
	LotusKnight = Color3.fromRGB(255, 180, 216),
	Nocturne = Color3.fromRGB(226, 218, 255),
	Duskmoth = Color3.fromRGB(255, 190, 110),
}

-- name -> { part, offset } or false (no such mesh)
local templates: { [string]: any } = {}
local fails: { [string]: number } = {}
local function template(name: string, glow: Color3?)
	local t = templates[name]
	if t ~= nil then
		return t
	end
	local mod = Meshes:FindFirstChild(name)
	if not mod then
		templates[name] = false
		return false
	end
	local ok, part, live = pcall(function()
		local data = require(mod :: ModuleScript)
		return BM.build(data, CFrame.new(), nil, { static = true, material = if glow then Enum.Material.Neon else nil, shadow = glow == nil })
	end)
	if not ok or not part then
		-- usually the client's EditableMesh budget, full for a moment while a room is being built: try again later
		-- rather than leaving this kind undressed for the whole session
		fails[name] = (fails[name] or 0) + 1
		if fails[name] == 6 then
			warn("MobDress: still could not build", name, part)
		end
		templates[name] = if fails[name] >= 12 then false else nil
		return false
	end
	if glow then
		part.Color = glow
	end
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	t = { part = part, offset = live.offset }
	templates[name] = t
	return t
end

local dressed = setmetatable({}, { __mode = "k" })

local function dress(m: Instance)
	if not m:IsA("Model") or dressed[m] then
		return
	end
	local kind = m:GetAttribute("Dress")
	if typeof(kind) ~= "string" then
		return
	end
	dressed[m] = true
	task.spawn(function()
		-- streaming can deliver the bones a moment after the model
		local root = m.PrimaryPart or m:WaitForChild("Root", 10)
		if not root or not m.Parent then
			dressed[m] = nil
			return
		end
		local scale = m:GetScale()
		local pieces, failed = 0, false
		for _, g in m:GetChildren() do
			local pivot = g:IsA("Model") and g:GetAttribute("Bone") and g:FindFirstChild("Pivot") :: BasePart?
			if not pivot then
				continue
			end
			for _, variant in { { g.Name, nil }, { g.Name .. "Glow", GLOW[kind] or Color3.new(1, 1, 1) } } do
				local t = template(kind .. variant[1], variant[2])
				if not t and templates[kind .. variant[1]] == nil then
					failed = true -- a build failure, not a missing mesh
				end
				if t and m.Parent then
					local c = t.part:Clone()
					c.Name = "Dress" .. variant[1]
					c.Size = t.part.Size * scale
					c.CFrame = pivot.CFrame * CFrame.new(t.offset * scale)
					local w = Instance.new("WeldConstraint")
					w.Part0 = pivot
					w.Part1 = c
					w.Parent = c
					c.Parent = g
					pieces += 1
				end
			end
		end
		m:SetAttribute("Dressed", pieces)
		if failed and m.Parent then
			-- part of the dress could not be built yet: take it off and try the whole model again shortly
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") and d.Name:sub(1, 5) == "Dress" then
					d:Destroy()
				end
			end
			dressed[m] = nil
			task.delay(3, dress, m)
		end
	end)
end

-- Moonveil cast (ServerStorage.MoonveilCast, welded MeshParts on Bone* parts): the remade Blender bodies
-- (tools/blender/mob_mantis.py ...) ride the same bone parts. The piece for the Root is <Kind>Body, for BoneHead
-- <Kind>Head, and so on; a big piece may continue in <Kind><Bone>2 .. 5; <Kind><Bone>Glow is drawn in Neon. Once
-- every piece is on, the old MeshParts are made transparent on this client only (Transparency, not the modifier: the
-- blink fade drives LocalTransparencyModifier on every part and would bring them back), so poses, hitbox and server
-- stay as they are.
local CAST = {
	CamelliaMantis = { kind = "Mantis", glow = Color3.fromRGB(255, 226, 190) },
	Petalwolf = { kind = "Wolf" },
	Rootwarden = { kind = "Warden", glow = Color3.fromRGB(170, 240, 255) },
	Shardbat = { kind = "Bat", glow = Color3.fromRGB(226, 190, 255) },
	Tidepin = { kind = "Tidepin", glow = Color3.fromRGB(160, 238, 255) },
	-- the Midnight Drake awake: Moonveil's world boss (server/DrakeBoss.luau)
	MoonDrake = { kind = "DrakeB", glow = Color3.fromRGB(196, 226, 255) },
	-- the friendly residents (never tagged Monster: MoonveilWildlife parents them to the island)
	-- the residents breathe too, and their turns (stepped 8x a second by the server) are smoothed on each screen
	BlushFox = { kind = "Fox", breathe = true, rate = 3.0, amount = 0.025 },
	Gardenback = { kind = "Garden", breathe = true, rate = 5.0, amount = 0.015 },
	-- asleep on the spring mesa: never turns (Sleeps), breathes slowly on each screen
	MidnightDrake = { kind = "Drake", glow = Color3.fromRGB(196, 226, 255), breathe = true },
}

local castStart = os.clock()
local function castDress(m: Model, spec)
	dressed[m] = true
	task.spawn(function()
		-- let the island's trees and plants (ForgeDress) take the EditableMesh budget first at start-up
		local wait = 6 - (os.clock() - castStart)
		if wait > 0 then
			task.wait(wait)
		end
		local root = m:FindFirstChild("Root") :: BasePart?
		if not root or not m.Parent then
			dressed[m] = nil -- streamed out: watchCast dresses it again when it streams back in
			return
		end
		local scale = m:GetScale()
		local made, failed = {}, false
		local breath = {}
		for _, bone in m:GetChildren() do
			if not bone:IsA("BasePart") then
				continue
			end
			local bn = if bone.Name == "Root" then "Body" elseif bone.Name:sub(1, 4) == "Bone" then bone.Name:sub(5) else nil
			if not bn then
				continue
			end
			local variants = { { bn, nil }, { bn .. "2", nil }, { bn .. "3", nil }, { bn .. "4", nil }, { bn .. "5", nil }, { bn .. "Glow", spec.glow } }
			for _, variant in variants do
				if variant[1] ~= bn and m:FindFirstChild("Bone" .. variant[1]) then
					continue -- that name is another bone's own piece (the drake's Tail2), not a continuation of this one
				end
				local name = spec.kind .. variant[1]
				local t = template(name, variant[2])
				if not t and templates[name] == nil then
					failed = true
				end
				if t and m.Parent then
					local c = t.part:Clone()
					c.Name = "Dress" .. variant[1]
					c.Size = t.part.Size * scale
					c.CFrame = bone.CFrame * CFrame.new(t.offset * scale)
					if spec.breathe then
						-- driven every frame below instead of welded: a slow rise and swell of the chest
						c.Anchored = true
						table.insert(breath, { c, bone, t.offset * scale, c.Size })
					else
						local w = Instance.new("WeldConstraint")
						w.Part0 = bone
						w.Part1 = c
						w.Parent = c
					end
					c.Parent = m
					table.insert(made, c)
				end
				task.wait() -- one bake per frame: spreads the budget and the hitch
			end
		end
		if failed or #made == 0 then
			for _, c in made do
				c:Destroy()
			end
			dressed[m] = nil
			if m.Parent and #made == 0 and not failed then
				return -- no bones streamed in yet
			end
			if m.Parent then
				task.delay(3, function()
					if m.Parent and not dressed[m] then
						castDress(m, spec)
					end
				end)
			end
			return
		end
		for _, d in m:GetDescendants() do
			if d:IsA("MeshPart") and d.Name:sub(1, 5) ~= "Dress" then
				d.Transparency = 1
			end
		end
		m:SetAttribute("Dressed", #made)
		if #breath > 0 then
			local cam = workspace.CurrentCamera
			local rate, amount = spec.rate or 4.2, spec.amount or 0.018
			local smooth = {} -- each bone's on-screen frame, eased toward the server's stepped one
			local last = os.clock()
			while m.Parent and m:GetAttribute("Dressed") and breath[1][1].Parent do
				local now = os.clock()
				local dt = math.min(0.1, now - last)
				last = now
				local root = breath[1][2]
				if cam and (cam.CFrame.Position - root.Position).Magnitude < 120 then
					local k = math.sin(now * (2 * math.pi / rate))
					local swell = 1 + amount * k
					local side = 1 + amount * 0.45 * k
					local ease = 1 - math.exp(-dt * 9)
					for _, b in breath do
						local c, bone, off, size = b[1], b[2], b[3], b[4]
						local f = smooth[bone]
						if not f or f[2] ~= now then
							local prev = f and f[1]
							if not prev or (prev.Position - bone.Position).Magnitude > 8 then
								prev = bone.CFrame -- first frame, or a teleport: snap
							else
								prev = prev:Lerp(bone.CFrame, ease)
							end
							f = { prev, now }
							smooth[bone] = f
						end
						f = f[1]
						c.Size = Vector3.new(size.X * side, size.Y * swell, size.Z * side)
						c.CFrame = f * CFrame.new(off * Vector3.new(1, swell, 1))
					end
					RunService.RenderStepped:Wait()
				else
					task.wait(0.5)
				end
			end
		end
	end)
end

-- Streaming delivers a cast model's parts after its tag (and takes them away again far off), so the dress is put
-- on half a second after the last bone arrives, and taken off and put on again whenever bones come or go.
local function watchCast(m: Model, spec)
	local pending = false
	local function undress()
		for _, d in m:GetChildren() do
			if d.Name:sub(1, 5) == "Dress" then
				d:Destroy()
			end
		end
		dressed[m] = nil
		m:SetAttribute("Dressed", nil)
	end
	local function try()
		if pending then
			return
		end
		pending = true
		task.delay(0.5, function()
			pending = false
			if m.Parent and not dressed[m] and m:FindFirstChild("Root") then
				castDress(m, spec)
			end
		end)
	end
	m.ChildAdded:Connect(function(c)
		if c:IsA("BasePart") and (c.Name == "Root" or c.Name:sub(1, 4) == "Bone") then
			if dressed[m] then
				undress()
			end
			try()
		elseif c:IsA("MeshPart") and c.Name:sub(1, 5) ~= "Dress" and m:GetAttribute("Dressed") then
			c.Transparency = 1
		end
	end)
	m.ChildRemoved:Connect(function(c)
		if c:IsA("BasePart") and (c.Name == "Root" or c.Name:sub(1, 4) == "Bone") and dressed[m] then
			undress()
			try()
		end
	end)
	try()
end

local watched = setmetatable({}, { __mode = "k" })

local function onMonster(m: Instance)
	local spec = m:IsA("Model") and CAST[m.Name]
	if spec then
		if not watched[m] then
			watched[m] = true
			watchCast(m :: Model, spec)
		end
		return
	end
	dress(m)
end

for _, m in CollectionService:GetTagged("Monster") do
	onMonster(m)
end
CollectionService:GetInstanceAddedSignal("Monster"):Connect(onMonster)

-- residents visiting a player's home island (IslandVisitors) wear the same new bodies
for _, m in CollectionService:GetTagged("IslandVisitor") do
	onMonster(m)
end
CollectionService:GetInstanceAddedSignal("IslandVisitor"):Connect(onMonster)

-- the residents sit on the island itself
task.spawn(function()
	local island = workspace:WaitForChild("MoonveilNew", 60)
	if not island then
		return
	end
	local function onChild(c: Instance)
		if c:IsA("Model") and CAST[c.Name] then
			onMonster(c)
		end
	end
	for _, c in island:GetChildren() do
		onChild(c)
	end
	island.ChildAdded:Connect(onChild)
end)
