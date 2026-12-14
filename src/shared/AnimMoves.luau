-- AnimMoves: the data of Nimbara's keyframed combat moves (see AnimLib for the key format and the
-- channels). Arm poses are authored from targets: where the hand is and where the blade points,
-- solved into joint angles, then tuned by eye.
local AnimMoves = {}

---------------------------------------------------------------------------------------------------
-- Poses shared by the moves
local GUARD = {
	Wy = -26, Wp = 4, Rdy = -0.24, Np = -3, Ny = 20,
	RAy = 29, RAp = 40, RAr = -12, RAt = -23, REb = 86, RHp = -92, RHr = -23,
	LAy = 23, LAp = 52, LEb = 80,
	LFf = 0.6, RFf = -0.5,
}
AnimMoves.GUARD = GUARD

local function with(base, over)
	local t = table.clone(base)
	for k, v in over do
		t[k] = v
	end
	return t
end
AnimMoves.with = with

---------------------------------------------------------------------------------------------------
-- The moves
local MOVES = {}
AnimMoves.MOVES = MOVES

-- 1: a diagonal cut from high over the right shoulder down through the target to the lower left.
-- Coil (hips and shoulders wind right, blade cocked behind the head, weight back), then the hips
-- lead, the shoulders follow, the arm whips and the wrist snaps last; the front foot steps in, the
-- body overshoots past the line of the cut and settles back while the off arm counters.
MOVES.slash1 = { dur = 0.64, hit = 0.139, trail = { 0.085, 0.23 }, base = GUARD, keys = {
	{ t = 0 },
	-- anticipation: blade lifts and cocks back over the right shoulder, body coils
	{ t = 0.06, e = "out",
		Wy = -40, Ry = -10, Rp = 2, Rdy = -0.28, Ny = 30, Np = 4,
		RAp = 95, RAy = 60, RAr = 0, RAt = 3, REb = 100, RHp = -50, RHr = 2,
		LAp = 30, LAy = 30, LEb = 50, LFf = 0.5, RFf = -0.6 },
	-- a held beat at the top: the coil tightens a little more, then everything lets go
	{ t = 0.098, e = "out",
		Wy = -50, Ry = -15, Rp = 6, Rdy = -0.31, Ny = 34,
		RAp = 136, RAy = 56, RAr = 0, RAt = 13, REb = 61, RHp = -1, RHr = 15,
		LAp = 25, LAy = 35 },
	-- strike: whip across the body
	{ t = 0.139, e = "whip",
		Wy = 15, Ry = 6, Rp = 14, Rdz = 0.25, Rdy = -0.36, Ny = -10,
		RAp = 81, RAy = 79, RAr = -22, RAt = -20, REb = 117, RHp = -42, RHr = -90,
		LAp = 20, LAy = -10, LAr = 25, LEb = 40, LFf = 0.95, RFf = -0.7 },
	-- follow-through and overshoot
	{ t = 0.17, e = "out",
		Wy = 40, Ry = 14, Rp = 18, Rdz = 0.38, Rdy = -0.42, Ny = -20,
		RAp = 55, RAy = 84, RAr = -27, RAt = -41, REb = 84, RHp = -28, RHr = -79,
		LAp = 18, LAy = -25, LAr = 35, LEb = 35 },
	{ t = 0.24, e = "out", Wy = 34, Rp = 15, Rdy = -0.4, Ny = -14,
		RAp = 53, RAy = 87, RAr = -27, RAt = -38, REb = 92, RHp = -28, RHr = -74 },
	{ t = 0.42, e = "smooth", Wy = 28, Rp = 12, Rdy = -0.36, Ny = -6,
		RAp = 51, RAy = 87, RAr = -25, RAt = -38, REb = 100, RHp = -31, RHr = -79 },
	{ t = 0.64, e = "smooth" },
} }

return AnimMoves
