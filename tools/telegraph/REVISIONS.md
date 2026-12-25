# Telegraph revisions (tools/telegraph/teledesign.py)

Each pass: render the sheet (appear / 60% / 100% / hit, game camera, sanctum grade), look, fix.

1. First nine designs: Glass, Ink, Foxfire, Ripple, Lotus, Glaive, Moonfall, Wing, Halo. Reads: Glass, Ripple, Lotus,
   Moonfall, Halo good. Faults: arc helper used the x-axis angle convention (Ink streaks and Glaive inner arcs drawn
   off to the side), Wing reads as a heart, cones seen edge-on far away.
2. Arc helper on the forward convention; koi scales follow; Wing redrawn as a 104-degree moth-wing pair with scalloped
   edge, branching veins, eye-spots and a body line; cones and lanes previewed from their origin near the camera.
3. Ink: lilac glowing lip instead of dark ink (Neon can't draw black on a dark floor), 14 bristle streaks, ink pools
   and drips at both ends of the sweep. Previews gain a player figure (2x5 studs) for scale.
4. Ripple, Moonfall and Halo fills softened (rim alpha 0.3 -> 0.24, the 100% frame read as a solid sheet).
5. Glass rim: a crown of crystal points instead of a regular polygon outline (it read as a hexagon, not glass).
6. Glass: a starburst at the point of impact (the first thing that should read); facets in three uneven shades
   (two alternating shades read as a pinwheel).
7. Ink: dry-brush streaks across the whole sweep, not only near the lip (the 100% frame was a flat wedge).
8. Foxfire: kitsunebi flames in two staggered rows replace the arrow chevrons (generic UI arrows).
9. Halo: eight rune marks around the band and 32 sun-ray ticks outside the rim (a plain ring read as a UI circle).
10. Glaive: speed lines following the swing, brighter toward the rim, fading at their trailing ends; they replace
    dotted inner arcs that read as decoration rather than motion.
11. Wing: wing-scale dust shaken off the scalloped edge.
12. Glass: notches of uneven depth at uneven places, some edges left straight (rev 5's regular zigzag read as a gear).
13. Foxfire: thin teardrop outlines read as raindrops; flames are now filled, with a bright inner tongue, a round body
    at the front and a wobbling tip trailing back toward the monster.
14. Halo: moon glyphs (crescent and dot) alternate with the rune (the crossed strokes read as asterisks).

User note (mid-pass): "make some of the areas bigger or longer range ... each area has to be unique ... monsters
shoot arrows, long range, or things that surround you". New shapes and the moves that use them:

15. Lance (new, long range): a 38-stud lane 3.4 wide from a Shardveil past its target; faceted double edges, crystal
    diamonds running toward a barbed spearhead, closer and brighter toward the tip; marks pre-squashed for the lane's
    stretch. Step sideways.
16. Snare (new, surrounds you): drawn round the target, a 9-stud ring with a safe dashed centre; the Hollowmask's
    new move. Step into the middle or out.
17. Snare: bigger flames with a curl (small ones read as arrowheads).
18. Snare: hitodama spirit fires (a round head and a trailing tail) chasing each other round the ring, and the ring
    turns (spin -0.9); filled teardrops still read as paper planes.
Also: Starfall (the Moonfall design drawn small, five at once, landing one after another round the target) for the
Shardveil; the Hollowmask's fox-fire bolt now marks its Foxfire lane (32 studs) and flies exactly down it.
Playtest: Hollowmasks used Snare 8, bolt 5, rake 6 in 25 s; Shardveils cast Glass 6, Lance 3, Starfall 3 in 45 s.

## Nocturne designs (2026-12-24)
N1. Dust (wing-scale shingles in 3 rings with an eye-spot, slow spin), Gust (40-degree cone), Dive (lane with
    antenna-comb edges and moon phases waxing along it), Sanctuary (warm safe pool: dashed rim, inward rays),
    Crescent (beam lane with crescents), Nova (travelling chevron ring, jump it; Telegraphs.wave).
N2. Gust arcs read as grass blades, then as a Wi-Fi icon -> concentric wind-slash arcs.
N3. Gust gained Ghibli swirl curls; the Sanctuary's centre read as a loading spinner -> a four-point star. Safe
    designs keep a steady fill with no last-beat flash.
Playtest: in 15 s Nocturne cycled gust, dive and rain; phase 3 cycled beam, nova and cast; standing still at the
door cost 245 HP in 30 s with healing between.
