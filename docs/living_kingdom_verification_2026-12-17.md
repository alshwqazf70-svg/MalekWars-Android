# Living kingdom implementation and verification — 2026-12-17

This continues the manual-production persistence baseline at `6601627` on `main`.
The implementation is in the actual Godot 4.3 GLES3 game, not the HTML preview.

## Implemented behavior

- Resource workers choose nearby reachable wild nodes, reserve them against the
  king and other workers, travel, work, carry saved stock, deliver, and resume.
  Searches examine at most four nearby candidates. Jobs and obstructed return
  trips have bounded recovery; disabling workers releases reservations and
  settles earned stock. Continuing workers survive roster/layout rebuilds.
- Foreground production can hold a bounded shipment at an eligible built site.
  Stored resources, site stock, and cargo conserve the existing hourly income.
  Wild-node visits do not add manual harvest yields to passive production.
  Army upkeep also consumes food in transit. Manual gains reserve cargo space.
- Farmers can harvest a crop the player planted and deliver its existing reward.
  King and farmer share one consume-before-signal transaction. A crop timestamp
  identifies the exact planting, so cancellation/replanting cannot pay an old job.
  Planting still requires the player's existing seed and energy costs; automatic
  workers do not create an endless free planting/harvest income loop.
- Save version 9 records logistics, quarter-turn rotation, and relocated nodes.
  Old saves retain their production/crop/mine progress. Interrupted shipments
  settle once on load, after storage research is restored and before offline
  production. Legacy layout bounds remain readable alongside expanded land.
- Four owned shelves now include physically level, buildable western meadow.
  Each expansion adds suitable land, moves focus to the new area, and updates
  the Arabic ownership-size cue. Existing farm work follows the moved plot.
- Placement checks ownership, terrain, water, resources, roads, measured scaled
  model bounds, nearby plots, and doorstep connectivity. Quarter turns are saved;
  farm fence, crop field, and navigation update with rotation. Hollow castle
  courtyards and the farm gate remain navigable instead of becoming solid boxes.
- Trees and berries can relocate after regrowth using 32 bounded candidates,
  spacing/terrain/occupant/building checks and a reachable route. Failure retains
  the old location. Positions/cycles survive reload; invalid overlapping saved
  proposals fall back to their deterministic original sites. Ore stays fixed.
- Arabic next-task and blocked-worker/storage cues connect to actual game actions.

## Art and mobile budget

The starter hall now has a larger plaster/timber body and an original stone
lookout. Dirt paths replace cyan lanes and terrain-following ribbons replace
flat road rectangles. Natural slopes use soil grain instead of facade masonry
joints, gentler splat transitions, softened AO, and mipmapped textures. Water is
darker with restrained shore highlights. Coplanar rectangular grass overlays
were removed. Crops use two shared MultiMesh batches with distinct empty,
growing and ripe phases; the field fits between the barn and a lower fence.

The existing level 1/3/6/10 castle, barracks and warehouse architecture was
inspected and retained; this patch does not replace every unit or building asset.
No proprietary/reference-game art was acquired. Existing repository assets and
original procedural geometry remain in use. Medium quality now budgets 30 FPS;
this is a configured cap, not a measured device performance result. No runtime
MSAA/buffer recreation was introduced.

## Verification evidence

Local engine: official Godot 4.3 Linux, GLES3 compatibility, Mesa software rendering
under Xvfb, with separate test user-data directories.

| Check | Observed result |
| --- | --- |
| New land/logistics/save contracts | 27 checks passed |
| Live worker/crop/placement/rotation/capture regression | 31 checks passed |
| Existing economy balance suite | 1,135 checks passed |
| Existing active kingdom / resource nodes / navigation | 73 / 84 / 37 checks passed |
| Save recovery | 20 checks passed in explicitly isolated storage |
| Existing manual production across scene return/reload | 14 checks passed |
| First campaign, first battle, siege, raid, home siege, world encounter | Passed |
| Scene/progression suites and full runtime harness | Passed |
| Python geometry/GLB suites | 19 tests passed |
| Asset validation and reproducible economy report | Passed |
| Existing performance contracts | 39 checks passed on sequential rerun |

The initial concurrent timing run missed its existing grounding-speed threshold;
sequential reruns passed. Initial parse/integration failures and stale visual-only
worker/PlaneMesh-road expectations were corrected, then rerun. The runtime
flash-material regression now waits for the tween callback's frame phase.
An overlapping checkout cleanup invalidated one validation batch by removing
import metadata and shared atlases. The committed atlases were restored, material
mipmap settings reapplied, and the affected checks rerun after a fresh import.

Godot's dummy renderer still emits the known primitive-mesh diagnostics in some
geometry tests. Some GLES3 suites report texture/resource teardown diagnostics
after their PASS marker. These are disclosed, not counted as gameplay passes or
as proof of a clean long-session memory profile. CI rejects script/gameplay errors
and only permits its narrowly identified post-PASS teardown messages.

Actual before captures are preserved locally in `build/living-before/`. Current
captures include starter/developed overviews, river, workers, isolated building
tiers and `build/living-farm-{empty,growing,ready}.png` plus the Arabic HUD.
Visual review caught and corrected the old cyan paths, masonry-textured ridges,
undersized starter landmark and walls crossing the active crop field. Isolated
building captures show retained progression rather than invented new models.
The Android workflow includes both new regressions and uploads crop/HUD captures.

## Remaining verification

Android export/CI and APK integrity results are reported separately for the final
commit. Physical Android FPS, thermals, battery use, touch feel and sustained
memory use have not been measured in this environment. Those require a device;
desktop software-renderer results do not establish mobile performance.
