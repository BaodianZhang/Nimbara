-- Stage Codex's Moonveil-Living art (adapted from the package's Stage.luau).
-- Run in Edit mode with ServerStorage.LivingKit (Layout, Motion) and Workspace.LivingImport (488 MeshParts, already
-- rotated and aligned on the EQ_Survey datums). Differences from the package version:
--  * Motion is trimmed to the three residents (BlushFox, Gardenback, MidnightDrake). The LV_ meshes of the five
--    monsters we already rigged ourselves (Petalwolf, Rootwarden, CamelliaMantis, Tidepin, Shardbat) are archived to
--    ServerStorage.NimbaraDev.MoonveilArchive_Living instead of staged, so there is never a second skin on them.
--  * The client is not created here: it lives in the repo as src/client/MoonveilLiving.client.luau.
local pack = game.ServerStorage:FindFirstChild("LivingKit")
local raw = workspace:FindFirstChild("LivingImport")
local rs = game.ReplicatedStorage
assert(not game:GetService("RunService"):IsRunning() and pack and raw and raw:IsA("Model"), "Check Edit mode, LivingKit and LivingImport")
assert(not rs:FindFirstChild("MoonveilArt"), "Already staged")
local Http = game:GetService("HttpService")
local data = Http:JSONDecode(pack.Layout.Value)
local rig = Http:JSONDecode(pack.Motion.Value)
local art = Instance.new("Folder")
art.Name = "MoonveilArt"
for _, id in { "Layout", "Motion" } do
	local mod = Instance.new("ModuleScript")
	mod.Name = id
	mod.Source = 'return game:GetService("HttpService"):JSONDecode([==[' .. pack[id].Value .. ']==])'
	mod.Parent = art
end
local dev = game.ServerStorage:FindFirstChild("NimbaraDev") or Instance.new("Folder", game.ServerStorage)
dev.Name = "NimbaraDev"
local archive = Instance.new("Model")
archive.Name = "MoonveilArchive_Living"
local copy = raw:Clone()
local function marker(k) return assert(copy:FindFirstChild("EQ_Survey_" .. k .. "0", true), "Missing datum " .. k).Position end
local zero = marker("Zero")
local east, south = marker("East") - zero, marker("South") - zero
assert(east.Unit.X > .9999 and south.Unit.Z > .9999 and math.abs(east.Magnitude / south.Magnitude - 1) < .001, "Keep original axes and uniform scale")
copy:ScaleTo(copy:GetScale() * 170 / east.Magnitude)
zero = marker("Zero")
local function model(parent, name, cf)
	if parent:FindFirstChild(name) then return parent[name] end
	local m = Instance.new("Model")
	m.Name = name
	m.WorldPivot = cf
	m.Parent = parent
	return m
end
local count, staged, archived, found = 0, 0, 0, {}
for _, p in copy:GetDescendants() do
	if not p:IsA("MeshPart") then continue end
	count += 1
	assert(not found[p.Name], "Merged or repeated mesh " .. p.Name)
	found[p.Name] = true
	local id, group = p.Name:match("^LV_([^_]+)_([^_]+)_")
	local key = id or p.Name:match("^EQ_([^_]+)_")
	assert(key, "Unexpected mesh " .. p.Name)
	if key == "Survey" then continue end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	if p.Name:find("_Ice") or p.Name:find("_Lumen") then p.Material = Enum.Material.Neon end
	if id and not rig[id] then
		p.Parent = model(archive, id, CFrame.identity)
		archived += 1
		continue
	end
	local parent = model(art, key, CFrame.identity)
	local offset = Vector3.zero
	if id then
		parent = model(parent, group, CFrame.new(Vector3.new(table.unpack(rig[id].pivot[group]))))
		offset = Vector3.new(data.off[id], 320, 0)
	end
	p.CFrame = p.CFrame - zero - offset
	p.Parent = parent
	staged += 1
end
assert(count == data.parts, "Expected " .. data.parts .. " meshes, got " .. count)
for id, spec in rig do
	for group in spec.pivot do assert(art[id]:FindFirstChild(group), "Missing " .. id .. " " .. group) end
end
copy:Destroy()
raw.Parent = pack
archive.Parent = dev
art.Parent = rs
return ("staged %d, archived %d of %d"):format(staged, archived, count)
