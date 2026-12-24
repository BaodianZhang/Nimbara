# Moonveil package uploads (2026-12-15)

All uploaded to the group Intricate Games (492135522) with Open Cloud.

## Music (Workspace numeric attributes)

| Attribute | Asset id | Track | Licence |
|---|---|---|---|
| MoonveilDayId | 113169548754178 | Deep Blue Ambient Piano, Yoiyami | CC0 |
| MoonveilNightId | 114897850554265 | First Light Particles, Yoiyami | CC0 |
| MoonveilCaveId | 114186446798212 | Ancient Mysteries (loop), sperrylion | CC0 |
| ThornwildDayId | 122494620925159 | Forest Whisper Theme, CleytonKauffman | CC0 |
| ThornwildNightId | 128123299250904 | Lonely Night, Centurion_of_war | CC0 |

Sources: opengameart.org (links in the package README).

## Island model

The 31 MB Moonveil.glb was split into three region files (each under the 20 MB limit), each holding
both datum nodes; `Assemble-Moonveil-Parts.luau` joins them, then `Install-Moonveil-Place.luau` sets it up.

| Part | Asset id | Contents |
|---|---|---|
| Moonveil_Part1 | 136842196550871 | west region |
| Moonveil_Part3 | 136326049471075 | east region (village) |
| Moonveil_Part4 | 75428499132753 | middle region, first half |
| Moonveil_Part6 | 119077105519899 | the lake (Lagoon) |
| Moonveil_Part7 | 120373817001635 | green canopy trees (Verdant) |
| Moonveil_Part8 | 133373907344095 | middle region, rest |

Region 2 failed as a whole (Unknown Error) and again as one half (Part5); split by material into 6/7/8 it went
through. Parts 2 and 5 were never created as assets.

## Install order (Studio, Edit mode)

1. insert_asset each part above into Workspace (names Moonveil_PartN).
2. Normalize-Moonveil-Part.luau on every part: unwraps the per-node Models, restores GLB colours (or use the
   ServerStorage.NimbaraDev.MoonveilColors module with the same logic).
3. Assemble-Moonveil-Parts.luau, then strip the importer's "_Node" suffix (added where a node shares its
   mesh's name: 2,572 of them) so node names match the GLB.
4. Install-Moonveil-Place.luau.
5. Precise collision (PreciseConvexDecomposition) on Highland, Belvedere, Ruin, Ledge, CherryWood, Beacon,
   Pipes, Chimes (583 parts); DoubleSided on thin foliage and water (4,316 parts). The upload drops both.
6. Performance: RenderFidelity Performance (distance LOD) on the small, numerous decoration and the MR
   tree/variant sets (6,353 parts), CastShadow off on lotus, vines, wisteria, glow fans, moon glass, stems
   and sprigs (2,103 more). Looks the same up close.

After insertion Studio shows translucent white boxes in place of meshes that are still downloading; they
clear within a minute or so.

## 2026-12-15 uploads (group Intricate Games)

| Asset | Id |
|---|---|
| Petalwolf rig mesh | 76203483253557 |
| Rootwarden rig mesh | 130291820679377 |
| CamelliaMantis rig mesh | 129848459447947 |
| Tidepin rig mesh | 109623153945307 |
| Shardbat rig mesh | 80803545469155 |
| Moonveil Village and Shore (Atelier, VillageAndShore.glb) | 79148353270504 |

Atelier install (2026-12-15): imported as AtelierImport, names stripped of `_Node`, recoloured, turned 180 deg
about the survey zero so East = +X; Stage-Atelier.luau run unchanged; the 66 old Hamlet/Tea/Fence meshes, the
old tea bench and the 96 old house proxies (all matched exactly from Old-House-Proxies.csv) were moved to
ServerStorage.NimbaraDev.MoonveilArchive_2026-12-15, not deleted. CherryWood520 nudged +7 X out of a garden wall.

## 2026-12-15 Moonveil-Living (Codex package, selective merge)

