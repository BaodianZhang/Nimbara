-- TreePlant (Edit-time, task 019 model rework 2026-12-25): replaces Moonveil's trees with the Blender-made ones
-- (tools/blender/moon_tree.py: TreeSakura1-3, TreeWisteria1-2, TreeMoonoak1-3 in Nimbara.Meshes).
--
-- The old trees are moved (not deleted) to ServerStorage.MoonveilRetired.OldTrees. Each new tree is a Model in
-- MoonveilNew.Trees (the folder name the safety and spawn code already know) holding:
--   Marker: an invisible anchored part at the foot, Forge = "blender" (ForgeDress draws the bark and crown on
--           the client; the meshes are never saved in the place), SwayAmp for the breeze, Near for draw range
--   <Mesh>_BarkCollision: the data module's trunk and root-flare boxes (BlenderMesh.collision), solid, so
--           nobody walks through a tree
-- and the attributes TreeMesh / Kept (old tree's name) for audits.
--
--   require(ServerStorage.NimbaraDev.TreePlant).run()      -- returns a short report
--   require(ServerStorage.NimbaraDev.TreePlant).restore()  -- puts the old trees back

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local P = {}

local BLOSSOM = { "TreeSakura1", "TreeSakura2", "TreeSakura3" }
local LEAF = { "TreeMoonoak1", "TreeMoonoak2", "TreeMoonoak3", "TreeWisteria1", "TreeMoonoak2", "TreeWisteria2" }

local function retired()
	local r = ServerStorage:FindFirstChild("MoonveilRetired")
	if not r then
		r = Instance.new("Folder")
		r.Name = "MoonveilRetired"
		r.Parent = ServerStorage
	end
	return r
end

function P.run()
	local BM = require(ReplicatedStorage.Nimbara.BlenderMesh) -- (a clone would lose its sibling MeshForge)
	local Meshes = ReplicatedStorage.Nimbara.Meshes
	local island = workspace.MoonveilNew
	local trees = island:FindFirstChild("Trees")
	local store = retired()
	local old = store:FindFirstChild("OldTrees")
	local spots = {}
	if not old then
		-- first run: keep the old trees and read their feet from them
		old = Instance.new("Folder")
		old.Name = "OldTrees"
		for _, t in trees:GetChildren() do
			t.Parent = old
		end
		old.Parent = store
	else
		trees:ClearAllChildren() -- a re-run: drop the previous new trees, keep the stored old ones
	end
	for _, t in old:GetChildren() do
		local p = t:GetAttribute("SwayPivot")
		if typeof(p) == "Vector3" then
			table.insert(spots, { p = p, blossom = t:GetAttribute("Blossom") == true, kept = t:GetAttribute("Kept") or t.Name })
		end
	end
	table.sort(spots, function(a, b)
		return a.p.X + a.p.Z * 0.001 < b.p.X + b.p.Z * 0.001
	end)
	local made, bi, li = 0, 0, 0
	for i, s in spots do
		local mesh
		if s.blossom then
			bi += 1
			mesh = BLOSSOM[(bi - 1) % #BLOSSOM + 1]
		else
			li += 1
			mesh = LEAF[(li - 1) % #LEAF + 1]
		end
		local barkData = Meshes:FindFirstChild(mesh .. "_Bark")
		if not barkData then
			warn("TreePlant: missing " .. mesh)
			continue
		end
		local yaw = ((s.p.X * 12.9898 + s.p.Z * 78.233) % 360)
		local cf = CFrame.new(s.p - Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, math.rad(yaw), 0)
		local m = Instance.new("Model")
		m.Name = string.format("%s_%02d", mesh, i)
		m:SetAttribute("TreeMesh", mesh)
		m:SetAttribute("Kept", s.kept)
		local marker = Instance.new("Part")
		marker.Name = "Marker"
		marker.Size = Vector3.new(1, 1, 1)
		marker.CFrame = cf
		marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
		marker.Transparency = 1
		marker.CastShadow = false
		marker:SetAttribute("Forge", "blender")
		marker:SetAttribute("Mesh", mesh)
		local parts = { "Bark", "Crown" }
		for k = 1, 6 do
			if Meshes:FindFirstChild(mesh .. "_Leaf" .. k) then
				table.insert(parts, "Leaf" .. k)
			end
		end
		marker:SetAttribute("Parts", table.concat(parts, ","))
		marker:SetAttribute("SwayAmp", math.rad(0.5))
		marker:SetAttribute("Near", 560)
		marker.Parent = m
		local col = BM.collision(require(barkData:Clone()), cf, m)
		for _, b in col:GetChildren() do
			b.Material = Enum.Material.Wood
			-- the exported trunk boxes are 0.78 of the trunk's radius; widen them to hug the bark (a square of
			-- half-width 0.92 r covers the round trunk's sides while its corners stay inside the root flare)
			local wide = if b.Size.Y < 6 and b.Position.Y - cf.Y < 4 then 1.2 else 1.18
			b.Size = Vector3.new(b.Size.X * wide, b.Size.Y, b.Size.Z * wide)
		end
		m.PrimaryPart = marker
		m.Parent = trees
		made += 1
	end
	return string.format("planted %d trees (%d blossom, %d leaf); old trees kept in %s", made, bi, li, old:GetFullName())
end

-- The pockets' ball-built BlossomSaplings become small Blender trees (scaled to the sapling's height), with
-- their trunk boxes scaled the same. Old saplings go to MoonveilRetired.OldSaplings (OldParent attribute kept).
function P.saplings()
	local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)
	local Meshes = ReplicatedStorage.Nimbara.Meshes
	local island = workspace.MoonveilNew
	local store = retired()
	local old = store:FindFirstChild("OldSaplings")
	if not old then
		old = Instance.new("Folder")
		old.Name = "OldSaplings"
		old.Parent = store
	end
	-- a re-run: drop earlier small trees and put the stored saplings back first
	for _, d in island.Pockets:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("SaplingTree") then
			d:Destroy()
		end
	end
	for _, b in old:GetChildren() do
		local parent = game
		for seg in string.gmatch(b:GetAttribute("OldParent") or "", "[^%.]+") do
			parent = parent and parent:FindFirstChild(seg)
		end
		if parent then
			b.Parent = parent
		end
	end
	local list = {}
	for _, d in island.Pockets:GetDescendants() do
		if d:IsA("Model") and d.Name == "BlossomSapling" then
			table.insert(list, d)
		end
	end
	local made = 0
	for i, sp in list do
		local onPillar = sp.Parent.Name == "Crown"
		local mesh = if onPillar and i % 2 == 0 then ({ "TreeMoonoak1", "TreeMoonoak3" })[(i // 2) % 2 + 1]
			else ({ "TreeSakura1", "TreeSakura2", "TreeSakura3" })[i % 3 + 1]
		local bark = Meshes:FindFirstChild(mesh .. "_Bark")
		if not bark then
			continue
		end
		local data = require(bark:Clone())
		local cf0, size = sp:GetBoundingBox()
		local foot = Vector3.new(cf0.X, cf0.Y - size.Y / 2, cf0.Z)
		local treeH = 0
		for _, pn in { "Crown", "Leaf1" } do
			local mod = Meshes:FindFirstChild(mesh .. "_" .. pn)
			if mod then
				local d = require(mod:Clone())
				treeH = math.max(treeH, (d.lo and d.lo.Y or 0) + d.size.Y)
			end
		end
		local scale = math.clamp(size.Y * 1.15 / math.max(treeH, 1), 0.2, 0.6)
		local yaw = (foot.X * 5.31 + foot.Z * 2.17) % (2 * math.pi)
		local cf = CFrame.new(foot - Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, yaw, 0)
		local m = Instance.new("Model")
		m.Name = "SmallTree"
		m:SetAttribute("SaplingTree", mesh)
		local marker = Instance.new("Part")
		marker.Name = "Marker"
		marker.Size = Vector3.one
		marker.CFrame = cf
		marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
		marker.Transparency = 1
		marker.CastShadow = false
		marker:SetAttribute("Forge", "blender")
		marker:SetAttribute("Mesh", mesh)
		local parts = { "Bark", "Crown" }
		for k = 1, 6 do
			if Meshes:FindFirstChild(mesh .. "_Leaf" .. k) then
				table.insert(parts, "Leaf" .. k)
			end
		end
		marker:SetAttribute("Parts", table.concat(parts, ","))
		marker:SetAttribute("Scale", scale)
		marker:SetAttribute("SwayAmp", math.rad(0.8))
		marker:SetAttribute("Near", 420)
		marker.Parent = m
		-- settle: a crown that cuts into a roof or a post shrinks a little and steps away (at most 10 tries)
		local wide = 0
		for _, pn in { "Crown", "Leaf1" } do
			local mod = Meshes:FindFirstChild(mesh .. "_" .. pn)
			if mod then
				wide = math.max(wide, require(mod:Clone()).size.X)
			end
		end
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { island }
		for _ = 1, 10 do
			local w = wide * scale * 0.8
			local box = Vector3.new(w, treeH * scale * 0.55, w)
			local at = cf * CFrame.new(0, treeH * scale * 0.7, 0)
			local away, n = Vector3.zero, 0
			for _, p in workspace:GetPartBoundsInBox(at, box, params) do
				if p.Transparency < 0.9 and not p:FindFirstAncestor("Bush") and not p:FindFirstAncestor("Plants")
					and not p:FindFirstAncestor("SmallTree") and p.Name ~= "Head" and p.Name ~= "Marker" then
					local d = (cf.Position - p.Position) * Vector3.new(1, 0, 1)
					away += if d.Magnitude > 1e-3 then d.Unit else Vector3.xAxis
					n += 1
				end
			end
			if n == 0 then
				break
			end
			away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
			scale = math.max(0.16, scale * 0.9)
			cf = cf + away * 0.8
		end
		marker.CFrame = cf
		marker:SetAttribute("Scale", scale)
		local col = BM.collision(data, CFrame.identity, m)
		for _, bx in col:GetChildren() do
			local rel = bx.CFrame
			bx.Size = bx.Size * scale * Vector3.new(1.2, 1, 1.2)
			if bx.Size.Y < 3 then
				bx.Size = Vector3.new(bx.Size.X, 3, bx.Size.Z) -- tall enough that nobody steps over it
			end
			bx.CFrame = cf * CFrame.new(rel.Position * scale) * rel.Rotation
			bx.Material = Enum.Material.Wood
		end
		m.PrimaryPart = marker
		m.Parent = sp.Parent
		sp:SetAttribute("OldParent", sp.Parent:GetFullName())
		sp.Parent = old
		made += 1
	end
	return string.format("replaced %d blossom saplings with small Blender trees (old ones in %s)", made, old:GetFullName())
end

function P.restore()
	local old = retired():FindFirstChild("OldTrees")
	if not old then
		return "nothing stored"
	end
	local trees = workspace.MoonveilNew.Trees
	trees:ClearAllChildren()
	for _, t in old:GetChildren() do
		t.Parent = trees
	end
	old:Destroy()
	return "old trees restored"
end

return P
