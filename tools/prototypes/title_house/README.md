# Title prototype: the house among the clouds, drawn by code

Set aside on 2026-12-09 in favour of the painted picture (assets/title/), kept
in case we go back to it. Floating islands, a pavilion with lanterns, a
waterfall, pines, cranes and sparks, all drawn in ink by code.
`preview.png` shows how it looked in the game.

`title_scenery.gd` was `src/ui/title_scenery.gd`. It used these colours of
`Style`, removed with it: ROCK_FAR 1a1e28, ROCK_NEAR 10131a, SILHOUETTE
0b0d12, CLOUD_SHADE 1a1c26, CLOUD_LIGHT 575c6b. To run it again, put the file
back, add those colours to `Style` and restore its test in
`test/unit/test_title_screen.gd` (islands that float within 6 px).
