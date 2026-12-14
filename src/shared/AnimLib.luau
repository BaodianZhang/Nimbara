-- AnimLib: Nimbara's own keyframed combat animations, written as data and baked into real Roblox
-- KeyframeSequences (so they can be opened in the Animation Editor and published).
--
-- A move is { dur, hit?, trail = { from, to }?, full?, keys = { key, ... } } with times in
-- seconds. Each key is { t = seconds, e = ease, <channel> = value, ... }. A channel left out of a
-- key holds its value from the key before (the first and last keys fall back to the move's base
-- pose, usually the guard). `e` shapes the segment that ENDS at the key:
--   smooth (in-out), out (fast then soft), in (slow then fast), whip (almost all the travel at
--   once - a strike), back (overshoots, then settles), linear, hold (stays, then jumps)
--
-- Channels (degrees unless noted; leaving one out of every key = rest):
--   root     Rp pitch (+ lean forward), Ry yaw (+ turn left), Rr roll (+ lean right),
--            Rdx Rdy Rdz shift right / up / forward (studs, unscaled body)
--   waist    Wp Wy Wr        neck   Np Ny Nr        (same senses as the root)
--   r. arm   RAp raise forward, RAy swing across the body, RAr raise out to the side, RAt twist,
--            REb elbow bend, RHp RHr wrist pitch / forearm twist (swings the blade sideways)
--   l. arm   LAp LAy LAr LAt LEb LHp LHr (mirrored: LAy + also swings across the body)
--   feet     LFf LFs LFu, RFf RFs RFu: foot forward / out to the side / lifted (studs); legs are
--            solved so the feet land there whatever the hips do
--   air      0..1: blend the legs from planted feet to the free angles LHip LKnee RHip RKnee
--   grip     Gp Gy Gr: the blade turning in the hand (twirls)
local AnimLib = {}

local CHANNELS = {
	"Rp", "Ry", "Rr", "Rdx", "Rdy", "Rdz",
	"Wp", "Wy", "Wr", "Np", "Ny", "Nr",
	"RAp", "RAy", "RAr", "RAt", "REb", "RHp", "RHr",
	"LAp", "LAy", "LAr", "LAt", "LEb", "LHp", "LHr",
	"LFf", "LFs", "LFu", "RFf", "RFs", "RFu",
	"air", "LHip", "LKnee", "RHip", "RKnee",
	"Gp", "Gy", "Gr",
}
AnimLib.CHANNELS = CHANNELS

local EASE = {
	linear = function(x)
		return x
	end,
	smooth = function(x)
		return x * x * (3 - 2 * x)
	end,
	out = function(x)
		return 1 - (1 - x) ^ 3
	end,
	["in"] = function(x)
		return x * x * x
	end,
	whip = function(x)
		return 1 - (1 - x) ^ 6
	end,
	back = function(x)
		local c = 1.9
		return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
	end,
	hold = function(x)
		return if x < 1 then 0 else 1
	end,
}
AnimLib.EASE = EASE

-- the moves themselves are data, in AnimMoves (kept apart so they can be tuned without touching this)
local Moves = require(script.Parent.AnimMoves)
AnimLib.GUARD = Moves.GUARD
AnimLib.with = Moves.with
local MOVES = Moves.MOVES
AnimLib.MOVES = MOVES

---------------------------------------------------------------------------------------------------
-- Sampling: every channel at time t
local function channelTracks(move)
	local keys = move.keys
	local base = move.base or {}
	local tracks = {}
	for _, ch in CHANNELS do
		local pts = {}
		local last = base[ch] or 0
		for i, k in keys do
			local v = k[ch]
			if v == nil then
				v = if i == 1 or i == #keys then (base[ch] or 0) else last
			end
			last = v
			pts[i] = v
		end
		tracks[ch] = pts
	end
	return tracks
end

function AnimLib.sample(move, tracks, t: number)
	local keys = move.keys
	local n = #keys
	local out = {}
	local seg = n - 1
	for i = 1, n - 1 do
		if t <= keys[i + 1].t then
			seg = i
			break
		end
	end
	local k0, k1 = keys[seg], keys[seg + 1]
	local ease = EASE[k1.e or "smooth"] or EASE.smooth
	local a = ease(math.clamp((t - k0.t) / math.max(1e-4, k1.t - k0.t), 0, 1))
	for _, ch in CHANNELS do
		local p = tracks[ch]
		out[ch] = p[seg] + (p[seg + 1] - p[seg]) * a
	end
	return out
end

