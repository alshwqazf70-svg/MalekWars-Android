#!/usr/bin/env python3
"""Strict GLB integrity and game/gallery parity checks. No third-party packages."""
from __future__ import annotations
import hashlib, json, struct, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FAIL = 0

def check(condition: bool, message: str) -> None:
    global FAIL
    print(("PASS: " if condition else "FAIL: ") + message)
    if not condition:
        FAIL += 1

def parse_glb(path: Path):
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError("file shorter than GLB header")
    magic, version, declared = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or declared != len(data):
        raise ValueError(f"invalid GLB header (magic={magic!r}, version={version}, length={declared}/{len(data)})")
    offset, doc, binary = 12, None, b""
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("truncated chunk header")
        size, kind = struct.unpack_from("<I4s", data, offset)
        offset += 8
        end = offset + size
        if end > len(data):
            raise ValueError("chunk exceeds file size")
        chunk = data[offset:end]
        if kind == b"JSON":
            doc = json.loads(chunk.decode("utf-8").rstrip(" \\0"))
        elif kind == b"BIN\0":
            binary = chunk
        offset = end
    if doc is None:
        raise ValueError("missing JSON chunk")
    return doc, binary

def validate_model(name: str, game: Path, preview: Path, require_skin: bool, require_texture: bool) -> None:
    for p in (game, preview):
        check(p.is_file(), f"{name}: exists {p.relative_to(ROOT)}")
    if not game.is_file():
        return
    try:
        doc, binary = parse_glb(game)
        check(True, f"{name}: valid GLB v2")
    except Exception as exc:
        check(False, f"{name}: invalid GLB: {exc}")
        return
    meshes = doc.get("meshes", [])
    primitives = [pr for mesh in meshes for pr in mesh.get("primitives", [])]
    vertices = 0
    for pr in primitives:
        attrs = pr.get("attributes", {})
        pos = attrs.get("POSITION")
        if pos is not None and pos < len(doc.get("accessors", [])):
            vertices += doc["accessors"][pos].get("count", 0)
    check(bool(primitives), f"{name}: has mesh primitives")
    check(len(primitives) >= 2, f"{name}: physically separated skinned surface primitives ({len(primitives)})")
    check(any("COLOR_0" in pr.get("attributes", {}) for pr in primitives), f"{name}: COLOR_0 present")
    minimum_vertices = 500 if name in {"wolf", "spider", "giant", "dragon"} else 800
    check(vertices >= minimum_vertices, f"{name}: vertex count {vertices} >= {minimum_vertices}")
    # Semantic part names live in mesh extras after the single-material merge.
    extras_parts = set()
    for mesh in meshes:
        extras = mesh.get("extras") or {}
        extras_parts.update(str(p).lower() for p in extras.get("malek_parts", []))
    material_parts = {str(m.get("name", "")).lower().removesuffix("_mat") for m in doc.get("materials", [])}
    material_parts |= extras_parts
    if name in {"hero_malik", "hero_wardun", "swordsman", "shield"}:
        required_character_parts = {"nostrils", "gorget", "faulds", "articulated_armor"}
        check(required_character_parts.issubset(material_parts),
              f"{name}: facial and articulated plate details present")
    if name == "hero_zahra":
        check("eyes" in material_parts and "niqab" not in material_parts,
              "hero_zahra: visible face and eyes match the unveiled reference design")
    if name == "worker":
        check({"worker_apron", "worker_work_cap", "haft", "weapon"}.issubset(extras_parts),
              "worker: apron, work cap and skinned mattock components are present in the authored mesh")
    if name == "archer":
        check({"quiver", "fletch"}.issubset(material_parts)
              and "plate" not in material_parts and "articulated_armor" not in material_parts,
              "archer: light leather silhouette with a visible back quiver")
    if name == "crossbow":
        check({"plate", "articulated_armor"}.issubset(material_parts),
              "crossbow: reinforced heavy-infantry armor silhouette")
    if name == "shield":
        check({"shield", "plate", "articulated_armor"}.issubset(material_parts),
              "shield bearer: tower shield and layered heavy armor")
    if name in {"knight", "hero_faris"}:
        required_barding = {
            "horse_neck_barding", "horse_chest_plates", "horse_crupper",
            "horse_caparison", "horse_caparison_gold_trim", "barding_crest",
            "barding_rivets", "horse_chamfron",
        }
        check(required_barding.issubset(material_parts),
              f"{name}: layered warhorse barding, caparison, crest and rivets present")
    hero_signature_parts = {
        "hero_malik": {"hero_signature_king", "hero_king_mantle_clasp"},
        "hero_layla": {"hero_ranger_mantle", "hero_ranger_quiver_badge"},
        "hero_zahra": {"hero_signature_oracle", "hero_oracle_mantle", "hero_oracle_focus_ring"},
        "hero_wardun": {"hero_signature_warlord", "hero_warlord_gorget_crest"},
        "hero_rami": {"hero_duelist_sash", "hero_duelist_crossguard"},
    }
    if name in hero_signature_parts:
        check(hero_signature_parts[name].issubset(material_parts),
              f"{name}: unique hero silhouette signature parts present")
    human_models = {"hero_malik", "hero_layla", "hero_zahra", "hero_wardun", "hero_rami", "worker",
                    "swordsman", "spearman", "shield", "archer", "crossbow", "mage", "bandit"}
    team_dye_models = human_models | {"knight", "hero_faris", "rider"}
    if name in team_dye_models:
        all_masks_valid = True
        any_dye_weight = False
        for primitive in primitives:
            attrs = primitive.get("attributes", {})
            color_index = attrs.get("COLOR_0")
            dye_index = attrs.get("TEXCOORD_1")
            if color_index is None or dye_index is None:
                all_masks_valid = False
                continue
            color_accessor = doc["accessors"][color_index]
            dye_accessor = doc["accessors"][dye_index]
            if color_accessor.get("type") != "VEC4" or dye_accessor.get("type") != "VEC2" or color_accessor.get("count") != dye_accessor.get("count"):
                all_masks_valid = False
                continue
            color_view = doc["bufferViews"][color_accessor["bufferView"]]
            dye_view = doc["bufferViews"][dye_accessor["bufferView"]]
            color_offset = color_view.get("byteOffset", 0) + color_accessor.get("byteOffset", 0)
            dye_offset = dye_view.get("byteOffset", 0) + dye_accessor.get("byteOffset", 0)
            color_stride = color_view.get("byteStride", 16)
            dye_stride = dye_view.get("byteStride", 8)
            for vertex_index in range(color_accessor["count"]):
                alpha = struct.unpack_from("<f", binary, color_offset + vertex_index * color_stride + 12)[0]
                dye_weight = struct.unpack_from("<f", binary, dye_offset + vertex_index * dye_stride)[0]
                if alpha < 0.999:
                    all_masks_valid = False
                if dye_weight > 0.001:
                    any_dye_weight = True
        check(all_masks_valid, f"{name}: faction dye is stored in UV2 and COLOR_0 stays fully opaque")
        check(any_dye_weight, f"{name}: authored faction dye mask contains weighted vertices")
    if name in human_models:
        skin_joints = doc.get("skins", [{}])[0].get("joints", []) if doc.get("skins") else []
        node_names = {str(doc.get("nodes", [])[j].get("name", "").lower()) for j in skin_joints if j < len(doc.get("nodes", []))}
        # 17 frozen body joints + cape_1..3 appended for the living cape (P1).
        expected_human_joints = ["hips", "spine", "head", "arm_l", "arm_r", "weapon", "leg_l", "leg_r", "neck", "forearm_l", "hand_l", "forearm_r", "hand_r", "knee_l", "foot_l", "knee_r", "foot_r", "cape_1", "cape_2", "cape_3"]
        actual_human_joints = [str(doc.get("nodes", [])[j].get("name", "")).lower() for j in skin_joints if j < len(doc.get("nodes", []))]
        check(actual_human_joints == expected_human_joints, f"{name}: exact 20-bone humanoid skin ordering (17 body + 3 cape)")
        articulated_bones = {"neck", "forearm_l", "hand_l", "forearm_r", "hand_r",
                             "knee_l", "foot_l", "knee_r", "foot_r"}
        check(articulated_bones.issubset(node_names),
              f"{name}: articulated neck, elbows, wrists, knees and ankles")
        required_human_clips = {"idle", "walk", "run", "attack", "defend", "hurt", "death", "victory"}
        actual_human_clips = {str(a.get("name", "")).lower() for a in doc.get("animations", [])}
        check(required_human_clips.issubset(actual_human_clips),
              f"{name}: complete eight-clip human animation set")
    mats = doc.get("materials", [])
    check(2 <= len(mats) <= 6, f"{name}: distinct physical surface materials within Android draw budget ({len(mats)})")
    material_names = {str(m.get("name", "")).lower() for m in mats}
    check(all(0 <= int(pr.get("material", -1)) < len(mats) for pr in primitives),
          f"{name}: every primitive references a valid surface material")
    if name in {"hero_malik", "hero_layla", "hero_zahra", "hero_wardun", "hero_rami",
                "swordsman", "spearman", "shield", "archer", "crossbow", "mage", "bandit",
                "worker", "knight", "hero_faris", "rider"}:
        check({"organic_surface", "fabric_surface", "forged_surface"}.issubset(material_names),
              f"{name}: skin/fabric/forged-metal PBR profiles are separated")
    for mat in mats:
        pbr_mat = mat.get("pbrMetallicRoughness", {})
        mat_name = str(mat.get("name", "")).lower()
        metallic = float(pbr_mat.get("metallicFactor", 0.0))
        roughness = float(pbr_mat.get("roughnessFactor", 0.5))
        if mat_name == "organic_surface":
            check(metallic <= 0.02 and roughness >= 0.85, f"{name}: organic surfaces remain non-metallic and matte")
        elif mat_name == "forged_surface":
            check(metallic >= 0.60 and roughness <= 0.45, f"{name}: forged armor has metallic response")
        elif mat_name == "fabric_surface":
            check(metallic <= 0.02 and roughness >= 0.80, f"{name}: fabric remains matte")
    textured = all(m.get("pbrMetallicRoughness", {}).get("baseColorTexture") for m in mats)
    check(textured if require_texture else True, f"{name}: every surface profile retains albedo atlas texture")
    normal_textured = all(m.get("normalTexture", {}).get("index") is not None for m in mats)
    check(normal_textured if require_texture else True, f"{name}: every surface profile uses tangent-space normal detail")
    check(len(doc.get("images", [])) >= 2 and len(doc.get("textures", [])) >= 2 if require_texture else True,
          f"{name}: shared albedo and normal texture references")
    if require_skin:
        check(bool(doc.get("skins")), f"{name}: skin present")
        check(any("JOINTS_0" in pr.get("attributes", {}) and "WEIGHTS_0" in pr.get("attributes", {}) for pr in primitives), f"{name}: weighted skinned primitive")
        if name in {"knight", "hero_faris", "rider"}:
            skin_joints = doc.get("skins", [{}])[0].get("joints", []) if doc.get("skins") else []
            node_names = {str(doc.get("nodes", [])[j].get("name", "")).lower() for j in skin_joints if j < len(doc.get("nodes", []))}
            required_horse_rig = {"horse", "leg_fl", "leg_fr", "leg_bl", "leg_br", "weapon", "spine", "head", "arm_l", "arm_r"}
            check(required_horse_rig.issubset(node_names), f"{name}: complete mounted horse + rider skeleton present")
            animation_names = {str(a.get("name", "")).lower() for a in doc.get("animations", [])}
            required_clips = {"idle", "walk", "run", "attack", "defend", "hurt", "death", "victory"}
            check(required_clips.issubset(animation_names), f"{name}: mounted gait and combat animation set present")
            if name in {"knight", "hero_faris"}:
                armor_parts = extras_parts | {str(m.get("name", "")).lower().removesuffix("_mat") for m in doc.get("materials", [])}
                required_armor = {"barding", "horse_shoulder_plates", "barding_trim", "barding_heraldry", "horse_chamfron"}
                check(required_armor.issubset(armor_parts), f"{name}: detailed warhorse armor and heraldry present")
    names = {str(a.get("name", "")).lower() for a in doc.get("animations", [])}
    check(bool(names.intersection({"idle", "idle_a"})), f"{name}: idle animation present")
    node_count = len(doc.get("nodes", []))
    bad_channels = [ch for anim in doc.get("animations", []) for ch in anim.get("channels", []) if ch.get("target", {}).get("node", node_count) >= node_count]
    check(not bad_channels, f"{name}: animation targets reference valid nodes")
    if preview.is_file():
        check(hashlib.sha256(game.read_bytes()).digest() == hashlib.sha256(preview.read_bytes()).digest(), f"{name}: game and preview copies identical")

