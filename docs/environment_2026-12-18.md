# Kingdom environment review — 18 December 2026

## Baseline and provenance (recorded before visual edits)

The latest successful `Build Android APK` run on main was [50133846826](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50133846826), commit `fe309e3ae3312ac69cf85520a7d3fe803a335418`. Its successful Headless tests job captured `tests/capture_kingdom_preview.tscn` in Godot 4.3 GL Compatibility. Downloaded artifact: `MalekWars-Kingdom-Visual-Preview`, ID `17154440609`, 51,513,990 bytes, artifact digest `sha256:0bccf3400bef88cabfd0fc0186e4aca0b4dd5206c3a0bc50d8f0acc01de409cd`.

All 49 artifact image files were extracted into `/tmp/opencode/malek-environment/baseline-ci`. The six kingdom camera images were opened at original resolution; remaining captures and contact sheets were reviewed as labeled image sheets. The `docs/evidence/transformation-before-*` images bundled in that artifact are historical comparisons, not the current baseline. No external reference images are used. Local HEAD `aa25c65` adds documentation to the captured commit. Existing dirty changes to KingdomController.gd and kingdom_transformation_2026-12-17.md belong to the workspace and are preserved.

### Visual assessment

* Strengths: readable medieval silhouettes, bright meadow, turquoise water, clear road hierarchy, existing hills and useful open construction space. Retain the original palette and systems.
* Most noticeable at gameplay distance: a noisy, nearly uniform grass carpet; broad pale north/south roads with an abrupt squared end; sparse disconnected woodland; very similar flattened tree crowns with dark outlines.
* Relief already exists. The world is not simply flat. The central building shelf must remain usable. Outer shoulders have repeated smooth folds, pale uninterrupted slopes and occasional sharp changes in grade. No general mesh crack was established from the screenshots; do not claim one was fixed.
* Grass/earth/stone: soft but muddy transitions, little ecological relationship between tree roots, exposed slopes, water and soil. Loose rock and soil patches read as isolated props.
* Vegetation: some scale variation but repeated crown shape/color; weak understory and overly isolated decorative tufts. Preserve clearings instead of filling every empty location.
* River: the close view shows the strongest defect: a continuous bright cyan ribbon, repeating nearly white foam on one bank, abrupt angular bank intersections, a bare opposite slope and hard brown soil ovals. Pond bank is also an obvious polygonal puddle.
* Roads: existing branches follow the terrain but straight, constant widths and broad feathering look painted on; the primary track abruptly stops in the overview. Keep navigation and public terrain APIs intact.
* Lighting: daylight is already bright and legible. Some canopy and slope shadows are too harsh. Isolated building turntables are darker than the real kingdom and must not be used as evidence of gameplay lighting.

### Implementation inspection

Read actual TerrainFactory, EnvironmentBuilder, ArtMaterials, MeshFactory, StaticBatcher, environmental ModelLibrary entry points, kingdom environment/road callers, resource-node exclusions, path planner, camera, quality presets, project/export settings and terrain/navigation/performance/scene tests. Terrain has cached multi-scale noise, a protected settlement shelf, pond terrace, carved stream, vertex splat and AO; extend these systems. Keep original assets, MultiMesh, batching, visibility ranges, animation LOD, sampling caches, torch budget, low/med/high presets and 30/30/60 FPS caps. Existing ground textures are 512×512 with mipmaps; no larger textures are needed.

`capture_environment_preview.gd` photographs the real developed kingdom with six fixed cameras and low/high/medium scene reconstruction, writing provenance/framing and renderer counters. Run it against the unchanged visual implementation first to obtain matching close-up baselines before any visual edits.

## Implementation, validation and comparison

### Changes and confirmed fixes

