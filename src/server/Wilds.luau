-- The Thornwild: a wild, overgrown island off the Sky Plaza, the first region to explore. Ancient
-- wayshrines pay Exploring XP the first time each is found, thornberry and wildroot bushes refill
-- for everyone on the server, one hidden cache can be dug up per player per day (a signpost hints
-- where), and Bramblehogs roam the glades: charging boars that drop Thornhide for new gear.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Config = require(ReplicatedStorage.Nimbara.Config)
local Models = require(ReplicatedStorage.Nimbara.Models)
local DataService = require(script.Parent.DataService)
local Progress = require(script.Parent.Progress)
local IslandService = require(script.Parent.IslandService)
local Combat = require(script.Parent.Combat)

local Wilds = {}
local W = Config.Wilds
-- far out past the island ring, well clear of the plaza and every home island (it's reached by
-- portal, so distance costs nothing)
local CENTER = Vector3.new(-830, Config.IslandTopY, 345)
-- the explorers' camp just inside the portal: a ring of ward stones monsters can't cross
local CAMP = Vector2.new(0, -(W.Radius - 22))
local zone = {
	center = CENTER,
	radius = W.Radius,
	safe = { center = CENTER + Vector3.new(CAMP.X, 0, CAMP.Y), radius = W.SafeRadius },
	leash = 40, -- monsters led further than this from their den lose interest and go home
	obstacles = {}, -- { at, r }: tree trunks monsters walk round
}
Combat.Zones.Wilds = zone

local Remotes
local folder: Folder
local rng = Random.new()

-- The island's regions (offsets from the centre; the camp and portal are on the south rim):
--   the redwood forest crowds the west and the rim all round; a sunlit meadow at the heart; a lake
--   to the east of it; the Glowcap Hollow of giant mushrooms in the north-east; old ruins in the east.
local LAKE = Vector2.new(60, 40)
local LAKE_R = 22
local HOLLOW = Vector2.new(95, 115)
local RUINS = Vector2.new(128, -18)
-- a stream runs out of the lake's east shore, winds past the ruins' north side and spills off the
-- island's rim as a waterfall into the clouds
local RIVER = { Vector2.new(78, 44), Vector2.new(104, 56), Vector2.new(132, 48), Vector2.new(160, 56), Vector2.new(196, 72) }
local function riverDist(v: Vector2): number
	local best = math.huge
	for i = 1, #RIVER - 1 do
		local a, b = RIVER[i], RIVER[i + 1]
		local ab = b - a
		local t = math.clamp((v - a):Dot(ab) / ab:Dot(ab), 0, 1)
		best = math.min(best, (v - (a + ab * t)).Magnitude)
	end
	return best
end
-- Shrines pay once each; caches rotate daily among the spots.
local SHRINES = {
	{ id = "Mossgate", at = Vector2.new(-110, 70) },
	{ id = "Thornrise", at = Vector2.new(100, -90) },
	{ id = "Stillwater", at = Vector2.new(36, 72) },
	{ id = "Redwood Hollow", at = Vector2.new(-125, -75) },
	{ id = "Glowcap", at = Vector2.new(112, 128) },
	{ id = "Sunken Arch", at = Vector2.new(150, -32) },
}
local CACHE_SPOTS = {
	{ at = Vector2.new(-140, -20), hint = "under the tallest redwoods on the west rim" },
	{ at = Vector2.new(152, 8), hint = "past the broken pillars in the eastern ruins" },
	{ at = Vector2.new(-80, -150), hint = "near the cliff edge, west of the camp" },
	{ at = Vector2.new(30, 44), hint = "on the lake shore by Stillwater shrine" },
	{ at = Vector2.new(70, 140), hint = "among the giant glowcaps of the north-east hollow" },
	{ at = Vector2.new(28, -52), hint = "in the bramble thicket south of the meadow" },
}
-- dens far apart (and well back from the camp), so a walk through the woods meets one beast at a time
local DENS = {
	Vector2.new(-60, -90), Vector2.new(60, -100), Vector2.new(-110, -110), Vector2.new(0, -60),
	Vector2.new(-100, -30), Vector2.new(100, -40), Vector2.new(-150, 30), Vector2.new(150, 40),
	Vector2.new(-60, 30), Vector2.new(10, 20), Vector2.new(-110, 110), Vector2.new(-40, 100),
	Vector2.new(20, 130), Vector2.new(110, 70), Vector2.new(50, 150), Vector2.new(-145, -55),
	Vector2.new(130, -90), Vector2.new(-20, -110), Vector2.new(0, 70), Vector2.new(-80, 140),
}

local forage = {} -- [prompt] = { kind, model, ready }
local dens = {} -- [i] = { e = enemy record?, at = respawn time }
local cacheModel: Model?
local cacheDay = -1
local hintSign: Model?

local function ground(x: number, z: number): Vector3
	return IslandService.groundAt(CENTER + Vector3.new(x, 0, z))
end

local function near(v: Vector2, list, dist: number): boolean
	for _, o in list do
		local p = if typeof(o) == "Vector2" then o else o.at
		if (v - p).Magnitude < dist then
			return true
		end
	end
	return false
end

-- keep the camp and the trail from it into the island clear
local function inCamp(v: Vector2, pad: number): boolean
	return (v - CAMP).Magnitude < W.SafeRadius + pad
