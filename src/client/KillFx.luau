--!strict
-- KillFx: the killing blow. A monster no longer just blinks out in a puff; the last hit plays a short,
-- readable death in four beats, built from what fighting games and action RPGs do (see
-- tools/combat/RESEARCH.md: hit-stop on both sides, a held "cut" frame, then release):
--   1. hang (0.00-0.11 s): a copy of the body freezes, lit white, while a thin cut line opens across it
--      along the killer's swing (the anime "already cut" beat)
--   2. split (0.11-0.45 s): the half above the cut slides off along the swing, the rest slumps and
--      tips away from the killer, every piece tumbling on its own
--   3. shatter (0.35-0.80 s): the pieces fade and break into small 3D crystal wedges in the monster's
--      own glow colour
--   4. souls (0.30-1.10 s): a few wisps rise off the body and curve into the killer, a small reward
--      pulse when they land
-- The killer alone also gets a little extra hit-stop, a short zoom-in punch and a camera kick.
-- Everything is anchored client-side, no collisions or queries, and capped by the graphics quality.

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local KillFx = {}

local player = Players.LocalPlayer
local deps: any = {}
local quality = 0.75
local alive: { any } = {}
local MAX_PIECES = 36

local function rootOf(p: any): BasePart?
	local char = typeof(p) == "Instance" and p:IsA("Player") and p.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- the monster's own glow: the brightest neon on it, else a soft moon white
local function glowOf(model: Model): Color3
	local best, bestV = Color3.fromRGB(226, 222, 255), -1
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon and d.Transparency < 0.9 then
			local h, s, v = d.Color:ToHSV()
			local score = v + s * 0.5
			if score > bestV then
				best, bestV = d.Color, score
			end
		end
	end
	return best
end

local function newPart(class: string, props: { [string]: any }): BasePart
	local p = Instance.new(class) :: BasePart
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function step(dt: number)
	local i = 1
	while i <= #alive do
		local fx = alive[i]
		fx.age += dt
		if fx.update(fx, dt) then
			i += 1
		else
			fx.done(fx)
			table.remove(alive, i)
		end
	end
end

