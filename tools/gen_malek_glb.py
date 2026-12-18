#!/usr/bin/env python3
"""Original Malek Wars organic skinned GLBs (anatomical lofts + atlas, not box kits)."""
from __future__ import annotations

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from malek_geom import (  # noqa: E402
    Mesh,
    basis_from,
    build_atlas,
    build_normal_atlas,
    q_from_euler,
    vadd,
    vmul,
    world_pos,
    write_skinned_glb,
)

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "models" / "malek"
ATLAS_PATH = OUT / "atlas.png"
NORMAL_ATLAS_PATH = OUT / "shared_character_normal_atlas.png"
# The 512 albedo atlas is embedded in every skinned GLB *and* shipped beside them
# as the runtime fallback material's texture. Both must be the same bytes, so the
# generator writes the shared copy itself instead of leaving it to be created by
# hand once and then silently go stale.
SHARED_ATLAS_PATH = OUT / "shared_character_atlas.png"


def human_bones():
    # A fuller humanoid hierarchy with articulated elbows, wrists, knees and
    # ankles. Keep the original core indices stable for existing mesh builders.
    return [
        {"name": "rig", "translation": [0, 0, 0], "parent": -1},
        # Heroic-realistic proportions: the old hips/spine stack put a 1.48 m
        # figure on a 1/5.6 head. Legs and spine are lengthened together so the
        # boots stay exactly on the ground plane (see add_legs) while the head
        # lands near 1/7.5 of total height.
        {"name": "hips", "translation": [0, 0.50, 0], "parent": 0},
        {"name": "spine", "translation": [0, 0.40, 0], "parent": 1},
        {"name": "head", "translation": [0, 0.16, 0], "parent": 9},
        {"name": "arm_l", "translation": [-0.30, 0.14, 0], "parent": 2},
        {"name": "arm_r", "translation": [0.30, 0.14, 0], "parent": 2},
        {"name": "weapon", "translation": [0.0, -0.02, 0.04], "parent": 13},
        {"name": "leg_l", "translation": [-0.13, 0.0, 0], "parent": 1},
        {"name": "leg_r", "translation": [0.13, 0.0, 0], "parent": 1},
        {"name": "neck", "translation": [0.0, 0.16, 0.0], "parent": 2},
        {"name": "forearm_l", "translation": [0.0, -0.16, 0.02], "parent": 4},
        {"name": "hand_l", "translation": [0.0, -0.18, 0.02], "parent": 10},
        {"name": "forearm_r", "translation": [0.0, -0.16, 0.02], "parent": 5},
        {"name": "hand_r", "translation": [0.0, -0.18, 0.02], "parent": 12},
        {"name": "knee_l", "translation": [0.0, -0.24, 0.02], "parent": 7},
        {"name": "foot_l", "translation": [0.0, -0.22, 0.0], "parent": 14},
        {"name": "knee_r", "translation": [0.0, -0.24, 0.02], "parent": 8},
        {"name": "foot_r", "translation": [0.0, -0.22, 0.0], "parent": 16},
        # Three secondary bones give the cape real follow-through instead of the
        # single rigid plate bound to spine/hips. Appended last so every existing
        # joint index (0..17) is untouched.
        {"name": "cape_1", "translation": [0, 0.30, -0.16], "parent": 2},
        {"name": "cape_2", "translation": [0, -0.30, -0.06], "parent": 18},
        {"name": "cape_3", "translation": [0, -0.30, -0.04], "parent": 19},
    ]


JOINTS_HUMAN = [
    "hips", "spine", "head", "arm_l", "arm_r", "weapon", "leg_l", "leg_r",
    "neck", "forearm_l", "hand_l", "forearm_r", "hand_r", "knee_l", "foot_l",
    "knee_r", "foot_r",
    # Cape chain: appended so the original 17 indices keep their meaning for
    # animations, tools and the runtime skin lookup.
    "cape_1", "cape_2", "cape_3",
]
H, S, HD, AL, AR, WP, LL, LR = 1, 2, 3, 4, 5, 6, 7, 8
NECK, FL, HL, FR, HR, KL, FTL, KR, FTR = 9, 10, 11, 12, 13, 14, 15, 16, 17
CAPE1, CAPE2, CAPE3 = 18, 19, 20
SEG = 42  # Higher tessellation reduces faceting on anatomy, cloth and forged armor.


def _wp(bones, idx):
    return world_pos(bones, idx)


def rot_ch(node, keys):
    times = [k[0] for k in keys]
    values = []
    for k in keys:
        values.extend(q_from_euler(*k[1]))
    return {"node": node, "path": "rotation", "times": times, "values": values}


def vec3_ch(node, path, keys):
    times = [k[0] for k in keys]
    values = []
    for k in keys:
        values.extend(k[1])
    return {"node": node, "path": path, "times": times, "values": values}


def human_anims():
    hips_rest = (0.0, 0.50, 0.0)
    return [
        {
            "name": "idle",
            "channels": [
                rot_ch(4, [(0, (8, 0, 6)), (0.8, (4, 0, 8)), (1.6, (8, 0, 6))]),
                rot_ch(5, [(0, (6, 0, -6)), (0.8, (10, 0, -4)), (1.6, (6, 0, -6))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.8, (3, 6, 0)), (1.6, (0, 0, 0))]),
                rot_ch(2, [(0, (0, 0, 0)), (0.8, (2, 0, 0)), (1.6, (0, 0, 0))]),
                vec3_ch(2, "scale", [(0, (1, 1, 1)), (0.8, (1.02, 1.035, 1.02)), (1.6, (1, 1, 1))]),
                rot_ch(9, [(0, (0, 0, 0)), (0.8, (1, 2, 0)), (1.6, (0, 0, 0))]),
                rot_ch(10, [(0, (2, 0, 0)), (0.8, (-2, 0, 0)), (1.6, (2, 0, 0))]),
                rot_ch(12, [(0, (-2, 0, 0)), (0.8, (2, 0, 0)), (1.6, (-2, 0, 0))]),
                # Cape chain: slow, delayed breath sway so the cloth never
                # moves in lockstep with the shoulders.
                rot_ch(CAPE1, [(0, (3.0, 0, 1.6)), (0.55, (4.6, 0, 2.6)), (1.05, (3.4, 0, 2.2)), (1.6, (3.0, 0, 1.6))]),
                rot_ch(CAPE2, [(0, (2.0, 0, 0.8)), (0.62, (3.4, 0, 1.6)), (1.12, (2.6, 0, 1.2)), (1.6, (2.0, 0, 0.8))]),
                rot_ch(CAPE3, [(0, (1.0, 0, 0.4)), (0.70, (2.6, 0, 1.0)), (1.20, (1.8, 0, 0.7)), (1.6, (1.0, 0, 0.4))]),
            ],
        },
        {
            "name": "walk",
            "channels": [
                rot_ch(7, [(0, (-28, 0, 0)), (0.5, (28, 0, 0)), (1.0, (-28, 0, 0))]),
                rot_ch(8, [(0, (28, 0, 0)), (0.5, (-28, 0, 0)), (1.0, (28, 0, 0))]),
                rot_ch(4, [(0, (20, 0, 8)), (0.5, (-20, 0, 8)), (1.0, (20, 0, 8))]),
                rot_ch(5, [(0, (-20, 0, -8)), (0.5, (20, 0, -8)), (1.0, (-20, 0, -8))]),
                # Contra-posto: pelvis rolls and twists into the stride, the
                # chest counter-twists, and the head holds level so the soldier
                # never looks like a stiff swinging plank.
                rot_ch(1, [(0, (0, 4, 5)), (0.25, (0, 0, 0)), (0.5, (0, -4, -5)), (0.75, (0, 0, 0)), (1.0, (0, 4, 5))]),
                rot_ch(2, [(0, (1.5, -3, -1)), (0.5, (1.5, 3, 1)), (1.0, (1.5, -3, -1))]),
                rot_ch(3, [(0, (-1, 0, -2)), (0.25, (-1, 0, 0)), (0.5, (-1, 0, 2)), (0.75, (-1, 0, 0)), (1.0, (-1, 0, -2))]),
                # Ankles: heel strike, flat stance, toe-off, then a lifted swing.
                rot_ch(15, [(0, (7, 0, 0)), (0.25, (0, 0, 0)), (0.5, (-7, 0, 0)), (0.75, (4, 0, 0)), (1.0, (7, 0, 0))]),
                rot_ch(17, [(0, (-7, 0, 0)), (0.25, (4, 0, 0)), (0.5, (7, 0, 0)), (0.75, (0, 0, 0)), (1.0, (-7, 0, 0))]),
                vec3_ch(1, "translation", [
                    (0, hips_rest),
                    (0.25, (0.0, 0.535, 0.0)),
                    (0.5, hips_rest),
                    (0.75, (0.0, 0.535, 0.0)),
                    (1.0, hips_rest),
                ]),
                rot_ch(14, [(0, (4, 0, 0)), (0.5, (18, 0, 0)), (1.0, (4, 0, 0))]),
                rot_ch(16, [(0, (18, 0, 0)), (0.5, (4, 0, 0)), (1.0, (18, 0, 0))]),
                rot_ch(10, [(0, (8, 0, 0)), (0.5, (-8, 0, 0)), (1.0, (8, 0, 0))]),
                rot_ch(12, [(0, (-8, 0, 0)), (0.5, (8, 0, 0)), (1.0, (-8, 0, 0))]),
                rot_ch(CAPE1, [(0, (5, 0, 1.5)), (0.25, (7, 0, -1.5)), (0.5, (5, 0, 1.5)), (0.75, (7, 0, -1.5)), (1.0, (5, 0, 1.5))]),
                rot_ch(CAPE2, [(0, (2, 0, 2.5)), (0.30, (6, 0, -2.5)), (0.55, (2, 0, 2.5)), (0.80, (6, 0, -2.5)), (1.0, (2, 0, 2.5))]),
                rot_ch(CAPE3, [(0, (-1, 0, 3.5)), (0.35, (7, 0, -3.5)), (0.60, (-1, 0, 3.5)), (0.85, (7, 0, -3.5)), (1.0, (-1, 0, 3.5))]),
            ],
        },
        {
            "name": "run",
            "channels": [
                rot_ch(7, [(0, (-42, 0, 0)), (0.28, (42, 0, 0)), (0.55, (-42, 0, 0))]),
                rot_ch(8, [(0, (42, 0, 0)), (0.28, (-42, 0, 0)), (0.55, (42, 0, 0))]),
                rot_ch(4, [(0, (30, 0, 8)), (0.28, (-30, 0, 8)), (0.55, (30, 0, 8))]),
                rot_ch(5, [(0, (-30, 0, -8)), (0.28, (30, 0, -8)), (0.55, (-30, 0, -8))]),
                rot_ch(1, [(0, (0, 6, 7)), (0.14, (0, 0, 0)), (0.28, (0, -6, -7)), (0.41, (0, 0, 0)), (0.55, (0, 6, 7))]),
                rot_ch(2, [(0, (7, -5, 0)), (0.28, (7, 5, 0)), (0.55, (7, -5, 0))]),
                rot_ch(3, [(0, (-5, 0, -2)), (0.28, (-5, 0, 2)), (0.55, (-5, 0, -2))]),
                rot_ch(15, [(0, (12, 0, 0)), (0.14, (-2, 0, 0)), (0.28, (-12, 0, 0)), (0.41, (6, 0, 0)), (0.55, (12, 0, 0))]),
                rot_ch(17, [(0, (-12, 0, 0)), (0.14, (6, 0, 0)), (0.28, (12, 0, 0)), (0.41, (-2, 0, 0)), (0.55, (-12, 0, 0))]),
                vec3_ch(1, "translation", [
                    (0, hips_rest),
                    (0.14, (0.0, 0.56, 0.0)),
                    (0.28, hips_rest),
                    (0.41, (0.0, 0.56, 0.0)),
                    (0.55, hips_rest),
                ]),
                rot_ch(14, [(0, (8, 0, 0)), (0.28, (30, 0, 0)), (0.55, (8, 0, 0))]),
                rot_ch(16, [(0, (30, 0, 0)), (0.28, (8, 0, 0)), (0.55, (30, 0, 0))]),
                rot_ch(10, [(0, (12, 0, 0)), (0.28, (-12, 0, 0)), (0.55, (12, 0, 0))]),
                rot_ch(12, [(0, (-12, 0, 0)), (0.28, (12, 0, 0)), (0.55, (-12, 0, 0))]),
                rot_ch(CAPE1, [(0, (16, 0, 3)), (0.14, (21, 0, -3)), (0.28, (16, 0, 3)), (0.41, (21, 0, -3)), (0.55, (16, 0, 3))]),
                rot_ch(CAPE2, [(0, (12, 0, 5)), (0.18, (19, 0, -5)), (0.32, (12, 0, 5)), (0.45, (19, 0, -5)), (0.55, (12, 0, 5))]),
                rot_ch(CAPE3, [(0, (9, 0, 7)), (0.22, (17, 0, -7)), (0.36, (9, 0, 7)), (0.49, (17, 0, -7)), (0.55, (9, 0, 7))]),
            ],
        },
        {
            "name": "attack",
            "channels": [
                rot_ch(5, [(0, (20, 0, -10)), (0.06, (42, 8, 6)), (0.16, (-95, 10, -20)), (0.28, (-110, 6, -16)), (0.45, (10, 0, -8))]),
                # The blade trails the hand by ~3 frames and settles after the
                # body has stopped, which is what sells the weight of the strike.
                rot_ch(6, [(0, (0, 0, 0)), (0.09, (10, 0, 0)), (0.19, (-38, 0, 0)), (0.33, (-52, 0, 0)), (0.38, (-30, 0, 0)), (0.45, (0, 0, 0))]),
                # Head counter-rotates against the torso twist and keeps facing
                # forward instead of being dragged into the swing.
                rot_ch(3, [(0, (0, 0, 0)), (0.09, (-3, -9, 0)), (0.19, (5, -13, 0)), (0.33, (6, -9, 0)), (0.45, (0, 0, 0))]),
                # Feet brace: the lead toe digs in, the rear heel lifts.
                rot_ch(15, [(0, (0, 0, 0)), (0.10, (-7, 0, 0)), (0.28, (-4, 0, 0)), (0.45, (0, 0, 0))]),
                rot_ch(17, [(0, (0, 0, 0)), (0.10, (9, 0, 0)), (0.28, (5, 0, 0)), (0.45, (0, 0, 0))]),
                rot_ch(2, [(0, (0, 0, 0)), (0.06, (-6, -8, 0)), (0.16, (12, 18, 0)), (0.28, (16, 14, 0)), (0.45, (0, 0, 0))]),
                rot_ch(12, [(0, (0, 0, 0)), (0.06, (-18, 0, 0)), (0.16, (38, 0, 0)), (0.28, (44, 0, 0)), (0.45, (0, 0, 0))]),
                rot_ch(13, [(0, (0, 0, 0)), (0.16, (-12, 0, 0)), (0.28, (-18, 0, 0)), (0.45, (0, 0, 0))]),
                rot_ch(CAPE1, [(0, (4, 0, 0)), (0.10, (9, 0, 2)), (0.22, (2, 0, -3)), (0.34, (-6, 0, -2)), (0.45, (0, 0, 0))]),
                rot_ch(CAPE2, [(0, (3, 0, 0)), (0.16, (8, 0, 3)), (0.28, (0, 0, -4)), (0.38, (-8, 0, -2)), (0.45, (0, 0, 0))]),
                rot_ch(CAPE3, [(0, (2, 0, 0)), (0.20, (7, 0, 4)), (0.32, (-2, 0, -5)), (0.42, (-9, 0, -3)), (0.45, (0, 0, 0))]),
            ],
        },
        {
            "name": "defend",
            "channels": [
                rot_ch(4, [(0, (10, 0, 8)), (0.08, (18, 0, -6)), (0.22, (-25, 0, 35)), (0.36, (-32, 0, 40)), (0.6, (-10, 0, 20))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.08, (-4, 0, 0)), (0.22, (8, 0, 0)), (0.36, (10, 0, 0)), (0.6, (4, 0, 0))]),
                rot_ch(10, [(0, (0, 0, 0)), (0.08, (22, 0, 0)), (0.22, (-18, 0, 0)), (0.6, (0, 0, 0))]),
                rot_ch(11, [(0, (0, 0, 0)), (0.22, (8, 0, 0)), (0.6, (0, 0, 0))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.08, (3, 0, 0)), (0.36, (6, 0, 0)), (0.6, (2, 0, 0))]),
                rot_ch(15, [(0, (0, 0, 0)), (0.10, (-5, 0, 0)), (0.6, (0, 0, 0))]),
                rot_ch(17, [(0, (0, 0, 0)), (0.10, (6, 0, 0)), (0.6, (0, 0, 0))]),
            ],
        },
        {
            "name": "hurt",
            "channels": [
                rot_ch(2, [(0, (0, 0, 0)), (0.12, (-18, -12, 0)), (0.35, (0, 0, 0))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.12, (16, -10, 0)), (0.35, (0, 0, 0))]),
                rot_ch(12, [(0, (0, 0, 0)), (0.12, (20, 0, 0)), (0.35, (0, 0, 0))]),
                rot_ch(10, [(0, (0, 0, 0)), (0.12, (-14, 0, 0)), (0.35, (0, 0, 0))]),
            ],
        },
        {
            "name": "death",
            "channels": [
                rot_ch(2, [(0, (0, 0, 0)), (0.18, (0, 0, 22)), (0.4, (0, 0, 52)), (0.62, (0, 0, 70)), (0.8, (0, 0, 78))]),
                rot_ch(7, [(0, (0, 0, 0)), (0.4, (12, 0, 6)), (0.8, (20, 0, 10))]),
                rot_ch(8, [(0, (0, 0, 0)), (0.4, (-6, 0, -4)), (0.8, (-10, 0, -8))]),
                rot_ch(14, [(0, (0, 0, 0)), (0.4, (32, 0, 0)), (0.8, (48, 0, 0))]),
                rot_ch(16, [(0, (0, 0, 0)), (0.4, (28, 0, 0)), (0.8, (42, 0, 0))]),
            ],
        },
        {
            "name": "victory",
            "channels": [
                rot_ch(5, [(0, (-10, 0, 0)), (0.4, (-160, 0, 10)), (0.8, (-120, 0, -10)), (1.2, (-160, 0, 10))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.6, (-8, 12, 0)), (1.2, (0, 0, 0))]),
                rot_ch(12, [(0, (0, 0, 0)), (0.4, (-24, 0, 0)), (0.8, (-14, 0, 0)), (1.2, (-24, 0, 0))]),
                rot_ch(13, [(0, (0, 0, 0)), (0.4, (-10, 0, 0)), (0.8, (-6, 0, 0)), (1.2, (-10, 0, 0))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.35, (2, 0, 1)), (0.8, (0, 0, -1)), (1.2, (0, 0, 0))]),
                rot_ch(2, [(0, (0, 0, 0)), (0.4, (-3, 2, 0)), (0.8, (-1, -1, 0)), (1.2, (0, 0, 0))]),
                rot_ch(15, [(0, (0, 0, 0)), (0.3, (-4, 0, 0)), (0.8, (0, 0, 0)), (1.2, (0, 0, 0))]),
                rot_ch(17, [(0, (0, 0, 0)), (0.3, (4, 0, 0)), (0.8, (0, 0, 0)), (1.2, (0, 0, 0))]),
                rot_ch(CAPE1, [(0, (6, 0, 0)), (0.45, (14, 0, 3)), (0.85, (10, 0, -3)), (1.2, (8, 0, 0))]),
                rot_ch(CAPE2, [(0, (4, 0, 0)), (0.52, (12, 0, 4)), (0.92, (7, 0, -4)), (1.2, (6, 0, 0))]),
                rot_ch(CAPE3, [(0, (2, 0, 0)), (0.60, (10, 0, 5)), (1.00, (4, 0, -5)), (1.2, (4, 0, 0))]),
            ],
        },
    ]


def add_torso(mesh: Mesh, sx, sy, sz, kit, bone=S, parent=H):
    slim = kit.get("slim", False)
    heavy = kit.get("heavy", False)
    wx = 0.16 if slim else (0.21 if heavy else 0.185)
    rings = []
    profile = [
        (-0.18, wx * 1.08, wx * 0.80, 0.00, 0.50, 0.00),
        (-0.10, wx * 1.02, wx * 0.76, 0.01, 0.58, 0.12),
        (0.00, wx * 0.773, wx * 0.59, 0.02, 0.70, 0.28),
        (0.10, wx * 0.90, wx * 0.70, 0.05, 0.82, 0.42),
        (0.20, wx * 1.08, wx * 0.82, 0.07, 0.90, 0.58),
        (0.28, wx * 1.293, wx * 0.80, 0.05, 0.96, 0.72),
        (0.34, wx * 1.16, wx * 0.62, 0.02, 0.98, 0.84),
        (0.40, wx * 0.42, wx * 0.38, 0.01, 1.00, 0.94),
        (0.48, wx * 0.28, wx * 0.26, 0.00, 1.00, 1.00),
    ]
    for yoff, rx, rz, zoff, blend, v in profile:
        rings.append((sx, sy + yoff, sz + zoff, rx, rz, blend, v))
    mesh.loft_rings(rings, SEG, bone, parent, cap_start=True, cap_end=True)


