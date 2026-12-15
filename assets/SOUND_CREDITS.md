# Sound sources

All free for commercial use. Everything is CC0 (public domain, no credit
required) except the story music, which is CC-BY 3.0 and must be credited in
the game's credits with the line given. Kept here so we always know where each
file came from.

| File | Source | Changes |
|---|---|---|
| `sounds/title_bell.wav` | Versilian Community Sample Library, Gong 1 (mf) — https://github.com/sgossner/VCSL | Cut to 16 s with a 5 s fade, 16-bit |
| `sounds/button.wav` | Versilian Community Sample Library, woodblock, pianissimo (wood_click_pp_rr1) — https://github.com/sgossner/VCSL | Cut to 0.3 s with a 0.1 s fade, gently low-passed (5 kHz), 16-bit |
| `sounds/lamp_light.wav` | "Catching fire" — https://opengameart.org/node/78908 (CC0) | Decoded from OGG to 44.1 kHz stereo, low-passed twice (3.5 kHz), 0.01 s fade-in and 0.18 s fade-out, peak 0.2, 16-bit |
| `sounds/lamp_crackle.wav` | "Fire crackling" — OpenGameArt (CC0), kept in art_bases/sound_candidates/fire/oga-fire-crackling | First 1.3 s, low-passed twice (5 kHz), 0.01 s fade-in and 0.5 s fade-out, peak 0.35, mono 16-bit (tools/sound/make_story_sounds.py) |
| `sounds/spark_chime.wav` | Made for the game (tools/sound/make_story_sounds.py): four inharmonic partials over G6 dying away | Peak 0.3, 2.2 s, mono 16-bit |
| `sounds/story_rain.wav` | Made for the game (tools/sound/make_story_sounds.py): filtered noise and drops, seamless 7.5 s loop | Peak 0.45, mono 16-bit |
| `music/title.ogg` | "Orient Peace Valley" by Tozan — https://opengameart.org/content/orient-peace-valley (CC0) | None; marked to loop when imported |
| `music/story.ogg` | "RPG - Misty Mountains" by HitCtrl — https://opengameart.org/content/rpg-misty-mountains (**CC-BY 3.0**). Credit line: "RPG - Misty Mountains" by HitCtrl (opengameart.org), CC-BY 3.0 | None; marked to loop when imported |
