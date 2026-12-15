-- Rig-Moonveil-Creatures: run in Studio (Edit mode) to give the five Moonveil monsters moving joints.
--
-- Needs, in ServerStorage.NimbaraDev:
--   <Kind>_Rig            the uploaded split model (tools/moonveil/split_creatures.py, ids in UPLOADED.md)
--   MoonveilRigData       ModuleScript with the source of tools/moonveil/MoonveilRigData.luau
-- and the installed creature in ServerStorage.MoonveilCast.<Kind>.
--
-- For each kind it lines the split pieces up exactly where the installed creature's pieces are (same
-- size, place and facing, found by fitting the colour groups of both), copies each colour's exact look
-- from the installed creature, adds an invisible bone per body part with a Motor6D in Root named after
-- the part (LegFL, Head, Tail, ArmL, Scythe..., Wing..., Tail1..3), and welds each piece to its bone.
-- The installed creature is kept in ServerStorage.NimbaraDev.MoonveilCastStatic, never deleted; the
-- rigged one takes its place in MoonveilCast. Safe to re-run: it rebuilds from the static copy.
local ServerStorage = game:GetService("ServerStorage")
local dev = ServerStorage:WaitForChild("NimbaraDev")
local DATA = require(dev:WaitForChild("MoonveilRigData"))
local cast = ServerStorage:WaitForChild("MoonveilCast")
local static = dev:FindFirstChild("MoonveilCastStatic")
if not static then
	static = Instance.new("Folder")
	static.Name = "MoonveilCastStatic"
	static.Parent = dev
end

local function v3(t)
	return Vector3.new(t[1], t[2], t[3])
end

