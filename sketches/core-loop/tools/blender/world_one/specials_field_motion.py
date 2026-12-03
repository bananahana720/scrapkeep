"""Clips for the 8 World 1 special/structure enemies: idle, move, windup, attack, hit and death.

One clips-only GLB per kind (assets/models/world_one/clips/<kind>_clips.glb): a motion
skeleton whose bones stand on the parts the body recipe already exports, keyed with the
kill-first kit (kill_first_rig.Rig, so bone axes are Godot axes and `rot` is pitch, yaw, roll
in degrees about the bone head). No mesh is touched or re-exported: the body GLBs, their
draws and their byte checks stay as they are. src/presentation/enemy_clips.gd plays the
bones onto the body parts through joint nodes (or Skeleton3D bones where skinned).

Kinds covered:
  dispatcher, foreman, linker, miniboss, reactor, splitter, swarm_remnant, vault

Timing:
  windup  read from src/combat/<script>.gd where defined, snapped to 30 fps
  attack  strike live time capped at ATTACK_CAP (0.6 s)
  idle    two bars at 129 BPM (3.72 s), seamless loop (start == end)
  move    one beat (0.465 s), seamless loop (start == end)
  hit     0.3 s flinch
  death   0.5 s downed-machine gag, ending on one mechanical wink

  blender -b --factory-startup --python-exit-code 1 -P specials_field_motion.py -- [--kind dispatcher] [--sheet dir]

Procedural in this repository; no external rigs, clips or motion data.
"""
import json
import math
import os
import re
import struct
import sys
import tempfile

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common
from kill_first_rig import BAR2, BEAT, FPS, Rig, frame, hold, merge, shake

F = 1 / FPS
SRC = os.path.join(common.SKETCH, "src", "combat")
OUT = os.path.join(common.MODELS, "world_one", "clips")
MODELS = os.path.join(common.MODELS, "world_one")
CLIPS = ("idle", "move", "windup", "attack", "hit", "death")
HIT = 0.3
DEATH = 0.5
MOVE = BEAT
ATTACK_CAP = 0.6


def gd_number(script, pattern):
    """The first number `pattern` captures in src/combat/<script>.gd."""
    text = open(os.path.join(SRC, script + ".gd")).read()
    found = re.search(pattern, text, re.M)
    assert found, (script, pattern)
    return float(found.group(1))


def const(script, name):
    return gd_number(script, r"^const %s := ([0-9.]+)\s*$" % name)


def snap(seconds):
    return (frame(seconds) - 1) / FPS


def flinch(bone_scale=(1.08, 0.88, 1.08), over=(0.97, 1.05, 0.97), drop=-0.04):
    return [(0, {}), (2 * F, {"loc": (0, drop, 0), "scale": bone_scale}), (6 * F, {"scale": over}),
            (0.2, {"scale": (1.01, 0.99, 1.01)}), (HIT, {})]


def beat_tics(t_list, pose, rise=2 * F, fall=6 * F, length=BAR2):
    """A rest track with a snap to `pose` and back at each time in t_list."""
    rows = [(0, {})]
    for t in t_list:
        rows += [(t, {}), (t + rise, pose), (t + rise + fall, {})]
    return hold(rows, length)


def throb(length, amp, beats=8):
    """Engine rumble: a small squash on every beat, closing the loop."""
    rows = []
    for b in range(beats):
        t = b * length / beats
        rows += [(t, {}), (t + 2 * F, {"scale": (1 + amp, 1 - amp, 1 + amp)})]
    return rows + [(length, {})]


def gait(length, pitch, bounce, phase=0.0):
    """One beat of a stomping roll: two dips and two rocks per loop."""
    q = length / 4
    s = 1 if phase == 0 else -1
    a = [(0, {"rot": (pitch * s, 0, 0)}),
         (q, {"loc": (0, bounce, 0)}),
         (2 * q, {"rot": (-pitch * s, 0, 0)}),
         (3 * q, {"loc": (0, bounce, 0)})]
    return a + [(length, dict(a[0][1]))]


def windup_build(length, squash, shudder_axis=2, shudder=2.5, lean=None):
    """Anticipation: a slow load, a rising shudder over the last half and a held squash on
    the last three frames, so the release frame is the tightest pose of the clip."""
    held = {"scale": squash}
    if lean:
        held["rot"] = lean
    start = length * 0.45
    return merge([(0, {}), (start, {"scale": tuple(1 + (s - 1) * 0.4 for s in squash)})],
                 shake(start + F, length - 3 * F, shudder, period=2 * F, axis=shudder_axis,
                       base={"scale": tuple(1 + (s - 1) * 0.7 for s in squash)}, decay=1.08),
                 [(length - 3 * F, held), (length, held)])


def strike(length, stretch, settle=None):
    """The snap: full stretch by frame two, hold through the strike, ease home by the end."""
    hold_until = max(4 * F, length * 0.6)
    rows = [(0, {"scale": stretch}), (2 * F, {"scale": stretch}), (hold_until, {"scale": stretch})]
    if settle:
        rows.append(((hold_until + length) / 2, settle))
    return rows + [(length, {})]


