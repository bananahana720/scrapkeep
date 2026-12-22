"""Crown Warden piece: crown_perch_cage.glb (12 m across, 4 m high).

The top of a lightning post: heavy copper ribs bent outward like an open cup, green with
verdigris mid-rib and scorched black at the tips from thirty years of strikes, lashed at
the neck waist with tarred rope. A giant hand grips it.

Pivot: bottom centre (0, 0, 0), y in [0.0, 4.0].
Nodes: Cage, Lamp (for the light from below).
Budget: <= 5,000 tris, <= 3 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/crown_perch_cage.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gcyl, ring_g, g, mix3  # noqa: E402
import common  # noqa: E402


def _curved_rib(part, angle, segs_y=8):
    """Closed manifold curved copper rib flaring outward from r=2.65 (y=0.25) to r=5.95 (y=4.0)."""
    ca, sa = math.cos(angle), math.sin(angle)
    tx, tz = -sa, ca
    # Profile: waist r=2.55 -> open flared cup rim r=5.90 m (total 12.0 m diameter!)
    pts = [
        (2.45, 0.25, 0.34, 0.30, w3.C_BRONZE_DK),
        (2.85, 0.95, 0.32, 0.28, w3.C_VERDIGRIS),
        (3.55, 1.75, 0.30, 0.26, w3.C_VERDIGRIS),
        (4.45, 2.55, 0.28, 0.24, w3.C_BRONZE),
        (5.28, 3.28, 0.24, 0.22, mix3(w3.C_BRONZE_DK, w3.C_SOOT, 0.55)),
        (5.84, 3.92, 0.18, 0.18, w3.C_SOOT),
    ]
    rings = []
    cols = []
    for r, y, hw, ht, col in pts:
        cols.append(col)
        # 4-vert box section oriented radially
        quad = [
            (r - ht, -hw),
            (r + ht, -hw),
            (r + ht, hw),
            (r - ht, hw),
        ]
        ring = []
        for qr, qt in quad:
            x = ca * qr + tx * qt
            z = sa * qr + tz * qt
            ring.append(part.bm.verts.new(Vector(g(x, y, z))))
        rings.append(ring)
    faces = []
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        band = []
        for k in range(4):
            kn = (k + 1) % 4
            band.append(part.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k])))
        part.paint(band, "cast_bronze", cols[i + 1])
        faces.extend(band)
    c0 = part.bm.faces.new(list(reversed(rings[0])))
    c1 = part.bm.faces.new(rings[-1])
    part.paint([c0], "cast_bronze", w3.C_BRONZE_DK)
    part.paint([c1], "cast_bronze", w3.C_SOOT)
    faces.extend([c0, c1])
    return faces


def build():
    w3.setup_w3_slots()
    root = common.empty("crown_perch_cage")
    cage = Part("Cage")

    # Heavy cast copper mounting collar base sitting flush at y = 0.0 m
    ring_g(cage, "cast_bronze", 1.85, 2.95, 0.56, segs=24, at=(0.0, 0.28, 0.0), color=w3.C_BRONZE_DK)
    # Recessed lower floor pan holding the upward/downward light aperture
    ring_g(cage, "cast_bronze", 1.10, 2.25, 0.34, segs=20, at=(0.0, 0.44, 0.0), color=w3.C_VERDIGRIS)
    # Mid-height binding hoop linking all ribs solidly together
    ring_g(cage, "cast_bronze", 3.55, 3.88, 0.26, segs=24, at=(0.0, 1.82, 0.0), color=w3.C_BRONZE_DK)
    # Upper scorched crown rim ring where the hand grips (inside 12.0 m outer tip diameter)
    ring_g(cage, "cast_bronze", 5.05, 5.42, 0.24, segs=24, at=(0.0, 3.16, 0.0), color=mix3(w3.C_BRONZE_DK, w3.C_SOOT, 0.65))

    # 12 flared copper collector ribs bent outward like an open cup
    for k in range(12):
        _curved_rib(cage, k * math.tau / 12.0)

    # Heavy tarred rope lashings wound tightly round the waist neck & mid hoop!
    w3.rope_coil(cage, "tarred_rope", (0.0, 0.92, 0.0), r_major=2.86, r_tube=0.14, turns=3, axis="y", color=w3.C_ROPE)
    w3.rope_coil(cage, "tarred_rope", (0.0, 1.98, 0.0), r_major=3.86, r_tube=0.12, turns=2, axis="y", color=w3.C_ROPE_DK)

    # Separate Lamp node seated inside the lower collar aperture for the glow from below!
    lamp = Part("Lamp")
    gcyl(lamp, "lamp", 1.38, 1.68, 0.48, at=(0.0, 0.36, 0.0), color=None, segs=20)

    w3.finish_pivot(cage, (0.0, 0.0, 0.0), parent=root, weather=True)
    w3.finish_pivot(lamp, (0.0, 0.36, 0.0), parent=root, weather=False)

    w3.export_w3(root, "crown_perch_cage", max_tris=5000, max_draws=3)


if __name__ == "__main__":
    build()
