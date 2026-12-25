--!nonstrict
-- Telegraphs (client): themed attack warnings on the ground, one design per monster (tools/telegraph/teledesign.py,
-- REVISIONS.md). Each design is an Edge mesh (the crisp outline and its pattern, shown at once) and a Fill mesh (the
-- soft body, grown from the source over the wind-up: when it reaches the edge, the blow lands). The last beat runs
-- the edge white; on impact the edge swells and fades. Shapes are read from the Meshes folder (TeleIndex lists them).
--
--   Telegraphs.play("Glass", groundPos, dir, radius, dur)            -- circle, cone or donut: radius in studs
--   Telegraphs.play("Foxfire", from, dir, length, dur, { width = 5 }) -- a lane
--   Telegraphs.has(name)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)

local Telegraphs = {}

local meshes = ReplicatedStorage.Nimbara:WaitForChild("Meshes")
local index = nil
local templates = {} -- name -> { edge = MeshPart, fill = MeshPart, edgeOff = Vector3, fillOff = Vector3 }
local folder: Folder? = nil

local function getIndex()
	if index == nil then
		local m = meshes:FindFirstChild("TeleIndex")
		index = if m then require(m :: ModuleScript) else false
	end
	return index or nil
end

function Telegraphs.has(name: string): boolean
	local idx = getIndex()
	return idx ~= nil and idx[name] ~= nil
end

-- build one part of a design: a flat Neon mesh, given a little height so it can be scaled (a flat box has Y = 0)
local function buildPart(modName: string)
	local mod = meshes:FindFirstChild(modName)
	if not mod then
		return nil
	end
	local data = require(mod :: ModuleScript)
	local f = BM.forge(data)
	local a = f:vertex(Vector3.new(0, -0.5, 0), Color3.new(0, 0, 0), 0)
	local b = f:vertex(Vector3.new(0, 0.5, 0), Color3.new(0, 0, 0), 0)
	f:tri(a, b, b)
	local part, live = f:build(nil, { static = true, material = Enum.Material.Neon, shadow = false })
	if live.stub then
		return nil
	end
	part.Name = modName
	return part, live.offset, data.unit or 10
end

local function template(name: string)
	local t = templates[name]
	if t ~= nil then
		return t or nil
	end
	local edge, eo, unit = buildPart("Tele" .. name .. "Edge")
	local fill, fo = buildPart("Tele" .. name .. "Fill")
	if not edge then
		templates[name] = false
		return nil
	end
	t = { edge = edge, fill = fill, edgeOff = eo, fillOff = fo, unit = unit }
	templates[name] = t
	return t
end

local function ground(p: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { workspace.CurrentCamera }
	if folder then
		table.insert(ignore, folder)
	end
	for _, pl in game:GetService("Players"):GetPlayers() do
		if pl.Character then
			table.insert(ignore, pl.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), params)
	return if hit then hit.Position else p
end

-- place a template part: model origin at base, scaled by sc (Vector3), offset scaled with it
local function place(part: BasePart, off: Vector3, base: CFrame, sc: Vector3, meshSize: Vector3)
	part.Size = Vector3.new(math.max(0.01, meshSize.X * sc.X), 0.05, math.max(0.01, meshSize.Z * sc.Z))
	part.CFrame = base * CFrame.new(off.X * sc.X, 0, off.Z * sc.Z)
end

