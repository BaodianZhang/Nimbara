# Moonveil rebuild plan (task 019, started 2026-12-24)

User brief (2026-12-24): the Moonveil map isn't working for them. Build it small first, then scale it up. Keep the
existing tree and monster models and animations, but revise and improve them, and make the map look fantastic.
Build our own tools where they help. Every island part, asset and mesh goes through a tool that checks nothing
overlaps and each hitbox matches the visible shape (this also covers the floating rock tops from task 017).
Test, commit and push. Never publish, never spend Robux.

## The target (user, 2026-12-24)

"Working from small is better, but I need the models to look very beautiful, like a paradise. It should feel very
peaceful, smooth, the best animation and smoothness ever." Every phase is judged against this:

- **Models:** paradise-beautiful, never blocky. Soft silhouettes (curved roofs, rounded stones, root flares and
  moss collars that grow trees out of the ground), layered detail up close, gentle colour harmony (moonlit
  blues, jade, blossom pink, warm lantern gold) instead of loud saturation.
- **Lighting and ambience:** calm moonlit night or soft dusk, warm lantern pools, light mist in the low places,
  drifting petals and fireflies, slow water and grass motion, quiet layered sound (water, wind, chimes).
  Nothing harsh, flickering or noisy.
- **Animation and movement:** the smoothest possible. Monsters ease in and out of every move (no pops or
  snaps), idle breathing and sway on creatures, trees and lanterns, camera that glides, interpolated motion
  on the client. Peaceful wildlife between fights.
- **Feel:** a place you want to stand in. Wide calm vistas, soft edges, room to breathe; combat is there but
  the island itself never feels hostile.

Checks for "smooth": no frame where a monster or prop jumps more than it should (sampled positions per frame
in Play), steady frame time on the slice (MicroProfiler), and a user look at each phase.

## Style guide (references, 2026-12-24)

Inspiration only: original Moonveil art, nothing copied from these games.

- **Genshin Impact** (stylized open world): one controlled colour story per region, bold readable silhouettes,
  a soft watercolour-like palette, layered sky + fog + bloom that change with time of day. Moonveil's story:
  moonlit jade and blossom pink with warm lantern gold; cool blue-grey stone.
- **Black Myth: Wukong** (grounded mythic): depth from distinct foreground / midground / background layers;
  landmarks present but never dominating; temples with real proportions (bracketed eaves, stepped plinths);
  dense, lifelike plants that tie every structure to the ground.
- **Roblox terrain practice:** build big shapes first, then detail at every scale; match asset colours to the
  terrain's; Atmosphere haze for depth; sky's lower half close to the ground colour.

Rules that follow: every structure is seated in plants or a terrain mound, never on bare ground; no single loud
colour; three depth layers in every view from the paths; soft curves over boxes; light pools, not uniform light.

