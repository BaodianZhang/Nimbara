-- How a character holds a drawn blade when it isn't swinging (fed to Poses.rest every frame):
--   * carry: the sword low at the side, the tip trailing behind - dragged along as you walk and run,
--     the off arm left free to swing with the stride
--   * guard: near a living monster, the blade comes up and forward, knees bend and the off hand
--     rises - a fighting stance that eases back to the carry once the fight moves away
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local Stance = {}

Stance.RANGE = 16 -- studs to the nearest living monster that brings the guard up
-- (field meanings: see Poses)
Stance.CARRY = { ry = -0.3, rp = -0.3, rr = 0.3, re = 0.15, xa = -2.15, wy = 0.1 }
Stance.GUARD = { ry = 0.5, rp = 0.7, rr = -0.2, rt = -0.4, re = 1.5, xa = -1.6, xb = -0.4, ly = -0.4, lp = 0.9, le = 1.4, wy = -0.45, bd = 0.24, fl = 0.6, fr = -0.5 }

local states = setmetatable({}, { __mode = "k" })

function Stance.update(dt: number, Poses)
	local monsters = CollectionService:GetTagged("Monster")
	local drawRate = 1 - math.exp(-dt * 8)
	local guardRate = 1 - math.exp(-dt * 6)
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			local st = states[char]
			if not st then
				st = { d = 0, k = 0, pace = 0, phase = math.random() * 6 }
				states[char] = st
			end
			local drawn = plr:GetAttribute("Drawn") == true and char:FindFirstChild("Weapon") ~= nil
			local near = false
			if drawn then
				for _, m in monsters do
					local p = if m:IsA("Model") then m.PrimaryPart else nil
					if p and (m:GetAttribute("HP") or 1) > 0 and (p.Position - root.Position).Magnitude < Stance.RANGE + (m:GetAttribute("Radius") or 1.5) then
						near = true
						break
					end
				end
			end
			st.d += ((if drawn then 1 else 0) - st.d) * drawRate
			st.k += ((if near then 1 else 0) - st.k) * guardRate
			if st.d < 0.002 then
				Poses.rest[char] = nil
			else
				local s = {}
				for _, f in Poses.FIELDS do
					local c = Stance.CARRY[f] or 0
					s[f] = c + ((Stance.GUARD[f] or 0) - c) * st.k
				end
				s.lw = st.k -- the guard takes the off hand; the carry leaves it to the stride
				-- at speed the run leans the body forward: tip the blade further down so it still
				-- trails toward the ground instead of sticking out flat
				local v = root.AssemblyLinearVelocity
				local want = math.clamp(Vector3.new(v.X, 0, v.Z).Magnitude / 21, 0, 1)
				st.pace += (want - st.pace) * guardRate
				local pace = st.pace * (1 - st.k)
				s.xa += 0.45 * pace
				s.rp -= 0.25 * pace
				s.rr += 0.1 * pace
				-- breathing: a slow rise and fall so a held stance never looks frozen
				local breath = math.sin(os.clock() * 2.4 + st.phase)
				s.rp += breath * 0.035
				s.lp += breath * 0.03 * st.k
				s.wx += breath * 0.02
				s.bd += breath * 0.025 * st.k
				local moving = math.clamp(hum.MoveDirection.Magnitude, 0, 1)
				Poses.rest[char] = { s = s, w = st.d, legW = st.d * st.k * (1 - moving) }
			end
		end
	end
end

return Stance
