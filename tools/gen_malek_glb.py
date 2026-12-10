#!/usr/bin/env python3
"""Original Malek Wars character/horse GLB exporter (glTF 2.0). No third-party meshes."""
from __future__ import annotations

import json
import math
import os
import struct
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets" / "models" / "malek"


def _q_from_euler(x_deg: float, y_deg: float, z_deg: float) -> list[float]:
    x, y, z = map(math.radians, (x_deg, y_deg, z_deg))
    cx, sx = math.cos(x * 0.5), math.sin(x * 0.5)
    cy, sy = math.cos(y * 0.5), math.sin(y * 0.5)
    cz, sz = math.cos(z * 0.5), math.sin(z * 0.5)
    # XYZ
    qx = sx * cy * cz + cx * sy * sz
    qy = cx * sy * cz - sx * cy * sz
    qz = cx * cy * sz + sx * sy * cz
    qw = cx * cy * cz - sx * sy * sz
    return [qx, qy, qz, qw]


class Mesh:
    def __init__(self, name: str, color: tuple[float, float, float], metal=0.05, rough=0.72):
        self.name = name
        self.color = color
        self.metal = metal
        self.rough = rough
        self.pos: list[float] = []
        self.norm: list[float] = []
        self.uv: list[float] = []
        self.idx: list[int] = []

    def _v(self, p, n, u):
        i = len(self.pos) // 3
        self.pos.extend(p)
        self.norm.extend(n)
        self.uv.extend(u)
        return i

    def add_tri(self, a, b, c, n):
        ua, ub, uc = (0.0, 0.0), (1.0, 0.0), (0.5, 1.0)
        ia, ib, ic = self._v(a, n, ua), self._v(b, n, ub), self._v(c, n, uc)
        self.idx.extend((ia, ib, ic))

    def add_quad(self, a, b, c, d, n):
        ia = self._v(a, n, (0, 0))
        ib = self._v(b, n, (1, 0))
        ic = self._v(c, n, (1, 1))
        id_ = self._v(d, n, (0, 1))
        self.idx.extend((ia, ib, ic, ia, ic, id_))

    def box(self, cx, cy, cz, sx, sy, sz):
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        p = [
            (cx - hx, cy - hy, cz - hz),
            (cx + hx, cy - hy, cz - hz),
            (cx + hx, cy + hy, cz - hz),
            (cx - hx, cy + hy, cz - hz),
            (cx - hx, cy - hy, cz + hz),
            (cx + hx, cy - hy, cz + hz),
            (cx + hx, cy + hy, cz + hz),
            (cx - hx, cy + hy, cz + hz),
        ]
        faces = [
            (0, 1, 2, 3, (0, 0, -1)),
            (5, 4, 7, 6, (0, 0, 1)),
            (4, 0, 3, 7, (-1, 0, 0)),
            (1, 5, 6, 2, (1, 0, 0)),
            (4, 5, 1, 0, (0, -1, 0)),
            (3, 2, 6, 7, (0, 1, 0)),
        ]
        for a, b, c, d, n in faces:
            self.add_quad(p[a], p[b], p[c], p[d], n)

    def cyl(self, cx, cy, cz, r, h, seg=12, axis="y"):
        for i in range(seg):
            a0 = i / seg * math.tau
            a1 = (i + 1) / seg * math.tau
            c0, s0 = math.cos(a0), math.sin(a0)
            c1, s1 = math.cos(a1), math.sin(a1)
            if axis == "y":
                p0 = (cx + r * c0, cy - h * 0.5, cz + r * s0)
                p1 = (cx + r * c1, cy - h * 0.5, cz + r * s1)
                p2 = (cx + r * c1, cy + h * 0.5, cz + r * s1)
                p3 = (cx + r * c0, cy + h * 0.5, cz + r * s0)
                n = ((c0 + c1) * 0.5, 0.0, (s0 + s1) * 0.5)
                self.add_quad(p0, p1, p2, p3, n)
                top = (cx, cy + h * 0.5, cz)
                bot = (cx, cy - h * 0.5, cz)
                self.add_tri(top, p3, p2, (0, 1, 0))
                self.add_tri(bot, p1, p0, (0, -1, 0))
            else:
                p0 = (cx - h * 0.5, cy + r * c0, cz + r * s0)
                p1 = (cx + h * 0.5, cy + r * c0, cz + r * s0)
                p2 = (cx + h * 0.5, cy + r * c1, cz + r * s1)
                p3 = (cx - h * 0.5, cy + r * c1, cz + r * s1)
                n = (0.0, (c0 + c1) * 0.5, (s0 + s1) * 0.5)
                self.add_quad(p0, p1, p2, p3, n)

    def sphere(self, cx, cy, cz, r, lat=8, lon=12):
        for i in range(lat):
            v0 = i / lat * math.pi
            v1 = (i + 1) / lat * math.pi
            for j in range(lon):
                u0 = j / lon * math.tau
                u1 = (j + 1) / lon * math.tau

                def sp(v, u):
                    x = r * math.sin(v) * math.cos(u)
                    y = r * math.cos(v)
                    z = r * math.sin(v) * math.sin(u)
                    return (cx + x, cy + y, cz + z), (x / r, y / r, z / r)

                a, na = sp(v0, u0)
                b, nb = sp(v1, u0)
                c, nc = sp(v1, u1)
                d, nd = sp(v0, u1)
                self.add_tri(a, b, c, na)
                self.add_tri(a, c, d, nd)

    def cone(self, cx, cy, cz, r, h, seg=10):
        tip = (cx, cy + h * 0.5, cz)
        for i in range(seg):
            a0 = i / seg * math.tau
            a1 = (i + 1) / seg * math.tau
            p0 = (cx + r * math.cos(a0), cy - h * 0.5, cz + r * math.sin(a0))
            p1 = (cx + r * math.cos(a1), cy - h * 0.5, cz + r * math.sin(a1))
            n = (math.cos((a0 + a1) * 0.5), 0.45, math.sin((a0 + a1) * 0.5))
            self.add_tri(tip, p0, p1, n)


