-- TreeDress: phase 3 revision of the kept trees on the new Moonveil (task 019). Installed as
-- ServerStorage.NimbaraDev.TreeDress.
--
-- Each tree keeps its meshes; this adds, as ForgeDress markers (the meshes are made on the client, see
-- src/shared/TreeRecipes.luau):
--   * a moss collar round the trunk's foot, sized from the bark mesh's real trunk (not the root spread), with
--     a few faintly glowing moon mushrooms;
--   * 2-4 wisteria clusters hanging from the real underside of the crown (lowest crown vertices per cell),
--     palette from the tree (blossom trees pink, others moonlit lilac or jade);
--   * a gentle per-tree variation of the crown colours (kept in BaseColor attributes, so it never drifts).
--
-- Every marker is checked as it is placed and again by TreeDress.check():
--   collar   draped over 32 measured ground heights; against fresh rays its outer lip is under the ground
--            (not floating) and its shoulder above it (not buried);
--   strand   its top touches the crown it hangs from; nothing of any tree (bark, other crown lumps, other
--            trees) lies inside its hanging cylinder; its tip stays >= 4 studs above the ground.
--
--   local TD = require(NimbaraDev.TreeDress)
--   local report = TD.all(workspace.MoonveilNew.Trees)   -- dress every tree (replaces earlier dressing)
--   local check = TD.check(workspace.MoonveilNew.Trees)  -- re-verify everything

local ServerStorage = game:GetService("ServerStorage")
local FitCheck = require(ServerStorage.NimbaraDev.FitCheck)

local TD = {}

local CELL = 2

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }
groundParams.IgnoreWater = true

local function groundY(x: number, z: number, from: number): number?
	local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, -400, 0), groundParams)
	return hit and hit.Position.Y
end

-- spatial hash of points (x, z cells), each tagged with an owner id
local Hash = {}
Hash.__index = Hash
function Hash.new()
	return setmetatable({ cells = {} }, Hash)
end
function Hash:add(p: Vector3, tag)
	local k = math.floor(p.X / CELL) .. "," .. math.floor(p.Z / CELL)
	local c = self.cells[k]
	if not c then
		c = {}
		self.cells[k] = c
	end
	table.insert(c, { p, tag })
end
-- any point within r (horizontal) of (x, z) with y in [y0, y1], optionally skipping tag `skip`
function Hash:any(x: number, z: number, r: number, y0: number, y1: number, skip): Vector3?
	local cx0, cx1 = math.floor((x - r) / CELL), math.floor((x + r) / CELL)
	local cz0, cz1 = math.floor((z - r) / CELL), math.floor((z + r) / CELL)
	for i = cx0, cx1 do
		for j = cz0, cz1 do
			local c = self.cells[i .. "," .. j]
			if c then
				for _, e in c do
					local p = e[1]
					if p.Y >= y0 and p.Y <= y1 and (skip == nil or e[2] ~= skip) and (p.X - x) ^ 2 + (p.Z - z) ^ 2 <= r * r then
						return p
					end
				end
			end
		end
	end
	return nil
end

local function isBark(p: BasePart): boolean
	return p.Name:match("_Bark%d*$") ~= nil
end