---------------------------------------------------------------------------------------------------
-- The rig: joint frames of a character, in unscaled studs (the Animator scales translations by the
-- character's scale itself).
local function jointOf(char: Model, part: string, name: string)
	local p = char:FindFirstChild(part)
	local j = p and p:FindFirstChild(name)
	if j and (j:IsA("AnimationConstraint") or j:IsA("Motor6D")) then
		return j
	end
	return nil
end
local function framesOf(j): (CFrame, CFrame)
	if j:IsA("Motor6D") then
		return j.C0, j.C1
	end
	return j.Attachment0.CFrame, j.Attachment1.CFrame
end
local function unscale(cf: CFrame, s: number): CFrame
	return cf - cf.Position + cf.Position / s
end

function AnimLib.rig(char: Model)
	local s = char:GetScale()
	local root = jointOf(char, "LowerTorso", "Root")
	if not root then
		return nil
	end
	local rig = { legs = {} }
	local r0, r1 = framesOf(root)
	rig.r0, rig.r1 = unscale(r0, s), unscale(r1, s)
	for _, side in { "Left", "Right" } do
		local hip = jointOf(char, side .. "UpperLeg", side .. "Hip")
		local knee = jointOf(char, side .. "LowerLeg", side .. "Knee")
		local ankle = jointOf(char, side .. "Foot", side .. "Ankle")
		if not (hip and knee and ankle) then
			return nil
		end
		local L = {}
		local a, b = framesOf(hip)
		L.h0, L.h1 = unscale(a, s), unscale(b, s)
		a, b = framesOf(knee)
		L.k0, L.k1 = unscale(a, s), unscale(b, s)
		a, b = framesOf(ankle)
		L.a0, L.a1 = unscale(a, s), unscale(b, s)
		L.l1 = (L.k0.Position - L.h1.Position).Magnitude
		L.l2 = (L.a0.Position - L.k1.Position).Magnitude
		-- the ankle with every joint at rest, in root-part space
		L.rest = rig.r0 * rig.r1:Inverse() * L.h0 * L.h1:Inverse() * L.k0 * L.k1:Inverse() * L.a0
		rig.legs[side] = L
	end
	rig.grip = char:FindFirstChild("RightHand") ~= nil
	return rig
end

-- two-bone IK in the leg's plane: hip pitch and knee bend that put the ankle at y, z
local function solveLeg(y: number, z: number, l1: number, l2: number): (number, number)
	local d = math.clamp(math.sqrt(y * y + z * z), math.abs(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
	local aim = math.atan2(-z, -y)
	local knee = math.pi - math.acos(math.clamp((l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2), -1, 1))
	local hip = aim + math.acos(math.clamp((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
	return hip, knee
end

local rad = math.rad
local function ang(p: number, y: number, r: number): CFrame
	return CFrame.Angles(0, rad(y), 0) * CFrame.Angles(rad(p), 0, rad(r))
end

-- All joint Transforms for one sampled frame. `upper` = arms and trunk only (the root's turn is
-- moved into the waist; legs and root are left to walking).
function AnimLib.transforms(rig, s, upper: boolean?, grip: boolean?)
	local T = {}
	local rootT = CFrame.new(s.Rdx, s.Rdy, -s.Rdz) * ang(-s.Rp, s.Ry, s.Rr)
	local waist = ang(-s.Wp, s.Wy, s.Wr)
	if upper then
		waist = ang(-s.Rp, s.Ry, s.Rr) * waist
	else
		T.LowerTorso = rootT
	end
	T.UpperTorso = waist
	T.Head = ang(-s.Np, s.Ny, s.Nr)
	T.RightUpperArm = ang(s.RAp, s.RAy, s.RAr) * CFrame.Angles(0, rad(s.RAt), 0)
	T.RightLowerArm = CFrame.Angles(rad(s.REb), 0, 0)
	-- the wrist bends the blade up/down (pitch) and swings it sideways (forearm twist)
	T.RightHand = CFrame.Angles(0, rad(s.RHr), 0) * CFrame.Angles(rad(s.RHp), 0, 0)
	T.LeftUpperArm = ang(s.LAp, -s.LAy, -s.LAr) * CFrame.Angles(0, rad(-s.LAt), 0)
	T.LeftLowerArm = CFrame.Angles(rad(s.LEb), 0, 0)
	T.LeftHand = CFrame.Angles(0, rad(-s.LHr), 0) * CFrame.Angles(rad(s.LHp), 0, 0)
	if grip then
		T.Handle = ang(s.Gp, s.Gy, s.Gr)
	end
	if upper then
		return T
	end
	-- legs: planted feet (IK), blended toward free angles by `air`
	local lowerT = rig.r0 * rootT * rig.r1:Inverse()
	local yawFix = -rad(s.Ry) * 0.55 -- knees keep pointing roughly where the feet point
	for _, side in { "Left", "Right" } do
		local L = rig.legs[side]
		local pre = if side == "Left" then "L" else "R"
		local out = if side == "Left" then -1 else 1
		local hipFrame = lowerT * L.h0
		local target = L.rest.Position + Vector3.new(out * s[pre .. "Fs"], s[pre .. "Fu"], -s[pre .. "Ff"])
		local local0 = (hipFrame * CFrame.Angles(0, yawFix, 0)):PointToObjectSpace(target)
		local roll = math.atan2(local0.X, -local0.Y)
		local inPlane = CFrame.Angles(0, 0, roll):PointToObjectSpace(local0)
		local hp, kb = solveLeg(inPlane.Y, inPlane.Z, L.l1, L.l2)
		local hipT = CFrame.Angles(0, yawFix, 0) * CFrame.Angles(0, 0, roll) * CFrame.Angles(hp, 0, 0)
		local kneeT = CFrame.Angles(-kb, 0, 0)
		-- foot flat on the ground: undo whatever turn the chain above put on it
		local shin = hipFrame * hipT * L.h1:Inverse() * L.k0 * kneeT * L.k1:Inverse()
		local ankleT = (shin * L.a0).Rotation:Inverse() * L.rest.Rotation
		local air = math.clamp(s.air, 0, 1)
		if air > 0 then
			hipT = hipT:Lerp(CFrame.Angles(rad(s[pre .. "Hip"]), 0, 0), air)
			kneeT = kneeT:Lerp(CFrame.Angles(-rad(s[pre .. "Knee"]), 0, 0), air)
			ankleT = ankleT:Lerp(CFrame.new(), air)
		end
		T[side .. "UpperLeg"] = hipT
		T[side .. "LowerLeg"] = kneeT
		T[side .. "Foot"] = ankleT
	end
	return T
end

---------------------------------------------------------------------------------------------------
-- Baking into a KeyframeSequence (one keyframe per 1/60 s and one at every key, so every ease
-- and every held pose survives).
local TREE = {
	{ "LowerTorso", "HumanoidRootPart" },
	{ "UpperTorso", "LowerTorso" },
	{ "Head", "UpperTorso" },
	{ "RightUpperArm", "UpperTorso" },
	{ "RightLowerArm", "RightUpperArm" },
	{ "RightHand", "RightLowerArm" },
	{ "Handle", "RightHand" },
	{ "LeftUpperArm", "UpperTorso" },
	{ "LeftLowerArm", "LeftUpperArm" },
	{ "LeftHand", "LeftLowerArm" },
	{ "RightUpperLeg", "LowerTorso" },
	{ "RightLowerLeg", "RightUpperLeg" },
	{ "RightFoot", "RightLowerLeg" },
	{ "LeftUpperLeg", "LowerTorso" },
	{ "LeftLowerLeg", "LeftUpperLeg" },
	{ "LeftFoot", "LeftLowerLeg" },
}
local FPS = 60

function AnimLib.bake(name: string, rig, upper: boolean?): KeyframeSequence
	local move = assert(MOVES[name], "no move " .. name)
	local tracks = channelTracks(move)
	-- the blade's grip is keyed in every frame or none (a joint missing from some frames would
	-- drift between the frames that have it)
	local grip = false
	for _, k in move.keys do
		if k.Gp or k.Gy or k.Gr then
			grip = true
		end
	end
	local ks = Instance.new("KeyframeSequence")
	ks.Name = name .. (if upper then "_upper" else "")
	ks.Priority = Enum.AnimationPriority.Action4
	ks.Loop = false
	-- every 1/60 s, plus the exact key times so a short-held pose (a wind-up peak) is never skipped
	local times = {}
	for _, k in move.keys do
		table.insert(times, math.clamp(k.t, 0, move.dur))
	end
	local frames = math.max(1, math.ceil(move.dur * FPS))
	for f = 0, frames do
		local t = math.min(move.dur, f / FPS)
		local nearKey = false
		for _, k in move.keys do
			if math.abs(k.t - t) < 0.004 then
				nearKey = true
				break
			end
		end
		if not nearKey then
			table.insert(times, t)
		end
	end
	table.sort(times)
	for _, t in times do
		local T = AnimLib.transforms(rig, AnimLib.sample(move, tracks, t), upper, grip)
		local kf = Instance.new("Keyframe")
		kf.Time = t
		local poses = {}
		local hrp = Instance.new("Pose")
		hrp.Name = "HumanoidRootPart"
		hrp.Weight = 0
		hrp.Parent = kf
		poses.HumanoidRootPart = hrp
		for _, link in TREE do
			local part, parent = link[1], link[2]
			local cf = T[part]
			local needed = cf ~= nil
			-- a parent with no motion of its own still has to exist for its children (weight 0)
			if not needed then
				for _, l2 in TREE do
					if l2[2] == part and T[l2[1]] then
						needed = true
						break
					end
				end
			end
			if needed and poses[parent] then
				local p = Instance.new("Pose")
				p.Name = part
				p.CFrame = cf or CFrame.new()
				p.Weight = if cf then 1 else 0
				p.EasingStyle = Enum.PoseEasingStyle.Linear
				p.Parent = poses[parent]
				poses[part] = p
			end
		end
		kf.Parent = ks
	end
	return ks
end

return AnimLib