def _pack_f32(vals):
    return struct.pack("<" + "f" * len(vals), *vals)


def _pack_u16(vals):
    return struct.pack("<" + "H" * len(vals), *vals)


def write_glb(path: Path, nodes_spec: list[dict], extras: dict | None = None):
    """nodes_spec: {name, mesh?: Mesh, translation, children:[idx], extras?} root is 0."""
    bin_blob = bytearray()
    views = []
    accessors = []
    meshes = []
    materials = []
    mesh_for_node = {}

    def add_accessor(data: bytes, ctype, count, typ, mv=None):
        offset = len(bin_blob)
        pad = (4 - (offset % 4)) % 4
        bin_blob.extend(b"\x00" * pad)
        offset = len(bin_blob)
        bin_blob.extend(data)
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(data)})
        acc = {"bufferView": len(views) - 1, "componentType": ctype, "count": count, "type": typ}
        if mv:
            acc["min"], acc["max"] = mv
        accessors.append(acc)
        return len(accessors) - 1

    for i, ns in enumerate(nodes_spec):
        m: Mesh | None = ns.get("mesh")
        if not m or not m.idx:
            continue
        pos = m.pos
        nrm = m.norm
        uv = m.uv
        idx = m.idx
        px = pos[0::3]
        py = pos[1::3]
        pz = pos[2::3]
        ai = add_accessor(
            _pack_f32(pos),
            5126,
            len(pos) // 3,
            "VEC3",
            ([min(px), min(py), min(pz)], [max(px), max(py), max(pz)]),
        )
        an = add_accessor(_pack_f32(nrm), 5126, len(nrm) // 3, "VEC3")
        au = add_accessor(_pack_f32(uv), 5126, len(uv) // 2, "VEC2")
        ad = add_accessor(_pack_u16(idx), 5123, len(idx), "SCALAR")
        mat_i = len(materials)
        materials.append(
            {
                "name": m.name + "_mat",
                "pbrMetallicRoughness": {
                    "baseColorFactor": [m.color[0], m.color[1], m.color[2], 1.0],
                    "metallicFactor": m.metal,
                    "roughnessFactor": m.rough,
                },
            }
        )
        meshes.append(
            {
                "name": m.name,
                "primitives": [
                    {"attributes": {"POSITION": ai, "NORMAL": an, "TEXCOORD_0": au}, "indices": ad, "material": mat_i}
                ],
            }
        )
        mesh_for_node[i] = len(meshes) - 1

    gl_nodes = []
    for i, ns in enumerate(nodes_spec):
        n = {"name": ns["name"]}
        if "translation" in ns:
            n["translation"] = list(ns["translation"])
        if "rotation" in ns:
            n["rotation"] = list(ns["rotation"])
        if "scale" in ns:
            n["scale"] = list(ns["scale"])
        if "children" in ns and ns["children"]:
            n["children"] = ns["children"]
        if i in mesh_for_node:
            n["mesh"] = mesh_for_node[i]
        gl_nodes.append(n)

    anims = []
    for anim in (extras or {}).get("animations", []):
        chans = []
        samps = []
        for ch in anim["channels"]:
            times = ch["times"]
            values = ch["values"]
            at = add_accessor(_pack_f32(times), 5126, len(times), "SCALAR", ([min(times)], [max(times)]))
            typ = "VEC4" if ch["path"] == "rotation" else "VEC3"
            av = add_accessor(_pack_f32(values), 5126, len(times), typ)
            samps.append({"input": at, "output": av, "interpolation": "LINEAR"})
            chans.append({"sampler": len(samps) - 1, "target": {"node": ch["node"], "path": ch["path"]}})
        anims.append({"name": anim["name"], "channels": chans, "samplers": samps})

    gjson = {
        "asset": {"version": "2.0", "generator": "MalekWars original GLB"},
        "scene": 0,
        "scenes": [{"nodes": [0], "name": "Scene"}],
        "nodes": gl_nodes,
        "meshes": meshes,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(bin_blob)}],
    }
    if anims:
        gjson["animations"] = anims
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


def limb_mesh(kind: str, kit: dict) -> Mesh:
    c = kit[kind]
    m = Mesh(kind, c, kit.get("metal_" + kind, 0.08), 0.62)
    return m


