-- MobScope: watches the monsters in a running server and measures how well they behave (task 020).
-- Read-only: it never changes a monster. Install as ServerStorage.NimbaraDev.MobScope; run it on the Server.
--
--   local Scope = require(MobScope)
--   local r = Scope.watch(Combat, { seconds = 20, hz = 10, marks = true })
--   print(r.summary)      -- one readable report; r.events = the raw list
--
-- What it measures, every sample:
--   stacking   two monsters closer than their bodies allow (radius + radius): they are inside each other
--   crowding   a player with more than `crowd` monsters within 9 studs, or two wind-ups landing within 0.4 s
--   stuck      a hunter that wants to close in (more than reach + 3 away) but has moved under 1 stud in 2 s
--   lost       a monster more than its zone's leash + 10 from home, or under the island (60 below home)
--   jitter     facing flips more than 120 degrees within 0.3 s (snapping, not turning)
--   pops       a jump of more than 3x its top speed in one sample (teleport-looking motion)
--   idle spread the nearest-neighbour distance of monsters with no prey (low = they huddle)
-- With marks = true it drops coloured, labelled markers where problems happened (workspace.MobScopeMarks,
-- server-side, safe to delete): red stacking, orange stuck, purple lost, yellow crowding.

local Players = game:GetService("Players")

local Scope = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function mark(folder: Folder, at: Vector3, color: Color3, text: string)
	local p = Instance.new("Part")
	p.Name = "Mark"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * 1.6
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Position = at + Vector3.new(0, 3, 0)
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromOffset(160, 30)
	g.StudsOffset = Vector3.new(0, 2, 0)
	g.AlwaysOnTop = true
	g.MaxDistance = 250
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.3
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Text = text
	t.Parent = g
	g.Parent = p
	p.Parent = folder
end

