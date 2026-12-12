# Malek Wars art pipeline notes

Original / CC0 only. No claim of visual parity with any commercial game.

## P0

1. **Blade** — `Mesh.blade()` is a flattened diamond (8-vertex spine/edge rings, thickness ~0 at the tip, fuller groove). Sword / scimitar / dagger no longer use round capsules.
2. **WindSway** — Flags still yaw+roll. Procedural trees sway a `crown` child only. Kenney trees yaw in place so the trunk stays planted. No per-frame allocation.
3. **Clips** — Walk/run add hips bob + slight roll. Attack/defend have anticipation + overshoot (≤5 keys). Death eases out. Idle breathes the chest/spine scale. Mirrored in `AnimFactory.gd` and `human_anims()`.

## P1

4. **Skinning** — `_jw` fills up to 4 normalized influences. Shoulder / elbow / knee rings add a small hips/spine weight to cut candy-wrapping. Extra forearm/shin bones were deferred so existing clip node indices stay valid.
5. **Faces** — Brow ridge is in the head loft. Larger eyes, dark outline torus, 1-pixel catchlight. Skin atlas tile has a soft nose-bridge shadow.
6. **Atlas** — `atlas.png` is 1024 (256px tiles) with baked AO on cloth/mail/scale and brushed steel. GLBs still embed a 512 atlas so APK growth stays well under 8 MB.
7. **Materials** — Imported GLBs enable vertex-color albedo only when COLOR_0 exists. Metal fallbacks use `metal_armor.jpg` UV breakup, no normal maps.
8. **Cavalry** — Primary path is `rider.glb` / `knight.glb` / `hero_faris.glb` (baked rider). `make_cavalry` is fallback only. No external horse + scaled swordsman mix.

## P2

9. **Roads** — Hills splat dirt on the straight `|px|<2.4` band and a noise-bent road from the gate toward the map edge.
10. **Water** — Subdivided plane, Compatibility spatial shader (two sines). Foam ring child. Terrain-height foam mask deferred (needs a height sample at scatter time).
11. **Trees** — Procedural canopy is one ArrayMesh of 3–4 blobs. Distant kingdom trees are a MultiMesh. A few unique Kenney/procedural trees remain nearby. Low quality still uses only a couple of unique instances (no extra draw-call spike).
12. **Buildings** — Fallback hall/keep get cornice trim, warm window panes at med+, chimney smoke as 3 alpha quads. Sibling MeshInstance3Ds sharing a material merge via SurfaceTool.
13. **Shadows** — Capsules/spheres/buildings/trees cast at med+; low stays off.

## P3

14–15. **Troop blobs** — 5–9 full units (quality gated) plus impostor billboard cards. Cap 14 visible. Distance LOD inside `make_unit` was deferred; blobs are the mass case.
16. **Merge** — `_dress_fallback_building` concatenates static box meshes per material.

## P4

17. **Attack** — Spine squash/stretch (~120 ms) and `unit_flashed` + white albedo pulse on `begin_attack`.
18. **Death** — Fall clip + 60% sink + albedo alpha fade over 1.2 s.
19. **Skill crater** — Iron-tinted decal quad, alpha 0.35, fades in 4 s beside the existing burst.

## Deferred on purpose

- 14-bone twist helpers (would require regenerating every clip index).
- Per-unit camera-distance impostors in `UnitActor`.
- Foam only where terrain height < 0.15 (needs a shared height field).
- Merging Kenney GLB interiors (different materials / imported meshes).

## Phase A — foundation (2026-12-10)

- Terrain uses `ArtMaterials.ground_splat`: grass/dirt JPEGs mixed by vertex colour (r > g → dirt). Kingdom roads are the height-mesh splat, not a hovering full-length plane.
- Kingdom pond (`TerrainFactory.make_water`) at the east garden, grass holes so blades do not pierce the surface.
- Inhabited props: well, cart, market stalls, barrels, crates (`MeshFactory.make_*`). Plaza uses stone albedo.
- HTML `preview/kingdom3d.html` dresses the same pond/props and a rim of hills.

## Verify

`python3 tools/check_assets.py` → `ASSET_VALIDATION_PASSED` after regen.