def build_character(kind: str, kit: dict) -> list[dict]:
    armor = kit["armor"]
    cloth = kit["cloth"]
    metal = kit["metal"]
    skin = kit["skin"]
    pants = kit["pants"]
    leather = kit.get("leather", (0.36, 0.22, 0.12))

    def M(name, color, metal_f=0.08, rough=0.65):
        return Mesh(name, color, metal_f, rough)

    # meshes attached to named bones
    hips_m = M("hips_m", pants, 0.02, 0.8)
    hips_m.box(0, 0.02, 0, 0.34, 0.16, 0.22)
    spine_m = M("spine_m", armor, 0.25 if kit.get("plate") else 0.08, 0.45)
    spine_m.box(0, 0.16, 0, 0.42, 0.42, 0.26)
    if kit.get("belt"):
        spine_m.box(0, -0.02, 0, 0.44, 0.08, 0.28)
    if kit.get("cape"):
        cape = M("cape_m", kit.get("cape_c", cloth), 0.0, 0.85)
        cape.box(0, 0.05, -0.18, 0.38, 0.7, 0.05)
        spine_m.pos += cape.pos
        spine_m.norm += cape.norm
        spine_m.uv += cape.uv
        off = (len(spine_m.pos) - len(cape.pos)) // 3
        # already concatenated verts; need reindex - simpler: just extra box on same mesh via methods
    # redo cape on spine mesh directly
    if kit.get("cape"):
        spine_m.box(0, 0.02, -0.20, 0.40, 0.72, 0.06)
    if kit.get("robe"):
        spine_m.box(0, -0.12, 0.02, 0.48, 0.55, 0.32)

    head_m = M("head_m", skin, 0.0, 0.7)
    head_m.sphere(0, 0.08, 0, 0.13, 8, 12)
    # eyes
    head_m.box(-0.045, 0.10, 0.10, 0.04, 0.03, 0.03)
    head_m.box(0.045, 0.10, 0.10, 0.04, 0.03, 0.03)
    head_m.box(0, 0.06, 0.12, 0.04, 0.03, 0.04)
    helm = kit.get("helm", "open")
    if helm == "open":
        hm = M("helm_x", metal, 0.55, 0.32)
        hm.cyl(0, 0.14, 0, 0.145, 0.10)
        head_m.pos += hm.pos
        head_m.norm += hm.norm
        head_m.uv += hm.uv
        head_m.idx += [i + (len(head_m.pos) - len(hm.pos)) // 3 for i in hm.idx]
    # The concat above is error-prone if we already added idx. Build helm on same mesh instead.
    # Restart head with helm using same Mesh methods only:
    head_m = M("head_m", skin, 0.0, 0.7)
    head_m.sphere(0, 0.08, 0, 0.13, 8, 12)
    head_m.box(-0.045, 0.10, 0.11, 0.035, 0.025, 0.025)
    head_m.box(0.045, 0.10, 0.11, 0.035, 0.025, 0.025)
    head_m.box(0, 0.055, 0.125, 0.035, 0.03, 0.04)
    if helm == "open":
        head_m.cyl(0, 0.16, 0, 0.145, 0.09)
        head_m.box(0, 0.20, 0, 0.16, 0.04, 0.16)
    elif helm == "kettle":
        head_m.cyl(0, 0.16, 0, 0.16, 0.10)
        head_m.cyl(0, 0.12, 0, 0.22, 0.04)
    elif helm == "pointed":
        head_m.cyl(0, 0.14, 0, 0.14, 0.10)
        head_m.cone(0, 0.28, 0, 0.12, 0.22)
    elif helm == "crown":
        head_m.cyl(0, 0.18, 0, 0.15, 0.07)
        for a in range(5):
            ang = a / 5 * math.tau
            head_m.box(0.14 * math.cos(ang), 0.26, 0.14 * math.sin(ang), 0.05, 0.12, 0.05)
        # gold already via metal color on extra boxes - use metal color by mixing into skin mesh
        head_m.box(0, 0.18, 0, 0.18, 0.05, 0.18)
    elif helm == "hood":
        head_m.box(0, 0.16, -0.02, 0.28, 0.18, 0.28)
        head_m.box(0, 0.08, -0.14, 0.22, 0.28, 0.08)
    elif helm == "none":
        head_m.box(0, 0.20, 0.02, 0.18, 0.04, 0.16)

    arm_l = M("arm_l_m", armor, 0.15, 0.5)
    arm_l.cyl(0, -0.16, 0, 0.07, 0.42)
    arm_l.sphere(0, 0.02, 0, 0.09, 6, 8)
    arm_l.box(0, -0.34, 0.02, 0.12, 0.10, 0.12)
    arm_r = M("arm_r_m", armor, 0.15, 0.5)
    arm_r.cyl(0, -0.16, 0, 0.07, 0.42)
    arm_r.sphere(0, 0.02, 0, 0.09, 6, 8)
    arm_r.box(0, -0.34, 0.02, 0.12, 0.10, 0.12)

    wpn = M("weapon_m", metal, 0.7, 0.28)
    wkind = kit.get("weapon", "sword")
    if wkind == "sword":
        wpn.box(0, -0.02, 0.22, 0.05, 0.05, 0.72)
        wpn.box(0, -0.02, 0.02, 0.16, 0.04, 0.06)
        wpn.box(0, -0.02, -0.08, 0.06, 0.06, 0.14)
    elif wkind == "spear":
        wpn.cyl(0, -0.02, 0.35, 0.025, 1.15, 8)
        wpn.cone(0, -0.02, 0.95, 0.05, 0.18, 8)
    elif wkind == "bow":
        wpn.cyl(0, 0.0, 0.12, 0.025, 0.85, 8)
        wpn.box(0.12, 0.0, 0.12, 0.02, 0.55, 0.02)
        wpn.box(-0.02, 0.28, 0.12, 0.22, 0.02, 0.02)
        wpn.box(-0.02, -0.28, 0.12, 0.22, 0.02, 0.02)
    elif wkind == "crossbow":
        wpn.box(0, 0.0, 0.18, 0.08, 0.08, 0.55)
        wpn.box(0, 0.0, 0.22, 0.55, 0.06, 0.08)
    elif wkind == "staff":
        wpn.cyl(0, -0.02, 0.28, 0.03, 1.05, 8)
        wpn.sphere(0, -0.02, 0.82, 0.09, 6, 8)
    elif wkind == "dagger":
        wpn.box(0, -0.02, 0.12, 0.04, 0.04, 0.32)
        wpn.box(0, -0.02, 0.0, 0.12, 0.03, 0.05)
    elif wkind == "lance":
        wpn.cyl(0, -0.02, 0.45, 0.03, 1.4, 8)
        wpn.cone(0, -0.02, 1.15, 0.06, 0.2, 8)

    if kit.get("shield"):
        sh = M("sh_m", metal, 0.55, 0.35)
        if kit["shield"] == "tower":
            sh.box(0.02, -0.12, 0.12, 0.08, 0.72, 0.42)
        else:
            sh.cyl(0.02, -0.12, 0.10, 0.22, 0.06, 12)
        arm_l.box  # keep
        # merge shield into arm_l
        base = len(arm_l.pos) // 3
        arm_l.pos += sh.pos
        arm_l.norm += sh.norm
        arm_l.uv += sh.uv
        arm_l.idx += [i + base for i in sh.idx]

    leg_l = M("leg_l_m", pants, 0.04, 0.75)
    leg_l.cyl(0, -0.20, 0, 0.08, 0.46)
    leg_l.box(0, -0.42, 0.06, 0.16, 0.08, 0.26)
    if kit.get("greaves"):
        leg_l.cyl(0, -0.22, 0, 0.10, 0.22)
    leg_r = M("leg_r_m", pants, 0.04, 0.75)
    leg_r.cyl(0, -0.20, 0, 0.08, 0.46)
    leg_r.box(0, -0.42, 0.06, 0.16, 0.08, 0.26)
    if kit.get("greaves"):
        leg_r.cyl(0, -0.22, 0, 0.10, 0.22)

    # pauldrons on spine
    if kit.get("pauldrons"):
        spine_m.sphere(-0.24, 0.22, 0, 0.12, 6, 8)
        spine_m.sphere(0.24, 0.22, 0, 0.12, 6, 8)

    # node graph
    # 0 root
    # 1 hips
    # 2 spine
    # 3 head
    # 4 arm_l
    # 5 arm_r
    # 6 weapon
    # 7 leg_l
    # 8 leg_r
    nodes = [
        {"name": "rig", "translation": [0, 0, 0], "children": [1, 7, 8, 4, 5]},
        {"name": "hips", "translation": [0, 0.42, 0], "mesh": hips_m, "children": [2]},
        {"name": "spine", "translation": [0, 0.36, 0], "mesh": spine_m, "children": [3]},
        {"name": "head", "translation": [0, 0.36, 0], "mesh": head_m},
        {"name": "arm_l", "translation": [-0.30, 0.92, 0], "mesh": arm_l},
        {"name": "arm_r", "translation": [0.30, 0.92, 0], "mesh": arm_r, "children": [6]},
        {"name": "weapon", "translation": [0.0, -0.32, 0.05], "mesh": wpn},
        {"name": "leg_l", "translation": [-0.13, 0.42, 0], "mesh": leg_l},
        {"name": "leg_r", "translation": [0.13, 0.42, 0], "mesh": leg_r},
    ]
    return nodes


def anims_for_human() -> list[dict]:
    # node indices: 3 head, 4 arm_l, 5 arm_r, 6 weapon, 7 leg_l, 8 leg_r, 2 spine
    def rot_ch(node, keys):
        times = [k[0] for k in keys]
        values = []
        for k in keys:
            values.extend(_q_from_euler(*k[1]))
        return {"node": node, "path": "rotation", "times": times, "values": values}

    idle = {
        "name": "idle",
        "channels": [
            rot_ch(4, [(0, (8, 0, 6)), (0.8, (4, 0, 8)), (1.6, (8, 0, 6))]),
            rot_ch(5, [(0, (6, 0, -6)), (0.8, (10, 0, -4)), (1.6, (6, 0, -6))]),
            rot_ch(3, [(0, (0, 0, 0)), (0.8, (3, 6, 0)), (1.6, (0, 0, 0))]),
        ],
    }
    walk = {
        "name": "walk",
        "channels": [
            rot_ch(7, [(0, (-28, 0, 0)), (0.5, (28, 0, 0)), (1.0, (-28, 0, 0))]),
            rot_ch(8, [(0, (28, 0, 0)), (0.5, (-28, 0, 0)), (1.0, (28, 0, 0))]),
            rot_ch(4, [(0, (20, 0, 8)), (0.5, (-20, 0, 8)), (1.0, (20, 0, 8))]),
            rot_ch(5, [(0, (-20, 0, -8)), (0.5, (20, 0, -8)), (1.0, (-20, 0, -8))]),
        ],
    }
    run = {
        "name": "run",
        "channels": [
            rot_ch(7, [(0, (-42, 0, 0)), (0.28, (42, 0, 0)), (0.55, (-42, 0, 0))]),
            rot_ch(8, [(0, (42, 0, 0)), (0.28, (-42, 0, 0)), (0.55, (42, 0, 0))]),
            rot_ch(4, [(0, (30, 0, 8)), (0.28, (-30, 0, 8)), (0.55, (30, 0, 8))]),
            rot_ch(5, [(0, (-30, 0, -8)), (0.28, (30, 0, -8)), (0.55, (-30, 0, -8))]),
        ],
    }
    attack = {
        "name": "attack",
        "channels": [
            rot_ch(5, [(0, (20, 0, -10)), (0.12, (-95, 10, -20)), (0.45, (10, 0, -8))]),
            rot_ch(6, [(0, (0, 0, 0)), (0.12, (-40, 0, 0)), (0.45, (0, 0, 0))]),
            rot_ch(2, [(0, (0, 0, 0)), (0.12, (12, 18, 0)), (0.45, (0, 0, 0))]),
        ],
    }
    defend = {
        "name": "defend",
        "channels": [
            rot_ch(4, [(0, (10, 0, 8)), (0.2, (-25, 0, 35)), (0.6, (-10, 0, 20))]),
            rot_ch(3, [(0, (0, 0, 0)), (0.2, (8, 0, 0)), (0.6, (4, 0, 0))]),
        ],
    }
    hurt = {
        "name": "hurt",
        "channels": [
            rot_ch(2, [(0, (0, 0, 0)), (0.12, (-18, -12, 0)), (0.35, (0, 0, 0))]),
            rot_ch(3, [(0, (0, 0, 0)), (0.12, (16, -10, 0)), (0.35, (0, 0, 0))]),
        ],
    }
    death = {
        "name": "death",
        "channels": [
            rot_ch(2, [(0, (0, 0, 0)), (0.8, (0, 0, 82))]),
            rot_ch(7, [(0, (0, 0, 0)), (0.8, (20, 0, 10))]),
            rot_ch(8, [(0, (0, 0, 0)), (0.8, (-10, 0, -8))]),
        ],
    }
    victory = {
        "name": "victory",
        "channels": [
            rot_ch(5, [(0, (-10, 0, 0)), (0.4, (-160, 0, 10)), (0.8, (-120, 0, -10)), (1.2, (-160, 0, 10))]),
            rot_ch(3, [(0, (0, 0, 0)), (0.6, (-8, 12, 0)), (1.2, (0, 0, 0))]),
        ],
    }
    return [idle, walk, run, attack, defend, hurt, death, victory]


KITS = {
    "swordsman": dict(armor=(0.42, 0.44, 0.48), cloth=(0.15, 0.42, 0.40), metal=(0.72, 0.74, 0.78), skin=(0.82, 0.62, 0.48), pants=(0.16, 0.15, 0.16), helm="open", weapon="sword", plate=True, greaves=True, pauldrons=True, belt=True),
    "spearman": dict(armor=(0.40, 0.36, 0.30), cloth=(0.45, 0.22, 0.16), metal=(0.70, 0.68, 0.62), skin=(0.80, 0.60, 0.46), pants=(0.22, 0.18, 0.14), helm="pointed", weapon="spear", greaves=True),
    "shield": dict(armor=(0.50, 0.50, 0.54), cloth=(0.18, 0.28, 0.40), metal=(0.78, 0.78, 0.82), skin=(0.81, 0.61, 0.47), pants=(0.18, 0.18, 0.20), helm="kettle", weapon="sword", shield="tower", plate=True, pauldrons=True, greaves=True),
    "archer": dict(armor=(0.32, 0.38, 0.28), cloth=(0.20, 0.45, 0.28), metal=(0.55, 0.50, 0.42), skin=(0.83, 0.63, 0.48), pants=(0.22, 0.20, 0.14), helm="hood", weapon="bow"),
    "crossbow": dict(armor=(0.36, 0.32, 0.28), cloth=(0.28, 0.22, 0.18), metal=(0.60, 0.58, 0.52), skin=(0.80, 0.60, 0.45), pants=(0.18, 0.16, 0.14), helm="kettle", weapon="crossbow", plate=True),
    "mage": dict(armor=(0.22, 0.18, 0.40), cloth=(0.28, 0.18, 0.55), metal=(0.85, 0.70, 0.28), skin=(0.84, 0.66, 0.52), pants=(0.16, 0.12, 0.28), helm="hood", weapon="staff", robe=True, cape=True, cape_c=(0.18, 0.12, 0.40)),
    "bandit": dict(armor=(0.28, 0.22, 0.18), cloth=(0.40, 0.18, 0.14), metal=(0.50, 0.48, 0.44), skin=(0.78, 0.58, 0.44), pants=(0.16, 0.14, 0.12), helm="hood", weapon="dagger"),
    "hero_malik": dict(armor=(0.72, 0.62, 0.28), cloth=(0.12, 0.38, 0.36), metal=(0.92, 0.78, 0.28), skin=(0.82, 0.62, 0.48), pants=(0.12, 0.12, 0.14), helm="crown", weapon="sword", plate=True, pauldrons=True, greaves=True, cape=True, cape_c=(0.10, 0.28, 0.26), belt=True),
    "hero_layla": dict(armor=(0.28, 0.42, 0.32), cloth=(0.12, 0.48, 0.36), metal=(0.70, 0.72, 0.68), skin=(0.84, 0.64, 0.50), pants=(0.16, 0.22, 0.16), helm="hood", weapon="bow", cape=True, cape_c=(0.10, 0.32, 0.24)),
    "hero_zahra": dict(armor=(0.78, 0.72, 0.58), cloth=(0.20, 0.55, 0.48), metal=(0.90, 0.78, 0.32), skin=(0.86, 0.68, 0.52), pants=(0.55, 0.48, 0.32), helm="none", weapon="staff", robe=True, cape=True, cape_c=(0.85, 0.82, 0.70)),
    "hero_wardun": dict(armor=(0.38, 0.40, 0.46), cloth=(0.22, 0.22, 0.28), metal=(0.80, 0.82, 0.86), skin=(0.80, 0.60, 0.46), pants=(0.14, 0.14, 0.16), helm="kettle", weapon="sword", shield="tower", plate=True, pauldrons=True, greaves=True),
    "hero_rami": dict(armor=(0.42, 0.16, 0.10), cloth=(0.55, 0.18, 0.10), metal=(0.90, 0.55, 0.18), skin=(0.80, 0.58, 0.44), pants=(0.16, 0.10, 0.08), helm="hood", weapon="staff", robe=True, cape=True, cape_c=(0.45, 0.10, 0.08)),
}


def build_horse(heavy: bool, rider_kit: dict) -> list[dict]:
    hide = (0.82, 0.78, 0.68) if not heavy else (0.16, 0.12, 0.10)
    body = Mesh("horse_body", hide, 0.02, 0.8)
    body.box(0, 0.58, 0.05, 0.46, 0.40, 1.15)
    body.box(0, 0.78, -0.55, 0.30, 0.30, 0.38)
    body.box(0, 0.88, -0.78, 0.24, 0.20, 0.24)
    body.box(0, 0.72, 0.58, 0.08, 0.08, 0.42)
    if heavy:
        body.box(0, 0.64, 0.05, 0.55, 0.12, 0.78)
    rider_nodes = build_character("rider", rider_kit)
    # remap rider as children under a rider root at hips height
    # We keep rider graph but offset: put rider nodes after horse nodes.
    # Horse: 0 root, 1 body, 2-5 legs, then rider nodes shifted
    leg_m = Mesh("hleg", hide, 0.02, 0.8)
    leg_m.box(0, -0.18, 0, 0.10, 0.44, 0.10)
    nodes = [
        {"name": "rig", "translation": [0, 0, 0], "children": [1, 2, 3, 4, 5, 6]},
        {"name": "horse", "translation": [0, 0, 0], "mesh": body},
        {"name": "leg_fl", "translation": [-0.14, 0.42, 0.32], "mesh": leg_m},
        {"name": "leg_fr", "translation": [0.14, 0.42, 0.32], "mesh": leg_m},
        {"name": "leg_bl", "translation": [-0.14, 0.42, -0.32], "mesh": leg_m},
        {"name": "leg_br", "translation": [0.14, 0.42, -0.32], "mesh": leg_m},
    ]
    # rider: reuse character nodes with translations, parent under 6
    shift = len(nodes)
    rider_root_children = []
    mapped = []
    for i, n in enumerate(rider_nodes):
        nn = dict(n)
        ch = [c + shift for c in n.get("children", [])]
        nn["children"] = ch
        if i == 0:
            nn["name"] = "rider"
            nn["translation"] = [0, 0.78, -0.02]
            nn["scale"] = [0.70, 0.70, 0.70]
        mapped.append(nn)
    nodes[0]["children"] = [1, 2, 3, 4, 5, shift]
    nodes.extend(mapped)
    return nodes


def horse_anims() -> list[dict]:
    def rot_ch(node, keys):
        times = [k[0] for k in keys]
        values = []
        for k in keys:
            values.extend(_q_from_euler(*k[1]))
        return {"node": node, "path": "rotation", "times": times, "values": values}

    walk = {
        "name": "walk",
        "channels": [
            rot_ch(2, [(0, (-24, 0, 0)), (0.5, (24, 0, 0)), (1.0, (-24, 0, 0))]),
            rot_ch(3, [(0, (24, 0, 0)), (0.5, (-24, 0, 0)), (1.0, (24, 0, 0))]),
            rot_ch(4, [(0, (24, 0, 0)), (0.5, (-24, 0, 0)), (1.0, (24, 0, 0))]),
            rot_ch(5, [(0, (-24, 0, 0)), (0.5, (24, 0, 0)), (1.0, (-24, 0, 0))]),
        ],
    }
    idle = {"name": "idle", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.8, (2, 0, 0)), (1.6, (0, 0, 0))])]}
    run = {
        "name": "run",
        "channels": [
            rot_ch(2, [(0, (-36, 0, 0)), (0.28, (36, 0, 0)), (0.55, (-36, 0, 0))]),
            rot_ch(3, [(0, (36, 0, 0)), (0.28, (-36, 0, 0)), (0.55, (36, 0, 0))]),
            rot_ch(4, [(0, (36, 0, 0)), (0.28, (-36, 0, 0)), (0.55, (36, 0, 0))]),
            rot_ch(5, [(0, (-36, 0, 0)), (0.28, (36, 0, 0)), (0.55, (-36, 0, 0))]),
        ],
    }
    attack = {"name": "attack", "channels": [rot_ch(6, [(0, (0, 0, 0)), (0.12, (0, 20, 0)), (0.4, (0, 0, 0))])]}
    rest = {"name": "defend", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.4, (0, 0, 0))])]}
    hurt = {"name": "hurt", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (-8, 0, 0)), (0.35, (0, 0, 0))])]}
    death = {"name": "death", "channels": [rot_ch(0, [(0, (0, 0, 0)), (0.8, (0, 0, 80))])]}
    victory = {"name": "victory", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.4, (6, 0, 0)), (1.0, (0, 0, 0))])]}
    return [idle, walk, run, attack, rest, hurt, death, victory]