-- each design moves the way its attack does (scale multiplier, extra yaw), on top of the fill and the last-beat flash
local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end
local MOTION = {
	-- the brush stroke sweeps open from its middle
	Ink = function(age, _k)
		return Vector3.new(0.12 + 0.88 * ease(age / 0.24), 1, 1), 0
	end,
	-- the glaive's crescent swings into place, as the blade is drawn back
	Glaive = function(age, _k)
		return Vector3.one, math.rad(-28) * (1 - ease(age / 0.32))
	end,
	-- the lotus opens: petals unfurl from a bud with a little overshoot, then turn slowly
	Lotus = function(age, _k)
		local o = math.clamp(age / 0.5, 0, 1)
		local sc = 0.5 + 0.5 * ease(o) + 0.06 * math.sin(o * math.pi)
		return Vector3.one * sc, 0.7 * (1 - ease(o)) + age * 0.18
	end,
	-- the pane strains: a shiver that grows as the shatter nears
	Glass = function(age, k)
		local strain = math.clamp((k - 0.55) / 0.45, 0, 1)
		return Vector3.one * (1 + 0.012 * strain * math.sin(age * 47)), math.rad(1.6) * strain * math.sin(age * 61)
	end,
	-- the wings beat
	Wing = function(age, _k)
		local f = 1 + 0.07 * math.sin(age * 10)
		return Vector3.new(f, 1, 1 - 0.03 * math.sin(age * 10)), 0
	end,
	-- the rune circle breathes as it turns (the turn is the index's spin)
	Moonfall = function(age, _k)
		return Vector3.one * (1 + 0.015 * math.sin(age * 5)), 0
	end,
	Ripple = function(age, _k)
		return Vector3.one * (1 + 0.02 * math.sin(age * 7)), 0
	end,
	-- fox-fire licks along the lane's edges
	Foxfire = function(age, _k)
		return Vector3.new(1 + 0.04 * math.sin(age * 13), 1, 1), 0
	end,
	-- Nocturne: the scales settle down like falling dust (a slight shrink as they land)
	Dust = function(age, k)
		return Vector3.one * (1.08 - 0.08 * ease(age / 0.5) - 0.02 * k), 0
	end,
	-- the gust's wind slashes ripple outward with each wingbeat
	Gust = function(age, _k)
		return Vector3.one * (1 + 0.035 * math.sin(age * 9)), 0
	end,
	-- the dive lane is drawn from the moth outward, like a held breath
	Dive = function(age, _k)
		return Vector3.new(1, 1, 0.2 + 0.8 * ease(age / 0.35)), 0
	end,
	-- the safe moonlight pool breathes slowly
	Sanctuary = function(age, _k)
		return Vector3.one * (1 + 0.025 * math.sin(age * 2.2)), 0
	end,
	Crescent = function(age, _k)
		return Vector3.new(1 + 0.08 * math.sin(age * 16), 1, 1), 0
	end,
}
-- echoes: a copy of the edge that pulses outward (inward for a donut, toward the safe middle) every beat
local ECHO = { Ripple = 0.5, Moonfall = 0.6, Halo = 0.55, Glass = 0.7, Lotus = 0.8, Dust = 0.6, Sanctuary = 1.4 }

function Telegraphs.play(name: string, at: Vector3, dir: Vector3?, size: number, dur: number, opts: any?): boolean
	local idx = getIndex()
	local info = idx and idx[name]
	if not info then
		return false
	end
	local t = template(name)
	if not t then
		return false
	end
	opts = opts or {}
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "Telegraphs"
		folder.Parent = workspace
	end
	local colour = opts.colour or info.colour
	local g = ground(at)
	local d = dir and Vector3.new(dir.X, 0, dir.Z) or Vector3.zAxis
	if d.Magnitude < 0.01 then
		d = Vector3.zAxis
	end
	d = d.Unit
	local base = CFrame.lookAt(g + Vector3.new(0, 0.12, 0), g + Vector3.new(0, 0.12, 0) + d)
	local unit = t.unit
	local sc
	if info.lane then
		local w = opts.width or 4
		-- the lane's unit frame: x -0.5..0.5 across, 0..1 forward (= -Z)
		sc = Vector3.new(w / unit, 1, size / unit)
	else
		sc = Vector3.new(size / unit, 1, size / unit)
	end
	local edge = t.edge:Clone()
	local eSize = t.edge.Size
	edge.Color = colour:Lerp(Color3.new(1, 1, 1), 0.25)
	edge.Transparency = 1
	place(edge, t.edgeOff, base, sc * 1.06, eSize)
	edge.Parent = folder
	local fill = t.fill and t.fill:Clone()
	local fSize = t.fill and t.fill.Size
	if fill then
		fill.Color = colour
		fill.Transparency = 1
		fill.Parent = folder
	end
	local spin = opts.spin or info.spin or 0
	local motion = MOTION[name]
	local echoEvery = ECHO[name]
	local nextEcho = 0.15
	local t0 = os.clock()
	local function echo(rot: CFrame)
		local c = t.edge:Clone()
		c.Color = colour:Lerp(Color3.new(1, 1, 1), 0.4)
		c.Parent = folder
		local e0 = os.clock()
		local inward = info.donut ~= nil
		local ce
		ce = RunService.RenderStepped:Connect(function()
			local q = math.clamp((os.clock() - e0) / 0.55, 0, 1)
			local m = if inward then 1.12 - 0.3 * ease(q) else 0.9 + 0.3 * ease(q)
			place(c, t.edgeOff, rot, sc * m, eSize)
			c.Transparency = 0.55 + 0.45 * q
			if q >= 1 then
				ce:Disconnect()
				c:Destroy()
			end
		end)
		Debris:AddItem(c, 2)
	end
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local age = os.clock() - t0
		local k = math.clamp(age / dur, 0, 1)
		local mscale, myaw = Vector3.one, 0
		if motion then
			mscale, myaw = motion(age, k)
		end
		local rot = base * CFrame.Angles(0, spin * age + myaw, 0)
		-- the edge settles in (1.06 -> 1) and fades up in the first tenth of a second
		local settle = 1 + 0.06 * (1 - math.clamp(age / 0.16, 0, 1)) ^ 2
		place(edge, t.edgeOff, rot, sc * settle * mscale, eSize)
		if echoEvery and age >= nextEcho and dur - age > 0.3 then
			nextEcho += echoEvery * (1 - 0.45 * k) -- the beat quickens as the blow nears
			echo(rot)
		end
		edge.Transparency = 1 - 0.92 * math.clamp(age / 0.12, 0, 1)
		if fill and info.safe then
			-- a safe pool is lit from the start and stays lit: no growing, no last-beat flash
			place(fill, t.fillOff, rot, sc * mscale, fSize)
			fill.Transparency = 1 - 0.85 * math.clamp(age / 0.4, 0, 1)
		elseif fill then
			if info.donut then
				fill.Transparency = 1 - 0.85 * k
				place(fill, t.fillOff, rot, sc, fSize)
			else
				-- eased so the last stretch reads as "now": slow start, steady middle
				local s = math.max(0.02, k ^ 0.85)
				local fsc = if info.lane then Vector3.new(sc.X, 1, sc.Z * s) else sc * s * mscale
				place(fill, t.fillOff, rot, fsc, fSize)
				fill.Transparency = 0.15 * (1 - k)
			end
		end
		local left = dur - age
		if left < 0.22 and not info.safe then
			-- last beat: the edge runs white
			edge.Color = colour:Lerp(Color3.new(1, 1, 1), 0.25 + 0.75 * (1 - math.max(0, left) / 0.22))
		end
		if k >= 1 then
			conn:Disconnect()
			-- impact: the edge swells and fades, the fill flashes and goes
			local i0 = os.clock()
			local c2
			c2 = RunService.RenderStepped:Connect(function()
				local q = math.clamp((os.clock() - i0) / 0.28, 0, 1)
				place(edge, t.edgeOff, rot, sc * (1 + 0.12 * q), eSize)
				edge.Transparency = 0.08 + 0.92 * q
				edge.Color = Color3.new(1, 1, 1)
				if fill then
					fill.Color = colour:Lerp(Color3.new(1, 1, 1), 0.6 * (1 - q))
					fill.Transparency = 0.1 + 0.9 * q
				end
				if q >= 1 then
					c2:Disconnect()
					edge:Destroy()
					if fill then
						fill:Destroy()
					end
				end
			end)
		end
	end)
	Debris:AddItem(edge, dur + 2)
	if fill then
		Debris:AddItem(fill, dur + 2)
	end
	return true
