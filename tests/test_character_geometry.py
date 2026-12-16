#!/usr/bin/env python3
"""Regression checks for generated anatomy without changing the skeleton."""
import sys
import unittest
import struct
import zlib
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
from gen_malek_glb import (KITS, JOINTS_HUMAN, HL, HR, build_human_meshes,
                           horse_meshes, human_bones)
from malek_geom import build_atlas, tile_uv


class CharacterGeometryTests(unittest.TestCase):
    def test_worker_hands_are_skin_and_keep_hand_bones(self):
        meshes = build_human_meshes(KITS['worker'], human_bones())
        skin = next(mesh for mesh in meshes if mesh.name == 'head')
        arms = next(mesh for mesh in meshes if mesh.name == 'arms')
        self.assertEqual(skin.tile, 'skin')
        self.assertIn(HL, skin.joints)
        self.assertIn(HR, skin.joints)
        self.assertNotIn(HL, arms.joints)
        self.assertNotIn(HR, arms.joints)
        self.assertEqual(len(JOINTS_HUMAN), 17)

    def test_sculpt_preserves_normalized_skin_weights_and_valid_uvs(self):
        for name in ('worker', 'swordsman', 'hero_malik'):
            meshes = build_human_meshes(KITS[name], human_bones())
            for mesh in meshes:
                self.assertEqual(len(mesh.joints), len(mesh.weights))
                for offset in range(0, len(mesh.weights), 4):
                    weights = mesh.weights[offset:offset + 4]
                    self.assertAlmostEqual(sum(weights), 1.0, places=5, msg=name)
                self.assertTrue(all(0.0 <= uv <= 1.0 for uv in mesh.uv), name)
                self.assertTrue(all(0 <= joint < len(JOINTS_HUMAN) + 1 for joint in mesh.joints), name)

    def test_atlas_uv_rows_match_png_top_down_layout(self):
        # The PNG atlas is written top-down, but TILE rows are logical bottom-up.
        # These ranges prevent skin from sampling the scale/brick tile again.
        skin_v = tile_uv('skin', 0.5, 0.5)[1]
        steel_v = tile_uv('steel', 0.5, 0.5)[1]
        scale_v = tile_uv('scale', 0.5, 0.5)[1]
        self.assertLess(skin_v, 0.25)
        self.assertAlmostEqual(steel_v, skin_v, places=7)
        cloth_v = tile_uv('cloth', 0.5, 0.5)[1]
        self.assertGreater(cloth_v, 0.25)
        self.assertLess(cloth_v, 0.50)
        self.assertGreater(scale_v, 0.75)

    def test_generated_atlas_pixels_match_material_tile_names(self):
        png = build_atlas(128)
        pos = 8
        image_data = bytearray()
        width = height = 0
        while pos < len(png):
            length = struct.unpack(">I", png[pos:pos + 4])[0]
            kind = png[pos + 4:pos + 8]
            payload = png[pos + 8:pos + 8 + length]
            if kind == b"IHDR":
                width, height = struct.unpack(">II", payload[:8])
            elif kind == b"IDAT":
                image_data.extend(payload)
            pos += length + 12
        raw = zlib.decompress(bytes(image_data))
        stride = width * 3
        self.assertEqual(len(raw), height * (stride + 1))

        def sample(tile):
            u, v = tile_uv(tile, 0.5, 0.5)
            x = min(width - 1, int(u * width))
            y = min(height - 1, int(v * height))
            row = y * (stride + 1)
            self.assertEqual(raw[row], 0)  # PNG filter: None
            offset = row + 1 + x * 3
            return tuple(raw[offset:offset + 3])

        skin = sample("skin")
        steel = sample("steel")
        cloth = sample("cloth")
        scale = sample("scale")
        self.assertGreater(skin[0], skin[1])
        self.assertGreater(skin[1], skin[2])
        self.assertLess(max(steel) - min(steel), 40)
        self.assertGreater(cloth[1], cloth[0] * 1.5)
        self.assertLess(max(scale), min(skin))

    def test_eyes_clear_the_front_skull_surface(self):
        # The eyes are separate meshes and must sit outside the cranium rather
        # than disappear behind it at normal gameplay camera distance.
        for name in ('worker', 'swordsman', 'hero_malik'):
            meshes = build_human_meshes(KITS[name], human_bones())
            eyes = next(mesh for mesh in meshes if mesh.name == 'eyes')
            self.assertGreater(min(eyes.pos[2::3]), 0.095, name)

    def test_boot_has_flat_sole(self):
        meshes = build_human_meshes(KITS['worker'], human_bones())
        pants = next(mesh for mesh in meshes if mesh.name == 'legs')
        # Both feet include a flattened set of vertices at the same sole level.
        sole = [pants.pos[i + 1] for i in range(0, len(pants.pos), 3)
                if pants.pos[i + 1] < -0.017]
        self.assertGreater(len(sole), 10)
        self.assertTrue(all(abs(y + 0.018) < 1e-6 for y in sole))

    def test_horse_barrel_is_a_continuous_ring_surface(self):
        bones, meshes, joints = horse_meshes(True, KITS['swordsman'])
        body = next(mesh for mesh in meshes if mesh.name == 'horse')
        # First ten 28-vertex rows form the uninterrupted barrel surface.
        rows = [body.pos[i * 28 * 3:(i + 1) * 28 * 3] for i in range(10)]
        self.assertTrue(all(len(row) == 84 for row in rows))
        self.assertTrue(all(sum(rows[i][2::3]) < sum(rows[i + 1][2::3]) for i in range(9)))
        self.assertEqual(joints[:7], ['horse', 'leg_fl', 'leg_fr', 'leg_bl', 'leg_br', 'leg_l', 'leg_r'])
        self.assertEqual(len(bones), 14)

if __name__ == '__main__':
    unittest.main()
