"""Clips for the Highdraft (World 3) field crew: idle, move, windup, attack, hit and death per kind.

One clips-only GLB per kind (assets/models/world_three/clips/<kind>_clips.glb): a motion
skeleton whose bones stand on the parts each World 3 body recipe already exports, keyed with
the kill-first kit (kill_first_rig.Rig, so bone axes are Godot axes and `rot` is pitch, yaw,
roll in degrees about the bone head). No mesh is touched or re-exported: the body GLBs, their
draws and their byte checks stay as they are. src/presentation/enemy_clips.gd plays the bones
onto the body parts through joint nodes and rig bones (see ROWS below).

Timing. Wind-up and attack lengths are read directly from src/combat/<kind>.gd so any tuning
edit there changes the clip on the next build.

  windup  the attack's lead: anticipation growing to a held squash on the release frames
  attack  the strike's live time (capped at ATTACK_CAP): snap and follow-through
  idle    two bars at 129 BPM (3.72 s), looping seamlessly, beat-keyed tics
  move    one beat (0.465 s), looping seamlessly, sampled by distance travelled
  hit     0.3 s flinch: squash on frame two, overshoot, settle
  death   0.5 s downed-machine gag, played straight, before break-up scatter

  blender -b --factory-startup --python-exit-code 1 -P highdraft_field_motion.py -- [--kind line_cutter] [--sheet dir]

Procedural in this repository; no external rigs, clips or motion data.
"""
import math
import os
import sys
import tempfile

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, os.path.join(HERE, "..", "world_one"))
sys.path.insert(0, os.path.join(HERE, "..", "world_two"))
import common
import world_preview
import _field_motion_common as fmc
from _field_motion_common import (
    ATTACK_CAP,
    CLIPS,
    DEATH,
    F,
    HIT,
    MOVE,
    beat_tics,
    flinch,
    gait,
    strike,
    throb,
    timings_for,
)
from kill_first_rig import BAR2, BEAT, FPS, Rig, frame, hold, merge, shake

OUT = os.path.join(common.MODELS, "world_three", "clips")
BODY_DIR = os.path.join(common.MODELS, "world_three")

# Runtime bone-to-part mapping for src/presentation/enemy_clips.gd ROWS
# (also used here to drive body meshes when rendering pose contact sheets).
ROWS = {
    "line_cutter": {
        "stride": 2.0,
        "body_glb": "enemy_line_cutter.glb",
        "parts": {"body": ["CutterCrewBody"], "arm": ["ThrowArm"], "disc": ["CutterDisc"]},
        "bones": {},
    },
    "anchor_crew": {
        "stride": 1.6,
        "body_glb": "enemy_anchor_crew.glb",
        "parts": {"body": ["AnchorCrewBody", "AnchorWorkingTools"], "reel": ["DeckReel"]},
        "bones": {"head": ["Skeleton3D", "AnchorHead", "rs"], "clutch": ["Skeleton3D", "WinchClutch", "rs"]},
    },
    "kite_drone": {
        "stride": 2.4,
        "body_glb": "enemy_kite_drone.glb",
        "parts": {"pod": ["KiteCrewPod", "KiteSail"], "chin": ["DiveChin"]},
        "bones": {"wing_l": ["Skeleton3D", "KiteWingLeft", "rs"], "wing_r": ["Skeleton3D", "KiteWingRight", "rs"]},
    },
    "ballast_heavy": {
        "stride": 1.5,
        "body_glb": "enemy_ballast_heavy.glb",
        "parts": {"body": ["BallastBody"], "brakes": ["BallastBrakes"]},
        "bones": {},
    },
    "gap_net": {
        "stride": 1.8,
        "body_glb": "enemy_gap_net_curtain.glb",
        "parts": {"post": ["GapNetPost"], "batten": ["GapNetBatten"]},
        "bones": {},
    },
}


def windup_build(length, squash, shudder_axis=2, shudder=2.2, lean=None):
    return fmc.windup_build(
        length,
        squash,
        shudder_axis=shudder_axis,
        shudder=shudder,
        lean=lean,
        decay=1.1,
        ramp_lean=True,
    )


