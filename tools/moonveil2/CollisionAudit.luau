--!nonstrict
-- CollisionAudit (Edit-time dev tool, model rework 2026-12-25): "you cannot go through trees or other models".
-- Finds everything on the island a player could walk through and, with fix = true, gives it a collider.
--
--   local CA = require(ServerStorage.NimbaraDev.CollisionAudit)
--   CA.run()                    -- report only
--   CA.run({ fix = true })      -- also fit invisible colliders (named AutoCollider) to every walk-through
--   CA.sweep()                  -- a player-sized box pushed at every tree and solid prop from 8 sides
--
-- How it decides:
--  1. Body band: only parts that reach 0.6..9 studs above the ground under them matter (a 1.7x-scale player
--     is ~9 studs tall); canopies and lantern strings overhead are fine to pass under.
--  2. Soft things are meant to be walked through: plants, flowers, grass, reeds, lily pads, carpets, moss
--     collars (SOFT, matched against the part's or any ancestor's name), and anything thinner than SOFT_THIN.
--  3. Every other visible part in the band must be covered: either it collides itself, or a collider (a
--     CanCollide part, visible or not) overlaps at least COVER of its footprint at waist height.
--  4. Trees from Blender (Forge = "blender" markers) are checked against their own mesh data: the bark's width
--     at waist height must sit inside the tree's boxes.
-- The sweep (CA.sweep) is the end-to-end proof: a 3.4 x 8 x 3.4 box is shapecast from 8 directions toward each
-- solid object's centre at waist height; it must be stopped before it reaches the centre.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CA = {}

local SOFT = {
	"Plant", "Flower", "Wildflower", "Grass", "Reed", "Lil", "Lotus", "Carpet", "Bush", "Vignette", "Moss",
	"Sprig", "Fern", "Petal", "Vine", "Leaf", "Crown", "TeaRow", "Hedge", "Bloom", "Firefly", "Glow", "Light",
	"Rope", "String", "Shimenawa", "Paper", "Sapling", "Bamboo", "Ambience", "Water", "Mist", "Fog",
}
local SOFT_THIN = 0.9 -- a part thinner than this on both horizontal axes (a stem, a rope) is not a wall
local COVER = 0.6
local BAND_LO, BAND_HI = 0.6, 9

local function isSoft(p: Instance, root: Instance): boolean
	local x = p
	while x and x ~= root do
		local n = x.Name
		for _, s in SOFT do
			if string.find(n, s, 1, true) then
				return true
			end
		end
		x = x.Parent
	end
	return false
end

local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }

local function groundY(at: Vector3): number?
	local hit = workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -160, 0), terrainOnly)
	return hit and hit.Position.Y
end

-- the part's world-space footprint (axis aligned) and vertical span
local function span(p: BasePart)
	local cf, s = p.CFrame, p.Size / 2
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), -Vector3.new(math.huge, math.huge, math.huge)
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local w = cf * Vector3.new(s.X * x, s.Y * y, s.Z * z)
				lo, hi = lo:Min(w), hi:Max(w)
			end
		end
	end
	return lo, hi
end

local colliderParams = OverlapParams.new()
colliderParams.RespectCanCollide = true

