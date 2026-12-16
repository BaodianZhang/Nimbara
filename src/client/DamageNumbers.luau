-- Floating damage and heal numbers (task 016). Drawn on the screen rather than as world billboards, so
-- every frame each number can be placed with care:
--   * it pops in, settles, floats up on a shallow arc and fades, all within 0.8 s; arcs alternate left
--     and right per target
--   * rapid hits on one target stack in free vertical slots instead of piling on one spot
--   * it steps up out of the way of monster health bars, attack "!" warnings, the player's own health
--     bar and the boss bar, and of other numbers (nearby enemies too), and stays inside the screen
--   * text grows with the amount, between a readable minimum and a capped maximum, with a thin dark
--     outline for bright scenery. Normal damage is white; a critical is bold orange with one small,
--     brief shake; heals are green with a plus; damage you take is a soft red with a minus
-- One call per confirmed hit (the server's "hit", "dmgPlayer" and "heal" events): nothing here
-- changes damage, timing or health.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local DamageNumbers = {}

local LIFE = 0.8
local RISE = 44 -- pixels floated up over a lifetime
local ARC = 20 -- pixels sideways at the end of the arc
local SLOT_AGE = 0.45 -- a number holds its slot this long
local MAX_SLOTS = 5
local MARGIN = 8 -- from screen edges
local GAP = 4 -- clearance from bars, warnings and other numbers
local MAX_LIFT = 70 -- pixels a number may be lifted to clear other numbers
local MAX_DROP = 60 -- pixels it may drop back to stay under a monster bar or warning
local MAX_SIDE = 110 -- pixels it may step aside when neither works

local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local FONT_CRIT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local OUTLINE = Color3.fromRGB(18, 14, 22)
local COLORS = {
	hit = Color3.fromRGB(255, 255, 255),
	crit = Color3.fromRGB(255, 150, 40),
	heal = Color3.fromRGB(110, 235, 130),
	hurt = Color3.fromRGB(255, 120, 110),
}

local player = Players.LocalPlayer
local holder: Frame
local active = {} -- live numbers, oldest first
local dirs: { [any]: number } = {} -- the arc side each target used last
local avoidGui: () -> { GuiObject } = function()
	return {}
end
local uiScale = 1

local function sizeFor(amount: number, kind: string): number
	local s = math.clamp(14 + 5 * math.log(1 + math.max(0, amount)), 18, 38)
	if kind == "crit" then
		s = math.min(s * 1.15, 42)
	end
	return math.floor(s * uiScale + 0.5)
end

-- show a number at a world position; key groups numbers by target (a monster model, say)
function DamageNumbers.show(pos: Vector3, amount: number, kind: string, key: any?)
	if not holder then
		return
	end
	key = key or "none"
	local now = os.clock()
	local dir = -(dirs[key] or -1)
	dirs[key] = dir
	-- the lowest slot no recent number on this target still holds
	local used = {}
	for _, n in active do
		if n.key == key and now - n.born < SLOT_AGE then
			used[n.slot] = true
		end
	end
	local slot = 0
	while used[slot] and slot < MAX_SLOTS - 1 do
		slot += 1
	end
	local text = if kind == "heal" then "+" .. amount elseif kind == "hurt" then "-" .. amount else tostring(amount)
	local size = sizeFor(amount, kind)
	local font = if kind == "crit" then FONT_CRIT else FONT
	-- (an estimate: measuring the text exactly would yield, and this runs inside the hit handler;
	-- Gotham's digits are about 0.62 of the size wide)
	local w = #text * size * (if kind == "crit" then 0.68 else 0.62) + 6
	local h = size + 4
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = UDim2.fromOffset(w, h)
	l.FontFace = font
	l.TextSize = size
	l.Text = text
	l.TextColor3 = COLORS[kind] or COLORS.hit
	l.Visible = false
	local st = Instance.new("UIStroke")
	st.Color = OUTLINE
	st.Thickness = if size >= 30 then 2 else 1.5
	st.Transparency = 0.1
	st.Parent = l
	local sc = Instance.new("UIScale")
	sc.Parent = l
	l.Parent = holder
	table.insert(active, { l = l, st = st, sc = sc, pos = pos, key = key, slot = slot, dir = dir, born = now, w = w, h = h, kind = kind, lift = 0, side = 0 })
	-- a hard cap, in case of a storm of hits: the oldest go first
	while #active > 40 do
		table.remove(active, 1).l:Destroy()
	end
end

-- screen rectangles of things a number must not cover: monster bars and "!" warnings (billboards),
-- and the HUD bars handed in at init
local function billboardRect(bb: BillboardGui, cam: Camera, rects)
	local adornee = bb.Adornee
	if not bb.Enabled or not adornee or not adornee:IsA("BasePart") then
		return
	end
	local at = adornee.Position + bb.StudsOffsetWorldSpace
	local v = cam:WorldToViewportPoint(at)
	if v.Z <= 0 or v.Z > bb.MaxDistance then
		return
	end
	local w, h = bb.Size.X.Offset, bb.Size.Y.Offset
	table.insert(rects, { v.X - w / 2, v.Y - h / 2, v.X + w / 2, v.Y + h / 2, billboard = true })
end
local function gatherRects(cam: Camera)
	local rects = {}
	local pg = player:FindFirstChildOfClass("PlayerGui")
	if pg then
		for _, bb in pg:GetChildren() do
			if bb:IsA("BillboardGui") and bb.Name == "MobBar" then
				billboardRect(bb, cam, rects)
			end
		end
		for _, g in avoidGui() do
			if g and g.Visible and g:IsDescendantOf(pg) then
				local sg = g:FindFirstAncestorWhichIsA("ScreenGui")
				local inset = if sg and not sg.IgnoreGuiInset then GuiService:GetGuiInset() else Vector2.zero
				local p, s = g.AbsolutePosition + inset, g.AbsoluteSize
				table.insert(rects, { p.X, p.Y, p.X + s.X, p.Y + s.Y })
			end
		end
	end
	local fx = workspace:FindFirstChild("NimbaraFX")
	if fx then
		for _, bb in fx:GetChildren() do
			if bb:IsA("BillboardGui") and bb.Name == "Alert" then
				billboardRect(bb, cam, rects)
			end
		end
	end
	return rects
end

local function overlaps(a, b): boolean
	return a[1] < b[3] and a[3] > b[1] and a[2] < b[4] and a[4] > b[2]
end

local function step(dt: number)
	if #active == 0 then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local now = os.clock()
	local vp = cam.ViewportSize
	local rects = gatherRects(cam)
	local placed = {}
	local i = 1
	while i <= #active do
		local n = active[i]
		local age = now - n.born
		local t = age / LIFE
		if t >= 1 then
			n.l:Destroy()
			table.remove(active, i)
			continue
		end
		local v = cam:WorldToViewportPoint(n.pos)
		local vp0 = cam.ViewportSize
		if v.Z <= 0 or v.X < -60 or v.Y < -60 or v.X > vp0.X + 60 or v.Y > vp0.Y + 60 then
			-- what it hit is behind the camera or well off screen: don't pin a stray number to the edge
			n.l.Visible = false
			i += 1
			continue
		end
		-- the path: up with an ease-out, sideways on a shallow arc, stacked by slot
		local ease = 1 - (1 - t) ^ 2
		local x = v.X + n.dir * ARC * math.sin(t * math.pi * 0.5)
		local y = v.Y - 12 - RISE * ease - n.slot * n.h * 0.9
		if n.kind == "crit" and age < 0.14 then
			x += math.sin(age * 95) * 3 * (1 - age / 0.14) -- one small, brief shake
		end
		-- pop in big, settle, then fade over the last 40%
		local scale = if age < 0.09 then 1.5 - 0.6 * (age / 0.09) elseif age < 0.18 then 0.9 + 0.1 * ((age - 0.09) / 0.09) else 1
		local hw, hh = n.w * scale / 2, n.h * scale / 2 -- its size as drawn, pop included
		-- Keeping clear, within limits: a number never wanders far from what it hit. Over another
		-- number it steps up a little; over a monster bar or "!" warning (they sit above the head) it
		-- drops back below it a little; failing that it steps aside a little, on its arc's side first.
		-- Each move is capped, so in a real pile-up a number may briefly touch something rather than
		-- be flung across the screen.
		local function clear(cx: number, cy: number): any?
			local r = { cx - hw, cy - hh, cx + hw, cy + hh }
			for _, o in rects do
				if overlaps(r, o) then
					return o
				end
			end
			for _, o in placed do
				if overlaps(r, o) then
					return o
				end
			end
			return nil
		end
		local maxUp, maxDown, maxSide = MAX_LIFT * uiScale, MAX_DROP * uiScale, MAX_SIDE * uiScale
		local up, drop, side = 0, 0, 0
		for _ = 1, 6 do
			local cx, cy = x + side, y - up + drop
			local hit = clear(cx, cy)
			if not hit then
				break
			end
			local moved = false
			if hit.billboard then
				-- under it, or over it when that's the shorter way (a number that started just above)
				local down = (hit[4] + GAP + hh) - cy
				local over = (cy + hh) - hit[2] + GAP
				if over < down and up + over <= maxUp then
					up += over
					moved = true
				elseif drop + down <= maxDown then
					drop += down
					moved = true
				end
			else
				local lift = (cy + hh) - hit[2] + GAP
				if up + lift <= maxUp then
					up += lift
					moved = true
				end
			end
			if not moved then
				local right = hit[3] + GAP + hw - cx
				local left = hit[1] - GAP - hw - cx
				for _, dx in (if n.dir > 0 then { right, left } else { left, right }) do
					if math.abs(side + dx) <= maxSide then
						side += dx
						moved = true
						break
					end
				end
			end
			if not moved then
				break
			end
		end
		-- stepping up or aside eases rather than jumps; staying under a bar is a ceiling the rising
		-- number simply stops at, so it applies at once
		local k = math.min(1, dt * 16)
		n.lift += (up - n.lift) * k
		n.side += (side - n.side) * k
		y += drop - n.lift
		x += n.side
		x = math.clamp(x, hw + MARGIN, vp.X - hw - MARGIN)
		y = math.clamp(y, hh + MARGIN, vp.Y - hh - MARGIN)
		table.insert(placed, { x - hw, y - hh, x + hw, y + hh })
		n.l.Position = UDim2.fromOffset(x, y)
		n.sc.Scale = scale
		local fade = math.clamp((t - 0.6) / 0.4, 0, 1)
		n.l.TextTransparency = fade
		n.st.Transparency = 0.1 + 0.9 * fade
		n.l.Visible = true
		i += 1
	end
end

-- avoid: returns the HUD pieces numbers must keep clear of (player health bar, boss bar)
function DamageNumbers.init(avoid: (() -> { GuiObject })?)
	if holder then
		return
	end
	if avoid then
		avoidGui = avoid
	end
	local sg = Instance.new("ScreenGui")
	sg.Name = "DamageNumbers"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true -- so viewport points and gui offsets are the same space
	sg.DisplayOrder = -1 -- under menus and the HUD
	holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(1, 1)
	holder.Parent = sg
	sg.Parent = player:WaitForChild("PlayerGui")
	local function rescale()
		local cam = workspace.CurrentCamera
		local vpy = if cam then cam.ViewportSize.Y else 760
		uiScale = math.clamp(vpy / 760, 0.85, 1.2) -- phones keep a readable floor
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	RunService.RenderStepped:Connect(step)
	-- dead targets' arc memory is dropped every so often
	task.spawn(function()
		while true do
			task.wait(30)
			for k in dirs do
				if typeof(k) == "Instance" and not k.Parent then
					dirs[k] = nil
				end
			end
		end
	end)
end

return DamageNumbers