| File | Result and purpose |
| --- | --- |
| `scripts/mesh/MeshFactory.gd` | Corrected clockwise canopy winding and outward normals; enabled the existing vertex foliage colors instead of multiplying them by a second dark leaf tint. Fuller indexed lobes use fewer segments. Oak and birch variants provide broad and tall silhouettes. Shared cached foliage materials remain compatible with the controller's duplicated fade materials. |
| `scripts/mesh/TerrainFactory.gd` | Added asymmetric western shoulders and a saddle outside the protected settlement shelf. Woodland litter and damp river margins use normalized terrain weights. The narrower main track fades along its length, replacing the abrupt radial cutoff and overlapping road bands. Branch ribbons vary in width; grass grows in colonies with clearings. |
| `scripts/mesh/EnvironmentBuilder.gd` | Mixed grove species, added a small quality-scaled MultiMesh understory using the existing prop exclusions, and softened kingdom shadow opacity. River edges sample each preset's rendered terrain within the reserved corridor. Terrain-following feathered damp patches replace flattened brown spheres while preserving their names/counts and seeded random sequence. |
| `scripts/mesh/ArtMaterials.gd` | Reduced kingdom grass texture contrast, added broad meadow color variation, subdued repeating shoreline foam, pinned water-edge wave displacement, introduced a cached damp-bank shader, and added subtle path wear/ruts. Original mipmapped textures are reused. |
| `tests/test_scenes.gd` | Added geometric regression checks for outward canopy normals and clockwise faces at low/medium/high quality, supporting indexed and unindexed meshes. |
| `tests/test_kingdom_navigation.gd` | Runs the existing terrain, river, slope, resource access, palisade and bounds contracts at all three quality presets. |
| `tests/capture_environment_preview.gd` | Reproducible real-scene cameras, quality reconstruction, finite/bounded river geometry checks, image output and renderer counters. Save state is isolated by the invocation. |
| `.github/workflows/android.yml` | Captures the six environment views and three quality views, rejects engine/script errors, and uploads `MalekWars-Environment-Preview` with its exact revision and counters. Existing Android/HTML and comprehensive test jobs remain in place. |
| `docs/evidence/environment-2026-12-18/` | Matching comparison images, camera/counter manifests and original PNG hashes. |

Public terrain/mesh entry points, navigation rules, original assets, building clearings, collision/movement systems, StaticBatcher, MultiMesh, visibility ranges, LOD, pooling and quality caps are retained. Shared procedural foliage/water/path fixes also benefit other scenes using those existing helpers; terrain relief and meadow tint changes are kingdom-specific. The pre-existing controller and earlier report edits are excluded from this change.

### Matching visual evidence

Each image places the unchanged local baseline on the left and the implemented result on the right. Both sides use the same developed scene, save setup, renderer, resolution, preset and camera. These local close-ups supplement the preserved CI baseline; they are not represented as historical CI images. Animated water and foliage can differ in phase.

| Subject | Comparison | Assessment |
| --- | --- | --- |
| Kingdom overview | [wide](evidence/environment-2026-12-18/wide.jpg) | Less noisy green carpet; readable, slimmer track; more varied crowns; open settlement remains visible. |
| Terrain | [hills](evidence/environment-2026-12-18/hills.jpg) | Asymmetric outer relief, softer material transitions and meadow variation. |
| Forest | [forest](evidence/environment-2026-12-18/forest.jpg) | Fuller outward-facing crowns, distinct heights/colors and a low woodland margin. |
| Riverbank | [river](evidence/environment-2026-12-18/river.jpg) | Quieter foam, constrained terrain-fitted edge and subtler soil dressing. |
| Road | [roads](evidence/environment-2026-12-18/roads.jpg) | Narrower continuous main track and irregular, feathered branch verges. |
| Pond | [pond](evidence/environment-2026-12-18/pond.jpg) | Calmer foam and pinned rim; the existing polygonal pond outline is still apparent. |

