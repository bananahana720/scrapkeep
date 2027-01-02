#!/usr/bin/env python3
"""Unit tests for NB3 R3 visual perception contract, manifest, and sheet composition."""
from __future__ import annotations

import json
import math
import os
import pwd
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent


def _ensure_scientific_python() -> None:
    try:
        import numpy  # noqa: F401
        import PIL  # noqa: F401
    except ImportError:
        candidates = [
            Path.cwd() / ".venv/bin/python",
            Path.home() / ".local/share/genai-venv/bin/python",
            Path.home() / ".local/share/hy3d-venv/bin/python",
        ]
        try:
            real_home = Path(pwd.getpwuid(os.getuid()).pw_dir)
            candidates.append(real_home / ".local/share/genai-venv/bin/python")
            candidates.append(real_home / ".local/share/hy3d-venv/bin/python")
        except KeyError:
            pass
        for cand in candidates:
            if cand.exists() and Path(sys.executable).resolve() != cand.resolve():
                os.execv(str(cand), [str(cand), *sys.argv])
        raise


_ensure_scientific_python()

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

sys.path.insert(0, str(HERE))
import build_reference_pack  # noqa: E402
import compose_sheets  # noqa: E402
import perception  # noqa: E402


class NormalEncodingTests(unittest.TestCase):
    def test_cardinal_normals_round_trip(self) -> None:
        cardinals = [
            (1.0, 0.0, 0.0),
            (-1.0, 0.0, 0.0),
            (0.0, 1.0, 0.0),
            (0.0, -1.0, 0.0),
            (0.0, 0.0, 1.0),
            (0.0, 0.0, -1.0),
        ]
        # Exact formula check on +X, +Y, +Z
        self.assertEqual(perception.encode_normal(1.0, 0.0, 0.0, as_uint8=False), (0.0, 127.5, 127.5))
        self.assertEqual(perception.encode_normal(0.0, 1.0, 0.0, as_uint8=False), (127.5, 255.0, 127.5))
        self.assertEqual(perception.encode_normal(0.0, 0.0, 1.0, as_uint8=False), (127.5, 127.5, 255.0))

        for nx, ny, nz in cardinals:
            rgb_f = perception.encode_normal(nx, ny, nz, as_uint8=False)
            dx, dy, dz = perception.decode_normal(rgb_f)
            self.assertAlmostEqual(dx, nx, places=12)
            self.assertAlmostEqual(dy, ny, places=12)
            self.assertAlmostEqual(dz, nz, places=12)

            rgb_u8 = perception.encode_normal(nx, ny, nz, as_uint8=True)
            ux, uy, uz = perception.decode_normal(rgb_u8)
            dot = nx * ux + ny * uy + nz * uz
            self.assertGreater(dot, 0.9999)

    def test_oblique_normals_and_background(self) -> None:
        raw_vecs = [
            (0.35, 0.55, 0.75),
            (-0.6, 0.4, 0.69),
            (0.25, -0.7, 0.66),
            (-0.8, -0.3, 0.52),
        ]
        for vx, vy, vz in raw_vecs:
            norm = math.sqrt(vx * vx + vy * vy + vz * vz)
            nx, ny, nz = vx / norm, vy / norm, vz / norm
            rgb_f = perception.encode_normal(nx, ny, nz, as_uint8=False)
            rx, ry, rz = perception.decode_normal(rgb_f)
            self.assertAlmostEqual(rx, nx, places=12)
            self.assertAlmostEqual(ry, ny, places=12)
            self.assertAlmostEqual(rz, nz, places=12)

            rgb_u8 = perception.encode_normal(nx, ny, nz, as_uint8=True)
            ux, uy, uz = perception.decode_normal(rgb_u8)
            ang = math.degrees(math.acos(max(-1.0, min(1.0, nx * ux + ny * uy + nz * uz))))
            self.assertLess(ang, 0.5)

        self.assertEqual(perception.decode_normal((0, 0, 0)), (0.0, 0.0, 0.0))

    def test_vectorized_normal_map_round_trip(self) -> None:
        h, w = 24, 32
        yy, xx = np.mgrid[0:h, 0:w]
        nx = (xx - w / 2.0) / (w / 2.0) * 0.6
        ny = -(yy - h / 2.0) / (h / 2.0) * 0.5
        nz = np.sqrt(np.maximum(0.1, 1.0 - nx * nx - ny * ny))
        normals = np.stack([nx, ny, nz], axis=-1)
        normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
        valid = ((xx - w / 2.0) ** 2 + (yy - h / 2.0) ** 2) <= 9.0**2

        encoded = perception.encode_normal_map(normals, valid_mask=valid, as_uint8=True)
        self.assertEqual(encoded.dtype, np.uint8)
        self.assertTrue(np.all(encoded[~valid] == 0))

        decoded, dec_valid = perception.decode_normal_map(encoded)
        self.assertTrue(np.array_equal(dec_valid, valid))
        dots = np.sum(decoded[valid] * normals[valid], axis=-1)
        self.assertGreater(float(np.min(dots)), 0.999)