def add_head(skin: Mesh, hdx, hdy, hdz, kit):
    slim = kit.get("slim", False)
    # A 0.125 m tall skull on a 1.4 m body read as a chibi head (about 1/5.6).
    # These radii put the skull at roughly 1/7.5 of the figure while keeping
    # the face readable from the battle camera.
    rx, ry, rz = (0.088, 0.094, 0.098) if slim else (0.098, 0.104, 0.106)
    cx, cy, cz = hdx, hdy + 0.10, hdz
    # Skull loft with a neck join, jaw, cheeks, orbital brow and round cranium.
    rings = [
        (cx, cy - ry * 1.02, cz + 0.000, rx * 0.32, rz * 0.30, 0.55, 0.00),
        (cx, cy - ry * 0.86, cz + 0.012, rx * 0.44, rz * 0.40, 0.88, 0.08),
        (cx, cy - ry * 0.62, cz + 0.021, rx * 0.71, rz * 0.66, 0.93, 0.18),
        (cx, cy - ry * 0.40, cz + 0.027, rx * 0.83, rz * 0.75, 0.95, 0.30),
        (cx, cy - ry * 0.18, cz + 0.028, rx * 0.94, rz * 0.84, 0.96, 0.40),
        (cx, cy + ry * 0.02, cz + 0.036, rx * 1.00, rz * 0.88, 0.98, 0.50),
        (cx, cy + ry * 0.18, cz + 0.024, rx * 1.04, rz * 0.90, 0.99, 0.58),
        (cx, cy + ry * 0.32, cz + 0.014, rx * 1.07, rz * 0.88, 1.00, 0.66),
        (cx, cy + ry * 0.46, cz + 0.002, rx * 1.03, rz * 0.94, 1.00, 0.74),
        (cx, cy + ry * 0.68, cz - 0.012, rx * 0.90, rz * 0.86, 1.00, 0.86),
        (cx, cy + ry * 0.90, cz - 0.016, rx * 0.52, rz * 0.50, 1.00, 0.96),
        (cx, cy + ry * 1.04, cz - 0.010, rx * 0.26, rz * 0.24, 1.00, 1.00),
    ]
    skin.loft_rings(rings, 48, HD, NECK, True, True)
    # Cheeks sit in front of the skull loft so the face reads in three-quarter view.
    for side in (-1, 1):
        skin.ellipsoid((cx + side * rx * 0.62, cy - ry * 0.06, cz + rz * 0.84), 0.028, 0.034, 0.022, 5, 8, HD, NECK, 1.0)
    nz = cz + rz * 0.84
    skin.loft_rings(
        [
            (cx, cy - 0.006, nz, 0.012, 0.010, 1, 0.15),
            (cx, cy + 0.012, nz + 0.016, 0.017, 0.018, 1, 0.40),
            (cx, cy + 0.032, nz + 0.024, 0.014, 0.015, 1, 0.62),
            (cx, cy + 0.052, nz + 0.013, 0.010, 0.010, 1, 0.84),
            (cx, cy + 0.068, nz + 0.002, 0.006, 0.006, 1, 1.00),
        ],
        10,
        HD,
        NECK,
        True,
        True,
    )
    # Defined nostril wings and dark inset nostrils give the nose a readable underside.
    for side in (-1, 1):
        skin.ellipsoid((cx + side * 0.012, cy + 0.002, nz + 0.014), 0.008, 0.0055, 0.006, 5, 7, HD, NECK, 1.0)
    nostrils = Mesh("nostrils", (0.22, 0.12, 0.10), 0.0, 0.9, "iron")
    for side in (-1, 1):
        nostrils.ellipsoid((cx + side * 0.012, cy - 0.002, nz + 0.019), 0.0035, 0.0025, 0.002, 4, 6, HD, NECK, 1.0)
    # A subtle philtrum and a shaped chin keep the lower face from reading as a sphere.
    skin.capsule((cx, cy - ry * 0.18, cz + rz * 0.94), (cx, cy - ry * 0.31, cz + rz * 0.92), 0.0035, 0.003, 5, 3, HD, NECK, 1.0, 1.0)
    skin.ellipsoid((cx, cy - ry * 0.73, cz + rz * 0.68), rx * 0.43, ry * 0.19, rz * 0.55, 6, 9, HD, NECK, 0.98)
    # Ears with a shallow inner bowl.
    for side in (-1, 1):
        skin.ellipsoid((cx + side * (rx + 0.012), cy + 0.018, cz - 0.004), 0.016, 0.034, 0.012, 6, 8, HD, NECK, 1.0)
        skin.ellipsoid((cx + side * (rx + 0.004), cy + 0.016, cz + 0.004), 0.008, 0.018, 0.006, 4, 6, HD, NECK, 1.0)
    # Lips: fuller lower lip, thinner upper lip.
    skin.capsule((cx - 0.016, cy - ry * 0.26, cz + rz * 0.94), (cx + 0.016, cy - ry * 0.26, cz + rz * 0.92), 0.005, 0.005, 6, 3, HD, NECK, 1, 1)
    skin.capsule((cx - 0.018, cy - ry * 0.32, cz + rz * 0.56), (cx + 0.018, cy - ry * 0.32, cz + rz * 0.90), 0.007, 0.007, 6, 3, HD, NECK, 1, 1)

    eye = Mesh("eyes", (0.93, 0.93, 0.95), 0.0, 0.35, "white")
    iris = Mesh("iris", kit.get("eye", (0.22, 0.18, 0.12)), 0.05, 0.4, "gem")
    pupil = Mesh("pupil", (0.05, 0.04, 0.04), 0.0, 0.45, "iron")
    lids = Mesh("lids", tuple(max(0.0, c - 0.08) for c in kit.get("skin", (0.82, 0.62, 0.48))), 0.0, 0.62, "skin")
    catch = Mesh("catchlight", (1.0, 1.0, 1.0), 0.0, 0.2, "white")
    brow_c = kit.get("hair_c", (0.12, 0.09, 0.07))
    brow = Mesh("brow", brow_c, 0.0, 0.82, "fur")
    for side in (-1, 1):
        # +0.012 forward keeps min(eye z) > 0.095 now that the skull is smaller
        # (test_character_geometry asserts the eyes clear the front surface).
        ex, ey, ez = cx + side * rx * 0.40, cy + ry * 0.20, cz + rz * 1.00 + 0.012
        # Human-scale eyes: avoid the oversized glossy spheres that made faces read as cartoon figures.
        eye.ellipsoid((ex, ey, ez), 0.014, 0.012, 0.010, 8, 12, HD, NECK, 1.0)
        iris.ellipsoid((ex, ey, ez + 0.008), 0.0075, 0.0075, 0.0045, 6, 9, HD, NECK, 1.0)
        pupil.ellipsoid((ex, ey, ez + 0.011), 0.0032, 0.0032, 0.0022, 5, 7, HD, NECK, 1.0)
        catch.beam_rect((ex - 0.0025, ey + 0.004, ez + 0.014), (ex + 0.0025, ey + 0.004, ez + 0.014), 0.003, 0.002, HD, NECK, 1.0)
        lids.beam_rect((ex - 0.016, ey + 0.009, ez + 0.003), (ex + 0.016, ey + 0.010, ez + 0.005), 0.0055, 0.0035, HD, NECK, 1.0)
        lids.beam_rect((ex - 0.015, ey - 0.008, ez + 0.002), (ex + 0.015, ey - 0.007, ez + 0.004), 0.0045, 0.003, HD, NECK, 1.0)
        inner = (cx + side * rx * 0.16, cy + ry * 0.38, cz + rz * 0.98)
        outer = (cx + side * rx * 0.64, cy + ry * 0.42, cz + rz * 0.58)
        brow.beam_rect(inner, outer, 0.009, 0.006, HD, NECK, 1.0)
    # Curved upper/lower eyelid rims and a restrained lower orbital crease.
    for side in (-1, 1):
        ex, ey, ez = cx + side * rx * 0.40, cy + ry * 0.20, cz + rz * 0.74
        lids.tube_points(
            [(ex - 0.015, ey + 0.003, ez + 0.003), (ex - 0.008, ey + 0.010, ez + 0.005),
             (ex, ey + 0.012, ez + 0.0055), (ex + 0.008, ey + 0.010, ez + 0.005),
             (ex + 0.015, ey + 0.003, ez + 0.003)],
            [0.0025, 0.003, 0.003, 0.003, 0.0025], 7, HD, NECK, 1.0, 1.0)
        lids.tube_points(
            [(ex - 0.014, ey - 0.006, ez + 0.003), (ex, ey - 0.010, ez + 0.004),
             (ex + 0.014, ey - 0.006, ez + 0.003)],
            [0.002, 0.0025, 0.002], 7, HD, NECK, 1.0, 1.0)
        brow.tube_points(
            [(ex - 0.030, ey + 0.037, ez - 0.004), (ex - 0.014, ey + 0.047, ez + 0.001),
             (ex + 0.008, ey + 0.048, ez + 0.001), (ex + 0.030, ey + 0.035, ez - 0.004)],
            [0.006, 0.008, 0.008, 0.005], 7, HD, NECK, 1.0, 1.0)
    extra = [eye, iris, pupil, lids, catch, brow, nostrils]
    if kit.get("beard"):
        beard = Mesh("beard", brow_c, 0.0, 0.85, "fur")
        beard.loft_rings(
            [
                (cx, cy - ry * 0.38, cz + 0.055, rx * 0.72, rz * 0.52, 1, 0.15),
                (cx, cy - ry * 0.70, cz + 0.070, rx * 0.52, rz * 0.38, 1, 0.55),
                (cx, cy - ry * 1.02, cz + 0.035, rx * 0.20, rz * 0.16, 1, 1.0),
            ],
            12,
            HD,
            NECK,
            True,
            True,
        )
        beard.capsule((cx - 0.022, cy - ry * 0.22, cz + rz * 0.88), (cx + 0.022, cy - ry * 0.22, cz + rz * 0.52), 0.008, 0.008, 6, 3, HD, NECK, 1, 1)
        # Split moustache wings frame the mouth instead of hiding the lips.
        for side in (-1, 1):
            beard.capsule((cx + side * 0.004, cy - ry * 0.27, cz + rz * 0.92),
                          (cx + side * 0.030, cy - ry * 0.23, cz + rz * 0.90),
                          0.009, 0.005, 7, 3, HD, NECK, 1.0, 1.0)
        extra.append(beard)
    return extra


def add_hair(hdx, hdy, hdz, kit):
    meshes = []
    style = kit.get("hair", "short")
    col = kit.get("hair_c", (0.12, 0.09, 0.07))
    hair = Mesh("hair", col, 0.0, 0.78, "fur")
    cx, cy, cz = hdx, hdy + 0.12, hdz
    if style == "none":
        return meshes
    if style == "short":
        hair.ellipsoid((cx, cy + 0.04, cz - 0.01), 0.11, 0.08, 0.11, 8, 12, HD, NECK, 1.0)
    elif style == "sides":
        hair.ellipsoid((cx, cy + 0.06, cz - 0.04), 0.11, 0.06, 0.10, 8, 12, HD, NECK, 1.0)
        hair.capsule((cx - 0.10, cy + 0.02, cz), (cx - 0.10, cy - 0.08, cz - 0.02), 0.03, 0.02, 8, 4, HD, NECK, 1, 1)
        hair.capsule((cx + 0.10, cy + 0.02, cz), (cx + 0.10, cy - 0.08, cz - 0.02), 0.03, 0.02, 8, 4, HD, NECK, 1, 1)
    elif style == "ponytail":
        hair.ellipsoid((cx, cy + 0.05, cz - 0.01), 0.11, 0.07, 0.11, 8, 12, HD, NECK, 1.0)
        hair.capsule((cx, cy + 0.02, cz - 0.10), (cx, cy - 0.18, cz - 0.22), 0.035, 0.02, 8, 6, HD, NECK, 1, 1)
    elif style == "long":
        hair.loft_rings(
            [
                (cx, cy + 0.08, cz - 0.02, 0.11, 0.11, 1, 0.1),
                (cx, cy - 0.02, cz - 0.08, 0.10, 0.12, 1, 0.5),
                (cx, cy - 0.22, cz - 0.10, 0.08, 0.09, 1, 1.0),
            ],
            12,
            HD,
            NECK,
            True,
            True,
        )
    elif style == "veil":
        hair.loft_rings(
            [
                (cx, cy + 0.10, cz, 0.12, 0.12, 1, 0.0),
                (cx, cy + 0.02, cz - 0.02, 0.13, 0.13, 1, 0.4),
                (cx, cy - 0.16, cz - 0.08, 0.11, 0.10, 1, 1.0),
            ],
            14,
            HD,
            NECK,
            False,
            True,
        )
    meshes.append(hair)
    return meshes


def add_helm(hdx, hdy, hdz, kit, metal_c, cloth_c):
    helm = kit.get("helm", "nasal")
    out = []
    cx, cy, cz = hdx, hdy + 0.10, hdz
    if helm in ("none",):
        return out
    if helm == "hood":
        m = Mesh("hood", cloth_c, 0.0, 0.82, kit.get("cloth_tile", "cloth"))
        m.ellipsoid((cx, cy + 0.12, cz - 0.03), 0.12, 0.07, 0.12, 8, 12, HD, NECK, 0.95)
        m.tube_points(
            [
                (cx, cy + 0.10, cz - 0.08),
                (cx, cy - 0.02, cz - 0.14),
                (cx, cy - 0.18, cz - 0.16),
                (cx, cy - 0.32, cz - 0.12),
            ],
            [0.11, 0.12, 0.10, 0.08],
            12,
            HD,
            NECK,
            0.95,
            0.85,
        )
        out.append(m)
        return out
    if helm == "scarf":
        m = Mesh("hood", cloth_c, 0.0, 0.8, "cloth")
        m.torus((cx, cy + 0.02, cz + 0.02), (1, 0, 0), 0.08, 0.028, 12, 8, HD, NECK, 1)
        m.tube_points(
            [
                (cx, cy + 0.04, cz - 0.08),
                (cx, cy - 0.10, cz - 0.10),
                (cx, cy - 0.20, cz - 0.06),
            ],
            [0.09, 0.08, 0.06],
            10,
            HD,
            NECK,
            1,
            1,
        )
        out.append(m)
        return out
    if helm == "work_cap":
        cap = Mesh("worker_work_cap", cloth_c, 0.0, 0.92, kit.get("cloth_tile", "cloth2"))
        cap.ellipsoid((cx, cy + 0.095, cz - 0.015), 0.125, 0.072, 0.125, 10, 14, HD, NECK, 0.98)
        cap.capsule((cx - 0.135, cy + 0.045, cz + 0.018),
                    (cx + 0.135, cy + 0.045, cz + 0.018), 0.018, 0.018, 10, 4, HD, NECK, 0.98, 1.0)
        return [cap]
    metal = Mesh("helm", metal_c, 0.72, 0.28, "steel" if helm != "crown" else "gold")
    if helm == "veil":
        m = Mesh("hood", cloth_c, 0.0, 0.82, kit.get("cloth_tile", "white"))
        m.loft_rings(
            [
                (cx, cy + 0.08, cz + 0.02, 0.11, 0.10, 1, 0.0),
                (cx, cy - 0.02, cz + 0.06, 0.12, 0.11, 1, 0.45),
                (cx, cy - 0.16, cz + 0.04, 0.10, 0.09, 1, 0.8),
                (cx, cy - 0.28, cz - 0.02, 0.08, 0.07, 1, 1.0),
            ],
            12,
            HD,
            NECK,
            False,
            True,
        )
        out.append(m)
        return out
    if helm == "nasal":
        metal.loft_rings(
            [
                (cx, cy + 0.06, cz - 0.01, 0.122, 0.122, 1, 0.15),
                (cx, cy + 0.13, cz - 0.01, 0.128, 0.126, 1, 0.45),
                (cx, cy + 0.20, cz - 0.02, 0.10, 0.10, 1, 0.8),
                (cx, cy + 0.24, cz - 0.02, 0.035, 0.035, 1, 1.0),
            ],
            16,
            HD,
            NECK,
            False,
            True,
        )
        metal.capsule((cx, cy + 0.07, cz + 0.10), (cx, cy - 0.02, cz + 0.125), 0.01, 0.008, 8, 4, HD, NECK, 1, 1)
        for side in (-1, 1):
            metal.beam_rect((cx + side * 0.09, cy + 0.04, cz + 0.08), (cx + side * 0.10, cy - 0.08, cz + 0.04), 0.036, 0.016, HD, NECK, 1)
    elif helm == "kettle":
        metal.loft_rings(
            [
                (cx, cy + 0.00, cz, 0.20, 0.20, 1, 0.15),
                (cx, cy + 0.03, cz, 0.13, 0.13, 1, 0.4),
                (cx, cy + 0.12, cz, 0.12, 0.12, 1, 0.75),
                (cx, cy + 0.18, cz, 0.06, 0.06, 1, 1.0),
            ],
            16,
            HD,
            NECK,
            False,
            True,
        )
    elif helm == "spangen":
        metal.loft_rings(
            [
                (cx, cy + 0.00, cz, 0.12, 0.12, 1, 0.1),
                (cx, cy + 0.10, cz, 0.11, 0.11, 1, 0.5),
                (cx, cy + 0.22, cz, 0.05, 0.05, 1, 0.85),
                (cx, cy + 0.32, cz, 0.012, 0.012, 1, 1.0),
            ],
            14,
            HD,
            NECK,
            False,
            True,
        )
        metal.capsule((cx, cy + 0.02, cz + 0.11), (cx, cy - 0.05, cz + 0.12), 0.012, 0.01, 8, 4, HD, NECK, 1, 1)
    elif helm == "great":
        # Heaume: wide cylinder, flattened front, nearly-flat crown — not a bucket sphere.
        metal.loft_rings(
            [
                (cx, cy - 0.16, cz + 0.02, 0.138, 0.118, 1, 0.04),
                (cx, cy - 0.06, cz + 0.04, 0.128, 0.112, 1, 0.22),
                (cx, cy + 0.06, cz + 0.05, 0.130, 0.114, 1, 0.48),
                (cx, cy + 0.16, cz + 0.03, 0.124, 0.108, 1, 0.72),
                (cx, cy + 0.24, cz + 0.00, 0.108, 0.092, 1, 0.90),
                (cx, cy + 0.27, cz + 0.00, 0.042, 0.038, 1, 1.00),
            ],
            18,
            HD,
            NECK,
            True,
            True,
        )
        visor = Mesh("visor", metal_c, 0.76, 0.24, "steel")
        visor.loft_rings(
            [
                (cx, cy - 0.04, cz + 0.145, 0.112, 0.018, 1, 0.12),
                (cx, cy + 0.07, cz + 0.168, 0.116, 0.022, 1, 0.50),
                (cx, cy + 0.15, cz + 0.150, 0.100, 0.016, 1, 0.88),
            ],
            14,
            HD,
            NECK,
            True,
            True,
        )
        out.append(visor)
        slit = Mesh("visor", (0.04, 0.04, 0.05), 0.18, 0.42, "iron")
        slit.beam_rect((cx - 0.072, cy + 0.095, cz + 0.182), (cx + 0.072, cy + 0.095, cz + 0.182), 0.012, 0.016, HD, NECK, 1)
        slit.beam_rect((cx - 0.052, cy + 0.028, cz + 0.180), (cx + 0.052, cy + 0.028, cz + 0.180), 0.010, 0.012, HD, NECK, 1)
        out.append(slit)
        metal.beam_rect((cx, cy - 0.04, cz + 0.162), (cx, cy + 0.15, cz + 0.172), 0.016, 0.018, HD, NECK, 1)
    elif helm == "crown":
        metal.tile = "gold"
        metal.metal = 0.86
        metal.rough = 0.22
        # Inner cap + outer circlet so the crown reads as a real diadem, not six pins.
        metal.loft_rings(
            [
                (cx, cy + 0.10, cz, 0.118, 0.118, 1, 0.05),
                (cx, cy + 0.15, cz, 0.128, 0.128, 1, 0.35),
                (cx, cy + 0.19, cz, 0.122, 0.122, 1, 0.70),
                (cx, cy + 0.21, cz, 0.108, 0.108, 1, 1.00),
            ],
            18,
            HD,
            NECK,
            False,
            True,
        )
        metal.torus((cx, cy + 0.155, cz), (0, 1, 0), 0.138, 0.022, 18, 8, HD, NECK, 1)
        metal.torus((cx, cy + 0.195, cz), (0, 1, 0), 0.122, 0.010, 16, 6, HD, NECK, 1)
        for i in range(8):
            a = i / 8 * math.tau
            px, pz = cx + 0.134 * math.cos(a), cz + 0.134 * math.sin(a)
            tall = 0.34 if i % 2 == 0 else 0.27
            metal.capsule((px, cy + 0.18, pz), (px, cy + tall, pz), 0.022, 0.010, 8, 4, HD, NECK, 1, 1)
            metal.ellipsoid((px, cy + tall + 0.012, pz), 0.014, 0.016, 0.014, 6, 8, HD, NECK, 1)
        gem = Mesh("gem", (0.18, 0.42, 0.88), 0.18, 0.16, "gem")
        gem.ellipsoid((cx, cy + 0.22, cz + 0.13), 0.022, 0.026, 0.016, 6, 8, HD, NECK, 1)
        out.append(gem)
        side_gems = Mesh("gem", (0.18, 0.42, 0.78), 0.16, 0.18, "gem")
        for i in (2, 6):
            a = i / 8 * math.tau
            side_gems.ellipsoid((cx + 0.128 * math.cos(a), cy + 0.20, cz + 0.128 * math.sin(a)), 0.012, 0.014, 0.010, 5, 7, HD, NECK, 1)
        out.append(side_gems)
    elif helm == "turban":
        cloth = Mesh("hood", cloth_c, 0.0, 0.8, "white")
        cloth.torus((cx, cy + 0.10, cz), (0, 1, 0), 0.11, 0.04, 14, 8, HD, NECK, 1)
        cloth.ellipsoid((cx, cy + 0.16, cz), 0.10, 0.06, 0.10, 8, 12, HD, NECK, 1)
        out.append(cloth)
        return out
    crest = str(kit.get("crest", ""))
    if crest:
        out.extend(add_helm_crest(cx, cy, cz, kit, crest, cloth_c))
    if metal.idx:
        out.append(metal)
    return out


def add_helm_crest(cx, cy, cz, kit, kind, cloth_c):
    """Class silhouette above the shoulders: readable at battle distance."""
    crest_c = kit.get("crest_c", cloth_c)
    out = []
    if kind == "ridge":
        # Brass comb running front-to-back over the skull: a knightly profile
        # that separates swordsmen from the un-crested rabble in a melee blob.
        m = Mesh("helm_crest", crest_c, 0.7, 0.3, "gold")
        m.beam_rect((cx, cy + 0.16, cz + 0.12), (cx, cy + 0.30, cz + 0.00), 0.018, 0.048, HD, NECK, 1)
        m.beam_rect((cx, cy + 0.30, cz + 0.00), (cx, cy + 0.20, cz - 0.13), 0.018, 0.042, HD, NECK, 1)
        out.append(m)
    elif kind == "plume":
        # Horsehair plume that arcs up off the crown and falls down the back.
        m = Mesh("helm_crest", crest_c, 0.0, 0.84, "cloth")
        m.loft_rings(
            [
                (cx, cy + 0.20, cz - 0.01, 0.028, 0.028, 1, 0.00),
                (cx, cy + 0.30, cz - 0.07, 0.042, 0.038, 1, 0.28),
                (cx, cy + 0.27, cz - 0.16, 0.038, 0.034, 1, 0.56),
                (cx, cy + 0.15, cz - 0.21, 0.026, 0.024, 1, 0.82),
                (cx, cy + 0.03, cz - 0.22, 0.014, 0.014, 1, 1.00),
            ],
            8, HD, NECK, True, True,
        )
        out.append(m)
    elif kind == "spike":
        # Spearman's tall narrow spike: the leanest silhouette in the army.
        m = Mesh("helm_crest", crest_c, 0.65, 0.32, "gold")
        m.ellipsoid((cx, cy + 0.17, cz), 0.030, 0.020, 0.030, 6, 8, HD, NECK, 1)
        m.capsule((cx, cy + 0.18, cz), (cx, cy + 0.35, cz - 0.02), 0.020, 0.005, 8, 4, HD, NECK, 1, 1)
        out.append(m)
    return out


def add_hero_banner(sx, sy, sz, kit, cloth_c):
    """Hero/prestige back banner: a pole on the spine and a clamp swinging off it."""
    out = []
    pole = Mesh("banner_pole", (0.34, 0.26, 0.16), 0.55, 0.36, "wood")
    pole.capsule((sx + 0.02, sy + 0.06, sz - 0.24), (sx + 0.02, sy + 0.74, sz - 0.30), 0.012, 0.010, 6, 3, S, H, 0.85, 1.0)
    out.append(pole)
    finial = Mesh("banner_finial", (0.94, 0.78, 0.30), 0.8, 0.26, "gold")
    finial.ellipsoid((sx + 0.02, sy + 0.76, sz - 0.305), 0.022, 0.028, 0.022, 6, 8, S, H, 0.9)
    out.append(finial)
    flag = Mesh("banner", kit.get("banner_c", cloth_c), 0.0, 0.86, "cloth")
    rings = [
        (sx + 0.10, sy + 0.70, sz - 0.30, 0.085, 0.010, 0.92, 0.00),
        (sx + 0.10, sy + 0.54, sz - 0.30, 0.098, 0.012, 0.92, 0.24),
        (sx + 0.10, sy + 0.36, sz - 0.30, 0.094, 0.012, 0.80, 0.52),
        (sx + 0.10, sy + 0.19, sz - 0.29, 0.078, 0.010, 0.62, 0.78),
        (sx + 0.10, sy + 0.08, sz - 0.28, 0.060, 0.008, 0.50, 1.00),
    ]
    ring_bones = [
        (CAPE1, S), (CAPE1, S), (CAPE2, CAPE1), (CAPE2, CAPE1), (CAPE3, CAPE2),
    ]
    flag.loft_rings(rings, 10, CAPE1, S, True, True, ring_bones)
    out.append(flag)
    return out


def add_arms(armor: Mesh, al, ar, kit, bone_l=AL, bone_r=AR, parent=S,
             forearm_l=FL, forearm_r=FR, hand_l=HL, hand_r=HR, hand_mesh=None):
    slim = kit.get("slim", False)
    r = 0.048 if slim else 0.058
    for (ax, ay, az), bone, forearm_bone, hand_bone in (
        (al, bone_l, forearm_l, hand_l), (ar, bone_r, forearm_r, hand_r)
    ):
        shoulder = (ax, ay + 0.02, az)
        elbow = (ax, ay - 0.16, az + 0.02)
        wrist = (ax, ay - 0.34, az + 0.04)
        extra = ((H, 0.12),)
        armor.ellipsoid(shoulder, r * 1.38, r * 1.12, r * 1.28, 8, 12, bone, parent, 0.58, extra=extra)
        armor.capsule(shoulder, elbow, r * 1.16, r * 0.92, 12, 7, bone, parent, 0.58, 0.92, 0.62, extra=extra)
        armor.capsule(elbow, wrist, r * 0.92, r * 0.68, 12, 7, forearm_bone, bone, 0.28, 0.96, 0.58, extra=((H, 0.04),))
        hand = hand_mesh if hand_mesh is not None else armor
        # Separate hand bone improves gripping and weapon-follow-through.
        hand.ellipsoid(wrist, r * 0.82, r * 0.54, r * 1.04, 7, 9, hand_bone, forearm_bone, 0.88)
        side = -1 if bone == bone_l else 1
        palm = (wrist[0], wrist[1] - 0.02, wrist[2] + 0.03)
        hand.capsule(palm, (palm[0] + side * 0.03, palm[1] - 0.01, palm[2] + 0.04), 0.011, 0.009, 7, 3, hand_bone, forearm_bone, 0.9, 1.0)
        # Separate tapered phalanges and knuckles replace the old single-line fingers.
        for k in range(4):
            spread = (k - 1.5) * 0.016
            fx = palm[0] + spread
            length = (0.050, 0.058, 0.056, 0.046)[k]
            bend = (0.006, 0.002, -0.002, -0.006)[k]
            base = (fx, palm[1] - 0.002, palm[2] + 0.022)
            middle = (fx + bend, palm[1] - length * 0.52, palm[2] + 0.040)
            tip = (fx + bend * 1.4, palm[1] - length, palm[2] + 0.052)
            hand.capsule(base, middle, 0.0072, 0.0062, 9, 5, hand_bone, forearm_bone, 0.90, 1.0)
            hand.ellipsoid(middle, 0.0068, 0.0070, 0.0065, 7, 9, hand_bone, forearm_bone, 0.92)
            hand.capsule(middle, tip, 0.0060, 0.0042, 9, 5, hand_bone, forearm_bone, 0.90, 1.0)
        # Opposing thumb with two visible phalanges.
        thumb_root = (palm[0] + side * 0.030, palm[1] - 0.006, palm[2] + 0.020)
        thumb_joint = (palm[0] + side * 0.052, palm[1] - 0.026, palm[2] + 0.040)
        thumb_tip = (palm[0] + side * 0.050, palm[1] - 0.048, palm[2] + 0.055)
        hand.capsule(thumb_root, thumb_joint, 0.009, 0.007, 9, 5, hand_bone, forearm_bone, 0.9, 1.0)
        hand.ellipsoid(thumb_joint, 0.008, 0.008, 0.007, 7, 9, hand_bone, forearm_bone, 0.92)
        hand.capsule(thumb_joint, thumb_tip, 0.007, 0.0045, 9, 5, hand_bone, forearm_bone, 0.9, 1.0)
        if kit.get("pauldrons"):
            armor.hemisphere((ax, ay + 0.04, az), r * 1.55, (0, 1, 0), 7, 12, bone, parent, 0.62)
            armor.hemisphere((ax, ay + 0.07, az + 0.02), r * 1.25, (0.15, 1, 0.25), 6, 9, bone, parent, 0.64)
        if kit.get("plate"):
            armor.ellipsoid(elbow, r * 0.98, r * 0.76, r * 0.92, 6, 9, forearm_bone, bone, 0.82)


