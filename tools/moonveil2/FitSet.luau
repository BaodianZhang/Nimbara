--!nonstrict
-- FitSet: FitCheck for the Moonwell Sanctum's Blender set pieces (DUNGEON.md "Redesign v2"). Studio dev tool,
-- installed as ServerStorage.NimbaraDev.FitSet. Edit mode, read-only except a test folder it makes and clears.
--
--   local FS = require(ServerStorage.NimbaraDev.FitSet)
--   print(FS.check("SetRotunda"))            -- summary text; FS.last holds the FitCheck records
--   print(FS.check("SetRotunda", { band = 9, mark = true }))  -- red markers at the worst samples
--   opts.where(p) -> bool keeps only triangles whose middle is in the walkable area (FS.WHERE has each set's)
--
-- It rebuilds the set's stone triangles from the exported data (the same bytes the client draws), keeps only the
-- band a player can touch (below `band` studs above the floor), builds the set's collision boxes, and runs
-- FitCheck's hitbox fit with the collision as the FitShell. Art under the floor's top is buried (never touched).
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FS = {}
FS.last = nil
-- each set's walkable area (room frame): the surfaces a player can reach; walls' backs and buried faces are not
FS.WHERE = {
	SetRotunda = function(p: Vector3): boolean
		return Vector2.new(p.X, p.Z - 24).Magnitude < 22.45 or (p.Z > 40 and p.Z < 45.65 and math.abs(p.X) < 7.5)
	end,
}

local DIG = {}
for i = 1, 64 do
	DIG[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", i)] = i - 1
end
local function d3(s, i)
	local a, b, c = string.byte(s, i, i + 2)
	return DIG[a] * 4096 + DIG[b] * 64 + DIG[c]
end

local function triangles(data, band: number, where: ((Vector3) -> boolean)?)
	local v, t = data.v, data.t
	local pts = {}
	for i = 1, #v, 11 do
		pts[#pts + 1] = Vector3.new((d3(v, i) - 131072) / 100, (d3(v, i + 3) - 131072) / 100, (d3(v, i + 6) - 131072) / 100)
	end
	local out = {}
	for i = 1, #t, 9 do
		local a, b, c = pts[d3(t, i)], pts[d3(t, i + 3)], pts[d3(t, i + 6)]
		if math.max(a.Y, b.Y, c.Y) < band and math.min(a.Y, b.Y, c.Y) > -0.05 and (not where or where((a + b + c) / 3)) then -- touchable, not under the floor, inside the walkable area
			table.insert(out, a)
			table.insert(out, b)
			table.insert(out, c)
		end
	end
	return out
end

function FS.check(manifestName: string, opts: any?): string
	opts = opts or {}
	local band = opts.band or 9
	local FC = require(ServerStorage.NimbaraDev.FitCheck:Clone())
	local BM = require(ReplicatedStorage.Nimbara.BlenderMesh)
	local M = ReplicatedStorage.Nimbara.Meshes
	local man = require(M:FindFirstChild(manifestName):Clone())
	local old = workspace:FindFirstChild("FitSet_" .. manifestName)
	if old then
		old:Destroy()
	end
	local test = Instance.new("Folder")
	test.Name = "FitSet_" .. manifestName
	test.Parent = workspace
	local cf = CFrame.new(0, 900, 0) -- far above everything
	local col = BM.collision({ name = manifestName, boxes = man.boxes }, cf, test)
	local parts = {}
	for _, name in man.stone do
		local tris = triangles(require(M:FindFirstChild(name):Clone()), band, opts.where or FS.WHERE[manifestName])
		if #tris > 0 then
			local lo, hi = Vector3.one * 1e9, -Vector3.one * 1e9
			for _, q in tris do
				lo, hi = lo:Min(q), hi:Max(q)
			end
			local mid = (lo + hi) / 2
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.Transparency = 1
			p.Size = (hi - lo):Max(Vector3.one * 0.2)
			p.CFrame = cf * CFrame.new(mid)
			p.Parent = test
			local rel = table.create(#tris)
			for i, q in tris do
				rel[i] = q - mid
			end
			FC.meshTris[p] = rel
			local ov = Instance.new("ObjectValue")
			ov.Name = "FitShell"
			ov.Value = col
			ov.Parent = p
			table.insert(parts, p)
		end
	end
	-- a short probe: set pieces have narrow gaps (a pillar 1.8 studs off a wall) that a long probe would cross
	local rs = FC.run(parts, { skipOverlaps = true, skipFloat = true, world = { test }, probe = opts.probe or 1.5 })
	FS.last = rs
	if opts.mark then
		local mk = Instance.new("Folder")
		mk.Name = "Marks"
		mk.Parent = test
		FC.mark(rs, mk)
	elseif not opts.keep then
		test:Destroy()
	end
	return FC.summary(rs)
end

return FS