function Scope.watch(Combat, o)
	o = o or {}
	local seconds, hz = o.seconds or 20, o.hz or 10
	local crowdMax = o.crowd or 3
	local dt = 1 / hz
	local folder
	if o.marks then
		folder = workspace:FindFirstChild("MobScopeMarks") or Instance.new("Folder")
		folder.Name = "MobScopeMarks"
		folder.Parent = workspace
	end
	local hist = {} -- [record] = { {t, pos, yaw} ... }
	local ev = { stacking = 0, crowding = 0, burst = 0, stuck = 0, lost = 0, jitter = 0, pops = 0 }
	local events = {}
	local stackPairs, stuckSeen, lostSeen = {}, {}, {}
	local idleNN, idleN = 0, 0
	local minGap = math.huge
	local hunters, samples = 0, 0
	local kinds = {}
	local t0 = os.clock()
	local function add(kind, at, text, color)
		ev[kind] += 1
		table.insert(events, string.format("%5.1fs %-9s %s", os.clock() - t0, kind, text))
		if folder and at and #folder:GetChildren() < 200 then
			mark(folder, at, color, kind .. ": " .. text:sub(1, 26))
		end
	end
	while os.clock() - t0 < seconds do
		local now = os.clock()
		local list = Combat.enemies()
		samples += 1
		-- pairs: stacking (bodies inside each other), across every species and zone
		for i = 1, #list do
			local a = list[i]
			kinds[a.kind] = (kinds[a.kind] or 0) + 1
			local nn = math.huge
			for j = i + 1, #list do
				local b = list[j]
				local d = flat(a.pos - b.pos).Magnitude
				local body = (a.radius or 2) + (b.radius or 2)
				if math.abs(a.pos.Y - b.pos.Y) < 8 then
					minGap = math.min(minGap, d - body)
					if d < body * 0.85 then
						local key = tostring(a.model) .. tostring(b.model)
						if not stackPairs[key] or now - stackPairs[key] > 2 then
							stackPairs[key] = now
							add("stacking", (a.pos + b.pos) / 2, string.format("%s+%s %.1f apart (bodies %.1f)", a.kind, b.kind, d, body), Color3.fromRGB(255, 60, 60))
						end
					end
				end
			end
			if not a.target then
				for _, b in list do
					if b ~= a and not b.target then
						nn = math.min(nn, flat(a.pos - b.pos).Magnitude)
					end
				end
				if nn < math.huge then
					idleNN += nn
					idleN += 1
				end
			else
				hunters += 1
			end
			-- per-monster history: stuck, jitter, pops, lost
			local h = hist[a] or {}
			hist[a] = h
			table.insert(h, { t = now, pos = a.pos, yaw = a.yaw })
			while #h > 0 and now - h[1].t > 2.2 do
				table.remove(h, 1)
			end
			local root = a.target and Combat.aliveRoot(a.target)
			if root and #h > 2 and now - h[1].t > 1.9 then
				local want = flat(root.Position - a.pos).Magnitude > (a.def.range or 6) + 3
				local moved = flat(a.pos - h[1].pos).Magnitude
				if want and moved < 1 and not a.windup and not a.charging and not (a.stunUntil and now < a.stunUntil) then
					if not stuckSeen[a] or now - stuckSeen[a] > 3 then
						stuckSeen[a] = now
						add("stuck", a.pos, string.format("%s %.0f from prey, moved %.2f in 2s", a.kind, flat(root.Position - a.pos).Magnitude, moved), Color3.fromRGB(255, 150, 40))
					end
				end
			end
			local n = #h
			if n >= 2 then
				local step = flat(h[n].pos - h[n - 1].pos).Magnitude
				local top = (a.def.speed or 10) * (a.def.dart or 1) * 1.6
				if step > top * (h[n].t - h[n - 1].t) * 3 and step > 4 and not a.charging and a.move ~= "blink" then
					add("pops", a.pos, string.format("%s jumped %.1f studs in one sample", a.kind, step), Color3.fromRGB(80, 200, 255))
				end
				if h[n].yaw and h[n - 1].yaw then
					local k = n - 1
					while k > 1 and h[n].t - h[k].t < 0.3 do
						k -= 1
					end
					local d = math.abs((h[n].yaw - h[k].yaw + math.pi) % (2 * math.pi) - math.pi)
					if d > math.rad(120) and h[n].t - h[k].t <= 0.35 then
						add("jitter", nil, string.format("%s turned %.0f deg in %.2fs", a.kind, math.deg(d), h[n].t - h[k].t), nil)
					end
				end
			end
			if a.home then
				local leash = a.zone and a.zone.leash or 100
				local away = flat(a.pos - a.home).Magnitude
				if (away > leash + 10 or a.pos.Y < a.home.Y - 60) and (not lostSeen[a] or now - lostSeen[a] > 5) then
					lostSeen[a] = now
					add("lost", a.pos, string.format("%s %.0f from home (leash %.0f)", a.kind, away, leash), Color3.fromRGB(190, 90, 255))
				end
			end
		end
		-- per player: crowding and attack bursts
		for _, pl in Players:GetPlayers() do
			local root = Combat.aliveRoot(pl)
			if root then
				local near, winds = 0, {}
				for _, a in list do
					if flat(a.pos - root.Position).Magnitude < 9 then
						near += 1
					end
					if a.target == pl and a.windup then
						table.insert(winds, a.windup + (a.windupDur or a.def.windup or 0.6))
					end
				end
				if near > crowdMax then
					add("crowding", root.Position, string.format("%d monsters within 9 of %s", near, pl.Name), Color3.fromRGB(255, 230, 60))
				end
				table.sort(winds)
				for i = 2, #winds do
					if winds[i] - winds[i - 1] < 0.4 then
						ev.burst += 1
					end
				end
			end
		end
		task.wait(dt)
	end
	local kl = {}
	for k, v in kinds do
		table.insert(kl, string.format("%s %.0f", k, v / samples))
	end
	local lines = {
		string.format("MobScope %ds @ %dHz, %d samples. Monsters (avg alive): %s", seconds, hz, samples, table.concat(kl, ", ")),
		string.format("  stacking %d | crowding %d | wind-ups landing within 0.4s %d | stuck %d | lost %d | jitter %d | pops %d", ev.stacking, ev.crowding, ev.burst, ev.stuck, ev.lost, ev.jitter, ev.pops),
		string.format("  closest any two bodies came: %.1f studs apart (negative = overlapping) | idle nearest neighbour avg %.1f | hunter-samples %d",
			if minGap < math.huge then minGap else 0, if idleN > 0 then idleNN / idleN else 0, hunters),
	}
	for i = 1, math.min(#events, o.listEvents or 25) do
		table.insert(lines, "  " .. events[i])
	end
	return { summary = table.concat(lines, "\n"), events = events, counts = ev, minGap = minGap }
end

return Scope