end
local function onTrail(v: Vector2, pad: number): boolean
	return math.abs(v.X) < pad and v.Y < -6 and v.Y > CAMP.Y
end

---------------------------------------------------------------------------------------------------
-- The island
local function build()
	folder = Instance.new("Folder")
	folder.Name = "Thornwild"
	folder:SetAttribute("Center", CENTER)
	folder:SetAttribute("Radius", W.Radius)
	local T = workspace.Terrain
	local R = W.Radius
	T:FillCylinder(CFrame.new(CENTER + Vector3.new(0, -100, 0)), 360, R + 24, Enum.Material.Air)
	IslandService.sculpt(CENTER, R + 8, 7272)
	local prng = Random.new(7373)
	-- repaint the grass in a disc (lawn and knoll tops) without adding any height, so nothing ends up
	-- perched on a raised slab
	local function paint(x: number, z: number, r: number, mat: Enum.Material)
		local c = CENTER + Vector3.new(x, 0, z)
		local region = Region3.new(Vector3.new(c.X - r, CENTER.Y - 4, c.Z - r), Vector3.new(c.X + r, CENTER.Y + 16, c.Z + r)):ExpandToGrid(4)
		local mats, occ = T:ReadVoxels(region, 4)
		local lo = region.CFrame.Position - region.Size / 2
		for i = 1, mats.Size.X do
			for k = 1, mats.Size.Z do
				local px, pz = lo.X + (i - 0.5) * 4, lo.Z + (k - 0.5) * 4
				if (Vector2.new(px - c.X, pz - c.Z)).Magnitude <= r then
					for j = 1, mats.Size.Y do
						if occ[i][j][k] > 0 and (mats[i][j][k] == Enum.Material.Grass or mats[i][j][k] == Enum.Material.LeafyGrass) then
							mats[i][j][k] = mat
						end
					end
				end
			end
		end
		T:WriteVoxels(region, 4, mats, occ)
	end
	-- cut a channel of water into the lawn (written cell by cell: a Fill of water won't displace
	-- solid ground): the lawn row above becomes air, the row below it water, surface two studs down
	local function channel(x: number, z: number, r: number)
		local cx, cz = CENTER.X + x, CENTER.Z + z
		local region = Region3.new(Vector3.new(cx - r, CENTER.Y - 4, cz - r), Vector3.new(cx + r, CENTER.Y + 8, cz + r)):ExpandToGrid(4)
		local mats, occ = T:ReadVoxels(region, 4)
		local lo = region.CFrame.Position - region.Size / 2
		for i = 1, mats.Size.X do
			for k = 1, mats.Size.Z do
				local px, pz = lo.X + (i - 0.5) * 4, lo.Z + (k - 0.5) * 4
				if Vector2.new(px - cx, pz - cz).Magnitude <= r then
					for j = 1, mats.Size.Y do
						local py = lo.Y + (j - 0.5) * 4
						if py > CENTER.Y then
							mats[i][j][k], occ[i][j][k] = Enum.Material.Air, 0
						elseif py > CENTER.Y - 4 then
							mats[i][j][k], occ[i][j][k] = Enum.Material.Water, 1
						end
					end
				end
			end
		end
		T:WriteVoxels(region, 4, mats, occ)
	end
	local function spot(minD: number, maxD: number): Vector2
		local a, d = prng:NextNumber(0, math.pi * 2), R * math.sqrt(prng:NextNumber((minD / R) ^ 2, (maxD / R) ^ 2))
		return Vector2.new(math.cos(a) * d, math.sin(a) * d)
	end
	-- rolling ground: grassy knolls, and bare earth and forest floor, thick under the big trees
	for _ = 1, 46 do
		local v = spot(14, R - 14)
		if not near(v, SHRINES, 14) and (v - LAKE).Magnitude > LAKE_R + 12 and not inCamp(v, 8) then
			local r = prng:NextNumber(8, 16)
			T:FillBall(CENTER + Vector3.new(v.X, Config.GroundOffset - r * 0.82, v.Y), r, Enum.Material.Grass)
		end
	end
	task.wait()
	for _ = 1, 30 do
		local v = spot(10, R - 10)
		paint(v.X, v.Y, prng:NextNumber(3, 6), Enum.Material.Ground)
	end
	for _ = 1, 60 do
		local v = spot(R * 0.45, R - 6)
		paint(v.X, v.Y, prng:NextNumber(6, 11), if prng:NextNumber() < 0.6 then Enum.Material.Ground else Enum.Material.LeafyGrass)
	end
	task.wait()
	-- the lake: a muddy shore, a sandy bay, deep still water
	local lc = CENTER + Vector3.new(LAKE.X, 0, LAKE.Y)
	paint(LAKE.X, LAKE.Y, LAKE_R + 6, Enum.Material.Mud)
	paint(LAKE.X - 14, LAKE.Y - 14, 9, Enum.Material.Sand)
	T:FillCylinder(CFrame.new(lc + Vector3.new(0, Config.GroundOffset + 4, 0)), 12, LAKE_R, Enum.Material.Air)
	T:FillBall(lc + Vector3.new(0, Config.GroundOffset - 1, 0), LAKE_R - 2, Enum.Material.Air)
	-- (the surface lands exactly on a voxel boundary, two studs under the lawn, so it lies flat in its bowl)
	T:FillCylinder(CFrame.new(lc + Vector3.new(0, -8, 0)), 16, LAKE_R - 1, Enum.Material.Water)
	-- the stream: a shallow channel of still water with muddy banks, cut right out through the rim
	for i = 1, #RIVER - 1 do
		local a, b = RIVER[i], RIVER[i + 1]
		local steps = math.ceil((b - a).Magnitude / 3)
		for k = 0, steps do
			local v = a:Lerp(b, k / steps)
			local wob = math.sin((i * 7 + k) * 0.7) * 1.2
			local q = v + Vector2.new(0, wob)
			paint(q.X, q.Y, 7, Enum.Material.Mud)
			channel(q.X, q.Y, 4.5)
		end
		task.wait()
	end
	-- the camp clearing: levelled flat so the fire, benches and tent all sit on the ground
	local campAt = CENTER + Vector3.new(CAMP.X, 0, CAMP.Y)
	-- (cleared down to the voxel row above the lawn, then laid exactly like the island's own lawn)
	T:FillCylinder(CFrame.new(campAt.X, CENTER.Y + 12, campAt.Z), 16, 15, Enum.Material.Air)
	T:FillCylinder(CFrame.new(campAt.X, CENTER.Y - 2.5, campAt.Z), 5, 15, Enum.Material.Grass)
	paint(CAMP.X, CAMP.Y, 9, Enum.Material.Ground)
	-- and a winding trail from it to the meadow at the island's heart
	for k = 0, 34 do
		local z = -(R - 6) + k * 5.2
		paint(math.sin(k * 0.45) * 5, z, 3.2, Enum.Material.Ground)
	end
	task.wait()
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	local taken = {} -- trunks and big props, kept apart
	local function clear(v: Vector2, pad: number): boolean
		return not near(v, taken, pad) and not near(v, SHRINES, pad + 4) and not near(v, CACHE_SPOTS, 8)
			and not near(v, DENS, 9) and (v - LAKE).Magnitude > LAKE_R + pad and not inCamp(v, 6) and not onTrail(v, 9)
			and (v - RUINS).Magnitude > 26 and riverDist(v) > pad
	end
	-- the redwood forest: giants crowd the rim and the whole west side, thinning into the meadow
	local giants = 0
	for tries = 1, 1500 do
		if giants >= 105 then
			break
		end
		local v = spot(R * 0.3, R * 0.94)
		local west = math.clamp(-v.X / R, 0, 1) -- the west is the deep forest
		local edge = v.Magnitude / R
		if prng:NextNumber() < 0.35 + west * 0.5 + edge * 0.4 and clear(v, 14) and (v - HOLLOW).Magnitude > 32 then
			table.insert(taken, v)
			giants += 1
			local tree = Models.redwood(decor, ground(v.X, v.Y), prng, if edge > 0.65 or west > 0.4 then prng:NextNumber(1, 1.3) else prng:NextNumber(0.8, 1.05))
			-- monsters steer round the trunk and its roots
			table.insert(zone.obstacles, { at = CENTER + Vector3.new(v.X, 0, v.Y), r = (tree:GetAttribute("TrunkRadius") or 3) * 1.9 })
		end
		if tries % 30 == 0 then
			task.wait()
		end
	end
	-- younger broadleaf trees around the meadow and the lake
	local young = 0
	for _ = 1, 400 do
		if young >= 34 then
			break
		end
		local v = spot(16, R * 0.62)
		if clear(v, 9) and (v - HOLLOW).Magnitude > 26 then
			table.insert(taken, v)
			Models.tree(decor, ground(v.X, v.Y), prng)
			young += 1
		end
	end
	task.wait()
	-- fallen giants and mossy boulders
	local logs, stones = 0, 0
	for _ = 1, 300 do
		if logs >= 22 then
			break
		end
		local v = spot(R * 0.3, R * 0.88)
		if clear(v, 10) then
			logs += 1
			table.insert(taken, v)
			Models.fallenLog(decor, ground(v.X, v.Y), prng, IslandService.groundAt)
		end
	end
	for _ = 1, 300 do
		if stones >= 34 then
			break
		end
		local v = spot(20, R * 0.92)
		if clear(v, 6) then
			stones += 1
			table.insert(taken, v)
			Models.boulder(decor, ground(v.X, v.Y), prng)
		end
	end
	task.wait()
	-- the Glowcap Hollow: a grove of giant mushrooms that glow after dusk, ringed with small ones
	for _ = 1, 140 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(4, 32)
		local v = HOLLOW + Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if v.Magnitude < R - 10 and riverDist(v) > 7 and not near(v, taken, 6) and not near(v, SHRINES, 7) and not near(v, DENS, 7) and not near(v, CACHE_SPOTS, 6) then
			table.insert(taken, v)
			Models.giantMushroom(decor, ground(v.X, v.Y), prng, prng:NextNumber(0.7, 1.5))
		end
	end
	for _ = 1, 22 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(2, 36)
		local v = HOLLOW + Vector2.new(math.cos(a) * d, math.sin(a) * d)
		if v.Magnitude < R - 8 then
			Models.scenery(decor, "Glowcaps", ground(v.X, v.Y) - Vector3.new(0, 0.3, 0), prng)
		end
	end
	paint(HOLLOW.X, HOLLOW.Y, 30, Enum.Material.LeafyGrass)
	task.wait()
	-- the forest floor: ferns thick under the giants, bushes, flowers, stones and glowcaps
	for k = 1, 330 do
		local v = spot(8, R * 0.95)
		if not onTrail(v, 3) and (v - LAKE).Magnitude > LAKE_R + 2 and not near(v, SHRINES, 4) and not inCamp(v, -4) and riverDist(v) > 7 then
			Models.fern(decor, ground(v.X, v.Y), prng)
		end
		if k % 60 == 0 then
			task.wait()
		end
	end
	for k = 1, 300 do
		local v = spot(4, R * 0.94)
		if not near(v, SHRINES, 5) and (v - LAKE).Magnitude > LAKE_R + 2 and not onTrail(v, 3) and not inCamp(v, -8) and riverDist(v) > 7 then
			local meadow = v.Magnitude < R * 0.4
			local roll = prng:NextNumber()
			local kind = if meadow then (if roll < 0.6 then "Flowers" elseif roll < 0.85 then "Bush" else "Stones")
				else (if roll < 0.4 then "Bush" elseif roll < 0.55 then "Flowers" elseif roll < 0.8 then "Stones" else "Glowcaps")
			Models.scenery(decor, kind, ground(v.X, v.Y) - Vector3.new(0, 0.45, 0), prng) -- bedded in, even on a slope
		end
		if k % 60 == 0 then
			task.wait()
		end
	end
	-- the lake: lily pads, reed beds round the shore, a little jetty off the sandy bay
	for _ = 1, 26 do
		local a, d = prng:NextNumber(0, math.pi * 2), prng:NextNumber(4, LAKE_R - 3)
		local p = lc + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		Models.lilyPad(decor, p, prng)
	end
	for _ = 1, 22 do
		local a = prng:NextNumber(0, math.pi * 2)
		local v = LAKE + Vector2.new(math.cos(a), math.sin(a)) * (LAKE_R + prng:NextNumber(-1.5, 1.5))
		Models.reeds(decor, ground(v.X, v.Y) - Vector3.new(0, 1.3, 0), prng)
	end
	do
		local from = ground(LAKE.X - 17, LAKE.Y - 17)
		local dir = (Vector3.new(lc.X, from.Y, lc.Z) - from).Unit
		Models.dock(decor, CFrame.lookAt(from + Vector3.new(0, 0.6, 0), from + Vector3.new(0, 0.6, 0) + dir) * CFrame.Angles(0, math.rad(90), 0), 12)
	end
	-- reeds along the stream, and the waterfall where it pours off the rim
	for i = 1, 26 do
		local seg = (i - 1) % (#RIVER - 2) + 1
		local v = RIVER[seg]:Lerp(RIVER[seg + 1], prng:NextNumber(0, 1))
		local dir = (RIVER[seg + 1] - RIVER[seg]).Unit
		local side = Vector2.new(-dir.Y, dir.X) * (if i % 2 == 0 then 5.5 else -5.5)
		local q = v + side
		Models.reeds(decor, ground(q.X, q.Y) - Vector3.new(0, 1.3, 0), prng)
	end
	do
		local a, b = RIVER[#RIVER - 1], RIVER[#RIVER]
		local dir = (b - a).Unit
		-- find where the ground ends along the stream's line
		local lip = a
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { T }
		for d = 0, 60, 1 do
			local v = a + dir * d
			local hit = workspace:Raycast(CENTER + Vector3.new(v.X, 30, v.Y), Vector3.new(0, -40, 0), rp)
			if not hit then
				break -- past the edge
			end
			lip = v
		end
		local top = CENTER + Vector3.new(lip.X, 0.1, lip.Y)
		local out = Vector3.new(dir.X, 0, dir.Y)
		local fall = Models.part(decor, {
			Name = "Waterfall",
			Size = Vector3.new(7, 70, 1.2),
			CFrame = CFrame.lookAt(top + out * 1.2 - Vector3.new(0, 35, 0), top + out * 2.2 - Vector3.new(0, 35, 0)),
			Material = Enum.Material.Glass,
			Color = Color3.fromRGB(170, 215, 240),
			Transparency = 0.35,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
		local function emitter(parent: Instance, props)
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/smoke_main.dds"
			e.Color = ColorSequence.new(Color3.fromRGB(240, 250, 255))
			for k, v in props do
				(e :: any)[k] = v
			end
			e.Parent = parent
			return e
		end
		-- white water streaking down the face, and spray where it leaves the lip
		local face = Instance.new("Attachment")
		face.Position = Vector3.new(0, 33, -0.8)
		face.Parent = fall
		emitter(face, {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			EmissionDirection = Enum.NormalId.Bottom,
			Speed = NumberRange.new(26, 34),
			Acceleration = Vector3.new(0, -20, 0),
			Lifetime = NumberRange.new(2, 2.6),
			Rate = 40,
			SpreadAngle = Vector2.new(12, 4),
			Size = NumberSequence.new(0.7, 0.2),
			Transparency = NumberSequence.new(0.2, 0.9),
			LightEmission = 0.4,
		})
		emitter(face, {
			Speed = NumberRange.new(2, 5),
			Lifetime = NumberRange.new(1.5, 2.5),
			Rate = 6,
			SpreadAngle = Vector2.new(60, 60),
			Size = NumberSequence.new(3, 7),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) }),
		})
		local foot = Instance.new("Attachment")
		foot.Position = Vector3.new(0, -32, -1)
		foot.Parent = fall
		emitter(foot, {
			Speed = NumberRange.new(3, 8),
			Lifetime = NumberRange.new(3, 5),
			Rate = 8,
			SpreadAngle = Vector2.new(180, 40),
			Size = NumberSequence.new(8, 18),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) }),
		})
		-- mossy rocks framing the lip
		for _, k in { -1, 1 } do
			local side = Vector3.new(-out.Z, 0, out.X) * k * 5.5
			local at = top + side - out * 1.5
			Models.boulder(decor, IslandService.groundAt(at) - Vector3.new(0, 0.4, 0), prng)
		end
	end
	-- the ruins of an older age to the east: a ring of broken pillars round a cracked stone floor
	paint(RUINS.X, RUINS.Y, 16, Enum.Material.Cobblestone)
	for k = 0, 9 do
		local a = k / 10 * math.pi * 2
		local v = RUINS + Vector2.new(math.cos(a), math.sin(a)) * prng:NextNumber(12, 16)
		Models.ruinPillar(decor, ground(v.X, v.Y), prng, if k % 3 == 0 then prng:NextNumber(2, 4) else prng:NextNumber(6, 13))
	end
	Models.ruinArch(decor, CFrame.lookAt(ground(RUINS.X, RUINS.Y + 4), Vector3.new(CENTER.X, CENTER.Y, CENTER.Z)), prng)
	decor.Parent = folder
	task.wait()
	-- low mist drifting between the trunks, thickest in the deep woods
	local mist = Instance.new("Model")
	mist.Name = "Mist"
	for _ = 1, 30 do
		local v = spot(R * 0.25, R * 0.92)
		local p = ground(v.X, v.Y) + Vector3.new(0, 2, 0)
		local anchor = Models.part(mist, { Name = "MistSource", Size = Vector3.new(24, 1, 24), CFrame = CFrame.new(p), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(214, 226, 222))
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.86), NumberSequenceKeypoint.new(1, 1) })
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 10), NumberSequenceKeypoint.new(1, 18) })
		e.Lifetime = NumberRange.new(9, 14)
		e.Rate = 1.2
		e.Speed = NumberRange.new(0.3, 0.8)
		e.SpreadAngle = Vector2.new(180, 10)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-6, 6)
		e.LightInfluence = 1
		e.Parent = anchor
	end
	-- sunlit motes drifting over the meadow
	for _ = 1, 8 do
		local v = spot(6, R * 0.38)
		local anchor = Models.part(mist, { Name = "Motes", Size = Vector3.new(30, 6, 30), CFrame = CFrame.new(ground(v.X, v.Y) + Vector3.new(0, 4, 0)), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 240, 190))
		e.LightEmission = 0.6
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.18), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(4, 7)
		e.Rate = 5
		e.Speed = NumberRange.new(0.2, 0.6)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0.3, 0.1, 0)
		e.Parent = anchor
	end
	-- fireflies in the woods: they stay dark by day, and the client wakes them at dusk
	for _ = 1, 24 do
		local v = spot(R * 0.2, R * 0.9)
		local anchor = Models.part(mist, { Name = "Fireflies", Size = Vector3.new(26, 5, 26), CFrame = CFrame.new(ground(v.X, v.Y) + Vector3.new(0, 3.5, 0)), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		local e = Instance.new("ParticleEmitter")
		e.Name = "Fireflies"
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(214, 255, 120))
		e.LightEmission = 1
		e.LightInfluence = 0
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.32), NumberSequenceKeypoint.new(0.8, 0.28), NumberSequenceKeypoint.new(1, 0) })
		e.Lifetime = NumberRange.new(4, 8)
		e.Rate = 0
		e.Speed = NumberRange.new(0.3, 1.2)
		e.SpreadAngle = Vector2.new(180, 180)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.Parent = anchor
	end
	mist.Parent = folder
	-- wayshrines
	for i, s in SHRINES do
		local base = ground(s.at.X, s.at.Y)
		local face = CFrame.lookAt(base, Vector3.new(CENTER.X, base.Y, CENTER.Z))
		local m = Models.wayshrine(folder, face, 100 + i)
		m.Name = "Wayshrine_" .. s.id
		local p = IslandService.prompt(m.PrimaryPart, "Attune", s.id .. " Wayshrine", 1.5, "Wayshrine")
		p:SetAttribute("Id", s.id)
		p.MaxActivationDistance = 10
		p.RequiresLineOfSight = false
	end
	-- forage bushes and roots
	local fr = Random.new(8181)
	local placed = {}
	local function addForage(kind: string, count: number)
		local n = 0
		for _ = 1, 800 do
			if n >= count then
				break
			end
			local a, d = fr:NextNumber(0, math.pi * 2), R * math.sqrt(fr:NextNumber(0.01, 0.85))
			local v = Vector2.new(math.cos(a) * d, math.sin(a) * d)
			if not near(v, placed, 14) and not near(v, SHRINES, 7) and (v - LAKE).Magnitude > LAKE_R + 4 and not near(v, taken, 5) and not inCamp(v, 2) and riverDist(v) > 8 then
				table.insert(placed, v)
				local m = Models.forage(folder, kind, ground(v.X, v.Y), fr:NextInteger(1, 1e6))
				local p = IslandService.prompt(m.PrimaryPart, "Forage", Config.Items[kind].name, 1.0, "Forage")
				p.MaxActivationDistance = 9
				forage[p] = { kind = kind, model = m, ready = true }
				n += 1
			end
		end
	end
	addForage("Thornberry", 26)
	addForage("Wildroot", 18)
	-- the portal home at the island's south edge, and the camp just inside it
	local rp = ground(0, -(R - 4))
	local portal = Models.portal(folder, CFrame.lookAt(rp, Vector3.new(CENTER.X, rp.Y, CENTER.Z)), Color3.fromRGB(140, 230, 160), "Home Island")
	local pp = IslandService.prompt(portal.PrimaryPart, "Travel", "Back to your island", 0, "Portal")
	pp:SetAttribute("Dest", "Home")
	pp:SetAttribute("From", "Wilds")
	pp.MaxActivationDistance = 12
	local cb = ground(CAMP.X + 5, CAMP.Y + 1)
	Models.camp(folder, CFrame.lookAt(cb, Vector3.new(CENTER.X, cb.Y, CENTER.Z)))
	local wr = Random.new(4242)
	local campCenter = CENTER + Vector3.new(CAMP.X, 0, CAMP.Y)
	-- a soft green glow traced on the ground all round the camp: inside it, you're safe
	local ring = Instance.new("Model")
	ring.Name = "SafeRing"
	local SEG = 72
	local prev = ground(CAMP.X + W.SafeRadius, CAMP.Y)
	for k = 1, SEG do
		local a = k / SEG * math.pi * 2
		local v = CAMP + Vector2.new(math.cos(a), math.sin(a)) * W.SafeRadius
		local p = ground(v.X, v.Y)
		local mid = (prev + p) / 2 + Vector3.new(0, 0.12, 0)
		local len = (p - prev).Magnitude + 0.15
		Models.part(ring, {
			Name = "Glow",
			Size = Vector3.new(0.5, 0.12, len),
			CFrame = CFrame.lookAt(mid, mid + (p - prev)),
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(120, 255, 150),
			Transparency = 0.35,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		})
		prev = p
	end
	-- a floating hologram over the camp: SAFE ZONE
	local holo = Models.part(ring, {
		Name = "SafeHologram",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(campCenter + Vector3.new(0, Config.GroundOffset + 15, 0)),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	holo:SetAttribute("Hover", true)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Hologram"
	bb.Size = UDim2.fromScale(22, 6.5)
	bb.LightInfluence = 0
	bb.MaxDistance = 220
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.66)
	title.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
	title.TextScaled = true
	title.Text = "SAFE ZONE"
	title.TextColor3 = Color3.fromRGB(150, 255, 180)
	title.TextTransparency = 0.1
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(40, 200, 110)
	stroke.Thickness = 2.5
	stroke.Transparency = 0.25
	stroke.Parent = title
	title.Parent = bb
	local sub = Instance.new("TextLabel")
	sub.Name = "Sub"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromScale(0.1, 0.68)
	sub.Size = UDim2.fromScale(0.8, 0.24)
	sub.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	sub.TextScaled = true
	sub.Text = "Monsters can't reach you inside the ring"
	sub.TextColor3 = Color3.fromRGB(210, 255, 225)
	sub.TextTransparency = 0.15
	sub.TextStrokeTransparency = 0.6
	sub.Parent = bb
	bb.Parent = holo
	ring.Parent = folder
	for k = 0, 15 do
		local a = k / 16 * math.pi * 2 + 0.1
		local v = CAMP + Vector2.new(math.cos(a), math.sin(a)) * W.SafeRadius
		if (v - Vector2.new(0, -(R - 4))).Magnitude > 7 and v.Magnitude < R - 2 then
			Models.wardStone(folder, ground(v.X, v.Y), campCenter, wr)
		end
	end
	local sp = ground(-8, CAMP.Y + 16)
	Models.signpost(folder, CFrame.lookAt(sp, Vector3.new(CENTER.X - 8, sp.Y, CENTER.Z - 400)), "The Thornwild")
	local hp = ground(8, CAMP.Y + 16)
	hintSign = Models.signpost(folder, CFrame.lookAt(hp, Vector3.new(CENTER.X + 8, hp.Y, CENTER.Z - 400)), "")
	Combat.destinations.Wilds = {
		cf = CFrame.lookAt(rp + Vector3.new(0, 4, 7), Vector3.new(CENTER.X, rp.Y + 4, CENTER.Z)),
		text = "The Thornwild. Rest at the camp - nothing can hurt you inside the green ring. Then head into the redwoods: find the six old wayshrines, forage the bushes and dig up today's hidden cache once you've brought down the huge Cache Warden guarding it. Step out of a Bramblehog's lane when it charges!",
	}
	folder.Parent = workspace
end

---------------------------------------------------------------------------------------------------
-- Daily cache
local function placeCache()
	local day = Config.dayIndex()
	if day == cacheDay and cacheModel then
		return
	end
	cacheDay = day
	if cacheModel then
		cacheModel:Destroy()
	end
	local spot = CACHE_SPOTS[day % #CACHE_SPOTS + 1]
	local base = ground(spot.at.X, spot.at.Y)
	cacheModel = Models.cache(folder, CFrame.new(base) * CFrame.Angles(0, (day * 1.7) % (math.pi * 2), 0))
	local p = IslandService.prompt(cacheModel.PrimaryPart, "Dig Up", "Hidden Cache", 2.5, "Cache")
	p.MaxActivationDistance = 8
	if hintSign then
		for _, l in hintSign:GetDescendants() do
			if l:IsA("TextLabel") then
				l.Text = "Cache: " .. spot.hint
			end
		end
	end
end

-- The Cache Warden: an old, huge Bramblehog that beds down beside today's cache. While it lives the
-- cache stays buried, so the daily dig is a real fight, not a run past the boars.
local warden = { e = nil, at = 0 }
local function wardenAlive(): boolean
	return warden.e ~= nil and Combat.isAlive(warden.e)
end

local function stepWarden()
	local now = os.clock()
	if warden.e and not Combat.isAlive(warden.e) then
		warden.e = nil
		warden.at = now + W.RespawnTime * 3
	end
	if warden.e or now < warden.at then
		return
	end
	local spot = CACHE_SPOTS[cacheDay % #CACHE_SPOTS + 1]
	local pos = ground(spot.at.X + 4, spot.at.Y + 3)
	local e = Combat.spawnEnemy("Bramblehog", pos, pos, {
		zone = zone,
		scale = W.WardenScale,
		hp = W.WardenHP,
		damage = W.WardenDamage,
		aggro = 26,
		stomp = { radius = W.WardenStompRadius, telegraph = 0.9, damage = 0.8 },
		enrageAt = 0.4,
	})
	e.roam = 5 -- it never strays far from its cache
	e.model:SetAttribute("Title", "Cache Warden")
	e.onKill = function(dead)
		for player in dead.hitters do
			if player.Parent then
				Progress.addCoins(player, W.WardenCoins)
				Progress.addXP(player, "Exploring", W.WardenXP)
				Progress.addItem(player, "Thornhide", 3)
				Progress.notify(player, string.format("The Cache Warden falls! +%d coins, +3 Thornhide. Today's cache is unguarded - dig it up!", W.WardenCoins), "reward")
			end
		end
	end
	-- a nameplate with its health, so players can see what they're up against
	local bb = Instance.new("BillboardGui")
	bb.Name = "Nameplate"
	bb.Size = UDim2.fromOffset(170, 38)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.5 * W.WardenScale, 0)
	bb.MaxDistance = 90
	bb.AlwaysOnTop = false
	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 20)
	name.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	name.TextSize = 18
	name.Text = "Cache Warden"
	name.TextColor3 = Color3.fromRGB(255, 196, 150)
	name.TextStrokeTransparency = 0.35
	name.Parent = bb
	local back = Instance.new("Frame")
	back.Size = UDim2.new(0.86, 0, 0, 13)
	back.Position = UDim2.new(0.07, 0, 0, 22)
	back.BackgroundColor3 = Color3.fromRGB(30, 20, 22)
	back.BorderSizePixel = 0
	Instance.new("UICorner", back).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(230, 96, 70)
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	fill.Parent = back
	local num = Instance.new("TextLabel")
	num.BackgroundTransparency = 1
	num.Size = UDim2.fromScale(1, 1)
	num.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Heavy)
	num.TextSize = 12
	num.TextColor3 = Color3.new(1, 1, 1)
	num.TextStrokeTransparency = 0.3
	num.ZIndex = 3
	num.Text = string.format("%d / %d", e.max, e.max)
	num.Parent = back
	back.Parent = bb
	bb.Parent = e.root
	e.model:GetAttributeChangedSignal("HP"):Connect(function()
		fill.Size = UDim2.fromScale(math.clamp((e.model:GetAttribute("HP") or 0) / e.max, 0, 1), 1)
		num.Text = string.format("%d / %d", math.max(0, math.ceil(e.model:GetAttribute("HP") or 0)), e.max)
	end)
	e.model:GetAttributeChangedSignal("Enraged"):Connect(function()
		-- wounded and frantic: it glows ember-red and says so
		name.Text = "Cache Warden - enraged!"
		name.TextColor3 = Color3.fromRGB(255, 110, 80)
		local glow = Instance.new("Highlight")
		glow.FillColor = Color3.fromRGB(255, 70, 40)
		glow.FillTransparency = 0.8
		glow.OutlineColor = Color3.fromRGB(255, 150, 90)
		glow.OutlineTransparency = 0.4
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = e.model
	end)
	warden.e = e
