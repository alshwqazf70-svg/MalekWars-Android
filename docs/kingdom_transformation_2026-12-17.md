# Kingdom controls and visual transformation — 2026-12-17

## Baseline and evidence

Implementation continues `909346f096695f63f1e9882d39f6cbff3e12eca5` directly on `main`.
Before editing, the successful Android workflow
[50113494855](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50113494855)
and all 28 images in its Kingdom Visual Preview artifact were downloaded and
inspected. The contact sheets below preserve that actual game output:

- [Baseline world and HUD](evidence/transformation-before-world.jpg)
- [Baseline building levels](evidence/transformation-before-architecture.jpg)
- [Updated world](evidence/transformation-after-world.jpg)
- [Updated building levels](evidence/transformation-after-architecture.jpg)
- [Actual movement, gathering and crop interactions](evidence/transformation-after-touch.jpg)

No reference-game screenshots were supplied or found in the workspace. Comparison
is against those Malek Wars captures and the requested design goals. No outside
game assets were downloaded, extracted or reproduced. New geometry/UI is authored
in code; the repository's existing models and textures remain the underlying art.

## Implemented

### Direct King controls and actions

- Lower-left thumbstick keeps its physical position in the Arabic RTL HUD. Its
  diameter adapts to viewport height; the project canvas also scales with the
  Android display. A 16% radial dead zone and normalized diagonal input feed
  camera-relative movement with acceleration and smooth turning. Release, Android
  cancellation, focus loss, modal opening and scene exit stop input immediately.
- One native pointer owns the stick. A different finger can pan the camera;
  camera-first gestures retain ownership when steering begins. Emulated mouse
  copies do not duplicate input, and a cancelled world finger cannot issue a tap.
  Building drags now track their own pointer. The camera gently follows movement
  when no independent world gesture is active.
- Fixed-cost, substepped movement probes the existing navigation grid and slides
  along obstacles. It cannot tunnel across a building, cliff, water or world edge
  after a frame hitch. No A* route is rebuilt on each steering frame.
- Walking near an available tree, berry bush or ore node reveals its Arabic verb
  without a preceding tap. The existing reserved, versioned `NodeHarvestJob`
  remains responsible for completion. The HUD displays percentage progress and
  an explicit cancel button. Movement cancels ongoing work; stale completion
  cannot reward it. Capacity, energy, adjacency and reservations still apply.
- Farm planting/harvesting and production-site mining retain their saved,
  consume-before-signal transactions. Their feedback now faces the site and uses
  the corresponding procedural work pose. Axe/pick meshes are created once per
  working rig and attached to the hand. The sword is hidden during work and its
  bone scale restored afterwards. Sowing/plucking uses an empty hand.
- Feedback notices reuse one label/tween, so rapid actions do not stack illegible
  messages. Active progress remains readable even though the action is disabled.

### World, architecture and workers

- Eight continuous, curved, terrain-following cottage tracks replace repeated
  square stepping pads. The eastern route skirts the pond. Narrower, feathered
  soil ribbons and construction survey stakes reduce rectangular plot clutter.
- Palisade rails/posts are slimmer and use a warmer timber tint. Small farm
  enclosures have an open, proportionate gate instead of a five-metre lintel
  covering the crop. Navigation and saved fence footprints remain compatible.
- Barracks pitched roofs are visible after removing the overlapping shared
  cornice slab. Existing drill-yard, armoury and elite-stage structures remain.
- Farm L3 gains a seed store; later silo and windmill structures now rise above
  the barn. Intrusive imported walls/trees inside the barn are removed. Existing
  crop MultiMeshes still reflect saved empty, growing and ripe phases.
- Warehouse architecture is a new timber storehouse, upper grain loft, stone
  grain hall and L10 hoist dormer, rather than a bright stacked tower. Castle
  L1/3/6/10 structural progression is retained and captured for comparison.
- Kingdom-only actor scale is reduced so workers and the King fit the buildings.
  Autonomous field work now selects its work animation. Existing stock/cargo,
  reservation, walking, delivery and offline logic is retained.
