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
SHARED_NORMAL_NAME = "shared_character_normal_atlas.png"
SHARED_PATH = MODEL_DIR / SHARED_NAME
SHARED_NORMAL_PATH = MODEL_DIR / SHARED_NORMAL_NAME
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
GLB_HEADER = struct.Struct("<4sII")
CHUNK_HEADER = struct.Struct("<I4s")
IMAGE_MODELS = (
    "archer", "ballista", "bandit", "catapult", "crossbow", "dragon",
    "giant", "hero_faris", "hero_layla", "hero_malik", "hero_rami",
    "hero_wardun", "hero_zahra", "knight", "mage", "ram", "rider", "worker",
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


def embedded_images(path: Path):
    document, chunks, binary = read_glb(path)
    images = document.get("images", [])
    views = document.get("bufferViews", [])
    if len(images) != 2:
        raise ValueError(f"{path.name}: expected albedo and normal atlas images, found {len(images)}")

    expected_uris = (SHARED_NAME, SHARED_NORMAL_NAME)
    extracted = []
    for image_index, image in enumerate(images):
        if "bufferView" not in image:
            # Already externalized by an earlier run: the pixels live in the
            # shared file, so the same byte-identity checks still apply. This
            # keeps the step idempotent instead of failing on a second pass.
            uri = str(image.get("uri", ""))
            if uri != expected_uris[image_index]:
                raise ValueError(f"{path.name}: expected embedded PNG at image {image_index}")
            shared = MODEL_DIR / uri
            if not shared.is_file():
                raise ValueError(f"{path.name}: image {image_index} points at missing {uri}")
            payload = shared.read_bytes()
            if not payload.startswith(PNG_SIGNATURE):
                raise ValueError(f"{path.name}: {uri} is not a PNG")
            extracted.append(payload)
            continue
        if image.get("mimeType") != "image/png":
            raise ValueError(f"{path.name}: expected embedded PNG at image {image_index}")
        view_index = image["bufferView"]
        if not isinstance(view_index, int) or view_index >= len(views):
            raise ValueError(f"{path.name}: invalid image bufferView {view_index}")
        view = views[view_index]
        if view.get("buffer", 0) != 0:
            raise ValueError(f"{path.name}: image {image_index} is not in the GLB binary buffer")
        start = int(view.get("byteOffset", 0))
        end = start + int(view["byteLength"])
        if start < 0 or end > len(binary):
            raise ValueError(f"{path.name}: image {image_index} byte range is outside BIN chunk")
        payload = binary[start:end]
        if not payload.startswith(PNG_SIGNATURE):
            raise ValueError(f"{path.name}: image {image_index} is not a PNG")
        extracted.append(payload)
    return document, chunks, extracted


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

    shared_payloads = [None, None]
    shared_hashes = [None, None]
    documents = {}
    for path in paths:
        document, chunks, payloads = embedded_images(path)
        for image_index, payload in enumerate(payloads):
            digest = hashlib.sha256(payload).hexdigest()
            if shared_payloads[image_index] is None:
                shared_payloads[image_index], shared_hashes[image_index] = payload, digest
            elif digest != shared_hashes[image_index] or payload != shared_payloads[image_index]:
                label = "albedo" if image_index == 0 else "normal"
                raise SystemExit(
                    f"{label} atlas mismatch in {path.name}; refusing to change any model. "
                    "All character atlases must be byte-identical."
                )
        documents[path] = (document, chunks)

    assert shared_payloads[0] is not None and shared_payloads[1] is not None
    for shared_path, shared_name, payload in (
        (SHARED_PATH, SHARED_NAME, shared_payloads[0]),
        (SHARED_NORMAL_PATH, SHARED_NORMAL_NAME, shared_payloads[1]),
    ):
        if shared_path.exists() and shared_path.read_bytes() != payload:
            raise SystemExit(f"Existing {shared_name} differs from embedded model image")
        shared_path.write_bytes(payload)

    for path, (document, chunks) in documents.items():
        # Keep image/texture indices unchanged; only externalize shared bytes.
        for image_index, shared_name in enumerate((SHARED_NAME, SHARED_NORMAL_NAME)):
            image = document["images"][image_index]
            image.pop("bufferView", None)
            image.pop("mimeType", None)
            image["uri"] = shared_name
        write_glb(path, chunks, document)

        verified, _verified_chunks, _binary = read_glb(path)
        for image_index, shared_name in enumerate((SHARED_NAME, SHARED_NORMAL_NAME)):
            if verified.get("images", [{}])[image_index].get("uri") != shared_name:
                raise SystemExit(f"Post-write verification failed for {path.name}: {shared_name}")
            if "bufferView" in verified["images"][image_index]:
                raise SystemExit(f"Embedded image reference remains in {path.name}: {shared_name}")

    print(f"DEDUPLICATED_CHARACTER_ALBEDO_ATLAS={SHARED_PATH}")
    print(f"DEDUPLICATED_CHARACTER_NORMAL_ATLAS={SHARED_NORMAL_PATH}")
    print(f"CHARACTER_GLB_COUNT={len(paths)}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        print(f"CHARACTER_ATLAS_DEDUP_FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
