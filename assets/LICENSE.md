# Malek Wars art sources

## Original Malek Wars

| Path | What | License |
|---|---|---|
| `assets/materials/*.jpg` | Original albedo maps | Project owned |
| `assets/models/malek/*.glb` | Original skinned characters (glTF `skins`, `JOINTS_0` / `WEIGHTS_0`, inverse bind matrices) plus clips idle/walk/run/attack/defend/hurt/death/victory | Project owned |
| `scripts/mesh/*.gd` | Procedural fallback kits, Kenney assemblers, gallery | Project owned |
| `preview/img/*.jpg` | Still frames | Project owned |

The procedural files remain available as a fallback and are still generated for all non-curated unit types.

## Third-party CC0 (fetched by the build)

Kenney Castle Kit 2.0 (`assets/models/kenney/*.glb`, `Textures/colormap.png`)

- Author: Kenney (www.kenney.nl)
- License: Creative Commons Zero (CC0 1.0) — `assets/models/kenney/LICENSE.txt`
- Use: modular walls, towers, gates, flags, trees, rocks, siege engines
- Malek Wars **castle and buildings** are original layouts assembled from these modules, not a copy of Lords Mobile architecture

Do not claim packs that are not in this folder.

## Preview vendor

`preview/vendor/three/` is three.js r160 (MIT) for the offline HTML GLB gallery. It is not used by the Godot APK.

### KayKit Adventurers Character Pack 1.0 — Knight, Barbarian, Mage, Rogue

- Runtime models: `assets/models/curated/kaykit_{knight,barbarian,mage,rogue}.glb`
- Author: Kay Lousberg / KayKit
- Source repository: https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0
- Pinned source revision: `672074b73ba276876a19e8816ecdc5241817ab47`
- License: Creative Commons Zero (CC0 1.0); commercial use and modification allowed, attribution optional.
- License text: `assets/models/curated/KAYKIT_LICENSE.txt`
- Build fetcher: `tools/fetch_curated_assets.sh`
- The original GLBs are downloaded from the pinned public source during CI; they are not hand-copied into the repository. The coordinated models are used for knight, swordsman/spearman, archer/crossbow and mage troop visuals. Hero visuals and other specialist units retain their existing models pending individual art review.
