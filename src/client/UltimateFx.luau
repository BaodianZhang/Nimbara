--!strict
-- UltimateFx: what an ultimate looks like (Config.Ultimates; the server's Combat.ultimate does the damage).
-- Every ultimate opens with a short anime "cut-in" for its caster (Demon Slayer / Genshin burst style):
-- letterbox bars snap in, the world dims and desaturates, a brush stroke wipes across the screen and the
-- move's name lands on it, the camera punches in. Then the move itself, built in 3D from the same parts as
-- the sword slashes (AnimeSlash brush crescents, CombatFx rings and impacts, crystal wedges, bolts):
--   quake   : rings of crystal spires erupt outward one after another
--   wave    : one huge brush crescent flies forward low over the ground, ripping a dust trail
--   flurry  : a storm of brush cuts in every plane on one spot, then one great cut and a blast
--   field   : a rune circle on the ground, crescents whirling round it, spires or gusts each tick
--   blink   : the caster flashes from foe to foe; a cut line and a brush slash at each, afterimages behind
--   strikes : bolts (or void rifts) fall on each chosen foe in turn
-- Timing matches the server: the first damage lands 0.3 s after the cut-in starts.

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UltimateFx = {}

local player = Players.LocalPlayer
local AnimeSlash = require(script.Parent.AnimeSlash)
local CombatFx = require(script.Parent.CombatFx)
local Slash3D = require(script.Parent.Slash3D)

local folder: Folder? = nil
local live: { any } = {}

local function fxPart(class: string?, props: { [string]: any }): BasePart
	local p = Instance.new(class or "Part") :: BasePart
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = folder
	return p
end

local function run(life: number, step: (number, number) -> (), done: (() -> ())?)
	table.insert(live, { age = 0, life = life, step = step, done = done })
end

local function palette(weaponId: string, color: Color3): { Color3 }
	local p = Slash3D.PALETTES[weaponId]
	if p then
		return p
	end
	local h, s, v = color:ToHSV()
	return { Color3.fromHSV(h, s, v * 0.25), color, color:Lerp(Color3.new(1, 1, 1), 0.7), Color3.fromHSV((h + 0.5) % 1, s, v) }
end

local function groundAt(p: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex: { Instance } = {}
	if folder then
		table.insert(ex, folder)
	end
	if player.Character then
		table.insert(ex, player.Character)
	end
	params.FilterDescendantsInstances = ex
	local r = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -40, 0), params)
	return if r then r.Position else p
end

local function rootOf(p: Player?): BasePart?
	local c = p and p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

---------------------------------------------------------------------------------------------------
-- the cut-in (caster only)
-- Temporary camera layer. Restore the underlying pose before the normal
-- camera and lock-on run so neither controller integrates our orbit.
local function burstShot(root: BasePart, kind: string, busy: number)
	local cam = workspace.CurrentCamera
	local char = player.Character
	if not cam or not char or player:GetAttribute("SettingShake") == 0
		or game:GetService("VRService").VREnabled then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {char}
	params.RespectCanCollide = true
	local start = os.clock()
	local duration = math.clamp(busy, .72, 1.26)
	local area = kind == "quake" or kind == "field"
	local side = if kind == "wave" or kind == "blink" then -1 else 1
	local pre, post = "NimbaraBurstBase", "NimbaraBurstShot"
	local baseline: CFrame? = nil
	local written: CFrame? = nil
	local function restore()
		if baseline and cam.CFrame == written then cam.CFrame = baseline end
		baseline, written = nil, nil
	end
	local function smooth(x: number): number
		x = math.clamp(x, 0, 1)
		return x*x*(3-2*x)
	end
	local heading = root.CFrame.Rotation
	RunService:BindToRenderStep(pre, Enum.RenderPriority.Camera.Value-1, restore)
	RunService:BindToRenderStep(post, Enum.RenderPriority.Camera.Value+10, function()
		local t = os.clock()-start
		if t >= duration or workspace.CurrentCamera ~= cam or not root.Parent
			or player.Character ~= char or not hum or hum.Health <= 0 or cam.CameraSubject ~= hum then
			restore()
			RunService:UnbindFromRenderStep(pre)
			RunService:UnbindFromRenderStep(post)
			return
		end
		local base = cam.CFrame
		local focus = root.Position + Vector3.yAxis*1.15
		if (base.Position-focus).Magnitude < 1.8 then return end
		-- Low blade-side profile, then pull back on the first impact.
		local pull = smooth((t-.22)/.39)
		local angle = side * math.rad(105-27*smooth(t/.25)-53*pull)
		local radius = 5.7-1.1*smooth(t/.22)+pull*(if area then 11 else 7)
		local offset = heading * Vector3.new(math.sin(angle)*radius, -.35+pull*(if area then 12 else 4), math.cos(angle)*radius)
		local weight = smooth(t/.115)*(1-smooth((t-duration*.62)/(duration*.38)))
		local aim = focus+heading.LookVector*pull*(if area then .6 else 5)
		local shot = base:Lerp(CFrame.lookAt(focus+offset, aim),weight)
		local ray = shot.Position-focus
		if ray.Magnitude < 1 then return end
		local hit = workspace:Spherecast(focus,.35,ray,params)
		if hit then
			if hit.Distance < 2 then return end
			shot = CFrame.new(focus+ray.Unit*(hit.Distance-.1))*shot.Rotation
		end
		baseline = base
		cam.CFrame = shot
		written = cam.CFrame
	end)
