-- Fix-Moonveil-Ground: run once in Studio (Edit mode) after the island is installed. Safe to re-run:
-- it rebuilds Workspace.MoonveilSanctuary.Safety from scratch and only lowers plants that float.
--  1. Plants: flowers, grass tufts and meadow grass whose whole base hangs above the ground are
--     lowered onto it (each plant moves as one piece; nothing is resized or deleted).
--  2. Holes: the lake and the two streams have no bed under the middle of the water, and a few small
--     gaps lead straight through the island. Each gap gets an invisible floor (the lake's sits 3 studs
--     under the water, so you wade).
--  3. Rim: an invisible wall just outside the outermost rock all the way round, so nobody climbs or
--     walks off the island.
-- Afterwards the client script MoonveilSafety stops steep climbing and frees anyone wedged in rocks.
local mv = workspace:FindFirstChild("MoonveilSanctuary")
assert(mv, "Install the island first")
local ORIGIN = Vector3.new(1480, 184.954, -990.5)

local old = mv:FindFirstChild("Safety")
if old then
	old:Destroy()
end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { mv }
rp.RespectCanCollide = true

local report = {}

---------------------------------------------------------------- 1. floating plants
-- Each plant (a meadow-grass clump, a flower and its leaves, a grass tuft) is laid onto the ground
-- under it: tilted to the slope (at most 40 degrees) and set down so its base sits just inside the
-- ground. Only plants with an edge hanging more than 0.6 studs in the air are touched.
local PLANTS = { "^(Flora%d+)", "^(G%d_%d+)", "^(R%d_%d+)", "^MeadowGrass", "^Starflower" }
local units = {}
for _, p in mv:GetDescendants() do
	if p:IsA("MeshPart") and not p.CanCollide then
		for _, pat in PLANTS do
			local key = p.Name:match(pat)
			if key then
				if key == p.Name or not p.Name:find("%d_") then
					key = p -- one mesh is one plant
				end
				units[key] = units[key] or {}
				table.insert(units[key], p)
				break
			end
		end
	end
end
local MAX_TILT = math.cos(math.rad(40))
local function footprint(parts)
	local minB = math.huge
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in parts do
		minB = math.min(minB, p.Position.Y - p.Size.Y / 2)
		lo = lo:Min(p.Position - p.Size / 2)
		hi = hi:Max(p.Position + p.Size / 2)
	end
	return minB, (lo + hi) / 2, (hi - lo) / 2.2
end
local function groundAt(x, z, fromY)
	return workspace:Raycast(Vector3.new(x, fromY + 8, z), Vector3.new(0, -40, 0), rp)
end
local laid, n = 0, 0
for _, parts in (if mv:GetAttribute("PlantsLaid") then {} else units) do
	local minB, c, w = footprint(parts)
	local corners = {}
	local worst = -math.huge
	for _, o in { Vector3.new(w.X, 0, w.Z), Vector3.new(-w.X, 0, w.Z), Vector3.new(-w.X, 0, -w.Z), Vector3.new(w.X, 0, -w.Z) } do
		local r = groundAt(c.X + o.X, c.Z + o.Z, minB)
		if r then
			table.insert(corners, r.Position)
			worst = math.max(worst, minB - r.Position.Y)
		end
	end
	local mid = groundAt(c.X, c.Z, minB)
	if #corners == 4 and mid and worst > 0.6 then
		local nrm = (corners[1] - corners[3]):Cross(corners[2] - corners[4])
		if nrm.Y < 0 then
			nrm = -nrm
		end
		nrm = nrm.Unit
		if nrm.Y < MAX_TILT then
			-- steeper than the limit: lean as far as allowed toward the slope
			local flat = Vector3.new(nrm.X, 0, nrm.Z).Unit
			nrm = (Vector3.yAxis * MAX_TILT + flat * math.sqrt(1 - MAX_TILT ^ 2)).Unit
		end
		local groundY = mid.Position.Y
		local base = CFrame.new(c.X, minB, c.Z)
		local target = CFrame.new(c.X, groundY - 0.35, c.Z) * CFrame.fromRotationBetweenVectors(Vector3.yAxis, nrm)
		for _, p in parts do
			p.CFrame = target * base:ToObjectSpace(p.CFrame)
		end
		laid += 1
	end
	n += 1
	if n % 300 == 0 then
		task.wait()
	end
end
mv:SetAttribute("PlantsLaid", true) -- tilting is done once; a re-run only rebuilds Safety
table.insert(report, ("plants laid onto the ground: %d of %d"):format(laid, n))