class SegmentationMaskTests(unittest.TestCase):
    def test_extract_part_masks_with_drift_and_speckles(self) -> None:
        legend = {
            "visor": "#EA7FA0",
            "shell": "#206058",
            "brass_yoke": (217, 180, 74),
        }
        img = np.zeros((64, 64, 3), dtype=np.uint8)
        # Clean blocks with minor NB3 luminance/chroma drift
        img[8:28, 8:28] = (232, 130, 162)  # drifted visor (#EA7FA0 = 234, 127, 160)
        img[8:28, 34:54] = (36, 98, 86)  # drifted shell (#206058 = 32, 96, 88)
        img[36:54, 20:44] = (212, 178, 78)  # drifted brass_yoke
        # Faint background texture noise near #000000 should be ignored
        img[2:6, 2:6] = (10, 10, 10)
        # Isolated 2x2 speckle inside background should be stripped by min_component_pixels=16
        img[56:58, 56:58] = (234, 127, 160)

        masks = perception.extract_part_masks(img, legend, min_component_pixels=16)
        self.assertEqual(int(np.sum(masks["visor"])), 20 * 20)
        self.assertEqual(int(np.sum(masks["shell"])), 20 * 20)
        self.assertEqual(int(np.sum(masks["brass_yoke"])), 18 * 24)
        self.assertFalse(np.any(masks["visor"][56:58, 56:58]))
        self.assertFalse(np.any(masks["shell"][2:6, 2:6]))

    def test_ensemble_part_masks_rejects_single_seed_drift(self) -> None:
        legend = {"core": "#9DFF3C", "plate": "#D9B44A"}
        seed_a = np.zeros((32, 32, 3), dtype=np.uint8)
        seed_b = np.zeros((32, 32, 3), dtype=np.uint8)
        seed_c = np.zeros((32, 32, 3), dtype=np.uint8)
        for s in (seed_a, seed_b, seed_c):
            s[6:22, 6:22] = (157, 255, 60)
        # Seed C hallucinates a stray plate patch
        seed_c[22:28, 22:28] = (217, 180, 74)

        ens = perception.ensemble_part_masks([seed_a, seed_b, seed_c], legend, min_component_pixels=8)
        self.assertEqual(int(np.sum(ens["core"])), 16 * 16)
        self.assertEqual(int(np.sum(ens["plate"])), 0)


class DepthAndConsistencyTests(unittest.TestCase):
    def test_flying_pixel_discontinuity_filter(self) -> None:
        depth = np.full((32, 32), 6.0, dtype=np.float64)
        depth[8:24, 8:24] = 2.0
        # Inject anti-aliased flying pixels along row 8 / col 8 border
        depth[8, 8:24] = 4.0
        clean, mask = perception.filter_depth_discontinuities(depth, rel_grad_threshold=0.08, erode_pixels=1)
        self.assertTrue(np.all(np.isnan(clean[8, 8:24])))
        self.assertFalse(np.any(mask[8, 8:24]))
        # Interior pixels remain intact
        self.assertTrue(np.all(mask[11:21, 11:21]))
        self.assertTrue(np.allclose(clean[11:21, 11:21], 2.0))

    def test_depth_linear_decode_modes(self) -> None:
        rgb = np.zeros((4, 4, 3), dtype=np.uint8)
        rgb[0, 0] = (255, 255, 255)  # near
        rgb[0, 1] = (128, 128, 128)  # mid
        depth, valid = perception.decode_depth_linear(rgb, near_m=1.0, far_m=11.0, near_is_bright=True)
        self.assertTrue(valid[0, 0])
        self.assertFalse(valid[2, 2])
        self.assertAlmostEqual(float(depth[0, 0]), 1.0, places=4)
        self.assertAlmostEqual(float(depth[0, 1]), 1.0 + (1.0 - 128.0 / 255.0) * 10.0, places=3)

    def test_sobel_depth_normal_consistency_and_fault_rejection(self) -> None:
        h, w = 48, 48
        fx = fy = 120.0
        cx, cy = (w - 1) * 0.5, (h - 1) * 0.5
        # Tilted plane: Z(x, y) = 4.0 + 0.35 * x - 0.25 * y
        # In camera coords (+x right, +y up, +z toward viewer), z = -Z:
        # 0.35*x - 0.25*y + z + 4.0 = 0 -> outward normal proportional to (0.35, -0.25, 1.0)
        u = np.arange(w, dtype=np.float64)[None, :]
        v = np.arange(h, dtype=np.float64)[:, None]
        ray_x = (u - cx) / fx
        ray_y = -(v - cy) / fy
        denom = 1.0 - 0.35 * ray_x + 0.25 * ray_y
        z_m = 4.0 / denom

        raw_n = np.array([0.35, -0.25, 1.0], dtype=np.float64)
        raw_n /= np.linalg.norm(raw_n)
        normal_map = np.broadcast_to(raw_n, (h, w, 3)).copy()
        encoded_u8 = perception.encode_normal_map(normal_map, as_uint8=True)
        decoded, valid = perception.decode_normal_map(encoded_u8)

        ok = perception.check_depth_normal_consistency(z_m, decoded, fx=fx, fy=fy, cx=cx, cy=cy, valid_mask=valid)
        self.assertTrue(ok["consistent"], msg=f"Expected consistent normals, got {ok}")
        self.assertLess(ok["mean_angle_deg"], 1.0)

        # Planted fault: flip nx sign (+x/-x inversion)
        flipped = decoded.copy()
        flipped[..., 0] *= -1.0
        bad = perception.check_depth_normal_consistency(
            z_m, flipped, fx=fx, fy=fy, cx=cx, cy=cy, valid_mask=valid, max_mean_angle_deg=10.0
        )
        self.assertFalse(bad["consistent"])
        self.assertGreater(bad["mean_angle_deg"], 25.0)


