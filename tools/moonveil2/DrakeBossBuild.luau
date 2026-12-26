-- DrakeBossBuild (Edit-time): builds the awake Midnight Drake's rig, ServerStorage.MoonveilBoss.MoonDrake, from the
-- joints tools/blender/mob_drakeboss.py writes (NimbaraDev.DrakeBossRig). The rig is the same shape as the Moonveil
-- cast: an anchored invisible Root (the PrimaryPart) and invisible Bone<Name> parts held by Motor6Ds named <Name>
-- (Neck, Head, Jaw, WingL, WingR, Tail, Tail2, LegFL, LegFR, LegBL, LegBR); a chain bone's motor runs from its
-- parent bone. MobDress (client) welds the Blender pieces DrakeB<Bone> to the bones; MobFx poses the motors.
--
--   require(ServerStorage.NimbaraDev.DrakeBossBuild:Clone()).build(2.4)
-- An older rig is moved to ServerStorage.MoonveilRetired (never deleted).

local ServerStorage = game:GetService("ServerStorage")

local B = {}

function B.build(scale: number?)
	scale = scale or 2.4
	local RIG = require(ServerStorage.NimbaraDev.DrakeBossRig:Clone())
	local folder = ServerStorage:FindFirstChild("MoonveilBoss")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "MoonveilBoss"
		folder.Parent = ServerStorage
	end
	local old = folder:FindFirstChild("MoonDrake")
	if old then
		local r = ServerStorage:FindFirstChild("MoonveilRetired")
		old.Name = "MoonDrake_" .. os.time()
		old.Parent = r or folder.Parent
	end
	local m = Instance.new("Model")
	m.Name = "MoonDrake"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(3, 2.6, 4)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanQuery, root.CanTouch = false, false, false
	root.CFrame = CFrame.new(0, RIG.root, 0)
	root.Parent = m
	m.PrimaryPart = root
	local parts = { Root = root }
	for _, b in RIG.bones do
		local name, parent, x, y, z = b[1], b[2], b[3], b[4], b[5]
		local p0 = parts[parent]
		local bone = Instance.new("Part")
		bone.Name = "Bone" .. name
		bone.Size = Vector3.new(0.2, 0.2, 0.2)
		bone.Transparency = 1
		bone.Anchored = false
		bone.Massless = true
		bone.CanCollide, bone.CanQuery, bone.CanTouch = false, false, false
		bone.CFrame = p0.CFrame * CFrame.new(x, y, z)
		bone.Parent = m
		local mo = Instance.new("Motor6D")
		mo.Name = name
		mo.Part0 = p0
		mo.Part1 = bone
		mo.C0 = CFrame.new(x, y, z)
		mo.C1 = CFrame.identity
		mo.Parent = root -- every motor on the Root, where MobFx looks for them
		parts[name] = bone
	end
	m:ScaleTo(scale)
	m:SetAttribute("Height", RIG.root * scale)
	m:SetAttribute("Region", "Surface")
	m:SetAttribute("Revision", "awake drake " .. os.date("!%Y-%m-%d"))
	m.Parent = folder
	return string.format("MoonDrake rig: %d bones, scale %.2f, root height %.2f", #RIG.bones, scale, RIG.root * scale)
end

return B
