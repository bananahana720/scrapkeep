"""Planted faults for flicker.py. Run with python scripts/test_flicker.py."""

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

import cv2 as cv
import numpy as np
from flicker import (
    hotspots,
    measure,
    near_speed,
    rms,
    spread,
    video,
    whole_pixel,
    worst,
)


class Stability(unittest.TestCase):
    def setUp(self):
        noise = np.random.default_rng(1).integers(40, 170, (192, 320, 3), np.uint8)
        self.base = cv.GaussianBlur(noise, (5, 5), 1)
        self.patch = np.s_[64:112, 96:144]

    def located(self, error):
        peak = next(hotspots(error, 1))
        self.assertIn(peak["x"], range(96, 144))
        self.assertIn(peak["y"], range(64, 112))

    def test_screen_noise(self):
        left, down = np.roll(self.base, -1, 1), np.roll(self.base, 1, 0)
        self.assertEqual(rms(whole_pixel(self.base, left, down)), 0)
        down[self.patch][::2, :, 2] = 255
        self.located(whole_pixel(self.base, left, down))

    def test_subpixel_sparkle(self):
        half = cv.addWeighted(self.base, 0.5, np.roll(self.base, -1, 1), 0.5, 0)
        half[:, -1] = self.base[:, -1]
        self.assertEqual(rms(spread(self.base, [half])), 0)
        half[self.patch][::2, ::2] = 255
        self.located(spread(self.base, [half]))

    def test_fighting_planes_and_crawling_shadow(self):
        with TemporaryDirectory() as folder:
            folder = Path(folder)

            def write(tag, frame):
                self.assertTrue(cv.imwrite(str(folder / f"00a-{tag}.png"), frame))

            write("shift0", self.base)
            side, forward = self.base.copy(), self.base.copy()
            side[self.patch][:, ::2] = (255, 10, 80)
            forward[self.patch] //= 3
            for axis, fault in (("side", side), ("forward", forward)):
                write(axis + "1", self.base)
                write(axis + "2", fault)
            for i in range(61):
                write(f"step{i}", self.base if i < 33 else forward)
            rows = list(measure(folder, folder, "00a", 1))
            self.assertEqual([r["kind"] for r in rows], ["side", "forward", "travel"])
            for row in rows:
                self.assertGreater(row["score"], 5)
                self.assertTrue((folder / row["heat"]).exists())
            self.assertEqual(rows[-1]["frame"], 33)

    def test_moving_lod_pop(self):
        frames = [np.roll(self.base, i * 3, 1) for i in range(4)]
        clean = worst(iter(frames))[0]
        frames[-1][self.patch] = 230
        score, _, error, index, coverage = worst(iter(frames))
        self.assertGreater(coverage, 0.8)
        self.assertLess(clean, 1)
        self.assertGreater(score, clean + 5)
        self.assertEqual(index, 3)
        self.located(error)

    def test_speed_window_skips_holds(self):
        with TemporaryDirectory() as folder:
            path = Path(folder) / "play.log"
            path.write_text(
                "".join(
                    f"SCRAPKEEP_SPEED {i} {v}\n"
                    for i, v in [(1, 30), (3, 30), (4, 41), (5, 29), (6, 31)]
                )
            )
            speed = near_speed(path, 30, 2)
            self.assertEqual(speed["start"], 5)
            self.assertEqual(speed["mean"], 30)
            with self.assertRaises(ValueError):
                near_speed(path, 30, 5)

    def test_flash_in_moving_film(self):
        with TemporaryDirectory() as folder:
            path = Path(folder) / "roll.avi"
            writer = cv.VideoWriter(
                str(path), cv.VideoWriter_fourcc(*"MJPG"), 60, (320, 192)
            )
            for i in range(8):
                frame = np.roll(self.base, i * 2, 0)
                if i == 6:
                    frame[self.patch] = 255
                writer.write(frame)
            writer.release()
            score, _, error, index, _ = worst(video(path, 3, 4), 3)
            self.assertEqual(index, 6)
            self.assertGreater(score, 5)
            self.located(error)


if __name__ == "__main__":
    unittest.main()
