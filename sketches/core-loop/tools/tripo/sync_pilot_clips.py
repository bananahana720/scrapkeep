#!/usr/bin/env python3
"""Sync all animation clips from authored pilot GLBs onto their Tripo siblings.

Usage:
  python3 sketches/core-loop/tools/tripo/sync_pilot_clips.py --check
  python3 sketches/core-loop/tools/tripo/sync_pilot_clips.py --pilots sable tarn cannon patch
"""

from __future__ import annotations

import argparse
import copy
import json
import math
from pathlib import Path
import struct
import sys

HERE = Path(__file__).resolve().parent
SKETCH = HERE.parents[1]
MODELS = SKETCH / "assets" / "models"
PILOTS = ("rivet", "sable", "kest", "tarn", "tally", "cannon", "patch")

FLOAT = 5126
COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
GLB_CAP = 1024 * 1024
ANIM_CAP = 300 * 1024


def read_glb(path: Path) -> tuple[dict, bytes]:
    blob = path.read_bytes()
    if blob[:4] != b"glTF":
        raise ValueError(f"{path} is not a GLB")
    json_len = struct.unpack_from("<I", blob, 12)[0]
    doc = json.loads(blob[20 : 20 + json_len])
    rest = 20 + json_len
    binary = b""
    if rest + 8 <= len(blob):
        bin_len = struct.unpack_from("<I", blob, rest)[0]
        binary = blob[rest + 8 : rest + 8 + bin_len]
    return doc, binary


def pack_glb(doc: dict, binary: bytes) -> bytes:
    text = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    text += b" " * (-len(text) % 4)
    data = binary + b"\0" * (-len(binary) % 4)
    total = 12 + 8 + len(text) + 8 + len(data)
    out = bytearray(struct.pack("<III", 0x46546C67, 2, total))
    out += struct.pack("<II", len(text), 0x4E4F534A) + text
    out += struct.pack("<II", len(data), 0x004E4942) + data
    return bytes(out)


def read_float_accessor(doc: dict, binary: bytes, index: int) -> list[tuple[float, ...]]:
    acc = doc["accessors"][index]
    if acc.get("componentType") != FLOAT:
        raise ValueError(f"accessor {index} is not FLOAT ({acc.get('componentType')})")
    width = COMPONENTS[acc["type"]]
    bv = doc["bufferViews"][acc["bufferView"]]
    if bv.get("byteStride") not in (None, 4 * width):
        raise ValueError(f"accessor {index} has unsupported byteStride {bv.get('byteStride')}")
    start = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    count = acc["count"]
    flat = struct.unpack_from(f"<{count * width}f", binary, start)
    return [flat[i * width : (i + 1) * width] for i in range(count)]


