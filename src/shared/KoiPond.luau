-- KoiPond: koi that live in a pond marker, as real swimming meshes (task 021).
-- Used by MoonveilWonders.client; also runnable in Studio Edit for tests (tools/meshlab/KoiTest).
--
-- Koi are made with MeshRecipes.koi (MeshForge), swim with a travelling body wave whose phase is
-- integrated over time (so speeding up never jumps), turn at a limited rate, bend into their turns,
-- keep apart, and keep to water deep enough for them. Food floats and drifts; nearby koi turn to it,
-- rise and take it with a ripple.
--
--   local pond = KoiPond.new(markerPart, folder)
--   KoiPond.build(pond)                       -- yields: one koi per frame
--   KoiPond.step(pond, dt, now, cameraPos, frame)
--   KoiPond.feed(pond, at)  KoiPond.golden(pond)  KoiPond.clear(pond)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Recipes = require(script.Parent:FindFirstChild("MeshRecipes") or ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("MeshRecipes"))

local rng = Random.new()
local localFolder: Instance = workspace

local VARIETIES = { "kohaku", "sanke", "showa", "kohaku", "tancho", "sanke", "showa", "kohaku" }

---------------------------------------------------------------------------------------- water map
-- the pond's swimmable cells: water at least `minDepth` deep, sampled every 2 studs
local function mapWater(pond)
	local c, R = pond.centre, pond.radius
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	rp.IgnoreWater = true
	-- anything solid standing in the water (dock piles, rocks) blocks its cell
	local solid = RaycastParams.new()
	solid.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { localFolder }
	for _, pl in game:GetService("Players"):GetPlayers() do
		if pl.Character then
			table.insert(ignore, pl.Character)
		end
	end
	solid.FilterDescendantsInstances = ignore
	solid.IgnoreWater = true
	solid.RespectCanCollide = true
	local cells = {}
	local n = 0
	for x = -R, R, 2 do
		for z = -R, R, 2 do
			if x * x + z * z <= R * R then
				local top = Vector3.new(c.X + x, pond.surface + 2, c.Z + z)
				local hit = workspace:Raycast(top, Vector3.new(0, -40, 0), rp)
				local depth = if hit then pond.surface - hit.Position.Y else 0
				-- a 1.6-stud-wide probe, so a koi's body keeps clear of a pile, not just its centre
				local block = workspace:Spherecast(top + Vector3.new(0, 1, 0), 1.6, Vector3.new(0, -(depth + 3), 0), solid)
				if block and block.Instance ~= workspace.Terrain then
					depth = 0
				end
				if depth >= 1.8 then
					cells[(x // 2) .. "," .. (z // 2)] = depth
					n += 1
				end
			end
		end
	end
	pond.cells = cells
	pond.nCells = n
end

local function depthAt(pond, p: Vector3): number
	local x = (p.X - pond.centre.X) // 2
	local z = (p.Z - pond.centre.Z) // 2
	return pond.cells[x .. "," .. z] or 0
end

local function randomSpot(pond): Vector3
	for _ = 1, 30 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * pond.radius
		local p = pond.centre + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if depthAt(pond, p) >= 2.4 then
			return Vector3.new(p.X, pond.surface, p.Z)
		end
	end
	return Vector3.new(pond.centre.X, pond.surface, pond.centre.Z)
end

---------------------------------------------------------------------------------------- koi
local function makeKoi(pond, variety: string, length: number, seed: number)
	local r = Recipes.koi(seed, variety, "swim")
	local b = r.builder
	for i, p in b.P do
		b.P[i] = p * length
	end
	local parts = {}
	for _, spec in r.parts do
		local ok, part, live = pcall(function()
			local o = table.clone(spec[2] or {})
			o.fixed = true
			return b:build(spec[1], o)
		end)
		if ok and part then
			part.Name = "Koi_" .. spec[1]
			part.Parent = localFolder
			table.insert(parts, { part = part, live = live })
		end
	end
	if #parts == 0 then
		return nil
	end
	local pos = randomSpot(pond)
	local k = {
		parts = parts,
		length = length,
		pos = pos,
		depth = rng:NextNumber(0.9, 1.6),
		heading = rng:NextNumber(0, math.pi * 2),
		speed = 0,
		want = rng:NextNumber(1.2, 2.2), -- cruising speed (studs/s)
		phase = rng:NextNumber(0, 10),
		bend = 0,
		target = randomSpot(pond),
		nextThink = 0,
		rise = 0,
		food = nil,
		fullUntil = 0,
		variety = variety,
		frame = rng:NextInteger(0, 2),
	}
	return k
end

local function destroyKoi(k)
	for _, p in k.parts do
		p.part:Destroy()
		pcall(function()
			p.live.mesh:Destroy()
		end)
	end
end

local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- bend the mesh: a travelling wave along the body (bigger toward the tail) plus a curve into the turn
local function pose(k, lodSkip: boolean)
	local amp = k.length * (0.035 + 0.05 * math.clamp(k.speed / 3, 0, 1))
	local bend = k.bend * k.length
	local cf = CFrame.lookAt(k.pos, k.pos + Vector3.new(math.cos(k.heading), 0, math.sin(k.heading)) * Vector3.new(1, 0, 1))
		* CFrame.Angles(0, math.pi / 2, 0)
		* CFrame.Angles(0, 0, math.clamp(-k.bend * 0.4, -0.15, 0.15)) -- a slight roll into the turn
	for _, p in k.parts do
		local live = p.live
		p.part.CFrame = cf * CFrame.new(live.offset)
		if not lodSkip and live.mesh then
			local em = live.mesh
			local rest, us, vids = live.rest, live.u, live.vid
			local ph = k.phase
			for i = 1, #rest do
				local u = us[i]
				local w = (0.12 + 0.88 * u * u)
				local dz = amp * w * math.sin(u * 5.2 - ph) + bend * u * u
				local rp = rest[i]
				em:SetPosition(vids[i], Vector3.new(rp.X - math.abs(dz) * 0.06, rp.Y, rp.Z + dz))
			end
		end
	end
end

local function steer(pond, k, dt: number, now: number)
	-- choose where to go: food first, else wander between spots
	local goal = k.target
	local hungry = now > k.fullUntil
	if k.food and (not k.food.part.Parent or k.food.eaten) then
		k.food = nil
	end
	if hungry and not k.food then
		-- each pellet is claimed by one koi, so two never race nose to nose for the same bite
		local best, bd = nil, 26
		for _, f in pond.food do
			if not f.eaten and (not f.claim or f.claim == k or f.claim.food ~= f) then
				local d = (f.pos - k.pos).Magnitude
				if d < bd then
					best, bd = f, d
				end
			end
		end
		k.food = best
		if best then
			best.claim = k
		end
	end
	if k.food then
		goal = k.food.pos
	elseif now > k.nextThink or (Vector3.new(goal.X - k.pos.X, 0, goal.Z - k.pos.Z)).Magnitude < 2 then
		k.target = randomSpot(pond)
		k.nextThink = now + rng:NextNumber(5, 11)
		k.want = rng:NextNumber(0.9, 2.2)
		goal = k.target
	end
	local to = Vector3.new(goal.X - k.pos.X, 0, goal.Z - k.pos.Z)
	local dist = to.Magnitude
	-- keep apart from the others
	local push = Vector3.zero
	for _, o in pond.koi do
		if o ~= k then
			local d = Vector3.new(k.pos.X - o.pos.X, 0, k.pos.Z - o.pos.Z)
			local room = (k.length + o.length) * 0.6
			local dm = d.Magnitude
			if dm < room then
				local away = if dm > 0.01 then d.Unit else Vector3.new(math.cos(k.phase), 0, math.sin(k.phase))
				push += away * (room - dm) / room
				-- bodies that truly overlap slide apart a little each frame (gently, so it never pops)
				local touch = (k.length + o.length) * 0.32
				if dm < touch then
					local moved = k.pos + away * math.min(touch - dm, 1.2 * dt)
					if depthAt(pond, moved) >= 2 then
						k.pos = moved
					end
					-- and the one behind passes underneath: crowded koi layer by depth, as real ones do
					if k.length < o.length or (k.length == o.length and k.phase < o.phase) then
						k.dive = 0.7
					end
				end
			end
		end
	end
	local desire = (if dist > 0.01 then to.Unit else Vector3.zero) + push * 2.4
	-- look ahead: turn away from shallow water
	local ahead = k.pos + Vector3.new(math.cos(k.heading), 0, math.sin(k.heading)) * (k.length * 1.2 + 1)
	if depthAt(pond, ahead) < 2 then
		local back = Vector3.new(pond.centre.X - k.pos.X, 0, pond.centre.Z - k.pos.Z)
		desire += back.Unit * 1.5
	end
	local wantHeading = if desire.Magnitude > 0.01 then math.atan2(desire.Z, desire.X) else k.heading
	local diff = wrap(wantHeading - k.heading)
	local maxTurn = (0.9 + k.speed * 0.25) * dt
	local turn = math.clamp(diff, -maxTurn, maxTurn)
	k.heading = wrap(k.heading + turn)
	-- body curve follows the turn rate, eased
	local targetBend = math.clamp(turn / math.max(dt, 1e-3) * 0.22, -0.5, 0.5)
	k.bend += (targetBend - k.bend) * math.clamp(dt * 4, 0, 1)
	-- speed: cruise, hurry to food, slow when the goal is close or when turning hard
	local cruise = if k.food then 3.4 else k.want
	if dist < 3 then
		cruise *= math.clamp(dist / 3, 0.25, 1)
	end
	cruise *= 1 - math.clamp(math.abs(diff) / math.pi, 0, 0.6)
	k.speed += (cruise - k.speed) * math.clamp(dt * 1.6, 0, 1)
	local move = Vector3.new(math.cos(k.heading), 0, math.sin(k.heading)) * k.speed * dt
	local nextPos = k.pos + move
	if depthAt(pond, nextPos) >= 1.8 then
		k.pos = nextPos
	else
		k.speed *= 0.5
	end
	-- depth: cruise a little under the surface, rise to take food
	k.dive = math.max(0, (k.dive or 0) - dt * 0.35)
	local wantDepth = if k.food and dist < 2.5 then 0.25 else math.min((k.depthPref or 1.2) + k.dive, depthAt(pond, k.pos) - 0.9)
	k.depth += (wantDepth - k.depth) * math.clamp(dt * 1.5, 0, 1)
	k.pos = Vector3.new(k.pos.X, pond.surface - k.depth, k.pos.Z)
	-- the tail beats faster when swimming harder; phase is integrated, so it never jumps
	k.phase += dt * (2.2 + k.speed * 2.4)
	-- eat
	if k.food and dist < 1.2 + k.length * 0.25 and not k.food.eaten then
		k.food.eaten = true
		pond.gulp(k.food.pos)
		k.food.part:Destroy()
		k.food = nil
		k.fullUntil = now + rng:NextNumber(2.5, 5)
		k.depthPref = rng:NextNumber(0.9, 1.6)
	end
end

---------------------------------------------------------------------------------------- food, ripples
local function ripple(at: Vector3, size: number)
	local p = Instance.new("Part")
	p.Name = "Ripple"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.05, 0.6, 0.6)
	p.CFrame = CFrame.new(at.X, at.Y + 0.04, at.Z) * CFrame.Angles(0, 0, math.pi / 2)
	p.Material = Enum.Material.Glass
	p.Color = Color3.fromRGB(220, 236, 250)
	p.Transparency = 0.55
	p.Parent = localFolder
	local t = TweenService:Create(p, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.05, size, size), Transparency = 1 })
	t:Play()
	t.Completed:Once(function()
		p:Destroy()
	end)