def validate_external_horse() -> None:
    game = ROOT / "assets/models/external/horse_animations.glb"
    preview = ROOT / "preview/models/external/horse_animations.glb"
    for p in (game, preview):
        check(p.is_file(), f"external horse: exists {p.relative_to(ROOT)}")
    if not game.is_file():
        return
    try:
        doc, _binary = parse_glb(game)
        check(True, "external horse: valid GLB v2")
    except Exception as exc:
        check(False, f"external horse: invalid GLB: {exc}")
        return
    primitives = [pr for mesh in doc.get("meshes", []) for pr in mesh.get("primitives", [])]
    skins = doc.get("skins", [])
    clips = {str(a.get("name", "")).lower() for a in doc.get("animations", [])}
    check(bool(primitives), "external horse: mesh primitives present")
    check(bool(skins), "external horse: skin present")
    joint_count = len(skins[0].get("joints", [])) if skins else 0
    check(joint_count >= 50, f"external horse: skeletal joint count {joint_count} >= 50")
    required = {"idle", "walk", "run", "trot", "rear", "death"}
    check(required.issubset(clips), "external horse: idle, walk, run, trot, rear and death clips present")
    check(len(clips) >= 12, f"external horse: animation clip count {len(clips)} >= 12")
    check(bool(doc.get("images")) and bool(doc.get("textures")), "external horse: embedded texture image")
    if preview.is_file():
        check(hashlib.sha256(game.read_bytes()).digest() == hashlib.sha256(preview.read_bytes()).digest(),
              "external horse: game and preview copies identical")


