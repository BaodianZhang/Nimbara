-- PetalStair: stone pillars grown straight into Moonveil's terrain voxels, for the Petal Stair (a climb that
-- only the Moonstep blessing can make: every step is higher than a plain jump and lower than jump + leap).
--
--   local PS = require(ServerStorage.NimbaraDev.PetalStair)
--   PS.pillar(top, {rTop = 6.5, rBase = 8, baseY = 190, lean = Vector3.new(3,0,-1), seed = 4, cap = "Blossom"})
--   PS.pillar(top, {spire = true, rTop = 2.5, ...})   a companion spire: rounded point, no standing disc
--   PS.arc(centre, radius, fromDeg, stepStuds, count) -> {Vector3 xz points}   layout helper
--
-- A pillar is not a stack of shapes: every voxel's occupancy comes from one continuous field, so the stone
-- reads as a weathered karst column:
--   * profile  wide rooted foot, a waist, then a crown that flares out a little under the standing disc
--   * fluting  two scales of angular noise carve vertical grooves (rain-cut stone)
--   * strata   horizontal grooves every ~6 studs, broken by noise, like bedding planes
--   * section  elliptical, its long axis twisting up the column; slow bulges and pinches down its length
--               (these carry the shape: 4-stud voxels cannot show anything finer than ~2 studs)
--   * lean     the column bends from its foot to its crown along a power curve
--   * root     below the hill surface the column keeps going down and tapers, so it fuses with the slope
--               (on the rim it reaches into the cliff instead of hanging)
-- Materials use the island's custom slots (IslandGen.SHADES): a moss and petal cap, cliff and dark-cliff
-- sides with a pale band on some strata, moss streaks that run down the stone, a root and moss skirt where it
-- meets the ground. Reads and writes go through Read/WriteVoxelChannels, so custom slots stay intact, and the
-- write only ever adds stone (max occupancy), never cuts the island.

local PS = {}

local RES = 4
local SH
local function shades()
	if not SH then
		local IG = require(script.Parent:FindFirstChild("IslandGen") or game:GetService("ServerStorage").NimbaraDev.IslandGen)
		IG.setupShades()
		SH = IG.SHADES
	end
	return SH
end

