--!strict
-- ShadowTrim (client, 2026-12-28 perf pass): tiny parts (under 2.5 studs) stop casting shadows. Their shadows are a
-- few pixels you can't see, but every caster costs the shadow pass each frame (the profile showed ~2,400 of them).
-- Characters and tools keep theirs.
local Players = game:GetService("Players")

local LIMIT = 2.5

local function isCharacterPart(p: BasePart): boolean
	local model = p:FindFirstAncestorOfClass("Model")
	while model do
		if Players:GetPlayerFromCharacter(model) or model:FindFirstChildOfClass("Humanoid") then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return p:FindFirstAncestorOfClass("Tool") ~= nil
end

local function trim(d: Instance)
	if d:IsA("BasePart") and d.CastShadow then
		local s = d.Size
		if s.X < LIMIT and s.Y < LIMIT and s.Z < LIMIT and not isCharacterPart(d) then
			d.CastShadow = false
		end
	end
end

local n = 0
for _, d in workspace:GetDescendants() do
	trim(d)
	n += 1
	if n % 4000 == 0 then
		task.wait()
	end
end
workspace.DescendantAdded:Connect(trim)
