-- TerrainProbe: what can a player actually walk on, reach and get back from? (task 019)
--
-- Casts a grid of rays over an island (terrain + every collidable part) and keeps up to `layers` surfaces per
-- column (roof, floor under it, ground under a bridge...). A surface is standable when it is flat enough
-- (`maxSlope`) and has `headroom` studs clear above it. Then it floods from a start point with humanoid step rules:
-- up at most `stepUp` studs per cell, down at most `dropMax` (a fall you'd take on purpose). A second flood
-- backwards finds traps: reachable cells you can't walk back out of.
--
--   local Probe = require(folder.TerrainProbe)
--   local r = Probe.run({ center = v3, radius = 400, start = v3, targets = { name = v3 } })
--   print(r.summary)     -- counts, reachable %, unreachable areas, traps, target checks
--   r.dump               -- topview.py V3 dump: green reachable, orange unreachable, red trap, grey steep/roof,
--                        -- blue water, yellow start; a column shows its lowest reachable surface if it has one

local Probe = {}

function Probe.run(o)
	local step = o.step or 4
	local stepUp = o.stepUp or 2.5
	local dropMax = o.dropMax or 10
	local maxSlope = o.maxSlope or 46 -- MoonveilSafety's CLIMB_LIMIT: steeper ground can't hold a player up
	local headroom = o.headroom or 5
	local maxLayers = o.layers or 3
	local minNy = math.cos(math.rad(maxSlope))
	-- on continuous terrain a humanoid walks up any slope under the limit, so a cell may rise this much
	local slopeRise = step * math.tan(math.rad(maxSlope))
	local R = o.radius
	local c = o.center
	local n = math.floor(R * 2 / step)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = o.ignore or {}
	params.RespectCanCollide = true
	params.IgnoreWater = false
	local cols = {} -- key(i,k) -> list of surfaces, top first
	local function key(i, k)
		return i * 100000 + k
	end
	local counts = { walk = 0, steep = 0, water = 0, none = 0, covered = 0 }
	for i = 0, n - 1 do
		for k = 0, n - 1 do
			local x, z = c.X - R + (i + 0.5) * step, c.Z - R + (k + 0.5) * step
			local list = {}
			local top = c.Y + 300
			for _ = 1, maxLayers do
				local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -(top - (c.Y - 400)), 0), params)
				if not hit then
					break
				end
				local isWater = hit.Material == Enum.Material.Water
				local s = { y = hit.Position.Y, ny = hit.Normal.Y, water = isWater, inst = hit.Instance, terrain = hit.Instance:IsA("Terrain") }
				local above = list[#list]
				s.room = if above then above.y - s.y else math.huge
				if isWater then
					s.kind = "water"
				elseif hit.Normal.Y >= minNy and s.room >= headroom then
					s.kind = "walk"
				elseif hit.Normal.Y >= minNy then
					s.kind = "covered"
				else
					s.kind = "steep"
				end
				table.insert(list, s)
				if isWater or hit.Instance:IsA("Terrain") then
					break -- terrain is solid below its surface; water hides only the bed
				end
				-- a ray that starts inside a part does not hit it, so the next cast from just under this
				-- surface finds the next surface below (the floor under a roof, the ground under a bridge)
				top = hit.Position.Y - 0.05
				if top < c.Y - 390 then
					break
				end
			end
			if #list == 0 then
				counts.none += 1
			else
				for _, s in list do
					counts[s.kind] += 1
				end
				cols[key(i, k)] = list
			end
		end
		if i % 6 == 0 then
			task.wait()
		end
	end
	local function node(kk, l)
		return kk * 4 + l
	end
	local function passable(s)
		return s and (s.kind == "walk" or s.kind == "water")
	end
	local dirs = { 100000, -100000, 1, -1 }
	local function flood(start, forward)
		local seen = { [start] = true }
		local q, head = { start }, 1
		while head <= #q do
			local cur = q[head]
			head += 1
			local kk, l = cur // 4, cur % 4
			local a = cols[kk][l]
			for _, d in dirs do
				local list = cols[kk + d]
				if list then
					for bl, b in list do
						local nb = node(kk + d, bl)
						if not seen[nb] and passable(b) then
							local dy = if forward then b.y - a.y else a.y - b.y
							local up = if a.terrain and b.terrain then math.max(stepUp, slopeRise) else stepUp
							if dy <= up and dy >= -dropMax then
								seen[nb] = true
								table.insert(q, nb)
							end
						end
					end
				end
			end
		end
		return seen
	end
	-- start: the standable surface nearest the start point's height
	local si = math.floor((o.start.X - (c.X - R)) / step)
	local sk = math.floor((o.start.Z - (c.Z - R)) / step)
	local startNode
	do
		local list = cols[key(si, sk)] or {}
		local best = math.huge
		for l, s in list do
			if passable(s) and math.abs(s.y - o.start.Y) < best then
				best, startNode = math.abs(s.y - o.start.Y), node(key(si, sk), l)
			end
		end
	end
	if not startNode then
		return { summary = "start point is not on a standable surface", dump = "", reachPct = 0, traps = 0 }
	end
	local reach = flood(startNode, true)
	local back = flood(startNode, false)
	local nWalk, nReach, traps, unreach = 0, 0, {}, {}
	for kk, list in cols do
		for l, s in list do
			if s.kind == "walk" then
				nWalk += 1
				local nd = node(kk, l)
				if reach[nd] then
					nReach += 1
					if not back[nd] then
						table.insert(traps, nd)
					end
				else
					table.insert(unreach, nd)
				end
			end
		end
	end
	-- group unreachable surfaces into areas (4-neighbours on the same or a near height)
	local uset, areaOf, areas = {}, {}, {}
	for _, nd in unreach do
		uset[nd] = true
	end
	for _, nd in unreach do
		if not areaOf[nd] then
			local area = { n = 0, sx = 0, sz = 0, maxY = -math.huge, inst = {} }
			local q = { nd }
			areaOf[nd] = area
			while #q > 0 do
				local cur = table.remove(q)
				local kk, l = cur // 4, cur % 4
				local i, k = kk // 100000, kk % 100000
				local s = cols[kk][l]
				area.n += 1
				area.sx += c.X - R + (i + 0.5) * step
				area.sz += c.Z - R + (k + 0.5) * step
				area.maxY = math.max(area.maxY, s.y)
				local nm = if s.inst:IsA("Terrain") then "terrain" else s.inst:GetFullName():gsub("^Workspace%.", "")
				area.inst[nm] = (area.inst[nm] or 0) + 1
				for _, d in dirs do
					for nl = 1, maxLayers do
						local nb = node(kk + d, nl)
						if uset[nb] and not areaOf[nb] and math.abs(cols[kk + d][nl].y - s.y) < 6 then
							areaOf[nb] = area
							table.insert(q, nb)
						end
					end
				end
			end
			table.insert(areas, area)
		end
	end
	table.sort(areas, function(a, b)
		return a.n > b.n
	end)
	local lines = {
		string.format(
			"surfaces: standable %d, steep %d, covered %d, water %d, empty columns %d | reachable %d (%.1f%% of standable) | traps %d | unreachable %d in %d areas",
			counts.walk, counts.steep, counts.covered, counts.water, counts.none, nReach, nReach / math.max(1, nWalk) * 100, #traps, #unreach, #areas
		),
	}
	for i = 1, math.min(o.listAreas or 8, #areas) do
		local a = areas[i]
		local top, best = "", 0
		for nm, cnt in a.inst do
			if cnt > best then
				top, best = nm, cnt
			end
		end
		table.insert(lines, string.format("  unreachable %d: %d cells (%.0f sq studs) at (%.0f, %.0f), top y %.1f, mostly %s", i, a.n, a.n * step * step, a.sx / a.n - c.X, a.sz / a.n - c.Z, a.maxY - c.Y, top))
	end
	local trapSpots = {}
	for idx, nd in traps do
		if idx > 6 then
			break
		end
		local kk = nd // 4
		local i, k = kk // 100000, kk % 100000
		table.insert(trapSpots, string.format("(%.0f, %.0f)", (i + 0.5) * step - R, (k + 0.5) * step - R))
	end
	if #traps > 0 then
		table.insert(lines, "  traps at " .. table.concat(trapSpots, " "))
	end
	local targetFails = 0
	for name, p in o.targets or {} do
		local ti = math.floor((p.X - (c.X - R)) / step)
		local tk = math.floor((p.Z - (c.Z - R)) / step)
		local ok = false
		for di = -2, 2 do
			for dk = -2, 2 do
				for l = 1, maxLayers do
					if reach[node(key(ti + di, tk + dk), l)] then
						ok = true
					end
				end
			end
		end
		if not ok then
			targetFails += 1
		end
		table.insert(lines, string.format("  target %-12s %s", name, if ok then "reachable" else "NOT REACHABLE"))
	end
	-- topview dump: V3 with colour names, heights relative to the centre
	local A = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
	local names = { "#120,200,120", "#235,150,60", "#230,60,60", "#140,140,150", "#70,130,200", "#250,250,120" }
	local trapSet = {}
	for _, nd in traps do
		trapSet[nd] = true
	end
	local rows = {}
	local every = o.dumpEvery or 2
	for k = 0, n - 1, every do
		local row = {}
		for i = 0, n - 1, every do
			local kk = key(i, k)
			local list = cols[kk]
			if not list then
				row[#row + 1] = "..."
			else
				local s, l = list[1], 1
				for bl = #list, 1, -1 do
					if reach[node(kk, bl)] then
						s, l = list[bl], bl
						break
					end
				end
				local nd = node(kk, l)
				local idx = if s.kind == "water" then 5 elseif s.kind ~= "walk" then 4 elseif trapSet[nd] then 3 elseif reach[nd] then 1 else 2
				if math.abs(i - si) <= every and math.abs(k - sk) <= every then
					idx = 6
				end
				local q = math.clamp(math.floor((s.y - c.Y + 12) / 0.75 + 0.5), 0, 63) + 1
				row[#row + 1] = A:sub(q, q) .. "0" .. A:sub(idx, idx)
			end
		end
		rows[#rows + 1] = table.concat(row)
	end
	local trapList = {}
	for _, nd in traps do
		local kk, l = nd // 4, nd % 4
		local i, k = kk // 100000, kk % 100000
		table.insert(trapList, Vector3.new(c.X - R + (i + 0.5) * step, cols[kk][l].y, c.Z - R + (k + 0.5) * step))
	end
	for _, a in areas do
		a.at = Vector3.new(a.sx / a.n, a.maxY, a.sz / a.n)
		a.what = ""
		local best = 0
		for nm, cnt in a.inst do
			if cnt > best then
				a.what, best = nm, cnt
			end
		end
	end
	local targetList = {}
	for name, p in o.targets or {} do
		local ti = math.floor((p.X - (c.X - R)) / step)
		local tk = math.floor((p.Z - (c.Z - R)) / step)
		local ok = false
		for di = -2, 2 do
			for dk = -2, 2 do
				for l = 1, maxLayers do
					if reach[node(key(ti + di, tk + dk), l)] then
						ok = true
					end
				end
			end
		end
		targetList[name] = { at = p, ok = ok }
	end
	return {
		trapList = trapList,
		targetList = targetList,
		cellArea = step * step,
		summary = table.concat(lines, "\n"),
		dump = "V3 " .. table.concat(names, " ") .. "\n" .. table.concat(rows, "\n"),
		reachPct = nReach / math.max(1, nWalk) * 100,
		traps = #traps,
		targetFails = targetFails,
		areas = areas,
	}
end

return Probe
