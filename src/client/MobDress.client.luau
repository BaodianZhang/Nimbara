-- MobDress (client): puts Blender-made bodies on monster rigs whose server model holds only bones.
-- A monster with attribute Dress = "<Kind>" (Models.hollowmask) gets, for each bone group that has a Pivot,
-- the mesh <Kind><Bone> (vertex colours) and, if it exists, <Kind><Bone>Glow (drawn in Neon), welded to that
-- pivot, so MobFx's poses carry them. Each piece is exported in its bone's frame with the joint at the origin
-- (tools/blender/mob_*.py), so it sits at pivot * offset, scaled with the monster.
-- Meshes are baked once (static content) and cloned for every monster after that: a wave of six costs one bake
-- per piece, not six, and the client's EditableMesh budget is never held.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

for _, m in CollectionService:GetTagged("Monster") do
	dress(m)
end
CollectionService:GetInstanceAddedSignal("Monster"):Connect(dress)
