-- PropSwap (Edit-time, model rework 2026-12-25: "some of them are still circles, fix it"): replaces the Pockets'
-- ball-and-block props with the Blender-made ones (tools/blender/moon_props.py -> src/shared/Meshes/Prop*.luau).
--
-- Every replaced model or part is moved (never deleted) to ServerStorage.MoonveilRetired.PropSwap with its old
-- parent's path in OldParent, so restore() puts the island back exactly. In its place goes a Model of the same name
-- (MoonveilGlow and others find lanterns by name) holding
--   Marker  Forge = "blender", Mesh = Prop<Kind><n>, Scale, Near (ForgeDress draws the mesh near the camera)
--   Box1..  the data module's collision boxes, scaled: solid props (lanterns, gates, rocks, hedges) stop players
--   Glow    an invisible part carrying the old model's lights, at the same spot (lanterns stay lit)
--
--   require(ServerStorage.NimbaraDev.PropSwap).run()      -- all swaps; returns a count per kind
--   require(ServerStorage.NimbaraDev.PropSwap).restore()
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local S = {}

local MESHES = ReplicatedStorage.Nimbara.Meshes
local info = {}
local function meshInfo(name)
	if info[name] == nil then
		local mod = MESHES:FindFirstChild(name)
		info[name] = if mod then require(mod:Clone()) else false
	end
	return info[name] or nil
end

local retired
local function store()
	local r = ServerStorage:FindFirstChild("MoonveilRetired") or Instance.new("Folder")
	r.Name = "MoonveilRetired"
	r.Parent = ServerStorage
	local o = r:FindFirstChild("PropSwap")
	if not o then
		o = Instance.new("Folder")
		o.Name = "PropSwap"
		o.Parent = r
	end
	retired = o
	return o
end

local function retire(inst: Instance)
	inst:SetAttribute("OldParent", inst.Parent:GetFullName())
	inst.Parent = retired
end

local island
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = false

-- the ground under a point: terrain (or water) found within `up` above and `down` below; nil if none
local function ground(p: Vector3, up: number?, down: number?): Vector3?
	up, down = up or 3, down or 6
	local hit = workspace:Raycast(p + Vector3.new(0, up, 0), Vector3.new(0, -(up + down), 0), rayParams)
	return hit and hit.Position
end

local function hash(v: Vector3)
	return math.abs(math.floor(v.X * 7.13 + v.Z * 3.71 + v.Y * 1.3))
end

