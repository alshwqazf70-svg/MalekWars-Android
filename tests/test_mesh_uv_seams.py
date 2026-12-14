#!/usr/bin/env python3
"""Regression tests for skinned, smooth-shaded cylindrical texture wraps."""
import math
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from malek_geom import Mesh


class UVSeamTests(unittest.TestCase):
    def _check_wrap(self, mesh, expected_seams):
        self.assertEqual(len(mesh._normal_seams), expected_seams)
        mesh.recompute_normals()
        for first, last in mesh._normal_seams:
            for axis in range(3):
                self.assertAlmostEqual(mesh.pos[first * 3 + axis], mesh.pos[last * 3 + axis], places=7)
                self.assertAlmostEqual(mesh.norm[first * 3 + axis], mesh.norm[last * 3 + axis], places=7)
            self.assertEqual(mesh.joints[first * 4:first * 4 + 4], mesh.joints[last * 4:last * 4 + 4])
            self.assertEqual(mesh.weights[first * 4:first * 4 + 4], mesh.weights[last * 4:last * 4 + 4])
            self.assertGreater(abs(mesh.uv[first * 2] - mesh.uv[last * 2]), 0.23)
        for i in range(0, len(mesh.idx), 3):
            u = [mesh.uv[index * 2] for index in mesh.idx[i:i + 3]]
            self.assertLess(max(u) - min(u), 0.13, "triangle spans the full atlas tile")
        self.assertTrue(all(math.isfinite(v) for v in mesh.norm))

    def test_torso_loft(self):
        mesh = Mesh("torso", (1, 1, 1), tile="skin")
        mesh.loft_rings([(0, 0, 0, 0.2, 0.12, 0.6, 0),
                         (0, 1, 0, 0.3, 0.15, 0.9, 1)], 12, 2, 1)
        self._check_wrap(mesh, 2)

    def test_arm_capsule(self):
        mesh = Mesh("arm", (1, 1, 1), tile="cloth")
        mesh.capsule((0, 0, 0), (0, 1, 0), 0.1, 0.08, 12, 7, 4, 2, extra=((1, 0.1),))
        self._check_wrap(mesh, 12)

    def test_head_ellipsoid(self):
        mesh = Mesh("head", (1, 1, 1), tile="skin")
        mesh.ellipsoid((0, 0, 0), 0.2, 0.3, 0.15, 8, 12, 3, 9, 0.9)
        self._check_wrap(mesh, 9)


if __name__ == "__main__":
    unittest.main()
