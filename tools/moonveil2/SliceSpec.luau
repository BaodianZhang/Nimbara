-- The Moonveil slice (task 019, phase 2): a ~300-stud glade, built by IslandGen at scale 1.
-- Island-local studs. Layout: arrival circle in the west, a path over the stream bridge to the shrine
-- hill in the east, a rock mesa with the stream's spring in the north, the Petalwolf meadow in the south-east.
return {
	radius = 150,
	seed = 19,
	under = 85,
	wobble = 0.14,
	hills = {
		{ 70, -50, 55, 11 }, -- shrine hill
		{ -105, -25, 45, 7 },
		{ 55, 95, 40, 5 },
		{ -70, 95, 35, 4 },
	},
	shelves = {
		{ -40, -95, 38, 22, 9 }, -- the mesa
	},
	flats = {
		{ -95, 40, 13 }, -- arrival circle
		{ 72, -52, 15 }, -- shrine
	},
	stream = {
		width = 9,
		depth = 3.5,
		level = -1.4,
		points = { { -32, -58 }, { -14, -32 }, { 0, -6 }, { 4, 12 }, { 16, 42 }, { 30, 70 } },
	},
	pools = {
		{ -34, -62, 11, 3 }, -- spring at the mesa's foot
		{ 34, 80, 17, 4.5 },
	},
	paths = {
		{ width = 7, points = { { -95, 40 }, { -66, 30 }, { -34, 14 }, { -10, 6 }, { 14, 0 }, { 40, -20 }, { 62, -42 }, { 72, -52 } } },
		{ width = 5, points = { { 14, 0 }, { 46, 22 }, { 80, 44 } } },
	},
	-- placements used by the slice builder (not terrain)
	origin = Vector3.new(1480, 185, 1000),
	bridge = { from = { -14, 7 }, to = { 13, 1 } },
	arrival = { -95, 40 },
	shrine = { 72, -52 },
	wolfMeadow = { 82, 46, 26 },
	trees = {
		{ -120, -60 }, { -78, -55 }, { -52, -20 }, { -12, -110 }, { -60, -118 }, { 10, -78 },
		{ 104, -12 }, { 40, -92 }, { 110, -70 }, { -118, 72 }, { -40, 70 }, { -20, 118 },
		{ 110, 60 }, { 70, 118 },
	},
	-- kept Outcrop rocks: x, z, fraction of height sunk into the ground
	rocks = {
		{ -16, -70, 0.3 }, { -62, -66, 0.35 }, { -8, -100, 0.25 }, { -78, -100, 0.3 },
		{ 18, 66, 0.3 }, { 52, 82, 0.35 }, { 22, 96, 0.3 },
		{ -128, 10, 0.3 }, { 128, 20, 0.3 }, { 96, -100, 0.3 }, { -100, -82, 0.3 }, { 0, 132, 0.3 },
		{ 98, 32, 0.25 }, { 60, 60, 0.3 },
	},
}
