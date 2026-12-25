-- MoonveilHabitat: picks fresh, supported spawn sites for Moonveil's surface encounters.
--
-- Habitat.pick(opts) -> { Vector3 }? (the leader's site first, then the pack's two flankers)
--   opts.island    the island model (its structures block sites and line of sight)
--   opts.centre    the district's centre (world), opts.spread its radius
--   opts.ring      optional { min, max } distance band from the centre (a lake shore)
--   opts.inside    (Vector3) -> boolean: on the island at all
--   opts.avoid     optional { { at = Vector3, r = number } }: keep clear of these (arrival, shrine, Moonwell)
--   opts.pack      true for a pack of three
--   opts.radius    the monster's body radius
--   opts.key       an id for this encounter (keeps two encounters 95 studs apart)
-- A site is gentle Terrain (never water, never a part: trees, bridges and stones are not ground), clear of
-- walls all round, with room overhead, at least two walkable exits, out of reach of players and out of their
-- sight within 150 studs.
local Habitat = {}
local random = Random.new()
local occupied = {}

function Habitat.pick(opts)
	local island, radius = opts.island, opts.radius
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { island, workspace.Terrain }
	p.RespectCanCollide = true
	local function floor(x, z)
		local h = workspace:Raycast(Vector3.new(x, opts.centre.Y + 300, z), Vector3.new(0, -500, 0), p)
		if not h or h.Instance ~= workspace.Terrain or h.Normal.Y < 0.82 or h.Material == Enum.Material.Water then
			return
		end
		return h.Position
	end
	local function clear(q)
		for j = 1, 8 do
			local a = j * math.pi / 4
			local d = Vector3.new(math.cos(a), 0, math.sin(a)) * (radius + 1)
			local f = floor(q.X + d.X, q.Z + d.Z)
			if not f or math.abs(f.Y - q.Y) > 1.6 or workspace:Raycast(q + Vector3.yAxis * 2, d, p) then
				return false
			end
		end
		return not workspace:Raycast(q + Vector3.yAxis * 0.3, Vector3.yAxis * 7, p)
	end
	for _ = 1, 96 do
		local a = random:NextNumber(0, 2 * math.pi)
		local lo, hi = 0, opts.spread
		if opts.ring then
			lo, hi = opts.ring[1], opts.ring[2]
		end
		local r = math.sqrt(random:NextNumber(lo * lo, hi * hi)) -- even over the disc or band
		local x, z = opts.centre.X + math.cos(a) * r, opts.centre.Z + math.sin(a) * r
		local q = floor(x, z)
		if not q or not opts.inside(q) then
			continue
		end
		local ok = true
		for _, keep in opts.avoid or {} do
			if ((keep.at - q) * Vector3.new(1, 0, 1)).Magnitude < keep.r then
				ok = false
				break
			end
		end
		for key, last in occupied do
			if key ~= opts.key and (last - q).Magnitude < 95 then
				ok = false
				break
			end
		end
		for _, pl in game.Players:GetPlayers() do
			local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - q).Magnitude < 55 then
				ok = false
				break
			end
			-- spawn out of sight: no pack appears in front of a player within 150 studs with a clear view of it
			if root and (root.Position - q).Magnitude < 150 then
				local to = q + Vector3.yAxis * 3 - root.Position
				if root.CFrame.LookVector:Dot(to.Unit) > -0.2 and not workspace:Raycast(root.Position, to, p) then
					ok = false
					break
				end
			end
		end
		if not ok or not clear(q) then
			continue
		end
		local sites = { q }
		if opts.pack then
			for _, dx in { -6, 6 } do
				local f = floor(x + dx, z + 5)
				if not f or math.abs(f.Y - q.Y) > 2 or not opts.inside(f) or not clear(f) or workspace:Spherecast(q + Vector3.yAxis * 3, 1.35, f - q, p) then
					ok = false
					break
				end
				table.insert(sites, f)
			end
		end
		if not ok then
			continue
		end
		local exits = 0
		for j = 1, 8 do
			local d = Vector3.new(math.cos(j * math.pi / 4), 0, math.sin(j * math.pi / 4)) * 15
			local f = floor(x + d.X, z + d.Z)
			if f and math.abs(f.Y - q.Y) < 4 and not workspace:Spherecast(q + Vector3.yAxis * 3.6, 1.9, f - q, p) then
				local prev = q
				local connected = true
				for step = 1, 5 do
					local v = q + d * step / 5
					local at = floor(v.X, v.Z)
					if not at or math.abs(at.Y - prev.Y) > 1.5 then
						connected = false
						break
					end
					prev = at
				end
				if connected then
					exits += 1
				end
			end
		end
		if exits >= 2 then
			occupied[opts.key] = q
			return sites
		end
	end
	return nil
end

return Habitat
