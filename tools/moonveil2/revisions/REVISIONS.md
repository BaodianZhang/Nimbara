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
