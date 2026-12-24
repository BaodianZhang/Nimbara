# Moonwell Sanctum (dungeon) and the Eclipse Stag (world boss): plan (task 019, started 2026-12-24)

User brief (2026-12-24): "I want a dungeon, and also a boss that you can go to from the moonveil." The dungeon
takes 10-20 minutes, has unique things in it (not just attacking monsters), is worth playing for, fun and exciting,
inspired by Skyblock or Genshin. Models must be good; use Blender, research references online, revise as many
times as needed, with analysis.

## What the references teach (research, 2026-12-24)

- **Hypixel SkyBlock, the Catacombs:** a floor is a set of connected rooms: mostly combat rooms, plus at least two
  puzzle rooms (never the same puzzle twice in a run), traps, and *secrets* hidden in rooms. A run is scored on
  skill (deaths, failed puzzles), exploration (rooms cleared, secrets found) and speed; the grade (S+ at 300)
  sets the reward chests: three always appear, up to three more for a high score. Lesson: **a score that rewards
  exploring and playing well, and chests that show the reward for it**, are what make a run worth repeating.
- **Genshin Impact, domains:** short instanced challenges with a twist that changes how you fight (ley line
  disorders: a hazard that chases you, a buff for one kind of play), some unlocked by a puzzle (lit braziers,
  mirrored light, timed platforms). Lesson: **each room changes one rule**, so the fighting stays fresh; puzzles
  are spatial and readable, not trivia.
