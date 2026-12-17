-- Poses: keyframed full-body moves (sword combos, dodges, abilities, arts) layered over whatever the
-- Animator plays. Arms blend from the animation into the pose and back; the waist, head and root are
-- rotated on top; while standing, the legs are solved with two-bone IK so the feet stay planted when
-- the body drops into a lunge or a crouch.
--
-- A pose is { dur, hit?, spin?, noIK?, keys = { { t, fields, ease? }, ... } }.
--   spin: extra root yaw (radians) turned between spinFrom and spinTo (fractions of dur, default
--   0.15 and 0.75) with ease spinEase (default "out"). flip: extra root pitch the same way
--   (negative = a front flip), between flipFrom and flipTo, ease flipEase (default "smooth").
--   t is 0..1 of dur; ease shapes the segment that ENDS at this key:
--     "smooth" (default) ease in-out   "out" fast start, soft landing   "in" slow start
--     "snap" explosive (a strike)      "linear"
--   hit is the fraction of dur at which the blade connects (sound, smear, step-in timing).
-- Fields (radians; missing = 0 = rest):
--   right arm  ry yaw (+ across the body), rp pitch (+ raise forward), rr roll (+ out), rt twist,
--              re elbow bend, xa xb wrist bend
--   left arm   ly yaw (+ out to the left), lp, lr roll (+ across), le
--   waist      wy yaw (+ turn left), wx pitch (+ lean back), wz roll
--   root       by bx bz (yaw, pitch + lean back, roll), bd drop, bf forward shift, bs shift right
--   feet       fl fr forward offset of each foot (studs at scale 1), only with IK
--   legs       kt tuck (0..1): knees pulled up to the chest, applied directly (noIK poses)
-- flipAxis (optional, root-local Vector3) turns the flip about that axis instead of pitch, and
-- flipPivot (studs above the root joint, at scale 1) is the point the body turns around, so a
-- tucked roll tumbles about its middle rather than its hips.
-- Translations are in studs for an unscaled body and are multiplied by the character scale.
local Poses = {}

local FIELDS = { "ry", "rp", "rr", "rt", "re", "xa", "xb", "ly", "lp", "lr", "le", "wy", "wx", "wz", "by", "bx", "bz", "bd", "bf", "bs", "fl", "fr", "kt" }
Poses.FIELDS = FIELDS

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local EASE = {
	smooth = smooth,
	linear = function(x)
		return x
	end,
	out = function(x)
		return 1 - (1 - x) * (1 - x) * (1 - x)
	end,
	["in"] = function(x)
		return x * x * x
	end,
	snap = function(x)
		-- nearly all of the travel in the first third, then a short settle
		return 1 - (1 - x) ^ 5
	end,
}
Poses.smooth = smooth