class PromptAndToolingTests(unittest.TestCase):
    def test_prompt_builders_include_contract_clauses(self) -> None:
        seg = perception.build_segmentation_prompt(
            "Pilot Patch", {"visor": "#EA7FA0", "ears": "#2B2D30"}, mode="part_id"
        )
        self.assertIn("#000000", seg)
        self.assertIn("visor=#EA7FA0", seg)
        self.assertIn("transparent glass", seg.lower())

        nrm = perception.build_depth_normal_prompt("Shell Cannon", 0.5, 5.0, pass_kind="normal")
        self.assertIn("+X right, +Y up, +Z toward viewer", nrm)
        self.assertIn("R=(1-nx)/2*255", nrm)

        comp = perception.build_single_pass_decomposition_prompt(
            "Pilot Sable", {"goggles": "#8BF0D3", "coat": "#2D5B62"}, 0.5, 4.0
        )
        self.assertIn("2x2", comp)
        self.assertIn("goggles=#8BF0D3", comp)

    def test_manifest_and_cli_flags(self) -> None:
        manifest_path = HERE / "reference_manifest.json"
        data = build_reference_pack.load_manifest(manifest_path)
        errors = build_reference_pack.validate_manifest(data, manifest_path)
        self.assertEqual(errors, [])

        cmd = build_reference_pack._build_cli_command(
            str(Path.home() / ".local/bin/gemini-api"),
            "hello",
            "gemini-nano-banana-3",
            "4:3",
            "2K",
            None,
            Path("/tmp/out.png"),
        )
        self.assertIn("--output-mime-type", cmd)
        self.assertIn("image/png", cmd)
        self.assertIn("--body", cmd)
        body_idx = cmd.index("--body") + 1
        self.assertEqual(json.loads(cmd[body_idx]), {"generation_config": {"thinking_level": "high"}})

    def test_compose_sheets_grid2x2_flags(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            views = {}
            for name, col in (
                ("front", (180, 60, 60)),
                ("tq", (60, 180, 60)),
                ("side", (60, 60, 180)),
                ("rear", (180, 180, 60)),
            ):
                p = root / f"{name}.png"
                Image.new("RGB", (64, 48), col).save(p, format="PNG")
                views[name] = p
            out = root / "grid.png"
            res = subprocess.run(
                [
                    sys.executable,
                    str(HERE / "compose_sheets.py"),
                    "grid2x2",
                    "--front",
                    str(views["front"]),
                    "--three-quarter",
                    str(views["tq"]),
                    "--side",
                    str(views["side"]),
                    "--rear",
                    str(views["rear"]),
                    "--tile-w",
                    "64",
                    "--tile-h",
                    "48",
                    "--out",
                    str(out),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(res.returncode, 0, msg=res.stderr)
            self.assertTrue(out.exists())
            with Image.open(out) as im:
                self.assertEqual(im.format, "PNG")
                self.assertGreater(im.width, 128)


if __name__ == "__main__":
    unittest.main(verbosity=2)
