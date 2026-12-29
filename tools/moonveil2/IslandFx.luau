-- IslandFx: the living layer of a dressed island (task 019): waterfall, stepping stones, fireflies, drifting petals,
-- mist. Everything here is non-collidable and unqueryable except the stepping stones, whose collision is their own
-- rounded shape (cylinders), so FitCheck and TerrainProbe see exactly what you stand on.
--
-- Particles use only Roblox's built-in textures (rbxasset://), so nothing is uploaded. Motion is slow and eased:
-- falling water scrolls, mist breathes, petals drift with drag, fireflies wander; nothing pops in or snaps.
--
--   local Fx = require(folder.IslandFx)
--   Fx.build(root, spec, info)   -- root = the dressed island model (MoonveilNew)

local Fx = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local bedOnly = RaycastParams.new() -- terrain, looking through water to the bed
bedOnly.FilterType = Enum.RaycastFilterType.Include
bedOnly.FilterDescendantsInstances = { workspace.Terrain }
bedOnly.IgnoreWater = true

local waterToo = RaycastParams.new() -- terrain including its water surface
waterToo.FilterType = Enum.RaycastFilterType.Include
waterToo.FilterDescendantsInstances = { workspace.Terrain }
waterToo.IgnoreWater = false

local function ghost(parent: Instance, name: string, cf: CFrame, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function seq(pairs_: { { number } }): NumberSequence
	local k = {}
	for _, p in pairs_ do
		table.insert(k, NumberSequenceKeypoint.new(p[1], p[2], p[3] or 0))
	end
	return NumberSequence.new(k)
end

---------------------------------------------------------------------------------------------------
-- waterfall: a curtain of scrolling beams that leaves the lip with a slight forward arc, a foam lip,
-- breathing mist and spray where it lands, and a calm drift of mist over the plunge pool.

function Fx.waterfall(parent: Instance, spec, info)
	local wf = spec.waterfall
	if not wf then
		return nil
	end
	local o, k = spec.origin, spec.scale or 1
	local ax, az = o.X + wf.from[1] * k, o.Z + wf.from[2] * k
	local bx, bz = o.X + wf.to[1] * k, o.Z + wf.to[2] * k
	local dir = Vector3.new(bx - ax, 0, bz - az)
	local len = dir.Magnitude
	dir = dir.Unit
	-- walk the line: the lip is where the ground drops more than 6 studs in one 2-stud step
	local _, _, _, topWater = info.sample(ax, az)
	local lipT, lipY, baseY, footT
	local prev = nil
	for t = 0, len, 2 do
		local x, z = ax + dir.X * t, az + dir.Z * t
		local h = info.sample(x, z)
		if h and prev and prev - h > 6 and not lipT then
			lipT, lipY = t - 2, prev
		end
		if lipT and h then
			baseY = math.min(baseY or math.huge, h)
		end
		prev = h
	end
	-- the cliff foot: first point past the lip within 2 studs of the lowest ground on the line
	if lipT then
		for t = lipT, len, 1 do
			local h = info.sample(ax + dir.X * t, az + dir.Z * t)
			if h and h <= baseY + 2 then
				footT = t
				break
			end
		end
	end
	if not lipT then
		warn("IslandFx: no lip found along the waterfall line")
		return nil
	end
	local m = Instance.new("Model")
	m.Name = "Waterfall"
	m.Parent = parent
	local surface = o.Y + (topWater or lipY)
	local lip = Vector3.new(ax + dir.X * lipT, surface, az + dir.Z * lipT)
	local _, _, _, poolWater = info.sample(bx, bz)
	local landY = o.Y + (poolWater or baseY or (lipY - 20))
	local drop = surface - landY
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local width = wf.width or 12
	local rig = ghost(m, "Rig", CFrame.lookAt(lip, lip + dir), Vector3.new(width, 1, 1))
	-- the curtain: overlapping beams, each its own speed so the sheet never looks like one scrolling texture
	local strands = math.max(4, math.floor(width / 2.2))
	-- each strand finds its own edge along its own line: the lip is not straight, so one lip line for the whole
	-- curtain left the outer strands falling through rock
	local level = surface - o.Y
	local function edge(ox: number, oz: number): (number, number, number)
		-- lip: the last point still at the water's level before the ground falls away; foot: the bottom
		local lt, ly, gone = nil, nil, false
		for t = 0, len, 0.5 do
			local h = info.sample(ox + dir.X * t, oz + dir.Z * t)
			if h and not gone then
				if h >= level - 0.6 then
					lt, ly = t, h
				elseif lt and h < level - 3 then
					gone = true
				end
			end
			if gone and h and h <= baseY + 2 then
				return lt, ly, t
			end
		end
		return lipT, lipY, footT or lipT
	end
	for i = 1, strands do
		local u = (i - 0.5) / strands - 0.5
		local jitter = math.noise(i * 0.73, 3.1) * 0.6
		local ox, oz = ax + side.X * u * width, az + side.Z * u * width
		local sLip, sLipY, sFoot = edge(ox, oz)
		local top = Instance.new("Attachment")
		top.Name = "Top" .. i
		top.Parent = rig
		-- CurveSize0 bows the beam along Attachment0's +X axis: turn +X to face out over the fall (the rig's -Z)
		top.CFrame = CFrame.Angles(0, math.pi / 2, 0)
		top.WorldPosition = Vector3.new(ox + dir.X * (sLip + 0.3), math.max(surface, o.Y + sLipY + 0.15), oz + dir.Z * (sLip + 0.3))
		local bottom = Instance.new("Attachment")
		bottom.Name = "Bottom" .. i
		bottom.Parent = rig
		-- land just past this strand's cliff foot, so the water falls clear of the cliff band instead of through it
		local out = sFoot + 1.5 + jitter
		local bx2, bz2 = ox + dir.X * out, oz + dir.Z * out
		local gnd = info.sample(bx2, bz2)
		bottom.WorldPosition = Vector3.new(bx2, math.max(landY, o.Y + (gnd or -math.huge)) + 0.6, bz2)
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = top, bottom
		b.Texture = SMOKE
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureLength = 9 + (i % 3) * 2
		b.TextureSpeed = -(1.1 + (i % 4) * 0.18)
		b.Width0 = width / strands * 1.7
		b.Width1 = width / strands * 2.3
		b.FaceCamera = true
		b.LightEmission = 0.35
		b.LightInfluence = 0.6
		b.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(236, 250, 255)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(186, 228, 246)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 252, 255)),
		})
		b.Transparency = seq({ { 0, 0.55 }, { 0.08, 0.18 }, { 0.85, 0.28 }, { 1, 0.75 } })
		-- the water leaves the lip forwards and falls under gravity: bow the beam outwards near the top
		b.CurveSize0 = drop * 0.22
		b.CurveSize1 = 0
		b.Segments = 24
		b.Parent = rig
		-- fit: widen the arc until the whole curve clears the rock (rays along the bezier, terrain only)
		local function clear(): boolean
			local p0, p1 = top.WorldPosition, bottom.WorldPosition
			local c0 = p0 + top.WorldAxis * b.CurveSize0
			local last = p0
			for j = 1, 20 do
				local t = j / 20
				local v = 1 - t
				local pt = v * v * v * p0 + 3 * v * v * t * c0 + 3 * v * t * t * p1 + t * t * t * p1
				if workspace:Raycast(last, pt - last, bedOnly) then
					return false
				end
				last = pt
			end
			return true
		end
		local tries = 0
		while not clear() and tries < 12 do
			b.CurveSize0 += 1.5
			tries += 1
		end
		if tries == 12 then
			warn("IslandFx: waterfall strand " .. i .. " still touches the cliff")
		end
		-- a second, finer layer that runs about twice as fast over the soft body: two flows at different speeds
		-- read as moving water (the idea behind flow-mapped water), not one sheet sliding down
		local fine = b:Clone()
		fine.Name = "FlowFine"
		fine.TextureLength = 3.5 + (i % 3) * 0.8
		fine.TextureSpeed = b.TextureSpeed * 1.9
		fine.Width0, fine.Width1 = b.Width0 * 0.55, b.Width1 * 0.55
		fine.LightEmission = 0.6
		fine.Transparency = seq({ { 0, 0.8 }, { 0.1, 0.45 }, { 0.85, 0.55 }, { 1, 0.9 } })
		fine.Parent = rig
	end
	-- foam along the lip
	local foam = ghost(m, "LipFoam", CFrame.lookAt(lip + Vector3.new(0, 0.2, 0), lip + dir), Vector3.new(width, 0.4, 2))
	local fe = Instance.new("ParticleEmitter")
	fe.Texture = SMOKE
	fe.Rate = 14
	fe.Lifetime = NumberRange.new(0.6, 1.1)
	fe.Speed = NumberRange.new(0.5, 1.5)
	fe.Size = seq({ { 0, 0.8 }, { 1, 1.8 } })
	fe.Transparency = seq({ { 0, 1 }, { 0.3, 0.6 }, { 1, 1 } })
	fe.Color = ColorSequence.new(Color3.fromRGB(245, 252, 255))
	fe.Shape = Enum.ParticleEmitterShape.Box
	fe.EmissionDirection = Enum.NormalId.Front
	fe.Parent = foam
	-- landing: breathing mist and a fine spray, both eased in and out
	local land = Vector3.new(lip.X, landY + 1, lip.Z) + dir * 3.5
	local base = ghost(m, "Plunge", CFrame.new(land), Vector3.new(width, 1, 6))
	local mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Texture = SMOKE
	mist.Rate = 9
	mist.Lifetime = NumberRange.new(3.5, 6)
	mist.Speed = NumberRange.new(1.5, 3.5)
	mist.SpreadAngle = Vector2.new(70, 70)
	mist.Acceleration = Vector3.new(0, 0.6, 0)
	mist.Drag = 0.8
	mist.RotSpeed = NumberRange.new(-12, 12)
	mist.Rotation = NumberRange.new(0, 360)
	mist.Size = seq({ { 0, 3 }, { 0.5, 9 }, { 1, 13 } })
	mist.Transparency = seq({ { 0, 1 }, { 0.25, 0.72 }, { 0.7, 0.82 }, { 1, 1 } })
	mist.Color = ColorSequence.new(Color3.fromRGB(226, 240, 255), Color3.fromRGB(246, 232, 255))
	mist.LightEmission = 0.15
	mist.Shape = Enum.ParticleEmitterShape.Box
	mist.EmissionDirection = Enum.NormalId.Top
	mist.Parent = base
	local spray = Instance.new("ParticleEmitter")
	spray.Name = "Spray"
	spray.Texture = SPARK
	spray.Rate = 26
	spray.Lifetime = NumberRange.new(0.7, 1.3)
	spray.Speed = NumberRange.new(5, 9)
	spray.SpreadAngle = Vector2.new(35, 35)
	spray.Acceleration = Vector3.new(0, -18, 0)
	spray.Size = seq({ { 0, 0.35 }, { 1, 0.1 } })
	spray.Transparency = seq({ { 0, 0.3 }, { 1, 1 } })
	spray.LightEmission = 0.6
	spray.Color = ColorSequence.new(Color3.fromRGB(230, 248, 255))
	spray.Shape = Enum.ParticleEmitterShape.Box
	spray.EmissionDirection = Enum.NormalId.Top
	spray.Parent = base
	-- a soft cool light in the spray, so the fall glows faintly at night
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(170, 220, 255)
	light.Brightness = 0.7
	light.Range = 22
	light.Shadows = false
	light.Parent = base
	m:SetAttribute("Drop", drop)
	m:SetAttribute("Lip", lip)
	return m, drop