def _quad_anims(leg_l=7, leg_r=8, extra=None) -> list[dict]:
    def rot_ch(node, keys):
        times = [k[0] for k in keys]
        values = []
        for k in keys:
            values.extend(_q_from_euler(*k[1]))
        return {"node": node, "path": "rotation", "times": times, "values": values}

    chans = extra or []
    idle = {"name": "idle", "channels": chans + [rot_ch(1, [(0, (0, 0, 0)), (0.8, (3, 0, 0)), (1.6, (0, 0, 0))])]}
    walk = {
        "name": "walk",
        "channels": [
            rot_ch(leg_l, [(0, (-28, 0, 0)), (0.5, (28, 0, 0)), (1.0, (-28, 0, 0))]),
            rot_ch(leg_r, [(0, (28, 0, 0)), (0.5, (-28, 0, 0)), (1.0, (28, 0, 0))]),
        ],
    }
    run = {
        "name": "run",
        "channels": [
            rot_ch(leg_l, [(0, (-40, 0, 0)), (0.28, (40, 0, 0)), (0.55, (-40, 0, 0))]),
            rot_ch(leg_r, [(0, (40, 0, 0)), (0.28, (-40, 0, 0)), (0.55, (40, 0, 0))]),
        ],
    }
    attack = {"name": "attack", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (18, 0, 0)), (0.4, (0, 0, 0))])]}
    defend = {"name": "defend", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.3, (0, 0, 0))])]}
    hurt = {"name": "hurt", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (-14, 0, 0)), (0.35, (0, 0, 0))])]}
    death = {"name": "death", "channels": [rot_ch(0, [(0, (0, 0, 0)), (0.8, (0, 0, 80))])]}
    victory = {"name": "victory", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.5, (10, 0, 0)), (1.0, (0, 0, 0))])]}
    return [idle, walk, run, attack, defend, hurt, death, victory]


