-- MoonveilWildlife: the residents of Moonveil Sanctuary (from the Moonveil package, integrated).
--
-- Five encounters fight with the normal combat system: a pack of three Petalwolves, the Rootwarden,
-- the Camellia Mantis, and in the grotto the Shardbat and the Tidepin. Surface packs choose new clear sites
-- and respawn 32 seconds after its group falls. Two friendly residents, the Blush Fox and the
-- Gardenback, turn to watch players and are recorded in the Field Journal when you come within 12
-- studs; they're never targeted. The sleeping Midnight Drake is scenery only (no collision, no
-- targeting, never wakes).
--
-- Templates come from ServerStorage.MoonveilCast (welded meshes, moved there by the place installer
-- tools/moonveil/Install-Moonveil-Place.luau). Called once from Main with the Combat module.

local Habitat = require(script.Parent.MoonveilHabitat)
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local ORIGIN = Vector3.new(1480, 184.954, -990.5)

return function(Combat)
	local shared = game:GetService("ReplicatedStorage").Nimbara
	local Config = require(shared.Config)
	local Models = require(shared.Models)
	local DataService = require(script.Parent.DataService)
	local Progress = require(script.Parent.Progress)
	local island = workspace:FindFirstChild("MoonveilSanctuary")
	local cast = ServerStorage:FindFirstChild("MoonveilCast")
	if not island or not cast then
		return
	end

	-- Moonveil's land is imported mesh. Ground lookups use everything solid on the island (hills,
	-- bridges, stairs, cave floors, the invisible lake and stream beds) but not the invisible rim wall.
	-- They look down from just above the actor first, so a monster in the grotto or under a bridge
	-- finds the floor it stands on, not the roof over it; only then from the sky.
	local solid = {}
	for _, c in island:GetChildren() do
		if c.Name ~= "Safety" then
			table.insert(solid, c)
		end
	end
	local safety = island:FindFirstChild("Safety")
	local rim = {} -- { bearing, distance } of each rim-wall segment
	if safety then
		for _, w in safety:GetChildren() do
			if w.Name == "Rim" then
				local d = w.Position - ORIGIN
				table.insert(rim, { math.atan2(d.Z, d.X), Vector3.new(d.X, 0, d.Z).Magnitude })
			elseif w.Name ~= "TreePilot" then -- trunk collision copies reach up into the branches: never a floor
				table.insert(solid, w)
			end
		end
	end
	-- Terrain too: the holes in the grotto and the hills were filled with Terrain rock, and without it a
	-- monster over that fill finds no floor and is put on the hilltop above. Water is never a floor.
	table.insert(solid, workspace.Terrain)
	local filter = RaycastParams.new()
	filter.FilterType = Enum.RaycastFilterType.Include
	filter.FilterDescendantsInstances = solid
	filter.RespectCanCollide = true
	filter.IgnoreWater = true
	Combat.MoonveilGround = function(p: Vector3): Vector3?
		local hit = workspace:Raycast(p + Vector3.new(0, 12, 0), Vector3.new(0, -80, 0), filter)
			or workspace:Raycast(Vector3.new(p.X, 560, p.Z), Vector3.new(0, -500, 0), filter)
		return hit and hit.Position
	end

	-- On the island: inside the rim wall (the island's own outline, 616 to 940 studs out) and between
	-- below the lowest floor and well above the highest hill. The blade can be drawn anywhere on it; the
	-- monsters still keep to their own small zones below.
	-- The outline is the rim wall's centre line: one end of each 30-stud segment (they overlap by 3),
	-- sorted round the island (Codex's BoundaryCandidate). The nearest segment's centre alone fell up to
	-- 29 studs short at the wall's corners, so 35 walkable spots by the rim had no sword.
	local outline = {}
	if safety then
		for _, w in safety:GetChildren() do
			if w.Name == "Rim" and w:IsA("BasePart") then
				local e = w.Position + w.CFrame.LookVector * (w.Size.Z - 3) * 0.5 - ORIGIN
				table.insert(outline, { x = e.X, z = e.Z, angle = math.atan2(e.Z, e.X) })
			end
		end
	end
	table.sort(outline, function(a, b)
		return a.angle < b.angle
	end)
	Combat.onMoonveil = function(p: Vector3): boolean
		local d = Vector3.new(p.X - ORIGIN.X, 0, p.Z - ORIGIN.Z)
		local dist = d.Magnitude
		if dist > 960 or p.Y < ORIGIN.Y - 90 or p.Y > ORIGIN.Y + 420 then
			return false
		end
		if #outline >= 90 then
			local inside = false
			local a = outline[#outline]
			for _, b in outline do
				if (a.z > d.Z) ~= (b.z > d.Z) and d.X < a.x + (d.Z - a.z) * (b.x - a.x) / (b.z - a.z) then
					inside = not inside
				end
				a = b
			end
			if inside then return true end
			-- The outline can cut across a ledge. Only accept real island ground outside it.
			local h = workspace:Raycast(p + Vector3.yAxis * 2, -Vector3.yAxis * 24, filter)
			return h ~= nil and h.Instance:IsDescendantOf(island) and h.Normal.Y > 0.45
				and h.Instance.Name ~= "NotchWall"
		end
		-- the rim is missing or half gone: fall back to the nearest segment at that bearing
		if #rim == 0 then
			return true
		end
		local a = math.atan2(d.Z, d.X)
		local best, r = math.huge, 960
		for _, w in rim do
			local da = math.abs((w[1] - a + math.pi) % (2 * math.pi) - math.pi)
			if da < best then
				best, r = da, w[2]
			end
		end
		return dist < r + 6
	end

	local function record(player: Player, kind: string)
		local data = DataService.get(player)
		if not data then
			return
		end
		data.fieldJournal = data.fieldJournal or {}
		local key = "mob:" .. kind
		if not data.fieldJournal[key] then
			data.fieldJournal[key] = true
			Progress.push(player)
		end
	end

	-- each beast fights its own way (see Combat's move engine: a move with an angle is a fan in front of
	-- it, "bolt" a shot that can be side-stepped, "blink" a vanish and reappear beside you, "boulder"
	-- a lob whose shadow marks where it lands; leap springs along the fan, travel makes it roll outward)
	local MOVES = {
		-- a pack hunter: snapping bites up close, and a long low pounce straight down a marked line
		Petalwolf = {
			bite = { max = 5.5, windup = 0.42, radius = 5.2, angle = 90, weight = 3 },
			pounce = { min = 6, max = 14, windup = 0.65, radius = 12, angle = 26, leap = 9, damage = 1.2, weight = 2 },
		},
		-- an old tree: a wide sweep of its branch arms, roots that burst out along the ground in a
		-- line, and a mossy stone torn up and thrown
		Rootwarden = {
			sweep = { max = 7.5, windup = 0.95, radius = 8.5, angle = 130, weight = 2.4 },
			roots = { min = 5, max = 17, windup = 1.1, radius = 17, angle = 34, travel = true, weight = 2.4 },
			boulder = { min = 9, max = 28, windup = 1.15, flight = 1.0, radius = 5, damage = 1.1, weight = 1.3 },
		},
		-- a duellist: scythe rakes, a thin slash that reaches far, and a vanish that ends behind you
		CamelliaMantis = {
			rake = { max = 6, windup = 0.45, radius = 6.4, angle = 110, weight = 3 },
			slash = { min = 5, max = 13, windup = 0.7, radius = 13, angle = 18, damage = 1.15, weight = 1.8 },
			blink = { min = 8, max = 20, windup = 0.5, weight = 1.2 },
		},
		-- a shore scorpion: pincer snaps, a stinger stabbed over its back, and venom spat from range
		Tidepin = {
			pinch = { max = 5, windup = 0.5, radius = 5.4, angle = 72, weight = 3 },
			sting = { max = 8.5, windup = 0.78, radius = 8.8, angle = 22, damage = 1.35, weight = 2 },
			bolt = { min = 7, max = 20, windup = 0.7, speed = 34, dist = 26, damage = 0.8, weight = 1.4 },
		},
		-- a cave bat: crystal shards shot from the dark, a diving rake, and a flit to your back
		Shardbat = {
			bolt = { min = 4, max = 18, windup = 0.55, speed = 44, dist = 26, weight = 2.5 },
			rake = { max = 5, windup = 0.4, radius = 5, angle = 100, weight = 2 },
			blink = { min = 6, max = 16, windup = 0.45, weight = 1 },
		},
	}
	-- hp, damage, speed, windup, radius
	local STATS = {
		Petalwolf = { 85, 9, 13, 0.55, 2.5 },
		Rootwarden = { 170, 14, 6, 1.1, 3.6 },
		CamelliaMantis = { 95, 11, 10, 0.7, 2.6 },
		Tidepin = { 116, 11, 8, 0.8, 2.2 },
		Shardbat = { 60, 7, 12, 0.5, 1.6 },
	}
	-- what a kill is worth (user, 2026-12-24: fighting here "should be worth it"): combat xp, coins, and Moon
	-- Shards (min, max) for the Moongate; the big old tree gives the most
	local REWARDS = {
		Petalwolf = { 14, 5, 1, 1 },
		Rootwarden = { 32, 12, 2, 3 },
		CamelliaMantis = { 18, 7, 1, 2 },
		Tidepin = { 20, 8, 1, 2 },
		Shardbat = { 10, 4, 1, 1 },
	}
	for _, template in cast:GetChildren() do
		local kind = template.Name
		local pivot = template:GetPivot()
		local home = pivot.Position
		local row = STATS[kind]
		if row then
			local small = template:GetAttribute("Region") == "Cave"
			-- the leash (how far it will follow you from home) is longer than it ever wanders, or it
			-- would lose interest the moment it turned on you
			local originalHome = home
			local zone = { center = home, radius = if small then 24 else 96, leash = if small then 19 else 85, nav = true }
			Combat.Zones[kind] = zone
			Config.Enemies[kind] = {
				name = kind,
				hp = row[1],
				damage = row[2],
				speed = row[3],
				windup = row[4],
				radius = row[5],
				range = 4 + row[5],
				cooldown = 2,
				aggro = if small then 20 else 42,
				hover = template:GetAttribute("Height"),
				ground = kind ~= "Shardbat",
				moves = MOVES[kind],
				-- how tall a ledge it can hop onto (the wolves are springy, the tree is not)
				jump = if kind == "Petalwolf" then 3.2 elseif kind == "Rootwarden" then 1.6 else 2.4,
				knock = 0.65,
				scale = 1,
				xp = if REWARDS[kind] then REWARDS[kind][1] else 0,
				coins = if REWARDS[kind] then REWARDS[kind][2] else 0,
				essence = { 0, 0 },
				drop = if REWARDS[kind] then { "MoonShard", REWARDS[kind][3], REWARDS[kind][4] } else nil,
			}
			Models[string.lower(kind)] = function(parent, cf)
				local m = template:Clone()
				m:PivotTo(cf * pivot.Rotation)
				m.Parent = parent
				return m
			end
			task.spawn(function()
				while island.Parent do
					local pack = {}
					local sites
					if not small then
						-- Retry rather than spawning on an unchecked road or inside a player.
						repeat
							sites = Habitat.pick(island, ORIGIN, Combat.onMoonveil, originalHome, kind == "Petalwolf", row[5])
							if not sites then task.wait(3) end
						until sites or not island.Parent
						if not sites then return end
						home = sites[1]
						zone.center = home
					end
					for i = 1, (if kind == "Petalwolf" then 3 else 1) do
						local offset = if i == 1 then Vector3.zero else Vector3.new(if i == 2 then -6 else 6, 0, 5)
						local e = Combat.spawnEnemy(kind, if sites then sites[i] else home + offset, home, { zone = zone, hp = if i == 1 then 1 else 0.72, damage = if i == 1 then 1 else 0.6 })
						if e then
							e.roam = math.min(e.roam or 8, zone.leash - 5)
							table.insert(pack, e)
						end
					end
					-- the pack follows its leader while idle; if the leader falls the next one leads
					repeat
						task.wait(0.45)
						for i = #pack, 1, -1 do
							if not Combat.isAlive(pack[i]) then
								table.remove(pack, i)
							end
						end
						if #pack > 1 then
							local leader = pack[1]
							local dest = if leader.target then leader.pos else (leader.wanderTo or leader.pos)
							for i = 2, #pack do
								local e = pack[i]
								if not e.target then
									local q = dest + Vector3.new(if i == 2 then -6 else 6, 0, 4)
									local delta = (q - home) * Vector3.new(1, 0, 1)
									e.wanderTo = home + delta * math.min(1, 19 / math.max(1, delta.Magnitude))
									if (e.pos - e.wanderTo).Magnitude > 5 then
										e.idleUntil = nil
									end
								end
							end
						end
					until #pack == 0 or not island.Parent
					task.wait(32)
				end
			end)
		else
			-- a friendly resident: turns to watch the nearest player, recorded at 12 studs
			local friend = template:Clone()
			friend.Parent = island
			task.spawn(function()
				while friend.Parent do
					local nearest, dist = nil, 16
					for _, pl in Players:GetPlayers() do
						local root = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
						if root then
							local offset = root.Position - home
							if offset.Magnitude < dist then
								nearest, dist = offset, offset.Magnitude
							end
							if offset.Magnitude < 12 then
								record(pl, kind)
							end
						end
					end
					local dir = nearest and Vector3.new(nearest.X, 0, nearest.Z)
					local facing = if dir and dir.Magnitude > 0.1 then CFrame.lookAt(home, home + dir) else pivot
					friend:PivotTo(friend:GetPivot():Lerp(facing, 0.19))
					task.wait(0.12)
				end
			end)
		end
	end
end