def add_legs(pants: Mesh, metal: Mesh | None, ll, lr, kit):
    slim = kit.get("slim", False)
    r = 0.055 if slim else 0.07
    for (x, y, z), upper_bone, knee_bone, foot_bone in (
        (ll, LL, KL, FTL), (lr, LR, KR, FTR)
    ):
        hip = (x, y + 0.02, z)
        knee = (x, y - 0.24, z + 0.02)
        ankle = (x, y - 0.46, z)
        extra = ((S, 0.10),)
        pants.capsule(hip, knee, r * 1.24, r * 0.94, 12, 7, upper_bone, H, 0.42, 0.90, 0.72, extra=extra)
        pants.capsule(knee, ankle, r * 0.92, r * 0.68, 12, 7, knee_bone, upper_bone, 0.28, 0.98, 0.70, extra=((S, 0.04),))
        boot_m = metal if kit.get("greaves") and metal is not None else pants
        # Sculpt the existing boot vertices into a flatter sole and lower toe.
        # Preserve topology, UVs and every skin influence; normals are rebuilt
        # by write_skinned_glb after the deformation. The offsets follow the
        # lengthened leg chain, so the sole still lands exactly on y = -0.018
        # (0.50 hips - 0.518) and the boots never float or sink.
        boot_start = len(boot_m.pos)
        boot_m.ellipsoid((x, y - 0.50, z + 0.05), 0.052, 0.038, 0.11, 7, 10, foot_bone, knee_bone, 0.88)
        sole_y = y - 0.518
        for i in range(boot_start, len(boot_m.pos), 3):
            toe = max(0.0, min(1.0, (boot_m.pos[i + 2] - (z + 0.05)) / 0.11))
            boot_m.pos[i] = x + (boot_m.pos[i] - x) * (1.0 + 0.20 * toe)
            boot_m.pos[i + 1] = max(sole_y, boot_m.pos[i + 1] - 0.009 * toe)
        if kit.get("greaves") and metal is not None:
            metal.capsule((x, y - 0.24, z), (x, y - 0.44, z), r * 1.04, r * 0.80, 12, 5, knee_bone, upper_bone, 0.32, 0.96, 0.75)
            metal.ellipsoid(knee, r * 0.96, r * 0.78, r * 0.92, 6, 9, knee_bone, upper_bone, 0.88)


def add_cape(sx, sy, sz, kit, cloth_c):
    cape = Mesh("cape", kit.get("cape_c", cloth_c), 0.0, 0.86, kit.get("cape_tile", "cloth"))
    royal = bool(kit.get("royal"))
    rings = []
    ring_bones = []
    n = 10 if royal else 8
    # Each vertical band follows the nearest secondary bone and blends into its
    # neighbour, so the hem lags behind the shoulders instead of swinging as a
    # single rigid plate.
    bands = ((CAPE1, S), (CAPE2, CAPE1), (CAPE3, CAPE2))
    for i in range(n):
        t = i / (n - 1)
        y = sy + 0.32 - t * (1.05 if royal else 0.92)
        z = sz - 0.16 - t * (0.22 if royal else 0.18)
        rx = (0.21 if royal else 0.16) + t * (0.17 if royal else 0.10)
        rz = 0.014 + t * 0.022
        if t < 0.20:
            band, local = 0, t / 0.20
        elif t < 0.55:
            band, local = 1, (t - 0.20) / 0.35
        else:
            band, local = 2, (t - 0.55) / 0.45
        blend = 0.70 + 0.28 * local
        rings.append((sx, y, z, rx, rz, blend, t))
        ring_bones.append(bands[band])
    cape.loft_rings(rings, 12 if royal else 10, CAPE1, S, True, True, ring_bones)
    if royal:
        clasp = Mesh("buckle", kit.get("metal", (0.92, 0.78, 0.28)), 0.82, 0.24, "gold")
        clasp.ellipsoid((sx, sy + 0.34, sz - 0.10), 0.04, 0.03, 0.02, 6, 8, S, H, 0.95)
        # Prestige trim ring: its UVs sit inside the woven hero band of the
        # gold tile (v 0.58..0.84), so the cape cord reads as heraldic braid
        # instead of a flat yellow tube.
        trim = Mesh("armor_filigree", (0.94, 0.76, 0.28), 0.8, 0.26, "gold")
        trim.loft_rings(
            [
                (sx, sy + 0.335, sz - 0.10, 0.128, 0.020, 1.0, 0.60),
                (sx, sy + 0.305, sz - 0.12, 0.138, 0.021, 1.0, 0.71),
                (sx, sy + 0.275, sz - 0.14, 0.126, 0.019, 1.0, 0.82),
            ],
            14, S, H, False, True,
        )
        ermine = Mesh("ermine", (0.90, 0.88, 0.82), 0.0, 0.84, "white")
        ermine.loft_rings(
            [
                (sx, sy + 0.30, sz - 0.12, 0.16, 0.03, 1.0, 0.0),
                (sx, sy + 0.18, sz - 0.18, 0.20, 0.04, 1.0, 0.55),
                (sx, sy + 0.04, sz - 0.22, 0.18, 0.03, 1.0, 1.0),
            ],
            12, S, H, False, True,
        )
        spots = Mesh("ermine_spots", (0.10, 0.08, 0.07), 0.0, 0.88, "fur")
        for i in range(5):
            spots.ellipsoid((sx + (i - 2) * 0.05, sy + 0.22 - (i % 2) * 0.06, sz - 0.16), 0.012, 0.010, 0.008, 5, 6, S, H, 0.95)
        cape = [cape, clasp, trim, ermine, spots]
        return cape
    return cape


def add_shield(al, kit, metal_c, cloth_c):
    st = kit.get("shield")
    if not st:
        return None
    ax, ay, az = al
    c = (ax - 0.02, ay - 0.10, az + 0.12)
    if st == "round":
        sh = Mesh("shield", cloth_c, 0.15, 0.5, "cloth")
        sh.ellipsoid(c, 0.22, 0.22, 0.04, 10, 14, AL, S, 1.0)
        rim = Mesh("rim", metal_c, 0.7, 0.3, "steel")
        rim.torus(c, (0, 0, 1), 0.21, 0.018, 16, 6, AL, S, 1)
        boss = Mesh("boss", metal_c, 0.75, 0.28, "steel")
        boss.ellipsoid((c[0], c[1], c[2] + 0.04), 0.05, 0.05, 0.03, 6, 8, AL, S, 1)
        sh.idx and None
        return [sh, rim, boss]
    if st == "heater":
        sh = Mesh("shield", cloth_c, 0.12, 0.48, "cloth")
        rings = []
        for i, (yoff, rx) in enumerate([(-0.28, 0.04), (-0.18, 0.14), (-0.02, 0.18), (0.14, 0.17), (0.22, 0.10)]):
            rings.append((c[0], c[1] + yoff, c[2], rx, 0.035, 1.0, i / 4))
        sh.loft_rings(rings, 12, AL, S, True, True)
        rim = Mesh("rim", metal_c, 0.7, 0.3, "steel")
        rim.loft_rings([(r[0], r[1], r[2] + 0.01, r[3] + 0.012, r[4] + 0.01, 1, r[6]) for r in rings], 12, AL, S, False, False)
        return [sh, rim]
    # tower
    sh = Mesh("shield", cloth_c, 0.1, 0.5, "cloth")
    rings = []
    for i in range(6):
        t = i / 5
        yoff = -0.38 + t * 0.76
        rx = 0.16 + 0.02 * math.sin(t * math.pi)
        rings.append((c[0], c[1] + yoff, c[2], rx, 0.04, 1.0, t))
    sh.loft_rings(rings, 12, AL, S, True, True)
    rim = Mesh("rim", metal_c, 0.65, 0.32, "steel")
    rim.loft_rings([(r[0], r[1], r[2] + 0.012, r[3] + 0.01, 0.05, 1, r[6]) for r in rings], 12, AL, S, False, False)
    return [sh, rim]


def add_weapon(wp, kit, metal_c):
    wx, wy, wz = wp
    wk = kit.get("weapon", "sword")
    metal = Mesh("weapon", metal_c, 0.82, 0.26, "steel")
    wood = Mesh("haft", (0.45, 0.28, 0.14), 0.02, 0.78, "wood")
    leather = Mesh("grip", (0.35, 0.22, 0.12), 0.05, 0.7, "leather")
    extra = []
    if wk in ("sword", "scimitar"):
        royal = bool(kit.get("royal"))
        leather.capsule((wx, wy, wz), (wx, wy, wz + 0.12), 0.022, 0.018, 8, 4, WP, AR, 1, 1)
        guard_w = 0.12 if royal else 0.09
        metal.capsule((wx - guard_w, wy, wz + 0.12), (wx + guard_w, wy, wz + 0.12), 0.018, 0.016, 8, 3, WP, AR, 1, 1)
        if royal:
            metal.tile = "gold"
            metal.capsule((wx - 0.04, wy + 0.03, wz + 0.12), (wx + 0.04, wy - 0.03, wz + 0.12), 0.012, 0.012, 6, 3, WP, AR, 1, 1)
            metal.ellipsoid((wx, wy, wz + 0.12), 0.022, 0.018, 0.018, 6, 8, WP, AR, 1)
            pommel = Mesh("gem", (0.18, 0.42, 0.88), 0.18, 0.16, "gem")
            pommel.ellipsoid((wx, wy, wz - 0.04), 0.032, 0.032, 0.032, 6, 8, WP, AR, 1)
            fuller = Mesh("weapon", (0.94, 0.82, 0.32), 0.78, 0.22, "gold")
            fuller.capsule((wx, wy, wz + 0.18), (wx, wy, wz + 0.72), 0.008, 0.006, 6, 3, WP, AR, 1, 1)
            extra = [metal, leather, pommel, fuller]
        else:
            metal.ellipsoid((wx, wy, wz - 0.03), 0.024, 0.024, 0.024, 6, 8, WP, AR, 1)
            extra = [metal, leather]
        if wk == "scimitar":
            metal.blade((wx, wy, wz + 0.13), (0.16, 0.0, 0.70), 0.76, 0.055, 0.012, WP, AR, curve=0.14)
        else:
            metal.blade((wx, wy, wz + 0.13), (0.0, 0.0, 1.0), 0.78 if royal else 0.70, 0.052 if royal else 0.048, 0.012, WP, AR)
    elif wk == "spear":
        wood.capsule((wx, wy, wz - 0.15), (wx, wy, wz + 0.95), 0.016, 0.014, 8, 8, WP, AR, 1, 1)
        metal.loft_rings(
            [
                (wx, wy, wz + 0.95, 0.012, 0.012, 1, 0.2),
                (wx, wy, wz + 1.05, 0.028, 0.018, 1, 0.5),
                (wx, wy, wz + 1.18, 0.006, 0.006, 1, 1.0),
            ],
            8,
            WP,
            AR,
            True,
            True,
        )
        extra = [wood, metal]
    elif wk == "lance":
        wood.capsule((wx, wy, wz - 0.2), (wx, wy, wz + 1.15), 0.02, 0.012, 8, 8, WP, AR, 1, 1)
        metal.capsule((wx, wy, wz + 1.15), (wx, wy, wz + 1.35), 0.018, 0.006, 8, 4, WP, AR, 1, 1)
        extra = [wood, metal]
    elif wk == "bow":
        pts = []
        rads = []
        for i in range(12):
            t = i / 11
            y = wy + (t - 0.5) * 0.95
            z = wz + 0.12 + 0.16 * (1 - (2 * t - 1) ** 2)
            pts.append((wx, y, z))
            rads.append(0.014)
        wood.tube_points(pts, rads, 8, WP, AR, 1, 1)
        extra = [wood]
    elif wk == "crossbow":
        wood.capsule((wx, wy, wz), (wx, wy, wz + 0.55), 0.028, 0.022, 8, 6, WP, AR, 1, 1)
        wood.capsule((wx - 0.22, wy, wz + 0.22), (wx + 0.22, wy, wz + 0.22), 0.016, 0.016, 8, 4, WP, AR, 1, 1)
        metal.capsule((wx, wy, wz + 0.50), (wx, wy, wz + 0.62), 0.02, 0.01, 6, 3, WP, AR, 1, 1)
        extra = [wood, metal]
    elif wk == "staff":
        wood.capsule((wx, wy, wz - 0.25), (wx, wy, wz + 0.85), 0.018, 0.016, 8, 8, WP, AR, 1, 1)
        gem = Mesh("gem", kit.get("gem_c", (0.3, 0.7, 0.9)), 0.2, 0.22, "gem")
        gem.ellipsoid((wx, wy, wz + 0.92), 0.055, 0.055, 0.055, 8, 10, WP, AR, 1)
        extra = [wood, gem]
    elif wk == "mattock":
        wood.capsule((wx, wy - 0.12, wz - 0.08), (wx, wy + 0.70, wz + 0.06), 0.024, 0.020, 9, 7, WP, AR, 0.88, 1.0)
        metal.capsule((wx - 0.15, wy + 0.70, wz + 0.06), (wx + 0.15, wy + 0.70, wz + 0.06), 0.046, 0.036, 9, 6, WP, AR, 1.0, 1.0)
        metal.loft_rings(
            [
                (wx - 0.19, wy + 0.70, wz + 0.06, 0.018, 0.028, 0.9, 0.0),
                (wx - 0.13, wy + 0.70, wz + 0.06, 0.050, 0.040, 1.0, 0.4),
                (wx + 0.13, wy + 0.70, wz + 0.06, 0.050, 0.040, 1.0, 0.6),
                (wx + 0.19, wy + 0.70, wz + 0.06, 0.018, 0.028, 0.9, 1.0),
            ],
            10, WP, AR, False, True,
        )
        extra = [wood, metal]
    elif wk == "dagger":
        leather.capsule((wx, wy, wz), (wx, wy, wz + 0.08), 0.014, 0.012, 8, 3, WP, AR, 1, 1)
        metal.blade((wx, wy, wz + 0.08), (0.0, 0.0, 1.0), 0.26, 0.032, 0.008, WP, AR)
        extra = [metal, leather]
    elif wk == "mace":
        wood.capsule((wx, wy, wz - 0.05), (wx, wy, wz + 0.42), 0.02, 0.018, 8, 6, WP, AR, 1, 1)
        metal.ellipsoid((wx, wy, wz + 0.52), 0.07, 0.07, 0.07, 8, 10, WP, AR, 1)
        extra = [wood, metal]
    else:
        extra = [metal]
    return extra


def add_quiver(sx, sy, sz, kit):
    q = Mesh("quiver", (0.35, 0.22, 0.12), 0.05, 0.7, "leather")
    q.capsule((sx + 0.16, sy - 0.02, sz - 0.08), (sx + 0.16, sy - 0.28, sz - 0.10), 0.045, 0.04, 10, 5, S, H, 0.9, 1)
    fletch = Mesh("fletch", kit.get("cloth", (0.2, 0.4, 0.3)), 0.0, 0.7, "cloth")
    for i in range(5):
        fletch.capsule(
            (sx + 0.14 + i * 0.01, sy + 0.02, sz - 0.08),
            (sx + 0.14 + i * 0.01, sy + 0.12, sz - 0.08),
            0.006,
            0.006,
            5,
            2,
            S,
            H,
            1,
            1,
        )
    return [q, fletch]


def add_armor_detail_meshes(sx, sy, sz, kit):
    """Readable gorget, faulds, straps and forged edging — not extra identical floors."""
    out = []
    kind = kit.get("armor_kind", "mail")
    metal_c = kit["metal"]
    royal = bool(kit.get("royal"))
    if kit.get("plate"):
        trim_color = kit.get("trim_c", (0.94, 0.76, 0.30) if royal else metal_c)
        tile = "gold" if royal else "steel"
        trim = Mesh("armor_filigree", trim_color, 0.82, 0.26, tile)
        trim.capsule((sx - 0.145, sy + 0.285, sz + 0.125), (sx + 0.145, sy + 0.285, sz + 0.125), 0.010, 0.010, 8, 3, S, H, 0.92, 1.0)
        trim.capsule((sx - 0.155, sy - 0.035, sz + 0.145), (sx + 0.155, sy - 0.035, sz + 0.145), 0.009, 0.009, 8, 3, S, H, 0.92, 1.0)
        for side in (-1, 1):
            for yoff in (0.08, 0.22):
                trim.ellipsoid((sx + side * 0.158, sy + yoff, sz + 0.145), 0.012, 0.012, 0.008, 5, 7, S, H, 0.95)
        out.append(trim)
        crest = Mesh("heraldic_crest", (0.96, 0.78, 0.30) if royal else trim_color, 0.78, 0.25, tile)
        crest.ellipsoid((sx, sy + 0.145, sz + 0.178), 0.045, 0.052, 0.014, 8, 10, S, H, 0.95)
        crest.torus((sx, sy + 0.145, sz + 0.190), (0, 0, 1), 0.038, 0.006, 12, 5, S, H, 0.95)
        crest.capsule((sx, sy - 0.005, sz + 0.164), (sx, sy + 0.075, sz + 0.174), 0.006, 0.006, 6, 3, S, H, 0.95, 1.0)
        out.append(crest)
        gorget = Mesh("gorget", metal_c, 0.76, 0.28, "gold" if royal else "steel")
        gorget.loft_rings(
            [
                (sx, sy + 0.34, sz + 0.02, 0.12, 0.10, 0.95, 0.1),
                (sx, sy + 0.40, sz + 0.03, 0.10, 0.09, 0.97, 0.55),
                (sx, sy + 0.46, sz + 0.02, 0.07, 0.06, 1.0, 1.0),
            ],
            12,
            S,
            H,
            False,
            True,
        )
        out.append(gorget)
        faulds = Mesh("faulds", metal_c, 0.72, 0.32, "steel")
        for xoff in (-0.09, 0.0, 0.09):
            faulds.beam_rect((sx + xoff, sy - 0.04, sz + 0.12), (sx + xoff, sy - 0.22, sz + 0.15), 0.07, 0.016, S, H, 0.82)
        out.append(faulds)
    if kind == "leather":
        straps = Mesh("straps", (0.30, 0.18, 0.10), 0.06, 0.72, "leather")
        straps.capsule((sx - 0.13, sy + 0.24, sz + 0.12), (sx + 0.13, sy - 0.04, sz + 0.14), 0.012, 0.011, 8, 3, S, H, 0.9, 1)
        straps.capsule((sx + 0.13, sy + 0.24, sz + 0.12), (sx - 0.13, sy - 0.04, sz + 0.14), 0.012, 0.011, 8, 3, S, H, 0.9, 1)
        straps.capsule((sx - 0.14, sy + 0.08, sz + 0.13), (sx + 0.14, sy + 0.08, sz + 0.13), 0.010, 0.010, 8, 3, S, H, 0.9, 1)
        out.append(straps)
    if kind == "mail":
        coif = Mesh("coif", kit["armor"], 0.32, 0.42, "mail")
        coif.torus((sx, sy + 0.38, sz + 0.01), (0, 1, 0), 0.10, 0.020, 12, 6, S, H, 0.95)
        coif.loft_rings(
            [
                (sx, sy + 0.18, sz + 0.08, 0.19, 0.14, 0.9, 0.2),
                (sx, sy + 0.28, sz + 0.06, 0.16, 0.12, 0.95, 0.7),
            ],
            12,
            S,
            H,
            False,
            False,
        )
        out.append(coif)
    if kind == "robe":
        collar = Mesh("collar", kit["cloth"], 0.02, 0.82, kit.get("cloth_tile", "cloth3"))
        collar.torus((sx, sy + 0.34, sz + 0.02), (0, 1, 0), 0.095, 0.022, 12, 6, S, H, 0.9)
        out.append(collar)
    return out

def add_armor_accents(sx, sy, sz, al, ar, ll, lr, kit):
    """Add small, readable articulated armor pieces without changing the rig."""
    if not kit.get("plate") and not kit.get("greaves"):
        return []
    metal_c = kit["metal"]
    tile = "gold" if kit.get("royal") else "steel"
    accents = Mesh("articulated_armor", metal_c, 0.78, 0.28, tile)
    leather = Mesh("armor_straps", (0.22, 0.14, 0.08), 0.04, 0.78, "leather")
    for arm, bone in ((al, AL), (ar, AR)):
        ax, ay, az = arm
        # Layered shoulder cops follow the same animated arm joint, with inset rivets.
        if kit.get("pauldrons") or kit.get("plate"):
            accents.ellipsoid((ax, ay + 0.015, az + 0.015), 0.092 if kit.get("heavy") else 0.078,
                              0.062, 0.086, 9, 12, bone, S, 0.90)
            accents.ellipsoid((ax, ay + 0.030, az + 0.025), 0.068, 0.042, 0.073, 8, 10, bone, S, 0.96)
            for side in (-1, 1):
                accents.ellipsoid((ax + side * 0.045, ay + 0.020, az + 0.080),
                                  0.008, 0.008, 0.006, 4, 6, bone, S, 0.96)
        # Elbow cops and forearm vambraces sit over the animated arm bones.
        accents.ellipsoid((ax, ay - 0.17, az + 0.035), 0.068, 0.052, 0.072, 8, 10, bone, S, 0.92)
        accents.capsule((ax, ay - 0.22, az + 0.045), (ax, ay - 0.34, az + 0.05), 0.052, 0.040, 9, 5, bone, S, 0.9, 1.0)
        accents.torus((ax, ay - 0.32, az + 0.05), (0, 1, 0), 0.052, 0.008, 10, 5, bone, S, 0.92)
        # Overlapping vambrace lames and a flared wrist cuff make the forearm
        # read as assembled plate rather than one smooth metallic tube.
        for band_y, band_r in ((-0.245, 0.048), (-0.285, 0.044), (-0.335, 0.039)):
            accents.torus((ax, ay + band_y, az + 0.05), (0, 1, 0),
                          band_r, 0.006, 10, 4, bone, S, 0.94)
        accents.ellipsoid((ax, ay - 0.365, az + 0.052),
                          0.044, 0.026, 0.047, 7, 9, bone, S, 0.96)
        for side in (-1, 1):
            accents.ellipsoid((ax + side * 0.034, ay - 0.275, az + 0.079),
                              0.007, 0.008, 0.006, 4, 6, bone, S, 0.96)
            accents.ellipsoid((ax + side * 0.030, ay - 0.335, az + 0.075),
                              0.006, 0.007, 0.005, 4, 6, bone, S, 0.96)
        leather.capsule((ax, ay - 0.25, az + 0.04), (ax, ay - 0.27, az + 0.04), 0.058, 0.052, 7, 4, bone, S, 0.55, 0.7)
    if kit.get("plate"):
        # A raised breastplate ridge and paired rivet rows add readable forged-metal
        # construction without adding bones or changing the animation rig.
        accents.capsule((sx - 0.115, sy + 0.23, sz + 0.155), (sx, sy + 0.08, sz + 0.185),
                        0.012, 0.010, 8, 4, S, H, 0.94, 1.0)
        accents.capsule((sx + 0.115, sy + 0.23, sz + 0.155), (sx, sy + 0.08, sz + 0.185),
                        0.012, 0.010, 8, 4, S, H, 0.94, 1.0)
        for row_y in (0.20, 0.02):
            for side in (-1, 1):
                accents.ellipsoid((sx + side * 0.145, sy + row_y, sz + 0.158),
                                  0.012, 0.012, 0.008, 5, 7, S, H, 0.96)
        if kit.get("royal"):
            # A small raised heraldic boss distinguishes the king's harness at game zoom.
            accents.ellipsoid((sx, sy + 0.16, sz + 0.195), 0.034, 0.042, 0.014, 7, 9, S, H, 0.98)
    if kit.get("greaves"):
        for leg, bone in ((ll, LL), (lr, LR)):
            x, y, z = leg
            # Layered knee cop, tapered shin plate and a raised centre ridge.
            accents.ellipsoid((x, y - 0.19, z + 0.052), 0.071, 0.074, 0.041, 8, 10, bone, H, 0.94)
            accents.ellipsoid((x, y - 0.19, z + 0.079), 0.046, 0.048, 0.018, 7, 9, bone, H, 0.98)
            accents.capsule((x, y - 0.23, z + 0.035), (x, y - 0.36, z + 0.025), 0.045, 0.034, 8, 5, bone, H, 0.88, 1.0)
            accents.capsule((x, y - 0.24, z + 0.080), (x, y - 0.36, z + 0.065), 0.014, 0.011, 7, 4, bone, H, 0.94, 1.0)
            accents.torus((x, y - 0.37, z + 0.02), (0, 1, 0), 0.048, 0.007, 10, 5, bone, H, 0.9)
            # Two narrow lower-greave lames and side rivets follow the same
            # shin bone, preserving the existing leg articulation.
            for band_y in (-0.285, -0.335):
                accents.torus((x, y + band_y, z + 0.035), (0, 1, 0),
                              0.039, 0.0055, 9, 4, bone, H, 0.94)
            for side in (-1, 1):
                accents.ellipsoid((x + side * 0.033, y - 0.285, z + 0.060),
                                  0.0065, 0.007, 0.005, 4, 6, bone, H, 0.96)
    return [m for m in (accents, leather) if m.idx]