def build_wolf() -> list[dict]:
    fur = (0.18, 0.18, 0.22)
    body = Mesh("wolf_body", fur, 0.02, 0.85)
    body.box(0, 0.08, 0.05, 0.42, 0.36, 0.95)
    body.box(0, 0.16, -0.55, 0.32, 0.30, 0.36)
    body.box(0, 0.08, -0.78, 0.24, 0.16, 0.24)
    body.box(-0.08, 0.38, -0.58, 0.08, 0.18, 0.06)
    body.box(0.08, 0.38, -0.58, 0.08, 0.18, 0.06)
    body.sphere(-0.08, 0.18, -0.72, 0.04, 5, 6)
    body.sphere(0.08, 0.18, -0.72, 0.04, 5, 6)
    tail = Mesh("tail", fur, 0.02, 0.85)
    tail.box(0, 0.04, 0.28, 0.08, 0.08, 0.55)
    leg = Mesh("wleg", fur, 0.02, 0.85)
    leg.box(0, -0.16, 0, 0.10, 0.38, 0.10)
    return [
        {"name": "rig", "translation": [0, 0, 0], "children": [1, 4, 5, 6, 7, 8]},
        {"name": "spine", "translation": [0, 0.42, 0], "mesh": body, "children": [2, 3]},
        {"name": "head", "translation": [0, 0.12, -0.55]},
        {"name": "weapon", "translation": [0, 0.1, 0.55], "mesh": tail},
        {"name": "leg_l", "translation": [-0.12, 0.36, 0.28], "mesh": leg},
        {"name": "leg_r", "translation": [0.12, 0.36, 0.28], "mesh": leg},
        {"name": "arm_l", "translation": [-0.12, 0.36, -0.28], "mesh": leg},
        {"name": "arm_r", "translation": [0.12, 0.36, -0.28], "mesh": leg},
        {"name": "hips", "translation": [0, 0.36, 0]},
    ]