- Grass tint/lighting is restrained. The river ribbon has finer longitudinal
  sampling, a softer edge mask and more subdued water colours. At close zoom,
  at most six nearby procedural tree crowns can fade; alternate
  materials are cached. This is local foliage transparency, not a fullscreen
  effect. Quality presets, static batching and crop instancing remain in use.

## Validation

Local engine: official Godot 4.3, GLES3 compatibility, Xvfb/Mesa software renderer,
Dummy audio and isolated test storage. Android CI repeats the project suites and
exports debug, arm64 release and universal release APKs.

| Suite | Local result |
| --- | --- |
| New viewport-dispatched multitouch/action regression | 40 checks passed |
| Economy integration | 1,135 checks passed |
| Army/research progression | 194 checks passed |
| World gathering / raid composition | 42 / 197 checks passed |
| Living kingdom / active kingdom / resource nodes | 27 / 73 / 84 checks passed |
| Harvest transaction / animation / navigation | 64 / 55 / 37 checks passed |
| Save recovery | 20 checks passed |
| Manual production across reload | 14 checks passed |
| Live worker stock, field work, cargo and delivery | 35 checks passed |
| First campaign | 88 checks passed |
| First battle, siege, raid defense, home siege, world encounter | Passed |
| AI diplomacy, AI contracts, world raid/return/bounties/encounters | Passed |
| Unit, scene, kingdom progression, runtime harness | Passed |
| Performance budget contracts | 39 checks passed |
| Python geometry, UV and committed GLB tests | 19 tests passed |
| Asset validation / reproducible economy report | Passed / identical |

The new regression covers pointer stealing, both gesture start orders, release
outside the pad, cancellation, focus/modal handling, screen-relative movement,
building/river collision, proximity discovery, cancelled/duplicate rewards, real
plant/harvest transactions and rendered evidence. Building-scale and square-paver
count assertions were replaced with actual projected silhouette bounds and
ground-height checks for every path vertex; gameplay checks were not relaxed.

Failures found during development included a contact-sheet RGB/RGBA mismatch,
two stale visual assertions and a GDScript inferred-type error in the replacement
geometry assertion. They were corrected and the affected suites rerun.

The headless dummy renderer emits the existing null primitive-mesh diagnostics
in geometry-heavy suites. Some existing GLES3 suites emit known texture/resource
teardown errors after their PASS marker. The new touch suite finishes without
script/engine errors. No CI error filters were broadened. These results are not
evidence of leak-free, sustained device operation.

## Inspectable captures

The **MalekWars-Kingdom-Visual-Preview** CI artifact contains:

- Starter/developed views and terrain overviews, river/banks and worker close-up.
- Sixteen isolated building captures: castle, barracks, farm, warehouse × L1/3/6/10.
- `touch-joystick-moving`, `touch-tree-chopping`, `touch-stone-mining`.
- `touch-farm-empty`, `touch-farm-planting`, `touch-farm-growing`,
  `touch-farm-ripe`, `touch-farm-harvesting`, with Arabic controls visible.
- `touch-expanded-western-land` and existing saved crop/HUD captures.
- Actual worker `to_node`, `field_work`, `to_store` and `delivered` snapshots.
- `transformation-{building,world,touch}-contact-sheet.png` and baseline sheets.

Contact-sheet rows for architecture are castle, barracks, farm and warehouse;
columns are levels 1, 3, 6, 10. Touch-sheet order is movement, chopping, mining,
empty field, planting, growing, ripe field, harvesting. These are Godot viewport
captures, not promotional mockups.

## Limits and remaining work

**Implemented but not device-tested:** native Android thumb feel, hardware FPS,
sustained memory, thermal/battery behaviour and display cutout variations. The
Medium 30 FPS setting is a cap, not a measured mobile performance claim.

**Not implemented in this pass:** a replacement of every character skeleton,
every building or the complete terrain system; a new proprietary-reference art
set; timed/cancellable replacement transactions for the already immediate farm
and production-site actions. Wild-node work is timed and cancellable; a completed
seed purchase or harvest is deliberately not undone by pressing cancel.