end

local function cutIn(name: string, color: Color3)
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local g = Instance.new("ScreenGui")
	g.Name = "UltimateCutIn"
	g.IgnoreGuiInset = true
	g.DisplayOrder = 50
	g.ResetOnSpawn = false
	g.Parent = pg
	local function bar(top: boolean): Frame
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		f.Position = UDim2.fromScale(0, if top then 0 else 1)
		f.Size = UDim2.fromScale(1, 0.13)
		f.Parent = g
		return f
	end
	local topBar, botBar = bar(true), bar(false)
	-- the brush stroke: a tilted band in the sword's colour that wipes across, with a white core line
	local band = Instance.new("Frame")
	band.BorderSizePixel = 0
	band.BackgroundColor3 = color
	band.BackgroundTransparency = 0.15
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, 0.76)
	band.Size = UDim2.new(0, 0, 0, 74)
	band.Rotation = -7
	band.Parent = g
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.15),
		NumberSequenceKeypoint.new(0.8, 0.05),
		NumberSequenceKeypoint.new(1, 1),
	})
	grad.Parent = band
	local core = Instance.new("Frame")
	core.BorderSizePixel = 0
	core.BackgroundColor3 = Color3.new(1, 1, 1)
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.new(1, 0, 0, 3)
	core.Parent = band
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.5)
	title.Size = UDim2.new(.62, 0, 0, 52)
	title.Rotation = 0
	title.FontFace = Font.new("rbxasset://fonts/families/PermanentMarker.json")
	title.Text = string.upper(name)
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextTransparency = 1
	title.Parent = band
	local st = Instance.new("UIStroke")
	st.Color = color:Lerp(Color3.new(0, 0, 0), 0.55)
	st.Thickness = 3
	st.Transparency = 1
	st.Parent = title
	local tag = Instance.new("TextLabel")
	tag.BackgroundTransparency = 1
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.new(0.5, 0, 0.76, 32)
	tag.Size = UDim2.new(0.6, 0, 0, 20)
	tag.Rotation = -7
	tag.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
	tag.Text = "U L T I M A T E"
	tag.TextSize = 16
	tag.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5)
	tag.TextTransparency = 1
	tag.Parent = g
	-- the world dims and loses colour while the name is up
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "UltimateCutIn"
	cc.Parent = Lighting
	local life = 0.95
	run(life, function(age, _)
		local k = age / life
		local inK = math.clamp(age / 0.12, 0, 1)
		local outK = math.clamp((age - 0.7) / 0.25, 0, 1)
		local e = 1 - (1 - inK) ^ 3
		local vis = e * (1 - outK)
		topBar.Size = UDim2.fromScale(1, 0.12 * vis)
		botBar.Size = UDim2.fromScale(1, 0.12 * vis)
		band.Size = UDim2.new(1.4 * math.clamp(age / 0.16, 0, 1), 0, 0, 74 * (1 - outK) + 2)
		band.BackgroundTransparency = 0.15 + 0.85 * outK
		local tk = math.clamp((age - 0.08) / 0.1, 0, 1)
		title.TextTransparency = 1 - tk * (1 - outK)
		st.Transparency = title.TextTransparency
		title.Position = UDim2.new(0.5, (1 - tk) * 60 - k * 30, 0.5, 0)
		tag.TextTransparency = title.TextTransparency
		cc.Brightness = -0.12 * vis
		cc.Saturation = -0.45 * vis
		cc.Contrast = 0.12 * vis
	end, function()
		g:Destroy()
		cc:Destroy()
	end)

