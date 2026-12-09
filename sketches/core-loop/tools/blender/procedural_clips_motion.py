"""Articulated clip libraries for the 6 procedural-only combatants (B11).

Covers:
  - bosses/clips/warden_clips.glb       (WardenLook/WardenCollar, WardenDeck, Jaws, ReactorVentCore + WardenKit)
  - bosses/clips/mind_hand_clips.glb    (MindHandModel stalk/palm rig)
  - world_one/clips/splitter_pod_clips.glb (SplitterPieceBody + SplitterPieceGlow)
  - rogues/clips/rogue_crane_clips.glb  (GateCraneHull, GateCraneArmour, GateCraneCore)
  - rogues/clips/rogue_skip_clips.glb   (HaulSkipHull, HaulSkipArmour, HaulSkipCore)
  - rogues/clips/rogue_tender_clips.glb (CableTenderHull, CableTenderArmour, CableTenderCore)

Pose staging follows the NB3 4-angle reference plates in artifacts/local/nb3_references/models_4angle/.
Timing authority comes directly from src/combat/telegraph_record.gd via verify_field_clips.record_timings().

  blender -b --factory-startup --python-exit-code 1 -P procedural_clips_motion.py -- [--kind warden]
"""
import json
import os
import struct
import sys
import tempfile

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "world_one"))
import common
import verify_field_clips as vfc
from kill_first_rig import BAR2, BEAT, FPS, Rig, frame, hold, merge, shake

F = 1 / FPS
HIT = 0.3
DEATH = 0.5
MOVE = BEAT
CLIPS = ("idle", "move", "windup", "attack", "hit", "death")
OUT_MAP = {
    "warden": os.path.join(common.MODELS, "bosses", "clips"),
    "mind_hand": os.path.join(common.MODELS, "bosses", "clips"),
    "splitter_pod": os.path.join(common.MODELS, "world_one", "clips"),
    "rogue_crane": os.path.join(common.MODELS, "rogues", "clips"),
    "rogue_skip": os.path.join(common.MODELS, "rogues", "clips"),
    "rogue_tender": os.path.join(common.MODELS, "rogues", "clips"),
}


def _timings(kind):
    table, _ = vfc.record_timings()
    w, a, _, _ = table[kind]
    return w, a


def _flinch(bone_scale=(1.08, 0.88, 1.08), over=(0.97, 1.05, 0.97), drop=-0.04, rot=(0, 0, 0)):
    return [(0, {}), (2 * F, {"loc": (0, drop, 0), "rot": rot, "scale": bone_scale}),
            (6 * F, {"scale": over}), (0.2, {"scale": (1.01, 0.99, 1.01)}), (HIT, {})]


def _beat_tics(t_list, pose, rise=2 * F, fall=6 * F, length=BAR2):
    rows = [(0, {})]
    for t in t_list:
        rows += [(t, {}), (t + rise, pose), (t + rise + fall, {})]
    return hold(rows, length)


def _throb(length, amp, beats=8):
    rows = []
    for b in range(beats):
        t = b * length / beats
        rows += [(t, {}), (t + 2 * F, {"scale": (1 + amp, 1 - amp, 1 + amp)})]
    return rows + [(length, {})]


def _windup_build(length, squash, shudder=1.8, shudder_axis=2, lean=(0, 0, 0)):
    rows = [(0, {})]
    mid = length * 0.45
    mid_pose = {"scale": tuple(1 + (s - 1) * 0.45 for s in squash)}
    if any(lean):
        mid_pose["rot"] = tuple(a * 0.45 for a in lean)
    rows.append((mid, mid_pose))
    held = {"scale": squash}
    if any(lean):
        held["rot"] = lean
    shk_base = {"scale": tuple(1 + (s - 1) * 0.85 for s in squash)}
    if any(lean):
        shk_base["rot"] = tuple(a * 0.85 for a in lean)
    return merge(rows,
                 shake(length * 0.62, length - 3 * F, shudder, period=2 * F,
                       axis=shudder_axis, base=shk_base, decay=1.1),
                 [(length - 3 * F, held), (length, held)])


