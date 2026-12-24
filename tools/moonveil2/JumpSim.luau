-- JumpSim: does a jump route work, and does it work only the way it should? A ballistic simulation of the
-- player (a sphere the size of Nimbara's 1/1.7 avatar) against the real terrain and parts, with the game's
-- own numbers, run from many run-ups and leap timings. Built for the Petal Stair: every hop must succeed with
-- the Moonstep leap and fail with a plain jump, and nothing (spires, slopes, ground) may skip the climb.
--
--   local JS = require(ServerStorage.NimbaraDev.JumpSim)
--   JS.hop(fromTop, fromR, toTop, toR, {leap = true}) -> ok, bestLanding, wins, tries   (leap glides too unless
--                                                        glide = false)
--   JS.reach(nodes, opts) -> report string      nodes = {{name=, pos=, radius=, ground=bool}, ...}
--
-- Physics (measured in Play on 2026-12-24): gravity 196.2, JumpHeight 4.24 (take-off 28.8 studs/s), walk
-- 14 studs/s, Moonstep leap sets vertical speed 44 and scales horizontal speed by 1.08, holding jump glides at
-- -8.5 studs/s (Moonstep.client).
-- The simulation is a little generous to the player (full speed from the first frame, perfect steering), so a
-- step that fails here fails in game, and margins are reported so a pass is not a hair's breadth.

local JS = {}

JS.G = 196.2
JS.JUMP_H = 4.24
JS.WALK = 14
JS.LEAP_V = 44
JS.LEAP_H = 1.08
JS.GLIDE_FALL = -8.5
JS.GLIDE_EASE = 0.3
JS.RADIUS = 0.8 -- avatar half-width
JS.DT = 1 / 120
JS.FLOOR = math.cos(math.rad(46)) -- Moonveil's climb limit (MoonveilSafety CLIMB_LIMIT): steeper ground is a wall
JS.LAND_TOL = 0.8 -- a landing counts this far below the target's top (smooth terrain rounds the disc's edge)

local function params(ignore: { Instance }?): RaycastParams
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore or {}
	rp.RespectCanCollide = true
	return rp
end

-- one jump: feet start at `start`, run toward `aim` (xz). leapAt: seconds after take-off, or nil. glide: hold
-- jump after the leap; once falling faster than GLIDE_FALL the glide catches the fall (Moonstep.client)
local function simulate(start: Vector3, aim: Vector3, leapAt: number?, rp: RaycastParams, glide: boolean?)
	local r = JS.RADIUS
	local pos = start + Vector3.new(0, r + 0.05, 0)
	local dir = (aim - start) * Vector3.new(1, 0, 1)
	dir = if dir.Magnitude > 1e-3 then dir.Unit else Vector3.new(1, 0, 0)
	local vel = dir * JS.WALK + Vector3.new(0, math.sqrt(2 * JS.G * JS.JUMP_H), 0)
	local t = 0
	local leapt = false
	local glideAt: number?, glideFrom = nil, 0
	local peak = pos.Y
	while t < 3 do
		t += JS.DT
		if leapAt and not leapt and t >= leapAt then
			leapt = true
			vel = Vector3.new(vel.X * JS.LEAP_H, JS.LEAP_V, vel.Z * JS.LEAP_H)
		end
		-- steer: the player holds toward the aim the whole time (air control at walk speed)
		local flat = (aim - pos) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.6 then
			local want = flat.Unit * JS.WALK * (if leapt then JS.LEAP_H else 1)
			vel = Vector3.new(want.X, vel.Y, want.Z)
		else
			vel = Vector3.new(0, vel.Y, 0)
		end
		vel += Vector3.new(0, -JS.G * JS.DT, 0)
		if glide and leapt and (glideAt or vel.Y < JS.GLIDE_FALL) then
			-- Moonstep's hold: a vertical LinearVelocity eased (quadratic ease-out) from the fall's speed at the
			-- catch to GLIDE_FALL over GLIDE_EASE seconds; it overrides gravity while on
			if not glideAt then
				glideAt, glideFrom = t, vel.Y
			end
			local k = math.clamp((t - glideAt) / JS.GLIDE_EASE, 0, 1)
			k = 1 - (1 - k) * (1 - k)
			vel = Vector3.new(vel.X, glideFrom + (JS.GLIDE_FALL - glideFrom) * k, vel.Z)
		end
		local step = vel * JS.DT
		local hit = workspace:Spherecast(pos, r, step, rp)
		if hit then
			pos += step.Unit * math.max(hit.Distance - 0.02, 0)
			if hit.Normal.Y > JS.FLOOR and vel.Y <= 0 then
				return pos - Vector3.new(0, r, 0), peak, t
			end
			-- wall, ceiling or ground too steep to stand on: lose the velocity into it and keep going (a humanoid
			-- slides down a wall, and off a slope past the climb limit)
			local into = vel:Dot(hit.Normal)
			if into < 0 then
				vel -= hit.Normal * into
			end
		else
			pos += step
		end
		peak = math.max(peak, pos.Y)
		if pos.Y < start.Y - 40 then
			break
		end
	end
	return nil, peak, t
