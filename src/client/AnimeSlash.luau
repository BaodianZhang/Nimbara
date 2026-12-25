--!strict
-- AnimeSlash: the anime brush slash, built to the user's reference (a Unity VFX Graph breakdown,
-- 2026-12-25) layer by layer. Same math as tools/vfx/anime_slash_frames.py (previewed there).
--   1. a ring arc lying in the plane of the swing
--   2. a brush stroke slides along it (UV offset 1 -> 0 over the first half of the life)
--   3. noise erodes it into dry-brush streaks (erosion 0.3 -> 1; the faded tail goes first)
--   4. the leading edge on its own layer, drawn brighter than white so the bloom catches it
--   5. wind: the same ring a little bigger and see-through, stretched noise cuts it into streaks
--   6. sparks spawn on the ring and fly off along its tangent
--   7. an impact line: one thin long quad tangent to the ring that pops right after the hit
-- The frames are made once on the device (EditableImage, nothing uploaded): FRAMES steps of the life,
-- three layers each, white with the shape in alpha. Each slash tints them with its sword's colours.
-- They are shown on SurfaceGuis (no lighting, Brightness above 1 for bloom) on thin plates set in the
-- swing's plane, facing the camera; a slash seen from its other side shows the image mirrored, so the
-- stroke still runs the way the blade went.

local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")

local AnimeSlash = {}

local N = 128
local FRAMES = 10
local ARC = math.rad(250)
local R0, R1 = 0.5, 0.98
local POOL = 6
local LIFE = 0.36

type Layer = { [number]: EditableImage }
local layers: { main: Layer, edge: Layer, wind: Layer }? = nil
local ready = false
local building = false
local pool: { any } = {}
local live: { any } = {}
local folder: Folder? = nil

