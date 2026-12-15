-- Fill-Grotto-Hole: run once in Studio (Edit mode). Safe to re-run (it only fills air).
-- The crystal grotto by the Shardbat's roost has a patch of floor with no collision under it: the visible
-- cave floor and crystal cluster are non-solid meshes, and the island mesh has a gap there that goes
-- straight down to the cliff base. Players could fall through and the bat's ground lookup put it on the
-- hilltop above. Each 4x4 cell with nothing solid below gets Terrain rock up to the height of the solid
-- floor around it, so it is both walkable and closed when looked at from above.
local mv = workspace:FindFirstChild("MoonveilSanctuary")
assert(mv and not game:GetService("RunService"):IsRunning(), "Edit mode, island installed")
local HOME = Vector3.new(1318.5, 0, -1301.6) -- Shardbat roost
local REACH, STEP = 48, 4

local solid = {}
for _, c in mv:GetChildren() do
	if c.Name ~= "Safety" then
		table.insert(solid, c)
	end
end
local safety = mv:FindFirstChild("Safety")
if safety then
	for _, w in safety:GetChildren() do
		if w.Name ~= "Rim" then
			table.insert(solid, w)
		end
	end
end
table.insert(solid, workspace.Terrain)
local sf = RaycastParams.new()
sf.FilterType = Enum.RaycastFilterType.Include
sf.FilterDescendantsInstances = solid
sf.RespectCanCollide = true
sf.IgnoreWater = true

local function floorAt(x, z)
	local s = workspace:Raycast(Vector3.new(x, 214, z), Vector3.new(0, -60, 0), sf)
	return s and s.Normal.Y > 0.6 and s.Position.Y < 205 and s.Position.Y or nil, s ~= nil
end

local filled, skipped = 0, {}
for dz = -REACH, REACH, STEP do
	for dx = -REACH, REACH, STEP do
		local x, z = HOME.X + dx, HOME.Z + dz
		local _, any = floorAt(x, z)
		if not any then
			-- nothing solid within 60 studs below cave height: take the floor height around it
			local ys = {}
			for r = 4, 16, 4 do
				for a = 0, 7 do
					local y = floorAt(x + math.cos(a * math.pi / 4) * r, z + math.sin(a * math.pi / 4) * r)
					if y then
						table.insert(ys, y)
					end
				end
				if #ys > 0 then
					break
				end
			end
			table.sort(ys)
			local top = ys[math.ceil(#ys / 2)]
			if top and top >= 192 then
				-- rock from 10 below up to just under the floor line, a little wider than the cell so
				-- neighbouring cells blend into one surface
				local h = 10
				workspace.Terrain:FillBlock(
					CFrame.new(x, top - 0.3 - h / 2, z),
					Vector3.new(STEP + 2, h, STEP + 2),
					Enum.Material.Slate
				)
				filled += 1
			else
				table.insert(skipped, string.format("(%d,%d)%s", x, z, top and string.format(" floor %.1f", top) or ""))
			end
		end
	end
end
print(("Fill-Grotto-Hole: %d cells filled; skipped %d: %s"):format(filled, #skipped, table.concat(skipped, " ")))
return filled, skipped