end

---------------------------------------------------------------------------------------------------
-- stepping stones where a dirt path crosses a stream: flat rounded slabs a hop apart, tops just above the water

local function segCross(a, b, c, d)
	local r = { b[1] - a[1], b[2] - a[2] }
	local s = { d[1] - c[1], d[2] - c[2] }
	local den = r[1] * s[2] - r[2] * s[1]
	if math.abs(den) < 1e-9 then
		return nil
	end
	local t = ((c[1] - a[1]) * s[2] - (c[2] - a[2]) * s[1]) / den
	local u = ((c[1] - a[1]) * r[2] - (c[2] - a[2]) * r[1]) / den
	if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
		return { a[1] + r[1] * t, a[2] + r[2] * t }, r
	end
	return nil
end

function Fx.steppingStones(parent: Instance, spec)
	local o, k = spec.origin, spec.scale or 1
	local folder = Instance.new("Model")
	folder.Name = "SteppingStones"
	folder.Parent = parent
	local rng = Random.new(77)
	for _, p in spec.paths do
		if p.kind == "dirt" then
			for i = 1, #p.points - 1 do
				for _, st in spec.streams or {} do
					for j = 1, #st.points - 1 do
						local hit, dir = segCross(p.points[i], p.points[i + 1], st.points[j], st.points[j + 1])
						if hit then
							local c = Vector3.new(o.X + hit[1] * k, 0, o.Z + hit[2] * k)
							local u = Vector3.new(dir[1], 0, dir[2]).Unit
							local water = o.Y + st.level
							local half = st.width * 0.5 + 1
							-- stones 4-5 studs across, centres ~5.6 apart: a clear gap you step over, never touching
							local n = math.max(2, math.floor(half * 2 / 5.6))
							for s = 0, n do
								local t = -half + s * (half * 2 / n)
								local pos = c + u * t + Vector3.new(-u.Z, 0, u.X) * rng:NextNumber(-0.7, 0.7)
								local r = rng:NextNumber(2.0, 2.45)
								local ray = workspace:Raycast(Vector3.new(pos.X, water + 20, pos.Z), Vector3.new(0, -60, 0), bedOnly)
								local bed = if ray then ray.Position.Y else water - 3
								local top = math.max(water + 0.45, bed + 0.5)
								local h = top - bed + 0.6 -- sink 0.6 into the bed: seated, never floating
								local stone = Instance.new("Part")
								stone.Name = "Stone"
								stone.Shape = Enum.PartType.Cylinder
								stone.Size = Vector3.new(h, r * 2, r * 2 * rng:NextNumber(0.85, 1))
								stone.CFrame = CFrame.new(pos.X, top - h / 2, pos.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), math.pi / 2)
								stone.Material = Enum.Material.Slate
								stone.Color = Color3.fromRGB(118, 124, 132):Lerp(Color3.fromRGB(96, 122, 104), rng:NextNumber(0, 0.4))
								stone.Anchored = true
								stone.TopSurface, stone.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
								stone.Parent = folder
								-- a moss cap: thin, slightly smaller, sitting on the stone's top
								local moss = Instance.new("Part")
								moss.Name = "Moss"
								moss.Shape = Enum.PartType.Cylinder
								moss.Size = Vector3.new(0.12, r * 1.5, r * 1.3)
								moss.CFrame = CFrame.new(pos.X + rng:NextNumber(-0.4, 0.4), top + 0.04, pos.Z + rng:NextNumber(-0.4, 0.4)) * CFrame.Angles(0, rng:NextNumber(0, math.pi), math.pi / 2)
								moss.Material = Enum.Material.Grass
								moss.Color = Color3.fromRGB(104, 150, 92)
								moss.Anchored, moss.CanCollide, moss.CanQuery, moss.CanTouch = true, false, false, false
								moss.Parent = stone
							end
						end
					end
				end
			end
		end
	end
	return folder