Headless Godot tests are unchanged in API; run in CI (no local Godot binary here).


## Phase D — combat VFX hardening (2026-12-11)

- Arrow cone orientation is verified against the generated CylinderMesh vertex data: Godot's cone apex is on its local -Y end, and the -90° X rotation points that apex along projectile -Z. The projectile also faces its initialized target heading immediately at launch.
- Projectile trails now use a per-parent bounded pool (14 nodes at medium, 28 at high; disabled at low). Each trail reuses its SphereMesh and StandardMaterial3D; no full get_children() scan or new mesh/material per trail spawn.
- A projectile initializes its heading from a live target. If that target dies or is freed in flight, the projectile continues along its last valid heading; a projectile launched without a usable target retires instead of freezing.
- Runtime coverage checks low/medium/high budgets, trail reuse across arrow→boulder, arrowhead forward orientation, dead-target continuation, orphan retirement, and the 28-node pool cap / unique references.
- These are code/runtime checks, not device FPS measurements. Android device profiling remains outstanding.


## Phase E — siege collapse verification (2026-12-11)

- Structure death is tested through `UnitActor.take_damage()` → `_die()` → `died` signal → `BattleController._on_died()`, not only by calling the controller callback directly.
- Regression assertions verify that gate, north/south wall, and watchtower intact visuals are hidden; each wall segment owns independent breach state; and repeated death notifications do not duplicate a segment's wreckage.
- CI capture now saves in-engine screenshots after the north wall, south wall, and north watchtower collapse, in addition to the gate breach and combat VFX views.
- Wall movement assertions distinguish a released north flank from an intact south flank. They test the siege navigation gate/hold decision; full device pathfinding and physical troop movement still require visual/device playtesting.
- Debris remains deterministic, low-cost mesh fragments animated by tweens. No rigid-body pile simulation or extra lights are introduced.


## Phase E — independent debris identity (2026-12-11)

- Each destroyed fortification now leaves a uniquely named persistent node based on its structure ID: `wall_north_debris`, `wall_south_debris`, `watchtower_north_debris`, and `watchtower_south_debris`. Repeated death notifications still cannot duplicate a segment's debris.
- The navigation regression checks the intact south wall before destroying it, while the north breach is already open. The previous test ordering had destroyed both walls before asking whether the south wall still blocked movement.
- Runtime CI verifies independent debris identities/counts, one-time spawning, and the north-open / south-intact route distinction.

## Phase F — camera, touch, UI and quality (2026-12-11)

- Repaired the malformed mouse-motion branch in `IsoCamera.gd`; mouse motion is now a sibling input branch rather than an incorrectly nested branch under mouse-button handling.
- Mouse and single-touch panning share one clamped pan routine and retain a decaying inertial glide. Switching from a two-finger gesture back to one finger resets the drag anchor to avoid a camera jump.
- Disabled mouse-from-touch emulation so native `InputEventScreenTouch` / `InputEventScreenDrag` reach the camera and two-finger pinch remains available on Android. Runtime tests synthesize two touches and a drag to verify zoom.
- Kingdom/world double-tap recenter defers the first world tap for the double-tap window; a second nearby tap cancels the pending world action and recenters. Battle keeps double-tap recenter disabled so taps continue to command the army.
- Kingdom's four stacked top controls use 56px hit rectangles. World and battle recenter controls already use the same minimum target; bottom navigation remains 92px tall. The kingdom home camera now starts at distance 32 / height ratio 1.0 / FOV 38 so the keep and more of its surrounding settlement fit in the initial portrait view.
- Quality profiles are exercised in runtime tests: low = 30 FPS cap / MSAA off / 0.75 3D scale; medium = 45 FPS / 2x MSAA / 0.9 scale; high = 60 FPS / 2x MSAA / full scale. The Arabic FPS/quality meter defaults on and can be toggled from kingdom settings.
- CI run #292 passed asset validation, Godot import, unit tests, scene tests, runtime integration (including kingdom lighting and home-camera framing), main-scene boot, siege and kingdom screenshot capture, and Pages preview deployment. Android APK export was intentionally skipped on this branch.
- Visual review led to a kingdom-only lighting pass: directional key energy 0.86, ambient energy 0.40, fill/bounce 0.11/0.07, tonemap exposure 0.88, and reduced glow; the kingdom ground/sky palette is darker. A comparison of the in-engine CI screenshots showed mean luminance falling from 0.692 to 0.673 and the share of pixels above 0.90 falling from 24.3% to 20.0%. Stone detail is more readable, though the scene remains intentionally bright and still needs real-device review.


