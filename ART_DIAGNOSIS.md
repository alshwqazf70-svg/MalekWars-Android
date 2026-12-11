# Malek Wars — ART_DIAGNOSIS

**Date:** 2026-12-11  
**Branch:** `arena/f7a0484c-malekwars-android`  
**Phase B base:** `090492d` (castle/building pass); current branch includes follow-up gate-wreckage work.  
**Engine:** Godot 4.3, `gl_compatibility`, package `com.malekwars.android`  
**Identity:** مالك وورز — original / Kenney CC0 / authored Malek GLBs only.

Google Drive folder `مجلد بلا عنوان` holds seven Google Play Store screenshots. They are **not** an art source. Similar density only; no clone of characters, logos, layouts, or models.

## Current architecture (what actually draws the game)

| System | File | Role |
|---|---|---|
| Materials cache | `scripts/mesh/ArtMaterials.gd` | 8 JPEG albedos, keyed StandardMaterial3D |
| Terrain | `scripts/mesh/TerrainFactory.gd` | Height mesh, dirt splat, water shader, grass MultiMesh |
| World dress | `scripts/mesh/EnvironmentBuilder.gd` | Sky, 1 Directional + Omni fill/bounce, trees, rocks, flags, torches |
| Buildings | `scripts/mesh/ModelLibrary.gd` + Kenney GLBs | Kit-bash walls/towers; authored castle keep |
| Fallback boxes | `scripts/mesh/MeshFactory.gd` `_keep` / `_hall` | Safety net if Kenney missing |
| Units | `assets/models/malek/*.glb` via `ModelLibrary.instance_unit` | Organic loft + atlas, 8 clips |
| Fallback humans | `CharacterFactory.gd` + `AnimFactory.gd` | Capsule/box kits when GLB missing |
| Cavalry | Malek `rider`/`knight`/`hero_faris` primary; CC0 horse fallback | |
| Camera | `scripts/camera/IsoCamera.gd` | Perspective FOV 42, pinch, bounds |
| Combat | `BattleController.gd`, `UnitActor.gd`, `Projectile.gd` | Formations, climb, towers |
| Kingdom | `KingdomController.gd` | Slots, wanderers, HUD |
| Preview | `preview/kingdom3d.html`, `gallery3d.html` | Same GLBs as APK |

Quality: `GameState.settings.quality` = `low` / `med` / `high`. Shadows off on low. MSAA 2x + anisotropic 2 in `project.godot`.

Last green CI: run `48787336523` (headless, Pages, debug+release APK).

## Strengths

- Game and gallery share the same Malek GLBs; CI `check_assets.py` enforces hash parity.
- Compatibility lighting is correct: one Directional + Omni fill (second Directional would be dropped on Android).
- Kenney CC0 kit gives readable stone buildings at gameplay zoom.
- Authored castle keep (walls, gatehouse, towers) is more than a cube+cone.
- Diamond `blade()`, idle breathing, walk bob, attack anticipation exist in generator + AnimFactory.
- Distant trees use MultiMesh; grass already MultiMesh.
- Arabic RTL, save/campaign/economy intact. Public APIs kept.

## Visual / art gaps (honest)

1. **Characters are still procedural lofts**, not sculpted heroes. Lambert shots show a readable humanoid + thin blade, but faces are simplified (eye spheres + brow ridge). Not “primitive cubes” anymore, also not a hand-authored knight.
2. **Buildings are still kit-built rather than bespoke sculpted assets.** Phase B now differentiates farm/barracks/warehouse/lumber/academy silhouettes, adds castle L1/L7 architecture, and displays scaffolds/builders while busy. This is a meaningful prototype pass, not a finished 1→10 architectural progression.
3. **Kingdom still reads as a plaza + radial props.** Hills exist outside the town disk; inside is flattened. No kingdom pond. Straight dirt plane sits on top of the height splat. Few inhabited props (barrels, carts, market stalls).
4. **Water** is a Compatibility shader on meadow/forest only — kingdom biome skips it.
5. **Cavalry** Malek horse is equine-forward but still generated; front silhouette is weaker than side/quarter.
6. **Siege destruction:** gate breach and climbing are gameplay-true. The Phase B follow-up now spawns a persistent timber/iron/rubble wreckage field when the gate falls; full wall collapse, debris physics and impact dust remain future work.
7. **CPU `preview/shots` are untextured Lambert** — they under-sell atlas materials. In-engine / HTML 3D is the truthful view.

## Performance / compatibility

- Extra Omni lights (torches) add fill; too many will hurt mid-range GLES3. Keep torch count gated.
- `_dress_fallback_building` merge only runs when Kenney is absent (CI has Kenney).
- Troop blobs: 5–9 full GLBs + impostors (good). Distance LOD inside `UnitActor` still deferred.
- Atlas.png is 1024 (~774 KB); GLBs embed 512 to hold APK growth. Malek pack ~13 MB.
- SSAO/normal maps in the GLB writer are out of scope (Compatibility + stdlib).

## Engineering constraints (do not break)

- Public signatures of ModelLibrary / MeshFactory / TerrainFactory / ArtMaterials / AnimFactory / CharacterFactory.
- Bone names: hips, spine, head, arm_l, arm_r, weapon, leg_l, leg_r (+ horse on mounts).
- Clip names: idle, walk, run, attack, defend, hurt, death, victory.
- `com.malekwars.android`, Arabic-only UI, save version 3.
- No `git reset` / `git clean`. No commit/push unless asked.
- No commercial clone. Drive Play Store shots = density reference only.

## Priority plan

**A — foundation (working tree, game scene path):** `ArtMaterials.ground_splat`; plaza via `MeshFactory.make_stone_ground` + `stone_wall.jpg`; `TerrainFactory.make_water` when `biome == "kingdom"` (`kingdom_pond`); `_dress_kingdom_life` well/cart/stalls/barrels/crates. Tests instantiate `res://scenes/kingdom.tscn`. HTML `kingdom3d.html` uses the same coordinates.  
**B — castle/buildings:** implemented as an initial architecture pass; L1/L7 silhouettes differ, farm has a barn, busy plots show scaffold/builders, and building types gain functional props. Still needs a richer bespoke art pass.  
**C — characters:** the authored generator builds skinned organic human/horse/monster GLBs with facial details and eight clips. This pass adds articulated forearm bracers, elbow cops, knee cops, shin plates and leather armor straps while preserving existing bone names and animation clips. It remains procedural geometry, not sculpted production art.  
**D — combat VFX:** hit flash, skill bursts and projectile visuals exist. Catapult/trebuchet boulders now trigger a short ground shock ring and fading dust puffs, with lower particle counts on low quality. Projectile pooling and device performance validation remain.  
**E — siege:** gate destruction leaves persistent timber/iron/rubble meshes, guarded against duplicate spawning and covered by a runtime regression test. Full wall collapse and debris physics remain future work.  
**F — camera/UI/quality:** perspective camera supports pan/pinch/zoom and a quality selector exists. Device FPS profiling, touch-target audit and final framing review remain; CI cannot replace physical-device profiling.

## What this diagnosis is not

It is not a claim that Malek Wars matches a commercial original. It is a map of the real files after the organic-GLB and dress-the-kingdom passes, so Phase A can change the world that players actually see.
