#!/usr/bin/env python3
"""Original Malek Wars organic skinned GLBs (anatomical lofts + atlas, not box kits)."""
from __future__ import annotations

import math
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from malek_geom import (  # noqa: E402
    Mesh,
    basis_from,
    build_atlas,
    q_from_euler,
    vadd,
    vmul,
    world_pos,
    write_skinned_glb,
)

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "models" / "malek"
PREV = ROOT / "preview" / "models" / "malek"
ATLAS_PATH = OUT / "atlas.png"


def human_bones():
    return [
        {"name": "rig", "translation": [0, 0, 0], "parent": -1},
        {"name": "hips", "translation": [0, 0.42, 0], "parent": 0},
        {"name": "spine", "translation": [0, 0.36, 0], "parent": 1},
        {"name": "head", "translation": [0, 0.36, 0], "parent": 2},
        {"name": "arm_l", "translation": [-0.30, 0.14, 0], "parent": 2},
        {"name": "arm_r", "translation": [0.30, 0.14, 0], "parent": 2},
        {"name": "weapon", "translation": [0.0, -0.32, 0.08], "parent": 5},
        {"name": "leg_l", "translation": [-0.13, 0.0, 0], "parent": 1},
        {"name": "leg_r", "translation": [0.13, 0.0, 0], "parent": 1},
    ]


JOINTS_HUMAN = ["hips", "spine", "head", "arm_l", "arm_r", "weapon", "leg_l", "leg_r"]
H, S, HD, AL, AR, WP, LL, LR = 1, 2, 3, 4, 5, 6, 7, 8
SEG = 16


def _wp(bones, idx):
    return world_pos(bones, idx)


def rot_ch(node, keys):
    times = [k[0] for k in keys]
    values = []
    for k in keys:
        values.extend(q_from_euler(*k[1]))
    return {"node": node, "path": "rotation", "times": times, "values": values}


