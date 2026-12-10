#!/usr/bin/env python3
"""Original Malek Wars skinned GLB exporter (glTF 2.0 linear-blend skinning)."""
from __future__ import annotations

import json
import math
import struct
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets" / "models" / "malek"


def _q_from_euler(x_deg: float, y_deg: float, z_deg: float) -> list[float]:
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


def _pack_f32(vals):
    return struct.pack("<" + "f" * len(vals), *vals)


def _pack_u16(vals):
    return struct.pack("<" + "H" * len(vals), *vals)


class Mesh:
    def __init__(self, name: str, color: tuple[float, float, float], metal=0.08, rough=0.62):
        self.name = name
        self.color = color
        self.metal = metal
        self.rough = rough
        self.pos: list[float] = []
        self.norm: list[float] = []
        self.uv: list[float] = []
        self.idx: list[int] = []
        self.joints: list[int] = []
        self.weights: list[float] = []

    def _jw(self, bone: int, parent: int, blend: float):
        b = max(0.0, min(1.0, blend))
        if parent < 0 or b >= 0.999:
            return (bone, 0, 0, 0), (1.0, 0.0, 0.0, 0.0)
        return (bone, parent, 0, 0), (b, 1.0 - b, 0.0, 0.0)

    def _v(self, p, n, u, bone, parent, blend):
        i = len(self.pos) // 3
        self.pos.extend(p)
        self.norm.extend(n)
        self.uv.extend(u)
        j, w = self._jw(bone, parent, blend)
        self.joints.extend(j)
        self.weights.extend(w)
        return i

    def add_tri(self, a, b, c, n, bone, parent=-1, blend=1.0):
        ia = self._v(a, n, (0, 0), bone, parent, blend)
        ib = self._v(b, n, (1, 0), bone, parent, blend)
        ic = self._v(c, n, (0.5, 1), bone, parent, blend)
        self.idx.extend((ia, ib, ic))

    def add_quad(self, a, b, c, d, n, bone, parent=-1, blend=1.0):
        ia = self._v(a, n, (0, 0), bone, parent, blend)
        ib = self._v(b, n, (1, 0), bone, parent, blend)
        ic = self._v(c, n, (1, 1), bone, parent, blend)
        id_ = self._v(d, n, (0, 1), bone, parent, blend)
        self.idx.extend((ia, ib, ic, ia, ic, id_))

    def box(self, cx, cy, cz, sx, sy, sz, bone, parent=-1, blend=1.0):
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
            self.add_quad(p[a], p[b], p[c], p[d], n, bone, parent, blend)

    def cyl(self, cx, cy, cz, r, h, bone, parent=-1, seg=10, rings=5, axis="y"):
        """Cylinder along Y (or X). Weight blends from parent at the start toward bone."""
        for ri in range(rings):
            t0 = ri / rings
            t1 = (ri + 1) / rings
            b0 = 0.15 + 0.85 * t0
            b1 = 0.15 + 0.85 * t1
            y0 = cy - h * 0.5 + h * t0
            y1 = cy - h * 0.5 + h * t1
            for i in range(seg):
                a0 = i / seg * math.tau
                a1 = (i + 1) / seg * math.tau
                c0, s0 = math.cos(a0), math.sin(a0)
                c1, s1 = math.cos(a1), math.sin(a1)
                n = ((c0 + c1) * 0.5, 0.0, (s0 + s1) * 0.5)
                if axis == "y":
                    p0 = (cx + r * c0, y0, cz + r * s0)
                    p1 = (cx + r * c1, y0, cz + r * s1)
                    p2 = (cx + r * c1, y1, cz + r * s1)
                    p3 = (cx + r * c0, y1, cz + r * s0)
                else:
                    p0 = (cx + (y0 - cy), cy + r * c0, cz + r * s0)
                    p1 = (cx + (y0 - cy), cy + r * c1, cz + r * s1)
                    p2 = (cx + (y1 - cy), cy + r * c1, cz + r * s1)
                    p3 = (cx + (y1 - cy), cy + r * c0, cz + r * s0)
                    n = (0.0, (c0 + c1) * 0.5, (s0 + s1) * 0.5)
                ia = self._v(p0, n, (0, t0), bone, parent, b0)
                ib = self._v(p1, n, (1, t0), bone, parent, b0)
                ic = self._v(p2, n, (1, t1), bone, parent, b1)
                id_ = self._v(p3, n, (0, t1), bone, parent, b1)
                self.idx.extend((ia, ib, ic, ia, ic, id_))

    def sphere(self, cx, cy, cz, r, bone, parent=-1, blend=1.0, lat=8, lon=10):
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
                self.add_tri(a, b, c, na, bone, parent, blend)
                self.add_tri(a, c, d, nd, bone, parent, blend)

    def cone(self, cx, cy, cz, r, h, bone, parent=-1, seg=10):
        tip = (cx, cy + h * 0.5, cz)
        for i in range(seg):
            a0 = i / seg * math.tau
            a1 = (i + 1) / seg * math.tau
            p0 = (cx + r * math.cos(a0), cy - h * 0.5, cz + r * math.sin(a0))
            p1 = (cx + r * math.cos(a1), cy - h * 0.5, cz + r * math.sin(a1))
            n = (math.cos((a0 + a1) * 0.5), 0.45, math.sin((a0 + a1) * 0.5))
            self.add_tri(tip, p0, p1, n, bone, parent, 1.0)


