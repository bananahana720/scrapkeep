"""yard_eye.glb: the cast-iron ring round the glass in the yard's floor, 30 m of glass across.

Ring    lies on level ground at 0 and stands 9 cm proud at most, with a long slope to both sides, so a ball never feels it.
        glass_eye.gd lays it down on the ground as it is.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402,F401  (brings bmesh and mathutils)
import _fired_common as kc  # noqa: E402
import _glass_common as gc  # noqa: E402

GLASS_R = 15.0
JOINTS = 12


def ring(b):
    segs = 144
    gc.turned(b, "iron_belt", [(GLASS_R - 0.22, 0.045), (GLASS_R - 0.12, 0.085), (GLASS_R + 0.12, 0.085), (GLASS_R + 0.16, 0.05), (GLASS_R + 0.86, 0.05), (GLASS_R + 0.90, 0.075), (GLASS_R + 1.05, 0.075), (GLASS_R + 1.75, -0.25)], segs)
    # Cast in twelve pieces that are bolted to each other and down into the brick.
    for k in range(JOINTS):
        a = math.tau * k / JOINTS
        c, s = math.cos(a), math.sin(a)
        for da in (-1.0, 1.0):
            b.box("iron_belt", (1.0, 0.05, 0.16), (c * (GLASS_R + 0.52) - s * 0.10 * da, 0.055, s * (GLASS_R + 0.52) + c * 0.10 * da), (0.0, -a, 0.0), ch=0.01)
        for n in range(1, 6):
            t = a + math.tau / JOINTS * n / 6.0
            c, s = math.cos(t), math.sin(t)
            at = (c * (GLASS_R + 0.50), 0.0, s * (GLASS_R + 0.50))
            b.cyl("iron_belt", (at[0], 0.03, at[2]), (at[0], 0.06, at[2]), 0.21, segs=12)
            b.cyl("bronze_worn", (at[0], 0.05, at[2]), (at[0], 0.09, at[2]), 0.13, 0.11, segs=6)


kc.reset()
root = kc.make_root("YardEye")
gc.piece("Ring", ring, root, seed=3)
gc.finish("yard_eye", root, 9000, "res://src/presentation/glass_eye.gd", "The bolted cast-iron ring of the round glass in the yard's floor, 9 cm proud at most.")