def _quat_conj(q: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    return (-q[0], -q[1], -q[2], q[3])


def _quat_mul(
    a: tuple[float, float, float, float], b: tuple[float, float, float, float]
) -> tuple[float, float, float, float]:
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def _quat_norm(q: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    mag = math.sqrt(sum(c * c for c in q))
    if mag < 1e-12:
        return (0.0, 0.0, 0.0, 1.0)
    return tuple(c / mag for c in q)  # type: ignore[return-value]


def _joint_map(doc: dict) -> dict[str, int]:
    skins = doc.get("skins", [])
    if len(skins) != 1:
        raise ValueError(f"expected 1 skin, found {len(skins)}")
    out: dict[str, int] = {}
    for idx in skins[0]["joints"]:
        name = doc["nodes"][idx].get("name", "")
        if not name:
            raise ValueError(f"unnamed joint node {idx}")
        out[name] = idx
    return out


def _rest_trs(node: dict) -> tuple[tuple[float, ...], tuple[float, ...], tuple[float, ...]]:
    t = tuple(float(x) for x in node.get("translation", (0.0, 0.0, 0.0)))
    r = tuple(float(x) for x in node.get("rotation", (0.0, 0.0, 0.0, 1.0)))
    s = tuple(float(x) for x in node.get("scale", (1.0, 1.0, 1.0)))
    return t, r, s


def _remap_values(
    rows: list[tuple[float, ...]],
    path: str,
    auth_rest: tuple[tuple[float, ...], tuple[float, ...], tuple[float, ...]],
    tripo_rest: tuple[tuple[float, ...], tuple[float, ...], tuple[float, ...]],
) -> list[tuple[float, ...]]:
    ta, ra, sa = auth_rest
    tt, rt, st = tripo_rest
    if path == "translation":
        if max(abs(tt[k] - ta[k]) for k in range(3)) <= 1e-7:
            return rows
        dx, dy, dz = tt[0] - ta[0], tt[1] - ta[1], tt[2] - ta[2]
        return [(r[0] + dx, r[1] + dy, r[2] + dz) for r in rows]
    if path == "rotation":
        if max(abs(rt[k] - ra[k]) for k in range(4)) <= 1e-7:
            return rows
        delta_rest = _quat_mul(rt, _quat_conj(ra))  # type: ignore[arg-type]
        return [_quat_norm(_quat_mul(delta_rest, r)) for r in rows]  # type: ignore[arg-type]
    if path == "scale":
        if max(abs(st[k] - sa[k]) for k in range(3)) <= 1e-7:
            return rows
        factors = [st[k] / sa[k] if abs(sa[k]) > 1e-12 else 1.0 for k in range(3)]
        return [(r[0] * factors[0], r[1] * factors[1], r[2] * factors[2]) for r in rows]
    raise ValueError(f"unsupported channel path {path}")


def _compact_non_anim(doc: dict, binary: bytes) -> tuple[dict, bytearray]:
    """Strip all animation accessors/bufferViews and pack remaining binary data cleanly."""
    if doc.get("images"):
        raise ValueError("embedded images are not expected in pilot Tripo GLBs")
    new_doc = copy.deepcopy(doc)
    new_doc["animations"] = []

    kept_acc_indices: list[int] = []
    acc_remap: dict[int, int] = {}

    def keep_acc(old_idx: int) -> int:
        if old_idx not in acc_remap:
            acc_remap[old_idx] = len(kept_acc_indices)
            kept_acc_indices.append(old_idx)
        return acc_remap[old_idx]

    for mesh in new_doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if "indices" in prim:
                prim["indices"] = keep_acc(prim["indices"])
            for attr, idx in list(prim.get("attributes", {}).items()):
                prim["attributes"][attr] = keep_acc(idx)
            for tgt in prim.get("targets", []):
                for attr, idx in list(tgt.items()):
                    tgt[attr] = keep_acc(idx)
    for skin in new_doc.get("skins", []):
        if "inverseBindMatrices" in skin:
            skin["inverseBindMatrices"] = keep_acc(skin["inverseBindMatrices"])

    new_bvs: list[dict] = []
    bv_remap: dict[int, int] = {}
    new_bin = bytearray()

    def copy_bv(old_bv_idx: int) -> int:
        if old_bv_idx in bv_remap:
            return bv_remap[old_bv_idx]
        old_bv = doc["bufferViews"][old_bv_idx]
        start = old_bv.get("byteOffset", 0)
        length = old_bv["byteLength"]
        while len(new_bin) % 4:
            new_bin.append(0)
        new_offset = len(new_bin)
        new_bin.extend(binary[start : start + length])
        bv_copy = dict(old_bv)
        bv_copy["buffer"] = 0
        bv_copy["byteOffset"] = new_offset
        bv_remap[old_bv_idx] = len(new_bvs)
        new_bvs.append(bv_copy)
        return bv_remap[old_bv_idx]

    new_accs: list[dict] = []
    for old_idx in kept_acc_indices:
        acc_copy = copy.deepcopy(doc["accessors"][old_idx])
        if "bufferView" in acc_copy:
            acc_copy["bufferView"] = copy_bv(acc_copy["bufferView"])
        if "sparse" in acc_copy:
            sp = acc_copy["sparse"]
            sp["indices"]["bufferView"] = copy_bv(sp["indices"]["bufferView"])
            sp["values"]["bufferView"] = copy_bv(sp["values"]["bufferView"])
        new_accs.append(acc_copy)

    new_doc["accessors"] = new_accs
    new_doc["bufferViews"] = new_bvs
    new_doc["buffers"] = [{"byteLength": len(new_bin)}]
    return new_doc, new_bin


def sync_glb(authored_path: Path, tripo_path: Path, updates: Path | None = None) -> tuple[bytes, dict]:
    auth_doc, auth_bin = read_glb(authored_path)
    tripo_doc, tripo_bin = read_glb(tripo_path)

    auth_joints = _joint_map(auth_doc)
    tripo_joints = _joint_map(tripo_doc)
    if set(auth_joints) != set(tripo_joints) or len(tripo_joints) != 25:
        raise ValueError(f"{tripo_path.name}: joint set mismatch with {authored_path.name}")

    new_doc, new_bin = _compact_non_anim(tripo_doc, tripo_bin)
    acc_cache: dict[tuple[str, bytes, bool], int] = {}

    def add_float_acc(rows: list[tuple[float, ...]], kind: str, with_minmax: bool) -> int:
        width = COMPONENTS[kind]
        raw = b"".join(struct.pack(f"<{width}f", *r) for r in rows)
        key = (kind, raw, with_minmax)
        if key in acc_cache:
            return acc_cache[key]
        while len(new_bin) % 4:
            new_bin.append(0)
        offset = len(new_bin)
        new_bin.extend(raw)
        bv_idx = len(new_doc["bufferViews"])
        new_doc["bufferViews"].append(
            {"buffer": 0, "byteOffset": offset, "byteLength": len(raw)}
        )
        acc: dict = {
            "bufferView": bv_idx,
            "componentType": FLOAT,
            "count": len(rows),
            "type": kind,
        }
        if with_minmax and rows:
            acc["min"] = [min(r[k] for r in rows) for k in range(width)]
            acc["max"] = [max(r[k] for r in rows) for k in range(width)]
        acc_idx = len(new_doc["accessors"])
        new_doc["accessors"].append(acc)
        acc_cache[key] = acc_idx
        return acc_idx

    anim_bytes = 0
    seen_anim_accs: set[int] = set()
    # A Blender round trip resamples the whole library, including actions the artist didn't touch.
    sources = {a["name"]: (a, auth_doc, auth_bin) for a in auth_doc["animations"]}
    if updates is not None:
        doc, buf = read_glb(updates)
        for action in doc["animations"]:
            if action["name"] not in sources:
                raise ValueError(f"Unrecognized pilot action {action['name']}")
            sources[action["name"]] = action, doc, buf
    for anim, auth_doc, auth_bin in sources.values():
        samplers_out: list[dict] = []
        channels_out: list[dict] = []
        for ch in anim["channels"]:
            target = ch["target"]
            src_node = target["node"]
            path = target["path"]
            jname = auth_doc["nodes"][src_node].get("name", "")
            if jname not in tripo_joints:
                raise ValueError(f"clip {anim.get('name')} targets non-joint node {jname!r}")
            dst_node = tripo_joints[jname]
            src_sampler = anim["samplers"][ch["sampler"]]
            times = read_float_accessor(auth_doc, auth_bin, src_sampler["input"])
            outputs = read_float_accessor(auth_doc, auth_bin, src_sampler["output"])
            remapped = _remap_values(
                outputs,
                path,
                _rest_trs(auth_doc["nodes"][src_node]),
                _rest_trs(tripo_doc["nodes"][dst_node]),
            )
            in_idx = add_float_acc(times, "SCALAR", True)
            out_kind = auth_doc["accessors"][src_sampler["output"]]["type"]
            out_idx = add_float_acc(remapped, out_kind, False)
            sampler_dict = {
                "input": in_idx,
                "output": out_idx,
                "interpolation": src_sampler.get("interpolation", "LINEAR"),
            }
            samplers_out.append(sampler_dict)
            channels_out.append(
                {
                    "sampler": len(samplers_out) - 1,
                    "target": {"node": dst_node, "path": path},
                }
            )
            seen_anim_accs.add(in_idx)
            seen_anim_accs.add(out_idx)
        new_doc["animations"].append(
            {
                "name": anim["name"],
                "samplers": samplers_out,
                "channels": channels_out,
            }
        )

    for idx in seen_anim_accs:
        acc = new_doc["accessors"][idx]
        anim_bytes += acc["count"] * COMPONENTS[acc["type"]] * 4

    new_doc["buffers"][0]["byteLength"] = len(new_bin)
    blob = pack_glb(new_doc, bytes(new_bin))
    if len(blob) > GLB_CAP:
        raise ValueError(f"{tripo_path.name}: size {len(blob)} exceeds {GLB_CAP} byte cap")
    if anim_bytes > ANIM_CAP:
        raise ValueError(f"{tripo_path.name}: animation data {anim_bytes} exceeds {ANIM_CAP} byte cap")
    info = {
        "clips": len(new_doc["animations"]),
        "glb_bytes": len(blob),
        "anim_bytes": anim_bytes,
    }
    return blob, info


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pilots", nargs="+", default=list(PILOTS), choices=list(PILOTS))
    parser.add_argument("--check", action="store_true", help="Verify authored poses and timing on every sibling")
    args = parser.parse_args(argv)

    stale: list[str] = []
    for pilot in args.pilots:
        authored = MODELS / f"pilot_{pilot}_anim.glb"
        tripo = MODELS / f"pilot_{pilot}_anim_tripo.glb"
        blob, info = sync_glb(authored, tripo)
        if args.check:
            if blob != tripo.read_bytes():
                stale.append(pilot)
                print(f"STALE {tripo.name}: pose or timing differs from {authored.name}")
            else:
                print(f"OK {tripo.name}")
            continue
        tripo.write_bytes(blob)
        print(
            f"SYNCED {tripo.name}: {info['clips']} clips, "
            f"{info['glb_bytes']} bytes, {info['anim_bytes']} anim bytes"
        )

    if args.check and stale:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