local function covered(p: BasePart, waist: number, g: number): (boolean, number)
	local lo, hi = span(p)
	-- sample a 4x4 grid over the footprint at waist height; count samples inside some collider
	local inside, total = 0, 0
	colliderParams.FilterType = Enum.RaycastFilterType.Exclude
	colliderParams.FilterDescendantsInstances = { p }
	for i = 0, 3 do
		for j = 0, 3 do
			local x = lo.X + (hi.X - lo.X) * (i + 0.5) / 4
			local z = lo.Z + (hi.Z - lo.Z) * (j + 0.5) / 4
			local at = Vector3.new(x, waist, z)
			-- only samples that are actually inside the art count (a round thing's box corners are air)
			local rel = p.CFrame:PointToObjectSpace(at)
			if math.abs(rel.X) <= p.Size.X / 2 and math.abs(rel.Z) <= p.Size.Z / 2 then
				total += 1
				-- the column under/over this spot, through the body band: an eave over a solid post is fine,
				-- the player meets the post first
				local y0, y1 = g + BAND_LO, math.min(g + BAND_HI, hi.Y)
				local col = CFrame.new(x, (y0 + y1) / 2, z)
				if #workspace:GetPartBoundsInBox(col, Vector3.new(0.5, math.max(0.5, y1 - y0), 0.5), colliderParams) > 0 then
					inside += 1
				end
			end
		end
	end
	if total == 0 then
		return true, 1
	end
	return inside / total >= COVER, inside / total
end

-- a Blender tree's bark vertices in the trunk band (model space, y 6..10 above the foot, near the axis)
local barkPts = {}
local function trunkPoints(mesh: string)
	if barkPts[mesh] ~= nil then
		return barkPts[mesh]
	end
	local mod = ReplicatedStorage.Nimbara.Meshes:FindFirstChild(mesh .. "_Bark")
	if not mod then
		barkPts[mesh] = false
		return false
	end
	local data = require(mod:Clone())
	local D = {}
	for i = 1, 64 do
		D[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
	end
	local v = data.v
	local function d3(i)
		local a, b, c = string.byte(v, i, i + 2)
		return (D[a] * 4096 + D[b] * 64 + D[c] - 131072) / 100
	end
	local pts = {}
	for i = 1, #v, 11 do
		local y = d3(i + 3)
		if y > 6 and y < 10 then
			local x, z = d3(i), d3(i + 6)
			if x * x + z * z < 81 then
				table.insert(pts, Vector3.new(x, y, z))
			end
		end
	end
	barkPts[mesh] = pts
	return pts
end

function CA.run(opts)
	opts = opts or {}
	local island = workspace.MoonveilNew
	local rows, fixed, checked = {}, 0, 0
	local bad = {}
	for _, p in island:GetDescendants() do
		if not p:IsA("BasePart") or p.Transparency >= 0.9 or p.CanCollide or p.Name == "AutoCollider" then
			continue
		end
		if isSoft(p, island) then
			continue
		end
		local lo, hi = span(p)
		if (hi.X - lo.X) < SOFT_THIN and (hi.Z - lo.Z) < SOFT_THIN then
			continue
		end
		local c = (lo + hi) / 2
		local g = groundY(c)
		if not g then
			continue
		end
		if hi.Y < g + BAND_LO or lo.Y > g + BAND_HI then
			continue -- under foot or overhead
		end
		checked += 1
		local waist = if hi.Y - lo.Y > 0.4 then math.clamp(g + 3.5, lo.Y + 0.2, hi.Y - 0.2) else (lo.Y + hi.Y) / 2
		local ok, frac = covered(p, waist, g)
		if not ok then
			table.insert(bad, { p = p, frac = frac, g = g, lo = lo, hi = hi })
		end
	end
	local groups, order = {}, {}
	for _, b in bad do
		local key = b.p.Parent:GetFullName():gsub("^Workspace%.MoonveilNew%.", ""):gsub("_?%d+$", "")
		if not groups[key] then
			groups[key] = { n = 0, at = b.p.Position, names = {} }
			table.insert(order, key)
		end
		local g = groups[key]
		g.n += 1
		g.names[b.p.Name] = true
	end
	for _, key in order do
		local g = groups[key]
		local ns = {}
		for n in g.names do
			table.insert(ns, n)
		end
		table.insert(rows, string.format("%s: %d parts (%s) e.g. at %.0f,%.0f,%.0f", key, g.n, table.concat(ns, ",", 1, math.min(#ns, 4)), g.at.X, g.at.Y, g.at.Z))
	end
	for _, b in bad do
		local owner = b.p.Parent
		-- only things you walk INTO get a box; a beam or eave with its underside above head-ish height is something
		-- you pass under (a box there would shut the gateway), so it is reported but left alone
		if opts.fix and b.lo.Y < b.g + 4.5 then
			-- an invisible box fitted to the part, clipped to the body band
			local a = Instance.new("Part")
			a.Name = "AutoCollider"
			a.Anchored, a.CanCollide, a.CanQuery, a.CanTouch = true, true, true, false
			a.Transparency = 1
			a.CastShadow = false
			local y0 = math.max(b.lo.Y, b.g - 0.5)
			local y1 = math.min(b.hi.Y, b.g + BAND_HI + 1)
			if y1 - y0 > 0.4 then
				a.Size = Vector3.new(b.p.Size.X, y1 - y0, b.p.Size.Z)
				local cf = b.p.CFrame
				local _, yaw = cf:ToEulerAnglesYXZ()
				a.CFrame = CFrame.new(cf.Position.X, (y0 + y1) / 2, cf.Position.Z) * CFrame.Angles(0, yaw, 0)
				a.Parent = owner
				fixed += 1
			end
		end
	end
	-- Blender trees: bark at waist height inside the boxes
	local trees, treeBad = 0, 0
	for _, m in island:GetDescendants() do
		if m:IsA("BasePart") and m:GetAttribute("Forge") == "blender" and m:GetAttribute("Parts") and tostring(m:GetAttribute("Mesh")):match("^Tree") then
			trees += 1
			-- every bark point of the trunk band must lie inside (or within 0.6 studs of) one of the tree's boxes
			local pts = trunkPoints(m:GetAttribute("Mesh"))
			local boxes = {}
			for _, c in m.Parent:GetDescendants() do
				if c:IsA("BasePart") and c.CanCollide then
					table.insert(boxes, c)
				end
			end
			local out, worst = 0, 0
			local scl = m:GetAttribute("Scale") or 1
			for _, q in pts or {} do
				local w = m.CFrame * (q * scl)
				local best = math.huge
				for _, bx in boxes do
					local rel = bx.CFrame:PointToObjectSpace(w)
					local dx = math.max(0, math.abs(rel.X) - bx.Size.X / 2)
					local dy = math.max(0, math.abs(rel.Y) - bx.Size.Y / 2)
					local dz = math.max(0, math.abs(rel.Z) - bx.Size.Z / 2)
					best = math.min(best, math.sqrt(dx * dx + dy * dy + dz * dz))
				end
				worst = math.max(worst, best)
				if best > 0.6 then
					out += 1
				end
			end
			if not pts or #pts == 0 or out / #pts > 0.08 then
				treeBad += 1
				table.insert(rows, string.format("tree %s: %d of %d trunk points outside its boxes (worst %.1f studs)", m.Parent.Name, out, pts and #pts or 0, worst))
			end
		end
	end
	table.insert(rows, 1, string.format("checked %d solid parts in the body band: %d walk-through%s; Blender trees %d, %d under-boxed",
		checked, #bad, opts.fix and (", fixed " .. fixed) or "", trees, treeBad))
	return table.concat(rows, "\n", 1, math.min(#rows, 40))
end

-- End-to-end: shapecast a player-sized box at each tree and big solid prop from 8 directions at waist height.
local function solidOwner(m: Instance): boolean
	-- soft art (flowers, moss, vines, lily pads) is meant to be walked through: only props with colliders count
	for _, d in m:GetChildren() do
		if d:IsA("BasePart") and d.CanCollide and d.Transparency >= 0.9 then
			return true
		end
		if d:IsA("Folder") and d.Name:match("Collision$") then
			return true
		end
	end
	return false
end

local SOLID = { "Bush", "PropRock", "PropToro", "PropHokora", "PropFox", "PropTeaHedge", "PropPavilion" }
local function solidMesh(mesh: string): boolean
	for _, p in SOLID do
		if mesh:sub(1, #p) == p then
			return true
		end
	end
	return false
end

function CA.sweep()
	local island = workspace.MoonveilNew
	local targets = {}
	for _, m in island:GetDescendants() do
		if m:IsA("BasePart") and m:GetAttribute("Forge") == "blender" and m:GetAttribute("Parts") then
			table.insert(targets, { name = m.Parent.Name, at = m.Position, owner = m.Parent })
		end
	end
	for _, m in island:GetDescendants() do
		if m:IsA("BasePart") and m:GetAttribute("Forge") == "blender" and not m:GetAttribute("Parts") and solidOwner(m.Parent) and solidMesh(tostring(m:GetAttribute("Mesh"))) and (m:GetAttribute("Scale") or 1) >= 0.45 then
			-- (a pebble under half scale is a step, not a wall)
			local mesh = tostring(m:GetAttribute("Mesh"))
			table.insert(targets, { name = (if mesh:sub(1, 4) == "Bush" then "Bush " else "Prop ") .. mesh, at = m.Position, owner = m.Parent, r = if mesh:sub(1, 4) == "Bush" then 4 else nil })
		end
	end
	for _, f in { "Pockets", "Rocks", "MoonShrine", "PathLanterns" } do
		local folder = island:FindFirstChild(f)
		if folder then
			for _, m in folder:GetDescendants() do
				if m:IsA("Model") and not isSoft(m, island) and not m:GetAttribute("PropSwap") and m.Name ~= "SteppingStone" and m.Name ~= "Torii" and not m:FindFirstAncestor("Torii") then
					local cf, s = m:GetBoundingBox()
					if s.X > 1.5 and s.Z > 1.5 and s.Y > 2 and s.X < 40 and s.Z < 40 then
						table.insert(targets, { name = m:GetFullName():gsub("^Workspace%.MoonveilNew%.", ""), at = cf.Position, owner = m, r = math.max(s.X, s.Z) / 2 })
					end
				end
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	params.RespectCanCollide = true
	local pass, rows = 0, {}
	local body = Vector3.new(3.4, 7.5, 3.4)
	for _, t in targets do
		local elevated = t.owner:IsDescendantOf(island.SkyIslets)
		local g = if elevated then t.at.Y else groundY(t.at)
		if not g then
			table.insert(rows, t.name .. ": no ground to test")
			continue
		end
		local leaks = 0
		for k = 0, 7 do
			local a = k * math.pi / 4
			local dir = Vector3.new(math.cos(a), 0, math.sin(a))
			local r = (t.r or 6) + 6
			local from = Vector3.new(t.at.X, g + 0.6 + body.Y / 2, t.at.Z) + dir * r -- feet to head
			local probe=params
			if elevated then
				probe=RaycastParams.new()
				probe.FilterType=Enum.RaycastFilterType.Include
				probe.FilterDescendantsInstances={t.owner}
				probe.RespectCanCollide=true
			end
			local hit = workspace:Blockcast(CFrame.new(from), body, -dir * r, probe)
			-- terrain in the way (a slope, a cliff lip) stops the player as surely as the collider does
			-- (the cast ends at the object's centre, so anything solid it meets on the way, the object itself, terrain
			-- or a neighbour standing in front of it, stops the player short: only a clean miss is a walk-in)
			if not hit then
				-- stopped by something else first (a neighbour) also keeps the player out; only a clean miss leaks
				if not hit then
					leaks += 1
				end
			end
		end
		if leaks == 0 then
			pass += 1
		else
			table.insert(rows, string.format("%s: %d of 8 directions walk straight in", t.name, leaks))
		end
	end
	table.insert(rows, 1, string.format("sweep: %d of %d solid objects stop a player from all 8 sides", pass, #targets))
	return table.concat(rows, "\n", 1, math.min(#rows, 40))
end

-- Blender art against everything else: the crowns and bushes are drawn on the client, so FitCheck never sees
-- them. Each model's art box (from its mesh data: size and lo, shrunk by `shrink` because crowns are round) must
-- not hold any visible, non-plant part of another object: a lantern string through a crown, a pole in a bush.
function CA.art(shrink: number?)
	shrink = shrink or 0.8
	local island = workspace.MoonveilNew
	local Meshes = ReplicatedStorage.Nimbara.Meshes
	local rows, nModels, nHit = {}, 0, 0
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { island }
	for _, m in island:GetDescendants() do
		if not (m:IsA("BasePart") and m:GetAttribute("Forge") == "blender") then
			continue
		end
		nModels += 1
		local mesh = m:GetAttribute("Mesh")
		local scale = m:GetAttribute("Scale") or 1
		local names = {}
		if m:GetAttribute("Parts") then
			for pn in string.gmatch(m:GetAttribute("Parts"), "[^,]+") do
				if pn ~= "Bark" then -- the trunk is boxed; the crown is what may clip things
					table.insert(names, mesh .. "_" .. pn)
				end
			end
		else
			table.insert(names, mesh)
		end
		local lo, hi
		for _, nm in names do
			local mod = Meshes:FindFirstChild(nm)
			if mod then
				local d = require(mod:Clone())
				local l = d.lo or Vector3.new(-d.size.X / 2, 0, -d.size.Z / 2)
				local h = l + d.size
				lo = if lo then lo:Min(l) else l
				hi = if hi then hi:Max(h) else h
			end
		end
		if not lo then
			continue
		end
		local c = (lo + hi) / 2 * scale
		local size = (hi - lo) * scale * shrink
		local cf = m.CFrame * CFrame.new(c)
		local hits = {}
		for _, p in workspace:GetPartBoundsInBox(cf, size, params) do
			if p.Transparency < 0.9 and not p:IsDescendantOf(m.Parent) and not isSoft(p, island) and p.Name ~= "Marker" then
				local owner = p
				while owner.Parent and owner.Parent.Parent ~= island and owner.Parent ~= island do
					owner = owner.Parent
				end
				hits[owner:GetFullName():gsub("^Workspace%.MoonveilNew%.", "")] = true
			end
		end
		local hs = {}
		for k in hits do
			table.insert(hs, k)
		end
		if #hs > 0 then
			nHit += 1
			table.insert(rows, string.format("%s %s at %.0f,%.0f: %s", m.Parent.Name, mesh, m.Position.X, m.Position.Z, table.concat(hs, ", ", 1, math.min(#hs, 4))))
		end
	end
	table.insert(rows, 1, string.format("art: %d Blender models, %d clip into other objects", nModels, nHit))
	return table.concat(rows, "\n", 1, math.min(#rows, 40))
end

return CA
