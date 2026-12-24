# Moonveil map patches: what was done and how

Written for Codex (and anyone else editing Moonveil), so the patches can be built on without undoing them.
Coordinates are relative to the island origin (1480, 184.954, -990.5). Every moved object carries an attribute naming
where it came from. Upload ids and install notes are in `UPLOADED.md`.

## 1. Holes in the ground (`Fix-Moonveil-Ground.luau`, commit d68a7c7)

- **Method, a ground map:** a ray straight down every 8 studs across the island, against the island's solid parts only.
- **What counts as a hole:** a cell where the ray finds nothing, but only if there is ground within 14 cells in all four
  directions. That keeps the real island edge from ever being filled.
- **The fill:** each hole gets an invisible, collidable floor at the lowest ground within 3 cells, minus half a stud, so
  it never sticks up out of a stream bed. Neighbouring cells at the same height are merged into `Bed` strips in
  `MoonveilSanctuary.Safety`; these are the 51 strips with Size.Z 10.
- **Streams:** `StreamBed` strips follow the water surface 2.5 studs under it, all the way downhill.
- **Also in that pass:**
  - an invisible rim wall (`Safety.Rim`) that follows the island's outline
  - slopes over 46° can't be walked up
  - a wedged player is put back on the last solid ground (`MoonveilSafety` client)
  - floating grass was laid onto the slope under it
- **Why invisible parts instead of editing the mesh:** the art stays exactly as it is, and each patch can be found and
  removed on its own.

## 2. Grotto hole (`Fill-Grotto-Hole.luau`)

The Shardbat hovered on the hilltop because the grotto floor had a hole all the way down to the cliff base.

- **Fill:** within 48 studs of the roost, every 4×4 cell with no floor got Terrain Slate up to the median height of the
  floor around it. That was 87 cells; a rescan found 0 left.
- **Ground lookups:** `MoonveilGround` and `MoonveilWildlife` now include Terrain and ignore water. Before that change,
  sea water 150 studs below was being read as ground.

## 3. Collision for Codex's new rocks (`Safety.LivingRock`)

Foam, Brook0 and Brook1 are client-only art.

- **Method:** invisible server copies of their rock layers (Shale, Wet, Ash, Slate, Cliff): 15 parts, with
  PreciseConvexDecomposition and CanQuery on, so monster navigation and ground lookups see them.
- **Checks:**
  - **Height:** paired down-rays, one with the copies and one without, on a 4-stud grid. The brook rocks sit at or below
    the old ground; the falls rocks rise up to 77 studs over the lake, which is the cliff and ledges.
  - **Overlaps:** checked with `GetPartsInPart`, which uses the real collision shape. `GetPartBoundsInBox` only checks
    bounding boxes, and it gave false "blocked" results on the bridges.
  - **Walk tests:** `Humanoid:MoveTo` along Layout.currents, the pool and both bridges, each run with the rocks on and
    then off. The only stuck points are the steep spring at the head of Brook0, and they're identical with the rocks off.

## 4. Lagoon swimming (commit 0d08dcc)

- **Open water:** 4-stud cells where a ray hits the Lake mesh and nothing solid stands above the surface. That gave
  7772 cells.
- **The water:** Terrain Water in those cells from -14 up to -0.9, just under the painted Lake surface at -0.58, so the
  two surfaces don't flicker against each other. Neighbouring cells are merged along X into 171 fills.
- **The floor:** the Lake mesh has its own floor 8 to 12 studs down. So the 123 lake `Bed` strips (Size.Z 6) were lowered
  from -3.57 to -13.5, where they only catch holes in the mesh floor (attribute `LoweredFor`).
- **Monsters:** in MobNav, a monster won't step into water deeper than 3.5 studs, unless it's already in it, so it can
  climb out.
- **Underwater view:** the `MoonveilUnderwater` client adds a local teal tint and light blur only while the camera is
  under that water. Global lighting and WaterColor are unchanged.
- **A slip, fixed:** the first pass also lowered the 51 hole strips. Each was put back by re-running its original rule
  (lowest ground within 3 cells, minus half a stud). Their old heights weren't recorded, so treat them as recomputed,
  not restored byte for byte.

## 5. Placement fixes (from Codex's SpawnAudit)

- **Gardenback:** its home is the template `ServerStorage.MoonveilCast.Gardenback`, so the template moved, not the skin.
  It now stands at Codex's clear site (63.8, 11.3, 192.5), on the ground measured there (attribute `MovedFrom`).
