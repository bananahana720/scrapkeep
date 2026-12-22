"""The Waking boss — Floor 3 Hub Collar: waking_hub_collar.glb.

Replaces CollarBedrock, the smooth orange drum, and the 12 bar ribs on _hub (arena_waking_machine.gd).
Built as one heavy slewing-ring collar belonging to waking_eye_head:
  - Origin at floor deck level (y=0), radius ~5.8 m, height ~5.4 m (seats under SorterHead at y=7.2)
  - Broken cool-grey basalt stone ring around the base where the iron collar was driven into rock
  - Riveted cast-iron & worn mint-green skirt plates with 12 bolted vertical stiffener ribs
  - Heavy oiled dark-iron grease race ring at y=4.0..4.5 m
  - Thin recessed muted amber indicator strip (`CollarLamp`) matching machine hierarchy

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_hub_collar.py
"""
import math
import os
import sys

import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
W2_DIR = os.path.normpath(os.path.join(HERE, "..", "world_two"))
for _d in (W2_DIR, os.path.dirname(HERE)):
    if _d not in sys.path:
        sys.path.insert(0, _d)
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402

C_MINT = (0.48, 0.68, 0.61)
C_MINT_DK = (0.31, 0.44, 0.40)
C_CAST = (0.46, 0.47, 0.49)
C_OIL = (0.20, 0.19, 0.18)
C_BARE = (0.84, 0.86, 0.88)
C_RUST = (0.54, 0.29, 0.18)
C_STONE = (0.58, 0.60, 0.64)   # cool grey basalt (multiplied over basalt_stone)
C_STONE_DK = (0.40, 0.42, 0.46)


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def mbox(p, slot, size, at, g_rot=(0.0, 0.0, 0.0), color=None):
    b_rot = (g_rot[0], -g_rot[2], g_rot[1])
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=b_rot, color=color)


def main():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.60, "metal": 0.54}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.88, "metal": 0.04}
    common.SLOTS["lamp"] = {"color": "c97a28", "emit": 0.85, "rough": 0.22}

    root = common.empty("WakingHubCollar")
    body = Part("CollarBody")
    rock = Part("CollarStone")
    lamp = Part("CollarLamp")

    # 1. Broken cool-grey basalt stone ring where the iron collar was driven into the floor
    for i in range(18):
        a = math.tau * i / 18.0
        sx, sz = math.sin(a), math.cos(a)
        jitter = 0.28 * math.sin(i * 2.3)
        h = 1.15 + 0.55 * abs(math.cos(i * 1.7))
        w = 2.15 + 0.35 * math.sin(i * 3.1)
        d = 1.25 + 0.25 * math.cos(i * 2.7)
        r_pos = 5.75 + jitter * 0.6
        col = C_STONE if i % 2 == 0 else C_STONE_DK
        mbox(rock, "rock", (w, h, d), (sx * r_pos, h * 0.48 - 0.1, sz * r_pos),
             (0.08 * math.sin(i), a, 0.07 * math.cos(i * 1.3)), color=col)

    # 2. Inner cast-iron base cylinder & heavy stepped riveted skirt plates
    mcyl(body, "steel", 5.55, 5.45, 3.60, 20, (0.0, 1.80, 0.0), color=C_OIL)
    mcyl(body, "steel", 5.38, 4.90, 0.90, 20, (0.0, 3.90, 0.0), color=C_CAST)
    # 12 overlapping riveted armour skirt plates + vertical stiffener ribs + bare steel bolts
    for i in range(12):
        a = math.tau * i / 12.0
        sx, sz = math.sin(a), math.cos(a)
        col = C_MINT_DK if i % 3 == 0 else C_CAST
        mbox(body, "steel", (2.65, 2.55, 0.48), (sx * 5.42, 2.25, sz * 5.42), (0.0, a, 0.0), color=col)
        # Heavy vertical stiffener rib & gusset
        mbox(body, "steel", (0.72, 3.25, 0.72), (sx * 5.56, 2.15, sz * 5.56), (0.0, a, 0.0), color=C_RUST if i % 2 else C_OIL)
        # Two vertical rivet bolts on each skirt plate
        a_l = a - 0.14
        a_r = a + 0.14
        for ab in (a_l, a_r):
            w2.hex_bolt(body, "steel", (math.sin(ab) * 5.66, 2.95, math.cos(ab) * 5.66),
                        (math.sin(ab), 0.0, math.cos(ab)), r=0.13, h=0.16, color=C_BARE)
            w2.hex_bolt(body, "steel", (math.sin(ab) * 5.66, 1.55, math.cos(ab) * 5.66),
                        (math.sin(ab), 0.0, math.cos(ab)), r=0.13, h=0.16, color=C_BARE)

    # 3. Heavy dark oiled grease ring / slewing bearing race at y=4.0..4.55 m
    w2.ring_g(body, "steel", 4.10, 5.72, 0.52, segs=24, at=(0.0, 4.18, 0.0), color=C_OIL)
    w2.ring_g(body, "steel", 3.90, 5.15, 0.36, segs=24, at=(0.0, 4.58, 0.0), color=C_BARE)
    mcyl(body, "steel", 3.95, 3.85, 1.45, 20, (0.0, 4.85, 0.0), color=C_MINT)
    # 16 top bearing flange bolts
    for i in range(16):
        a = math.tau * i / 16.0
        w2.hex_bolt(body, "steel", (math.sin(a) * 5.42, 4.44, math.cos(a) * 5.42),
                    (0.0, 1.0, 0.0), r=0.14, h=0.14, color=C_BARE)

    # 4. Thin muted recessed amber indicator ring tucked under grease lip
    w2.ring_g(lamp, "lamp", 5.20, 5.48, 0.14, segs=24, at=(0.0, 3.74, 0.0))

    bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
    bmesh.ops.recalc_face_normals(rock.bm, faces=rock.bm.faces[:])
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    body.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    rock.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    lamp.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    dst = os.path.join(common.MODELS, "bosses", "waking_hub_collar.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_hub_collar: {common.tri_total(root)} tris")


if __name__ == "__main__":
    main()
