-- TopDump: what the island looks like from straight above, as a topview.py V3 dump (task 019).
-- For when Studio's 3D view can't be captured (a playtest is running, or the window is hidden).
--
-- Each cell is a ray from above: terrain shows its real material slot colour (read from the voxel, so custom
-- shades like Blossom and Moss appear as built), parts show their own colour, water is Water. Tree art is
-- CanQuery off (so rays miss it); TopDump switches it on for the dump and puts every part back afterwards.
--
--   local Top = require(folder.TopDump)
--   local dump = Top.run({ center = v3, radius = 400, step = 5, root = workspace.MoonveilNew, shades = IslandGen.SHADES })
--   -- return dump from execute_luau; the tool result file goes to: python topview.py <file> out.png 5

local Top = {}

local A = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"

local function quant(c: Color3): string
	return string.format("#%d,%d,%d", math.floor(c.R * 15 + 0.5) * 17, math.floor(c.G * 15 + 0.5) * 17, math.floor(c.B * 15 + 0.5) * 17)
end

function Top.run(o): string
	local c, R, step = o.center, o.radius, o.step or 5
	local n = math.floor(R * 2 / step)
	local root = o.root
	local T = workspace.Terrain
	local slotColor = {}
	for _, v in o.shades or {} do
		slotColor[v[1]] = v[3]
	end
	-- invisible helpers and collision cells are not what you see
	local skip, flipped = {}, {}
	if root then
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Transparency >= 0.99 or (d.Parent and d.Parent.Name == "Shell") then
					table.insert(skip, d)
				elseif not d.CanQuery then
					d.CanQuery = true
					table.insert(flipped, d)
				end
			end
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = skip
	params.IgnoreWater = false
	local names, idx = { "#0,0,0" }, {} -- index 0 is never used by a cell
	local function ni(nm: string): number
		if not idx[nm] then
			table.insert(names, nm)
			idx[nm] = #names - 1
		end
		return idx[nm]
	end
	local rows = {}
	local ok, err = pcall(function()
		for k = 0, n - 1 do
			local row = {}
			for i = 0, n - 1 do
				local x, z = c.X - R + (i + 0.5) * step, c.Z - R + (k + 0.5) * step
				local hit = workspace:Raycast(Vector3.new(x, c.Y + 200, z), Vector3.new(0, -500, 0), params)
				if not hit then
					row[#row + 1] = "..."
				else
					local nm
					if hit.Instance == T then
						if hit.Material == Enum.Material.Water then
							nm = "Water"
						else
							-- the voxel just under the hit that is most solid decides the shade you see
							local reg = Region3.new(hit.Position - Vector3.new(0.1, 3, 0.1), hit.Position + Vector3.new(0.1, 0.5, 0.1)):ExpandToGrid(4)
							local ch = T:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy" })
							local best, bi = -1, 0
							for j = 1, ch.Size.Y do
								if ch.SolidOccupancy[1][j][1] > best then
									best, bi = ch.SolidOccupancy[1][j][1], ch.SolidMaterialIndex[1][j][1]
								end
							end
							nm = quant(slotColor[bi] or T:GetMaterialColor(hit.Material))
						end
					else
						nm = quant(hit.Instance.Color)
					end
					local id = ni(nm)
					local hq = math.clamp(math.floor((hit.Position.Y - c.Y + 12) / 0.75 + 0.5), 0, 63) + 1
					row[#row + 1] = A:sub(hq, hq) .. A:sub(id // 64 + 1, id // 64 + 1) .. A:sub(id % 64 + 1, id % 64 + 1)
				end
			end
			rows[#rows + 1] = table.concat(row)
			if k % 8 == 0 then
				task.wait()
			end
		end
	end)
	for _, d in flipped do
		d.CanQuery = false
	end
	assert(ok, err)
	return "V3 " .. table.concat(names, " ") .. "\n" .. table.concat(rows, "\n")
end

return Top
