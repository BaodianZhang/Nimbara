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