-- one Blender prop: a Model holding the marker and the scaled collision boxes
local function place(parent: Instance, name: string, mesh: string, cf: CFrame, scale: number, o: any?)
	o = o or {}
	-- a big model is split into modules <mesh>_<Part> (o.parts = "Deck,Rail,..."); the first carries its boxes
	local data = meshInfo(if o.parts then mesh .. "_" .. string.match(o.parts, "[^,]+") else mesh)
	if not data then
		warn("PropSwap: no mesh " .. mesh)
		return nil
	end
	local m = o.into
	if not m then
		m = Instance.new("Model")
		m.Name = name
		m:SetAttribute("PropSwap", true)
	end
	local marker = Instance.new("Part")
	marker.Name = if o.into then "Marker" .. mesh else "Marker"
	marker.Size = Vector3.one
	marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
	marker.Transparency = 1
	marker.CastShadow = false
	marker.CFrame = cf
	marker:SetAttribute("PropSwapMade", true)
	marker:SetAttribute("Forge", "blender")
	marker:SetAttribute("Mesh", mesh)
	marker:SetAttribute("Scale", scale)
	marker:SetAttribute("Near", o.near or 320)
	if o.sway then
		marker:SetAttribute("SwayAmp", math.rad(o.sway))
	end
	if o.noShadow then
		marker:SetAttribute("NoShadow", true)
	end
	if o.parts then
		marker:SetAttribute("Parts", o.parts)
	end
	marker.Parent = m
	if o.solid ~= false and data.boxes then
		local i = #m:GetChildren()
		for row in string.gmatch(data.boxes, "[^;]+") do
			local n = {}
			for x in string.gmatch(row, "[%-%d%.]+") do
				n[#n + 1] = tonumber(x)
			end
			i += 1
			local b = Instance.new("Part")
			b.Name = "Box" .. i
			b.Anchored, b.CanCollide, b.CanQuery, b.CanTouch = true, true, true, false
			b.Transparency = 1
			b.CastShadow = false
			b.Material = o.material or Enum.Material.Slate
			b:SetAttribute("PropSwapMade", true)
			b.Size = Vector3.new(n[4], n[5], n[6]) * scale
			b.CFrame = cf * CFrame.new(Vector3.new(n[1], n[2], n[3]) * scale)
			b.Parent = m
		end
	end
	if not o.into then
		m.PrimaryPart = marker
		m.Parent = parent
	end
	return m, data
end

local function yawOf(cf: CFrame)
	local lv = cf.LookVector
	return math.atan2(-lv.X, -lv.Z)
end

local function bottom(m: Instance): (CFrame, Vector3)
	if m:IsA("Model") then
		local cf, size = m:GetBoundingBox()
		return cf, size
	end
	return m.CFrame, m.Size
end

-- lights and sparkles of an old model move to an invisible part in the new one, where they were
local function carryLights(old: Instance, new: Model)
	for _, d in old:GetDescendants() do
		if d:IsA("Light") or d:IsA("ParticleEmitter") then
			local host = d.Parent
			local pos = if host:IsA("BasePart") then host.Position elseif host:IsA("Attachment") then host.WorldPosition else nil
			if pos then
				local g = Instance.new("Part")
				g.Name = "Glow"
				g:SetAttribute("PropSwapMade", true)
				g.Size = Vector3.one * 0.4
				g.Anchored, g.CanCollide, g.CanQuery, g.CanTouch = true, false, false, false
				g.Transparency = 1
				g.CastShadow = false
				g.CFrame = CFrame.new(pos)
				d:Clone().Parent = g
				g.Parent = new
			end
		end
	end
end

-- moss balls of an old model become moss cushions in the new one (feet of gates and lanterns stay soft)
local MOSS = { "PropMoss1", "PropMoss2", "PropMoss3" }

-- solid, visible things a soft prop must not cover (a stepping stone's top, a dock plank, a post)
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
local function blockers(cf: CFrame, size: Vector3, ignore: Instance?)
	local hits = {}
	for _, p in workspace:GetPartBoundsInBox(cf, size, overlap) do
		if p.Transparency < 0.9 and not (ignore and p:IsDescendantOf(ignore)) and not p:GetAttribute("Forge")
			and not p:FindFirstAncestor("Plants") and p.Name ~= "Blade" and p.Name ~= "Fern" and p.Name ~= "Leaf" then
			table.insert(hits, p)
		end
	end
	return hits
end

-- shrink and step a soft prop away from what it covers, at most 6 times; returns the settled frame and scale
local function settle(cf: CFrame, s: number, size: Vector3, ignore: Instance?)
	for _ = 1, 6 do
		local box = size * s * Vector3.new(0.8, 1, 0.8)
		local hits = blockers(cf * CFrame.new(0, box.Y / 2 + 0.05, 0), box, ignore)
		if #hits == 0 then
			return cf, s
		end
		local away = Vector3.zero
		for _, p in hits do
			local d = (cf.Position - p.Position) * Vector3.new(1, 0, 1)
			away += if d.Magnitude > 1e-3 then d.Unit else Vector3.xAxis
		end
		away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
		s *= 0.8
		cf = cf + away * size.X * s * 0.25
	end
	return cf, s, true
end
local function mossFrom(old: Instance, new: Model)
	local made = 0
	for _, d in old:GetDescendants() do
		if d:IsA("Part") and d.Name == "Moss" and d.Shape == Enum.PartType.Ball then
			local g = ground(d.Position, 2, 4) or (d.Position - Vector3.new(0, d.Size.Y * 0.4, 0))
			local mesh = MOSS[hash(d.Position) % 3 + 1]
			local data = meshInfo(mesh)
			local s = math.clamp(math.max(d.Size.X, d.Size.Z) * 1.25 / data.size.X, 0.3, 1.4)
			local cf = CFrame.new(g - Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, hash(d.Position) % 628 / 100, 0)
			cf, s = settle(cf, s, data.size, old)
			place(nil, "Moss", mesh, cf, s, { into = new, solid = false, noShadow = true, near = 220 })
			made += 1
		end
	end
	return made
end

local function nearestColour(c: Color3, set)
	local best, bd = nil, math.huge
	for name, ref in set do
		local d = (c.R - ref.R) ^ 2 + (c.G - ref.G) ^ 2 + (c.B - ref.B) ^ 2
		if d < bd then
			best, bd = name, d
		end
	end
	return best
end

local FLOWER = {
	Pink = Color3.fromRGB(246, 150, 190), Lilac = Color3.fromRGB(190, 150, 236), Gold = Color3.fromRGB(250, 206, 96),
	Blue = Color3.fromRGB(120, 160, 240), White = Color3.fromRGB(246, 244, 250),
}

local function firstBall(m: Instance, names)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and names[d.Name] then
			return d
		end
	end
end

-- swap a whole model for one prop: footprint-fitted, standing where the old one stood
local function swapModel(m: Model, mesh: string, fit: string, o: any?)
	o = o or {}
	local data = meshInfo(mesh)
	if not data then
		return nil
	end
	local cf, size = m:GetBoundingBox()
	local footY = cf.Y - size.Y / 2
	local g = ground(Vector3.new(cf.X, footY + 1, cf.Z), 2, 3)
	local foot = Vector3.new(cf.X, if g and o.useGround ~= false then math.min(footY + 0.2, g.Y) else footY, cf.Z)
	local s
	if fit == "height" then
		s = size.Y / data.size.Y
	else
		s = math.max(size.X, size.Z) / math.max(data.size.X, data.size.Z)
	end
	s = math.clamp(s * (o.mul or 1), o.min or 0.3, o.max or 2.5)
	local yaw = o.yaw or yawOf(m:GetPivot())
	local new = place(m.Parent, m.Name, mesh, CFrame.new(foot - Vector3.new(0, o.sink or 0.05, 0)) * CFrame.Angles(0, yaw, 0), s, o)
	if not new then
		return nil
	end
	carryLights(m, new)
	mossFrom(m, new)
	retire(m)
	return new
end

local function each(name: string, root: Instance?)
	local list = {}
	for _, d in (root or island):GetDescendants() do
		if d:IsA("Model") and d.Name == name and not d:GetAttribute("PropSwap") then
			table.insert(list, d)
		end
	end
	return list
end

local counts = {}
local function count(k, n)
	counts[k] = (counts[k] or 0) + (n or 1)
end

-- ---------------------------------------------------------------------------------------------------- flowers
local function flowers()
	for _, m in each("Carpet") do
		local bud = firstBall(m, { Bud = true }) or firstBall(m, { Mound = true })
		local col = nearestColour(bud and bud.Color or FLOWER.Pink, FLOWER)
		if swapModel(m, "PropCarpet" .. col .. "1", "width", { solid = false, noShadow = true, mul = 1.1, near = 240, sway = 0.8 }) then
			count("Carpet")
		end
	end
	for _, name in { "Wildflowers", "Flowers" } do
		for _, m in each(name) do
			local head = firstBall(m, { Head = true })
			local col = nearestColour(head and head.Color or FLOWER.Gold, FLOWER)
			if swapModel(m, "PropWildflower" .. col .. "1", "height", { solid = false, noShadow = true, mul = 1.15, min = 0.5, max = 1.8, near = 220, sway = 2.5, yaw = hash(m:GetPivot().Position) % 628 / 100 }) then
				count(name)
			end
		end
	end
	for _, m in each("Lilies") do
		if swapModel(m, "PropSpiderLily" .. (hash(m:GetPivot().Position) % 2 + 1), "height", { solid = false, noShadow = true, mul = 1.2, min = 0.5, max = 1.6, near = 220, sway = 2.5 }) then
			count("Lilies")
		end
	end
	for _, m in each("Reeds") do
		if swapModel(m, "PropReeds" .. (hash(m:GetPivot().Position) % 2 + 1), "height", { solid = false, noShadow = true, mul = 1.05, near = 260, sway = 2.0, useGround = false }) then
			count("Reeds")
		end
	end
end

-- ---------------------------------------------------------------------------------------------------- structures
local function structures()
	for i, m in each("StoneLantern") do
		if swapModel(m, "PropToro" .. (i % 2 + 1), "height", { near = 520, min = 0.6, max = 1.6 }) then
			count("StoneLantern")
		end
	end
	for _, m in each("Torii") do
		local pillars = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "Pillar" then
				table.insert(pillars, d)
			end
		end
		if #pillars == 2 then
			local a, b = pillars[1].Position, pillars[2].Position
			local axis = (b - a) * Vector3.new(1, 0, 1)
			local mid = (a + b) / 2
			local cf, size = m:GetBoundingBox()
			local footY = cf.Y - size.Y / 2
			local s = axis.Magnitude / 12.8
			local frame = CFrame.fromMatrix(Vector3.new(mid.X, footY - 0.1, mid.Z), axis.Unit, Vector3.yAxis)
			local new = place(m.Parent, "Torii", "PropTorii1", frame, s, { near = 900, material = Enum.Material.Wood })
			if new then
				carryLights(m, new)
				mossFrom(m, new)
				retire(m)
				count("Torii")
			end
		end
	end
	-- the fox shrine: the hokora and its two stone foxes
	for _, m in each("Hokora") do
		local cf, size = m:GetBoundingBox()
		local doors = m:FindFirstChild("Doors", true)
		local front = doors and ((doors.Position - cf.Position) * Vector3.new(1, 0, 1)) or Vector3.zAxis
		front = if front.Magnitude > 1e-3 then front.Unit else Vector3.zAxis
		-- the model's door faces local +Z: build a frame whose +Z is `front`
		local frame = CFrame.fromMatrix(Vector3.new(cf.X, cf.Y - size.Y / 2 - 0.05, cf.Z), Vector3.yAxis:Cross(front), Vector3.yAxis)
		local foxes = {}
		for _, f in m:GetDescendants() do
			if f:IsA("Model") and f.Name == "FoxStatue" then
				table.insert(foxes, f)
			end
		end
		local base = m:FindFirstChild("Base", true)
		local s = base and math.max(base.Size.X, base.Size.Z) / 3.6 or 1
		local new = place(m.Parent, "Hokora", "PropHokora1", frame, math.clamp(s, 0.8, 1.6), { near = 520 })
		if new then
			for _, f in foxes do
				local fcf, fs = f:GetBoundingBox()
				local head, snout = f:FindFirstChild("Head", true), f:FindFirstChild("Snout", true)
				local look = (head and snout) and ((snout.Position - head.Position) * Vector3.new(1, 0, 1)) or front
				look = if look.Magnitude > 1e-3 then look.Unit else front
				local fr = CFrame.fromMatrix(Vector3.new(fcf.X, fcf.Y - fs.Y / 2 - 0.05, fcf.Z), Vector3.yAxis:Cross(look), Vector3.yAxis)
				place(nil, "Fox", "PropFox1", fr, math.clamp(fs.Y / 3.5, 0.5, 1.4), { into = new, near = 400 })
				count("FoxStatue")
			end
			carryLights(m, new)
			mossFrom(m, new)
			retire(m)
			count("Hokora")
		end
	end
	-- the tea garden's azumaya: its loose roof, posts and plinth parts become one model; the table set stays
	local T = island.Pockets:FindFirstChild("TeaGarden")
	local plinth = T and T:FindFirstChild("Plinth")
	if plinth and plinth:IsA("BasePart") then
		local PARTS = { RidgeCap = 1, HipRidge = 1, PlinthTop = 1, Plinth = 1, Post = 1, PostFoot = 1, RoofCap = 1, RoofSkirt = 1, Fascia = 1,
			Beam = 1, Bracket = 1, EaveTip = 1, EaveBell = 1, FinialSpire = 1, Finial = 1 }
		local top = T:FindFirstChild("PlinthTop")
		local oldTop = top and (top.Position.Y + 0.15) or (plinth.Position.Y + 0.7)
		local footY = plinth.Position.Y - 0.7
		local yaw = yawOf(top and top.CFrame or plinth.CFrame)
		local s = 15 / 14.6
		local frame = CFrame.new(plinth.Position.X, footY - 0.05, plinth.Position.Z) * CFrame.Angles(0, yaw, 0)
		local new = place(T, "Pavilion", "PropPavilion1", frame, s, { near = 900 })
		if new then
			local newTop = footY - 0.05 + 1.85 * s
			local lift = newTop - oldTop
			T:SetAttribute("PropSwapLift", lift)
			for _, p in T:GetChildren() do
				if p:IsA("BasePart") and PARTS[p.Name] then
					retire(p)
				end
			end
			-- the tea table, cushions and teaware sit on the new plinth's top
			for _, p in T:GetChildren() do
				if p:IsA("BasePart") and (p.Name == "TableTop" or p.Name == "TableLeg" or p.Name == "Teapot" or p.Name == "Cup" or p.Name == "Cushion") then
					p.CFrame += Vector3.new(0, lift, 0)
				end
			end
			count("Pavilion")
		end
	end
end

-- ---------------------------------------------------------------------------------------------------- hedges, vines, rocks
local function hedges()
	for _, row in each("TeaRow") do
		local n = 0
		local new = Instance.new("Model")
		new.Name = "TeaRow"
		new:SetAttribute("PropSwap", true)
		for _, h in row:GetDescendants() do
			if h:IsA("BasePart") and h.Name == "Hedge" then
				local L = h.Size.X
				local axis = h.CFrame.RightVector * Vector3.new(1, 0, 1)
				if axis.Magnitude < 1e-3 then
					continue
				end
				axis = axis.Unit
				local s = math.clamp(math.min(h.Size.Y, h.Size.Z) / 2.6, 0.6, 1.6)
				local seg = 6.4 * s
				local k = math.max(1, math.ceil(L / seg))
				for i = 1, k do
					local c = h.Position + axis * ((i - 0.5) / k - 0.5) * L
					local g = ground(c, 3, 6) or (c - Vector3.new(0, h.Size.Y / 2, 0))
					local fr = CFrame.fromMatrix(g - Vector3.new(0, 0.2, 0), axis, Vector3.yAxis)
					place(nil, "Hedge", "PropTeaHedge" .. (hash(c) % 2 + 1), fr, s, { into = new, near = 420, material = Enum.Material.Grass })
					n += 1
				end
			end
		end
		if n > 0 then
			new.Parent = row.Parent
			retire(row)
			count("TeaRow")
			count("TeaHedge", n)
		else
			new:Destroy()
		end
	end
end

local function vines()
	for _, m in each("Vine") do
		local strands = {}
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") and d.Name == "Strand" then
				table.insert(strands, d)
			end
		end
		table.sort(strands, function(a, b)
			return a.Size.X > b.Size.X
		end)
		local new = Instance.new("Model")
		new.Name = "Vine"
		new:SetAttribute("PropSwap", true)
		for i = 1, math.min(2, #strands) do
			local st = strands[i]
			local e1 = st.Position + st.CFrame.RightVector * st.Size.X / 2
			local e2 = st.Position - st.CFrame.RightVector * st.Size.X / 2
			local topP = if e1.Y > e2.Y then e1 else e2
			local mesh = "PropVine" .. (hash(topP) % 3 + 1)
			local data = meshInfo(mesh)
			local s = math.clamp(st.Size.X * 1.1 / data.size.Y, 0.35, 1.3)
			place(nil, "Strand", mesh, CFrame.new(topP + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, hash(topP) % 628 / 100, 0), s,
				{ into = new, solid = false, noShadow = true, near = 360, sway = 2.5 })
		end
		if #strands > 0 then
			new.Parent = m.Parent
			retire(m)
			count("Vine")
		else
			new:Destroy()
		end
	end
end

local function nooks()
	for _, m in each("RockNook") do
		local new = Instance.new("Model")
		new.Name = "RockNook"
		new:SetAttribute("PropSwap", true)
		local keep = {}
		for _, d in m:GetChildren() do
			if d:IsA("Part") and d.Name == "Rock" then
				local mesh = "PropRock" .. (hash(d.Position) % 3 + 1)
				local data = meshInfo(mesh)
				local s = math.clamp(math.max(d.Size.X, d.Size.Z) * 1.15 / data.size.X, 0.25, 1.6)
				local g = ground(d.Position, 1, d.Size.Y) or (d.Position - Vector3.new(0, d.Size.Y * 0.35, 0))
				place(nil, "Rock", mesh, CFrame.new(g - Vector3.new(0, 0.25 * s, 0)) * CFrame.Angles(0, hash(d.Position) % 628 / 100, 0), s, { into = new, near = 360 })
			elseif d:IsA("Part") and d.Name == "MushCap" then
				local g = ground(d.Position, 0.5, 4) or (d.Position - Vector3.new(0, 1, 0))
				local h = d.Position.Y - g.Y
				place(nil, "Mushroom", "PropMushroom" .. (hash(d.Position) % 2 + 1), CFrame.new(g) * CFrame.Angles(0, hash(d.Position) % 628 / 100, 0), math.clamp(h / 1.3, 0.4, 1.4),
					{ into = new, solid = false, noShadow = true, near = 220 })
			elseif d.Name ~= "Moss" and d.Name ~= "MushStem" then
				table.insert(keep, d)
			end
		end
		mossFrom(m, new)
		for _, d in keep do
			d:Clone().Parent = new -- the ferns stay (a copy: the original goes with the old model, for restore)
		end
		new.Parent = m.Parent
		retire(m)
		count("RockNook")
	end
end

-- ---------------------------------------------------------------------------------------------------- lanterns, lotus, loose moss
local function festival()
	for _, m in each("LanternString") do
		local made = 0
		for _, d in m:GetDescendants() do
			if d:IsA("Part") and d.Name == "Lantern" and d.Shape == Enum.PartType.Ball then
				local data = meshInfo("PropChochin1")
				local s = math.clamp(math.max(d.Size.X, d.Size.Y) * 1.2 / data.size.Y, 0.4, 1.6)
				local foot = d.Position - Vector3.new(0, data.size.Y * s / 2, 0)
				place(nil, "Lantern", "PropChochin1", CFrame.new(foot) * CFrame.Angles(0, hash(d.Position) % 628 / 100, 0), s, { into = m, solid = false, near = 420, sway = 3 })
				for _, l in d:GetChildren() do
					if l:IsA("Light") then
						local g = Instance.new("Part")
						g.Name = "Glow"
				g:SetAttribute("PropSwapMade", true)
						g.Size = Vector3.one * 0.4
						g.Anchored, g.CanCollide, g.CanQuery, g.CanTouch = true, false, false, false
						g.Transparency = 1
						g.CFrame = d.CFrame
						l:Clone().Parent = g
						g.Parent = m
					end
				end
				retire(d)
				made += 1
			elseif d:IsA("BasePart") and d.Name == "Rim" then
				retire(d)
			end
		end
		mossFrom(m, m)
		for _, d in m:GetDescendants() do
			if d:IsA("Part") and d.Name == "Moss" and d.Shape == Enum.PartType.Ball then
				retire(d)
			end
		end
		count("Chochin", made)
	end
end

local function lotus()
	local l = island:FindFirstChild("Lotus")
	if not l or l:GetAttribute("PropSwap") then
		return
	end
	local hearts = {}
	for _, d in l:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Heart" then
			table.insert(hearts, d.Position)
		end
	end
	local new = Instance.new("Model")
	new.Name = "Lotus"
	new:SetAttribute("PropSwap", true)
	for _, d in l:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Pad" then
			local r = math.max(d.Size.Y, d.Size.Z) / 2
			local top = d.Position + Vector3.new(0, d.Size.X / 2, 0)
			local flower = false
			for _, h in hearts do
				if ((h - d.Position) * Vector3.new(1, 0, 1)).Magnitude < r then
					flower = true
				end
			end
			local yaw = CFrame.Angles(0, hash(top) % 628 / 100, 0)
			local probe = blockers(CFrame.new(top + Vector3.new(0, 0.6, 0)), Vector3.new(r * 2, 1.2, r * 2), l)
			if #probe > 0 then
				continue -- under the koi dock or a boat: no pad there
			end
			if flower then
				place(nil, "Bloom", "PropLotus1", CFrame.new(top) * yaw, math.clamp(r * 2 / 3.8, 0.4, 1.6), { into = new, solid = false, near = 420, noShadow = true })
				count("Lotus")
			else
				place(nil, "Pad", "PropLilyPad" .. (hash(top) % 2 + 1), CFrame.new(top) * yaw, math.clamp(r * 2 / 3.6, 0.4, 1.6), { into = new, solid = false, near = 420, noShadow = true })
				count("LilyPad")
			end
		end
	end
	new.Parent = l.Parent
	retire(l)
end

-- the wonders' lanterns keep their bodies, lights and lattice; their ball roofs and cushion are remade
local function wonderLanterns()
	local W = island:FindFirstChild("Wonders")
	local L = W and W:FindFirstChild("Lanterns")
	if not L then
		return
	end
	local ROOF = { Roof = 1, RoofUpper = 1, Curl = 1, Finial = 1, RoofRim = 1, Neck = 1, NeckRing = 1 }
	for _, m in L:GetChildren() do
		if not m:IsA("Model") or m:FindFirstChild("MarkerPropKasa1") then
			continue
		end
		local rim, lintel, cushion = m:FindFirstChild("RoofRim"), m:FindFirstChild("Lintel"), m:FindFirstChild("Cushion")
		if not (rim and lintel) then
			continue
		end
		local s = math.clamp(rim.Size.X * 1.15 / 3.1, 0.5, 2)
		local fr = CFrame.new(lintel.Position + Vector3.new(0, lintel.Size.Y / 2 - 0.02, 0)) * CFrame.Angles(0, yawOf(lintel.CFrame), 0)
		place(nil, "Kasa", "PropKasa1", fr, s, { into = m, solid = false, near = 520 })
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and ROOF[p.Name] then
				retire(p)
			end
		end
		if cushion and cushion:IsA("Part") and cushion.Shape == Enum.PartType.Ball then
			-- the stone 'cushion' under the firebox: a hexagon-ish disc, not a ball
			local disc = Instance.new("Part")
			disc.Name = "Platform"
			disc.Shape = Enum.PartType.Cylinder
			disc.Size = Vector3.new(0.55, cushion.Size.X * 0.95, cushion.Size.X * 0.95)
			disc.CFrame = CFrame.new(cushion.Position) * CFrame.Angles(0, 0, math.pi / 2)
			disc.Color, disc.Material = cushion.Color, cushion.Material
			disc.Anchored = true
			disc:SetAttribute("PropSwapMade", true)
			disc.Parent = m
			retire(cushion)
		end
		count("WonderLantern")
	end
end

local function looseMoss()
	-- moss balls left anywhere on the island (stepping stones, bamboo, path lanterns) become cushions in place
	local n = 0
	for _, d in island:GetDescendants() do
		if d:IsA("Part") and d.Name == "Moss" and d.Shape == Enum.PartType.Ball and d.Transparency < 0.9 then
			local holder = d.Parent
			local m = Instance.new("Model")
			m.Name = "Moss"
			m:SetAttribute("PropSwap", true)
			local g = ground(d.Position, 2, 4) or (d.Position - Vector3.new(0, d.Size.Y * 0.4, 0))
			local mesh = MOSS[hash(d.Position) % 3 + 1]
			local data = meshInfo(mesh)
			local s = math.clamp(math.max(d.Size.X, d.Size.Z) * 1.25 / data.size.X, 0.3, 1.4)
			local cf = CFrame.new(g - Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, hash(d.Position) % 628 / 100, 0)
			d.Parent = nil -- (not counted as a blocker of its own replacement)
			cf, s = settle(cf, s, data.size)
			d.Parent = holder
			place(nil, "Moss", mesh, cf, s, { into = m, solid = false, noShadow = true, near = 220 })
			m.Parent = holder
			retire(d)
			n += 1
		end
	end
	count("Moss", n)
end

-- single round paper lanterns (the tea house's, the skiff's bow lantern, the koi dock's) become ribbed chochin
local function looseLanterns()
	local n = 0
	for _, d in island:GetDescendants() do
		if d:IsA("Part") and d.Shape == Enum.PartType.Ball and (d.Name == "PaperLantern" or d.Name == "BowLantern" or d.Name == "LanternShade") then
			local holder = d.Parent
			local m = Instance.new("Model")
			m.Name = d.Name
			m:SetAttribute("PropSwap", true)
			local data = meshInfo("PropChochin1")
			-- fitted to the old ball's height, so it still hangs clear of its arm or cord
			local s = math.clamp(d.Size.Y * 1.1 / data.size.Y, 0.3, 1.6)
			place(nil, "Lantern", "PropChochin1", CFrame.new(d.Position - Vector3.new(0, data.size.Y * s / 2, 0)), s, { into = m, solid = false, near = 420, sway = 2 })
			for _, l in d:GetDescendants() do
				if l:IsA("Light") then
					local g = Instance.new("Part")
					g.Name = "Glow"
					g:SetAttribute("PropSwapMade", true)
					g.Size = Vector3.one * 0.4
					g.Anchored, g.CanCollide, g.CanQuery, g.CanTouch = true, false, false, false
					g.Transparency = 1
					g.CFrame = d.CFrame
					l:Clone().Parent = g
					g.Parent = m
				end
			end
			m.Parent = holder
			-- the old ball's rims and tassel balls go with it (the chochin has its own caps)
			for _, r in holder:GetChildren() do
				if r:IsA("BasePart") and (r.Name == "LanternRim" or (r.Name == "Tassel" and r:IsA("Part") and r.Shape == Enum.PartType.Ball))
					and (r.Position - d.Position).Magnitude < d.Size.Y * 1.6 then
					retire(r)
				end
			end
			retire(d)
			n += 1
		end
	end
	count("LooseLantern", n)
end

function S.run()
	island = workspace.MoonveilNew
	overlap.FilterDescendantsInstances = { island }
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	store()
	counts = {}
	local steps = { flowers, structures, hedges, vines, nooks, festival, lotus, wonderLanterns, looseMoss, looseLanterns }
	for _, f in steps do
		f()
		task.wait()
	end
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return "swapped: " .. table.concat(out, ", ") .. "; retired items " .. #retired:GetChildren()
end

-- ---------------------------------------------------------------------------------------------------- pass 2
-- Walkable or leaned-on structures keep their old parts as invisible colliders (so the ground under a player's
-- feet is exactly what it was) and get the Blender art on top: stepping stones, the arrival dais and monoliths,
-- the signpost, the skiff, the bamboo fences and the bamboo canes.
local function hide(p: BasePart)
	if p:GetAttribute("PropSwapHidden") == nil then
		p:SetAttribute("PropSwapHidden", p.Transparency)
	end
	p.Transparency = 1
end

local function bamboo()
	for _, m in each("Bamboo") do
		if m:GetAttribute("PropSwap2") then
			continue
		end
		for _, st in m:GetChildren() do
			if st:IsA("BasePart") and st.Name == "Stalk" then
				local e1 = st.Position + st.CFrame.RightVector * st.Size.X / 2
				local e2 = st.Position - st.CFrame.RightVector * st.Size.X / 2
				local foot = if e1.Y < e2.Y then e1 else e2
				local g = ground(foot, 2, 3)
				foot = Vector3.new(foot.X, if g then g.Y - 0.2 else foot.Y, foot.Z)
				place(nil, "Cane", "PropBamboo" .. (hash(foot) % 3 + 1), CFrame.new(foot) * CFrame.Angles(0, hash(foot) % 628 / 100, 0), math.clamp(st.Size.X * 1.05 / 18, 0.5, 1.3),
					{ into = m, solid = false, near = 520, sway = 1.6 })
				hide(st) -- stays as the cane's collider
				count("BambooCane")
			end
		end
		for _, d in m:GetChildren() do
			if d:IsA("BasePart") and (d.Name == "Node" or d.Name == "Leaf") then
				retire(d)
			end
		end
		m:SetAttribute("PropSwap2", true)
	end
end

local function steppingStones()
	for _, d in island:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Stone" and d.Parent and (d.Parent.Name == "SteppingStone" or d.Parent.Name == "SteppingStones")
			and d:GetAttribute("PropSwapHidden") == nil then
			local holder = d.Parent
			local dome = nil
			for _, x in holder:GetChildren() do
				if x:IsA("BasePart") and (x.Name == "Dome" or x.Name == "Moss") and (x.Position - d.Position).Magnitude < math.max(d.Size.Y, d.Size.Z) * 0.6 then
					dome = x
				end
			end
			-- top of the old stone (its dome or moss cap if it had one): the new stone's top goes exactly there
			local top = d.Position.Y + d.Size.X / 2
			if dome then
				top = math.max(top, dome.Position.Y + dome.Size.X / 2)
			end
			local w = math.max(d.Size.Y, d.Size.Z)
			local mesh = "PropStepStone" .. (hash(d.Position) % 3 + 1)
			local data = meshInfo(mesh)
			local s = math.clamp(w * 1.02 / data.size.X, 0.5, 2)
			local hiY = data.lo.Y + data.size.Y
			local cf = CFrame.new(d.Position.X, top - hiY * s, d.Position.Z) * CFrame.Angles(0, hash(d.Position) % 628 / 100, 0)
			place(nil, "Stone", mesh, cf, s, { into = holder, solid = false, near = 300 })
			hide(d)
			if dome then
				retire(dome)
			end
			count("SteppingStone")
		end
	end
end

local function arrival()
	local A = island:FindFirstChild("ArrivalCircle")
	if not A or A:GetAttribute("PropSwap2") then
		return
	end
	local pad = A:FindFirstChild("Pad")
	if pad then
		local top = pad.Position.Y + pad.Size.X / 2
		place(nil, "Dais", "PropDais1", CFrame.new(pad.Position.X, top - 1.6, pad.Position.Z), pad.Size.Y / 20, { into = A, solid = false, near = 900 })
		hide(pad)
		local rim = A:FindFirstChild("PadRim")
		if rim then
			hide(rim)
		end
	end
	local glyphs = {}
	for _, g in A:GetChildren() do
		if g:IsA("BasePart") and g.Name == "Glyph" then
			table.insert(glyphs, g)
		end
	end
	for i, mono in A:GetChildren() do
		if mono:IsA("BasePart") and mono.Name == "Monolith" then
			local base = mono.Position - mono.CFrame.UpVector * mono.Size.Y / 2
			local face = -mono.CFrame.LookVector
			for _, g in glyphs do
				local off = (g.Position - mono.Position)
				if off.Magnitude < mono.Size.Y / 2 then
					face = (off * Vector3.new(1, 0, 1)).Unit
				end
			end
			-- the model's carved face is its local +Z: look the other way
			local cf = CFrame.lookAt(base, base - face)
			place(nil, "Monolith", "PropMonolith" .. (i % 3 + 1), cf, mono.Size.Y / 9.6, { into = A, solid = false, near = 900 })
			hide(mono)
			for _, x in A:GetChildren() do
				if x:IsA("BasePart") and (x.Name == "MonolithTop" or x.Name == "Moss") and (x.Position - mono.Position).Magnitude < mono.Size.Y * 0.7 then
					hide(x)
				end
			end
			count("Monolith")
		end
	end
	local post = A:FindFirstChild("WayPost")
	if post then
		local base = post.Position - Vector3.new(0, post.Size.Y / 2, 0)
		local sign = A:FindFirstChild("WaySign")
		local along = sign and sign.CFrame.LookVector or Vector3.zAxis
		along = (along * Vector3.new(1, 0, 1)).Unit
		place(nil, "Signpost", "PropSignpost1", CFrame.fromMatrix(base, along, Vector3.yAxis), post.Size.Y / 6.4, { into = A, solid = false, near = 500 })
		hide(post)
		for _, x in A:GetChildren() do
			if x:IsA("BasePart") and x.Name == "WaySign" then
				hide(x)
			end
		end
	end
	A:SetAttribute("PropSwap2", true)
end

local function skiff()
	local sk = island:FindFirstChild("Skiff", true)
	if not sk or sk:GetAttribute("PropSwap2") then
		return
	end
	local hull = sk:FindFirstChild("Hull")
	if not hull then
		return
	end
	local cf, size = sk:GetBoundingBox()
	-- long axis of the hull block
	local axes = { { hull.Size.X, hull.CFrame.RightVector }, { hull.Size.Z, hull.CFrame.LookVector } }
	table.sort(axes, function(a, b)
		return a[1] > b[1]
	end)
	local long = (axes[1][2] * Vector3.new(1, 0, 1)).Unit
	local bottom = hull.Position.Y - hull.Size.Y / 2
	place(nil, "Boat", "PropSkiff1", CFrame.fromMatrix(Vector3.new(hull.Position.X, bottom - 0.05, hull.Position.Z), long, Vector3.yAxis), math.max(size.X, size.Z) / 8.6, { into = sk, solid = false, near = 500 })
	for _, p in sk:GetChildren() do
		if p:IsA("BasePart") and p.Transparency < 0.9 and (p.Name == "Hull" or p.Name == "Gunwale" or p.Name == "Bow" or p.Name == "Thwart" or p.Name == "Oar" or p.Name == "OarBlade") then
			hide(p)
		end
	end
	sk:SetAttribute("PropSwap2", true)
	count("Skiff")
end

local function fences()
	for _, f in each("BambooFence") do
		if f:GetAttribute("PropSwap2") then
			continue
		end
		local posts = {}
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") and p.Name == "Post" then
				table.insert(posts, p)
			end
		end
		if #posts < 2 then
			continue
		end
		-- order the posts along the fence line
		local a0 = posts[1].Position
		local far, fd = posts[1], 0
		for _, p in posts do
			local d = (p.Position - a0).Magnitude
			if d > fd then
				far, fd = p, d
			end
		end
		local dir = ((far.Position - a0) * Vector3.new(1, 0, 1)).Unit
		table.sort(posts, function(a, b)
			return a.Position:Dot(dir) < b.Position:Dot(dir)
		end)
		for i = 1, #posts - 1 do
			local p1, p2 = posts[i], posts[i + 1]
			local mid = (p1.Position + p2.Position) / 2
			local axis = ((p2.Position - p1.Position) * Vector3.new(1, 0, 1))
			local footY = math.min(p1.Position.Y, p2.Position.Y) - p1.Size.X / 2
			place(nil, "Bay", "PropFence1", CFrame.fromMatrix(Vector3.new(mid.X, footY, mid.Z), axis.Unit, Vector3.yAxis), axis.Magnitude / 3.5, { into = f, solid = false, near = 400 })
			count("FenceBay")
		end
		for _, p in f:GetChildren() do
			if p:IsA("BasePart") and p.Transparency < 0.9 and not p:GetAttribute("Forge") then
				hide(p)
			end
		end
		f:SetAttribute("PropSwap2", true)
	end
end

-- ferns: back into the rock nooks, and a few in the shade under every big tree and round the bamboo
local function ferns()
	local spots = {}
	for _, m in island:GetDescendants() do
		if m:IsA("Model") and m.Name == "RockNook" and m:GetAttribute("PropSwap") and not m:GetAttribute("Ferns") then
			local cf = m:GetBoundingBox()
			for k = 1, 3 do
				local a = hash(cf.Position) * 0.7 + k * 2.1
				table.insert(spots, { m, cf.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * (2.2 + k * 0.6), 0.9 })
			end
			m:SetAttribute("Ferns", true)
		end
	end
	local trees = island:FindFirstChild("Trees")
	if trees then
		for _, t in trees:GetChildren() do
			if t:IsA("Model") and not t:GetAttribute("Ferns") then
				local p = t:GetPivot().Position
				for k = 1, 3 do
					local a = hash(p) * 0.37 + k * 2.3
					table.insert(spots, { t, p + Vector3.new(math.cos(a), 0, math.sin(a)) * (6 + (k % 2) * 2.5), 1.1 })
				end
				t:SetAttribute("Ferns", true)
			end
		end
	end
	for _, m in each("Bamboo") do
		if not m:GetAttribute("Ferns") then
			local cf = m:GetBoundingBox()
			for k = 1, 4 do
				local a = k * 1.6 + hash(cf.Position) * 0.1
				table.insert(spots, { m, cf.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * 3.5, 1.0 })
			end
			m:SetAttribute("Ferns", true)
		end
	end
	local n = 0
	for _, sp in spots do
		local g = ground(sp[2], 6, 10)
		if not g then
			continue
		end
		local hit = workspace:Raycast(sp[2] + Vector3.new(0, 6, 0), Vector3.new(0, -16, 0), rayParams)
		if hit and hit.Material == Enum.Material.Water then
			continue
		end
		local mesh = "PropFern" .. (hash(g) % 3 + 1)
		local data = meshInfo(mesh)
		local cf, s, stuck = settle(CFrame.new(g - Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, hash(g) % 628 / 100, 0), sp[3], data.size)
		if stuck or s < 0.45 then
			continue
		end
		local holder = Instance.new("Model")
		holder.Name = "Fern"
		holder:SetAttribute("PropSwap", true)
		place(nil, "Fern", mesh, cf, s, { into = holder, solid = false, noShadow = true, near = 260, sway = 2 })
		holder.Parent = sp[1]
		n += 1
	end
	count("Fern", n)
end

function S.run2()
	island = workspace.MoonveilNew
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	store()
	counts = {}
	for _, f in { bamboo, steppingStones, arrival, skiff, fences, ferns } do
		f()
		task.wait()
	end
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return "pass 2: " .. table.concat(out, ", ")
end

-- ------------------------------------------------------------------------------------------------ pass 3
-- the box-built structures left after pass 2: the stream's drum bridge first. Each new mesh is modelled in the
-- old model's own frame (its bounding box), so the old parts stay put, hidden, as the colliders and light hosts.
local function bridges()
	for _, m in each("StreamBridge") do
		if m:GetAttribute("PropSwap3") then
			continue
		end
		local cf = m:GetBoundingBox()
		place(nil, "Bridge", "PropBridge1", cf, 1, { into = m, solid = false, near = 700, parts = "Deck,Rail,Newel,Stone" })
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and not p:GetAttribute("PropSwapMade") and p.Transparency < 1 then
				hide(p) -- planks and rail blocks keep walking and leaning right; newel glows keep their lights
			end
		end
		m:SetAttribute("PropSwap3", true)
		count("Bridge")
	end
end

-- the koi dock: the Blender dock replaces the planks, piles, railing, lantern post and bucket (all kept, hidden, as
-- colliders); the koi food, its scoop, the lantern cord and the chochin stay as they are (the food is a prompt)
local DOCK_HIDE = { Pile = 1, PileCap = 1, Rope = 1, Post = 1, PostCap = 1, Rail = 1, Stringer = 1, Plank = 1,
	LanternPost = 1, LanternArm = 1, Bucket = 1, Hoop = 1 }
local function docks()
	for _, m in each("KoiDock") do
		if m:GetAttribute("PropSwap3") then
			continue
		end
		local cf = m:GetBoundingBox()
		place(nil, "Dock", "PropDock1", cf, 1, { into = m, solid = false, near = 600, parts = "Deck,Frame" })
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and DOCK_HIDE[p.Name] then
				hide(p)
			end
		end
		m:SetAttribute("PropSwap3", true)
		count("Dock")
	end
end

-- festival lantern strings: Blender poles (the old cylinders stay, hidden, as colliders), each rope rebuilt as a
-- smooth 20-segment sag through the same two ends and low point, the wedge grass at the feet swapped for ferns
local function festival()
	local root = island.Pockets:FindFirstChild("FestivalLanterns")
	if not root then
		return
	end
	for _, s in root:GetChildren() do
		if s:GetAttribute("PropSwap3") then
			continue
		end
		local ropes, ends = {}, {}
		for _, d in s:GetDescendants() do
			if not d:IsA("BasePart") then
				continue
			end
			if d.Name == "Pole" then
				local up = d.CFrame.RightVector * d.Size.X / 2
				local a, b = d.Position - up, d.Position + up
				if a.Y > b.Y then
					a, b = b, a
				end
				place(s, "FestPole", "PropFestPole1", CFrame.new(a) * CFrame.Angles(0, hash(a) % 628 / 100, 0), (b.Y - a.Y) / 13.2,
					{ solid = false, near = 600 })
				hide(d)
				local g = ground(a, 2, 3)
				if g then
					local off = CFrame.Angles(0, hash(a) % 628 / 100, 0).LookVector
					place(s, "Fern", "PropFern" .. (hash(a) % 3 + 1), CFrame.new(g + off * 0.9) * CFrame.Angles(0, hash(g) % 628 / 100, 0), 0.55,
						{ solid = false, near = 300, sway = 2 })
				end
				count("FestPole")
			elseif d.Name == "PoleCap" then
				hide(d)
			elseif d.Name == "Blade" then
				retire(d)
				count("GrassBladeRetired")
			elseif d.Name == "Rope" then
				table.insert(ropes, d)
				local h = d.CFrame.RightVector * d.Size.X / 2
				table.insert(ends, d.Position - h)
				table.insert(ends, d.Position + h)
			end
		end
		if #ropes >= 2 then
			local A, B, far = ends[1], ends[2], 0
			for i = 1, #ends do
				for j = i + 1, #ends do
					local dd = (ends[i] - ends[j]).Magnitude
					if dd > far then
						far, A, B = dd, ends[i], ends[j]
					end
				end
			end
			local sag = 0
			local flatA, flatB = Vector3.new(A.X, 0, A.Z), Vector3.new(B.X, 0, B.Z)
			for _, e in ends do
				local t = math.clamp((Vector3.new(e.X, 0, e.Z) - flatA):Dot(flatB - flatA) / math.max((flatB - flatA).Magnitude ^ 2, 1e-3), 0, 1)
				local line = A.Y + (B.Y - A.Y) * t
				local tt = 4 * t * (1 - t)
				if tt > 0.2 then
					sag = math.max(sag, (line - e.Y) / tt)
				end
			end
			local proto = ropes[1]
			local folder = proto.Parent
			local function at(t)
				local p = A:Lerp(B, t)
				return p - Vector3.new(0, 4 * sag * t * (1 - t), 0)
			end
			local N = 20
			for k = 0, N - 1 do
				local p0, p1 = at(k / N), at((k + 1) / N)
				local seg = proto:Clone()
				seg:ClearAllChildren()
				seg.Name = "RopeSmooth"
				seg:SetAttribute("PropSwapMade", true)
				seg.Size = Vector3.new((p1 - p0).Magnitude + 0.04, proto.Size.Y, proto.Size.Z)
				seg.CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * CFrame.Angles(0, math.pi / 2, 0)
				seg.Parent = folder
			end
			for _, r in ropes do
				retire(r)
			end
			count("RopeSmoothed")
		end
		s:SetAttribute("PropSwap3", true)
	end
end

-- the six wonder lanterns (the light-them-in-order puzzle): the Blender toro stands over the old stone body,
-- which stays, hidden, as the collider; the Kasa roof made in pass 1 is retired (the toro has its own roof); the
-- Flame part (shown when lit; its light is the glow) moves into the toro's firebox and keeps its name and light
local function wonderLanterns3()
	local root = island:FindFirstChild("Wonders") and island.Wonders:FindFirstChild("Lanterns")
	if not root then
		return
	end
	for _, m in root:GetChildren() do
		if not m:IsA("Model") or m:GetAttribute("PropSwap3") then
			continue
		end
		-- the model lies on its side in its own frame (local X is up): its longest extent is its height
		local cf, bsize = m:GetBoundingBox()
		local height = math.max(bsize.X, bsize.Y, bsize.Z)
		local foot = cf.Position - Vector3.new(0, height / 2, 0)
		local g = ground(cf.Position, height, height)
		if g then
			foot = Vector3.new(foot.X, math.min(foot.Y, g.Y) - 0.05, foot.Z)
		end
		local scale = height / 5.93
		local yaw = CFrame.Angles(0, hash(foot) % 628 / 100, 0)
		place(nil, "Toro", "PropToro" .. (hash(foot) % 2 + 1), CFrame.new(foot) * yaw, scale, { into = m, solid = false, near = 520 })
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and not p:GetAttribute("PropSwapMade") and p.Name ~= "Flame" and p.Transparency < 1 then
				hide(p)
			elseif p:IsA("BasePart") and p.Name:sub(1, 6) == "Marker" and p:GetAttribute("Mesh") and string.find(p:GetAttribute("Mesh"), "Kasa") then
				retire(p)
			end
		end
		local flame = m:FindFirstChild("Flame", true)
		if flame then
			flame:SetAttribute("PropSwapOldCF", flame.CFrame)
			flame.CFrame = CFrame.new(foot + Vector3.new(0, 3.83 * scale, 0))
		end
		m:SetAttribute("PropSwap3", true)
		count("WonderLantern")
	end
end

-- the Moon Shrine: the Blender shrine (modelled in the old shrine's bounding-box frame) over the hidden old parts,
-- which stay as colliders and light hosts. The moon orb stays visible (the blessing prompt and bloom glow live on
-- it), and so do the flanking toro lanterns made in pass 1.
local function moonShrine()
	local m = island:FindFirstChild("MoonShrine")
	if not m or m:GetAttribute("PropSwap3") then
		return
	end
	local cf = m:GetBoundingBox()
	place(nil, "Shrine", "PropShrine1", cf, 1, { into = m, solid = false, near = 900, parts = "Base,Frame,Roof,Top" })
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Parent == m and p.Name ~= "MoonOrb" and not p:GetAttribute("PropSwapMade") and p.Transparency < 1 then
			hide(p)
		end
	end
	m:SetAttribute("PropSwap3", true)
	count("MoonShrine")
end

-- the pavilion's tea set: one Blender set in the table top's frame; the table top and legs stay, hidden, as
-- colliders; the teapot, cup, cushions and tassels retire. The wedge grass under the garden's bamboo becomes ferns.
local function teaSet()
	local T = island.Pockets:FindFirstChild("TeaGarden")
	local top = T and T:FindFirstChild("TableTop")
	if not top or T:GetAttribute("PropSwap3") then
		return
	end
	place(T, "TeaSet", "PropTeaSet1", top.CFrame, 1, { solid = false, near = 300 })
	for _, p in T:GetChildren() do
		if p:IsA("BasePart") and (p.Position - top.Position).Magnitude < 6 then
			if p.Name == "TableTop" or p.Name == "TableLeg" then
				hide(p)
			elseif p.Name == "Teapot" or p.Name == "Cup" or p.Name == "Cushion" or p.Name == "Tassel" then
				retire(p)
			end
		end
	end
	local n = 0
	for _, d in T:GetDescendants() do
		if d:IsA("WedgePart") and d.Name == "Blade" then
			n += 1
			if n % 4 == 1 then
				local g = ground(d.Position, 2, 4)
				if g then
					place(T, "Fern", "PropFern" .. (hash(g) % 3 + 1), CFrame.new(g) * CFrame.Angles(0, hash(g) % 628 / 100, 0), 0.6, { solid = false, near = 300, sway = 2 })
				end
			end
			retire(d)
		end
	end
	T:SetAttribute("PropSwap3", true)
	count("TeaSet")
	count("BladeToFern", math.ceil(n / 4))
end

-- the offerings along the shrine approach: a Blender stone stand with a tray of rice cakes over each old stone
-- (kept, hidden, as the collider); the old offering ball retires
local function offerings()
	local A = island:FindFirstChild("ShrineApproach", true)
	if not A or A:GetAttribute("PropSwap3") then
		return
	end
	local balls = {}
	for _, d in A:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Offering" then
			table.insert(balls, d)
		end
	end
	for _, st in A:GetDescendants() do
		if st:IsA("BasePart") and st.Name == "OfferingStone" and st.Transparency < 1 then
			local foot = (st.CFrame * CFrame.new(0, -st.Size.Y / 2, 0))
			place(st.Parent, "Offering", "PropOffering1", CFrame.new(foot.Position) * st.CFrame.Rotation, st.Size.X / 1.3, { solid = false, near = 300 })
			hide(st)
			for _, b in balls do
				if b.Parent and (b.Position - st.Position).Magnitude < 2 then
					retire(b)
				end
			end
			count("Offering")
		end
	end
	A:SetAttribute("PropSwap3", true)
end

local PASS3 = { bridges, docks, festival, wonderLanterns3, moonShrine, teaSet, offerings }

function S.run3()
	island = workspace.MoonveilNew
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	overlap.FilterDescendantsInstances = { island }
	store()
	counts = {}
	for _, f in PASS3 do
		f()
		task.wait()
	end
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return "pass 3: " .. table.concat(out, ", ")
end

-- the arrival's glow, redrawn as a magic circle: the moon ring was 24 straight neon bars (a polygon up close),
-- the runes plain dashes and the standing stones' glyphs flat rectangles. Now a smooth 120-segment ring with a
-- fine inner ring, the 8 runes as little four-point gold stars, and on each stone a glowing crescent moon with a
-- star by its horns. Old parts are retired; restore() brings them back and removes these (PropSwapMade).
local function glowPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p:SetAttribute("PropSwapMade", true)
	p:SetAttribute("OnMesh", true)
	p.Parent = parent
	return p
end

local function star4(parent: Instance, name: string, cf: CFrame, r: number, color: Color3, flat: boolean)
	-- two crossed tapering rays and a small diamond heart. flat: lies on a floor (rays in X/Z), else on a wall (X/Y)
	local thick = 0.06
	for k = 0, 1 do
		local rot = if flat then CFrame.Angles(0, k * math.pi / 2, 0) else CFrame.Angles(0, 0, k * math.pi / 2)
		local long = if flat then Vector3.new(r * 2, thick, r * 0.22) else Vector3.new(r * 2, r * 0.22, thick)
		local mid = if flat then Vector3.new(r * 1.1, thick, r * 0.42) else Vector3.new(r * 1.1, r * 0.42, thick)
		glowPart(parent, name, long, cf * rot, color)
		glowPart(parent, name, mid, cf * rot, color)
	end
	local d = if flat then Vector3.new(r * 0.5, thick, r * 0.5) else Vector3.new(r * 0.5, r * 0.5, thick)
	glowPart(parent, name, d, cf * (if flat then CFrame.Angles(0, math.pi / 4, 0) else CFrame.Angles(0, 0, math.pi / 4)), color)
end

-- a crescent moon on a stone face (cf: the old glyph's frame, +Z out of the stone): drawn along an arc opening
-- to one side, thick in the middle and fine at the horns, with a small star resting in its opening
local function crescent(A: Instance, cf: CFrame, moon: Color3)
	local Rc, n = 0.5, 28
	local a0, a1 = math.rad(50), math.rad(310)
	for i = 0, n - 1 do
		local t = (i + 0.5) / n
		local a = a0 + (a1 - a0) * t
		local w = 0.035 + 0.17 * math.sin(math.pi * t) ^ 0.8
		local rr = Rc - w / 2
		local len = Rc * (a1 - a0) / n * 1.15
		glowPart(A, "Crescent", Vector3.new(len, w, 0.05), cf * CFrame.new(math.cos(a) * rr, math.sin(a) * rr, 0) * CFrame.Angles(0, 0, a + math.pi / 2), moon)
	end
	star4(A, "CrescentStar", cf * CFrame.new(0.22, 0.12, 0), 0.15, moon, false)
end

-- redraw only the crescents (after changing their look): from the retired glyphs' frames
function S.arrivalCrescents()
	island = workspace.MoonveilNew
	store()
	local A = island.ArrivalCircle
	for _, p in A:GetChildren() do
		if p:IsA("BasePart") and (p.Name == "Crescent" or p.Name == "CrescentStar") and p:GetAttribute("PropSwapMade") then
			p:Destroy()
		end
	end
	local n, moon = 0, nil
	for _, g in retired:GetChildren() do
		if g:IsA("BasePart") and g.Name == "Glyph" and string.find(g:GetAttribute("OldParent") or "", "ArrivalCircle", 1, true) then
			crescent(A, g.CFrame, g.Color)
			n += 1
		end
	end
	return n .. " crescents redrawn"
end

function S.arrivalGlow()
	island = workspace.MoonveilNew
	store()
	local A = island:FindFirstChild("ArrivalCircle")
	if not A then
		return "no ArrivalCircle"
	end
	if A:GetAttribute("ArrivalGlow") then
		return "already redrawn"
	end
	local ring, runes, glyphs = {}, {}, {}
	for _, p in A:GetChildren() do
		if p:IsA("BasePart") then
			if p.Name == "MoonRing" then
				table.insert(ring, p)
			elseif p.Name == "Rune" then
				table.insert(runes, p)
			elseif p.Name == "Glyph" then
				table.insert(glyphs, p)
			end
		end
	end
	if #ring == 0 then
		return "no MoonRing parts"
	end
	local c = Vector3.zero
	for _, p in ring do
		c += p.Position
	end
	c /= #ring
	local R = ((ring[1].Position - c) * Vector3.new(1, 0, 1)).Magnitude
	local moon = ring[1].Color
	local gold = if runes[1] then runes[1].Color else Color3.fromRGB(214, 176, 92)
	local y = ring[1].Position.Y
	local function circle(radius: number, width: number, n: number, name: string, color: Color3)
		local len = radius * 2 * math.pi / n * 1.06
		for i = 0, n - 1 do
			local a = i * math.pi * 2 / n
			glowPart(A, name, Vector3.new(width, 0.06, len), CFrame.new(c.X, y, c.Z) * CFrame.Angles(0, a, 0) * CFrame.new(radius, 0, 0), color)
		end
	end
	circle(R, 0.3, 120, "MoonRingSmooth", moon)
	circle(R - 0.55, 0.07, 96, "MoonRingInner", moon)
	for _, r in runes do
		star4(A, "RuneStar", CFrame.new(r.Position), 0.42, gold, true)
	end
	for _, g in glyphs do
		crescent(A, g.CFrame, moon)
	end
	for _, p in ring do
		retire(p)
	end
	for _, p in runes do
		retire(p)
	end
	for _, p in glyphs do
		retire(p)
	end
	A:SetAttribute("ArrivalGlow", true)
	A:SetAttribute("PropSwap3", true)
	return string.format("arrival glow: ring r %.1f (120 + 96 segments), %d rune stars, %d crescents", R, #runes, #glyphs)
end

function S.restore()
	island = workspace.MoonveilNew
	store()
	-- remove what run() made (only models it marked), then put every retired item back where it was
	for _, d in island:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("PropSwap") then
			d:Destroy()
		end
	end
	for _, d in island:GetDescendants() do
		if d:GetAttribute("PropSwapMade") then
			d:Destroy()
		elseif d:IsA("BasePart") and d:GetAttribute("PropSwapHidden") ~= nil then
			d.Transparency = d:GetAttribute("PropSwapHidden")
			d:SetAttribute("PropSwapHidden", nil)
		end
		if d:IsA("BasePart") and d:GetAttribute("PropSwapOldCF") then
			d.CFrame = d:GetAttribute("PropSwapOldCF")
			d:SetAttribute("PropSwapOldCF", nil)
		end
		if d:GetAttribute("ArrivalGlow") then
			d:SetAttribute("ArrivalGlow", nil)
		end
		if d:GetAttribute("PropSwap2") or d:GetAttribute("Ferns") or d:GetAttribute("PropSwap3") then
			d:SetAttribute("PropSwap3", nil)
			d:SetAttribute("PropSwap2", nil)
			d:SetAttribute("Ferns", nil)
		end
	end
	local T = island.Pockets:FindFirstChild("TeaGarden")
	local lift = T and T:GetAttribute("PropSwapLift")
	if lift then
		for _, p in T:GetChildren() do
			if p:IsA("BasePart") and (p.Name == "TableTop" or p.Name == "TableLeg" or p.Name == "Teapot" or p.Name == "Cup" or p.Name == "Cushion") then
				p.CFrame -= Vector3.new(0, lift, 0)
			end
		end
		T:SetAttribute("PropSwapLift", nil)
	end
	local n = 0
	for _, d in retired:GetChildren() do
		local path = d:GetAttribute("OldParent")
		local parent = game
		for seg in string.gmatch(path or "", "[^%.]+") do
			parent = parent and parent:FindFirstChild(seg)
		end
		if parent then
			d.Parent = parent
			n += 1
		end
	end
	return "restored " .. n
end

return S
