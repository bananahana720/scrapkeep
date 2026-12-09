"""The Highdraft canyon wren (ambient life record, ambient_kinds.gd "canyon_wren"; NB3 Tier-1 earth-tone rebuild).

A plump canyon-ochre songbird with a crisp warm-cream throat/cheek bib and chest, subtle dark umber lore eye-stripes,
layered scalloped cinnamon-umber folded wings, a slender gracefully down-curved umber needle beak, bright espresso eyes
with catchlights, delicate taupe legs with spread perching toes, and a jaunty high-cocked (~58 deg) fan of bold broad
paddle-shaped overlapping canyon-umber tail feathers. 0.18 m tall, facing Godot -Z, origin at the feet.

Bones: root, body (legs, feet), head (beak, cheek bib, eyes), tail (child of body), wing_l, wing_r (shoulders).
Clips: idle (2.0 s), move (1.2 s), react (2.0 s; seamless hold-flutter loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/canyon_wren.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import os
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _life
from _life import Critter

life = Critter("canyon_wren")

# Plump tear-drop canyon-ochre body with warm cinnamon underside and crisp warm-cream chest bib
life.ellipsoid("body", "body", (0, 0.076, 0.008), (0.051, 0.048, 0.058), rot=(-6, 0, 0), subsurf=1, u=10, v=6)
life.ellipsoid("body", "body_shade", (0, 0.056, 0.018), (0.042, 0.032, 0.046), rot=(8, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "cream", (0, 0.070, -0.028), (0.042, 0.042, 0.036), rot=(-12, 0, 0), subsurf=1, u=8, v=5)
# Soft rump covert tuft grounding the cocked tail fan base
life.ellipsoid("body", "body_shade", (0, 0.088, 0.052), (0.026, 0.020, 0.024), subsurf=0, u=7, v=4)

# Hero hook: jaunty high-cocked (~58 deg) fan of plump broad rounded paddle-shaped canyon-umber tail feathers
life.tube("tail", "body_shade", [(0, 0.086, 0.048), (0, 0.114, 0.068)], [0.022, 0.018], sides=6, subsurf=0)
for s, shade, y_off, z_off, rx, ry, yaw in (
    (-1.0, "wing", 0.136, 0.080, 0.0165, 0.042, 26),
    (-0.5, "tail", 0.143, 0.076, 0.0175, 0.046, 13),
    (0.0, "tail", 0.148, 0.074, 0.0185, 0.049, 0),
    (0.5, "tail", 0.143, 0.076, 0.0175, 0.046, -13),
    (1.0, "wing", 0.136, 0.080, 0.0165, 0.042, -26),
):
    life.ellipsoid("tail", shade, (0.022 * s, y_off, z_off), (rx, ry, 0.0080),
                   rot=(22, 0, yaw), subsurf=1, u=8, v=5)

# Sleek rounded head with higher warm-cream throat/cheek bib, dark lore eye-stripes, catchlit eyes & graceful needle beak
life.ellipsoid("head", "body", (0, 0.123, -0.034), (0.036, 0.033, 0.037), subsurf=1, u=8, v=5)
life.ellipsoid("head", "cream", (0, 0.111, -0.052), (0.031, 0.024, 0.022), subsurf=0, u=10, v=6)
life.tube("head", "tail",
          [(0, 0.125, -0.060), (0, 0.124, -0.086), (0, 0.117, -0.112), (0, 0.102, -0.132)],
          [0.0078, 0.0062, 0.0044, 0.0024], sides=6, subsurf=0, cap=1.0)
for s in (-1, 1):
    # Slim flush dark umber lore eye-stripe tucked strictly onto the head sphere (zero sticking-out temple bars!)
    life.tube("head", "tail",
              [(0.015 * s, 0.129, -0.062), (0.025 * s, 0.131, -0.048), (0.026 * s, 0.129, -0.032)],
              [0.0022, 0.0025, 0.0020], sides=5, subsurf=0, cap=0.7)
    life.ellipsoid("head", "eye", (0.025 * s, 0.131, -0.053), (0.0102, 0.0112, 0.009), subsurf=0, u=8, v=5)
    life.ellipsoid("head", "cream", (0.030 * s, 0.135, -0.059), (0.0032, 0.0036, 0.0028), subsurf=0, u=6, v=4)

# Delicate taupe legs with ankle joints and splayed perching toes grounded cleanly at y = 0
for s in (-1, 1):
    x = 0.018 * s
    life.capsule("body", "leg", (x, 0.036, 0.002), (x, 0.008, -0.006), 0.0052, 0.0044, subsurf=0, u=6, v=4)
    life.capsule("body", "leg", (x, 0.006, -0.006), (x, 0.005, -0.026), 0.0038, 0.0030, subsurf=0, u=6, v=4)
    life.capsule("body", "leg", (x, 0.006, -0.006), (x + 0.009 * s, 0.005, -0.022), 0.0034, 0.0026, subsurf=0, u=5, v=4)
    life.capsule("body", "leg", (x, 0.006, -0.006), (x - 0.007 * s, 0.005, -0.022), 0.0034, 0.0026, subsurf=0, u=5, v=4)
    life.capsule("body", "leg", (x, 0.006, -0.006), (x, 0.005, 0.008), 0.0036, 0.0028, subsurf=0, u=5, v=4)

# Layered scalloped folded wings: shoulder covert + terraced secondary + tapered umber primary tip
for s, bone in ((-1, "wing_l"), (1, "wing_r")):
    life.ellipsoid(bone, "wing", (0.045 * s, 0.085, 0.010), (0.017, 0.032, 0.046), rot=(-10, 12 * s, 0), subsurf=0, u=10, v=6)
    life.ellipsoid(bone, "body_shade", (0.048 * s, 0.092, -0.004), (0.014, 0.024, 0.030), rot=(-6, 14 * s, 0), subsurf=0, u=8, v=5)
    life.ellipsoid(bone, "tail", (0.040 * s, 0.075, 0.034), (0.011, 0.019, 0.036), rot=(-16, 10 * s, 0), subsurf=0, u=8, v=5)

life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, 0.074, 0.0), "root"),
    ("head", (0, 0.11, -0.03), "body"),
    ("tail", (0, 0.09, 0.05), "body"),
    ("wing_l", (-0.04, 0.1, -0.025), "body"),
    ("wing_r", (0.04, 0.1, -0.025), "body"),
])

REST = {}


def wings(yaw, roll, tip=0):
    return {"wing_l": {"rot": (tip, -yaw, -roll)}, "wing_r": {"rot": (tip, yaw, roll)}}


DIP = {"loc": (0, -0.008, 0), "rot": (6, 0, 0), "scale": (1.03, 0.95, 1.03)}
life.cycle("idle", 2.0, {
    "body": [(0, REST), (0.2, DIP), (0.4, REST), (0.6, DIP), (0.8, REST), (1.5, REST), (1.7, DIP), (1.9, REST)],
    "head": [(0, REST), (0.3, {"rot": (0, 0, 14)}), (0.9, {"rot": (2, 20, 14)}), (1.2, {"rot": (0, 20, -10)}),
             (1.6, {"rot": (0, -16, -10)}), (1.85, {"rot": (0, 0, 0)})],
    "tail": [(0, REST), (0.4, {"rot": (-8, 0, 0)}), (0.5, {"rot": (6, 0, 0)}), (0.7, REST), (1.0, {"rot": (0, 8, 0)}),
             (1.3, {"rot": (0, -8, 0)}), (1.6, {"rot": (-8, 0, 0)}), (1.7, {"rot": (7, 0, 0)}), (1.9, REST)],
})

w_up, w_down = wings(70, 40), wings(70, -28)
flap = {"wing_l": [], "wing_r": [], "body": [], "head": [], "tail": []}
for i in range(6):
    t = round(i * 0.2, 4)
    w = w_up if i % 2 == 0 else w_down
    flap["wing_l"].append((t, w["wing_l"]))
    flap["wing_r"].append((t, w["wing_r"]))
    flap["body"].append((t, {"loc": (0, 0.008 if i % 2 else 0.0, 0), "rot": (-10, 0, 0)}))
    flap["head"].append((t, {"rot": (8, 0, 0)}))
    flap["tail"].append((t, {"rot": (6 if i % 2 else -4, 0, 0)}))
life.cycle("move", 1.2, flap)

CROUCH = {
    "body": {"loc": (0, -0.014, 0.004), "rot": (-12, 0, 0), "scale": (1.06, 0.88, 1.05)},
    "head": {"loc": (0, -0.004, 0), "rot": (8, 0, 0)},
    "tail": {"rot": (-14, 0, 0)},
    **wings(52, 34),
}
FLUTTER = {
    "body": {"loc": (0, -0.012, 0.004), "rot": (-12, 0, 0), "scale": (1.07, 0.9, 1.06)},
    "head": CROUCH["head"],
    "tail": {"rot": (-10, 0, 0)},
    **wings(66, -12),
}
SQUASH = {"body": {"loc": (0, -0.02, 0), "rot": (4, 0, 0), "scale": (1.08, 0.82, 1.08)}, "head": {"rot": (14, 0, 0)},
          "tail": {"rot": (4, 0, 0)}, **wings(0, 0)}
SNAP = {"body": {"scale": (0.96, 1.06, 0.96), "rot": (6, 0, 0)}, "head": {"rot": (-10, 0, 0)}, "tail": {"rot": (-22, 0, 0)},
        **wings(80, 44)}
react = {}
for bone in ("body", "head", "tail", "wing_l", "wing_r"):
    react[bone] = [(0, REST), (0.1, SQUASH[bone]), (0.25, SNAP[bone]), (0.5, CROUCH[bone]), (0.8, CROUCH[bone]),
                   (1.0, FLUTTER[bone]), (1.2, CROUCH[bone]), (1.4, FLUTTER[bone]), (1.7, FLUTTER[bone]), (2.0, CROUCH[bone])]
life.oneshot("react", 2.0, react, loop_from=0.8)

if os.environ.get("CANYON_WREN_POSE") and _life.args()["stills"]:
    clip, at = os.environ["CANYON_WREN_POSE"].split(":")
    dest = _life.args()["stills"]
    sys.argv = [a for a in sys.argv if a not in ("--stills", dest)]
    life.finish()
    life.stills(dest, pose=(clip, float(at)))
else:
    life.finish()