def add_field_kit_details(sx, sy, sz, al, ar, ll, lr, kit):
    """Small field-worn fittings: paired belt pouches, buckles, rivets and boot straps."""
    out = []
    if kit.get("belt"):
        leather = Mesh("field_kit_pouches", (0.24, 0.15, 0.085), 0.03, 0.86, "leather")
        metal = Mesh("field_kit_buckle_and_rivets", kit.get("metal", (0.72, 0.72, 0.72)), 0.78, 0.30, "gold" if kit.get("royal") else "steel")
        for side in (-1, 1):
            px = sx + side * 0.205
            leather.ellipsoid((px, sy - 0.105, sz + 0.025), 0.052, 0.068, 0.045, 8, 10, H, S, 0.88)
            leather.capsule((px - 0.038, sy - 0.055, sz + 0.055),
                            (px + 0.038, sy - 0.055, sz + 0.055), 0.008, 0.008, 6, 3, H, S, 0.9, 1.0)
            metal.ellipsoid((px, sy - 0.105, sz + 0.071), 0.009, 0.010, 0.006, 5, 7, H, S, 0.9)
        metal.ellipsoid((sx, sy - 0.025, sz + 0.190), 0.034, 0.027, 0.012, 7, 9, S, H, 0.88)
        metal.ellipsoid((sx, sy - 0.025, sz + 0.203), 0.016, 0.013, 0.007, 6, 8, S, H, 0.92)
        out.extend([leather, metal])
    if kit.get("plate"):
        rivets = Mesh("field_kit_cuirass_rivets", kit.get("metal", (0.72, 0.72, 0.72)), 0.82, 0.26, "gold" if kit.get("royal") else "steel")
        for row_y in (0.245, 0.105):
            for side in (-1, 1):
                rivets.ellipsoid((sx + side * 0.168, sy + row_y, sz + 0.145), 0.010, 0.010, 0.007, 5, 7, S, H, 0.96)
        out.append(rivets)
    if kit.get("work_apron"):
        apron = Mesh("worker_apron", (0.24, 0.15, 0.085), 0.02, 0.90, "leather")
        apron.loft_rings(
            [
                (sx, sy + 0.02, sz + 0.176, 0.145, 0.020, 0.95, 0.0),
                (sx, sy - 0.12, sz + 0.184, 0.165, 0.024, 1.0, 0.35),
                (sx, sy - 0.31, sz + 0.158, 0.185, 0.020, 1.0, 1.0),
            ],
            14, S, H, False, True,
        )
        apron_straps = Mesh("worker_apron_straps", (0.19, 0.11, 0.06), 0.03, 0.86, "leather")
        apron_stitch = Mesh("worker_apron_stitching", (0.78, 0.62, 0.38), 0.0, 0.94, "thread")
        apron_hardware = Mesh("worker_apron_hardware", (0.48, 0.42, 0.32), 0.58, 0.42, "iron")
        for side in (-1, 1):
            apron_straps.capsule(
                (sx + side * 0.105, sy + 0.24, sz + 0.115),
                (sx + side * 0.085, sy - 0.015, sz + 0.174),
                0.014, 0.012, 8, 4, S, H, 0.92, 1.0,
            )
            # Raised double-stitched side seams follow the apron silhouette.
            apron_stitch.capsule(
                (sx + side * 0.132, sy - 0.015, sz + 0.190),
                (sx + side * 0.164, sy - 0.285, sz + 0.164),
                0.0035, 0.0030, 6, 3, S, H, 0.98, 1.0,
            )
            # Small riveted strap anchors at the waist.
            apron_hardware.ellipsoid(
                (sx + side * 0.105, sy + 0.015, sz + 0.188),
                0.009, 0.010, 0.006, 5, 7, S, H, 0.96,
            )
        # A reinforced lower hem and subtle centre seam give the leather apron thickness.
        apron_stitch.capsule(
            (sx - 0.145, sy - 0.305, sz + 0.164),
            (sx + 0.145, sy - 0.305, sz + 0.164),
            0.004, 0.003, 8, 3, S, H, 0.98, 1.0,
        )
        apron_stitch.capsule(
            (sx, sy - 0.025, sz + 0.198),
            (sx, sy - 0.275, sz + 0.178),
            0.003, 0.0025, 6, 3, S, H, 0.98, 1.0,
        )
        out.extend([apron, apron_straps, apron_stitch, apron_hardware])
    if kit.get("tabard"):
        # Sewn edging follows the tabard's front panel and lower hem.
        piping = Mesh("tabard_piping", kit.get("trim_c", (0.78, 0.66, 0.42)), 0.08, 0.82, "thread")
        piping.capsule((sx - 0.155, sy + 0.20, sz + 0.164),
                       (sx - 0.132, sy - 0.075, sz + 0.158),
                       0.0045, 0.0035, 7, 3, S, H, 0.94, 1.0)
        piping.capsule((sx + 0.155, sy + 0.20, sz + 0.164),
                       (sx + 0.132, sy - 0.075, sz + 0.158),
                       0.0045, 0.0035, 7, 3, S, H, 0.94, 1.0)
        piping.capsule((sx - 0.132, sy - 0.075, sz + 0.158),
                       (sx + 0.132, sy - 0.075, sz + 0.158),
                       0.0045, 0.0035, 8, 3, S, H, 0.94, 1.0)
        out.append(piping)
    if kit.get("greaves"):
        straps = Mesh("field_kit_boot_straps", (0.22, 0.14, 0.08), 0.04, 0.78, "leather")
        for leg, bone in ((ll, LL), (lr, LR)):
            x, y, z = leg
            straps.torus((x, y - 0.30, z + 0.015), (0, 1, 0), 0.043, 0.008, 10, 4, bone, H, 0.92)
        out.append(straps)
    return out


def add_niqab(hdx, hdy, hdz, kit):
    """A face veil with a real eye slit; the eyes remain visible from gameplay angles."""
    cx, cy, cz = hdx, hdy + 0.10, hdz
    veil_color = kit.get("niqab_c", (0.08, 0.13, 0.16))
    veil = Mesh("niqab", veil_color, 0.02, 0.92, "cloth3")
    front = cz + 0.132
    # Two narrow bands define the eye opening; the lower panel covers nose, mouth and chin.
    veil.capsule((cx - 0.092, cy + 0.058, front), (cx + 0.092, cy + 0.058, front), 0.012, 0.012, 8, 3, HD, NECK, 1.0, 1.0)
    veil.capsule((cx - 0.090, cy - 0.010, front + 0.002), (cx + 0.090, cy - 0.010, front + 0.002), 0.010, 0.010, 8, 3, HD, NECK, 1.0, 1.0)
    veil.loft_rings(
        [
            (cx, cy - 0.035, front - 0.018, 0.090, 0.020, 1.0, 0.0),
            (cx, cy - 0.095, front - 0.012, 0.086, 0.024, 1.0, 0.5),
            (cx, cy - 0.145, front - 0.018, 0.070, 0.022, 1.0, 1.0),
        ],
        12, HD, NECK, False, True,
    )
    # Side drapes descend beside the jaw and merge into the shoulder line.
    for side in (-1, 1):
        veil.tube_points(
            [(cx + side * 0.090, cy + 0.050, cz + 0.080),
             (cx + side * 0.105, cy - 0.020, cz + 0.055),
             (cx + side * 0.125, cy - 0.135, cz + 0.015),
             (cx + side * 0.145, cy - 0.285, cz - 0.035)],
            [0.018, 0.022, 0.025, 0.030], 8, HD, NECK, 1.0, 0.75,
        )
    return veil


def add_hero_signature(sx, sy, sz, hdx, hdy, hdz, kit):
    """Distinct silhouette ornaments for named heroes; all pieces follow the existing rig."""
    style = kit.get("hero_style", "")
    if not style:
        return []
    metal_c = kit.get("metal", (0.72, 0.72, 0.72))
    trim_c = kit.get("trim_c", (0.92, 0.72, 0.28))
    cloth_c = kit.get("cloth", (0.2, 0.3, 0.4))
    out = []
    crown = Mesh("hero_signature_" + style, trim_c, 0.78, 0.24, "gold" if style in ("king", "commander") else "steel")
    if style == "king":
        # Raised crown points and a central jewel sit above the helmet silhouette.
        crown.torus((hdx, hdy + 0.185, hdz), (0, 1, 0), 0.105, 0.018, 14, 6, HD, NECK, 0.96)
        for angle in (-0.82, -0.28, 0.28, 0.82):
            x = hdx + math.sin(angle) * 0.085
            z = hdz + math.cos(angle) * 0.085
            crown.capsule((x, hdy + 0.17, z), (x * 0.98 + hdx * 0.02, hdy + 0.29, z), 0.014, 0.006, 6, 3, HD, NECK, 0.96, 1.0)
        crown.ellipsoid((hdx, hdy + 0.225, hdz + 0.108), 0.025, 0.032, 0.014, 7, 9, HD, NECK, 0.98)
        clasp = Mesh("hero_king_mantle_clasp", trim_c, 0.82, 0.22, "gold")
        clasp.ellipsoid((sx, sy + 0.27, sz + 0.205), 0.052, 0.062, 0.022, 8, 10, S, H, 0.98)
        clasp.torus((sx, sy + 0.27, sz + 0.224), (0, 0, 1), 0.045, 0.008, 12, 5, S, H, 0.96)
        out.append(clasp)
        # A soft ermine collar frames the king's face and separates the red
        # mantle from the blue-and-gold plate at the normal isometric camera.
        fur_collar = Mesh("hero_king_ermine_collar", (0.92, 0.90, 0.84), 0.0, 0.88, "fur")
        fur_collar.torus((sx, sy + 0.30, sz + 0.015), (0, 1, 0), 0.178, 0.034, 18, 8, S, H, 0.96)
        for i in range(9):
            angle = i / 9.0 * math.tau
            fur_collar.ellipsoid(
                (sx + math.cos(angle) * 0.178, sy + 0.30, sz + 0.015 + math.sin(angle) * 0.178),
                0.018, 0.018, 0.018, 5, 6, S, H, 0.94,
            )
        out.append(fur_collar)
        # Raised gold lion-head heraldry gives Malik a unique royal breastplate.
        lion = Mesh("hero_king_lion_heraldry", (0.96, 0.76, 0.28), 0.82, 0.22, "gold")
        lion.torus((sx, sy + 0.075, sz + 0.205), (0, 0, 1), 0.060, 0.009, 14, 6, S, H, 0.97)
        lion.ellipsoid((sx, sy + 0.075, sz + 0.218), 0.034, 0.040, 0.014, 8, 10, S, H, 0.98)
        for side in (-1, 1):
            lion.ellipsoid((sx + side * 0.033, sy + 0.108, sz + 0.215), 0.018, 0.020, 0.012, 6, 8, S, H, 0.96)
            lion.ellipsoid((sx + side * 0.014, sy + 0.065, sz + 0.231), 0.006, 0.006, 0.006, 5, 6, S, H, 0.96)
        out.append(lion)
    elif style == "ranger":
        # Layered shoulder mantle and a visible clasp make the scout distinct from infantry.
        mantle = Mesh("hero_ranger_mantle", cloth_c, 0.02, 0.86, kit.get("cloth_tile", "cloth"))
        mantle.capsule((sx - 0.20, sy + 0.29, sz + 0.02), (sx + 0.20, sy + 0.29, sz + 0.02), 0.045, 0.035, 10, 5, S, H, 0.94, 1.0)
        mantle.capsule((sx - 0.18, sy + 0.25, sz - 0.02), (sx - 0.26, sy + 0.08, sz - 0.08), 0.028, 0.018, 8, 4, S, H, 0.92, 1.0)
        mantle.capsule((sx + 0.18, sy + 0.25, sz - 0.02), (sx + 0.26, sy + 0.08, sz - 0.08), 0.028, 0.018, 8, 4, S, H, 0.92, 1.0)
        out.append(mantle)
        crown.ellipsoid((sx, sy + 0.19, sz + 0.205), 0.035, 0.035, 0.016, 7, 9, S, H, 0.98)
        badge = Mesh("hero_ranger_quiver_badge", trim_c, 0.72, 0.28, "gold")
        badge.ellipsoid((sx, sy + 0.08, sz - 0.205), 0.045, 0.055, 0.018, 7, 9, S, H, 0.94)
        out.append(badge)
    elif style == "oracle":
        # A forehead gem and layered mantle frame the veil without hiding the face.
        crown.ellipsoid((hdx, hdy + 0.065, hdz + 0.145), 0.026, 0.036, 0.018, 8, 10, HD, NECK, 0.98)
        crown.torus((hdx, hdy + 0.065, hdz + 0.148), (0, 0, 1), 0.043, 0.006, 12, 5, HD, NECK, 0.96)
        mantle = Mesh("hero_oracle_mantle", cloth_c, 0.02, 0.9, kit.get("cloth_tile", "white"))
        mantle.capsule((sx - 0.19, sy + 0.27, sz - 0.015), (sx + 0.19, sy + 0.27, sz - 0.015), 0.035, 0.028, 9, 4, S, H, 0.9, 1.0)
        out.append(mantle)
        focus = Mesh("hero_oracle_focus_ring", trim_c, 0.78, 0.24, "gold")
        focus.torus((sx, sy + 0.24, sz - 0.13), (0, 1, 0), 0.18, 0.012, 16, 5, S, H, 0.94)
        out.append(focus)
    elif style == "warlord":
        # Broad raised pauldrons with outward-facing crest spikes.
        for side in (-1, 1):
            crown.ellipsoid((sx + side * 0.235, sy + 0.245, sz + 0.005), 0.095, 0.075, 0.10, 9, 12, S, H, 0.94)
            crown.capsule((sx + side * 0.24, sy + 0.27, sz + 0.02), (sx + side * 0.34, sy + 0.39, sz + 0.02), 0.026, 0.006, 7, 4, S, H, 0.94, 1.0)
        crown.ellipsoid((sx, sy + 0.16, sz + 0.205), 0.042, 0.048, 0.016, 7, 9, S, H, 0.98)
        gorget = Mesh("hero_warlord_gorget_crest", trim_c, 0.82, 0.22, "steel")
        gorget.ellipsoid((sx, sy + 0.04, sz + 0.19), 0.075, 0.09, 0.025, 8, 10, S, H, 0.96)
        out.append(gorget)
    elif style == "duelist":
        # A diagonal sash and bright clasp break up the compact leather silhouette.
        sash = Mesh("hero_duelist_sash", cloth_c, 0.02, 0.82, kit.get("cloth_tile", "cloth2"))
        sash.capsule((sx - 0.16, sy + 0.29, sz + 0.15), (sx + 0.15, sy - 0.12, sz + 0.16), 0.026, 0.018, 8, 4, S, H, 0.9, 1.0)
        out.append(sash)
        crown.ellipsoid((sx + 0.13, sy - 0.02, sz + 0.19), 0.028, 0.025, 0.014, 7, 9, S, H, 0.96)
        guard = Mesh("hero_duelist_crossguard", metal_c, 0.82, 0.22, "steel")
        guard.capsule((sx - 0.13, sy + 0.20, sz + 0.17), (sx + 0.13, sy + 0.20, sz + 0.17), 0.018, 0.012, 8, 4, S, H, 0.94, 1.0)
        out.append(guard)
    elif style == "cavalier":
        # A small heraldic crest and reinforced gorget identify the mounted champion.
        crown.ellipsoid((sx, sy + 0.19, sz + 0.205), 0.052, 0.058, 0.018, 8, 10, S, H, 0.98)
        crown.capsule((sx - 0.12, sy + 0.30, sz + 0.03), (sx + 0.12, sy + 0.30, sz + 0.03), 0.018, 0.012, 8, 4, S, H, 0.96, 1.0)
    if crown.idx:
        out.append(crown)
    return out


def build_human_meshes(kit, bones):
    hx, hy, hz = _wp(bones, H)
    sx, sy, sz = _wp(bones, S)
    hdx, hdy, hdz = _wp(bones, HD)
    al = _wp(bones, AL)
    ar = _wp(bones, AR)
    wp = _wp(bones, WP)
    ll = _wp(bones, LL)
    lr = _wp(bones, LR)
    armor_c, cloth_c, metal_c, skin_c, pants_c = kit["armor"], kit["cloth"], kit["metal"], kit["skin"], kit["pants"]
    out: list[Mesh] = []

    pelvis = Mesh("hips", pants_c, 0.04, 0.72, "leather")
    pelvis.loft_rings(
        [
            (hx, hy - 0.06, hz, 0.16, 0.12, 0.7, 0.2),
            (hx, hy + 0.04, hz, 0.17, 0.13, 0.75, 0.6),
            (hx, hy + 0.10, hz, 0.15, 0.11, 0.8, 1.0),
        ],
        SEG,
        H,
        S,
        True,
        True,
    )
    out.append(pelvis)

    if kit.get("armor_kind") == "robe":
        robe = Mesh("spine", cloth_c, 0.02, 0.82, kit.get("cloth_tile", "cloth3"))
        add_torso(robe, sx, sy - 0.06, sz, {**kit, "heavy": True}, S, H)
        robe.loft_rings(
            [
                (sx, sy - 0.08, sz, 0.20, 0.16, 0.7, 0.2),
                (sx, sy - 0.28, sz + 0.02, 0.24, 0.18, 0.55, 0.7),
                (sx, hy - 0.08, sz + 0.02, 0.22, 0.16, 0.4, 1.0),
            ],
            SEG,
            S,
            H,
            False,
            True,
        )
        out.append(robe)
    elif kit.get("armor_kind") == "leather":
        body = Mesh("spine", armor_c, 0.08, 0.62, "leather")
        add_torso(body, sx, sy, sz, kit, S, H)
        out.append(body)
    else:
        body = Mesh("spine", armor_c, 0.55 if kit.get("plate") else 0.22, 0.38 if kit.get("plate") else 0.5, "steel" if kit.get("plate") else "mail")
        add_torso(body, sx, sy, sz, kit, S, H)
        out.append(body)
        if kit.get("plate"):
            plate = Mesh("plate", metal_c, 0.78, 0.28, "steel" if not kit.get("royal") else "gold")
            plate.loft_rings(
                [
                    (sx, sy - 0.04, sz + 0.04, 0.18, 0.13, 0.8, 0.15),
                    (sx, sy + 0.08, sz + 0.08, 0.205, 0.155, 0.88, 0.4),
                    (sx, sy + 0.18, sz + 0.09, 0.21, 0.16, 0.92, 0.6),
                    (sx, sy + 0.28, sz + 0.06, 0.19, 0.13, 0.96, 0.82),
                    (sx, sy + 0.34, sz + 0.02, 0.10, 0.08, 1.0, 1.0),
                ],
                SEG,
                S,
                H,
                False,
                True,
            )
            out.append(plate)
            keel = Mesh("keel", metal_c, 0.8, 0.26, "gold" if kit.get("royal") else "steel")
            keel.capsule((sx, sy + 0.02, sz + 0.16), (sx, sy + 0.26, sz + 0.17), 0.018, 0.014, 8, 4, S, H, 0.9, 1)
            out.append(keel)
        if kit.get("royal"):
            em = Mesh("emblem", (0.92, 0.78, 0.22), 0.8, 0.26, "gold")
            em.ellipsoid((sx, sy + 0.16, sz + 0.18), 0.05, 0.055, 0.018, 6, 10, S, H, 0.92)
            em.torus((sx, sy + 0.16, sz + 0.20), (0, 0, 1), 0.032, 0.007, 12, 6, S, H, 0.92)
            out.append(em)

    out.extend(add_armor_detail_meshes(sx, sy, sz, kit))
    out.extend(add_armor_accents(sx, sy, sz, al, ar, ll, lr, kit))
    out.extend(add_field_kit_details(sx, sy, sz, al, ar, ll, lr, kit))
    out.extend(add_hero_signature(sx, sy, sz, hdx, hdy, hdz, kit))

    if kit.get("belt"):
        belt = Mesh("belt", (0.28, 0.18, 0.10), 0.08, 0.65, "leather")
        belt.torus((sx, sy - 0.02, sz), (0, 1, 0), 0.18, 0.022, 14, 6, S, H, 0.7)
        buckle = Mesh("buckle", metal_c, 0.7, 0.3, "gold" if kit.get("royal") else "steel")
        buckle.ellipsoid((sx, sy - 0.02, sz + 0.18), 0.03, 0.025, 0.02, 5, 8, S, H, 0.7)
        out += [belt, buckle]

    if kit.get("tabard"):
        tab = Mesh("tabard", cloth_c, 0.02, 0.8, kit.get("cloth_tile", "cloth"))
        tab.loft_rings(
            [
                (sx, sy + 0.26, sz + 0.04, 0.205, 0.155, 0.9, 0.08),
                (sx, sy + 0.08, sz + 0.05, 0.195, 0.145, 0.82, 0.4),
                (sx, hy + 0.00, sz + 0.04, 0.175, 0.13, 0.7, 0.72),
                (sx, hy - 0.10, sz + 0.03, 0.155, 0.11, 0.55, 1.0),
            ],
            14,
            S,
            H,
            False,
            True,
        )
        out.append(tab)

    if kit.get("banner"):
        out.extend(add_hero_banner(sx, sy, sz, kit, cloth_c))

    if kit.get("cape"):
        cape_bits = add_cape(sx, sy, sz, kit, cloth_c)
        if isinstance(cape_bits, list):
            out.extend(cape_bits)
        else:
            out.append(cape_bits)

    skin = Mesh("head", skin_c, 0.0, 0.62, "skin")
    extra_head = add_head(skin, hdx, hdy, hdz, kit)
    out.append(skin)
    out.extend(extra_head)
    out.extend(add_hair(hdx, hdy, hdz, kit))
    out.extend(add_helm(hdx, hdy, hdz, kit, metal_c, cloth_c))
    if kit.get("niqab"):
        out.append(add_niqab(hdx, hdy, hdz, kit))

    arms = Mesh("arms", armor_c if kit.get("armor_kind") != "robe" else cloth_c, 0.25 if kit.get("plate") else 0.08, 0.5, "leather" if kit.get("armor_kind") == "leather" else "steel")
    if kit.get("armor_kind") == "robe":
        arms.tile = kit.get("cloth_tile", "cloth3")
        arms.metal = 0.02
        arms.rough = 0.8
    add_arms(arms, al, ar, kit, hand_mesh=skin if kit.get("work_apron") else None)
    out.append(arms)

    sh = add_shield(al, kit, metal_c, cloth_c)
    if sh:
        out.extend(sh)

    out.extend(add_weapon(wp, kit, metal_c))
    if kit.get("quiver"):
        out.extend(add_quiver(sx, sy, sz, kit))

    pants = Mesh("legs", pants_c, 0.05, 0.72, "leather")
    greaves = Mesh("greaves", metal_c, 0.7, 0.32, "steel") if kit.get("greaves") else None
    add_legs(pants, greaves, ll, lr, kit)
    out.append(pants)
    if greaves and greaves.idx:
        out.append(greaves)
    meshes = [m for m in out if m.idx]
    mark_team_tints(meshes)
    return meshes


def mark_team_tints(meshes) -> None:
    """COLOR_0.a marks faction fabric and subtle armor accents; skin/leather/weapons stay natural."""
    cloth_tiles = {"cloth", "cloth2", "cloth3"}
    for m in meshes:
        n = str(m.name).lower()
        if any(k in n for k in ("tabard", "cape", "hood", "heraldry", "emblem", "cloth", "tunic", "robe", "banner")):
            m.tint = 1.0
        elif n == "helm_crest":
            # Plumes, combs and spikes carry the faction colour: the fastest
            # friend-or-foe read in a crowded melee.
            m.tint = 0.85 if m.tile in cloth_tiles else 0.30
        elif "shield" in n:
            m.tint = 0.92
        elif n == "spine":
            m.tint = 0.96 if m.tile in cloth_tiles else (0.0 if m.tile == "leather" else 0.46)
        elif n == "arms":
            m.tint = 0.84 if m.tile in cloth_tiles else 0.0
        elif n in ("plate", "pauldron", "gorget", "faulds", "articulated"):
            m.tint = 0.38
        elif "helm" in n or n in ("nasal", "great", "kettle", "spangen", "scarf"):
            m.tint = 0.34


def infantry_kit(**gear):
    body = dict(
        armor=(0.56, 0.60, 0.68),
        cloth=(0.14, 0.30, 0.56),
        metal=(0.84, 0.86, 0.90),
        skin=(0.82, 0.62, 0.48),
        pants=(0.22, 0.18, 0.14),
        plate=True,
        greaves=True,
        pauldrons=True,
        belt=True,
        tabard=True,
        hair="short",
        armor_kind="plate",
        cloth_tile="cloth",
    )
    body.update(gear)
    return body