end

---------------------------------------------------------------------------------------------------
-- ambience volumes: fireflies over meadows and groves, petals drifting through the blossom zones,
-- low ground mist in the hollows. Box emitters, so each is one invisible part over its area.

function Fx.ambience(parent: Instance, spec, info)
	local o, k = spec.origin, spec.scale or 1
	local folder = Instance.new("Folder")
	folder.Name = "Ambience"
	folder.Parent = parent
	local function groundAt(x, z)
		local h = info.sample(x, z)
		return o.Y + (h or 0)
	end
	for i, mdw in spec.meadows or {} do
		local x, z, r = o.X + mdw[1] * k, o.Z + mdw[2] * k, mdw[3] * k
		local vol = ghost(folder, "Fireflies" .. i, CFrame.new(x, groundAt(x, z) + 5, z), Vector3.new(r * 1.4, 6, r * 1.4))
		local e = Instance.new("ParticleEmitter")
		e.Name = "Fireflies"
		e.Texture = SPARK
		e.Shape = Enum.ParticleEmitterShape.Box
		e.Rate = math.clamp(r / 12, 2, 10)
		e.Lifetime = NumberRange.new(5, 9)
		e.Speed = NumberRange.new(0.3, 1.1)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, 0.12, 0)
		e.Drag = 0.6
		e.Size = seq({ { 0, 0 }, { 0.15, 0.32 }, { 0.5, 0.22 }, { 0.85, 0.34 }, { 1, 0 } })
		e.Transparency = seq({ { 0, 1 }, { 0.15, 0.15 }, { 0.5, 0.5 }, { 0.85, 0.1 }, { 1, 1 } })
		e.Color = ColorSequence.new(Color3.fromRGB(255, 236, 160), Color3.fromRGB(200, 255, 190))
		e.LightEmission = 1
		e.Parent = vol
	end
	for i, zn in spec.zones or {} do
		if zn[4] == "Blossom" then
			local x, z, r = o.X + zn[1] * k, o.Z + zn[2] * k, zn[3] * k
			local vol = ghost(folder, "Petals" .. i, CFrame.new(x, groundAt(x, z) + 26, z), Vector3.new(r * 1.6, 4, r * 1.6))
			local e = Instance.new("ParticleEmitter")
			e.Name = "Petals"
			e.Texture = SMOKE
			e.Shape = Enum.ParticleEmitterShape.Box
			e.Rate = math.clamp(r / 10, 3, 12)
			e.Lifetime = NumberRange.new(10, 16)
			e.Speed = NumberRange.new(0.5, 1.4)
			e.SpreadAngle = Vector2.new(60, 60)
			e.EmissionDirection = Enum.NormalId.Bottom
			e.Acceleration = Vector3.new(0.8, -1.4, 0.35) -- a light breeze and a slow fall
			e.Drag = 0.5
			e.Rotation = NumberRange.new(0, 360)
			e.RotSpeed = NumberRange.new(-70, 70)
			e.Size = seq({ { 0, 0.18 }, { 1, 0.24 } })
			e.Squash = seq({ { 0, -0.5 }, { 0.5, 0.5 }, { 1, -0.5 } }) -- the petal flutters as it turns
			e.Transparency = seq({ { 0, 1 }, { 0.08, 0.05 }, { 0.9, 0.1 }, { 1, 1 } })
			e.Color = ColorSequence.new(Color3.fromRGB(255, 196, 220), Color3.fromRGB(255, 226, 238))
			e.LightInfluence = 0.8
			e.Parent = vol
		end
	end
	-- low mist: in the stream valley and over the lotus lake
	local mists = {}
	for _, st in spec.streams or {} do
		for j = 1, #st.points - 1, 2 do
			table.insert(mists, { st.points[j][1], st.points[j][2], 30, o.Y + st.level })
		end
	end
	for _, p in spec.pools or {} do
		if p[3] > 15 then
			table.insert(mists, { p[1], p[2], p[3] * 1.6, nil })
		end
	end
	for i, mt in mists do
		local x, z = o.X + mt[1] * k, o.Z + mt[2] * k
		local y = (mt[4] or groundAt(x, z)) + 2
		local vol = ghost(folder, "LowMist" .. i, CFrame.new(x, y, z), Vector3.new(mt[3] * 2, 1, mt[3] * 2))
		local e = Instance.new("ParticleEmitter")
		e.Name = "LowMist"
		e.Texture = SMOKE
		e.Shape = Enum.ParticleEmitterShape.Box
		e.Rate = 1.4
		e.Lifetime = NumberRange.new(9, 14)
		e.Speed = NumberRange.new(0.3, 0.8)
		e.SpreadAngle = Vector2.new(90, 10)
		e.Drag = 0.3
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-6, 6)
		e.Size = seq({ { 0, 8 }, { 1, 18 } })
		e.Transparency = seq({ { 0, 1 }, { 0.3, 0.86 }, { 0.7, 0.88 }, { 1, 1 } })
		e.Color = ColorSequence.new(Color3.fromRGB(214, 226, 255))
		e.LightInfluence = 0.7
		e.Parent = vol
	end
	return folder