- **CherryWood2Grove_470, 471 and 472:** moved 8 studs directly away from the Drake's bed, then lowered back to the same
  root depth they had before. A `GetPartsInPart` check against the Drake skin in its sleep pose finds 0 overlaps
  (attribute `NudgedFrom`).
- **T4_11:** it stands on a slope (the ground drops 1.0 to 6.8 across it). It was lowered 1.5 studs together with its
  entry in MoonveilArt.Layout and LivingKit.Layout, so the island tree and Codex's Grove overlay stay matched (attribute
  `LoweredBy`).
- **Atelier:**
  - the waterwheel moved -7 X and -0.8 Y so it hangs in the stream (it dips about 1 stud into the water)
  - CherryWood520 moved +7 X out of the garden wall

## 6. Floor everywhere and recovery (task 009)

- **Mesh skins (`SkinMesh.luau`):** Highland's precise collision drops whole areas of its own surface. The tool reads each
  Highland tile's triangles with EditableMesh and tests 7 points on every triangle (centre, near each corner and edge
  middle) with rays. Where the real collision doesn't hold a point, it lays an invisible 2-stud wedge pair under that
  triangle. Lake bed under deep water and faces hidden under other ground are skipped. Result: `Safety.Skin_<tile>`,
  13,026 wedges, most on Highland00_280 (5,294) and Highland95_280 (3,086). CanCollide and CanQuery on, CanTouch off.
  `tools/inspector/MeshProbe.luau` is the small triangle lookup it uses (a checker only, not an inspector).
- **Cracks (`Seal-Notches.luau`):** 33 small blocks fill 2-stud gaps the skins left between tiles; each block's top sits
  at its lowest neighbour's ground.
- **Notches:** where the rim art has gaps over the void, 809 invisible 2.2-stud columns (`Safety.Notches`, attribute
  `Notch`) stand on void cells within 4 studs of walkable ground, inside the Rim polygon only.
- **Recovery:** `MoonveilSafety.client` puts a player who falls, gets wedged or keeps pushing into nothing back on the
  last safe spot they stood on, then the arrival spot, then `MoonveilSafePoint`. Teleports are detected and never count
  as falls. The server (`Moonveil.guardFalls`) is the backstop 65 studs under the island: it asks the area to stream in,
  then puts the player on their last safe floor. Main's cloud-sea check skips players Moonveil covers, so a fall no
  longer sends anyone home. Crossings also stream the far side in before moving the player.
- **Checks run:** Codex's Recheck after the skins: 184 S, 94 V (V = rim notches with no art, now walled). 18,011 dense
  seam rays, 0 misses. Drops onto every former hole land standing. Fall, push, swim, respawn and server-only rescue
  playtests all passed.

## 7. Codex InspectorV3 follow-up (tasks 009, 010, 017)

