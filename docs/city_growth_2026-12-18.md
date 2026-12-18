# Castle milestones and connected civic districts

Baseline: `08d000e0ef57fec8dab7466099a0d3168a030b88`, successful workflow
[50342362215](https://github.com/alshwqazf70-svg/MalekWars-Android/actions/runs/50342362215).
The [visual inspection](visual_inspection_2026-12-18.md) was written before implementation.

## Implemented behavior

- Castle levels 1, 3, 6 and 10 now change the surrounding settlement. Housing
  starts at level 3, gains masonry upper storeys at level 6, and extends into
  additional streets with covered arcades at level 10. Saved building layouts,
  production plots, resource nodes, pond clearances and existing hamlets take
  priority over these derived houses. Their counts therefore depend on the save.
- Every inhabited civic building has a reachable doorstep and a matching solid
  navigation footprint. Disconnected houses are omitted from both layers.
  All three quality presets retain the same civic footprints.
- Streets follow navigation routes from the keep gate. Production streets end
  at reachable edges of the measured building footprint rather than drawing
  through the keep or ending inside the next plot. Completed bridges gain a
  terrain-following approach from the settlement, rebuilt after layout changes.
- One resident at level 3 and two at higher milestones walk between inhabited
  homes using the existing route follower. They use existing original worker
  models and locomotion; they do not create resources or modify production.
- The ground mesh has sufficient samples to improve pond and river contours.
  Water uses broader color variation and less specular glare. Its shared height
  function keeps the surface above channel crests, closing visible dry breaks;
  navigation and bridge placement query that same function.
- Low-quality textured and plain materials now use the same diffuse sky response
  as other presets. Existing exposure and ambient-light calibration is retained.
- Civic architecture, streets and most city-frame geometry share static material
  batches. The batcher excludes meshes already queued for deletion, preventing
  duplicate geometry when batching nested groups. Roads and a connected set of
  palisade rails remain individually inspectable by the existing art checks.

## Reproducible evidence and validation

`tests/test_city_growth.gd` captures all twelve milestone/quality combinations
from the same camera, records rendered draw calls/primitives/nodes, verifies
resource/layout precedence, navigation footprints, production approaches,
upgrade invalidation, and channel continuity at each preset. The workflow uploads
these as **MalekWars-City-Growth**. Existing environment, building, character,
bridge, gameplay and runtime suites remain enabled with their assertions intact.

The HTML preview includes `city-growth.html`, an Arabic RTL selector for the real
Godot city captures. The Pages job downloads this workflow's images before
publishing the gallery; it does not substitute a separately authored city model.

Initial local regression checks passed: bridge persistence/rules 38, live bridge
crossings 84, architecture 960, navigation 111, living kingdom 35 and performance
39. The final source receives another validation run and the full existing CI
workflow; those outcomes must be taken from their logs, not inferred from this
initial run. The anatomy, UV-seam and committed-GLB Python suites passed 19 tests.

## Limits

The renderer measurements are software OpenGL observations, not Android FPS or
thermal measurements. The full city remains expensive: a fully developed scene
contains substantial existing architecture, foliage and actors. Static batching
reduces submission cost but does not establish a physical-device frame budget.
The quality-dependent foliage density, shadow maps, animation cadence, texture
caches and GLES3 renderer remain active. Physical Android testing is still needed.

Housing is derived city scenery, not a new purchasable building type. Existing
building levels, slots, economy, save formats and public bridge APIs are retained.