def warden(root):
    """Warden pedestal + 4 clamp jaws + central core + family kit (NB3 warden_clamp_base/reactor/swarm/mind)."""
    windup, attack = _timings("warden")
    rig = Rig(root, "WardenClips", [
        ("body", (0, -1.6, 0), None),
        ("jaws", (0, 0.0, 0), "body"),
        ("core", (0, 3.1, 0), "body"),
        ("kit", (0, 3.8, 0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": _throb(BAR2, 0.014),
        "jaws": _beat_tics([2 * BEAT, 6 * BEAT], {"scale": (1.03, 0.985, 1.03)}, fall=8 * F),
        "core": [(0, {}), (2 * BEAT, {"scale": 1.04}), (4 * BEAT, {}), (6 * BEAT, {"scale": 1.04}), (BAR2, {})],
        "kit": [(0, {}), (2 * BEAT, {"loc": (0, 0.06, 0), "rot": (0, 2.5, 1.5)}),
                (4 * BEAT, {}), (6 * BEAT, {"loc": (0, 0.06, 0), "rot": (0, -2.5, -1.5)}), (BAR2, {})],
    })
    rig.clip("move", MOVE, {
        "body": [(0, {"loc": (0, -0.04, 0)}), (MOVE / 2, {"loc": (0, 0.05, 0)}), (MOVE, {"loc": (0, -0.04, 0)})],
        "kit": [(0, {"rot": (0, 0, 2.0)}), (MOVE / 2, {"rot": (0, 0, -2.0)}), (MOVE, {"rot": (0, 0, 2.0)})],
    })
    rig.clip("windup", windup, {
        "body": _windup_build(windup, (1.07, 0.90, 1.07), shudder=1.4, lean=(-4, 0, 0)),
        "jaws": merge([(0, {}), (windup * 0.4, {"scale": (1.06, 0.96, 1.06), "rot": (-4, 0, 0)})],
                      shake(windup * 0.55, windup - 3 * F, 2.5, period=2 * F, axis=0,
                            base={"scale": (1.09, 0.94, 1.09), "rot": (-6, 0, 0)}),
                      [(windup - 3 * F, {"scale": (1.12, 0.92, 1.12), "rot": (-8, 0, 0)}),
                       (windup, {"scale": (1.12, 0.92, 1.12), "rot": (-8, 0, 0)})]),
        "core": [(0, {}), (windup * 0.5, {"loc": (0, 0.14, 0), "scale": 1.10}),
                 (windup - 3 * F, {"loc": (0, 0.24, 0), "scale": 1.18}),
                 (windup, {"loc": (0, 0.24, 0), "scale": 1.18})],
        "kit": [(0, {}), (windup * 0.45, {"loc": (0, 0.18, 0), "rot": (-5, 0, 0)}),
                (windup - 3 * F, {"loc": (0, 0.30, 0), "rot": (-9, 0, 0), "scale": (1.05, 1.05, 1.05)}),
                (windup, {"loc": (0, 0.30, 0), "rot": (-9, 0, 0), "scale": (1.05, 1.05, 1.05)})],
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, 0.14, 0), "scale": (0.95, 1.09, 0.95)}),
                 (4 * F, {"loc": (0, -0.06, 0), "scale": (1.04, 0.96, 1.04)}),
                 (attack * 0.72, {"scale": (1.01, 0.99, 1.01)}), (attack, {})],
        "jaws": [(0, {"scale": (0.92, 1.08, 0.92), "rot": (8, 0, 0)}),
                 (4 * F, {"scale": (0.96, 1.04, 0.96), "rot": (4, 0, 0)}), (attack, {})],
        "core": [(0, {"loc": (0, 0.30, 0), "scale": 1.28}), (5 * F, {"loc": (0, -0.04, 0), "scale": 0.95}), (attack, {})],
        "kit": [(0, {"loc": (0, -0.16, 0), "rot": (10, 0, 0)}), (5 * F, {"loc": (0, 0.04, 0), "rot": (3, 0, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": _flinch((1.06, 0.91, 1.06), (0.98, 1.03, 0.98), drop=-0.05, rot=(-6, 0, 0)),
        "jaws": merge([(0, {})], shake(F, 0.24, 5, period=2 * F, axis=1, decay=0.72), [(HIT, {})]),
        "kit": [(0, {}), (2 * F, {"rot": (-8, 0, 4)}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.22, 0), "scale": (1.10, 0.84, 1.10)}),
                 (DEATH, {"loc": (0, -0.28, 0), "rot": (10, 0, -10), "scale": (1.08, 0.86, 1.08)})],
        "jaws": [(0, {}), (5 * F, {"scale": (1.14, 0.88, 1.14), "rot": (12, 0, -12)}),
                 (DEATH, {"scale": (1.16, 0.86, 1.16), "rot": (14, 0, -14)})],
        "core": [(0, {}), (4 * F, {"loc": (0, -0.18, 0), "scale": 0.68}), (DEATH, {"loc": (0, -0.24, 0), "scale": 0.52})],
        "kit": merge([(0, {}), (4 * F, {"loc": (0, -0.10, 0), "rot": (14, 6, -12)})],
                     shake(6 * F, DEATH - F, 8, period=2 * F, axis=2,
                           base={"loc": (0, -0.14, 0), "rot": (16, 8, -14)}, decay=0.74),
                     [(DEATH, {"loc": (0, -0.14, 0), "rot": (16, 8, -14)})]),
    })
    return rig