---------------------------------------------------------------- shared: ground map
local cf, size = mv:GetBoundingBox()
local box0 = cf.Position - size / 2
local topY = cf.Position.Y + size.Y / 2 + 10
local STEP = 8
local NX, NZ = math.floor(size.X / STEP), math.floor(size.Z / STEP)
local ground = {} -- [iz][ix] = height or false
for iz = 0, NZ do
	local row = {}
	for ix = 0, NX do
		local r = workspace:Raycast(Vector3.new(box0.X + ix * STEP, topY, box0.Z + iz * STEP), Vector3.new(0, -size.Y - 20, 0), rp)
		row[ix] = r and r.Position.Y or false
	end
	ground[iz] = row
	if iz % 6 == 0 then
		task.wait()
	end
end
local function at(ix, iz)
	local row = ground[iz]
	return row and row[ix]
end

local safety = Instance.new("Folder")
safety.Name = "Safety"
local function block(name: string, cframe: CFrame, s: Vector3)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Size = s
	p.CFrame = cframe
	p:SetAttribute("MoonveilSafety", true)
	p.Parent = safety
	return p
end

---------------------------------------------------------------- 2. holes
local LAKE_Y = 184.38
local lake = mv:FindFirstChild("Lake", true)
local function inLake(x, z)
	if not lake then
		return false
	end
	local d = Vector3.new(x, 0, z) - Vector3.new(lake.Position.X, 0, lake.Position.Z)
	return math.abs(d.X) <= lake.Size.X / 2 and math.abs(d.Z) <= lake.Size.Z / 2
end
-- a void cell is a hole if ground lies within REACH cells on all four sides
local REACH = 14
local function enclosed(ix, iz)
	for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local found = false
		for k = 1, REACH do
			if at(ix + d[1] * k, iz + d[2] * k) then
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end
local fill = {} -- [iz][ix] = floor top
local holes = 0
for iz = 0, NZ do
	for ix = 0, NX do
		local x, z = box0.X + ix * STEP, box0.Z + iz * STEP
		-- gaps with ground all round (the lake gets its own finer pass below)
		if at(ix, iz) == false and not inLake(x, z) and enclosed(ix, iz) then
			local top
			do
				-- the lowest ground around it, so the patch never sticks up out of a stream bed
				local lowest = math.huge
				for dz = -3, 3 do
					for dx = -3, 3 do
						local h = at(ix + dx, iz + dz)
						if h then
							lowest = math.min(lowest, h)
						end
					end
				end
				top = if lowest < math.huge then lowest - 0.5 else nil
			end
			if top then
				fill[iz] = fill[iz] or {}
				fill[iz][ix] = math.floor(top * 2 + 0.5) / 2
				holes += 1
			end
		end
	end
end
-- merge runs along each row into strips
local strips = 0
for iz, row in fill do
	local ix = 0
	while ix <= NX do
		local top = row[ix]
		if top then
			local s = ix
			while row[ix + 1] == top do
				ix += 1
			end
			local len = (ix - s + 1) * STEP + 2
			local cx = box0.X + (s + ix) / 2 * STEP
			block("Bed", CFrame.new(cx, top - 2, box0.Z + iz * STEP), Vector3.new(len, 4, STEP + 2))
			strips += 1
		end
		ix += 1
	end
end
table.insert(report, ("holes filled: %d cells in %d invisible floor strips"):format(holes, strips))

-- The lake: an invisible floor 3 studs under every bit of water surface. (The lake-bottom mesh's
-- collision has small irregular gaps, so checking for holes spot by spot misses some.) Where the
-- real bottom is shallower, the floor is simply buried under it.
if lake then
	local wasQ = lake.CanQuery
	lake.CanQuery = true
	local rpw = RaycastParams.new()
	rpw.FilterType = Enum.RaycastFilterType.Include
	rpw.FilterDescendantsInstances = { lake }
	rpw.RespectCanCollide = false
	local WSTEP = 4
	local hx, hz = lake.Size.X / 2 + 4, lake.Size.Z / 2 + 4
	local x0, z0 = lake.Position.X - hx, lake.Position.Z - hz
	local nx = math.floor(2 * hx / WSTEP)
	local lakeStrips = 0
	for iz = 0, math.floor(2 * hz / WSTEP) do
		local z = z0 + iz * WSTEP
		local runStart
		for ix = 0, nx + 1 do
			local x = x0 + ix * WSTEP
			local wet = ix <= nx and workspace:Raycast(Vector3.new(x, LAKE_Y + 20, z), Vector3.new(0, -40, 0), rpw) ~= nil
			if wet and not runStart then
				runStart = ix
			elseif not wet and runStart then
				-- reaches 3 studs past the water's edge on each side so no sliver is left at the shore
				local len = (ix - runStart) * WSTEP + 6
				block("Bed", CFrame.new(x0 + (runStart + ix - 1) / 2 * WSTEP, LAKE_Y - 5, z), Vector3.new(len, 4, WSTEP + 2))
				lakeStrips += 1
				runStart = nil
			end
		end
		if iz % 8 == 0 then
			task.wait()
		end
	end
	lake.CanQuery = wasQ
	table.insert(report, ("lake bed: %d invisible strips"):format(lakeStrips))
