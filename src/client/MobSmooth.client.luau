-- MobSmooth (client): monsters glide instead of stepping (task 019, "the smoothest animation possible").
--
-- The server moves each monster by writing its anchored Root's CFrame every Heartbeat. Those writes reach a
-- client at network rate, unevenly spaced, and are shown as they land, so a monster steps and jitters (measured
-- in Studio before this script: per-frame steps varied by 94% of their mean, single-frame jumps of 2.3 studs).
-- Here every replicated Root CFrame becomes a snapshot with a de-jittered timestamp; each frame the Root is
-- drawn DELAY seconds in the past, interpolated between the two snapshots around that moment, then eased
-- toward that with a short critically-damped follow so no frame ever jumps. A move longer than SNAP studs
-- between snapshots (spawn, blink, respawn) is taken at once. Purely visual: hits, health and AI stay on the
-- server. Runs before the camera, so lock-on follows the smoothed monster.
--
-- workspace attribute MobSmoothOff = true turns it off (for A/B checks).

local RunService = game:GetService("RunService")
local MobPose = require(script.Parent:WaitForChild("MobPose"))

local DELAY = 0.1 -- seconds behind the newest snapshot
local SNAP = 10 -- studs between snapshots that count as a teleport
local FOLLOW = 0.05 -- seconds: time constant of the final ease
local KEEP = 12 -- snapshots kept per monster

type Mob = {
	root: BasePart,
	snaps: { { t: number, cf: CFrame } },
	shown: CFrame?,
	drawn: CFrame?,
	writing: boolean,
	interval: number,
	conn: RBXScriptConnection?,
}

local mobs: { [Model]: Mob } = {}

local function push(m: Mob, cf: CFrame)
	local now = os.clock()
	local snaps = m.snaps
	local last = snaps[#snaps]
	local t = now
	if last then
		local gap = now - last.t
		m.interval += (math.clamp(gap, 0.004, 0.25) - m.interval) * 0.1
		-- a packet that arrives late or early is placed where the steady rhythm says it belongs, but never in
		-- the future and never more than 50 ms off its arrival
		t = math.clamp(last.t + m.interval, now - 0.05, now)
		if (cf.Position - last.cf.Position).Magnitude > SNAP then
			table.clear(snaps)
			m.shown = cf
			t = now
		end
	end
	table.insert(snaps, { t = t, cf = cf })
	if #snaps > KEEP then
		table.remove(snaps, 1)
	end
end

local function detach(model: Instance)
	local m = mobs[model]
	if m then
		if m.conn then
			m.conn:Disconnect()
		end
		mobs[model] = nil
	end
end

local function attach(model: Model, root: BasePart)
	detach(model)
	local m: Mob = { root = root, snaps = {}, shown = nil, drawn = nil, writing = false, interval = 1 / 30 }
	push(m, root.CFrame)
	m.conn = root:GetPropertyChangedSignal("CFrame"):Connect(function()
		-- signals may be deferred, so our own write can arrive here after the frame: a CFrame equal to the one
		-- we drew is ours, anything else came from the server
		local cf = root.CFrame
		-- (MobFx lays its bob over our glide in the same frame: that is local too, never a snapshot)
		if not m.writing and cf ~= m.drawn and not MobPose.isLocal(root, cf) then
			push(m, cf)
		end
	end)
	mobs[model] = m
end

-- with streaming a monster's model can arrive long before its Root (and lose it again when far away), so
-- the Root is followed as it comes and goes
local function track(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local function consider(c: Instance)
		if c.Name == "Root" and c:IsA("BasePart") then
			attach(model, c)
		end
	end
	local r = model:FindFirstChild("Root")
	if r then
		consider(r)
	end
	model.ChildAdded:Connect(consider)
	model.ChildRemoved:Connect(function(c)
		local m = mobs[model]
		if m and m.root == c then
			detach(model)
		end
	end)
end

local function untrack(model: Instance)
	detach(model)
end

local function sample(snaps, t: number): CFrame
	local n = #snaps
	if t >= snaps[n].t then
		return snaps[n].cf
	end
	if t <= snaps[1].t then
		return snaps[1].cf
	end
	for i = n - 1, 1, -1 do
		local a = snaps[i]
		if a.t <= t then
			local b = snaps[i + 1]
			local span = b.t - a.t
			local k = if span > 1e-6 then (t - a.t) / span else 1
			return a.cf:Lerp(b.cf, k)
		end
	end
	return snaps[n].cf
end

local function watchFolder(enemies: Instance)
	for _, c in enemies:GetChildren() do
		task.spawn(track, c)
	end
	enemies.ChildAdded:Connect(function(c)
		task.spawn(track, c)
	end)
	enemies.ChildRemoved:Connect(untrack)
end

task.spawn(function()
	local raid = workspace:WaitForChild("Raid", math.huge)
	watchFolder(raid:WaitForChild("Enemies", math.huge))
end)

-- Camera - 2: MobFx (Camera - 1) lays the body pose over this glide, then the camera follows both
RunService:BindToRenderStep("MobSmooth", Enum.RenderPriority.Camera.Value - 2, function(dt)
	if workspace:GetAttribute("MobSmoothOff") then
		return
	end
	local now = os.clock()
	local k = 1 - math.exp(-dt / FOLLOW)
	for model, m in mobs do
		local root = m.root
		if not root.Parent then
			untrack(model)
			continue
		end
		local snaps = m.snaps
		if #snaps == 0 then
			continue
		end
		local want = sample(snaps, now - DELAY)
		local shown = m.shown
		if not shown or (shown.Position - want.Position).Magnitude > SNAP then
			shown = want
		else
			shown = shown:Lerp(want, k)
		end
		m.shown = shown
		m.writing = true
		MobPose.write(root, shown)
		m.drawn = root.CFrame
		m.writing = false
	end
end)