local function smooth(e0: number, e1: number, x: number): number
	local t = math.clamp((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)
end

local function fbm(x: number, y: number, seed: number): number
	local a = math.noise(x, y, seed) * 0.62 + math.noise(x * 2.1, y * 2.1, seed + 3.7) * 0.38
	return math.clamp(a * 1.5 + 0.5, 0, 1)
end

-- the frames: built over several frames of game time so the start-up never hitches
local function build()
	if building or ready then
		return
	end
	building = true
	task.spawn(function()
		local n2 = N * N
		local U, V, J, NS, W, IN = table.create(n2, 0), table.create(n2, 0), table.create(n2, 0), table.create(n2, 0), table.create(n2, 0), table.create(n2, false)
		for y = 0, N - 1 do
			for x = 0, N - 1 do
				local i = y * N + x + 1
				local px = (x + 0.5) / N * 2 - 1
				local pz = (y + 0.5) / N * 2 - 1
				local r = math.sqrt(px * px + pz * pz)
				local th = math.atan2(pz, px) % (2 * math.pi)
				local u = th / ARC
				local v = (r - R0) / (R1 - R0)
				U[i], V[i] = u, v
				IN[i] = u <= 1 and v >= 0 and v <= 1
				J[i] = (fbm(v * 4, 0.3, 11) - 0.5) * 0.07 - 0.05 * math.sin(v * math.pi) ^ 2
				NS[i] = fbm(u * 5, v * 22, 5) * 0.8 + fbm(u * 30, v * 30, 2) * 0.2
				W[i] = fbm(u * 3, v * 26, 9)
			end
			if y % 32 == 0 then
				task.wait()
			end
		end
		local made: { main: Layer, edge: Layer, wind: Layer } = { main = {}, edge = {}, wind = {} }
		local size = Vector2.new(N, N)
		local function brush(u: number, v: number, jag: number): (number, number)
			local head = 0.9 + jag
			if u > head then
				return 0, head
			end
			local tail = smooth(0, 0.85, u)
			local thick = 0.1 + 0.9 * math.clamp(u, 0, 1) ^ 0.85
			local prof = smooth(1 - thick, 1 - thick + 0.18, v) * (1 - smooth(0.93, 1, v))
			return tail * prof, head
		end
		for f = 1, FRAMES do
			local t = (f - 0.5) / FRAMES
			local offset = math.max(0, 1 - t / 0.5)
			local offW = math.max(0, 1 - t / 0.6)
			local erosion = 0.3 + 0.7 * math.max(0, (t - 0.32) / 0.68) ^ 1.15
			local ew = 0.95 * math.max(0, (t - 0.15) / 0.85) ^ 0.9
			local bm, be, bw = buffer.create(n2 * 4), buffer.create(n2 * 4), buffer.create(n2 * 4)
			for i = 1, n2 do
				local o = (i - 1) * 4
				local am, ae, aw = 0, 0, 0
				if IN[i] then
					local u0, v, jag, ns = U[i], V[i], J[i], NS[i]
					-- the arc's own end fades in, so the stroke slides out of nothing
					local endFade = smooth(0, 0.08, u0)
					local u = u0 + offset
					local b, head = brush(u, v, jag)
					if b > 0 then
						am = b * smooth(erosion - 0.04, erosion + 0.06, ns + b * 0.35 - 0.12) * endFade
						if u <= head then
							ae = smooth(head - 0.07, head - 0.015, u) * (if b > 0.05 then 1 else 0) * smooth(erosion - 0.1, erosion + 0.02, ns + 0.2) * endFade
						end
					end
					local b2 = brush(u0 + offW, v, jag)
					if b2 > 0 then
						aw = b2 * smooth(ew, ew + 0.12, W[i]) * 0.55 * endFade
					end
				end
				buffer.writeu32(bm, o, 0x00FFFFFF + bit32.lshift(math.floor(math.clamp(am, 0, 1) * 255), 24))
				buffer.writeu32(be, o, 0x00FFFFFF + bit32.lshift(math.floor(math.clamp(ae, 0, 1) * 255), 24))
				buffer.writeu32(bw, o, 0x00FFFFFF + bit32.lshift(math.floor(math.clamp(aw, 0, 1) * 255), 24))
			end
			for name, buf in { main = bm, edge = be, wind = bw } do
				local ok, img = pcall(function()
					return AssetService:CreateEditableImage({ Size = size })
				end)
				if not ok or not img then
					warn("AnimeSlash: no editable image (" .. tostring(img) .. "); slashes keep their 3D shells only")
					building = false
					return
				end
				img:WritePixelsBuffer(Vector2.zero, size, buf)
				made[name][f] = img
			end
			task.wait()
		end
		layers = made
		ready = true
		building = false
	end)
end

-- one plate: a thin anchored part with a SurfaceGui on its Front face holding an ImageLabel
local function plate(name: string, brightness: number): (Part, ImageLabel)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(4, 4, 0.05)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.LightInfluence = 0
	g.Brightness = brightness
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = Vector2.new(N, N)
	g.ZOffset = 0
	g.Parent = p
	local im = Instance.new("ImageLabel")
	im.BackgroundTransparency = 1
	im.Size = UDim2.fromScale(1, 1)
	im.ResampleMode = Enum.ResamplerMode.Default
	im.Parent = g
	return p, im
end

local function getSlot()
	local s = table.remove(pool)
	if s then
		return s
	end
	local main, mainIm = plate("SlashMain", 2.2)
	local edge, edgeIm = plate("SlashEdge", 6)
	local wind, windIm = plate("SlashWind", 1.3)
	return { main = main, edge = edge, wind = wind, mainIm = mainIm, edgeIm = edgeIm, windIm = windIm }
end

local function park(s)
	s.main.Parent, s.edge.Parent, s.wind.Parent = nil, nil, nil
	if #pool < POOL then
		table.insert(pool, s)
	else
		s.main:Destroy()
		s.edge:Destroy()
		s.wind:Destroy()
	end
end

local function sparkle(at: Vector3, dir: Vector3, color: Color3)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = color
	local len = 0.5 + math.random() * 0.6
	p.Size = Vector3.new(0.06, 0.06, len)
	p.CFrame = CFrame.lookAt(at, at + dir)
	p.Parent = folder
	local vel = dir * (16 + math.random() * 14)
	table.insert(live, {
		age = 0,
		life = 0.22 + math.random() * 0.14,
		step = function(fx, dt)
			vel *= math.exp(-dt * 6)
			p.CFrame = CFrame.lookAt(p.Position + vel * dt, p.Position + vel * dt + vel)
			local k = fx.age / fx.life
			p.Size = Vector3.new(0.06 * (1 - k) + 0.01, 0.06 * (1 - k) + 0.01, len * (1 - k * 0.6))
			return k < 1
		end,
		done = function()
			p:Destroy()
		end,
	})
end

local function impactLine(at: Vector3, tangent: Vector3, length: number, color: Color3)
	local core = Instance.new("Part")
	core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
	core.Material = Enum.Material.Neon
	core.Color = Color3.new(1, 1, 1)
	core.CFrame = CFrame.lookAt(at, at + tangent)
	core.Size = Vector3.new(0.02, 0.02, 0.1)
	core.Parent = folder
	local glow = core:Clone()
	glow.Color = color
	glow.Transparency = 0.4
	glow.Parent = folder
	table.insert(live, {
		age = 0,
		life = 0.2,
		step = function(fx, _dt)
			local k = fx.age / fx.life
			local pop = if k < 0.15 then k / 0.15 else 1 - (k - 0.15) / 0.85
			local len = length * (0.6 + 0.4 * math.min(1, k / 0.15))
			core.Size = Vector3.new(0.09 * pop + 0.005, 0.03 * pop + 0.005, len)
			glow.Size = Vector3.new(0.3 * pop + 0.005, 0.05 * pop + 0.005, len * 1.1)
			return k < 1
		end,
		done = function()
			core:Destroy()
			glow:Destroy()
		end,
	})
end

-- place a plate: centred at `center`, image right along `a`, image down along `d`
-- (the Front face's canvas runs right = -X and down = -Y in part space, its normal is the LookVector)
-- (X x Y gives Z, so the face points along -(a x d): the caller picks d's sign to face the camera)
local function placePlate(p: Part, center: Vector3, a: Vector3, d: Vector3, diameter: number)
	p.CFrame = CFrame.fromMatrix(center, -a, -d)
	p.Size = Vector3.new(diameter, diameter, 0.05)
end

-- spawn a slash. center: the pivot of the swing; a: unit, from the pivot to where the blade started;
-- b: unit, from the pivot to where it went next (sets the plane and the way it runs); radius: reach.
-- colors: { body, edge, wind } ; opts.big for finishers (bigger, impact line, more sparks)
function AnimeSlash.spawn(center: Vector3, a: Vector3, b: Vector3, radius: number, colors: { Color3 }, opts: { big: boolean?, life: number? }?): boolean
	if not ready or not layers then
		return false
	end
	local n = a:Cross(b)
	if n.Magnitude < 1e-3 then
		return false
	end
	n = n.Unit
	a = (a - n * a:Dot(n)).Unit
	local cam = workspace.CurrentCamera
	-- the stroke runs from `a` toward `b`: image down must point the way the blade went
	local d = n:Cross(a) -- the in-plane direction 90 degrees on from a, toward b
	-- with image right = a and image down = d the plate faces -(a x d) = -n. If the camera is on the
	-- +n side, the plate is laid with down = -d (facing +n) and the image is mirrored vertically, so
	-- the stroke still runs from a toward b as seen
	local mirror = cam ~= nil and (cam.CFrame.Position - center):Dot(n) > 0
	local face = if mirror then n else -n
	local big = opts and opts.big
	local life = (opts and opts.life) or (if big then LIFE * 1.25 else LIFE)
	local scale = if big then 1.3 else 1
	local diameter = radius * 2 / R1 * scale
	local s = getSlot()
	local dd = if mirror then -d else d
	placePlate(s.main, center, a, dd, diameter)
	placePlate(s.edge, center + face * 0.02, a, dd, diameter)
	placePlate(s.wind, center - face * 0.02, a, dd, diameter * 1.16)
	local rect = if mirror then Vector2.new(N, -N) else Vector2.new(N, N)
	local off = if mirror then Vector2.new(0, N) else Vector2.zero
	for _, im in { s.mainIm, s.edgeIm, s.windIm } do
		im.ImageRectSize = rect
		im.ImageRectOffset = off
	end
	s.mainIm.ImageColor3 = colors[1]
	s.edgeIm.ImageColor3 = colors[2]
	s.windIm.ImageColor3 = colors[3]
	s.main.Parent, s.edge.Parent, s.wind.Parent = folder, folder, folder
	local L = layers :: any
	local lastF = 0
	local sparked = 0
	local nSparks = if big then 9 else 5
	local lined = false
	table.insert(live, {
		age = 0,
		life = life,
		step = function(fx, _dt)
			local t = fx.age / fx.life
			local f = math.clamp(math.floor(t * FRAMES) + 1, 1, FRAMES)
			if f ~= lastF then
				lastF = f
				s.mainIm.ImageContent = Content.fromObject(L.main[f])
				s.edgeIm.ImageContent = Content.fromObject(L.edge[f])
				s.windIm.ImageContent = Content.fromObject(L.wind[f])
			end
			-- sparks ride the stroke's head while it sweeps (first half of the life)
			local headU = math.clamp(t / 0.5, 0, 1) * 0.9
			while sparked < nSparks and t < 0.6 and sparked / nSparks < headU / 0.9 do
				sparked += 1
				local ang = headU * ARC * (0.75 + math.random() * 0.25)
				local rr = radius * scale * (0.75 + math.random() * 0.25)
				local dir = a * math.cos(ang) + d * math.sin(ang)
				local tan = -a * math.sin(ang) + d * math.cos(ang)
				sparkle(center + dir * rr, (tan + dir * 0.35).Unit, colors[2])
			end
			if big and not lined and t > 0.3 then
				lined = true
				local ang = ARC * 0.55
				local dir = a * math.cos(ang) + d * math.sin(ang)
				local tan = -a * math.sin(ang) + d * math.cos(ang)
				impactLine(center + dir * radius * scale, tan, radius * 4, colors[1])
			end
			return t < 1
		end,
		done = function()
			park(s)
		end,
	})
	return true
end

-- follow a live blade for a moment and lay the slash in the plane it actually swings through (so the
-- brush arc matches the cut the sword form plays). pal: Codex's palette { deep, main, light, accent }
local following: { [any]: any } = {}
function AnimeSlash.follow(key: any, tip: Attachment, root: BasePart, pal: { Color3 }, big: boolean?)
	if not ready then
		return
	end
	following[key] = { t0 = os.clock(), tip = tip, root = root, pts = { tip.WorldPosition }, pal = pal, big = big }
end

-- the circle through three points (the blade tip at the start, the middle and now): its centre is the
-- swing's real pivot, so the brush ring lands on the path the blade actually cut
local function circle(p1: Vector3, p2: Vector3, p3: Vector3): (Vector3?, number)
	local a, b = p1 - p3, p2 - p3
	local axb = a:Cross(b)
	local d = 2 * axb:Dot(axb)
	if d < 1e-4 then
		return nil, 0
	end
	local c = p3 + (b * a:Dot(a) - a * b:Dot(b)):Cross(axb) / d
	return c, (p1 - c).Magnitude
end

local function stepFollow()
	local now = os.clock()
	for key, fo in following do
		local age = now - fo.t0
		if not fo.tip.Parent or not fo.root.Parent or age > 0.22 then
			following[key] = nil
			continue
		end
		local tipNow = fo.tip.WorldPosition
		table.insert(fo.pts, tipNow)
		local pivot = fo.root.Position + Vector3.new(0, 0.7, 0)
		local start = fo.pts[1] - pivot
		local cur = tipNow - pivot
		if age >= 0.04 and start.Magnitude > 0.3 and cur.Magnitude > 0.3 then
			local ang = math.acos(math.clamp(start.Unit:Dot(cur.Unit), -1, 1))
			if ang > math.rad(28) then
				following[key] = nil
				local reach = math.max(start.Magnitude, cur.Magnitude)
				local center, radius = pivot, reach
				local c, r = circle(fo.pts[1], fo.pts[math.max(2, math.ceil(#fo.pts / 2))], tipNow)
				-- trust the fitted circle only when it is a sensible swing (not a near-straight stab)
				if c and r > reach * 0.45 and r < reach * 1.8 and (c - pivot).Magnitude < reach then
					center, radius = c, r
				end
				local p = fo.pal
				-- body: the sword's main colour lifted toward white; edge: near white; wind: deeper
				AnimeSlash.spawn(center, (fo.pts[1] - center).Unit, (tipNow - center).Unit, math.max(radius * 1.04, 2.2), { p[2]:Lerp(p[3], 0.35), p[3]:Lerp(Color3.new(1, 1, 1), 0.5), p[2]:Lerp(p[1], 0.35) }, { big = fo.big })
			end
		end
	end
end

function AnimeSlash.ready(): boolean
	return ready
end

function AnimeSlash.init(fx: Instance?)
	local f = Instance.new("Folder")
	f.Name = "AnimeSlash"
	f.Parent = fx or workspace
	folder = f
	build()
	RunService.Heartbeat:Connect(function(dt)
		stepFollow()
		local i = 1
		while i <= #live do
			local fx2 = live[i]
			fx2.age += dt
			if fx2.step(fx2, dt) then
				i += 1
			else
				fx2.done(fx2)
				table.remove(live, i)
			end
		end
	end)
end

return AnimeSlash