end
JS.simulate = simulate

-- the edge of a top facing a target: walk out from the top's middle as a player would, for as long as the
-- ground stays walkable (no steeper than the climb limit, no step up or down past 1.2 studs in half a stud).
-- A domed crown can be walked down to its lip; a ridge rising toward the target (the two touch) stops it.
local function edgePoint(top: Vector3, toward: Vector3, rp: RaycastParams): Vector3
	local d = (toward - top) * Vector3.new(1, 0, 1)
	local u = d.Unit
	local last = top
	for s = 0.5, d.Magnitude, 0.5 do
		local p = top + u * s
		local h = workspace:Raycast(Vector3.new(p.X, last.Y + 3, p.Z), Vector3.new(0, -6, 0), rp)
		if not h or h.Normal.Y < JS.FLOOR or math.abs(h.Position.Y - last.Y) > 1.2 or h.Position.Y > top.Y + 1.2 then
			break
		end
		last = h.Position
	end
	return last
end
JS.edgePoint = edgePoint

-- after landing: is this the target top, and can the player walk from here to its middle? Every half stud on
-- the way must be ground no steeper than the climb limit, rising or falling no more than a step, and the
-- landing itself within LAND_TOL of the top's height or on its crown (inside 1.6 x its radius: the ellipse and
-- the crown's lip reach past the nominal radius).
function JS.walkTo(land: Vector3, toTop: Vector3, toR: number, rp: RaycastParams): boolean
	local flat = (toTop - land) * Vector3.new(1, 0, 1)
	if flat.Magnitude > toR * 1.6 or land.Y < toTop.Y - 3 then
		return false
	end
	if flat.Magnitude <= toR and land.Y >= toTop.Y - JS.LAND_TOL then
		return true
	end
	local u = flat.Unit
	local last = land.Y
	for s = 0.5, flat.Magnitude, 0.5 do
		local p = land + u * s
		local h = workspace:Raycast(Vector3.new(p.X, last + 3, p.Z), Vector3.new(0, -6, 0), rp)
		if not h or h.Normal.Y < JS.FLOOR or math.abs(h.Position.Y - last) > 1.2 then
			return false
		end
		last = h.Position.Y
	end
	return last >= toTop.Y - JS.LAND_TOL
end

-- from one top to another: tries run-ups (take-off 0.5 to 3 studs back from the edge, a few aim offsets) and,
-- with a leap, leap timings from 0.1 to 0.6 s. Success = landing on ground no steeper than the climb limit on
-- the target, from where the player can walk to its middle (JS.walkTo). Returns ok, best landing, successful tries, total tries.
function JS.hop(fromTop: Vector3, fromR: number, toTop: Vector3, toR: number, opts: any?)
	opts = opts or {}
	local rp = params(opts.ignore)
	local edge = edgePoint(fromTop, toTop, rp)
	local back = ((fromTop - edge) * Vector3.new(1, 0, 1))
	back = if back.Magnitude > 1e-3 then back.Unit else Vector3.zero
	local side = Vector3.new(-back.Z, 0, back.X)
	local wins, tries = 0, 0
	local best = nil
	local leaps = if opts.leap then { 0.1, 0.16, 0.22, 0.3, 0.4, 0.5, 0.6 } else { false }
	for _, b in { 0.5, 1.5, 3 } do
		for _, off in { -1.5, 0, 1.5 } do
			for _, la in leaps do
				tries += 1
				local start = edge + back * b
				local g = workspace:Raycast(start + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), rp)
				if g then
					start = g.Position
				end
				local aim = toTop + side * off
				local land = simulate(start, aim, if la then la else nil, rp, opts.leap and opts.glide ~= false)
				if land and JS.walkTo(land, toTop, toR, rp) then
					wins += 1
					best = best or land
				end
			end
		end
	end
	return wins > 0, best, wins, tries