LivingImport.glb (488 meshes, 25.9 MB) was split by node prefix to stay under the 20 MB limit, uploaded as Models to
Intricate Games, inserted, unwrapped, recoloured from the GLB and aligned on the EQ_Survey datums:

| Piece | Nodes | Asset id |
|---|---|---|
| Living_Water.glb (EQ_Brook*, EQ_Foam, Survey) | 70 | 138378567605995 |
| Living_Scenery.glb (Keel, Reef, Grove*, Rim0-3, Survey) | 123 | 133421359990449 |
| Living_Residents.glb (Rim4-7, LV_*, Survey) | 301 | 102301668735444 |

Install (Studio, Edit mode):
- ServerStorage.LivingKit holds Layout and Motion (Motion trimmed to BlushFox, Gardenback, MidnightDrake) and the raw
  import. `tools/moonveil/Stage-Living.luau` built ReplicatedStorage.MoonveilArt: 305 meshes staged; the 180 LV_ meshes
  of Petalwolf, Rootwarden, CamelliaMantis, Tidepin and Shardbat went to ServerStorage.NimbaraDev.MoonveilArchive_Living
  so our own rigged monsters never get a second skin.
- Client: `src/client/MoonveilLiving.client.luau` (Codex's Living.client plus: the island's old "Water mist" emitters at
  the falls and stream heads go quiet while the new water is shown).
- Server collision for the new rocks: MoonveilSanctuary.Safety.LivingRock, 15 invisible copies of the Shale, Wet, Ash,
  Slate and Cliff rock layers of Foam, Brook0 and Brook1 (PreciseConvexDecomposition, CanQuery on so monster navigation
  and ground lookups see them). The brook rocks sit at or under the old ground; the falls rocks form the new cliff and
  ledges over the lake. Both bridges and the stream walks were rechecked.
- Placement fixes from SpawnAudit: Gardenback home moved (+6, -1.5, -3) to Codex's clear site (MoonveilCast.Gardenback,
  attribute MovedFrom); cherry tree CherryWood2Grove_470/471/472 moved 8 studs away from the Drake's bed at the same
  root depth (attribute NudgedFrom); T4_11 lowered 1.5 studs on its slope together with its Layout entry (LoweredBy).
- Hooks merged by hand (not with Hooks.luau): `src/client/LivingVFX.luau` gives GlimmerBlade, ThornCleaver, StormBlade
  and Voidrend their own hit sparks, called from CombatFx.hit; its trail ribbon is off (the smear covers it) and the
  Cloudstone Blade is skipped (StarterBladeFX owns it). `src/client/LivingJournal.luau` draws Field Journal cards with a
  3D portrait (MoonveilArt resident, else a live body nearby, else the card number) and a progress bar.

## 2026-12-15 Lagoon swimming (Codex repair brief)

- Terrain Water fills every open-water cell of the lagoon (7772 cells on a 4-stud grid, where the Lake mesh is below and
  nothing solid stands above the surface), from rel -14 up to rel -0.9, just under the painted Lake surface (rel -0.58).
- The lake mesh already has a floor 8 to 12 studs down; the invisible lake strips (MoonveilSanctuary.Safety.Bed, the 123
  with Size.Z 6) were lowered from top rel -3.57 to rel -13.5 so they only catch the mesh's holes (attribute LoweredFor).
  The 51 hole patches elsewhere (Size.Z 10) are at their original rule: lowest ground nearby less half a stud.
- MobNav: a beast won't step into water deeper than 3.5 studs (it can still climb out if it's already in).
- `src/client/MoonveilUnderwater.client.luau`: local teal tint and light blur while the camera is under that water.
- Tested: drop in -> Swimming at the surface; swum out at the north and west shores; tint on under, off above; all
  five monster homes are dry.

## 2026-12-15/16 Ground collision tiles (user approved; group Intricate Games 492135522)

Invisible collision only (no visible art). GLBs in Nimbara-Uploads, built by `tools/moonveil/tiles/`.

