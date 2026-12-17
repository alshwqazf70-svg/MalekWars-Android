#!/usr/bin/env python3
"""Guards the committed GLBs against drifting away from the generator.

test_character_geometry.py exercises the *generator*; this test inspects the
files that are actually committed and shipped to Android. It fails the moment
assets/models/malek/*.glb are regenerated but not committed (or committed from
an older generator), which is exactly how the shipped models ended up with a
single flat atlas material, 8 joints, no TEXCOORD_1 dye mask and no normal map.
"""
import json
import struct
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / "assets" / "models" / "malek"

# Every humanoid, mount and beast shipped by the generator. They share the
# atlas/dye/normal pipeline but not the bone count or the metal families.
HUMANOID = (
    "swordsman", "spearman", "shield", "archer", "crossbow", "mage", "bandit",
    "worker", "hero_malik", "hero_layla", "hero_zahra", "hero_wardun", "hero_rami",
)
MOUNT = ("rider", "knight", "hero_faris")
BEAST = ("wolf", "spider", "giant", "dragon")
SKINNED = HUMANOID + MOUNT + BEAST
SIEGE = ("catapult", "ballista", "ram", "trebuchet")


def parse(path: Path):
    data = path.read_bytes()
    offset, doc = 12, None
    while offset < len(data):
        length, kind = struct.unpack_from("<II", data, offset)
        if kind == 0x4E4F534A:
            doc = json.loads(data[offset + 8:offset + 8 + length])
        offset += 8 + length
    if doc is None:
        raise ValueError(f"{path.name}: no JSON chunk")
    return doc


def primitives(doc):
    return [pr for mesh in doc.get("meshes", []) for pr in mesh.get("primitives", [])]


