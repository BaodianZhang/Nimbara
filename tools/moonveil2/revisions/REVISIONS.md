# Model rework 2026-12-25: revision log

The user's ask: models looked like Lego (primitives stuck together); trees squarish with a poor trunk/ground join;
remake each model in Blender with research, revise ~10 times, make variations, place them, and nobody may walk
through a tree or a model. Each sheet here is one revision (three views of the same seed; `python sheet.py`).

Research behind the method: Ghibli-style trees in Blender (80.lv / BlenderNation, Lightning Boy Studio), the
anime-foliage pipeline (leaf cards on a hull, normals transferred from the hull so the crown shades as one soft
mass), stylised fluffy trees (Unreal forum), Roblox devforum stylised trees, stump/root modelling (blenderartists).

## Trees (tools/blender/moon_tree.py)
| rev | change | verdict |
|---|---|---|
| r01 | skin-modifier trunk + clump crown | lollipop: thin trunk, claw roots, small crown |
| r02 | sturdier trunk, wider crown; two crown designs (voxel-fused vs overlapping balls) | one mushroom blob |
| r03 | crown as separate clouds per branch end, daylight previews | clouds float on threads, washed colour |
| r04 | clouds clustered, thicker twigs | twig skin broken, clouds stacked into a tower |
| r05 | one skin for the whole skeleton, outward limbs, moss mound | first real tree silhouette |
| r06 | warm bark, rose palette, more florets | better, still cotton-candy |
| r07 | gnarled limbs, blossom texture, base close-up | mound edge square |
| r08 | previews gamma-correct (game colours), finer bark grooves | colours true |
| r09 | first species variants (Sakura, Wisteria, Moonoak) | good shapes, blobby surfaces |
| r10-11 | softer shading, wisteria trails | trails read as icicles; shortened |
| r12 | **leaf cards** on the hull (anime foliage method) | big step: reads as foliage |
| r13 | smaller, denser cards lying along the surface | chosen design |
| r14-15 | rounded 6-point leaves, softer variation; bark smooth-shaded, subdivision 2 | shards gone up close |
| r16 | radial moss mound fading into the grass | clean join |
| r17 | roots born low inside the trunk, sweeping out flat and diving into the soil | final |

Final: 8 variants (Sakura 1-3, Wisteria 1-2, Moonoak 1-3), ~45 studs tall, ~3700 leaf cards each, exported as
Bark/Crown/Leaf1-4 modules; trunk + root-flare collision boxes in the bark module.

## Bushes (tools/blender/moon_bush.py)
r01 sparse cards, star stickers, floating leaves -> r02 4x density, no underside cards, cupped blooms -> final
smaller leaves. 7 variants (Camellia 1-3, Azalea 1-2, Moonbell 1-2), one module each with a collision box.

## Placement and checks
TreePlant.run / .saplings, BushPlant.run (old models kept in ServerStorage.MoonveilRetired); CollisionAudit
run / sweep / art: 0 under-boxed trees, 758 of 760 solid objects stop a player from all 8 sides (the two are
tiny trees on the rock-pillar tops), 1-2 art clips left; all main routes still pathfind.

## Props (tools/blender/moon_props.py + nimfoliage.py), "some of them are still circles"
The last ball-and-block props remade in Blender (sheets: props_r01a/b .. props_r06.png):
| rev | change | verdict |
|---|---|---|
| r01 | 15 kinds first pass | carpet blooms big, wildflower cups square, stems thick, rock low-poly, vine off camera |
| r02 | five-petal flowers, splayed thin stems + grass blades, rounder cattails, lotus pad, red festival chochin, finer rock | flowers read right |
| r03 | fuller drooping vine (8 leaves a node), wavier strand; stronger moss on stone | vine full |
| r04 | torii coloured per face (no red-to-black smear), lighter foot | gate clean |
| r05 | stone lantern firebox opened: six posts round a glowing core | lit lantern reads |
| r06 | + lily pads, mushroom clusters (spread, spotted), lantern roof (kasa) for the wonders' lanterns | final |
38 modules: Carpet x5 colours, Wildflower x5, SpiderLily 1-2, Reeds 1-2, Moss 1-3, TeaHedge 1-2, Vine 1-3, Lotus,
LilyPad 1-2, Mushroom 1-2, Chochin, Kasa, Rock 1-3, Toro 1-2, Torii, Pavilion, Hokora, Fox.

Trees r18: moss mound lowered (R0x0.24 crown, radius R0x3.2) and faded into the grass sooner, so the roots run
straight into the ground (no raised cushion); wisteria undersides carry small soft petals instead of big points.

## PropSwap (tools/moonveil2/PropSwap.luau)
run() swapped 1,000+ props, 913 old items kept in ServerStorage.MoonveilRetired.PropSwap (restore() puts them
back): carpets 112, wildflowers 164, flowers 115, spider lilies 10, reeds 10, stone lanterns 28 (lights carried),
torii 10, hokora + 2 foxes, tea pavilion (table set lifted onto the new plinth), tea rows 8 -> 183 hedge segments,
vines 79, rock nooks 13 (rocks, moss, mushrooms), festival chochin 45, lotus 9 + lily pads 24 (none under the
dock), wonders' lantern roofs 6, loose moss 35, paper lanterns 3. Ball parts on the island: 3,055 -> 32 (moon
orbs, bells, finials, rice-cake offerings: things that are round).
Checks: CollisionAudit sweep 624 of 625 solid objects stop a player (soft art and pebbles excluded; terrain counts
as blocking); 3 floating pillar-top saplings moved onto the tops; art clips 11 (moss touching stepping-stone
edges, a lantern cord meeting its lantern; pavilion/table are inside its own bounds). Playtest 60 fps everywhere
(worst frame 20-22 ms), no errors; ForgeDress now retries a mesh that met a full EditableMesh budget instead of
keeping an empty stand-in.