| Section | 16-stud tiles (asset) | 8-stud refinement (asset) |
|---|---|---|
| Highland95_070 | 125872343835813 (947) | 113328203169752 (100 from 25) |
| Highland95_140 | 72523183549536 (930) | 76555825630392 (356 from 89) |
| Highland95_210 | 137398218779920 (904) | 83515418808999 (531 from 134) |
| Highland95_000 | 118889657741516 (918) | 90704635791863 (402 from 102) |
| Highland95_350 | 130140487834044 (902) | 136763250331404 (498 from 126) |
| Highland95_280 | 134423981659138 (889) | 126319605369752 (1070 from 268) |
| Highland00_140 | 88426489392896 (319) | 135277052914242 (239 from 60) |
| Highland00_350 | 125619679912985 (314) | 95330332883554 (28 from 7) |
| Highland00_000 | 94131372233410 (318) | 88607638327798 (180 from 45) |
| Highland00_210 | 76156151747756 (324) | 97960847990005 (67 from 17) |
| Highland00_280 | 112205820624071 (315) | 112418537841097 (58 from 15) |
| Highland00_070 | 72911806341585 (336) | 110684868224864 (168 from 42) |

Superseded pilots, not installed: 91634711427489 (Highland95_070, 32-stud).

## Tree trunk cells (task 017, group Intricate Games, from Nimbara-Uploads)

| Group | Asset id |
|---|---|
| MoonveilBark_grp00 | 89446766935395 |
| MoonveilBark_grp01 | 73501063730690 |
| MoonveilBark_grp02 | 79202255889094 |
| MoonveilBark_grp03 | 90980767814855 (installed as grp03b) |

Superseded, not installed: 100813760081234 (6-stud pilot), 105968632536235 (3-stud pilot3). Failed uploads (no asset):
MoonveilBark_All (15.9 MB), first grp03 attempt.

## Rock collision cells (task 017, 2026-12-24, group Intricate Games, from Nimbara-Uploads/fitshell)

Invisible collision only, built by `tools/fitcheck/fitshell.py pack` (8-stud cells on walkable tops, 24-stud cells
on sides, 1.5-stud inward extrusion, undersides skipped) for the 536 Outcrop rocks FitCheck failed. Installed by
`FitShellInstall` into `MoonveilSanctuary.Safety.RockShell/<Rock>/` (folder attribute `Assets` lists the ids).

| Group | Asset id |
|---|---|
| RockShell_00 | 122054075618650 |
| RockShell_01 | 88899036480512 |
| RockShell_02 | 102510077872672 |
| RockShell_03 | 106673728058248 |
| RockShell_04 | 94968002732371 |
| RockShell_05 | 108408799041601 |
| RockShell_06 | 86204178349924 |
| RockShell_07 | 139379492447070 |
| RockShell_08 | 135838517566943 |
| RockShell_09 | 135716026943785 |
| RockShell_10 | 114583087497211 |
| RockShell_11 | 121537694769919 |
| RockShell_12 | 131290247852615 |
| RockShell_13 | 131031660233555 |

Pilots, not installed: 124113952856147 (A, 8/16-stud cells, 6 rocks), 127767352586514 (B, 16/32, worse fit).
Failed uploads (Open Cloud "Unknown Error", no asset): four ~5,000-cell groups. Files of ~1,500 cells import fine.

Fine re-cut (tops 4 studs, sides 12; 177 rocks that still failed after the first pass), installed:

| File | Asset id |
|---|---|
| RockShellFine_00 | 104514560337149 |
| RockShellFine_01 | 92926886652670 |
| RockShellFine_02 | 92239130771105 |
| RockShellFine_03 | 91785940153284 |
| RockShellFine_04 | 100938934610190 |
| RockShellFine_05 | 135751153995357 |
| RockShellFine_06b | 90617129777742 |
| RockShellFine_07 | 109907259357647 |
| RockShellFine_08 | 108544599382633 |
| RockShellFine_09 | 133137901160348 |
| RockShellFine_10b | 76345569789812 |

RockShellFine_06 and _10 failed at first ("Unknown Error"); the same files went through on retry (06b, 10b).
