# Kingdom implementation and verification — 2026-12-17

## Checkout and source audit

- Initial checkout: clean `main`, `430ffff65b3bc9d7c64d40bfe9d694419351db98`.
- Fetched remote and fast-forwarded **main only**, without reset or branch switch,
  to `20b41b56023b15db6970eee7ed836c76be695866` before editing.
- The initial checkout was 571 commits behind. Its missing-feature audit does
  **not** describe current main. No claim is made that this patch authored the
  systems already present in those intervening commits.

Current implementation was checked in actual Godot source, scenes and tests:

| Area | Existing implementation on updated main | Remaining limitation |
| --- | --- | --- |
| Environment | `TerrainFactory`, `EnvironmentBuilder`, `ArtMaterials`: height-field hills, river/pond, road splat, woodland, grass instancing, horizon; `SkyWeather` | Visual quality still needs physical-phone review; HTML previews are not APK evidence. |
| Usable expansion | `GameState.DISTRICT_OF`, `expand_district`, kingdom expansion UI: four purchased districts unlock actual building types/plots | Fixed catalog/slot progression, not arbitrary land parcels or a freely expanding world. Drag placement still needs stronger continuous terrain/footprint checks. |
| Active king | `KingdomController`: movement commands, contextual gathering, energy/cooldown, crops, mine meters; `NodeHarvestJob` validates node payout | Energy and in-progress node action are scene-local; interrupted node jobs are cancelled rather than resumed offline. |
| Resource nodes | `ResourceNodes`: fifty deterministic tree/berry/stone/iron/gold nodes, depleted states, absolute regrowth deadlines, saved ledger | Regrowth restores the same location; no relocation/regeneration placement search. Some nodes may be unreachable and are refused with feedback. |
| Navigation | `KingdomPathPlanner`: bounded A* grid, terrain water/slope blockers, buildings, node trunks; farm-gate stamps in controller | One-metre approximated footprints, not continuous collision/navmesh guarantees for every decoration. |
| Workers | Controller's builders, production workers, cargo trips and guard patrols run independently of Malik | Worker cargo is visual logistics. Actual income is the persistent passive economy; workers do not independently harvest/deplete wild resource nodes. Switching workers off does not stop passive production. |
| Buildings | `ModelLibrary`, `BuildingNode`: tier-dependent architecture, scaffolds, reveal/finish effects, cached templates, detail/light LOD | No new building art was authored in this patch. |
| Mobile | Compatibility renderer, quality-dependent FPS caps, batching, instancing, sampling caches and LOD | No measured Android FPS, memory stability, thermal or battery claim. |

## Implemented in this patch

1. Move the crop and the three manual mine meters into canonical `GameState`.
2. Save schema **8**, including safe defaults for version 7 and older saves;
   sanitize nonnumeric/nonfinite timestamps and invalid meter values.
3. Keep `KingdomController.farm_state` and `.mine_progress` accessible through
   forwarding properties, avoiding stale scene-owned copies after loading.
4. Persist seed spending, planting timestamp, harvested field/reward and mine
   steps/payout together through the existing verified temp/backup save path.
   Growth itself requires no per-frame disk writes.
5. Derive ripe crops from absolute planting time, including time outside the
   kingdom or with the application closed. Offline time does not auto-harvest.
6. Lock planting before spend signals and consume crops before gain signals to
   prevent repeated/re-entrant actions from double-spending or double-paying.
7. Recheck live king distance, built/unlocked site and active node-job state in
   action handlers instead of trusting a previous HUD proximity sample.
8. Extend active-kingdom save tests and add real-scene planting/extraction
   regressions to the Android workflow. Preserve Arabic strings, public action
   names, production rates, GL Compatibility and existing models.

## Changed files

- `scripts/autoload/GameState.gd`: saved production state and migration/validation.
- `scripts/autoload/SaveSystem.gd`: new collection/type validation.
- `scripts/kingdom/KingdomController.gd`: persistent state forwarding, immediate
  action saves, one-time crop consumption and live site checks.
- `tests/test_active_kingdom.gd`: persistence, legacy-save and invalid-data checks.
- `tests/test_manual_production_live.gd`: actual kingdom scene, planting cost,
  repeated/re-entrant planting, scene disposal, offline ripening, full storage,
  capped one-time harvest and resumed mine extraction.
- `tests/test_resource_nodes.gd`, `tests/test_world_gather.gd`,
  `tests/runtime_tests.gd`: current schema expectation changed to 8.
- `.github/workflows/android.yml`: new isolated GLES3 production regression.
- This report.

## Executed local verification

- Official Godot **4.3 stable**, imported project twice: no script/parse errors.
- 26 existing `tests/test_*.gd` suites passed their checks using isolated saves;
  scene/render-dependent tests used Xvfb + Mesa llvmpipe Compatibility rendering.
- New real-scene manual production test: **13 checks, 0 failures**.
- Runtime harness reported `RUNTIME_SCENE_TESTS_PASSED`.
- Three Python suites: **19 tests passed** (UV seams, geometry, committed GLB format).
- Economy simulation regenerated outside the repository and matched
  `docs/economy_simulation.md` byte-for-byte.
- `tools/check_assets.py`: `ASSET_VALIDATION_PASSED`, after assembling the same
  transient preview mirror as CI; no committed models regenerated or replaced.
- Real Godot capture scene: `KINGDOM_VISUAL_PREVIEW_CAPTURED`, including startup,
  starter/developed kingdoms, terrain overviews and building tiers 1/3/6/10.
  Outputs are under ignored `build/`, not offline Three.js renders.
- `git diff --check` passed.

### Diagnostics, not hidden

The dummy headless renderer reports `mesh_get_surface_count(null)` for primitive
geometry in the unit suite. Render-dependent suites are therefore also exercised
under real GLES3. Godot's process exit reports six texture teardown leak messages
after the manual-production pass marker; the large runtime harness additionally
reports shutdown resource/ObjectDB diagnostics. The new CI gate follows the
existing runtime gate: it tolerates only recognized **post-pass teardown** messages,
never script errors or gameplay errors. These are not proof of a runtime memory
leak fix, nor a clean Android long-session memory profile.

The first manual test cleanup referenced `BuildingNode` too early during
`SceneTree --script` compilation and caused an autoload-name compile diagnostic.
It was fixed by runtime script resolution after autoload startup; rerun has no
script/parse errors. Early incorrectly configured validation attempts are not
counted as passes.

### Performance observations

Existing regression benchmark on this Linux container (not Android): cached squad
grounding 503,281 → 93,807 microseconds (5.37×); first/reused building construction
272.09 → 18.57 ms. These compare existing code paths, **not performance gains
introduced by this patch**. No new FPS or renderer-quality claim is made.

## Delivery scope

Completed here: persistent manual farm/mine economy, migration, action guards,
regressions and actual-game screenshot validation. Existing terrain, king,
districts, building progression and navigation were audited and regression-tested,
not reimplemented. Wild-resource worker jobs, safe resource relocation, arbitrary
territory parcels, stronger drag-placement terrain validation, and physical-device
thermal/FPS/long-session checks are **not completed** by this patch.

Android export and final commit/push results are reported separately after CI;
the local environment has Java but no Android SDK/export templates. Baseline
workflow `50048175737` succeeded on `20b41b5`, but its APK is not evidence for
this patch.