end

---------------------------------------------------------------------------------------------------
-- building blocks
local function spire(at: Vector3, outward: Vector3, height: number, color: Color3, delay: number)
	local w = fxPart("WedgePart", { Color = color, Size = Vector3.new(0.5, 0.1, 0.9), Transparency = 1 })
	local tilt = CFrame.lookAt(at, at + outward) * CFrame.Angles(math.rad(-90 + 18), 0, 0)
	local spin = math.random() * 0.6 - 0.3
	run(delay + 0.75, function(age, _)
		local a = age - delay
		if a < 0 then
			return
		end
		local up = if a < 0.09 then a / 0.09 elseif a < 0.45 then 1 else math.max(0, 1 - (a - 0.45) / 0.3)
		local h = height * (1 - (1 - up) ^ 2)
		w.Transparency = if a > 0.5 then (a - 0.5) / 0.25 else 0
		w.Color = color:Lerp(Color3.new(1, 1, 1), math.max(0, 0.6 - a * 3))
		w.Size = Vector3.new(0.55 + height * 0.08, math.max(0.05, h), 0.9 + height * 0.1)
		w.CFrame = tilt * CFrame.Angles(0, spin, 0) * CFrame.new(0, h / 2 - 0.4, 0)
	end, function()
		w:Destroy()
	end)
end

local function cutLine(a: Vector3, b: Vector3, color: Color3, delay: number)
	local len = (b - a).Magnitude
	if len < 0.5 then
		return
	end
	local mid = (a + b) / 2
	local core = fxPart(nil, { Color = Color3.new(1, 1, 1), Size = Vector3.new(0.05, 0.05, len), CFrame = CFrame.lookAt(mid, b), Transparency = 1 })
	local glow = fxPart(nil, { Color = color, Size = Vector3.new(0.05, 0.05, len), CFrame = CFrame.lookAt(mid, b), Transparency = 1 })
	run(delay + 0.4, function(age, _)
		local x = age - delay
		if x < 0 then
			return
		end
		local pop = if x < 0.05 then x / 0.05 else math.max(0, 1 - (x - 0.05) / 0.35)
		core.Transparency, glow.Transparency = 1 - pop, 1 - pop * 0.6
		core.Size = Vector3.new(0.1 * pop + 0.01, 0.1 * pop + 0.01, len)
		glow.Size = Vector3.new(0.45 * pop + 0.01, 0.45 * pop + 0.01, len * 1.05)
	end, function()
		core:Destroy()
		glow:Destroy()
	end)
end

local function afterimage(char: Model, color: Color3)
	for _, bp in char:GetChildren() do
		if bp:IsA("BasePart") and bp.Name ~= "HumanoidRootPart" and bp.Transparency < 0.9 then
			local g = fxPart(nil, { Color = color, Size = bp.Size, CFrame = bp.CFrame, Transparency = 0.35 })
			run(0.35, function(age, _)
				g.Transparency = 0.35 + 0.65 * (age / 0.35)
			end, function()
				g:Destroy()
			end)
		end
	end
end

local function randomPlane(): (Vector3, Vector3)
	local a = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
	if a.Magnitude < 0.1 then
		a = Vector3.xAxis
	end
	a = a.Unit
	local t = a:Cross(Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5))
	if t.Magnitude < 0.1 then
		t = a:Cross(Vector3.yAxis)
	end
	return a, t.Unit
