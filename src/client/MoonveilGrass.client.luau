--!nonstrict
-- MoonveilGrass (client, model rework 2026-12-25): painted anime grass that feels the wind and parts when you
-- walk through it (the user's reference: soft blades, gusts rolling across the field as light and shade).
--
-- Tufts of curved, tapered blades (dark at the root, sunlit at the tip, two-sided) are made once with MeshForge,
-- baked, and cloned onto the island's grass in 16-stud cells round the camera (built as you approach, dropped as
-- you leave; never on paths, rock or water, never inside the safe ring's dais). Every frame each tuft near the
-- camera leans about its root:
--   wind: a travelling wave (gusts that roll across the field in the wind's direction) plus a small flutter,
--   push: any character within PUSH_R bends the tufts away from it; they snap aside quickly and ease back slowly,
--         like real grass brushing past legs.
-- Leans are springs (no frame ever jumps) and all moves go out in one BulkMoveTo.
local Players = game:GetService("Players")
local Quality = require(script.Parent:WaitForChild("Quality"))
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local island = workspace:WaitForChild("MoonveilNew", 20)
if not island then
	return
end
local Forge = require(ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("MeshForge"))

local CELL = 16
local RADIUS = 92 -- tufts exist within this of the camera
local ANIM_R = 64 -- and move within this (beyond, they rest; too small on screen to see)
local PER_CELL = 26
local PUSH_R = 4.9
local WIND = Vector3.new(0.82, 0, 0.57).Unit
local GRASSY = {
	[Enum.Material.Grass] = true,
	[Enum.Material.LeafyGrass] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Mud] = false,
}

-- ------------------------------------------------------------------------------------------------ the tufts
local ROOT = Color3.fromRGB(30, 70, 52)
local MID = Color3.fromRGB(62, 128, 76)
local TIP = Color3.fromRGB(156, 204, 116)
local TIP_DUSK = Color3.fromRGB(176, 196, 150)

local function tuft(seed: number, height: number, blades: number, tipColour: Color3)
	local rng = Random.new(seed)
	local f = Forge.new()
	for i = 1, blades do
		local ang = (i / blades) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local r0 = rng:NextNumber(0.05, 0.45)
		local base = Vector3.new(math.cos(ang) * r0, 0, math.sin(ang) * r0)
		local h = height * rng:NextNumber(0.6, 1.15)
		local lean = Vector3.new(math.cos(ang), 0, math.sin(ang)) * h * rng:NextNumber(0.25, 0.55)
		local w = rng:NextNumber(0.13, 0.22) * (height / 2.4 + 0.4)
		local side = Vector3.new(-math.sin(ang), 0, math.cos(ang))
		local twist = rng:NextNumber(-0.6, 0.6)
		local tint = rng:NextNumber(-0.06, 0.06)
		-- a blade: a tapered strip that rises and arcs outward (quadratic), slightly twisted
		f:sheet(function(u, v)
			local t = v
			local arc = base + lean * (t * t) + Vector3.new(0, h * t, 0)
			local wv = w * math.max(.013,(1 - t) ^ .8)
			local sd = side * math.cos(twist*t) + Vector3.new(math.cos(ang),0,math.sin(ang))*math.sin(twist*t)
			return arc + sd * (u - 0.5) * wv
		end, 1, 4, function(u, v)
			local c = if v < 0.45 then ROOT:Lerp(MID, v / 0.45) else MID:Lerp(tipColour, (v - 0.45) / 0.55)
			return Color3.new(math.clamp(c.R + tint, 0, 1), math.clamp(c.G + tint * 1.2, 0, 1), math.clamp(c.B + tint * 0.5, 0, 1))
		end, true)
	end
	-- anime grass is lit as a field, not blade by blade: every normal points up (slightly toward the sun side)
	f.NC = {}
	for i = 1, #f.P do
		f.NC[i] = Vector3.new(0.12, 1, -0.08).Unit
	end
	local part = f:build(nil, { static = true })
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.CastShadow = false
	part.Name = "GrassTuft"
	return part
end

local templates = {}
local offsets = {} -- each template's pivot: its root, below the mesh's centre
task.spawn(function()
	for k = 1, 6 do
		local h = ({ 1.9, 2.4, 2.9, 2.2, 3.4, 1.6 })[k]
		local p = tuft(k * 101, h, 9 + (k % 3) * 2, if k % 2 == 0 then TIP_DUSK else TIP)
		templates[k] = p
		offsets[k] = p.Size.Y / 2 - 0.15 -- the mesh is centred; the root sits half its height below
	end
end)

-- ------------------------------------------------------------------------------------------------ the field
local folder = Instance.new("Folder")
folder.Name = "MoonveilGrass"
folder.Parent = workspace

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
rp.IgnoreWater = false

-- keep-out: the arrival dais, paths' stepping stones and solid props are found by a short upward check
local solid = RaycastParams.new()
solid.FilterType = Enum.RaycastFilterType.Include
solid.FilterDescendantsInstances = { island }
solid.RespectCanCollide = true

local cells = {} -- key -> { tufts = { {part, root CFrame, leanX, leanZ, vx, vz, phase} } }
local tufts = {} -- flat list of live tuft records

local function hash(x: number, z: number): number
	return (x * 73856093 + z * 19349663) % 2147483647
end

local function buildCell(cx: number, cz: number)
	local key = cx .. ":" .. cz
	local rec = { list = {} }
	cells[key] = rec
	local rng = Random.new(hash(cx, cz))
	local made = 0
	for i = 1, PER_CELL * 2 do
		if made >= PER_CELL then
			break
		end
		-- clumped: half the tufts gather round a few seeds in the cell, like real meadow growth
		local x = (cx + rng:NextNumber()) * CELL
		local z = (cz + rng:NextNumber()) * CELL
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -900, 0), rp)
		if hit and GRASSY[hit.Material] and hit.Normal.Y > 0.72 then
			if not workspace:Raycast(hit.Position - Vector3.new(0, 0.5, 0), Vector3.new(0, 3, 0), solid) then
				local k = rng:NextInteger(1, #templates)
				local t = templates[k]
				if t then
					local p = t:Clone()
					local yaw = rng:NextNumber(0, math.pi * 2)
					local s = rng:NextNumber(0.8, 1.25)
					if s ~= 1 then
						p.Size *= s
					end
					-- stand on the slope a little (tilted halfway toward the ground's normal)
					local up = (Vector3.yAxis + hit.Normal).Unit
					local rootCF = CFrame.lookAt(hit.Position, hit.Position + up) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, yaw, 0)
					local lift = offsets[k] * s
					p.CFrame = rootCF * CFrame.new(0, lift, 0)
					p.Parent = folder
					local r = { p, rootCF, 0, 0, 0, 0, rng:NextNumber(0, 6.28), lift, hit.Position }
					table.insert(rec.list, r)
					table.insert(tufts, r)
					made += 1
				end
			end
		end
	end
end

local function dropCell(key: string)
	local rec = cells[key]
	for _, r in rec.list do
		r[1]:Destroy()
		r.dead = true
	end
	cells[key] = nil
end

-- ------------------------------------------------------------------------------------------------ motion
local parts, cfs = {}, {}
local lastScan = 0
local pending = {}
-- Keep the camera stream inside the new island even with streaming enabled.
local function inField(x,z)
	return x>=1010 and x<=2100 and z>=390 and z<=1530
end

RunService.Heartbeat:Connect(function()
	if #templates < 6 then
		return
	end
	local now = os.clock()
	local cam = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	if not cam then return end
	if now - lastScan > 0.5 then
		lastScan = now
		local ccx, ccz = math.floor(cam.X / CELL), math.floor(cam.Z / CELL)
		local radius = RADIUS * math.min(1, Quality.scale()) -- the Graphics setting
		local n = math.ceil(radius / CELL)
		local want = {}
		for dx = -n, n do
			for dz = -n, n do
				local cx, cz = ccx + dx, ccz + dz
				local centre = Vector3.new((cx + 0.5) * CELL, cam.Y, (cz + 0.5) * CELL)
				if inField(centre.X,centre.Z) and (centre - cam).Magnitude <= radius + CELL then
					local key = cx .. ":" .. cz
					want[key] = true
					if not cells[key] and not pending[key] then
						pending[key] = { cx, cz, (centre - cam).Magnitude }
					end
				end
			end
		end
		for key in cells do
			if not want[key] then
				dropCell(key)
			end
		end
		for key in pending do
			if not want[key] then
				pending[key] = nil
			end
		end
		-- forget dead records
		local live = {}
		for _, r in tufts do
			if not r.dead then
				table.insert(live, r)
			end
		end
		tufts = live
	end
	-- build the nearest pending cell, at most two a frame (no hitch)
	for _ = 1, 2 do
		local bestK, best = nil, math.huge
		for key, p in pending do
			if p[3] < best then
				bestK, best = key, p[3]
			end
		end
		if not bestK then
			break
		end
		local p = pending[bestK]
		pending[bestK] = nil
		buildCell(p[1], p[2])
	end
end)

local chars = {}
local previous = setmetatable({}, {__mode = "k"})
local function brush(root, dt, cam)
	local at = root.Position
	local before = previous[root] or at
	previous[root] = at
	local delta = at - before
	if delta.Magnitude > 10 then delta = Vector3.zero end
	if (at - cam).Magnitude > ANIM_R + 15 then return end
	local speed = math.min(1, delta.Magnitude / math.max(dt * 16, .001))
	table.insert(chars, {at, delta, speed})
end
local frameNo = 0
RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 1 / 20)
	if #tufts==0 then return end
	frameNo += 1
	local t = os.clock()
	-- detail by distance (2026-12-28 perf pass, this loop cost ~4 ms a frame): tufts close by move every frame,
	-- mid-range every 2nd, far every 3rd; the Graphics setting shrinks the moving area
	local animR = ANIM_R * math.clamp(Quality.scale(), 0.55, 1)
	local animR2 = animR * animR
	local cam = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
	if not cam then return end
	table.clear(chars)
	for _, plr in Players:GetPlayers() do
		local c = plr.Character
		local hrp = c and c:FindFirstChild("HumanoidRootPart")
		if hrp then
			brush(hrp, dt, cam)
		end
	end
	-- creatures brush the grass too
	local raid = workspace:FindFirstChild("Raid")
	local mobs = (raid and raid:FindFirstChild("Enemies")) or workspace:FindFirstChild("Mobs") or workspace:FindFirstChild("Enemies")
	if mobs then
		for _, m in mobs:GetChildren() do
			local root = m:IsA("Model") and (m.PrimaryPart or m:FindFirstChild("HumanoidRootPart"))
			if root and (root.Position - cam).Magnitude < ANIM_R then
				brush(root, dt, cam)
			end
		end
	end
	table.clear(parts)
	table.clear(cfs)
	local player=Players.LocalPlayer
	local aim=player and player:GetAttribute("BladeWindTarget")
	local hero=player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local lane=if hero and typeof(aim)=="Vector3" then aim-hero.Position else nil
	local wx, wz = WIND.X, WIND.Z
	local n = 0
	for idx, r in tufts do
		local pos = r[9]
		local dc = pos - cam
		local dd = dc.X * dc.X + dc.Z * dc.Z
		if dd > animR2 then
			if r[3] ~= 0 or r[4] ~= 0 or r[10] then
				r[10]=nil
				r[3],r[4] = 0,0
				n += 1
				parts[n],cfs[n] = r[1],r[2]*CFrame.new(0,r[8],0)
			end
			continue
		end
		local every = if dd < 784 then 1 elseif dd < 2116 then 2 else 3
		if every > 1 and (frameNo + idx) % every ~= 0 then
			continue
		end
		local rdt = math.min(t - (r[11] or (t - dt)), 0.15)
		r[11] = t
		-- wind: a gust band travelling with the wind, plus flutter
		local along = pos.X * wx + pos.Z * wz
		local g = 0.5 + 0.5 * math.sin(t * 1.15 - along * 0.07)
		g = g * g
		local flutter = math.sin(t * 3.3 + r[7]) * 0.05 + math.sin(t * 5.1 + r[7] * 1.7) * 0.025
		local windA = 0.07 + 0.26 * g + flutter
		windA *= math.clamp((animR - math.sqrt(dd))/12,0,1)
		local tx, tz = wx * windA, wz * windA
		-- push: bend away from anyone close
		local pushed = false
		local flatten=0
		for _, step in chars do
			-- Sweep the path between samples so fast dashes still part the field.
			local cp, travel, speed = step[1], step[2], step[3]
			if math.abs(pos.X-cp.X)>PUSH_R+10 or math.abs(pos.Z-cp.Z)>PUSH_R+10 then continue end
			local len2 = travel:Dot(travel)
			if len2 > .00001 then
				cp -= travel*math.clamp((cp-pos):Dot(travel)/len2,0,1)
			end
			local dx, dz = pos.X - cp.X, pos.Z - cp.Z
			local d2 = dx * dx + dz * dz
			if d2 < PUSH_R * PUSH_R and math.abs(pos.Y - cp.Y) < 8 then
				local d = math.sqrt(d2) + 1e-3
				local k = (1 - d / PUSH_R)
				k = k*k*(3-2*k)*(.66+.62*speed)
				local drag = speed*k*.43/math.max(.001,travel.Magnitude)
				tx += travel.X*drag
				tz += travel.Z*drag
				tx += dx / d * k
				tz += dz / d * k
				pushed = true
			end
		end
		-- The pressure front sweeps a corridor between the blade and the actual target.
		if lane and hero then
			local w=pos-hero.Position
			local closest=lane*math.clamp(w:Dot(lane)/math.max(.01,lane:Dot(lane)),0,1)
			local delta=w-closest
			local dist=math.sqrt(delta.X^2+delta.Z^2)
			if dist<7 and math.abs(delta.Y)<10 then
				flatten=math.clamp((7-dist)/3.5,0,1)
				local push=math.min(1.45,(7-dist)*.51)/math.max(dist,.01)
				tx+=delta.X*push
				tz+=delta.Z*push
				pushed=true
			end
		end
		-- spring toward the target lean: quick to be pushed, slow to recover
		local rate = if pushed then 24 else 3.8
		local a = 1 - math.exp(-rate * rdt)
		r[3] += (tx - r[3]) * a
		r[4] += (tz - r[4]) * a
		-- lean about the root: rotate about the axis perpendicular to the lean direction
		local lx, lz = r[3], r[4]
		local amt = math.sqrt(lx * lx + lz * lz)
		local cf
		if amt > 1e-4 then
			local axis = Vector3.new(lz, 0, -lx) / amt
			cf = CFrame.new(r[2].Position) * CFrame.fromAxisAngle(axis, math.min(amt, 1.1+.36*flatten)) * (r[2] - r[2].Position) * CFrame.new(0, r[8], 0)
		else
			cf = r[2] * CFrame.new(0, r[8], 0)
		end
		if flatten>0 or r[10] then
			local old=r[10] or 0
			local pressure=old+(flatten-old)*(1-math.exp(-rdt*(if flatten>old then 7 else 3)))
			r[10]=if pressure>.002 then pressure else nil
			cf-=Vector3.yAxis*pressure*math.min(r[8]*.76,.95)
		end
		n += 1
		parts[n] = r[1]
		cfs[n] = cf
	end
	if n > 0 then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