-- Combo strikes share one rhythm: a quick wind-up (anticipation), an explosive strike, a held
-- follow-through, then a recovery back to rest.
local LIB = {
	-- 1: a diagonal cut from over the right shoulder down to the lower left
	slash1 = { dur = 0.42, hit = 0.33, keys = {
		{ 0, {} },
		{ 0.2, { ry = 0.54, rp = 1.77, rr = -0.31, rt = -0.57, re = 2.04, xa = -1.31, xb = -1.2, ly = 0.3, lp = 0.35, le = 0.8, wy = -0.55, by = -0.2, bd = 0.25, fl = 0.7, fr = -0.5 }, "out" },
		{ 0.31, { ry = 0.4, rp = 1.48, rr = -0.32, rt = -1.05, re = 1, xa = -1.5, xb = -1.01, lp = 0.3, le = 0.7, bd = 0.32, bf = 0.2, fl = 0.85, fr = -0.6 }, "in" },
		{ 0.42, { ry = 0.45, rp = 1.17, rr = -0.31, rt = -0.41, re = 0.04, xa = -1.5, xb = 0.51, ly = -0.3, lp = 0.25, lr = 0.5, le = 0.5, wy = 0.55, by = 0.15, bd = 0.38, bf = 0.4, fl = 1, fr = -0.7 }, "out" },
		{ 0.74, { ry = 0.49, rp = 1.08, rr = -0.48, rt = -0.23, xa = -1.39, xb = 0.9, ly = -0.3, lp = 0.25, lr = 0.5, le = 0.5, wy = 0.5, by = 0.13, bd = 0.36, bf = 0.4, fl = 1, fr = -0.7 }, "out" },
		{ 1, {} },
	} },
	-- 2: a flat backhand from the left side, swept out to the right
	slash2 = { dur = 0.42, hit = 0.33, keys = {
		{ 0, {} },
		{ 0.2, { ry = 0.72, rp = 0.46, rr = 0.57, rt = 0.66, re = 1.66, xa = -1.5, xb = -0.7, ly = -0.2, lp = 0.5, le = 1.1, wy = 0.7, by = 0.2, bd = 0.25, fl = 0.6, fr = -0.7 }, "out" },
		{ 0.31, { ry = 0.86, rp = 1.79, rr = 0.28, rt = -1.23, re = 0.34, xa = -1.26, xb = 1.2, lp = 0.4, le = 0.8, bd = 0.3, bf = 0.2, fl = 0.75, fr = -0.75 }, "in" },
		{ 0.42, { ry = 0.66, rp = 1.76, rr = 0.18, rt = -1.38, re = 0.2, xa = -0.49, xb = 1.2, ly = 0.6, lp = 0.35, lr = 0.4, le = 0.4, wy = -0.65, by = -0.2, bd = 0.33, bf = 0.4, fl = 0.9, fr = -0.8 }, "out" },
		{ 0.74, { ry = 0.64, rp = 1.75, rr = 0.02, rt = -1.53, re = 0.8, xa = -0.74, xb = 1.2, ly = 0.6, lp = 0.35, lr = 0.4, le = 0.4, wy = -0.6, by = -0.18, bd = 0.32, bf = 0.4, fl = 0.9, fr = -0.8 }, "out" },
		{ 1, {} },
	} },
	-- 3: a spinning cut: one full turn with the blade held out flat
	slash3 = { dur = 0.5, hit = 0.45, spin = 2 * math.pi, noIK = true, keys = {
		{ 0, {} },
		{ 0.16, { ry = -0.06, rp = 1.36, rr = -0.9, rt = -2.01, re = 2.3, xa = -0.98, xb = -1.2, ly = 0.6, lp = 0.9, le = 0.6, wy = -0.5, bd = 0.42 }, "out" },
		{ 0.4, { ry = 0.41, rp = 0.07, rr = -0.25, rt = -1.08, re = 2.3, xa = -1.5, xb = -0.53, ly = 1.2, lp = 1.1, lr = -0.3, bd = -0.2 }, "in" },
		{ 0.62, { ry = 0.1, rp = -0.15, rr = -0.22, rt = -0.92, re = 2.3, xa = -1.5, xb = -0.65, ly = 1.3, lp = 1.1, lr = -0.3, wy = 0.15, bd = 0.4 }, "out" },
		{ 0.8, { ry = -0.2, rp = 0.03, rr = -0.32, rt = -0.83, re = 2.04, xa = -1.5, xb = -1.2, ly = 1.2, lp = 1, lr = -0.3, wy = 0.2, bd = 0.38 }, "out" },
		{ 1, {} },
	} },
	-- 4: the finisher: rise with the blade high in both hands, then slam it down
	slash4 = { dur = 0.66, hit = 0.52, keys = {
		{ 0, {} },
		{ 0.24, { ry = 0.41, rp = 1.65, rr = -0.39, rt = 0.44, re = 1.64, xa = -1.26, xb = -0.71, ly = -0.7, lp = 1.49, lr = 0.72, le = 0.9, wx = 0.35, bx = 0.12, bd = 0.3, fl = 0.4, fr = -0.4 }, "out" },
		{ 0.42, { ry = 0.32, rp = 1.49, rr = -0.3, rt = 0.49, re = 1.43, xa = -0.81, xb = -0.57, ly = -0.58, lp = 1.77, lr = 0.53, le = 0.27, wx = 0.45, bx = 0.18, bd = -0.55, fl = 0.4, fr = -0.4 } },
		{ 0.48, { ry = 0.68, rp = 1.89, rr = -0.29, rt = -0.59, re = 0.86, xa = -1.4, xb = -0.92, ly = -0.72, lp = 1.19, lr = 0.7, le = 1.17, wx = -0.1, bx = -0.05, bd = 0.2, bf = 0.3, fl = 0.8, fr = -0.7 }, "in" },
		{ 0.54, { ry = 0.4, rp = 1.53, rr = -0.17, rt = -1.09, re = 0.17, xa = -1.09, xb = -0.18, ly = -0.45, lp = 0.81, lr = 0.68, le = 0.61, wx = -0.35, bx = -0.2, bd = 0.85, bf = 0.6, fl = 1.2, fr = -1 }, "out" },
		{ 0.84, { ry = 0.3, rp = 1.54, rr = -0.16, rt = -1.24, re = 0.01, xa = -1.08, xb = -0.03, ly = -0.46, lp = 0.76, lr = 0.69, le = 0.64, wx = -0.32, bx = -0.18, bd = 0.8, bf = 0.6, fl = 1.2, fr = -1 }, "out" },
		{ 1, {} },
	} },
	-- the finishing cut, for a monster in its last quarter of health: a short planted coil with the
	-- blade low behind the left hip and the body wound away, then one decisive rising diagonal with
	-- the torso turning through it, an overshoot, a held follow-through and a recovery. Contact lands
	-- at about the same moment as an ordinary cut (~0.18 s), so the damage timing is unchanged.
	lastcut = { dur = 0.66, hit = 0.27, keys = {
		{ 0, {} },
		{ 0.17, { ry = -1.05, rp = 0.3, rr = 0.55, rt = -1.65, re = 0.65, xa = -1, xb = -0.3, ly = 0.55, lp = 0.65, le = 1.0, wy = -0.8, by = -0.3, bx = 0.12, bd = 0.6, fl = 0.95, fr = -0.75 }, "out" },
		{ 0.21, { ry = -1.1, rp = 0.25, rr = 0.6, rt = -1.7, re = 0.7, xa = -1, xb = -0.35, ly = 0.6, lp = 0.7, le = 1.05, wy = -0.88, by = -0.33, bx = 0.14, bd = 0.66, fl = 0.95, fr = -0.75 } },
		{ 0.27, { ry = 0.55, rp = 2.35, rr = 0.2, rt = -1.2, re = 0.1, xa = -1.15, xb = 0.3, ly = -0.45, lp = 0.35, lr = 0.3, le = 0.35, wy = 0.8, by = 0.3, bx = -0.18, bd = 0.08, bf = 0.45, fl = 1.15, fr = -0.85 }, "snap" },
		{ 0.36, { ry = 0.7, rp = 2.6, rr = 0.2, rt = -1.25, re = 0.05, xa = -1.1, xb = 0.45, ly = -0.55, lp = 0.3, lr = 0.35, le = 0.3, wy = 0.95, by = 0.38, bx = -0.24, bd = 0.02, bf = 0.5, fl = 1.15, fr = -0.85 }, "out" },
		{ 0.72, { ry = 0.66, rp = 2.5, rr = 0.2, rt = -1.22, re = 0.12, xa = -1.05, xb = 0.4, ly = -0.5, lp = 0.3, lr = 0.32, le = 0.32, wy = 0.88, by = 0.34, bx = -0.2, bd = 0.06, bf = 0.5, fl = 1.15, fr = -0.85 } },
		{ 1, {} },
	} },
	-- Fists (blade sheathed): jab, cross, hook, uppercut from a raised guard
	punch1 = { dur = 0.3, hit = 0.42, keys = {
		{ 0, {} },
		{ 0.25, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.25, le = 2.0, ly = -0.35, wy = 0.15, bd = 0.15, fl = 0.4, fr = -0.4 }, "out" },
		{ 0.42, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.55, le = 0.1, ly = -0.1, wy = -0.35, bd = 0.18, bf = 0.15, fl = 0.55, fr = -0.45 }, "snap" },
		{ 0.7, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.5, le = 0.3, ly = -0.12, wy = -0.3, bd = 0.18, bf = 0.15, fl = 0.55, fr = -0.45 }, "out" },
		{ 1, {} },
	} },
	punch2 = { dur = 0.32, hit = 0.42, keys = {
		{ 0, {} },
		{ 0.25, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.25, le = 2.0, ly = -0.35, wy = -0.2, bd = 0.15, fl = 0.4, fr = -0.4 }, "out" },
		{ 0.42, { rp = 1.55, re = 0.1, ry = 0.1, lp = 1.25, le = 2.0, ly = -0.35, wy = 0.45, bd = 0.18, bf = 0.3, fl = 0.6, fr = -0.5 }, "snap" },
		{ 0.7, { rp = 1.5, re = 0.3, ry = 0.12, lp = 1.25, le = 2.0, ly = -0.35, wy = 0.4, bd = 0.18, bf = 0.3, fl = 0.6, fr = -0.5 }, "out" },
		{ 1, {} },
	} },
	punch3 = { dur = 0.34, hit = 0.45, keys = {
		{ 0, {} },
		{ 0.25, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.35, le = 1.6, ly = 0.5, wy = 0.35, bd = 0.2, fl = 0.4, fr = -0.4 }, "out" },
		{ 0.45, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.45, le = 1.6, ly = -0.6, wy = -0.5, bd = 0.22, bf = 0.15, fl = 0.5, fr = -0.45 }, "snap" },
		{ 0.72, { rp = 1.2, re = 2.1, ry = 0.35, lp = 1.4, le = 1.6, ly = -0.55, wy = -0.45, bd = 0.22, bf = 0.15, fl = 0.5, fr = -0.45 }, "out" },
		{ 1, {} },
	} },
	punch4 = { dur = 0.44, hit = 0.5, keys = {
		{ 0, {} },
		{ 0.3, { rp = 0.4, re = 2.0, ry = 0.2, lp = 1.25, le = 2.0, ly = -0.35, wy = -0.25, bd = 0.35, fl = 0.5, fr = -0.5 }, "out" },
		{ 0.5, { rp = 2.3, re = 1.5, ry = 0.15, lp = 1.2, le = 2.0, ly = -0.35, wy = 0.3, wx = 0.15, bd = -0.05, bf = 0.25, fl = 0.6, fr = -0.5 }, "snap" },
		{ 0.78, { rp = 2.2, re = 1.6, ry = 0.15, lp = 1.2, le = 2.0, ly = -0.35, wy = 0.28, wx = 0.12, bd = 0, bf = 0.25, fl = 0.6, fr = -0.5 }, "out" },
		{ 1, {} },
	} },
	-- a quick downward cut (gathering)
	chop = { dur = 0.36, hit = 0.45, keys = {
		{ 0, {} },
		{ 0.3, { ry = -0.3, rp = 2.5, rr = 0.2, re = 0.6, xa = 0.2, wy = -0.3, wx = 0.15, lp = 0.6, le = 1.0, bd = 0.2, fl = 0.6, fr = -0.5 }, "out" },
		{ 0.5, { ry = 0.3, rp = 0.9, rt = -0.3, re = 0.1, xa = -1.0, wy = 0.25, wx = -0.3, lp = 0.4, le = 0.8, bd = 0.4, bf = 0.25, fl = 0.8, fr = -0.6 }, "snap" },
		{ 0.75, { ry = 0.3, rp = 0.85, rt = -0.3, re = 0.15, xa = -0.9, wy = 0.2, wx = -0.25, lp = 0.4, le = 0.8, bd = 0.35, bf = 0.25, fl = 0.8, fr = -0.6 }, "out" },
		{ 1, {} },
	} },
	-- out of a run: lunge low with the blade trailing behind, then rip it up and across
	dashslash = { dur = 0.5, hit = 0.42, noIK = true, keys = {
		{ 0, {} },
		{ 0.24, { ry = -0.9, rp = 0.6, rr = 0.6, rt = -0.4, xa = -1, lp = 1.0, ly = 0.4, le = 0.5, wy = 0.45, wx = -0.3, bx = -0.4, bd = 0.45 }, "out" },
		{ 0.42, { ry = 0.86, rp = 1.79, rr = 0.28, rt = -1.23, re = 0.34, xa = -1.26, xb = 1.2, lp = 0.4, le = 0.8, wy = -0.5, bx = -0.15, bd = 0.3, bf = 0.3 }, "snap" },
		{ 0.75, { ry = 0.64, rp = 1.75, rr = 0.02, rt = -1.53, re = 0.8, xa = -0.74, xb = 1.2, ly = 0.6, lp = 0.35, lr = 0.4, le = 0.4, wy = -0.6, by = -0.18, bd = 0.25 }, "out" },
		{ 1, {} },
	} },
	-- a forward lunge, blade trailing low (Gale Dash)
	dash = { dur = 0.42, noIK = true, keys = {
		{ 0, {} },
		{ 0.18, { ry = -0.9, rp = 0.6, rr = 0.6, rt = -0.4, xa = -1, lp = 1.2, ly = 0.4, le = 0.4, wy = 0.4, wx = -0.25, bx = -0.45, bd = 0.5 }, "out" },
		{ 0.7, { ry = -1.0, rp = 0.55, rr = 0.6, rt = -0.4, xa = -1, lp = 1.1, ly = 0.4, le = 0.4, wy = 0.35, wx = -0.2, bx = -0.4, bd = 0.45 } },
		{ 1, {} },
	} },
	-- Cyclone: a coil, then three fast turns with the blade levelled out wide (one per hit), leaning
	-- into the spin, and a flourish that sweeps the blade down across the body
	cyclone = { dur = 0.95, spin = 6 * math.pi, spinFrom = 0.09, spinTo = 0.72, spinEase = "linear", noIK = true, keys = {
		{ 0, {} },
		{ 0.08, { ry = 0.9, rp = 0.5, rr = 0.3, rt = -1.2, re = 0.8, xa = -1, ly = 0.8, lp = 0.6, le = 0.8, wy = 0.8, by = 0.3, bd = 0.55 }, "out" },
		{ 0.15, { ry = -1.5, rp = 1.45, rt = 0.3, re = 0.1, xa = -1, ly = 1.4, lp = 1.3, le = 0.2, wy = -0.3, wz = 0.15, bz = -0.12, bd = 0.45 }, "snap" },
		{ 0.7, { ry = -1.45, rp = 1.35, rt = 0.3, re = 0.15, xa = -1, ly = 1.4, lp = 1.2, le = 0.25, wy = -0.35, wz = 0.18, bz = -0.14, bd = 0.5 }, "linear" },
		{ 0.82, { ry = 0.6, rp = 0.9, rr = 0.2, rt = -1.0, re = 0.4, xa = -1.2, ly = 0.5, lp = 0.5, le = 0.6, wy = 0.5, by = 0.2, bd = 0.5, bf = 0.2 }, "out" },
		{ 1, {} },
	} },
	-- Skyfall: a deep crouch, a launch with the blade thrown overhead, a tucked front flip at the top,
	-- then the dive with the blade raised in both hands and the crash down into a kneeling cut
	skyfall = { dur = 1, hit = 0.6, flip = -2 * math.pi, flipFrom = 0.17, flipTo = 0.45, keys = {
		{ 0, {} },
		{ 0.07, { ry = 0.2, rp = -0.5, rr = 0.2, re = 0.4, xa = -1, ly = 0.2, lp = -0.5, le = 0.4, wx = -0.3, bx = -0.15, bd = 0.65, fl = 0.4, fr = -0.4 }, "out" },
		{ 0.16, { ry = 0.41, rp = 2.6, rr = -0.3, rt = 0.6, re = 0.5, xa = -1.22, xb = -0.66, ly = -0.6, lp = 2.5, lr = 0.6, le = 0.4, wx = 0.3, bx = 0.12, bd = -0.2 }, "snap" },
		{ 0.3, { ry = 0.3, rp = 1.3, rr = -0.2, rt = 0.4, re = 1.7, xa = -1.2, ly = -0.5, lp = 1.3, lr = 0.5, le = 1.6, wx = -0.45, bx = -0.2, bd = -0.3 }, "smooth" },
		{ 0.48, { ry = 0.4, rp = 1.68, rr = -0.39, rt = 0.56, re = 1.64, xa = -1.18, xb = -0.68, ly = -0.72, lp = 1.49, lr = 0.73, le = 1.02, wx = 0.25, bx = 0.1 }, "out" },
		{ 0.6, { ry = 0.25, rp = 1.5, rr = -0.37, rt = -1.03, re = 0.28, xa = -1.13, xb = -0.17, ly = -0.43, lp = 0.87, lr = 0.68, le = 0.5, wx = -0.35, bx = -0.2, bd = 0.95, bf = 0.3, fl = 1.1, fr = -0.9 }, "snap" },
		{ 0.85, { ry = 0.21, rp = 1.56, rr = -0.29, rt = -1.19, re = 0.05, xa = -1.06, xb = 0.05, ly = -0.43, lp = 0.81, lr = 0.68, le = 0.55, wx = -0.32, bx = -0.18, bd = 0.85, bf = 0.3, fl = 1.1, fr = -0.9 }, "out" },
		{ 1, {} },
	} },
	-- sword arts: a two-handed overhead smash
	bonk = { dur = 0.62, hit = 0.48, keys = {
		{ 0, {} },
		{ 0.35, { ry = 0.41, rp = 1.73, rr = -0.4, rt = 0.59, re = 1.66, xa = -1.21, xb = -0.66, ly = -0.75, lp = 1.51, lr = 0.75, le = 1.04, wx = 0.22, bx = 0.08, bd = 0.15, fl = 0.5, fr = -0.4 }, "out" },
		{ 0.48, { ry = 0.26, rp = 1.5, rr = -0.38, rt = -1.03, re = 0.29, xa = -1.13, xb = -0.16, ly = -0.45, lp = 0.82, lr = 0.68, le = 0.59, wx = -0.35, bx = -0.2, bd = 0.85, bf = 0.4, fl = 1.1, fr = -0.9 }, "snap" },
		{ 0.8, { ry = 0.21, rp = 1.56, rr = -0.29, rt = -1.19, re = 0.05, xa = -1.06, xb = 0.06, ly = -0.43, lp = 0.82, lr = 0.68, le = 0.53, wx = -0.32, bx = -0.18, bd = 0.78, bf = 0.4, fl = 1.1, fr = -0.9 }, "out" },
		{ 1, {} },
	} },
	-- the blade raised high, then driven point-first into the ground
	plunge = { dur = 0.7, hit = 0.45, keys = {
		{ 0, {} },
		{ 0.3, { rp = 2.6, rt = 0.4, xa = 1.2, lp = 2.2, re = 0.3, le = 0.4, wx = 0.25, bd = -0.1 }, "out" },
		{ 0.45, { rp = 0.9, rt = 0.4, xa = 1.6, lp = 0.9, wx = -0.6, bx = -0.35, bd = 1.1, fl = 1.0, fr = -1.0 }, "snap" },
		{ 0.85, { rp = 0.85, rt = 0.4, xa = 1.6, lp = 0.85, wx = -0.55, bx = -0.32, bd = 1.0, fl = 1.0, fr = -1.0 }, "out" },
		{ 1, {} },
	} },
	-- one fast full turn with the blade held out flat
	prism = { dur = 0.55, hit = 0.5, spin = 2 * math.pi, noIK = true, keys = {
		{ 0, {} },
		{ 0.15, { ry = -1.5, rp = 1.5, rt = 0.3, xa = -1, lp = 1.2, ly = 1.3, bd = 0.4 }, "out" },
		{ 0.85, { ry = -1.5, rp = 1.5, rt = 0.3, xa = -1, lp = 1.2, ly = 1.3, bd = 0.4 }, "linear" },
		{ 1, {} },
	} },
	-- a low crouch, then a rising diagonal rip
	rift = { dur = 0.6, hit = 0.5, keys = {
		{ 0, {} },
		{ 0.3, { ry = -1.0, rp = 0.35, rr = 0.5, rt = -1.6, re = 0.6, xa = -1, wy = -0.7, lp = 0.6, ly = 0.6, le = 0.9, bd = 0.7, bx = 0.15, fl = 1.0, fr = -0.8 }, "out" },
		{ 0.5, { ry = 0.6, rp = 2.5, rr = 0.2, rt = -1.2, xa = -1.1, wy = 0.7, lp = 0.3, ly = -0.4, le = 0.3, bd = 0.1, bx = -0.2, bf = 0.5, fl = 1.2, fr = -0.8 }, "snap" },
		{ 0.8, { ry = 0.65, rp = 2.4, rr = 0.2, rt = -1.2, xa = -1.0, wy = 0.6, lp = 0.3, ly = -0.4, le = 0.3, bd = 0.1, bf = 0.5, fl = 1.2, fr = -0.8 }, "out" },
		{ 1, {} },
	} },
	-- the blade raised to the sky, then levelled at the target
	invoke = { dur = 0.9, hit = 0.62, keys = {
		{ 0, {} },
		{ 0.3, { ry = 0.45, rp = 2.42, rr = -0.15, rt = -0.08, re = 0.84, xa = -1.5, xb = -1.2, ly = 0.3, lp = 0.5, le = 0.6, wx = 0.12 }, "out" },
		{ 0.5, { ry = 0.4, rp = 2.62, rr = -0.11, rt = -0.04, re = 0.44, xa = -1.5, xb = -1.2, ly = 0.3, lp = 0.5, le = 0.6, wx = 0.15 } },
		{ 0.62, { ry = 0.2, rp = 1.41, rr = -0.08, rt = -0.51, re = 0.82, xa = -1.5, xb = -1.2, ly = 0.5, lp = 0.4, le = 0.3, wy = 0.25, wx = -0.15, bd = 0.35, bf = 0.3, fl = 0.9, fr = -0.7 }, "snap" },
		{ 0.88, { ry = 0.28, rp = 1.63, rr = -0.14, rt = -1.27, re = 0.8, xa = -1.5, xb = -1.2, ly = 0.5, lp = 0.4, le = 0.3, wy = 0.22, wx = -0.12, bd = 0.3, bf = 0.3, fl = 0.9, fr = -0.7 }, "out" },
		{ 1, {} },
	} },
}
Poses.LIB = LIB
Poses.COMBO = 4

