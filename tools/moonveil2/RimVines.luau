--!nonstrict
-- RimVines (Edit-time dev tool, 2026-12-26): curtains of hanging vines over the floating island's rim, the anime
-- floating-island look. Walks the rim every 2.2..4 degrees, finds the cliff lip to 0.25 studs, and hangs 2-4 long
-- vine strands (PropVine1-3 Blender markers, ForgeDress draws them) just over it. Rebuilds MoonveilNew.RimVines.
--
--   require(ServerStorage.NimbaraDev.RimVines).build()
--
-- Notes: ForgeDress draws a marker's mesh at the marker part, not the model pivot, so each strand is lifted until
-- its marker sits 0.35 studs under the highest ground within 2.5 studs inward (the lip). The vine meshes hang
-- straight down from their origin and lean a little toward +X, so +X faces out over the edge.

local RV = {}

local CENTRE = Vector3.new(1480, 0, 1000)

function RV.build(seed: number?)
	local I = workspace.MoonveilNew
	local tpl
	for _, m in I:GetDescendants() do
		if m:IsA("Model") and m.Name == "Vine" and m.Parent.Name ~= "RimVines" then
			tpl = m
			break
		end
	end
	assert(tpl, "no Vine model to copy")
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	rp.IgnoreWater = false
	local function hit(x, z)
		return workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0), rp)
	end
	local folder = I:FindFirstChild("RimVines") or Instance.new("Folder")
	folder.Name = "RimVines"
	folder.Parent = I
	folder:ClearAllChildren()
	local rng = Random.new(seed or 7)
	local made = 0
	local deg = 0
	while deg < 360 do
		local a = math.rad(deg)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local lastIn
		for r = 250, 600, 4 do
			local q = CENTRE + dir * r
			local h = hit(q.X, q.Z)
			if h and h.Material ~= Enum.Material.Water then
				lastIn = r
			elseif lastIn then
				break
			end
		end
		if lastIn then
			local lo, hi = lastIn, lastIn + 4
			for _ = 1, 5 do
				local mid = (lo + hi) / 2
				local q = CENTRE + dir * mid
				if hit(q.X, q.Z) then
					lo = mid
				else
					hi = mid
				end
			end
			local side = Vector3.new(-dir.Z, 0, dir.X)
			local n = rng:NextInteger(2, 4)
			for k = 1, n do
				local base = CENTRE + dir * (lo - 0.6) + side * ((k - (n + 1) / 2) * rng:NextNumber(1.4, 2.4))
				local m = tpl:Clone()
				local keep
				for _, p in m:GetDescendants() do
					if p:IsA("BasePart") and p:GetAttribute("Forge") then
						if keep then
							p:Destroy() -- the template carries a short second strand; rim vines are single long ones
						else
							keep = p
						end
					end
				end
				keep:SetAttribute("Mesh", "PropVine" .. rng:NextInteger(1, 3))
				keep:SetAttribute("Scale", rng:NextNumber(1.1, 2.0))
				keep:SetAttribute("SwayAmp", math.rad(rng:NextNumber(2, 4)))
				m.PrimaryPart = keep
				local pos = base + dir * 1.0
				-- RightVector (+X of the mesh) faces out over the edge
				m:PivotTo(CFrame.lookAt(pos, pos - side) * CFrame.Angles(0, math.rad(rng:NextNumber(-25, 25)), 0))
				local best
				for d = 0.5, 2.5, 0.5 do
					local q = pos - dir * d
					local h = hit(q.X, q.Z)
					if h then
						best = math.max(best or -math.huge, h.Position.Y)
					end
				end
				if best then
					m:PivotTo(m:GetPivot() + Vector3.new(0, (best - 0.35) - keep.Position.Y, 0))
					m.Parent = folder
					made += 1
				else
					m:Destroy()
				end
			end
		end
		deg += rng:NextNumber(2.2, 4.0)
		if made % 40 == 0 then
			task.wait()
		end
	end
	return made
end

return RV