def human_anims():
    return [
        {
            "name": "idle",
            "channels": [
                rot_ch(4, [(0, (8, 0, 6)), (0.8, (4, 0, 8)), (1.6, (8, 0, 6))]),
                rot_ch(5, [(0, (6, 0, -6)), (0.8, (10, 0, -4)), (1.6, (6, 0, -6))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.8, (3, 6, 0)), (1.6, (0, 0, 0))]),
                rot_ch(2, [(0, (0, 0, 0)), (0.8, (2, 0, 0)), (1.6, (0, 0, 0))]),
            ],
        },
        {
            "name": "walk",
            "channels": [
                rot_ch(7, [(0, (-28, 0, 0)), (0.5, (28, 0, 0)), (1.0, (-28, 0, 0))]),
                rot_ch(8, [(0, (28, 0, 0)), (0.5, (-28, 0, 0)), (1.0, (28, 0, 0))]),
                rot_ch(4, [(0, (20, 0, 8)), (0.5, (-20, 0, 8)), (1.0, (20, 0, 8))]),
                rot_ch(5, [(0, (-20, 0, -8)), (0.5, (20, 0, -8)), (1.0, (-20, 0, -8))]),
            ],
        },
        {
            "name": "run",
            "channels": [
                rot_ch(7, [(0, (-42, 0, 0)), (0.28, (42, 0, 0)), (0.55, (-42, 0, 0))]),
                rot_ch(8, [(0, (42, 0, 0)), (0.28, (-42, 0, 0)), (0.55, (42, 0, 0))]),
                rot_ch(4, [(0, (30, 0, 8)), (0.28, (-30, 0, 8)), (0.55, (30, 0, 8))]),
                rot_ch(5, [(0, (-30, 0, -8)), (0.28, (30, 0, -8)), (0.55, (-30, 0, -8))]),
            ],
        },
        {
            "name": "attack",
            "channels": [
                rot_ch(5, [(0, (20, 0, -10)), (0.12, (-95, 10, -20)), (0.45, (10, 0, -8))]),
                rot_ch(6, [(0, (0, 0, 0)), (0.12, (-40, 0, 0)), (0.45, (0, 0, 0))]),
                rot_ch(2, [(0, (0, 0, 0)), (0.12, (12, 18, 0)), (0.45, (0, 0, 0))]),
            ],
        },
        {
            "name": "defend",
            "channels": [
                rot_ch(4, [(0, (10, 0, 8)), (0.2, (-25, 0, 35)), (0.6, (-10, 0, 20))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.2, (8, 0, 0)), (0.6, (4, 0, 0))]),
            ],
        },
        {
            "name": "hurt",
            "channels": [
                rot_ch(2, [(0, (0, 0, 0)), (0.12, (-18, -12, 0)), (0.35, (0, 0, 0))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.12, (16, -10, 0)), (0.35, (0, 0, 0))]),
            ],
        },
        {
            "name": "death",
            "channels": [
                rot_ch(2, [(0, (0, 0, 0)), (0.8, (0, 0, 70))]),
                rot_ch(7, [(0, (0, 0, 0)), (0.8, (20, 0, 10))]),
                rot_ch(8, [(0, (0, 0, 0)), (0.8, (-10, 0, -8))]),
            ],
        },
        {
            "name": "victory",
            "channels": [
                rot_ch(5, [(0, (-10, 0, 0)), (0.4, (-160, 0, 10)), (0.8, (-120, 0, -10)), (1.2, (-160, 0, 10))]),
                rot_ch(3, [(0, (0, 0, 0)), (0.6, (-8, 12, 0)), (1.2, (0, 0, 0))]),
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
        (0.00, wx * 0.84, wx * 0.64, 0.02, 0.70, 0.28),
        (0.10, wx * 0.90, wx * 0.70, 0.05, 0.82, 0.42),
        (0.20, wx * 1.08, wx * 0.82, 0.07, 0.90, 0.58),
        (0.28, wx * 1.22, wx * 0.78, 0.05, 0.96, 0.72),
        (0.34, wx * 1.16, wx * 0.62, 0.02, 0.98, 0.84),
        (0.40, wx * 0.42, wx * 0.38, 0.01, 1.00, 0.94),
        (0.48, wx * 0.28, wx * 0.26, 0.00, 1.00, 1.00),
    ]
    for yoff, rx, rz, zoff, blend, v in profile:
        rings.append((sx, sy + yoff, sz + zoff, rx, rz, blend, v))
    mesh.loft_rings(rings, SEG, bone, parent, cap_start=True, cap_end=True)


def add_head(skin: Mesh, hdx, hdy, hdz, kit):
    slim = kit.get("slim", False)
    rx, ry, rz = (0.09, 0.11, 0.10) if slim else (0.105, 0.125, 0.112)
    cx, cy, cz = hdx, hdy + 0.10, hdz
    # skull loft: chin to crown, jaw wider, cranium round
    rings = [
        (cx, cy - ry * 0.85, cz + 0.01, rx * 0.42, rz * 0.38, 0.92, 0.0),  # chin
        (cx, cy - ry * 0.55, cz + 0.02, rx * 0.72, rz * 0.62, 0.94, 0.15),  # jaw
        (cx, cy - ry * 0.22, cz + 0.03, rx * 0.90, rz * 0.82, 0.96, 0.35),  # mouth
        (cx, cy + ry * 0.05, cz + 0.02, rx * 0.98, rz * 0.92, 0.98, 0.5),  # nose
        (cx, cy + ry * 0.35, cz + 0.00, rx * 1.00, rz * 0.95, 1.0, 0.7),  # brow
        (cx, cy + ry * 0.70, cz - 0.01, rx * 0.88, rz * 0.85, 1.0, 0.88),
        (cx, cy + ry * 0.98, cz - 0.01, rx * 0.35, rz * 0.34, 1.0, 1.0),
    ]
    skin.loft_rings(rings, 16, HD, S, True, True)
    # nose — larger so it reads on a phone
    nz = cz + rz * 0.78
    skin.loft_rings(
        [
            (cx, cy - 0.015, nz, 0.016, 0.016, 1, 0.2),
            (cx, cy + 0.02, nz + 0.038, 0.022, 0.024, 1, 0.5),
            (cx, cy + 0.055, nz + 0.022, 0.014, 0.015, 1, 0.8),
            (cx, cy + 0.08, nz + 0.004, 0.007, 0.007, 1, 1.0),
        ],
        10,
        HD,
        S,
        True,
        True,
    )
    eye = Mesh("eyes", (0.93, 0.93, 0.95), 0.0, 0.35, "white")
    iris = Mesh("iris", kit.get("eye", (0.22, 0.18, 0.12)), 0.05, 0.4, "gem")
    for side in (-1, 1):
        ex, ey, ez = cx + side * rx * 0.42, cy + ry * 0.20, cz + rz * 0.70
        eye.ellipsoid((ex, ey, ez), 0.022, 0.018, 0.016, 6, 8, HD, S, 1.0)
        iris.ellipsoid((ex, ey, ez + 0.012), 0.011, 0.011, 0.007, 5, 6, HD, S, 1.0)
        skin.capsule((ex - 0.022, ey + 0.022, ez + 0.004), (ex + 0.022, ey + 0.020, ez + 0.004), 0.007, 0.006, 6, 3, HD, S, 1, 1)
    # ears
    for side in (-1, 1):
        skin.ellipsoid((cx + side * (rx + 0.01), cy + 0.02, cz), 0.018, 0.032, 0.012, 6, 8, HD, S, 1.0)
    # lips
    skin.capsule((cx - 0.018, cy - ry * 0.28, cz + rz * 0.55), (cx + 0.018, cy - ry * 0.28, cz + rz * 0.55), 0.007, 0.007, 6, 3, HD, S, 1, 1)
    if kit.get("beard"):
        beard = Mesh("beard", (0.18, 0.12, 0.08), 0.0, 0.85, "fur")
        beard.loft_rings(
            [
                (cx, cy - ry * 0.4, cz + 0.02, rx * 0.7, rz * 0.55, 1, 0.2),
                (cx, cy - ry * 0.75, cz + 0.04, rx * 0.5, rz * 0.4, 1, 0.6),
                (cx, cy - ry * 1.05, cz + 0.02, rx * 0.22, rz * 0.18, 1, 1.0),
            ],
            12,
            HD,
            S,
            True,
            True,
        )
        return [eye, iris, beard]
    return [eye, iris]


def add_hair(hdx, hdy, hdz, kit):
    meshes = []
    style = kit.get("hair", "short")
    col = kit.get("hair_c", (0.12, 0.09, 0.07))
    hair = Mesh("hair", col, 0.0, 0.78, "fur")
    cx, cy, cz = hdx, hdy + 0.12, hdz
    if style == "none":
        return meshes
    if style == "short":
        hair.ellipsoid((cx, cy + 0.04, cz - 0.01), 0.11, 0.08, 0.11, 8, 12, HD, S, 1.0)
    elif style == "sides":
        hair.ellipsoid((cx, cy + 0.06, cz - 0.04), 0.11, 0.06, 0.10, 8, 12, HD, S, 1.0)
        hair.capsule((cx - 0.10, cy + 0.02, cz), (cx - 0.10, cy - 0.08, cz - 0.02), 0.03, 0.02, 8, 4, HD, S, 1, 1)
        hair.capsule((cx + 0.10, cy + 0.02, cz), (cx + 0.10, cy - 0.08, cz - 0.02), 0.03, 0.02, 8, 4, HD, S, 1, 1)
    elif style == "ponytail":
        hair.ellipsoid((cx, cy + 0.05, cz - 0.01), 0.11, 0.07, 0.11, 8, 12, HD, S, 1.0)
        hair.capsule((cx, cy + 0.02, cz - 0.10), (cx, cy - 0.18, cz - 0.22), 0.035, 0.02, 8, 6, HD, S, 1, 1)
    elif style == "long":
        hair.loft_rings(
            [
                (cx, cy + 0.08, cz - 0.02, 0.11, 0.11, 1, 0.1),
                (cx, cy - 0.02, cz - 0.08, 0.10, 0.12, 1, 0.5),
                (cx, cy - 0.22, cz - 0.10, 0.08, 0.09, 1, 1.0),
            ],
            12,
            HD,
            S,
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
            S,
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
        m.ellipsoid((cx, cy + 0.12, cz - 0.03), 0.12, 0.07, 0.12, 8, 12, HD, S, 0.95)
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
            S,
            0.95,
            0.85,
        )
        out.append(m)
        return out
    if helm == "scarf":
        m = Mesh("hood", cloth_c, 0.0, 0.8, "cloth")
        m.torus((cx, cy + 0.02, cz + 0.02), (1, 0, 0), 0.08, 0.028, 12, 8, HD, S, 1)
        m.tube_points(
            [
                (cx, cy + 0.04, cz - 0.08),
                (cx, cy - 0.10, cz - 0.10),
                (cx, cy - 0.20, cz - 0.06),
            ],
            [0.09, 0.08, 0.06],
            10,
            HD,
            S,
            1,
            1,
        )
        out.append(m)
        return out
    metal = Mesh("helm", metal_c, 0.72, 0.28, "steel" if helm != "crown" else "gold")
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
            S,
            False,
            True,
        )
        metal.capsule((cx, cy + 0.07, cz + 0.10), (cx, cy - 0.02, cz + 0.125), 0.01, 0.008, 8, 4, HD, S, 1, 1)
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
            S,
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
            S,
            False,
            True,
        )
        metal.capsule((cx, cy + 0.02, cz + 0.11), (cx, cy - 0.05, cz + 0.12), 0.012, 0.01, 8, 4, HD, S, 1, 1)
    elif helm == "great":
        metal.loft_rings(
            [
                (cx, cy - 0.08, cz + 0.02, 0.118, 0.125, 1, 0.08),
                (cx, cy + 0.00, cz + 0.03, 0.125, 0.132, 1, 0.28),
                (cx, cy + 0.10, cz + 0.03, 0.128, 0.135, 1, 0.55),
                (cx, cy + 0.20, cz + 0.01, 0.118, 0.122, 1, 0.82),
                (cx, cy + 0.28, cz, 0.06, 0.06, 1, 1.0),
            ],
            16,
            HD,
            S,
            True,
            True,
        )
        visor = Mesh("visor", metal_c, 0.7, 0.3, "steel")
        visor.ellipsoid((cx, cy + 0.06, cz + 0.14), 0.10, 0.09, 0.025, 6, 10, HD, S, 1)
        out.append(visor)
        slit = Mesh("visor", (0.05, 0.05, 0.06), 0.35, 0.4, "iron")
        slit.capsule((cx - 0.055, cy + 0.08, cz + 0.16), (cx + 0.055, cy + 0.08, cz + 0.16), 0.008, 0.008, 6, 3, HD, S, 1, 1)
        slit.capsule((cx - 0.04, cy + 0.02, cz + 0.16), (cx + 0.04, cy + 0.02, cz + 0.16), 0.006, 0.006, 6, 3, HD, S, 1, 1)
        out.append(slit)
    elif helm == "crown":
        metal.tile = "gold"
        metal.torus((cx, cy + 0.16, cz), (0, 1, 0), 0.12, 0.018, 16, 8, HD, S, 1)
        for i in range(6):
            a = i / 6 * math.tau
            px, pz = cx + 0.12 * math.cos(a), cz + 0.12 * math.sin(a)
            metal.capsule((px, cy + 0.16, pz), (px, cy + 0.28, pz), 0.014, 0.008, 8, 4, HD, S, 1, 1)
    elif helm == "turban":
        cloth = Mesh("hood", cloth_c, 0.0, 0.8, "white")
        cloth.torus((cx, cy + 0.10, cz), (0, 1, 0), 0.11, 0.04, 14, 8, HD, S, 1)
        cloth.ellipsoid((cx, cy + 0.16, cz), 0.10, 0.06, 0.10, 8, 12, HD, S, 1)
        out.append(cloth)
        return out
    if metal.idx:
        out.append(metal)
    return out


