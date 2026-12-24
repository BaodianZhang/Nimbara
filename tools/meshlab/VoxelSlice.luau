-- VoxelSlice: pack a box of terrain voxels into a short string for the tools in tools/meshlab:
--   voxelslice.py  plan slices and vertical sections (caves, tunnels, overhangs, thin roofs)
--   caveview.py    a 3D cutaway of the same voxels (marching cubes), with marks, from any angle
--
--   local VS = require(ServerStorage.NimbaraDev.VoxelSlice)
--   return VS.pack(Vector3.new(x0,y0,z0), Vector3.new(x1,y1,z1), {marks = {Vector3...}, labels = {"altar"...}})
--
-- Format "VS2|x0,y0,z0|4|nx,ny,nz|palette|data|marks"
--   palette: "i=r,g,b;..." for every material index used (custom slots keep their own colour, so an
--            island painted with SetMaterialSlot shows its real shades; liquid is index 255)
--   data:    two chars per voxel, x fastest then z then y: char(48 + palette position), char(48 + occ*40)
--            where occ is the solid occupancy (0..1); a voxel with liquid and no solid uses the water entry
--   marks:   "x,y,z,label;..." points drawn as dots
-- Reads go through ReadVoxelChannels (SolidMaterialIndex), never ReadVoxels, which folds custom slots
-- back into stock materials.

local VS = {}

-- colours for custom slots come from IslandGen.SHADES (the island's own palette); stock material
-- indices (no slot) are drawn grey, which also makes unpainted voxels easy to spot
local SHADE_COL: { [number]: Color3 } = {}
do
	local ok, IG = pcall(function()
		return require(game:GetService("ServerStorage").NimbaraDev.IslandGen)
	end)
	if ok and IG and IG.SHADES then
		for _, s in IG.SHADES do
			SHADE_COL[s[1]] = s[3]
		end
	end
end

local function slotColour(idx: number): Color3
	return SHADE_COL[idx] or Color3.fromRGB(150, 150, 150)
end

function VS.pack(lo: Vector3, hi: Vector3, opts: any?)
	local reg = Region3.new(lo, hi):ExpandToGrid(4)
	local ch = workspace.Terrain:ReadVoxelChannels(reg, 4, { "SolidMaterialIndex", "SolidOccupancy", "LiquidOccupancy" })
	local size = ch.Size
	local pos: { [number]: number } = {}
	local pal = {}
	local function slot(idx: number): number
		local p = pos[idx]
		if not p then
			p = #pal
			pos[idx] = p
			local c = if idx == 255 then Color3.fromRGB(70, 130, 200) else slotColour(idx)
			pal[#pal + 1] = string.format("%d=%d,%d,%d", idx, c.R * 255, c.G * 255, c.B * 255)
		end
		return p
	end
	local out = table.create(size.X * size.Y * size.Z * 2)
	for y = 1, size.Y do
		for z = 1, size.Z do
			for x = 1, size.X do
				local o = ch.SolidOccupancy[x][y][z]
				local l = ch.LiquidOccupancy[x][y][z]
				local idx = ch.SolidMaterialIndex[x][y][z]
				if o < 0.02 and l > 0.1 then
					idx = 255
					o = 0
				end
				out[#out + 1] = string.char(48 + math.min(slot(idx), 70))
				out[#out + 1] = string.char(48 + math.floor(math.clamp(o, 0, 1) * 40 + 0.5))
			end
		end
	end
	local c = reg.CFrame.Position - reg.Size / 2
	local marks = {}
	local labels = (opts and opts.labels) or {}
	for i, p in (opts and opts.marks) or {} do
		marks[#marks + 1] = string.format("%.1f,%.1f,%.1f,%s", p.X, p.Y, p.Z, labels[i] or "")
	end
	return string.format("VS2|%d,%d,%d|4|%d,%d,%d|%s|%s|%s", c.X, c.Y, c.Z, size.X, size.Y, size.Z,
		table.concat(pal, ";"), table.concat(out), table.concat(marks, ";"))
end

return VS