- **Boss design (Death's Gambit readability talk, boss-phase write-ups):** readability is what makes a fight fair:
  every attack has a tell the player can learn; you lose to your timing, not to unclear visuals. Each phase
  changes the boss's behaviour and the arena; a boss that acts the same from full to zero is boring. Teach one
  pattern alone before combining two.

Sources: hypixelskyblock.minecraft.wiki/w/Dungeon_Puzzle_Rooms, hypixelskyblock.minecraft.wiki/w/Dungeon_Loot_Chest,
genshin-impact.fandom.com/wiki/Ley_Line_Disorder, gamedeveloper.com/design/die-die-die-boss-battle-design-in-i-death-s-gambit-i-,
molbv.github.io/blog/2025-07-08-boss-phases.html, gamedeveloper.com/design/enemy-attacks-and-telegraphing.

## Where they are

- **Moonwell Sanctum**: under the new island. Its door is the Moonwell in the Moonlit Hollow (the grotto behind the
  waterfall): a sealed basin that opens to a party. The sanctum itself is built away from the island (its own
  cavern), reached through the well, so it never cuts into the island above.
- **Eclipse Stag**: a world boss at the Moon Shrine on the new island. It comes when the sky reaches full
  moonlight (MoonveilSky, once every 24 minutes), or earlier when players offer Moon Shards at the shrine. Anyone
  on the island can join the fight.

## The run (about 15 minutes, 1-4 players)

| # | Room | The rule it changes | Time |
|---|------|---------------------|------|
| 0 | **Well Stair**: the descent, a calm spiral down past glowing water | none: the run timer starts, the party gets the **Moonlantern** | 1 min |
| 1 | **Gloom Gallery** | dark hall; **Gloomlings** (shadow wisps) can only be hurt inside the Moonlantern's light. One player carries it (pass it with a prompt) | 2-3 min |
| 2 | **Tidewheel Cistern** (puzzle) | three tide wheels raise and lower three basins; set them so the lotus platforms line up across the cistern. Tidepins snap at whoever stands still | 3 min |
| 3 | **Hall of Mirrors** (puzzle) | turn the mirror statues to carry a moonbeam to the sealed door; the beam also burns Gloomlings it crosses | 2-3 min |
| 4 | **Bloom Court**: mini-boss **the Lotus Knight** | its petal shield breaks only when the beam or the lantern touches it; then it can be hurt | 3 min |
| 5 | **Moonwell Heart**: boss **Nocturne, the Hollow Moon** (a great moon moth) | three phases; its wing gusts push you; in phase 3 it eats the light, so the lantern keeps the party alive | 4 min |

- **Secrets** (SkyBlock): five spirit butterflies hidden off the main path (behind a waterfall curtain, on a high
  ledge, in a cracked wall, under a lotus, in a lantern). Each raises the score; all five open a hidden chest.
- **Score and grade**: speed + secrets + no deaths + no failed puzzles, S+ / S / A / B / C. Shown at the end.
- **Reward chests** (earned, never bought, nothing random sold for Robux): the Moon Chest always; the Silver
  Chest at A and above; the Radiant Chest at S and above. They hold Moonsilver (new), Moon Shards, coins, Combat
  xp and, rarely, a Nocturne Scale. First clear each week doubles the Moonsilver.
- **Worth it**: Moonsilver and Nocturne Scales forge the **Moonveil Blade** (a new top sword) and Moonsilver armour
  at a Moonforge on the new island; the Eclipse Stag drops the Stag's Crown (a cosmetic) and Moonsilver.
- **Wipes and leaving**: a party that falls gets back up at the last room it reached (twice); a third wipe ends the
  run with the chests it earned so far. Leaving is always possible from the room's exit stone.
- **Instances**: one sanctum per Moonveil server, built once; a party enters together, others wait at the
  Moonwell (it shows the time left), and the run ends in 20 minutes at most. More copies later if it is busy.

## The Eclipse Stag (world boss, about 5 minutes)

- A great white stag of moonlight with crescent antlers. Phase 1: charges along marked lines, antler sweeps.
  Phase 2 (66%): moon phases cross the arena (dark bands that hurt; stand in the lit ones), it calls two
  Petalwolves. Phase 3 (33%): the eclipse: the arena goes dark except for the shrine's light circles; it leaps
  between them. Every move has a body tell and a ground mark (MobFx/AbilityFx). Rewards to everyone who helped.

## How the models are made

- **Blender, headless**: `blender -b -P tools/blender/<model>.py -- out.png` builds the model in Python (no hand
  work), renders a moonlit preview I can look at (Studio's viewport captures blank), and exports the mesh
  (vertices, vertex colours, triangles) to a Luau data module. Every model gets at least three render-revise passes,
  judged against reference photos and the style guide in PLAN.md (soft silhouettes, bevelled stone, moss, trims).
- **In game**: MeshForge builds the exported meshes on the client (baked static, as ForgeDress does), so nothing
  is uploaded to the user's account. The server holds invisible collision proxies (simple parts) that FitCheck
  checks against the mesh, and creatures are rigs of invisible jointed parts with the meshes welded on.

## Milestones (each tested in Play, FitChecked, committed and pushed)

1. Blender -> Luau mesh pipeline, proven on one temple piece (an arch) through FitCheck in game.
2. The sanctum's cavern and temple kit (stair, arches, pillars, lanterns, doors, mirrors, tide wheels, lotus).
3. The run system: entry, party, timer, score, checkpoints, chests.
4. Rooms 1-3 mechanics, one at a time, each playtested.
5. The Lotus Knight, then Nocturne.
6. The Moonforge and the Moonveil Blade.
7. The Eclipse Stag.

## Redesign v2: anime, cinematic, architectural (user brief 2026-12-24, evening)

"Make sure it has new monsters, not old monsters. Redesign the room, it just looks a bunch of rectangles and squares.
Designed as an architect, glowing in the dark, cinematic, anime stylish, revise as much as you need, references
players like, a different style."

### What the references say (research 2026-12-24)
- **Genshin's Enkanomiya** (the moon-and-sun sunken kingdom players rate among Genshin's best areas): pale stone
  architecture in a black abyss, light itself is the puzzle (Whitenight/Evernight), glowing barriers and glyphs mark
  what matters, and the map is vertical (bridges, chasms, platforms). Lesson: **pale shapes against deep dark, with
  glow lines that lead the eye**.
- **Anime environment lighting** (80.lv anime-scene analysis; Orbitals' anime rendering; Team Fortress 2's
  readability paper): the anime look is mostly *colour design, exposure and bloom*; one strong key light and a rim,
  not many lights; hard light edges are what people remember; silhouettes stay readable by value and hue contrast.
  Emitters stay flat-coloured and the bloom sits around them.
- **Roblox dungeon hits (Arise Crossover and similar)**: a chain of distinct rooms ending in a boss room, a clear
  15-minute run. Lesson: every room must look different at a glance, so the run has a sense of travel.

### Art direction
- **Palette:** moon-white stone (226,228,240) with cool lavender shadow (150,156,196) and deep indigo (54,56,98);
  thin gold trim (232,196,120); glow in two colours only: moon cyan (120,230,255) for paths and magic, warm
  lantern gold (255,206,130) for safety. Black-blue void below and above.
- **Cel stone:** big clean shapes, bevelled, colour banded in 2-3 flat steps (no gritty noise), a pale top light
  band on every edge facing up (the anime "rim").
- **Glow geometry:** inlaid rune channels in floors, edge strips on stairs, arch keystones and the moonbeams, built as
  separate meshes drawn in Neon so Roblox's bloom does the anime halo.
- **Sanctum lighting:** inside, the client switches to a sanctum grade: dark ambient, strong bloom, a saturation
  lift, light fog in the abyss, so pale stone and glow lines carry the scene.
- **Shapes, not boxes:** circles, octagons, pointed moon arches, domes with ribs, bridges over voids, stairs, tiers,
  floating stone rings. Each room has one focal point the doors line up on.

### Rooms v2 (same footprints and order; each its own Blender-built set piece)
1. **Moonwell Rotunda**: a round hall of 12 slender pillars and moon arches under a ribbed dome; a column of
   moonlight falls through the oculus onto the Moonlantern in a glowing basin; rune rings in the floor; a round moon
   gate north.
2. **Bridge of Lanterns** (Gallery): a long bridge across a black abyss with glowing mist far below; broken arcades
   stand in the void on both sides; 8 stone lantern towers on side bays (the lanterns to light); Gloom monsters.
3. **Tidewheel Cistern**: a round flooded amphitheatre, terraces stepping down to luminous water, three great tide
   wheels, falls of light from the walls, lotus pads.
4. **Hall of Mirrors**: an octagonal crystal hall, mirror statues on a star-patterned floor, beams of light.
5. **Bloom Court**: a garden court under a great oculus, a glowing moon-blossom tree, petal paths.
6. **Moonwell Heart**: a vast round arena on a pillar over the abyss, floating rings, a huge moon behind the boss.

### New monsters (new models and animations, not recolours)
- **Hollowmask** (Gallery): a floating porcelain fox mask with crescent eyes, a cloak of ink ribbons and two clawed
  shadow hands. Hides in shadow (the light rule). Hand slashes, fox-fire bolts, blinks.
- **Koi Wraith** (Cistern), **Mirror Sentinel** (Mirrors), **Lotus Knight** (mini-boss), **Nocturne** (moth boss).
- Each is built in Blender with render-revise passes, exported to the game as separate jointed pieces, and animated
  per kind in MobFx.

Sources: genshin-impact.fandom.com/wiki/Enkanomiya, primagames.com/gaming/genshin-impact-whitenight-evernight-puzzles,
inverse.com/gaming/genshin-impact-chasm, 80.lv/articles/anime-art-analysis-how-to-create-vibrant-scenes-in-unreal-engine-5,
unrealengine.com/tech-blog/stepping-inside-a-retro-anime-inspired-game-a-look-into-the-rendering-of-orbitals,
cs.princeton.edu/courses/archive/fall07/cos597B/papers/mitchell-team-fortress.pdf,
sportskeeda.com/roblox-news/arise-crossover-dungeons-locations-spawn-details.

### The Tidewheel Cistern (built 2026-12-24: tools/blender/room_cistern.py, server SanctumCistern)

References: Chand Baori (Abhaneri) for the inverted pyramid of landings, the little double flights that make its
triangle pattern and its pillared fourth side; Mughal cusped arches and jali screens; Japanese suisha wheels;
Genshin's Enkanomiya and Fontaine (glowing water at night, wheel and water-level puzzles); Hypixel's puzzle rooms
(a failable, readable puzzle with a reward for clearing it fast).

- Look: rose sandstone in cel bands and gold over deep teal water (the Bridge is white on indigo, so the run
  changes palette room to room). Three tiers step down to a lower terrace round the basin; side walls hold koi
  spouts whose water runs down the tiers, shrine niches with oil lamps, jharokha balconies and star-lattice
  windows, no two bays alike. North: a jali screen with a moon gate between two waterfalls that cascade down the
  tiers, a grand stair under a three-tier arcade (cusped, pointed, round arches) and a moon rose window. A stepped
  octagonal dome with niche rows and gold ribs closes on an oculus; its moonbeam falls on the water. Eight hanging
  brass lanterns in three shapes.
- Puzzle: the basin is three bands; each band's tide wheel (Lotus, Koi, Crescent, each modelled differently) turns
  a quarter at a time and raises that band's lotus pads in a pattern that enters on one lane and leaves on
  another. Only the moon gate's lane leads on, so you solve it from the gate back to the shore (2, 1, 3).
  Sunken pads leave a faint ring on the water. Falling in: the tide carries you back to the south terrace (8% HP).
- Koi Wraith (tools/blender/mob_koiwraith.py): a ghost kohaku koi with gold scale rims and veil fins. Under the
  water no blade reaches it; it rises under whoever stands by the water (a ring marks the landing), leaps and
  knocks them back, and lies stranded for 2.4 s where it lands: that is when you cut it down. Three at once,
  one more per two extra players, respawning while the puzzle is unsolved.

### The Starglass Orrery, Hall of Mirrors (built 2026-12-24: tools/blender/room_mirrors.py, server SanctumMirrors)

References: the Sheesh Mahal of Amber Fort (mirror-inlaid halls lit by one flame), Genshin's Guiding Light
mirror puzzles, the beam-reflection genre (Thinky Games list, TV Tropes "Light and Mirrors Puzzle"), the
parts of an astrolabe (Oxford MHS, Whipple Museum) and armillary spheres (Cambridge HPS, RMG), and Art
Nouveau whiplash curves (V&A, the Met) for the brass.

- Room: an octagon (apothem 39.4) under a violet glass dome with glowing constellations and an oculus. The
  floor is a giant astrolabe (moon phases for the zodiac, rete pointers). An armillary orrery turns on a
  stepped dais, its brass lens sending the moonbeam west. Mirror arcades east and west, rose windows on the
  diagonals, niches (planter, celestial globe, sleeping moon cat), Guimard lamp posts and tripod sconces.
- Puzzle: five mirror statues (two veiled maidens, two moon rabbits, an owl on a crescent), each turned in
  45 degree steps with E/R. The beam must reach the crystal lotus receiver below the Moon Seal and hold for
  5 s (charge decays at 10 s). Two routes solve it.
- Secret: bounce the beam into a faint star on the SE wall: a hidden alcove sinks open (3 Moon Shards and
  60 coins each).
- New monster, the Shardveil: a faceted glass spirit with a mirror mask. Its mirror ward turns aside blows
  from the front. It circles at a distance and casts telegraphed shard circles, fears the beam (a touch
  flares it for 38 damage, flings it clear and leaves it dazed and open), and flies into statues to possess
  them and turn them off the road. Three turns of a possessed statue throw it out, dazed.
- Checks: FitSet walk-through art 2.6% (dais rim decor, orrery rings out of reach), phantom floor 1.2% (tops
  of thin lamp posts and sconces). Playtest: beam path, possession, eject, secret, solve and seal all pass,
  with no console errors.
