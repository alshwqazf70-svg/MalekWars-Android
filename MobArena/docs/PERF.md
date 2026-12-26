# Performance

Two questions matter: what a frame costs on the phone, and what to do when it
costs too much. This page records what has been measured, how, and what is still
an open question.

## What is measured here, and what is not

The build machine has no GPU and no phone. Everything below is CPU work in a
sandbox:

- **simulation**: one `step()` of the battle (movement, targeting, separation,
  obstacles, gates, damage).
- **crowd update**: turning the simulation state into the instance buffers the
  GPU consumes (`CrowdView.update_from`). This runs every rendered frame and is
  pure CPU.
- **frame**: simulation + crowd update. It is the part of a frame this project
  controls; the draw itself is the driver's.

Not measured here: GPU time, thermal throttling, the actual frame rate on a real
device. Those are measured on the phone with the readout described below.

## Frame cost per army size

`godot --headless --path MobArena --script res://tests/bench_crowd.gd`

Sandbox CPU, simulation at 30 Hz, 240 ticks per size, no rendering.

| soldiers | agents | sim avg | sim p99 | crowd avg | frame avg | of a 33 ms frame | memory |
|---|---|---|---|---|---|---|---|
| 100 | 101 | 1.44 ms | 3.36 ms | 0.19 ms | 1.62 ms | 5% | 35.4 MB |
| 300 | 301 | 3.63 ms | 6.99 ms | 0.38 ms | 4.01 ms | 12% | 35.4 MB |
| 500 | 501 | 6.89 ms | 12.57 ms | 0.63 ms | 7.52 ms | 23% | 35.4 MB |
| 1000 | 1001 | 13.62 ms | 24.44 ms | 1.07 ms | 14.69 ms | 44% | 35.4 MB |
| 1500 | 1310 | 16.72 ms | 33.41 ms | 1.24 ms | 17.96 ms | 54% | 35.4 MB |
| 2000 | 1320 | 17.45 ms | 40.16 ms | 1.36 ms | 18.81 ms | 56% | 35.4 MB |

Re-measured after the battle clock and the stage-sized culling box landed. The
same code measures ±5 % between runs on this sandbox (and up to 30 % worse while
another Godot process shares the CPU), so treat a single row as a band, not a
digit. Always check `pgrep -af godot` before believing a benchmark.

"agents" is capped at 1320 (560 blue + 760 red); beyond that a stack carries
several logical soldiers, so 1500 and 2000 soldiers cost about the same.

Memory stays flat because the buffers are preallocated once: crowd instance
buffers, the unit store, the effects pools. Nothing in a battle allocates per
soldier.

A real device reports through the in-game readout instead:

1. pause a battle → **إظهار قياس الأداء** (Show performance)
2. the HUD prints `fps  avg/p99 ms`, the army size and memory, four times a
   second, top left.
3. play the heaviest stage (level 55–60) for two minutes and read it.

## What was done to get here

- **The culling box comes from the stage** (`CrowdView.set_bounds`): the old box
  was a constant 20 m × 55 m, which the open battlefields can outgrow. A culled
  MultiMesh would have taken the whole army with it.
- **Crowd animation runs on a battle clock**, not on the global `TIME` uniform:
  a paused battle holds every soldier mid-stride, and a cinematic slow motion is
  now a scale on that clock. The clock is pushed only to the clips that are on
  screen this frame.
- **`update_from` allocates nothing per frame**: the alive list, the per-type
  scale/team/kind tables and the shadow buffer are members built once in
  `setup()`.
- **The ink outline is quality-gated**: the low quality setting drops the second
  pass for the rank and file but keeps it for heroes and heavies.

- **Spatial grids + stored neighbours** for separation and targeting: tick cost
  fell by roughly a third, and the p99 by more than half.
- **Route fields are cached per soldier** for three ticks: a heading does not
  need to be recomputed thirty times a second.
- **Flow-field rebuilds are sliced** (900 cells per refresh): opening a door or
  dropping a bridge costs a fraction of a frame instead of a stall.
- **Crowd level of detail**: past 260 live agents, soldiers switch to a lighter
  mesh with the same silhouette, colours and animation (~1640 → ~620 triangles
  each). The number of soldiers never changes.
- **Instance buffers grow on demand** instead of reserving full team capacity
  for every unit type.

## Measured in this phase (headless, software rendering, no GPU)

`tests/bench_paths.gd` compares each rewritten path with the exact code it
replaced, in the same process:

| path | before | after | speed-up |
|---|---|---|---|
| `LevelData.center()` per soldier per tick on a curved stage (300 000 calls) | 590 795 us | 98 131 us (`center_at`, quarter-metre table + lerp) | **6.0×** |
| area blast over 900 live enemies (3 000 casts, radius 3 m) | 1 348 250 us | 202 836 us (walks the red grid) | **6.6×** |

Both blast variants returned exactly 220 653 hits in that run, so the fast path
is not a different query, only a cheaper one. The crowd benchmark's state hash
is unchanged by these edits (`1868430163` at 100 soldiers, `192327031` at 2000),
so the simulation is bit-identical to before the optimisation.

`tests/bench_crowd.gd` on this machine (software rendering, one core):

| soldiers | agents | sim avg ms | sim p99 ms | crowd ms | frame ms | mem MB |
|---|---|---|---|---|---|---|
| 100 | 101 | 1.33 | 2.26 | 0.21 | 1.53 | 47.6 |
| 500 | 501 | 7.14 | 14.16 | 0.78 | 7.92 | 47.6 |
| 1000 | 1001 | 13.87 | 26.33 | 1.29 | 15.16 | 47.6 |
| 2000 | 1320 | 16.25 | 30.17 | 1.50 | 17.75 | 47.6 |

Frame budget target for 60 fps is 16.6 ms; the 1000-soldier case sits just under
it here and the 2000 case (agent cap) is ~1.5 ms over, which is what the
automatic anti-aliasing step-down and the crowd LOD are for.

## Anti-aliasing steps down by itself

`BattleController._watch_frame_rate()` averages the frame time over 2.5 s
windows. If the average is worse than 30 ms it drops MSAA 4× → 2× → off, and at
the last step also caps 3D scaling at 0.85. It never steps back up inside a
battle, so the picture cannot shimmer between settings.

## Known costs

- `_build_grids` and the position snapshot (`store.px/pz`) still walk the full
  pool every tick. A compact live list would cut that, but it changes the slot
  layout the crowd view relies on, so it needs its own measurement pass.
- Software rendering (CI screenshots) is 10–20× slower than a phone GPU and is
  only used to prove the picture is right, never to judge speed.
- `PERF level=… draw_calls=… mem_mb=…` lines in the screenshot job are the only
  draw-call numbers available here; a phone's numbers should come from the
  in-game readout.

## CI performance report

Every push runs `tests/bench_crowd.gd` in the Tests job (100–2000 soldiers,
240 ticks each, simulation + crowd buffer writes, no rendering). The output
lands in the job summary and as the `perf-report` artifact: per size it
prints peak agents, sim average and p99 tick time, crowd update time, the
full frame (sim + crowd) with p95/p99/worst percentiles, the fps they imply,
battle setup (load) time, static memory, and a hash of the final state — so
an optimisation that changes speed without changing the fight is provable
from the hash alone. These are headless-CI numbers on a shared runner: a
regression tripwire, never a claim about a real phone. Phone truth still
comes from the in-game readout on hardware.