def build_spider() -> list[dict]:
    body_c = (0.16, 0.07, 0.09)
    abdomen = Mesh("abd", body_c, 0.05, 0.55)
    abdomen.sphere(0, 0.0, -0.18, 0.38, 8, 10)
    ceph = Mesh("ceph", body_c, 0.05, 0.55)
    ceph.sphere(0, 0.04, 0.18, 0.26, 7, 9)
    ceph.sphere(-0.08, 0.12, 0.32, 0.04, 4, 6)
    ceph.sphere(0.08, 0.12, 0.32, 0.04, 4, 6)
    leg = Mesh("sleg", body_c, 0.04, 0.6)
    leg.box(0, -0.02, 0.18, 0.06, 0.06, 0.55)
    return [
        {"name": "rig", "translation": [0, 0.34, 0], "children": [1, 2, 3, 4, 5, 6]},
        {"name": "spine", "translation": [0, 0, 0], "mesh": abdomen, "children": []},
        {"name": "head", "translation": [0, 0.02, 0.22], "mesh": ceph},
        {"name": "leg_l", "translation": [-0.22, 0.02, 0.05], "mesh": leg, "rotation": _q_from_euler(0, 0, 22)},
        {"name": "leg_r", "translation": [0.22, 0.02, 0.05], "mesh": leg, "rotation": _q_from_euler(0, 0, -22)},
        {"name": "arm_l", "translation": [-0.22, 0.02, -0.12], "mesh": leg, "rotation": _q_from_euler(0, 20, 22)},
        {"name": "arm_r", "translation": [0.22, 0.02, -0.12], "mesh": leg, "rotation": _q_from_euler(0, -20, -22)},
    ]


