-- LanternIslet (Studio dev tool): composes the tutorial islet's dressing (server Onboarding.luau) from
-- finished Moonveil pieces: copies of trees, the torii, stone lanterns, bushes, rocks, flowers, ferns
-- and flower carpets, posed on the islet's flat top (y 200) at the same height above the ground they
-- had on Moonveil. The result is ServerStorage.LanternIsletDecor, which the server clones onto the islet.
--   require(ServerStorage.NimbaraDev.LanternIslet).build()
-- Nothing solid is placed on the path, within reach of the practice dummy, or on top of anything else.
local ServerStorage = game:GetService("ServerStorage")

local M = {}

local C = Vector3.new(0, 200, -760)
local CIRCLE = Vector3.new(0, 0, 13)
local DUMMY = Vector3.new(0, 0, -6)
local ARRIVE = Vector3.new(0, 0, 27)
local GATE = Vector3.new(0, 0, -27)

local function groundY(p: Vector3): number?
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(p + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), rp)
	return hit and hit.Position.Y
end

-- every Moonveil piece of a kind, by model name and its Blender mesh
local function pool(name: string, meshPrefix: string?): { Model }
	local out = {}
	for _, m in workspace.MoonveilNew:GetDescendants() do
		if m:IsA("Model") and m.Name == name and m.PrimaryPart then
			local mesh = tostring(m.PrimaryPart:GetAttribute("Mesh") or "")
			if not meshPrefix or mesh:sub(1, #meshPrefix) == meshPrefix then
				table.insert(out, m)
			end
		end
	end
	return out
end

local function place(src: Model, at: Vector3, yaw: number, parent: Instance, absolute: boolean?)
	local mk = src.PrimaryPart :: BasePart
	local g = groundY(mk.Position) or (mk.Position.Y - 0.2)
	local off = math.clamp(mk.Position.Y - g, -3, 3)
	local turn = yaw
	if absolute then
		local rv = mk.CFrame.RightVector
		turn = yaw - math.atan2(-rv.Z, rv.X) -- so its own X axis ends up along world X
	end
	local target = Vector3.new(C.X + at.X, C.Y + off, C.Z + at.Z)
	local T = CFrame.new(target) * CFrame.Angles(0, turn, 0) * CFrame.new(-mk.Position)
	local m = src:Clone()
	m:PivotTo(T * src:GetPivot())
	m.Parent = parent
	return m
end

function M.build()
	local old = ServerStorage:FindFirstChild("LanternIsletDecor")
	if old then
		old.Parent = nil -- replaced below; kept out of the place rather than destroyed until the new one exists
	end
	local decor = Instance.new("Model")
	decor.Name = "LanternIsletDecor"
	local rng = Random.new(20261227)
	local solids = {} -- { pos (xz), radius }
	local function free(p: Vector3, r: number, solid: boolean): boolean
		local flat = Vector3.new(p.X, 0, p.Z)
		if flat.Magnitude > (solid and 33 or 35.5) then
			return false
		end
		-- the path, and room around the tutorial's spots
		if math.abs(p.X) < (solid and 4.5 or 3) and p.Z > -30 and p.Z < 31 then
			return false
		end
		for _, spot in { { CIRCLE, if solid then 5 else 4 }, { ARRIVE, if solid then 5 else 2.5 }, { GATE, 4 } } do
			if (flat - spot[1]).Magnitude < spot[2] + r then
				return false
			end
		end
		if (flat - DUMMY).Magnitude < (solid and 9 or 4) + r then
			return false
		end
		for _, s in solids do
			if (flat - s[1]).Magnitude < s[2] + r + (solid and 0.6 or 0.1) then
				return false
			end
		end
		return true
	end
	local function claim(p: Vector3, r: number)
		table.insert(solids, { Vector3.new(p.X, 0, p.Z), r })
	end
	local function pick(list)
		return list[rng:NextInteger(1, #list)]
	end
	local counts = {}
	local function put(src, at, yaw, absolute)
		if not src then
			return
		end
		place(src, at, yaw, decor, absolute)
		counts[src.Name] = (counts[src.Name] or 0) + 1
	end

	-- the torii at the north end, its crossbar across the path; offerings at its feet
	local torii = pool("Torii")
	put(torii[1], GATE, 0, true)
	claim(GATE + Vector3.new(-6.5, 0, 0), 1.6)
	claim(GATE + Vector3.new(6.5, 0, 0), 1.6)
	local offerings = pool("Offering")
	put(offerings[1], GATE + Vector3.new(-3.6, 0, 2.2), 0.3)
	put(offerings[2] or offerings[1], GATE + Vector3.new(3.6, 0, 2.2), -0.4)

	-- stone lanterns in pairs along the path, and a pair flanking the gate
	local lanterns = pool("StoneLantern")
	for _, z in { 21, 7, -15 } do
		for side = -1, 1, 2 do
			local p = Vector3.new(side * 5.8, 0, z)
			put(pick(lanterns), p, rng:NextNumber(0, math.pi * 2))
			claim(p, 1.3)
		end
	end
	for side = -1, 1, 2 do
		local p = Vector3.new(side * 10.5, 0, -24)
		put(pick(lanterns), p, rng:NextNumber(0, math.pi * 2))
		claim(p, 1.3)
	end

	-- trees around the rim, leaving the arrival and the gate open
	local trees = {}
	for _, kind in { "TreeSakura1", "TreeSakura2", "TreeSakura3", "TreeSakura3", "TreeMaple1", "TreeMaple2", "TreeWisteria1", "TreeWisteria2", "TreeMoonoak2" } do
		local list = pool(kind .. "_Fill")
		if #list > 0 then
			table.insert(trees, list)
		end
	end
	local treeSpots = {
		Vector3.new(-24, 0, 18), Vector3.new(25, 0, 16), Vector3.new(-30, 0, 1), Vector3.new(30, 0, -2),
		Vector3.new(-25, 0, -17), Vector3.new(25, 0, -18), Vector3.new(-14, 0, 28), Vector3.new(15, 0, 28),
		Vector3.new(-15, 0, -30), Vector3.new(15, 0, -30), Vector3.new(-17, 0, 6), Vector3.new(18, 0, 4),
	}
	for k, p in treeSpots do
		if free(p, 4, true) then
			put(pick(trees[(k - 1) % #trees + 1]), p, rng:NextNumber(0, math.pi * 2))
			claim(p, 4)
		end
	end

	-- rocks near the rim, bushes in between
	local rocks = pool("Rock")
	local n = 0
	for _ = 1, 400 do
		if n >= 8 then
			break
		end
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(26, 32.5)
		local p = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if free(p, 2.4, true) then
			put(pick(rocks), p, rng:NextNumber(0, math.pi * 2))
			claim(p, 2.4)
			n += 1
		end
	end
	local bushes = {}
	for _, kind in { "BushAzalea", "BushCamellia", "BushMoonbell" } do
		table.insert(bushes, pool("Bush", kind))
	end
	n = 0
	for _ = 1, 800 do
		if n >= 22 then
			break
		end
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(8, 31)
		local p = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if free(p, 1.5, true) then
			put(pick(bushes[rng:NextInteger(1, #bushes)]), p, rng:NextNumber(0, math.pi * 2))
			claim(p, 1.5)
			n += 1
		end
	end

	-- ground cover: walk-through, so it may crowd close, just not onto the solids or the path
	local cover = {
		{ pool("Carpet"), 60, 0.9 },
		{ pool("Flowers"), 130, 0.45 },
		{ pool("Fern"), 80, 0.55 },
		{ pool("Tuft"), 40, 0.4 },
		{ pool("Lily"), 22, 0.4 },
		{ pool("Mushroom"), 14, 0.4 },
		{ pool("Moss"), 16, 0.8 },
	}
	for _, c in cover do
		local list, want, r = c[1], c[2], c[3]
		if #list > 0 then
			local got = 0
			for _ = 1, want * 30 do
				if got >= want then
					break
				end
				local a, rad = rng:NextNumber(0, math.pi * 2), math.sqrt(rng:NextNumber()) * 35
				local p = Vector3.new(math.cos(a) * rad, 0, math.sin(a) * rad)
				if free(p, r, false) then
					put(pick(list), p, rng:NextNumber(0, math.pi * 2))
					got += 1
				end
			end
		end
	end

	decor.Parent = ServerStorage
	local out = {}
	for k, v in counts do
		table.insert(out, k .. " " .. v)
	end
	table.sort(out)
	return table.concat(out, ", ")
end

return M