end

local function throwFood(pond, at: Vector3)
	for i = 1, 6 do
		local spot = at + Vector3.new(rng:NextNumber(-1.6, 1.6), 0, rng:NextNumber(-1.6, 1.6))
		local p = Instance.new("Part")
		p.Name = "Food"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * 0.22
		p.Color = Color3.fromRGB(196, 146, 84)
		p.Material = Enum.Material.Sand
		p.Position = Vector3.new(spot.X, pond.surface + 0.05, spot.Z)
		p.Parent = localFolder
		local f = { part = p, pos = p.Position, born = os.clock(), drift = Vector3.new(rng:NextNumber(-0.15, 0.15), 0, rng:NextNumber(-0.15, 0.15)) }
		table.insert(pond.food, f)
		task.delay(i * 0.05, ripple, p.Position, 2.2)
	end
end

---------------------------------------------------------------------------------------- pond lifecycle
local function startPond(marker: BasePart, folder: Instance?)
	localFolder = folder or localFolder
	local pond = {
		marker = marker,
		centre = marker.Position,
		surface = marker:GetAttribute("SurfaceY") or marker.Position.Y,
		radius = marker:GetAttribute("Radius") or 18,
		count = marker:GetAttribute("Count") or 6,
		koi = {},
		food = {},
		built = false,
	}
	pond.gulp = function(at: Vector3)
		ripple(at, 3.2)
	end
	return pond