local function smoothstep(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function groundY(x: number, z: number, above: number): number?
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local h = workspace:Raycast(Vector3.new(x, above, z), Vector3.new(0, -400, 0), rp)
	return h and h.Position.Y
end
PS.groundY = groundY

-- the field: returns radius at (height y, angle th) for a pillar, plus the column centre there
local function field(p, y: number, th: number): (number, number, number)
	local H = p.top.Y - p.baseY
	local t = math.clamp((y - p.baseY) / H, 0, 1)
	local bend = (1 - t) ^ 1.4
	local cx = p.top.X + p.lean.X * bend
	local cz = p.top.Z + p.lean.Z * bend
	local waist = p.rTop * 0.95
	local r = p.rBase + (waist - p.rBase) * smoothstep(0, 0.6, t)
	r += (p.rTop + p.crown - waist) * smoothstep(0.74, 0.95, t)
	-- the root tapers into the slope so the foot is not a flat-bottomed drum
	r *= 0.35 + 0.65 * smoothstep(0, 0.16, t)
	local calm = 1 - 0.7 * smoothstep(0.86, 1, t) -- keep the standing disc whole
	-- big shapes first (4-stud voxels swallow anything finer than ~2 studs): an elliptical section whose
	-- long axis twists with height, and slow bulges and pinches down the column
	local phi = p.seed * 1.7 + y / 23
	r *= 1 + p.ellip * math.cos(2 * (th - phi))
	r *= 1 + 0.12 * math.noise(p.seed * 0.37, y / 13) * calm
	-- where the column meets the hill it spreads into a rocky skirt, so it grows out of the ground
	if p.ground then
		r += p.rBase * 0.5 * (1 - smoothstep(p.ground - 3, p.ground + 8, y))
	end
	local c, s = math.cos(th), math.sin(th)
	local flute = 0.15 * math.noise(c * 1.3 + p.seed, s * 1.3, y / 11) + 0.07 * math.noise(c * 3.4, s * 3.4 + p.seed, y / 4.5)
	local band = math.sin((y + p.seed * 3.7) * (2 * math.pi / 6.3) + 1.2 * math.noise(c, s, p.seed + y / 30))
	local groove = 0.08 * math.max(band, 0) ^ 3
	r *= 1 + (flute - groove) * calm
	return r, cx, cz
end

function PS.pillar(top: Vector3, opts: any?)
	opts = opts or {}
	local S = shades()
	local p = {
		top = top,
		rTop = opts.rTop or 6.5,
		rBase = opts.rBase or (opts.rTop or 6.5) * 1.3,
		crown = opts.crown or 1.1,
		lean = opts.lean or Vector3.zero,
		seed = opts.seed or 1,
		ellip = opts.ellip or 0.2,
		ground = opts.ground or groundY(top.X, top.Z, top.Y + 60),
		baseY = opts.baseY or ((groundY(top.X, top.Z, top.Y + 60) or top.Y - 20) - 12),
	}
	local cap = opts.cap or "Moss"
	local reach = math.max(p.rBase * 1.5, p.rTop + p.crown) * 1.3 + p.lean.Magnitude + RES * 2
	local lo = Vector3.new(top.X - reach, p.baseY - RES, top.Z - reach)
	local hi = Vector3.new(top.X + reach, top.Y + RES * 2, top.Z + reach)
	local region = Region3.new(lo, hi):ExpandToGrid(RES)
	local T = workspace.Terrain
	local ch = T:ReadVoxelChannels(region, RES, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local SO, SM = ch.SolidOccupancy, ch.SolidMaterialIndex
	local size = ch.Size
	local b = region.CFrame.Position - region.Size / 2
	-- the existing ground under each column (before the pillar), for the skirt
	local ground = {}
	for i = 1, size.X do
		ground[i] = {}
		for k = 1, size.Z do
			local g = nil
			for j = size.Y, 1, -1 do
				if SO[i][j][k] > 0.02 then
					g = b.Y + (j - 1) * RES + SO[i][j][k] * RES
					break
				end
			end
			ground[i][k] = g
		end
	end
	local added = 0
	for i = 1, size.X do
		local x = b.X + (i - 0.5) * RES
		for k = 1, size.Z do
			local z = b.Z + (k - 0.5) * RES
			for j = 1, size.Y do
				local y0 = b.Y + (j - 1) * RES
				local y = y0 + RES * 0.5
				local th0 = math.atan2(z - top.Z, x - top.X)
				local r, cx, cz = field(p, y, th0)
				local dx, dz = x - cx, z - cz
				local d = math.sqrt(dx * dx + dz * dz)
				local th = math.atan2(dz, dx)
				r = field(p, y, th)
				-- a gently domed standing disc, a hair of noise so it isn't a lathe top
				local q = math.min(d / math.max(r, 1), 1)
				local yTop = if opts.spire
					then top.Y - 2.2 * q * q * (p.rTop + p.crown) / 2 -- a rounded point: not a place to stand
					else top.Y + 0.7 * (1 - q * q) - 0.35 + 0.35 * math.noise(x / 5, z / 5, p.seed)
				-- occupancy falls off across a voxel at the column's side; in the crown's top two layers it falls off
				-- over half a voxel, so smooth terrain keeps the standing disc flat almost to its lip (a full-voxel
				-- falloff rounds a 7-stud crown into a dome whose shoulder is too steep to walk out on)
				local soft = if not opts.spire and yTop - y < RES * 2 then RES * 0.5 else RES
				local occR = math.clamp((r - d) / soft + 0.5, 0, 1)
				local occV = math.clamp((yTop - y0) / RES, 0, 1)
				local occB = math.clamp((y0 + RES - p.baseY) / RES, 0, 1)
				local occ = math.min(occR, occV, occB)
				if occ > SO[i][j][k] + 0.01 and occ > 0.02 then
					local depth = yTop - y
					local m
					local g = ground[i][k]
					if depth < 3.4 and d < r - 0.6 then
						-- cap: moss with patches of the pillar's own colour (petals, lush grass)
						local n = math.noise(x / 6, z / 6, p.seed + 40)
						m = if cap ~= "Moss" and n > -0.15 then S[cap][1] elseif n > 0.45 then S.Lush[1] else S.Moss[1]
					elseif depth < 5.5 and math.noise(x / 4, y / 4, z / 4 + p.seed) > -0.1 then
						m = S.Moss[1] -- moss spilling over the crown's lip
					elseif g and y < g + 3 then
						m = if d < r * 0.8 then S.Root[1] else S.Moss[1]
					else
						local bandN = math.floor((y + p.seed * 3.7) / 6.3)
						local streak = math.noise(x / 6, y / 16, z / 6 + p.seed * 2)
						if streak > 0.36 then
							m = S.Moss[1]
						elseif bandN % 4 == 1 and math.noise(x / 9, z / 9, bandN) > -0.2 then
							m = S.TerraceWall[1]
						else
							local n = math.noise(x / 10, y / 7, z / 10 + p.seed)
							m = if n > 0.28 then S.Deep[1] elseif n < -0.18 then S.CliffDark[1] else S.Cliff[1]
						end
					end
					SO[i][j][k] = occ
					SM[i][j][k] = m
					added += 1
				end
			end
		end
	end
	T:WriteVoxelChannels(region, RES, { SolidMaterialIndex = SM, SolidOccupancy = SO, LiquidOccupancy = ch.LiquidOccupancy })
	return { added = added, region = region, baseY = p.baseY }
end

-- points along a circular arc (xz), every `step` studs of arc, starting at `fromDeg` and turning `dir` (+1/-1)
function PS.arc(centre: Vector3, radius: number, fromDeg: number, step: number, count: number, dir: number?): { Vector3 }
	local out = {}
	local dTh = step / radius * (dir or -1)
	for i = 0, count - 1 do
		local th = math.rad(fromDeg) + dTh * i
		out[#out + 1] = Vector3.new(centre.X + radius * math.cos(th), 0, centre.Z + radius * math.sin(th))
	end
	return out
end

-- The Petal Stair itself (Moonveil, beside the moon shrine): seven columns on an arc round the hill's
-- north-east flank, each top a Moonstep leap above the last and a leap-and-glide across, and a broad summit. Deterministic (fixed seed),
-- so a rebuild after PS.undo gives the same stair. Returns the tops ({pos, radius}) and spire tips.
PS.STAIR = {
	centre = Vector3.new(1700, 0, 792),
	radius = 40,
	startDeg = 88,
	count = 7,
	seed = 20261224,
	firstClear = 5.3, -- first top above the highest ground near it (a plain jump is 4.24)
	summitRise = 4.6, -- the summit's lip is the steepest: a kinder last step
	riseOverride = {}, -- per-step rises by index, for tuning a hop PS.check finds stingy
	rise = { 4.9, 5.5 }, -- each later top above the last (plain jump 4.24; jump + leap ~9; take-off from a
	-- domed crown's lip and landing past the next one's lip add ~2 to the real climb)
	gap = { 7.5, 8.5 }, -- clear air between crowns: two voxels, and more than a leap alone carries (glide over)
	rimBelow = 195, -- columns standing lower than this are on the rim: deeper roots into the cliff
	caps = { "Blossom", "Moss", "Lush", "Blossom", "Moss", "Lush", "Blossom" },
	box = { Vector3.new(1636, 0, 712), Vector3.new(1780, 0, 860) }, -- what PS.undo regenerates
}

function PS.buildStair(cfg: any?)
	cfg = cfg or PS.STAIR
	local rng = Random.new(cfg.seed)
	local C = cfg.centre
	-- every column's own numbers first, so the spacing can be worked out from the real crown sizes
	local cols = {}
	for i = 1, cfg.count do
		local big = i == cfg.count
		local rTop = if big then 10 else rng:NextNumber(6.4, 7.4)
		cols[i] = {
			rTop = rTop,
			crown = if big then 1.6 else rng:NextNumber(0.7, 1.3),
			rBase = if big then 12.5 else rTop * rng:NextNumber(1.15, 1.5),
			ellip = rng:NextNumber(0.14, 0.24),
			R = cfg.radius + rng:NextNumber(-2, 2),
			jitter = Vector3.new(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2)),
			gap = rng:NextNumber(cfg.gap[1], cfg.gap[2]),
		}
	end
	-- the crowns' clear gap is what matters: smooth terrain blends neighbouring voxels, so two crowns closer
	-- than two voxels fuse into a ramp. The section's ellipse can reach toward the neighbour, so it counts too.
	local th = math.rad(cfg.startDeg)
	local pts = {}
	for i = 1, cfg.count do
		local c = cols[i]
		pts[i] = Vector3.new(C.X + c.R * math.cos(th), 0, C.Z + c.R * math.sin(th))
		if i < cfg.count then
			local n = cols[i + 1]
			local reachA = (c.rTop + c.crown) * (1 + c.ellip)
			local reachB = (n.rTop + n.crown) * (1 + n.ellip)
			th -= (reachA + reachB + c.gap) / cfg.radius
		end
	end
	local function maxGroundRing(p: Vector3, r: number): number
		local m = -math.huge
		for a = 0, 330, 30 do
			local g = groundY(p.X + r * math.cos(math.rad(a)), p.Z + r * math.sin(math.rad(a)), 400)
			if g then
				m = math.max(m, g)
			end
		end
		return m
	end
	local grounds = {}
	for i, p in pts do
		grounds[i] = groundY(p.X, p.Z, 400) or 185
	end
	local y = maxGroundRing(pts[1], 10) + cfg.firstClear
	local tops, spires = {}, {}
	for i, p in pts do
		if i > 1 then
			local r = rng:NextNumber(cfg.rise[1], cfg.rise[2])
			y += (cfg.riseOverride and cfg.riseOverride[i]) or (if i == cfg.count then math.min(r, cfg.summitRise) else r)
		end
		local top = Vector3.new(p.X, y, p.Z)
		local g = grounds[i]
		local inward = (C - Vector3.new(p.X, 0, p.Z)).Unit
		local rim = g < cfg.rimBelow
		local big = i == cfg.count
		local c = cols[i]
		local rTop = c.rTop
		local opts = {
			rTop = rTop,
			crown = c.crown,
			rBase = c.rBase,
			ellip = c.ellip,
			seed = 11 + i * 7,
			cap = cfg.caps[i] or "Moss",
			lean = inward * (if rim then 4 else 2) + c.jitter,
			baseY = g - (if rim then 34 else 14),
			ground = g,
		}
		PS.pillar(top, opts)
		tops[i] = { pos = top, radius = rTop + opts.crown }
		-- companion spires on the outer side, well below this top so they never become a shortcut step
		local outward = -inward
		for n = 1, (if big then 3 else rng:NextInteger(1, 2)) do
			local a = math.atan2(outward.Z, outward.X) + rng:NextNumber(-1.0, 1.0)
			local rs = rng:NextNumber(2.2, 3.2) * (if big then 1.3 else 1)
			local dist = rTop * 0.95 + rs * 0.7
			local sp = Vector3.new(p.X + math.cos(a) * dist, 0, p.Z + math.sin(a) * dist)
			local sg = groundY(sp.X, sp.Z, 400) or g
			local sTop = math.max(sg + 4, y - rng:NextNumber(9, 22))
			if sTop <= y - 9 then
				PS.pillar(Vector3.new(sp.X, sTop, sp.Z), {
					spire = true,
					rTop = rs,
					crown = 0,
					rBase = rs * 1.5,
					ellip = 0.25,
					seed = 300 + i * 13 + n,
					cap = "Moss",
					baseY = sg - (if rim then 30 else 10),
					ground = sg,
					lean = Vector3.new(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5)),
				})
				spires[#spires + 1] = Vector3.new(sp.X, sTop, sp.Z)
			end
		end
		task.wait()
	end
	return tops, spires
end

-- Check the climb with JumpSim: nodes are the tops, the spires, and true hillside points around every column
-- (IslandGen.heights tells hillside from stone). Pass = a plain jump reaches nothing, Moonstep reaches every
-- top, and the hop graph is P1 -> P2 -> ... with no skips.
function PS.check(tops: { any }, spires: { Vector3 }): string
	local dev = game:GetService("ServerStorage").NimbaraDev
	local function mod(n: string)
		return require(script.Parent:FindFirstChild(n) or dev[n])
	end
	local IG, spec, JS = mod("IslandGen"), mod("MoonveilSpec"), mod("JumpSim")
	local H = IG.heights(spec, spec.origin, spec.scale)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local function surface(p: Vector3): Vector3
		local h = workspace:Raycast(p + Vector3.new(0, 10, 0), Vector3.new(0, -20, 0), rp)
		return if h then h.Position else p
	end
	local nodes = {}
	for i, t in tops do
		nodes[#nodes + 1] = { name = "P" .. i, pos = surface(t.pos), radius = t.radius - 1 }
	end
	for i, v in spires do
		nodes[#nodes + 1] = { name = "S" .. i, pos = surface(v), radius = 1.5 }
	end
	local ng = 0
	for _, t in tops do
		for _, extra in { 3, 6, 10 } do
			for a = 0, 330, 30 do
				local q = t.pos + Vector3.new(math.cos(math.rad(a)), 0, math.sin(math.rad(a))) * (t.radius + extra)
				local h = workspace:Raycast(Vector3.new(q.X, t.pos.Y + 5, q.Z), Vector3.new(0, -120, 0), rp)
				local real = H(q.X, q.Z)
				-- smooth terrain draws its surface ~1.9 above the generated height (measured: p5 1.57, p95 2.08)
				if h and real and math.abs(h.Position.Y - real - 1.9) < 1.0 then
					ng += 1
					nodes[#nodes + 1] = { name = string.format("g(%.0f,%.0f,%.0f)", h.Position.X, h.Position.Y, h.Position.Z), pos = h.Position, radius = 2, ground = true }
				end
			end
		end
	end
	return string.format("%d nodes, %d hillside\n", #nodes, ng) .. JS.reach(nodes)
end

-- remove the stair: regenerate its box from the island spec (IslandGen.regenerate)
function PS.undo(cfg: any?)
	cfg = cfg or PS.STAIR
	local dev = game:GetService("ServerStorage").NimbaraDev
	local IG = require(script.Parent:FindFirstChild("IslandGen") or dev.IslandGen)
	local spec = require(script.Parent:FindFirstChild("MoonveilSpec") or dev.MoonveilSpec)
	return IG.regenerate(spec, spec.origin, spec.scale, cfg.box[1], cfg.box[2])
end

return PS
