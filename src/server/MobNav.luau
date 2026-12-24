-- MobNav: monsters that walk among real buildings, rocks and trees (Moonveil's zones set nav = true).
--
-- steer:   before it moves, a beast feels ahead with a body-sized sphere and turns to the nearest open
--          way round anything in its path (it keeps to one side of an obstacle so it doesn't dither).
-- resolve: after it moves, the step it took is swept against the world: it stops at a wall and
--          slides along it, never passing through. A ledge up to its hop height it hops onto; a wall
--          higher than that it can't climb. Knock-back and lunges are swept the same way.
-- lift:    the arc of a hop, added to its height.
-- clearTo: how far along a line a blink or a pounce can go before something solid is in the way.
-- ceiling: the underside of a cave roof above a flier, so a bat never rises through rock.
local MobNav = {}

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true -- monsters wade and swim; a water surface is neither a wall nor a ledge

-- deep water: the Moonveil lagoon is real Terrain water a player swims in; beasts keep to the shallows
local water = RaycastParams.new()
water.FilterType = Enum.RaycastFilterType.Include
water.FilterDescendantsInstances = { workspace.Terrain }
water.IgnoreWater = false
local DEEP = 3.5
local function depthAt(feet: Vector3): number
	local hit = workspace:Raycast(feet + Vector3.new(0, 30, 0), Vector3.new(0, -30.2, 0), water)
	if hit and hit.Material == Enum.Material.Water then
		return hit.Position.Y - feet.Y
	end
	return 0
end

local groundFn: (Vector3) -> Vector3
local ignoreFn: () -> { Instance }

function MobNav.init(ground: (Vector3) -> Vector3, ignore: () -> { Instance })
	groundFn, ignoreFn = ground, ignore
end

local lastRefresh = 0
local function refresh()
	local now = os.clock()
	if now - lastRefresh > 0.25 then
		lastRefresh = now
		params.FilterDescendantsInstances = ignoreFn()
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- the body sphere's radius, and the tallest step it can take in a hop
local function dims(e): (number, number)
	local s = e.scale or 1
	local r = math.clamp((e.radius or 2) * 0.55, 0.8, 2.6)
	return r, (e.def.jump or 2.4) * s
end

-- where the sweep runs from: chest height for walkers (so a low ledge passes underneath and can be
-- hopped), the body's own height for fliers
local function sweepFrom(e, at: Vector3): (Vector3, Vector3)
	if e.def.ground then
		local feet = groundFn(at)
		local r, step = dims(e)
		return feet + Vector3.new(0, step + r + 0.25, 0), feet
	end
	return at, at
end

local function probe(e, dir: Vector3, dist: number): boolean
	local o, feet = sweepFrom(e, e.pos)
	local r, step = dims(e)
	if workspace:Spherecast(o, r, dir * dist, params) then
		return false
	end
	if e.def.ground then
		local ahead = groundFn(e.pos + dir * dist)
		local rise = ahead.Y - feet.Y
		-- a ledge too tall to hop, or a drop off a cliff
		if rise > step + 0.3 or rise < -(e.def.drop or 12) then
			return false
		end
		-- no wading out into water over its head (unless it's already there, so it can climb back out)
		if depthAt(ahead) > DEEP and depthAt(feet) <= DEEP then
			return false
		end
	end
	return true
end

local TRY = { 0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 2.0, -2.0, 2.6, -2.6 }

function MobNav.steer(e, want: Vector3, now: number): Vector3
	local speed = want.Magnitude
	if speed < 0.1 then
		return want
	end
	local d = want.Unit
	-- re-plan a few times a second, or straight away if where it wants to go has changed a lot
	if e.navAt and now - e.navAt < 0.15 and e.navWant and e.navWant:Dot(d) > 0.95 then
		return e.navDir * speed * (e.navSlow or 1)
	end
	refresh()
	local look = math.clamp(speed * 0.45, 2.5, 7) + dims(e)
	local side = e.navSide or (if math.random() < 0.5 then 1 else -1)
	for _, a in TRY do
		local turn = a * side
		local dir = CFrame.Angles(0, turn, 0):VectorToWorldSpace(d)
		if probe(e, dir, look) then
			if a ~= 0 then
				-- keep going round the same side of this obstacle
				e.navSide = if turn > 0 then 1 else -1
			end
			e.navAt, e.navWant, e.navDir = now, d, dir
			e.navSlow = if math.abs(a) > 1.2 then 0.6 else 1
			e.navStuck = nil
			return dir * speed * e.navSlow
		end
	end
	-- boxed in: stand, and try the other way round next time
	e.navSide = -side
	e.navAt, e.navWant, e.navDir, e.navSlow = now, d, Vector3.zero, 0
	e.navStuck = e.navStuck or now
	return Vector3.zero
end

function MobNav.resolve(e, now: number)
	local prev = e.navPrev
	if not prev then
		e.navPrev = e.pos
		return
	end
	local mv = flat(e.pos - prev)
	local dist = mv.Magnitude
	if dist < 0.01 then
		return
	end
	refresh()
	local r, step = dims(e)
	local o, feet = sweepFrom(e, prev)
	local hit = workspace:Spherecast(o, r, mv, params)
	local pos = e.pos
	if hit then
		-- stop at the wall and slide along it with what's left of the step
		local n = flat(hit.Normal)
		n = if n.Magnitude > 0.01 then n.Unit else -mv.Unit
		local allowed = math.max(0, hit.Distance - 0.05)
		local at = prev + mv.Unit * allowed
		local rest = mv - mv.Unit * allowed
		local slide = rest - n * rest:Dot(n)
		if slide.Magnitude > 0.01 and not workspace:Spherecast(Vector3.new(at.X, o.Y, at.Z), r, slide, params) then
			at += slide
		end
		pos = Vector3.new(at.X, pos.Y, at.Z)
		local into = (e.vel or Vector3.zero):Dot(n)
		if into < 0 then
			e.vel -= n * into
		end
	end
	if e.def.ground and e.home and feet.Y < e.home.Y - 60 then
		-- lost under the map (a Petalwolf sat on Moonveil's Ledge43, under the surface tiles, ~95 studs
		-- below its pack's home, where the down-ray from just above it kept finding the ledge): send it home
		e.pos, e.navPrev, e.vel = e.home, e.home, Vector3.zero
		return
	end
	if e.def.ground then
		local rise = groundFn(pos).Y - feet.Y
		if rise > step + 0.3 then
			-- a wall too tall to climb: it stays where it was
			pos = Vector3.new(prev.X, pos.Y, prev.Z)
			e.vel = Vector3.zero
		elseif rise < -(e.def.drop or 12) then
			-- a cliff edge: steer won't walk off one, and knock-back or a lunge mustn't carry it off either
			-- (a Petalwolf ended on Moonveil's Ledge43, ~95 studs below its pack's rim-side home)
			pos = Vector3.new(prev.X, pos.Y, prev.Z)
			e.vel = Vector3.zero
		elseif rise > 1.1 and not (e.hopAt and now - e.hopAt < 0.4) then
			e.hopAt, e.hopH = now, rise
		end
	end
	e.pos = pos
	e.navPrev = pos
end

function MobNav.lift(e, now: number): number
	if not e.hopAt then
		return 0
	end
	local t = (now - e.hopAt) / 0.38
	if t >= 1 then
		return 0
	end
	return math.sin(t * math.pi) * (0.9 + (e.hopH or 1) * 0.45) * (e.scale or 1)
end

-- the furthest point from `from` toward `to` that a body of radius r can reach
function MobNav.clearTo(from: Vector3, to: Vector3, r: number): Vector3
	refresh()
	local d = to - from
	if d.Magnitude < 0.05 then
		return to
	end
	local hit = workspace:Spherecast(from, r, d, params)
	if not hit then
		return to
	end
	return from + d.Unit * math.max(0, hit.Distance - 0.3)
end

-- the lowest roof above a flier (or math.huge in the open)
function MobNav.ceiling(at: Vector3, floorY: number): number
	refresh()
	local hit = workspace:Raycast(Vector3.new(at.X, floorY + 0.5, at.Z), Vector3.new(0, 40, 0), params)
	return if hit then hit.Position.Y else math.huge
end

return MobNav
