--!strict
-- MapData: the island map as a painted image. Asks the server (MapService) what the island really holds,
-- then paints it in a soft anime style into an EditableImage that the minimap and the Map page both show:
--   ground   three-step cel shading lit from the north-west, gentle height bands with faint contour lines,
--            paths, sand and rock in their own colours, an inked coastline and the island's cliff hanging below
--   water    deeper is bluer, with a white line of foam along every shore
--   things   puffy tree crowns (lit side, shade side, outline, a soft shadow), bushes, specks of flowers,
--            stone lanterns glowing, red torii, and every visible part from above in its own colour
-- When the server says the island changed (MapPatch), the things are painted again over the kept ground.

local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MapData = {}
MapData.ready = false
local changed = Instance.new("BindableEvent")
MapData.Changed = changed.Event -- fires after every (re)paint
MapData.image = nil :: EditableImage?
MapData.size = Vector2.new(1, 1) -- image size in pixels
MapData.info = nil :: any
MapData.bounds = { 0, 0, 1, 1 } -- the land's extent, as 0..1 of the map
MapData.fogImage = nil :: EditableImage? -- clouds over what the player hasn't explored (fog maps only)
MapData.fogScale = Vector2.one -- the fog image's size, as a fraction of the map image's

local SCALE = 2 -- image pixels per map cell (small islands get more, so they stay sharp when opened up)

local remotes = ReplicatedStorage:WaitForChild("Nimbara"):WaitForChild("Remotes")

---------------------------------------------------------------------------------------------------
-- palette
type RGB = { number }
local function rgb(r: number, g: number, b: number): RGB
	return { r, g, b }
end
local function mix(a: RGB, b: RGB, t: number): RGB
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end
local GRASS_LO, GRASS_HI = rgb(164, 214, 124), rgb(104, 172, 118)
local SHADOW = rgb(62, 66, 128)
local LIGHT = rgb(255, 250, 222)
local INK = rgb(48, 44, 84)
local CLIFF = rgb(126, 108, 140)
local SHALLOW, DEEP = rgb(160, 226, 228), rgb(70, 132, 200)
local FOAM = rgb(240, 252, 252)
local GROUND_COLOURS: { [string]: RGB } = {
	Ground = rgb(222, 194, 146), Mud = rgb(196, 160, 120), Sand = rgb(240, 224, 176), Sandstone = rgb(232, 196, 150),
	Rock = rgb(176, 168, 192), Slate = rgb(160, 156, 184), Basalt = rgb(132, 128, 156), Limestone = rgb(214, 206, 200),
	Granite = rgb(190, 180, 196), Marble = rgb(232, 228, 236), Cobblestone = rgb(206, 192, 176), Pavement = rgb(214, 204, 188),
	Brick = rgb(210, 150, 130), Snow = rgb(246, 248, 255), Glacier = rgb(210, 236, 250), Ice = rgb(214, 238, 250),
	Salt = rgb(244, 240, 236), CrackedLava = rgb(160, 90, 90), WoodPlanks = rgb(186, 140, 100),
}
local THING_COLOURS: { [string]: RGB } = {
	TreeSakura = rgb(248, 184, 208), TreeMoonoak = rgb(92, 158, 116), TreeMaple = rgb(236, 118, 84), TreeWisteria = rgb(186, 154, 236),
	BushCamellia = rgb(110, 168, 112), BushMoonbell = rgb(148, 170, 232), BushAzalea = rgb(236, 150, 190),
	PropRock = rgb(178, 172, 196), PropBamboo = rgb(140, 196, 110), PropToro = rgb(214, 206, 196), PropTorii = rgb(222, 70, 60),
	PropPavilion = rgb(112, 96, 126), PropHokora = rgb(214, 80, 70), PropFestPole = rgb(120, 92, 80), PropLilyPad = rgb(120, 190, 110),
	PropReeds = rgb(176, 196, 110), PropTeaSet = rgb(200, 170, 140), PropOffering = rgb(250, 246, 236),
	PropWildflowerGold = rgb(252, 214, 96), PropWildflowerWhite = rgb(252, 252, 246), PropWildflowerLilac = rgb(204, 172, 244),
	PropWildflowerBlue = rgb(140, 184, 252), PropWildflowerPink = rgb(252, 160, 202), PropSpiderLily = rgb(244, 92, 112),
	PropCarpetWhite = rgb(246, 246, 240), PropCarpetBlue = rgb(160, 196, 250), PropCarpetPink = rgb(250, 182, 214),
	PropCarpetGold = rgb(250, 222, 120), PropCarpetLilac = rgb(212, 186, 246),
}

