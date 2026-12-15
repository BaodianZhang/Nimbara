-- Trim-Beds: removes the parts of Moonveil's invisible Bed / StreamBed floors that a player would stand on
-- in mid-air. Studio, Edit mode. Run before Seal-Edges.luau (the trimmed edges then get walls).
--
-- The beds (Fix-Moonveil-Ground.luau, the first hole fix) were boxes laid at the lowest ground under each
-- hole. Where a box reached past the hole's art they left floor with nothing visible on it: open sky above,
-- no art within 4 studs, no water over it. A player walking off a cliff landed on that (Codex's InspectorV3
-- drop #233: 18 studs down, standing on air over the sea). The Highland skins (SkinMesh.luau) now hold every
-- art face, so those bare cells only ever did harm.
--
-- Each bed is surveyed in 2-stud cells on its top face. A cell stays if water is over it (lake and stream
-- beds), or art is within 4 studs above or below it, or anything on the island roofs it. If no cell is bare
-- the part is untouched; otherwise it is rebuilt from its kept cells, merged along its X rows, with the same
-- rotation, depth and properties. The original is kept in ServerStorage.NimbaraDev.TrimmedBeds.
local island = workspace.MoonveilSanctuary
local safety = island.Safety
local dev = game.ServerStorage.NimbaraDev

local art = {}
for _, c in island:GetChildren() do
	if c.Name ~= "Safety" then
		table.insert(art, c)
	end
end
local near = RaycastParams.new()
near.FilterType = Enum.RaycastFilterType.Include
near.FilterDescendantsInstances = art
near.RespectCanCollide = false
near.IgnoreWater = true
local roof = RaycastParams.new()
roof.FilterType = Enum.RaycastFilterType.Include
roof.FilterDescendantsInstances = { island }
roof.RespectCanCollide = false

local function wet(p: Vector3): boolean
	local m = workspace.Terrain:ReadVoxels(Region3.new(p - Vector3.new(2, 0, 2), p + Vector3.new(2, 6, 2)):ExpandToGrid(4), 4)
	for i = 1, m.Size.X do
		for j = 1, m.Size.Y do
			for k = 1, m.Size.Z do
				if m[i][j][k] == Enum.Material.Water then
					return true
				end
			end
		end
	end
	return false
end

local function bare(p: Vector3): boolean
	return not workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), near)
		and not workspace:Raycast(p + Vector3.new(0, 0.2, 0), Vector3.new(0, 400, 0), roof)
		and not wet(p)
end

local store = dev:FindFirstChild("TrimmedBeds") or Instance.new("Folder")
store.Name = "TrimmedBeds"
store.Parent = dev
local trimmed, removedCells, newParts = 0, 0, 0
for _, b in safety:GetChildren() do
	if (b.Name == "Bed" or b.Name == "StreamBed") and b:IsA("BasePart") then
		local nx, nz = math.max(1, math.round(b.Size.X / 2)), math.max(1, math.round(b.Size.Z / 2))
		local cx, cz = b.Size.X / nx, b.Size.Z / nz
		local top = b.CFrame * CFrame.new(0, b.Size.Y / 2, 0)
		local keep, any = {}, false
		for i = 1, nx do
			keep[i] = {}
			for j = 1, nz do
				local lx, lz = -b.Size.X / 2 + (i - 0.5) * cx, -b.Size.Z / 2 + (j - 0.5) * cz
				local k = not bare((top * CFrame.new(lx, 0, lz)).Position)
				keep[i][j] = k
				if not k then
					any = true
					removedCells += 1
				end
			end
		end
		if any then
			trimmed += 1
			for j = 1, nz do
				local i = 1
				while i <= nx do
					if keep[i][j] then
						local i2 = i
						while i2 < nx and keep[i2 + 1][j] do
							i2 += 1
						end
						local p = b:Clone()
						p.Size = Vector3.new((i2 - i + 1) * cx, b.Size.Y, cz)
						local lx = -b.Size.X / 2 + ((i - 1) + (i2 - i + 1) / 2) * cx
						local lz = -b.Size.Z / 2 + (j - 0.5) * cz
						p.CFrame = b.CFrame * CFrame.new(lx, 0, lz)
						p:SetAttribute("TrimmedFrom", b:GetFullName())
						p.Parent = safety
						newParts += 1
						i = i2 + 1
					else
						i += 1
					end
				end
			end
			b.Parent = store
		end
	end
	if trimmed % 10 == 0 then
		task.wait()
	end
end
return string.format("%d beds trimmed, %d bare 2-stud cells removed, rebuilt as %d parts", trimmed, removedCells, newParts)
