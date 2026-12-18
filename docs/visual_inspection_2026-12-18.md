# MalekWars kingdom visual inspection — 18 December 2026

## Evidence inspected

The repository was checked against remote `main` before implementation. Remote
`main` points to `08d000e0ef57fec8dab7466099a0d3168a030b88`; the successful build
is workflow [50342362215](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50342362215),
completed 18 December 2026. I downloaded and opened the full resolution contents
of these workflow artifacts:

- `MalekWars-Environment-Preview`: overview, river, pond, forest, roads, hills,
  and low/medium/high quality captures.
- `MalekWars-Kingdom-Visual-Preview`: developed kingdom, terrain overview,
  worker view, river view, and castle, barracks, farm, and warehouse captures at
  levels 1, 3, 6, and 10.
- `MalekWars-Gameplay-Preview`: completed bridge, bridge construction and preview,
  king/worker/soldier crossings, completed kingdom, and Arabic HUD captures.

I also compared the workflow's preserved before/after world and architecture
images and the committed environment comparison images under
`docs/evidence/environment-2026-12-18/`. The inspected captures are 1280×720
PNG gameplay renders and the original comparison JPEGs; this report does not
infer visual results from documentation alone.

## Confirmed improvements in the inspected output

- The developed kingdom has a readable central castle, distinct production
  buildings, visible workers and soldiers, connected paths, and a clear east
  river boundary.
- The environment has relief, woodland clearings, several canopy silhouettes,
  shrubs, rocks, resource nodes, and a stronger material relationship between
  roads and meadow than the preserved before image.
- The bridge is visible as a real raised timber deck with rails, posts, ramps,
  and water clearance. The gameplay captures show construction, completion, and
  unit crossings.
- Castle progression is clearly visible from a walled keep to a taller towered
  complex. Barracks and warehouse levels add roofed masses and towers; the farm
  adds agricultural equipment and a taller silhouette.
- The Arabic HUD remains legible in landscape and portrait captures. Low, medium,
  and high environment captures all render the scene without missing geometry.

## Remaining visual defects confirmed by the images

1. **The city remains a compact hub.** The overview is dominated by open grass;
   the developed structures cluster around the castle and the outer buildings
   read as isolated pads. There is no visible district mass or large level-10
   city footprint in the inspected kingdom capture.
2. **Progression is mostly vertical and prop based.** Castle levels change the
   central silhouette, but barracks, farm, and warehouse remain close to the same
   small footprint. Several level changes add towers, roofs, or props without
   creating a recognizably larger functional district.
3. **Roads remain ribbon-like.** The main paths are narrow, uniform strips with
   repeated pale stepping pieces near the castle. Branches do not consistently
   read as a connected street network between districts and the river crossing.
4. **The river is visibly stylized as a bright cyan channel.** Its banks have
   long straight or sharply faceted boundaries, and the opposite bank is a broad
   bare tan slope. The water has a narrow range of color and a repeated highlight
   pattern.
5. **The pond is polygonal.** The dark blue body has an obvious angular outline
   and a hard grass-to-water edge with limited shallow shoreline treatment.
6. **Terrain dressing is uneven.** The forest close-up has better tree variety,
   but the open meadow still contains repeated small tufts and scattered props
   that feel stamped rather than ecologically grouped. The overview has broad
   empty areas beside the city.
7. **Low quality is materially darker.** The low quality overview loses the
   brightness and contrast of the medium/high captures, especially around the
   central buildings and roads. This is a quality profile lighting/material
   consistency defect, not a measured device performance result.
8. **Some close building renders are too dark on their shaded faces.** Barracks,
   farm, and warehouse captures have near-black timber sides that reduce the
   readability of the structure from the elevated gameplay angle.

## New regressions

No new gameplay or rendering regression could be proven from the available
before/after images. The latest workflow passed the existing tests, bridge tests,
Android exports, and HTML preview. The visual comparison does show that the
current low quality profile remains darker than the other profiles; whether that
is a regression from an earlier release cannot be established from the supplied
captures alone.

## Areas not verifiable from images

- Sustained Android frame pacing, thermal behavior, memory pressure, and battery
  use cannot be verified from CI renders.
- Collision correctness, route reachability, save recovery, and exactly-once
  economy transactions require runtime tests; the bridge workflow tests cover
  those contracts, but screenshots cannot prove them.
- A true level 1/3/6/10 *city* progression cannot be verified because the latest
  artifact contains individual building turntables and one developed settlement
  state rather than four complete city snapshots.

## Implementation targets tied to the evidence

- Expand the authored settlement layout by castle milestone with bounded district
  dressing, connected roads, courtyards, and perimeter defenses while preserving
  construction slots and navigation clearances.
- Add low-cost shoreline dressing and smoother procedural edge variation for the
  river and pond, using shared materials and batched geometry.
- Group vegetation by biome and distance so open meadow stays readable while
  woodland feels denser and less repeated.
- Keep the bridge rules and navigation contract intact while integrating bridge
  approaches into the developed road network.
- Normalize low-quality environment exposure/material response without adding
  lights, transparency passes, or other Android-expensive effects.
- Keep every architectural addition inside the existing footprint and route
  validation rules, and validate all quality profiles with fresh captures.
