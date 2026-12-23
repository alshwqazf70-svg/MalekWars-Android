#!/usr/bin/env python3
"""Bakes KayKit (CC0) models into compact files the game loads directly.

Characters are decimated, skinned on the CPU for a few frames of a run and an
attack animation, and stored as vertex-animation textures. Buildings and nature
props are stored as static vertex-coloured meshes.

    git clone https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0 Adventurers
    (same for Skeletons-1.0 as Skeletons and Medieval-Hexagon-Pack-1.0 as Hexagon)
    pip install numpy pillow fast-simplification
    python3 tools/bake_models.py <folder holding the clones>

Layout of a .vat file (little endian):
    "VAT1", u32 verts, u32 indices, u32 run_frames, u32 attack_frames,
    f32 run_seconds, f32 attack_seconds, u8 rgba[verts], u32 index[indices],
    half xyz positions[frames][verts], half xyz normals[frames][verts]
Alpha of the colour is the team-tint weight.
"""
import base64
import io
import json
import pathlib
import struct
import sys

import fast_simplification
import numpy as np
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "models"
CTYPE = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Gltf:
    def __init__(self, path: pathlib.Path):
        self.path = path
        raw = path.read_bytes()
        blob = b""
        if raw[:4] == b"glTF":
            n = struct.unpack("<I", raw[12:16])[0]
            self.j = json.loads(raw[20:20 + n])
            blob = raw[20 + n + 8:]
        else:
            self.j = json.loads(raw)
        self.buffers = [blob if "uri" not in b else self._uri(b["uri"]) for b in self.j["buffers"]]
        self.nodes = self.j["nodes"]
        self.parent = {c: i for i, n in enumerate(self.nodes) for c in n.get("children", [])}
        self.names = {n.get("name", str(i)): i for i, n in enumerate(self.nodes)}
        self.textures = {}

    def _uri(self, uri):
        if uri.startswith("data:"):
            return base64.b64decode(uri.split(",", 1)[1])
        return (self.path.parent / uri).read_bytes()

    def acc(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        dt = CTYPE[a["componentType"]]
        n = NCOMP[a["type"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        size = dt().itemsize * n
        stride = v.get("byteStride", size)
        buf = np.frombuffer(self.buffers[v["buffer"]], np.uint8, (a["count"] - 1) * stride + size, start)
        if stride != size:
            buf = np.concatenate([buf[k * stride:k * stride + size] for k in range(a["count"])])
        out = np.frombuffer(buf.tobytes(), dt).reshape(a["count"], n)
        if a.get("normalized"):
            out = out / np.iinfo(dt).max
        return out

    def texture(self, material):
        mat = self.j["materials"][material]
        pbr = mat.get("pbrMetallicRoughness", {})
        base = np.array(pbr.get("baseColorFactor", [1, 1, 1, 1])[:3])
        if "baseColorTexture" not in pbr:
            return None, np.where(base <= 0.0031308, base * 12.92, 1.055 * base ** (1 / 2.4) - 0.055)
        src = self.j["textures"][pbr["baseColorTexture"]["index"]]["source"]
        if src not in self.textures:
            im = self.j["images"][src]
            if "uri" in im:
                data = self._uri(im["uri"])
            else:
                v = self.j["bufferViews"][im["bufferView"]]
                data = self.buffers[v["buffer"]][v.get("byteOffset", 0):][:v["byteLength"]]
            self.textures[src] = np.asarray(Image.open(io.BytesIO(data)).convert("RGB")) / 255.0
        return self.textures[src], base

    # ------------------------------------------------------------- posing
    def local(self, i, pose):
        n = self.nodes[i]
        if "matrix" in n:
            return np.array(n["matrix"], float).reshape(4, 4).T
        p = pose.get(i, {})
        t = p.get("translation", n.get("translation", [0, 0, 0]))
        x, y, z, w = p.get("rotation", n.get("rotation", [0, 0, 0, 1]))
        s = p.get("scale", n.get("scale", [1, 1, 1]))
        r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                      [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        m = np.eye(4)
        m[:3, :3] = r * np.array(s)
        m[:3, 3] = t
        return m

    def world(self, pose):
        cache = {}

        def get(i):
            if i not in cache:
                m = self.local(i, pose)
                cache[i] = get(self.parent[i]) @ m if i in self.parent else m
            return cache[i]

        return [get(i) for i in range(len(self.nodes))]

    def animation(self, name):
        a = next(a for a in self.j["animations"] if a["name"] == name)
        tracks = []
        end = 0.0
        for c in a["channels"]:
            s = a["samplers"][c["sampler"]]
            times = self.acc(s["input"])[:, 0]
            values = self.acc(s["output"])
            tracks.append((c["target"]["node"], c["target"]["path"], times, values, s.get("interpolation", "LINEAR")))
            end = max(end, float(times[-1]))
        return tracks, end

    def pose(self, tracks, t):
        out = {}
        for node, path, times, values, mode in tracks:
            if mode == "CUBICSPLINE":
                values = values[1::3]
            k = int(np.clip(np.searchsorted(times, t, "right") - 1, 0, len(times) - 1))
            v = values[k]
            if mode == "LINEAR" and k + 1 < len(times):
                f = float(np.clip((t - times[k]) / max(1e-6, times[k + 1] - times[k]), 0, 1))
                b = values[k + 1]
                if path == "rotation" and np.dot(v, b) < 0:
                    b = -b
                v = v * (1 - f) + b * f
                if path == "rotation":
                    v = v / np.linalg.norm(v)
            out.setdefault(node, {})[path] = v
        return out


def parts_of(g: Gltf, node: int, attach_to=None, host=None):
    """Raw triangle soups of one mesh node: positions, faces, colours, bone weights."""
    n = g.nodes[node]
    host = host or g
    for pr in g.j["meshes"][n["mesh"]]["primitives"]:
        pos = g.acc(pr["attributes"]["POSITION"]).astype(float)
        faces = g.acc(pr["indices"]).reshape(-1, 3).astype(np.int64)
        tex, factor = g.texture(pr["material"])
        if tex is None:
            col = np.tile(factor, (len(faces), 1))
        else:
            uv = g.acc(pr["attributes"]["TEXCOORD_0"]).astype(float)
            c = uv[faces].mean(axis=1) % 1.0
            h, w = tex.shape[:2]
            col = tex[(c[:, 1] * h).astype(int) % h, (c[:, 0] * w).astype(int) % w] * factor
        if attach_to is None and "skin" in n:
            sk = g.j["skins"][n["skin"]]
            joints = np.array(sk["joints"])[g.acc(pr["attributes"]["JOINTS_0"]).astype(int)]
            weights = g.acc(pr["attributes"]["WEIGHTS_0"]).astype(float)
            inv = g.acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
            bind = {j: inv[k] for k, j in enumerate(sk["joints"])}
        else:
            target = node if attach_to is None else attach_to
            joints = np.full((len(pos), 4), target)
            weights = np.tile([1.0, 0, 0, 0], (len(pos), 1))
            bind = {target: np.eye(4)}
        yield pos, faces, col, joints, weights, bind


def weld(pos, faces):
    key, first, inv = np.unique(np.round(pos, 4), axis=0, return_index=True, return_inverse=True)
    f = inv.reshape(-1)[faces]
    keep = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    return pos[first], f, keep, first


def decimate(part, target):
    pos, faces, col, joints, weights, bind = part
    p, f, keep, first = weld(pos, faces)
    f, col = f[keep], col[keep]
    joints, weights = joints[first], weights[first]
    if len(f) > target:
        np_, nf = fast_simplification.simplify(p.astype(np.float32), f.astype(np.int32),
                                               target_count=int(max(8, target)), agg=5)
    else:
        np_, nf = p, f
    np_ = np.asarray(np_, float)
    nearest = np.array([int(np.argmin(((p - v) ** 2).sum(1))) for v in np_])
    old_c = p[f].mean(axis=1)
    new_col = np.array([col[int(np.argmin(((old_c - c) ** 2).sum(1)))] for c in np_[nf].mean(axis=1)])
    return np_, np.asarray(nf, int), new_col, joints[nearest], weights[nearest], bind


def split_by_colour(faces, colours):
    """Vertices shared by faces of different colours are duplicated."""
    lookup, verts, out = {}, [], np.zeros_like(faces)
    q = np.round(colours * 63).astype(int)
    vcol = []
    for i, tri in enumerate(faces):
        for k, v in enumerate(tri):
            key = (int(v), tuple(q[i]))
            if key not in lookup:
                lookup[key] = len(verts)
                verts.append(int(v))
                vcol.append(colours[i])
            out[i, k] = lookup[key]
    return np.array(verts), np.array(vcol), out


def tint_weight(c, strength):
    r, gr, b = c
    skin = r > 0.6 and 0.35 < gr < 0.8 and r - b > 0.18 and r > gr > b
    if skin:
        return 0.0
    # Steel and leather highlights stay mostly unpainted so helmets catch the eye.
    metal = max(c) > 0.45 and max(c) - min(c) < 0.14
    return max(strength, 0.75) * 0.9 if metal else strength


def bake_character(g: Gltf, spec: dict, root: pathlib.Path):
    parts = []
    for name, node in g.names.items():
        n = g.nodes[node]
        if "mesh" not in n:
            continue
        if "skin" in n or name in spec["gear"]:
            parts += list(parts_of(g, node))
    for bone, rel in spec.get("extra", []):
        prop = Gltf(root / rel)
        for i, n in enumerate(prop.nodes):
            if "mesh" in n:
                parts += list(parts_of(prop, i, attach_to=g.names[bone], host=g))
    total = sum(len(p[1]) for p in parts)
    parts = [decimate(p, spec["tris"] * len(p[1]) / total) for p in parts]

    clips = []
    for name, frames in ((spec["run"], spec["frames"]), (spec["attack"], spec["frames"])):
        tracks, end = g.animation(name)
        posed = []
        for k in range(frames):
            w = g.world(g.pose(tracks, end * k / frames))
            chunk = []
            for pos, faces, col, joints, weights, bind in parts:
                mats = np.zeros((len(g.nodes), 4, 4))
                for j, inv in bind.items():
                    mats[j] = w[j] @ inv
                m = (mats[joints] * weights[:, :, None, None]).sum(axis=1)
                v = np.einsum("nij,nj->ni", m[:, :3, :3], pos) + m[:, :3, 3]
                chunk.append(v)
            posed.append(chunk)
        clips.append((posed, end, frames))

    verts, cols, idx, base = [], [], [], 0
    for pi, (pos, faces, col, *_rest) in enumerate(parts):
        src, vcol, f = split_by_colour(faces, col)
        verts.append((pi, src))
        cols.append(vcol)
        idx.append(f + base)
        base += len(src)
    idx = np.concatenate(idx)
    cols = np.concatenate(cols)

    all_pos, all_nrm = [], []
    for posed, _, _ in clips:
        for chunk in posed:
            frame_pos, frame_nrm = [], []
            for pi, src in verts:
                p = chunk[pi]
                f = parts[pi][1]
                fn = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
                vn = np.zeros_like(p)
                for k in range(3):
                    np.add.at(vn, f[:, k], fn)
                vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
                frame_pos.append(p[src])
                frame_nrm.append(vn[src])
            all_pos.append(np.concatenate(frame_pos))
            all_nrm.append(np.concatenate(frame_nrm))
    all_pos, all_nrm = np.array(all_pos), np.array(all_nrm)
    # Game units face -Z; feet on the ground; body height normalised.
    all_pos[..., [0, 2]] *= -1
    all_nrm[..., [0, 2]] *= -1
    rest = all_pos[0]
    height = np.percentile(rest[:, 1], 98) - min(0.0, rest[:, 1].min())
    all_pos *= spec["height"] / height
    rgba = np.zeros((len(cols), 4), np.uint8)
    rgba[:, :3] = np.clip(cols * 255, 0, 255)
    rgba[:, 3] = [int(255 * tint_weight(c, spec["tint"])) for c in cols]
    # glTF front faces are counter-clockwise, Godot's are clockwise.
    idx = idx[:, [0, 2, 1]]
    head = b"VAT1" + struct.pack("<IIIIff", len(rgba), idx.size, clips[0][2], clips[1][2], clips[0][1], clips[1][1])
    return head + rgba.tobytes() + idx.astype("<u4").tobytes() + all_pos.astype("<f2").tobytes() \
        + all_nrm.astype("<f2").tobytes()


def bake_prop(path: pathlib.Path):
    """Static mesh: "MSH1", u32 verts, then f32 position, normal, rgb per corner."""
    g = Gltf(path)
    w = g.world({})
    out_p, out_n, out_c = [], [], []
    for i, n in enumerate(g.nodes):
        if "mesh" not in n:
            continue
        for pos, faces, col, *_ in parts_of(g, i, attach_to=i):
            p = pos @ w[i][:3, :3].T + w[i][:3, 3]
            tri = p[faces[:, [0, 2, 1]]]
            fn = -np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
            fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-9)
            out_p.append(tri.reshape(-1, 3))
            out_n.append(np.repeat(fn, 3, axis=0))
            out_c.append(np.repeat(col, 3, axis=0))
    data = np.concatenate([np.concatenate(out_p), np.concatenate(out_n), np.concatenate(out_c)], axis=0)
    count = sum(len(x) for x in out_p)
    return b"MSH1" + struct.pack("<I", count) + data.astype("<f4").tobytes()


ADV = "Adventurers/addons/kaykit_character_pack_adventures/"
SKE = "Skeletons/addons/kaykit_character_pack_skeletons/"


def char(pack, name, gear=(), run="Running_A", attack="1H_Melee_Attack_Chop", tris=700, tint=0.8,
         frames=10, height=0.75, extra=()):
    folder = ADV if pack == "a" else SKE
    return dict(file=folder + "Characters/gltf/%s.glb" % name, gear=gear, run=run, attack=attack, tris=tris,
                tint=tint, frames=frames, height=height,
                extra=[(b, SKE + "Assets/gltf/%s.gltf" % a) for b, a in extra])


def characters():
    k = "a"
    s = "s"
    blade = [("handslot.r", "Skeleton_Blade"), ("handslot.l", "Skeleton_Shield_Small_A")]
    return {
        "sprite": char(k, "Knight", ["1H_Sword", "Knight_Helmet"], tris=640),
        "guardian": char(k, "Knight", ["1H_Sword", "Knight_Helmet", "Spike_Shield", "Knight_Cape"]),
        "dasher": char(k, "Rogue", ["Knife", "Knife_Offhand"], attack="Dualwield_Melee_Attack_Chop", tris=640),
        "giant": char(k, "Barbarian", ["1H_Axe"], tris=1400, tint=0.85, frames=16),
        "champ_titan": char(k, "Barbarian", ["2H_Axe", "Barbarian_Hat", "Barbarian_Cape"],
                            attack="2H_Melee_Attack_Spin", tris=2400, tint=0.5, frames=16),
        "champ_archer": char(k, "Rogue_Hooded", ["2H_Crossbow", "Rogue_Cape"], attack="2H_Ranged_Shoot",
                             tris=2400, tint=0.5, frames=16),
        "champ_mecha": char(k, "Knight", ["2H_Sword", "Knight_Helmet", "Knight_Cape", "Badge_Shield"],
                            attack="2H_Melee_Attack_Slice", tris=2400, tint=0.45, frames=16),
        "champ_dino": char(k, "Mage", ["2H_Staff", "Mage_Hat", "Mage_Cape"], attack="Spellcast_Shoot",
                           tris=2400, tint=0.4, frames=16),
        "imp": char(s, "Skeleton_Minion", tris=640, tint=0.55),
        "sprinter": char(s, "Skeleton_Rogue", ["Skeleton_Rogue_Hood"], run="Running_B", tris=640, tint=0.6),
        "brute": char(s, "Skeleton_Warrior", ["Skeleton_Warrior_Helmet"], tris=650, tint=0.5, extra=blade),
        "hexer": char(s, "Skeleton_Mage", ["Skeleton_Mage_Hat"], attack="Spellcast_Shoot", tris=600,
                      tint=0.6, extra=[("handslot.r", "Skeleton_Staff")]),
        "bomber": char(s, "Skeleton_Minion", attack="Cheer", tris=640, tint=0.9),
        "summoner": char(s, "Skeleton_Mage", ["Skeleton_Mage_Hat"], attack="Spellcast_Summon", tris=900,
                         tint=0.75, extra=[("handslot.r", "Skeleton_Staff")]),
        "golem": char(s, "Skeleton_Warrior", ["Skeleton_Warrior_Helmet", "Skeleton_Warrior_Cloak"],
                      run="Walking_D_Skeletons", tris=1500, tint=0.55, frames=16,
                      extra=[("handslot.r", "Skeleton_Axe"), ("handslot.l", "Skeleton_Shield_Large_B")]),
        "warlord": char(s, "Skeleton_Warrior", ["Skeleton_Warrior_Helmet", "Skeleton_Warrior_Cloak"],
                        run="Walking_D_Skeletons", attack="2H_Melee_Attack_Chop", tris=3000, tint=0.45,
                        frames=16, extra=[("handslot.r", "Skeleton_Axe"),
                                          ("handslot.l", "Skeleton_Shield_Large_A")]),
    }


def main() -> None:
    root = pathlib.Path(sys.argv[1])
    only = sys.argv[2:]
    OUT.mkdir(parents=True, exist_ok=True)
    for name, spec in characters().items():
        if only and name not in only:
            continue
        data = bake_character(Gltf(root / spec["file"]), spec, root)
        (OUT / (name + ".vat")).write_bytes(data)
        print(name, struct.unpack("<II", data[4:12]), len(data) // 1024, "KB")
    if only:
        return
    hexes = root / "Hexagon"
    wanted = ["building_castle_red", "building_tower_A_red", "building_tower_B_red", "building_tower_A_blue",
              "building_tower_catapult_red", "building_home_A_blue", "building_home_B_blue", "building_windmill_blue",
              "building_church_blue", "building_blacksmith_blue", "building_market_blue", "building_barracks_red",
              "building_destroyed", "wall_straight", "trees_A_large", "trees_B_large", "tree_single_A",
              "rock_single_A", "rock_single_C", "mountain_A_grass_trees", "mountain_B", "mountain_C_grass",
              "cloud_big", "flag_red", "barrel", "crate_A_big", "tent", "hills_A_trees"]
    for name in wanted:
        found = sorted(hexes.rglob(name + ".gltf"))
        if not found:
            print("missing", name)
            continue
        data = bake_prop(found[0])
        (OUT / (name + ".msh")).write_bytes(data)
        print(name, len(data) // 1024, "KB")


if __name__ == "__main__":
    main()