def line_cutter(root):
    """Highdraft line cutter: cutter saw rev, cocked throw-arm whip, disc spin."""
    windup, attack = timings_for("line_cutter")
    rig = Rig(root, "LineCutterMotion", [
        ("body", (0, -1.1, 0), None),
        ("arm", (-0.48, 0.7, 0), "body"),
        ("disc", (0, 2.1, 0), "arm"),
    ])
    rig.clip("idle", BAR2, {
        "body": merge(throb(BAR2, 0.011)[:-1],
                      [(5 * BEAT, {}), (5 * BEAT + 3 * F, {"rot": (0, -6, 0)}),
                       (5.8 * BEAT, {"rot": (0, -6, 0)}), (6.3 * BEAT, {}), (BAR2, {})]),
        "arm": beat_tics([2 * BEAT, 6 * BEAT], {"rot": (-8, 0, 0)}, fall=7 * F),
        "disc": merge([(0, {})],
                      [(3 * BEAT, {}), (3 * BEAT + 2 * F, {"rot": (0, 14, 0), "scale": (1.03, 1.0, 1.03)}),
                       (3 * BEAT + 5 * F, {"rot": (0, 0, 0)})],
                      [(7 * BEAT, {}), (7 * BEAT + 2 * F, {"rot": (0, 18, 0), "scale": (1.04, 1.0, 1.04)}),
                       (7 * BEAT + 6 * F, {"rot": (0, 0, 0)})],
                      [(BAR2, {})]),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 3.5, 0.06, roll=1.8),
        "arm": [(0, {"rot": (12, 0, 0)}), (MOVE / 2, {"rot": (-12, 0, 0)}), (MOVE, {"rot": (12, 0, 0)})],
        "disc": [(0, {"rot": (6, 0, 0)}), (MOVE / 2, {"rot": (-6, 0, 0)}), (MOVE, {"rot": (6, 0, 0)})],
    })
    # Windup: crew twists back, throw arm cocks sharply overhead, saw disc revs with high-freq buzz.
    rev = []
    steps = 6
    for k in range(steps):
        t = windup * (0.25 + 0.65 * k / steps)
        rev.append((t, {"rot": (0, 55 * (k + 1), 0), "scale": (1.0 + 0.015 * k, 1.0, 1.0 + 0.015 * k)}))
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.06, 0.92, 1.06), shudder=1.8, lean=(-6, -18, 0)),
        "arm": [(0, {}), (windup * 0.4, {"rot": (-18, 0, 0)}),
                (windup - 3 * F, {"rot": (-32, 0, 0)}), (windup, {"rot": (-32, 0, 0)})],
        "disc": merge([(0, {})], rev,
                      [(windup - 3 * F, {"rot": (0, 360, 0), "scale": (1.1, 1.0, 1.1)}),
                       (windup, {"rot": (0, 360, 0), "scale": (1.1, 1.0, 1.1)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"rot": (10, 22, 0), "scale": (0.93, 1.1, 0.93)}),
                 (3 * F, {"rot": (8, 18, 0), "scale": (0.96, 1.06, 0.96)}),
                 (attack * 0.65, {"rot": (2, 5, 0)}), (attack, {})],
        "arm": [(0, {"rot": (38, 0, 0)}), (3 * F, {"rot": (30, 0, 0)}),
                (attack * 0.65, {"rot": (8, 0, 0)}), (attack, {})],
        "disc": [(0, {"rot": (0, 120, 0), "scale": (1.08, 0.92, 1.08)}),
                 (attack * 0.5, {"rot": (0, 20, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch(),
        "arm": [(0, {}), (2 * F, {"rot": (-18, 0, -6)}), (6 * F, {"rot": (5, 0, 2)}), (HIT, {})],
        "disc": merge([(0, {})], shake(F, 0.24, 10, period=2 * F, axis=2, decay=0.7), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (3 * F, {"loc": (0, -0.14, 0), "scale": (1.1, 0.82, 1.1)}),
                 (0.24, {"loc": (0, -0.22, 0), "rot": (6, 0, 16), "scale": (1.06, 0.85, 1.06)}),
                 (DEATH, {"loc": (0, -0.24, 0), "rot": (8, 0, 18), "scale": (1.06, 0.85, 1.06)})],
        "arm": [(0, {}), (4 * F, {"rot": (45, 0, -14)}), (DEATH, {"rot": (58, 0, -18)})],
        "disc": merge([(0, {}), (4 * F, {"loc": (0, 0.28, 0), "rot": (0, 90, 12)})],
                      shake(6 * F, DEATH - F, 18, period=2 * F, axis=2,
                            base={"loc": (0, 0.22, 0), "rot": (0, 140, 0)}, decay=0.72),
                      [(DEATH, {"loc": (0, 0.18, 0), "rot": (0, 160, 16)})]),
    })
    return rig


def anchor_crew(root):
    """Highdraft anchor crew: braced deck stance, ratcheting winch reel, clutch engagement."""
    windup, attack = timings_for("anchor_crew")
    rig = Rig(root, "AnchorCrewMotion", [
        ("body", (0, -1.1, 0), None),
        ("reel", (0, 0.9, -1.3), "body"),
        ("head", (0, 1.3, 0), None),
        ("clutch", (0.45, 0.9, -1.3), None),
    ])
    rig.clip("idle", BAR2, {
        "body": merge(throb(BAR2, 0.008)[:-1],
                      [(0, {}), (2 * BEAT, {"rot": (0, 0, 1.4)}), (4 * BEAT, {}),
                       (6 * BEAT, {"rot": (0, 0, -1.4)}), (BAR2, {})]),
        "reel": beat_tics([2 * BEAT, 6 * BEAT], {"rot": (-14, 0, 0)}, fall=5 * F),
        "head": beat_tics([3.5 * BEAT], {"rot": (0, 14, 0)}, rise=3 * F, fall=9 * F),
        "clutch": beat_tics([2 * BEAT, 6 * BEAT], {"scale": (1.045, 1.045, 1.045)}, fall=4 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.0, 0.04, roll=1.5),
        "reel": [(0, {"rot": (5, 0, 0)}), (MOVE / 2, {"rot": (-5, 0, 0)}), (MOVE, {"rot": (5, 0, 0)})],
        "head": [(0, {"rot": (0, 0, -2)}), (MOVE / 2, {"rot": (0, 0, 2)}), (MOVE, {"rot": (0, 0, -2)})],
    })
    # Windup: heavy deck brace + 4-step winch ratchet clicks + clutch shudder.
    clicks = []
    for k in range(4):
        t = windup * (0.12 + 0.19 * k)
        clicks += [(t, {"rot": (-10 * k, 0, 0)}),
                   (t + 2 * F, {"rot": (-10 * (k + 1), 0, 0), "scale": (1.0, 1.05, 1.05)}),
                   (t + 4 * F, {"rot": (-10 * (k + 1), 0, 0)})]
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.06, 0.93, 1.06), shudder=1.3, lean=(6, 0, 0)),
        "reel": merge([(0, {})], clicks, [(windup - 3 * F, {"rot": (-44, 0, 0)}), (windup, {"rot": (-44, 0, 0)})]),
        "head": [(0, {}), (windup * 0.5, {"rot": (-8, 0, 0)}), (windup, {"rot": (-12, 0, 0)})],
        "clutch": merge([(0, {})],
                        shake(windup * 0.45, windup - 3 * F, 8, period=2 * F, axis=0, base={"scale": 1.1}),
                        [(windup - 3 * F, {"scale": 1.15}), (windup, {"scale": 1.15})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"rot": (-10, 0, 0), "loc": (0, -0.08, 0), "scale": (1.05, 0.94, 1.05)}),
                 (4 * F, {"rot": (-7, 0, 0)}), (attack * 0.7, {"rot": (-3, 0, 0)}), (attack, {})],
        "reel": [(0, {"rot": (-44, 0, 0)}), (attack * 0.35, {"rot": (120, 0, 0)}),
                 (attack * 0.75, {"rot": (280, 0, 0)}), (attack, {"rot": (360, 0, 0)})],
        "head": [(0, {"rot": (8, 0, 0)}), (attack * 0.6, {"rot": (3, 0, 0)}), (attack, {})],
        "clutch": [(0, {"scale": 1.18, "rot": (45, 0, 0)}), (attack * 0.5, {"scale": 1.04, "rot": (15, 0, 0)}),
                   (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.06, 0.91, 1.06), (0.98, 1.04, 0.98)),
        "reel": [(0, {}), (2 * F, {"rot": (18, 0, 0)}), (7 * F, {"rot": (-6, 0, 0)}), (HIT, {})],
        "head": [(0, {}), (2 * F, {"rot": (-14, 0, 6)}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.14, 0), "rot": (8, 0, -6), "scale": (1.08, 0.86, 1.08)}),
                 (DEATH, {"loc": (0, -0.2, 0), "rot": (14, 0, -12), "scale": (1.06, 0.88, 1.06)})],
        "reel": [(0, {}), (0.22, {"rot": (130, 0, 0)}), (DEATH, {"rot": (260, 0, 0)})],
        "head": [(0, {}), (4 * F, {"rot": (22, 0, -12)}), (DEATH, {"rot": (30, 0, -16)})],
        "clutch": merge([(0, {})], shake(3 * F, DEATH - F, 16, period=2 * F, axis=0, decay=0.8), [(DEATH, {})]),
    })
    return rig