Sources: vanas.ca/en/blog/the-incredible-visuals-of-genshin-impact; gdcvault.com/play/1027538 ("Crafting an Anime
Style Open World", miHoYo); 80.lv/articles/how-to-sculpt-a-detailed-environment-of-a-hidden-temple-using-zbrush;
medium.com/roblox-developer/tips-for-building-beautiful-terrain-6a13fd1ba314;
create.roblox.com/docs/environment/atmosphere; create.roblox.com/docs/parts/custom-terrain-materials.

## Why the current map fights us

- The ground and rocks are one AI-generated island (6.2M triangles, 8,488 top-level parts). Roblox builds a loose
  convex collision for each mesh, so almost every fix so far has been invisible patching on top of the art:
  10,183 ground tiles, 6,136 bark cells, 1,033 Safety parts, 474 camera solids.
- Measured 2026-12-24 (FitCheck baseline below): 411 of 890 Outcrop rocks have walkable tops whose collision sits
  1.5+ studs above the art at p90 (worst p90 9.5 studs). The island is heavy enough to crash Studio's renderer.

## Approach

Collision that matches by construction, art kits checked by a tool, and a small slice before the full island.

1. **Ground, cliffs and water from Roblox Terrain.** Terrain collision is the visible surface, it streams and LODs
   well, and it can't float. Sculpted by our own generator from a written spec, so the slice and the full island
   come from the same code at different sizes.
2. **Kept models:** the tree meshes (T1-T5, groves, canopies, bark) and the five Moonveil monsters (Petalwolf,
   Rootwarden, Camellia Mantis, Tidepin, Shardbat) with their rigs and MobFx animations. Revised, not replaced:
   root flares and moss collars that seat trees in the ground, variation in canopy tint and scale, detail passes on
   monster bodies, all checked by FitCheck.
3. **Rocks and props as checked kit pieces.** Outcrop meshes stay as art; each one used gets a fitted collision
   shell (FitShell) unless FitCheck already passes it. Buildings and small props built detailed (see the
   detailed-models rule), each part placed by a helper that seats it on the ground and rejects overlaps.
4. **Every placement goes through FitCheck** before it ships; the map is checked whole after each phase.

## Tools (tools/fitcheck, tools/moonveil2, Studio plugin)

- **FitCheck** (`tools/fitcheck/FitCheck.luau`, installed as `ServerStorage.NimbaraDev.FitCheck`): for any set of
  parts, reads each mesh's real triangles (EditableMesh) and compares them with what physics sees.
  - *Hitbox fit:* vertical rays on walkable tops (float/sink, p50/p90/max) and horizontal rays at the sides (how far
    the hitbox stands off the art, and leaks where it is inside the art).
  - *Overlaps:* collision interpenetration between parts (GetPartsInPart, then a depth estimate) and visible
    interpenetration (sample points on one mesh tested inside another closed mesh), with an allow-list for things
    meant to sink in (roots into ground, rocks into terrain).
  - *Floating:* anything whose base has nothing under it within a tolerance.
  - Output: a report table, a CSV string for the repo, and tags/attributes on offenders.
- **FitShell** (`tools/fitcheck/fitshell.py`): generalises the bark-shell cutter: a mesh's real surface cut into
  small closed cells (thin inward extrusion), packed into a GLB for upload as invisible precise collision.
- **Nimbara Builder plugin** (`tools/plugin/`, local plugin only): toolbar buttons for FitCheck on the selection,
  showing offender markers, and clearing them.
- **IslandGen** (`tools/moonveil2/IslandGen.luau`): terrain from a spec (plateaus, cliffs, paths, stream, lake,
  rim), with a scale parameter.

- **TerrainProbe** (`tools/moonveil2/TerrainProbe.luau`): can a player actually get everywhere? A ray grid (4 studs)
  keeps up to three surfaces per column (roof, the floor under it, the ground under a bridge), marks each standable
  (under the game's 46 degree climb limit, 5 studs of headroom), floods from the arrival with humanoid rules (step
  2.5 studs on parts, walk any slope under the limit on terrain, drop at most 10) and floods back again to find
  traps you can enter but not leave. Reports reachable %, unreachable areas with what they are made of, traps and
  named targets, plus a topview dump.
- **IslandFx** (`tools/moonveil2/IslandFx.luau`): the living layer: a beam-curtain waterfall with lip foam,
  breathing mist and spray, stepping stones where dirt paths cross water, fireflies over the meadows, petals
  drifting through the blossom zones, low mist over the water. Built-in textures only (nothing uploaded).
- **TopDump** (`tools/moonveil2/TopDump.luau`): a top-down colour dump of the island (real terrain shade per voxel,
  part colours, tree crowns) for `topview.py`, so the layout can be judged while Studio can't be captured.
- **MoonveilLook** (`tools/moonveil2/MoonveilLook.luau`): dusk and night lighting presets from the style guide
  (sky, haze, bloom, grade, gentle far blur, clouds); `apply()` returns an exact `restore()`.

## Phases

| # | Phase | Done when |
|---|---|---|
| 0 | Plan, board task, FitCheck + baseline on the live map | Baseline numbers recorded here |
| 1 | Task 017 on the live map: rock tops (FitShell), Petalwolf ledge (with the board) | FitCheck p90 < 0.5 on fixed rocks; wolf can't reach Ledge43 |
| 2 | Slice: ~300 x 300 stud glade built off to the side of the live island (arrival, stream + bridge, 12 trees, rocks, shrine, a Petalwolf pack) | FitCheck clean; walk, fight and camera playtest; screenshots |
| 3 | Model revisions on the slice: trees seated, monster detail pass | FitCheck clean; user look |
| 4 | Scale up to the full island from the same spec, district by district, replacing the old map | Each district FitCheck clean and playtested; old map kept in ServerStorage until the switch |
| 5 | Switch Moonveil role to the new map; Habitat sites and nav routes re-sited (with Codex) | Full playtest; user republishes |

## Assumptions (tell me if wrong)

- "Isn't working" is read as: the map feels broken to play (floating collision, invisible walls, falls, heavy).
  If something specific fails for you (a crash, a teleport, a missing area), say so and it jumps the queue.
- The live map stays as it is until the new one is ready, so nothing is lost meanwhile.

## Baseline (2026-12-24, before any change)

- Outcrop rocks: 890 collidable MeshParts, all CollisionFidelity Default. Walkable tops sampled 1-4 studs apart:
  411 rocks have collision >= 1.5 studs above the art at p90 (46%; 10% of all rock-top samples was the earlier
  player-path estimate). Worst p90 9.45 (Outcrop379), max single sample 17.6 (Outcrop23).

  Re-measured with FitCheck's ground option (rock faces under the ground don't count): 226 rocks over 1.5
  at p90, 420 over 0.5, 425 side leaks over 2%.

