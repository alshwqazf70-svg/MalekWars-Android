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
| Units | `assets/models/malek/*.glb` via `ModelLibrary.instance_unit` | One primitive + COLOR_0 atlas, 8 clips |
| Fallback humans | `CharacterFactory.gd` + `AnimFactory.gd` | Capsule/box kits when GLB missing |
| Cavalry | Malek `rider`/`knight`/`hero_faris` primary; CC0 horse fallback | |
| Camera | `scripts/camera/IsoCamera.gd` | Perspective FOV 42, pan/pinch/zoom, inertia, home recenter |
| Combat | `BattleController.gd`, `UnitActor.gd`, `Projectile.gd` | Formations, climb, towers |
| Kingdom | `KingdomController.gd` | Slots, wanderers, HUD |
| Preview | `preview/kingdom3d.html`, `gallery3d.html` | Same GLBs as APK |

Quality: `GameState.settings.quality` = `low` / `med` / `high`. Shadows off on low. `App._apply_quality` sets FPS cap (30/45/60) + MeshFactory only — do not mutate root MSAA/3D scale at runtime on GLES (blank 3D). `project.godot` keeps anisotropic 2 and `msaa_3d=0`. Glow stays off (Compatibility). `show_fps` defaults **off**.

Last green CI before this restyle: run `48992072792`. Character merge CI: `49003904196`. APKs **are** built in CI. Device FPS/touch remains unmeasured.

Per-unit mesh draws: **before** 29–42 GLB primitives; **after** 1 mesh + ring + HP bar + blob shadow ≈ 4. Fallback humans **before** ~50 MeshInstance3D; **after** ≤ ~20 via per-bone merge. On-device visual/FPS/touch validation is STILL PENDING.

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
3. **Kingdom still reads as a plaza + radial props.** Hills exist outside the town disk; inside is flattened. A pond and inhabited props are implemented, but they are not yet prominent enough to transform the scene into a rich living settlement. The latest lighting pass and wider home-camera framing make the keep and settlement more readable; the stone palette remains bright and needs a real-device art review.
4. **Water** uses a Compatibility shader; the pond exists in the kingdom build, but the latest screenshot does not make it a strong visual feature. Water clarity/placement still need visual review.
5. **Cavalry** Malek horse is equine-forward but still generated; front silhouette is weaker than side/quarter.
6. **Siege destruction:** gate, walls and watchtowers now leave persistent wreckage with a bounce tumble and dust. Collapsed wall segments open that flank. Rigid-body pile physics is still not used (GLES).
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
- No `git reset` / `git clean`. No commit/push unless explicitly authorized.
- No commercial clone. Drive Play Store shots = density reference only.

## Priority plan

