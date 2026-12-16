# One server per island

Nimbara is one place file published to several places in the same experience. Each server picks its
role from `game.PlaceId` (`src/server/World.luau`, `Config.Places` in `src/shared/Config.luau`):

| Role | Where | What it runs | Parts (Studio count) |
|---|---|---|---|
| hub | Main place, public servers | Sky Plaza | ~4k |
| island | Main place, reserved servers | your home island, Sky Arena, Gale Spire | ~1.8k |
| moonveil | Moonveil place, public servers | Moonveil Sanctuary only | ~29.8k |
| wilds | Thornwild place, public servers | the Thornwild only | ~22.4k |

Before this, every island server ran all of them at once (~57k parts).

While `Config.Places.Moonveil` / `Wilds` are 0, those adventures keep running on island servers, exactly as
before. Nothing changes in the live game until the ids are filled in.

## Turning it on

1. Studio > Window > Asset Manager > Places > right-click > Add New Place, twice (the dashboard's Add button only attaches existing places). Done 2026-12-16: Moonveil 77900500372876, Thornwild 140375031794952.
   Copy each new place id.
2. Put the ids in `Config.Places` (`Moonveil = <id>`, `Wilds = <id>`), in the repo and in Studio.
3. In Studio: File > Publish to Roblox As... and choose each place in turn (the Main place, then the two new
   ones). It is the same file each time; the role comes from the place id. After any later change, publish
   to all three again so their scripts match.
4. The save data, session lock and home-island codes are shared across the experience, so players keep
   their progress when they travel.

## How travel works

- Sky Gate > Moonveil / Thornwild: teleports to a public server of that place (`World.goAdventure`).
- The portal home inside an adventure: teleports to your reserved island server (`World.goHome`, which always
  reserves on the Main place).
- Sky Plaza button: teleports to a public Main-place server.
- Arena and Gale Spire stay on your island server.
- Portal prompts call `Combat.travel`; `World.routeTravel` wraps it so trips that leave the server become
  teleports (Combat.luau itself is unchanged).

## Testing in Studio

Teleports don't work in Studio. Set the ServerStorage attribute `NimbaraMode` to `hub`, `island`, `moonveil` or
`wilds` before pressing Play to run a single role; clear it for the usual all-in-one playtest. The trip
between servers can only be tested in the published game.

## Known gaps

- Adventure servers still build the Gale Spire (Combat.init gates it on "not hub"; asked Codex to gate it
  on island servers only).
- The Sky Gate list on an adventure server still shows Arena and Gale Spire; picking them takes you home.
- The place file still contains Moonveil's scenery on every place; servers that don't host it delete it
  at startup. Stripping it from the Main place file would shorten load times further.
