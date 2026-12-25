-- MoonveilUnderwater: when the camera dips under the Moonveil lagoon, the view turns a soft moonlit teal and the
-- far water hazes over. Local to this player, and only on Moonveil, so the sky lighting everywhere else is untouched.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local ORIGIN = Vector3.new(1480, 185, 1000) -- the Moonveil island (MoonveilSpec.origin)

local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "MoonveilUnderwater"
tint.TintColor = Color3.new(1, 1, 1)
tint.Enabled = false
tint.Parent = Lighting
local blur = Instance.new("BlurEffect")
blur.Name = "MoonveilUnderwaterBlur"
blur.Size = 0
blur.Enabled = false
blur.Parent = Lighting

local DEEP_TINT = Color3.fromRGB(150, 214, 226)
local amount, target, nextCheck = 0, 0, 0

local function underwater(p: Vector3): boolean
	local rel = p - ORIGIN
	if rel.Y > 2 or rel.Y < -40 or Vector3.new(rel.X, 0, rel.Z).Magnitude > 700 then
		return false
	end
	local cell = Vector3.new(math.floor(p.X / 4) * 4, math.floor(p.Y / 4) * 4, math.floor(p.Z / 4) * 4)
	local region = Region3.new(cell, cell + Vector3.new(4, 4, 4))
	local mats, occ = workspace.Terrain:ReadVoxels(region, 4)
	if mats[1][1][1] ~= Enum.Material.Water then
		return false
	end
	-- a partly filled top voxel: only under the water's actual surface
	return (p.Y - cell.Y) / 4 <= occ[1][1][1]
end

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local now = os.clock()
	if now >= nextCheck then
		nextCheck = now + 0.1
		target = if underwater(cam.CFrame.Position) then 1 else 0
	end
	amount += (target - amount) * math.min(1, dt * 7)
	if amount < 0.01 and target == 0 then
		amount = 0
	end
	local on = amount > 0
	tint.Enabled = on
	blur.Enabled = on
	if on then
		tint.TintColor = Color3.new(1, 1, 1):Lerp(DEEP_TINT, amount)
		tint.Saturation = -0.12 * amount
		tint.Contrast = 0.06 * amount
		tint.Brightness = -0.04 * amount
		blur.Size = 4 * amount
	end
end)
