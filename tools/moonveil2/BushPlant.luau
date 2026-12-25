-- BushPlant (Edit-time, model rework 2026-12-25): replaces the Pockets' ball-cluster bushes with the Blender-made
-- leaf-card bushes (tools/blender/moon_bush.py: BushCamellia1-3, BushAzalea1-2, BushMoonbell1-2).
--
-- Each old Bush model is moved (not deleted) to ServerStorage.MoonveilRetired.OldBushes, with its old parent's
-- path in an attribute for restore(). In its place goes a Model named "Bush" holding
--   Marker: Forge = "blender", Mesh = Bush<Kind><Seed>, Scale (old footprint / new), SwayAmp: ForgeDress draws it
--   Collision: one invisible box over the lower body, so a bush is walked round, not through
-- Kind follows the place: tea garden and shrine approach camellias, flower field azaleas, pillar tops moonbells,
-- vignettes a mix.
--
--   require(ServerStorage.NimbaraDev.BushPlant).run()
--   require(ServerStorage.NimbaraDev.BushPlant).restore()
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local P = {}

local BY_AREA = {
	TeaGarden = { "BushCamellia1", "BushCamellia2", "BushCamellia3" },
	ShrineApproach = { "BushCamellia2", "BushAzalea1", "BushCamellia3" },
	FlowerField = { "BushAzalea1", "BushAzalea2" },
	Crown = { "BushMoonbell1", "BushMoonbell2" },
	Vignette = { "BushCamellia1", "BushAzalea2", "BushMoonbell1", "BushCamellia3", "BushAzalea1", "BushMoonbell2", "BushCamellia2" },
}

local function store()
	local r = ServerStorage:FindFirstChild("MoonveilRetired") or Instance.new("Folder")
	r.Name = "MoonveilRetired"
	r.Parent = ServerStorage
	local o = r:FindFirstChild("OldBushes")
	if not o then
		o = Instance.new("Folder")
		o.Name = "OldBushes"
		o.Parent = r
	end
	return o
end

local function meshInfo(mesh)
	local mod = ReplicatedStorage.Nimbara.Meshes:FindFirstChild(mesh)
	if not mod then
		return nil
	end
	local d = require(mod:Clone())
	return d.size, tonumber(d.radius) or d.size.X / 2
end

function P.run()
	local island = workspace.MoonveilNew
	local old = store()
	local made, n = 0, 0
	local info = {}
	local list = {}
	for _, d in island.Pockets:GetDescendants() do
		if d:IsA("Model") and d.Name == "Bush" and not d:FindFirstChild("Marker") then
			table.insert(list, d)
		end
	end
	if #list == 0 then
		-- a re-run: the old bushes are already stored; rebuild the new ones from them in place
		P.restore()
		return P.run()
	end
	for _, b in list do
		n += 1
		local area = b.Parent.Name
		local pool = BY_AREA[area] or BY_AREA.Vignette
		local cf, size = b:GetBoundingBox()
		local mesh = pool[(n - 1) % #pool + 1]
		if not info[mesh] then
			local s, r = meshInfo(mesh)
			info[mesh] = s and { size = s, r = r } or false
		end
		local mi = info[mesh]
		if not mi then
			continue
		end
		-- ground under the old bush: its bounding box bottom (bushes were set on the ground)
		local foot = Vector3.new(cf.X, cf.Y - size.Y / 2, cf.Z)
		local want = math.max(size.X, size.Z) * 1.25 -- the new bushes are fuller; a touch bigger reads right
		local scale = math.clamp(want / mi.size.X, 0.45, 1.15)
		local yaw = (foot.X * 7.13 + foot.Z * 3.71) % (2 * math.pi)
		local m = Instance.new("Model")
		m.Name = "Bush"
		m:SetAttribute("BushMesh", mesh)
		local marker = Instance.new("Part")
		marker.Name = "Marker"
		marker.Size = Vector3.one
		marker.Anchored, marker.CanCollide, marker.CanQuery, marker.CanTouch = true, false, false, false
		marker.Transparency = 1
		marker.CastShadow = false
		marker.CFrame = CFrame.new(foot - Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, yaw, 0)
		marker:SetAttribute("Forge", "blender")
		marker:SetAttribute("Mesh", mesh)
		marker:SetAttribute("Scale", scale)
		marker:SetAttribute("SwayAmp", math.rad(1.2))
		marker:SetAttribute("Near", 260)
		marker.Parent = m
		local box = Instance.new("Part")
		box.Name = "Collision"
		box.Anchored, box.CanCollide, box.CanQuery, box.CanTouch = true, true, true, false
		box.Transparency = 1
		box.CastShadow = false
		local hw = mi.size.X * 0.36 * scale
		local h = math.max(3.2, mi.size.Y * 0.72 * scale) -- never low enough to step through the leaves
		box.Size = Vector3.new(hw * 2, h, hw * 2)
		box.CFrame = marker.CFrame * CFrame.new(0, h / 2 + 0.15, 0)
		box.Material = Enum.Material.Grass
		box.Parent = m
		m.PrimaryPart = marker
		m.Parent = b.Parent
		-- settle: a bush that cuts into a solid neighbour (a torii pillar, the pavilion's plinth, an offering stone)
		-- shrinks a little and steps away from it, until it is clear (at most 8 tries)
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { island }
		for _ = 1, 8 do
			local hits = {}
			local art = Vector3.new(mi.size.X * scale * 0.85, mi.size.Y * scale * 0.8, mi.size.Z * scale * 0.85)
			for _, p in workspace:GetPartBoundsInBox(marker.CFrame * CFrame.new(0, art.Y / 2 + 0.3, 0), art, params) do
				if p.Transparency < 0.9 and not p:IsDescendantOf(m) and not p:FindFirstAncestor("Bush")
					and not p:FindFirstAncestor("Plants") and not p:FindFirstAncestor("Flowers") and p.Name ~= "Head" then
					table.insert(hits, p)
				end
			end
			if #hits == 0 then
				break
			end
			local away = Vector3.zero
			for _, p in hits do
				local d = (marker.Position - p.Position) * Vector3.new(1, 0, 1)
				away += if d.Magnitude > 1e-3 then d.Unit else Vector3.xAxis
			end
			away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
			scale = math.max(0.4, scale * 0.88)
			marker.CFrame = marker.CFrame + away * 0.7
			marker:SetAttribute("Scale", scale)
			hw = mi.size.X * 0.36 * scale
			h = math.max(3.2, mi.size.Y * 0.72 * scale)
			box.Size = Vector3.new(hw * 2, h, hw * 2)
			box.CFrame = marker.CFrame * CFrame.new(0, h / 2 + 0.15, 0)
		end
		b:SetAttribute("OldParent", b.Parent:GetFullName())
		b.Parent = old
		made += 1
	end
	return string.format("replaced %d bushes; old ones kept in %s (%d stored)", made, old:GetFullName(), #old:GetChildren())
end

function P.restore()
	local old = store()
	local back = 0
	for _, b in old:GetChildren() do
		local path = b:GetAttribute("OldParent")
		local parent = game
		for seg in string.gmatch(path or "", "[^%.]+") do
			parent = parent and parent:FindFirstChild(seg)
		end
		if parent then
			for _, c in parent:GetChildren() do
				if c.Name == "Bush" and c:FindFirstChild("Marker") then
					c:Destroy()
				end
			end
			b.Parent = parent
			back += 1
		end
	end
	return "restored " .. back
end

return P
