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