def kite_drone(root):
    """Highdraft kite drone: thermal hover, sharp wing dive-fold, nose-down dive strike."""
    windup, attack = timings_for("kite_drone")
    rig = Rig(root, "KiteDroneMotion", [
        ("pod", (0, 0, 0), None),
        ("chin", (0, -0.3, 0.3), "pod"),
        ("wing_l", (0, 1.5, 0), None),
        ("wing_r", (0, 1.5, 0), None),
    ])
    rig.clip("idle", BAR2, {
        "pod": [(0, {}), (2 * BEAT, {"loc": (0, 0.08, 0), "rot": (2.5, 0, 2.5)}),
                (4 * BEAT, {}), (6 * BEAT, {"loc": (0, 0.08, 0), "rot": (-2.5, 0, -2.5)}), (BAR2, {})],
        "chin": beat_tics([3 * BEAT, 7 * BEAT], {"rot": (6, 0, 0)}, fall=6 * F),
        "wing_l": [(0, {}), (2 * BEAT, {"rot": (0, 0, 4)}), (4 * BEAT, {}), (6 * BEAT, {"rot": (0, 0, -3)}), (BAR2, {})],
        "wing_r": [(0, {}), (2 * BEAT, {"rot": (0, 0, -4)}), (4 * BEAT, {}), (6 * BEAT, {"rot": (0, 0, 3)}), (BAR2, {})],
    })
    rig.clip("move", MOVE, {
        "pod": [(0, {"rot": (-10, 0, 0)}), (MOVE / 2, {"rot": (-12, 0, 0), "loc": (0, 0.07, 0)}),
                (MOVE, {"rot": (-10, 0, 0)})],
        "chin": [(0, {"rot": (5, 0, 0)}), (MOVE / 2, {"rot": (8, 0, 0)}), (MOVE, {"rot": (5, 0, 0)})],
        "wing_l": [(0, {"rot": (0, 0, -8)}), (MOVE / 2, {"rot": (0, 0, -11)}), (MOVE, {"rot": (0, 0, -8)})],
        "wing_r": [(0, {"rot": (0, 0, 8)}), (MOVE / 2, {"rot": (0, 0, 11)}), (MOVE, {"rot": (0, 0, 8)})],
    })
    # Windup: flare upward, fold both sail wings sharply into a dive-fold, cock dive chin.
    rig.clip("windup", windup, {
        "pod": merge([(0, {}), (windup * 0.45, {"loc": (0, 0.16, 0), "rot": (10, 0, 0), "scale": (1.03, 0.97, 1.03)})],
                     shake(windup * 0.45 + F, windup - 3 * F, 2.5, period=2 * F, axis=0,
                           base={"loc": (0, 0.2, 0), "rot": (14, 0, 0), "scale": (1.05, 0.94, 1.05)}),
                     [(windup - 3 * F, {"loc": (0, 0.22, 0), "rot": (16, 0, 0), "scale": (1.06, 0.93, 1.06)}),
                      (windup, {"loc": (0, 0.22, 0), "rot": (16, 0, 0), "scale": (1.06, 0.93, 1.06)})]),
        "chin": [(0, {}), (windup * 0.5, {"rot": (12, 0, 0)}),
                 (windup - 3 * F, {"rot": (20, 0, 0), "scale": (1.08, 1.08, 1.12)}),
                 (windup, {"rot": (20, 0, 0), "scale": (1.08, 1.08, 1.12)})],
        "wing_l": merge([(0, {}), (windup * 0.4, {"rot": (0, 0, -16)})],
                        shake(windup * 0.45, windup - 3 * F, 3.5, period=2 * F, axis=2, base={"rot": (0, 0, -24)}),
                        [(windup - 3 * F, {"rot": (0, 0, -26)}), (windup, {"rot": (0, 0, -26)})]),
        "wing_r": merge([(0, {}), (windup * 0.4, {"rot": (0, 0, 16)})],
                        shake(windup * 0.45 + F, windup - 3 * F, 3.5, period=2 * F, axis=2, base={"rot": (0, 0, 24)}),
                        [(windup - 3 * F, {"rot": (0, 0, 26)}), (windup, {"rot": (0, 0, 26)})]),
    })
    rig.clip("attack", attack, {
        "pod": [(0, {"rot": (-26, 0, 0), "loc": (0, -0.18, 0.12), "scale": (0.9, 0.92, 1.18)}),
                (3 * F, {"rot": (-24, 0, 0), "loc": (0, -0.15, 0.1), "scale": (0.92, 0.94, 1.14)}),
                (attack * 0.65, {"rot": (-12, 0, 0), "loc": (0, -0.05, 0.04)}),
                (attack, {})],
        "chin": [(0, {"rot": (24, 0, 0), "scale": (1.1, 1.1, 1.15)}),
                 (attack * 0.6, {"rot": (14, 0, 0)}), (attack, {})],
        "wing_l": [(0, {"rot": (0, 0, -32)}), (attack * 0.6, {"rot": (0, 0, -28)}), (attack, {})],
        "wing_r": [(0, {"rot": (0, 0, 32)}), (attack * 0.6, {"rot": (0, 0, 28)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "pod": [(0, {}), (2 * F, {"rot": (6, 0, 14), "loc": (0, -0.1, 0)}), (7 * F, {"rot": (-2, 0, -6)}), (HIT, {})],
        "wing_l": merge([(0, {})], shake(F, 0.24, 10, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
        "wing_r": merge([(0, {})], shake(2 * F, 0.24, 10, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "pod": [(0, {}), (4 * F, {"loc": (0, -0.32, 0), "rot": (12, 0, 22)}),
                (DEATH, {"loc": (0, -0.68, 0), "rot": (20, 0, 36)})],
        "chin": [(0, {}), (5 * F, {"rot": (-28, 0, 0)}), (DEATH, {"rot": (-36, 0, 0)})],
        "wing_l": [(0, {}), (4 * F, {"rot": (0, 0, -40)}), (DEATH, {"rot": (0, 0, -48)})],
        "wing_r": merge([(0, {}), (4 * F, {"rot": (0, 0, 18)})],
                        shake(6 * F, DEATH - F, 12, period=2 * F, axis=2, base={"rot": (0, 0, 22)}, decay=0.78),
                        [(DEATH, {"rot": (0, 0, 26)})]),
    })
    return rig


def ballast_heavy(root):
    """Highdraft ballast heavy: slab hoist heave, four-claw brake drop, seismic slam."""
    windup, attack = timings_for("ballast_heavy")
    rig = Rig(root, "BallastHeavyMotion", [
        ("body", (0, -1.1, 0), None),
        ("brakes", (0, -0.8, 0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": [(0, {}), (2 * BEAT, {"scale": (1.02, 0.985, 1.02), "rot": (0, 0, 1.0)}),
                 (4 * BEAT, {}), (6 * BEAT, {"scale": (1.02, 0.985, 1.02), "rot": (0, 0, -1.0)}), (BAR2, {})],
        "brakes": beat_tics([4 * BEAT], {"loc": (0, -0.05, 0)}, rise=2 * F, fall=8 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 1.4, 0.03, roll=1.2),
        "brakes": [(0, {"loc": (0, 0.03, 0)}), (MOVE / 2, {"loc": (0, -0.02, 0)}), (MOVE, {"loc": (0, 0.03, 0)})],
    })
    # Windup: ballast stack hoists up slightly then plants hard while claw brakes drop to bite the deck.
    rig.clip("windup", windup, {
        "body": merge([(0, {}),
                       (windup * 0.35, {"loc": (0, 0.14, 0), "scale": (0.96, 1.06, 0.96), "rot": (-4, 0, 0)}),
                       (windup * 0.55, {"loc": (0, 0.04, 0), "scale": (1.04, 0.95, 1.04)})],
                      shake(windup * 0.58, windup - 3 * F, 1.6, period=2 * F, axis=2,
                            base={"loc": (0, -0.04, 0), "scale": (1.06, 0.92, 1.06)}),
                      [(windup - 3 * F, {"loc": (0, -0.06, 0), "scale": (1.08, 0.9, 1.08)}),
                       (windup, {"loc": (0, -0.06, 0), "scale": (1.08, 0.9, 1.08)})]),
        "brakes": merge([(0, {}), (windup * 0.25, {"loc": (0, 0.06, 0)}),
                         (windup * 0.5, {"loc": (0, -0.22, 0), "scale": (1.05, 0.95, 1.05)})],
                        shake(windup * 0.55, windup - 3 * F, 2.0, period=2 * F, axis=2,
                              base={"loc": (0, -0.26, 0), "scale": (1.08, 0.92, 1.08)}),
                        [(windup - 3 * F, {"loc": (0, -0.28, 0), "scale": (1.1, 0.9, 1.1)}),
                         (windup, {"loc": (0, -0.28, 0), "scale": (1.1, 0.9, 1.1)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, -0.16, 0), "scale": (1.12, 0.84, 1.12)}),
                 (3 * F, {"loc": (0, 0.04, 0), "scale": (0.96, 1.06, 0.96)}),
                 (attack * 0.7, {"scale": (1.02, 0.98, 1.02)}), (attack, {})],
        "brakes": [(0, {"loc": (0, -0.26, 0), "scale": (1.14, 0.84, 1.14)}),
                   (4 * F, {"loc": (0, -0.1, 0), "scale": (1.04, 0.96, 1.04)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.05, 0.93, 1.05), (0.98, 1.03, 0.98), drop=-0.025),
        "brakes": [(0, {}), (2 * F, {"loc": (0, -0.04, 0)}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.1, 0), "rot": (6, 0, 8), "scale": (1.1, 0.86, 1.1)}),
                 (0.28, {"loc": (0, -0.14, 0), "rot": (11, 0, 12), "scale": (1.06, 0.88, 1.06)}),
                 (DEATH, {"loc": (0, -0.14, 0), "rot": (10, 0, 11), "scale": (1.06, 0.88, 1.06)})],
        "brakes": merge([(0, {}), (4 * F, {"loc": (0, 0.12, 0), "scale": (1.14, 0.88, 1.14)})],
                        shake(6 * F, DEATH - F, 8, period=2 * F, axis=2,
                              base={"loc": (0, 0.08, 0), "scale": (1.12, 0.9, 1.12)}, decay=0.72),
                        [(DEATH, {"loc": (0, 0.06, 0), "scale": (1.12, 0.9, 1.12)})]),
    })
    return rig


def gap_net(root):
    """Highdraft gap net: rim-post wind sway, taut net-tensioning crank, recoil snap."""
    windup, attack = timings_for("gap_net")
    rig = Rig(root, "GapNetMotion", [
        ("post", (0, -1.1, 0), None),
        ("batten", (0.6, -0.62, -0.3), "post"),
    ])
    rig.clip("idle", BAR2, {
        "post": merge(throb(BAR2, 0.008)[:-1],
                      [(0, {}), (2 * BEAT, {"rot": (0, 0, 1.8)}), (4 * BEAT, {}),
                       (6 * BEAT, {"rot": (0, 0, -1.8)}), (BAR2, {})]),
        "batten": beat_tics([3 * BEAT, 7 * BEAT], {"rot": (0, 0, -14)}, fall=5 * F),
    })
    rig.clip("move", MOVE, {
        "post": [(0, {"rot": (1.5, 0, 1.5)}), (MOVE / 2, {"rot": (-1.5, 0, -1.5)}), (MOVE, {"rot": (1.5, 0, 1.5)})],
        "batten": [(0, {"rot": (0, 0, 6)}), (MOVE / 2, {"rot": (0, 0, -6)}), (MOVE, {"rot": (0, 0, 6)})],
    })
    # Windup: post strains back against taut curtain; batten/reel cranks tight with rising shudder.
    rig.clip("windup", windup, {
        "post": windup_build(windup, (1.05, 0.94, 1.05), shudder_axis=0, shudder=2.2, lean=(-9, 0, 0)),
        "batten": merge([(0, {}), (windup * 0.4, {"rot": (0, 0, -35), "scale": (1.04, 1.04, 1.04)})],
                        shake(windup * 0.45, windup - 3 * F, 6.0, period=F, axis=2,
                              base={"rot": (0, 0, -55), "scale": (1.08, 1.08, 1.08)}),
                        [(windup - 3 * F, {"rot": (0, 0, -65), "scale": (1.12, 1.12, 1.12)}),
                         (windup, {"rot": (0, 0, -65), "scale": (1.12, 1.12, 1.12)})]),
    })
    rig.clip("attack", attack, {
        "post": [(0, {"rot": (8, 0, 0), "scale": (0.95, 1.08, 0.95)}),
                 (3 * F, {"rot": (5, 0, 0), "scale": (0.98, 1.04, 0.98)}),
                 (attack * 0.6, {"rot": (2, 0, 0)}), (attack, {})],
        "batten": [(0, {"rot": (0, 0, 45), "scale": (0.92, 0.92, 1.14)}),
                   (4 * F, {"rot": (0, 0, 15), "scale": (1.04, 1.04, 0.96)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "post": flinch((1.06, 0.92, 1.06), (0.97, 1.04, 0.97)),
        "batten": merge([(0, {})], shake(F, 0.24, 12, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "post": [(0, {}), (4 * F, {"scale": (1.07, 0.9, 1.07), "rot": (12, 0, 4)}),
                 (0.28, {"rot": (24, 0, 8), "loc": (0, -0.14, 0)}),
                 (DEATH, {"rot": (22, 0, 7), "loc": (0, -0.16, 0)})],
        "batten": [(0, {}), (0.25, {"rot": (0, 0, 110)}), (DEATH, {"rot": (0, 0, 210)})],
    })
    return rig


KINDS = {
    "line_cutter": line_cutter,
    "anchor_crew": anchor_crew,
    "kite_drone": kite_drone,
    "ballast_heavy": ballast_heavy,
    "gap_net": gap_net,
}


def export(rig, path):
    return fmc.export_clips(rig, path, prefix="scrapkeep-w3fm-")


def _render_sheet(kind, rig, outdir):
    """Renders a 3x2 pose contact sheet (idle, move, windup, attack, hit, death) on the real body GLB."""
    spec = ROWS[kind]
    body_glb = os.path.join(BODY_DIR, spec["body_glb"])
    assert os.path.isfile(body_glb), body_glb

    # Capture clip pose matrices for each shot before resetting the scene.
    shots = [
        ("idle", 2 * BEAT, "idle"),
        ("move", MOVE * 0.25, "move"),
        ("windup", max(0.0, rig.clips["windup"] - F), "windup"),
        ("attack", F, "attack"),
        ("hit", 2 * F, "hit"),
        ("death", DEATH, "death"),
    ]
    # Sample world-space delta matrices in Blender coordinates for each bone at each shot.
    rig.stop()
    bpy.context.view_layer.update()
    rest_world = {b: (rig.arm.matrix_world @ rig.arm.pose.bones[b].matrix).copy() for b in rig.names}
    sampled = []
    for clip_name, t_sec, label in shots:
        rig.evaluate(clip_name, t_sec)
        bpy.context.view_layer.update()
        deltas = {}
        locals_m = {}
        for b in rig.names:
            pb = rig.arm.pose.bones[b]
            cur = (rig.arm.matrix_world @ pb.matrix).copy()
            deltas[b] = cur @ rest_world[b].inverted()
            locals_m[b] = pb.matrix_basis.copy()
        sampled.append((label, deltas, locals_m))
    rig.stop()

    # Load body GLB in a clean render scene.
    common.reset()
    bpy.ops.import_scene.gltf(filepath=body_glb)
    bpy.context.view_layer.update()

    # Hide GapNetSpan in gap_net sheet so the post + batten are framed cleanly.
    span_obj = bpy.data.objects.get("GapNetSpan")
    if span_obj:
        span_obj.hide_render = True

    # Record rest world transforms for mapped parts & body armature bones.
    part_rest = {}
    for bone_name, part_names in spec["parts"].items():
        for pname in part_names:
            obj = bpy.data.objects.get(pname)
            assert obj is not None, (kind, pname)
            part_rest[pname] = (bone_name, obj, obj.matrix_world.copy())

    body_arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    body_arm_rest = body_arm.matrix_world.copy() if body_arm else None
    root_bone_name = rig.names[0]
    bone_map = {}
    if body_arm:
        for bone_name, bspec in spec["bones"].items():
            target_bone = bspec[1]
            pb = body_arm.pose.bones.get(target_bone)
            assert pb is not None, (kind, target_bone)
            bone_map[bone_name] = pb

    # Frame camera around visible meshes.
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.hide_render]
    pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    focus = (lo + hi) * 0.5
    span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    scale = max(4.2, span * 1.45)
    floor_z = min(-1.1, lo.z)

    tile_w, tile_h = 400, 400
    scene, cam, _ = world_preview.studio(
        floor_z,
        bg_color=(0.24, 0.30, 0.36, 1.0),
        bg_strength=0.65,
        floor_color="9aa7a0",
        samples=12,
        threads=8,
        res=(tile_w, tile_h),
        view_transform="AgX",
        ortho_scale=scale,
        lights=[
            ("Key", (4, -6, 8), focus, 1400, 5, "DISK"),
            ("Fill", (-5, -2, 5), focus, 650, 4, "DISK"),
            ("Rim", (0, 7, 5), focus, 700, 4, "DISK"),
        ],
    )
    a = math.radians(-35.0)
    cam.location = focus + Vector((math.sin(a) * 12, -math.cos(a) * 12, 4.5))
    common._look(cam, focus)

    os.makedirs(outdir, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="scrapkeep-w3sheet-") as tmp:
        tile_paths = []
        for idx, (label, deltas, locals_m) in enumerate(sampled):
            # Move armature with root bone so skinned meshes stay cohesive in Blender preview.
            if body_arm is not None:
                body_arm.matrix_world = deltas[root_bone_name] @ body_arm_rest
            # Apply part transforms (skip skinned meshes already parented to body_arm).
            for pname, (bone_name, obj, rest_mw) in part_rest.items():
                if body_arm is not None and obj.parent == body_arm:
                    continue
                obj.matrix_world = deltas[bone_name] @ rest_mw
            # Apply body skeleton bone poses
            for bone_name, pb in bone_map.items():
                pb.matrix_basis = locals_m[bone_name]
            bpy.context.view_layer.update()
            tile_path = os.path.join(tmp, "%02d_%s.png" % (idx, label))
            scene.render.filepath = tile_path
            bpy.ops.render.render(write_still=True)
            tile_paths.append(tile_path)

        out_path = fmc.stitch_sheet(
            tile_paths,
            os.path.join(outdir, "%s_sheet.png" % kind),
            name=kind + "_sheet",
            tile_w=tile_w,
            tile_h=tile_h,
            alpha=True,
            bg=0.0,
            remove_tiles=False,
        )
    print("CONTACT SHEET", out_path, "layout=3x2 [idle,move,windup / attack,hit,death]")


def build(kind, sheet=None):
    common.reset()
    root = common.empty(kind.title().replace("_", "") + "Clips")
    rig = KINDS[kind](root)
    lengths = export(rig, os.path.join(OUT, "%s_clips.glb" % kind))
    if sheet:
        _render_sheet(kind, rig, sheet)
    return lengths


def main():
    fmc.run_cli(KINDS, build, "HIGHDRAFT FIELD MOTION")


if __name__ == "__main__":
    main()