def add_arms(armor: Mesh, al, ar, kit, bone_l=AL, bone_r=AR, parent=S):
    slim = kit.get("slim", False)
    r = 0.048 if slim else 0.058
    for (ax, ay, az), bone in ((al, bone_l), (ar, bone_r)):
        shoulder = (ax, ay + 0.02, az)
        elbow = (ax, ay - 0.16, az + 0.02)
        wrist = (ax, ay - 0.34, az + 0.04)
        armor.ellipsoid(shoulder, r * 1.55, r * 1.25, r * 1.4, 8, 12, bone, parent, 0.55)
        armor.capsule(shoulder, elbow, r * 1.2, r * 0.95, 12, 7, bone, parent, 0.55, 0.95, 0.62)
        armor.capsule(elbow, wrist, r * 0.92, r * 0.68, 12, 7, bone, parent, 0.95, 1.0, 0.58)
        # hand / glove
        armor.ellipsoid(wrist, r * 0.85, r * 0.55, r * 1.1, 6, 8, bone, -1, 1.0)
        # thumb + fingers (stylized, not boxes)
        side = -1 if bone == bone_l else 1
        palm = (wrist[0], wrist[1] - 0.02, wrist[2] + 0.03)
        armor.capsule(palm, (palm[0] + side * 0.03, palm[1] - 0.01, palm[2] + 0.04), 0.012, 0.01, 6, 3, bone, -1, 1, 1)
        for k in range(4):
            fx = palm[0] + (k - 1.5) * 0.016
            armor.capsule((fx, palm[1], palm[2] + 0.02), (fx, palm[1] - 0.045, palm[2] + 0.05), 0.009, 0.007, 6, 3, bone, -1, 1, 1)
        if kit.get("pauldrons"):
            armor.hemisphere((ax, ay + 0.04, az), r * 1.7, (0, 1, 0), 6, 10, bone, parent, 0.6)


def add_legs(pants: Mesh, metal: Mesh | None, ll, lr, kit):
    slim = kit.get("slim", False)
    r = 0.055 if slim else 0.07
    for (x, y, z), bone in ((ll, LL), (lr, LR)):
        hip = (x, y + 0.02, z)
        knee = (x, y - 0.20, z + 0.02)
        ankle = (x, y - 0.38, z)
        pants.capsule(hip, knee, r * 1.28, r * 0.95, 12, 7, bone, H, 0.4, 0.9, 0.72)
        pants.capsule(knee, ankle, r * 0.92, r * 0.68, 12, 7, bone, H, 0.9, 1.0, 0.7)
        boot_m = metal if kit.get("greaves") and metal is not None else pants
        boot_m.ellipsoid((x, y - 0.42, z + 0.05), 0.052, 0.038, 0.11, 7, 10, bone, H, 1.0)
        if kit.get("greaves") and metal is not None:
            metal.capsule((x, y - 0.20, z), (x, y - 0.36, z), r * 1.08, r * 0.82, 12, 5, bone, H, 0.9, 1, 0.75)


def add_cape(sx, sy, sz, kit, cloth_c):
    cape = Mesh("cape", kit.get("cape_c", cloth_c), 0.0, 0.86, kit.get("cape_tile", "cloth"))
    rings = []
    for i in range(8):
        t = i / 7
        y = sy + 0.30 - t * 0.92
        z = sz - 0.16 - t * 0.18
        rx = 0.16 + t * 0.10
        rz = 0.012 + t * 0.018
        rings.append((sx, y, z, rx, rz, 0.92 - t * 0.25, t))
    cape.loft_rings(rings, 10, S, H, True, True)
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
        leather.capsule((wx, wy, wz), (wx, wy, wz + 0.11), 0.02, 0.018, 8, 4, WP, AR, 1, 1)
        metal.capsule((wx - 0.09, wy, wz + 0.11), (wx + 0.09, wy, wz + 0.11), 0.016, 0.016, 8, 3, WP, AR, 1, 1)
        metal.ellipsoid((wx, wy, wz - 0.03), 0.024, 0.024, 0.024, 6, 8, WP, AR, 1)
        if wk == "scimitar":
            pts, rads = [], []
            for i in range(10):
                t = i / 9
                pts.append((wx + t * t * 0.14, wy, wz + 0.12 + t * 0.70))
                rads.append(0.02 * (1 - t * 0.88))
            metal.tube_points(pts, rads, 8, WP, AR, 1, 1)
        else:
            metal.capsule((wx, wy, wz + 0.12), (wx, wy, wz + 0.82), 0.028, 0.006, 8, 8, WP, AR, 1, 1)
        extra = [metal, leather]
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
    elif wk == "dagger":
        leather.capsule((wx, wy, wz), (wx, wy, wz + 0.08), 0.014, 0.012, 8, 3, WP, AR, 1, 1)
        metal.capsule((wx, wy, wz + 0.08), (wx, wy, wz + 0.32), 0.016, 0.006, 8, 5, WP, AR, 1, 1)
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
                (sx, sy + 0.24, sz + 0.02, 0.19, 0.14, 0.9, 0.1),
                (sx, sy + 0.06, sz + 0.03, 0.18, 0.13, 0.82, 0.45),
                (sx, hy + 0.02, sz + 0.02, 0.16, 0.12, 0.65, 1.0),
            ],
            12,
            S,
            H,
            False,
            True,
        )
        out.append(tab)

    if kit.get("cape"):
        out.append(add_cape(sx, sy, sz, kit, cloth_c))

    skin = Mesh("head", skin_c, 0.0, 0.62, "skin")
    extra_head = add_head(skin, hdx, hdy, hdz, kit)
    out.append(skin)
    out.extend(extra_head)
    out.extend(add_hair(hdx, hdy, hdz, kit))
    out.extend(add_helm(hdx, hdy, hdz, kit, metal_c, cloth_c))

    arms = Mesh("arms", armor_c if kit.get("armor_kind") != "robe" else cloth_c, 0.25 if kit.get("plate") else 0.08, 0.5, "leather" if kit.get("armor_kind") == "leather" else "steel")
    if kit.get("armor_kind") == "robe":
        arms.tile = kit.get("cloth_tile", "cloth3")
        arms.metal = 0.02
        arms.rough = 0.8
    add_arms(arms, al, ar, kit)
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

    # Fine authored geometry: breastplate rivets, articulation, seams and heraldic relief.
    detail = Mesh("armor_detail", (0.88, 0.68, 0.28) if kit.get("royal") else metal_c, 0.72, 0.30, "gold" if kit.get("royal") else "steel")
    if kit.get("plate"):
        for side in (-1, 1):
            for yoff in (0.02, 0.13, 0.24):
                detail.ellipsoid((sx + side * 0.135, sy + yoff, sz + 0.145), 0.012, 0.012, 0.009, 5, 7, S, H, 0.95)
            detail.ellipsoid((sx + side * 0.19, sy + 0.25, sz + 0.035), 0.055, 0.065, 0.045, 7, 10, S, H, 0.82)
            lx, ly, lz = ll if side < 0 else lr
            detail.ellipsoid((lx, ly - 0.20, lz + 0.045), 0.065, 0.055, 0.035, 7, 10, LL if side < 0 else LR, H, 0.92)
        detail.capsule((sx, sy + 0.02, sz + 0.158), (sx, sy + 0.27, sz + 0.158), 0.012, 0.009, 7, 4, S, H, 0.9, 1)
        if kit.get("heavy") or kit.get("royal"):
            for yoff in (-0.10, -0.18):
                detail.capsule((sx - 0.15, sy + yoff, sz + 0.08), (sx + 0.15, sy + yoff, sz + 0.08), 0.012, 0.010, 8, 4, S, H, 0.8, 1)
    else:
        detail.capsule((sx - 0.13, sy + 0.20, sz + 0.12), (sx + 0.13, sy - 0.10, sz + 0.12), 0.008, 0.006, 6, 3, S, H, 0.8, 1)
        detail.capsule((sx + 0.13, sy + 0.20, sz + 0.12), (sx - 0.13, sy - 0.10, sz + 0.12), 0.008, 0.006, 6, 3, S, H, 0.8, 1)
    if kit.get("royal"):
        detail.ellipsoid((sx, sy + 0.17, sz + 0.19), 0.042, 0.052, 0.022, 8, 10, S, H, 0.95)
        detail.torus((sx, sy + 0.17, sz + 0.205), (0, 0, 1), 0.055, 0.008, 14, 6, S, H, 0.95)
    if detail.idx:
        out.append(detail)
    if kit.get("shield"):
        heraldry = Mesh("shield_heraldry", kit.get("shield_c", cloth_c), 0.42, 0.38, "gold")
        cshield = (al[0] - 0.02, al[1] - 0.10, al[2] + 0.17)
        heraldry.ellipsoid(cshield, 0.052, 0.065, 0.018, 7, 10, AL, S, 1.0)
        heraldry.capsule((cshield[0], cshield[1] - 0.13, cshield[2] + 0.008), (cshield[0], cshield[1] + 0.13, cshield[2] + 0.008), 0.010, 0.008, 6, 3, AL, S, 1, 1)
        heraldry.capsule((cshield[0] - 0.10, cshield[1], cshield[2] + 0.008), (cshield[0] + 0.10, cshield[1], cshield[2] + 0.008), 0.010, 0.008, 6, 3, AL, S, 1, 1)
        out.append(heraldry)
    return [m for m in out if m.idx]