## Phase G — Kingdom art pass (first integration)

- Added two tier-2 Kenney-kit modular stone watchtowers flanking the main settlement gate. They use the existing CC0 Castle Kit modules assembled by `ModelLibrary.building("watchtower", 4, quality)`, scaled to fit the gate frontage and gated by the existing quality density.
- Added two full skinned Malek shield-infantry GLB guards at the gate entrance. These reuse the authored troop model and idle clip rather than introducing new procedural character meshes or third-party character art.
- Added runtime scene assertions for exactly two gate watchtowers and two authored gate guards. The main gameplay systems, building IDs, tap targets, and battle scenes are unchanged.
- This is the first visual integration pass, not a final art sign-off. CI screenshot review and Android-device performance validation remain required.


## Phase G — Castle silhouette and exposure pass

- The main keep now has four corner towers at every tier (previously two at tier 1), with a coordinated terracotta / blue / teal / warm-red roof palette. Tower roofs are explicitly named and counted by the runtime scene test.
- Reduced the pale stone tint on curtain walls, gatehouse, tower crowns and keep; added two recessed facade windows, projecting stone sills and a timber lintel to break up the keep's broad flat facade.
- Kingdom lighting was reduced independently of other biomes: key light 0.68, ambient 0.32, fill/bounce 0.075/0.045, tonemap exposure 0.76, lower glow. Non-kingdom lighting is unchanged.
- Runtime tests now assert four castle tower roofs and the tighter kingdom lighting/exposure bounds. This is a readability/composition pass on existing CC0 and authored assets; not yet a final visual sign-off.

- CI validation requested after the castle silhouette and kingdom exposure pass; visual sign-off remains pending the resulting in-engine screenshot.


## Phase G — Gate focal point and test correction

- Corrected the castle roof regression scanner to count Godot's auto-suffixed duplicate child names (for example, `castle_tower_roof2`), rather than matching only the first exact name. The previous CI failure was isolated to this overly strict test name check; the model generation, GLB validation, import, unit and scene tests passed.
- Added two named gate torches at the entrance. Their OmniLights remain quality-gated by the existing `MeshFactory.make_torch()` implementation, so Low quality retains the geometry without extra dynamic lights.
- Added a runtime assertion for both gate torches. No APK build or merge.

- CI validation queued for the roof-name scanner correction and gate torch scene additions; final acceptance remains conditional on runtime tests and a fresh kingdom screenshot.


## Phase H — Village outskirts and cottage dressing

- Added a quality-scaled hamlet ring beyond the settlement palisade: 2 cottages on Low, 4 on Medium, 6 on High. Each is a distinct warm-plaster / stone-base home with a colored tiled roof, recessed door, warm windows, chimney, timber porch, fenced yard, small kitchen garden and stepping-stone path.
- Cottage geometry uses the existing Compatibility-safe MeshFactory primitives and cached ArtMaterials; no new external assets, shaders, particles or dynamic lights. Higher quality adds a small woodpile and barrel accent.
- Runtime kingdom-art scanner now asserts houses, fence rails and garden plots are present. This expands the settlement beyond the central radial plaza without altering building slots, save data or public gameplay APIs.


## Phase H — Building identity props and outer environment

- Added role-specific static details to core buildings: barracks training dummies, farm hay storage, lumber log stacks, quarry ore crates, mine timber supports and ore cart, warehouse crates/barrel, academy lectern/books, hospital cot/cross, workshop anvil/hammer and training-ground targets.
- Added a small outer orchard and flower beds on the village verge. These use existing procedural meshes and no particles/dynamic lights.
- Runtime smoke tests now check representative building identity props and orchard/flower dressing. The existing building levels, upgrade logic and building footprint APIs are unchanged.
