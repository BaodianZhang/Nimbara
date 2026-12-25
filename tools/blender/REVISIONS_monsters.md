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
| 5 | From behind it read as a sack; the hood still rose above the mask | Hood lowered behind the mask; cloak narrows at the shoulders and flares out; collar rope, streamers and clasp refitted |
| 6 | The porcelain looked faceted. Cause: noise in the baked occlusion (a few random rays per vertex), which the sharp cel terminator turned into blotchy triangles. This affected every model | `sculpt.ao` now blurs occlusion over neighbouring vertices (three passes) |
| 7 | Cloak panels flat like cardboard | Denser cloth (56 and 52 columns), more folds with a second harmonic so crests catch light |
| 8 | From behind the hood was a flat-topped slab; the tail fur read as spikes | Domed hood over the back of the head; fur as short broad scales lying along the tail |
| 9 | The tail spine stuck out past the fur as a blunt white stick | Spine tapers inside the fur; a white brush clump closes the tail |
| 10 | The brush tip read as a horn; the hands were about 6k triangles each | Rounded brush tip; hands at one subdivision level (2.3k triangles). Mask and cloak trimmed to fit Studio's 200,000-character script limit |

## Koi Wraith (spirit temple koi)

References: kohaku/showa koi patterns and scale rows; yurei ukiyo-e (the body fading); Genshin Oceanids; Spirited Away's river spirit.

| Rev | Problem seen | Change |
|---|---|---|
| 1 | Baseline with honest colour: markings in stair-stepped pixel blocks, fins stiff flat boards with straight ribs, tiny eyes, a blimp body | (render only) |
| 2 | (fixes) | Smooth painted kohaku patches with noise-warped soft edges; real overlapping scale rows outlined in gold; anime cel shading (vermillion shades to wine); a slimmer body; gold-ringed eyes with dark pupils and catchlights; fins as rippling cloth with ribs following the cloth |
| 3 | Fins crumpled like paper; fins grey; the side glow line too strong | Long soft waves rolling to the fin edge; veils run from the koi's colour through aqua to a white glowing rim; the lateral line is fine gold instead of a glow bar |

## Lotus Knight (mob_lotusknight.py), 2026-12-24
References: Tang mingguang armour (chest mirrors, lamellar skirt, lion-mouth shoulder bosses), Song temple guardians,
Genshin lotus motifs, Black Myth: Wukong armoured silhouettes.
1. First pass: indigo skin-modifier body, porcelain cuirass, petal skirt, lotus-bud helm, Petal Shield, crescent glaive, crimson cape.
2. Chest mirrors and two visor squares read as cartoon eyes -> one curved slit visor, a gold nose bar and cheek vents;
   the egg helm became an angular war helm with a keel and a jutting brow peak; tiny wing-like pauldrons -> three
   layered lames down the arm plus a pink lotus bloom at the collar; round belly -> broad chest, narrow waist;
   the board-flat cape -> draped folds that flare and part into two tails.
3. The mirror "rings" were capped discs (lathe caps) -> thin glow rings with an engraved lotus.

## Bloom Court (room_bloom.py), 2026-12-24
References: Humble Administrator's Garden (fan pavilion, zigzag galleries), Lingering Garden leak windows,
Master of the Nets' moon gate, Yuyuan nine-turn bridge and dragon walls, cracked-ice paving, Taihu rocks.
1. First pass: moon gate, zigzag bridge, lotus pond, Moon Terrace with cracked-ice paving and lotus inlay, three
   pavilions (hexagon, water, fan) and the Moonbloom tree bell, cloud walls with 12 different leak windows, lang
   galleries, bamboo, pines, cavern with oculus and wisteria.
2. Pond glow sheet blew out white -> dark water with a moon-reflection streak and faint ripple rings; leak windows read
   as blobs -> thicker dark lattice, dimmer moonlight behind; oversized grotto glow -> moss specks and moon
   mushrooms; holes round the lotus inlay -> a carved ring; black empty lawn -> pebble-mosaic paths, river-stone
   edging, grass tufts, moon lilies; grey blossom -> smaller, pinker puffs.
