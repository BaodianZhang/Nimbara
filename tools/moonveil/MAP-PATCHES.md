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

## Untouched and still open

- **Untouched:** the island's mesh art, the Atelier geometry (apart from the wheel), global lighting and all sounds.
- **Still open:** a visual pass once Studio's 3D view renders again.
- **Not published.**
