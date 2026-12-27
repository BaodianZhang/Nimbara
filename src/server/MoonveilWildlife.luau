-- MoonveilWildlife: the residents of Moonveil (from the Moonveil package, moved to the rebuilt island 2026-12-25).
--
-- Five encounters fight with the normal combat system, each in its own district of the island: a pack of three
-- Petalwolves in the wolf meadow, the Rootwarden in the old north-west grove, the Camellia Mantis in the south
-- grove, the Tidepin on the lotus lake's shore and the Shardbat in the woods below the spring mesa. Each picks
-- a fresh clear site in its district (MoonveilHabitat) and respawns 32 seconds after its group falls. The
-- friendly residents (the Blush Fox, the Gardenback, the sleeping Midnight Drake) rest at fixed spots, turn to
-- watch players and are recorded in the Field Journal within 12 studs; they're never targeted.
--
-- Templates come from ServerStorage.MoonveilCast (welded meshes). Called once from Moonveil.init with the
-- Combat module and the Moonveil module (island, footprint, spec-to-world).

local Habitat = require(script.Parent.MoonveilHabitat)
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

return function(Combat, Moonveil)
	local shared = game:GetService("ReplicatedStorage").Nimbara
	local Config = require(shared.Config)
	local Models = require(shared.Models)
	local DataService = require(script.Parent.DataService)
	local Progress = require(script.Parent.Progress)
	local Hunts = require(script.Parent.Hunts)
	-- where each beast lives, for the "a Moonlit ... has appeared" line
	local WHERE = {
		Petalwolf = "in the wolf meadow", Rootwarden = "in the old north-west grove", CamelliaMantis = "in the south grove",
		Tidepin = "on the lotus lake shore", Shardbat = "in the woods below the spring mesa",
	}
	local island = Moonveil.island()
	local cast = ServerStorage:FindFirstChild("MoonveilCast")
	if not island or not cast then
		return
	end
	Hunts.startMoonrise()
	require(script.Parent.Places).start(island) -- first visits to each named place go in the Field Journal
	-- the island map: read from the island itself, kept up to date; its named landmarks are the places on it
	local landmarks = {}
	for _, l in Config.Landmarks do
		landmarks[l.name] = true
	end
	require(script.Parent.MapService).add("moonveil", island, { name = "Moonveil", sub = "the sanctuary of the moon", significant = landmarks, fog = true })
	local W = Moonveil.world

	-- Moonveil's land is Terrain. Ground lookups use the Terrain (never water) and the island's walkable
	-- structures (arrival pad, bridges, shrine steps, stepping stones), not trees, rocks or
	-- plants. They look down from just above the actor first, so a monster under a bridge finds the floor it
	-- stands on, not the deck over it; only then from the sky.
	local solid = { workspace.Terrain }
	for _, name in { "ArrivalCircle", "Bridges", "MoonShrine", "SteppingStones" } do
		local m = island:FindFirstChild(name)
		if m then
			table.insert(solid, m)
		end
	end
	local filter = RaycastParams.new()
	filter.FilterType = Enum.RaycastFilterType.Include
	filter.FilterDescendantsInstances = solid
	filter.RespectCanCollide = true
	filter.IgnoreWater = true
	Combat.MoonveilGround = function(p: Vector3): Vector3?
		local hit = workspace:Raycast(p + Vector3.new(0, 12, 0), Vector3.new(0, -80, 0), filter)
			or workspace:Raycast(Vector3.new(p.X, Moonveil.CENTRE.Y + 300, p.Z), Vector3.new(0, -500, 0), filter)
		return hit and hit.Position
	end
	-- On the island: its footprint, from below its underside to well above the shrine hill. The blade can be
	-- drawn anywhere on it; the monsters still keep to their own districts below.
	Combat.onMoonveil = Moonveil.inside

	-- where each beast lives (spec coordinates, see tools/moonveil2/MoonveilSpec.luau), away from the arrival,
	-- the shrine and the Moonwell so the paths between them stay calm
	local arrival = Moonveil.ARRIVAL and Moonveil.ARRIVAL.Position or W(-112, 10)
	local AVOID = {
		{ at = arrival, r = 120 },
		{ at = W(78, -58), r = 48 }, -- moon shrine
		{ at = Vector3.new(1406, 186.7, 834), r = 50 }, -- the Moonwell (SanctumRun.WELL_AT)
		{ at = Vector3.new(1626, 185, 1176), r = 22 }, -- the lake dock and its stepping-stone trail (Pockets)
	}
	local DISTRICTS = {
		Petalwolf = { centre = W(104, 22), spread = 55 }, -- the wolf meadow (east)
		Rootwarden = { centre = W(-95, -55), spread = 60 }, -- the old grove (north-west)
		CamelliaMantis = { centre = W(20, 120), spread = 55 }, -- the south grove
		Tidepin = { centre = W(70, 84), ring = { 28, 50 } }, -- the lotus lake's shore (water radius ~24)
		Shardbat = { centre = W(-10, -95), spread = 45 }, -- the woods below the spring mesa
	}
	local den = island:FindFirstChild("Habitat_Petalwolf")
	if den and den:IsA("BasePart") then
		DISTRICTS.Petalwolf.centre = den.Position
		DISTRICTS.Petalwolf.spread = math.min(70, den:GetAttribute("Radius") or 55)
	end
	-- the friendly residents rest at fixed spots (seated on the ground when they appear)
	local RESTS = {
		{ match = "Drake", at = W(-62.8, -101.6) }, -- asleep on the spring mesa, on its flattest patch of grass
		{ match = "Fox", at = W(-34, 39.2) }, -- under the blossom grove (level ground, 0.3 studs across its feet)
		{ match = "Garden", at = W(-121.6, 26) }, -- the lawn south-west of the arrival circle, clear of the Moongate
	}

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
		local district = DISTRICTS[kind]
		if row and district then
			-- every encounter lives in its own district on the open island now (the old map's grotto is gone)
			local small = false
			home = district.centre
			-- the leash (how far it will follow you from home) is longer than it ever wanders, or it
			-- would lose interest the moment it turned on you
			local zone = { center = home, radius = 80, leash = 70, nav = true }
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
				aggro = if kind == "Shardbat" then 34 else 42,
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
							sites = Habitat.pick({
								island = island,
								centre = district.centre,
								spread = district.spread,
								ring = district.ring,
								inside = Moonveil.inside,
								avoid = AVOID,
								pack = kind == "Petalwolf",
								radius = row[5],
								key = kind,
							})
							if not sites then task.wait(3) end
						until sites or not island.Parent
						if not sites then return end
						home = sites[1]
						zone.center = home
					end
					-- now and then the leader comes Moonlit: a rare, glowing, tougher beast announced to the server
					local moonlit = Hunts.rollMoonlit(kind) or (game:GetService("RunService"):IsStudio() and workspace:GetAttribute("ForceMoonlit") == kind) -- (a Studio test switch)
					for i = 1, (if kind == "Petalwolf" then 3 else 1) do
						local offset = if i == 1 then Vector3.zero else Vector3.new(if i == 2 then -6 else 6, 0, 5)
						local lit = moonlit and i == 1
						local hpMul = (if i == 1 then 1 else 0.72) * (if lit then Config.Hunts.MoonlitHP else 1)
						local dmgMul = (if i == 1 then 1 else 0.6) * (if lit then Config.Hunts.MoonlitDamage else 1)
						local e = Combat.spawnEnemy(kind, if sites then sites[i] else home + offset, home, { zone = zone, hp = hpMul, damage = dmgMul })
						if e and lit then
							Hunts.dressMoonlit(e, WHERE[kind])
						end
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
					task.wait(Hunts.respawnDelay(32)) -- quicker during a Moonrise
				end
			end)
		elseif not row then
			-- a friendly resident: rests at its spot, turns to watch the nearest player, recorded at 12 studs
			local spot
			for _, r in RESTS do
				if string.find(kind, r.match, 1, true) then
					spot = r.at
				end
			end
			if not spot then
				continue -- no place for it on this island
			end
			local friend = template:Clone()
			-- seated: the lowest point of its box on the ground under its spot (Terrain or a structure)
			local cf, size = friend:GetBoundingBox()
			local lift = pivot.Position.Y - (cf.Position.Y - size.Y / 2)
			local hit = workspace:Raycast(Vector3.new(spot.X, Moonveil.CENTRE.Y + 300, spot.Z), Vector3.new(0, -500, 0), filter)
			home = Vector3.new(spot.X, (if hit then hit.Position.Y else spot.Y) + lift - 0.15, spot.Z)
			pivot = CFrame.new(home) * pivot.Rotation
			friend:PivotTo(pivot)
			friend.Parent = island
			if string.find(kind, "Drake", 1, true) then
				-- the sleeper wakes now and then as Moonveil's world boss
				require(script.Parent.DrakeBoss).start(Combat, island, friend, Vector3.new(home.X, home.Y - lift + 0.15, home.Z), Moonveil.inside)
			end
			task.spawn(function()
				while island.Parent do
					if friend.Parent ~= island then
						task.wait(1) -- away (the drake, awake and fighting): nothing to watch
						continue
					end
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
					if friend:GetAttribute("Sleeps") then
						task.wait(0.5) -- asleep: it never turns, the client only lets it breathe
						continue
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