def build_giant() -> list[dict]:
    rock = (0.46, 0.42, 0.36)
    torso = Mesh("gtorso", rock, 0.08, 0.7)
    torso.box(0, 0.2, 0, 1.05, 1.45, 0.62)
    head = Mesh("ghead", (0.55, 0.48, 0.40), 0.05, 0.7)
    head.sphere(0, 0.08, 0, 0.40, 8, 10)
    leg = Mesh("gleg", rock, 0.08, 0.7)
    leg.box(0, -0.22, 0, 0.34, 0.78, 0.34)
    arm = Mesh("garm", rock, 0.08, 0.7)
    arm.box(0, -0.35, 0, 0.28, 1.05, 0.28)
    club = Mesh("club", (0.32, 0.28, 0.24), 0.02, 0.8)
    club.box(0, 0.0, 0.35, 0.22, 0.22, 1.05)
    return [
        {"name": "rig", "translation": [0, 0, 0], "children": [1, 4, 5, 7, 8]},
        {"name": "spine", "translation": [0, 1.15, 0], "mesh": torso, "children": [2, 3]},
        {"name": "head", "translation": [0, 0.95, 0], "mesh": head},
        {"name": "hips", "translation": [0, -0.4, 0]},
        {"name": "arm_l", "translation": [-0.72, 1.55, 0], "mesh": arm},
        {"name": "arm_r", "translation": [0.72, 1.55, 0], "mesh": arm, "children": [6]},
        {"name": "weapon", "translation": [0.0, -0.7, 0.1], "mesh": club},
        {"name": "leg_l", "translation": [-0.28, 0.55, 0], "mesh": leg},
        {"name": "leg_r", "translation": [0.28, 0.55, 0], "mesh": leg},
    ]


