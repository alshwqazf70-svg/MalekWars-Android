# Malek Wars art sources

## Original Malek Wars

| Path | What | License |
|---|---|---|
| `assets/materials/*.jpg` | Original albedo maps | Project owned |
| `assets/models/malek/*.glb` | Original characters, cavalry, and hero kits with node rigs and clips (`idle`, `walk`, `run`, `attack`, `defend`, `hurt`, `death`, `victory`) authored for Malek Wars | Project owned |
| `scripts/mesh/*.gd` | Procedural fallback kits, Kenney assemblers, gallery | Project owned |
| `preview/img/*.jpg` | Still frames | Project owned |

These characters are **not** Mixamo, KayKit, or Lords Mobile. KayKit Adventurers could not be fetched (Git LFS host blocked in this environment).

## Third-party CC0 (actually vendored)

Kenney Castle Kit 2.0 (`assets/models/kenney/*.glb`, `Textures/colormap.png`)

- Author: Kenney (www.kenney.nl)
- License: Creative Commons Zero (CC0 1.0) — `assets/models/kenney/LICENSE.txt`
- Use: modular walls, towers, gates, flags, trees, rocks, siege engines
- Malek Wars **castle and buildings** are original layouts assembled from these modules, not a copy of Lords Mobile architecture

Do not claim packs that are not in this folder.

## Preview vendor

`preview/vendor/three/` is three.js r160 (MIT) for the offline HTML GLB gallery. It is not used by the Godot APK.
