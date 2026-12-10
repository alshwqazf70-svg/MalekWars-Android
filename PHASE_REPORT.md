# Malek Wars — Phase report 0.2

Date: 2026-12-10  
Branch: `arena/f7a0484c-malekwars-android`

## Audit of the previous repo

The previous `main` commit was a single scene (`scenes/main.tscn` + `scripts/main.gd`): a green plane, capsule “soldiers”, tap-to-move, and enemies that walked closer but never dealt damage, never died, and never ended a match. No kingdom, no save, no Android export, no CI.

Godot version in `project.godot` was already 4.3 with GL Compatibility. That choice is kept.

## What was implemented

Playable single-player slice plus kingdom/economy/campaign/world:

- Boot → title → kingdom hub
- 3D environments (meadow, forest, desert, fortress, cave, kingdom) built at runtime
- Stylized 3D units, heroes, monsters, and buildings composed in `MeshFactory` (original, no third-party game assets)
- Iso camera with pan / pinch zoom / rotate
- Combat with HP, death, melee, projectiles, type chart, hero skills, boss brain
- 15 campaign stages, star rating, rewards, hero unlocks
- Buildings, resources, training queue, research, hospital wounded, workshop craft
- JSON save in `user://malek_wars_save.json` with version field and offline production
- Arabic + English UI using OFL Noto fonts
- GitHub Actions: headless tests + debug APK + release APK artifacts

## Files created or replaced

Core: `project.godot`, `export_presets.cfg`, `.github/workflows/android.yml`, `icon.png`  
Autoloads: `App`, `Loc`, `Catalog`, `GameState`, `SaveSystem`, `AudioManager`  
Systems under `scripts/` as listed in README  
Scenes: `boot`, `title`, `kingdom`, `battle`, `campaign`, `world_map`  
Tests: `tests/test_runner.gd`

Legacy `scenes/main.tscn` remains; it is no longer the main scene.

## Tests run in this environment

This sandbox cannot download Godot editor binaries (GitHub release assets are blocked here). Script structure was written against Godot 4.3 GDScript. CI on GitHub runners will:

1. Import the project
2. Run `tests/test_runner.gd`
3. Export APKs

## Remaining issues (honest)

- Visuals are authored from engine primitives, not hand-sculpted film-quality meshes. Silhouettes differ by unit/hero/monster, but this is not AAA art.
- March travel on the world map is immediate (research/watchtower are wired for a later travel-time pass).
- Alliance hall is intentionally locked; there is no fake multiplayer.
- Combat represents large armies with a capped number of 3D actors.
- Android export depends on GitHub Actions succeeding; APK link appears after the first green run.
- No production Play Store keystore is in the repo (by design).

## 0.2.1 visual/systems pass

- Buildings: unique silhouettes, 3 visual tiers by level, plots for unbuilt slots, scaffolding while busy, city wall ring, roads, plaza, torches
- Units: rigged legs/arms/weapons, walk cycle, attack swing, team rings, hero colors, mixed kingdom patrols matching army
- Heroes: gear now applies to battle stats
- CI: Android SDK installed via official command-line tools (previous marketplace action failed)

## Next

1. Confirm CI APK installs on a phone
2. Tune timings and army caps after device play
3. Add more unique building LODs and battlefield props
4. Keep multiplayer postponed until a real server exists
