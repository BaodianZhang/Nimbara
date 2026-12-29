--!nonstrict
-- SmoothColliders (dev tool, Edit mode, 2026-12-28): makes Moonveil smooth to walk around.
--   * Trees: the bark data gave each tree 8 stacked boxes, including a wide square root box (about 7x7 studs) and a
--     flat step box at ground level. Players caught on those invisible corners well before the trunk. Each tree's
--     *_BarkCollision folder gets one round "TrunkCollider" hugging the trunk; the old boxes are switched off
--     (CanCollide false), not deleted.
--   * Bushes, tea hedges and the small offering stones become walk-through (the user's ask).
-- Rocks, bamboo, bridges, lanterns, gates and buildings stay solid. Safe to run again: it skips trees already done.
--
--   require(game.ServerStorage.NimbaraDev.SmoothColliders).run()
local M = {}

local function trunkFor(folder: Folder): boolean
	if folder:FindFirstChild("TrunkCollider") then
		return false
	end
	local boxes = {}
	for _, b in folder:GetChildren() do
		if b:IsA("BasePart") then
			table.insert(boxes, b)
		end
	end
	if #boxes == 0 then
		return false
	end
	local minY, maxY = math.huge, -math.huge
	for _, b in boxes do
		minY = math.min(minY, b.Position.Y - b.Size.Y / 2)
		maxY = math.max(maxY, b.Position.Y + b.Size.Y / 2)
	end
	local cx, cz, w, k = 0, 0, 0, 0
	for _, b in boxes do
		if b.Position.Y - b.Size.Y / 2 - minY > 1.9 then -- above the root flare
			cx += b.Position.X
			cz += b.Position.Z
			w += math.min(b.Size.X, b.Size.Z)
			k += 1
		end
	end
	if k == 0 then
		for _, b in boxes do
			cx += b.Position.X
			cz += b.Position.Z
			w += math.min(b.Size.X, b.Size.Z)
			k += 1
		end
	end
	local width = math.clamp(w / k, 1.2, 6)
	local h = math.max(6, maxY - minY)
	local c = Instance.new("Part")
	c.Name = "TrunkCollider"
	c.Shape = Enum.PartType.Cylinder
	c.Size = Vector3.new(h, width, width)
	c.CFrame = CFrame.new(cx / k, minY + h / 2, cz / k) * CFrame.Angles(0, 0, math.rad(90))
	c.Anchored = true
	c.CanCollide = true
	c.CanTouch = false
	c.Transparency = 1
	c.CastShadow = false
	c:SetAttribute("Note", "Smooth trunk collider (SmoothColliders); the old Box parts are switched off, not deleted.")
	c.Parent = folder
	for _, b in boxes do
		b.CanCollide = false
	end
	return true
end

function M.run(root: Instance?)
	root = root or workspace:FindFirstChild("MoonveilNew")
	assert(root, "no MoonveilNew")
	local trees, soft, n = 0, 0, 0
	for _, d in root:GetDescendants() do
		n += 1
		if n % 3000 == 0 then
			task.wait()
		end
		if d:IsA("Folder") and d.Name:match("_BarkCollision$") then
			if trunkFor(d) then
				trees += 1
			end
		elseif d:IsA("BasePart") and d.CanCollide then
			local parent = d.Parent and d.Parent.Name or ""
			local walkThrough = (d.Name == "Collision" and parent == "Bush")
				or (parent == "TeaRow" and d:FindFirstAncestor("TeaTerraces") ~= nil)
				or d.Name == "OfferingStone"
			if walkThrough then
				d.CanCollide = false
				soft += 1
			end
		end
	end
	return string.format("%d trees given smooth trunk colliders, %d bush/hedge/offering parts made walk-through", trees, soft)
end

return M