KITS = {
    # Crests are per-class silhouette, not decoration: a brass comb over the
    # skull separates swordsmen from the un-crested rabble at battle distance.
    "swordsman": infantry_kit(helm="nasal", weapon="sword", shield="heater",
                              crest="ridge", crest_c=(0.88, 0.68, 0.22)),
    "spearman": infantry_kit(helm="spangen", weapon="spear", shield="round",
                             crest="spike", crest_c=(0.90, 0.74, 0.26)),
    # The shield bearer is deliberately broader and heavier than line infantry.
    "shield": infantry_kit(helm="great", weapon="mace", shield="tower", heavy=True,
                           crest="plume", crest_c=(0.14, 0.30, 0.56)),
    # Archers wear a lighter leather harness so their silhouette reads as mobile ranged troops.
    "archer": infantry_kit(
        helm="hood", weapon="bow", shield=None, quiver=True, tabard=True,
        armor=(0.34, 0.42, 0.32), cloth=(0.16, 0.38, 0.22),
        plate=False, greaves=False, pauldrons=False, slim=True,
        armor_kind="leather", cloth_tile="cloth",
    ),
    # Crossbowmen keep the reinforced plate silhouette to distinguish them from archers.
    "crossbow": infantry_kit(helm="kettle", weapon="crossbow", shield=None, heavy=True,
                             crest="ridge", crest_c=(0.46, 0.48, 0.52)),
    "mage": dict(
        armor=(0.28, 0.20, 0.48),
        cloth=(0.32, 0.18, 0.58),
        metal=(0.85, 0.70, 0.28),
        skin=(0.84, 0.66, 0.52),
        pants=(0.16, 0.12, 0.28),
        helm="hood",
        weapon="staff",
        robe=True,
        cape=True,
        cape_c=(0.18, 0.12, 0.42),
        hair="long",
        armor_kind="robe",
        cloth_tile="cloth3",
        cape_tile="cloth3",
        gem_c=(0.45, 0.3, 0.9),
    ),
    "bandit": dict(
        armor=(0.32, 0.24, 0.18),
        cloth=(0.42, 0.16, 0.12),
        metal=(0.50, 0.48, 0.44),
        skin=(0.78, 0.58, 0.44),
        pants=(0.16, 0.14, 0.12),
        helm="scarf",
        weapon="dagger",
        hair="short",
        armor_kind="leather",
        cloth_tile="cloth2",
        slim=True,
    ),
    "worker": infantry_kit(
        armor=(0.34, 0.25, 0.16),
        cloth=(0.78, 0.59, 0.25),
        metal=(0.52, 0.48, 0.40),
        skin=(0.76, 0.56, 0.42),
        pants=(0.25, 0.21, 0.16),
        plate=False,
        greaves=False,
        pauldrons=False,
        belt=True,
        tabard=True,
        helm="work_cap",
        weapon="mattock",
        shield=None,
        hair="short",
        armor_kind="leather",
        cloth_tile="cloth2",
        work_apron=True,
    ),
    "hero_malik": dict(
        armor=(0.12, 0.22, 0.42),
        cloth=(0.08, 0.26, 0.58),
        metal=(0.96, 0.76, 0.24),
        skin=(0.82, 0.62, 0.48),
        pants=(0.12, 0.12, 0.14),
        helm="crown",
        weapon="sword",
        shield="heater",
        plate=True,
        pauldrons=True,
        greaves=True,
        cape=True,
        cape_c=(0.42, 0.06, 0.08),
        belt=True,
        beard=True,
        hair="sides",
        royal=True,
        hero_style="king",
        banner=True,
        banner_c=(0.42, 0.06, 0.08),
        crest="none",
        armor_kind="plate",
        cloth_tile="cloth",
        cape_tile="cloth",
    ),
    "hero_layla": dict(
        armor=(0.30, 0.42, 0.32),
        cloth=(0.10, 0.48, 0.36),
        metal=(0.72, 0.74, 0.70),
        skin=(0.84, 0.64, 0.50),
        pants=(0.16, 0.22, 0.16),
        helm="none",
        weapon="bow",
        quiver=True,
        cape=True,
        cape_c=(0.08, 0.30, 0.22),
        hair="ponytail",
        hair_c=(0.12, 0.07, 0.04),
        hero_style="ranger",
        slim=True,
        armor_kind="leather",
        cloth_tile="cloth",
        cape_tile="cloth",
    ),
    "hero_zahra": dict(
        armor=(0.72, 0.82, 0.92),
        cloth=(0.10, 0.34, 0.62),
        metal=(0.94, 0.76, 0.28),
        skin=(0.86, 0.68, 0.52),
        pants=(0.55, 0.48, 0.32),
        helm="veil",
        weapon="staff",
        robe=True,
        cape=True,
        cape_c=(0.08, 0.28, 0.56),
        hair="veil",
        hair_c=(0.92, 0.90, 0.82),
        slim=True,
        armor_kind="robe",
        cloth_tile="white",
        cape_tile="white",
        gem_c=(0.3, 0.75, 0.7),
        niqab=False,
        niqab_c=(0.08, 0.14, 0.16),
        hero_style="oracle",
    ),
    "hero_wardun": dict(
        armor=(0.22, 0.16, 0.34),
        cloth=(0.12, 0.08, 0.22),
        metal=(0.76, 0.68, 0.88),
        skin=(0.80, 0.60, 0.46),
        pants=(0.14, 0.14, 0.16),
        helm="kettle",
        weapon="sword",
        shield="tower",
        plate=True,
        pauldrons=True,
        greaves=True,
        heavy=True,
        hair="short",
        beard=True,
        armor_kind="plate",
        cloth_tile="cloth",
        hero_style="warlord",
        banner=True,
        banner_c=(0.16, 0.10, 0.30),
        crest="plume",
        crest_c=(0.16, 0.10, 0.30),
    ),
    "hero_rami": dict(
        armor=(0.10, 0.24, 0.42),
        cloth=(0.06, 0.18, 0.34),
        metal=(0.72, 0.82, 0.94),
        skin=(0.80, 0.58, 0.44),
        pants=(0.16, 0.10, 0.08),
        helm="hood",
        weapon="dagger",
        robe=False,
        cape=True,
        cape_c=(0.06, 0.22, 0.44),
        hair="short",
        armor_kind="leather",
        cloth_tile="cloth2",
        cape_tile="cloth2",
        gem_c=(0.95, 0.45, 0.1),
        hero_style="duelist",
    ),
}

# Every non-hero humanoid uses the same base infantry proportions. Role identity
# comes from equipment, cloth, and silhouette accessories rather than a new body.
KITS.update({
    "mage": infantry_kit(
        armor=(0.28, 0.20, 0.48),
        cloth=(0.32, 0.18, 0.58),
        metal=(0.85, 0.70, 0.28),
        skin=(0.84, 0.66, 0.52),
        pants=(0.16, 0.12, 0.28),
        plate=False, greaves=False, pauldrons=False, tabard=False,
        helm="hood", weapon="staff", robe=True, cape=True,
        cape_c=(0.18, 0.12, 0.42), hair="long",
        armor_kind="robe", cloth_tile="cloth3", cape_tile="cloth3",
        gem_c=(0.45, 0.3, 0.9),
    ),
    "bandit": infantry_kit(
        armor=(0.32, 0.24, 0.18),
        cloth=(0.42, 0.16, 0.12),
        metal=(0.50, 0.48, 0.44),
        skin=(0.78, 0.58, 0.44),
        pants=(0.16, 0.14, 0.12),
        plate=False, greaves=False, pauldrons=False, tabard=False,
        helm="scarf", weapon="dagger", hair="short",
        armor_kind="leather", cloth_tile="cloth2",
        slim=True,
    ),
})



def horse_bones(rider: bool):
    bones = [
        {"name": "rig", "translation": [0, 0, 0], "parent": -1},
        {"name": "horse", "translation": [0, 0.0, 0], "parent": 0},
        {"name": "leg_fl", "translation": [-0.12, 0.50, 0.38], "parent": 1},
        {"name": "leg_fr", "translation": [0.12, 0.50, 0.38], "parent": 1},
        {"name": "leg_bl", "translation": [-0.13, 0.52, -0.38], "parent": 1},
        {"name": "leg_br", "translation": [0.13, 0.52, -0.38], "parent": 1},
        {"name": "leg_l", "translation": [-0.12, 0.50, 0.38], "parent": 1},
        {"name": "leg_r", "translation": [0.12, 0.50, 0.38], "parent": 1},
    ]
    if rider:
        bones += [
            {"name": "hips", "translation": [0, 0.86, 0.04], "parent": 1},
            {"name": "spine", "translation": [0, 0.25, 0], "parent": 8},
            {"name": "head", "translation": [0, 0.25, 0], "parent": 9},
            {"name": "arm_l", "translation": [-0.21, 0.10, 0], "parent": 9},
            {"name": "arm_r", "translation": [0.21, 0.10, 0], "parent": 9},
            {"name": "weapon", "translation": [0.0, -0.22, 0.06], "parent": 12},
        ]
    return bones


def horse_anims(rider: bool):
    # A readable four-beat gait: diagonal pairs alternate, with a small body
    # bounce and a forward lean from the rider as speed increases.
    idle = {
        "name": "idle",
        "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.8, (1.5, 0, 0)), (1.6, (0, 0, 0))])],
    }
    walk = {
        "name": "walk",
        "channels": [
            rot_ch(2, [(0, (-22, 0, 0)), (0.25, (0, 0, 0)), (0.5, (22, 0, 0)), (0.75, (0, 0, 0)), (1.0, (-22, 0, 0))]),
            rot_ch(3, [(0, (22, 0, 0)), (0.25, (0, 0, 0)), (0.5, (-22, 0, 0)), (0.75, (0, 0, 0)), (1.0, (22, 0, 0))]),
            rot_ch(4, [(0, (22, 0, 0)), (0.25, (0, 0, 0)), (0.5, (-22, 0, 0)), (0.75, (0, 0, 0)), (1.0, (22, 0, 0))]),
            rot_ch(5, [(0, (-22, 0, 0)), (0.25, (0, 0, 0)), (0.5, (22, 0, 0)), (0.75, (0, 0, 0)), (1.0, (-22, 0, 0))]),
            rot_ch(1, [(0, (0, 0, 0)), (0.25, (1.5, 0, 0)), (0.5, (0, 0, 0)), (0.75, (1.5, 0, 0)), (1.0, (0, 0, 0))]),
        ],
    }
    run = {
        "name": "run",
        "channels": [
            rot_ch(2, [(0, (-38, 0, 0)), (0.14, (12, 0, 0)), (0.28, (38, 0, 0)), (0.41, (-12, 0, 0)), (0.55, (-38, 0, 0))]),
            rot_ch(3, [(0, (38, 0, 0)), (0.14, (-12, 0, 0)), (0.28, (-38, 0, 0)), (0.41, (12, 0, 0)), (0.55, (38, 0, 0))]),
            rot_ch(4, [(0, (38, 0, 0)), (0.14, (-12, 0, 0)), (0.28, (-38, 0, 0)), (0.41, (12, 0, 0)), (0.55, (38, 0, 0))]),
            rot_ch(5, [(0, (-38, 0, 0)), (0.14, (12, 0, 0)), (0.28, (38, 0, 0)), (0.41, (-12, 0, 0)), (0.55, (-38, 0, 0))]),
            rot_ch(1, [(0, (0, 0, 0)), (0.14, (4, 0, 0)), (0.28, (0, 0, 0)), (0.41, (4, 0, 0)), (0.55, (0, 0, 0))]),
        ],
    }
    attack = {
        "name": "attack",
        "channels": [
            rot_ch(1, [(0, (0, 0, 0)), (0.12, (8, 0, 0)), (0.4, (0, 0, 0))]),
        ],
    }
    rest = {"name": "defend", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.4, (0, 0, 0))])]}
    hurt = {
        "name": "hurt",
        "channels": [
            rot_ch(1, [(0, (0, 0, 0)), (0.12, (-8, 0, 0)), (0.35, (0, 0, 0))]),
        ],
    }
    death = {
        "name": "death",
        "channels": [
            rot_ch(1, [(0, (0, 0, 0)), (0.8, (0, 0, 70))]),
        ],
    }
    victory = {
        "name": "victory",
        "channels": [
            rot_ch(1, [(0, (0, 0, 0)), (0.4, (5, 0, 0)), (1.0, (0, 0, 0))]),
        ],
    }
    if rider:
        # The rider keeps both hands connected to the reins at rest and while
        # moving; the weapon arm is released only for the attack/victory poses.
        idle["channels"].extend([
            rot_ch(9, [(0, (0, 0, 0)), (0.8, (1.5, 0, 0)), (1.6, (0, 0, 0))]),
            rot_ch(10, [(0, (0, 0, 0)), (0.8, (-2, 3, 0)), (1.6, (0, 0, 0))]),
            rot_ch(11, [(0, (8, 0, 8)), (0.8, (6, 0, 8)), (1.6, (8, 0, 8))]),
            rot_ch(12, [(0, (12, 0, -8)), (0.8, (10, 0, -8)), (1.6, (12, 0, -8))]),
        ])
        walk["channels"].extend([
            rot_ch(9, [(0, (2, 0, 0)), (0.25, (-2, 0, 0)), (0.5, (2, 0, 0)), (0.75, (-2, 0, 0)), (1.0, (2, 0, 0))]),
            rot_ch(10, [(0, (0, 0, 0)), (0.5, (2, 0, 0)), (1.0, (0, 0, 0))]),
            rot_ch(11, [(0, (10, 0, 8)), (0.5, (8, 0, 8)), (1.0, (10, 0, 8))]),
            rot_ch(12, [(0, (14, 0, -8)), (0.5, (12, 0, -8)), (1.0, (14, 0, -8))]),
        ])
        run["channels"].extend([
            rot_ch(9, [(0, (12, 0, 0)), (0.14, (16, 0, 0)), (0.28, (12, 0, 0)), (0.41, (16, 0, 0)), (0.55, (12, 0, 0))]),
            rot_ch(10, [(0, (-4, 0, 0)), (0.28, (-6, 0, 0)), (0.55, (-4, 0, 0))]),
            rot_ch(11, [(0, (14, 0, 10)), (0.28, (12, 0, 10)), (0.55, (14, 0, 10))]),
            rot_ch(12, [(0, (18, 0, -10)), (0.28, (16, 0, -10)), (0.55, (18, 0, -10))]),
        ])
        attack["channels"].extend([
            rot_ch(9, [(0, (0, 0, 0)), (0.12, (18, 0, 0)), (0.4, (0, 0, 0))]),
            rot_ch(10, [(0, (0, 0, 0)), (0.12, (-8, 0, 0)), (0.4, (0, 0, 0))]),
            rot_ch(11, [(0, (10, 0, 8)), (0.12, (18, 0, 12)), (0.4, (10, 0, 8))]),
            rot_ch(12, [(0, (20, 0, -10)), (0.12, (-92, 0, -16)), (0.4, (10, 0, -4))]),
            rot_ch(13, [(0, (0, 0, 0)), (0.12, (-28, 0, 0)), (0.4, (0, 0, 0))]),
        ])
        hurt["channels"].extend([
            rot_ch(9, [(0, (0, 0, 0)), (0.12, (-20, 0, 0)), (0.35, (0, 0, 0))]),
            rot_ch(10, [(0, (0, 0, 0)), (0.12, (14, 0, 0)), (0.35, (0, 0, 0))]),
        ])
        death["channels"].extend([
            rot_ch(9, [(0, (0, 0, 0)), (0.8, (18, 0, 72))]),
            rot_ch(10, [(0, (0, 0, 0)), (0.8, (24, 0, 0))]),
            rot_ch(12, [(0, (0, 0, 0)), (0.5, (-30, 0, 0)), (0.8, (-12, 0, 0))]),
        ])
        victory["channels"].extend([
            rot_ch(9, [(0, (0, 0, 0)), (0.4, (-8, 0, 0)), (1.0, (0, 0, 0))]),
            rot_ch(12, [(0, (12, 0, -8)), (0.4, (-155, 0, -8)), (0.8, (-125, 0, -8)), (1.2, (-155, 0, -8))]),
            rot_ch(13, [(0, (0, 0, 0)), (0.4, (-18, 0, 0)), (1.2, (0, 0, 0))]),
        ])
    return [idle, walk, run, attack, rest, hurt, death, victory]