KITS = {
    "swordsman": dict(
        armor=(0.62, 0.64, 0.68),
        cloth=(0.12, 0.42, 0.40),
        metal=(0.78, 0.80, 0.84),
        skin=(0.82, 0.62, 0.48),
        pants=(0.22, 0.18, 0.14),
        helm="nasal",
        weapon="sword",
        shield="heater",
        plate=True,
        greaves=True,
        pauldrons=True,
        belt=True,
        tabard=True,
        hair="short",
        armor_kind="plate",
        cloth_tile="cloth",
    ),
    "spearman": dict(
        armor=(0.48, 0.42, 0.34),
        cloth=(0.55, 0.18, 0.14),
        metal=(0.70, 0.68, 0.60),
        skin=(0.80, 0.60, 0.46),
        pants=(0.28, 0.20, 0.14),
        helm="spangen",
        weapon="spear",
        shield="round",
        greaves=True,
        belt=True,
        hair="short",
        armor_kind="mail",
        cloth_tile="cloth2",
    ),
    "shield": dict(
        armor=(0.55, 0.56, 0.60),
        cloth=(0.16, 0.28, 0.48),
        metal=(0.82, 0.82, 0.86),
        skin=(0.81, 0.61, 0.47),
        pants=(0.18, 0.18, 0.20),
        helm="great",
        weapon="mace",
        shield="tower",
        plate=True,
        pauldrons=True,
        greaves=True,
        belt=True,
        heavy=True,
        hair="none",
        armor_kind="plate",
        cloth_tile="cloth",
    ),
    "archer": dict(
        armor=(0.36, 0.32, 0.22),
        cloth=(0.18, 0.46, 0.28),
        metal=(0.55, 0.50, 0.42),
        skin=(0.83, 0.63, 0.48),
        pants=(0.22, 0.20, 0.14),
        helm="hood",
        weapon="bow",
        quiver=True,
        hair="short",
        armor_kind="leather",
        cloth_tile="cloth",
        slim=True,
    ),
    "crossbow": dict(
        armor=(0.40, 0.34, 0.28),
        cloth=(0.32, 0.22, 0.16),
        metal=(0.62, 0.60, 0.54),
        skin=(0.80, 0.60, 0.45),
        pants=(0.18, 0.16, 0.14),
        helm="kettle",
        weapon="crossbow",
        plate=True,
        belt=True,
        hair="short",
        armor_kind="plate",
        cloth_tile="leather",
    ),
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
    "hero_malik": dict(
        armor=(0.78, 0.66, 0.28),
        cloth=(0.10, 0.36, 0.34),
        metal=(0.92, 0.78, 0.28),
        skin=(0.82, 0.62, 0.48),
        pants=(0.12, 0.12, 0.14),
        helm="crown",
        weapon="sword",
        shield="heater",
        plate=True,
        pauldrons=True,
        greaves=True,
        cape=True,
        cape_c=(0.08, 0.28, 0.26),
        belt=True,
        beard=True,
        hair="sides",
        royal=True,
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
        slim=True,
        armor_kind="leather",
        cloth_tile="cloth",
        cape_tile="cloth",
    ),
    "hero_zahra": dict(
        armor=(0.82, 0.76, 0.62),
        cloth=(0.85, 0.84, 0.78),
        metal=(0.90, 0.78, 0.32),
        skin=(0.86, 0.68, 0.52),
        pants=(0.55, 0.48, 0.32),
        helm="veil",
        weapon="staff",
        robe=True,
        cape=True,
        cape_c=(0.90, 0.88, 0.78),
        hair="veil",
        hair_c=(0.92, 0.90, 0.82),
        slim=True,
        armor_kind="robe",
        cloth_tile="white",
        cape_tile="white",
        gem_c=(0.3, 0.75, 0.7),
    ),
    "hero_wardun": dict(
        armor=(0.40, 0.42, 0.48),
        cloth=(0.22, 0.22, 0.28),
        metal=(0.82, 0.84, 0.88),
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
    ),
    "hero_rami": dict(
        armor=(0.42, 0.14, 0.08),
        cloth=(0.58, 0.16, 0.08),
        metal=(0.90, 0.50, 0.16),
        skin=(0.80, 0.58, 0.44),
        pants=(0.16, 0.10, 0.08),
        helm="hood",
        weapon="staff",
        robe=True,
        cape=True,
        cape_c=(0.42, 0.08, 0.06),
        hair="short",
        armor_kind="robe",
        cloth_tile="cloth2",
        cape_tile="cloth2",
        gem_c=(0.95, 0.45, 0.1),
    ),
}


