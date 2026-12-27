"""Clips for the Dig (World 2) field crew: idle, move, windup, attack, hit and death per kind.

One clips-only GLB per kind (assets/models/world_two/clips/<kind>_clips.glb): a motion
skeleton whose bones stand on the parts the body recipe already exports, keyed with the
kill-first kit (kill_first_rig.Rig, so bone axes are Godot axes and `rot` is pitch, yaw, roll
in degrees about the bone head). No mesh is touched or re-exported: the body GLBs, their
draws and their byte checks stay as they are. src/presentation/enemy_clips.gd plays the
bones onto the body parts through joint nodes.

Timing. The wind-up and attack lengths are read directly from src/combat/<kind>.gd, not
hardcoded, so tuning edits stay in sync within one 30 fps frame:

  windup  the attack's lead: anticipation growing to a held squash on the release frame
  attack  the strike's live time (capped at ATTACK_CAP): the snap and follow-through
  idle    two bars at 129 BPM (3.72 s), looping, beat-keyed tics so a pack reads alive
  move    one beat (0.465 s), looping, sampled by distance travelled
  hit     0.3 s flinch: squash on frame two, overshoot, settle
  death   0.5 s downed-machine gag, played straight, before the break-up scatters it

Tone (TONE-BIBLE.md): machines are workers, so motion is holds, snaps and overshoot; crisp
bevels never bend. Each death ends on one dry mechanical gag (nose-down stalled shovel,
unscrewing drill bit + flopped rear plate, wilted floodlight booms, jammed spring jaws,
kicked-out screw-jack prop), never a cheer.

  blender -b --factory-startup --python-exit-code 1 -P dig_field_motion.py -- [--kind burrower] [--sheet dir]

Procedural in this repository; no external rigs, clips or motion data.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, os.path.join(HERE, "..", "world_one"))
sys.path.insert(0, HERE)
import common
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
    throb,
    timings_for,
)
from kill_first_rig import BAR2, BEAT, FPS, Rig, frame, hold, merge, shake

OUT = os.path.join(common.MODELS, "world_two", "clips")
BODY_DIR = os.path.join(common.MODELS, "world_two")


def windup_build(length, squash, shudder_axis=2, shudder=2.0, lean=None):
    return fmc.windup_build(length, squash, shudder_axis=shudder_axis, shudder=shudder, lean=lean, decay=1.12)


def burrower(root):
    windup, attack = timings_for("burrower")
    rig = Rig(root, "BurrowerMotion", [
        ("body", (0, -1.1, 0), None),
    ])
    rig.clip("idle", BAR2, {
        "body": merge(throb(BAR2, 0.012)[:-1],
                      [(3 * BEAT, {}), (3 * BEAT + 2 * F, {"rot": (-5, 0, 0)}), (3 * BEAT + 8 * F, {}),
                       (7 * BEAT, {}), (7 * BEAT + 2 * F, {"rot": (-5, 0, 0)}), (7 * BEAT + 8 * F, {}),
                       (BAR2, {})]),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 3.5, 0.06, roll=2.5),
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.08, 0.88, 1.08), shudder=2.2, lean=(-10, 0, 0)),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, 0.22, 0), "rot": (14, 0, 0), "scale": (0.88, 1.22, 0.92)}),
                 (3 * F, {"loc": (0, 0.24, 0), "rot": (12, 0, 0), "scale": (0.90, 1.18, 0.94)}),
                 (attack * 0.55, {"loc": (0, 0.06, 0), "rot": (4, 0, 0), "scale": (1.04, 0.95, 1.04)}),
                 (attack, {})],
    })
    rig.clip("hit", HIT, {"body": flinch()})
    # Dry gag: shovel nose pitches hard into the dirt, rear tail tips up with one stalled engine cough.
    rig.clip("death", DEATH, {
        "body": merge([(0, {}), (4 * F, {"loc": (0, -0.14, 0), "rot": (22, 0, 0), "scale": (1.1, 0.84, 1.1)})],
                      shake(6 * F, DEATH - 2 * F, 5, period=2 * F, axis=2,
                            base={"loc": (0, -0.18, 0), "rot": (25, 0, 8), "scale": (1.08, 0.86, 1.08)}, decay=0.72),
                      [(DEATH, {"loc": (0, -0.18, 0), "rot": (24, 0, 10), "scale": (1.08, 0.86, 1.08)})]),
    })
    return rig


def drill_crew(root):
    windup, attack = timings_for("drill_crew")
    rig = Rig(root, "DrillCrewMotion", [
        ("body", (0, -1.1, 0), None),
        ("bit", (0, 0.5, 2.4), "body"),
        ("plate", (0, 0.6, -1.0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": throb(BAR2, 0.01),
        "bit": beat_tics([2 * BEAT, 6 * BEAT], {"rot": (0, 0, 14)}, fall=6 * F),
        "plate": beat_tics([4 * BEAT], {"rot": (-4, 0, 0)}, fall=5 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.0, 0.04),
        "bit": [(0, {"loc": (0, 0, 0.04)}), (MOVE / 2, {"loc": (0, 0, -0.04)}), (MOVE, {"loc": (0, 0, 0.04)})],
        "plate": [(0, {}), (MOVE / 4, {"loc": (0, 0.03, 0)}), (MOVE / 2, {}),
                  (3 * MOVE / 4, {"loc": (0, 0.03, 0)}), (MOVE, {})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.07, 0.91, 1.07), shudder=1.6, lean=(-5, 0, 0)),
        "bit": merge([(0, {}), (windup * 0.4, {"loc": (0, 0, -0.12)})],
                     shake(windup * 0.4 + F, windup - 3 * F, 10, period=F, axis=2,
                           base={"loc": (0, 0, -0.18), "scale": (1.05, 1.05, 0.94)}),
                     [(windup - 3 * F, {"loc": (0, 0, -0.20), "scale": (1.06, 1.06, 0.92)}),
                      (windup, {"loc": (0, 0, -0.20), "scale": (1.06, 1.06, 0.92)})]),
        "plate": [(0, {}), (windup * 0.5, {"loc": (0, -0.03, 0.04)}),
                  (windup - 3 * F, {"loc": (0, -0.04, 0.06), "rot": (5, 0, 0)}),
                  (windup, {"loc": (0, -0.04, 0.06), "rot": (5, 0, 0)})],
    })
    rig.clip("attack", attack, {
        "body": [(0, {"rot": (7, 0, 0), "scale": (0.94, 0.95, 1.12)}),
                 (2 * F, {"rot": (5, 0, 0), "scale": (0.96, 0.97, 1.08)}),
                 (4 * F, {"rot": (2, 0, 0)}), (attack, {})],
        "bit": [(0, {"loc": (0, 0, 0.35), "rot": (0, 0, 90), "scale": (0.94, 0.94, 1.15)}),
                (3 * F, {"loc": (0, 0, 0.20), "rot": (0, 0, 45), "scale": (0.97, 0.97, 1.06)}),
                (attack, {})],
        "plate": [(0, {"rot": (-8, 0, 0), "loc": (0, 0.02, -0.06)}),
                  (3 * F, {"rot": (-3, 0, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.05, 0.92, 1.05), (0.98, 1.03, 0.98)),
        "plate": [(0, {}), (2 * F, {"rot": (-8, 0, 0)}), (6 * F, {"rot": (3, 0, 0)}), (HIT, {})],
    })
    # Dry gag: chassis slumps forward, drill bit spins down with a final wobble, rear armor plate unlatches & flops flat.
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.14, 0), "rot": (8, 0, -4), "scale": (1.08, 0.86, 1.08)}),
                 (DEATH, {"loc": (0, -0.16, 0), "rot": (10, 0, -6), "scale": (1.06, 0.88, 1.06)})],
        "bit": merge([(0, {}), (4 * F, {"loc": (0, -0.08, 0.12), "rot": (6, 0, 120)})],
                     shake(6 * F, DEATH - F, 14, period=2 * F, axis=2,
                           base={"loc": (0, -0.12, 0.16), "rot": (10, 0, 180)}, decay=0.7),
                     [(DEATH, {"loc": (0, -0.12, 0.16), "rot": (10, 0, 180)})]),
        "plate": [(0, {}), (4 * F, {"rot": (-18, 0, 4), "loc": (0, -0.10, -0.08)}),
                  (0.32, {"rot": (-42, 0, 6), "loc": (0, -0.24, -0.18)}),
                  (DEATH, {"rot": (-38, 0, 6), "loc": (0, -0.25, -0.20)})],
    })
    return rig


def lamp_swarm(root):
    windup, attack = timings_for("lamp_swarm")
    rig = Rig(root, "LampSwarmMotion", [
        ("body", (0, -1.1, 0), None),
        ("rig", (0, 1.6, 0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": merge(throb(BAR2, 0.01)[:-1],
                      [(0, {}), (2 * BEAT, {"rot": (0, 0, 1.6)}), (4 * BEAT, {}),
                       (6 * BEAT, {"rot": (0, 0, -1.6)}), (BAR2, {})]),
        "rig": [(0, {}), (2 * BEAT, {}), (2 * BEAT + 3 * F, {"rot": (0, 8, 0)}), (2 * BEAT + 10 * F, {}),
                (6 * BEAT, {}), (6 * BEAT + 3 * F, {"rot": (0, -8, 0)}), (6 * BEAT + 10 * F, {}),
                (BAR2, {})],
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 2.5, 0.05),
        "rig": [(0, {"rot": (-3, 0, 0)}), (MOVE / 2, {"loc": (0, 0.04, 0), "rot": (-1, 0, 0)}),
                (MOVE, {"rot": (-3, 0, 0)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.06, 0.91, 1.06), shudder=1.6, lean=(-5, 0, 0)),
        "rig": merge([(0, {}), (windup * 0.45, {"loc": (0, 0.03, 0), "scale": (1.03, 1.02, 1.03)})],
                     shake(windup * 0.45 + F, windup - 3 * F, 3, period=F, axis=1,
                           base={"loc": (0, 0.05, 0), "scale": (1.05, 1.03, 1.05)}),
                     [(windup - 3 * F, {"loc": (0, 0.06, 0), "scale": (1.06, 1.04, 1.06)}),
                      (windup, {"loc": (0, 0.06, 0), "scale": (1.06, 1.04, 1.06)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"rot": (6, 0, 0), "scale": (0.94, 1.09, 0.94)}),
                 (3 * F, {"rot": (4, 0, 0), "scale": (0.97, 1.05, 0.97)}),
                 (attack * 0.65, {"rot": (1, 0, 0)}), (attack, {})],
        "rig": [(0, {"loc": (0, 0.07, 0), "scale": (1.08, 0.95, 1.08)}),
                (4 * F, {"loc": (0, 0.04, 0), "scale": (1.04, 0.98, 1.04)}),
                (attack * 0.7, {"loc": (0, 0.01, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch(),
        "rig": merge([(0, {})], shake(F, 0.24, 6, period=2 * F, axis=2, decay=0.7), [(HIT, {})]),
    })
    # Dry gag: generator shorts out — body slumps sideways on its base while floodlights sag with one final buzz.
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.10, 0), "rot": (4, 0, 14), "scale": (1.08, 0.86, 1.08)}),
                 (DEATH, {"loc": (0, -0.14, 0), "rot": (6, 0, 20), "scale": (1.06, 0.88, 1.06)})],
        "rig": merge([(0, {}), (5 * F, {"loc": (0, -0.05, 0), "rot": (10, 0, -8)})],
                     shake(7 * F, DEATH - F, 6, period=2 * F, axis=2,
                           base={"loc": (0, -0.06, 0), "rot": (12, 0, -10)}, decay=0.72),
                     [(DEATH, {"loc": (0, -0.06, 0), "rot": (12, 0, -10)})]),
    })
    return rig


def pit_jaw(root):
    windup, attack = timings_for("pit_jaw")
    rig = Rig(root, "PitJawMotion", [
        ("frame", (0, -1.1, 0), None),
        ("jaw_a", (0, -1.04, 0), "frame"),
        ("jaw_b", (0, -1.04, 0), "frame"),
    ])
    rig.clip("idle", BAR2, {
        "frame": throb(BAR2, 0.008),
        "jaw_a": beat_tics([3 * BEAT, 7 * BEAT], {"rot": (-6, 0, 0)}, fall=4 * F),
        "jaw_b": beat_tics([3 * BEAT, 7 * BEAT], {"rot": (6, 0, 0)}, fall=4 * F),
    })
    rig.clip("move", MOVE, {
        "frame": gait(MOVE, 1.5, 0.03),
        "jaw_a": [(0, {"rot": (-3, 0, 0)}), (MOVE / 2, {"rot": (0, 0, 0)}), (MOVE, {"rot": (-3, 0, 0)})],
        "jaw_b": [(0, {"rot": (3, 0, 0)}), (MOVE / 2, {"rot": (0, 0, 0)}), (MOVE, {"rot": (3, 0, 0)})],
    })
    rig.clip("windup", windup, {
        "frame": windup_build(windup, (1.06, 0.92, 1.06), shudder=1.2),
        "jaw_a": merge([(0, {}), (windup * 0.4, {"rot": (-7, 0, 0)})],
                       shake(windup * 0.4 + F, windup - 3 * F, 3.0, period=2 * F, axis=0,
                             base={"rot": (-11, 0, 0)}),
                       [(windup - 3 * F, {"rot": (-14, 0, 0)}), (windup, {"rot": (-14, 0, 0)})]),
        "jaw_b": merge([(0, {}), (windup * 0.4, {"rot": (7, 0, 0)})],
                       shake(windup * 0.4 + F, windup - 3 * F, 3.0, period=2 * F, axis=0,
                             base={"rot": (11, 0, 0)}),
                       [(windup - 3 * F, {"rot": (14, 0, 0)}), (windup, {"rot": (14, 0, 0)})]),
    })
    rig.clip("attack", attack, {
        "frame": [(0, {"loc": (0, -0.05, 0), "scale": (1.06, 0.90, 1.06)}),
                  (3 * F, {"scale": (0.98, 1.04, 0.98)}),
                  (attack * 0.6, {"scale": (1.01, 0.99, 1.01)}), (attack, {})],
        "jaw_a": [(0, {"rot": (-88, 0, 0)}), (2 * F, {"rot": (-90, 0, 0)}),
                  (attack * 0.6, {"rot": (-86, 0, 0)}), (attack, {})],
        "jaw_b": [(0, {"rot": (88, 0, 0)}), (2 * F, {"rot": (90, 0, 0)}),
                  (attack * 0.6, {"rot": (86, 0, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "frame": flinch((1.05, 0.92, 1.05), (0.98, 1.03, 0.98), drop=-0.02),
        "jaw_a": merge([(0, {})], shake(F, 0.24, 10, period=2 * F, axis=0, decay=0.7), [(HIT, {})]),
        "jaw_b": merge([(0, {})], shake(F, 0.24, 10, period=2 * F, axis=0, decay=0.7), [(HIT, {})]),
    })
    # Dry gag: spring snaps unevenly — jaw_a jams half-shut with a metallic boing, jaw_b misfires crooked.
    rig.clip("death", DEATH, {
        "frame": [(0, {}), (4 * F, {"scale": (1.04, 0.90, 1.04)}),
                  (DEATH, {"scale": (1.03, 0.92, 1.03)})],
        "jaw_a": merge([(0, {}), (4 * F, {"rot": (-58, 0, 6)})],
                       shake(6 * F, DEATH - F, 14, period=2 * F, axis=0,
                             base={"rot": (-52, 0, 6)}, decay=0.72),
                       [(DEATH, {"rot": (-52, 0, 6)})]),
        "jaw_b": [(0, {}), (5 * F, {"rot": (26, 0, -4)}), (0.34, {"rot": (20, 0, -4)}),
                  (DEATH, {"rot": (22, 0, -4)})],
    })
    return rig


def prop_crew(root):
    windup, attack = timings_for("prop_crew")
    rig = Rig(root, "PropCrewMotion", [
        ("body", (0, -1.1, 0), None),
        ("shore", (0.75, -1.1, 0.35), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": merge(throb(BAR2, 0.008)[:-1],
                      [(0, {}), (2 * BEAT, {"rot": (0, 0, 1.4)}), (4 * BEAT, {}),
                       (6 * BEAT, {"rot": (0, 0, -1.4)}), (BAR2, {})]),
        "shore": beat_tics([2 * BEAT, 6 * BEAT], {"rot": (0, 12, 0)}, fall=5 * F),
    })
    rig.clip("move", MOVE, {
        "body": gait(MOVE, 1.8, 0.04),
        "shore": [(0, {"rot": (3, 0, 0)}), (MOVE / 2, {"loc": (0, 0.05, 0), "rot": (-2, 0, 0)}),
                  (MOVE, {"rot": (3, 0, 0)})],
    })
    rig.clip("windup", windup, {
        "body": windup_build(windup, (1.06, 0.91, 1.06), shudder=1.5, lean=(-4, 0, 0)),
        "shore": merge([(0, {}), (windup * 0.45, {"scale": (1.03, 0.96, 1.03)})],
                       shake(windup * 0.45 + F, windup - 3 * F, 3.0, period=2 * F, axis=0,
                             base={"scale": (1.05, 0.94, 1.05)}),
                       [(windup - 3 * F, {"scale": (1.06, 0.93, 1.06)}),
                        (windup, {"scale": (1.06, 0.93, 1.06)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, -0.14, 0), "scale": (1.10, 0.86, 1.10)}),
                 (3 * F, {"scale": (0.97, 1.04, 0.97)}),
                 (attack * 0.7, {"scale": (1.01, 0.99, 1.01)}), (attack, {})],
        "shore": [(0, {"loc": (0, -0.06, 0), "scale": (1.14, 0.84, 1.14)}),
                  (3 * F, {"scale": (0.96, 1.06, 0.96)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": flinch((1.05, 0.92, 1.05), (0.98, 1.03, 0.98)),
        "shore": [(0, {}), (2 * F, {"rot": (8, 0, -6)}), (6 * F, {"rot": (-3, 0, 2)}), (HIT, {})],
    })
    # Dry gag: screw-jack prop kicks out at its foot (-70 deg) with a clatter bounce while crew slumps sideways.
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.04, 0), "rot": (2, 0, -4), "scale": (1.06, 0.90, 1.06)}),
                 (DEATH, {"loc": (0, -0.05, 0), "rot": (3, 0, -5), "scale": (1.05, 0.91, 1.05)})],
        "shore": merge([(0, {}), (5 * F, {"rot": (-74, 0, 8)})],
                       shake(7 * F, DEATH - F, 8, period=2 * F, axis=0,
                             base={"rot": (-70, 0, 10)}, decay=0.68),
                       [(DEATH, {"rot": (-70, 0, 10)})]),
    })
    return rig


KINDS = {
    "burrower": burrower,
    "drill_crew": drill_crew,
    "lamp_swarm": lamp_swarm,
    "pit_jaw": pit_jaw,
    "prop_crew": prop_crew,
}

# Part names in enemy_<kind>.glb driven by each bone (for pose contact sheets).
SHEET_PARTS = {
    "burrower": {"body": ["BurrowBody"]},
    "drill_crew": {"body": ["DrillCrewBody"], "bit": ["DrillBit"], "plate": ["DrillPlate"]},
    "lamp_swarm": {"body": ["LampCrewBody"], "rig": ["LampRig"]},
    "pit_jaw": {"frame": ["PitJawFrame"], "jaw_a": ["PitJawA"], "jaw_b": ["PitJawB"]},
    "prop_crew": {"body": ["PropCrewBody"], "shore": ["PropShore"]},
}

SHEET_CAM = {
    "burrower": {"focus": (0, 0, -0.1), "scale": 4.2, "yaw": -35},
    "drill_crew": {"focus": (0, -0.7, 0.2), "scale": 6.4, "yaw": -42},
    "lamp_swarm": {"focus": (0, 0, 0.6), "scale": 6.0, "yaw": -35},
    "pit_jaw": {"focus": (0, 0.4, -0.4), "scale": 7.6, "yaw": -35},
    "prop_crew": {"focus": (0, 0.8, 1.1), "scale": 8.6, "yaw": -35},
}


def export(rig, path):
    return fmc.export_clips(
        rig,
        path,
        prefix="scrapkeep-w2fm-",
        require_one_skin=True,
        max_bytes=64 * 1024,
        log_bytes=True,
    )


def _render_sheet(kind, rig, outdir):
    """Imports enemy_<kind>.glb, applies 6 representative clip poses through bone deltas
    matching enemy_clips.gd, renders Cycles stills, and stitches a 3x2 contact sheet."""
    import world_preview
    body_path = os.path.join(BODY_DIR, "enemy_%s.glb" % kind)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=body_path)
    imported = [o for o in bpy.data.objects if o not in before]
    by_name = {o.name: o for o in imported}
    # Hide BurrowMarker in burrower sheet so the hull poses read clearly.
    if "BurrowMarker" in by_name:
        by_name["BurrowMarker"].hide_render = True
    parts = {}
    for bone_name, obj_names in SHEET_PARTS[kind].items():
        for obj_name in obj_names:
            obj = by_name[obj_name]
            parts[obj] = (bone_name, obj.matrix_world.copy())
    bpy.context.view_layer.update()
    rest_global = {pb.name: (rig.arm.matrix_world @ pb.matrix).copy() for pb in rig.arm.pose.bones}

    scene, cam = world_preview._scene(-1.1, "dig")
    scene.cycles.samples = 12
    scene.render.resolution_x = 420
    scene.render.resolution_y = 420
    cam.data.type = "ORTHO"
    cfg = SHEET_CAM[kind]
    cam.data.ortho_scale = cfg["scale"]
    focus = Vector(cfg["focus"])
    a = math.radians(cfg["yaw"])
    cam.location = focus + Vector((math.sin(a) * 14, -math.cos(a) * 14, 4.5))
    common._look(cam, focus)

    shots = [
        ("rest", None, 0.0),
        ("idle", "idle", 2 * BEAT + 2 * F),
        ("move", "move", 0.0),
        ("windup", "windup", rig.clips["windup"]),
        ("attack", "attack", 0.0),
        ("death", "death", rig.clips["death"]),
    ]
    os.makedirs(outdir, exist_ok=True)
    tile_paths = []
    for i, (label, clip_name, t) in enumerate(shots):
        if clip_name is None:
            rig.stop()
        else:
            rig.evaluate(clip_name, t)
        bpy.context.view_layer.update()
        deltas = {}
        for pb in rig.arm.pose.bones:
            cur = rig.arm.matrix_world @ pb.matrix
            deltas[pb.name] = cur @ rest_global[pb.name].inverted()
        for obj, (bone_name, rest_mw) in parts.items():
            obj.matrix_world = deltas[bone_name] @ rest_mw
        bpy.context.view_layer.update()
        tile_path = os.path.join(outdir, "%s_%02d_%s.png" % (kind, i, label))
        scene.render.filepath = tile_path
        bpy.ops.render.render(write_still=True)
        tile_paths.append(tile_path)
    rig.stop()
    for obj, (_, rest_mw) in parts.items():
        obj.matrix_world = rest_mw
    out_path = fmc.stitch_sheet(
        tile_paths,
        os.path.join(outdir, "%s_sheet.png" % kind),
        name=kind + "_sheet",
        tile_w=420,
        tile_h=420,
        alpha=True,
        bg=0.0,
    )
    print("CONTACT SHEET", out_path)


def build(kind, sheet=None):
    common.reset()
    root = common.empty(kind.title().replace("_", "") + "Clips")
    rig = KINDS[kind](root)
    lengths = export(rig, os.path.join(OUT, "%s_clips.glb" % kind))
    if sheet:
        _render_sheet(kind, rig, sheet)
    return lengths


def main():
    fmc.run_cli(KINDS, build, "DIG FIELD MOTION")


if __name__ == "__main__":
    main()
