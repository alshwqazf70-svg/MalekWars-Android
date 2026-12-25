# The arena: what each world is made of

Everything here is drawn with GL Compatibility materials so the game runs on
the same low-end phones the prototype targeted. Nothing below touches the
simulation: the road, the lane width and the physics stay flat and exact, and
the scenery is decoration only.

## Per world

| layer | oasis | beach | night | dunes | canyon | volcano | crystal | sakura | jungle | sunset |
|---|---|---|---|---|---|---|---|---|---|---|
| sky dome gradient | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| sun disc + 3 shafts | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| ridge layers (parallax) | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 3 | 3 |
| weather particles | 110 | 150 | 190 | 170 | 120 | 180 | 160 | 200 | 150 | 120 |
| water shader | – | sea | – | – | river | lava | sea | – | sea | – |
| viaduct piers | – | – | – | – | ✓ | – | – | – | – | – |
| colour grade + vignette | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

- **Sky** – an inverted sphere with a two-colour gradient plus a soft sun disc
  and halo. Cheap, no sky shader with radiance; it reads as painted sky.
- **Shafts** – three additive quads leaning out of the sun. They are fake: no
  volumetric light, no shadow rays, and they cost three draw calls.
- **Parallax** – three rows of low-poly ridges at increasing distance, each
  tinted further toward the sky colour. Real perspective supplies the parallax;
  there is no scrolling shader and nothing to keep in sync with the camera.
- **Weather** – one `CPUParticles3D` per world, capped at 200 particles, with
  the count per world in the table above. Rain, snow, sand, ash, petals, leaves
  and motes all share the same emitter code.
- **Water** – a shader with a depth gradient, rolling foam lines along the shore
  and a fake sky reflection (a fresnel-ish brightening at grazing angles). No
  planar reflection pass, no refraction.
- **Viaduct** – piers and a deck arch under the road, drawn only for worlds
  whose `land` is `bridge`. Display only: the road stays flat for the sim.
- **Grade** – a full-screen canvas shader with a world tint and a vignette.

## Keep damage

Each keep has three models (whole, cracked, ruined) swapped at two-thirds and
one-third health, plus a shake on every hit and stone debris knocked off on
about a third of the hits. Gates are holograms: an additive scan-line panel with
a lit edge over a dark backing so the caption always reads.

## Quality

`shadows` in `LevelView.build()` is the quality gate. At quality 0 the vignette
is turned off and the tint is halved — the picture gets *flatter*, never darker,
and the weather, sky, water and piers stay exactly as they are. Particle budgets
do not change with quality, because they are already capped at 200.

## Footfall dust

One emitter for the whole army at the cannon line, 128 particles, switched on
while more than 24 soldiers are alive. A thousand soldiers cost the same air as
ten.

## Not done

- Reflections are faked (see above); there is no real-time reflection probe.
- The god-rays do not react to the camera; they are static quads.
- No per-world music hook here — that lives in the audio work.

## Text, sound and touch (phase 6 notes)

- **Right-to-left numbers** – every ratio and signed number goes through
  `Loc.num()` / `Loc.num2()`, which wrap it in U+2066 … U+2069 (LTR isolate).
  That is what stops Arabic from showing "300 / 0" and "40+" instead of
  "0 / 300" and "+40"; `test_numbers_are_isolated_left_to_right` pins it.
- **Banner** – long Arabic warnings now wrap inside the banner band instead of
  overflowing onto the row below.
- **Music layering** – one bed (`music`) plus an octave-up layer played on a
  second `AudioStreamPlayer`; `Audio.set_intensity()` fades the layer in with
  the size of the army (−26 dB to −9 dB). Boss fights swap both to
  `music_boss`. No second asset was needed or faked as "composed" audio.
- **Haptics** – `Platform.vibrate()` (30 ms on a keep hit, 50 ms on a keep
  falling), disabled with the haptics setting, silent on desktop.
- **Not done in this pass** – animated VAT-idle art on armory cards (the cards
  animate in but do not render a live model), and per-world music variation.
