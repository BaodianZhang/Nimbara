# Moonveil rebuild plan (task 019, started 2026-12-24)

User brief (2026-12-24): the Moonveil map isn't working for them. Build it small first, then scale it up. Keep the
existing tree and monster models and animations, but revise and improve them, and make the map look fantastic.
Build our own tools where they help. Every island part, asset and mesh goes through a tool that checks nothing
overlaps and each hitbox matches the visible shape (this also covers the floating rock tops from task 017).
Test, commit and push. Never publish, never spend Robux.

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

