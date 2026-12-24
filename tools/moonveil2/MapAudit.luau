-- MapAudit: one call that tells you where an island is broken, and puts a beacon on every spot (task 020).
-- Edit or Server. Needs TerrainProbe next to it. Read-only apart from the beacons it draws.
--
--   local Audit = require(folder.MapAudit)
--   local r = Audit.run({
--       center = Vector3, radius = 400,          -- the island
--       start = Vector3,                          -- where players arrive (on the ground)
--       targets = { shrine = Vector3, ... },      -- places a player must be able to walk to
--       mobs = { Petalwolf = { jump = 3.2, home = Vector3 }, ... },  -- optional: monster walk rules + home
--       ignore = { Instance },                    -- invisible helpers the probe should see through
--       minArea = 3,                              -- smallest unreachable patch (cells) worth a beacon
--   })
--   print(r.summary)            -- the full report (also saved to ServerStorage.NimbaraDev.Reports)
--   Audit.clear()               -- remove the beacons
--
-- Beacons (workspace.MapAuditMarks): a tall glowing pillar you can see from far off, with a label.
--   red      player can't reach this standable ground (an area: how big, what it is made of)
--   orange   player trap: you can get in but not walk back out
--   purple   a target that can't be reached
--   blue     monster trap: a monster walking its patch could get in here and not out (by its jump/drop)
--   green    every target reached (one beacon at the start)
-- Rock tops, roofs and tree limbs show as small red areas: that's expected (you can't walk up a rock face).

local Audit = {}

local Probe = require(script.Parent:WaitForChild("TerrainProbe"))

local COLORS = {
	unreach = Color3.fromRGB(235, 70, 70),
	trap = Color3.fromRGB(255, 150, 40),
	target = Color3.fromRGB(180, 90, 255),
	mob = Color3.fromRGB(70, 160, 255),
	ok = Color3.fromRGB(90, 220, 120),
}

local function beacon(folder: Instance, at: Vector3, color: Color3, text: string, tall: number?)
	local h = tall or 40
	local p = Instance.new("Part")
	p.Name = "Beacon"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(h, 1.2, 1.2)
	p.CFrame = CFrame.new(at + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.25
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromOffset(240, 46)
	g.StudsOffsetWorldSpace = Vector3.new(0, h / 2 + 3, 0)
	g.AlwaysOnTop = true
	g.MaxDistance = 600
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 0.35
	t.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
	t.Size = UDim2.fromScale(1, 1)
	t.TextColor3 = color
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextWrapped = true
	t.Text = text
	t.Parent = g
	g.Parent = p
	p.Parent = folder
	return p
end

function Audit.clear()
	local f = workspace:FindFirstChild("MapAuditMarks")
	if f then
		f:Destroy()
	end
end

function Audit.run(o)
	Audit.clear()
	local folder = Instance.new("Folder")
	folder.Name = "MapAuditMarks"
	folder.Parent = workspace
	local minArea = o.minArea or 3
	local lines = {}
	local t0 = os.clock()
	-- players: the game's own rules (46 degree climb limit, 2.5 step on parts, 10 stud drop)
	local pr = Probe.run({ center = o.center, radius = o.radius, start = o.start, targets = o.targets, ignore = o.ignore, step = o.step or 4 })
	table.insert(lines, "PLAYERS  " .. pr.summary)
	local nUnreach = 0
	for _, a in pr.areas or {} do
		if a.n >= minArea then
			nUnreach += 1
			beacon(folder, a.at, COLORS.unreach, string.format("can't reach: %.0f sq studs\n%s", a.n * pr.cellArea, a.what:sub(-38)), 18 + math.min(40, a.n))
		end
	end
	for i, at in pr.trapList or {} do
		if i <= 60 then
			beacon(folder, at, COLORS.trap, "player trap: in but not out", 30)
		end
	end
	local fails = 0
	for name, t in pr.targetList or {} do
		if not t.ok then
			fails += 1
			beacon(folder, t.at, COLORS.target, "target " .. name .. " NOT reachable", 60)
		end
	end
	if fails == 0 then
		beacon(folder, o.start, COLORS.ok, "start: every target reached", 25)
	end
	-- monsters: a beast walks with its own jump (MobNav: ledge up to `jump`, cliffs over 12 refused)
	for kind, m in o.mobs or {} do
		local home = m.home or o.start
		local mr = Probe.run({
			center = home, radius = m.radius or 100, start = home, step = o.step or 4,
			stepUp = m.jump or 2.4, dropMax = m.drop or 12, maxSlope = m.maxSlope or 60, headroom = m.height or 4,
			ignore = o.ignore,
		})
		table.insert(lines, string.format("MONSTER %s (jump %.1f) from its home: %s", kind, m.jump or 2.4, mr.summary:match("^[^\n]*")))
		for i, at in mr.trapList or {} do
			if i <= 30 then
				beacon(folder, at, COLORS.mob, kind .. " trap: can enter, can't leave", 24)
			end
		end
	end
	table.insert(lines, 2, string.format("  beacons: %d unreachable areas (>= %d cells), %d player traps, %d target failures | %.1fs",
		nUnreach, minArea, #(pr.trapList or {}), fails, os.clock() - t0))
	local summary = table.concat(lines, "\n")
	-- keep the report with the place so it survives the session
	local dev = game:GetService("ServerStorage"):FindFirstChild("NimbaraDev")
	if dev then
		local reports = dev:FindFirstChild("Reports") or Instance.new("Folder")
		reports.Name = "Reports"
		reports.Parent = dev
		local v = Instance.new("StringValue")
		v.Name = "MapAudit_" .. os.date("!%Y%m%d_%H%M%S")
		v.Value = summary
		v.Parent = reports
	end
	return { summary = summary, player = pr, marks = folder }
end

return Audit
