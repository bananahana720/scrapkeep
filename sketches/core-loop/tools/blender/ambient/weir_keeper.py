"""The dam hand (ambient life record, ambient_kinds.gd "weir_keeper"): an old beaver in patched overalls and a straw hat,
fishing from an upturned bucket. About 1.05 m tall seated, facing Godot -Z, origin at the bucket's ground contact.

The skin is skins/weir_keeper.glb: generated with Tripo H3.5 in January 2027 from a picture made there too, and made ready
for the game outside this folder. From 1.7 million triangles to 10,000: face, hands and hat rim kept four times as many as
the cloth. Normals, colour, roughness and shade are baked from the full model at 2k. The free arm is drawn anew between
shoulder and wrist, because the full model had grown it onto the knee. Colours are held to the law in ambient_kinds.gd.

Bones: root (bucket, legs), body (trunk, straps), head, hat (child of head), tail (child of body), arm_r (rod arm),
rod (child of arm_r: wood, line and hook), arm_l, fore_l (child of arm_l).
Clips: idle (2.5 s), move (1.8 s: a wave), react (2.0 s: ducks behind the hat; hold from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/weir_keeper.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from _life import Critter, tracks

life = Critter("weir_keeper")
life.wear(HERE / "skins" / "weir_keeper.glb", [
    ("root", (0, 0, 0), None),
    ("body", (0, 0.30, 0.01), "root"),
    ("head", (0, 0.66, -0.08), "body"),
    ("hat", (0, 0.87, -0.135), "head"),
    ("tail", (-0.04, 0.28, 0.15), "body"),
    ("arm_r", (0.19, 0.60, -0.06), "body"),
    ("rod", (0.27, 0.54, -0.37), "arm_r"),
    ("arm_l", (-0.20, 0.60, -0.06), "body"),
    ("fore_l", (-0.285, 0.44, -0.055), "arm_l"),
])

REST = {}

life.cycle("idle", 2.5, {
    "body": [(0, REST), (0.6, {"scale": (1, 1.025, 1)}), (1.25, REST), (1.85, {"scale": (1, 1.025, 1)})],
    "head": [(0, REST), (0.7, {"rot": (4, 0, 0)}), (1.2, {"rot": (9, 0, 9), "loc": (0, -0.006, 0)}),
             (1.8, {"rot": (10, 0, 9), "loc": (0, -0.006, 0)}), (2.2, {"rot": (3, 0, 2)})],
    "hat": [(0, REST), (1.2, {"rot": (3, 0, 0)}), (1.8, {"rot": (3, 0, 0)})],
    "rod": [(0, REST), (0.45, {"rot": (5, 0, 0)}), (0.9, {"rot": (-2, 0, 1)}), (1.5, {"rot": (6, 0, -1)}), (2.0, {"rot": (-1, 0, 0)})],
    "arm_r": [(0, REST), (0.6, {"rot": (2, 0, 0)}), (1.25, REST), (1.85, {"rot": (2, 0, 0)})],
    "tail": [(0, REST), (1.0, {"rot": (-4, 0, 0)}), (1.8, {"rot": (2, 0, 0)})],
})



def pose(lean=0.0, sink=0.0, tilt=0.0, head=0.0, look=0.0, cock=0.0, lift=0.0, bend=0.0, sway=0.0, rod=0.0, rod_arm=0.0, tail=0.0,
         breath=0.0, hat=0.0, over=0.0):
    """lift raises the free arm out to the side, bend turns its forearm up, sway swings the forearm; over lays it on the hat."""
    return {
        "body": {"loc": (0, -sink, 0), "rot": (-lean, 0, tilt), "scale": (1, 1 + breath, 1)},
        "head": {"rot": (head, look, cock)},
        "hat": {"rot": (hat, 0, 0)},
        "arm_l": {"rot": (over * 0.3, 0, -lift)},
        "fore_l": {"rot": (0, bend, sway)},
        "arm_r": {"rot": (rod_arm, 0, 0)},
        "rod": {"rot": (rod, 0, 0)},
        "tail": {"rot": (tail, 0, 0)},
    }


# Sees you: eyes and head first, then the shoulder, the elbow, and the hand last. Up in 0.4 s, down in 0.25 s.
life.cycle("move", 1.8, tracks([
    (0, pose()), (4, pose(head=7, look=6, hat=-2, tail=-2)), (9, pose(head=8, look=8, cock=4, tilt=3, lift=62, bend=34, sway=-10, rod=3, hat=1, tail=2)),
    (15, pose(head=8, look=8, cock=6, tilt=4, lift=98, bend=84, sway=-14, rod=5, tail=6, breath=0.02)),
    (20, pose(head=9, look=7, cock=2, tilt=3, lift=102, bend=86, sway=20, rod=2, tail=0, breath=0.02)),
    (25, pose(head=8, look=8, cock=7, tilt=5, lift=98, bend=84, sway=-20, rod=4, tail=-5, breath=0.015)),
    (30, pose(head=9, look=7, cock=3, tilt=3, lift=102, bend=86, sway=18, rod=1, tail=2, breath=0.02)),
    (35, pose(head=7, look=7, cock=5, tilt=3, lift=94, bend=80, sway=-10, rod=2, tail=5, breath=0.01)),
    (40, pose(head=3, look=4, cock=2, tilt=1, lift=34, bend=30, sway=-4, rod=-2, tail=1)), (43, pose(head=-2, look=1, lift=-4, bend=-4, rod=1, hat=2)),
    (48, pose(head=-1, lift=1)),
]))

DUCKED = dict(lean=40, sink=0.03, head=-30, hat=-6, lift=118, bend=74, sway=52, over=20, rod_arm=-8, rod=46, tail=10)
life.oneshot("react", 2.0, tracks([
    (0, pose()), (3, pose(lean=-5, head=12, sink=-0.012, lift=10, rod=-8, tail=-14, hat=4)),
    (9, pose(lean=20, sink=0.014, head=-20, lift=60, bend=40, sway=10, rod_arm=-6, rod=24, tail=4, hat=-10)),
    (17, pose(**{**DUCKED, "lean": 43, "head": -32})), (24, pose(**DUCKED)), (42, pose(**{**DUCKED, "lean": 38.5, "breath": 0.02})), (60, pose(**DUCKED)),
]), loop_from=0.8)

life.finish()