## After phase 1 (2026-12-24)

- Rock shells installed (MAP-PATCHES 15): 811/890 rocks pass every check; 5 tops over 1.5 (was 226),
  28 side leaks (was 425). Wolf cliff and lost-mob guards in MobNav.
- Next: phase 2, the small slice.

## Phase 2: the slice (2026-12-24)

Built at `workspace.MoonveilSlice`, origin (1480, 185, 1000), radius 150, away from the live map; no role uses it.

- **IslandGen** (`IslandGen.luau`, installed as `ServerStorage.NimbaraDev.IslandGen`) writes the terrain from
  `SliceSpec.luau`: rolling grass with LeafyGrass and bare patches, a rock mesa with cliff sides, a spring pool,
  the stream at a fixed water level with mud and sand beds, a pond, cobble paths, level pads for the arrival
  circle and the shrine, and a rock underside with a cliff band at the rim. 0.1 s at scale 1.
- **SliceBuild** (`SliceBuild.luau`) seats every piece on the real terrain (lowest point under its footprint):
  arrival circle (stone pad, moon ring, six standing stones with glyphs and moss, waypost), arched stream bridge
  (abutments, planks, stringers, rails, balusters, lantern newels, invisible rail walls), moon shrine (three
  tiers, peony columns with gold collars, two-tier jade roof with gold tips, moon orb altar, hanging lamp, two
  stone lanterns), 13 path lanterns, 14 kept trees with their bark cells (seated by the bark mesh's lowest
  vertices, sunk 1.2 studs), 14 kept Outcrop rocks with their RockShell cells (sunk 25-35%).
- **FitCheck** now knows wedges, cylinders and balls, counts any visible part or the ground as support, follows
  support chains (rails, canopies) through its own box index (tree art has CanQuery off, so spatial queries
  missed it) and checks overlaps between models with that index.
  First run found a canopy clash (two trees 23 studs apart); moved. Now **593/593 parts clean**
  (`tools/fitcheck/reports/slice-2026-12-24.csv`).
- **topview.py**: Studio's 3D view captures blank, so previews are rendered from a raycast dump (terrain
  material or part colour + height, hill-shaded): `screenshots/moonveil-slice-topview-2026-12-24.png`.
