# Mob Arena — prototype

A clean Unity prototype workspace inside this repository. The legacy Malek Wars files at the repository root are intentionally untouched; all new game work lives under `MobArena/`.

## Target
- Unity 2022.3 LTS (use the latest installed 2022.3 patch).
- Android, portrait orientation, touch-first controls.
- Original placeholder geometry and gameplay code; no Mob Control assets, branding, sounds, or copied level layouts.

## Open and run
1. Open the `MobArena` folder in Unity Hub.
2. Open the generated scene or create an empty scene and press Play.
3. `Assets/Scripts/MobArenaBootstrap.cs` builds the playable prototype at runtime.

## Prototype controls
- Drag horizontally to move the cannon.
- Hold/tap the fire area (or use Space in the Editor) to launch mobs.
- Mobs pass through multiplier gates, then attack the enemy base.
- The base has health; destroying it completes the run.

## Current scope
This is a mechanics prototype, not a finished game. The next milestones are deterministic gate tests, pooling/performance profiling on a real Android device, authored levels, original art/audio, save progression, and Arabic/English UI.

## Performance principles
- Reuse mob GameObjects through a bounded pool.
- Keep physics simple and use trigger volumes for gates/base.
- Avoid per-frame allocations in the mob update path.
- Profile on device before increasing active mob limits.