**A — foundation (working tree, game scene path):** `ArtMaterials.ground_splat`; plaza via `MeshFactory.make_stone_ground` + `stone_wall.jpg`; `TerrainFactory.make_water` when `biome == "kingdom"` (`kingdom_pond`); `_dress_kingdom_life` well/cart/stalls/barrels/crates. Tests instantiate `res://scenes/kingdom.tscn`. HTML `kingdom3d.html` uses the same coordinates.  
**B — castle/buildings:** L1 castle is a squat keep + two gate towers; L7 adds rear towers, a second keep storey, flag and yard props. Farm is a barn. Scaffold + builder appear while `busy`.  
**C — characters (this pass):** denser faces (neck, cheeks, lids, brows, pupils, nostrils) plus gorget/faulds/mail coif, together with articulated bracers, elbow/knee cops and shin plates. 8-bone rig and clip names kept. Still procedural, not sculpted production art.  
**D — combat VFX (reviewed + hardened):** `CombatVfx` drives layered skill bursts by kind (aoe pillars, heal wisps, shield dome, buff orbit, charge streak), melee slash arcs, hit sparks, death motes, magic/arrow/boulder bolts with trails, pooled projectiles, and a short camera punch. Follow-up audit verifies the cone's actual apex axis against Godot's generated mesh, aligns the projectile visual with its initial target heading, replaces per-spawn child scans/mesh/material creation in projectile trails with a bounded per-parent reusable trail pool (14 med / 28 high; none on low), and preserves a projectile's last heading if its target dies. Runtime tests cover quality budgets, trail reuse, arrow direction, lost targets, and the 28-projectile pool cap. Unshaded/emissive only — no extra lights. Device FPS still unmeasured.  
**E — siege (this pass):** gate, north/south wall segments and watchtowers hide their intact structure mesh on the real `UnitActor._die()` path, then leave persistent named debris with bounded tween-based tumble, bounce, dust, shock ring and crater. Each wall flank has independent breach state; the open flank releases movement while an intact flank continues to block. Runtime tests exercise real damage/death signals, visual hiding, independent wall state and one-time wreckage. CI also captures post-collapse north wall, south wall and watchtower screenshots. Full rigid-body debris physics remains out of scope for GLES; device FPS and on-device visual review remain outstanding.  
**F — camera/UI/quality (verified in CI run #292):** mouse/touch pan uses a shared clamped routine with inertia; native two-finger pinch is preserved by disabling mouse-from-touch emulation. Kingdom/world double-tap recenter defers the first tap to avoid triggering a building/node action, while battle taps remain army commands and recenter uses its HUD button. Kingdom top controls have 56px hit rectangles; bottom nav is 92px. The kingdom home pose is framed wider (distance 32, height ratio 1.0, FOV 38). Kingdom lighting is balanced separately (key 0.86, ambient 0.40, fill/bounce 0.11/0.07, exposure 0.88, reduced glow). Quality drives FPS cap (30/45/60) and MeshFactory only — never mutate root MSAA or 3D scale at runtime. The Arabic FPS/quality meter lives on the App overlay (`show_fps`, default on). CI verifies settings, native pinch, lighting limits and home framing. Device FPS remains unmeasured. Android APK export is now part of the CI workflow; device FPS and on-device visual acceptance remain outstanding.

## What this diagnosis is not

It is not a claim that Malek Wars matches a commercial original. It is a map of the real files after the organic-GLB and dress-the-kingdom passes, so Phase A can change the world that players actually see.


## Phase G — Kingdom art integration (in progress)

The first kingdom composition pass adds two modular CC0 stone watchtowers flanking the outer gate and two authored skinned Malek shield-infantry guards at the entrance. Runtime assertions count both landmark types in the actual instantiated kingdom scene. This strengthens the gate silhouette and adds full authored character silhouettes without replacing existing building slots or gameplay systems. Awaiting CI import/runtime tests and screenshot review; no APK was built.


## Phase G — Castle visual pass (awaiting validation)

The main castle gains four corner towers at level 1 with a coordinated warm-red, blue, teal and terracotta palette, reduced pale-stone tinting, two recessed keep windows, stone sills and a timber lintel. Kingdom-only lighting is lowered to protect stone highlights and preserve material contrast; other biomes are unchanged. Runtime assertions cover the four tower roofs and stricter exposure/key-light bounds. Review the new CI kingdom screenshot before accepting the visual change.


## Phase G — Gate torch detail and validation correction

The prior runtime failure was a false negative in the castle roof counter: Godot auto-suffixes repeated child names. The scanner now counts the roof-name prefix and independently asserts two named entrance torches. Torch lights remain disabled by the existing Low-quality branch. Awaiting CI runtime and screenshot validation.


## Phase H — Village outskirts

The kingdom environment now includes quality-scaled cottage hamlets beyond the palisade (2/4/6 on Low/Medium/High), with varied roof colors, warm windows, chimneys, fenced yards, kitchen gardens, wood storage and stepping-stone paths. The new scene elements are Compatibility-safe static meshes and do not add dynamic lights or particles. Runtime tests count houses, fences and gardens. Final visual acceptance remains subject to the fresh in-engine screenshot.


## Phase H — Building and environment identity

Distinctive props now communicate each building's function at a glance (training targets, hay, lumber, ore, storage, study, healing and smithing). A small orchard and flower beds add secondary landscape detail. These are static Compatibility-safe meshes and do not alter progression, save data or gameplay APIs. Runtime assertions cover representative props and landscape elements; visual approval remains pending fresh screenshots.
