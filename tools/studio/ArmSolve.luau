-- ArmSolve (Studio dev tool, not part of the game): solves AnimLib's right-arm channels so the
-- hand reaches a point and the blade points along a direction (root-part space, unscaled studs:
-- x right, y up, z back). Paste into a ModuleScript in ReplicatedStorage during a playtest with the
-- sword drawn, call init(), then solve(bodyChannels, handPos, bladeDir, prefer?).
local S = {}
local plr = game.Players.LocalPlayer
local rad = math.rad
local function frames(j)
	if j:IsA("Motor6D") then return j.C0, j.C1 end
	return j.Attachment0.CFrame, j.Attachment1.CFrame
end
local function uns(cf, s) return cf - cf.Position + cf.Position / s end
function S.init()
	local char = plr.Character
	local s = char:GetScale()
	local function J(part, name)
		local j = char[part]:FindFirstChild(name)
		local a, b = frames(j)
		return { uns(a, s), uns(b, s) }
	end
	S.root = J("LowerTorso", "Root")
	S.waist = J("UpperTorso", "Waist")
	S.sh = J("RightUpperArm", "RightShoulder")
	S.el = J("RightLowerArm", "RightElbow")
	S.wr = J("RightHand", "RightWrist")
	local grip
	for _, d in char:GetDescendants() do if d:IsA("Motor6D") and d.Name == "WeaponGrip" then grip = d end end
	local a, b = grip.C0, grip.C1
	S.grip = { uns(a, s), uns(b, s) }
	local tr = char.Weapon.PrimaryPart:FindFirstChildOfClass("Trail")
	S.tip = tr.Attachment1.Position / s
	S.base = tr.Attachment0.Position / s
end
local function ang(p, y, r) return CFrame.Angles(0, rad(y), 0) * CFrame.Angles(rad(p), 0, rad(r)) end
-- c: channel table (degrees). returns hand pos, blade dir and tip pos in root-part space (unscaled)
function S.fk(c)
	local g = function(k) return c[k] or 0 end
	local rootT = CFrame.new(g("Rdx"), g("Rdy"), -g("Rdz")) * ang(-g("Rp"), g("Ry"), g("Rr"))
	local waistT = ang(-g("Wp"), g("Wy"), g("Wr"))
	local shT = ang(g("RAp"), g("RAy"), g("RAr")) * CFrame.Angles(0, rad(g("RAt")), 0)
	local elT = CFrame.Angles(rad(g("REb")), 0, 0)
	local wrT = CFrame.Angles(0, rad(g("RHr")), 0) * CFrame.Angles(rad(g("RHp")), 0, 0)
	local X = S.root[1] * rootT * S.root[2]:Inverse()
	X = X * S.waist[1] * waistT * S.waist[2]:Inverse()
	X = X * S.sh[1] * shT * S.sh[2]:Inverse()
	X = X * S.el[1] * elT * S.el[2]:Inverse()
	local hand = X * S.wr[1] * wrT * S.wr[2]:Inverse()
	local handle = hand * S.grip[1] * S.grip[2]:Inverse()
	local tip, base = handle * S.tip, handle * S.base
	return hand.Position, (tip - base).Unit, tip
end
local VARS = { "RAp", "RAy", "RAr", "RAt", "REb", "RHp", "RHr" }
local LIM = { RAp = { -60, 200 }, RAy = { -70, 120 }, RAr = { -40, 120 }, RAt = { -160, 160 }, REb = { 0, 150 }, RHp = { -95, 70 }, RHr = { -90, 90 } }
function S.solve(body, hand, dir, prefer)
	dir = dir.Unit
	local function energy(c)
		local h, d = S.fk(c)
		local e = (h - hand).Magnitude ^ 2 * 4 + (d - dir).Magnitude ^ 2 * 3
		for _, v in VARS do
			local p = prefer and prefer[v]
			if p then e += ((c[v] - p) / 120) ^ 2 * 0.3 end
		end
		e += (c.RAr / 200) ^ 2 * 0.1
		return e
	end
	local best, bestE
	local seeds = {
		{ RAp = 90, RAy = 0, RAr = 0, RAt = 0, REb = 40, RHp = -40, RHr = 0 },
		{ RAp = 140, RAy = -20, RAr = 30, RAt = -60, REb = 90, RHp = -60, RHr = 0 },
		{ RAp = 40, RAy = 40, RAr = -10, RAt = -40, REb = 30, RHp = -80, RHr = 30 },
		{ RAp = 100, RAy = 60, RAr = 0, RAt = 60, REb = 60, RHp = -30, RHr = -40 },
	}
	if prefer then table.insert(seeds, 1, table.clone(prefer)) end
	for _, seed in seeds do
		local c = table.clone(body)
		for _, v in VARS do c[v] = seed[v] or 0 end
		local e = energy(c)
		local step = 20
		for _ = 1, 400 do
			local improved = false
			for _, v in VARS do
				for _, sgn in { 1, -1 } do
					local old = c[v]
					c[v] = math.clamp(old + sgn * step, LIM[v][1], LIM[v][2])
					local e2 = energy(c)
					if e2 < e then e = e2; improved = true else c[v] = old end
				end
			end
			if not improved then
				step *= 0.5
				if step < 0.05 then break end
			end
		end
		if not bestE or e < bestE then best, bestE = c, e end
	end
	local h, d = S.fk(best)
	local out = {}
	for _, v in VARS do out[v] = math.floor(best[v] + 0.5) end
	return out, (h - hand).Magnitude, (d - dir).Magnitude
end
return S