-- Best fit of target = centreB + s * RotY(a) * (glb - centreA), trying every half degree.
local function fit(pairs_)
	local ca, cb = Vector3.zero, Vector3.zero
	for _, p in pairs_ do
		ca += p[1]
		cb += p[2]
	end
	ca /= #pairs_
	cb /= #pairs_
	local best = { err = math.huge }
	for step = 0, 719 do
		local a = math.rad(step / 2)
		local r = CFrame.Angles(0, a, 0)
		local num, den = 0, 0
		for _, p in pairs_ do
			local q = r:VectorToWorldSpace(p[1] - ca)
			num += q:Dot(p[2] - cb)
			den += q:Dot(q)
		end
		local s = if den > 0 then num / den else 1
		local err = 0
		for _, p in pairs_ do
			err += ((r:VectorToWorldSpace(p[1] - ca) * s) - (p[2] - cb)).Magnitude ^ 2
		end
		if err < best.err then
			best = { err = err, rot = r, s = s, ca = ca, cb = cb }
		end
	end
	best.rms = math.sqrt(best.err / #pairs_)
	best.to = function(g: Vector3): Vector3
		return best.cb + best.rot:VectorToWorldSpace(g - best.ca) * best.s
	end
	best.from = function(w: Vector3): Vector3
		return best.ca + best.rot:VectorToObjectSpace(w - best.cb) / best.s
	end
	return best
end

local report = {}
for kind, rig in DATA do
	local split = dev:FindFirstChild(kind .. "_Rig")
	local old = static:FindFirstChild(kind) or cast:FindFirstChild(kind)
	if not split or not old then
		table.insert(report, kind .. ": missing " .. (if split then "installed creature" else kind .. "_Rig"))
		continue
	end
	if old.Parent == cast then
		old.Parent = static -- keep the installed one, untouched
	end
	local oldRoot = old.PrimaryPart
	local rootCF = oldRoot.CFrame

	-- the installed creature's pieces, by colour (MV01_01_DarkRose0 -> DarkRose)
	local look, gPairs = {}, {}
	for _, p in old:GetChildren() do
		if p:IsA("MeshPart") then
			local mat = p.Name:match("^MV%d+_%d+_(.-)%d*$")
			if mat and rig.materials[mat] then
				look[mat] = p
				table.insert(gPairs, { v3(rig.materials[mat]), rootCF:PointToObjectSpace(p.Position) })
			end
		end
	end
	local G = fit(gPairs) -- GLB -> the installed creature's root space

	-- the uploaded pieces, by node
	local pieces, uPairs = {}, {}
	for _, node in split:GetChildren() do
		local mp = node:FindFirstChildWhichIsA("MeshPart", true)
		local c = rig.nodes[node.Name]
		if mp and c then
			table.insert(pieces, { node = node.Name, part = mp })
			table.insert(uPairs, { v3(c), mp.Position })
		end
	end
	local U = fit(uPairs) -- GLB -> where the upload put them

	-- the new creature
	local m = Instance.new("Model")
	m.Name = kind
	for k, v in old:GetAttributes() do
		m:SetAttribute(k, v)
	end
	local root = oldRoot:Clone()
	for _, d in root:GetChildren() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	root.Parent = m
	m.PrimaryPart = root

	-- bones: one per body part, at its joint, facing the way the creature faces
	local bones = { Body = root }
	for name, j in rig.joints do
		local b = Instance.new("Part")
		b.Name = "Bone" .. name
		b.Size = Vector3.new(0.2, 0.2, 0.2)
		b.Transparency = 1
		b.CanCollide, b.CanQuery, b.CanTouch, b.Massless, b.Anchored, b.CastShadow = false, false, false, true, false, false
		b.CFrame = rootCF * CFrame.new(G.to(v3(j.pivot)))
		b.Parent = m
		bones[name] = b
	end
	for name, j in rig.joints do
		local motor = Instance.new("Motor6D")
		motor.Name = name
		motor.Part0 = bones[j.parent] or root
		motor.Part1 = bones[name]
		motor.C0 = motor.Part0.CFrame:ToObjectSpace(bones[name].CFrame)
		motor.C1 = CFrame.identity
		motor.Parent = root
	end

	-- the pieces: same size, place and facing as the installed creature, its exact look, welded on
	local count = 0
	for _, pc in pieces do
		local bodyPart, mat = pc.node:match("^(.-)__(.+)$")
		local src = look[mat]
		local p = pc.part:Clone()
		p.Name = bodyPart .. "_" .. mat
		local g = U.from(pc.part.Position)
		local rot = G.rot * U.rot:Inverse() * pc.part.CFrame.Rotation
		p.Size = pc.part.Size * (G.s / U.s)
		p.CFrame = rootCF * CFrame.new(G.to(g)) * rot
		if src then
			p.Color, p.Material, p.MaterialVariant = src.Color, src.Material, src.MaterialVariant
			p.TextureID, p.Transparency, p.Reflectance = src.TextureID, src.Transparency, src.Reflectance
			p.CastShadow = src.CastShadow
			pcall(function() p.DoubleSided = src.DoubleSided end)
			for k, v in src:GetAttributes() do
				p:SetAttribute(k, v)
			end
		end
		p.CanCollide, p.CanQuery, p.CanTouch, p.Massless, p.Anchored = false, false, false, true, false
		p:SetAttribute("BodyPart", bodyPart)
		p.Parent = m
		local w = Instance.new("WeldConstraint")
		w.Part0 = bones[bodyPart] or root
		w.Part1 = p
		w.Parent = p
		count += 1
	end
	local prev = cast:FindFirstChild(kind)
	if prev then
		prev:Destroy() -- an earlier rigged build; the installed original stays in MoonveilCastStatic
	end
	m.Parent = cast
	table.insert(report, ("%s: %d pieces, %d joints; fit to installed %.3f studs (scale %.3f), to upload %.3f"):format(kind, count, #(function()
		local t = {}
		for k in rig.joints do
			table.insert(t, k)
		end
		return t
	end)(), G.rms, G.s, U.rms))
end
table.sort(report)
return table.concat(report, "\n")