def write_skinned_glb(path: Path, bones: list[dict], meshes: list[Mesh], animations: list[dict], joint_names: list[str]):
    """bones[0] is rig root. Bone dict: name, translation, parent (index or -1), children filled later."""
    name_to_idx = {b["name"]: i for i, b in enumerate(bones)}
    joint_nodes = [name_to_idx[n] for n in joint_names]
    joint_lookup = {node: ji for ji, node in enumerate(joint_nodes)}

    # remap mesh joint ids from bone-node index to skin joint index
    for m in meshes:
        rem = []
        for k in range(0, len(m.joints), 4):
            quad = m.joints[k : k + 4]
            rem.extend(joint_lookup.get(j, 0) for j in quad)
        m.joints = rem

    parents = {i: b.get("parent", -1) for i, b in enumerate(bones)}

    def world_pos(idx: int) -> tuple[float, float, float]:
        x = y = z = 0.0
        chain = []
        i = idx
        guard = 0
        while i >= 0 and guard < 32:
            chain.append(i)
            i = parents.get(i, -1)
            guard += 1
        for i in reversed(chain):
            t = bones[i].get("translation", [0.0, 0.0, 0.0])
            x += t[0]
            y += t[1]
            z += t[2]
        return x, y, z

    bin_blob = bytearray()
    views = []
    accessors = []

    def add_accessor(data: bytes, ctype, count, typ, mv=None, stride=None):
        pad = (4 - (len(bin_blob) % 4)) % 4
        bin_blob.extend(b"\x00" * pad)
        offset = len(bin_blob)
        bin_blob.extend(data)
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if stride:
            view["byteStride"] = stride
        views.append(view)
        acc = {"bufferView": len(views) - 1, "componentType": ctype, "count": count, "type": typ}
        if mv:
            acc["min"], acc["max"] = mv
        accessors.append(acc)
        return len(accessors) - 1

    materials = []
    primitives = []
    for m in meshes:
        if not m.idx:
            continue
        px, py, pz = m.pos[0::3], m.pos[1::3], m.pos[2::3]
        ai = add_accessor(
            _pack_f32(m.pos),
            5126,
            len(m.pos) // 3,
            "VEC3",
            ([min(px), min(py), min(pz)], [max(px), max(py), max(pz)]),
        )
        an = add_accessor(_pack_f32(m.norm), 5126, len(m.norm) // 3, "VEC3")
        au = add_accessor(_pack_f32(m.uv), 5126, len(m.uv) // 2, "VEC2")
        aj = add_accessor(_pack_u16(m.joints), 5123, len(m.joints) // 4, "VEC4")
        aw = add_accessor(_pack_f32(m.weights), 5126, len(m.weights) // 4, "VEC4")
        ad = add_accessor(_pack_u16(m.idx), 5123, len(m.idx), "SCALAR")
        mi = len(materials)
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
        primitives.append(
            {
                "attributes": {
                    "POSITION": ai,
                    "NORMAL": an,
                    "TEXCOORD_0": au,
                    "JOINTS_0": aj,
                    "WEIGHTS_0": aw,
                },
                "indices": ad,
                "material": mi,
            }
        )

    ibm = []
    for jn in joint_nodes:
        wx, wy, wz = world_pos(jn)
        ibm.extend([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -wx, -wy, -wz, 1])
    ibm_acc = add_accessor(_pack_f32(ibm), 5126, len(joint_nodes), "MAT4")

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
            at = add_accessor(_pack_f32(times), 5126, len(times), "SCALAR", ([min(times)], [max(times)]))
            typ = "VEC4" if ch["path"] == "rotation" else "VEC3"
            av = add_accessor(_pack_f32(values), 5126, len(times), typ)
            samps.append({"input": at, "output": av, "interpolation": "LINEAR"})
            chans.append({"sampler": len(samps) - 1, "target": {"node": ch["node"], "path": ch["path"]}})
        anims.append({"name": anim["name"], "channels": chans, "samplers": samps})

    gjson = {
        "asset": {"version": "2.0", "generator": "MalekWars skinned GLB"},
        "scene": 0,
        "scenes": [{"nodes": [0], "name": "Scene"}],
        "nodes": gl_nodes,
        "meshes": [{"name": "skinned", "primitives": primitives}],
        "materials": materials,
        "skins": [{"name": "rigSkin", "joints": joint_nodes, "inverseBindMatrices": ibm_acc, "skeleton": 0}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": 0}],
    }
    if anims:
        gjson["animations"] = anims

    # byteLength filled after JSON is known? Buffer length is bin size; JSON references it.
    raw_tmp = json.dumps(gjson, separators=(",", ":")).encode("utf-8")
    # bin length already final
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


def human_bones() -> list[dict]:
    # indices: 0 rig, 1 hips, 2 spine, 3 head, 4 arm_l, 5 arm_r, 6 weapon, 7 leg_l, 8 leg_r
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


def _wp(bones, idx):
    x = y = z = 0.0
    chain = []
    i = idx
    while i >= 0:
        chain.append(i)
        i = bones[i].get("parent", -1)
    for i in reversed(chain):
        t = bones[i].get("translation", [0, 0, 0])
        x += t[0]
        y += t[1]
        z += t[2]
    return x, y, z


def build_human_meshes(kit: dict, bones: list[dict]) -> list[Mesh]:
    H, S, HD, AL, AR, WP, LL, LR = 1, 2, 3, 4, 5, 6, 7, 8
    hx, hy, hz = _wp(bones, H)
    sx, sy, sz = _wp(bones, S)
    hdx, hdy, hdz = _wp(bones, HD)
    alx, aly, alz = _wp(bones, AL)
    arx, ary, arz = _wp(bones, AR)
    wpx, wpy, wpz = _wp(bones, WP)
    llx, lly, llz = _wp(bones, LL)
    lrx, lry, lrz = _wp(bones, LR)

    armor, cloth, metal, skin, pants = kit["armor"], kit["cloth"], kit["metal"], kit["skin"], kit["pants"]
    out: list[Mesh] = []

    hips_m = Mesh("hips", pants, 0.02, 0.8)
    hips_m.box(hx, hy + 0.02, hz, 0.34, 0.16, 0.22, H, S, 0.7)
    out.append(hips_m)

    spine_m = Mesh("spine", armor, 0.28 if kit.get("plate") else 0.1, 0.45)
    spine_m.box(sx, sy + 0.16, sz, 0.42, 0.42, 0.26, S, H, 0.9)
    if kit.get("belt"):
        spine_m.box(sx, sy - 0.02, sz, 0.44, 0.08, 0.28, S, H, 0.55)
    if kit.get("cape"):
        cape = Mesh("cape", kit.get("cape_c", cloth), 0.0, 0.85)
        cape.box(sx, sy + 0.02, sz - 0.20, 0.40, 0.72, 0.06, S, H, 0.85)
        out.append(cape)
    if kit.get("robe"):
        spine_m.box(sx, sy - 0.12, sz + 0.02, 0.48, 0.55, 0.32, S, H, 0.75)
    if kit.get("pauldrons"):
        spine_m.sphere(sx - 0.24, sy + 0.22, sz, 0.12, S, AL, 0.7, 6, 8)
        spine_m.sphere(sx + 0.24, sy + 0.22, sz, 0.12, S, AR, 0.7, 6, 8)
    out.append(spine_m)

    head_m = Mesh("head", skin, 0.0, 0.7)
    head_m.sphere(hdx, hdy + 0.08, hdz, 0.13, HD, S, 0.92, 8, 12)
    head_m.box(hdx - 0.045, hdy + 0.10, hdz + 0.11, 0.035, 0.025, 0.025, HD)
    head_m.box(hdx + 0.045, hdy + 0.10, hdz + 0.11, 0.035, 0.025, 0.025, HD)
    head_m.box(hdx, hdy + 0.055, hdz + 0.125, 0.035, 0.03, 0.04, HD)
    helm = kit.get("helm", "open")
    helm_m = Mesh("helm", metal, 0.55, 0.32)
    if helm == "open":
        helm_m.cyl(hdx, hdy + 0.16, hdz, 0.145, 0.09, HD, S, 8, 3)
        helm_m.box(hdx, hdy + 0.20, hdz, 0.16, 0.04, 0.16, HD)
    elif helm == "kettle":
        helm_m.cyl(hdx, hdy + 0.16, hdz, 0.16, 0.10, HD, S, 8, 3)
        helm_m.cyl(hdx, hdy + 0.12, hdz, 0.22, 0.04, HD, S, 8, 2)
    elif helm == "pointed":
        helm_m.cyl(hdx, hdy + 0.14, hdz, 0.14, 0.10, HD, S, 8, 3)
        helm_m.cone(hdx, hdy + 0.28, hdz, 0.12, 0.22, HD)
    elif helm == "crown":
        helm_m.cyl(hdx, hdy + 0.18, hdz, 0.15, 0.07, HD, S, 8, 2)
        for a in range(5):
            ang = a / 5 * math.tau
            helm_m.box(hdx + 0.14 * math.cos(ang), hdy + 0.26, hdz + 0.14 * math.sin(ang), 0.05, 0.12, 0.05, HD)
    elif helm == "hood":
        hood = Mesh("hood", cloth, 0.02, 0.8)
        hood.box(hdx, hdy + 0.16, hdz - 0.02, 0.28, 0.18, 0.28, HD, S, 0.85)
        hood.box(hdx, hdy + 0.08, hdz - 0.14, 0.22, 0.28, 0.08, HD, S, 0.8)
        out.append(hood)
    out.append(head_m)
    if helm_m.idx:
        out.append(helm_m)

    arm = Mesh("arms", armor, 0.18, 0.5)
    arm.cyl(alx, aly - 0.16, alz, 0.07, 0.42, AL, S, 10, 6)
    arm.sphere(alx, aly + 0.02, alz, 0.09, AL, S, 0.55, 6, 8)
    arm.box(alx, aly - 0.34, alz + 0.02, 0.12, 0.10, 0.12, AL)
    arm.cyl(arx, ary - 0.16, arz, 0.07, 0.42, AR, S, 10, 6)
    arm.sphere(arx, ary + 0.02, arz, 0.09, AR, S, 0.55, 6, 8)
    arm.box(arx, ary - 0.34, arz + 0.02, 0.12, 0.10, 0.12, AR)
    if kit.get("shield"):
        if kit["shield"] == "tower":
            arm.box(alx + 0.02, aly - 0.12, alz + 0.12, 0.08, 0.72, 0.42, AL)
        else:
            arm.cyl(alx + 0.02, aly - 0.12, alz + 0.10, 0.22, 0.06, AL, -1, 12, 2)
    out.append(arm)

    wpn = Mesh("weapon", metal, 0.7, 0.28)
    wk = kit.get("weapon", "sword")
    if wk == "sword":
        wpn.box(wpx, wpy - 0.02, wpz + 0.22, 0.05, 0.05, 0.72, WP, AR, 0.95)
        wpn.box(wpx, wpy - 0.02, wpz + 0.02, 0.16, 0.04, 0.06, WP)
    elif wk == "spear":
        wpn.box(wpx, wpy - 0.02, wpz + 0.45, 0.05, 0.05, 1.15, WP, AR, 0.95)
        wpn.cone(wpx, wpy - 0.02, wpz + 1.05, 0.05, 0.18, WP)
    elif wk == "bow":
        wpn.cyl(wpx, wpy, wpz + 0.12, 0.025, 0.85, WP, AR, 8, 4)
        wpn.box(wpx + 0.12, wpy, wpz + 0.12, 0.02, 0.55, 0.02, WP)
    elif wk == "crossbow":
        wpn.box(wpx, wpy, wpz + 0.18, 0.08, 0.08, 0.55, WP, AR, 0.95)
        wpn.box(wpx, wpy, wpz + 0.22, 0.55, 0.06, 0.08, WP)
    elif wk == "staff":
        wpn.cyl(wpx, wpy - 0.02, wpz + 0.28, 0.03, 1.05, WP, AR, 8, 5)
        wpn.sphere(wpx, wpy - 0.02, wpz + 0.82, 0.09, WP, AR, 0.9, 6, 8)
    elif wk == "dagger":
        wpn.box(wpx, wpy - 0.02, wpz + 0.12, 0.04, 0.04, 0.32, WP, AR, 0.9)
    elif wk == "lance":
        wpn.box(wpx, wpy - 0.02, wpz + 0.45, 0.05, 0.05, 1.4, WP, AR, 0.95)
    out.append(wpn)

    legs = Mesh("legs", pants, 0.04, 0.75)
    legs.cyl(llx, lly - 0.20, llz, 0.08, 0.46, LL, H, 10, 6)
    legs.box(llx, lly - 0.42, llz + 0.06, 0.16, 0.08, 0.26, LL)
    legs.cyl(lrx, lry - 0.20, lrz, 0.08, 0.46, LR, H, 10, 6)
    legs.box(lrx, lry - 0.42, lrz + 0.06, 0.16, 0.08, 0.26, LR)
    if kit.get("greaves"):
        g = Mesh("greaves", metal, 0.5, 0.35)
        g.cyl(llx, lly - 0.22, llz, 0.10, 0.22, LL, H, 8, 3)
        g.cyl(lrx, lry - 0.22, lrz, 0.10, 0.22, LR, H, 8, 3)
        out.append(g)
    out.append(legs)
    return [m for m in out if m.idx]


def human_anims() -> list[dict]:
    # node indices match human_bones
    def rot_ch(node, keys):
        times = [k[0] for k in keys]
        values = []
        for k in keys:
            values.extend(_q_from_euler(*k[1]))
        return {"node": node, "path": "rotation", "times": times, "values": values}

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


def horse_bones(rider: bool) -> list[dict]:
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
        # rider skeleton parented to horse
        bones += [
            {"name": "hips", "translation": [0, 0.78, -0.02], "parent": 1},
            {"name": "spine", "translation": [0, 0.25, 0], "parent": 8},
            {"name": "head", "translation": [0, 0.25, 0], "parent": 9},
            {"name": "arm_l", "translation": [-0.21, 0.10, 0], "parent": 9},
            {"name": "arm_r", "translation": [0.21, 0.10, 0], "parent": 9},
            {"name": "weapon", "translation": [0.0, -0.22, 0.06], "parent": 12},
        ]
    return bones


def horse_meshes(heavy: bool, rider_kit: dict | None) -> tuple[list[dict], list[Mesh], list[str]]:
    bones = horse_bones(rider_kit is not None)
    hide = (0.16, 0.12, 0.10) if heavy else (0.82, 0.78, 0.68)
    hx, hy, hz = _wp(bones, 1)
    body = Mesh("horse", hide, 0.02, 0.8)
    body.box(hx, hy + 0.58, hz + 0.05, 0.46, 0.40, 1.15, 1)
    body.box(hx, hy + 0.78, hz - 0.55, 0.30, 0.30, 0.38, 1)
    body.box(hx, hy + 0.88, hz - 0.78, 0.24, 0.20, 0.24, 1)
    body.box(hx, hy + 0.72, hz + 0.58, 0.08, 0.08, 0.42, 1)
    if heavy:
        body.box(hx, hy + 0.64, hz + 0.05, 0.55, 0.12, 0.78, 1)
    meshes = [body]
    legs = Mesh("hlegs", hide, 0.02, 0.8)
    for bi in (2, 3, 4, 5):
        x, y, z = _wp(bones, bi)
        legs.cyl(x, y - 0.18, z, 0.055, 0.44, bi, 1, 8, 5)
    meshes.append(legs)
    joints = ["horse", "leg_fl", "leg_fr", "leg_bl", "leg_br", "leg_l", "leg_r"]
    if rider_kit is not None:
        # scale rider geometry ~0.7 around rider hips
        rb = human_bones()
        # remap human bones onto horse bone indices 8-13 with scaled offsets already in horse_bones
        hb = human_bones()
        hm = build_human_meshes(rider_kit, hb)
        seat = _wp(bones, 8)
        for m in hm:
            for i in range(0, len(m.pos), 3):
                m.pos[i] = seat[0] + m.pos[i] * 0.70
                m.pos[i + 1] = seat[1] + (m.pos[i + 1] - 0.42) * 0.70
                m.pos[i + 2] = seat[2] + m.pos[i + 2] * 0.70
            # remap joints: human node idx -> horse node idx (hips 1->8, spine 2->9, ...)
            remap_node = {1: 8, 2: 9, 3: 10, 4: 11, 5: 12, 6: 13, 7: 8, 8: 8}
            nj = []
            for k in range(len(m.joints)):
                nj.append(remap_node.get(m.joints[k], 8))
            m.joints = nj
            meshes.append(m)
        joints += ["hips", "spine", "head", "arm_l", "arm_r", "weapon"]
    return bones, meshes, joints


def horse_anims(rider: bool) -> list[dict]:
    def rot_ch(node, keys):
        times = [k[0] for k in keys]
        values = []
        for k in keys:
            values.extend(_q_from_euler(*k[1]))
        return {"node": node, "path": "rotation", "times": times, "values": values}

    idle = {"name": "idle", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.8, (2, 0, 0)), (1.6, (0, 0, 0))])]}
    walk = {
        "name": "walk",
        "channels": [
            rot_ch(2, [(0, (-24, 0, 0)), (0.5, (24, 0, 0)), (1.0, (-24, 0, 0))]),
            rot_ch(3, [(0, (24, 0, 0)), (0.5, (-24, 0, 0)), (1.0, (24, 0, 0))]),
            rot_ch(4, [(0, (24, 0, 0)), (0.5, (-24, 0, 0)), (1.0, (24, 0, 0))]),
            rot_ch(5, [(0, (-24, 0, 0)), (0.5, (24, 0, 0)), (1.0, (-24, 0, 0))]),
        ],
    }
    run = {
        "name": "run",
        "channels": [
            rot_ch(2, [(0, (-36, 0, 0)), (0.28, (36, 0, 0)), (0.55, (-36, 0, 0))]),
            rot_ch(3, [(0, (36, 0, 0)), (0.28, (-36, 0, 0)), (0.55, (36, 0, 0))]),
            rot_ch(4, [(0, (36, 0, 0)), (0.28, (-36, 0, 0)), (0.55, (36, 0, 0))]),
            rot_ch(5, [(0, (-36, 0, 0)), (0.28, (36, 0, 0)), (0.55, (-36, 0, 0))]),
        ],
    }
    attack = {"name": "attack", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (8, 0, 0)), (0.4, (0, 0, 0))])]}
    if rider:
        attack["channels"].append(rot_ch(12, [(0, (20, 0, -10)), (0.12, (-80, 0, -10)), (0.4, (10, 0, 0))]))
    rest = {"name": "defend", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.4, (0, 0, 0))])]}
    hurt = {"name": "hurt", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.12, (-8, 0, 0)), (0.35, (0, 0, 0))])]}
    death = {"name": "death", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.8, (0, 0, 70))])]}
    victory = {"name": "victory", "channels": [rot_ch(1, [(0, (0, 0, 0)), (0.4, (6, 0, 0)), (1.0, (0, 0, 0))])]}
    return [idle, walk, run, attack, rest, hurt, death, victory]