def dispatcher(root):
    windup = snap(const("dispatcher", "SUCK") + const("dispatcher", "FLIGHT"))
    attack = snap(ATTACK_CAP)
    rig = Rig(root, "DispatcherMotion", [
        ("body", (0, -1.5, 0), None),
        ("radar", (0, 2.3, 0.7), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": throb(BAR2, 0.012),
        "radar": [(0, {}), (2 * BEAT, {"rot": (0, 28, 0)}), (2 * BEAT + 3 * F, {"rot": (0, 32, 0)}),
                  (4 * BEAT, {"rot": (0, 0, 0)}), (6 * BEAT, {"rot": (0, -28, 0)}),
                  (6 * BEAT + 3 * F, {"rot": (0, -32, 0)}), (BAR2, {})],
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.2, 0.04),
        "radar": [(0, {"rot": (-3, 0, 0)}), (MOVE / 2, {"rot": (3, 0, 0)}), (MOVE, {"rot": (-3, 0, 0)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.07, 0.90, 1.07), shudder=1.6, lean=(-6, 0, 0)),
        "radar": merge([(0, {}), (windup * 0.35, {"rot": (0, -16, 0)})],
                       shake(windup * 0.4, windup - 3 * F, 5.0, period=2 * F, axis=1,
                             base={"rot": (0, -16, 0)}),
                       [(windup - 3 * F, {"rot": (0, -18, 0)}), (windup, {"rot": (0, -18, 0)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, 0.16, 0), "rot": (4, 0, 0), "scale": (0.94, 1.09, 0.94)}),
                 (3 * F, {"loc": (0, 0.10, 0), "rot": (2, 0, 0), "scale": (1.03, 0.97, 1.03)}),
                 (attack * 0.65, {"loc": (0, 0.02, 0)}), (attack, {})],
        "radar": [(0, {"rot": (0, 24, 0)}), (4 * F, {"rot": (0, -8, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch(),
        "radar": merge([(0, {})], shake(F, 0.24, 14, period=2 * F, axis=1, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (3 * F, {"loc": (0, -0.14, 0), "scale": (1.09, 0.84, 1.09)}),
                 (0.28, {"loc": (0, -0.22, 0), "rot": (0, 0, 12), "scale": (1.06, 0.88, 1.06)}),
                 (DEATH, {"loc": (0, -0.24, 0), "rot": (0, 0, 14), "scale": (1.05, 0.88, 1.05)})],
        "radar": [(0, {}), (5 * F, {"rot": (16, 85, 0)}), (0.34, {"rot": (32, 130, -14)}),
                  (DEATH, {"rot": (38, 135, -18)})],
    })
    return rig


def foreman(root):
    windup = snap(const("foreman", "OVERTIME_WARN"))
    attack = snap(ATTACK_CAP)
    rig = Rig(root, "ForemanMotion", [
        ("body", (0, -2.0, 0), None),
        ("hand", (0, 2.25, -0.56), "body"),
    ])
    # Clock hand ticks back and forth cleanly to 0 at BAR2 so quaternion loop is seamless.
    hand_idle = [(0, {})]
    angles = [25, 50, 75, 100, 75, 50, 25, 0]
    for b, ang in enumerate(angles):
        t = b * BEAT
        over = ang + (6 if b < 4 else -6)
        hand_idle += [(t + 2 * F, {"rot": (0, 0, over)}), (t + 4 * F, {"rot": (0, 0, ang)})]
    hand_idle = merge(hand_idle, [(BAR2, {})])
    rig.clip("idle", BAR2, {
        "body": throb(BAR2, 0.015),
        "hand": hand_idle,
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.5, 0.05),
        "hand": [(0, {"rot": (0, 0, 12)}), (MOVE / 2, {"rot": (0, 0, -12)}), (MOVE, {"rot": (0, 0, 12)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.08, 0.89, 1.08), shudder=1.6, lean=(-7, 0, 0)),
        "hand": [(0, {}), (windup * 0.4, {"rot": (0, 0, -45)}), (windup - 3 * F, {"rot": (0, 0, -70)}),
                 (windup, {"rot": (0, 0, -70)})],
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, 0.14, 0), "rot": (9, 0, 0), "scale": (0.94, 1.08, 0.94)}),
                 (4 * F, {"loc": (0, 0.08, 0), "rot": (6, 0, 0), "scale": (0.98, 1.03, 0.98)}),
                 (attack * 0.7, {"rot": (2, 0, 0)}), (attack, {})],
        "hand": [(0, {"rot": (0, 0, 95)}), (4 * F, {"rot": (0, 0, 30)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.07, 0.90, 1.07), (0.97, 1.04, 0.97)),
        "hand": merge([(0, {})], shake(F, 0.22, 24, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (3 * F, {"loc": (0, -0.22, 0), "scale": (1.12, 0.80, 1.12)}),
                 (0.28, {"loc": (0, -0.26, 0), "rot": (-16, 0, 5), "scale": (1.06, 0.86, 1.06)}),
                 (DEATH, {"loc": (0, -0.28, 0), "rot": (-18, 0, 6), "scale": (1.05, 0.86, 1.05)})],
        "hand": [(0, {}), (0.2, {"rot": (0, 0, 165)}), (0.36, {"rot": (0, 0, 145)}), (DEATH, {"rot": (0, 0, 152)})],
    })
    return rig


def linker(root):
    windup = snap(0.8)
    attack = snap(ATTACK_CAP)
    rig = Rig(root, "LinkerMotion", [
        ("body", (0, -1.1, 0), None),
        ("cable", (2.03, -0.32, 0.58), "body"),
        ("dish", (3.6, 2.7, 0.95), "body"),
    ])
    q = BAR2 / 4
    rig.clip("idle", BAR2, {
        "body": [(0, {}), (q, {"rot": (0, 0, 1.4)}), (2 * q, {}), (3 * q, {"rot": (0, 0, -1.4)}), (BAR2, {})],
        "cable": [(0, {}), (q, {"loc": (0, 0.04, 0.06)}), (2 * q, {}), (3 * q, {"loc": (0, 0.04, -0.06)}), (BAR2, {})],
        "dish": beat_tics([2 * BEAT, 6 * BEAT], {"rot": (4, 0, 0)}, fall=8 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.0, 0.04),
        "cable": [(0, {"loc": (0, -0.03, 0)}), (MOVE / 2, {"loc": (0, 0.05, 0)}), (MOVE, {"loc": (0, -0.03, 0)})],
        "dish": [(0, {"rot": (-3, 0, 0)}), (MOVE / 2, {"rot": (3, 0, 0)}), (MOVE, {"rot": (-3, 0, 0)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.05, 0.94, 1.05), shudder=1.2, lean=(0, 0, -3)),
        "cable": merge([(0, {}), (3 * F, {"loc": (0, 0.22, 0), "scale": (1.0, 0.9, 1.0)})],
                       shake(5 * F, windup - 3 * F, 0.06, period=2 * F, field="loc", axis=1,
                             base={"loc": (0, 0.24, 0)}, decay=0.88),
                       [(windup - 3 * F, {"loc": (0, 0.26, 0)}), (windup, {"loc": (0, 0.26, 0)})]),
        "dish": [(0, {}), (3 * F, {"rot": (-12, 0, 0)}), (windup * 0.55, {"rot": (-16, 0, 0)}),
                 (windup - 3 * F, {"rot": (-18, 0, 0), "scale": (1.06, 1.06, 1.06)}),
                 (windup, {"rot": (-18, 0, 0), "scale": (1.06, 1.06, 1.06)})],
    })
    rig.clip("attack", attack, {
        "body": [(0, {"rot": (0, 0, 4), "scale": (0.96, 1.05, 0.96)}), (4 * F, {"rot": (0, 0, 2)}), (attack, {})],
        "dish": [(0, {"rot": (14, 0, 0), "scale": (1.12, 1.12, 0.92)}),
                 (4 * F, {"rot": (8, 0, 0), "scale": (0.98, 0.98, 1.04)}), (attack, {})],
        "cable": merge([(0, {"loc": (0, 0.28, 0)})],
                       shake(2 * F, attack * 0.7, 0.05, period=2 * F, field="loc", axis=1,
                             base={"loc": (0, 0.14, 0)}, decay=0.75),
                       [(attack, {})]),
    })
    rig.clip("hit", HIT, {
        "body": flinch(),
        "dish": merge([(0, {})], shake(F, 0.24, 10, period=2 * F, axis=0, decay=0.72), [(HIT, {})]),
        "cable": merge([(0, {})], shake(F, 0.22, 0.08, period=2 * F, field="loc", axis=1, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.12, 0), "rot": (0, 0, 8), "scale": (1.06, 0.9, 1.06)}),
                 (DEATH, {"loc": (0, -0.18, 0), "rot": (0, 0, 12), "scale": (1.05, 0.9, 1.05)})],
        "cable": [(0, {}), (3 * F, {"loc": (-0.15, 0.18, 0)}), (0.28, {"loc": (0.1, -0.42, 0.08)}),
                  (DEATH, {"loc": (0.12, -0.45, 0.08)})],
        "dish": merge([(0, {}), (4 * F, {"rot": (24, 0, 10)})],
                      shake(6 * F, DEATH - F, 12, period=2 * F, axis=0,
                            base={"rot": (34, 14, 14)}, decay=0.74),
                      [(DEATH, {"rot": (34, 14, 14)})]),
    })
    return rig


def miniboss(root):
    windup = snap(const("miniboss", "SLAM_CROUCH") + const("miniboss", "SLAM_LEAP"))
    attack = snap(min(const("miniboss", "CHARGE_TIME"), ATTACK_CAP))
    rig = Rig(root, "MinibossMotion", [
        ("hull", (0, -3.45, 0), None),
        ("armour", (0, 0.65, -2.06), "hull"),
        ("core", (0, 0.6, -1.73), "hull"),
        ("fist_l", (-1.9, 1.5, 0), "hull"),
        ("fist_r", (1.9, 1.5, 0), "hull"),
        ("halo", (0, 4.65, 0), "hull"),
    ])
    rig.clip("idle", BAR2, {
        "hull": [(0, {}), (2 * BEAT, {"scale": (1.022, 0.985, 1.022)}), (4 * BEAT, {}),
                 (6 * BEAT, {"scale": (1.022, 0.985, 1.022)}), (BAR2, {})],
        "armour": beat_tics([2 * BEAT, 6 * BEAT], {"loc": (0, 0, -0.06)}, fall=8 * F),
        "core": [(0, {}), (2 * BEAT, {"scale": 1.06}), (4 * BEAT, {}), (6 * BEAT, {"scale": 1.06}), (BAR2, {})],
        "fist_l": [(0, {}), (2 * BEAT, {"loc": (0, 0.12, 0), "rot": (-4, 0, 0)}), (4 * BEAT, {}), (BAR2, {})],
        "fist_r": [(0, {}), (4 * BEAT, {}), (6 * BEAT, {"loc": (0, 0.12, 0), "rot": (-4, 0, 0)}), (BAR2, {})],
        "halo": [(0, {}), (4 * BEAT, {"loc": (0, 0.10, 0), "rot": (0, 0, 2)}), (BAR2, {})],
    })
    rig.clip("move", MOVE, {
        "hull": [(0, {"loc": (0, -0.10, 0), "rot": (0, 0, 2.2)}), (MOVE / 4, {"loc": (0, 0.05, 0)}),
                 (MOVE / 2, {"loc": (0, -0.10, 0), "rot": (0, 0, -2.2)}), (3 * MOVE / 4, {"loc": (0, 0.05, 0)}),
                 (MOVE, {"loc": (0, -0.10, 0), "rot": (0, 0, 2.2)})],
        "armour": [(0, {"rot": (0, 0, -2)}), (MOVE / 2, {"rot": (0, 0, 2)}), (MOVE, {"rot": (0, 0, -2)})],
        "fist_l": [(0, {"rot": (16, 0, 0)}), (MOVE / 2, {"rot": (-16, 0, 0)}), (MOVE, {"rot": (16, 0, 0)})],
        "fist_r": [(0, {"rot": (-16, 0, 0)}), (MOVE / 2, {"rot": (16, 0, 0)}), (MOVE, {"rot": (-16, 0, 0)})],
        "halo": [(0, {"loc": (0, -0.05, 0)}), (MOVE / 2, {"loc": (0, 0.06, 0)}), (MOVE, {"loc": (0, -0.05, 0)})],
    })
    rig.clip("windup", windup, {
        "hull": windup_build(windup, (1.08, 0.88, 1.08), shudder=1.4, lean=(-8, 0, 0)),
        "armour": [(0, {}), (windup * 0.4, {"loc": (0, -0.12, 0.12), "scale": (0.95, 1.02, 1.0)}),
                   (windup - 3 * F, {"loc": (0, -0.18, 0.18), "scale": (0.92, 1.04, 1.0)}),
                   (windup, {"loc": (0, -0.18, 0.18), "scale": (0.92, 1.04, 1.0)})],
        "core": [(0, {}), (windup * 0.5, {"scale": 1.03}), (windup - 3 * F, {"scale": 1.06}), (windup, {"scale": 1.06})],
        "fist_l": [(0, {}), (windup * 0.45, {"loc": (0, 0.45, 0), "rot": (-22, 0, 12)}),
                   (windup - 3 * F, {"loc": (0, 0.65, 0), "rot": (-32, 0, 16)}),
                   (windup, {"loc": (0, 0.65, 0), "rot": (-32, 0, 16)})],
        "fist_r": [(0, {}), (windup * 0.45, {"loc": (0, 0.45, 0), "rot": (-22, 0, -12)}),
                   (windup - 3 * F, {"loc": (0, 0.65, 0), "rot": (-32, 0, -16)}),
                   (windup, {"loc": (0, 0.65, 0), "rot": (-32, 0, -16)})],
        "halo": [(0, {}), (windup - 3 * F, {"loc": (0, -0.22, 0), "scale": (1.1, 0.9, 1.1)}),
                 (windup, {"loc": (0, -0.22, 0), "scale": (1.1, 0.9, 1.1)})],
    })
    rig.clip("attack", attack, {
        "hull": [(0, {"loc": (0, -0.26, 0), "rot": (10, 0, 0), "scale": (1.14, 0.84, 1.14)}),
                 (4 * F, {"loc": (0, 0.06, 0), "rot": (4, 0, 0), "scale": (0.96, 1.05, 0.96)}),
                 (attack * 0.72, {"scale": (1.02, 0.98, 1.02)}), (attack, {})],
        "armour": [(0, {"loc": (0, 0.08, -0.24), "scale": (1.1, 0.96, 1.0)}), (5 * F, {"loc": (0, 0, -0.08)}), (attack, {})],
        "core": [(0, {"scale": 1.32}), (5 * F, {"scale": 0.94}), (attack, {})],
        "fist_l": [(0, {"loc": (0, -0.55, -0.35), "rot": (34, 0, -8)}), (5 * F, {"loc": (0, -0.2, -0.1), "rot": (12, 0, 0)}), (attack, {})],
        "fist_r": [(0, {"loc": (0, -0.55, -0.35), "rot": (34, 0, 8)}), (5 * F, {"loc": (0, -0.2, -0.1), "rot": (12, 0, 0)}), (attack, {})],
        "halo": [(0, {"loc": (0, 0.34, 0), "scale": (0.92, 1.14, 0.92)}), (5 * F, {"loc": (0, 0.08, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "hull": flinch((1.06, 0.92, 1.06), (0.98, 1.03, 0.98), drop=-0.06),
        "armour": merge([(0, {})], shake(F, 0.22, 6, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
        "core": [(0, {}), (2 * F, {"scale": 0.86}), (6 * F, {"scale": 1.08}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "hull": [(0, {}), (4 * F, {"loc": (0, -0.45, 0), "scale": (1.14, 0.80, 1.14)}),
                 (0.28, {"loc": (0, -0.55, 0), "rot": (14, 0, 4), "scale": (1.1, 0.84, 1.1)}),
                 (DEATH, {"loc": (0, -0.60, 0), "rot": (16, 0, 5), "scale": (1.08, 0.84, 1.08)})],
        "armour": [(0, {}), (5 * F, {"loc": (0, -0.2, -0.28), "rot": (18, 0, 0)}),
                   (DEATH, {"loc": (0, -0.25, -0.32), "rot": (24, 0, 0)})],
        "core": [(0, {}), (4 * F, {"scale": 0.65}), (DEATH, {"scale": 0.5})],
        "fist_l": [(0, {}), (5 * F, {"loc": (-0.2, -0.6, 0), "rot": (18, 0, 28)}), (DEATH, {"loc": (-0.25, -0.7, 0), "rot": (22, 0, 34)})],
        "fist_r": [(0, {}), (5 * F, {"loc": (0.2, -0.6, 0), "rot": (18, 0, -28)}), (DEATH, {"loc": (0.25, -0.7, 0), "rot": (22, 0, -34)})],
        "halo": merge([(0, {}), (5 * F, {"loc": (0, 0.28, 0), "rot": (-12, 0, 18)})],
                      shake(7 * F, DEATH - F, 12, period=2 * F, axis=2,
                            base={"loc": (0, 0.14, 0), "rot": (-14, 0, 22)}, decay=0.74),
                      [(DEATH, {"loc": (0, 0.14, 0), "rot": (-14, 0, 22)})]),
    })
    return rig


def reactor(root):
    windup = snap(const("reactor_relic", "CHARGE"))
    attack = snap(min(const("reactor_relic", "CRATER"), ATTACK_CAP))
    rig = Rig(root, "ReactorMotion", [
        ("body", (0, -1.2, 0), None),
        ("stack", (0, 1.2, 0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": throb(BAR2, 0.016),
        "stack": beat_tics([1 * BEAT, 3 * BEAT, 5 * BEAT, 7 * BEAT],
                           {"loc": (0, 0.08, 0), "scale": (1.06, 0.94, 1.06)}, rise=2 * F, fall=5 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.0, 0.04),
        "stack": [(0, {"loc": (0, -0.03, 0)}), (MOVE / 2, {"loc": (0, 0.05, 0)}), (MOVE, {"loc": (0, -0.03, 0)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.10, 0.88, 1.10), shudder=2.0),
        "stack": merge([(0, {}), (windup * 0.45, {"loc": (0, 0.12, 0), "scale": (1.06, 1.12, 1.06)})],
                       shake(windup * 0.5, windup - 3 * F, 0.06, period=2 * F, field="loc", axis=1,
                             base={"loc": (0, 0.24, 0), "scale": (1.12, 1.22, 1.12)}),
                       [(windup - 3 * F, {"loc": (0, 0.30, 0), "scale": (1.16, 1.26, 1.16)}),
                        (windup, {"loc": (0, 0.30, 0), "scale": (1.16, 1.26, 1.16)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, -0.16, 0), "scale": (1.14, 0.84, 1.14)}),
                 (4 * F, {"loc": (0, 0.05, 0), "scale": (0.96, 1.06, 0.96)}),
                 (attack * 0.72, {"scale": (1.02, 0.98, 1.02)}), (attack, {})],
        "stack": [(0, {"loc": (0, 0.42, 0), "scale": (0.88, 1.38, 0.88)}),
                  (4 * F, {"loc": (0, -0.06, 0), "scale": (1.08, 0.90, 1.08)}),
                  (attack * 0.72, {"loc": (0, 0.04, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.07, 0.90, 1.07), (0.98, 1.04, 0.98)),
        "stack": merge([(0, {})], shake(F, 0.22, 8, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.18, 0), "scale": (1.12, 0.80, 1.12)}),
                 (DEATH, {"loc": (0, -0.24, 0), "rot": (0, 0, -10), "scale": (1.10, 0.82, 1.10)})],
        "stack": merge([(0, {}), (4 * F, {"loc": (0, 0.32, 0), "rot": (0, 0, 16)})],
                       shake(6 * F, DEATH - F, 12, period=2 * F, axis=2,
                             base={"loc": (0, 0.14, 0), "rot": (0, 0, 26)}, decay=0.74),
                       [(DEATH, {"loc": (0, 0.14, 0), "rot": (0, 0, 26)})]),
    })
    return rig


def splitter(root):
    windup = snap(const("splitter", "POP_DELAY"))
    attack = snap(ATTACK_CAP)
    rig = Rig(root, "SplitterMotion", [
        ("body", (0, -1.35, 0), None),
        ("seams", (0, 0.22, -0.02), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": throb(BAR2, 0.018),
        "seams": beat_tics([2 * BEAT, 6 * BEAT], {"scale": (1.08, 1.08, 1.08)}, fall=6 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 3.5, 0.07),
        "seams": [(0, {"scale": (1.03, 0.97, 1.03)}), (MOVE / 2, {"scale": (0.97, 1.04, 0.97)}),
                  (MOVE, {"scale": (1.03, 0.97, 1.03)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.12, 0.88, 1.12), shudder=3.2),
        "seams": [(0, {}), (windup * 0.45, {"scale": (1.03, 1.03, 1.03)}),
                  (windup - 2 * F, {"scale": (1.06, 1.06, 1.06)}), (windup, {"scale": (1.06, 1.06, 1.06)})],
    })
    rig.clip("attack", attack, {
        "body": strike(attack, (1.16, 0.86, 1.16), settle={"scale": (0.95, 1.06, 0.95)}),
        "seams": [(0, {"scale": (1.07, 1.07, 1.07)}), (4 * F, {"scale": (0.98, 0.98, 0.98)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.10, 0.86, 1.10), (0.96, 1.06, 0.96)),
        "seams": [(0, {}), (2 * F, {"scale": 1.04}), (6 * F, {"scale": 0.98}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (3 * F, {"loc": (0, -0.26, 0), "scale": (1.30, 0.56, 1.30)}),
                 (0.18, {"loc": (0, 0.06, 0), "scale": (0.94, 1.10, 0.94)}),
                 (0.34, {"loc": (0, -0.30, 0), "scale": (1.18, 0.70, 1.18)}),
                 (DEATH, {"loc": (0, -0.32, 0), "scale": (1.16, 0.72, 1.16)})],
        "seams": [(0, {}), (3 * F, {"scale": (1.05, 0.98, 1.05)}),
                  (DEATH, {"scale": (1.04, 0.98, 1.04)})],
    })
    return rig


def swarm_remnant(root):
    windup = snap(const("swarm", "LOCK_WARN"))
    attack = snap(min(const("swarm", "DIVE_TIME"), ATTACK_CAP))
    rig = Rig(root, "SwarmRemnantMotion", [
        ("body", (0, 0.0, 0), None),
        ("seam", (0, 0.14, 0.1), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": [(0, {}), (2 * BEAT, {"loc": (0, 0.08, 0), "rot": (2, 0, 3)}), (4 * BEAT, {}),
                 (6 * BEAT, {"loc": (0, 0.08, 0), "rot": (-2, 0, -3)}), (BAR2, {})],
        "seam": beat_tics([1 * BEAT, 3 * BEAT, 5 * BEAT, 7 * BEAT], {"scale": (1.08, 1.15, 1.08)}, fall=4 * F),
    })
    rig.clip("move", MOVE, {
        "body": [(0, {"rot": (-10, 0, 3)}), (MOVE / 2, {"loc": (0, 0.05, 0), "rot": (-12, 0, -3)}),
                 (MOVE, {"rot": (-10, 0, 3)})],
        "seam": [(0, {"scale": (0.96, 1.0, 1.08)}), (MOVE / 2, {"scale": (1.0, 1.0, 1.12)}),
                 (MOVE, {"scale": (0.96, 1.0, 1.08)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.08, 0.90, 0.90), shudder_axis=2, shudder=3.0, lean=(14, 0, 0)),
        "seam": merge([(0, {}), (windup * 0.45, {"scale": (1.12, 1.2, 1.12)})],
                      shake(windup * 0.5, windup - 3 * F, 4.0, period=2 * F, axis=2,
                            base={"scale": (1.20, 1.30, 1.20)}),
                      [(windup - 3 * F, {"scale": (1.26, 1.38, 1.26)}), (windup, {"scale": (1.26, 1.38, 1.26)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"rot": (-18, 0, 0), "scale": (0.86, 0.92, 1.26)}),
                 (4 * F, {"rot": (-14, 0, 0), "scale": (0.92, 0.96, 1.16)}),
                 (attack * 0.72, {"rot": (-4, 0, 0)}), (attack, {})],
        "seam": [(0, {"scale": (0.88, 1.1, 1.32)}), (4 * F, {"scale": (0.96, 1.0, 1.12)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": [(0, {}), (2 * F, {"rot": (0, 0, 18), "loc": (0, -0.08, 0)}), (7 * F, {"rot": (0, 0, -8)}), (HIT, {})],
        "seam": [(0, {}), (2 * F, {"scale": 0.82}), (7 * F, {"scale": 1.10}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.18, 0), "rot": (14, 0, 26)}),
                 (0.32, {"loc": (0, -0.42, 0), "rot": (28, 18, 52)}),
                 (DEATH, {"loc": (0, -0.52, 0), "rot": (34, 24, 62)})],
        "seam": [(0, {}), (4 * F, {"scale": 1.25}), (DEATH, {"scale": 0.4})],
    })
    return rig


def vault(root):
    windup = snap(0.6)
    attack = snap(ATTACK_CAP)
    rig = Rig(root, "VaultMotion", [
        ("body", (0, -1.27, 0), None),
        ("plating", (0, 0.0, 0), "body"),
        ("lamp", (0, 3.30, 0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": beat_tics([2 * BEAT, 6 * BEAT], {"scale": (1.015, 0.985, 1.015)}, rise=2 * F, fall=5 * F),
        "plating": beat_tics([2 * BEAT, 6 * BEAT], {"scale": (1.025, 1.0, 1.025)}, rise=2 * F, fall=6 * F),
        "lamp": beat_tics([1 * BEAT, 3 * BEAT, 5 * BEAT, 7 * BEAT],
                          {"scale": 1.05}, rise=2 * F, fall=5 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 1.2, 0.02),
        "plating": [(0, {"scale": (1.02, 0.99, 1.02)}), (MOVE / 2, {"scale": (0.99, 1.01, 0.99)}),
                    (MOVE, {"scale": (1.02, 0.99, 1.02)})],
        "lamp": [(0, {"rot": (0, 0, 3)}), (MOVE / 2, {"rot": (0, 0, -3)}), (MOVE, {"rot": (0, 0, 3)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.06, 0.93, 1.06), shudder=1.2),
        "plating": [(0, {}), (windup * 0.5, {"scale": (0.95, 1.02, 0.95)}),
                    (windup - 3 * F, {"scale": (0.92, 1.04, 0.92)}), (windup, {"scale": (0.92, 1.04, 0.92)})],
        "lamp": merge([(0, {}), (windup * 0.45, {"scale": 0.94})],
                      shake(windup * 0.5, windup - 3 * F, 4.0, period=2 * F, axis=2,
                            base={"scale": 0.92}),
                      [(windup - 3 * F, {"scale": 0.90}), (windup, {"scale": 0.90})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, 0.10, 0), "scale": (0.96, 1.06, 0.96)}),
                 (4 * F, {"scale": (1.02, 0.98, 1.02)}), (attack, {})],
        "plating": [(0, {"scale": (1.10, 0.94, 1.10)}), (5 * F, {"scale": (0.98, 1.02, 0.98)}), (attack, {})],
        "lamp": [(0, {"scale": 1.08}), (4 * F, {"scale": 0.96}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.05, 0.93, 1.05), (0.98, 1.03, 0.98), drop=-0.03),
        "plating": merge([(0, {})], shake(F, 0.20, 4, period=2 * F, axis=1, decay=0.72), [(HIT, {})]),
        "lamp": merge([(0, {})], shake(F, 0.24, 10, period=2 * F, axis=2, decay=0.74), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.14, 0), "scale": (1.08, 0.86, 1.08)}),
                 (DEATH, {"loc": (0, -0.20, 0), "rot": (0, 0, 7), "scale": (1.06, 0.88, 1.06)})],
        "plating": [(0, {}), (4 * F, {"scale": (1.12, 0.94, 1.12), "rot": (0, 6, -3)}),
                    (DEATH, {"scale": (1.14, 0.92, 1.14), "rot": (0, 8, -5)})],
        "lamp": merge([(0, {}), (4 * F, {"scale": 0.94, "rot": (0, 0, -10)})],
                      shake(6 * F, DEATH - F, 10, period=2 * F, axis=2,
                            base={"scale": 0.90, "rot": (0, 0, -12)}, decay=0.74),
                      [(DEATH, {"scale": 0.90, "rot": (0, 0, -12)})]),
    })
    return rig


KINDS = {
    "dispatcher": dispatcher,
    "foreman": foreman,
    "linker": linker,
    "miniboss": miniboss,
    "reactor": reactor,
    "splitter": splitter,
    "swarm_remnant": swarm_remnant,
    "vault": vault,
}

# Mesh names in assets/models/world_one/enemy_<kind>.glb driven by each bone, for pose-sheet preview.
SHEET_PARTS = {
    "dispatcher": {"body": ["DispatcherBody", "DispatcherSignal"], "radar": ["DispatcherRadar"]},
    "foreman": {"body": ["ForemanBody", "ForemanSignal"], "hand": ["ForemanHand"]},
    "linker": {"body": ["LinkerBody"], "cable": ["LinkerCable"], "dish": ["LinkerDish"]},
    "miniboss": {"hull": ["MinibossHull"], "armour": ["MinibossArmour"], "core": ["MinibossCore"]},
    "reactor": {"body": ["ReactorBody"], "stack": ["ReactorStack"]},
    "splitter": {"body": ["SplitterBody"], "seams": ["SplitterSeams"]},
    "swarm_remnant": {"body": ["RemnantBody"], "seam": ["RemnantSeam"]},
    "vault": {"body": ["VaultBody"], "plating": ["VaultPlating"], "lamp": ["VaultLamp"]},
}

SHEET_CAM = {
    "dispatcher": {"floor": -1.5, "focus": (0, 0, 0.7), "scale": 8.0, "yaw": -38},
    "foreman": {"floor": -2.0, "focus": (0, 0, 1.8), "scale": 9.2, "yaw": -35},
    "linker": {"floor": -1.1, "focus": (1.4, 0, 0.8), "scale": 7.8, "yaw": -32},
    "miniboss": {"floor": -3.45, "focus": (0, 0, 0.8), "scale": 10.5, "yaw": -35},
    "reactor": {"floor": -1.2, "focus": (0, 0, 0.2), "scale": 4.4, "yaw": -35},
    "splitter": {"floor": -1.35, "focus": (0, 0, 0.2), "scale": 4.8, "yaw": -35},
    "swarm_remnant": {"floor": -0.35, "focus": (0, 0, 0.05), "scale": 2.4, "yaw": -35},
    "vault": {"floor": -1.27, "focus": (0, 0, 1.1), "scale": 6.8, "yaw": -35},
}


def export(rig, path):
    """Writes the clips-only GLB (bones and animations, no mesh) byte-identically on rerun
    and returns {clip: seconds} as the file holds them."""
    assert sorted(rig.clips) == sorted(CLIPS), sorted(rig.clips)
    rig.stop()
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 1, frame(max(rig.clips.values()))
    bpy.context.view_layer.update()
    for o in scene.objects:
        o.select_set(False)
    for o in common.tree(rig.root):
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig.arm
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="scrapkeep-sfm-") as scratch:
        packed = os.path.join(scratch, os.path.basename(path))
        bpy.ops.export_scene.gltf(
            filepath=packed, export_format="GLB", use_selection=True,
            export_animations=True, export_animation_mode="ACTIONS", export_anim_slide_to_zero=True,
            export_frame_range=False, export_force_sampling=True, export_def_bones=False,
            export_skins=True, export_yup=True, export_materials="NONE", export_extras=False,
            export_cameras=False, export_lights=False)
        data = open(packed, "rb").read()
    with open(path, "wb") as fh:
        fh.write(data)
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    assert not doc.get("meshes"), "a clips file carries no mesh"
    lengths = {}
    for anim in doc["animations"]:
        times = [doc["accessors"][s["input"]]["max"][0] for s in anim["samplers"]]
        lengths[anim["name"]] = round(max(times), 4)
    for name, seconds in rig.clips.items():
        assert abs(lengths[name] - seconds) <= 0.5 / FPS, (name, lengths[name], seconds)
    print("CLIPS EXPORTED", os.path.basename(path), json.dumps(lengths, sort_keys=True))
    return lengths


def render_sheet(kind, rig, outdir):
    """Imports enemy_<kind>.glb, drives its meshes via the rig bones at 6 key poses,
    and stitches a 3x2 pose contact sheet PNG (<outdir>/<kind>_sheet.png)."""
    import kill_first_preview as kp

    glb = os.path.join(MODELS, "enemy_%s.glb" % kind)
    assert os.path.exists(glb), glb
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=glb)
    imported = [o for o in bpy.data.objects if o not in before]
    meshes = {o.name: o for o in imported if o.type == "MESH"}
    # Disconnect imported armature modifiers so bone-driven transforms move the meshes cleanly.
    for o in meshes.values():
        for mod in list(o.modifiers):
            if mod.type == "ARMATURE":
                o.modifiers.remove(mod)
    rest_world = {name: o.matrix_world.copy() for name, o in meshes.items()}
    rig.stop()
    bpy.context.view_layer.update()
    bone_rest = {pb.name: (rig.arm.matrix_world @ pb.matrix).copy() for pb in rig.arm.pose.bones}

    cfg = SHEET_CAM[kind]
    scene, cam = kp._scene(cfg["floor"])
    tile = 320
    scene.render.resolution_x = tile
    scene.render.resolution_y = tile
    scene.cycles.samples = 12
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = cfg["scale"]
    focus = Vector(cfg["focus"])
    a = math.radians(cfg["yaw"])
    cam.location = focus + Vector((math.sin(a) * 14, math.cos(a) * 14, 3.8))
    common._look(cam, focus)

    w = rig.clips["windup"]
    shots = [
        (None, 0.0, "rest"),
        ("idle", 2 * BEAT, "idle"),
        ("windup", max(0.0, w - 2 * F), "windup_peak"),
        ("attack", 2 * F, "attack_snap"),
        ("hit", 2 * F, "hit_flinch"),
        ("death", DEATH - F, "death_end"),
    ]
    os.makedirs(outdir, exist_ok=True)
    tile_paths = []
    mapping = SHEET_PARTS[kind]
    for i, (clip_name, sec, label) in enumerate(shots):
        if clip_name is None:
            rig.stop()
        else:
            rig.evaluate(clip_name, sec)
        bpy.context.view_layer.update()
        deltas = {pb.name: (rig.arm.matrix_world @ pb.matrix) @ bone_rest[pb.name].inverted()
                  for pb in rig.arm.pose.bones}
        for bone_name, part_names in mapping.items():
            d = deltas[bone_name]
            for pname in part_names:
                if pname in meshes:
                    meshes[pname].matrix_world = d @ rest_world[pname]
        bpy.context.view_layer.update()
        p = os.path.join(outdir, "%s_%02d_%s.png" % (kind, i, label))
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tile_paths.append(p)
    rig.stop()

    # Stitch 3x2 sheet using Blender's built-in image API (zero external deps).
    cols, rows = 3, 2
    sheet_w, sheet_h = cols * tile, rows * tile
    sheet_img = bpy.data.images.new(kind + "_sheet", width=sheet_w, height=sheet_h, alpha=False)
    buf = [0.12] * (sheet_w * sheet_h * 4)
    for idx, p in enumerate(tile_paths):
        im = bpy.data.images.load(p)
        px = list(im.pixels)
        c = idx % cols
        r = (rows - 1) - (idx // cols)
        for y in range(tile):
            src_off = y * tile * 4
            dst_off = ((r * tile + y) * sheet_w + c * tile) * 4
            buf[dst_off:dst_off + tile * 4] = px[src_off:src_off + tile * 4]
        bpy.data.images.remove(im)
        os.remove(p)
    sheet_img.pixels[:] = buf
    out_sheet = os.path.join(outdir, "%s_sheet.png" % kind)
    sheet_img.filepath_raw = out_sheet
    sheet_img.file_format = "PNG"
    sheet_img.save()
    bpy.data.images.remove(sheet_img)
    print("POSE SHEET", os.path.basename(out_sheet))


def build(kind, sheet=None):
    common.reset()
    root = common.empty(kind.title().replace("_", "") + "Clips")
    rig = KINDS[kind](root)
    lengths = export(rig, os.path.join(OUT, "%s_clips.glb" % kind))
    if sheet:
        render_sheet(kind, rig, sheet)
    return lengths


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    kinds = [argv[argv.index("--kind") + 1]] if "--kind" in argv else list(KINDS)
    sheet = argv[argv.index("--sheet") + 1] if "--sheet" in argv else None
    report = {kind: build(kind, sheet) for kind in kinds}
    print("SPECIALS FIELD MOTION", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