All six paired views and the final low/high/medium reconstruction captures were visually reviewed. The baseline CI download and full-resolution local PNGs are preserved under `/tmp/opencode/malek-environment/`; committed JPEG pairs are review copies. [Original PNG hashes](evidence/environment-2026-12-18/screenshot-hashes.json) and [before](evidence/environment-2026-12-18/before-counters.json)/[after](evidence/environment-2026-12-18/after-counters.json) manifests identify the captures.

### Local validation

Godot **4.3 stable**, GL Compatibility, Mesa llvmpipe software OpenGL under Xvfb. The project imported successfully. All 19 headless suites returned zero and their pass markers: units, economy, phase-three progression, gathering, logistics, diplomacy, raid rules, raids, battle return, bounties, encounters, AI contracts, save recovery, active kingdom, resource nodes, harvesting, navigation, harvest animation and performance budget. The 12 display suites also returned zero and pass markers: first campaign, first battle, siege, world raid, home siege, world encounter, manual production, living kingdom, touch, progression, smoke and scenes. Runtime integration and the existing kingdom/building/startup screenshot capture passed. Python UV-seam, anatomy and committed-GLB checks, asset validation and economy reproducibility passed.

The canopy regression checks were also run against an independently imported unchanged source snapshot: all **three quality checks failed before**, and all **three pass after** the fix. This confirms the winding/normal defect rather than inferring it only from appearance. Final navigation passes **111/111** contracts across low, medium and high.

The strict local error scanner initially returned failure despite successful assertions: unit/performance tests emit Godot's dummy-renderer null-mesh diagnostics; manual production and runtime emit GLES resource teardown diagnostics after their pass markers. These are recorded rather than called error-free. The unchanged source reproduced **1,287** unit and **184** performance null-mesh messages, exactly matching the changed source. Independently imported baseline runtime tests reproduced the same **six texture teardown messages and one resource diagnostic** seen after the changed runtime passed. Existing CI has specific pass-marker/teardown handling for these suites; no error filters were weakened. The new environment capture is clean apart from the software driver's VSync warning and passes finite/river-corridor checks at every preset.

Performance contracts passed **39/39**; height-cache maximum error was **0.00887 m**, with **1,920** queries served by **294** raw samples (**6.5×** reuse). Desktop timings under concurrent software-rendered test workloads are diagnostic only.

### Rendering budget and limits

| Fixed view | Draw calls before → after | Primitives before → after |
| --- | ---: | ---: |
| Medium overview | 3,147 → 3,153 | 817,602 → 705,446 |
| Forest | 1,147 → 1,144 | 446,134 → 381,428 |
| River | 787 → 795 | 228,960 → 194,098 |
| Low overview | 987 → 978 | 204,399 → 199,675 |
| High overview | 4,036 → 4,024 | 1,295,382 → 1,052,906 |

The initial medium overview reports **119.28 → 110.32 MiB** video memory, and **13.7% fewer primitives**. High quality reports **143.62 → 125.09 MiB** and **18.7% fewer primitives**. Reconstruction memory is higher because caches/resources have already been exercised; compare matching sequence entries, not unrelated frames. These are renderer counters, not Android process memory or measured device FPS.

The existing populated kingdom still submits roughly 3,150 medium draw calls. This remains a significant Android CPU/GPU cost. Transparent water/path/damp-bank meshes still create overdraw, though the new bank patches are small and limited to 4/8/12 per preset. The broad woodland uses shared materials and MultiMesh understory; no extra lights, shadow maps or large textures were added. Real GLES3 handset frame pacing, thermal behavior, sustained battery use, driver compatibility and memory pressure remain unmeasured. Low quality remains the prudent starting point on modest phones. The pond silhouette and some steep terrain facets remain visible because existing mesh budgets were preserved.

### Revision and GitHub Actions

Implementation revision: `4eb4014e86c8337389d2be3a0249140f465c588a`, pushed to `main`. Verification is running in [Build Android APK 50294542380](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50294542380); actual preview/Android results will be recorded after completion. Historical run 50133846826 is baseline evidence only.