Low-poly foliage/terrain facets remain visible at close zoom. Castle silhouettes
and most existing materials are inherited. Nearby individual tree crowns now fade
more strongly across the full 8 m interaction area; instanced vegetation is not
part of that fade and can still occlude the King's head. Complete head visibility
remains unfinished. The tool, body, progress and cancel control are visible.
The result is a concrete controls,
readability and architecture improvement, not a claim that all requested visual
ambition or physical-device validation is complete.

## Android delivery record

[Implementation `fe309e3`](https://github.com/alshwqazf70-svg/MalekWars-Android/commit/fe309e3ae3312ac69cf85520a7d3fe803a335418)
was committed and pushed normally to `main`.
[Android run 50133846826](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50133846826)
completed successfully on 2026-12-17. All four jobs passed: headless/live tests,
Android exports, HTML preview and Pages deployment. The CI log independently
confirms **40 touch checks**, **35 live worker checks**, the full runtime PASS
marker and successful kingdom/building captures. No test/error filters were
weakened for delivery.

The actual APK artifacts were downloaded and independently checked locally:
every ZIP entry passes CRC validation; `apksigner verify --verbose --print-certs`
accepts v1/v2/v3 signing; native library ELF machine types match the advertised
ABIs; package metadata was cross-checked with a second binary XML parser. All
three APKs contain the compiled `KingdomJoystick.gdc` and exclude test, report
and HTML-preview assets.

| Download | APK size | Native ABIs | Version name/code |
| --- | --- | --- | --- |
| [Debug](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50133846826/artifacts/17153253266) | 61.02 MiB | arm64-v8a, armeabi-v7a | 0.8.0 / 10 |
| [Compact release](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50133846826/artifacts/17154440186) | 36.90 MiB | arm64-v8a | 0.7.0 / 10 |
| [Universal release](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50133846826/artifacts/17151499970) | 58.51 MiB | arm64-v8a, armeabi-v7a | 0.7.0 / 10 |

All use package `com.malekwars.android`, min SDK **21**, target SDK **34**. This
retains Android 10+ compatibility; it does not raise the existing minimum to
Android 10. The differing debug/release version names are inherited export
metadata, not different gameplay source revisions.

APK SHA-256 checksums (the extracted APK files, not their artifact ZIP wrappers):

```text
8233cd48851b91a486f56d787cf633fddc59ebb89fc7683c84008655aeb2d134  MalekWars-debug.apk
dc828cffce8f93236a0b85cd3e535deb92b58d6a506a07f143417a85411a3eb4  MalekWars-release.apk
292682d1ca7c3f9503d73f00ac5fd8cf9c908e0ca3c5791042e8ab0813fd452a  MalekWars-universal-release.apk
```

The two release APKs share certificate SHA-256
`f2d4964d374cfa11231b49244e58370d6bb1562e783610879dbbb014b9a6e723`
(`CN=MalekWars CI`). This run used the existing **temporary CI signing key**
fallback; it is not evidence of stable production signing or upgrade continuity.
Debug uses the separate Android Debug certificate
`db81c2c5b7a8079a6b46483033718d3fb00349d394dd8df4db5641d5ba589400`.
An APK cannot update an installed copy signed with a different key. No device
installation, save upgrade across these signing identities, or hardware playtest
was performed.

The delivered [Kingdom Visual Preview artifact](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50133846826/artifacts/17154440609)
was also downloaded: **49 visual files**, including all required interaction,
worker, expansion and architecture captures plus before/after/contact sheets.
Its actual world/building/touch sheets and worker work/delivery captures were
inspected after CI. The head/foliage limitation above remains visible there.

Local source logs, verification JSON, certificate logs and downloaded APKs are
retained under `/tmp/opencode/transformation/`. This report's follow-up commit
changes documentation only; the verified application/export/workflow source is
the implementation commit identified above.