end

-- The two streams: same idea, but their surface runs downhill, so each floor strip follows the water
-- height where it is (2.5 studs under it).
do
	local streams = {}
	for _, p in mv:GetDescendants() do
		if p:IsA("MeshPart") and p.Name:match("^Run%d_Stream") then
			table.insert(streams, p)
		end
	end
	local rpw = RaycastParams.new()
	rpw.FilterType = Enum.RaycastFilterType.Include
	rpw.FilterDescendantsInstances = streams
	rpw.RespectCanCollide = false
	for _, st in streams do
		st.CanQuery = true
	end
	local SSTEP = 4
	local streamStrips = 0
	local function strip(xa, xb, z, top)
		block("StreamBed", CFrame.new((xa + xb) / 2, top - 1, z), Vector3.new(xb - xa + SSTEP + 4, 2, SSTEP + 2))
		streamStrips += 1
	end
	for _, st in streams do
		for z = st.Position.Z - st.Size.Z / 2, st.Position.Z + st.Size.Z / 2, SSTEP do
			local runA, runB, runTop
			for x = st.Position.X - st.Size.X / 2, st.Position.X + st.Size.X / 2 + SSTEP, SSTEP do
				local w = workspace:Raycast(Vector3.new(x, st.Position.Y + st.Size.Y, z), Vector3.new(0, -st.Size.Y * 2 - 10, 0), rpw)
				local top = w and math.floor((w.Position.Y - 2.5) * 2 + 0.5) / 2
				if top and runTop and math.abs(top - runTop) <= 0.5 then
					runB = x
				else
					if runTop then
						strip(runA, runB, z, runTop)
					end
					runA, runB, runTop = x, x, top
				end
			end
			if runTop then
				strip(runA, runB, z, runTop)
			end
			task.wait()
		end
	end
	for _, st in streams do
		st.CanQuery = false
	end
	table.insert(report, ("stream beds: %d invisible strips"):format(streamStrips))
end

---------------------------------------------------------------- 3. rim wall
local ANGLES = 180
local rim = {}
for i = 0, ANGLES - 1 do
	local a = i / ANGLES * 2 * math.pi
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local last, lowG, highG = nil, math.huge, -math.huge
	for r = 60, 1100, 4 do
		local q = ORIGIN + dir * r
		local h = workspace:Raycast(Vector3.new(q.X, topY, q.Z), Vector3.new(0, -size.Y - 20, 0), rp)
		if h then
			last = r
			if r > 0 then
				lowG = math.min(lowG, h.Position.Y)
				highG = math.max(highG, h.Position.Y)
			end
		end
	end
	rim[i] = { r = (last or 600) + 4, dir = dir, low = lowG, high = highG }
	if i % 10 == 0 then
		task.wait()
	end
end
local walls = 0
for i = 0, ANGLES - 1 do
	local p1, p2 = rim[i], rim[(i + 1) % ANGLES]
	local a = ORIGIN + p1.dir * p1.r
	local b = ORIGIN + p2.dir * p2.r
	local bottom = math.min(p1.low, p2.low) - 30
	local top = math.max(p1.high, p2.high) + 70
	local mid = (a + b) / 2
	local len = (Vector3.new(b.X, 0, b.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude + 3
	local cfw = CFrame.lookAt(Vector3.new(mid.X, (bottom + top) / 2, mid.Z), Vector3.new(b.X, (bottom + top) / 2, b.Z))
	block("Rim", cfw, Vector3.new(4, top - bottom, len))
	walls += 1
end
table.insert(report, ("rim wall: %d invisible segments"):format(walls))

safety.Parent = mv
return table.concat(report, "\n")
