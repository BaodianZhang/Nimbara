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
	local data = meshInfo(mesh)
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
			d.Parent = new -- the ferns stay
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
