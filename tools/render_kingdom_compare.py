#!/usr/bin/env python3
"""CPU iso stills of the kingdom layout using the same camera as KingdomController.

This is not a Godot GLES screenshot (no engine binary in this sandbox). It
rasterizes the same coordinates EnvironmentBuilder / MeshFactory / KingdomController
use: IsoCamera distance=24, height_ratio=0.92, yaw=42, fov=34, focus=(0,0,1.5).
"""
from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "preview" / "shots"

# KingdomController camera
FOCUS = (0.0, 0.0, 1.5)
DISTANCE = 24.0
HEIGHT_RATIO = 0.92
YAW = math.radians(42.0)
FOV = math.radians(34.0)


def write_png(path: Path, w: int, h: int, rgb: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    raw = bytearray()
    row = w * 3
    for y in range(h):
        raw.append(0)
        raw.extend(rgb[y * row : (y + 1) * row])
    out = bytearray(b"\x89PNG\r\n\x1a\n")
    out += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    out += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
    out += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bytes(out))


def cam_basis():
    cy = math.cos(YAW)
    sy = math.sin(YAW)
    cam = (
        FOCUS[0] + sy * DISTANCE * 0.72,
        FOCUS[1] + DISTANCE * HEIGHT_RATIO,
        FOCUS[2] + cy * DISTANCE * 0.72,
    )
    look = (FOCUS[0], 0.4, FOCUS[2])
    fx, fy, fz = look[0] - cam[0], look[1] - cam[1], look[2] - cam[2]
    fl = math.sqrt(fx * fx + fy * fy + fz * fz) or 1.0
    fx, fy, fz = fx / fl, fy / fl, fz / fl
    # right = forward × world_up, then true up
    rx, ry, rz = fy * 0.0 - fz * 1.0, fz * 0.0 - fx * 0.0, fx * 1.0 - fy * 0.0
    rl = math.sqrt(rx * rx + ry * ry + rz * rz) or 1.0
    rx, ry, rz = rx / rl, ry / rl, rz / rl
    ux, uy, uz = ry * fz - rz * fy, rz * fx - rx * fz, rx * fy - ry * fx
    return cam, (fx, fy, fz), (rx, ry, rz), (ux, uy, uz)


def project(p, cam, f, r, u, w, h):
    vx, vy, vz = p[0] - cam[0], p[1] - cam[1], p[2] - cam[2]
    x = vx * r[0] + vy * r[1] + vz * r[2]
    y = vx * u[0] + vy * u[1] + vz * u[2]
    z = vx * f[0] + vy * f[1] + vz * f[2]
    if z <= 0.2:
        return None
    aspect = w / float(h)
    fsc = 1.0 / math.tan(FOV * 0.5)
    sx = int((x * fsc / (z * aspect) * 0.5 + 0.5) * w)
    sy = int((-y * fsc / z * 0.5 + 0.5) * h)
    return sx, sy, z


def shade(col, n, light=(0.45, 0.82, -0.35)):
    ll = math.sqrt(sum(v * v for v in light)) or 1.0
    ndl = 0.42 + 0.58 * max(0.0, (n[0] * light[0] + n[1] * light[1] + n[2] * light[2]) / ll)
    return (
        min(255, int(col[0] * ndl)),
        min(255, int(col[1] * ndl)),
        min(255, int(col[2] * ndl)),
    )


def fill_tri(rgb, zbuf, w, h, pts, col):
    (x0, y0, z0), (x1, y1, z1), (x2, y2, z2) = pts
    minx, maxx = max(0, min(x0, x1, x2)), min(w - 1, max(x0, x1, x2))
    miny, maxy = max(0, min(y0, y1, y2)), min(h - 1, max(y0, y1, y2))
    den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
    if abs(den) < 1e-6:
        return
    for y in range(miny, maxy + 1):
        for x in range(minx, maxx + 1):
            w0 = ((y1 - y2) * (x - x2) + (x2 - x1) * (y - y2)) / den
            w1 = ((y2 - y0) * (x - x2) + (x0 - x2) * (y - y2)) / den
            w2 = 1.0 - w0 - w1
            if w0 < 0 or w1 < 0 or w2 < 0:
                continue
            z = w0 * z0 + w1 * z1 + w2 * z2
            i = y * w + x
            if z < zbuf[i]:
                zbuf[i] = z
                o = i * 3
                rgb[o], rgb[o + 1], rgb[o + 2] = col


def add_tri(tris, a, b, c, col):
    ax, ay, az = b[0] - a[0], b[1] - a[1], b[2] - a[2]
    bx, by, bz = c[0] - a[0], c[1] - a[1], c[2] - a[2]
    nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
    nl = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
    tris.append((a, b, c, shade(col, (nx / nl, ny / nl, nz / nl))))


def box(tris, c, s, col):
    hx, hy, hz = s[0] * 0.5, s[1] * 0.5, s[2] * 0.5
    x, y, z = c
    p = [
        (x - hx, y - hy, z - hz),
        (x + hx, y - hy, z - hz),
        (x + hx, y + hy, z - hz),
        (x - hx, y + hy, z - hz),
        (x - hx, y - hy, z + hz),
        (x + hx, y - hy, z + hz),
        (x + hx, y + hy, z + hz),
        (x - hx, y + hy, z + hz),
    ]
    faces = ((0, 1, 2, 3), (5, 4, 7, 6), (4, 0, 3, 7), (1, 5, 6, 2), (3, 2, 6, 7), (4, 5, 1, 0))
    for a, b, c, d in faces:
        add_tri(tris, p[a], p[b], p[c], col)
        add_tri(tris, p[a], p[c], p[d], col)