end

local function bolt(from: Vector3, to: Vector3, color: Color3)
	local pts = { from }
	local n = 7
	for i = 1, n - 1 do
		local p = from:Lerp(to, i / n)
		table.insert(pts, p + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2.4)
	end
	table.insert(pts, to)
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local len = (b - a).Magnitude
		local seg = fxPart(nil, { Color = Color3.new(1, 1, 1), Size = Vector3.new(0.25, 0.25, len), CFrame = CFrame.lookAt((a + b) / 2, b) })
		local glow = fxPart(nil, { Color = color, Size = Vector3.new(0.8, 0.8, len), CFrame = seg.CFrame, Transparency = 0.5 })
		run(0.28, function(age, _)
			local k = age / 0.28
			seg.Transparency = k
			glow.Transparency = 0.5 + 0.5 * k
			seg.Size = Vector3.new(0.25 * (1 - k) + 0.02, 0.25 * (1 - k) + 0.02, len)
		end, function()
			seg:Destroy()
			glow:Destroy()
		end)
	end
end

local function rift(at: Vector3, color: Color3)
	local disk = fxPart(nil, { Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(8, 4, 20), Material = Enum.Material.SmoothPlastic, Size = Vector3.new(0.1, 0.1, 0.1), CFrame = CFrame.new(at + Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90)) })
	local pillar = fxPart(nil, { Shape = Enum.PartType.Cylinder, Color = color, Size = Vector3.new(0.1, 0.1, 0.1), Transparency = 0.2, CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)) })
	run(0.7, function(age, _)
		local k = age / 0.7
		local open = math.min(1, age / 0.12)
		disk.Size = Vector3.new(0.1, 5.5 * open * (1 - k * 0.6), 5.5 * open * (1 - k * 0.6))
		local h = if age < 0.12 then 0 else math.min(14, (age - 0.12) * 80)
		pillar.Size = Vector3.new(h, 2.6 * (1 - k), 2.6 * (1 - k))
		pillar.CFrame = CFrame.new(at + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		pillar.Transparency = 0.2 + 0.8 * k
	end, function()
		disk:Destroy()
		pillar:Destroy()
	end)
end

---------------------------------------------------------------------------------------------------
local function play(caster: Player, weaponId: string, def: any, payload: any)
	local pal = palette(weaponId, def.color)
	local colors = AnimeSlash.colors(pal)
	local accent = pal[4] or def.color
	local main = pal[2]
	local root = rootOf(caster)
	local mine = caster == player
	if mine then
		cutIn(def.name, def.color)
		if root then burstShot(root, def.kind, def.busy) end
	end
	local kind = def.kind
	if kind == "quake" and typeof(payload) == "Vector3" then
		local o = payload
		CombatFx.ring(o, 0.5, 3.5, 0.3, Color3.new(1, 1, 1), 0.3, true)
		for i, r in def.rings do
			local t = 0.32 + (i - 1) * def.gap
			task.delay(t, function()
				CombatFx.ring(o, math.max(0.5, r - 2.5), r + 0.8, 0.35, if i % 2 == 0 then accent else main, 0.6, true)
				CombatFx.dustRing(groundAt(o), r, main:Lerp(Color3.fromRGB(120, 110, 100), 0.6))
				if mine then
					CombatFx.flash(0.15, main)
				end
			end)
			local count = math.floor(r * 1.6)
			for k = 1, count do
				local ang = (k / count) * math.pi * 2 + i * 0.37
				local out = Vector3.new(math.cos(ang), 0, math.sin(ang))
				local at = groundAt(o + out * r)
				spire(at, out, 2.2 + r * 0.16 + math.random() * 1.5, if (k + i) % 4 == 0 then accent else main, t + math.random() * 0.05)
			end
		end
		task.delay(0.32, function()
			CombatFx.superImpact(o + Vector3.new(0, 1, 0), main, 1.4)
		end)
	elseif kind == "wave" and typeof(payload) == "table" then
		local from, look = payload[1], payload[2]
		local up = Vector3.yAxis
		local side = look:Cross(up).Unit
		task.delay(0.3, function()
			-- the crescent: horizontal, horns trailing back, flying forward
			local center = from + up * 1.6
			local a = -look * math.cos(math.rad(35)) + side * math.sin(math.rad(35))
			local b = side
			AnimeSlash.spawn(center, a, b, def.width * 0.62, colors, { big = true, life = def.range / def.speed + 0.25, velocity = look * def.speed, quiet = true })
			local a2 = -look * math.cos(math.rad(35)) - side * math.sin(math.rad(35))
			AnimeSlash.spawn(center + up * 0.4, a2, -side, def.width * 0.5, colors, { life = def.range / def.speed + 0.2, velocity = look * def.speed, quiet = true })
			-- the ground tears along its path
			local steps = math.floor(def.range / 3)
			for i = 1, steps do
				local d = i * 3
				task.delay(d / def.speed, function()
					local g = groundAt(from + look * d)
					CombatFx.dustRing(g, 2.5, main:Lerp(Color3.fromRGB(120, 110, 100), 0.5))
					if i % 2 == 0 then
						spire(g + side * (math.random() * 2 - 1) * def.width * 0.3, look, 1.6 + math.random(), main, 0)
					end
				end)
			end
		end)
		if mine then
			task.delay(0.3, function()
				CombatFx.speedLines(0.4, main)
			end)
		end
	elseif kind == "flurry" and typeof(payload) == "Vector3" then
		local at = payload + Vector3.new(0, 2.2, 0)
		for i = 1, def.hits do
			task.delay(0.3 + (i - 1) * def.step, function()
				local a, b = randomPlane()
				local off = Vector3.new(math.random() - 0.5, math.random() * 0.6 - 0.3, math.random() - 0.5) * def.radius * 0.5
				AnimeSlash.spawn(at + off, a, b, def.radius * (0.45 + math.random() * 0.35), colors, { life = 0.3, quiet = i % 3 ~= 0 })
				if i % 2 == 0 then
					CombatFx.impactLines(at + off, 4, 2.5, if i % 4 == 0 then accent else Color3.new(1, 1, 1), 0.18)
				end
			end)
		end
		local fin = 0.3 + def.hits * def.step + 0.12
		task.delay(fin, function()
			local a = (Vector3.new(1, 0.25, 0)).Unit
			AnimeSlash.spawn(at, a, Vector3.yAxis, def.radius * 1.15, colors, { big = true, life = 0.55, grow = 0.25 })
			CombatFx.superImpact(at, main, 1.6)
			CombatFx.ring(payload, 1, def.radius + 4, 0.45, accent, 0.5, true)
			CombatFx.dustRing(groundAt(payload), def.radius + 2, main:Lerp(Color3.fromRGB(110, 100, 120), 0.6))
			if mine then
				CombatFx.impactFrame(at)
			end
		end)
	elseif kind == "field" and typeof(payload) == "Vector3" then
		local at = payload
		local thorn = weaponId == "ThornCleaver"
		-- the rune circle
		local rim = fxPart(nil, { Shape = Enum.PartType.Cylinder, Color = main, Transparency = 0.55, Size = Vector3.new(0.08, 0.1, 0.1), CFrame = CFrame.new(groundAt(at) + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90)) })
		local life = 0.3 + def.ticks * def.tick + 0.3
		run(life, function(age, _)
			local open = math.min(1, age / 0.25)
			local fade = math.clamp((age - life + 0.3) / 0.3, 0, 1)
			local d = def.radius * 2 * (1 - (1 - open) ^ 3)
			rim.Size = Vector3.new(0.08, d, d)
			rim.Transparency = 0.55 + 0.45 * fade
		end, function()
			rim:Destroy()
		end)
		for i = 1, def.ticks do
			task.delay(0.3 + (i - 1) * def.tick, function()
				CombatFx.ring(at, def.radius * 0.3, def.radius, 0.3, if i % 2 == 0 then accent else main, 0.25, true)
				-- whirling crescents round the zone, alternating height and direction
				local ang = i * 1.3
				local a = Vector3.new(math.cos(ang), 0, math.sin(ang))
				local b = Vector3.yAxis:Cross(a) * (if i % 2 == 0 then 1 else -1)
				AnimeSlash.spawn(at + Vector3.new(0, 0.8 + (i % 3) * 0.9, 0), a, b, def.radius * (0.7 + (i % 2) * 0.2), colors, { life = 0.4, quiet = true })
				local n = if thorn then 9 else 5
				for k = 1, n do
					local aa = math.random() * math.pi * 2
					local rr = math.sqrt(math.random()) * def.radius
					local out = Vector3.new(math.cos(aa), 0, math.sin(aa))
					if thorn then
						spire(groundAt(at + out * rr), out, 2.4 + math.random() * 2, if k % 3 == 0 then accent else main, 0)
					else
						CombatFx.impactLines(at + out * rr + Vector3.new(0, 1.5, 0), 3, 2, main, 0.14)
					end
				end
			end)
		end
	elseif (kind == "blink" or kind == "strikes") and typeof(payload) == "table" then
		local prev = if root then root.Position else nil
		for i, m in payload do
			local t = 0.3 + (i - 1) * def.step
			task.delay(t, function()
				if typeof(m) ~= "Instance" or not m.Parent then
					return
				end
				local body = (m :: Model).PrimaryPart or (m :: Model):FindFirstChildWhichIsA("BasePart")
				if not body then
					return
				end
				local p = body.Position
				if kind == "blink" then
					local back = if prev then (p - prev) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, 1)
					back = if back.Magnitude > 0.1 then back.Unit else Vector3.new(0, 0, 1)
					local land = p + back * 3.5
					if prev then
						cutLine(prev + Vector3.new(0, 1.5, 0), land + Vector3.new(0, 1.5, 0), main, 0)
					end
					local a, b = randomPlane()
					AnimeSlash.spawn(p + Vector3.new(0, 1.6, 0), a, b, 3.6, colors, {})
					CombatFx.impactLines(p + Vector3.new(0, 1.5, 0), 5, 3, accent, 0.2)
					if caster.Character then
						afterimage(caster.Character, main)
					end
					-- the caster's own client moves the body: it owns its character's physics
					if mine and root and root.Parent then
						root.CFrame = CFrame.lookAt(land + Vector3.new(0, 0.2, 0), Vector3.new(p.X, land.Y + 0.2, p.Z))
						root.AssemblyLinearVelocity = Vector3.zero
					end
					prev = land
				else
					if weaponId == "Voidrend" then
						rift(groundAt(p), accent)
					else
						bolt(p + Vector3.new(math.random() * 6 - 3, 34, math.random() * 6 - 3), p, main)
						bolt(p + Vector3.new(math.random() * 6 - 3, 30, math.random() * 6 - 3), p + Vector3.new(0, 0.5, 0), accent)
					end
					CombatFx.superImpact(p, main, 0.85)
					CombatFx.ring(groundAt(p), 0.5, 4.5, 0.3, accent, 0.3, true)
				end
			end)
		end
	end
end

-- caster: Player; weaponId: the blade; id: the ultimate's id; payload: what the server sent
function UltimateFx.play(caster: Player, weaponId: string, id: string, payload: any)
	local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Nimbara"):WaitForChild("Config"))
	local list = Config.Ultimates[weaponId]
	if not list then
		return
	end
	local def = if list[1].id == id then list[1] elseif list[2] and list[2].id == id then list[2] else nil
	if def then
		play(caster, weaponId, def, payload)
	end
end

function UltimateFx.init()
	local f = Instance.new("Folder")
	f.Name = "UltimateFx"
	f.Parent = workspace
	folder = f
	RunService.Heartbeat:Connect(function(dt)
		local i = 1
		while i <= #live do
			local fx = live[i]
			fx.age += dt
			local ok, err = pcall(fx.step, fx.age, dt)
			if ok and fx.age < fx.life then
				i += 1
			else
				if not ok then
					warn("UltimateFx:", err)
				end
				if fx.done then
					fx.done()
				end
				table.remove(live, i)
			end
		end
	end)
end

local _ = TweenService
return UltimateFx