end

-- a travelling ring: a design's edge (a donut, e.g. Nova) rolls outward from r0 to r1 studs over dur seconds,
-- with a soft trail behind it; a short rise at the start so it never pops in. Used for waves you jump.
function Telegraphs.wave(name: string, at: Vector3, r0: number, r1: number, dur: number, opts: any?): boolean
	local idx = getIndex()
	local info = idx and idx[name]
	local t = info and template(name)
	if not t then
		return false
	end
	opts = opts or {}
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "Telegraphs"
		folder.Parent = workspace
	end
	local colour = opts.colour or info.colour
	local g = ground(at)
	local base = CFrame.new(g + Vector3.new(0, 0.15, 0))
	local edge = t.edge:Clone()
	local eSize = t.edge.Size
	edge.Color = colour:Lerp(Color3.new(1, 1, 1), 0.35)
	edge.Parent = folder
	local fill = t.fill and t.fill:Clone()
	local fSize = t.fill and t.fill.Size
	if fill then
		fill.Color = colour
		fill.Parent = folder
	end
	local unit = t.unit
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local age = os.clock() - t0
		local k = math.clamp(age / dur, 0, 1)
		local r = r0 + (r1 - r0) * k
		local sc = Vector3.new(r / unit, 1, r / unit)
		local rot = base * CFrame.Angles(0, age * 0.6, 0)
		place(edge, t.edgeOff, rot, sc, eSize)
		local fadeIn = math.clamp(age / 0.15, 0, 1)
		local fadeOut = math.clamp((1 - k) / 0.12, 0, 1)
		edge.Transparency = 1 - 0.95 * fadeIn * fadeOut
		if fill then
			place(fill, t.fillOff, rot, sc, fSize)
			fill.Transparency = 1 - 0.7 * fadeIn * fadeOut
		end
		if k >= 1 then
			conn:Disconnect()
			edge:Destroy()
			if fill then
				fill:Destroy()
			end
		end
	end)
	Debris:AddItem(edge, dur + 1)
	if fill then
		Debris:AddItem(fill, dur + 1)
	end
	return true
end

-- build the templates ahead of the first fight (each costs a static bake)
function Telegraphs.warm()
	local idx = getIndex()
	if not idx then
		return
	end
	for name in idx do
		template(name)
		task.wait()
	end
end

return Telegraphs