-- the pieces: copies of the body's visible parts, biggest first
local function copyBody(model: Model, folder: Folder): { any }
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.95 and d.Name ~= "HumanoidRootPart" and d.Size.Magnitude > 0.15 then
			table.insert(parts, d)
		end
	end
	table.sort(parts, function(a, b)
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)
	local cap = math.max(8, math.floor(MAX_PIECES * quality + 0.5))
	local out = {}
	for n, src in parts do
		if n > cap then
			-- the rest just vanish with the body: they are the smallest trims
			break
		end
		local ok, copy = pcall(function()
			local was = src.Archivable
			src.Archivable = true
			local c = src:Clone()
			src.Archivable = was
			return c
		end)
		if ok and copy then
			for _, ch in copy:GetChildren() do
				if not (ch:IsA("DataModelMesh") or ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture")) then
					ch:Destroy()
				end
			end
			local c = copy :: BasePart
			c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = true, false, false, false, false
			c.CFrame = src.CFrame
			c.Parent = folder
			table.insert(out, { part = c, size = c.Size, t0 = c.Transparency })
		end
	end
	return out
end

local function hideBody(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		elseif d:IsA("BillboardGui") or d:IsA("Beam") or d:IsA("Trail") then
			(d :: any).Enabled = false
		elseif d:IsA("ParticleEmitter") or d:IsA("PointLight") then
			(d :: any).Enabled = false
		end
	end
end

-- a thin bright plane across the body along the swing: opens in 0.06 s, holds, then thins away
local function cutLine(center: Vector3, along: Vector3, tilt: number, length: number, color: Color3, folder: Folder)
	local cf = CFrame.lookAt(center, center + along) * CFrame.Angles(0, 0, tilt)
	local core = newPart("Part", { Material = Enum.Material.Neon, Color = Color3.new(1, 1, 1), Size = Vector3.new(0.05, 0.05, 0.05), CFrame = cf, Parent = folder })
	local glow = newPart("Part", { Material = Enum.Material.Neon, Color = color, Transparency = 0.45, Size = Vector3.new(0.05, 0.05, 0.05), CFrame = cf, Parent = folder })
	table.insert(alive, {
		age = 0,
		update = function(fx, _dt)
			local a = fx.age
			local open = math.clamp(a / 0.06, 0, 1)
			local thin = if a < 0.2 then 1 else math.max(0, 1 - (a - 0.2) / 0.22)
			local len = length * (0.35 + 0.65 * (1 - (1 - open) ^ 3)) * (1 + a * 0.6)
			core.Size = Vector3.new(0.08 * thin + 0.01, 0.02 + 0.06 * thin, len)
			glow.Size = Vector3.new(0.34 * thin + 0.01, 0.04 + 0.1 * thin, len * 1.08)
			glow.Transparency = 0.45 + 0.55 * (1 - thin)
			return a < 0.45
		end,
		done = function()
			core:Destroy()
			glow:Destroy()
		end,
	})
end

-- small 3D crystal wedges thrown out of a piece as it breaks
local function shards(at: Vector3, n: number, color: Color3, size: number, away: Vector3, folder: Folder)
	for _ = 1, n do
		local s = size * (0.35 + math.random() * 0.5)
		local w = newPart("WedgePart", { Material = Enum.Material.Neon, Color = color:Lerp(Color3.new(1, 1, 1), math.random() * 0.4), Size = Vector3.new(s * 0.35, s, s * 0.6), CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6.3, math.random() * 6.3, math.random() * 6.3), Parent = folder })
		local dir = (Vector3.new(math.random() - 0.5, math.random() * 0.9 + 0.2, math.random() - 0.5).Unit + away * 0.6)
		local vel = dir * (9 + math.random() * 10)
		local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 18
		local life = 0.45 + math.random() * 0.3
		local s0 = w.Size
		table.insert(alive, {
			age = 0,
			update = function(fx, dt)
				vel += Vector3.new(0, -46, 0) * dt
				vel *= math.exp(-dt * 2.5)
				local k = fx.age / life
				w.CFrame = (w.CFrame + vel * dt) * CFrame.Angles(spin.X * dt, spin.Y * dt, spin.Z * dt)
				w.Size = s0 * math.max(0.05, 1 - k ^ 1.6)
				w.Transparency = math.clamp((k - 0.5) * 2, 0, 1)
				return k < 1
			end,
			done = function()
				w:Destroy()
			end,
		})
	end
end

-- wisps that rise off the body and curve into the killer (a quadratic arc that re-aims every frame)
local function souls(from: Vector3, killer: Player, n: number, color: Color3, folder: Folder)
	for i = 1, n do
		local orb = newPart("Part", { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = color:Lerp(Color3.new(1, 1, 1), 0.35), Size = Vector3.new(0.45, 0.45, 0.45), CFrame = CFrame.new(from), Parent = folder })
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.18, 0)
		a0.Parent = orb
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.18, 0)
		a1.Parent = orb
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
		tr.Transparency = NumberSequence.new(0.2, 1)
		tr.LightEmission = 1
		tr.Lifetime = 0.25
		tr.FaceCamera = true
		tr.WidthScale = NumberSequence.new(1, 0)
		tr.Parent = orb
		local ang = (i / n) * math.pi * 2 + math.random() * 0.6
		local lift = from + Vector3.new(math.cos(ang) * 3.2, 4 + math.random() * 2.5, math.sin(ang) * 3.2)
		local delay = 0.25 + i * 0.06
		local fly = 0.5 + math.random() * 0.15
		table.insert(alive, {
			age = 0,
			update = function(fx, _dt)
				local a = fx.age - delay
				if a < 0 then
					orb.Transparency = 1
					return true
				end
				orb.Transparency = 0
				local root = rootOf(killer)
				local to = if root then root.Position + Vector3.new(0, 0.6, 0) else lift + Vector3.new(0, 4, 0)
				local k = math.clamp(a / fly, 0, 1)
				local e = k * k * (3 - 2 * k)
				local p = from:Lerp(lift, e):Lerp(lift:Lerp(to, e), e)
				orb.CFrame = CFrame.new(p)
				orb.Size = Vector3.one * (0.45 * (1 - 0.5 * k))
				if k >= 1 then
					if killer == player and root then
						deps.ring(to - Vector3.new(0, 2.4, 0), 0.6, 2.4, 0.22, color, 0.12, true)
					end
					return false
				end
				return true
			end,
			done = function()
				orb:Destroy()
			end,
		})
	end
end