def horse_meshes(heavy: bool, rider_kit):
    bones = horse_bones(rider_kit is not None)
    hide_c = (0.58, 0.42, 0.30) if heavy else (0.78, 0.64, 0.48)
    body = Mesh("horse", hide_c, 0.02, 0.76, "horse")
    hx, hy, hz = _wp(bones, 1)
    # Equine barrel facing +Z: deep chest, tucked loin, round croup — not a sausage or llama.
    barrel = [
        (-0.63, 0.58, 0.045, 0.08),
        (-0.55, 0.60, 0.125, 0.17),
        (-0.40, 0.60, 0.165, 0.215),
        (-0.22, 0.57, 0.155, 0.205),
        (-0.08, 0.55, 0.145, 0.185),
        (0.08, 0.55, 0.165, 0.215),
        (0.26, 0.56, 0.185, 0.255),
        (0.40, 0.57, 0.175, 0.250),
        (0.53, 0.59, 0.140, 0.205),
        (0.63, 0.62, 0.075, 0.115),
    ]
    pts, rxs, rys = [], [], []
    for zoff, yoff, rx, ry in barrel:
        pts.append((hx, hy + yoff, hz + zoff))
        rxs.append(rx)
        rys.append(ry)
    body.tube_ellipse(pts, rxs, rys, 28, 1, -1, 1, 1)
    # Short thick arched neck (withers → poll), not a giraffe.
    npts, nrx, nry = [], [], []
    for zoff, yoff, rx, ry in [
        (0.46, 0.72, 0.145, 0.17),
        (0.62, 0.86, 0.09, 0.12),
        (0.72, 0.96, 0.08, 0.10),
        (0.80, 1.02, 0.07, 0.09),
    ]:
        npts.append((hx, hy + yoff, hz + zoff))
        nrx.append(rx)
        nry.append(ry)
    body.tube_ellipse(npts, nrx, nry, 22, 1, -1, 1, 1)
    hpts, hrx, hry = [], [], []
    for zoff, yoff, rx, ry in [
        (0.78, 1.02, 0.07, 0.08),
        (0.90, 0.97, 0.08, 0.09),
        (1.02, 0.90, 0.06, 0.07),
        (1.14, 0.83, 0.042, 0.048),
    ]:
        hpts.append((hx, hy + yoff, hz + zoff))
        hrx.append(rx)
        hry.append(ry)
    body.tube_ellipse(hpts, hrx, hry, 18, 1, -1, 1, 1)
    body.ellipsoid((hx, hy + 0.82, hz + 1.16), 0.038, 0.032, 0.04, 6, 8, 1)
    body.capsule((hx, hy + 0.88, hz + 0.92), (hx, hy + 0.79, hz + 1.08), 0.045, 0.028, 8, 4, 1, -1, 1, 1, 0.75)
    body.ellipsoid((hx - 0.016, hy + 0.83, hz + 1.16), 0.01, 0.008, 0.01, 4, 6, 1)
    body.ellipsoid((hx + 0.016, hy + 0.83, hz + 1.16), 0.01, 0.008, 0.01, 4, 6, 1)
    body.capsule((hx - 0.038, hy + 1.04, hz + 0.76), (hx - 0.042, hy + 1.13, hz + 0.72), 0.016, 0.007, 6, 3, 1, -1, 1, 1)
    body.capsule((hx + 0.038, hy + 1.04, hz + 0.76), (hx + 0.042, hy + 1.13, hz + 0.72), 0.016, 0.007, 6, 3, 1, -1, 1, 1)
    mane = Mesh("mane", (0.12, 0.08, 0.05), 0.0, 0.85, "fur")
    mane.tube_points(
        [
            (hx, hy + 0.78, hz + 0.48),
            (hx, hy + 0.90, hz + 0.62),
            (hx, hy + 1.00, hz + 0.74),
            (hx, hy + 1.06, hz + 0.84),
        ],
        [0.04, 0.048, 0.04, 0.02],
        10,
        1,
        -1,
        1,
        1,
    )
    tail = Mesh("tail", hide_c, 0.02, 0.8, "fur")
    tail.tube_ellipse(
        [
            (hx, hy + 0.62, hz - 0.56),
            (hx, hy + 0.46, hz - 0.70),
            (hx, hy + 0.26, hz - 0.78),
            (hx, hy + 0.08, hz - 0.74),
        ],
        [0.035, 0.07, 0.08, 0.03],
        [0.04, 0.09, 0.10, 0.04],
        10,
        1,
        -1,
        1,
        1,
    )
    eyes = Mesh("horse_eyes", (0.04, 0.03, 0.02), 0.0, 0.4, "gem")
    eyes.ellipsoid((hx - 0.058, hy + 0.98, hz + 0.88), 0.018, 0.016, 0.014, 5, 7, 1)
    eyes.ellipsoid((hx + 0.058, hy + 0.98, hz + 0.88), 0.018, 0.016, 0.014, 5, 7, 1)
    # Refine the muzzle and poll silhouette: broad soft nose, inset nostrils,
    # and tapered ears remain weighted to the horse body bone.
    muzzle = Mesh("horse_muzzle", (0.58, 0.43, 0.32), 0.02, 0.82, "horse")
    muzzle.ellipsoid((hx, hy + 0.82, hz + 1.14), 0.068, 0.048, 0.078, 8, 12, 1)
    nostrils = Mesh("horse_nostrils", (0.045, 0.032, 0.026), 0.0, 0.88, "iron")
    nostrils.ellipsoid((hx - 0.046, hy + 0.835, hz + 1.197), 0.009, 0.006, 0.007, 5, 7, 1)
    nostrils.ellipsoid((hx + 0.046, hy + 0.835, hz + 1.197), 0.009, 0.006, 0.007, 5, 7, 1)
    ears = Mesh("horse_ears", hide_c, 0.02, 0.82, "horse")
    ears.capsule((hx - 0.045, hy + 1.045, hz + 0.76), (hx - 0.078, hy + 1.17, hz + 0.72), 0.027, 0.016, 8, 4, 1, -1, 1, 1, 0.55)
    ears.capsule((hx + 0.045, hy + 1.045, hz + 0.76), (hx + 0.078, hy + 1.17, hz + 0.72), 0.027, 0.016, 8, 4, 1, -1, 1, 1, 0.55)
    inner_ears = Mesh("horse_inner_ears", (0.20, 0.10, 0.08), 0.0, 0.9, "fur")
    inner_ears.ellipsoid((hx - 0.073, hy + 1.12, hz + 0.744), 0.009, 0.030, 0.008, 5, 7, 1)
    inner_ears.ellipsoid((hx + 0.073, hy + 1.12, hz + 0.744), 0.009, 0.030, 0.008, 5, 7, 1)
    jaw = Mesh("horse_jaw", hide_c, 0.02, 0.76, "horse")
    jaw.capsule((hx, hy + 0.86, hz + 0.96), (hx, hy + 0.78, hz + 1.14), 0.04, 0.028, 8, 4, 1, -1, 1, 1, 0.8)
    bridle = Mesh("bridle", (0.18, 0.10, 0.06), 0.04, 0.7, "leather")
    bridle.torus((hx, hy + 0.94, hz + 0.92), (0, 0, 1), 0.08, 0.012, 12, 6, 1)
    bridle.capsule((hx - 0.06, hy + 0.90, hz + 0.78), (hx - 0.04, hy + 0.82, hz + 1.10), 0.01, 0.01, 6, 3, 1)
    bridle.capsule((hx + 0.06, hy + 0.90, hz + 0.78), (hx + 0.04, hy + 0.82, hz + 1.10), 0.01, 0.01, 6, 3, 1)
    meshes = [body, mane, tail, eyes, muzzle, nostrils, ears, inner_ears, jaw, bridle]
    saddle = Mesh("saddle", (0.34, 0.20, 0.11), 0.05, 0.7, "leather")
    saddle.loft_rings(
        [
            (hx, hy + 0.78, hz - 0.14, 0.13, 0.07, 1, 0.1),
            (hx, hy + 0.84, hz + 0.02, 0.16, 0.09, 1, 0.5),
            (hx, hy + 0.80, hz + 0.16, 0.12, 0.07, 1, 0.9),
        ],
        12,
        1,
        -1,
        True,
        True,
    )
    saddle.ellipsoid((hx, hy + 0.88, hz + 0.14), 0.055, 0.038, 0.038, 5, 8, 1)
    saddle.ellipsoid((hx, hy + 0.88, hz - 0.12), 0.065, 0.045, 0.04, 5, 8, 1)
    saddle.capsule((hx - 0.04, hy + 0.92, hz + 0.90), (hx - 0.04, hy + 0.80, hz + 1.12), 0.016, 0.012, 8, 4, 1)
    saddle.capsule((hx + 0.04, hy + 0.92, hz + 0.90), (hx + 0.04, hy + 0.80, hz + 1.12), 0.016, 0.012, 8, 4, 1)
    # Stirrups hang from the saddle tree so the rider's feet have a readable rest.
    stirrup = Mesh("stirrup", (0.48, 0.46, 0.42), 0.62, 0.34, "steel")
    for side in (-1, 1):
        stirrup.capsule((hx + side * 0.14, hy + 0.78, hz + 0.02), (hx + side * 0.16, hy + 0.52, hz + 0.06), 0.008, 0.008, 6, 3, 1)
        stirrup.torus((hx + side * 0.16, hy + 0.50, hz + 0.06), (1, 0, 0), 0.042, 0.008, 10, 5, 1)
    meshes.append(saddle)
    meshes.append(stirrup)
    bit = Mesh("bit", (0.72, 0.70, 0.66), 0.7, 0.3, "steel")
    bit.capsule((hx - 0.05, hy + 0.80, hz + 1.12), (hx + 0.05, hy + 0.80, hz + 1.12), 0.008, 0.008, 6, 3, 1)
    meshes.append(bit)

    # Practical cavalry tack: a padded breast collar, under-belly girth,
    # saddle billets, stitched saddle edging and reins that visibly connect
    # the bit to the rider's hands. All remain on the horse root bone so the
    # existing horse/rider skeleton and animation indices stay unchanged.
    tack = Mesh("horse_leather_tack", (0.20, 0.105, 0.055), 0.02, 0.82, "leather")
    tack_stitch = Mesh("horse_tack_stitching", (0.76, 0.58, 0.36), 0.0, 0.94, "thread")
    tack_metal = Mesh("horse_tack_hardware", (0.58, 0.54, 0.46), 0.68, 0.34, "steel")
    # Breast collar follows the front of the chest and anchors on both sides.
    tack.capsule((hx - 0.145, hy + 0.72, hz + 0.34),
                 (hx - 0.105, hy + 0.49, hz + 0.53), 0.018, 0.014, 8, 4, 1)
    tack.capsule((hx + 0.145, hy + 0.72, hz + 0.34),
                 (hx + 0.105, hy + 0.49, hz + 0.53), 0.018, 0.014, 8, 4, 1)
    tack.capsule((hx - 0.105, hy + 0.49, hz + 0.53),
                 (hx + 0.105, hy + 0.49, hz + 0.53), 0.016, 0.012, 8, 4, 1)
    # Girth straps pass beneath the barrel and secure the saddle tree.
    for zoff in (-0.10, 0.16):
        tack.capsule((hx - 0.15, hy + 0.43, hz + zoff),
                     (hx - 0.13, hy + 0.24, hz + zoff), 0.014, 0.012, 7, 4, 1)
        tack.capsule((hx + 0.15, hy + 0.43, hz + zoff),
                     (hx + 0.13, hy + 0.24, hz + zoff), 0.014, 0.012, 7, 4, 1)
        tack.capsule((hx - 0.13, hy + 0.24, hz + zoff),
                     (hx + 0.13, hy + 0.24, hz + zoff), 0.012, 0.010, 7, 4, 1)
    # Saddle edge piping and small metal billet buckles.
    tack_stitch.capsule((hx - 0.135, hy + 0.79, hz - 0.14),
                        (hx - 0.155, hy + 0.80, hz + 0.13), 0.0035, 0.003, 8, 3, 1)
    tack_stitch.capsule((hx + 0.135, hy + 0.79, hz - 0.14),
                        (hx + 0.155, hy + 0.80, hz + 0.13), 0.0035, 0.003, 8, 3, 1)
    for side in (-1, 1):
        tack_metal.ellipsoid((hx + side * 0.145, hy + 0.43, hz + 0.02),
                             0.018, 0.024, 0.012, 5, 7, 1)
        tack_metal.ellipsoid((hx + side * 0.14, hy + 0.25, hz + 0.16),
                             0.014, 0.018, 0.010, 5, 7, 1)
    # Paired reins run from the bit back toward the rider's hands.
    reins = Mesh("horse_reins", (0.16, 0.085, 0.045), 0.02, 0.84, "leather")
    reins.tube_points(
        [(hx - 0.05, hy + 0.80, hz + 1.12),
         (hx - 0.09, hy + 0.88, hz + 0.92),
         (hx - 0.12, hy + 0.94, hz + 0.62),
         (hx - 0.16, hy + 0.94, hz + 0.34),
         (hx - 0.18, hy + 0.93, hz + 0.12)],
        [0.008, 0.008, 0.007, 0.007, 0.006], 7, 1, -1, 1, 1,
    )
    reins.tube_points(
        [(hx + 0.05, hy + 0.80, hz + 1.12),
         (hx + 0.09, hy + 0.88, hz + 0.92),
         (hx + 0.12, hy + 0.94, hz + 0.62),
         (hx + 0.16, hy + 0.94, hz + 0.34),
         (hx + 0.18, hy + 0.93, hz + 0.12)],
        [0.008, 0.008, 0.007, 0.007, 0.006], 7, 1, -1, 1, 1,
    )
    meshes.extend([tack, tack_stitch, tack_metal, reins])

    # Fine mane locks break up the single-ridge silhouette without adding
    # expensive hair cards or changing the horse's bone hierarchy.
    mane_locks = Mesh("mane_locks", (0.095, 0.060, 0.038), 0.0, 0.9, "fur")
    for i in range(5):
        t = i / 4.0
        zoff = 0.53 + t * 0.28
        yoff = 0.82 + t * 0.23
        side = -1 if i % 2 == 0 else 1
        mane_locks.capsule(
            (hx + side * 0.018, hy + yoff, hz + zoff),
            (hx + side * 0.030, hy + yoff - 0.075, hz + zoff + 0.045),
            0.010, 0.004, 6, 3, 1, -1, 1, 1,
        )
    meshes.append(mane_locks)

    if heavy:
        peytral = Mesh("barding", (0.52, 0.54, 0.58), 0.62, 0.34, "steel")
        peytral.loft_rings(
            [
                (hx, hy + 0.40, hz + 0.48, 0.15, 0.07, 1, 0.15),
                (hx, hy + 0.56, hz + 0.56, 0.18, 0.09, 1, 0.5),
                (hx, hy + 0.72, hz + 0.46, 0.13, 0.07, 1, 0.9),
            ],
            12,
            1,
            -1,
            True,
            True,
        )
        meshes.append(peytral)
        shoulder = Mesh("horse_shoulder_plates", (0.54, 0.56, 0.60), 0.7, 0.3, "steel")
        trim = Mesh("barding_trim", (0.86, 0.66, 0.24), 0.72, 0.3, "gold")
        cloth_c = (0.12, 0.32, 0.36)
        if rider_kit:
            cloth_c = rider_kit.get("cloth", cloth_c)
        emblem = Mesh("barding_heraldry", cloth_c, 0.12, 0.48, "cloth")
        for side in (-1, 1):
            shoulder.ellipsoid((hx + side * 0.14, hy + 0.66, hz + 0.36), 0.055, 0.10, 0.12, 8, 10, 1)
            trim.capsule((hx + side * 0.16, hy + 0.50, hz + 0.20), (hx + side * 0.16, hy + 0.50, hz + 0.48), 0.01, 0.01, 8, 3, 1, -1, 1, 1)
            emblem.ellipsoid((hx + side * 0.18, hy + 0.62, hz + 0.08), 0.012, 0.07, 0.06, 6, 8, 1)
        chamfron = Mesh("horse_chamfron", (0.52, 0.54, 0.58), 0.7, 0.3, "steel")
        chamfron.loft_rings(
            [
                (hx, hy + 1.00, hz + 0.86, 0.055, 0.02, 1, 0.2),
                (hx, hy + 0.94, hz + 0.98, 0.045, 0.018, 1, 0.6),
                (hx, hy + 0.86, hz + 1.10, 0.028, 0.014, 1, 1.0),
            ],
            10,
            1,
            -1,
            True,
            True,
        )
        # Layered cavalry barding: articulated neck lames, a protective chest
        # peytral, a rear crupper and a heraldic caparison make heavy mounts
        # read as armored warhorses at gameplay distance (all weighted to horse).
        neck_plates = Mesh("horse_neck_barding", (0.58, 0.61, 0.66), 0.72, 0.30, "steel")
        neck_gold = Mesh("horse_neck_barding_trim", (0.88, 0.68, 0.25), 0.76, 0.28, "gold")
        for row, (zoff, yoff) in enumerate(((0.60, 0.83), (0.69, 0.92), (0.77, 1.00))):
            for side in (-1, 1):
                neck_plates.ellipsoid((hx + side * 0.060, hy + yoff, hz + zoff),
                                      0.030, 0.075, 0.070, 7, 9, 1)
                neck_gold.capsule((hx + side * 0.086, hy + yoff - 0.045, hz + zoff - 0.045),
                                  (hx + side * 0.086, hy + yoff + 0.045, hz + zoff + 0.045),
                                  0.006, 0.006, 6, 3, 1)
        chest = Mesh("horse_chest_plates", (0.60, 0.62, 0.67), 0.74, 0.28, "steel")
        chest.ellipsoid((hx, hy + 0.52, hz + 0.48), 0.145, 0.17, 0.075, 10, 12, 1)
        chest_trim = Mesh("horse_chest_trim", (0.88, 0.68, 0.25), 0.78, 0.26, "gold")
        chest_trim.capsule((hx - 0.12, hy + 0.62, hz + 0.49),
                           (hx + 0.12, hy + 0.62, hz + 0.49), 0.009, 0.009, 8, 3, 1)
        crupper = Mesh("horse_crupper", (0.54, 0.56, 0.62), 0.68, 0.32, "steel")
        crupper.ellipsoid((hx, hy + 0.62, hz - 0.43), 0.145, 0.145, 0.13, 10, 12, 1)
        crupper_trim = Mesh("horse_crupper_trim", (0.88, 0.68, 0.25), 0.76, 0.28, "gold")
        for side in (-1, 1):
            crupper_trim.capsule((hx + side * 0.12, hy + 0.54, hz - 0.49),
                                 (hx + side * 0.12, hy + 0.68, hz - 0.38),
                                 0.008, 0.008, 7, 3, 1)
        caparison = Mesh("horse_caparison", cloth_c, 0.08, 0.82, "cloth")
        caparison.ellipsoid((hx + 0.0, hy + 0.42, hz - 0.02), 0.205, 0.20, 0.43, 10, 14, 1)
        caparison_trim = Mesh("horse_caparison_gold_trim", (0.91, 0.72, 0.30), 0.72, 0.30, "gold")
        for side in (-1, 1):
            caparison_trim.capsule((hx + side * 0.18, hy + 0.31, hz - 0.40),
                                   (hx + side * 0.18, hy + 0.31, hz + 0.32),
                                   0.010, 0.010, 8, 3, 1)
            caparison_trim.capsule((hx + side * 0.18, hy + 0.31, hz - 0.40),
                                   (hx + side * 0.12, hy + 0.31, hz - 0.48),
                                   0.010, 0.010, 8, 3, 1)
        crest = Mesh("barding_crest", (0.94, 0.76, 0.28), 0.68, 0.28, "gold")
        crest.ellipsoid((hx, hy + 0.47, hz + 0.04), 0.055, 0.075, 0.025, 8, 10, 1)
        rivets = Mesh("barding_rivets", (0.94, 0.78, 0.38), 0.78, 0.24, "gold")
        for side in (-1, 1):
            for zoff in (-0.30, -0.08, 0.14, 0.30):
                rivets.ellipsoid((hx + side * 0.19, hy + 0.34, hz + zoff),
                                 0.012, 0.012, 0.012, 5, 7, 1)
        meshes.extend([shoulder, trim, emblem, chamfron, neck_plates, neck_gold,
                       chest, chest_trim, crupper, crupper_trim, caparison,
                       caparison_trim, crest, rivets])
    legs = Mesh("hlegs", hide_c, 0.02, 0.78, "horse")
    hooves = Mesh("horse_hooves", (0.16, 0.10, 0.07), 0.02, 0.86, "leather")
    fetlocks = Mesh("horse_fetlocks", hide_c, 0.0, 0.9, "fur")
    for bi in (2, 3, 4, 5):
        x, y, z = _wp(bones, bi)
        rear = bi in (4, 5)
        hip = (x, y + 0.04, z)
        knee = (x, y - 0.16, z + (0.04 if not rear else -0.04))
        fet = (x, y - 0.34, z + (0.02 if not rear else 0.0))
        hoof = (x, y - 0.42, z + 0.04)
        legs.capsule(hip, knee, 0.072, 0.048, 12, 6, bi, 1, 0.35, 0.8, 0.72)
        legs.capsule(knee, fet, 0.036, 0.026, 10, 5, bi, 1, 0.8, 1.0, 0.6)
        legs.ellipsoid(hoof, 0.028, 0.016, 0.038, 5, 8, bi, 1, 1)
        # Broad, dark, flattened hoof caps make each foot readable at gameplay zoom.
        hooves.ellipsoid((x, y - 0.425, z + 0.045), 0.064, 0.038, 0.078, 7, 10, bi, 1, 1)
        fetlocks.ellipsoid((x, y - 0.335, z + (0.02 if not rear else 0.0)), 0.048, 0.052, 0.052, 6, 9, bi, 1, 0.9)
    meshes.extend([legs, hooves, fetlocks])
    joints = ["horse", "leg_fl", "leg_fr", "leg_bl", "leg_br", "leg_l", "leg_r"]
    if rider_kit is not None:
        hb = human_bones()
        hm = build_human_meshes(rider_kit, hb)
        seat = _wp(bones, 8)
        # 0.50 is the human hips rest height; the rider mesh is re-seated around
        # it so the shortening transform keeps the boots on the saddle flanks.
        # The cape chain (18..20) folds into the rider's spine on mounts, which
        # have no cape bones of their own.
        remap_node = {1: 8, 2: 9, 3: 10, 4: 11, 5: 12, 6: 13, 7: 8, 8: 8,
                      18: 9, 19: 9, 20: 9}
        for m in hm:
            for i in range(0, len(m.pos), 3):
                m.pos[i] = seat[0] + m.pos[i] * 0.66
                m.pos[i + 1] = seat[1] + (m.pos[i + 1] - 0.50) * 0.66 - 0.11
                m.pos[i + 2] = seat[2] + m.pos[i + 2] * 0.66 + 0.02
            m.joints = [remap_node.get(j, 8) for j in m.joints]
            meshes.append(m)
        joints += ["hips", "spine", "head", "arm_l", "arm_r", "weapon"]
    mark_team_tints(meshes)
    return bones, meshes, joints


def monster_anims(kind: str):
    """Clip names stay idle/walk/run/attack/... but channels target this skeleton."""
    if kind == "wolf":
        # 1 spine, 2 head, 3 tail, 4 hind L, 5 hind R, 6 front L, 7 front R
        return [
            {
                "name": "idle",
                "channels": [
                    rot_ch(1, [(0, (0, 0, 0)), (0.8, (3, 0, 0)), (1.6, (0, 0, 0))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.8, (4, 8, 0)), (1.6, (0, 0, 0))]),
                    rot_ch(3, [(0, (0, 12, 0)), (0.8, (0, -12, 0)), (1.6, (0, 12, 0))]),
                ],
            },
            {
                "name": "walk",
                "channels": [
                    rot_ch(6, [(0, (-26, 0, 0)), (0.5, (26, 0, 0)), (1.0, (-26, 0, 0))]),
                    rot_ch(7, [(0, (26, 0, 0)), (0.5, (-26, 0, 0)), (1.0, (26, 0, 0))]),
                    rot_ch(4, [(0, (26, 0, 0)), (0.5, (-26, 0, 0)), (1.0, (26, 0, 0))]),
                    rot_ch(5, [(0, (-26, 0, 0)), (0.5, (26, 0, 0)), (1.0, (-26, 0, 0))]),
                    rot_ch(1, [(0, (0, 0, 4)), (0.5, (0, 0, -4)), (1.0, (0, 0, 4))]),
                    rot_ch(3, [(0, (0, 18, 0)), (0.5, (0, -18, 0)), (1.0, (0, 18, 0))]),
                ],
            },
            {
                "name": "run",
                "channels": [
                    rot_ch(6, [(0, (-40, 0, 0)), (0.28, (40, 0, 0)), (0.55, (-40, 0, 0))]),
                    rot_ch(7, [(0, (40, 0, 0)), (0.28, (-40, 0, 0)), (0.55, (40, 0, 0))]),
                    rot_ch(4, [(0, (40, 0, 0)), (0.28, (-40, 0, 0)), (0.55, (40, 0, 0))]),
                    rot_ch(5, [(0, (-40, 0, 0)), (0.28, (40, 0, 0)), (0.55, (-40, 0, 0))]),
                    rot_ch(1, [(0, (6, 0, 0)), (0.28, (2, 0, 0)), (0.55, (6, 0, 0))]),
                ],
            },
            {
                "name": "attack",
                "channels": [
                    # Rear legs brace while the forelegs rake forward with the bite.
                    rot_ch(6, [(0, (-12, 0, 0)), (0.10, (34, 0, 0)), (0.20, (-42, 0, 0)), (0.42, (0, 0, 0))]),
                    rot_ch(7, [(0, (12, 0, 0)), (0.10, (-34, 0, 0)), (0.20, (42, 0, 0)), (0.42, (0, 0, 0))]),
                    rot_ch(4, [(0, (8, 0, 0)), (0.10, (-20, 0, 0)), (0.20, (12, 0, 0)), (0.42, (0, 0, 0))]),
                    rot_ch(5, [(0, (-8, 0, 0)), (0.10, (20, 0, 0)), (0.20, (-12, 0, 0)), (0.42, (0, 0, 0))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.08, (-18, 0, 0)), (0.18, (28, 0, 0)), (0.4, (0, 0, 0))]),
                    rot_ch(1, [(0, (0, 0, 0)), (0.08, (-8, 0, 0)), (0.18, (12, 0, 0)), (0.4, (0, 0, 0))]),
                ],
            },
            {"name": "defend", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.2, (-6, 0, 0)), (0.5, (0, 0, 0))])]},
            {"name": "hurt", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (-16, 0, 0)), (0.35, (0, 0, 0))])]},
            {"name": "death", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.5, (0, 0, 70)), (0.8, (0, 0, 82))])]},
            {"name": "victory", "channels": [rot_ch(2, [(0, (0, 0, 0)), (0.4, (-12, 0, 0)), (1.0, (0, 0, 0))])]},
        ]
    if kind == "spider":
        # Eight-leg alternating tripod gait: diagonal groups move in counter-phase.
        leg_a = [3, 6, 9, 12]
        leg_b = [4, 5, 10, 11]
        def spider_leg_channels(indices, swing, lift, times):
            channels = []
            for i, bone in enumerate(indices):
                phase = 1.0 if i % 2 == 0 else -1.0
                channels.append(rot_ch(bone, [
                    (times[0], (lift * phase, 0, swing * phase)),
                    (times[1], (-lift * phase, 0, -swing * phase)),
                    (times[2], (lift * phase, 0, swing * phase)),
                ]))
            return channels
        return [
            {
                "name": "idle",
                "channels": [
                    rot_ch(1, [(0, (0, 0, 0)), (0.7, (2.5, 0, 0)), (1.4, (0, 0, 0))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.7, (0, 5, 0)), (1.4, (0, 0, 0))]),
                    rot_ch(3, [(0, (0, 0, 3)), (0.7, (0, 0, -3)), (1.4, (0, 0, 3))]),
                    rot_ch(4, [(0, (0, 0, -3)), (0.7, (0, 0, 3)), (1.4, (0, 0, -3))]),
                    rot_ch(5, [(0, (0, 0, -2)), (0.7, (0, 0, 2)), (1.4, (0, 0, -2))]),
                    rot_ch(6, [(0, (0, 0, 2)), (0.7, (0, 0, -2)), (1.4, (0, 0, 2))]),
                    rot_ch(9, [(0, (0, 0, 2)), (0.7, (0, 0, -2)), (1.4, (0, 0, 2))]),
                    rot_ch(10, [(0, (0, 0, -2)), (0.7, (0, 0, 2)), (1.4, (0, 0, -2))]),
                    rot_ch(11, [(0, (0, 0, -3)), (0.7, (0, 0, 3)), (1.4, (0, 0, -3))]),
                    rot_ch(12, [(0, (0, 0, 3)), (0.7, (0, 0, -3)), (1.4, (0, 0, 3))]),
                ],
            },
            {
                "name": "walk",
                "channels": spider_leg_channels(leg_a, 26, 12, [0, 0.4, 0.8])
                    + spider_leg_channels(leg_b, 26, 12, [0.2, 0.6, 1.0])
                    + [
                        rot_ch(1, [(0, (0, 0, 0)), (0.2, (4, 0, 0)), (0.4, (0, 0, 0)), (0.6, (4, 0, 0)), (0.8, (0, 0, 0))]),
                        rot_ch(2, [(0, (0, 0, 0)), (0.4, (0, 8, 0)), (0.8, (0, 0, 0))]),
                    ],
            },
            {
                "name": "run",
                "channels": spider_leg_channels(leg_a, 38, 20, [0, 0.22, 0.44])
                    + spider_leg_channels(leg_b, 38, 20, [0.11, 0.33, 0.55])
                    + [
                        rot_ch(1, [(0, (3, 0, 0)), (0.11, (-5, 0, 0)), (0.22, (3, 0, 0)), (0.33, (-5, 0, 0)), (0.44, (3, 0, 0))]),
                        rot_ch(2, [(0, (0, 0, 0)), (0.22, (0, 12, 0)), (0.44, (0, 0, 0))]),
                    ],
            },
            {
                "name": "attack",
                "channels": [
                    # Front pair strikes, middle pair braces, rear pairs drive forward.
                    rot_ch(3, [(0, (0, 0, 22)), (0.10, (12, 0, -34)), (0.22, (-4, 0, 14)), (0.46, (0, 0, 0))]),
                    rot_ch(4, [(0, (0, 0, -22)), (0.10, (-12, 0, 34)), (0.22, (4, 0, -14)), (0.46, (0, 0, 0))]),
                    rot_ch(5, [(0, (0, 0, -18)), (0.10, (4, 0, 28)), (0.22, (-3, 0, -12)), (0.46, (0, 0, 0))]),
                    rot_ch(6, [(0, (0, 0, 18)), (0.10, (-4, 0, -28)), (0.22, (3, 0, 12)), (0.46, (0, 0, 0))]),
                    rot_ch(9, [(0, (0, 0, 18)), (0.10, (-6, 0, -26)), (0.22, (3, 0, 10)), (0.46, (0, 0, 0))]),
                    rot_ch(10, [(0, (0, 0, -18)), (0.10, (6, 0, 26)), (0.22, (-3, 0, -10)), (0.46, (0, 0, 0))]),
                    rot_ch(11, [(0, (0, 0, -14)), (0.10, (4, 0, 22)), (0.22, (-2, 0, -8)), (0.46, (0, 0, 0))]),
                    rot_ch(12, [(0, (0, 0, 14)), (0.10, (-4, 0, -22)), (0.22, (2, 0, 8)), (0.46, (0, 0, 0))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.08, (12, 0, 0)), (0.2, (-10, 0, 0)), (0.4, (0, 0, 0))]),
                    rot_ch(8, [(0, (0, 0, 0)), (0.12, (18, 0, 0)), (0.4, (0, 0, 0))]),
                ],
            },
            {
                "name": "defend",
                "channels": [
                    rot_ch(1, [(0, (0, 0, 0)), (0.3, (-8, 0, 0)), (0.55, (0, 0, 0))]),
                    rot_ch(3, [(0, (0, 0, 0)), (0.3, (0, 0, 12)), (0.55, (0, 0, 0))]),
                    rot_ch(4, [(0, (0, 0, 0)), (0.3, (0, 0, -12)), (0.55, (0, 0, 0))]),
                ],
            },
            {"name": "hurt", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (12, 0, 0)), (0.32, (0, 0, 0))])]},
            {
                "name": "death",
                "channels": [
                    rot_ch(1, [(0, (0, 0, 0)), (0.25, (0, 0, 18)), (0.6, (0, 0, 90))]),
                    rot_ch(3, [(0, (0, 0, 0)), (0.6, (0, 0, 48))]),
                    rot_ch(4, [(0, (0, 0, 0)), (0.6, (0, 0, -48))]),
                    rot_ch(5, [(0, (0, 0, 0)), (0.6, (0, 0, -42))]),
                    rot_ch(6, [(0, (0, 0, 0)), (0.6, (0, 0, 42))]),
                    rot_ch(9, [(0, (0, 0, 0)), (0.6, (0, 0, 38))]),
                    rot_ch(10, [(0, (0, 0, 0)), (0.6, (0, 0, -38))]),
                    rot_ch(11, [(0, (0, 0, 0)), (0.6, (0, 0, -32))]),
                    rot_ch(12, [(0, (0, 0, 0)), (0.6, (0, 0, 32))]),
                ],
            },
            {"name": "victory", "channels": [rot_ch(2, [(0, (0, 0, 0)), (0.4, (-16, 0, 0)), (0.9, (0, 0, 0))])]},
        ]
    if kind == "giant":
        # Same bone indices as human_bones, slower heavier motion.
        return [
            {
                "name": "idle",
                "channels": [
                    rot_ch(2, [(0, (0, 0, 0)), (1.1, (3, 0, 0)), (2.2, (0, 0, 0))]),
                    rot_ch(3, [(0, (0, 0, 0)), (1.1, (2, 4, 0)), (2.2, (0, 0, 0))]),
                    vec3_ch(2, "scale", [(0, (1, 1, 1)), (1.1, (1.03, 1.045, 1.03)), (2.2, (1, 1, 1))]),
                ],
            },
            {
                "name": "walk",
                "channels": [
                    rot_ch(7, [(0, (-18, 0, 0)), (0.7, (18, 0, 0)), (1.4, (-18, 0, 0))]),
                    rot_ch(8, [(0, (18, 0, 0)), (0.7, (-18, 0, 0)), (1.4, (18, 0, 0))]),
                    rot_ch(4, [(0, (12, 0, 6)), (0.7, (-12, 0, 6)), (1.4, (12, 0, 6))]),
                    rot_ch(5, [(0, (-12, 0, -6)), (0.7, (12, 0, -6)), (1.4, (-12, 0, -6))]),
                    rot_ch(1, [(0, (0, 0, 3)), (0.7, (0, 0, -3)), (1.4, (0, 0, 3))]),
                    vec3_ch(1, "translation", [
                        (0, (0.0, 0.42, 0.0)),
                        (0.35, (0.0, 0.46, 0.0)),
                        (0.7, (0.0, 0.42, 0.0)),
                        (1.05, (0.0, 0.46, 0.0)),
                        (1.4, (0.0, 0.42, 0.0)),
                    ]),
                ],
            },
            {
                "name": "run",
                "channels": [
                    rot_ch(7, [(0, (-28, 0, 0)), (0.4, (28, 0, 0)), (0.8, (-28, 0, 0))]),
                    rot_ch(8, [(0, (28, 0, 0)), (0.4, (-28, 0, 0)), (0.8, (28, 0, 0))]),
                    rot_ch(4, [(0, (18, 0, 8)), (0.4, (-18, 0, 8)), (0.8, (18, 0, 8))]),
                    rot_ch(5, [(0, (-18, 0, -8)), (0.4, (18, 0, -8)), (0.8, (-18, 0, -8))]),
                    rot_ch(2, [(0, (6, 0, 0)), (0.4, (2, 0, 0)), (0.8, (6, 0, 0))]),
                ],
            },
            {
                "name": "attack",
                "channels": [
                    rot_ch(5, [(0, (10, 0, -8)), (0.12, (48, 12, 8)), (0.28, (-100, 8, -18)), (0.55, (8, 0, -6))]),
                    rot_ch(6, [(0, (0, 0, 0)), (0.12, (16, 0, 0)), (0.28, (-36, 0, 0)), (0.55, (0, 0, 0))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.12, (-8, -6, 0)), (0.28, (14, 12, 0)), (0.55, (0, 0, 0))]),
                ],
            },
            {"name": "defend", "channels": [rot_ch(4, [(0, (8, 0, 10)), (0.3, (-20, 0, 28)), (0.7, (0, 0, 12))])]},
            {"name": "hurt", "channels": [rot_ch(2, [(0, (0, 0, 0)), (0.16, (-12, -8, 0)), (0.45, (0, 0, 0))])]},
            {
                "name": "death",
                "channels": [
                    rot_ch(2, [(0, (0, 0, 0)), (0.35, (0, 0, 28)), (0.9, (0, 0, 78))]),
                    rot_ch(7, [(0, (0, 0, 0)), (0.9, (16, 0, 8))]),
                    rot_ch(8, [(0, (0, 0, 0)), (0.9, (-10, 0, -6))]),
                ],
            },
            {"name": "victory", "channels": [rot_ch(5, [(0, (-8, 0, 0)), (0.5, (-150, 0, 8)), (1.2, (-130, 0, 0))])]},
        ]
    if kind == "dragon":
        # 1 spine, 2 head, 3 tail, 4 wing L, 5 wing R, 7 leg_l, 8 leg_r
        return [
            {
                "name": "idle",
                "channels": [
                    rot_ch(4, [(0, (0, 0, 8)), (0.9, (0, 0, -10)), (1.8, (0, 0, 8))]),
                    rot_ch(5, [(0, (0, 0, -8)), (0.9, (0, 0, 10)), (1.8, (0, 0, -8))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.9, (4, 6, 0)), (1.8, (0, 0, 0))]),
                    rot_ch(3, [(0, (0, 10, 0)), (0.9, (0, -10, 0)), (1.8, (0, 10, 0))]),
                ],
            },
            {
                "name": "walk",
                "channels": [
                    rot_ch(7, [(0, (-22, 0, 0)), (0.5, (22, 0, 0)), (1.0, (-22, 0, 0))]),
                    rot_ch(8, [(0, (22, 0, 0)), (0.5, (-22, 0, 0)), (1.0, (22, 0, 0))]),
                    rot_ch(4, [(0, (0, 0, 12)), (0.5, (0, 0, -8)), (1.0, (0, 0, 12))]),
                    rot_ch(5, [(0, (0, 0, -12)), (0.5, (0, 0, 8)), (1.0, (0, 0, -12))]),
                    rot_ch(1, [(0, (2, 0, 0)), (0.5, (0, 0, 0)), (1.0, (2, 0, 0))]),
                ],
            },
            {
                "name": "run",
                "channels": [
                    # Powerful repeated wing beats with a body lift and tail counter-swing.
                    rot_ch(4, [(0, (0, 0, 34)), (0.14, (0, 0, -30)), (0.28, (0, 0, 34)), (0.42, (0, 0, -30)), (0.56, (0, 0, 34))]),
                    rot_ch(5, [(0, (0, 0, -34)), (0.14, (0, 0, 30)), (0.28, (0, 0, -34)), (0.42, (0, 0, 30)), (0.56, (0, 0, -34))]),
                    rot_ch(1, [(0, (7, 0, 0)), (0.14, (-5, 0, 0)), (0.28, (7, 0, 0)), (0.42, (-5, 0, 0)), (0.56, (7, 0, 0))]),
                    rot_ch(3, [(0, (0, 14, 0)), (0.28, (0, -14, 0)), (0.56, (0, 14, 0))]),
                    rot_ch(2, [(0, (2, 0, 0)), (0.28, (-4, 5, 0)), (0.56, (2, 0, 0))]),
                    rot_ch(7, [(0, (-18, 0, 0)), (0.28, (18, 0, 0)), (0.56, (-18, 0, 0))]),
                    rot_ch(8, [(0, (18, 0, 0)), (0.28, (-18, 0, 0)), (0.56, (18, 0, 0))]),
                ],
            },
            {
                "name": "attack",
                "channels": [
                    # Fold the wings for a beat, then flare while the neck snaps forward.
                    rot_ch(4, [(0, (0, 0, 18)), (0.08, (0, 0, -28)), (0.2, (0, 0, 38)), (0.48, (0, 0, 0))]),
                    rot_ch(5, [(0, (0, 0, -18)), (0.08, (0, 0, 28)), (0.2, (0, 0, -38)), (0.48, (0, 0, 0))]),
                    rot_ch(2, [(0, (0, 0, 0)), (0.1, (-18, 0, 0)), (0.22, (28, 0, 0)), (0.48, (0, 0, 0))]),
                    rot_ch(1, [(0, (0, 0, 0)), (0.1, (-10, 0, 0)), (0.22, (14, 0, 0)), (0.48, (0, 0, 0))]),
                    rot_ch(3, [(0, (0, 0, 0)), (0.18, (0, 18, 0)), (0.48, (0, -8, 0))]),
                ],
            },
            {"name": "defend", "channels": [rot_ch(4, [(0, (0, 0, 0)), (0.2, (0, 0, 18)), (0.5, (0, 0, 0))])]},
            {"name": "hurt", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (-14, 0, 0)), (0.35, (0, 0, 0))])]},
            {"name": "death", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.7, (0, 0, 78))])]},
            {
                "name": "victory",
                "channels": [
                    rot_ch(4, [(0, (0, 0, 0)), (0.4, (0, 0, -28)), (1.0, (0, 0, 0))]),
                    rot_ch(5, [(0, (0, 0, 0)), (0.4, (0, 0, 28)), (1.0, (0, 0, 0))]),
                ],
            },
        ]
    return human_anims()