- **Playtest:** walked arrival -> path -> bridge -> shrine top, 11/11 waypoints (cobble, slate, planks, slate).
  Three Petalwolves on the slice held their 3.0-stud hover over the ground, chased, hit and died to sword
  swings. 0 errors. (Test-only patch in the Play session pointed Combat's ground lookup at the slice.)
- **Not yet:** a real 3D look (needs Studio's window visible), tree and monster revisions (phase 3), lighting.

Note for later phases: `IslandService.groundAt` treats LeafyGrass terrain as tree canopy, so when Moonveil moves to
Terrain its ground lookup must stay Moonveil's own (it does today), or IslandGen must avoid LeafyGrass.

## Phase 4 pilot: the full island at scale 2.5 (2026-12-24)

Built at `workspace.MoonveilNew` (origin 1480, 185, 1000; ~750 studs across) from `MoonveilSpec.luau`; no role uses
it yet. Terrain 1.2 s (699k cells), dressing 4.5 s.

- **First TerrainProbe run found real problems:** the spring mesa was a sheer 41-stud cliff nobody could climb,
  and the spring pool had been carved into its top as a 43-stud-deep well with a slot canyon (the stream started
  inside the mesa). Reachable was 95.0%, mesa and shrine "not reachable".
- **Fixes:** IslandGen got *graded paths* (`grade = true`: the ground follows an even ramp between the heights at
  the path's points, with soft shoulders) and *pools on the ground* (`level = "top"`). The mesa is now 25 studs
  with a dirt ramp up its east side (about 17 degrees), the spring sits on top by the north-east lip, a 25-stud
  waterfall spills from it into a plunge pool at the foot, and the stream starts there. The probe also learnt
  layers (it had counted the shrine roof as ground) and the game's 46 degree limit.
- **After:** 99.2% of standable ground reachable from the arrival; every target reachable (shrine, mesa ramp,
  spring top, plunge pool, lotus lake, wolf den, terraces); 3 trap cells left, single cells on the mesa's cliff
  band. What stays unreachable is meant to: rock tops, the shrine roof, tree limbs.
- **FitCheck:** 796/796 structure parts pass (fit and floating; arrival, shrine, bridge, lanterns, stones). The
  cross-model overlap scan over all 4,089 visible parts found 7 clashing pairs: 6 tree crowns cutting into each
  other (up to 3.3 studs) and 2 stepping stones touching. Trees now measure their real crown when placed and are
  taken away again if it would cut into another crown (17 turned away, 28 kept); stones are 4-5 studs across
  with clear gaps.
- **Look:** MoonveilLook dusk preset ready (verified it restores every value). Screenshots wait for Studio's
  playtest to end (Edit can't be captured while Play runs).
- **Second look pass (from the TopDump preview):**
  - the meadows were speckled brown: where the top grass voxel is thin, smooth terrain shows the voxel under it,
    which was Soil. The top two voxels now carry the surface shade (bare ground on the surface 5.4% -> 2.7%, now
    only dirt paths and root mounds);
  - the blossom meadow was one flat mauve blanket with no trees: it is now a broken petal carpet under a blossom
    grove (7 of the kept trees with their crowns recoloured spring pink, light on top to plum in the shade);
  - lotus pads on the lotus lake (34 pads, 9 blossoms), each checked to sit on real water (2 had landed on a
    sand bar);
  - the waterfall fits itself: each strand finds its own lip and cliff foot and widens its arc until rays along
    the whole curve clear the rock (it had passed through the cliff band 13 studs below the lip).
- **Re-checked after all of it:** TerrainProbe 99.2% reachable, all targets reachable, 3 trap cells; overlaps 0
  for trees and rocks against everything, 0 for plants against structures; stepping stones fit and seated.
  Preview: `screenshots/moonveil-scaled-topview-2026-12-24.png`.


## Phase 3: revising trees and monsters, and smooth motion (2026-12-24)

- **Trees (TreeDress + TreeRecipes):** each tree is kept as it is and dressed. It gets a moss collar that drapes
  over its own root mound (32 measured ground heights per tree, so the lip sits under the ground and the shoulder
  stays visible), with cushions and moon mushrooms; it gets 2-4 wisteria strands (spiral florets in moon, jade or
  blossom colours) hanging from the crown; and the crown gets its own small colour shift. `TD.check`: 35/35 collars
  and 102/102 strands pass (the top touches the crown, nothing within 1.25 studs, the tip at least 4 studs above
  the ground). The strands sway on the client with an eased breeze.
- **Client meshes:** the client's EditableMesh budget was full, so forged meshes came out empty. MeshForge
  `opts.static` now bakes each mesh to fixed content and frees the editable copy (16 models, 22 parts, 0 empty).
- **Petalwolf:** recoloured moonlit (deep blue fur, pale ruff, rose and jade accents, aqua eyes) with MobRevise;
  `MR.undo` restores it. A backup copy sits in NimbaraDev.
- **MobSmooth (client):** monsters are drawn 0.1 s behind, between the last server positions, then eased.
  Measured over 8 s at render time: unevenness 1.00 -> 0.12, frozen frames 50-64 -> 0, 0 direction reversals.
  Frame time with all the dressing: median 16.7 ms, p95 17.9 ms.
- Next: lighting and ambience, sway for crowns and lanterns, eased monster moves, a gliding camera, then grow.
- **Sky, sway and camera (same day):**
  - Moonveil servers now run `MoonveilSky` in place of the day cycle: a 24-minute ping-pong between blue-hour dusk
    and high moonlight, eased at both ends (presets from MoonveilLook). Ambience leaves the grade, bloom, rays and
    grass to it there. In Studio: NimbaraMode "moonveil"; workspace FreezeMoonveil = 0..1 holds a point.
  - Trees lean about their foot in the same breeze as the wisteria (ForgeDress; SwayPivot/SwayAmp from
    TreeDress). Crowns move up to ~0.35 studs, at most 0.004 studs a frame; the collision cells never move, and
    strands ride on their tree.
  - Lantern flames breathe (MoonveilGlow: +-8% on smooth noise, only StoneLantern / StreamBridge / Lantern_*).
  - CameraGlide eases the point the camera follows on Moonveil (0.06 s across, 0.14 s up and down). A/B walking
    and jumping: camera acceleration 0.12 -> 0.08, vertical 0.04 -> 0.02; no drift (settles at the zoom distance).
  - Frame time with all of it, on the island: median 16.6 ms, p95 17.8 ms.
- **Monster moves eased (Combat stepMob):** the pose on top of a beast's footing (coil, pounce, skid, brute lurch)
  is one offset eased over ~0.06 s, so a wind-up flowing into its pounce, or cut short, never pops; the generic
  coil is smoothstepped; yaw and slope ride critically damped springs (turns gather speed and settle, no whip on
  the first frame). Circling a Petalwolf: yaw per tick 0.65 -> 0.20 rad, its sharpest change 0.65 -> 0.10, pitch
  0.15 -> 0.08; it still lands its bites (7 in 10 s). Studio's Combat also holds another session's uncommitted
  SwordForms edits: only these lines were spliced in.
- **The other monsters, moonlit:** MobRevise.monster recolours Rootwarden (32 parts), CamelliaMantis (38),
  Tidepin (46) and Shardbat (18) by their own maps (each keeps its signature colour; hot tones softened toward
  the dusk palette, ink lifted to indigo, glints to moon cyan). Colours only, so the rigs, animations and
  hitboxes are unchanged. Backups: NimbaraDev.<Name>_before_moonlit; MR.undo restores OldColor.
- **Terrain: grassier, no pixel speckle (user: "fill most of the map with grass ... not pixelated"):** shades used
  to switch on 4-7 stud noise (path edges dirt/moss, banks sand/moss, petal carpet), i.e. a checkerboard of
  single voxels. Now every shade changes over 20-30 studs, path edges and meadow patches are grass, and only
  real cliffs (slope > 1.45) stay rock. Repainted with IslandGen.repaint (shape and water kept; Petal Stair and
  the Hollow left alone): top surface grass 87.6% -> 91.5%, bare ground 2.9% -> 0.2%. Terrain GrassLength
  0.35 -> 0.6 (place-wide setting).

## The Moongate: the way onto the new island (user idea, 2026-12-24)

- A broken moon gate north of the old arrival (server `Moongate`, built at server start, 132 parts, FitCheck
  clean apart from the sigil insets on the ring). Five sigils; each wakes for 5 **Moon Shards** offered at its
  altar. Progress is each player's own and saved (`data.moonveil.gate`); with all five lit, the portal opens for
  that player and the same prompt takes them to the new island's arrival. A return gate beside the new arrival
  circle (always open) takes anyone back. A soft moonlit fade covers each trip. The new island gets its own fall
  backstop.
- Moonveil's monsters now pay: Petalwolf 14 xp / 5 coins / 1 shard, Shardbat 10 / 4 / 1, Camellia Mantis
  18 / 7 / 1-2, Tidepin 20 / 8 / 1-2, Rootwarden 32 / 12 / 2-3 (they gave nothing before). Moon Shards never
  take bag space. About 15-20 fights open the gate.
- Tested end to end in Play: sigils 1 -> 5, prompt text follows, portal and motes appear, step through lands on
  the arrival circle, the return gate brings you back. MoonveilSafety now counts the gate as island ground (it
  had flagged a player on the dais as wedged).

## Phase 5: the switch, and dense anime pockets (2026-12-25)

- **Switched.** Moonveil spawns on `workspace.MoonveilNew` (arrival circle, 1200,200,1025). The old map is kept,
  out of play, at `ServerStorage.MoonveilRetired.MoonveilSanctuary`; servers destroy the copies at start so it
  costs nothing at runtime. `Moonveil.luau` hosts the new island (inside/covers, fall backstop, Travel home
  prompt on the WayPost); `MoonveilHabitat` picks Terrain sites on the new island; `MoonveilWildlife` districts
  re-sited (Petalwolf meadow, Rootwarden old grove, Camellia south grove, Tidepin ring 28-50 round the lotus lake,
  Shardbat woods), with the arrival, shrine, Moonwell and lake trail kept calm. Two Moongates (arrival and shrine
  foot) share each player's five sigils. Client scripts (Safety, Events, Underwater, Flipbook) follow the new
  centre.
- **Playtested** as a player: spawn, gates (5 offerings, step-through both ways), fall rescue, monsters in their
  districts and hovering at their Height, pathfinding from the arrival to every district and pocket.
- **Pockets** (user: "some part of the island not empty ... anime style"; "smooth and detailed, natural"):
  `tools/moonveil2/Pockets.luau` (installed as NimbaraDev.Pockets) builds `MoonveilNew.Pockets`, seeded so it
  rebuilds the same: a torii run up the shrine path ending in a close-set torii tunnel; a tea garden (jade hip-roof
  pavilion with entry step, lanterns, hedge ring, big blossom tree, bamboo fence and grove); a stepping-stone trail
  to the KoiDock with a moored skiff and reeds; a roadside fox shrine (hokora, two stone foxes, spider lilies); a
  wildflower field in colour drifts along the wolf-meadow path; tea hedges along the terraces' flat rings;
  festival lantern strings over the lotus-lake path (lowest lantern clears a 1.7x player); blossom trees, bushes
  and trailing vines on the moss rock pillars; ~60 small vignettes (bloom patches, mossy rock nooks, sapling
  groves) on the empty grass near the paths. Hard objects grow out of moss cushions; soft plants never collide.
  About 9.5k parts, minor puffs cast no shadow.
- **Checked**: IslandCheck (whole island, pocket plants count as plants): 11589 visible parts, 764 collidable
  parts all fit, 0 floating, 0 overlaps. Terrain scan: the only rough terrain is the pillars' and mesa's cliff
  walls (by design); walkable ground is smooth.
- **Seeing it**: Studio's viewport captures come back blank here, so `NimbaraDev.AreaDump` dumps an area (parts,
  real mesh geometry, terrain heightmap) through the Builder bridge and `tools/blender/area_view.py` renders it
  offline. Renders: `screenshots/moonveil-pockets-*-2026-12-25.png`.

## Phase 6: model rework (2026-12-25)
User: "models look like Lego", trees squarish with a poor ground join, nobody may walk through a model.
- Trees and bushes remade in Blender (moon_tree.py, moon_bush.py) with the anime-foliage method (leaf cards on a
  hull, hull normals); 17 tree revisions, 3 bush revisions, logged in revisions/REVISIONS.md.
- Placed by TreePlant (35 island trees + 23 pocket saplings) and BushPlant (189 bushes); ForgeDress draws
  Forge = "blender" markers on the client (one bake per mesh, clones after); old models in MoonveilRetired.
- MoonveilGrass: wind-and-footstep grass tufts round the camera.
- CollisionAudit: run (walk-through parts, tree trunks vs boxes), sweep (player box from 8 sides), art (client
  art vs other objects).
- Next: lower/blend the moss mounds further, soften Wisteria cards seen from below, remake stone lanterns, torii,
  rocks and the pavilion the same way.

### Phase 6b: props remade (2026-12-25)
Every remaining ball-built prop is now a Blender model (moon_props.py): flowers, carpets, lilies, reeds, moss,
tea hedges, vines, lotus and pads, mushrooms, rocks, stone lanterns, torii, the tea pavilion, the hokora, the
foxes, festival lanterns and the wonders' lantern roofs. PropSwap.luau places them (old ones kept, restore()).
Tree mounds lowered and blended. CollisionAudit sweep skips soft art; ForgeDress retries budget-skipped meshes.

