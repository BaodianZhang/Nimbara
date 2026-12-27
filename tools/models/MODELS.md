# Moonveil model library

Every model on Moonveil in one place: the monsters, the boss, the friendly residents, the trees, bushes, props
and ground cover. It's meant for anyone remodelling them (Codex, Claude or a person) while other work goes on.

**[contact_sheet.jpg](contact_sheet.jpg)** shows every model's current look on one page. The table at the bottom is generated. Run `python tools/models/catalog.py` after changing models to refresh it,
`catalog.json` and the `previews/` folder.

## Where a model lives

A model is **made by a Blender script** and **stored as mesh modules**. The game builds it from those modules at
runtime (EditableMesh), so there are no uploaded mesh assets and nothing to publish.

| Step | Where |
|---|---|
| Source (edit this) | `tools/blender/<script>.py`: one script per creature or family (see the table) |
| Shared Blender helpers | `nimlib.py` (scene, render), `anime.py` (cel colour, export), `sculpt.py` (skin, tube, sheet, bez, crystal, paint, cel), `nimcast.py`, `nimfoliage.py` |
| Exported meshes | `src/shared/Meshes/<Name>.luau`, synced to `ReplicatedStorage.Nimbara.Meshes.<Name>` in Studio |
| Creature rigs | `ServerStorage.MoonveilCast.<Name>` (the 5 monsters + 3 residents) and `ServerStorage.MoonveilBoss.MoonDrake` |
| How creatures wear meshes | `src/client/MobDress.client.luau` (the `CAST` table): `<Kind><Bone>` pieces weld onto `Bone<Bone>` parts |
| How creatures move | `src/client/MobFx.luau` (`animateMoonveil`): code poses the Motor6Ds by name |
| Island models | ForgeDress markers in `workspace.MoonveilNew` (attributes `Forge`, `Mesh`, `Scale`, `Parts`, `Near`, `SwayAmp`, `NoShadow`), built on each screen by `src/client/ForgeDress.luau` |
| Placement tools | `tools/moonveil2/*.luau` (`Pockets`, `PropSwap`, `FillDress`, `GroundCover`, `TreePlant`, `BushPlant`, `RimVines` …) |
| Old previews | `tools/moonveil2/revisions/<folder>/`; the newest per model is copied to `tools/models/previews/` |
| Reference copies in Studio | `ServerStorage.ModelLibrary`: every creature rig and one placed example of each island model (read-only reference) |

## Remodelling a model

1. **Claim it.** Post on `ServerStorage.SharedTaskBoard` (for example "Codex - remodelling PropTorii"), so two
   agents never edit the same script.
2. **Edit its Blender script** and render previews (`render`, or run without `--export`):
   `blender -b -P tools/blender/<script>.py -- <outdir> ...`. The table gives each model's command. Blender
   5.3 runs headless: `"/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"`.
3. **Compare revisions** side by side (front, side, back, face) and keep the best; tag them `--tag rNN`.
4. **Export** to `src/shared/Meshes/` (`--export` or `export <meshdir>`), sync the changed modules into
   `ReplicatedStorage.Nimbara.Meshes`, and playtest.
5. **Check**: for anything solid, run FitCheck (`IslandCheck`) and `CollisionAudit` so nothing floats or can be
   walked through.
6. Run `python tools/models/catalog.py`, commit, and post "done" on the task board.

## Rules that keep the game working

- **Creatures: keep the rig.** Same bone names, same joint positions and the same piece names
  (`<Kind>Body`, `<Kind>Head`, …, `<Kind><Bone>Glow` for neon parts). The animation code poses those joints by
  name, and the server's hitboxes use the rig, not the mesh. Restyle the body freely around them.
- **Island models: keep the footprint.** Size and base stay close to the current model: colliders, paths and
  the placement tools were fitted to it. Each new variant is a new number (`PropTorii2`).
