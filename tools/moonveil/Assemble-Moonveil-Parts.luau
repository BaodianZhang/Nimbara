-- Assemble-Moonveil-Parts: joins the three uploaded Moonveil region models into Workspace.MoonveilImport,
-- ready for Install-Moonveil-Place.luau. Studio Edit mode, run once.
-- The island GLB was split into Moonveil_Part1..3 (each under the 20 MB upload limit). Every part carries
-- both datum nodes (WestDatum, EastDatum), so whatever scale/turn/offset the importer gave each part,
-- parts 2 and 3 are moved, scaled and turned so their datums land exactly on part 1's. Node names are kept.
assert(not game:GetService("RunService"):IsRunning(), "Use Edit mode")
assert(not workspace:FindFirstChild("MoonveilImport"), "MoonveilImport already exists")

local found = {}
for _, m in workspace:GetChildren() do
	local k = m:IsA("Model") and m.Name:match("^Moonveil_Part(%d)")
	if k then
		assert(not found[tonumber(k)], "Two models named Moonveil_Part" .. k)
		found[tonumber(k)] = m
	end
end
for k = 1, 3 do
	assert(found[k], "Insert Moonveil_Part" .. k .. " into Workspace first")
end

local function datums(m)
	local w, e
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name == "WestDatum" then
				assert(not w, m.Name .. " has two WestDatum")
				w = d
			elseif d.Name == "EastDatum" then
				assert(not e, m.Name .. " has two EastDatum")
				e = d
			end
		end
	end
	assert(w and e, m.Name .. " is missing its datums")
	return w, e
end

local history = game:GetService("ChangeHistoryService")
local rec = assert(history:TryBeginRecording("MoonveilAssemble", "Assemble Moonveil parts"))
local ok, err = pcall(function()
	local w1, e1 = datums(found[1])
	local span1 = e1.Position - w1.Position
	local flat1 = Vector3.new(span1.X, 0, span1.Z)
	for k = 2, 3 do
		local m = found[k]
		local w, e = datums(m)
		local span = e.Position - w.Position
		-- 1) scale about the pivot so the datum spans match
		m:ScaleTo(m:GetScale() * span1.Magnitude / span.Magnitude)
		w, e = datums(m)
		-- 2) turn about the west datum so east points the same way (yaw only: the GLB is upright)
		local flat = Vector3.new((e.Position - w.Position).X, 0, (e.Position - w.Position).Z)
		local yaw = math.atan2(flat.X, flat.Z) - math.atan2(flat1.X, flat1.Z)
		local about = CFrame.new(w.Position)
		m:PivotTo(about * CFrame.Angles(0, -yaw, 0) * about:Inverse() * m:GetPivot())
		-- 3) move west datum onto part 1's
		w, e = datums(m)
		m:PivotTo(m:GetPivot() + (w1.Position - w.Position))
		w, e = datums(m)
		local errW = (w.Position - w1.Position).Magnitude
		local errE = (e.Position - e1.Position).Magnitude
		assert(errW < 0.05 and errE < 0.05, ("%s misaligned: west %.3f, east %.3f studs"):format(m.Name, errW, errE))
	end

	local island = Instance.new("Model")
	island.Name = "MoonveilImport"
	island.Parent = workspace
	for k = 1, 3 do
		local m = found[k]
		if k > 1 then
			-- one pair of datums is enough; the others go (they're invisible markers, not geometry)
			local w, e = datums(m)
			w:Destroy()
			e:Destroy()
		end
		for _, c in m:GetChildren() do
			c.Parent = island
		end
		m:Destroy()
	end
	local nParts = 0
	for _, d in island:GetDescendants() do
		if d:IsA("BasePart") then
			nParts += 1
			d.Anchored = true
		end
	end
	print(("MoonveilImport assembled: %d parts"):format(nParts))
end)
history:FinishRecording(rec, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
assert(ok, err)
return "assembled"