- **Cliff edges over the sea (`Seal-Edges.luau`, replaces the notch pass of `Seal-Notches.luau`):** Codex's six
  reachable drops (#22, #233, #297, #299, #302, #303) were cliff edges inside the Rim with sea below. The whole
  island inside the Rim outline is now surveyed (4 studs, then 2 around open-sky edges). Every open-sky cell
  with any solid surface within 4 studs (steep faces too) gets a wall from 6 below the lowest of them to 12
  above the highest ground within 12 studs. Runs are merged: 3,496 cells in 2,241 parts. Same folder and
  part names as before (`Safety.Notches`, `NotchWall`).
- **Cliff tops into dead ends (`Seal-Cliffs.luau`):** where walkable ground is more than 10 studs above a
  neighbour that is within 6 studs of open sky, the lower cell gets a wall up to 12 above the cliff top
  (165 columns, attribute `Kind = "Cliff"`). Before this, players slid down onto steep rock beside the edge
  walls, wedged and were rescued, again and again.
- **Floating floors (`Trim-Beds.luau`):** 1,417 two-stud cells of the old Bed / StreamBed floors had open sky
  above, no art within 4 studs and no water (#233 landed on one, 18 studs down, standing on air). 162 beds
  were rebuilt without them (599 parts). The originals are in `ServerStorage.NimbaraDev.TrimmedBeds`.
- **Sword at the rim (010):** `Combat.onMoonveil` now uses Codex's BoundaryCandidate polygon (the Rim's centre
  line). The old nearest-segment test fell 6-29 studs short at all 35 flagged spots. The bearing test is kept
  as the fallback if fewer than 90 Rim parts are found.
- **First arrival (MoonveilSafety):** coming into range with no previous position (the first trip from another
  island, a new character) now counts as a teleport, so the ground-loading hold and the arrival rescue spot
  apply to it too.
- **Tree trunk pilot (017, `Safety.TreePilot`):** Codex's draft boxes for T2_13, T3_01 and T3_02 were installed
  and walked. They barely changed walk-through depth (T3_02 average 6.5 to 5.4 studs past the bark), because the
  visible trunks are 8+ studs across and the boxes 2.8-5.4. Each pilot tree now has an invisible copy of its
  bark mesh with PreciseConvexDecomposition (`BarkCollider`; invisible so the camera doesn't pop in under
  canopies). T3_02 average 1.3, T3_01 -0.7 (stops before the bark). Known gaps: a few directions still reach
  4-5 studs in where the convex shape has holes, and one root crotch on T3_02 snags sideways movement.
  T2_07 and T1_05 (Petalwolf and Rootwarden areas) have colliders too, for monster tests. The draft boxes are
  kept, switched off. Monster ground lookups skip `TreePilot`. CollisionFidelity can only be set in Edit.
- **Cost measured (Studio, one machine):** with skins 0.29 ms client physics step, without 0.18; physics memory
  tag +0.7 MB; frame time unchanged (Studio's 15 fps unfocused cap). Island collidable parts 16,381 to 18,420.

## 8. The thin dark wall (task 012, pilot)

- **What it is:** the tall dark surface in Codex's Wall-reference.png matches the Chimes sets (five of them:
  `Chimes_Jade_1160`, `_1211`, `_1262`, `_1303`, `_1399`). The Jade part is a crescent arch about 40 studs tall,
  dark GardenJade (17, 81, 98), with Gold edge trims and hanging chime tubes. Its mesh is closed and about 5
  studs thick (median), with only pinpoint openings at the two tips (32 open edges, rings about 0.1 studs
  across). It is single-sided, and it and its trims had CanCollide off. Players walked straight through it
  (4 of 8 approach directions, 44 studs end to end), and the camera could enter it, where the culled back faces
  make the arch look like a hollow, paper-thin sheet.
- **Pilot repair, `Chimes_Jade_1262` and `Chimes_Gold_1263` only:** PreciseConvexDecomposition collision,
  CanCollide and CanQuery on (attribute `WallPilot` records the old values). Walking at it from 8 directions:
  no pass-through; where the crescent's low tip meets the ground the player steps onto the Gold trim and
  stands on visible art. Being solid and opaque, it should also stop the camera at its surface instead of
  letting it inside; that is not checked by eye yet (Studio's 3D view renders blank here).
- **Not done yet:** the other four Chimes sets, pending Codex's check of the pilot.

## 9. Ground collision tiles (all 12 Highland sections)

- **Why:** each Highland mesh is one 13,300-triangle MeshPart. Roblox built its collision as a convex approximation
  that sat above the grass over much of the island (6-stud grid, true surface from EditableMesh: 19,183 of 49k points
  floated 1-8+ studs). The skins (section 7) only patched spots with no collision at all.
- **Fix:** `tools/moonveil/tiles/` cuts each section's real triangles into 16-stud tiles, extrudes each patch 3 studs
  down into a closed slab, and writes one GLB per section (`extract_all.py`, `mktiles.py NAME 16 3 OUT`). Tiles where
  walkable ground was more than 0.5 studs off were re-cut at 8 studs (`refine.py`, list in `bad.txt`). Installed as
  invisible, anchored, CanTouch-off PreciseConvexDecomposition MeshParts in `Safety.GroundTiles_<Section>` (names
  `GT_Txx_yy`, refined `GT_Txx_yy_Sab`). Placement: tile CFrame = Highland.CFrame * (-cx, cy, -cz) of the tile's
  centre in the section's GLB frame. Asset ids in UPLOADED.md.
- **Switched over:** all 12 Highland meshes CanCollide off (CanQuery kept; attributes `OrigCanCollide`,
  `OrigCanQuery`). The 13,026 skin wedges were all at or below the tiles (3000/3000 samples) and moved to
  `ServerStorage.MoonveilSkinRollback`. Replaced 16-stud parents are in `ServerStorage.GroundTilesReplaced`.
  Rollback: Highland CanCollide = OrigCanCollide, skins back to Safety, delete the GroundTiles folders.
- **Measured:** walkable ground within 0.25 studs of the art: 96.3-98.4% per section (was 8.4% on the pilot section);
  p99 0.29-0.41; whole island on a 4-stud grid: 170 tile points float more than 0.5, 1 sinks, 1 has no floor (rim
  edge at 1396, -306). Collidable parts on the island 26,639 to 15,567. Same-session A/B: server physics step
  0.067 to 0.040 ms, memory unchanged.
- **Played:** 6 radial walking routes across every section (38.9k grounded samples, 0 falls), 60 real dashes and
  jump-dashes (0 trips), integrated with Codex's spawning and Armed changes (36/36 random spots armed).
- **Still open:** Outcrop rocks (890 collidable, 888 unique meshes, Default fidelity) stand up to 5 studs above
  their art on walkable tops at p99. Precise decomposition barely helps (tried and reverted). The seam along
  z = -990 sits in a valley where feet rest on both slopes.

## 10. Chimes walls, all five sets (task 012)

- After Codex's review of the pilot, the other four sets (`Chimes_Jade/Gold` 1160/1161, 1211/1212, 1303/1304,
  1399/1400) got the same treatment: PreciseConvexDecomposition, CanCollide and CanQuery on, attribute `WallPilot`.
- **Measured:** the five sets share one shape; 0 of 362 two-sided rays leak through the collision.
- **Camera:** with the arch behind the player (set 1303, 5 yaws) the camera pulls in to 6.7-10.8 studs and stays in
  front of the wall instead of entering it.

## 11. Tree trunks (task 017)

- **Why:** the old `TreePilot.BarkColliders` were coarse and bridged the crotch of T3_02 (a 5-stud invisible ledge
  you snagged on) while letting you clip into other trunks.
- **Fix:** `tools/moonveil/bark/` extracts all 88 bark meshes (`extract_bark.py`, node rotation and scale applied;
  sizes match Studio within 0.0005) and cuts a shell of closed cells around each trunk (`barkshell2.py`: 3-stud
  cells low, 6-stud cells above, cut at min(max(H*0.6, 8), 24) studs, 1.2-stud inward extrusion). 6,136 cells on 83
  trees, uploaded in four groups and installed in `Safety.TreePilot.TreeBark/<Bark>/BC_*` (under TreePilot so monster
  floor lookups ignore them). Old BarkColliders off (attribute `PilotWasOn`). Rollback: delete TreeBark and turn the
  PilotWasOn colliders back on.
- **Measured:** T3_02 crotch bridge 5.0 to 0 studs; 100% of lower trunk vertices are inside cells on all 83 trees.
- **Played:** sample 234 (NotchWall): walk x3 and real dash x3 stop at the wall, 0 drops. Walking at the real trunk of
  the 7 widest trees (T4_02/03/07/09/13/21, T1_03) stops the player 2.3-10 studs from the trunk centre, 0 trips. (An
  earlier test aimed at each tree's bounding-box centre, which on the leaning T4 trees is 6-8 studs off the trunk.)
- **Still open:** branches above the cut height are not solid (by design, to avoid snags).

## 12. Monster animation (task 013, `src/client/MobFx.luau`)

- Petalwolf pilot: planted paws (direction-aimed leg solver, paw slide 0.31 studs), weight shift, jaw and claw smears.
- Fix: a monster that streamed in root-first cached an empty joint list and stayed frozen forever. `animOf` now
  rescans the root's Motor6Ds once a second while its child count changes. After the fix 3/3 wolves animate every
  frame; still-frame paw gap median 0.10 studs.
- `SlashMesh.luau`: a smear whose attachment lost its parent now ends instead of erroring.

## 13. Codex IndependentQA follow-up (2026-12-16)

Codex's IndependentQA snapshot (15 Dec) predates sections 9 and 11. Rechecked on the current map:
- **TreeRoutes.csv:** all 5 lines walked both ways (10 walks). 9 stop at the trunk; T2_08 line 3 slides round the
  leaning trunk's edge (collision within 0.02-0.3 studs of the bark along it). No walk-through.
- **Paths.csv partial starts:** of 7 failed routes, 3 end on rock tops 13-18 studs up, 2 cross water (forbidden by
  the path costs), 1 is blocked by a pipe prop for the radius-3 Rootwarden. Open: Mantis (2258, -894) heading
  south-east over Outcrop210, whose collision is close to the art there; handed to Codex (navigation).
- **Sword with real input** (R, mouse clicks, Q) at y 188 / 221 / 305 / 192: drawn, swings, dodge, feet 0.00-0.01
  studs above solid ground.
- **Probe note:** workspace:Raycast against a Highland mesh still returns its old hull (CanQuery is on). Compare the
  tiles with EditableMesh triangles, not raycasts.
- **Server:** physics step median 0.09 ms, heartbeat 16.9 ms median (Studio, one player).

## 14. Camera solids (2026-12-16, `src/client/CameraSolids.client.luau`)

Roblox's camera only stops at parts that are both collidable and visible. On Moonveil the visible ground and
bark have collision off (invisible tiles and bark cells carry it), and the village, ruins, cave teeth and the
island's underside have no collision at all, so the camera slid through them.

- **Tag `CameraSolid`** on 474 art meshes: MV2_* village buildings 221, Undercroft 140, Underpeak 45,
  Ruin_* 40, CaveTooth 22, Sleeper_* 6. They are in the **`CameraOnly` collision group**, which collides only
  with itself, so players, monsters and every other raycast in the game ignore them. CanCollide stays off.
- **CameraSolids.client** runs after the camera and the lock-on swing (RenderPriority Camera+2), within 1150
  studs of the island centre. It casts focus -> camera against the ground tiles, `TreePilot.TreeBark` and the
  tagged art, then pulls the camera to 0.6 studs in front of the first hit, keeping its direction.
- **Checked in Play:** camera forced behind MV2_ScrollBindery_Plaster0 stops in front of it (wall at 14.6 ->
  camera 12.8; wall at 32.3 -> camera 28.8); other directions stop at nearer ground or buildings.
  Only the Plaster/ink/cedar buildings are mostly solid. Trims and open ruins (e.g. Ruin_Gold_274) let many
  rays through, as their meshes do.
- **Rollback:** remove the tag and set CollisionGroup back to Default; disable the script.

## 15. Fitted rock collision (task 017, 2026-12-24, `tools/fitcheck`)

The Outcrop rocks collided through their Default hulls, which float over dips in the rock: 226 of 890 rocks
had walkable-top collision 1.5+ studs above the art (p90, FitCheck with ground), 425 leaked through the sides.

- **FitShell** (`tools/fitcheck/fitshell.py`) reads each rock's triangles from the source GLBs, cuts the
  surface into cells (tops 8 studs, sides 16; the 177 rocks still failing re-cut at 4/12) and pushes each cell
  1.5 studs inward into a closed solid. Uploaded as Models in files of up to 1,500 cells (UPLOADED.md).
- **FitShellInstall** places the cells in `Safety.RockShell/<rock>` (536 rocks, 23,169 cells), invisible,
  CanCollide/CanQuery on, CanTouch off, **CollisionFidelity Precise** (it is only kept when set after the
  part is parented). Cells buried more than 1 stud under the ground are dropped. Each rock gets CanCollide
  off, attribute `OrigCanCollide` and an ObjectValue `FitShell`. Rollback: `FitShellInstall.remove(rock)`.
- The 6,136 bark cells (section 11) are Default fidelity, not Precise; FitCheck measured them fine, so
  they were left alone.
- Monsters (MoonveilGround uses all Safety children) and CameraSolids.client both use `RockShell`.
- **FitCheck after:** 811/890 rocks pass every check. Tops 1.5+ over the art: 5 (was 226; Outcrop337 2.34,
  332, 346, 216, 350, all small tops). Over 0.5: 40. Side leaks over 2%: 28 (was 425). Median top p90 0.20.
  CSVs: `tools/fitcheck/reports/outcrops-{before,after}-2026-12-24.csv`.
- **Play:** a character set on 24 rock tops stood at 0.00 +/- 0.05 on 22. The other 2 test points were
  under an overlapping neighbour rock, so it stood on that rock's collision (correct).
- **MobNav (Codex's, noted on the board):** `resolve()` blocks a step that drops more than `def.drop`, as
  `steer` already did, so knock-back and lunges can't carry a beast off a cliff. A ground beast whose feet
  are more than 60 studs below its home is sent home. The Ledge43 Petalwolf was under the surface tiles
  (tiles y 211, ledge y 114 at the same spot), where the down-ray from just above it kept finding the ledge.

## Untouched and still open

- **Untouched:** the island's mesh art, the Atelier geometry (apart from the wheel), global lighting and all sounds.
- **Still open:** a visual pass once Studio's 3D view renders again.
- **Not published.**