def mind_hand(root):
    """Detached Mind hand pedestal + stalk wrapper (NB3 warden_mind_ref)."""
    windup, attack = _timings("mind_hand")
    rig = Rig(root, "MindHandClips", [
        ("body", (0, -1.8, 0), None),
    ])
    rig.clip("idle", BAR2, {
        "body": merge(_throb(BAR2, 0.01)[:-1],
                      [(0, {}), (2 * BEAT, {"loc": (0, 0.04, 0), "rot": (2.2, 3.0, -2.5)}),
                       (4 * BEAT, {}), (6 * BEAT, {"loc": (0, 0.04, 0), "rot": (-2.2, -3.0, 2.5)}), (BAR2, {})]),
    })
    rig.clip("move", MOVE, {
        "body": [(0, {"rot": (-5, 0, 3.5)}), (MOVE / 2, {"loc": (0, 0.06, 0), "rot": (-5, 0, -3.5)}),
                 (MOVE, {"rot": (-5, 0, 3.5)})],
    })
    rig.clip("windup", windup, {
        "body": merge([(0, {}), (windup * 0.45, {"loc": (0, 0.08, 0.12), "rot": (-8, 0, 0), "scale": (1.05, 0.93, 1.05)})],
                      shake(windup * 0.62, windup - 3 * F, 2.2, period=2 * F, axis=2,
                            base={"loc": (0, 0.12, 0.20), "rot": (-11, 0, 0), "scale": (1.07, 0.90, 1.07)}),
                      [(windup - 3 * F, {"loc": (0, 0.14, 0.22), "rot": (-12, 0, 0), "scale": (1.08, 0.89, 1.08)}),
                       (windup, {"loc": (0, 0.14, 0.22), "rot": (-12, 0, 0), "scale": (1.08, 0.89, 1.08)})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, -0.06, -0.28), "rot": (14, 0, 0), "scale": (0.94, 1.10, 0.94)}),
                 (4 * F, {"loc": (0, -0.02, -0.14), "rot": (8, 0, 0), "scale": (0.97, 1.05, 0.97)}),
                 (attack * 0.72, {"rot": (2, 0, 0)}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": _flinch((1.06, 0.91, 1.06), (0.98, 1.04, 0.98), drop=-0.04, rot=(-12, 4, 0)),
    })
    rig.clip("death", DEATH, {
        "body": merge([(0, {}), (4 * F, {"loc": (0, -0.24, 0), "rot": (16, -6, 10), "scale": (1.06, 0.90, 1.06)})],
                      shake(6 * F, DEATH - F, 7, period=2 * F, axis=2,
                            base={"loc": (0, -0.34, 0), "rot": (22, -10, 14), "scale": (1.04, 0.92, 1.04)}, decay=0.74),
                      [(DEATH, {"loc": (0, -0.34, 0), "rot": (22, -10, 14), "scale": (1.04, 0.92, 1.04)})]),
    })
    return rig