def monster_quad(kind: str) -> tuple[list[dict], list[Mesh], list[str], list[dict]]:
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
        fur = (0.18, 0.18, 0.22)
        sx, sy, sz = _wp(bones, 1)
        body = Mesh("wolf", fur, 0.02, 0.85)
        body.box(sx, sy + 0.08, sz + 0.05, 0.42, 0.36, 0.95, 1)
        body.sphere(sx - 0.08, sy + 0.18, sz - 0.72, 0.04, 2, 1, 0.8, 5, 6)
        body.sphere(sx + 0.08, sy + 0.18, sz - 0.72, 0.04, 2, 1, 0.8, 5, 6)
        hx, hy, hz = _wp(bones, 2)
        body.box(hx, hy, hz - 0.05, 0.32, 0.28, 0.34, 2, 1, 0.75)
        tx, ty, tz = _wp(bones, 3)
        tail = Mesh("tail", fur, 0.02, 0.85)
        tail.box(tx, ty, tz + 0.2, 0.08, 0.08, 0.5, 3, 1, 0.7)
        legs = Mesh("wleg", fur, 0.02, 0.85)
        for bi in (4, 5, 6, 7):
            x, y, z = _wp(bones, bi)
            legs.cyl(x, y - 0.16, z, 0.05, 0.38, bi, 1, 8, 5)
        meshes = [body, tail, legs]
        joints = ["spine", "head", "weapon", "leg_l", "leg_r", "arm_l", "arm_r", "hips"]
        anims = human_anims()
        return bones, meshes, joints, anims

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
        c = (0.16, 0.07, 0.09)
        sx, sy, sz = _wp(bones, 1)
        abd = Mesh("abd", c, 0.05, 0.55)
        abd.sphere(sx, sy, sz - 0.18, 0.38, 1, -1, 1.0, 8, 10)
        hx, hy, hz = _wp(bones, 2)
        ceph = Mesh("ceph", c, 0.05, 0.55)
        ceph.sphere(hx, hy, hz, 0.26, 2, 1, 0.8, 7, 9)
        legs = Mesh("sleg", c, 0.04, 0.6)
        for bi in (3, 4, 5, 6):
            x, y, z = _wp(bones, bi)
            legs.box(x, y, z + 0.18, 0.06, 0.06, 0.55, bi, 1, 0.85)
        return bones, [abd, ceph, legs], ["spine", "head", "leg_l", "leg_r", "arm_l", "arm_r", "hips", "weapon"], human_anims()

    if kind == "giant":
        bones = human_bones()
        rock = (0.46, 0.42, 0.36)
        sx, sy, sz = _wp(bones, 2)
        torso = Mesh("gtorso", rock, 0.08, 0.7)
        torso.box(sx, sy + 0.2, sz, 1.05, 1.45, 0.62, 2, 1, 0.85)
        hx, hy, hz = _wp(bones, 3)
        head = Mesh("ghead", (0.55, 0.48, 0.40), 0.05, 0.7)
        head.sphere(hx, hy + 0.08, hz, 0.40, 3, 2, 0.85, 8, 10)
        legs = Mesh("gleg", rock, 0.08, 0.7)
        for bi in (7, 8):
            x, y, z = _wp(bones, bi)
            legs.cyl(x, y - 0.22, z, 0.16, 0.78, bi, 1, 8, 5)
        arms = Mesh("garm", rock, 0.08, 0.7)
        for bi in (4, 5):
            x, y, z = _wp(bones, bi)
            arms.cyl(x, y - 0.35, z, 0.14, 1.05, bi, 2, 8, 6)
        wx, wy, wz = _wp(bones, 6)
        club = Mesh("club", (0.32, 0.28, 0.24), 0.02, 0.8)
        club.box(wx, wy, wz + 0.35, 0.22, 0.22, 1.05, 6, 5, 0.9)
        return bones, [torso, head, legs, arms, club], JOINTS_HUMAN, human_anims()

    # dragon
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
    sc = (0.48, 0.12, 0.08)
    sx, sy, sz = _wp(bones, 1)
    body = Mesh("dbody", sc, 0.18, 0.45)
    body.box(sx, sy + 0.1, sz, 0.78, 0.58, 1.75, 1)
    hx, hy, hz = _wp(bones, 2)
    body.box(hx, hy - 0.1, hz + 0.15, 0.50, 0.42, 0.58, 2, 1, 0.7)
    body.sphere(hx, hy - 0.15, hz - 0.2, 0.13, 2, 1, 0.85, 6, 8)
    wing = Mesh("wing", (0.62, 0.18, 0.08), 0.05, 0.55)
    for bi, side in ((4, -1), (5, 1)):
        x, y, z = _wp(bones, bi)
        wing.box(x + side * 0.55, y, z, 1.55, 0.08, 0.78, bi, 1, 0.75)
    tx, ty, tz = _wp(bones, 3)
    tail = Mesh("dtail", sc, 0.15, 0.5)
    tail.box(tx, ty, tz + 0.35, 0.18, 0.18, 1.15, 3, 1, 0.7)
    legs = Mesh("dleg", sc, 0.15, 0.5)
    for bi in (7, 8):
        x, y, z = _wp(bones, bi)
        legs.cyl(x, y - 0.18, z, 0.08, 0.5, bi, 1, 8, 5)
    return bones, [body, wing, tail, legs], ["spine", "head", "weapon", "arm_l", "arm_r", "hips", "leg_l", "leg_r"], human_anims()


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, kit in KITS.items():
        bones = human_bones()
        meshes = build_human_meshes(kit, bones)
        write_skinned_glb(OUT / f"{name}.glb", bones, meshes, human_anims(), JOINTS_HUMAN)
        print("skinned", name)
    for fname, heavy, kit in (("rider.glb", False, KITS["swordsman"]), ("knight.glb", True, KITS["swordsman"]), ("hero_faris.glb", True, KITS["hero_malik"])):
        bones, meshes, joints = horse_meshes(heavy, kit)
        write_skinned_glb(OUT / fname, bones, meshes, horse_anims(True), joints)
        print("skinned", fname)
    for kind in ("wolf", "spider", "giant", "dragon"):
        bones, meshes, joints, anims = monster_quad(kind)
        write_skinned_glb(OUT / f"{kind}.glb", bones, meshes, anims, joints)
        print("skinned", kind)


if __name__ == "__main__":
    main()
