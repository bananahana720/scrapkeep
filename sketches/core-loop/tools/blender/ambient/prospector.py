"""The Dig prospector (ambient life record, ambient_kinds.gd "prospector"): an old badger in a felt hat and a mended flannel
shirt, kneeling with a gold pan in both paws, a rock hammer leaning on the right knee. About 1.0 m tall kneeling, facing
Godot -Z, origin on the ground.

The skin is skins/prospector.glb: generated with Tripo H3.5 in January 2027 from a picture made there too, and made ready
for the game outside this folder. From 1.4 million triangles to 10,000: face and paws kept four times as many as the cloth.
Normals, colour, roughness and shade are baked from the full model at 2k. Pan and hammer are drawn here, not generated.
Colours are held to the law in ambient_kinds.gd.

Bones: root (hammer), legs, body, head, hat (child of head), arm_l and arm_r with fore_l and fore_r, pan (child of body).
The skin is bound with its arms held away from the trunk, so every pose says where the paws are and reach() finds the
elbows. Without a clip he holds the pan too: the crew on the pipe (pipe_crew_show.gd) never plays one.
Clips: idle (2.5 s: swirls the pan), move (1.8 s: a wave, the left paw keeps the pan), react (2.0 s: cover under the pan;
hold from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/prospector.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from _life import Critter, tracks

SHOULDER, ELBOW, PALM = Vector((0.165, 0.625, 0.01)), Vector((0.305, 0.475, 0.005)), Vector((0.43, 0.31, -0.135))
PAN = Vector((0, 0.41, -0.385))
GRIP = Vector((0.172, 0.004, 0.05))

life = Critter("prospector")
life.wear(HERE / "skins" / "prospector.glb", [
    ("root", (0, 0, 0), None),
    ("legs", (0, 0, 0), "root"),
    ("body", (0, 0.34, 0.02), "root"),
    ("head", (0, 0.70, -0.02), "body"),
    ("hat", (0, 0.84, -0.05), "head"),
    ("arm_l", (-SHOULDER.x, SHOULDER.y, SHOULDER.z), "body"),
    ("arm_r", tuple(SHOULDER), "body"),
    ("fore_l", (-ELBOW.x, ELBOW.y, ELBOW.z), "arm_l"),
    ("fore_r", tuple(ELBOW), "arm_r"),
    ("pan", tuple(PAN), "body"),
])


def _frame(along, across):
    a = along.normalized()
    n = a.cross(across).normalized()
    return Matrix((a, n, a.cross(n))).transposed()


def reach(side, palm, elbow=(0.6, -1.0, 0.25), roll=0.0):
    """Turns one arm (side -1 left, 1 right) so that its palm lies at `palm`, with the elbow towards `elbow`; roll turns the
    forearm about itself. All in the frame of the body bone; x of `elbow` points away from the trunk."""
    mirror = Vector((side, 1, 1))
    shoulder, bent, hand = SHOULDER * mirror, ELBOW * mirror, PALM * mirror
    up, low = (bent - shoulder).length, (hand - bent).length
    line = Vector(palm) - shoulder
    far = line.length
    assert far <= (up + low) * 0.999, ("out of reach", side, tuple(palm), far, up + low)
    line.normalize()
    along = (up * up - low * low + far * far) / (2 * far)
    away = Vector(elbow) * mirror
    away = (away - line * away.dot(line)).normalized()
    joint = shoulder + line * along + away * math.sqrt(max(up * up - along * along, 0.0))
    end = shoulder + line * far
    upper = _frame(joint - shoulder, end - shoulder) @ _frame(bent - shoulder, hand - shoulder).transposed()
    lower = _frame(end - joint, end - shoulder) @ _frame(hand - bent, hand - shoulder).transposed()
    lower = Matrix.Rotation(math.radians(roll * side), 3, end - joint) @ lower
    return [tuple(math.degrees(a) for a in turn.to_euler("XYZ")) for turn in (upper, upper.transposed() @ lower)]


def pose(lean=0.0, sink=0.0, tilt=0.0, head=0.0, look=0.0, cock=0.0, breath=0.0, hat=0.0, pan=(0.0, 0.0, 0.0), turn=0.0, slant=0.0,
         wave=None, grip=1.0, out=(0.6, -1.0, 0.25), roll=0.0, wave_roll=0.0):
    """Both paws hold the rim of the pan wherever it goes; wave=(x, y, z) takes the right one off it, grip (1 to 0) lets go."""
    spin = Euler([math.radians(a) for a in (turn, 0, slant)], "XYZ").to_matrix()
    arms = {}
    for side, name in ((-1, "l"), (1, "r")):
        palm = PAN + Vector(pan) + spin @ (GRIP * Vector((side, 1, 1)))
        elbow, twist = out, roll
        if side == 1 and wave:
            palm = palm.lerp(Vector(wave), 1 - grip)
            elbow = Vector(out).lerp(Vector((1.0, -0.35, 0.1)), 1 - grip)
            twist = roll + (wave_roll - roll) * (1 - grip)
        upper, lower = reach(side, palm, elbow, twist)
        arms["arm_" + name], arms["fore_" + name] = {"rot": upper}, {"rot": lower}
    return {
        "body": {"loc": (0, -sink, 0), "rot": (-lean, 0, tilt), "scale": (1, 1 + breath, 1)},
        "head": {"rot": (head, look, cock)},
        "hat": {"rot": (hat, 0, 0)},
        "pan": {"loc": pan, "rot": (turn, 0, slant)},
        **arms,
    }


def swirl(i):
    """Two rounds of the pan in 75 frames; trunk and head follow once."""
    a, b = math.tau * 2 * i / 25, math.tau * i / 25
    return pose(pan=(0.028 * math.sin(a), 0.005 * math.cos(2 * a), 0.024 * math.cos(a) - 0.01), turn=5 * math.cos(a), slant=5 * math.sin(a),
                tilt=2.2 * math.sin(b), lean=2 - 1.5 * math.cos(b), breath=0.008 - 0.008 * math.cos(2 * b),
                head=-9 + 3 * math.cos(b), look=5 * math.sin(b), cock=-3 * math.sin(b), hat=1.5 * math.cos(b))


life.stand = swirl(0)
life.cycle("idle", 2.5, tracks([(3 * i, swirl(i)) for i in range(25)]))

# Sees you: head first, then the shoulder, the elbow, and the paw last. The left paw keeps the pan.
HELD = dict(pan=(-0.02, -0.02, 0.02), turn=4, slant=-7)


def hello(x, y, **more):
    return pose(**{**dict(wave=(x, y, -0.16), grip=0.0, head=6, look=-6, hat=1, wave_roll=0), **HELD, **more})


life.cycle("move", 1.8, tracks([
    (0, pose(head=-6)), (4, pose(head=5, look=-5, hat=-2)),
    (9, pose(wave=(0.46, 0.60, -0.24), grip=0.15, head=7, look=-7, cock=-3, tilt=-2, hat=1, **HELD)),
    (15, hello(0.50, 0.87, cock=-5, tilt=-3, breath=0.015)), (20, hello(0.33, 0.93, cock=-2, tilt=-2, breath=0.02)),
    (25, hello(0.52, 0.85, cock=-6, tilt=-4, breath=0.015)), (30, hello(0.34, 0.92, cock=-3, tilt=-2, breath=0.02)),
    (35, hello(0.49, 0.86, cock=-5, tilt=-3, breath=0.01)),
    (41, pose(wave=(0.46, 0.60, -0.24), grip=0.3, head=1, look=-3, cock=-1, tilt=-1, pan=(0, -0.01, 0.01), turn=2, slant=-3)),
    (47, pose(head=-8, hat=2)), (50, pose(head=-7)),
]))

# Takes cover under the pan: it goes up past the face and over the hat while the body folds over the knees.
COVER = dict(lean=44, sink=0.02, head=-20, pan=(0.0, 0.60, 0.17), turn=158, out=(1.0, -0.2, -0.3))
life.oneshot("react", 2.0, tracks([
    (0, pose(head=-6)), (3, pose(lean=-5, sink=-0.008, head=8, hat=4, pan=(0.0, 0.05, -0.01), turn=10)),
    (7, pose(lean=4, head=4, pan=(0.0, 0.27, -0.04), turn=60, out=(0.8, -0.8, 0.0))),
    (11, pose(lean=20, sink=0.01, head=-8, pan=(0.0, 0.52, 0.09), turn=125, out=(1.0, -0.4, -0.2))),
    (18, pose(**{**COVER, "lean": 48})), (24, pose(**COVER)), (42, pose(**{**COVER, "lean": 42.5, "breath": 0.015})), (60, pose(**COVER)),
]), loop_from=0.8)

life.finish()
