#!/usr/bin/env python3
"""Shared mesh builders: organic lofts, capsules, atlas PNG, glTF writers."""
from __future__ import annotations

import json
import math
import struct
import zlib
from pathlib import Path

TAU = math.tau


def vadd(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vmul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def vdot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vcross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def vlen(a):
    return math.sqrt(vdot(a, a))


def vnorm(a):
    l = vlen(a)
    if l < 1e-9:
        return (0.0, 1.0, 0.0)
    return (a[0] / l, a[1] / l, a[2] / l)


def basis_from(ax):
    ax = vnorm(ax)
    helper = (1.0, 0.0, 0.0) if abs(ax[1]) > 0.86 else (0.0, 1.0, 0.0)
    b1 = vnorm(vcross(ax, helper))
    b2 = vcross(ax, b1)
    return ax, b1, b2


def pack_f32(vals):
    return struct.pack("<" + "f" * len(vals), *vals)


def pack_u16(vals):
    return struct.pack("<" + "H" * len(vals), *vals)


def q_from_euler(x_deg, y_deg, z_deg):
    x, y, z = map(math.radians, (x_deg, y_deg, z_deg))
    cx, sx = math.cos(x * 0.5), math.sin(x * 0.5)
    cy, sy = math.cos(y * 0.5), math.sin(y * 0.5)
    cz, sz = math.cos(z * 0.5), math.sin(z * 0.5)
    return [
        sx * cy * cz + cx * sy * sz,
        cx * sy * cz - sx * cy * sz,
        cx * cy * sz + sx * sy * cz,
        cx * cy * cz - sx * sy * sz,
    ]


def write_png_rgb(w: int, h: int, rgb: bytearray) -> bytes:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    row = w * 3
    for y in range(h):
        raw.append(0)
        raw.extend(rgb[y * row : (y + 1) * row])
    compressed = zlib.compress(bytes(raw), 9)
    out = bytearray(b"\x89PNG\r\n\x1a\n")
    out += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    out += chunk(b"IDAT", compressed)
    out += chunk(b"IEND", b"")
    return bytes(out)


def hash01(x, y, s=1.0):
    n = math.sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453
    return n - math.floor(n)


def noise2(x, y):
    x0, y0 = math.floor(x), math.floor(y)
    fx, fy = x - x0, y - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    a = hash01(x0, y0)
    b = hash01(x0 + 1, y0)
    c = hash01(x0, y0 + 1)
    d = hash01(x0 + 1, y0 + 1)
    return a * (1 - fx) * (1 - fy) + b * fx * (1 - fy) + c * (1 - fx) * fy + d * fx * fy


def fbm(x, y, octaves=4):
    a = 0.0
    s = 0.0
    amp = 1.0
    f = 1.0
    for _ in range(octaves):
        a += noise2(x * f, y * f) * amp
        s += amp
        amp *= 0.5
        f *= 2.0
    return a / s


# Atlas tiles (u, v) in 4x4 grid. Values are tile indices.
TILE = {
    "skin": (0, 3),
    "steel": (1, 3),
    "gold": (2, 3),
    "leather": (3, 3),
    "cloth": (0, 2),
    "cloth2": (1, 2),
    "cloth3": (2, 2),
    "thread": (1, 2),  # Fine woven-fabric tile used for visible stitching and piping.
    "wood": (3, 2),
    "horse": (0, 1),
    "iron": (1, 1),
    "bronze": (2, 1),
    "mail": (3, 1),
    "scale": (0, 0),
    "white": (1, 0),
    "fur": (2, 0),
    "gem": (3, 0),
}


def build_atlas(size: int = 1024) -> bytes:
    rgb = bytearray(size * size * 3)
    ts = size // 4

    def put(x, y, r, g, b):
        if 0 <= x < size and 0 <= y < size:
            i = (y * size + x) * 3
            rgb[i] = max(0, min(255, int(r)))
            rgb[i + 1] = max(0, min(255, int(g)))
            rgb[i + 2] = max(0, min(255, int(b)))

    # Per-tile finishing weights: (edge wear, grime, cavity pitting).
    # Wear lifts the painted tile border, which is exactly where every loft
    # ring seam, plate rim and strap edge samples, so chamfers read as scuffed
    # metal or frayed cloth at ~100 px instead of as clean flat colour.
    tile_finish = {
        "skin": (0.00, 0.16, 0.14),
        "steel": (1.00, 0.10, 0.30),
        "gold": (0.55, 0.12, 0.18),
        "leather": (0.35, 0.30, 0.30),
        "cloth": (0.30, 0.34, 0.20),
        "cloth2": (0.30, 0.34, 0.20),
        "cloth3": (0.30, 0.34, 0.20),
        "wood": (0.15, 0.26, 0.28),
        "horse": (0.00, 0.24, 0.14),
        "iron": (0.60, 0.22, 0.38),
        "bronze": (0.55, 0.20, 0.26),
        "mail": (0.80, 0.18, 0.32),
        "scale": (0.45, 0.22, 0.22),
        "white": (0.10, 0.20, 0.12),
        "fur": (0.00, 0.18, 0.14),
        "gem": (0.00, 0.05, 0.05),
    }

    def grime_field(u, v):
        # Vertical streaking (rain run-off) over broad blotches of settled dirt.
        streak = fbm(u * 22.0, v * 3.0)
        blotch = fbm(u * 5.0, v * 5.0)
        return min_safe(0.55 * streak + 0.45 * blotch)

    def min_safe(x):
        return max(0.0, min(1.0, x))

    def finish(u, v, r, g, b, wear=0.0, grime=0.0, cavity=0.0):
        # Cavity: fine pitting that darkens recesses without touching chroma.
        k = 1.0 - cavity * 0.30 * fbm(u * 26.0, v * 26.0)
        # Grime settles downward inside each tile (hem, boot, saddle cloth).
        soil = grime * (0.14 + 0.50 * v) * (0.55 + 0.45 * grime_field(u, v))
        # Edge wear stays on the tile border: the tile centre (u = v = 0.5) is
        # untouched, so the atlas colour contracts still hold.
        edge = min(u, v, 1.0 - u, 1.0 - v)
        rim = max(0.0, 1.0 - edge * 9.0)
        rim *= rim
        lift = wear * 44.0 * rim * (0.55 + 0.45 * fbm(u * 30.0, v * 30.0))
        return (
            r * k * (1.0 - soil) + lift,
            g * k * (1.0 - soil) + lift * 0.97,
            b * k * (1.0 - soil) + lift * 0.90,
        )

    def fill_tile(tx, ty, fn, tile=None):
        wear, grime, cavity = tile_finish.get(tile or "", (0.0, 0.0, 0.0))
        x0, y0 = tx * ts, (3 - ty) * ts
        for j in range(ts):
            for i in range(ts):
                u, v = i / (ts - 1), j / (ts - 1)
                r, g, b = fn(u, v, i, j)
                if wear or grime or cavity:
                    r, g, b = finish(u, v, r, g, b, wear, grime, cavity)
                put(x0 + i, y0 + j, r, g, b)

    def ao_mul(u, v):
        edge = min(u, v, 1.0 - u, 1.0 - v)
        cavity = 0.88 + 0.12 * fbm(u * 7.0, v * 7.0)
        return (0.70 + 0.30 * min(1.0, edge * 5.5)) * cavity

    def skin(u, v, i, j):
        n = fbm(u * 18, v * 18) * 0.12
        veins = 0.04 * noise2(u * 40, v * 12)
        pores = 6.0 * noise2(u * 90, v * 90)
        # Soft nose-bridge / brow shadow in the skin tile for close-up faces.
        d = math.hypot(u - 0.5, (v - 0.36) * 1.15)
        bridge = max(0.0, 0.24 - d) / 0.24 * 32.0
        lip = max(0.0, 0.10 - abs(v - 0.22)) / 0.10 * 18.0
        r = 210 + n * 40 - bridge + lip * 0.6 - pores
        g = 155 + n * 25 - bridge * 0.85 - lip * 0.55 - pores
        b = 118 + n * 20 - veins * 30 - bridge * 0.7 - lip * 0.4 - pores
        return r, g, b

    def steel(u, v, i, j):
        brush = math.sin(v * 92.0) * 10.0 + math.sin(u * 5.0 + v * 54.0) * 5.0
        scratch = abs(math.sin(u * 40 + v * 2)) * 12
        n = fbm(u * 12, v * 28, 5) * 28
        rivet = 0
        if (i % 32) < 3 and (j % 32) < 3:
            rivet = 30
        ao = ao_mul(u, v)
        c = (150 + n + scratch + rivet + brush) * ao
        return c, c + 2, c + 6

    def gold(u, v, i, j):
        n = fbm(u * 10, v * 10) * 50
        r, g, b = 210 + n, 170 + n * 0.6, 55 + n * 0.2
        # Hero trim region: a woven heraldic braid occupies the upper band of
        # the gold tile. Only prestige trim rings sample v in 0.58..0.84, so
        # crowns and buckles keep a clean polished gold, while banners, cape
        # filigree and elite plate edges pick up the braid.
        if 0.58 <= v <= 0.84:
            t = (v - 0.58) / 0.26
            band = math.sin((u * 16.0 + t * 3.0) * math.tau) * 0.5 + 0.5
            groove = 1.0 if (t < 0.09 or t > 0.91) else 0.0
            braid = 26.0 * band - 34.0 * groove
            r, g, b = r + braid, g + braid * 0.8, b + braid * 0.35
        return r, g, b

    def leather(u, v, i, j):
        n = fbm(u * 14, v * 10, 5)
        return 90 + n * 70, 55 + n * 40, 32 + n * 20

    def cloth(base, u, v, i, j):
        weave = (1 if ((i // 3) + (j // 3)) % 2 == 0 else 0) * 14
        n = fbm(u * 8, v * 8) * 20
        ao = ao_mul(u, v)
        return (base[0] + weave + n) * ao, (base[1] + weave + n) * ao, (base[2] + weave * 0.5 + n) * ao

    def wood(u, v, i, j):
        grain = math.sin(u * 28 + fbm(u * 4, v * 2) * 6) * 22
        n = fbm(u * 6, v * 18) * 30
        return 118 + grain + n, 78 + grain * 0.6 + n, 38 + n * 0.4

    def horse(u, v, i, j):
        n = fbm(u * 10, v * 16, 5)
        return 70 + n * 80, 52 + n * 50, 38 + n * 30

    def iron(u, v, i, j):
        n = fbm(u * 16, v * 16) * 35
        return 48 + n, 50 + n, 56 + n

    def bronze(u, v, i, j):
        n = fbm(u * 12, v * 12) * 40
        return 140 + n, 95 + n * 0.5, 42 + n * 0.3

    def mail(u, v, i, j):
        rings = 90 + 70 * abs(math.sin(i * 0.9) * math.sin(j * 0.9))
        ao = ao_mul(u, v)
        return rings * ao, (rings + 4) * ao, (rings + 8) * ao

    def scale(u, v, i, j):
        row = j // 8
        col = (i + (4 if row % 2 else 0)) // 10
        edge = 1 if (i + row * 3) % 10 < 2 or j % 8 < 2 else 0
        c = 70 + (col % 3) * 12 - edge * 25
        ao = ao_mul(u, v)
        return (c + 20) * ao, (c + 8) * ao, c * ao

    def white(u, v, i, j):
        n = fbm(u * 9, v * 9) * 18
        return 220 + n, 216 + n, 210 + n

    def fur(u, v, i, j):
        n = fbm(u * 22, v * 8, 5)
        return 36 + n * 40, 34 + n * 35, 38 + n * 40

    def gem(u, v, i, j):
        d = math.sqrt((u - 0.5) ** 2 + (v - 0.5) ** 2)
        glow = max(0, 1 - d * 2)
        return 40 + glow * 80, 160 + glow * 70, 190 + glow * 40

    fill_tile(0, 3, skin)
    fill_tile(1, 3, steel)
    fill_tile(2, 3, gold)
    fill_tile(3, 3, leather)
    fill_tile(0, 2, lambda u, v, i, j: cloth((28, 110, 108), u, v, i, j))
    fill_tile(1, 2, lambda u, v, i, j: cloth((140, 32, 28), u, v, i, j))
    fill_tile(2, 2, lambda u, v, i, j: cloth((62, 36, 120), u, v, i, j))
    fill_tile(3, 2, wood)
    fill_tile(0, 1, horse)
    fill_tile(1, 1, iron)
    fill_tile(2, 1, bronze)
    fill_tile(3, 1, mail)
    fill_tile(0, 0, scale)
    fill_tile(1, 0, white)
    fill_tile(2, 0, fur)
    fill_tile(3, 0, gem)
    return write_png_rgb(size, size, rgb)


def build_normal_atlas(size: int = 512) -> bytes:
    """Tangent-space micro-normal atlas aligned exactly with the albedo TILE layout."""
    rgb = bytearray(size * size * 3)
    ts = size // 4
    du = 1.0 / max(1, ts - 1)

    def height(tile: str, u: float, v: float, i: float, j: float) -> float:
        if tile == "skin":
            return 0.012 * noise2(u * 170.0, v * 170.0) + 0.008 * noise2(u * 360.0, v * 360.0)
        if tile == "steel":
            return 0.018 * math.sin(v * 150.0) + 0.010 * noise2(u * 90.0, v * 26.0)
        if tile == "gold":
            return 0.010 * noise2(u * 95.0, v * 95.0) + 0.004 * math.sin(i * 0.18 + j * 0.12)
        if tile == "leather":
            return 0.030 * noise2(u * 65.0, v * 82.0) + 0.010 * noise2(u * 190.0, v * 190.0)
        if tile in {"cloth", "cloth2", "cloth3", "white"}:
            weave = math.cos(i * math.tau / 6.0) + math.cos(j * math.tau / 6.0)
            return 0.022 * weave + 0.008 * noise2(u * 70.0, v * 70.0)
        if tile == "wood":
            return 0.022 * math.sin(u * 180.0 + noise2(u * 18.0, v * 10.0) * 2.5) + 0.008 * noise2(u * 50.0, v * 14.0)
        if tile in {"horse", "fur"}:
            return 0.018 * noise2(u * 55.0, v * 150.0) + 0.006 * math.sin(v * 220.0 + noise2(u * 25.0, v * 40.0))
        if tile == "iron":
            return 0.025 * noise2(u * 48.0, v * 48.0) + 0.008 * math.sin(u * 120.0)
        if tile == "bronze":
            return 0.020 * noise2(u * 58.0, v * 58.0)
        if tile == "mail":
            return 0.028 * (math.cos(i * math.tau / 8.0) + math.cos(j * math.tau / 8.0))
        if tile == "scale":
            row = int(j) // 8
            offset = 4.0 if row % 2 else 0.0
            return 0.032 * math.cos((i + offset) * math.tau / 10.0) * math.cos(j * math.tau / 8.0)
        if tile == "gem":
            return 0.004 * noise2(u * 20.0, v * 20.0)
        return 0.0

    def put(x: int, y: int, nx: float, ny: float, nz: float) -> None:
        inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
        nx, ny, nz = nx * inv, ny * inv, nz * inv
        k = (y * size + x) * 3
        rgb[k] = max(0, min(255, int((nx * 0.5 + 0.5) * 255)))
        rgb[k + 1] = max(0, min(255, int((ny * 0.5 + 0.5) * 255)))
        rgb[k + 2] = max(0, min(255, int((nz * 0.5 + 0.5) * 255)))

    for tile, (tx, ty) in TILE.items():
        x0, y0 = tx * ts, (3 - ty) * ts
        strength = 7.0 if tile in {"cloth", "cloth2", "cloth3", "mail", "scale"} else 5.0
        if tile in {"gem", "white"}:
            strength = 2.0
        for j in range(ts):
            v = j / (ts - 1)
            for i in range(ts):
                u = i / (ts - 1)
                left = height(tile, u - du, v, i - 1, j)
                right = height(tile, u + du, v, i + 1, j)
                down = height(tile, u, v - du, i, j - 1)
                up = height(tile, u, v + du, i, j + 1)
                dx = (right - left) * 0.5 * strength
                dy = (up - down) * 0.5 * strength
                put(x0 + i, y0 + j, -dx, -dy, 1.0)
    return write_png_rgb(size, size, rgb)


def tile_uv(tile: str, u: float, v: float) -> tuple[float, float]:
    tu, tv = TILE[tile]
    # Godot samples imported PNG textures with V increasing from the image's
    # top edge. TILE uses logical rows counted from the bottom, while the PNG
    # writer stores rows top-down; invert the atlas row here so each material
    # samples its named tile (skin must not land on the scale/brick tile).
    image_row = 3 - tv
    return (tu + 0.02 + u * 0.96) / 4.0, (image_row + 0.02 + v * 0.96) / 4.0


class Mesh:
    def __init__(self, name: str, color, metal=0.08, rough=0.62, tile="steel"):
        self.name = name
        self.color = color
        self.metal = metal
        self.rough = rough
        self.tile = tile
        self.tint = 0.0
        self.pos: list[float] = []
        self.norm: list[float] = []
        self.uv: list[float] = []
        self.idx: list[int] = []
        self.joints: list[int] = []
        self.weights: list[float] = []
        # Matching vertices on UV wrap boundaries must share lighting normals.
        self._normal_seams: list[tuple[int, int]] = []

    def _jw(self, bone: int, parent: int, blend: float, extra=None):
        # Up to 4 normalized influences in JOINTS_0 / WEIGHTS_0 (VEC4).
        items = []
        b = max(0.0, min(1.0, float(blend)))
        if parent < 0 or b >= 0.999:
            items.append((int(bone), 1.0))
        else:
            items.append((int(bone), b))
            items.append((int(parent), 1.0 - b))
        if extra:
            for pair in extra:
                j, w = int(pair[0]), float(pair[1])
                if j >= 0 and w > 1e-5:
                    items.append((j, w))
        merged: dict[int, float] = {}
        for j, w in items:
            merged[j] = merged.get(j, 0.0) + w
        pairs = sorted(merged.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(w for _, w in pairs) or 1.0
        joints = [0, 0, 0, 0]
        weights = [0.0, 0.0, 0.0, 0.0]
        for i, (j, w) in enumerate(pairs):
            joints[i] = j
            weights[i] = w / tot
        return tuple(joints), tuple(weights)

    def vert(self, p, n, uv, bone, parent=-1, blend=1.0, extra=None) -> int:
        i = len(self.pos) // 3
        self.pos.extend(p)
        self.norm.extend(n)
        self.uv.extend(uv)
        j, w = self._jw(bone, parent, blend, extra)
        self.joints.extend(j)
        self.weights.extend(w)
        return i

    def tri(self, a, b, c):
        self.idx.extend((a, b, c))

    def quad(self, a, b, c, d):
        self.idx.extend((a, b, c, a, c, d))

    def recompute_normals(self):
        n = len(self.pos) // 3
        acc = [0.0] * (n * 3)
        p = self.pos
        for k in range(0, len(self.idx), 3):
            ia, ib, ic = self.idx[k], self.idx[k + 1], self.idx[k + 2]
            ax, ay, az = p[ia * 3], p[ia * 3 + 1], p[ia * 3 + 2]
            bx, by, bz = p[ib * 3], p[ib * 3 + 1], p[ib * 3 + 2]
            cx, cy, cz = p[ic * 3], p[ic * 3 + 1], p[ic * 3 + 2]
            ux, uy, uz = bx - ax, by - ay, bz - az
            vx, vy, vz = cx - ax, cy - ay, cz - az
            nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
            for i in (ia, ib, ic):
                acc[i * 3] += nx
                acc[i * 3 + 1] += ny
                acc[i * 3 + 2] += nz
        # The texture seam needs distinct UVs but identical smooth shading.
        # Accumulate face normals from both sides before normalization.
        for left, right in self._normal_seams:
            for axis in range(3):
                combined = acc[left * 3 + axis] + acc[right * 3 + axis]
                acc[left * 3 + axis] = combined
                acc[right * 3 + axis] = combined
        for i in range(n):
            nx, ny, nz = acc[i * 3], acc[i * 3 + 1], acc[i * 3 + 2]
            l = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
            self.norm[i * 3] = nx / l
            self.norm[i * 3 + 1] = ny / l
            self.norm[i * 3 + 2] = nz / l

    def loft_rings(self, rings, segs, bone, parent=-1, cap_start=True, cap_end=True, ring_bones=None):
        """rings: list of (cx,cy,cz, rx, rz, blend, u_v). Local XZ ellipse at each Y-up ring, optional z-forward bulge already in cz/rz.

        ring_bones optionally overrides (bone, parent) per ring, which is how a
        hanging cape is weighted across its three secondary bones without
        splitting the surface into separate lofts.
        """
        if len(rings) < 2:
            return
        start = len(self.pos) // 3
        for ri, ring in enumerate(rings):
            cx, cy, cz, rx, rz, blend, v = ring
            bone_i, parent_i = (bone, parent)
            if ring_bones is not None and ri < len(ring_bones) and ring_bones[ri] is not None:
                bone_i, parent_i = ring_bones[ri]
            for j in range(segs + 1):
                t = j / segs
                a = t * TAU
                x = cx + rx * math.cos(a)
                z = cz + rz * math.sin(a)
                uv = tile_uv(self.tile, t, v)
                self.vert((x, cy, z), (0, 1, 0), uv, bone_i, parent_i, blend)
        stride = segs + 1
        for ri in range(len(rings)):
            self._normal_seams.append((start + ri * stride, start + ri * stride + segs))
        for ri in range(len(rings) - 1):
            for j in range(segs):
                a = start + ri * stride + j
                b = a + 1
                c = start + (ri + 1) * stride + j + 1
                d = start + (ri + 1) * stride + j
                self.quad(a, b, c, d)
        if cap_start:
            cx, cy, cz, rx, rz, blend, v = rings[0]
            cap_bone, cap_parent = (bone, parent)
            if ring_bones is not None and len(ring_bones) > 0 and ring_bones[0] is not None:
                cap_bone, cap_parent = ring_bones[0]
            cidx = self.vert((cx, cy, cz), (0, -1, 0), tile_uv(self.tile, 0.5, v), cap_bone, cap_parent, blend)
            for j in range(segs):
                self.tri(cidx, start + j + 1, start + j)
        if cap_end:
            cx, cy, cz, rx, rz, blend, v = rings[-1]
            base = start + (len(rings) - 1) * stride
            cap_bone, cap_parent = (bone, parent)
            if ring_bones is not None and len(ring_bones) > 0 and ring_bones[-1] is not None:
                cap_bone, cap_parent = ring_bones[-1]
            cidx = self.vert((cx, cy, cz), (0, 1, 0), tile_uv(self.tile, 0.5, v), cap_bone, cap_parent, blend)
            for j in range(segs):
                self.tri(cidx, base + j, base + j + 1)

    def capsule(self, a, b, ra, rb, segs, rings, bone, parent=-1, blend0=0.25, blend1=1.0, flatten=1.0, extra=None):
        ax, b1, b2 = basis_from(vsub(b, a))
        length = vlen(vsub(b, a))
        start = len(self.pos) // 3
        total = rings + 4
        for ri in range(total + 1):
            t = ri / total
            if t < 0.18:
                k = t / 0.18
                ang = math.pi - k * (math.pi * 0.5)
                r = ra * math.sin(ang)
                along = -ra * math.cos(ang)
                blend = blend0
            elif t > 0.82:
                k = (t - 0.82) / 0.18
                ang = (math.pi * 0.5) * k
                r = rb * math.cos(ang)
                along = length + rb * math.sin(ang)
                blend = blend1
            else:
                k = (t - 0.18) / 0.64
                r = ra + (rb - ra) * k
                along = k * length
                blend = blend0 + (blend1 - blend0) * k
            center = vadd(a, vmul(ax, along))
            v = t
            for j in range(segs + 1):
                ang = j / segs * TAU
                offset = vadd(vmul(b1, math.cos(ang) * r), vmul(b2, math.sin(ang) * r * flatten))
                p = vadd(center, offset)
                uv = tile_uv(self.tile, j / segs, v)
                self.vert(p, offset, uv, bone, parent, blend, extra)
        stride = segs + 1
        for ri in range(total + 1):
            self._normal_seams.append((start + ri * stride, start + ri * stride + segs))
        for ri in range(total):
            for j in range(segs):
                a0 = start + ri * stride + j
                b0 = a0 + 1
                c0 = start + (ri + 1) * stride + j + 1
                d0 = start + (ri + 1) * stride + j
                self.quad(a0, b0, c0, d0)

    def ellipsoid(self, c, rx, ry, rz, lat, lon, bone, parent=-1, blend=1.0, squash_y=0.0, extra=None):
        start = len(self.pos) // 3
        for i in range(lat + 1):
            v = i / lat
            phi = v * math.pi
            for j in range(lon + 1):
                u = j / lon
                th = u * TAU
                x = rx * math.sin(phi) * math.cos(th)
                y = ry * math.cos(phi)
                z = rz * math.sin(phi) * math.sin(th)
                if squash_y and y < 0:
                    y *= 1.0 + squash_y
                p = (c[0] + x, c[1] + y, c[2] + z)
                n = vnorm((x / max(rx, 1e-6), y / max(ry, 1e-6), z / max(rz, 1e-6)))
                self.vert(p, n, tile_uv(self.tile, u, v), bone, parent, blend, extra)
        stride = lon + 1
        for i in range(lat + 1):
            self._normal_seams.append((start + i * stride, start + i * stride + lon))
        for i in range(lat):
            for j in range(lon):
                a = start + i * stride + j
                b = a + 1
                c0 = start + (i + 1) * stride + j + 1
                d = start + (i + 1) * stride + j
                self.quad(a, b, c0, d)

    def disc(self, c, nvec, r, segs, bone, parent=-1, blend=1.0, inner=0.0):
        nvec = vnorm(nvec)
        _, b1, b2 = basis_from(nvec)
        start = len(self.pos) // 3
        self.vert(c, nvec, tile_uv(self.tile, 0.5, 0.5), bone, parent, blend)
        for j in range(segs):
            a = j / segs * TAU
            p = vadd(c, vadd(vmul(b1, math.cos(a) * r), vmul(b2, math.sin(a) * r)))
            self.vert(p, nvec, tile_uv(self.tile, math.cos(a) * 0.5 + 0.5, math.sin(a) * 0.5 + 0.5), bone, parent, blend)
        for j in range(segs):
            self.tri(start, start + 1 + j, start + 1 + (j + 1) % segs)

    def torus(self, c, nvec, r_major, r_minor, seg_u, seg_v, bone, parent=-1, blend=1.0):
        nvec = vnorm(nvec)
        _, b1, b2 = basis_from(nvec)
        start = len(self.pos) // 3
        for i in range(seg_u):
            u = i / seg_u
            a = u * TAU
            center = vadd(c, vadd(vmul(b1, math.cos(a) * r_major), vmul(b2, math.sin(a) * r_major)))
            radial = vnorm(vsub(center, c))
            for j in range(seg_v):
                v = j / seg_v
                b = v * TAU
                offset = vadd(vmul(radial, math.cos(b) * r_minor), vmul(nvec, math.sin(b) * r_minor))
                p = vadd(center, offset)
                self.vert(p, offset, tile_uv(self.tile, u, v), bone, parent, blend)
        for i in range(seg_u):
            inext = (i + 1) % seg_u
            for j in range(seg_v):
                jn = (j + 1) % seg_v
                a0 = start + i * seg_v + j
                b0 = start + inext * seg_v + j
                c0 = start + inext * seg_v + jn
                d0 = start + i * seg_v + jn
                self.quad(a0, b0, c0, d0)

    def tube_points(self, pts, radii, segs, bone, parent=-1, blend0=1.0, blend1=1.0, closed=False):
        if len(pts) < 2:
            return
        start = len(self.pos) // 3
        n = len(pts)
        for i, p in enumerate(pts):
            nxt = pts[(i + 1) % n] if closed and i == n - 1 else pts[min(i + 1, n - 1)]
            prv = pts[i - 1] if i else pts[0]
            ax = vnorm(vsub(nxt, prv if i else p))
            _, b1, b2 = basis_from(ax)
            r = radii[i] if i < len(radii) else radii[-1]
            blend = blend0 + (blend1 - blend0) * (i / max(1, n - 1))
            v = i / max(1, n - 1)
            for j in range(segs):
                a = j / segs * TAU
                offset = vadd(vmul(b1, math.cos(a) * r), vmul(b2, math.sin(a) * r))
                self.vert(vadd(p, offset), offset, tile_uv(self.tile, j / segs, v), bone, parent, blend)
        steps = n if closed else n - 1
        for i in range(steps):
            i0 = i
            i1 = (i + 1) % n if closed else i + 1
            for j in range(segs):
                jn = (j + 1) % segs
                a0 = start + i0 * segs + j
                b0 = start + i0 * segs + jn
                c0 = start + i1 * segs + jn
                d0 = start + i1 * segs + j
                self.quad(a0, b0, c0, d0)

    def tube_ellipse(self, pts, rx_list, ry_list, segs, bone, parent=-1, blend0=1.0, blend1=1.0):
        """Tube with elliptical cross-section (rx = side, ry = up). Avoids circular blobs."""
        if len(pts) < 2:
            return
        start = len(self.pos) // 3
        n = len(pts)
        for i, p in enumerate(pts):
            nxt = pts[min(i + 1, n - 1)]
            prv = pts[i - 1] if i else pts[0]
            ax = vnorm(vsub(nxt, prv if i else p))
            up = (0.0, 1.0, 0.0)
            if abs(vdot(ax, up)) > 0.92:
                up = (1.0, 0.0, 0.0)
            b1 = vnorm(vcross(up, ax))
            b2 = vcross(ax, b1)
            rx = rx_list[i] if i < len(rx_list) else rx_list[-1]
            ry = ry_list[i] if i < len(ry_list) else ry_list[-1]
            blend = blend0 + (blend1 - blend0) * (i / max(1, n - 1))
            v = i / max(1, n - 1)
            for j in range(segs):
                a = j / segs * TAU
                offset = vadd(vmul(b1, math.cos(a) * rx), vmul(b2, math.sin(a) * ry))
                self.vert(vadd(p, offset), offset, tile_uv(self.tile, j / segs, v), bone, parent, blend)
        for i in range(n - 1):
            for j in range(segs):
                jn = (j + 1) % segs
                a0 = start + i * segs + j
                b0 = start + i * segs + jn
                c0 = start + (i + 1) * segs + jn
                d0 = start + (i + 1) * segs + j
                self.quad(a0, b0, c0, d0)

    def beam_rect(self, a, b, width, height, bone, parent=-1, blend=1.0):
        """Square timber / plate along a→b. Not a capsule."""
        ax = vnorm(vsub(b, a))
        up = (0.0, 1.0, 0.0)
        if abs(vdot(ax, up)) > 0.92:
            up = (1.0, 0.0, 0.0)
        b1 = vnorm(vcross(up, ax))
        b2 = vcross(ax, b1)
        hw, hh = width * 0.5, height * 0.5
        corners_a = [
            vadd(a, vadd(vmul(b1, -hw), vmul(b2, -hh))),
            vadd(a, vadd(vmul(b1, hw), vmul(b2, -hh))),
            vadd(a, vadd(vmul(b1, hw), vmul(b2, hh))),
            vadd(a, vadd(vmul(b1, -hw), vmul(b2, hh))),
        ]
        corners_b = [
            vadd(b, vadd(vmul(b1, -hw), vmul(b2, -hh))),
            vadd(b, vadd(vmul(b1, hw), vmul(b2, -hh))),
            vadd(b, vadd(vmul(b1, hw), vmul(b2, hh))),
            vadd(b, vadd(vmul(b1, -hw), vmul(b2, hh))),
        ]
        ia = [self.vert(p, vnorm(vsub(p, a)), tile_uv(self.tile, k / 3, 0.05), bone, parent, blend) for k, p in enumerate(corners_a)]
        ib = [self.vert(p, vnorm(vsub(p, b)), tile_uv(self.tile, k / 3, 0.95), bone, parent, blend) for k, p in enumerate(corners_b)]
        self.quad(ia[0], ia[1], ib[1], ib[0])
        self.quad(ia[1], ia[2], ib[2], ib[1])
        self.quad(ia[2], ia[3], ib[3], ib[2])
        self.quad(ia[3], ia[0], ib[0], ib[3])
        self.quad(ia[3], ia[2], ia[1], ia[0])
        self.quad(ib[0], ib[1], ib[2], ib[3])

    def blade(self, origin, direction, length, width, thick, bone, parent=-1, curve=0.0):
        """Flattened diamond blade: 8-vertex spine/edge profile, thickness ~0 at the tip, fuller groove."""
        d = vnorm(direction)
        _, b1, b2 = basis_from(d)
        stations = 8
        start = len(self.pos) // 3
        ring_n = 8
        for i in range(stations):
            t = i / (stations - 1)
            # Width stays readable until the last third, then pinches to a point.
            wt = width * 0.5 * (1.0 - t ** 1.25)
            th = thick * 0.5 * ((1.0 - t) ** 1.45)
            if i == stations - 1:
                wt = max(0.0012, width * 0.018)
                th = max(0.0006, thick * 0.02)
            along = vadd(origin, vmul(d, t * length))
            along = vadd(along, vmul(b1, curve * t * t))
            fw = wt * 0.20
            fth = th * 0.38
            # Left edge, upper face, fuller dip, upper face, right edge, then the underside.
            profile = (
                (-wt, 0.0),
                (-wt * 0.32, th),
                (0.0, fth),
                (wt * 0.32, th),
                (wt, 0.0),
                (wt * 0.32, -th),
                (0.0, -fth),
                (-wt * 0.32, -th),
            )
            for k, (px, py) in enumerate(profile):
                p = vadd(along, vadd(vmul(b1, px), vmul(b2, py)))
                uv = tile_uv(self.tile, k / max(1, ring_n - 1), t)
                self.vert(p, (0, 1, 0), uv, bone, parent, 1.0)
        for i in range(stations - 1):
            for k in range(ring_n):
                kn = (k + 1) % ring_n
                a0 = start + i * ring_n + k
                b0 = start + i * ring_n + kn
                c0 = start + (i + 1) * ring_n + kn
                d0 = start + (i + 1) * ring_n + k
                self.quad(a0, b0, c0, d0)
        # Sharp tip cap.
        tip = vadd(origin, vmul(d, length))
        tip = vadd(tip, vmul(b1, curve))
        tidx = self.vert(tip, d, tile_uv(self.tile, 0.5, 1.0), bone, parent, 1.0)
        base = start + (stations - 1) * ring_n
        for k in range(ring_n):
            self.tri(tidx, base + k, base + (k + 1) % ring_n)
        # Ricasso / forte cap at the guard.
        gidx = self.vert(origin, vmul(d, -1.0), tile_uv(self.tile, 0.5, 0.0), bone, parent, 1.0)
        for k in range(ring_n):
            self.tri(gidx, start + (k + 1) % ring_n, start + k)

    def hemisphere(self, c, r, nvec, lat, lon, bone, parent=-1, blend=1.0):
        nvec = vnorm(nvec)
        _, b1, b2 = basis_from(nvec)
        start = len(self.pos) // 3
        for i in range(lat + 1):
            v = i / lat
            phi = v * (math.pi * 0.5)
            for j in range(lon):
                u = j / lon
                th = u * TAU
                radial = vadd(vadd(vmul(b1, math.sin(phi) * math.cos(th)), vmul(b2, math.sin(phi) * math.sin(th))), vmul(nvec, math.cos(phi)))
                p = vadd(c, vmul(radial, r))
                self.vert(p, radial, tile_uv(self.tile, u, v), bone, parent, blend)
        for i in range(lat):
            for j in range(lon):
                jn = (j + 1) % lon
                a = start + i * lon + j
                b = start + i * lon + jn
                c0 = start + (i + 1) * lon + jn
                d = start + (i + 1) * lon + j
                self.quad(a, b, c0, d)


def world_pos(bones, idx):
    x = y = z = 0.0
    chain = []
    i = idx
    guard = 0
    while i >= 0 and guard < 32:
        chain.append(i)
        i = bones[i].get("parent", -1)
        guard += 1
    for i in reversed(chain):
        t = bones[i].get("translation", [0.0, 0.0, 0.0])
        x += t[0]
        y += t[1]
        z += t[2]
    return x, y, z


def write_skinned_glb(path: Path, bones, meshes, animations, joint_names, image_png: bytes | None, normal_png: bytes | None = None):
    name_to_idx = {b["name"]: i for i, b in enumerate(bones)}
    joint_nodes = [name_to_idx[n] for n in joint_names]
    joint_lookup = {node: ji for ji, node in enumerate(joint_nodes)}
    for m in meshes:
        rem = []
        for k in range(0, len(m.joints), 4):
            quad = m.joints[k : k + 4]
            rem.extend(joint_lookup.get(j, 0) for j in quad)
        m.joints = rem
        m.recompute_normals()

    parents = {i: b.get("parent", -1) for i, b in enumerate(bones)}

    def wpos(idx):
        return world_pos(bones, idx)

    bin_blob = bytearray()
    views = []
    accessors = []

    def add_accessor(data: bytes, ctype, count, typ, mv=None):
        pad = (4 - (len(bin_blob) % 4)) % 4
        bin_blob.extend(b"\x00" * pad)
        offset = len(bin_blob)
        bin_blob.extend(data)
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(data)})
        acc = {"bufferView": len(views) - 1, "componentType": ctype, "count": count, "type": typ}
        if mv:
            acc["min"], acc["max"] = mv
        accessors.append(acc)
        return len(accessors) - 1

    tex_index = None
    normal_tex_index = None
    images = []
    textures = []
    if image_png:
        pad = (4 - (len(bin_blob) % 4)) % 4
        bin_blob.extend(b"\x00" * pad)
        img_off = len(bin_blob)
        bin_blob.extend(image_png)
        img_view = len(views)
        views.append({"buffer": 0, "byteOffset": img_off, "byteLength": len(image_png)})
        images.append({"bufferView": img_view, "mimeType": "image/png", "name": "albedo_atlas"})
        textures.append({"source": 0, "name": "albedo_atlas"})
        tex_index = 0
    if normal_png:
        pad = (4 - (len(bin_blob) % 4)) % 4
        bin_blob.extend(b"\x00" * pad)
        normal_off = len(bin_blob)
        bin_blob.extend(normal_png)
        normal_view = len(views)
        views.append({"buffer": 0, "byteOffset": normal_off, "byteLength": len(normal_png)})
        images.append({"bufferView": normal_view, "mimeType": "image/png", "name": "surface_normal_atlas"})
        textures.append({"source": len(images) - 1, "name": "surface_normal_atlas"})
        normal_tex_index = len(textures) - 1

    # Keep the skinned geometry merged by physical surface family instead of
    # assigning one generic plastic-looking material to skin, cloth and steel.
    # Each primitive still shares the same atlas, skeleton and animation data.
    # Keep each forged finish physically distinct. The former single bright
    # forged profile made steel, mail and bronze share an overly metallic,
    # low-roughness response; on mobile forward lighting this clipped plate
    # highlights toward featureless white. More conservative values preserve
    # readable material color without dimming the scene or changing its lights.
    surface_profiles = {
        # Six shared material families cap mobile draw calls while preserving
        # distinct physical response for organic, cloth, leather, forged metal,
        # gold and gems. Steel/mail/iron/bronze/scale retain their own atlas
        # colors and normal detail inside the shared forged-metal profile.
        "organic": (0.00, 0.86, {"skin", "horse", "fur"}),
        "fabric": (0.00, 0.88, {"cloth", "cloth2", "cloth3", "white", "wood"}),
        "leather": (0.02, 0.78, {"leather"}),
        "forged": (0.62, 0.45, {"steel", "iron", "bronze", "mail", "scale"}),
        "gold": (0.66, 0.42, {"gold"}),
        "gem": (0.12, 0.30, {"gem"}),
    }

    def profile_for(mesh):
        tile = str(getattr(mesh, "tile", "steel")).lower()
        for profile_name, (_metal, _rough, tiles) in surface_profiles.items():
            if tile in tiles:
                return profile_name, _metal, _rough
        return "fabric", 0.0, 0.88

    groups = {}
    part_names = []
    need_double = False
    for m in meshes:
        if not m.idx:
            continue
        part_names.append(m.name)
        if m.name in ("cape", "hood", "hair", "wing", "banner"):
            need_double = True
        profile_name, metallic, roughness = profile_for(m)
        group = groups.setdefault(profile_name, {
            "metallic": metallic, "roughness": roughness,
            "pos": [], "norm": [], "uv": [], "joints": [],
            "weights": [], "colors": [], "dye": [], "idx": [],
        })
        base = len(group["pos"]) // 3
        group["pos"].extend(m.pos)
        group["norm"].extend(m.norm)
        group["uv"].extend(m.uv)
        group["joints"].extend(m.joints)
        group["weights"].extend(m.weights)
        cr, cg, cb = float(m.color[0]), float(m.color[1]), float(m.color[2])
        tint = max(0.0, min(1.0, float(getattr(m, "tint", 0.0))))
        for _ in range(len(m.pos) // 3):
            # glTF COLOR_0 alpha is opacity, never a faction mask. Keep every
            # vertex fully opaque and store the dye weight in TEXCOORD_1.x.
            group["colors"].extend((cr, cg, cb, 1.0))
            group["dye"].extend((tint, 0.0))
        group["idx"].extend(i + base for i in m.idx)

    if not groups:
        raise RuntimeError("no mesh primitives to write")

    materials = []
    primitives = []
    for profile_name, group in groups.items():
        pos = group["pos"]
        norm = group["norm"]
        uv = group["uv"]
        joints = group["joints"]
        weights = group["weights"]
        colors = group["colors"]
        dye = group["dye"]
        idx = group["idx"]
        if not idx:
            continue
        if max(idx) > 65535:
            raise RuntimeError(f"{profile_name} surface exceeds u16 vertex range")
        px, py, pz = pos[0::3], pos[1::3], pos[2::3]
        ai = add_accessor(pack_f32(pos), 5126, len(pos) // 3, "VEC3",
                          ([min(px), min(py), min(pz)], [max(px), max(py), max(pz)]))
        an = add_accessor(pack_f32(norm), 5126, len(norm) // 3, "VEC3")
        au = add_accessor(pack_f32(uv), 5126, len(uv) // 2, "VEC2")
        aj = add_accessor(pack_u16(joints), 5123, len(joints) // 4, "VEC4")
        aw = add_accessor(pack_f32(weights), 5126, len(weights) // 4, "VEC4")
        ac = add_accessor(pack_f32(colors), 5126, len(colors) // 4, "VEC4")
        adye = add_accessor(pack_f32(dye), 5126, len(dye) // 2, "VEC2")
        ad = add_accessor(pack_u16(idx), 5123, len(idx), "SCALAR")

        pbr = {
            "baseColorFactor": [1.0, 1.0, 1.0, 1.0],
            "metallicFactor": group["metallic"],
            "roughnessFactor": group["roughness"],
        }
        if tex_index is not None:
            pbr["baseColorTexture"] = {"index": tex_index}
        mat = {"name": f"{profile_name}_surface", "pbrMetallicRoughness": pbr}
        if normal_tex_index is not None:
            # Weave and grain must survive the GLES3 screen door, so fabric and
            # leather normals run stronger than the forged plates (whose specular
            # is already busy and would shimmer at distance).
            normal_scale = {"organic": 0.24, "fabric": 0.72, "leather": 0.58, "forged": 0.42, "gold": 0.20, "gem": 0.10}.get(profile_name, 0.30)
            mat["normalTexture"] = {"index": normal_tex_index, "scale": normal_scale}
        if need_double:
            mat["doubleSided"] = True
        material_index = len(materials)
        materials.append(mat)
        primitives.append({
            "attributes": {
                "POSITION": ai,
                "NORMAL": an,
                "TEXCOORD_0": au,
                "TEXCOORD_1": adye,
                "JOINTS_0": aj,
                "WEIGHTS_0": aw,
                "COLOR_0": ac,
            },
            "indices": ad,
            "material": material_index,
        })


    ibm = []
    for jn in joint_nodes:
        wx, wy, wz = wpos(jn)
        ibm.extend([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -wx, -wy, -wz, 1])
    ibm_acc = add_accessor(pack_f32(ibm), 5126, len(joint_nodes), "MAT4")

    gl_nodes = []
    for i, b in enumerate(bones):
        n = {"name": b["name"]}
        if "translation" in b:
            n["translation"] = list(b["translation"])
        kids = [j for j, p in parents.items() if p == i]
        if kids:
            n["children"] = kids
        gl_nodes.append(n)
    mesh_node = len(gl_nodes)
    gl_nodes.append({"name": "Body", "mesh": 0, "skin": 0})
    gl_nodes[0].setdefault("children", []).append(mesh_node)

    anims = []
    for anim in animations:
        chans, samps = [], []
        for ch in anim["channels"]:
            times = ch["times"]
            values = ch["values"]
            at = add_accessor(pack_f32(times), 5126, len(times), "SCALAR", ([min(times)], [max(times)]))
            typ = "VEC4" if ch["path"] == "rotation" else "VEC3"
            av = add_accessor(pack_f32(values), 5126, len(times), typ)
            samps.append({"input": at, "output": av, "interpolation": "LINEAR"})
            chans.append({"sampler": len(samps) - 1, "target": {"node": ch["node"], "path": ch["path"]}})
        anims.append({"name": anim["name"], "channels": chans, "samplers": samps})

    gjson = {
        "asset": {"version": "2.0", "generator": "MalekWars organic GLB"},
        "scene": 0,
        "scenes": [{"nodes": [0], "name": "Scene"}],
        "nodes": gl_nodes,
        "meshes": [{"name": "skinned", "primitives": primitives, "extras": {"malek_parts": part_names}}],
        "materials": materials,
        "skins": [{"name": "rigSkin", "joints": joint_nodes, "inverseBindMatrices": ibm_acc, "skeleton": 0}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": 0}],
    }
    if anims:
        gjson["animations"] = anims
    if images:
        gjson["images"] = images
        gjson["textures"] = textures

    gjson["buffers"][0]["byteLength"] = len(bin_blob) + (4 - (len(bin_blob) % 4)) % 4
    raw = json.dumps(gjson, separators=(",", ":")).encode("utf-8")
    json_pad = (4 - (len(raw) % 4)) % 4
    raw += b" " * json_pad
    bin_pad = (4 - (len(bin_blob) % 4)) % 4
    bin_blob.extend(b"\x00" * bin_pad)
    total = 12 + 8 + len(raw) + 8 + len(bin_blob)
    out = bytearray()
    out.extend(struct.pack("<4sII", b"glTF", 2, total))
    out.extend(struct.pack("<I4s", len(raw), b"JSON"))
    out.extend(raw)
    out.extend(struct.pack("<I4s", len(bin_blob), b"BIN\x00"))
    out.extend(bin_blob)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(out)
    return path
