-- KoiTest: runs a koi pond in Studio Edit on a simulated clock and measures it (task 021).
--   local r = require(NimbaraDev.KoiTest).run({ seconds = 60, feedAt = { 10, 30 } })
-- Checks: no koi jumps more than its speed allows in a step (smooth), every koi stays over water deep
-- enough, they keep apart, they turn at sane rates, and food gets eaten. Leaves the koi in
-- workspace.KoiTestFolder (posed at the end) for SceneDump/meshview; KoiTest.clear() removes them.

local KoiTest = {}

function KoiTest.clear()
	local f = workspace:FindFirstChild("KoiTestFolder")
	if f then
		f:Destroy()
	end
end

function KoiTest.run(o)
	o = o or {}
	KoiTest.clear()
	local folder = Instance.new("Folder")
	folder.Name = "KoiTestFolder"
	folder.Parent = workspace
	local KoiPond = require(o.module)
	local marker = o.marker
	local pond = KoiPond.new(marker, folder)
	KoiPond.build(pond)
	local dt = 1 / 30
	local now = 1000
	local cam = o.camera or (pond.centre + Vector3.new(0, 20, -30))
	local stats = { maxStep = 0, maxStepRatio = 0, minGap = math.huge, shallow = 0, maxTurn = 0, eaten = 0, fed = 0, samples = 0, maxDepthJump = 0 }
	local prev = {}
	local feeds = {}
	for _, t in o.feedAt or {} do
		feeds[math.floor(t / dt)] = true
	end
	local frames = math.floor((o.seconds or 60) / dt)
	local feedPoint = o.feedPoint
	for f = 1, frames do
		now += dt
		if feeds[f] and feedPoint then
			KoiPond.feed(pond, feedPoint)
			stats.fed += 6
		end
		local before = #pond.food
		KoiPond.step(pond, dt, now, cam, f)
		for _, k in pond.koi do
			local p = prev[k]
			if p then
				local step = (Vector3.new(k.pos.X, 0, k.pos.Z) - Vector3.new(p.pos.X, 0, p.pos.Z)).Magnitude
				stats.maxStep = math.max(stats.maxStep, step)
				stats.maxStepRatio = math.max(stats.maxStepRatio, step / (math.max(k.speed, 0.5) * dt))
				local dh = math.abs((k.heading - p.heading + math.pi) % (2 * math.pi) - math.pi)
				stats.maxTurn = math.max(stats.maxTurn, dh / dt)
				stats.maxDepthJump = math.max(stats.maxDepthJump, math.abs(k.pos.Y - p.y))
			end
			prev[k] = { pos = k.pos, heading = k.heading, y = k.pos.Y }
			if KoiPond.depthAt(pond, k.pos) < 1.8 then
				stats.shallow += 1
			end
			stats.samples += 1
			for _, o2 in pond.koi do
				if o2 ~= k then
					stats.minGap = math.min(stats.minGap, (Vector3.new(k.pos.X, 0, k.pos.Z) - Vector3.new(o2.pos.X, 0, o2.pos.Z)).Magnitude - (k.length + o2.length) * 0.25)
				end
			end
		end
		local eatenNow = 0
		for _, fd in pond.food do
			if fd.eaten then
				eatenNow += 1
			end
		end
		if #pond.food < before then
			stats.eaten += before - #pond.food
		end
		if f % 60 == 0 then
			task.wait()
		end
	end
	stats.koi = #pond.koi
	stats.left = #pond.food
	stats.cells = pond.nCells
	return string.format(
		"koi %d (water cells %d) | max step %.3f studs (%.2fx speed*dt) | max turn %.0f deg/s | max depth change/step %.3f | closest bodies %.2f | in shallow %d of %d samples | food %d thrown, %d gone, %d left",
		stats.koi, stats.cells or 0, stats.maxStep, stats.maxStepRatio, math.deg(stats.maxTurn), stats.maxDepthJump, stats.minGap, stats.shallow, stats.samples, stats.fed, stats.eaten, stats.left
	), pond
end

return KoiTest