end

---------------------------------------------------------------------------------------------------
-- lotus: pads resting on the big pools' water, some with a blossom. Water decor: no collision, no queries,
-- tagged Floats so FitCheck knows they are meant to sit on the water, not on ground.

function Fx.lotus(parent: Instance, spec, info)
	local o, k = spec.origin, spec.scale or 1
	local folder = Instance.new("Model")
	folder.Name = "Lotus"
	folder.Parent = parent
	local rng = Random.new(512)
	local hs = math.sqrt(k)
	for _, p in spec.pools or {} do
		if p[3] > 15 then
			local cx, cz = o.X + p[1] * k, o.Z + p[2] * k
			local pr = p[3] * hs
			local placed = {}
			for _ = 1, 400 do
				if #placed >= 34 then
					break
				end
				local a, d = rng:NextNumber(0, math.pi * 2), pr * math.sqrt(rng:NextNumber(0.05, 0.62))
				local x, z = cx + math.cos(a) * d, cz + math.sin(a) * d
				local _, _, _, water = info.sample(x, z)
				local r = rng:NextNumber(1.3, 2.4)
				-- real water under the whole pad (the map sample says water over shallow sand bars too)
				local ok = water ~= nil
				for i = 0, 4 do
					local a2 = i / 5 * math.pi * 2
					local px, pz = if i == 0 then x else x + math.cos(a2) * r, if i == 0 then z else z + math.sin(a2) * r
					local hit = ok and workspace:Raycast(Vector3.new(px, o.Y + water + 4, pz), Vector3.new(0, -8, 0), waterToo)
					if not (hit and hit.Material == Enum.Material.Water) then
						ok = false
					end
				end
				for _, q in placed do
					if (q[1] - x) ^ 2 + (q[2] - z) ^ 2 < (q[3] + r + 0.4) ^ 2 then
						ok = false
						break
					end
				end
				if ok then
					table.insert(placed, { x, z, r })
					local y = o.Y + water + 0.06
					local pad = Instance.new("Part")
					pad.Name = "Pad"
					pad.Shape = Enum.PartType.Cylinder
					pad.Size = Vector3.new(0.12, r * 2, r * 2)
					pad.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), math.pi / 2)
					pad.Material = Enum.Material.SmoothPlastic
					pad.Color = Color3.fromRGB(78, 132, 92):Lerp(Color3.fromRGB(112, 158, 96), rng:NextNumber())
					pad.Anchored, pad.CanCollide, pad.CanQuery, pad.CanTouch, pad.CastShadow = true, false, false, false, false
					pad:SetAttribute("Floats", true)
					pad.Parent = folder
					-- a lighter heart where the veins meet, so the pad reads as a leaf and not a plain disc
					local rim = pad:Clone()
					rim.Name = "Vein"
					rim.Size = Vector3.new(0.14, r * 0.5, r * 0.5)
					rim.Color = pad.Color:Lerp(Color3.fromRGB(190, 214, 150), 0.45)
					rim.CFrame = pad.CFrame
					rim.Parent = pad
					if rng:NextNumber() < 0.35 then
						-- blossom: two rings of petals around a gold heart, opening upwards
						local heart = Vector3.new(x, y + 0.45, z)
						local function petal(n: number, i: number, tilt: number, len: number, col: Color3)
							local ang = i / n * math.pi * 2
							local q = Instance.new("Part")
							q.Name = "Petal"
							q.Size = Vector3.new(len * 0.46, 0.2, len) -- a soft ellipsoid (a Ball part is always round)
							local shape = Instance.new("SpecialMesh")
							shape.MeshType = Enum.MeshType.Sphere
							shape.Parent = q
							q.CFrame = CFrame.new(heart) * CFrame.Angles(0, ang, 0) * CFrame.new(0, 0, -len * 0.32) * CFrame.Angles(tilt, 0, 0) -- tips lift outwards
							q.Material = Enum.Material.SmoothPlastic
							q.Color = col
							q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.CastShadow = true, false, false, false, false
							q:SetAttribute("Floats", true)
							q.Parent = pad
						end
						for i = 0, 5 do
							petal(6, i, math.rad(32), 1.25, Color3.fromRGB(255, 186, 214))
						end
						for i = 0, 4 do
							petal(5, i + 0.5, math.rad(14), 0.95, Color3.fromRGB(255, 222, 236))
						end
						local core = Instance.new("Part")
						core.Name = "Heart"
						core.Shape = Enum.PartType.Ball
						core.Size = Vector3.one * 0.36
						core.CFrame = CFrame.new(heart + Vector3.new(0, 0.12, 0))
						core.Material = Enum.Material.Neon
						core.Color = Color3.fromRGB(255, 214, 120)
						core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
						core:SetAttribute("Floats", true)
						core.Parent = pad
					end
				end
			end
		end
	end
	return folder
end

function Fx.build(root: Instance, spec, info)
	local report = {}
	local wf, drop = Fx.waterfall(root, spec, info)
	report.waterfall = if wf then string.format("drop %.1f", drop) else "none"
	report.stones = #Fx.steppingStones(root, spec):GetChildren()
	report.lotus = #Fx.lotus(root, spec, info):GetChildren()
	local amb = Fx.ambience(root, spec, info)
	report.ambience = #amb:GetChildren()
	return report
end

return Fx