class CommittedGLBFormat(unittest.TestCase):
    def test_human_surfaces_separated(self):
        for name in HUMANOID + MOUNT:
            doc = parse(MODELS / f"{name}.glb")
            mats = doc.get("materials", [])
            self.assertGreaterEqual(len(mats), 2, f"{name}: fewer than 2 surface materials")
            self.assertLessEqual(len(mats), 6, f"{name}: more than 6 surface materials")
            names = {str(m.get("name", "")).lower() for m in mats}
            for required in ("organic_surface", "fabric_surface", "forged_surface"):
                self.assertIn(required, names, f"{name}: missing {required}")
            for mat in mats:
                self.assertIn("normalTexture", mat, f"{name}: {mat.get('name')} has no normal map")
                pbr = mat.get("pbrMetallicRoughness", {})
                self.assertIn("baseColorTexture", pbr, f"{name}: {mat.get('name')} has no albedo atlas")
                metallic = float(pbr.get("metallicFactor", 0.0))
                roughness = float(pbr.get("roughnessFactor", 0.5))
                mat_name = str(mat.get("name", "")).lower()
                if mat_name == "organic_surface":
                    self.assertLessEqual(metallic, 0.02, f"{name}: organic metal")
                    self.assertGreaterEqual(roughness, 0.85, f"{name}: organic roughness")
                elif mat_name == "fabric_surface":
                    self.assertLessEqual(metallic, 0.02, f"{name}: fabric metal")
                    self.assertGreaterEqual(roughness, 0.80, f"{name}: fabric roughness")
                elif mat_name == "forged_surface":
                    self.assertGreaterEqual(metallic, 0.60, f"{name}: forged metal")
                    self.assertLessEqual(roughness, 0.45, f"{name}: forged roughness")

    def test_dye_mask_and_alpha(self):
        for name in SKINNED:
            doc = parse(MODELS / f"{name}.glb")
            binary, views, accessors = _binary(MODELS / f"{name}.glb")
            weighted = False
            for pr in primitives(doc):
                attrs = pr.get("attributes", {})
                self.assertIn("TEXCOORD_1", attrs, f"{name}: faction dye mask missing")
                self.assertIn("COLOR_0", attrs, f"{name}: vertex colour missing")
                # COLOR_0 must be fully opaque: alpha is opacity in glTF, never a mask.
                colours = _floats(binary, views, accessors, attrs["COLOR_0"], 4)
                self.assertTrue(all(a > 0.999 for a in colours[3::4]),
                                f"{name}: transparent COLOR_0 alpha")
                dye = _floats(binary, views, accessors, attrs["TEXCOORD_1"], 2)
                weighted = weighted or any(w > 0.001 for w in dye[0::2])
            # Beasts have no faction cloth, so only the human/mounted kits must
            # actually carry dye weight.
            if name in HUMANOID + MOUNT:
                self.assertTrue(weighted, f"{name}: dye mask has no weighted vertex")

    def test_skinning_and_clips(self):
        for name in SKINNED:
            doc = parse(MODELS / f"{name}.glb")
            skin = doc["skins"][0]
            minimum = 17 if name in HUMANOID else (13 if name in MOUNT else 8)
            self.assertGreaterEqual(len(skin["joints"]), minimum, f"{name}: too few joints")
            joint_names = [str(doc["nodes"][j].get("name", "")).lower() for j in skin["joints"]]
            core = ["hips", "spine", "head", "arm_l", "arm_r", "weapon", "leg_l", "leg_r"]
            if name in HUMANOID:
                self.assertEqual(joint_names[:8], core, f"{name}: core joint order changed")
            if name in MOUNT:
                self.assertEqual(joint_names[:7],
                                 ["horse", "leg_fl", "leg_fr", "leg_bl", "leg_br", "leg_l", "leg_r"],
                                 f"{name}: mounted joint order changed")
            self.assertEqual(len(joint_names), len(set(joint_names)), f"{name}: duplicate joint names")
            clips = {str(a.get("name", "")).lower() for a in doc.get("animations", [])}
            self.assertEqual(clips, {"idle", "walk", "run", "attack", "defend", "hurt", "death", "victory"},
                             f"{name}: animation set drifted")
            binary, views, accessors = _binary(MODELS / f"{name}.glb")
            for anim in doc.get("animations", []):
                for sampler in anim["samplers"]:
                    values = accessors[sampler["output"]]["count"]
                    times = accessors[sampler["input"]]["count"]
                    self.assertEqual(values, times, f"{name}: clip {anim['name']} output/input mismatch")

    def test_u16_surface_budget(self):
        for name in SKINNED + SIEGE:
            doc = parse(MODELS / f"{name}.glb")
            for pr in primitives(doc):
                count = doc["accessors"][pr["attributes"]["POSITION"]]["count"]
                self.assertLess(count, 65536, f"{name}: surface exceeds the u16 vertex range")

    def test_shared_albedo_atlas_matches_the_embedded_image(self):
        # build_atlas(512) is what every GLB embeds and what the runtime fallback
        # material loads. Comparing the committed PNG against the generator output
        # catches a stale atlas here, before the dedupe step has to refuse it.
        sys.path.insert(0, str(ROOT / "tools"))
        import malek_geom  # noqa: E402  (standard library only)

        albedo = (MODELS / "shared_character_atlas.png").read_bytes()
        self.assertEqual(albedo, malek_geom.build_atlas(512),
                         "shared_character_atlas.png drifted from build_atlas(512)")
        normal = (MODELS / "shared_character_normal_atlas.png").read_bytes()
        self.assertEqual(normal, malek_geom.build_normal_atlas(512),
                         "shared_character_normal_atlas.png drifted from build_normal_atlas(512)")

    def test_shared_atlases_committed(self):
        self.assertTrue((MODELS / "shared_character_atlas.png").is_file(), "shared albedo atlas missing")
        self.assertTrue((MODELS / "shared_character_normal_atlas.png").is_file(), "shared normal atlas missing")
        self.assertTrue((MODELS / "atlas.png").is_file(), "authored atlas missing")
        for name in ("archer", "mage", "worker"):
            self.assertTrue((MODELS / f"{name}.glb").is_file(), f"{name}.glb missing")


def _binary(path: Path):
    """Return (binary blob, bufferViews, accessors) for float decoding."""
    doc = parse(path)
    data = path.read_bytes()
    offset, blob = 12, b""
    while offset < len(data):
        length, kind = struct.unpack_from("<II", data, offset)
        if kind == 0x004E4942:
            blob = data[offset + 8:offset + 8 + length]
        offset += 8 + length
    return blob, doc["bufferViews"], doc["accessors"]


def _floats(blob, views, accessors, accessor_index, width):
    accessor = accessors[accessor_index]
    view = views[accessor["bufferView"]]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    count = accessor["count"] * width
    values = struct.unpack_from("<" + "f" * count, blob, start)
    return list(values)


if __name__ == "__main__":
    unittest.main()