def build_dragon() -> list[dict]:
    sc = (0.48, 0.12, 0.08)
    body = Mesh("dbody", sc, 0.18, 0.45)
    body.box(0, 0.1, 0, 0.78, 0.58, 1.75)
    body.box(0, 0.28, -1.02, 0.50, 0.42, 0.58)
    body.box(0, 0.32, -1.38, 0.55, 0.30, 0.42)
    body.box(-0.20, 0.62, -1.22, 0.10, 0.32, 0.08)
    body.box(0.20, 0.62, -1.22, 0.10, 0.32, 0.08)
    body.sphere(0, 0.22, -1.55, 0.13, 6, 8)
    wing = Mesh("wing", (0.62, 0.18, 0.08), 0.05, 0.55)
    wing.box(0.55, 0.0, 0.0, 1.55, 0.08, 0.78)
    tail = Mesh("dtail", sc, 0.15, 0.5)
    tail.box(0, 0.0, 0.45, 0.18, 0.18, 1.15)
    leg = Mesh("dleg", sc, 0.15, 0.5)
    leg.box(0, -0.18, 0, 0.16, 0.5, 0.16)
    return [
        {"name": "rig", "translation": [0, 0.7, 0], "children": [1, 4, 5, 7, 8]},
        {"name": "spine", "translation": [0, 0.25, 0], "mesh": body, "children": [2, 3]},
        {"name": "head", "translation": [0, 0.35, -1.2]},
        {"name": "weapon", "translation": [0, -0.05, 0.9], "mesh": tail},
        {"name": "arm_l", "translation": [-0.4, 0.5, 0.05], "mesh": wing, "rotation": _q_from_euler(0, 0, 16)},
        {"name": "arm_r", "translation": [0.4, 0.5, 0.05], "mesh": wing, "rotation": _q_from_euler(0, 0, -16)},
        {"name": "hips", "translation": [0, 0, 0]},
        {"name": "leg_l", "translation": [-0.28, -0.15, 0.35], "mesh": leg},
        {"name": "leg_r", "translation": [0.28, -0.15, 0.35], "mesh": leg},
    ]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, kit in KITS.items():
        nodes = build_character(name, kit)
        write_glb(OUT / f"{name}.glb", nodes, {"animations": anims_for_human()})
        print("wrote", name)
    write_glb(OUT / "rider.glb", build_horse(False, KITS["swordsman"]), {"animations": horse_anims()})
    write_glb(OUT / "knight.glb", build_horse(True, KITS["swordsman"]), {"animations": horse_anims()})
    write_glb(OUT / "hero_faris.glb", build_horse(True, KITS["hero_malik"]), {"animations": horse_anims()})
    write_glb(OUT / "wolf.glb", build_wolf(), {"animations": _quad_anims(4, 5)})
    write_glb(OUT / "spider.glb", build_spider(), {"animations": _quad_anims(3, 4)})
    write_glb(OUT / "giant.glb", build_giant(), {"animations": anims_for_human()})
    write_glb(OUT / "dragon.glb", build_dragon(), {"animations": _quad_anims(7, 8)})
    print("wrote cavalry + monsters")


if __name__ == "__main__":
    main()
