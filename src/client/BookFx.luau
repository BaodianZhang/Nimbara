-- BookFx: the effects shared by Nimbara's two books (the Menu journal, GameMenu.luau, and the title book,
-- Onboarding.client.luau): a page that sweeps across when you turn to another page, gold motes drifting up
-- around an open book, a shimmer running along its gold trim, a burst of sparkles and a puff of dust when a
-- book lands, and the sounds that go with them. Everything is drawn with plain frames (no image assets).
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local BookFx = {}

local GOLD = Color3.fromRGB(232, 198, 124)
local GOLD_LIGHT = Color3.fromRGB(255, 240, 200)

local function new(class, props, children)
	local o = Instance.new(class)
	for k, v in props or {} do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if props and props.Parent then
		o.Parent = props.Parent
	end
	return o
end
local function tween(o, t, props, style, dir)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end
BookFx.tween = tween

-- sounds (through the game's Sfx module, so the Settings volumes apply)
local Sfx
function BookFx.sound(key: string, vol: number?, pitch: number?)
	pcall(function()
		Sfx = Sfx or require(script.Parent:WaitForChild("Sfx"))
		Sfx.play(key, nil, vol, pitch)
	end)
end
function BookFx.pageSound()
	BookFx.sound("foliage", 0.28, 1.7 + math.random() * 0.25) -- a papery rustle
end
function BookFx.thumpSound()
	BookFx.sound("land", 0.35, 0.75)
end

-- Hide Roblox's chat while a book is up. Each caller passes its own key; chat comes back once no book
-- wants it hidden (the Menu can open over the title book).
local chatHolds, chatWas = {}, nil
function BookFx.holdChat(key: string, hide: boolean)
	chatHolds[key] = if hide then true else nil
	pcall(function()
		local tcs = game:GetService("TextChatService")
		local cfg = tcs:FindFirstChildOfClass("ChatWindowConfiguration")
		local bar = tcs:FindFirstChildOfClass("ChatInputBarConfiguration")
		if next(chatHolds) then
			chatWas = chatWas or { cfg and cfg.Enabled, bar and bar.Enabled }
			if cfg then
				cfg.Enabled = false
			end
			if bar then
				bar.Enabled = false
			end
		elseif chatWas then
			if cfg then
				cfg.Enabled = chatWas[1] ~= false
			end
			if bar then
				bar.Enabled = chatWas[2] ~= false
			end
			chatWas = nil
		end
	end)
end

-- the design-pixel scale of a frame (its AbsoluteSize against its own offset size), for converting
local function unit(frame: GuiObject): number
	local w = frame.Size.X.Offset
	if w <= 0 then
		return 1
	end
	return math.max(frame.AbsoluteSize.X / w, 0.01)
end

-- A page turn over `page` (a frame inside `book`): a sheet lifts from the page's outer edge and sweeps
-- toward the spine, covering the old page; `mid` swaps the content underneath; the sheet folds away into
-- the spine revealing the new page. `fromRight` false sweeps the other way (a left page).
-- `color` is the sheet's paper colour. Returns once the content has been swapped.
function BookFx.pageTurn(book: GuiObject, page: GuiObject, z: number, color: Color3, mid: () -> (), fromRight: boolean?)
	if fromRight == nil then
		fromRight = true
	end
	local k = unit(book)
	local w = page.AbsoluteSize.X / k
	local h = page.AbsoluteSize.Y / k
	local x0 = (page.AbsolutePosition.X - book.AbsolutePosition.X) / k
	local y0 = (page.AbsolutePosition.Y - book.AbsolutePosition.Y) / k
	local outer = if fromRight then x0 + w else x0
	local spine = if fromRight then x0 else x0 + w
	-- the sheet is white and its gradient carries the colour (a gradient multiplies the background)
	local edgeC = color:Lerp(GOLD_LIGHT, 0.3)
	local midC = color:Lerp(Color3.new(1, 1, 1), 0.07)
	local foldC = color:Lerp(Color3.new(0, 0, 0), 0.35)
	local function grad(lead: boolean)
		-- lead: the moving edge is on the sheet's outer side
		local a0, a1 = if lead == fromRight then edgeC else foldC, if lead == fromRight then foldC else edgeC
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0, a0),
			ColorSequenceKeypoint.new(0.12, a0:Lerp(midC, 0.6)),
			ColorSequenceKeypoint.new(0.5, midC),
			ColorSequenceKeypoint.new(0.88, a1:Lerp(midC, 0.6)),
			ColorSequenceKeypoint.new(1, a1),
		})
	end
	local sheet = new("Frame", {
		Name = "TurningPage", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = z,
		AnchorPoint = Vector2.new(if fromRight then 1 else 0, 0), Position = UDim2.fromOffset(outer, y0), Size = UDim2.fromOffset(0, h), Parent = book,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 10) }),
		new("UIGradient", { Color = grad(true) }),
	})
	-- a fine gold line along the moving edge
	local edge = new("Frame", {
		BackgroundColor3 = GOLD, BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = z,
		AnchorPoint = Vector2.new(if fromRight then 0 else 1, 0), Position = UDim2.new(if fromRight then 0 else 1, 0, 0, 8), Size = UDim2.new(0, 2, 1, -16), Parent = sheet,
	})
	-- a soft shadow cast beyond the moving edge, onto the page underneath
	local shadow = new("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = z,
		AnchorPoint = Vector2.new(if fromRight then 1 else 0, 0), Position = UDim2.new(if fromRight then 0 else 1, 0, 0, 0), Size = UDim2.new(0, 30, 1, 0), Parent = sheet,
	}, {
		new("UIGradient", { Transparency = NumberSequence.new(if fromRight then 1 else 0.5, if fromRight then 0.5 else 1) }),
	})
	Debris:AddItem(sheet, 1.5) -- never left behind, whatever happens
	BookFx.pageSound()
	-- 1: the sheet sweeps from the outer edge to the spine
	tween(sheet, 0.15, { Size = UDim2.fromOffset(w, h) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
	local ok, err = pcall(mid)
	if not ok then
		warn("BookFx page turn: " .. tostring(err))
	end
	-- 2: it folds away into the spine; the shadow now trails its other edge
	sheet.AnchorPoint = Vector2.new(if fromRight then 0 else 1, 0)
	sheet.Position = UDim2.fromOffset(spine, y0)
	shadow.AnchorPoint = Vector2.new(if fromRight then 0 else 1, 0)
	shadow.Position = UDim2.new(if fromRight then 1 else 0, 0, 0, 0)
	shadow.UIGradient.Transparency = NumberSequence.new(if fromRight then 0.55 else 1, if fromRight then 1 else 0.55)
	edge.AnchorPoint = Vector2.new(if fromRight then 1 else 0, 0)
	edge.Position = UDim2.new(if fromRight then 1 else 0, 0, 0, 8)
	sheet.UIGradient.Color = grad(false)
	tween(sheet, 0.22, { Size = UDim2.fromOffset(0, h) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	task.delay(0.24, function()
		sheet:Destroy()
	end)
end

-- The page's new lines appear as if being written: a wash of paper over `page` slides away left to
-- right, with a faint gold glow at its leading edge.
function BookFx.inkReveal(page: GuiObject, z: number, color: Color3, t: number?)
	local wash = new("Frame", {
		Name = "InkWash", BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = page,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 12) }),
		new("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, color), ColorSequenceKeypoint.new(0.42, color),
				ColorSequenceKeypoint.new(0.5, color:Lerp(GOLD_LIGHT, 0.35)), ColorSequenceKeypoint.new(0.58, color), ColorSequenceKeypoint.new(1, color),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.38, 1), NumberSequenceKeypoint.new(0.5, 0.5),
				NumberSequenceKeypoint.new(0.62, 0), NumberSequenceKeypoint.new(1, 0),
			}),
			Offset = Vector2.new(-0.65, 0),
		}),
	})
	local g = wash.UIGradient
	tween(g, t or 0.5, { Offset = Vector2.new(0.65, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	Debris:AddItem(wash, (t or 0.5) + 0.05)
end

-- A band of light sweeping diagonally across `frame` (a glint on leather or gold).
function BookFx.glint(frame: GuiObject, z: number, t: number?, strength: number?)
	local band = new("Frame", {
		Name = "Glint", BackgroundColor3 = GOLD_LIGHT, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = frame,
	}, {
		new("UICorner", { CornerRadius = UDim.new(0, 20) }),
		new("UIGradient", {
			Rotation = 25,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 1 - (strength or 0.22)),
				NumberSequenceKeypoint.new(0.6, 1), NumberSequenceKeypoint.new(1, 1),
			}),
			Offset = Vector2.new(-1, 0),
		}),
	})
	tween(band.UIGradient, t or 0.55, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	Debris:AddItem(band, (t or 0.55) + 0.05)
end

-- A silk bookmark ribbon hanging from the bottom edge of a book, at (x, y) in `parent`'s design pixels.
-- It swings on a soft spring: call the returned `kick(strength)` when the book moves (a landing, a page
-- turn) and it sways and settles.
function BookFx.ribbon(parent: GuiObject, x: number, y: number, z: number, color: Color3, length: number?)
	local L = length or 74
	-- the holder is twice the ribbon's length and centred on the pivot, so rotating it swings the ribbon
	-- about the book's edge
	local holder = new("Frame", { Name = "Ribbon", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(16, L * 2), ZIndex = z, Parent = parent })
	local band = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, -4), Size = UDim2.fromOffset(15, L - 6), ZIndex = z, Parent = holder,
	}, {
		new("UIGradient", { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, color:Lerp(Color3.new(0, 0, 0), 0.25)), ColorSequenceKeypoint.new(0.35, color:Lerp(Color3.new(1, 1, 1), 0.18)), ColorSequenceKeypoint.new(1, color:Lerp(Color3.new(0, 0, 0), 0.3)) }) }),
	})
	-- a fine gold stitch down its middle
	new("Frame", { BackgroundColor3 = GOLD, BackgroundTransparency = 0.45, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.new(0, 1, 1, -12), ZIndex = z, Parent = band })
	-- the swallow-tail end: two little points
	for _, side in { -1, 1 } do
		new("Frame", {
			BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.15), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45 * side,
			Position = UDim2.new(0.5, side * 3.5, 1, 0), Size = UDim2.fromOffset(8, 12), ZIndex = z, Parent = band,
		})
	end
	local angle, vel = 0, 0
	local running = false
	local function kick(strength: number?)
		vel += (strength or 1) * 160 * (if math.random() < 0.5 then -1 else 1)
		if running then
			return
		end
		running = true
		task.spawn(function()
			local RS = game:GetService("RunService")
			while holder.Parent and (math.abs(angle) > 0.05 or math.abs(vel) > 0.5) do
				local dt = math.min(RS.RenderStepped:Wait(), 1 / 30)
				-- a damped spring back to hanging straight
				vel += (-angle * 60 - vel * 3.2) * dt
				angle += vel * dt
				holder.Rotation = angle
			end
			holder.Rotation = 0
			angle, vel = 0, 0
			running = false
		end)
	end
	return kick, holder