def cyl_approx(tris, c, r, h, col, segs=8):
    x, y, z = c
    top = []
    bot = []
    for i in range(segs):
        a = i * 2 * math.pi / segs
        px, pz = x + math.cos(a) * r, z + math.sin(a) * r
        top.append((px, y + h * 0.5, pz))
        bot.append((px, y - h * 0.5, pz))
    for i in range(segs):
        j = (i + 1) % segs
        add_tri(tris, bot[i], bot[j], top[j], col)
        add_tri(tris, bot[i], top[j], top[i], col)


def height(x, z, hills: bool) -> float:
    dist = math.hypot(x, z)
    if not hills:
        return 0.0
    h = math.sin(x * 0.11 + 0.4) * 0.55 + math.cos(z * 0.09) * 0.42
    relief = max(0.0, min(1.0, (dist - 17.5) / 8.0))
    if abs(x) < 2.2:
        h *= 0.12
    return h * relief


def ground_grid(tris, hills: bool, dirt_band: bool, stone_plaza: bool, pond: bool):
    res = 28
    sx, sz = 64.0, 56.0
    grass, dirt, stone, water = (118, 176, 72), (132, 104, 64), (214, 198, 168), (48, 138, 186)
    pts = []
    cols = []
    for iz in range(res + 1):
        rowp = []
        rowc = []
        for ix in range(res + 1):
            x = (ix / res - 0.5) * sx
            z = (iz / res - 0.5) * sz
            y = height(x, z, hills)
            c = grass
            if dirt_band and abs(x) < 2.1:
                c = dirt
            if stone_plaza and abs(x) < 5.5 and abs(z) < 5.5:
                c = stone
                y = 0.03
            if pond and abs(x - 12.8) < 3.2 and abs(z + 8.6) < 2.3:
                c = water
                y = 0.04
            rowp.append((x, y, z))
            rowc.append(c)
        pts.append(rowp)
        cols.append(rowc)
    for iz in range(res):
        for ix in range(res):
            c = cols[iz][ix]
            add_tri(tris, pts[iz][ix], pts[iz][ix + 1], pts[iz + 1][ix], c)
            add_tri(tris, pts[iz][ix + 1], pts[iz + 1][ix + 1], pts[iz + 1][ix], c)


def keep(tris):
    stone, roof, wood = (210, 198, 176), (176, 96, 64), (90, 58, 30)
    box(tris, (0, 1.15, -0.55), (3.25, 2.3, 2.65), stone)
    box(tris, (0, 2.25, -0.55), (3.55, 0.18, 2.9), (232, 210, 164))
    box(tris, (0, 0.76, 0.82), (0.82, 1.52, 0.16), wood)
    for s in (-1, 1):
        cyl_approx(tris, (s * 3.5, 1.62, 3.5), 0.72, 3.25, stone, 10)
        box(tris, (s * 3.5, 4.25, 3.5), (1.4, 1.1, 1.4), roof)


def props(tris):
    wood, cloth, steel, stone = (107, 68, 36), (26, 87, 82), (90, 96, 104), (200, 191, 176)
    # well at (2.4, 3.1)
    cyl_approx(tris, (2.4, 0.32, 3.1), 0.62, 0.64, stone, 10)
    cyl_approx(tris, (2.4, 0.28, 3.1), 0.42, 0.2, (40, 70, 90), 8)
    box(tris, (2.4, 1.62, 3.1), (1.05, 0.08, 0.12), wood)
    # cart at (1.1, 11.2)
    box(tris, (1.1, 0.42, 11.2), (1.55, 0.10, 0.82), wood)
    for wz in (-0.48, 0.48):
        for wx in (-0.42, 0.42):
            cyl_approx(tris, (1.1 + wx, 0.28, 11.2 + wz), 0.26, 0.08, (74, 48, 24), 8)
    # stalls
    for x, z in ((-5.6, 2.4), (6.2, 2.8), (-3.2, -4.4)):
        box(tris, (x, 0.52, z), (1.55, 0.08, 0.85), wood)
        box(tris, (x, 1.28, z), (1.7, 0.16, 1.05), cloth)
    # barrels / crates — warehouse / workshop
    for x, z, barrel in ((-4.6, 6.4, True), (-3.8, 6.8, False), (4.4, 6.2, True), (12.2, 3.6, False)):
        if barrel:
            cyl_approx(tris, (x, 0.38, z), 0.28, 0.76, wood, 8)
        else:
            box(tris, (x, 0.28, z), (0.62, 0.52, 0.58), (122, 85, 48))


def giant_dirt_road(tris):
    dirt = (105, 84, 50)
    box(tris, (0, 0.03, 0), (4.2, 0.04, 56), dirt)


def render(path: Path, after: bool) -> None:
    w, h = 960, 720
    sky = (122, 184, 235)
    rgb = bytearray([sky[0], sky[1], sky[2]] * (w * h))
    zbuf = [1e9] * (w * h)
    tris = []
    ground_grid(tris, hills=after, dirt_band=True, stone_plaza=after, pond=after)
    if not after:
        giant_dirt_road(tris)
        box(tris, (0, 0.03, 0), (11, 0.02, 11), (140, 117, 82))
    keep(tris)
    if after:
        props(tris)
    cam, f, r, u = cam_basis()
    for a, b, c, col in tris:
        pa, pb, pc = project(a, cam, f, r, u, w, h), project(b, cam, f, r, u, w, h), project(c, cam, f, r, u, w, h)
        if pa and pb and pc:
            fill_tri(rgb, zbuf, w, h, (pa, pb, pc), col)
    write_png(path, w, h, rgb)
    print("wrote", path, "tris", len(tris))


def main() -> None:
    render(OUT / "kingdom_before_iso.png", after=False)
    render(OUT / "kingdom_after_iso.png", after=True)


if __name__ == "__main__":
    main()