3. Both gate openings poked above their wall -> 15.6-stud gatehouses with brick-bracket friezes, medallions and
   name boards; the vase door scaled to fit; blossom pinker.

## Nocturne, the Hollow Moon (mob_nocturne.py), 2026-12-24
References: the luna moth (Actias luna): eyespots on both wing pairs, long twisting hindwing tails that confuse bat
sonar (National Geographic, UF/IFAS Featured Creatures), lime-to-lilac wings, a plum costa and a furry white body;
Mothra-style kaiju moths; Genshin and Ghibli moonlit spirit designs.
1. First pass: fan-grid wings (root fur, lilac gradient, plum costa with a gold line, veins, a submarginal line, a
   fringe, eyespots), a skinned body, a lathe head, antennae, legs, and a halo ring.
2. A spiky ruff -> clumped fur tubes in 3 rings; black-hole eyes -> anime eyes (indigo shading to a violet iris, a
   specular highlight, a glint); spider legs -> legs tucked under the thorax as a flying moth holds them, gold feet.
3. The eyes pushed out of the head; noise mottling on the wings; the halo moved behind the head, with a glowing
   crescent; twisted hindwing tails ending in a comet glow.

## Duskmoth (mob_nocturne.py dusk), 2026-12-24
1. First pass, built at Nocturne's scale factor -> a giant head and invisible dark wings.
2. Built full size, then scaled down at export (OUT 0.26); indigo-and-amber palette, brighter.
3. Wings collapsed (the wing root lay outside the outline): ray_hit takes the far intersection; a coarser wing grid
   (17k -> 7.4k triangles).
4. (User note: "change the eyes... glowing a different kind") Ember compound eyes instead of Nocturne's anime eyes:
   a hex facet lattice in plum-to-garnet with amber eyeshine, a burning amber iris ring, a cat-slit pupil and a
   four-point star spark. The ring filled the eye and read as a target, and the facet base rendered black.
5. A smaller, finer ring that is thicker at the bottom like a lit lower lid; a fuller almond slit; brighter garnet.
6. Facets didn't show (the 14x5 eye lathe couldn't carry vertex colour) -> a 36x17 eye.
7. Facets are invisible at in-game size anyway and the body reached 5980 triangles -> a 22x11 eye (4556); the
   glossy garnet orb keeps a faint facet shimmer.

## Moonwell Heart set (room_heart.py), 2026-12-24
References: Genshin's Enkanomiya (Greek-style white stone, columns, dark sky), Elden Ring's Moonlight Altar and
Cathedral of Manus Celes (a ruined moon cathedral, an astrolabe sighted on the moon), Egyptian star-painted temple
ceilings, the Pantheon's oculus, the luna moth for the floor mosaic.
1. Concentric moonstone paving, gold rings, 12 moon phases, a gold luna-moth mosaic, brazier sigils; a two-tier
   moonwell dais with glowing water and a crescent cradle; 20 Ionic columns (5 broken, drums fallen) with silk
   swags; lancet windows with moth tracery; the Hollow Moon relief and altar; a star-painted vault, ribs, an
   oculus ring with runes, cocoon lanterns; stone wings, rubble, ivy, silver grass. Found: the windows blew out
   white, the silk hems' glow read as lightning, the new-moon disc read as a hole, the statue wing as a surfboard.
2. Leaded, deeper-violet glass; dew beads on the hems; lighter phase discs; lilac wing fields inside the gold moth
   (so it reads from above); gold bands, moon finials and star charms on the cradle; stars in the Hollow Moon's
   bite; a scalloped wing outline. The wing still read as a band (its outline ran diagonally).
3. The wing redrawn as a moth forewing (a triangle: root, hooked apex, tornus) with gold veins and an eyespot;
   lighter wing fields. FitSet: phantom floor 0.4%, walk-through art 1.2%. LightMeter: light 0.44, glare 73,
   bloom 27% (in the moonlit budget).
