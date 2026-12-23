# Mob Arena — first playable prototype

A clean Unity project workspace inside this repository. The legacy Malek Wars files at the repository root are intentionally untouched; all new game work lives under `MobArena/`.

## Target
- Unity 2022.3 LTS (project version pinned to 2022.3.22f1).
- Android portrait orientation, touch-first controls.
- Android minimum API 23; ARMv7 and ARM64.
- Original placeholder geometry and gameplay code. No Mob Control assets, branding, sounds, or copied level layouts.

## Open and run
1. Clone this repository and check out branch `arena/mobarena-prototype`.
2. In Unity Hub choose **Add project from disk** and select the `MobArena` folder (not the repository root).
3. Open the project and open `Assets/Scenes/MobArena.unity`.
4. Press Play. The prototype scene is assembled at runtime by `MobArenaBootstrap`.

## Controls
- Drag horizontally to move the cannon.
- Hold the screen to launch mobs continuously.
- In the Editor, hold the left mouse button or Space to fire; press R to reset.
- Mobs pass through multiplier gates and damage the enemy base.

## Included systems
- Cannon movement with touch and mouse input.
- Continuous firing with a bounded active-unit limit.
- Reusable mob pool (prewarmed, no instantiate/destroy loop during normal play).
- Ordered x2/x3 gate checks; clones inherit the next gate index to prevent re-triggering the same gate.
- Enemy base health, victory state, and restart.
- EditMode tests for multiplier capacity boundaries.
- Android portrait defaults and API/ABI target settings applied by an Editor setup hook.

## Verify
- Run EditMode tests from **Window → General → Test Runner**.
- Build an Android Development APK from **File → Build Settings → Android**.
- Profile on a physical Android device before raising the active mob cap.

## Known prototype limits
This is a mechanics proof, not a finished commercial game. Placeholder primitives and basic IMGUI are temporary. There are no enemy squads, champion units, upgrade cards, campaign progression, cloud services, monetization, final art/audio, or release signing configuration yet. Gate balancing, device performance, scene framing, and touch behavior still require Unity Editor/device validation.
