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
| 100 | 101 | 1.45 ms | 3.45 ms | 0.21 ms | 1.66 ms | 5% | 35.3 MB |
| 300 | 301 | 3.71 ms | 7.56 ms | 0.42 ms | 4.12 ms | 12% | 35.3 MB |
| 500 | 501 | 6.91 ms | 13.06 ms | 0.63 ms | 7.54 ms | 23% | 35.3 MB |
| 1000 | 1001 | 13.98 ms | 24.98 ms | 1.14 ms | 15.12 ms | 45% | 35.3 MB |
| 1500 | 1310 | 16.17 ms | 34.59 ms | 1.22 ms | 17.39 ms | 52% | 35.3 MB |
| 2000 | 1320 | 16.58 ms | 31.54 ms | 1.24 ms | 17.81 ms | 53% | 35.3 MB |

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

## Known costs

- `_build_grids`, the position snapshot (`store.px/pz`) and the linear blast and
  splash queries are the remaining hot spots.
- Software rendering (CI screenshots) is 10–20× slower than a phone GPU and is
  only used to prove the picture is right, never to judge speed.
- `PERF level=… draw_calls=… mem_mb=…` lines in the screenshot job are the only
  draw-call numbers available here; a phone's numbers should come from the
  in-game readout.