def _quad_leg(mesh: Mesh, bone: int, origin, front: bool, parent=1):
    x, y, z = origin
    knee = (x, y - 0.16, z + (0.10 if front else -0.10))
    paw = (x, y - 0.36, z + (0.02 if front else -0.06))
    mesh.capsule(origin, knee, 0.048, 0.038, 8, 5, bone, parent, 0.35, 0.85)
    mesh.capsule(knee, paw, 0.034, 0.024, 8, 5, bone, parent, 0.9, 1)
    mesh.ellipsoid((paw[0], paw[1] - 0.02, paw[2] + 0.03), 0.032, 0.018, 0.048, 6, 8, bone, parent, 1)


def _spider_leg(mesh: Mesh, bone: int, origin, side: float, fwd: float, reach: float, parent=1):
    x, y, z = origin
    mid = (x + side * reach * 0.52, y + 0.16, z + fwd * 0.22)
    foot = (x + side * reach, y - 0.30, z + fwd * 0.48)
    mesh.capsule(origin, mid, 0.038, 0.030, 8, 5, bone, parent, 0.55, 0.9)
    mesh.ellipsoid(mid, 0.046, 0.042, 0.044, 8, 10, bone, parent, 0.95)
    mesh.capsule(mid, foot, 0.026, 0.016, 8, 5, bone, parent, 0.95, 1)
    mesh.ellipsoid(foot, 0.030, 0.024, 0.030, 7, 9, bone, parent, 1.0)
    claw = (foot[0] + side * 0.055, foot[1] - 0.025, foot[2] + fwd * 0.08)
    mesh.capsule(foot, claw, 0.012, 0.005, 6, 4, bone, parent, 1.0, 1.0)


def monster_quad(kind: str):
    if kind == "wolf":
        bones = [
            {"name": "rig", "translation": [0, 0, 0], "parent": -1},
            {"name": "spine", "translation": [0, 0.42, 0], "parent": 0},
            {"name": "head", "translation": [0, 0.12, -0.55], "parent": 1},
            {"name": "weapon", "translation": [0, 0.08, 0.55], "parent": 1},
            {"name": "leg_l", "translation": [-0.12, -0.06, 0.28], "parent": 1},
            {"name": "leg_r", "translation": [0.12, -0.06, 0.28], "parent": 1},
            {"name": "arm_l", "translation": [-0.12, -0.06, -0.28], "parent": 1},
            {"name": "arm_r", "translation": [0.12, -0.06, -0.28], "parent": 1},
            {"name": "hips", "translation": [0, -0.06, 0], "parent": 1},
        ]
        fur = Mesh("wolf", (0.46, 0.36, 0.28), 0.02, 0.82, "fur")
        sx, sy, sz = _wp(bones, 1)
        pts = [
            (sx, sy + 0.06, sz - 0.48),
            (sx, sy + 0.12, sz - 0.18),
            (sx, sy + 0.10, sz + 0.12),
            (sx, sy + 0.06, sz + 0.38),
            (sx, sy + 0.04, sz + 0.52),
        ]
        fur.tube_points(pts, [0.12, 0.22, 0.24, 0.16, 0.10], 14, 1, -1, 1, 1)
        hx, hy, hz = _wp(bones, 2)
        fur.ellipsoid((hx, hy + 0.02, hz), 0.15, 0.13, 0.18, 10, 12, 2, 1, 0.75)
        for side in (-1, 1):
            fur.ellipsoid((sx + side * 0.14, sy + 0.10, sz - 0.16), 0.09, 0.10, 0.12, 8, 10, 1, -1, 1.0)
        fur.loft_rings(
            [
                (hx, hy - 0.02, hz - 0.10, 0.07, 0.08, 0.85, 0.2),
                (hx, hy - 0.03, hz - 0.24, 0.05, 0.07, 0.95, 0.55),
                (hx, hy - 0.05, hz - 0.38, 0.03, 0.04, 1.0, 1.0),
            ],
            10,
            2,
            1,
            True,
            True,
        )
        for sxear in (-1, 1):
            fur.loft_rings(
                [
                    (hx + sxear * 0.07, hy + 0.08, hz + 0.02, 0.028, 0.018, 0.9, 0.1),
                    (hx + sxear * 0.08, hy + 0.18, hz + 0.00, 0.018, 0.012, 1.0, 0.6),
                    (hx + sxear * 0.07, hy + 0.26, hz - 0.01, 0.006, 0.005, 1.0, 1.0),
                ],
                8,
                2,
                1,
                True,
                True,
            )
        mane = Mesh("mane", (0.28, 0.20, 0.16), 0.02, 0.78, "fur")
        mane.tube_points(
            [(sx, sy + 0.16, sz - 0.22), (hx, hy + 0.10, hz + 0.06), (hx, hy + 0.04, hz - 0.04)],
            [0.09, 0.08, 0.05],
            10,
            2,
            1,
            0.7,
            1,
        )
        belly = Mesh("belly", (0.78, 0.68, 0.54), 0.02, 0.8, "skin")
        belly.tube_points(
            [(sx, sy - 0.02, sz - 0.22), (sx, sy - 0.04, sz + 0.08), (sx, sy - 0.02, sz + 0.32)],
            [0.08, 0.11, 0.07],
            10,
            1,
            -1,
            1,
            1,
        )
        tx, ty, tz = _wp(bones, 3)
        tail = Mesh("tail", (0.40, 0.30, 0.22), 0.02, 0.82, "fur")
        tail.tube_points(
            [(tx, ty, tz), (tx, ty + 0.10, tz + 0.22), (tx, ty + 0.06, tz + 0.48), (tx, ty - 0.02, tz + 0.62)],
            [0.045, 0.038, 0.028, 0.016],
            10,
            3,
            1,
            0.6,
            1,
        )
        legs = Mesh("wleg", (0.38, 0.28, 0.22), 0.02, 0.82, "fur")
        for bi, front in ((4, False), (5, False), (6, True), (7, True)):
            _quad_leg(legs, bi, _wp(bones, bi), front)
        fangs = Mesh("weapon", (0.94, 0.92, 0.88), 0.05, 0.32, "white")
        fangs.capsule((hx - 0.028, hy - 0.05, hz - 0.34), (hx - 0.022, hy - 0.10, hz - 0.46), 0.014, 0.006, 6, 4, 2, 1, 1, 1)
        fangs.capsule((hx + 0.028, hy - 0.05, hz - 0.34), (hx + 0.022, hy - 0.10, hz - 0.46), 0.014, 0.006, 6, 4, 2, 1, 1, 1)
        nose = Mesh("nose", (0.12, 0.08, 0.07), 0.02, 0.7, "leather")
        nose.ellipsoid((hx, hy - 0.04, hz - 0.40), 0.022, 0.016, 0.018, 6, 8, 2, 1, 1)
        eyes = Mesh("iris", (0.86, 0.52, 0.12), 0.08, 0.28, "gem")
        eyes.ellipsoid((hx - 0.05, hy + 0.05, hz - 0.12), 0.018, 0.016, 0.014, 6, 8, 2, 1, 1)
        eyes.ellipsoid((hx + 0.05, hy + 0.05, hz - 0.12), 0.018, 0.016, 0.014, 6, 8, 2, 1, 1)
        claws = Mesh("claws", (0.86, 0.78, 0.62), 0.05, 0.38, "white")
        for bi, front in ((4, False), (5, False), (6, True), (7, True)):
            ox, oy, oz = _wp(bones, bi)
            foot_z = oz + (0.10 if front else -0.08)
            for s in (-1, 0, 1):
                claws.capsule((ox + s * 0.028, oy - 0.34, foot_z), (ox + s * 0.038, oy - 0.42, foot_z + (0.05 if front else -0.04)), 0.009, 0.004, 5, 3, bi, 1, 1, 1)
        return bones, [fur, mane, belly, tail, legs, fangs, nose, eyes, claws], ["spine", "head", "weapon", "leg_l", "leg_r", "arm_l", "arm_r", "hips"], monster_anims("wolf")

    if kind == "spider":
        bones = [
            {"name": "rig", "translation": [0, 0.34, 0], "parent": -1},
            {"name": "spine", "translation": [0, 0, 0], "parent": 0},
            {"name": "head", "translation": [0, 0.02, 0.22], "parent": 1},
            {"name": "leg_l", "translation": [-0.22, 0.02, 0.05], "parent": 1},
            {"name": "leg_r", "translation": [0.22, 0.02, 0.05], "parent": 1},
            {"name": "arm_l", "translation": [-0.22, 0.02, -0.12], "parent": 1},
            {"name": "arm_r", "translation": [0.22, 0.02, -0.12], "parent": 1},
            {"name": "hips", "translation": [0, 0, -0.1], "parent": 1},
            {"name": "weapon", "translation": [0, 0, 0.3], "parent": 2},
            # Keep indices 1-8 stable; add four independent limb roots.
            {"name": "leg_back_l", "translation": [-0.30, 0.02, -0.24], "parent": 1},
            {"name": "leg_back_r", "translation": [0.30, 0.02, -0.24], "parent": 1},
            {"name": "leg_front_l", "translation": [-0.30, 0.02, 0.22], "parent": 1},
            {"name": "leg_front_r", "translation": [0.30, 0.02, 0.22], "parent": 1},
        ]
        c = (0.42, 0.10, 0.10)
        abd = Mesh("abd", c, 0.08, 0.42, "scale")
        sx, sy, sz = _wp(bones, 1)
        abd.loft_rings(
            [
                (sx, sy + 0.02, sz - 0.02, 0.12, 0.10, 0.6, 0.0),
                (sx, sy + 0.04, sz - 0.18, 0.28, 0.24, 0.75, 0.35),
                (sx, sy + 0.02, sz - 0.38, 0.30, 0.28, 0.9, 0.7),
                (sx, sy - 0.02, sz - 0.52, 0.16, 0.14, 1.0, 1.0),
            ],
            12,
            1,
            -1,
            True,
            True,
        )
        mark = Mesh("mark", (0.18, 0.04, 0.04), 0.05, 0.4, "leather")
        mark.ellipsoid((sx, sy + 0.18, sz - 0.28), 0.08, 0.03, 0.14, 6, 8, 1, -1, 1)
        # Small paired dorsal markings break up the broad abdomen silhouette.
        for side in (-1, 1):
            for offset in (0.12, 0.25, 0.38):
                mark.ellipsoid(
                    (sx + side * (0.075 - offset * 0.06), sy + 0.205, sz - offset),
                    0.022, 0.010, 0.032, 5, 7, 1, -1, 1.0
                )
        hx, hy, hz = _wp(bones, 2)
        ceph = Mesh("ceph", (0.36, 0.10, 0.10), 0.08, 0.42, "scale")
        ceph.ellipsoid((hx, hy, hz), 0.16, 0.12, 0.18, 10, 12, 2, 1, 0.8)
        legs = Mesh("sleg", (0.32, 0.08, 0.08), 0.06, 0.48, "scale")
        # Eight limbs, eight independent joints: front, middle, and rear pairs.
        specs = [
            (3, -1.0, 0.85, 0.62), (4, 1.0, 0.85, 0.62),
            (5, -1.0, 0.25, 0.50), (6, 1.0, 0.25, 0.50),
            (9, -1.0, -0.20, 0.52), (10, 1.0, -0.20, 0.52),
            (11, -1.0, -0.75, 0.60), (12, 1.0, -0.75, 0.60),
        ]
        for bi, side, fwd, reach in specs:
            _spider_leg(legs, bi, _wp(bones, bi), side, fwd, reach)
        fangs = Mesh("weapon", (0.90, 0.84, 0.72), 0.08, 0.38, "white")
        fangs.capsule((hx - 0.045, hy - 0.02, hz + 0.12), (hx - 0.06, hy - 0.10, hz + 0.24), 0.016, 0.007, 6, 4, 2, 1, 1, 1)
        fangs.capsule((hx + 0.045, hy - 0.02, hz + 0.12), (hx + 0.06, hy - 0.10, hz + 0.24), 0.016, 0.007, 6, 4, 2, 1, 1, 1)
        palps = Mesh("palps", (0.38, 0.10, 0.10), 0.08, 0.42, "scale")
        palps.capsule((hx - 0.10, hy - 0.02, hz + 0.08), (hx - 0.16, hy - 0.12, hz + 0.18), 0.022, 0.012, 6, 4, 2, 1, 1, 1)
        palps.capsule((hx + 0.10, hy - 0.02, hz + 0.08), (hx + 0.16, hy - 0.12, hz + 0.18), 0.022, 0.012, 6, 4, 2, 1, 1, 1)
        eyes = Mesh("iris", (0.92, 0.18, 0.10), 0.1, 0.28, "gem")
        for ox, oy in ((-0.05, 0.04), (0.05, 0.04), (-0.08, 0.01), (0.08, 0.01), (0.0, 0.06), (-0.03, 0.02), (0.03, 0.02)):
            eyes.ellipsoid((hx + ox, hy + oy, hz + 0.12), 0.016, 0.014, 0.012, 5, 7, 2, 1, 1)
        return bones, [abd, mark, ceph, legs, fangs, palps, eyes], ["spine", "head", "leg_l", "leg_r", "arm_l", "arm_r", "hips", "weapon", "leg_back_l", "leg_back_r", "leg_front_l", "leg_front_r"], monster_anims("spider")

    if kind == "giant":
        bones = human_bones()
        rock = (0.62, 0.48, 0.36)
        torso = Mesh("gtorso", rock, 0.06, 0.68, "scale")
        sx, sy, sz = _wp(bones, 2)
        torso.loft_rings(
            [
                (sx, sy - 0.34, sz, 0.30, 0.22, 0.4, 0.0),
                (sx, sy - 0.12, sz + 0.02, 0.34, 0.26, 0.55, 0.25),
                (sx, sy + 0.10, sz + 0.04, 0.42, 0.30, 0.75, 0.55),
                (sx, sy + 0.26, sz + 0.02, 0.46, 0.28, 0.9, 0.78),
                (sx, sy + 0.38, sz, 0.22, 0.18, 1.0, 1.0),
            ],
            14,
            2,
            1,
            True,
            True,
        )
        hips_m = Mesh("ghips", (0.52, 0.40, 0.30), 0.05, 0.72, "leather")
        hxh, hyh, hzh = _wp(bones, 1)
        hips_m.loft_rings(
            [
                (hxh, hyh - 0.10, hzh, 0.30, 0.22, 0.5, 0.0),
                (hxh, hyh + 0.16, hzh, 0.34, 0.24, 0.7, 1.0),
            ],
            12,
            1,
            0,
            True,
            True,
        )
        cloth = Mesh("gcloth", (0.28, 0.16, 0.10), 0.02, 0.78, "cloth")
        cloth.loft_rings(
            [
                (hxh, hyh - 0.02, hzh + 0.04, 0.26, 0.18, 0.6, 0.0),
                (hxh, hyh - 0.22, hzh + 0.06, 0.22, 0.16, 0.9, 0.6),
                (hxh, hyh - 0.38, hzh + 0.04, 0.16, 0.12, 1.0, 1.0),
            ],
            10,
            1,
            0,
            True,
            True,
        )
        hx, hy, hz = _wp(bones, 3)
        neck = Mesh("gneck", rock, 0.05, 0.7, "skin")
        neck.capsule((sx, sy + 0.36, sz), (hx, hy + 0.04, hz), 0.12, 0.10, 10, 5, 3, 2, 0.5, 0.9)
        head = Mesh("ghead", (0.72, 0.54, 0.42), 0.04, 0.62, "skin")
        head.ellipsoid((hx, hy + 0.22, hz + 0.04), 0.20, 0.24, 0.18, 10, 12, 3, 2, 0.9)
        head.ellipsoid((hx, hy + 0.16, hz + 0.16), 0.06, 0.05, 0.08, 6, 8, 3, 2, 1.0)
        for side in (-1, 1):
            head.ellipsoid((hx + side * 0.20, hy + 0.20, hz), 0.03, 0.06, 0.04, 5, 7, 3, 2, 1.0)
            torso.ellipsoid((sx + side * 0.38, sy + 0.18, sz + 0.04), 0.14, 0.16, 0.12, 8, 10, 2, 1, 0.9)
        brow = Mesh("brow", (0.22, 0.12, 0.08), 0.02, 0.78, "fur")
        brow.capsule((hx - 0.12, hy + 0.32, hz + 0.16), (hx + 0.12, hy + 0.32, hz + 0.16), 0.03, 0.03, 8, 3, 3, 2, 1, 1)
        hair = Mesh("ghair", (0.18, 0.10, 0.07), 0.02, 0.8, "fur")
        hair.ellipsoid((hx, hy + 0.34, hz - 0.02), 0.18, 0.10, 0.16, 8, 10, 3, 2, 1)
        eyes = Mesh("iris", (0.72, 0.16, 0.08), 0.08, 0.32, "gem")
        eyes.ellipsoid((hx - 0.07, hy + 0.24, hz + 0.16), 0.032, 0.024, 0.024, 6, 8, 3, 2, 1)
        eyes.ellipsoid((hx + 0.07, hy + 0.24, hz + 0.16), 0.032, 0.024, 0.024, 6, 8, 3, 2, 1)
        tusks = Mesh("gtusk", (0.92, 0.88, 0.80), 0.05, 0.35, "white")
        tusks.capsule((hx - 0.06, hy + 0.10, hz + 0.12), (hx - 0.08, hy + 0.00, hz + 0.20), 0.018, 0.008, 6, 4, 3, 2, 1, 1)
        tusks.capsule((hx + 0.06, hy + 0.10, hz + 0.12), (hx + 0.08, hy + 0.00, hz + 0.20), 0.018, 0.008, 6, 4, 3, 2, 1, 1)
        legs = Mesh("gleg", rock, 0.06, 0.7, "scale")
        for bi in (7, 8):
            x, y, z = _wp(bones, bi)
            knee = (x * 1.35, y - 0.28, z + 0.04)
            foot = (x * 1.35, y - 0.58, z + 0.06)
            legs.capsule((x * 1.35, y + 0.02, z), knee, 0.14, 0.11, 10, 6, bi, 1, 0.35, 0.8)
            legs.capsule(knee, foot, 0.10, 0.08, 10, 6, bi, 1, 0.9, 1)
            legs.ellipsoid((foot[0], foot[1] - 0.02, foot[2] + 0.06), 0.10, 0.05, 0.14, 6, 8, bi, 1, 1)
        arms = Mesh("garm", rock, 0.06, 0.7, "scale")
        for bi in (4, 5):
            x, y, z = _wp(bones, bi)
            elbow = (x * 1.55, y - 0.32, z)
            hand = (x * 1.55, y - 0.62, z + 0.04)
            arms.capsule((x * 1.55, y + 0.08, z), elbow, 0.13, 0.11, 10, 6, bi, 2, 0.4, 0.85)
            arms.capsule(elbow, hand, 0.10, 0.08, 10, 6, bi, 2, 0.9, 1)
            arms.ellipsoid(hand, 0.09, 0.08, 0.10, 6, 8, bi, 2, 1)
        wx, wy, wz = _wp(bones, 6)
        club = Mesh("club", (0.42, 0.28, 0.16), 0.04, 0.72, "wood")
        club.capsule((wx, wy, wz), (wx, wy - 0.05, wz + 0.85), 0.06, 0.14, 10, 6, 6, 5, 0.85, 1)
        iron = Mesh("giron", (0.48, 0.46, 0.42), 0.55, 0.38, "steel")
        iron.ellipsoid((wx, wy - 0.06, wz + 0.92), 0.16, 0.14, 0.16, 8, 10, 6, 5, 1)
        iron.torus((wx, wy - 0.04, wz + 0.62), (0, 0, 1), 0.10, 0.02, 10, 6, 6)
        bands = Mesh("gbands", (0.48, 0.46, 0.42), 0.55, 0.38, "steel")
        for bi in (4, 5):
            x, y, z = _wp(bones, bi)
            bands.torus((x * 1.55, y - 0.18, z), (0, 1, 0), 0.12, 0.016, 10, 5, bi, 2)
        return bones, [torso, hips_m, cloth, neck, head, brow, hair, eyes, tusks, legs, arms, club, iron, bands], JOINTS_HUMAN, monster_anims("giant")

    bones = [
        {"name": "rig", "translation": [0, 0.7, 0], "parent": -1},
        {"name": "spine", "translation": [0, 0.25, 0], "parent": 0},
        {"name": "head", "translation": [0, 0.35, -1.2], "parent": 1},
        {"name": "weapon", "translation": [0, -0.05, 0.9], "parent": 1},
        {"name": "arm_l", "translation": [-0.4, 0.25, 0.05], "parent": 1},
        {"name": "arm_r", "translation": [0.4, 0.25, 0.05], "parent": 1},
        {"name": "hips", "translation": [0, -0.1, 0], "parent": 1},
        {"name": "leg_l", "translation": [-0.28, -0.4, 0.35], "parent": 1},
        {"name": "leg_r", "translation": [0.28, -0.4, 0.35], "parent": 1},
    ]
    sc = (0.72, 0.16, 0.10)
    body = Mesh("dbody", sc, 0.18, 0.42, "scale")
    sx, sy, sz = _wp(bones, 1)
    pts = [(sx, sy + 0.04, sz + z) for z in (-0.85, -0.35, 0.15, 0.55, 0.85)]
    body.tube_points(pts, [0.16, 0.28, 0.32, 0.22, 0.12], 14, 1, -1, 1, 1)
    belly = Mesh("dbelly", (0.86, 0.58, 0.22), 0.08, 0.48, "gold")
    belly.tube_points(
        [(sx, sy - 0.06, sz - 0.35), (sx, sy - 0.10, sz + 0.10), (sx, sy - 0.06, sz + 0.45)],
        [0.12, 0.16, 0.10],
        10,
        1,
        -1,
        1,
        1,
    )
    hx, hy, hz = _wp(bones, 2)
    body.tube_points(
        [(sx, sy + 0.12, sz - 0.82), (hx, hy + 0.02, hz + 0.28), (hx, hy, hz)],
        [0.12, 0.11, 0.14],
        10,
        2,
        1,
        0.65,
        1,
    )
    body.ellipsoid((hx, hy, hz - 0.08), 0.16, 0.14, 0.22, 10, 12, 2, 1, 0.75)
    body.loft_rings(
        [
            (hx, hy - 0.02, hz - 0.18, 0.08, 0.10, 0.85, 0.2),
            (hx, hy - 0.04, hz - 0.38, 0.05, 0.08, 0.95, 0.7),
            (hx, hy - 0.06, hz - 0.52, 0.03, 0.04, 1.0, 1.0),
        ],
        10,
        2,
        1,
        True,
        True,
    )
    jaw = Mesh("djaw", sc, 0.16, 0.46, "scale")
    jaw.loft_rings(
        [
            (hx, hy - 0.08, hz - 0.12, 0.10, 0.06, 0.85, 0.0),
            (hx, hy - 0.14, hz - 0.32, 0.07, 0.05, 0.95, 0.55),
            (hx, hy - 0.16, hz - 0.48, 0.04, 0.03, 1.0, 1.0),
        ],
        10, 2, 1, True, True,
    )
    horns = Mesh("dhorn", (0.92, 0.84, 0.70), 0.08, 0.34, "white")
    for sxh in (-1, 1):
        body.capsule((hx + sxh * 0.06, hy + 0.12, hz - 0.04), (hx + sxh * 0.10, hy + 0.32, hz - 0.12), 0.028, 0.010, 6, 4, 2, 1, 1, 1)
        horns.capsule((hx + sxh * 0.08, hy + 0.16, hz - 0.02), (hx + sxh * 0.16, hy + 0.48, hz - 0.22), 0.032, 0.010, 7, 4, 2, 1, 1, 1)
    spines = Mesh("dspine", sc, 0.16, 0.46, "scale")
    for i, zoff in enumerate((-0.35, 0.0, 0.35, 0.65)):
        spines.capsule((sx, sy + 0.22, sz + zoff), (sx, sy + 0.42 + 0.04 * i, sz + zoff - 0.04), 0.028, 0.010, 6, 3, 1, -1, 1, 1)
    fangs = Mesh("weapon", (0.94, 0.90, 0.82), 0.05, 0.32, "white")
    fangs.capsule((hx - 0.045, hy - 0.06, hz - 0.42), (hx - 0.03, hy - 0.14, hz - 0.58), 0.018, 0.008, 6, 4, 2, 1, 1, 1)
    fangs.capsule((hx + 0.045, hy - 0.06, hz - 0.42), (hx + 0.03, hy - 0.14, hz - 0.58), 0.018, 0.008, 6, 4, 2, 1, 1, 1)
    eyes = Mesh("iris", (0.95, 0.78, 0.12), 0.1, 0.26, "gem")
    eyes.ellipsoid((hx - 0.07, hy + 0.05, hz - 0.20), 0.032, 0.024, 0.022, 6, 8, 2, 1, 1)
    eyes.ellipsoid((hx + 0.07, hy + 0.05, hz - 0.20), 0.032, 0.024, 0.022, 6, 8, 2, 1, 1)
    wing = Mesh("wing", (0.55, 0.12, 0.08), 0.04, 0.52, "scale")
    bone_w = Mesh("wbone", (0.78, 0.22, 0.12), 0.08, 0.45, "scale")
    for bi, side in ((4, -1), (5, 1)):
        x, y, z = _wp(bones, bi)
        bone_w.capsule((x, y, z), (x + side * 1.15, y + 0.22, z - 0.18), 0.055, 0.022, 8, 5, bi, 1, 0.55, 1)
        bone_w.capsule((x + side * 0.55, y + 0.10, z - 0.08), (x + side * 0.72, y - 0.22, z - 0.28), 0.03, 0.012, 6, 4, bi, 1, 0.8, 1)
        bone_w.capsule((x + side * 1.10, y + 0.20, z - 0.16), (x + side * 1.28, y + 0.08, z - 0.08), 0.016, 0.008, 6, 3, bi, 1, 1, 1)
        wing.loft_rings(
            [
                (x, y - 0.02, z, 0.04, 0.10, 0.6, 0.0),
                (x + side * 0.45, y + 0.06, z - 0.08, 0.03, 0.42, 0.8, 0.4),
                (x + side * 0.90, y + 0.14, z - 0.16, 0.02, 0.36, 0.95, 0.75),
                (x + side * 1.18, y + 0.18, z - 0.22, 0.01, 0.16, 1.0, 1.0),
            ],
            10,
            bi,
            1,
            True,
            True,
        )
    tx, ty, tz = _wp(bones, 3)
    tail = Mesh("dtail", sc, 0.16, 0.46, "scale")
    tail.tube_points(
        [(tx, ty + 0.04, tz - 0.18), (tx, ty, tz + 0.22), (tx, ty - 0.08, tz + 0.72), (tx, ty - 0.02, tz + 1.18)],
        [0.14, 0.09, 0.05, 0.02],
        10,
        3,
        1,
        0.65,
        1,
    )
    barb = Mesh("dbarb", (0.82, 0.18, 0.10), 0.08, 0.4, "scale")
    barb.loft_rings(
        [
            (tx, ty - 0.02, tz + 1.12, 0.02, 0.04, 0.9, 0.0),
            (tx, ty + 0.06, tz + 1.22, 0.01, 0.08, 1.0, 1.0),
        ],
        8,
        3,
        1,
        True,
        True,
    )
    legs = Mesh("dleg", sc, 0.14, 0.5, "scale")
    for bi in (7, 8):
        x, y, z = _wp(bones, bi)
        knee = (x, y - 0.22, z + 0.06)
        foot = (x, y - 0.46, z + 0.04)
        legs.capsule((x, y, z), knee, 0.08, 0.06, 8, 5, bi, 1, 0.4, 0.85)
        legs.capsule(knee, foot, 0.055, 0.04, 8, 5, bi, 1, 0.9, 1)
        legs.ellipsoid((foot[0], foot[1] - 0.02, foot[2] + 0.05), 0.05, 0.03, 0.08, 6, 8, bi, 1, 1)
        for s in (-1, 0, 1):
            legs.capsule((foot[0] + s * 0.03, foot[1] - 0.02, foot[2] + 0.06), (foot[0] + s * 0.04, foot[1] - 0.06, foot[2] + 0.14), 0.012, 0.006, 5, 3, bi, 1, 1, 1)
    return bones, [body, belly, jaw, wing, bone_w, tail, barb, legs, fangs, eyes, horns, spines], ["spine", "head", "weapon", "arm_l", "arm_r", "hips", "leg_l", "leg_r"], monster_anims("dragon")


