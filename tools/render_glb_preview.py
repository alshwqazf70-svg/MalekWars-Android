#!/usr/bin/env python3
"""CPU Lambert preview of a GLB bind-pose mesh (front / side / back / three-quarter)."""
from __future__ import annotations

import json
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "preview" / "shots"


def write_png_rgb(w, h, rgb: bytearray) -> bytes:
    def chunk(tag, data):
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
    return bytes(out)


def parse_glb(path: Path):
    data = path.read_bytes()
    off = 12
    js = None
    blob = b""
    while off + 8 <= len(data):
        clen, ctype = struct.unpack_from("<I4s", data, off)
        chunk = data[off + 8 : off + 8 + clen]
        off += 8 + clen
        if ctype == b"JSON":
            js = json.loads(chunk)
        elif ctype == b"BIN\x00":
            blob = chunk
    return js, blob


def acc_bytes(js, blob, ai):
    acc = js["accessors"][ai]
    view = js["bufferViews"][acc["bufferView"]]
    off = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    ctype = acc["componentType"]
    typ = acc["type"]
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[typ]
    size = {5126: 4, 5123: 2, 5125: 4, 5121: 1}[ctype]
    count = acc["count"]
    raw = blob[off : off + count * ncomp * size]
    if ctype == 5126:
        vals = struct.unpack("<" + "f" * (count * ncomp), raw)
    elif ctype == 5123:
        vals = struct.unpack("<" + "H" * (count * ncomp), raw)
    else:
        raise RuntimeError("unsupported accessor")
    return vals, count, ncomp, acc


def collect_tris(js, blob, team_col=None):
    tris = []
    mats = js.get("materials", [])
    for mesh in js.get("meshes", []):
        for prim in mesh.get("primitives", []):
            attrs = prim["attributes"]
            pos, npos, _, _ = acc_bytes(js, blob, attrs["POSITION"])
            nrm, _, _, _ = acc_bytes(js, blob, attrs["NORMAL"])
            idx, nidx, _, _ = acc_bytes(js, blob, prim["indices"])
            mi = prim.get("material", 0)
            base_col = (0.7, 0.7, 0.7)
            metal = 0.1
            if mi < len(mats):
                pbr = mats[mi].get("pbrMetallicRoughness", {})
                bf = pbr.get("baseColorFactor", [0.7, 0.7, 0.7, 1])
                base_col = (bf[0], bf[1], bf[2])
                metal = float(pbr.get("metallicFactor", 0.1))
            vertex_colors = None
            color_width = 4
            if "COLOR_0" in attrs:
                vertex_colors, _, color_width, _ = acc_bytes(js, blob, attrs["COLOR_0"])

            def vertex_color(index):
                if vertex_colors is None:
                    return base_col
                offset = index * color_width
                rgb = [
                    max(0.0, min(1.0, vertex_colors[offset + channel] * base_col[channel]))
                    for channel in range(3)
                ]
                if team_col is not None and color_width >= 4:
                    w = max(0.0, min(1.0, vertex_colors[offset + 3]))
                    if w > 0.001:
                        rgb = [rgb[i] * (1.0 - w * 0.86) + team_col[i] * (w * 0.86) for i in range(3)]
                return tuple(max(0.0, min(1.0, c)) for c in rgb)

            for t in range(0, nidx, 3):
                ia, ib, ic = idx[t], idx[t + 1], idx[t + 2]
                tris.append(
                    (
                        (pos[ia * 3], pos[ia * 3 + 1], pos[ia * 3 + 2]),
                        (pos[ib * 3], pos[ib * 3 + 1], pos[ib * 3 + 2]),
                        (pos[ic * 3], pos[ic * 3 + 1], pos[ic * 3 + 2]),
                        (nrm[ia * 3], nrm[ia * 3 + 1], nrm[ia * 3 + 2]),
                        (nrm[ib * 3], nrm[ib * 3 + 1], nrm[ib * 3 + 2]),
                        (nrm[ic * 3], nrm[ic * 3 + 1], nrm[ic * 3 + 2]),
                        vertex_color(ia),
                        vertex_color(ib),
                        vertex_color(ic),
                        metal,
                    )
                )
    return tris


def rot_y(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c)