---------------------------------------------------------------------------------------------------
-- pixels
local IW, IH = 1, 1
local px: buffer = buffer.create(4)
local base: buffer? = nil -- the painted ground, kept so the things can be repainted over it
local paintedBounds = { 0, 0, 1, 1 }

local function put(x: number, y: number, c: RGB, a: number)
	if x < 0 or y < 0 or x >= IW or y >= IH or a <= 0 then
		return
	end
	local o = (y * IW + x) * 4
	if a >= 1 then
		buffer.writeu8(px, o, c[1])
		buffer.writeu8(px, o + 1, c[2])
		buffer.writeu8(px, o + 2, c[3])
		buffer.writeu8(px, o + 3, 255)
		return
	end
	local da = buffer.readu8(px, o + 3) / 255
	local oa = a + da * (1 - a)
	if oa <= 0 then
		return
	end
	for k = 0, 2 do
		local dc = buffer.readu8(px, o + k)
		buffer.writeu8(px, o + k, math.clamp(math.floor((c[k + 1] * a + dc * da * (1 - a)) / oa + 0.5), 0, 255))
	end
	buffer.writeu8(px, o + 3, math.floor(oa * 255 + 0.5))
end

-- a filled disc with a soft edge; shade(dx, dy, r) picks the colour inside (cel lighting)
local function disc(cx: number, cy: number, r: number, shade: (number, number, number) -> RGB, alpha: number, wobble: number?, seed: number?)
	local x0, x1 = math.floor(cx - r - 2), math.ceil(cx + r + 2)
	local y0, y1 = math.floor(cy - r - 2), math.ceil(cy + r + 2)
	for y = y0, y1 do
		for x = x0, x1 do
			local dx, dy = x + 0.5 - cx, y + 0.5 - cy
			local d = math.sqrt(dx * dx + dy * dy)
			local rr = r
			if wobble then
				local ang = math.atan2(dy, dx)
				rr = r * (1 + wobble * math.sin(ang * 6 + (seed or 0)) + wobble * 0.5 * math.sin(ang * 11 + (seed or 0) * 1.7))
			end
			local cover = math.clamp(rr - d + 0.5, 0, 1)
			if cover > 0 then
				put(x, y, shade(dx, dy, rr - d), cover * alpha)
			end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- the ground
