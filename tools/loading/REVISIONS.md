# Loading screen revisions (2026-12-24)

Preview tool: `python tools/loading/preview.py <dawn|moonveil|thornwild> tools/blender/out/loadprev.luau`, sync the
file to ServerStorage.NimbaraDev.LoadPreview, require a clone in Edit, capture the Edit view. Builds the real
screen from Loading.client.luau into StarterGui._LoadPreview, no playtest needed.

1. Painted scene from frames: 3-stop sky, stars, orb + halo, clouds, 3 islands, motes, vignette, Garamond title,
   comet progress line. Crude: pill islands, title washed out, banded halo.
2. Island strata rows, puff clouds, many-disc halo. Clouds sized wrong (giant pills); title still faint.
3. Found the cause: a CanvasGroup renders big text washed out; text moved above the painting.
4. Triangle helper (clipped diamond) for pines and island cones; opaque sky-tinted clouds (no ring overlaps).
5. Found the CanvasGroup washes out the whole painting (test squares in/out): dropped it, per-element fades.
6. Smoother 22-disc halo, darker far islands, waterfall.
7. Thornwild theme checked.
8. Per-destination layouts and trees: blossoms on Moonveil, dense pines and thorn spires in the Thornwild.
9. Crescent bite coloured to the halo-lit sky exactly; edge-free title glow; small island moved off the text.