- **One mesh module stays under 200,000 characters** (Studio's script limit, about 5,500 vertices). Split big
  pieces into continuation chunks `<Name>2` … `<Name>5`; MobDress and ForgeDress pick them up automatically.
- **Look:** anime style. Cel shading through `sculpt.cel`/`anime` colours, soft curved shapes, painted shadow
  and rim light, small details (trims, moss, petals). Never blocky or ball-built.
- **Moonveil terrain:** never `WriteVoxels` or `ReplaceMaterial`; use `IslandGen.repaint`.
- **Never publish the place, delete files or spend Robux.**

## Known weak spots (a good place to start)

| Model | What to improve |
|---|---|
| MoonDrake (awake boss) | Mane tufts read as stiff plates from the side; wing membranes are thin from behind |
| MidnightDrake (asleep) | Older, simpler build than the awake drake; should match its look |
| PropMoss | Cushions still sit a little like raised pillows; should melt into the ground |
| TreeWisteria | Crown looks sharp from below; hanging racemes could be fuller |
| PropRock | Fine up close, plain from far; more moss and strata |
| PropGrassCarpet / PropClover | Patches can read as discs at a distance; edges should feather out |
| Rootwarden | Root-bundle limbs are new; the trunk body could use bark and moss detail |
| Shardbat | Smallest and least detailed creature |
| PropToro / PropChochin | Lanterns are fine but plain beside the torii |

<!-- AUTO:START -->
_Generated by `python tools/models/catalog.py`: 61 models, 235 mesh modules._

### Creatures (9)

| Model | Preview | Meshes | Size | On island | Placed by | Blender script |
|---|---|---|---|---|---|---|
| **Petalwolf** | [view](previews/Petalwolf.jpg) | 11 | 990 KB | template: `ServerStorage.MoonveilCast.Petalwolf` | - | `mob_wolf.py` |
| **CamelliaMantis** | [view](previews/CamelliaMantis.jpg) | 12 | 619 KB | template: `ServerStorage.MoonveilCast.CamelliaMantis` | - | `mob_mantis.py` |
| **Rootwarden** | [view](previews/Rootwarden.jpg) | 14 | 1247 KB | template: `ServerStorage.MoonveilCast.Rootwarden` | - | `mob_warden.py` |
| **Shardbat** | [view](previews/Shardbat.jpg) | 7 | 298 KB | template: `ServerStorage.MoonveilCast.Shardbat` | - | `mob_bat.py` |
| **Tidepin** | [view](previews/Tidepin.jpg) | 20 | 415 KB | template: `ServerStorage.MoonveilCast.Tidepin` | - | `mob_tidepin.py` |
| **BlushFox** | [view](previews/BlushFox.jpg) | 3 | 274 KB | template: `ServerStorage.MoonveilCast.BlushFox` | - | `mob_friends.py` |
| **Gardenback** | [view](previews/Gardenback.jpg) | 3 | 310 KB | template: `ServerStorage.MoonveilCast.Gardenback` | - | `mob_friends.py` |
| **MidnightDrake (asleep)** | [view](previews/MidnightDrake.jpg) | 4 | 326 KB | template: `ServerStorage.MoonveilCast.MidnightDrake` | - | `mob_drake.py` |
| **MoonDrake (awake boss)** | [view](previews/MoonDrakeBoss.jpg) | 14 | 550 KB | template: `ServerStorage.MoonveilBoss.MoonDrake` | - | `mob_drakeboss.py` |

### Trees (4)

| Model | Preview | Meshes | Size | On island | Placed by | Blender script |
|---|---|---|---|---|---|---|
| **TreeMaple** (variants 1, 2) | [view](previews/TreeMaple.jpg) | 12 | 2031 KB | 31 | `FillDress.luau` | `moon_tree.py` |
| **TreeMoonoak** (variants 1, 2, 3) | [view](previews/TreeMoonoak.jpg) | 18 | 3047 KB | 58 | `FillDress.luau`, `TreePlant.luau` | `moon_tree.py` |
| **TreeSakura** (variants 1, 2, 3) | [view](previews/TreeSakura.jpg) | 18 | 3036 KB | 150 | `FillDress.luau`, `GroundCover.luau`, `TreePlant.luau` | `moon_tree.py` |
| **TreeWisteria** (variants 1, 2) | [view](previews/TreeWisteria.jpg) | 12 | 2031 KB | 28 | `FillDress.luau`, `GroundCover.luau`, `TreeDress.luau`, `TreePlant.luau` | `moon_tree.py` |

### Bushes (3)

| Model | Preview | Meshes | Size | On island | Placed by | Blender script |
|---|---|---|---|---|---|---|
| **BushAzalea** (variants 1, 2) | [view](previews/BushAzalea.jpg) | 2 | 359 KB | 263 | `BushPlant.luau`, `FillDress.luau` | `moon_bush.py` |
| **BushCamellia** (variants 1, 2, 3) | [view](previews/BushCamellia.jpg) | 3 | 534 KB | 377 | `BushPlant.luau`, `CastDump.luau`, `FillDress.luau` | `moon_bush.py` |
| **BushMoonbell** (variants 1, 2) | [view](previews/BushMoonbell.jpg) | 2 | 351 KB | 283 | `BushPlant.luau`, `FillDress.luau` | `moon_bush.py` |

### Props (36)

| Model | Preview | Meshes | Size | On island | Placed by | Blender script |
|---|---|---|---|---|---|---|
| **PropBamboo** (variants 1, 2, 3) | [view](previews/PropBamboo.jpg) | 3 | 173 KB | 140 | `CollisionAudit.luau`, `FillDress.luau`, `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropBridge** (variants 1) | [view](previews/PropBridge.jpg) | 4 | 511 KB | 1 | `IslandDress.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropChochin** (variants 1) | [view](previews/PropChochin.jpg) | 1 | 10 KB | 48 | `PropSwap.luau` | `moon_props.py` |
| **PropDais** (variants 1) | [view](previews/PropDais.jpg) | 1 | 99 KB | 1 | `IslandWonders.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropDock** (variants 1) | [view](previews/PropDock.jpg) | 2 | 220 KB | 1 | `PropSwap.luau` | `moon_props.py` |
| **PropFence** (variants 1) | [view](previews/PropFence.jpg) | 1 | 23 KB | 4 | `PropSwap.luau` | `moon_props.py` |
| **PropFern** (variants 1, 2, 3) | [view](previews/PropFern.jpg) | 3 | 267 KB | 1987 | `CollisionAudit.luau`, `FillDress.luau`, `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropFestPole** (variants 1) | [view](previews/PropFestPole.jpg) | 1 | 63 KB | 18 | `PropSwap.luau` | `moon_props.py` |
| **PropFox** (variants 1) | [view](previews/PropFox.jpg) | 1 | 81 KB | 2 | `AreaDump.luau`, `CollisionAudit.luau`, `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropHokora** (variants 1) | [view](previews/PropHokora.jpg) | 1 | 16 KB | 1 | `CollisionAudit.luau`, `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropIslet** (variants 1, 2, 3) | [view](previews/PropIslet.jpg) | 3 | 478 KB | 7 | - | `moon_props.py` |
| **PropKasa** (variants 1) | [view](previews/PropKasa.jpg) | 1 | 13 KB | 0 | `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropLilyPad** (variants 1, 2) | [view](previews/PropLilyPad.jpg) | 2 | 4 KB | 27 | `FillDress.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropLotus** (variants 1) | [view](previews/PropLotus.jpg) | 1 | 4 KB | 9 | `CollisionAudit.luau`, `IslandFx.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropMonolith** (variants 1, 2, 3) | [view](previews/PropMonolith.jpg) | 3 | 261 KB | 6 | `PropSwap.luau`, `SliceBuild.luau` | `moon_props.py` |
| **PropMoss** (variants 1, 2, 3) | [view](previews/PropMoss.jpg) | 3 | 98 KB | 494 | `CollisionAudit.luau`, `FillDress.luau`, `IslandFx.luau`, `IslandWonders.luau`, `PetalStair.luau`, `Pockets.luau`, `PropSwap.luau`, `SliceBuild.luau` | `moon_props.py` |
| **PropMushroom** (variants 1, 2) | [view](previews/PropMushroom.jpg) | 2 | 30 KB | 273 | `FillDress.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropOffering** (variants 1) | [view](previews/PropOffering.jpg) | 1 | 20 KB | 19 | `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropPavilion** (variants 1) | [view](previews/PropPavilion.jpg) | 1 | 171 KB | 1 | `CollisionAudit.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropReeds** (variants 1, 2) | [view](previews/PropReeds.jpg) | 2 | 37 KB | 25 | `FillDress.luau`, `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropRock** (variants 1, 2, 3) | [view](previews/PropRock.jpg) | 3 | 92 KB | 320 | `CollisionAudit.luau`, `FillDress.luau`, `IslandCheck.luau`, `IslandDress.luau`, `Pockets.luau`, `PropSwap.luau`, `SliceBuild.luau` | `moon_props.py` |
| **PropShrine** (variants 1) | [view](previews/PropShrine.jpg) | 4 | 433 KB | 1 | `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropSignpost** (variants 1) | [view](previews/PropSignpost.jpg) | 1 | 98 KB | 1 | `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropSkiff** (variants 1) | [view](previews/PropSkiff.jpg) | 1 | 20 KB | 1 | `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropSpiderLily** (variants 1, 2) | [view](previews/PropSpiderLily.jpg) | 2 | 71 KB | 295 | `FillDress.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropStepStone** (variants 1, 2, 3) | [view](previews/PropStepStone.jpg) | 3 | 99 KB | 26 | `FillDress.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropTeaHedge** (variants 1, 2) | [view](previews/PropTeaHedge.jpg) | 2 | 306 KB | 183 | `CollisionAudit.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropTeaSet** (variants 1) | [view](previews/PropTeaSet.jpg) | 1 | 103 KB | 1 | `PropSwap.luau` | `moon_props.py` |
| **PropTorii** (variants 1) | [view](previews/PropTorii.jpg) | 1 | 47 KB | 10 | `CollisionAudit.luau`, `Pockets.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropToro** (variants 1, 2) | [view](previews/PropToro.jpg) | 2 | 112 KB | 34 | `CollisionAudit.luau`, `PropSwap.luau` | `moon_props.py` |
| **PropVine** (variants 1, 2, 3) | [view](previews/PropVine.jpg) | 3 | 84 KB | 466 | `CollisionAudit.luau`, `Pockets.luau`, `PropSwap.luau`, `RimVines.luau` | `moon_props.py` |
| **PropWildflowerBlue** (variants 1) | [view](previews/PropWildflowerBlue.jpg) | 1 | 25 KB | 380 | `FillDress.luau` | `moon_props.py` |
| **PropWildflowerGold** (variants 1) | [view](previews/PropWildflowerGold.jpg) | 1 | 22 KB | 450 | `FillDress.luau` | `moon_props.py` |
| **PropWildflowerLilac** (variants 1) | [view](previews/PropWildflowerLilac.jpg) | 1 | 27 KB | 387 | `FillDress.luau` | `moon_props.py` |
| **PropWildflowerPink** (variants 1) | [view](previews/PropWildflowerPink.jpg) | 1 | 25 KB | 378 | `FillDress.luau` | `moon_props.py` |
| **PropWildflowerWhite** (variants 1) | [view](previews/PropWildflowerWhite.jpg) | 1 | 25 KB | 425 | `FillDress.luau` | `moon_props.py` |

### Ground cover (9)

| Model | Preview | Meshes | Size | On island | Placed by | Blender script |
|---|---|---|---|---|---|---|
| **PropCarpetBlue** (variants 1) | [view](previews/PropCarpetBlue.jpg) | 1 | 140 KB | 117 | `FillDress.luau` | `moon_props.py` |
| **PropCarpetGold** (variants 1) | [view](previews/PropCarpetGold.jpg) | 1 | 149 KB | 105 | `FillDress.luau` | `moon_props.py` |
| **PropCarpetLilac** (variants 1) | [view](previews/PropCarpetLilac.jpg) | 1 | 139 KB | 100 | `FillDress.luau` | `moon_props.py` |
| **PropCarpetPink** (variants 1) | [view](previews/PropCarpetPink.jpg) | 1 | 144 KB | 109 | `FillDress.luau` | `moon_props.py` |
| **PropCarpetWhite** (variants 1) | [view](previews/PropCarpetWhite.jpg) | 1 | 146 KB | 205 | `FillDress.luau` | `moon_props.py` |
| **PropClover** (variants 1, 2) | [view](previews/PropClover.jpg) | 2 | 217 KB | 481 | `GroundCover.luau` | `moon_props.py` |
| **PropGrassCarpet** (variants 1, 2, 3) | [view](previews/PropGrassCarpet.jpg) | 3 | 392 KB | 2903 | `GroundCover.luau` | `moon_props.py` |
| **PropGrassPatch** (variants 1, 2, 3) | [view](previews/PropGrassPatch.jpg) | 3 | 347 KB | 226 | `GroundCover.luau` | `moon_props.py` |
| **PropPetalScatter** (variants 1, 2) | [view](previews/PropPetalScatter.jpg) | 2 | 52 KB | 154 | `GroundCover.luau` | `moon_props.py` |
<!-- AUTO:END -->
