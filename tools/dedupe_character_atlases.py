#!/usr/bin/env python3
"""Deduplicate the identical embedded character atlas across Malek GLB models.

This is a build-time transformation only: source GLBs are generated as usual,
then their identical embedded PNG is extracted once and each model is pointed
at that shared PNG. Mesh, skin, animation, material and UV data are untouched.
"""
from __future__ import annotations

import hashlib
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODEL_DIR = ROOT / "assets" / "models" / "malek"
SHARED_NAME = "shared_character_atlas.png"
SHARED_PATH = MODEL_DIR / SHARED_NAME
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
GLB_HEADER = struct.Struct("<4sII")
CHUNK_HEADER = struct.Struct("<I4s")
IMAGE_MODELS = (
    "archer", "ballista", "bandit", "catapult", "crossbow", "dragon",
    "giant", "hero_faris", "hero_layla", "hero_malik", "hero_rami",
    "hero_wardun", "hero_zahra", "knight", "mage", "ram", "rider",
    "shield", "spearman", "spider", "swordsman", "trebuchet", "wolf",
)


def read_glb(path: Path):
    data = path.read_bytes()
    if len(data) < GLB_HEADER.size:
        raise ValueError(f"{path.name}: truncated GLB header")
    magic, version, declared = GLB_HEADER.unpack_from(data)
    if magic != b"glTF" or version != 2 or declared != len(data):
        raise ValueError(f"{path.name}: invalid GLB v2 header ({declared}/{len(data)})")

    chunks = []
    offset = GLB_HEADER.size
    while offset < len(data):
        if offset + CHUNK_HEADER.size > len(data):
            raise ValueError(f"{path.name}: truncated chunk header")
        size, kind = CHUNK_HEADER.unpack_from(data, offset)
        start = offset + CHUNK_HEADER.size
        end = start + size
        if end > len(data):
            raise ValueError(f"{path.name}: chunk exceeds file")
        chunks.append((kind, data[start:end]))
        offset = end

    json_chunks = [chunk for kind, chunk in chunks if kind == b"JSON"]
    bin_chunks = [chunk for kind, chunk in chunks if kind == b"BIN\0"]
    if len(json_chunks) != 1 or len(bin_chunks) != 1:
        raise ValueError(f"{path.name}: expected exactly one JSON and BIN chunk")
    document = json.loads(json_chunks[0].decode("utf-8").rstrip(" \t\r\n\0"))
    return document, chunks, bin_chunks[0]


def embedded_atlas(path: Path):
    document, chunks, binary = read_glb(path)
    images = document.get("images", [])
    views = document.get("bufferViews", [])
    if len(images) != 1:
        raise ValueError(f"{path.name}: expected one shared atlas image, found {len(images)}")
    image = images[0]
    if image.get("mimeType") != "image/png" or "bufferView" not in image:
        raise ValueError(f"{path.name}: expected embedded PNG atlas")
    view_index = image["bufferView"]
    if not isinstance(view_index, int) or view_index >= len(views):
        raise ValueError(f"{path.name}: invalid atlas bufferView")
    view = views[view_index]
    if view.get("buffer", 0) != 0:
        raise ValueError(f"{path.name}: atlas is not in the GLB binary buffer")
    start = int(view.get("byteOffset", 0))
    end = start + int(view["byteLength"])
    if start < 0 or end > len(binary):
        raise ValueError(f"{path.name}: atlas byte range is outside BIN chunk")
    atlas = binary[start:end]
    if not atlas.startswith(PNG_SIGNATURE):
        raise ValueError(f"{path.name}: embedded image is not a PNG")
    return document, chunks, atlas


def write_glb(path: Path, chunks, document) -> None:
    encoded = json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    encoded += b" " * ((-len(encoded)) % 4)
    rebuilt = bytearray(b"\0" * GLB_HEADER.size)
    for kind, payload in chunks:
        if kind == b"JSON":
            payload = encoded
        rebuilt += CHUNK_HEADER.pack(len(payload), kind)
        rebuilt += payload
    GLB_HEADER.pack_into(rebuilt, 0, b"glTF", 2, len(rebuilt))
    temp = path.with_suffix(path.suffix + ".dedupe.tmp")
    temp.write_bytes(rebuilt)
    temp.replace(path)


def main() -> int:
    paths = [MODEL_DIR / f"{name}.glb" for name in IMAGE_MODELS]
    missing = [p.name for p in paths if not p.is_file()]
    if missing:
        raise SystemExit("Missing generated character GLBs: " + ", ".join(missing))

    common_atlas = None
    common_hash = None
    documents = {}
    for path in paths:
        document, chunks, atlas = embedded_atlas(path)
        digest = hashlib.sha256(atlas).hexdigest()
        if common_atlas is None:
            common_atlas, common_hash = atlas, digest
        elif digest != common_hash or atlas != common_atlas:
            raise SystemExit(
                f"Atlas mismatch in {path.name}; refusing to change any model. "
                "All character atlases must be byte-identical."
            )
        documents[path] = (document, chunks)

    assert common_atlas is not None
    if SHARED_PATH.exists() and SHARED_PATH.read_bytes() != common_atlas:
        raise SystemExit(f"Existing {SHARED_NAME} differs from embedded model atlas")
    SHARED_PATH.write_bytes(common_atlas)

    for path, (document, chunks) in documents.items():
        # Keep the same image/material/texture indices; only change where the
        # image bytes come from. All mesh, UV, skin and animation data is intact.
        image = document["images"][0]
        image.pop("bufferView", None)
        image.pop("mimeType", None)
        image["uri"] = SHARED_NAME
        write_glb(path, chunks, document)

        verified, _verified_chunks, _binary = read_glb(path)
        if verified.get("images", [{}])[0].get("uri") != SHARED_NAME:
            raise SystemExit(f"Post-write verification failed for {path.name}")
        if "bufferView" in verified["images"][0]:
            raise SystemExit(f"Embedded image reference remains in {path.name}")

    print(f"CHARACTER_ATLAS_DEDUP_PASSED models={len(paths)}")
    print(f"shared_png_bytes={len(common_atlas)} sha256={common_hash}")
    print(f"duplicate_embedded_png_bytes_avoided={(len(paths) - 1) * len(common_atlas)}")
    print("mesh, skin, UV, material indices and animation chunks were preserved")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"CHARACTER_ATLAS_DEDUP_FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