end

local function dig(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local ex = data.explore
	local day = Config.dayIndex()
	if ex.cacheDay == day then
		Progress.notify(player, "You've already dug up today's cache. A new one is buried every day.", "info")
		return
	end
	if wardenAlive() then
		Progress.notify(player, "The Cache Warden guards this spot - bring it down before you dig.", "error")
		return
	end
	ex.cacheDay = day
	local lv = data.skills.Exploring.level
	local coins = rng:NextInteger(W.CacheCoins[1], W.CacheCoins[2]) + lv * 4
	Progress.addCoins(player, coins)
	Progress.addXP(player, "Exploring", W.CacheXP)
	local text = string.format("Hidden cache!  +%d coins", coins)
	if rng:NextNumber() < W.CacheShardChance then
		Progress.addShards(player, 1)
		text ..= "  +1 Sky Shard"
	end
	-- a handful of useful materials
	local loot = { { "Wildroot", 2 }, { "Thornberry", 3 }, { "Ore", 3 }, { "MistEssence", 2 } }
	local pick = loot[rng:NextInteger(1, #loot)]
	local got = Progress.addItem(player, pick[1], pick[2])
	if got > 0 then
		text ..= string.format("  +%d %s", got, Config.Items[pick[1]].name)
	end
	data.stats.caches += 1
	Progress.notify(player, text, "reward")
	Remotes.Wilds:FireClient(player, "cache", cacheModel and cacheModel.PrimaryPart.Position)
	Progress.push(player)
end

---------------------------------------------------------------------------------------------------
-- Wayshrines and foraging
local function attune(player: Player, prompt: ProximityPrompt)
	local data = DataService.get(player)
	if not data then
		return
	end
	local id = prompt:GetAttribute("Id")
	local ex = data.explore
	if ex.found[id] then
		Progress.notify(player, "The " .. id .. " wayshrine already knows you. Its waters restore you.", "info")
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.Health = hum.MaxHealth
		end
		Remotes.Wilds:FireClient(player, "heal", prompt.Parent.Position)
		return
	end
	ex.found[id] = true
	ex.count = 0
	for _ in ex.found do
		ex.count += 1
	end
	Progress.addXP(player, "Exploring", W.ShrineXP)
	Progress.addCoins(player, W.ShrineCoins)
	local text = string.format("Wayshrine found: %s  (%d/%d)  +%d coins", id, ex.count, #SHRINES, W.ShrineCoins)
	if ex.count == #SHRINES then
		Progress.addShards(player, 2)
		text ..= "  Every Thornwild shrine found! +2 Sky Shards"
	end
	Progress.notify(player, text, "reward")
	Remotes.Wilds:FireClient(player, "shrine", prompt.Parent.Position, id)
	Progress.push(player)
end

local function pick(player: Player, prompt: ProximityPrompt)
	local node = forage[prompt]
	if not node or not node.ready then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local y = W.ForageYield[node.kind]
	local n = rng:NextInteger(y[1], y[2])
	local double = rng:NextNumber() < W.DoublePerLevel * data.skills.Exploring.level
	if double then
		n *= 2
	end
	local got = Progress.addItem(player, node.kind, n)
	if got <= 0 then
		return -- bag full (already warned)
	end
	node.ready = false
	prompt.Enabled = false
	for _, d in node.model:GetDescendants() do
		if d.Name == "Fruit" and d:IsA("BasePart") then
			d.Transparency = 1
		end
	end
	Progress.addXP(player, "Exploring", W.ForageXP)
	data.stats.foraged += 1
	Remotes.Wilds:FireAllClients("forage", node.model.PrimaryPart.Position, node.kind, got, double, player)
	task.delay(W.ForageRespawn * rng:NextNumber(0.85, 1.15), function()
		node.ready = true
		prompt.Enabled = true
		for _, d in node.model:GetDescendants() do
			if d.Name == "Fruit" and d:IsA("BasePart") then
				d.Transparency = 0
			end
		end
	end)
end

---------------------------------------------------------------------------------------------------
-- Bramblehogs: each den keeps one beast; a new one wanders in a while after it falls
local function stepDens()
	local now = os.clock()
	for i, v in DENS do
		local d = dens[i]
		if not d then
			d = { at = now + (i - 1) * 0.5 }
			dens[i] = d
		end
		if d.e and not Combat.isAlive(d.e) then
			d.e = nil
			d.at = now + W.RespawnTime * rng:NextNumber(0.8, 1.2)
		end
		if not d.e and now >= d.at and i <= W.Bramblehogs then
			local pos = ground(v.X, v.Y)
			d.e = Combat.spawnEnemy("Bramblehog", pos, pos, { zone = zone })
		end
	end
end

function Wilds.init(remotes)
	Remotes = remotes
	build()
	-- its map: the camp is always on it, each wayshrine once you've attuned to it
	require(script.Parent.MapService).add("thornwild", folder, {
		name = "The Thornwild", sub = "wild woods off the Sky Plaza", center = CENTER, radius = W.Radius + 10, fog = true, organic = true,
		places = function()
			local out = { { "Camp", CENTER + Vector3.new(CAMP.X, 0, CAMP.Y), "known", "camp" } }
			for _, s in SHRINES do
				local m = folder:FindFirstChild("Wayshrine_" .. s.id)
				local at = if m then m:GetPivot().Position else CENTER + Vector3.new(s.at.X, 0, s.at.Y)
				table.insert(out, { s.id, at, "shrine:" .. s.id, "shrine" })
			end
			return out
		end,
	})
	placeCache()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		local kind = prompt:GetAttribute("Kind")
		if (kind == "Wayshrine" or kind == "Forage" or kind == "Cache") and Combat.threatened(player) then
			-- no picking berries with a boar on your heels: drive it off first
			Progress.notify(player, "A beast is on you - drive it off first!", "error")
			return
		end
		if kind == "Wayshrine" then
			attune(player, prompt)
		elseif kind == "Forage" then
			pick(player, prompt)
		elseif kind == "Cache" then
			dig(player)
		end
	end)
	task.spawn(function()
		while true do
			stepDens()
			placeCache()
			stepWarden()
			task.wait(2)
		end
	end)
end

Wilds.Center = CENTER
Wilds.Shrines = SHRINES
return Wilds