local function paintGround(info)
	local w, h = info.w, info.h
	local g: buffer = info.ground
	local mats: { string } = info.materials
	local waterId = table.find(mats, "Water") or -1
	local range = (info.hi - info.lo) / 255 -- studs per height step
	IW, IH = w * SCALE, h * SCALE
	px = buffer.create(IW * IH * 4)
	local function cls(i: number, j: number): number
		if i < 0 or j < 0 or i >= w or j >= h then
			return 0
		end
		return buffer.readu8(g, (j * w + i) * 2)
	end
	local function val(i: number, j: number): number
		i, j = math.clamp(i, 0, w - 1), math.clamp(j, 0, h - 1)
		return buffer.readu8(g, (j * w + i) * 2 + 1)
	end
	local function isLand(c: number): boolean
		return c ~= 0 and c ~= waterId
	end
	-- the land height at a cell, borrowing a neighbour's where the cell isn't land
	local function hgt(i: number, j: number): number
		if isLand(cls(i, j)) then
			return val(i, j)
		end
		for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			if isLand(cls(i + o[1], j + o[2])) then
				return val(i + o[1], j + o[2])
			end
		end
		return 0
	end
	local lightX, lightY, lightZ = -0.55, 0.78, -0.42 -- from the north-west, high
	local BANDS = 7
	local rows = 0
	for y = 0, IH - 1 do
		local v = (y + 0.5) / SCALE - 0.5
		local j0 = math.floor(v)
		local fy = v - j0
		for x = 0, IW - 1 do
			local u = (x + 0.5) / SCALE - 0.5
			local i0 = math.floor(u)
			local fx = u - i0
			-- how much of each kind is here (bilinear), so coasts are smooth curves, not steps
			local land, wet = 0, 0
			for k = 0, 3 do
				local ci, cj = i0 + k % 2, j0 + k // 2
				local wgt = (if k % 2 == 1 then fx else 1 - fx) * (if k // 2 == 1 then fy else 1 - fy)
				local c = cls(ci, cj)
				if isLand(c) then
					land += wgt
				elseif c == waterId then
					wet += wgt
				end
			end
			local o = (y * IW + x) * 4
			if land >= 0.5 then
				-- height and slope, smoothly between cells (the slope is blended from each corner's, so the
				-- cel light follows the hills in curves instead of cell-sized squares)
				local hh = hgt(i0, j0) * (1 - fx) * (1 - fy) + hgt(i0 + 1, j0) * fx * (1 - fy) + hgt(i0, j0 + 1) * (1 - fx) * fy + hgt(i0 + 1, j0 + 1) * fx * fy
				local hx, hz = 0, 0
				local grassW, groundR, groundG, groundB, groundW = 0, 0, 0, 0, 0
				for k = 0, 3 do
					local ci, cj = i0 + k % 2, j0 + k // 2
					local wgt = (if k % 2 == 1 then fx else 1 - fx) * (if k // 2 == 1 then fy else 1 - fy)
					hx += (hgt(ci + 1, cj) - hgt(ci - 1, cj)) * 0.5 * wgt
					hz += (hgt(ci, cj + 1) - hgt(ci, cj - 1)) * 0.5 * wgt
					local c = cls(ci, cj)
					if isLand(c) then
						local m = mats[c] or "Grass"
						if m == "Grass" or m == "LeafyGrass" then
							grassW += wgt
						else
							local gc = GROUND_COLOURS[m] or GRASS_LO
							groundR += gc[1] * wgt
							groundG += gc[2] * wgt
							groundB += gc[3] * wgt
							groundW += wgt
						end
					end
				end
				hx *= range / info.cell
				hz *= range / info.cell
				local nl = math.sqrt(hx * hx + 1 + hz * hz)
				local lit = (-hx * lightX + lightY - hz * lightZ) / nl
				local band = math.floor(hh / 256 * BANDS)
				-- grass by height band, paths and stone blended in by how much of each is here
				local col: RGB = mix(GRASS_LO, GRASS_HI, band / (BANDS - 1))
				if groundW > 0 then
					local gcol = { groundR / groundW, groundG / groundW, groundB / groundW }
					local share = groundW / (groundW + grassW)
					-- a firm edge (not a blur) where a path meets the grass, like an inked drawing
					col = mix(col, gcol, math.clamp((share - 0.35) * 4, 0, 1))
				end
				-- steep slopes show their rock
				local steep = math.sqrt(hx * hx + hz * hz)
				if steep > 1.4 and groundW == 0 then
					col = mix(col, GROUND_COLOURS.Rock, math.clamp((steep - 1.4) * 0.8, 0, 0.75))
				end
				-- three-step cel light
				if lit > 0.9 then
					col = mix(col, LIGHT, 0.14)
				elseif lit < 0.62 then
					col = mix(col, SHADOW, 0.3)
				elseif lit < 0.78 then
					col = mix(col, SHADOW, 0.13)
				end
				-- a faint contour line where the height band changes
				local edgeDist = math.abs(hh / 256 * BANDS - math.floor(hh / 256 * BANDS + 0.5))
				local perPx = math.max(math.sqrt(hx * hx + hz * hz) * info.cell / range / 256 * BANDS / SCALE, 1e-3)
				if edgeDist / perPx < 0.6 then
					col = mix(col, SHADOW, 0.12)
				end
				-- the coast and the island's edge are inked
				if land < 0.62 then
					col = if wet > 0.3 then mix(col, rgb(236, 226, 186), 0.6) else mix(col, INK, 0.85)
				end
				buffer.writeu8(px, o, col[1])
				buffer.writeu8(px, o + 1, col[2])
				buffer.writeu8(px, o + 2, col[3])
				buffer.writeu8(px, o + 3, 255)
			elseif wet >= 0.35 or (land + wet) >= 0.5 then
				-- water: depth by colour, foam where land is near
				local i, j = math.clamp(math.floor(u + 0.5), 0, w - 1), math.clamp(math.floor(v + 0.5), 0, h - 1)
				local depth = if cls(i, j) == waterId then val(i, j) / 10 else 0.5
				local col = mix(SHALLOW, DEEP, math.clamp(depth / 9, 0, 1))
				if land > 0.25 then
					col = FOAM
				elseif land > 0.05 then
					col = mix(col, FOAM, 0.45)
				end
				-- soft sparkle streaks across the water, like a painted lake
				if bit32.bxor(x * 7919, y * 104729) % 157 == 0 then
					col = mix(col, FOAM, 0.5)
				end
				buffer.writeu8(px, o, col[1])
				buffer.writeu8(px, o + 1, col[2])
				buffer.writeu8(px, o + 2, col[3])
				buffer.writeu8(px, o + 3, 255)
			else
				-- the sky: the island's cliff hangs just below its southern edge
				for k = 1, 5 * SCALE do
					-- (how much land is just above, blended between cells, so the cliff's edge curves)
					local vy = ((y - k) + 0.5) / SCALE - 0.5
					local jj = math.floor(vy)
					local fyy = vy - jj
					local cov = (if isLand(cls(i0, jj)) then (1 - fx) * (1 - fyy) else 0)
						+ (if isLand(cls(i0 + 1, jj)) then fx * (1 - fyy) else 0)
						+ (if isLand(cls(i0, jj + 1)) then (1 - fx) * fyy else 0)
						+ (if isLand(cls(i0 + 1, jj + 1)) then fx * fyy else 0)
					if cov >= 0.5 then
						local t = k / (5 * SCALE)
						local col = mix(CLIFF, rgb(84, 70, 110), t)
						buffer.writeu8(px, o, col[1])
						buffer.writeu8(px, o + 1, col[2])
						buffer.writeu8(px, o + 2, col[3])
						buffer.writeu8(px, o + 3, math.floor(255 * (1 - t * 0.85)))
						break
					end
				end
			end
		end
		rows += 1
		if rows % 24 == 0 then
			RunService.Heartbeat:Wait()
		end
	end
	-- where the land is (as 0..1 of the map), so the big map can open framed on the island
	local i0, j0, i1, j1 = w, h, 0, 0
	for j = 0, h - 1 do
		for i = 0, w - 1 do
			if isLand(cls(i, j)) or cls(i, j) == waterId then
				i0, j0, i1, j1 = math.min(i0, i), math.min(j0, j), math.max(i1, i), math.max(j1, j)
			end
		end
	end
	paintedBounds = { (i0 - 2) / w, (j0 - 2) / h, (i1 + 3) / w, (j1 + 3) / h }
	base = buffer.create(IW * IH * 4)
	buffer.copy(base :: buffer, 0, px, 0)
end

---------------------------------------------------------------------------------------------------
-- the things
local function paintThings(info)
	if base then
		buffer.copy(px, 0, base :: buffer, 0)
	end
	local kinds: { string } = info.kinds
	local cellPx = SCALE / info.cell -- image pixels per stud
	local list = {}
	local t: buffer = info.things
	for i = 0, buffer.len(t) // 8 - 1 do
		local o = i * 8
		table.insert(list, {
			x = buffer.readu16(t, o) / 8 * SCALE, y = buffer.readu16(t, o + 2) / 8 * SCALE,
			kind = kinds[buffer.readu8(t, o + 4)] or "", r = buffer.readu8(t, o + 5) / 8 * cellPx,
			yaw = buffer.readu8(t, o + 6) / 255 * math.pi * 2, seed = buffer.readu8(t, o + 7),
		})
	end
	table.sort(list, function(a, b)
		return a.y < b.y
	end)
	local painted = 0
	local function breathe()
		painted += 1
		if painted % 400 == 0 then
			RunService.Heartbeat:Wait()
		end
	end
	-- 1. flowers and carpets: specks and soft patches
	for _, e in list do
		local c = THING_COLOURS[e.kind]
		if c and (string.find(e.kind, "Wildflower") or e.kind == "PropSpiderLily") then
			local x, y = math.floor(e.x), math.floor(e.y)
			put(x, y, c, 0.95)
			put(x + 1, y, c, 0.5)
			put(x, y + 1, mix(c, SHADOW, 0.25), 0.55)
		elseif c and string.find(e.kind, "Carpet") then
			disc(e.x, e.y, math.max(1.2, e.r), function()
				return c
			end, 0.55, 0.12, e.seed)
		end
		breathe()
	end
	-- 2. visible parts from above
	local p: buffer = info.parts
	-- lowest first, so a canopy covers its trunk and a roof its floor
	local porder = table.create(buffer.len(p) // 12, 0)
	for i = 0, buffer.len(p) // 12 - 1 do
		porder[i + 1] = i
	end
	table.sort(porder, function(a, b)
		return buffer.readu8(p, a * 12 + 10) < buffer.readu8(p, b * 12 + 10)
	end)
	for _, i in porder do
		local o = i * 12
		local cx, cy = buffer.readu16(p, o) / 8 * SCALE, buffer.readu16(p, o + 2) / 8 * SCALE
		local fx, fz = buffer.readu8(p, o + 4) / 2 * cellPx, buffer.readu8(p, o + 5) / 2 * cellPx
		local c = rgb(buffer.readu8(p, o + 7), buffer.readu8(p, o + 8), buffer.readu8(p, o + 9))
		c = mix(c, LIGHT, 0.08)
		local edge = mix(c, INK, 0.35)
		if buffer.readu8(p, o + 11) == 1 then
			-- a mesh (a boulder, an outcrop): a soft rounded shape, lit from the north-west
			local rr = math.max(1, (fx + fz) / 4)
			disc(cx + rr * 0.3, cy + rr * 0.4, rr, function()
				return rgb(40, 40, 86)
			end, 0.25, 0.1, i)
			disc(cx, cy, rr, function(dx, dy, inside)
				if inside < 0.8 and rr > 1.6 then
					return edge
				elseif dx + dy > rr * 0.2 then
					return mix(c, SHADOW, 0.25)
				elseif dx + dy < -rr * 0.6 then
					return mix(c, LIGHT, 0.25)
				end
				return c
			end, 1, 0.12, i)
			breathe()
			continue
		end
		-- a block (a floor, a roof, a wall): a soft-cornered tile, lit on its north-west edge and shaded on
		-- its south-east one, with an inked outline, like a building in a drawn map
		local hx, hz = fx / 2, fz / 2
		local rad = math.min(hx, hz) * 0.35
		local lit, dark = mix(c, LIGHT, 0.22), mix(c, SHADOW, 0.22)
		for y = math.floor(cy - hz - 1), math.ceil(cy + hz + 1) do
			for x = math.floor(cx - hx - 1), math.ceil(cx + hx + 1) do
				local dx, dy = math.abs(x + 0.5 - cx) - (hx - rad), math.abs(y + 0.5 - cy) - (hz - rad)
				local out = math.sqrt(math.max(dx, 0) ^ 2 + math.max(dy, 0) ^ 2) + math.min(math.max(dx, dy), 0) - rad
				local cover = math.clamp(0.5 - out, 0, 1)
				if cover > 0 then
					local col = c
					if out > -0.9 and hx > 1.2 and hz > 1.2 then
						col = edge
					elseif (x + 0.5 - cx) + (y + 0.5 - cy) < -(hx + hz) * 0.55 then
						col = lit
					elseif (x + 0.5 - cx) + (y + 0.5 - cy) > (hx + hz) * 0.55 then
						col = dark
					end
					put(x, y, col, cover * 0.95)
				end
			end
		end
		breathe()
	end
	-- 3. bushes, rocks and props
	for _, e in list do
		local c = THING_COLOURS[e.kind]
		if not c or string.find(e.kind, "Tree") or string.find(e.kind, "Wildflower") or string.find(e.kind, "Carpet") or e.kind == "PropSpiderLily" then
			continue
		end
		local r = math.max(e.r, 0.9)
		if e.kind == "PropTorii" then
			-- a red gate: the crossbeam across the path, two posts
			local ax, ay = math.cos(e.yaw), -math.sin(e.yaw)
			local half = math.max(e.r, 3)
			for s = -half, half, 0.5 do
				put(math.floor(e.x + ax * s), math.floor(e.y + ay * s), c, 1)
				put(math.floor(e.x + ax * s), math.floor(e.y + ay * s + 1), mix(c, INK, 0.35), 0.8)
			end
			for _, s in { -half * 0.7, half * 0.7 } do
				disc(e.x + ax * s, e.y + ay * s, 1.1, function()
					return mix(c, INK, 0.4)
				end, 1)
			end
		elseif e.kind == "PropToro" then
			-- a stone lantern: a warm glow round a little stone
			disc(e.x, e.y, r * 2.6, function()
				return rgb(255, 222, 150)
			end, 0.22)
			disc(e.x, e.y, math.max(1, r), function(dx, dy)
				return if dx + dy > 0 then mix(c, SHADOW, 0.25) else c
			end, 1)
		else
			local dark = mix(c, SHADOW, 0.3)
			local edge = mix(c, INK, 0.5)
			disc(e.x, e.y, r, function(dx, dy, inside)
				if inside < 0.8 and r > 1.6 then
					return edge
				elseif dx + dy > r * 0.25 then
					return dark
				elseif dx + dy < -r * 0.7 then
					return mix(c, LIGHT, 0.3)
				end
				return c
			end, 1, if string.find(e.kind, "Bush") or e.kind == "PropRock" then 0.1 else nil, e.seed)
		end
		breathe()
	end
	-- 4. trees: soft shadows first, then the crowns, north to south so nearer ones overlap
	local SHADE_C = rgb(40, 40, 86)
	for _, e in list do
		if string.find(e.kind, "Tree") then
			disc(e.x + e.r * 0.35, e.y + e.r * 0.45, e.r * 1.02, function()
				return SHADE_C
			end, 0.26, 0.08, e.seed)
			breathe()
		end
	end
	for _, e in list do
		local c = THING_COLOURS[e.kind]
		if c and string.find(e.kind, "Tree") then
			local r = math.max(e.r, 2)
			local dark = mix(c, SHADOW, 0.32)
			local light = mix(c, LIGHT, 0.32)
			local edge = mix(c, INK, 0.55)
			local seed = e.seed * 1.3 + e.x * 0.1
			disc(e.x, e.y, r, function(dx, dy, inside)
				if inside < 0.85 then
					return edge
				end
				-- the lit top-left, the shaded bottom-right, a bright spot where the light lands
				local hx, hy = dx + r * 0.38, dy + r * 0.38
				if hx * hx + hy * hy < (r * 0.34) ^ 2 then
					return light
				end
				-- a second line of clumps inside, so the crown reads as leaves, not a coin
				local ang = math.atan2(dy, dx)
				local rr = math.sqrt(dx * dx + dy * dy)
				if math.abs(rr - r * 0.55) < 0.6 and math.sin(ang * 5 + seed) > 0.3 then
					return mix(c, SHADOW, 0.18)
				end
				if dx + dy > r * 0.2 then
					return dark
				end
				return c
			end, 1, 0.09, seed)
			breathe()
		end
	end
end

-- each map this client has painted: its info, its pixels and ground, and its image
type Entry = { id: string, info: any, px: buffer, base: buffer?, w: number, h: number, bounds: { number }, img: EditableImage?, scale: number, fogImg: EditableImage?, fogScale: Vector2 }

---------------------------------------------------------------------------------------------------
-- fog of war: soft painted clouds over the squares the player hasn't been near. The server sends which
-- squares are clear (base64 digits, 6 squares each); the clouds are painted a few pixels a square with
-- smooth edges, a little billow and a faint lavender rim, so they read as drawn clouds, not tiles.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_INDEX: { [number]: number } = {}
for i = 1, 64 do
	B64_INDEX[string.byte(B64, i)] = i - 1
end
local CLOUD, CLOUD_SHADE, CLOUD_RIM = rgb(248, 247, 252), rgb(206, 204, 236), rgb(168, 160, 214)
local function paintFog(e: Entry)
	local fog = e.info.fog
	if type(fog) ~= "table" then
		return
	end
	local fw, fh = fog.w, fog.h
	local clear = buffer.create(fw * fh)
	local bits = fog.bits or ""
	for i = 1, math.min(#bits, math.ceil(fw * fh / 6)) do
		local v = B64_INDEX[string.byte(bits, i)] or 0
		for k = 0, 5 do
			local idx = (i - 1) * 6 + k
			if idx < fw * fh and bit32.extract(v, k) == 1 then
				buffer.writeu8(clear, idx, 1)
			end
		end
	end
	-- blur the clear squares twice (a soft field, not steps), so the cloud edge is round
	local field = table.create(fw * fh, 0)
	for idx = 0, fw * fh - 1 do
		field[idx + 1] = buffer.readu8(clear, idx)
	end
	for _ = 1, 2 do
		local nxt = table.create(fw * fh, 0)
		for j = 0, fh - 1 do
			for i = 0, fw - 1 do
				local sum, n = 0, 0
				for dj = -1, 1 do
					for di = -1, 1 do
						local ii, jj = i + di, j + dj
						local wgt = if di == 0 and dj == 0 then 4 elseif di == 0 or dj == 0 then 2 else 1
						if ii >= 0 and jj >= 0 and ii < fw and jj < fh then
							sum += field[jj * fw + ii + 1] * wgt
						end
						n += wgt
					end
				end
				nxt[j * fw + i + 1] = sum / n
			end
		end
		field = nxt
	end
	local function cleared(i: number, j: number): number
		if i < 0 or j < 0 or i >= fw or j >= fh then
			return 0
		end
		return field[j * fw + i + 1]
	end
	local P = math.clamp(math.floor(e.w / fw + 0.5), 3, 8) -- pixels a square
	local W, H = fw * P, fh * P
	local b = buffer.create(W * H * 4)
	for y = 0, H - 1 do
		local v = (y + 0.5) / P - 0.5
		local j0 = math.floor(v)
		local ty = v - j0
		ty = ty * ty * (3 - 2 * ty)
		for x = 0, W - 1 do
			local u = (x + 0.5) / P - 0.5
			local i0 = math.floor(u)
			local tx = u - i0
			tx = tx * tx * (3 - 2 * tx)
			local c = cleared(i0, j0) * (1 - tx) * (1 - ty) + cleared(i0 + 1, j0) * tx * (1 - ty) + cleared(i0, j0 + 1) * (1 - tx) * ty + cleared(i0 + 1, j0 + 1) * tx * ty
			-- billows: slow waves bend the edge so it curls like a cloud
			local n = math.sin(x * 0.11 + y * 0.07) * 0.5 + math.sin(x * 0.043 - y * 0.09 + 1.7) * 0.5
			local t = (1 - c) + n * 0.12
			local a = math.clamp((t - 0.42) / 0.3, 0, 1)
			a = a * a * (3 - 2 * a)
			local o = (y * W + x) * 4
			if a <= 0 then
				buffer.writeu32(b, o, 0)
				continue
			end
			local col = mix(CLOUD, CLOUD_SHADE, math.clamp(0.5 + n * 0.5, 0, 1) * 0.45)
			if a < 0.85 then
				col = mix(col, CLOUD_RIM, (1 - math.abs(a - 0.45) / 0.45) * 0.55) -- the inked rim of a drawn cloud
			end
			buffer.writeu8(b, o, col[1])
			buffer.writeu8(b, o + 1, col[2])
			buffer.writeu8(b, o + 2, col[3])
			buffer.writeu8(b, o + 3, math.floor(math.min(a, 0.97) * 255))
		end
		if y % 48 == 0 then
			RunService.Heartbeat:Wait()
		end
	end
	if e.fogImg and e.fogImg.Size ~= Vector2.new(W, H) then
		e.fogImg:Destroy()
		e.fogImg = nil
	end
	e.fogImg = e.fogImg or AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
	if e.fogImg then
		e.fogImg:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), b)
	end
	local span = Vector2.new(e.info.w * e.info.cell, e.info.h * e.info.cell)
	e.fogScale = Vector2.new(fw * fog.size / span.X, fh * fog.size / span.Y)
end
local entries: { [string]: Entry } = {}
local order: { string } = {} -- most recently shown last; only a couple are kept
local current: Entry? = nil

-- write an entry's pixels into its image (made on first use)
local function upload(e: Entry): boolean
	if not e.img then
		e.img = AssetService:CreateEditableImage({ Size = Vector2.new(e.w, e.h) })
	end
	if not e.img then
		warn("[Map] no room for the map image on this device")
		return false
	end
	(e.img :: EditableImage):WritePixelsBuffer(Vector2.zero, Vector2.new(e.w, e.h), e.px)
	return true
end

local function show(e: Entry?)
	current = e
	if e then
		MapData.image = e.img
		MapData.size = Vector2.new(e.w, e.h)
		MapData.info = e.info
		MapData.bounds = e.bounds
		MapData.fogImage = e.fogImg
		MapData.fogScale = e.fogScale
		MapData.ready = e.img ~= nil
	else
		MapData.ready = false
	end
	changed:Fire()
end

---------------------------------------------------------------------------------------------------
-- world <-> map
function MapData.toUV(pos: Vector3): Vector2
	local info = MapData.info
	if not info then
		return Vector2.new(0.5, 0.5)
	end
	return Vector2.new((pos.X - info.x0) / (info.w * info.cell), (pos.Z - info.z0) / (info.h * info.cell))
end
-- the significant places, as { name, u, v, key, kind } (key: "known", or how the player's found it)
function MapData.places(): { { any } }
	local out = {}
	local info = MapData.info
	if info then
		for _, p in info.places do
			table.insert(out, { p[1], p[2] / info.w, p[3] / info.h, p[4], p[5] })
		end
	end
	return out
end
-- studs across the whole map (its longer side)
function MapData.span(): number
	local info = MapData.info
	return if info then math.max(info.w, info.h) * info.cell else 1
end

-- paint a map from what the server sent (the ground once, then the things over it)
local function paint(info): Entry
	SCALE = math.clamp(math.ceil(760 / math.max(info.w, info.h)), 2, 5)
	paintGround(info)
	paintThings(info)
	return { id = info.id, info = info, px = px, base = base, w = IW, h = IH, bounds = paintedBounds, img = nil, scale = SCALE, fogImg = nil, fogScale = Vector2.one }
end
-- repaint an entry's things after a change
local function repaint(e: Entry)
	px, base, IW, IH, SCALE = e.px, e.base, e.w, e.h, e.scale
	paintThings(e.info)
	e.px = px
end

-- start: keep the map of wherever the player stands (Moonveil, the Thornwild, the plaza, an island)
task.spawn(function()
	local fn = remotes:FindFirstChild("MapData") or remotes:WaitForChild("MapData", 120)
	if not fn then
		return -- this place has no maps
	end
	local rf = fn :: RemoteFunction
	local list: { any } = {}
	local function refreshList()
		local ok, l = pcall(rf.InvokeServer, rf, "list")
		if ok and type(l) == "table" then
			list = l
		end
	end
	refreshList()
	local loading = false
	local patch = remotes:WaitForChild("MapPatch", 10) :: RemoteEvent?
	if patch then
		patch.OnClientEvent:Connect(function(id, update, extra)
			if id == "fog" then
				-- more of a map explored: repaint its clouds
				local e = entries[update]
				if e and type(e.info.fog) == "table" and type(extra) == "string" then
					e.info.fog.bits = extra
					paintFog(e)
					if e == current then
						MapData.fogImage = e.fogImg
						MapData.fogScale = e.fogScale
						changed:Fire()
					end
				end
				return
			end
			if id == "list" then
				task.spawn(refreshList)
				-- a map made afresh (an island grew): paint it again from the new ground
				if type(update) == "string" and entries[update] then
					local e = entries[update] :: Entry
					entries[update] = nil
					local at = table.find(order, update)
					if at then
						table.remove(order, at)
					end
					if e == current then
						current = nil -- the loop below loads it again
					end
					task.delay(5, function()
						if e.img and e ~= current then
							e.img:Destroy()
						end
					end)
				end
				return
			end
			local e = entries[id]
			if not e or type(update) ~= "table" then
				return
			end
			for k, v in update do
				e.info[k] = v
			end
			repaint(e)
			if upload(e) and e == current then
				changed:Fire()
			end
		end)
	end
	-- which map is under the player (the smallest that holds them)
	local function under(pos: Vector3): any
		local best, area = nil, math.huge
		for _, m in list do
			local u, v = (pos.X - m.x0) / (m.w * m.cell), (pos.Z - m.z0) / (m.h * m.cell)
			if u >= 0 and v >= 0 and u <= 1 and v <= 1 and m.w * m.h * m.cell * m.cell < area then
				best, area = m, m.w * m.h * m.cell * m.cell
			end
		end
		return best
	end
	local lastList = 0
	while true do
		task.wait(1)
		local ch = Players.LocalPlayer.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root or loading then
			continue
		end
		local m = under(root.Position)
		if not m and os.clock() - lastList > 8 then
			lastList = os.clock()
			task.spawn(refreshList) -- maybe a map is new here (an island just made)
		end
		local id = m and m.id
		if (current and current.id) == id then
			continue
		end
		if not id then
			show(nil)
			continue
		end
		local e = entries[id]
		if not e then
			loading = true
			local ok, info = pcall(rf.InvokeServer, rf, "get", id)
			if ok and type(info) == "table" and info.ground then
				e = paint(info)
				paintFog(e :: Entry)
				entries[id] = e
				upload(e :: Entry)
			else
				warn("[Map] couldn't load the map:", id, info)
			end
			loading = false
		end
		if e then
			local at = table.find(order, id)
			if at then
				table.remove(order, at)
			end
			table.insert(order, id)
			-- keep the two most recent maps; let the others go
			while #order > 2 do
				local old = table.remove(order, 1) :: string
				local oe = entries[old]
				if oe and oe.img then
					oe.img:Destroy()
				end
				if oe and oe.fogImg then
					oe.fogImg:Destroy()
				end
				entries[old] = nil
			end
			show(e)
		end
	end
end)

return MapData
