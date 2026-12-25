# Combat feel research (task 013, 2026-12-24/25)

This file collects the sources behind the sword effects, kill effects, lock-on, movement and move concepts,
and what was taken from each. Links are given where they were read directly; the rest are named by site and
topic.

## Sword slash look (Slash3D, AnimeSlash)
1. **The user's reference video**: a Candletales Unity VFX Graph anime-slash breakdown. It builds the slash
   in 7 layers, and AnimeSlash follows that order:
   - an arc mesh with square UVs
   - the texture sliding along the arc (UV offset 1→0)
   - noise erosion (0.3→1)
   - an HDR edge highlight
   - a wind layer (bigger, stretched noise)
   - sparks that follow the tangent
   - an impact-line quad on finishers
   - crits recolour only.
2. [League of Legends VFX style guide](https://nexus.leagueoflegends.com/wp-content/uploads/2017/10/VFX_Styleguide_final_public_hidpjqwx7lqyx0pjj3ss.pdf):
   use several hues with a wide saturation range, and keep shapes readable before adding detail. This is why
   each blade gets a hue-shifted deep wind layer and a complementary accent on sparks.
3. [Mega Cat Studios: filmic colour](https://megacatstudios.com/blogs/press/juicier-teleporters-filmic-color-space):
   a white-hot core inside a saturated body.
4. [realtimevfx forum: HDR colour turning white](https://realtimevfx.com/t/vfx-graph-color-intensity-become-white-only/21679):
   keep the body's intensity low enough to hold its hue, and let only the edge blow out.
5. [80.lv: VFX staples, shape, colour, motion](https://80.lv/articles/vfx-staples-shape-color-and-motion/):
   fast-in, slow-out timing; one dominant shape per effect.
6. [Unreal forums: anime sword slashes](https://forums.unrealengine.com/t/mythforge-games-anime-sword-slashes-vfx/2880205):
   sharp crescent silhouettes, dry-brush breakup, flat tilted planes rather than tubes.
7. [80.lv: Elden Ring-inspired combo](https://80.lv/articles/vfx-artist-reveals-an-elden-ring-inspired-combo-attack-created-in-ue5/):
   each hit of a combo gets its own effect, and the finisher is the largest.

## Hits and kills (KillFx, hit-stop)
8. PC Gamer on Avowed's hit-stop: freeze both attacker and target for a few frames on heavy hits.
9. Game-juice write-ups (freegamesprites): flash, shake, particles and pause, layered together.
10. dev.to, "trauma"-based screen shake: shake grows with the square of the trauma value and decays smoothly.
11. Game Developer, "enemies that feel okay to kill", and PC Gamer on death animations: a death should read as
    the result of the player's hit. KillFx holds a white frame, cuts along the swing's line and splits the body
    along it, then sends soul wisps back to the killer.

## Lock-on (LockOn)
12. UX Collective on Elden Ring's lock-on: frame both the player and the target, move the camera smoothly
    and never snap.
13. Game Developer, third-person camera: a damped yaw spring, pulling in before walls, keeping the player's
    pitch.
14. critpoints, and bugnet/Wukong focus write-ups (dotesports, gamepressure, UX Collective): a clear target
    marker on the ground plus a head marker; the old reticle and duplicate health bar were removed.

## Movement (Moves)
15. Orange Duck (Daniel Holden), "spring-it-on" movement: model velocity with critically damped springs, so
    starts and stops ease in and out. This gives the 0.22 s start ramp and the ~0.2 s stop glide.
16. Physics-driven procedural lean (Vulkan sample and Unreal Game Animation Sample): lean and bank come from
    the body's real acceleration, not just its speed.
17. Game Developer, smooth character movement, and Roblox DevForum threads on "heavy" movement and
    GroundController AccelerationTime: Roblox Humanoids reach full speed instantly and stop dead, so the ramp
    and glide have to be scripted. Measured in this place, the Humanoid only accepts a move command during the
    render step.

## Move styles (concept sheet, not implemented)
18. Demon Slayer's breathing-style effects and their ukiyo-e roots (thepopverse on the Hokusai influence):
    flowing water ribbons, flame wheels and thunder dashes drawn as bold shapes.
19. Black Myth: Wukong (staff slams, clone strikes, the focus build-up) and Genshin Impact (elemental bursts
    with rune circles, light pillars and anemo vortices). These set the feel only; every move on the sheet is
    original.

Sheet: `screenshots/move-concepts-20-2026-12-25.jpg`, made by `tools/blender/styles_sheet.py` and
`styles_compose.py`, 5 revisions:
- r2: tighter camera and saturated glow
- r3: the wave, the X cut, frost colour and the volley angle
- r4: no layer flicker, see-through ghosts
- r5: final balance
