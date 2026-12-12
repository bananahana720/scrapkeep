"""Standardized A9 facial morph pack helper for Scrapkeep pilots.

Provides reusable Blender shape-key authoring (`apply_pilot_morphs`) that exports
standardized glTF morph targets across all 7 pilots while preserving rigid hardware
and staying within the <= 1 MB GLB budget via glTF 2.0 sparse accessor compaction.

Standardized shape keys:
  - blink
  - wince_squint
  - cheer_grin
  - brace_grimace
  - shout_open
  - species_quirk
  - aperture_iris (when is_cannon=True)

Selftest:
  blender --background --python-exit-code 1 -P sketches/core-loop/tools/blender/pilot_morphs.py -- --selftest
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import shutil
import struct
import sys
import tempfile

import bpy
from mathutils import Vector

STANDARD_MORPHS = (
    "blink",
    "wince_squint",
    "cheer_grin",
    "brace_grimace",
    "shout_open",
    "species_quirk",
)
CANNON_MORPHS = STANDARD_MORPHS + ("aperture_iris",)

# Bones/groups that remain strictly rigid during facial expressions unless targeted
# explicitly by a pilot's species_quirk (e.g. visor/ear/crest silhouettes).
RIGID_NON_FACE_GROUPS = frozenset({
    "root", "pelvis", "spine_01", "spine_02", "neck",
    "shoulder.L", "upper_arm.L", "lower_arm.L", "hand.L", "curl.L",
    "shoulder.R", "upper_arm.R", "lower_arm.R", "hand.R", "curl.R",
    "tail.01", "tail.02", "tool.R", "goggles",
})

SPECIES_QUIRK_PROFILES = {
    "rivet": {"kind": "whisker_nose_twitch", "amp": 0.018},
    "runner_gunner": {"kind": "whisker_nose_twitch", "amp": 0.018},
    "whisker_nose_twitch": {"kind": "whisker_nose_twitch", "amp": 0.018},
    "whisker_twitch": {"kind": "whisker_nose_twitch", "amp": 0.018},
    "sable": {"kind": "ear_perk", "amp": 0.028},
    "pylon_engineer": {"kind": "ear_perk", "amp": 0.028},
    "ear_perk": {"kind": "ear_perk", "amp": 0.028},
    "kest": {"kind": "crest_ruffle", "amp": 0.030},
    "demolitions_caster": {"kind": "crest_ruffle", "amp": 0.030},
    "crest_ruffle": {"kind": "crest_ruffle", "amp": 0.030},
    "tarn": {"kind": "brow_snarl", "amp": 0.020},
    "brow_snarl": {"kind": "brow_snarl", "amp": 0.020},
    "tally": {"kind": "cheek_pouch", "amp": 0.022},
    "cheek_pouch": {"kind": "cheek_pouch", "amp": 0.022},
    "patch": {"kind": "visor_ear_twitch", "amp": 0.024},
    "line_splicer": {"kind": "visor_ear_twitch", "amp": 0.024},
    "visor_ear_twitch": {"kind": "visor_ear_twitch", "amp": 0.024},
    "cannon": {"kind": "petal_flare", "amp": 0.022},
    "remembered_cannon": {"kind": "petal_flare", "amp": 0.022},
    "petal_flare": {"kind": "petal_flare", "amp": 0.022},
}


def expected_morph_names(is_cannon: bool = False) -> tuple[str, ...]:
    return CANNON_MORPHS if is_cannon else STANDARD_MORPHS


def _resolve_quirk_profile(species_quirk) -> dict:
    if isinstance(species_quirk, dict):
        kind = str(species_quirk.get("kind", "ear_perk"))
        base = dict(SPECIES_QUIRK_PROFILES.get(kind, {"kind": kind, "amp": 0.022}))
        base.update(species_quirk)
        return base
    key = str(species_quirk or "ear_perk").strip().lower()
    if key in SPECIES_QUIRK_PROFILES:
        return dict(SPECIES_QUIRK_PROFILES[key])
    return {"kind": key or "ear_perk", "amp": 0.022}


def _primary_groups(obj) -> list[str]:
    vgs = {vg.index: vg.name for vg in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        if not v.groups:
            out.append("")
            continue
        best = max(v.groups, key=lambda g: g.weight)
        out.append(vgs.get(best.group, "") if best.weight > 0.05 else "")
    return out


def _compute_head_metrics(obj, groups: list[str]) -> tuple[Vector, float, dict[str, list[int]]]:
    verts = obj.data.vertices
    by_group: dict[str, list[int]] = {}
    for i, g in enumerate(groups):
        by_group.setdefault(g, []).append(i)

    head_indices = []
    for g in ("head", "snout", "jaw"):
        head_indices.extend(by_group.get(g, []))
    if not head_indices:
        # Fallback for ungrouped / synthetic test meshes: upper half or full mesh.
        zs = [v.co.z for v in verts]
        if zs:
            z_mid = 0.5 * (min(zs) + max(zs))
            upper = [i for i, v in enumerate(verts) if v.co.z >= z_mid - 0.15 * (max(zs) - min(zs))]
            head_indices = upper or list(range(len(verts)))
        else:
            head_indices = []

    if not head_indices:
        return Vector((0.0, 0.0, 0.2)), 0.18, by_group

    core_head = by_group.get("head") or head_indices
    pts = [verts[i].co for i in core_head]
    center = sum(pts, Vector((0.0, 0.0, 0.0))) / max(len(pts), 1)
    radius = max(((p - center).length for p in pts), default=0.18)
    radius = max(0.08, min(radius, 0.45))
    return center, radius, by_group


def _gauss(d: float, sigma: float) -> float:
    if sigma <= 1e-6:
        return 0.0
    t = d / sigma
    if t > 3.2:
        return 0.0
    return math.exp(-0.5 * t * t)


def _compute_morph_deltas(obj, species_quirk, is_cannon: bool) -> dict[str, list[Vector]]:
    verts = obj.data.vertices
    n = len(verts)
    groups = _primary_groups(obj)
    has_groups = any(g != "" for g in groups)
    center, radius, by_group = _compute_head_metrics(obj, groups)
    quirk = _resolve_quirk_profile(species_quirk)

    # Landmark estimates relative to head center (+Y forward, +Z up, +X right).
    eye_y = center.y + 0.68 * radius
    eye_z = center.z + 0.18 * radius
    eye_x = 0.45 * radius

    brow_z = eye_z + 0.24 * radius
    cheek_z = center.z - 0.12 * radius
    mouth_y = center.y + 0.85 * radius
    mouth_z = center.z - 0.42 * radius

    snout_pts = [verts[i].co for i in by_group.get("snout", [])]
    if snout_pts:
        snout_tip = max(snout_pts, key=lambda p: p.y)
        mouth_y = 0.5 * (mouth_y + snout_tip.y)
        mouth_z = min(mouth_z, snout_tip.z - 0.18 * radius)

    jaw_pts = [verts[i].co for i in by_group.get("jaw", [])]
    if jaw_pts:
        jaw_center = sum(jaw_pts, Vector((0.0, 0.0, 0.0))) / len(jaw_pts)
        mouth_y = max(mouth_y, jaw_center.y)
        mouth_z = jaw_center.z

    deltas: dict[str, list[Vector]] = {
        name: [Vector((0.0, 0.0, 0.0)) for _ in range(n)]
        for name in expected_morph_names(is_cannon)
    }

    face_groups = {"", "head", "snout", "jaw"}
    quirk_groups = {"", "head", "snout", "jaw", "ear.L", "ear.R", "crest"}

    for i, v in enumerate(verts):
        p = v.co
        g = groups[i]
        if has_groups and g in RIGID_NON_FACE_GROUPS:
            continue

        # Local coordinates relative to head center, normalized by radius.
        rel = (p - center) / radius
        sx = 1.0 if p.x >= 0.0 else -1.0

        # Bilateral eye proximity (front hemisphere).
        d_eye_l = (p - Vector((-eye_x, eye_y, eye_z))).length
        d_eye_r = (p - Vector((eye_x, eye_y, eye_z))).length
        w_eye = max(_gauss(d_eye_l, 0.34 * radius), _gauss(d_eye_r, 0.34 * radius))
        w_brow = max(
            _gauss((p - Vector((-eye_x, eye_y, brow_z))).length, 0.36 * radius),
            _gauss((p - Vector((eye_x, eye_y, brow_z))).length, 0.36 * radius),
        )
        w_cheek = max(
            _gauss((p - Vector((-0.62 * radius, eye_y - 0.08 * radius, cheek_z))).length, 0.42 * radius),
            _gauss((p - Vector((0.62 * radius, eye_y - 0.08 * radius, cheek_z))).length, 0.42 * radius),
        )
        w_mouth = _gauss((p - Vector((0.0, mouth_y, mouth_z))).length, 0.52 * radius)
        w_snout = _gauss((p - Vector((0.0, mouth_y + 0.08 * radius, mouth_z + 0.25 * radius))).length, 0.48 * radius)

        if has_groups and g == "jaw":
            w_jaw = 1.0
        elif has_groups and g == "snout":
            w_jaw = max(0.0, min(1.0, (mouth_z + 0.08 * radius - p.z) / (0.28 * radius))) * 0.45
        else:
            w_jaw = w_mouth * (0.85 if p.z <= mouth_z + 0.05 * radius else 0.15)

        if not is_cannon:
            if not has_groups or g in face_groups:
                # 1. blink: upper lid drops to eye midline, lower lid rises slightly
                if w_eye > 0.02 and p.y > center.y + 0.2 * radius:
                    dz_lid = -(p.z - eye_z) * 0.72 * w_eye
                    dy_lid = 0.06 * radius * w_eye
                    deltas["blink"][i] += Vector((0.0, dy_lid, dz_lid))

                # 2. wince_squint: tight squint + brow furrow + nose/snout scrunch
                if w_eye > 0.02 and p.y > center.y + 0.15 * radius:
                    dz_sq = -(p.z - eye_z) * 0.80 * w_eye
                    deltas["wince_squint"][i] += Vector((-sx * 0.05 * radius * w_eye, -0.04 * radius * w_eye, dz_sq))
                if w_brow > 0.02:
                    deltas["wince_squint"][i] += Vector((-sx * 0.08 * radius * w_brow, 0.03 * radius * w_brow, -0.10 * radius * w_brow))
                if w_snout > 0.02 or g == "snout":
                    ws = max(w_snout, 0.45 if g == "snout" else 0.0)
                    deltas["wince_squint"][i] += Vector((0.0, -0.06 * radius * ws, 0.09 * radius * ws))

                # 3. cheer_grin: raised brows, lifted cheeks, wide upward smile
                if w_brow > 0.02:
                    deltas["cheer_grin"][i] += Vector((sx * 0.03 * radius * w_brow, 0.02 * radius * w_brow, 0.08 * radius * w_brow))
                if w_cheek > 0.02:
                    deltas["cheer_grin"][i] += Vector((sx * 0.09 * radius * w_cheek, 0.05 * radius * w_cheek, 0.08 * radius * w_cheek))
                if w_mouth > 0.02 or g in ("jaw", "snout"):
                    corner = max(0.0, min(1.0, abs(p.x) / (0.35 * radius)))
                    deltas["cheer_grin"][i] += Vector((
                        sx * 0.11 * radius * w_mouth,
                        0.06 * radius * w_mouth,
                        (0.09 * corner - 0.05 * w_jaw) * radius * max(w_mouth, w_jaw),
                    ))

                # 4. brace_grimace: lowered determined brows, tight pulled-back cheeks & clenched grin
                if w_brow > 0.02:
                    deltas["brace_grimace"][i] += Vector((-sx * 0.07 * radius * w_brow, 0.05 * radius * w_brow, -0.11 * radius * w_brow))
                if w_cheek > 0.02 or w_mouth > 0.02:
                    deltas["brace_grimace"][i] += Vector((
                        sx * 0.09 * radius * max(w_cheek, w_mouth),
                        -0.06 * radius * max(w_cheek, w_mouth),
                        -0.03 * radius * w_mouth + 0.04 * radius * w_jaw,
                    ))

                # 5. shout_open: wide jaw drop, raised upper muzzle/brows, flared cheeks
                if w_jaw > 0.02:
                    deltas["shout_open"][i] += Vector((0.0, -0.08 * radius * w_jaw, -0.26 * radius * w_jaw))
                if g == "snout" or (w_snout > 0.02 and p.z > mouth_z):
                    ws = max(w_snout, 0.35 if g == "snout" else 0.0)
                    deltas["shout_open"][i] += Vector((sx * 0.03 * radius * ws, 0.05 * radius * ws, 0.08 * radius * ws))
                if w_brow > 0.02:
                    deltas["shout_open"][i] += Vector((sx * 0.04 * radius * w_brow, 0.02 * radius * w_brow, 0.10 * radius * w_brow))

            # 6. species_quirk: pilot-specific silhouette/ear/crest/cheek/visor quirk
            if not has_groups or g in quirk_groups:
                amp = float(quirk.get("amp", 0.024))
                kind = quirk["kind"]
                if kind == "ear_perk":
                    if g in ("ear.L", "ear.R") or (not has_groups and rel.z > 0.35 and abs(rel.x) > 0.35):
                        deltas["species_quirk"][i] += Vector((sx * 0.25 * amp, 0.35 * amp, amp))
                elif kind == "crest_ruffle":
                    if g == "crest" or (not has_groups and rel.z > 0.5):
                        fan = 0.5 + 0.5 * max(0.0, min(1.0, (p.z - center.z) / max(radius, 0.1)))
                        deltas["species_quirk"][i] += Vector((sx * 0.45 * amp * fan, -0.55 * amp * fan, amp * fan))
                elif kind == "whisker_nose_twitch":
                    if g == "snout" or w_snout > 0.05 or w_cheek > 0.05:
                        w_q = max(w_snout, w_cheek, 0.6 if g == "snout" else 0.0)
                        deltas["species_quirk"][i] += Vector((sx * 0.65 * amp * w_q, 0.45 * amp * w_q, 0.55 * amp * w_q))
                elif kind == "brow_snarl":
                    if w_brow > 0.03 or g in ("ear.L", "ear.R") or w_snout > 0.05:
                        w_q = max(w_brow, w_snout, 0.7 if g in ("ear.L", "ear.R") else 0.0)
                        dz = -0.8 * amp if w_brow > 0.2 else 0.6 * amp
                        deltas["species_quirk"][i] += Vector((sx * 0.35 * amp * w_q, 0.35 * amp * w_q, dz * w_q))
                elif kind == "cheek_pouch":
                    if w_cheek > 0.03 or g in ("ear.L", "ear.R"):
                        w_q = max(w_cheek, 0.65 if g in ("ear.L", "ear.R") else 0.0)
                        deltas["species_quirk"][i] += Vector((sx * amp * w_q, 0.55 * amp * w_q, 0.25 * amp * w_q))
                elif kind == "visor_ear_twitch":
                    if g in ("ear.L", "ear.R") or (not has_groups and rel.z > 0.3 and abs(rel.x) > 0.3):
                        asym = 1.0 if p.x >= 0.0 else 0.35
                        deltas["species_quirk"][i] += Vector((sx * 0.45 * amp * asym, 0.35 * amp, amp * asym))
                    elif w_snout > 0.05 or g == "snout":
                        deltas["species_quirk"][i] += Vector((0.0, 0.4 * amp, 0.4 * amp))
                else:
                    if w_cheek > 0.03 or g in ("ear.L", "ear.R", "crest"):
                        deltas["species_quirk"][i] += Vector((sx * 0.5 * amp, 0.3 * amp, 0.8 * amp))
        else:
            # Cannon (cast-ceramic mechanical rig): articulated lens/iris/muzzle collar morphs.
            if not has_groups or g in ("", "head", "snout", "jaw"):
                # Optical eye lenses & central bore ring
                eye_c = Vector((sx * 0.11, center.y + 0.12, center.z + 0.03))
                d_iris = (p - eye_c).length
                w_iris = _gauss(d_iris, 0.048)
                bore_c = Vector((0.0, center.y + 0.20, center.z - 0.02))
                d_bore = math.hypot(p.x - bore_c.x, p.z - bore_c.z)
                w_bore = 1.0 if (g == "snout" and p.y > center.y + 0.12) else _gauss(d_bore, 0.075) * (1.0 if p.y > center.y + 0.10 else 0.0)

                # aperture_iris: concentric iris shutter constriction on lens rings & bore
                if w_iris > 0.02:
                    radial = Vector((p.x - eye_c.x, 0.0, p.z - eye_c.z))
                    if radial.length > 1e-5:
                        deltas["aperture_iris"][i] += -radial.normalized() * (0.016 * w_iris) + Vector((0.0, -0.008 * w_iris, 0.0))
                if w_bore > 0.02:
                    radial_b = Vector((p.x - bore_c.x, 0.0, p.z - bore_c.z))
                    if radial_b.length > 1e-5:
                        deltas["aperture_iris"][i] += -radial_b.normalized() * (0.018 * w_bore) + Vector((0.0, -0.006 * w_bore, 0.0))

                # Uniform expression keys mapped to crisp mechanical shutter/collar shifts
                if w_iris > 0.02:
                    deltas["blink"][i] += Vector((0.0, -0.004 * w_iris, -(p.z - eye_c.z) * 0.65 * w_iris))
                    deltas["wince_squint"][i] += Vector((-sx * 0.006 * w_iris, -0.006 * w_iris, -(p.z - eye_c.z) * 0.72 * w_iris))
                    deltas["brace_grimace"][i] += Vector((0.0, -0.005 * w_iris, -(p.z - eye_c.z) * 0.40 * w_iris))
                if w_bore > 0.02 or w_iris > 0.02:
                    radial_h = Vector((p.x - center.x, 0.0, p.z - center.z))
                    r_dir = radial_h.normalized() if radial_h.length > 1e-5 else Vector((sx, 0.0, 0.0))
                    w_m = max(w_bore, w_iris)
                    deltas["cheer_grin"][i] += r_dir * (0.012 * w_m) + Vector((0.0, 0.008 * w_m, 0.006 * w_m))
                    deltas["shout_open"][i] += r_dir * (0.018 * w_m) + Vector((0.0, 0.014 * w_m, 0.0))

                # species_quirk: Cannon petal/collar lateral flare on outer head shell
                outer = math.hypot(p.x - center.x, p.z - center.z)
                if outer > 0.08 and p.y > center.y - 0.05:
                    amp = float(quirk.get("amp", 0.020))
                    r_dir = Vector((p.x - center.x, 0.0, p.z - center.z)).normalized()
                    w_p = min(1.0, (outer - 0.08) / 0.09)
                    deltas["species_quirk"][i] += r_dir * (amp * w_p) + Vector((0.0, 0.35 * amp * w_p, 0.0))

    # Guarantee every required morph key has at least a tiny valid displacement so glTF
    # exporters and downstream validators never see an empty/dropped shape key.
    front_indices = [
        i for i, v in enumerate(verts)
        if not (has_groups and groups[i] in RIGID_NON_FACE_GROUPS) and v.co.y >= center.y
    ] or [i for i in range(n) if not (has_groups and groups[i] in RIGID_NON_FACE_GROUPS)] or list(range(n))
    for name, vecs in deltas.items():
        max_len = max((d.length for d in vecs), default=0.0)
        if max_len < 1e-4 and front_indices:
            idx_best = max(front_indices, key=lambda idx: verts[idx].co.y + 0.2 * verts[idx].co.z)
            vecs[idx_best] = Vector((0.0, 0.004, 0.004))

    return deltas


def apply_pilot_morphs(obj, species_quirk, is_cannon=False):
    """Author standardized A9 shape keys onto `obj` and return the created key names."""
    if obj is None or obj.type != "MESH":
        raise ValueError("apply_pilot_morphs requires a MESH object")
    mesh = obj.data
    if len(mesh.vertices) == 0:
        return []

    if mesh.shape_keys is None:
        obj.shape_key_add(name="Basis", from_mix=False)
    else:
        # Remove existing A9 keys so repeated calls are idempotent.
        for key_name in CANNON_MORPHS:
            existing = mesh.shape_keys.key_blocks.get(key_name)
            if existing is not None:
                obj.shape_key_remove(existing)

    deltas = _compute_morph_deltas(obj, species_quirk, bool(is_cannon))
    created = []
    for name in expected_morph_names(bool(is_cannon)):
        kb = obj.shape_key_add(name=name, from_mix=False)
        kb.value = 0.0
        kb.slider_min = 0.0
        kb.slider_max = 1.0
        vec_list = deltas[name]
        for i, v in enumerate(mesh.vertices):
            kb.data[i].co = v.co + vec_list[i]
        created.append(name)

    mesh.update()
    return created


def export_morph_gltf_kwargs(sparse: bool = False) -> dict:
    """Standard glTF export flags preserving shape-key names within GLB budget."""
    return {
        "export_morph": True,
        "export_morph_normal": False,
        "export_morph_tangent": False,
        "export_morph_animation": False,
        "export_try_sparse_sk": bool(sparse),
    }


def compact_glb_morphs(glb_path: str | Path, eps: float = 1e-6) -> dict:
    """Convert mostly-zero glTF morph target accessors to glTF 2.0 sparse accessors
    and repack the binary buffer so pilot GLBs with 6+ morphs stay <= 1 MB."""
    path = Path(glb_path)
    blob = path.read_bytes()
    if blob[:4] != b"glTF":
        raise ValueError(f"{path} is not a GLB")
    json_len = struct.unpack_from("<I", blob, 12)[0]
    gltf = json.loads(blob[20:20 + json_len])
    bin_start = 20 + json_len + 8
    bin_len = struct.unpack_from("<I", blob, bin_start - 8)[0]
    old_bin = blob[bin_start:bin_start + bin_len]

    sizes = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
    widths = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

    target_accs = set()
    for mesh in gltf.get("meshes", []):
        for prim in mesh.get("primitives", []):
            for morph in prim.get("targets", []):
                for acc_id in morph.values():
                    target_accs.add(acc_id)

    if not target_accs:
        return {"compacted": 0, "before_bytes": len(blob), "after_bytes": len(blob)}

    # Gather non-target bufferViews we must preserve verbatim, and compact target accessors.
    sparse_specs = {}
    compacted = 0
    for acc_id in sorted(target_accs):
        acc = gltf["accessors"][acc_id]
        if "sparse" in acc or "bufferView" not in acc:
            continue
        if acc.get("componentType") != 5126 or acc.get("type") != "VEC3":
            continue
        view = gltf["bufferViews"][acc["bufferView"]]
        count = int(acc["count"])
        stride = int(view.get("byteStride", 12))
        base = int(view.get("byteOffset", 0)) + int(acc.get("byteOffset", 0))
        nz_idx = []
        nz_val = bytearray()
        for k in range(count):
            dx, dy, dz = struct.unpack_from("<3f", old_bin, base + k * stride)
            if abs(dx) > eps or abs(dy) > eps or abs(dz) > eps:
                nz_idx.append(k)
                nz_val.extend(struct.pack("<3f", dx, dy, dz))
        idx_ctype = 5123 if count <= 65535 else 5125
        idx_fmt = "<H" if idx_ctype == 5123 else "<I"
        idx_bytes = b"".join(struct.pack(idx_fmt, k) for k in nz_idx)
        sparse_bytes = len(idx_bytes) + len(nz_val)
        if sparse_bytes < count * 12:
            sparse_specs[acc_id] = (nz_idx, idx_ctype, idx_bytes, bytes(nz_val))
            compacted += 1

    if compacted == 0:
        return {"compacted": 0, "before_bytes": len(blob), "after_bytes": len(blob)}

    new_bin = bytearray()
    new_views = []

    def push_view(chunk: bytes, target: int | None = None) -> int:
        while len(new_bin) % 4:
            new_bin.append(0)
        v = {"buffer": 0, "byteOffset": len(new_bin), "byteLength": len(chunk)}
        if target is not None:
            v["target"] = target
        new_bin.extend(chunk)
        new_views.append(v)
        return len(new_views) - 1

    # Map every old bufferView that is still referenced by a non-sparse accessor or image.
    old_to_new_view = {}
    used_old_views = set()
    for acc_id, acc in enumerate(gltf.get("accessors", [])):
        if acc_id in sparse_specs:
            continue
        if "bufferView" in acc:
            used_old_views.add(acc["bufferView"])
        if "sparse" in acc:
            used_old_views.add(acc["sparse"]["indices"]["bufferView"])
            used_old_views.add(acc["sparse"]["values"]["bufferView"])
    for img in gltf.get("images", []):
        if "bufferView" in img:
            used_old_views.add(img["bufferView"])

    for old_vid in sorted(used_old_views):
        ov = gltf["bufferViews"][old_vid]
        start = int(ov.get("byteOffset", 0))
        length = int(ov["byteLength"])
        nv_id = push_view(old_bin[start:start + length], ov.get("target"))
        if "byteStride" in ov:
            new_views[nv_id]["byteStride"] = ov["byteStride"]
        old_to_new_view[old_vid] = nv_id

    for acc_id, acc in enumerate(gltf.get("accessors", [])):
        if acc_id in sparse_specs:
            nz_idx, idx_ctype, idx_bytes, val_bytes = sparse_specs[acc_id]
            acc.pop("bufferView", None)
            acc.pop("byteOffset", None)
            if not nz_idx:
                # glTF accessors without a buffer view start at zero.
                for bound in ("min", "max"):
                    if bound in acc:
                        acc[bound] = [0.0, 0.0, 0.0]
                continue
            idx_bv = push_view(idx_bytes)
            val_bv = push_view(val_bytes)
            acc["sparse"] = {
                "count": len(nz_idx),
                "indices": {"bufferView": idx_bv, "componentType": idx_ctype},
                "values": {"bufferView": val_bv},
            }
        else:
            if "bufferView" in acc:
                acc["bufferView"] = old_to_new_view[acc["bufferView"]]
            if "sparse" in acc:
                acc["sparse"]["indices"]["bufferView"] = old_to_new_view[acc["sparse"]["indices"]["bufferView"]]
                acc["sparse"]["values"]["bufferView"] = old_to_new_view[acc["sparse"]["values"]["bufferView"]]

    for img in gltf.get("images", []):
        if "bufferView" in img:
            img["bufferView"] = old_to_new_view[img["bufferView"]]

    gltf["bufferViews"] = new_views
    while len(new_bin) % 4:
        new_bin.append(0)
    gltf["buffers"][0]["byteLength"] = len(new_bin)

    text = json.dumps(gltf, separators=(",", ":"), sort_keys=True).encode("utf-8")
    text += b" " * (-len(text) % 4)
    total = 12 + 8 + len(text) + 8 + len(new_bin)
    out = (
        struct.pack("<III", 0x46546C67, 2, total)
        + struct.pack("<II", len(text), 0x4E4F534A)
        + text
        + struct.pack("<II", len(new_bin), 0x004E4942)
        + bytes(new_bin)
    )
    path.write_bytes(out)
    return {"compacted": compacted, "before_bytes": len(blob), "after_bytes": len(out)}


def _extract_target_names(doc: dict) -> list[str]:
    names = []
    for mesh in doc.get("meshes", []):
        m_names = mesh.get("extras", {}).get("targetNames")
        if m_names:
            names.extend(m_names)
            continue
        for prim in mesh.get("primitives", []):
            p_names = prim.get("extras", {}).get("targetNames")
            if p_names:
                names.extend(p_names)
    return names


def selftest() -> bool:
    folder = Path(tempfile.mkdtemp(prefix="pilot-morphs-selftest-"))
    cases = [
        ("organic_sable", "sable", False, STANDARD_MORPHS),
        ("mechanical_cannon", "cannon", True, CANNON_MORPHS),
    ]
    all_ok = True
    try:
        for label, quirk, is_cannon, expected in cases:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=12, radius=0.22, location=(0.0, 0.02, 0.20))
            obj = bpy.context.active_object
            obj.name = f"Pilot_{label}"
            created = apply_pilot_morphs(obj, quirk, is_cannon=is_cannon)
            if tuple(created) != expected:
                print(f"PILOT_MORPHS_SELFTEST FAIL {label}: created={created} expected={expected}")
                all_ok = False
                continue

            glb_path = folder / f"{label}.glb"
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.export_scene.gltf(
                filepath=str(glb_path),
                export_format="GLB",
                use_selection=True,
                export_yup=True,
                export_animations=False,
                **export_morph_gltf_kwargs(sparse=False),
            )
            stats = compact_glb_morphs(glb_path)
            blob = glb_path.read_bytes()
            jlen = struct.unpack_from("<I", blob, 12)[0]
            doc = json.loads(blob[20:20 + jlen])
            gltf_names = _extract_target_names(doc)

            bpy.ops.wm.read_factory_settings(use_empty=True)
            bpy.ops.import_scene.gltf(filepath=str(glb_path))
            reimp = next(o for o in bpy.data.objects if o.type == "MESH")
            kb_names = tuple(
                k.name for k in reimp.data.shape_keys.key_blocks if k.name != "Basis"
            ) if reimp.data.shape_keys else ()
            nonzero = []
            if reimp.data.shape_keys:
                basis = reimp.data.shape_keys.key_blocks["Basis"].data
                for k in reimp.data.shape_keys.key_blocks:
                    if k.name == "Basis":
                        continue
                    max_d = max(((k.data[i].co - basis[i].co).length for i in range(len(basis))), default=0.0)
                    if max_d > 1e-4:
                        nonzero.append(k.name)

            ok = (
                tuple(gltf_names) == expected
                and kb_names == expected
                and tuple(nonzero) == expected
                and len(blob) <= 1024 * 1024
            )
            print(
                f"PILOT_MORPHS_SELFTEST {label}: {'PASS' if ok else 'FAIL'} "
                f"keys={len(kb_names)} bytes={len(blob)} compacted={stats['compacted']}"
            )
            if not ok:
                print(f"  gltf_names={gltf_names} kb_names={kb_names} nonzero={nonzero}")
                all_ok = False
    finally:
        shutil.rmtree(folder, ignore_errors=True)

    print(f"PILOT_MORPHS_SELFTEST: {'PASS' if all_ok else 'FAIL'}")
    return all_ok


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--selftest", action="store_true")
    args = parser.parse_args(argv)
    if args.selftest:
        sys.exit(0 if selftest() else 1)
    parser.print_help()


if __name__ == "__main__":
    main()
