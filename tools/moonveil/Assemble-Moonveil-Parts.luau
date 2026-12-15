-- Assemble-Moonveil-Parts: joins the three uploaded Moonveil region models into Workspace.MoonveilImport,
-- ready for Install-Moonveil-Place.luau. Studio Edit mode, run once.
-- The island GLB was split into Moonveil_Part1..3 (2 re-split into 4 and 5) (each under the 20 MB upload limit). Every part carries
-- both datum nodes (WestDatum, EastDatum), so whatever scale/turn/offset the upload gave each part, every
-- part is scaled and turned so its datums land on the same two points, east along +X. Run
-- Normalize-Moonveil-Part.luau on each part first. Node names are kept.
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
-- The parts that went up: 1 and 3, plus 2 as two halves (4 and 5) after its whole upload kept failing.
local order = {}
for k in found do table.insert(order, k) end
table.sort(order)
assert(found[1], "Insert Moonveil_Part1 into Workspace first")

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
	-- target: part 1's west datum stays put; east lies along +X (the installer needs GLB axes: +X east)
	local w1, e1 = datums(found[1])
	local W = w1.Position
	local E = W + Vector3.new((e1.Position - w1.Position).Magnitude, 0, 0)
	local flatT = Vector3.new(1, 0, 0)
	for _, k in order do
		local m = found[k]
		local w, e = datums(m)
		-- 1) scale so the datum span matches
		m:ScaleTo(m:GetScale() * (E - W).Magnitude / (e.Position - w.Position).Magnitude)
		w, e = datums(m)
		-- 2) turn about the west datum so east points along +X (yaw only: the GLB is upright)
		local span = e.Position - w.Position
		local yaw = math.atan2(span.X, span.Z) - math.atan2(flatT.X, flatT.Z)
		local about = CFrame.new(w.Position)
		m:PivotTo(about * CFrame.Angles(0, -yaw, 0) * about:Inverse() * m:GetPivot())
		-- 3) move the west datum onto the target
		w, e = datums(m)
		m:PivotTo(m:GetPivot() + (W - w.Position))
		w, e = datums(m)
		local errW = (w.Position - W).Magnitude
		local errE = (e.Position - E).Magnitude
		assert(errW < 0.05 and errE < 0.05, ("%s misaligned: west %.3f, east %.3f studs"):format(m.Name, errW, errE))
	end

	local island = Instance.new("Model")
	island.Name = "MoonveilImport"
	island.Parent = workspace
	for _, k in order do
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
