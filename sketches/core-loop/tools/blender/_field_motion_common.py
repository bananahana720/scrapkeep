"""Shared clip primitives, GLB clips exporter, 3x2 pose contact-sheet stitcher, and CLI driver
for World 1 specials, World 2 Dig, and World 3 Highdraft field-motion clip builders.
"""
import json
import os
import struct
import sys
import tempfile

import bpy

import common
import verify_field_clips as vfc
from kill_first_rig import BAR2, BEAT, FPS, frame, hold, merge, shake

F = 1 / FPS
CLIPS = ("idle", "move", "windup", "attack", "hit", "death")
HIT = 0.3
DEATH = 0.5
MOVE = BEAT
ATTACK_CAP = 0.6


def timings_for(kind):
    table, _ = vfc.record_timings()
    w, a, _, _ = table[kind]
    return w, a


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


def gait(length, pitch, bounce, roll=0.0, phase=0.0):
    """One beat of a stomping roll: two dips and two rocks per loop, seamless."""
    q = length / 4
    s = 1 if phase == 0 else -1
    a = [(0, {"rot": (pitch * s, 0, roll * s)}),
         (q, {"loc": (0, bounce, 0)}),
         (2 * q, {"rot": (-pitch * s, 0, -roll * s)}),
         (3 * q, {"loc": (0, bounce, 0)})]
    return a + [(length, dict(a[0][1]))]


def windup_build(length, squash, shudder_axis=2, shudder=2.5, lean=None, decay=1.08, ramp_lean=False):
    """Anticipation: a slow load, a rising shudder over the last half and a held squash on
    the last three frames, so the release frame is the tightest pose of the clip."""
    held = {"scale": squash}
    if lean:
        held["rot"] = lean
    start = length * 0.45
    start_pose = {"scale": tuple(1 + (s - 1) * 0.4 for s in squash)}
    shudder_base = {"scale": tuple(1 + (s - 1) * 0.7 for s in squash)}
    if ramp_lean:
        start_pose["rot"] = tuple(a * 0.45 for a in lean) if lean else (0, 0, 0)
        if lean:
            shudder_base["rot"] = tuple(a * 0.75 for a in lean)
    return merge([(0, {}), (start, start_pose)],
                 shake(start + F, length - 3 * F, shudder, period=2 * F, axis=shudder_axis,
                       base=shudder_base, decay=decay),
                 [(length - 3 * F, held), (length, held)])


def strike(length, stretch, settle=None):
    """The snap: full stretch by frame two, hold through the strike, ease home by the end."""
    hold_until = max(4 * F, length * 0.6)
    rows = [(0, {"scale": stretch}), (2 * F, {"scale": stretch}), (hold_until, {"scale": stretch})]
    if settle:
        rows.append(((hold_until + length) / 2, settle))
    return rows + [(length, {})]


def export_clips(rig, path, *, prefix="scrapkeep-fm-", require_one_skin=False, max_bytes=None, log_bytes=False):
    """Writes the clips-only GLB (bones and animations, no mesh) and returns {clip: seconds}."""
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
    with tempfile.TemporaryDirectory(prefix=prefix) as scratch:
        packed = os.path.join(scratch, os.path.basename(path))
        bpy.ops.export_scene.gltf(
            filepath=packed, export_format="GLB", use_selection=True,
            export_animations=True, export_animation_mode="ACTIONS", export_anim_slide_to_zero=True,
            export_frame_range=False, export_force_sampling=True, export_def_bones=False,
            export_skins=True, export_yup=True, export_materials="NONE", export_extras=False,
            export_cameras=False, export_lights=False)
        with open(packed, "rb") as fh:
            data = fh.read()
    with open(path, "wb") as fh:
        fh.write(data)
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    assert not doc.get("meshes"), "a clips file carries no mesh"
    if require_one_skin:
        assert len(doc.get("skins", [])) == 1, "expected 1 skin"
    if max_bytes is not None:
        assert len(data) <= max_bytes, "clips file over %d B: %d" % (max_bytes, len(data))
    lengths = {}
    for anim in doc["animations"]:
        times = [doc["accessors"][s["input"]]["max"][0] for s in anim["samplers"]]
        lengths[anim["name"]] = round(max(times), 4)
    for name, seconds in rig.clips.items():
        assert abs(lengths[name] - seconds) <= 0.5 / FPS, (name, lengths[name], seconds)
    if log_bytes:
        print("CLIPS EXPORTED", os.path.basename(path), "%d B" % len(data), json.dumps(lengths, sort_keys=True))
    else:
        print("CLIPS EXPORTED", os.path.basename(path), json.dumps(lengths, sort_keys=True))
    return lengths


def stitch_sheet(tile_paths, out_path, *, name, tile_w, tile_h, cols=3, rows=2,
                 alpha=False, bg=0.12, remove_tiles=True):
    """Stitch rendered tile PNGs into a cols x rows contact sheet using Blender's built-in image API."""
    sheet_w, sheet_h = cols * tile_w, rows * tile_h
    buf = [bg] * (sheet_w * sheet_h * 4)
    for idx, tile_path in enumerate(tile_paths):
        im = bpy.data.images.load(tile_path)
        px = list(im.pixels)
        c = idx % cols
        r = (rows - 1) - (idx // cols)
        for y in range(tile_h):
            src_off = y * tile_w * 4
            dst_off = ((r * tile_h + y) * sheet_w + c * tile_w) * 4
            buf[dst_off:dst_off + tile_w * 4] = px[src_off:src_off + tile_w * 4]
        bpy.data.images.remove(im)
        if remove_tiles:
            os.remove(tile_path)
    sheet_img = bpy.data.images.new(name, width=sheet_w, height=sheet_h, alpha=alpha)
    sheet_img.pixels[:] = buf
    sheet_img.filepath_raw = out_path
    sheet_img.file_format = "PNG"
    sheet_img.save()
    bpy.data.images.remove(sheet_img)
    return out_path


def run_cli(kinds_map, build_fn, banner):
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    kinds = [argv[argv.index("--kind") + 1]] if "--kind" in argv else list(kinds_map)
    sheet = argv[argv.index("--sheet") + 1] if "--sheet" in argv else None
    report = {kind: build_fn(kind, sheet) for kind in kinds}
    print(banner, json.dumps(report, sort_keys=True))