end

local function buildPond(pond)
	if pond.building or pond.built then
		return
	end
	pond.building = true
	if not pond.cells then
		mapWater(pond)
	end
	for i = 1, pond.count do
		if pond.cleared then
			break
		end
		local k = makeKoi(pond, VARIETIES[(i - 1) % #VARIETIES + 1], rng:NextNumber(2.6, 3.8), i * 7 + 3)
		if k then
			table.insert(pond.koi, k)
			pose(k, false)
		end
		task.wait() -- one koi per frame
	end
	pond.built = not pond.cleared
	pond.building = false
end

local function clearPond(pond)
	for _, k in pond.koi do
		destroyKoi(k)
	end
	for _, f in pond.food do
		f.part:Destroy()
	end
	pond.koi, pond.food = {}, {}
	pond.built = false
end

local function golden(pond)
	if pond.golden then
		return
	end
	local k = makeKoi(pond, "ogon", 4.6, 99)
	if not k then
		return
	end
	k.want = 1.1
	k.depthPref = 0.6
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 214, 130)
	light.Range = 9
	light.Brightness = 0.6
	light.Parent = k.parts[1].part
	table.insert(pond.koi, k)
	pond.golden = k
	ripple(k.pos, 6)
	-- it stays a minute, then sinks away
	task.delay(60, function()
		local i = table.find(pond.koi, k)
		if i then
			table.remove(pond.koi, i)
			destroyKoi(k)
		end
		pond.golden = nil
	end)
end

local function step(pond, dt: number, now: number, cam: Vector3, frame: number)
	-- food drifts and soaks after a while
	for i = #pond.food, 1, -1 do
		local f = pond.food[i]
		if f.eaten or not f.part.Parent or now - f.born > 25 then
			if f.part.Parent then
				f.part:Destroy()
			end
			table.remove(pond.food, i)
		else
			f.pos += f.drift * dt
			f.part.Position = f.pos + Vector3.new(0, 0.03 * math.sin(now * 2 + i), 0)
		end
	end
	for _, k in pond.koi do
		steer(pond, k, dt, now)
		-- body bend by distance (2026-12-28 perf pass: per-vertex bending every frame cost ~5 ms): every 2nd
		-- frame close by, every 4th mid-range, none far away; the swim position still moves every frame
		local kd = (cam - k.pos).Magnitude
		local every = if kd < 35 then 2 elseif kd < 80 then 4 else 0
		pose(k, every == 0 or (frame + k.frame) % every ~= 0)
	end
end

return {
	new = startPond,
	build = buildPond,
	clear = clearPond,
	feed = throwFood,
	golden = golden,
	step = step,
	depthAt = depthAt,
}