def splitter_pod(root):
    """Splitter fuse pod wedge + glowing seam/eye piece (NB3 splitter_pod_ref)."""
    windup, attack = _timings("splitter_pod")
    rig = Rig(root, "SplitterPodClips", [
        ("body", (0, -0.9, 0), None),
        ("glow", (0, 0.05, 0), "body"),
    ])
    rig.clip("idle", BAR2, {
        "body": _throb(BAR2, 0.02),
        "glow": _beat_tics([2 * BEAT, 6 * BEAT], {"scale": 1.05}, fall=5 * F),
    })
    rig.clip("move", MOVE, {
        "body": [(0, {"rot": (4, 0, 4)}), (MOVE / 4, {"loc": (0, 0.06, 0)}),
                 (MOVE / 2, {"rot": (-4, 0, -4)}), (3 * MOVE / 4, {"loc": (0, 0.06, 0)}),
                 (MOVE, {"rot": (4, 0, 4)})],
        "glow": [(0, {"scale": 1.03}), (MOVE / 2, {"scale": 0.98}), (MOVE, {"scale": 1.03})],
    })
    rig.clip("windup", windup, {
        "body": _windup_build(windup, (1.14, 0.82, 1.14), shudder=2.8, lean=(-12, 0, 0)),
        "glow": merge([(0, {}), (windup * 0.45, {"scale": 1.12})],
                      shake(windup * 0.55, windup - 3 * F, 4.0, period=F, axis=1, base={"scale": 1.20}),
                      [(windup - 3 * F, {"scale": 1.24}), (windup, {"scale": 1.24})]),
    })
    rig.clip("attack", attack, {
        "body": [(0, {"loc": (0, 0.08, -0.16), "rot": (14, 0, 0), "scale": (0.90, 1.16, 0.90)}),
                 (3 * F, {"loc": (0, 0.04, -0.08), "rot": (8, 0, 0), "scale": (0.96, 1.06, 0.96)}),
                 (attack * 0.72, {"scale": (1.02, 0.98, 1.02)}), (attack, {})],
        "glow": [(0, {"scale": 1.28}), (4 * F, {"scale": 1.08}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "body": _flinch((1.09, 0.86, 1.09), (0.96, 1.06, 0.96), drop=-0.03, rot=(-12, 0, 6)),
        "glow": [(0, {}), (2 * F, {"scale": 0.88}), (HIT, {})],
    })
    rig.clip("death", DEATH, {
        "body": [(0, {}), (4 * F, {"loc": (0, -0.16, 0), "rot": (12, 8, -14), "scale": (1.16, 0.72, 1.16)}),
                 (DEATH, {"loc": (0, -0.22, 0), "rot": (16, 12, -18), "scale": (1.14, 0.74, 1.14)})],
        "glow": [(0, {}), (4 * F, {"scale": 0.65}), (DEATH, {"scale": 0.5})],
    })
    return rig


def _rogue_clipset(root, name, kind, idle_pose, wind_lean, atk_lunge, death_pose):
    windup, attack = _timings(kind)
    rig = Rig(root, name, [
        ("hull", (0, -3.0, 0), None),
        ("armour", (0, 1.0, 0), "hull"),
        ("core", (0, 0.5, 0), "hull"),
    ])
    rig.clip("idle", BAR2, {
        "hull": merge(_throb(BAR2, 0.010)[:-1],
                      [(0, {}), (2 * BEAT, idle_pose), (4 * BEAT, {}),
                       (6 * BEAT, {k: tuple(-x for x in v) if isinstance(v, tuple) else v for k, v in idle_pose.items()}),
                       (BAR2, {})]),
        "armour": _beat_tics([2 * BEAT, 6 * BEAT], {"scale": (1.03, 1.0, 1.03)}, fall=6 * F),
        "core": [(0, {}), (2 * BEAT, {"scale": 1.04}), (4 * BEAT, {}), (6 * BEAT, {"scale": 1.04}), (BAR2, {})],
    })
    rig.clip("move", MOVE, {
        "hull": [(0, {"rot": (3.2, 0, 3.5)}), (MOVE / 4, {"loc": (0, 0.06, 0)}),
                 (MOVE / 2, {"rot": (-3.2, 0, -3.5)}), (3 * MOVE / 4, {"loc": (0, 0.06, 0)}),
                 (MOVE, {"rot": (3.2, 0, 3.5)})],
        "armour": [(0, {"rot": (0, 0, -2)}), (MOVE / 2, {"rot": (0, 0, 2)}), (MOVE, {"rot": (0, 0, -2)})],
    })
    rig.clip("windup", windup, {
        "hull": _windup_build(windup, (1.08, 0.89, 1.08), shudder=1.6, lean=wind_lean),
        "armour": [(0, {}), (windup * 0.45, {"scale": (1.04, 0.97, 1.04)}),
                   (windup - 3 * F, {"scale": (1.08, 0.94, 1.08)}), (windup, {"scale": (1.08, 0.94, 1.08)})],
        "core": [(0, {}), (windup * 0.5, {"scale": 1.08}),
                 (windup - 3 * F, {"scale": 1.18}), (windup, {"scale": 1.18})],
    })
    rig.clip("attack", attack, {
        "hull": [(0, atk_lunge),
                 (4 * F, {"loc": tuple(x * 0.4 for x in atk_lunge.get("loc", (0, 0, 0))),
                          "rot": tuple(x * 0.45 for x in atk_lunge["rot"]),
                          "scale": (0.97, 1.04, 0.97)}),
                 (attack * 0.72, {"rot": tuple(x * 0.15 for x in atk_lunge["rot"])}), (attack, {})],
        "armour": [(0, {"scale": (0.94, 1.08, 0.94)}), (4 * F, {"scale": (1.02, 0.98, 1.02)}), (attack, {})],
        "core": [(0, {"scale": 1.24}), (5 * F, {"scale": 0.96}), (attack, {})],
    })
    rig.clip("hit", HIT, {
        "hull": _flinch((1.06, 0.92, 1.06), (0.98, 1.03, 0.98), drop=-0.06, rot=(-8, 5, -5)),
        "armour": merge([(0, {})], shake(F, 0.22, 6, period=2 * F, axis=2, decay=0.72), [(HIT, {})]),
    })
    rig.clip("death", DEATH, {
        "hull": [(0, {}), (4 * F, {"loc": (0, -0.18, 0), "scale": (1.09, 0.86, 1.09)}), (DEATH, death_pose)],
        "armour": merge([(0, {})], shake(3 * F, DEATH - F, 9, period=2 * F, axis=1, decay=0.74), [(DEATH, {})]),
        "core": [(0, {}), (4 * F, {"scale": 0.70}), (DEATH, {"scale": 0.55})],
    })
    return rig


def rogue_crane(root):
    return _rogue_clipset(
        root, "RogueCraneClips", "rogue_crane",
        idle_pose={"rot": (1.4, 2.4, 0.0)},
        wind_lean=(-10.0, 16.0, -4.0),
        atk_lunge={"loc": (0.0, 0.08, -0.18), "rot": (12.0, -20.0, 6.0), "scale": (0.94, 1.09, 0.94)},
        death_pose={"loc": (0.0, -0.25, 0.0), "rot": (15.0, -10.0, 14.0), "scale": (1.07, 0.87, 1.07)},
    )


def rogue_skip(root):
    return _rogue_clipset(
        root, "RogueSkipClips", "rogue_skip",
        idle_pose={"rot": (1.5, 0.0, 1.8)},
        wind_lean=(-11.0, 0.0, 0.0),
        atk_lunge={"loc": (0.0, 0.08, -0.22), "rot": (13.0, 0.0, 0.0), "scale": (0.93, 1.10, 0.93)},
        death_pose={"loc": (0.0, -0.20, 0.0), "rot": (14.0, 10.0, -15.0), "scale": (1.08, 0.86, 1.08)},
    )


def rogue_tender(root):
    return _rogue_clipset(
        root, "RogueTenderClips", "rogue_tender",
        idle_pose={"rot": (1.6, 2.2, 0.0)},
        wind_lean=(-12.0, -10.0, 0.0),
        atk_lunge={"loc": (0.0, 0.05, -0.24), "rot": (13.0, 12.0, 0.0), "scale": (0.94, 1.09, 0.94)},
        death_pose={"loc": (0.0, -0.22, 0.0), "rot": (18.0, -8.0, 12.0), "scale": (1.07, 0.86, 1.07)},
    )


KINDS = {
    "warden": warden,
    "mind_hand": mind_hand,
    "splitter_pod": splitter_pod,
    "rogue_crane": rogue_crane,
    "rogue_skip": rogue_skip,
    "rogue_tender": rogue_tender,
}


def export(rig, path):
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
    with tempfile.TemporaryDirectory(prefix="scrapkeep-pcm-") as scratch:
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
    print("PROCEDURAL CLIPS EXPORTED", os.path.basename(path), json.dumps(lengths, sort_keys=True))
    return lengths


def build(kind):
    common.reset()
    root = common.empty(kind.title().replace("_", "") + "Clips")
    rig = KINDS[kind](root)
    return export(rig, os.path.join(OUT_MAP[kind], "%s_clips.glb" % kind))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    kinds = [argv[argv.index("--kind") + 1]] if "--kind" in argv else list(KINDS)
    report = {kind: build(kind) for kind in kinds}
    print("PROCEDURAL CLIPS MOTION", json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