-- model: the monster (still in the world when its last hit arrives); at: the hit point; killer: Player
function KillFx.play(model: Instance?, at: Vector3, killer: any, heavy: boolean?)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or model:GetAttribute("KillFxDone") then
		return
	end
	model:SetAttribute("KillFxDone", true)
	local folder = Instance.new("Folder")
	folder.Name = "KillFx"
	folder.Parent = deps.fxFolder or workspace
	local color = glowOf(model)
	local cf, size = model:GetBoundingBox()
	local center = cf.Position
	local pieces = copyBody(model, folder)
	hideBody(model)

	-- the swing's line: across the line from the killer to the body
	local kroot = rootOf(killer)
	local away = if kroot then (center - kroot.Position) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, -1)
	away = if away.Magnitude > 0.05 then away.Unit else Vector3.new(0, 0, -1)
	local across = away:Cross(Vector3.yAxis)
	local tilt = math.rad(if math.random() < 0.5 then -28 else 28)
	-- the cut plane: through the hit height, tipped like the blade
	local cutN = (Vector3.yAxis * math.cos(tilt) + across * math.sin(tilt)).Unit
	local cutAt = Vector3.new(center.X, math.clamp(at.Y, center.Y - size.Y * 0.3, center.Y + size.Y * 0.3), center.Z)
	cutLine(cutAt - away * (size.Magnitude * 0.25), across, tilt, size.Magnitude * 1.25, color, folder)

	local glowPart = newPart("Part", { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Color = Color3.new(1, 1, 1), Transparency = 0.2, Size = Vector3.one * 0.5, CFrame = CFrame.new(at), Parent = folder })
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = color, 14, 4
	light.Parent = glowPart

	-- each piece's own path, decided once
	for _, pc in pieces do
		local p = pc.part :: BasePart
		local above = (p.Position - cutAt):Dot(cutN) > 0
		pc.above = above
		local spread = (p.Position - center) * Vector3.new(1, 0, 1)
		spread = if spread.Magnitude > 0.05 then spread.Unit else away
		if above then
			pc.vel = across * math.sign(tilt) * 7 + away * 5 + Vector3.new(0, 7, 0) + spread * 3
		else
			pc.vel = away * 3 + spread * 2.5 + Vector3.new(0, 2, 0)
		end
		pc.spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * (if above then 9 else 5)
		pc.broke = false
		pc.breakAt = 0.36 + math.random() * 0.22
		-- white-hot to start
		pc.color = p.Color
		p.Color = Color3.new(1, 1, 1)
		p.Material = Enum.Material.Neon
	end

	local shardBudget = math.floor(26 * quality)
	local shardEach = math.max(1, math.floor(shardBudget / math.max(1, #pieces)))
	table.insert(alive, {
		age = 0,
		update = function(fx, dt)
			local a = fx.age
			light.Brightness = 4 * math.max(0, 1 - a / 0.5)
			glowPart.Size = Vector3.one * (0.5 + a * 9)
			glowPart.Transparency = math.clamp(0.2 + a / 0.25, 0, 1)
			for _, pc in pieces do
				local p = pc.part :: BasePart
				if p.Parent == nil then
					continue
				end
				if a < 0.11 then
					-- hang: held still and white
					continue
				end
				local k = a - 0.11
				-- white bleeds back into its own colour, then toward the glow as it breaks
				local back = math.clamp(k / 0.12, 0, 1)
				p.Color = Color3.new(1, 1, 1):Lerp(pc.color:Lerp(color, 0.35), back)
				if back >= 1 and p.Material == Enum.Material.Neon then
					p.Material = Enum.Material.SmoothPlastic
				end
				pc.vel += Vector3.new(0, if pc.above then -30 else -38, 0) * dt
				pc.vel *= math.exp(-dt * 1.8)
				p.CFrame = (p.CFrame + pc.vel * dt) * CFrame.Angles(pc.spin.X * dt, pc.spin.Y * dt, pc.spin.Z * dt)
				local fade = math.clamp((a - pc.breakAt + 0.12) / 0.3, 0, 1)
				p.Transparency = pc.t0 + (1 - pc.t0) * fade
				p.Size = pc.size * (1 - 0.35 * fade)
				if not pc.broke and a >= pc.breakAt then
					pc.broke = true
					shards(p.Position, shardEach, color, math.clamp(pc.size.Magnitude * 0.45, 0.35, 1.6), away, folder)
				end
			end
			return a < 0.9
		end,
		done = function()
			-- shards and souls clean themselves; the folder goes once they have
			task.delay(1.2, function()
				folder:Destroy()
			end)
		end,
	})

	local nSouls = if heavy then 6 else 4
	if typeof(killer) == "Instance" and killer:IsA("Player") then
		souls(center, killer, math.max(2, math.floor(nSouls * (0.5 + quality * 0.5))), color, folder)
	end
	if deps.dustRing then
		local g = deps.groundBelow and deps.groundBelow(center)
		if g then
			deps.dustRing(g, math.clamp(size.Magnitude * 0.6, 2, 9), color:Lerp(Color3.fromRGB(120, 112, 130), 0.6))
		end
	end

	if killer == player then
		-- the killer's own beat: a held frame, a punch-in and a kick (shake only on big hits)
		if deps.extendHitStop then
			deps.extendHitStop(if heavy then 0.14 else 0.1)
		end
		if deps.zoomPunch then
			deps.zoomPunch(if heavy then -7 else -4.5)
		end
		if deps.addShake then
			deps.addShake(if heavy then 0.5 else 0.3)
		end
	end
end

function KillFx.setQuality(q: number)
	quality = q
end

function KillFx.init(d)
	deps = d
	RunService.Heartbeat:Connect(step)
end

return KillFx