end

-- why does a hop fail? The ground profile between two tops (height/normal.Y every stud), the take-off edge,
-- and where each leap timing lands (and whether walkTo accepts it).
function JS.trace(fromTop: Vector3, toTop: Vector3, toR: number, opts: any?): string
	opts = opts or {}
	local rp = params(opts.ignore)
	local out = {}
	local d = (toTop - fromTop) * Vector3.new(1, 0, 1)
	local prof = {}
	for s = 0, d.Magnitude, 1 do
		local p = fromTop + d.Unit * s
		local h = workspace:Raycast(Vector3.new(p.X, math.max(fromTop.Y, toTop.Y) + 20, p.Z), Vector3.new(0, -200, 0), rp)
		prof[#prof + 1] = string.format("%d:%.1f/%.2f", s, if h then h.Position.Y else -1, if h then h.Normal.Y else 0)
	end
	out[1] = string.format("from %.1f to %.1f (rise %.1f), %.1f apart", fromTop.Y, toTop.Y, toTop.Y - fromTop.Y, d.Magnitude)
	out[2] = table.concat(prof, " ")
	local edge = edgePoint(fromTop, toTop, rp)
	out[3] = string.format("take-off edge %.1f from the middle, y %.1f", ((edge - fromTop) * Vector3.new(1, 0, 1)).Magnitude, edge.Y)
	for _, la in { 0.12, 0.18, 0.24, 0.3, 0.4 } do
		local land, peak, t = simulate(edge, toTop, la, rp, opts.glide ~= false)
		out[#out + 1] = string.format("  leap at %.2fs: peak %.1f, %s", la, peak, if land
			then string.format("lands (%.1f,%.1f,%.1f) %.1f from the middle after %.2fs%s", land.X, land.Y, land.Z,
				((land - toTop) * Vector3.new(1, 0, 1)).Magnitude, t, if JS.walkTo(land, toTop, toR, rp) then " OK" else " (not on the top)")
			else "no landing")
	end
	return table.concat(out, "\n")
end

-- the climb's whole graph: every ordered pair of nodes, with and without the leap. Ground nodes are points on
-- the hill around the climb (anyone can stand there). Reports which tops can be reached from the ground by
-- each kind of jump, and every hop that should not work but does.
function JS.reach(nodes: { any }, opts: any?): string
	opts = opts or {}
	local lines = {}
	local function reachable(useLeap: boolean): { [number]: boolean }
		local seen = {}
		local queue = {}
		for i, n in nodes do
			if n.ground then
				seen[i] = true
				table.insert(queue, i)
			end
		end
		while #queue > 0 do
			local a = table.remove(queue, 1)
			for b, nb in nodes do
				if not seen[b] and not nb.ground then
					local na = nodes[a]
					local dist = ((nb.pos - na.pos) * Vector3.new(1, 0, 1)).Magnitude
					-- a sim per pair is slow: skip pairs no jump could span (10 higher, or a gap past 14 with glide)
					if nb.pos.Y - na.pos.Y < 10 and dist - na.radius - nb.radius < 14 then
						local ok, _, wins, tries = JS.hop(na.pos, na.radius, nb.pos, nb.radius, { leap = useLeap, ignore = opts.ignore })
						if ok then
							seen[b] = true
							table.insert(queue, b)
							-- wins/tries: how forgiving the hop is across run-ups, aims and leap timings
							table.insert(lines, string.format("  %s %s -> %s  (%d/%d)", if useLeap then "leap " else "plain", na.name, nb.name, wins, tries))
						end
					end
				end
			end
		end
		return seen
	end
	local plain = reachable(false)
	local leap = reachable(true)
	local okPlain, okLeap = {}, {}
	for i, n in nodes do
		if not n.ground then
			if plain[i] then
				table.insert(okPlain, n.name)
			end
			if leap[i] then
				table.insert(okLeap, n.name)
			end
		end
	end
	table.insert(lines, 1, "reachable with a plain jump: " .. (if #okPlain > 0 then table.concat(okPlain, " ") else "none"))
	table.insert(lines, 2, "reachable with Moonstep: " .. table.concat(okLeap, " "))
	return table.concat(lines, "\n")
end

return JS