def beam(mesh: Mesh, a, b, r, bone=1):
    mesh.capsule(a, b, r, r, 8, 4, bone, -1, 1, 1)


def wheel(mesh_wood: Mesh, mesh_iron: Mesh, c, axis, radius, bone=1):
    mesh_iron.torus(c, axis, radius, 0.03, 16, 8, bone)
    mesh_wood.ellipsoid(c, 0.05, 0.05, 0.05, 6, 8, bone)
    _ax, b1, b2 = basis_from(axis)
    for i in range(8):
        a = i / 8 * math.tau
        end = vadd(c, vadd(vmul(b1, math.cos(a) * radius), vmul(b2, math.sin(a) * radius)))
        beam(mesh_wood, c, end, 0.018, bone)


def siege_catapult():
    bones = [{"name": "rig", "translation": [0, 0, 0], "parent": -1}, {"name": "base", "translation": [0, 0, 0], "parent": 0}]
    wood = Mesh("wood", (0.55, 0.36, 0.18), 0.02, 0.68, "wood")
    iron = Mesh("iron", (0.48, 0.50, 0.54), 0.78, 0.32, "steel")
    rope = Mesh("rope", (0.62, 0.52, 0.34), 0.0, 0.8, "leather")
    B = 1
    # chassis rails (square timber)
    wood.beam_rect((-0.48, 0.20, -0.62), (-0.48, 0.20, 0.62), 0.09, 0.11, B)
    wood.beam_rect((0.48, 0.20, -0.62), (0.48, 0.20, 0.62), 0.09, 0.11, B)
    wood.beam_rect((-0.48, 0.20, -0.62), (0.48, 0.20, -0.62), 0.08, 0.10, B)
    wood.beam_rect((-0.48, 0.20, 0.62), (0.48, 0.20, 0.62), 0.08, 0.10, B)
    wood.beam_rect((-0.48, 0.20, 0.12), (0.48, 0.20, 0.12), 0.07, 0.09, B)
    # A-frames
    wood.beam_rect((-0.48, 0.20, 0.18), (-0.48, 0.92, -0.08), 0.08, 0.08, B)
    wood.beam_rect((-0.48, 0.20, -0.28), (-0.48, 0.92, -0.08), 0.08, 0.08, B)
    wood.beam_rect((0.48, 0.20, 0.18), (0.48, 0.92, -0.08), 0.08, 0.08, B)
    wood.beam_rect((0.48, 0.20, -0.28), (0.48, 0.92, -0.08), 0.08, 0.08, B)
    wood.beam_rect((-0.52, 0.92, -0.08), (0.52, 0.92, -0.08), 0.10, 0.10, B)
    wood.beam_rect((-0.48, 0.20, -0.50), (-0.48, 0.55, 0.05), 0.06, 0.06, B)
    wood.beam_rect((0.48, 0.20, -0.50), (0.48, 0.55, 0.05), 0.06, 0.06, B)
    # throwing arm + spoon
    wood.beam_rect((0, 0.92, -0.08), (0, 1.28, 0.62), 0.09, 0.09, B)
    wood.loft_rings(
        [
            (0, 1.22, 0.58, 0.05, 0.04, 1, 0.2),
            (0, 1.30, 0.72, 0.12, 0.08, 1, 0.6),
            (0, 1.34, 0.82, 0.08, 0.05, 1, 1.0),
        ],
        12,
        B,
        -1,
        True,
        True,
    )
    # winch + crank
    wood.capsule((-0.40, 0.38, 0.38), (0.40, 0.38, 0.38), 0.045, 0.045, 12, 4, B)
    iron.torus((0.42, 0.38, 0.38), (1, 0, 0), 0.07, 0.012, 12, 6, B)
    wood.beam_rect((0.42, 0.38, 0.38), (0.42, 0.55, 0.52), 0.03, 0.03, B)
    rope.capsule((0, 0.38, 0.38), (0, 0.92, 0.22), 0.014, 0.014, 8, 5, B)
    rope.capsule((0, 0.92, 0.22), (0, 1.22, 0.62), 0.014, 0.014, 8, 5, B)
    # metal bands
    for pos in [(-0.48, 0.20, -0.62), (0.48, 0.20, 0.62), (0, 0.92, -0.08)]:
        iron.torus(pos, (0, 1, 0), 0.07, 0.012, 10, 6, B)
    iron.torus((0, 0.92, -0.08), (1, 0, 0), 0.08, 0.016, 12, 6, B)
    wood.beam_rect((-0.48, 0.55, -0.20), (0.48, 0.55, -0.20), 0.05, 0.05, B)
    wood.beam_rect((-0.48, 0.38, 0.38), (-0.48, 0.20, -0.28), 0.04, 0.04, B)
    stone = Mesh("stone", (0.48, 0.46, 0.42), 0.04, 0.88, "iron")
    stone.ellipsoid((0, 1.30, 0.76), 0.09, 0.085, 0.09, 8, 10, B)
    for x in (-0.62, 0.62):
        for z in (-0.52, 0.52):
            wheel(wood, iron, (x, 0.24, z), (1, 0, 0), 0.24)
            iron.capsule((x - 0.08, 0.24, z), (x + 0.08, 0.24, z), 0.03, 0.03, 8, 3, B)
    return bones, [wood, iron, rope, stone], ["base"]


def siege_ballista():
    bones = [{"name": "rig", "translation": [0, 0, 0], "parent": -1}, {"name": "base", "translation": [0, 0, 0], "parent": 0}]
    wood = Mesh("wood", (0.48, 0.32, 0.16), 0.02, 0.72, "wood")
    iron = Mesh("iron", (0.5, 0.5, 0.54), 0.7, 0.32, "steel")
    rope = Mesh("rope", (0.6, 0.52, 0.36), 0.0, 0.8, "leather")
    beam(wood, (0, 0.28, -0.5), (0, 0.28, 0.7), 0.05)
    beam(wood, (-0.55, 0.42, 0.15), (0.55, 0.42, 0.15), 0.04)
    wood.capsule((-0.55, 0.42, 0.15), (-0.85, 0.55, -0.15), 0.035, 0.025, 8, 5, 1)
    wood.capsule((0.55, 0.42, 0.15), (0.85, 0.55, -0.15), 0.035, 0.025, 8, 5, 1)
    rope.capsule((-0.55, 0.42, 0.15), (-0.2, 0.42, 0.45), 0.012, 0.012, 6, 4, 1)
    rope.capsule((0.55, 0.42, 0.15), (0.2, 0.42, 0.45), 0.012, 0.012, 6, 4, 1)
    iron.capsule((0, 0.32, 0.55), (0, 0.32, 1.05), 0.02, 0.012, 8, 5, 1)
    bolt = Mesh("bolt", (0.42, 0.28, 0.14), 0.04, 0.7, "wood")
    bolt.capsule((0, 0.36, 0.20), (0, 0.36, 0.95), 0.016, 0.012, 8, 5, 1)
    iron.loft_rings(
        [
            (0, 0.36, 0.95, 0.012, 0.012, 1, 0.2),
            (0, 0.36, 1.08, 0.022, 0.014, 1, 0.7),
            (0, 0.36, 1.16, 0.004, 0.004, 1, 1.0),
        ],
        8, 1, -1, True, True,
    )
    wood.beam_rect((-0.12, 0.34, -0.15), (0.12, 0.34, 0.55), 0.10, 0.06, 1)
    iron.torus((0, 0.42, 0.15), (0, 0, 1), 0.06, 0.012, 10, 5, 1)
    for x in (-0.4, 0.4):
        for z in (-0.35, 0.45):
            wheel(wood, iron, (x, 0.18, z), (1, 0, 0), 0.18)
    return bones, [wood, iron, rope, bolt], ["base"]


def siege_ram():
    bones = [{"name": "rig", "translation": [0, 0, 0], "parent": -1}, {"name": "base", "translation": [0, 0, 0], "parent": 0}]
    wood = Mesh("wood", (0.5, 0.33, 0.17), 0.02, 0.74, "wood")
    iron = Mesh("iron", (0.42, 0.43, 0.46), 0.72, 0.34, "steel")
    # shed frame
    for x in (-0.45, 0.45):
        beam(wood, (x, 0.15, -0.7), (x, 0.15, 0.7), 0.04)
        beam(wood, (x, 0.15, -0.7), (x, 0.85, -0.15), 0.04)
        beam(wood, (x, 0.15, 0.7), (x, 0.85, 0.15), 0.04)
    beam(wood, (-0.45, 0.85, -0.15), (0.45, 0.85, -0.15), 0.04)
    beam(wood, (-0.45, 0.85, 0.15), (0.45, 0.85, 0.15), 0.04)
    # roof planks as thin capsules
    for i in range(6):
        z = -0.55 + i * 0.22
        beam(wood, (-0.5, 0.72 + abs(z) * 0.15, z), (0.5, 0.72 + abs(z) * 0.15, z), 0.03)
    # log
    wood.capsule((0, 0.42, -0.85), (0, 0.42, 0.95), 0.09, 0.09, 12, 8, 1)
    iron.ellipsoid((0, 0.42, 1.05), 0.12, 0.12, 0.10, 8, 10, 1)
    iron.torus((0, 0.42, 0.7), (0, 0, 1), 0.10, 0.02, 12, 6, 1)
    for a in range(6):
        ang = a / 6 * math.tau
        iron.capsule((0.04 * math.cos(ang), 0.42 + 0.04 * math.sin(ang), 1.08), (0.10 * math.cos(ang), 0.42 + 0.10 * math.sin(ang), 1.18), 0.012, 0.006, 5, 3, 1)
    hide = Mesh("hide", (0.28, 0.22, 0.16), 0.04, 0.78, "leather")
    for i in range(5):
        z = -0.5 + i * 0.24
        hide.beam_rect((-0.48, 0.78 + abs(z) * 0.12, z), (0.48, 0.78 + abs(z) * 0.12, z), 0.04, 0.018, 1)
    rope = Mesh("rope", (0.60, 0.50, 0.34), 0.0, 0.82, "leather")
    rope.capsule((-0.2, 0.78, -0.2), (-0.2, 0.42, 0.2), 0.012, 0.012, 6, 4, 1)
    rope.capsule((0.2, 0.78, -0.2), (0.2, 0.42, 0.2), 0.012, 0.012, 6, 4, 1)
    for x in (-0.55, 0.55):
        for z in (-0.55, 0.55):
            wheel(wood, iron, (x, 0.2, z), (1, 0, 0), 0.2)
    return bones, [wood, iron, hide, rope], ["base"]


def siege_trebuchet():
    bones = [{"name": "rig", "translation": [0, 0, 0], "parent": -1}, {"name": "base", "translation": [0, 0, 0], "parent": 0}]
    wood = Mesh("wood", (0.46, 0.30, 0.15), 0.02, 0.74, "wood")
    iron = Mesh("iron", (0.48, 0.48, 0.52), 0.7, 0.35, "steel")
    rope = Mesh("rope", (0.6, 0.5, 0.35), 0.0, 0.82, "leather")
    beam(wood, (-0.5, 0.12, -0.4), (-0.5, 1.35, 0.0), 0.05)
    beam(wood, (0.5, 0.12, -0.4), (0.5, 1.35, 0.0), 0.05)
    beam(wood, (-0.5, 0.12, 0.5), (-0.5, 1.35, 0.0), 0.05)
    beam(wood, (0.5, 0.12, 0.5), (0.5, 1.35, 0.0), 0.05)
    beam(wood, (-0.5, 1.35, 0.0), (0.5, 1.35, 0.0), 0.055)
    beam(wood, (0, 1.35, 0.0), (0, 1.55, -0.85), 0.045)
    beam(wood, (0, 1.35, 0.0), (0, 0.55, 0.95), 0.05)
    wood.ellipsoid((0, 0.42, 1.05), 0.16, 0.16, 0.16, 8, 10, 1)
    iron.torus((0, 0.42, 1.05), (0, 1, 0), 0.17, 0.02, 12, 6, 1)
    rope.capsule((0, 1.55, -0.85), (0, 0.7, -1.05), 0.012, 0.012, 6, 5, 1)
    wood.ellipsoid((0, 0.55, -1.12), 0.08, 0.05, 0.10, 6, 8, 1)
    sling = Mesh("sling", (0.42, 0.28, 0.16), 0.04, 0.78, "leather")
    sling.loft_rings(
        [
            (0, 0.62, -1.00, 0.05, 0.03, 1, 0.2),
            (0, 0.48, -1.14, 0.08, 0.05, 1, 0.7),
            (0, 0.40, -1.22, 0.04, 0.03, 1, 1.0),
        ],
        8, 1, -1, True, True,
    )
    wood.beam_rect((-0.5, 0.18, -0.4), (0.5, 0.18, 0.5), 0.06, 0.06, 1)
    for x in (-0.6, 0.6):
        for z in (-0.45, 0.45):
            wheel(wood, iron, (x, 0.2, z), (1, 0, 0), 0.2)
    return bones, [wood, iron, rope, sling], ["base"]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    atlas_hi = build_atlas(1024)
    atlas = build_atlas(512)
    normal_atlas = build_normal_atlas(512)
    ATLAS_PATH.write_bytes(atlas_hi)
    NORMAL_ATLAS_PATH.write_bytes(normal_atlas)
    SHARED_ATLAS_PATH.write_bytes(atlas)
    print("atlas", ATLAS_PATH, len(atlas_hi), "normal", NORMAL_ATLAS_PATH, len(normal_atlas),
          "shared", SHARED_ATLAS_PATH, len(atlas), "glb_embed", len(atlas))
    for name, kit in KITS.items():
        bones = human_bones()
        meshes = build_human_meshes(kit, bones)
        write_skinned_glb(OUT / f"{name}.glb", bones, meshes, human_anims(), JOINTS_HUMAN, atlas, normal_atlas)
        print("skinned", name, "prims", len(meshes), "verts", sum(len(m.pos) // 3 for m in meshes))
    rider_kit = dict(KITS["swordsman"], helm="nasal", shield="round", weapon="spear", tabard=False)
    knight_kit = dict(KITS["swordsman"], helm="great", weapon="lance", shield="heater", tabard=True)
    faris_kit = dict(KITS["hero_malik"], armor=(0.62, 0.12, 0.12), cloth=(0.48, 0.06, 0.08), metal=(0.94, 0.68, 0.22), cape_c=(0.58, 0.06, 0.08), helm="turban", weapon="scimitar", shield=None, cape=True, beard=False, hair="short")
    for fname, heavy, kit in (("rider.glb", False, rider_kit), ("knight.glb", True, knight_kit), ("hero_faris.glb", True, faris_kit)):
        bones, meshes, joints = horse_meshes(heavy, kit)
        write_skinned_glb(OUT / fname, bones, meshes, horse_anims(True), joints, atlas, normal_atlas)
        print("skinned", fname, "verts", sum(len(m.pos) // 3 for m in meshes))
    for kind in ("wolf", "spider", "giant", "dragon"):
        bones, meshes, joints, anims = monster_quad(kind)
        write_skinned_glb(OUT / f"{kind}.glb", bones, meshes, anims, joints, atlas, normal_atlas)
        print("skinned", kind, "verts", sum(len(m.pos) // 3 for m in meshes))
    siege_idle = [
        {
            "name": "idle",
            "channels": [rot_ch(1, [(0, (0, 0, 0)), (1.2, (1.5, 0, 0)), (2.4, (0, 0, 0))])],
        }
    ]
    for name, builder in (
        ("catapult", siege_catapult),
        ("ballista", siege_ballista),
        ("ram", siege_ram),
        ("trebuchet", siege_trebuchet),
    ):
        bones, meshes, joints = builder()
        write_skinned_glb(OUT / f"{name}.glb", bones, meshes, siege_idle, joints, atlas, normal_atlas)
        print("siege", name, "verts", sum(len(m.pos) // 3 for m in meshes))


if __name__ == "__main__":
    main()
