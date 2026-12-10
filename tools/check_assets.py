#!/usr/bin/env python3
"""Asset integrity: GLB validity, textures, skin, preview sync. No Godot required."""
from __future__ import annotations

import hashlib
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FAIL = 0


def ok(cond, msg):
    global FAIL
    print(("PASS: " if cond else "FAIL: ") + msg)
    if not cond:
        FAIL += 1


def parse(path: Path):
    d = path.read_bytes()
    off = 12
    js = None
    blob = b""
    while off + 8 <= len(d):
        clen, ctype = struct.unpack_from("<I4s", d, off)
        chunk = d[off + 8 : off + 8 + clen]
        off += 8 + clen
        if ctype == b"JSON":
            js = json.loads(chunk)
        elif ctype == b"BIN\x00":
            blob = chunk
    return js, blob


def main():
    malek = ROOT / "assets" / "models" / "malek"
    prev = ROOT / "preview" / "models" / "malek"
    needed = [
        "knight.glb",
        "hero_malik.glb",
        "catapult.glb",
        "swordsman.glb",
        "atlas.png",
    ]
    for n in needed:
        ok((malek / n).exists(), f"exists assets/models/malek/{n}")
    for n in ("knight.glb", "hero_malik.glb", "catapult.glb"):
        a, p = malek / n, prev / n
        ok(a.exists() and p.exists(), f"preview copy {n}")
        if a.exists() and p.exists():
            ok(hashlib.sha256(a.read_bytes()).digest() == hashlib.sha256(p.read_bytes()).digest(), f"gallery==game {n}")
        js, _blob = parse(a)
        ncount = len(js["nodes"])
        ok(bool(js.get("images")), f"{n} embedded image")
        ok(any("baseColorTexture" in m.get("pbrMetallicRoughness", {}) for m in js.get("materials", [])), f"{n} baseColorTexture")
        ok(bool(js.get("skins")), f"{n} skins")
        ok(any("JOINTS_0" in pr.get("attributes", {}) for m in js["meshes"] for pr in m["primitives"]), f"{n} JOINTS_0")
        bad = False
        for anim in js.get("animations", []):
            for ch in anim.get("channels", []):
                if ch["target"]["node"] >= ncount:
                    bad = True
        ok(not bad, f"{n} animation node indices")
        names = [a["name"] for a in js.get("animations", [])]
        ok("idle" in names, f"{n} idle clip")
        verts = 0
        for m in js["meshes"]:
            for pr in m["primitives"]:
                verts += js["accessors"][pr["attributes"]["POSITION"]]["count"]
        ok(verts > 800, f"{n} mesh verts={verts}")
    html = (ROOT / "preview" / "gallery3d.html").read_text(encoding="utf-8")
    ok("models/malek/" in html, "gallery loads malek/ path")
    ok("فشل تحميل" in html, "gallery has load-fail warning")
    print("failures", FAIL)
    return 0 if FAIL == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
