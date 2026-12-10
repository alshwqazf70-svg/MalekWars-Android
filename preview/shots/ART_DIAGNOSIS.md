# Malek Wars 3D art diagnosis and rebuild — updated

## Cause (from files, not guesswork)

Phone gallery showed a cube torso, sphere head, and board-like siege because **the GLBs themselves were that geometry**.

Evidence from the previous `tools/gen_malek_glb.py` bind pose:

- Body parts called `box()`, `cyl()`, `sphere()`, `cone()` only.
- Head = sphere + three boxes (eyes/nose).
- Torso/hips = boxes. Arms/legs = cylinders. Weapons = boxes.
- `images: []` `textures: []` — vertex color via `baseColorFactor` only.
- ~7–11 primitives, ~2.4k–4k verts.

Gallery did **not** swap in substitutes. `preview/gallery3d.html` loaded `models/malek/<id>.glb`, the same files as `ModelLibrary.instance_unit`. Failed loads were swallowed (`console.error`) with an empty stage — no cube fallback.

Kenney siege (`siege-catapult.glb` etc.) is a CC0 block kit (~6–8 box meshes, shared `colormap.png`). Workshop/unit catapult used those Kenney files.

Lighting was a secondary issue. Axis/scale were not the root cause.

## What changed on branch commit d1213f3

- New organic exporter: `tools/malek_geom.py` + `tools/gen_malek_glb.py`.
- Lofted torso, capsule limbs, head with jaw/nose/eyes/ears, distinct helms/weapons/shields.
- Embedded 512 atlas (`atlas.png`) on every Malek GLB (`baseColorTexture`).
- Original siege: `catapult.glb`, `ballista.glb`, `ram.glb`, `trebuchet.glb` (beams, spoked wheels, ropes) used by game + gallery.
- `preview/gallery3d.html`: same Malek files, filename + texture/skin status, no silent substitute, key/fill/rim lights, front/side/back/¾, touch orbit.
- Bind pose still uses hips/spine/head/arm_l/arm_r/weapon/leg_l/leg_r and the 8 clips.

## Follow-up fixes\n\n- The HTML gallery now disposes replaced model geometry/material/texture resources and ignores stale asynchronous loads after a selection change.\n- CI runs `tools/check_assets.py` to validate GLB integrity and exact game/preview parity.\n\n## Honesty

These are **original stylized procedural meshes**, not hand-sculpted or Mixamo/KayKit characters. Silhouettes are now humanoid (helm, shield, sword, horse) instead of cube-kits. They are **not** yet a realistic knight or AAA character. KayKit Adventurers could not be vendored (Git LFS 403). This art pass remains **not complete**.

CPU previews in this folder are Lambert bind-pose shots of the real GLBs (texture tint approximated by material factors). The GLB files are now the current game/gallery assets; this diagnosis has been updated to reflect that.

## First corrective pass — 2026-12-10

A visual inspection of the committed bind-pose shots exposed a specific mounted-unit defect: the heavy horse coat used a near-black material factor while the shared horse atlas was already dark. The factors multiplied, producing an almost black horse in both the diagnostic renderer and the game. The source generator now uses a mid-value coat tint and adds separate mane, tail plume, saddle/bridle, eyes, and gold barding trim.

CI now regenerates the original Malek GLBs from the checked-in procedural source before asset validation, Android export, and HTML preview packaging. The Android job also uploads a MalekWars-3D-Assets artifact so the exact generated GLBs used by that build can be reviewed.

This is a focused correction, not completion of the art target. The current castle/building kit is still assembled from modular Kenney pieces; unique high-detail buildings, a richer city silhouette, and broader terrain dressing remain the next major art pass. The CI build is not a substitute for checking the refreshed models visually on-device.
