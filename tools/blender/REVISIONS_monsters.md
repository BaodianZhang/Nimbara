# Monster revisions (Sanctum)

Each pass: render front, side, back and face (`tools/blender/sheet.py` makes the contact sheet), list what reads badly, then fix it.
The user's bar: "more details, different shades react to lights, depth, look like anime ... keep working to a 10/10".

## Shardveil (moonglass celestial maiden)

References: Elden Ring Crystalians (cut-stone anatomy), tennin / hiten (sleeves, hagoromo scarf), the Noh play Hagoromo.

| Rev | Problem seen | Change |
|---|---|---|
| 1 | v1 was lathes and slabs: stick arms, flat ribbon, one colour per face | Rebuilt on sculpt.py: skin-modifier torso, faceted, heart crystal with cracks of light, gown layers, mirror mask, hair, crown, halo, hagoromo |
| 2 | Hair hid the mask; washed-out colour; facets invisible; ribbon too bright | Hair roots moved to the back and sides plus two side locks; stronger facets; gown gradient; darker, narrower ribbon |
| 3 | Hair read as noodles; sleeves were straight tubes; 24.7k tris | 11 wide flat anime clumps with an S-curve and pointed tips; flared bell sleeves with scalloped hems; ribbon narrowed; gown mesh lightened (20.5k tris) |
| 4 | Every preview looked lavender-flat. Cause: a preview bug. Colours are stored as the sRGB numbers the game shows, but the preview material read them as linear, washing them out | Preview material decodes sRGB (anime.py `_vc_material`). Added `sculpt.cel`: baked anime two-tone shading (lit tone, hue-shifted violet shadow, soft terminator, occlusion pushes creases into shadow, rim light from behind). Hair gets an angel-ring sheen; silver gets a hard specular band |
| 5 | The scarf read as a neon hoop over the head; the face was a blank egg; the gown had no surface detail | Scarf re-pathed as an asymmetric S behind the shoulders, glowing only at its trailing ends; closed anime eyes with lashes, a rose blush; a sheer veil from the crown (the monster's name); silver hem trim; six constellations embroidered in light on the gown |
| 6 | The face's features didn't read; the chest was a plain faceted blob | Crystal clusters grow from both shoulders; silver bodice filigree with gems; a small calm mouth; thicker eye lines |
| 7 | The review camera was too far to judge the face | Close-up face camera; the mask toned from white to pearl-lilac with a softer terminator |
| 8 | The close-up showed a tall lightbulb face with tiny eyes, and a boxy faceted neck | Anime proportions: a wider, shorter face, eyes lower and longer with lashes flicking out, shorter tears; a smooth glass neck |
| 9 | The blush landed on the forehead; the faceted neck poked through; previews shaded flat while the game smooths | Blush under the eyes; the inner neck shrunk inside the smooth one; previews now shade like the exporter (smooth under 30 degrees, anime.py) |

## Hollowmask (kitsune-mask shadow yokai)

References: kitsune masks (white glaze, vermillion markings), kitsunebi (foxfire), suzu bells, ofuda talismans, shimenawa rope and shide paper streamers (Shinto shrine boundary).

| Rev | Problem seen | Change |
|---|---|---|
| 1-2 | (earlier session) Blocky low-poly mask on a lathe cone, stick fingers, flat ribbons | First Blender build |
| 3 | User: "looks like a 1/10". Flat-coloured faceted glaze, a cone body, stick claws, ribbon tails | Rebuilt on sculpt.py: smooth cel-shaded porcelain with cheek blush; cupped ears with fur tufts and gold rings; suzu bells and ofuda talismans; a cloth hood; two torn cloak layers with foxfire lining; a shimenawa rope collar with shide streamers and a gemmed clasp; skin-modifier hands with three-jointed fingers, knuckle lights, claws, a wrist cord and talisman; fluffy clump-built fox tails with kitsunebi flames |
| 4 | Hood rose into a chimney; hem wisps hung like spider legs; tail fur spiky like a feather duster; ofuda too wide | Hood sits behind the mask; wisps are short wide smoke flames curling sideways; three broad fur clumps per ring lying along the tail; narrower talismans |