end

-- Gold motes drifting up around an open book (give a ZIndex below the book so they pass behind it).
-- Returns a function that stops them.
function BookFx.motes(book: GuiObject, z: number, rate: number?)
	local alive = true
	task.spawn(function()
		while alive and book.Parent do
			if book.Visible and book.AbsoluteSize.X > 0 then
				local k = unit(book)
				local W = book.AbsoluteSize.X / k
				local H = book.AbsoluteSize.Y / k
				local s = math.random(2, 5)
				-- (drawn behind the book: they show along its sides and rise past its top edge)
				local x = if math.random() < 0.5 then -70 + math.random() * 110 else W - 40 + math.random() * 110
				if math.random() < 0.3 then
					x = math.random() * W
				end
				local y = H * (0.45 + math.random() * 0.6)
				local m = new("Frame", {
					BackgroundColor3 = if math.random() < 0.7 then GOLD else GOLD_LIGHT, BorderSizePixel = 0, ZIndex = z,
					AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(s, s), BackgroundTransparency = 1, Parent = book,
				}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
				local life = 2.6 + math.random() * 2
				tween(m, 0.6, { BackgroundTransparency = 0.15 })
				tween(m, life, { Position = UDim2.fromOffset(x + math.random(-40, 40), y - math.random(150, 300)) }, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
				task.delay(life * 0.55, function()
					if m.Parent then
						tween(m, life * 0.45, { BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 1) })
					end
				end)
				Debris:AddItem(m, life + 0.1)
			end
			task.wait(rate or 0.16)
		end
	end)
	return function()
		alive = false
	end
end

-- A light running along a UIStroke (the gold trim) every few seconds. Returns a function that stops it.
function BookFx.shimmer(stroke: UIStroke, every: number?)
	local g = new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.45, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.55, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.42, 0.35), NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.58, 0.35), NumberSequenceKeypoint.new(1, 0.35),
		}),
		Rotation = 25, Offset = Vector2.new(-1, 0), Parent = stroke,
	})
	local alive = true
	task.spawn(function()
		while alive and g.Parent do
			g.Offset = Vector2.new(-1, 0)
			tween(g, 1.4, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			task.wait((every or 4.5) + 1.4)
		end
	end)
	return function()
		alive = false
		g:Destroy()
	end
end

-- Four-point sparkles bursting from a point (x, y in `parent`'s design pixels).
function BookFx.sparkles(parent: GuiObject, x: number, y: number, z: number, count: number?, spread: number?)
	for _ = 1, count or 10 do
		local a = math.random() * math.pi * 2
		local dist = (spread or 90) * (0.5 + math.random() * 0.7)
		local s = math.random(10, 18)
		local star = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(s, s), Rotation = math.random(0, 45), ZIndex = z, Parent = parent })
		for _, sz in { Vector2.new(0.22, 1), Vector2.new(1, 0.22) } do
			new("Frame", { BackgroundColor3 = if math.random() < 0.5 then GOLD else GOLD_LIGHT, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(sz.X, sz.Y), ZIndex = z, Parent = star }, {
				new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			})
		end
		local t = 0.55 + math.random() * 0.35
		tween(star, t, { Position = UDim2.fromOffset(x + math.cos(a) * dist, y + math.sin(a) * dist * 0.6 - 20), Rotation = star.Rotation + math.random(90, 200), Size = UDim2.fromOffset(2, 2) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		Debris:AddItem(star, t + 0.05)
	end
end

-- A puff of dust along a line (where a book lands), in `parent`'s design pixels: many small soft puffs
-- rolling outward and up, thinning as they go.
function BookFx.dust(parent: GuiObject, x: number, y: number, width: number, z: number, color: Color3?)
	for k = 1, 26 do
		local side = if k % 2 == 0 then 1 else -1
		local s = math.random(8, 22)
		local px = x + side * (0.15 + math.random() * 0.85) * width * 0.5
		local puff = new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(px, y + math.random(-4, 4)), Size = UDim2.fromOffset(s, s),
			BackgroundColor3 = color or Color3.fromRGB(214, 206, 196), BackgroundTransparency = 0.5 + math.random() * 0.2, BorderSizePixel = 0, ZIndex = z, Parent = parent,
		}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		local t = 0.7 + math.random() * 0.6
		local far = math.abs(px - x) / math.max(width * 0.5, 1)
		tween(puff, t, {
			Position = UDim2.fromOffset(px + side * (20 + far * 110 + math.random(0, 40)), y - math.random(8, 46)),
			Size = UDim2.fromOffset(s * 2, s * 2), BackgroundTransparency = 1,
		}, Enum.EasingStyle.Quart)
		Debris:AddItem(puff, t + 0.05)
	end
end

return BookFx