def main() -> int:
    game = ROOT / "assets/models/malek"
    preview = ROOT / "preview/models/malek"
    required = ["knight", "worker", "hero_malik", "hero_layla", "hero_faris", "hero_zahra", "hero_wardun", "hero_rami", "catapult", "ballista", "ram", "trebuchet", "archer", "swordsman", "spearman", "shield", "crossbow", "rider", "mage", "bandit", "wolf", "spider", "giant", "dragon"]
    for name in required:
        validate_model(name, game / f"{name}.glb", preview / f"{name}.glb", name not in {"catapult","ballista","ram","trebuchet"}, True)
    validate_external_horse()
    model_library = (ROOT / "scripts/mesh/ModelLibrary.gd").read_text(encoding="utf-8")
    check("CURATED_UNITS" not in model_library and "kaykit_" not in model_library.lower(),
          "runtime uses authored Malek GLBs without KayKit troop overrides")
    for name in ("swordsman", "spearman", "archer", "crossbow", "mage"):
        check((game / f"{name}.glb").is_file(), f"{name}: authored troop model is available")
    atlas = game / "atlas.png"
    patlas = preview / "atlas.png"
    normal_atlas = game / "shared_character_normal_atlas.png"
    preview_normal_atlas = preview / "shared_character_normal_atlas.png"
    check(atlas.is_file(), "game albedo atlas exists")
    check(patlas.is_file(), "preview albedo atlas exists")
    check(normal_atlas.is_file(), "game shared character normal atlas exists")
    check(preview_normal_atlas.is_file(), "preview shared character normal atlas exists")
    if atlas.is_file() and patlas.is_file():
        check(hashlib.sha256(atlas.read_bytes()).digest() == hashlib.sha256(patlas.read_bytes()).digest(), "game and preview albedo atlas identical")
    if normal_atlas.is_file() and preview_normal_atlas.is_file():
        check(hashlib.sha256(normal_atlas.read_bytes()).digest() == hashlib.sha256(preview_normal_atlas.read_bytes()).digest(),
              "game and preview normal atlas identical")
    html = ROOT / "preview/gallery3d.html"
    content = html.read_text(encoding="utf-8") if html.is_file() else ""
    check("models/malek/" in content, "gallery points to Malek GLB assets")
    check("فشل تحميل النموذج الحقيقي" in content, "gallery reports failed GLB loads")
    check("requestToken" in content, "gallery rejects stale async model loads")
    check("disposeObject" in content, "gallery disposes replaced model resources")
    print("asset validation failures:", FAIL)
    if FAIL == 0:
        print("ASSET_VALIDATION_PASSED")
    return 1 if FAIL else 0

if __name__ == "__main__":
    sys.exit(main())