-- Hold a combo strike's follow-through a little longer before it settles, so a chained swing starts
-- from the end of the last cut (crossfaded) instead of from rest. Times before the settle keep
-- their length in seconds; hit moves with them.
local function holdFollowThrough(pose, extra: number)
	local old = pose.dur
	local new = old + extra
	local k = old / new
	local keys = pose.keys
	for i = 1, #keys - 1 do
		keys[i][1] *= k
	end
	-- the held key keeps drifting a little (the body settling after the cut) so the hold never
	-- freezes dead still
	local prev = keys[#keys - 1]
	local drift = {}
	for f, v in prev[2] do
		drift[f] = v * 0.9
	end
	table.insert(keys, #keys, { (old + extra * 0.5) / new, drift, "smooth" })
	pose.dur = new
	pose.timeScale = k -- the spin and the trail window keep their original timing
	if pose.hit then
		pose.hit *= k
	end
end
for _, id in { "slash1", "slash2", "slash3", "dashslash" } do
	holdFollowThrough(LIB[id], 0.22)
end
for i = 1, 4 do
	local pose = LIB["punch" .. i]
	pose.fist = true
	if i < 4 then
		holdFollowThrough(pose, 0.2)
	end
end

function Poses.dodge(fwd: number, side: number)
	-- a tucked combat roll: dip, curl into a ball and tumble once along the dodge direction, then
	-- come up into a crouch. The tumble turns about the body's middle so the head clears the ground.
	local d = Vector3.new(side, 0, -fwd)
	d = if d.Magnitude > 0.1 then d.Unit else Vector3.new(0, 0, 1)
	local axis = Vector3.yAxis:Cross(d)
	local tuck = { bd = 0.55, wx = -0.75, rp = 1.5, lp = 1.5, ry = 0.35, ly = 0.35, re = 1.9, le = 1.9, kt = 1 }
	local mid = table.clone(tuck)
	mid.bd = 0.6
	return { dur = 0.5, noIK = true, flip = 2 * math.pi, flipAxis = axis, flipPivot = 1.2, flipFrom = 0.12, flipTo = 0.7, flipEase = "smooth", keys = {
		{ 0, {} },
		{ 0.14, { bd = 0.35, wx = -0.45, rp = 1.0, lp = 1.0, re = 1.3, le = 1.3, kt = 0.55 }, "out" },
		{ 0.3, tuck, "out" },
		{ 0.58, mid },
		{ 0.78, { bd = 0.2, wx = -0.25, rp = 0.6, lp = 0.6, re = 0.9, le = 0.9, kt = 0.35 }, "out" },
		{ 1, {} },
	} }
end

-- `base` (optional) fills the first and last keys: a move starts from and settles back into the
-- held stance rather than the bare rest pose.
local NONE = {}
function Poses.sample(pose, t: number, base: any?)
	local keys = pose.keys
	local n = #keys
	base = base or NONE
	local out = {}
	for i = 1, n - 1 do
		local k0, k1 = keys[i], keys[i + 1]
		if t <= k1[1] or i == n - 1 then
			local ease = EASE[k1[3] or "smooth"] or smooth
			local a = ease(math.clamp((t - k0[1]) / math.max(1e-3, k1[1] - k0[1]), 0, 1))
			local b0 = if i == 1 then base else NONE
			local b1 = if i + 1 == n then base else NONE
			for _, f in FIELDS do
				local v0, v1 = k0[2][f] or b0[f] or 0, k1[2][f] or b1[f] or 0
				out[f] = v0 + (v1 - v0) * a
			end
			break
		end
	end
	return out
end

-- R15 avatars now use AnimationConstraint joints (older rigs: Motor6D); both expose Transform.
type Joint = any
local function joint(char: Model, partName: string, name: string): Joint?
	local p = char:FindFirstChild(partName)
	local j = p and p:FindFirstChild(name)
	return if j and (j:IsA("AnimationConstraint") or j:IsA("Motor6D")) then j else nil
end
-- the joint's frames in its parts (C0/C1 for Motor6D, the attachments for AnimationConstraint)
local function frames(j: Joint): (CFrame, CFrame)
	if j:IsA("Motor6D") then
		return j.C0, j.C1
	end
	return j.Attachment0.CFrame, j.Attachment1.CFrame
end

-- Two-bone leg IK in the sagittal plane: returns hip pitch and knee bend that put the ankle at
-- `target` (in the hip joint's frame, the leg hanging along -Y).
local function solveLeg(target: Vector3, l1: number, l2: number): (number, number)
	local y, z = target.Y, target.Z
	local d = math.clamp(math.sqrt(y * y + z * z), math.abs(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
	local aim = math.atan2(-z, -y) -- 0 = straight down, + = forward
	local cosK = (l1 * l1 + l2 * l2 - d * d) / (2 * l1 * l2)
	local knee = math.pi - math.acos(math.clamp(cosK, -1, 1))
	local cosA = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
	local hip = aim + math.acos(math.clamp(cosA, -1, 1))
	return hip, knee
end

local legCache = setmetatable({}, { __mode = "k" })
local function legRig(char: Model, side: string)
	local cache = legCache[char]
	if not cache then
		cache = {}
		legCache[char] = cache
	end
	local hip = joint(char, side .. "UpperLeg", side .. "Hip")
	local knee = joint(char, side .. "LowerLeg", side .. "Knee")
	local ankle = joint(char, side .. "Foot", side .. "Ankle")
	if not hip or not knee or not ankle then
		return nil
	end
	local c = cache[side]
	if c and c.hip == hip and c.knee == knee and c.ankle == ankle then
		return c
	end
	c = { hip = hip, knee = knee, ankle = ankle }
	c.h0, c.h1 = frames(hip)
	c.k0, c.k1 = frames(knee)
	c.a0, c.a1 = frames(ankle)
	c.l1 = (c.k0.Position - c.h1.Position).Magnitude
	c.l2 = (c.a0.Position - c.k1.Position).Magnitude
	cache[side] = c
	return c
end

-- Apply sampled fields `s` at weight `w` (arms and trunk) and `legW` (legs, IK) to a character.
-- `spin` is extra root yaw. Call after the Animator has written its Transforms for this frame.
function Poses.apply(char: Model, s, w: number, legW: number, spin: number?, flip: number?, flipAxis: Vector3?, flipPivot: number?)
	local sc = char:GetScale()
	local rs, ls = joint(char, "RightUpperArm", "RightShoulder"), joint(char, "LeftUpperArm", "LeftShoulder")
	if rs then
		local cf = CFrame.Angles(0, s.ry, 0) * CFrame.Angles(s.rp, 0, s.rr) * CFrame.Angles(0, s.rt, 0)
		rs.Transform = rs.Transform:Lerp(cf, w)
	end
	local relb = joint(char, "RightLowerArm", "RightElbow")
	if relb then
		relb.Transform = relb.Transform:Lerp(CFrame.Angles(s.re, 0, 0), w)
	end
	local wrist = joint(char, "RightHand", "RightWrist")
	if wrist then
		wrist.Transform = wrist.Transform:Lerp(CFrame.Angles(s.xa, 0, s.xb), w)
	end
	-- lw (not a keyed field): how much of the left arm the pose takes (1 when missing), so a held
	-- carry can leave the off arm to the walk and run cycle
	local lw = w * (if s.lw == nil then 1 else s.lw)
	if ls then
		local cf = CFrame.Angles(0, s.ly, 0) * CFrame.Angles(s.lp, 0, s.lr)
		ls.Transform = ls.Transform:Lerp(cf, lw)
	end
	local lelb = joint(char, "LeftLowerArm", "LeftElbow")
	if lelb then
		lelb.Transform = lelb.Transform:Lerp(CFrame.Angles(s.le, 0, 0), lw)
	end
	local waist = joint(char, "UpperTorso", "Waist")
	if waist then
		waist.Transform *= CFrame.Angles(s.wx * w, s.wy * w, s.wz * w)
	end
	-- the head turns back against the trunk so the eyes stay on the target
	local neck = joint(char, "Head", "Neck")
	if neck then
		neck.Transform *= CFrame.Angles(-(s.wx + s.bx) * 0.6 * w, -(s.wy + s.by) * 0.7 * w, -s.bz * 0.5 * w)
	end
	local root = joint(char, "LowerTorso", "Root")
	if not root then
		return
	end
	local rootT
	if flipAxis and flip and flip ~= 0 then
		local pivot = Vector3.new(0, (flipPivot or 0) * sc, 0)
		rootT = CFrame.new(s.bs * sc * w, -s.bd * sc * w, -s.bf * sc * w)
			* CFrame.new(pivot) * CFrame.fromAxisAngle(flipAxis, flip) * CFrame.new(-pivot)
			* CFrame.Angles(s.bx * w, (s.by * w) + (spin or 0), s.bz * w)
	else
		rootT = CFrame.new(s.bs * sc * w, -s.bd * sc * w, -s.bf * sc * w) * CFrame.Angles(s.bx * w + (flip or 0), (s.by * w) + (spin or 0), s.bz * w)
	end
	root.Transform = rootT * root.Transform
	-- kt: tuck the legs up (only where the IK isn't placing the feet)
	local kt = (s.kt or 0) * w
	if kt > 0.001 and legW <= 0.001 then
		for _, side in { "Left", "Right" } do
			local hip = joint(char, side .. "UpperLeg", side .. "Hip")
			local knee = joint(char, side .. "LowerLeg", side .. "Knee")
			if hip then
				hip.Transform = hip.Transform:Lerp(CFrame.Angles(1.75, 0, (if side == "Left" then -0.12 else 0.12)), kt)
			end
			if knee then
				knee.Transform = knee.Transform:Lerp(CFrame.Angles(-2.1, 0, 0), kt)
			end
		end
	end
	if legW <= 0.001 then
		return
	end
	-- Legs: keep each ankle where it stands at rest (plus the stance offset), in the root part's
	-- frame, and solve hip and knee to reach it.
	local r0, r1 = frames(root)
	local lowerT = r0 * root.Transform * r1:Inverse() -- lower torso in root-part space
	for _, side in { "Left", "Right" } do
		local leg = legRig(char, side)
		if leg then
			local hipFrame = lowerT * leg.h0 -- hip joint frame in root-part space
			-- rest ankle position in root-part space (no transforms)
			local rest = r0 * r1:Inverse() * leg.h0 * leg.h1:Inverse() * leg.k0 * leg.k1:Inverse() * leg.a0
			local fwd = (if side == "Left" then s.fl else s.fr) * sc
			local target = hipFrame:PointToObjectSpace(rest.Position + Vector3.new(0, 0, -fwd))
			local hp, kb = solveLeg(target, leg.l1, leg.l2)
			-- a little splay keeps the knees from crossing in deep stances
			local splay = (if side == "Left" then -1 else 1) * math.min(0.12, kb * 0.08)
			local hipT = CFrame.Angles(hp, 0, splay)
			leg.hip.Transform = leg.hip.Transform:Lerp(hipT, legW)
			leg.knee.Transform = leg.knee.Transform:Lerp(CFrame.Angles(-kb, 0, 0), legW)
			-- foot flat: undo the pitch the chain above put on it
			local shin = hipFrame * hipT * leg.h1:Inverse() * leg.k0 * CFrame.Angles(-kb, 0, 0) * leg.k1:Inverse()
			local footRot = (shin * leg.a0).Rotation:Inverse() * rest.Rotation
			leg.ankle.Transform = leg.ankle.Transform:Lerp(footRot, legW)
		end
	end
end

-- Clip playback --------------------------------------------------------------------------------
-- The swing trail shows only through the cut itself (from just before `hit` to just after), and
-- onHit fires once when a clip passes its hit moment, so sounds, step-ins and impact effects land
-- with the blade even through hit-stop.
local clips: { [Model]: any } = {}
-- Held poses under the clips (the client sets them: the sword carried behind you, the fighting
-- stance near monsters): char -> { s = fields (+ lw), w = weight, legW = leg IK weight }. A clip
-- blends over its character's rest pose and settles back into it.
local rest: { [Model]: any } = setmetatable({}, { __mode = "k" })
Poses.rest = rest
local function overRest(r, s, w: number, legW: number)
	local rw = r.w
	local w2 = rw + (1 - rw) * w
	if w2 < 1e-4 then
		return s, w, legW
	end
	local out = {}
	for _, f in FIELDS do
		out[f] = ((r.s[f] or 0) * rw * (1 - w) + s[f] * w) / w2
	end
	local rlw = if r.s.lw == nil then 1 else r.s.lw
	out.lw = (rlw * rw * (1 - w) + w) / w2
	return out, w2, math.max(legW, r.legW * (1 - w))
end
local CROSSFADE = 0.09 -- seconds to blend from one clip into the next
Poses.clips = clips
Poses.onTrail = nil :: ((Model, boolean) -> ())?
Poses.onHit = nil :: ((Model, any) -> ())?

local function setTrail(char: Model, clip, on: boolean)
	if clip.trail ~= on then
		clip.trail = on
		if Poses.onTrail then
			Poses.onTrail(char, on)
		end
	end
end

function Poses.play(char: Model?, pose)
	if not char or not pose then
		return
	end
	local old = clips[char]
	if old and old.trail and Poses.onTrail then
		Poses.onTrail(char, false)
	end
	-- crossfade from whatever the last clip was showing, so moves flow into each other
	local from = if old and old.last then { s = old.last, w = old.lastW, legW = old.lastLegW, spin = (old.lastSpin + math.pi) % (2 * math.pi) - math.pi } else nil
	clips[char] = { pose = pose, t = 0, trail = false, hitDone = pose.hit == nil, from = from }
end

function Poses.playing(char: Model?): boolean
	return char ~= nil and clips[char] ~= nil
end

-- `frozen(char)` returns true while the character is held in hit-stop.
function Poses.step(dt: number, frozen: (Model) -> boolean)
	local posed = {}
	for char, clip in clips do
		if not frozen(char) then
			clip.t += dt
		end
		local pose = clip.pose
		local t = clip.t / pose.dur
		if t >= 1 or not char.Parent then
			clips[char] = nil
			if char.Parent then
				setTrail(char, clip, false)
			end
			continue
		end
		local hit = pose.hit
		local ts = pose.timeScale or 1
		setTrail(char, clip, if hit then t >= hit - 0.16 * ts and t <= hit + 0.2 * ts else t < 0.85)
		if not clip.hitDone and t >= hit then
			clip.hitDone = true
			if Poses.onHit then
				task.spawn(Poses.onHit, char, pose)
			end
		end
		local r = rest[char]
		local held = r and r.w > 0.001
		local s = Poses.sample(pose, t, if held then r.s else nil)
		local from = clip.from
		local fade = if from then smooth(clip.t / CROSSFADE) else 1
		local w = (if from then 1 else smooth(clip.t / 0.06)) * smooth((pose.dur - clip.t) / 0.14)
		local legW = 0
		if not pose.noIK then
			local hum = char:FindFirstChildOfClass("Humanoid")
			if hum and hum.FloorMaterial ~= Enum.Material.Air then
				-- the legs follow the stance only while standing still; walking keeps its stride
				local speed = hum.MoveDirection.Magnitude
				legW = w * (1 - math.clamp(speed, 0, 1) * 0.85)
			end
		end
		if from and fade < 1 then
			for _, f in FIELDS do
				local a = from.s[f] or 0
				s[f] = a + (s[f] - a) * fade
			end
			w = from.w + (w - from.w) * fade
			legW = from.legW + (legW - from.legW) * fade
		elseif from then
			clip.from = nil
		end
		local spin = 0
		if pose.spin then
			local a, b = pose.spinFrom or 0.15, pose.spinTo or 0.75
			spin = pose.spin * EASE[pose.spinEase or "out"](math.clamp((t / ts - a) / (b - a), 0, 1))
		end
		local flip = 0
		if pose.flip then
			local a, b = pose.flipFrom or 0.2, pose.flipTo or 0.5
			flip = pose.flip * EASE[pose.flipEase or "smooth"](math.clamp((t / ts - a) / (b - a), 0, 1))
		end
		if from and fade < 1 then
			spin = from.spin + (spin - from.spin) * fade
		end
		clip.last, clip.lastW, clip.lastLegW, clip.lastSpin = s, w, legW, spin
		if held then
			s, w, legW = overRest(r, s, w, legW)
		end
		Poses.apply(char, s, w, legW, spin, flip, pose.flipAxis, pose.flipPivot)
		posed[char] = true
	end
	-- held poses for characters with no clip running (including one that just ended)
	for char, r in rest do
		if not posed[char] and char.Parent and r.w > 0.001 then
			Poses.apply(char, r.s, r.w, r.legW, 0)
		end
	end
end

return Poses
