-- Moonveil, scaled (task 019 phase 4 pilot): the full island built by IslandGen at scale 2.5 (~750 studs across).
-- Island-local studs before scaling (x 2.5 for positions, x 1.58 for heights). Districts:
--   west: arrival plateau        centre: blossom meadow and the stream (two bridges)
--   north-west: spring mesa      north-east: moon hill with the shrine on top
--   south-west: rice terraces    south-east: lotus lake       east: wolf meadow (Petalwolf pack)
return {
	scale = 2.5,
	origin = Vector3.new(1480, 185, 1000),
	radius = 150,
	seed = 23,
	under = 90,
	wobble = 0.16,
	hills = {
		{ 78, -58, 58, 20 }, -- moon hill
		{ -112, 10, 40, 6 }, -- arrival plateau
		{ 40, 112, 34, 5 },
		{ 118, 10, 30, 4 },
		{ -10, -40, 30, 3 },
	},
	shelves = {
		{ -50, -100, 32, 16, 8 }, -- spring mesa (25 studs high; a graded ramp climbs its east side)
	},
	terraces = {
		{ -70, 78, 46, 18, 6 }, -- rice terraces
	},
	flats = {
		{ -112, 10, 13 }, -- arrival circle (world studs)
		{ 78, -58, 16 }, -- moon shrine on the hilltop
		{ 104, 22, 18 }, -- wolf meadow den
	},
	zones = {
		{ -18, 22, 46, "Blossom" },
		{ 44, -8, 24, "Blossom" },
		{ -40, -62, 30, "Lush" },
		{ 92, 70, 26, "Lush" },
	},
	streams = {
		{ width = 10, depth = 3.6, level = -1.6, points = { { -37, -64 }, { -30, -52 }, { -10, -24 }, { 0, 0 }, { 8, 24 }, { 28, 52 }, { 52, 72 } } },
	},
	pools = {
		{ -44, -83, 9, 3, "top" }, -- spring pool on the mesa top, near its north-east lip (the waterfall spills from it)
		{ -37, -64, 7, 2.6 }, -- plunge pool where the waterfall lands
		{ 70, 84, 24, 5 }, -- lotus lake
	},
	paths = {
		{ width = 8, points = { { -112, 10 }, { -84, 8 }, { -56, 12 }, { -26, 8 }, { -6, 2 }, { 10, -4 }, { 34, -22 }, { 56, -40 }, { 78, -58 } } },
		{ width = 6, points = { { -56, 12 }, { -62, 40 }, { -70, 62 } } }, -- to the terraces
		{ width = 6, points = { { 10, -4 }, { 30, 22 }, { 44, 46 }, { 50, 60 } } }, -- to the lotus lake
		{ width = 5, kind = "dirt", points = { { 34, -22 }, { 70, 0 }, { 104, 22 } } }, -- to the wolf meadow
		{ width = 5, kind = "dirt", points = { { -26, 8 }, { -24, -30 }, { -16, -56 }, { -14, -72 } } }, -- to the mesa foot
		{ width = 6, kind = "dirt", grade = true, points = { { -14, -72 }, { -18, -92 }, { -28, -106 } } }, -- ramp up the mesa
	},
	-- dressing (IslandDress), island-local before scaling
	arrival = { -112, 10 },
	shrine = { 78, -58 },
	shrineFace = { 56, -40 },
	-- waterfall: from the spring pool's lip on the mesa edge down to the plunge pool
	waterfall = { from = { -44, -83 }, to = { -37, -64 }, width = 14 }, -- the lip is found along this line
	-- bridges are found by IslandDress wherever a stone path crosses a stream
	wolfMeadow = { 104, 22, 30 },
	groves = {
		-- x, z, r, min spacing (world studs), max trees
		{ -95, -55, 40, 38, 7 },
		{ -10, -95, 30, 38, 5 },
		{ 120, -40, 26, 38, 4 },
		{ -118, 70, 28, 38, 4 },
		{ 20, 120, 30, 38, 5 },
		{ 110, 80, 26, 38, 4 },
		{ 30, -10, 30, 40, 3 },
		{ -20, 24, 40, 40, 6, blossom = true }, -- blossom groves: the same kept trees in spring pink
		{ 44, -8, 20, 40, 2, blossom = true },
	},
	meadows = { { -18, 22, 46 }, { 44, -8, 24 }, { 0, 70, 30 }, { -90, -10, 30 } }, -- flowers and grass tufts
	rockBands = { { -50, -100, 40 }, { 78, -58, 64 }, { 0, 0, 150 } },
}