def render(tris, yaw, w=480, h=540, bg=(36, 42, 48)):
    rgb = bytearray(w * h * 3)
    zbuf = [1e9] * (w * h)
    for i in range(w * h):
        rgb[i * 3 : i * 3 + 3] = bytes(bg)
        # gradient
        y = i // w
        t = y / h
        rgb[i * 3] = int(bg[0] * (1 - t) + 18 * t)
        rgb[i * 3 + 1] = int(bg[1] * (1 - t) + 22 * t)
        rgb[i * 3 + 2] = int(bg[2] * (1 - t) + 28 * t)

    xs, ys, zs = [], [], []
    rt = []
    for tri in tris:
        a, b, c, na, nb, nc, ca, cb, cc, metal = tri
        a, b, c = rot_y(a, yaw), rot_y(b, yaw), rot_y(c, yaw)
        na, nb, nc = rot_y(na, yaw), rot_y(nb, yaw), rot_y(nc, yaw)
        rt.append((a, b, c, na, nb, nc, ca, cb, cc, metal))
        for p in (a, b, c):
            xs.append(p[0])
            ys.append(p[1])
            zs.append(p[2])
    minx, maxx = min(xs), max(xs)
    miny, maxy = min(ys), max(ys)
    minz, maxz = min(zs), max(zs)
    cx, cy = (minx + maxx) * 0.5, (miny + maxy) * 0.5
    span = max(maxx - minx, maxy - miny, 0.2) * 1.18
    scale = (min(w, h) * 0.84) / span
    light = (0.45, 0.75, 0.48)
    llen = math.sqrt(sum(v * v for v in light))
    light = (light[0] / llen, light[1] / llen, light[2] / llen)
    fill = (-0.55, 0.25, 0.35)
    fl = math.sqrt(sum(v * v for v in fill))
    fill = (fill[0] / fl, fill[1] / fl, fill[2] / fl)
    rim = (-0.2, 0.2, -0.9)

    def proj(p):
        x = int((p[0] - cx) * scale + w * 0.5)
        y = int(h * 0.78 - (p[1] - miny) * scale)
        return x, y, p[2]

    def ndot(n, l):
        return max(0.0, n[0] * l[0] + n[1] * l[1] + n[2] * l[2])

    def nrm(n):
        l = math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]) or 1.0
        return (n[0] / l, n[1] / l, n[2] / l)

    for a, b, c, na, nb, nc, ca, cb, cc, metal in rt:
        # backface in view (looking -Z after yaw... we view from +Z)
        ab = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
        ac = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
        fn = (ab[1] * ac[2] - ab[2] * ac[1], ab[2] * ac[0] - ab[0] * ac[2], ab[0] * ac[1] - ab[1] * ac[0])
        pa, pb, pc = proj(a), proj(b), proj(c)
        minxi = max(0, min(pa[0], pb[0], pc[0]))
        maxxi = min(w - 1, max(pa[0], pb[0], pc[0]))
        minyi = max(0, min(pa[1], pb[1], pc[1]))
        maxyi = min(h - 1, max(pa[1], pb[1], pc[1]))
        area = (pb[0] - pa[0]) * (pc[1] - pa[1]) - (pc[0] - pa[0]) * (pb[1] - pa[1])
        if abs(area) < 0.5:
            continue
        na, nb, nc = nrm(na), nrm(nb), nrm(nc)
        for y in range(minyi, maxyi + 1):
            for x in range(minxi, maxxi + 1):
                w0 = (pb[0] - pa[0]) * (y - pa[1]) - (pb[1] - pa[1]) * (x - pa[0])
                w1 = (pc[0] - pb[0]) * (y - pb[1]) - (pc[1] - pb[1]) * (x - pb[0])
                w2 = (pa[0] - pc[0]) * (y - pc[1]) - (pa[1] - pc[1]) * (x - pc[0])
                if area < 0:
                    if w0 > 0 or w1 > 0 or w2 > 0:
                        continue
                else:
                    if w0 < 0 or w1 < 0 or w2 < 0:
                        continue
                u = w1 / area
                v = w2 / area
                ww = 1 - u - v
                z = u * pa[2] + v * pb[2] + ww * pc[2]
                pix = y * w + x
                if z >= zbuf[pix]:
                    continue
                zbuf[pix] = z
                nx = u * na[0] + v * nb[0] + ww * nc[0]
                ny = u * na[1] + v * nb[1] + ww * nc[1]
                nz = u * na[2] + v * nb[2] + ww * nc[2]
                n = nrm((nx, ny, nz))
                diff = 0.22 + 0.72 * ndot(n, light) + 0.28 * ndot(n, fill)
                col = tuple(ww * ca[k] + u * cb[k] + v * cc[k] for k in range(3))
                spec = (ndot(n, light) ** 12) * (0.15 + 0.55 * metal)
                r = min(255, int((col[0] * diff + spec) * 255))
                g = min(255, int((col[1] * diff + spec) * 255))
                b = min(255, int((col[2] * diff + spec) * 255))
                rgb[pix * 3] = r
                rgb[pix * 3 + 1] = g
                rgb[pix * 3 + 2] = b
    return write_png_rgb(w, h, rgb)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    names = [
        "swordsman",
        "spearman",
        "shield",
        "archer",
        "crossbow",
        "knight",
        "rider",
        "mage",
        "bandit",
        "hero_malik",
        "hero_layla",
        "hero_zahra",
        "hero_wardun",
        "hero_rami",
        "hero_faris",
        "wolf",
        "spider",
        "giant",
        "dragon",
        "catapult",
        "ballista",
        "ram",
        "trebuchet",
    ]
    views = [("front", math.pi), ("side", math.pi / 2), ("back", 0.0), ("quarter", math.pi + 0.7)]
    for name in names:
        path = ROOT / "assets" / "models" / "malek" / f"{name}.glb"
        js, blob = parse_glb(path)
        tris = collect_tris(js, blob)
        print(name, "tris", len(tris), "images", len(js.get("images", [])), "tex", len(js.get("textures", [])))
        for vname, yaw in views:
            png = render(tris, yaw)
            outp = OUT / f"{name}_{vname}.png"
            outp.write_bytes(png)
            print(" wrote", outp, len(png))
    sword = ROOT / "assets" / "models" / "malek" / "swordsman.glb"
    js, blob = parse_glb(sword)
    for tag, col in (("blue", (0.14, 0.38, 0.82)), ("red", (0.82, 0.14, 0.14))):
        tris = collect_tris(js, blob, team_col=col)
        for vname, yaw in (("front", math.pi), ("quarter", math.pi + 0.7)):
            png = render(tris, yaw)
            outp = OUT / f"swordsman_{tag}_{vname}.png"
            outp.write_bytes(png)
            print(" wrote", outp, len(png))


if __name__ == "__main__":
    main()
