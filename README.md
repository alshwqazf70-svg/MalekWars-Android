# Malek Wars

Fantasy 3D kingdom strategy for Android. Built with Godot 4.3 (GL Compatibility).

Identity is original. Systems are inspired by large mobile kingdom-strategy games, without copying protected art, UI, characters, or audio.

## Playable now (v0.2)

- 3D kingdom with upgradable buildings and live resource production
- Touch camera: drag, pinch zoom, rotate
- Army training, research, heroes, equipment inventory
- Real-time battles with melee, ranged projectiles, type advantages, skills, AI
- 15 campaign stages across 5 chapters, star ratings, wounded/hospital
- World map nodes that launch marches into battles
- Save/load with offline production (capped at 8 hours)
- Arabic / English UI (Noto fonts, OFL)
- Quality settings: low / medium / high
- No real-money shop. No multiplayer (reserved, not faked)

## Run

Godot 4.3. Main scene: `scenes/boot.tscn`.

Headless tests:

```
godot --headless --path . --script res://tests/test_runner.gd
```

## Android APK

GitHub Actions workflow `.github/workflows/android.yml` exports:

- `MalekWars-debug-apk`
- `MalekWars-release-apk` (CI signing key, not a Play Store key)

Download artifacts from the Actions tab after a successful run. Signing secrets are not stored in this repository.

## Project layout

`scripts/` systems (combat, AI, economy, heroes, buildings, campaign, world, save, UI)  
`scenes/` boot, title, kingdom, battle, campaign, world map  
`assets/fonts/` OFL Noto faces  
`data/` designer notes mirroring Catalog  
`tests/` headless checks