-- the trunk: foot (centre at the lowest bark vertices' height), radius from a slice 1.5-3.5 studs up
function TD.analyse(tree: Model)
	local bark
	for _, c in tree:GetChildren() do
		if c:IsA("MeshPart") and isBark(c) then
			bark = c
		end
	end
	if not bark then
		return nil
	end
	local bt = FitCheck.tris(bark)
	if not bt then
		return nil
	end
	local lo = math.huge
	for _, v in bt do
		lo = math.min(lo, v.Y)
	end
	local slice = {}
	local sx, sz = 0, 0
	for _, v in bt do
		if v.Y > lo + 1.5 and v.Y < lo + 3.5 then
			table.insert(slice, v)
			sx += v.X
			sz += v.Z
		end
	end
	if #slice < 8 then
		return nil
	end
	local cx, cz = sx / #slice, sz / #slice
	local d = {}
	for _, v in slice do
		table.insert(d, math.sqrt((v.X - cx) ^ 2 + (v.Z - cz) ^ 2))
	end
	table.sort(d)
	local R = d[math.floor(#d * 0.6)] or 1.5
	local crown = {}
	for _, c in tree:GetChildren() do
		if c:IsA("MeshPart") and not isBark(c) and c.Position.Y - c.Size.Y / 2 > lo + 4 then
			table.insert(crown, c)
		end
	end
	return { bark = bark, barkTris = bt, lo = lo, cx = cx, cz = cz, R = math.clamp(R, 0.8, 4), crown = crown }
end

local function marker(parent: Instance, name: string, cf: CFrame, size: Vector3, attrs)
	local m = Instance.new("Part")
	m.Name = name
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CanTouch = false
	m.CastShadow = false
	m.Transparency = 1
	m.Size = size
	m.CFrame = cf
	for k, v in attrs do
		m:SetAttribute(k, v)
	end
	m.Parent = parent
	return m
end

local function tint(tree: Model, seed: number)
	local rng = Random.new(seed)
	local dh, dv, ds = rng:NextNumber(-0.025, 0.025), rng:NextNumber(-0.07, 0.06), rng:NextNumber(-0.08, 0.05)
	for _, c in tree:GetChildren() do
		if c:IsA("MeshPart") and not isBark(c) and c.Material ~= Enum.Material.Neon then
			local base = c:GetAttribute("BaseColor")
			if typeof(base) ~= "Color3" then
				base = c.Color
				c:SetAttribute("BaseColor", base)
			end
			local h, s, v = base:ToHSV()
			c.Color = Color3.fromHSV((h + dh) % 1, math.clamp(s * (1 + ds), 0, 1), math.clamp(v * (1 + dv), 0, 1))
		end
	end
end

-- the ground round a trunk: 16 heights at radius R and 16 at 2.15 R, relative to the foot (the collar drapes
-- over them, see TreeRecipes.mossCollar)
local function ringGround(foot: Vector3, R: number): { number }?
	local g = {}
	for _, rr in { R, R * 2.15 } do
		for k = 0, 15 do
			local a = k / 16 * math.pi * 2
			local y = groundY(foot.X + math.cos(a) * rr, foot.Z + math.sin(a) * rr, foot.Y + 30)
			if not y then
				return nil
			end
			table.insert(g, math.floor((y - foot.Y) * 100 + 0.5) / 100)
		end
	end
	return g
end

-- the collar check, against fresh rays: with the drape, its lip (0.45 under the stored ground at 2.15 R) must be
-- under the real ground and its shoulder (at 1.3 R) above it, all the way round
local function collarOK(foot: Vector3, R: number, H: number, ground: string?): (boolean, string?)
	local g = {}
	for v in string.gmatch(ground or "", "[^,]+") do
		table.insert(g, tonumber(v))
	end
	if #g ~= 32 then
		return false, "no ground drape"
	end
	-- 32 bearings: the 16 stored ones and the 16 halfway between, where the drape is interpolated
	local floating, buried = 0, 0
	for k2 = 0, 31 do
		local k = k2 / 2
		local a = k / 16 * math.pi * 2
		local c, s = math.cos(a), math.sin(a)
		local i0, i1, w = math.floor(k) % 16, (math.floor(k) + 1) % 16, k - math.floor(k)
		local gin = g[1 + i0] * (1 - w) + g[1 + i1] * w
		local gout = g[17 + i0] * (1 - w) + g[17 + i1] * w
		local gOut = groundY(foot.X + c * R * 2.15, foot.Z + s * R * 2.15, foot.Y + 30)
		local gMid = groundY(foot.X + c * R * 1.3, foot.Z + s * R * 1.3, foot.Y + 30)
		local lip = foot.Y + gout - 0.45 * 0.5 -- the lathe's lip runs 0.1 .. 0.45 under the drape
		local shoulder = foot.Y + gin + (gout - gin) * (0.3 / 1.15) + H * 0.5
		if gOut and gOut < lip then
			floating += 1
		end
		if gMid and gMid > shoulder + H * 0.3 then
			buried += 1
		end
	end
	if floating > 0 then
		return false, "lip floats at " .. floating .. "/32"
	end
	if buried > 4 then
		return false, "buried at " .. buried .. "/32"
	end
	return true
end

-- the strand check: hangs from its crown, nothing inside its cylinder, tip clear of the ground
local function strandOK(top: Vector3, len: number, all, owner, ownCrown): (boolean, string?)
	local bottom = top.Y - len
	if not ownCrown:any(top.X, top.Z, 1.2, top.Y - 0.9, top.Y + 0.9) then
		return false, "top not on the crown"
	end
	local hit = all:any(top.X, top.Z, 1.25, bottom - 0.3, top.Y - 0.9)
	if hit then
		return false, "clashes at y " .. string.format("%.1f", hit.Y)
	end
	local g = groundY(top.X, top.Z, top.Y)
	if not g or bottom - g < 4 then
		return false, "tip too low"
	end
	return true
end

local PAL = { "moon", "moon", "jade" }

function TD.dress(tree: Model, seed: number, all, report)
	local info = TD.analyse(tree)
	if not info then
		report.skipped += 1
		return
	end
	local old = tree:FindFirstChild("Dress")
	if old then
		old:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "Dress"
	f.Parent = tree
	tint(tree, seed)
	-- collar
	local gy = groundY(info.cx, info.cz, info.lo + 20)
	local foot = Vector3.new(info.cx, gy or info.lo, info.cz)
	-- the whole visible tree leans in the breeze about its foot (ForgeDress draws it; the bark cells stay)
	tree:SetAttribute("SwayPivot", foot)
	tree:SetAttribute("SwayAmp", math.rad(0.35 + (seed % 7) * 0.03))
	local H = math.clamp(info.R * 0.45, 0.6, 1.2)
	local rg = ringGround(foot, info.R)
	local ground = rg and table.concat(rg, ",")
	local ok, why = collarOK(foot, info.R, H, ground)
	if ok then
		marker(f, "Collar", CFrame.new(foot), Vector3.new(info.R * 4.3, H + 0.5, info.R * 4.3), { Forge = "mossCollar", Seed = seed, R = info.R, H = H, Ground = ground, Near = 150 })
		report.collars += 1
	else
		table.insert(report.problems, tree.Name .. " collar: " .. why)
	end
	-- crown underside: lowest crown vertex per 2.5-stud cell
	local own = Hash.new()
	local low = {}
	for _, c in info.crown do
		local t = FitCheck.tris(c)
		if t then
			for _, v in t do
				own:add(v)
				local k = math.floor(v.X / 2.5) .. "," .. math.floor(v.Z / 2.5)
				if not low[k] or v.Y < low[k].Y then
					low[k] = v
				end
			end
		end
	end
	local crownR = 0
	for _, v in low do
		crownR = math.max(crownR, math.sqrt((v.X - info.cx) ^ 2 + (v.Z - info.cz) ^ 2))
	end
	local cands = {}
	for _, v in low do
		local r = math.sqrt((v.X - info.cx) ^ 2 + (v.Z - info.cz) ^ 2)
		if r > crownR * 0.4 and r < crownR * 0.85 then
			table.insert(cands, v)
		end
	end
	local rng = Random.new(seed * 31 + 7)
	for i = #cands, 2, -1 do
		local j = rng:NextInteger(1, i)
		cands[i], cands[j] = cands[j], cands[i]
	end
	local palette = if tree:GetAttribute("Blossom") then "blossom" else PAL[seed % #PAL + 1]
	local want = rng:NextInteger(2, 4)
	local placed = {}
	for _, v in cands do
		if #placed >= want then
			break
		end
		local far = true
		for _, p in placed do
			if (Vector3.new(p.X, 0, p.Z) - Vector3.new(v.X, 0, v.Z)).Magnitude < 7 then
				far = false
				break
			end
		end
		if far then
			local top = v + Vector3.new(0, 0.25, 0)
			local len = rng:NextNumber(3.5, 6.5)
			local good, reason = strandOK(top, len, all, tree, own)
			if good then
				table.insert(placed, top)
				marker(f, "Wisteria", CFrame.new(top), Vector3.new(0.6, 0.6, 0.6), {
					Forge = "wisteria", Seed = seed * 10 + #placed, Len = len, Palette = palette, Near = 120,
				})
				report.strands += 1
			else
				report.rejected[reason:match("^%a+ %a+") or reason] = (report.rejected[reason:match("^%a+ %a+") or reason] or 0) + 1
			end
		end
	end
	if #placed == 0 then
		table.insert(report.problems, tree.Name .. ": no wisteria fits")
	end
end

-- every bark and crown vertex of every tree, for the clash tests
local function everything(root: Instance)
	local all = Hash.new()
	for _, tree in root:GetChildren() do
		if tree:IsA("Model") then
			for _, c in tree:GetChildren() do
				if c:IsA("MeshPart") then
					local t = FitCheck.tris(c)
					if t then
						for i = 1, #t, 2 do
							all:add(t[i], tree)
						end
					end
				end
			end
		end
	end
	return all
end

function TD.all(root: Instance)
	local report = { collars = 0, strands = 0, skipped = 0, rejected = {}, problems = {} }
	local all = everything(root)
	local n = 0
	for _, tree in root:GetChildren() do
		if tree:IsA("Model") then
			n += 1
			TD.dress(tree, n, all, report)
			task.wait()
		end
	end
	report.trees = n
	return report
end

function TD.check(root: Instance)
	local all = everything(root)
	local out = { collars = 0, collarFail = {}, strands = 0, strandFail = {} }
	for _, tree in root:GetChildren() do
		local f = tree:FindFirstChild("Dress")
		if f then
			local info = TD.analyse(tree)
			local own = Hash.new()
			for _, c in info.crown do
				for _, v in FitCheck.tris(c) or {} do
					own:add(v)
				end
			end
			for _, m in f:GetChildren() do
				if m:GetAttribute("Forge") == "mossCollar" then
					out.collars += 1
					local ok, why = collarOK(m.Position, m:GetAttribute("R"), m:GetAttribute("H"), m:GetAttribute("Ground"))
					if not ok then
						table.insert(out.collarFail, tree.Name .. ": " .. why)
					end
				elseif m:GetAttribute("Forge") == "wisteria" then
					out.strands += 1
					local ok, why = strandOK(m.Position, m:GetAttribute("Len"), all, tree, own)
					if not ok then
						table.insert(out.strandFail, tree.Name .. "/" .. m.Name .. ": " .. why)
					end
				end
			end
		end
		task.wait()
	end
	return out
end

return TD