def horse_bones(rider: bool):
    bones = [
        {"name": "rig", "translation": [0, 0, 0], "parent": -1},
        {"name": "horse", "translation": [0, 0.0, 0], "parent": 0},
        {"name": "leg_fl", "translation": [-0.14, 0.42, 0.32], "parent": 1},
        {"name": "leg_fr", "translation": [0.14, 0.42, 0.32], "parent": 1},
        {"name": "leg_bl", "translation": [-0.14, 0.42, -0.32], "parent": 1},
        {"name": "leg_br", "translation": [0.14, 0.42, -0.32], "parent": 1},
        {"name": "leg_l", "translation": [-0.14, 0.42, 0.32], "parent": 1},
        {"name": "leg_r", "translation": [0.14, 0.42, 0.32], "parent": 1},
    ]
    if rider:
        bones += [
            {"name": "hips", "translation": [0, 0.78, -0.02], "parent": 1},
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
    # The atlas already contains a dark horse-coat texture. Keep the vertex/material
    # tint in the mid range; multiplying it by a near-black factor made heavy
    # cavalry render almost black in both Godot and the diagnostic previews.
    hide_c = (0.68, 0.48, 0.32) if heavy else (0.78, 0.64, 0.48)
    body = Mesh("horse", hide_c, 0.02, 0.78, "horse")
    hx, hy, hz = _wp(bones, 1)
    # Barrel: narrow in X, tall in Y — reads as a horse from the front, not a sphere.
    pts = []
    rxs, rys = [], []
    for zoff, rx, ry, yoff in [
        (-0.70, 0.08, 0.12, 0.50),
        (-0.48, 0.12, 0.20, 0.54),
        (-0.22, 0.16, 0.26, 0.58),
        (0.06, 0.15, 0.25, 0.57),
        (0.32, 0.13, 0.22, 0.54),
        (0.52, 0.10, 0.16, 0.50),
        (0.68, 0.07, 0.10, 0.46),
    ]:
        pts.append((hx, hy + yoff, hz + zoff))
        rxs.append(rx)
        rys.append(ry)
    body.tube_ellipse(pts, rxs, rys, 16, 1, -1, 1, 1)
    npts, nrx, nry = [], [], []
    for i in range(8):
        t = i / 7
        npts.append((hx, hy + 0.58 + t * 0.36, hz + 0.48 + t * 0.38 - t * t * 0.04))
        nrx.append(0.07 - t * 0.02)
        nry.append(0.10 - t * 0.03)
    body.tube_ellipse(npts, nrx, nry, 12, 1, -1, 1, 1)
    body.ellipsoid((hx, hy + 0.98, hz + 0.92), 0.07, 0.08, 0.16, 8, 14, 1)
    body.capsule((hx, hy + 0.94, hz + 1.04), (hx, hy + 0.88, hz + 1.18), 0.04, 0.022, 8, 4, 1, -1, 1, 1, 0.7)
    body.ellipsoid((hx - 0.035, hy + 1.01, hz + 0.84), 0.016, 0.014, 0.014, 5, 8, 1)
    body.ellipsoid((hx + 0.035, hy + 1.01, hz + 0.84), 0.016, 0.014, 0.014, 5, 8, 1)
    body.capsule((hx - 0.04, hy + 1.03, hz + 0.84), (hx - 0.045, hy + 1.16, hz + 0.82), 0.016, 0.01, 6, 3, 1, -1, 1, 1)
    body.capsule((hx + 0.04, hy + 1.03, hz + 0.84), (hx + 0.045, hy + 1.16, hz + 0.82), 0.016, 0.01, 6, 3, 1, -1, 1, 1)
    body.capsule((hx, hy + 0.52, hz - 0.62), (hx, hy + 0.22, hz - 0.98), 0.03, 0.014, 8, 5, 1, -1, 1, 1, 0.7)
    # Mane, forelock, tail plume, saddle and bridle make the horse read as a
    # mounted-warhorse silhouette instead of a plain dark barrel with thin legs.
    mane = Mesh("mane", (0.16, 0.10, 0.07), 0.0, 0.9, "fur")
    mane.tube_points(
        [
            (hx, hy + 0.78, hz + 0.34),
            (hx, hy + 0.90, hz + 0.52),
            (hx, hy + 1.00, hz + 0.72),
            (hx, hy + 1.04, hz + 0.92),
            (hx, hy + 1.00, hz + 1.08),
        ],
        [0.045, 0.052, 0.046, 0.034, 0.012],
        10, 1, -1, 1, 1,
    )
    mane.capsule(
        (hx, hy + 1.02, hz + 0.88),
        (hx, hy + 1.12, hz + 1.02),
        0.045, 0.018, 8, 4, 1,
    )
    tail_mesh = Mesh("tail_plume", (0.14, 0.08, 0.05), 0.0, 0.9, "fur")
    tail_mesh.tube_points(
        [
            (hx, hy + 0.48, hz - 0.58),
            (hx, hy + 0.30, hz - 0.78),
            (hx, hy + 0.18, hz - 0.98),
            (hx, hy + 0.12, hz - 1.12),
        ],
        [0.035, 0.045, 0.034, 0.008],
        8, 1, -1, 1, 1,
    )
    tack = Mesh("saddle_bridle", (0.30, 0.16, 0.08), 0.02, 0.86, "leather")
    tack.ellipsoid((hx, hy + 0.72, hz - 0.02), 0.22, 0.065, 0.27, 8, 12, 1)
    tack.capsule((hx - 0.17, hy + 0.70, hz - 0.08), (hx - 0.17, hy + 0.43, hz + 0.08), 0.025, 0.022, 8, 4, 1)
    tack.capsule((hx + 0.17, hy + 0.70, hz - 0.08), (hx + 0.17, hy + 0.43, hz + 0.08), 0.025, 0.022, 8, 4, 1)
    tack.capsule((hx - 0.04, hy + 0.92, hz + 0.92), (hx - 0.04, hy + 0.80, hz + 1.16), 0.018, 0.014, 8, 4, 1)
    tack.capsule((hx + 0.04, hy + 0.92, hz + 0.92), (hx + 0.04, hy + 0.80, hz + 1.16), 0.018, 0.014, 8, 4, 1)
    eyes = Mesh("horse_eyes", (0.035, 0.025, 0.018), 0.0, 0.4, "gem")
    eyes.ellipsoid((hx - 0.055, hy + 1.00, hz + 0.90), 0.018, 0.014, 0.012, 5, 7, 1)
    eyes.ellipsoid((hx + 0.055, hy + 1.00, hz + 0.90), 0.018, 0.014, 0.012, 5, 7, 1)
    meshes = [body, mane, tail_mesh, tack, eyes]
    if heavy:
        # Full warhorse protection: overlapping steel peytral and flank plates,
        # gold edging, rivets, and a heraldic cloth caparison visible at mobile scale.
        bard = Mesh("barding", (0.48, 0.50, 0.55), 0.72, 0.32, "steel")
        bpts = [(hx, hy + 0.60, hz + z) for z in (-0.48, -0.28, -0.02, 0.24, 0.48)]
        bard.tube_ellipse(bpts, [0.14, 0.19, 0.205, 0.19, 0.13], [0.18, 0.23, 0.245, 0.22, 0.16], 16, 1, -1, 1, 1)
        shoulder = Mesh("horse_shoulder_plates", (0.54, 0.56, 0.60), 0.76, 0.28, "steel")
        trim = Mesh("barding_trim", (0.86, 0.66, 0.24), 0.72, 0.30, "gold")
        emblem = Mesh("barding_heraldry", rider_kit.get("cloth", (0.12, 0.32, 0.36)), 0.12, 0.48, "cloth")
        for side in (-1, 1):
            shoulder.ellipsoid((hx + side * 0.145, hy + 0.70, hz + 0.38), 0.075, 0.16, 0.20, 10, 14, 1)
            trim.capsule((hx + side * 0.17, hy + 0.48, hz - 0.34), (hx + side * 0.17, hy + 0.48, hz + 0.42), 0.012, 0.012, 8, 4, 1, -1, 1, 1)
            trim.ellipsoid((hx + side * 0.205, hy + 0.62, hz + 0.08), 0.022, 0.022, 0.022, 6, 8, 1)
            emblem.ellipsoid((hx + side * 0.207, hy + 0.64, hz + 0.06), 0.012, 0.095, 0.085, 8, 10, 1)
            emblem.capsule((hx + side * 0.222, hy + 0.55, hz + 0.06), (hx + side * 0.222, hy + 0.73, hz + 0.06), 0.012, 0.012, 6, 4, 1, -1, 1, 1)
        # Chamfron and cheek guards give the mount a protected warhorse head.
        chamfron = Mesh("horse_chamfron", (0.52, 0.54, 0.58), 0.74, 0.30, "steel")
        chamfron.ellipsoid((hx, hy + 1.00, hz + 0.91), 0.075, 0.095, 0.13, 10, 12, 1)
        chamfron.capsule((hx, hy + 0.96, hz + 1.00), (hx, hy + 0.84, hz + 1.12), 0.025, 0.018, 8, 4, 1, -1, 1, 1)
        # Articulated lower-leg greaves and forehead crest complete the heavy cavalry silhouette.
        leg_armor = Mesh("horse_leg_greaves", (0.46, 0.49, 0.54), 0.72, 0.3, "steel")
        leg_trim = Mesh("horse_greave_trim", (0.88, 0.68, 0.26), 0.72, 0.28, "gold")
        for bi in (2, 3, 4, 5):
            lx, ly, lz = _wp(bones, bi)
            leg_armor.capsule((lx, ly - 0.05, lz), (lx, ly - 0.27, lz + 0.01), 0.064, 0.048, 10, 5, bi, 1, 0.55, 1, 0.72)
            leg_trim.torus((lx, ly - 0.10, lz), (0, 1, 0), 0.058, 0.009, 10, 5, bi)
        chamfron.ellipsoid((hx, hy + 1.095, hz + 0.86), 0.035, 0.055, 0.075, 8, 10, 1)
        flank = Mesh("horse_flank_plates", (0.50, 0.53, 0.58), 0.76, 0.30, "steel")
        for side in (-1, 1):
            for zoff in (-0.30, -0.02, 0.25):
                flank.ellipsoid((hx + side * 0.145, hy + 0.55, hz + zoff), 0.055, 0.13, 0.15, 8, 10, 1, -1, 1)
                trim.ellipsoid((hx + side * 0.205, hy + 0.55, hz + zoff), 0.012, 0.014, 0.014, 5, 7, 1)
            trim.capsule((hx + side * 0.17, hy + 0.46, hz - 0.35), (hx + side * 0.17, hy + 0.46, hz + 0.40), 0.010, 0.010, 7, 4, 1)
        for side in (-1, 1):
            mane.capsule((hx + side * 0.035, hy + 1.02, hz + 0.72), (hx + side * 0.055, hy + 0.91, hz + 0.96), 0.018, 0.006, 7, 4, 1)
        meshes.extend([bard, shoulder, trim, emblem, chamfron, leg_armor, leg_trim, flank])
    legs = Mesh("hlegs", hide_c, 0.02, 0.78, "horse")
    for bi in (2, 3, 4, 5):
        x, y, z = _wp(bones, bi)
        knee = (x, y - 0.18, z + 0.02)
        hoof = (x, y - 0.40, z)
        legs.capsule((x, y, z), knee, 0.055, 0.042, 10, 5, bi, 1, 0.4, 0.85, 0.7)
        legs.capsule(knee, hoof, 0.038, 0.028, 10, 5, bi, 1, 0.85, 1.0, 0.65)
        legs.ellipsoid((x, y - 0.42, z + 0.04), 0.038, 0.022, 0.055, 5, 8, bi, 1, 1)
    meshes.append(legs)
    joints = ["horse", "leg_fl", "leg_fr", "leg_bl", "leg_br", "leg_l", "leg_r"]
    if rider_kit is not None:
        hb = human_bones()
        hm = build_human_meshes(rider_kit, hb)
        seat = _wp(bones, 8)
        remap_node = {1: 8, 2: 9, 3: 10, 4: 11, 5: 12, 6: 13, 7: 8, 8: 8}
        for m in hm:
            for i in range(0, len(m.pos), 3):
                m.pos[i] = seat[0] + m.pos[i] * 0.70
                m.pos[i + 1] = seat[1] + (m.pos[i + 1] - 0.42) * 0.70
                m.pos[i + 2] = seat[2] + m.pos[i + 2] * 0.70
            m.joints = [remap_node.get(j, 8) for j in m.joints]
            meshes.append(m)
        joints += ["hips", "spine", "head", "arm_l", "arm_r", "weapon"]
    return bones, meshes, joints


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
        fur = Mesh("wolf", (0.22, 0.22, 0.26), 0.02, 0.85, "fur")
        sx, sy, sz = _wp(bones, 1)
        pts = [(sx, sy + 0.08, sz + z) for z in (-0.42, -0.1, 0.25, 0.42)]
        fur.tube_points(pts, [0.14, 0.20, 0.18, 0.12], 12, 1, -1, 1, 1)
        hx, hy, hz = _wp(bones, 2)
        fur.ellipsoid((hx, hy, hz), 0.12, 0.11, 0.16, 8, 12, 2, 1, 0.8)
        fur.capsule((hx, hy - 0.02, hz - 0.12), (hx, hy - 0.04, hz - 0.32), 0.06, 0.04, 8, 5, 2, 1, 0.9, 1)
        fur.capsule((hx - 0.06, hy + 0.10, hz + 0.02), (hx - 0.06, hy + 0.20, hz + 0.02), 0.025, 0.014, 6, 3, 2, 1, 1, 1)
        fur.capsule((hx + 0.06, hy + 0.10, hz + 0.02), (hx + 0.06, hy + 0.20, hz + 0.02), 0.025, 0.014, 6, 3, 2, 1, 1, 1)
        # Fangs and brow ridges sharpen the wolf head silhouette.
        fur.capsule((hx - 0.055, hy - 0.02, hz - 0.22), (hx - 0.055, hy - 0.12, hz - 0.25), 0.018, 0.006, 6, 3, 2, 1, 1, 1)
        fur.capsule((hx + 0.055, hy - 0.02, hz - 0.22), (hx + 0.055, hy - 0.12, hz - 0.25), 0.018, 0.006, 6, 3, 2, 1, 1, 1)
        fur.capsule((hx - 0.10, hy + 0.10, hz - 0.02), (hx - 0.04, hy + 0.14, hz + 0.02), 0.018, 0.012, 6, 3, 2, 1, 1, 1)
        fur.capsule((hx + 0.10, hy + 0.10, hz - 0.02), (hx + 0.04, hy + 0.14, hz + 0.02), 0.018, 0.012, 6, 3, 2, 1, 1, 1)
        tx, ty, tz = _wp(bones, 3)
        tail = Mesh("tail", (0.22, 0.22, 0.26), 0.02, 0.85, "fur")
        tail.capsule((tx, ty, tz), (tx, ty + 0.08, tz + 0.42), 0.04, 0.02, 8, 5, 3, 1, 0.7, 1)
        ruff = Mesh("wolf_ruff", (0.30, 0.28, 0.30), 0.02, 0.92, "fur")
        for side in (-1, 1):
            for i in range(4):
                zoff = -0.16 + i * 0.10
                ruff.capsule((sx + side * 0.12, sy + 0.16, sz + zoff), (sx + side * 0.20, sy - 0.02, sz + zoff - 0.04), 0.035, 0.008, 7, 4, 1)
        legs = Mesh("wleg", (0.2, 0.2, 0.24), 0.02, 0.85, "fur")
        for bi in (4, 5, 6, 7):
            x, y, z = _wp(bones, bi)
            legs.capsule((x, y, z), (x, y - 0.32, z), 0.04, 0.028, 8, 5, bi, 1, 0.4, 1)
            legs.capsule((x, y - 0.30, z + 0.01), (x, y - 0.36, z + 0.07), 0.022, 0.008, 6, 3, bi, 1, 1, 1)
        return bones, [fur, ruff, tail, legs], ["spine", "head", "weapon", "leg_l", "leg_r", "arm_l", "arm_r", "hips"], human_anims()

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
        ]
        c = (0.18, 0.07, 0.08)
        abd = Mesh("abd", c, 0.08, 0.45, "scale")
        sx, sy, sz = _wp(bones, 1)
        abd.ellipsoid((sx, sy, sz - 0.16), 0.32, 0.24, 0.36, 10, 12, 1)
        hx, hy, hz = _wp(bones, 2)
        ceph = Mesh("ceph", c, 0.08, 0.45, "scale")
        ceph.ellipsoid((hx, hy, hz), 0.18, 0.14, 0.20, 8, 10, 2, 1, 0.8)
        legs = Mesh("sleg", c, 0.06, 0.5, "scale")
        for bi, (ox, oz) in ((3, (-1, 0.4)), (4, (1, 0.4)), (5, (-1, -0.3)), (6, (1, -0.3))):
            x, y, z = _wp(bones, bi)
            mid = (x + ox * 0.25, y + 0.12, z + oz * 0.15)
            end = (x + ox * 0.55, y - 0.22, z + oz * 0.35)
            legs.capsule((x, y, z), mid, 0.04, 0.03, 6, 4, bi, 1, 0.7, 1)
            legs.capsule(mid, end, 0.03, 0.02, 6, 4, bi, 1, 1, 1)
        markings = Mesh("spider_markings", (0.78, 0.24, 0.10), 0.12, 0.42, "gem")
        for i in range(3):
            zoff = -0.34 + i * 0.16
            markings.capsule((sx - 0.13, sy + 0.10, sz + zoff), (sx + 0.13, sy + 0.10, sz + zoff), 0.014, 0.008, 7, 3, 1)
        fangs = Mesh("spider_fangs", (0.10, 0.08, 0.07), 0.08, 0.45, "iron")
        for side in (-1, 1):
            fangs.capsule((hx + side * 0.07, hy - 0.03, hz + 0.12), (hx + side * 0.10, hy - 0.16, hz + 0.20), 0.026, 0.006, 7, 4, 2, 1, 1, 1)
        return bones, [abd, ceph, legs, markings, fangs], ["spine", "head", "leg_l", "leg_r", "arm_l", "arm_r", "hips", "weapon"], human_anims()

    if kind == "giant":
        bones = human_bones()
        rock = (0.50, 0.44, 0.36)
        torso = Mesh("gtorso", rock, 0.08, 0.7, "scale")
        sx, sy, sz = _wp(bones, 2)
        add_torso(torso, sx, sy, sz, {"heavy": True}, 2, 1)
        for i in range(0, len(torso.pos), 3):
            torso.pos[i] *= 2.15
            torso.pos[i + 1] = sy + (torso.pos[i + 1] - sy) * 2.0
            torso.pos[i + 2] *= 2.0
        hx, hy, hz = _wp(bones, 3)
        head = Mesh("ghead", (0.62, 0.50, 0.40), 0.05, 0.65, "skin")
        head.ellipsoid((hx, hy + 0.15, hz), 0.28, 0.32, 0.26, 10, 12, 3, 2, 0.85)
        legs = Mesh("gleg", rock, 0.08, 0.7, "scale")
        for bi in (7, 8):
            x, y, z = _wp(bones, bi)
            legs.capsule((x * 1.6, y, z), (x * 1.6, y - 0.55, z), 0.14, 0.10, 10, 6, bi, 1, 0.4, 1)
        arms = Mesh("garm", rock, 0.08, 0.7, "scale")
        for bi in (4, 5):
            x, y, z = _wp(bones, bi)
            arms.capsule((x * 1.4, y, z), (x * 1.4, y - 0.7, z), 0.12, 0.09, 10, 6, bi, 2, 0.5, 1)
        wx, wy, wz = _wp(bones, 6)
        club = Mesh("club", (0.32, 0.24, 0.16), 0.05, 0.75, "wood")
        club.capsule((wx, wy, wz), (wx, wy, wz + 0.9), 0.08, 0.16, 10, 6, 6, 5, 0.9, 1)
        plates = Mesh("giant_rock_plates", (0.34, 0.31, 0.28), 0.12, 0.86, "scale")
        rune = Mesh("giant_rune", (0.92, 0.34, 0.12), 0.18, 0.48, "gem")
        for side in (-1, 1):
            plates.ellipsoid((sx + side * 0.34, sy + 0.22, sz + 0.08), 0.19, 0.22, 0.16, 8, 10, 2, 1, 0.9)
            plates.ellipsoid((sx + side * 0.42, sy - 0.25, sz + 0.03), 0.13, 0.18, 0.12, 7, 9, 4 if side < 0 else 5, 2, 0.85)
        rune.capsule((sx, sy - 0.02, sz + 0.20), (sx, sy + 0.25, sz + 0.20), 0.018, 0.010, 7, 4, 2, 1, 1, 1)
        rune.capsule((sx - 0.10, sy + 0.12, sz + 0.20), (sx + 0.10, sy + 0.12, sz + 0.20), 0.014, 0.008, 7, 4, 2, 1, 1, 1)
        return bones, [torso, head, legs, arms, club, plates, rune], JOINTS_HUMAN, human_anims()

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
    sc = (0.55, 0.12, 0.08)
    body = Mesh("dbody", sc, 0.22, 0.42, "scale")
    sx, sy, sz = _wp(bones, 1)
    pts = [(sx, sy, sz + z) for z in (-0.7, -0.2, 0.3, 0.7)]
    body.tube_points(pts, [0.22, 0.32, 0.28, 0.16], 14, 1, -1, 1, 1)
    hx, hy, hz = _wp(bones, 2)
    neck = [(sx, sy + 0.1, sz - 0.7), (hx, hy, hz + 0.2), (hx, hy - 0.05, hz)]
    body.tube_points(neck, [0.14, 0.12, 0.16], 10, 2, 1, 0.7, 1)
    body.ellipsoid((hx, hy, hz - 0.08), 0.16, 0.14, 0.22, 8, 12, 2, 1, 0.75)
    body.capsule((hx, hy - 0.02, hz - 0.22), (hx, hy - 0.04, hz - 0.42), 0.08, 0.04, 8, 4, 2, 1, 0.9, 1)
    body.capsule((hx - 0.06, hy + 0.12, hz - 0.05), (hx - 0.08, hy + 0.28, hz - 0.08), 0.03, 0.012, 6, 3, 2, 1, 1, 1)
    body.capsule((hx + 0.06, hy + 0.12, hz - 0.05), (hx + 0.08, hy + 0.28, hz - 0.08), 0.03, 0.012, 6, 3, 2, 1, 1, 1)
    # Horn crown, jaw spikes and dorsal spines give the dragon a unique monster profile.
    horns = Mesh("dragon_horns", (0.28, 0.12, 0.08), 0.12, 0.48, "scale")
    horns.capsule((hx - 0.10, hy + 0.08, hz - 0.02), (hx - 0.22, hy + 0.25, hz - 0.06), 0.055, 0.012, 8, 5, 2, 1, 0.8, 1)
    horns.capsule((hx + 0.10, hy + 0.08, hz - 0.02), (hx + 0.22, hy + 0.25, hz - 0.06), 0.055, 0.012, 8, 5, 2, 1, 0.8, 1)
    horns.capsule((hx - 0.08, hy - 0.08, hz - 0.18), (hx - 0.06, hy - 0.18, hz - 0.32), 0.028, 0.008, 7, 4, 2, 1, 1, 1)
    horns.capsule((hx + 0.08, hy - 0.08, hz - 0.18), (hx + 0.06, hy - 0.18, hz - 0.32), 0.028, 0.008, 7, 4, 2, 1, 1, 1)
    dorsal = Mesh("dragon_dorsal_spines", (0.30, 0.12, 0.08), 0.1, 0.5, "scale")
    for i in range(7):
        z = sz - 0.52 + i * 0.18
        dorsal.capsule((sx, sy + 0.22, z), (sx, sy + 0.39 - abs(i - 3) * 0.025, z - 0.04), 0.055, 0.008, 7, 4, 1, -1, 1, 1)
    scales = Mesh("dragon_scale_plates", (0.36, 0.12, 0.08), 0.18, 0.42, "scale")
    for side in (-1, 1):
        for row in range(3):
            for col in range(5):
                zoff = -0.48 + col * 0.22
                yoff = sy + 0.10 - row * 0.11
                scales.ellipsoid((sx + side * (0.22 - row * 0.025), yoff, zoff), 0.055, 0.045, 0.075, 5, 7, 1, -1, 1)
    wing = Mesh("wing", (0.62, 0.16, 0.08), 0.05, 0.55, "scale")
    wing_ribs = Mesh("dragon_wing_ribs", (0.30, 0.11, 0.07), 0.12, 0.5, "scale")
    for bi, side in ((4, -1), (5, 1)):
        x, y, z = _wp(bones, bi)
        wing.capsule((x, y, z), (x + side * 1.1, y + 0.15, z - 0.1), 0.05, 0.02, 8, 5, bi, 1, 0.6, 1)
        # membrane as flattened loft
        wing.loft_rings(
            [
                (x, y, z, 0.02, 0.08, 0.7, 0.1),
                (x + side * 0.55, y, z - 0.05, 0.02, 0.32, 0.85, 0.5),
                (x + side * 1.05, y + 0.1, z - 0.12, 0.01, 0.22, 1.0, 1.0),
            ],
            8,
            bi,
            1,
            True,
            True,
        )
        wing_ribs.capsule((x, y, z), (x + side * 0.55, y + 0.02, z - 0.05), 0.025, 0.010, 7, 4, bi, 1, 0.7, 1)
        wing_ribs.capsule((x + side * 0.55, y + 0.02, z - 0.05), (x + side * 1.05, y + 0.10, z - 0.12), 0.018, 0.008, 7, 4, bi, 1, 0.8, 1)
    tx, ty, tz = _wp(bones, 3)
    tail = Mesh("dtail", sc, 0.18, 0.48, "scale")
    tail.capsule((tx, ty, tz), (tx, ty - 0.05, tz + 1.05), 0.10, 0.03, 10, 6, 3, 1, 0.7, 1)
    legs = Mesh("dleg", sc, 0.15, 0.5, "scale")
    talons = Mesh("dragon_talons", (0.12, 0.08, 0.06), 0.10, 0.42, "iron")
    for bi in (7, 8):
        x, y, z = _wp(bones, bi)
        legs.capsule((x, y, z), (x, y - 0.42, z), 0.07, 0.045, 8, 5, bi, 1, 0.4, 1)
        for side in (-1, 1):
            talons.capsule((x + side * 0.035, y - 0.39, z + 0.02), (x + side * 0.05, y - 0.48, z + 0.09), 0.018, 0.004, 6, 3, bi, 1, 1, 1)
    return bones, [body, horns, dorsal, scales, wing, wing_ribs, tail, legs, talons], ["spine", "head", "weapon", "arm_l", "arm_r", "hips", "leg_l", "leg_r"], human_anims()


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
    # stone
    iron.ellipsoid((0, 1.28, 0.74), 0.07, 0.07, 0.07, 7, 8, B)
    for x in (-0.62, 0.62):
        for z in (-0.52, 0.52):
            wheel(wood, iron, (x, 0.24, z), (1, 0, 0), 0.24)
            iron.capsule((x - 0.08, 0.24, z), (x + 0.08, 0.24, z), 0.03, 0.03, 8, 3, B)
    for x in (-0.48, 0.48):
        iron.torus((x, 0.20, 0.12), (1, 0, 0), 0.105, 0.018, 12, 6, B)
        wood.beam_rect((x, 0.24, -0.48), (x, 0.76, -0.08), 0.035, 0.04, B)
    return bones, [wood, iron, rope], ["base"]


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
    for side in (-1, 1):
        iron.torus((side * 0.55, 0.42, 0.15), (0, 0, 1), 0.10, 0.018, 12, 6, 1)
        wood.beam_rect((side * 0.55, 0.42, 0.15), (side * 0.78, 0.56, -0.12), 0.025, 0.03, 1)
    iron.capsule((0, 0.34, 0.18), (0, 0.34, 0.78), 0.018, 0.012, 8, 4, 1)
    for x in (-0.4, 0.4):
        for z in (-0.35, 0.45):
            wheel(wood, iron, (x, 0.18, z), (1, 0, 0), 0.18)
    return bones, [wood, iron, rope], ["base"]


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
    # Forged ram head and reinforced striking collar.
    iron.ellipsoid((0, 0.42, 1.12), 0.15, 0.15, 0.18, 10, 12, 1)
    iron.capsule((-0.12, 0.42, 0.82), (0.12, 0.42, 0.82), 0.035, 0.035, 8, 4, 1)
    for x in (-0.55, 0.55):
        for z in (-0.55, 0.55):
            wheel(wood, iron, (x, 0.2, z), (1, 0, 0), 0.2)
    return bones, [wood, iron], ["base"]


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
    # Heavy counterweight and iron pivot collars finish the trebuchet mechanism.
    iron.ellipsoid((0, 0.72, -0.58), 0.34, 0.28, 0.28, 10, 12, 1)
    iron.torus((0, 1.35, 0.0), (1, 0, 0), 0.075, 0.016, 12, 6, 1)
    iron.torus((0, 1.35, 0.0), (0, 0, 1), 0.075, 0.016, 12, 6, 1)
    rope.capsule((0, 1.55, -0.85), (0, 0.7, -1.05), 0.012, 0.012, 6, 5, 1)
    wood.ellipsoid((0, 0.55, -1.12), 0.08, 0.05, 0.10, 6, 8, 1)
    for x in (-0.6, 0.6):
        for z in (-0.45, 0.45):
            wheel(wood, iron, (x, 0.2, z), (1, 0, 0), 0.2)
    return bones, [wood, iron, rope], ["base"]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    atlas = build_atlas(1024)
    ATLAS_PATH.write_bytes(atlas)
    print("atlas", ATLAS_PATH, len(atlas))
    for name, kit in KITS.items():
        bones = human_bones()
        meshes = build_human_meshes(kit, bones)
        write_skinned_glb(OUT / f"{name}.glb", bones, meshes, human_anims(), JOINTS_HUMAN, atlas)
        print("skinned", name, "prims", len(meshes), "verts", sum(len(m.pos) // 3 for m in meshes))
    rider_kit = dict(KITS["swordsman"], helm="nasal", shield="round", weapon="spear", tabard=False)
    knight_kit = dict(KITS["swordsman"], helm="great", weapon="lance", shield="heater", tabard=True)
    faris_kit = dict(KITS["hero_malik"], helm="turban", weapon="scimitar", shield=None, cape=True, beard=False, hair="short")
    for fname, heavy, kit in (("rider.glb", False, rider_kit), ("knight.glb", True, knight_kit), ("hero_faris.glb", True, faris_kit)):
        bones, meshes, joints = horse_meshes(heavy, kit)
        write_skinned_glb(OUT / fname, bones, meshes, horse_anims(True), joints, atlas)
        print("skinned", fname, "verts", sum(len(m.pos) // 3 for m in meshes))
    for kind in ("wolf", "spider", "giant", "dragon"):
        bones, meshes, joints, anims = monster_quad(kind)
        write_skinned_glb(OUT / f"{kind}.glb", bones, meshes, anims, joints, atlas)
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
        write_skinned_glb(OUT / f"{name}.glb", bones, meshes, siege_idle, joints, atlas)
        print("siege", name, "verts", sum(len(m.pos) // 3 for m in meshes))
    PREV.mkdir(parents=True, exist_ok=True)
    for p in OUT.glob("*.glb"):
        shutil.copy2(p, PREV / p.name)
    shutil.copy2(ATLAS_PATH, PREV / "atlas.png")
    print("copied to", PREV)


if __name__ == "__main__":
    main()
