#!/usr/bin/env python3
"""Lay the sheet of plates (tools/plate_sheet.py) round the second park's pump. Requires numpy and scipy.

python3 tools/plate_uv.py assets/models/world_one

It writes UVs into the finished models, near and far, and changes nothing else in them: run it after the Blender
recipes flume_pump_*.py. A whole number of tiles goes round each pipe, so the sheet meets itself. Rows of plates end at
the cast rings of the bell. What is small, such as a strap or a bolt, lies in the middle of one plate.
"""

import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

TILE = 4.0
SMALL = 1.0
# Middle of a plate on the sheet.
CALM = np.array([0.25, 0.10])
BOOM = [(1.3, 0.0), (3.2, 0.7), (6.0, 1.35), (9.0, 1.6), (12.0, 1.35), (14.2, 0.7), (15.5, -0.3), (16.0, -1.8)]
ELBOW = [(2.5, 0.0), (3.3, 0.35), (3.7, 1.4), (3.4, 2.7), (2.4, 3.6), (1.0, 3.95), (0.2, 4.0), (0.0, 4.3)]
# Height on the bell and how many rows of plates lie below it.
BELL = ([-0.6, 0.72, 2.02, 3.74, 4.86, 5.3], [-1.2, 1.0, 3.0, 5.0, 6.0, 6.5])
# What each part is: the axis it is round, and the tiles that go about it.
ROUND = {
    "Bell": ("y", 6), "Column": ("y", 2), "Core": ("y", 4), "Whistle": ("y", 2), "WhistleCap": ("y", 2),
    "OutletShort": ("z", 2), "OutletLong": ("z", 2), "Horn": ("x", 3), "Cap": ("x", 3),
}
# The wheel that hands and hooks rub bright and the small lamps keep their own look.
MODELS = ["arm", "bell", "boom", "column", "core", "horn", "outlet", "whistle"]


def box(p, n):
    """Seen from the side a face turns to most. Down a wall is down on the sheet."""
    side = np.abs(n).argmax(1)
    u = np.where(side == 0, p[:, 2], p[:, 0])
    v = np.where(side == 1, p[:, 2], -p[:, 1])
    return np.column_stack([u, v])


def along(path, p):
    """Way along a path in the XY plane, the angle about it, and the distance from it."""
    path = np.array(path)
    steps = np.diff(path, axis=0)
    length = np.linalg.norm(steps, axis=1)
    from_start = np.concatenate([[0.0], np.cumsum(length)])
    best = np.full(len(p), np.inf)
    way, lean = np.zeros(len(p)), np.zeros(len(p))
    for i, (a, d, l) in enumerate(zip(path, steps, length)):
        d = d / l
        t = np.clip((p[:, :2] - a) @ d, 0.0, l)
        off = p[:, :2] - a - t[:, None] * d
        far = np.hypot(np.linalg.norm(off, axis=1), p[:, 2])
        nearer = far < best - 1e-6
        best[nearer] = far[nearer]
        way[nearer] = from_start[i] + t[nearer]
        lean[nearer] = (off @ np.array([-d[1], d[0]]))[nearer]
    return way, np.arctan2(p[:, 2], lean), best


def islands(corners):
    """Which connected piece of the mesh each face belongs to."""
    _, spot = np.unique(np.round(corners.reshape(-1, 3), 3), axis=0, return_inverse=True)
    spot = spot.reshape(-1, 3)
    a, b = np.concatenate([spot[:, 0], spot[:, 1]]), np.concatenate([spot[:, 1], spot[:, 2]])
    size = spot.max() + 1
    _, piece = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(size, size)), directed=False)
    return piece[spot[:, 0]]


def wrap(angle):
    """The three corners of a face on the same turn round the pipe."""
    return angle[:, :1] + (angle - angle[:, :1] + np.pi) % (2.0 * np.pi) - np.pi


def lay(name, corners):
    """UV for each corner of each face."""
    faces = len(corners)
    flat = corners.reshape(-1, 3)
    normal = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-12)
    uv = box(flat, np.repeat(normal, 3, 0)).reshape(faces, 3, 2) / TILE
    piece = islands(corners)
    for i in np.unique(piece):
        mine = piece == i
        points = corners[mine].reshape(-1, 3)
        if np.sort(np.ptp(points, axis=0))[1] < SMALL:
            uv[mine] += CALM - uv[mine].reshape(-1, 2).mean(0)
            continue
        if name == "Boom" or (name == "Horn" and points[:, 1].max() > 3.5 and np.ptp(points[:, 2]) < 1.5):
            way, angle, _ = along(BOOM if name == "Boom" else ELBOW, points)
            uv[mine] = np.stack([wrap(angle.reshape(-1, 3)) / (2.0 * np.pi), way.reshape(-1, 3) / 3.3], -1)
        elif name in ROUND:
            axis, tiles = ROUND[name]
            a, b, c = {"x": (2, 1, 0), "y": (0, 2, 1), "z": (0, 1, 2)}[axis]
            around = wrap(np.arctan2(corners[mine][..., b], corners[mine][..., a])) / (2.0 * np.pi) * tiles
            out = np.hypot(corners[mine][..., a], corners[mine][..., b])
            up = corners[mine][..., c]
            if name == "Bell":
                down = -np.interp(up, *BELL) / 4.0
            else:
                # A cone is longer than it is high.
                down = -(up + np.where(np.ptp(up, 1) < 1e-3, 0.0, 1.0)[:, None] * 0.35 * (out.max() - out)) / (2.0 * np.pi * np.median(out) / tiles)
            level = np.abs(normal[mine][:, c]) > 0.9
            uv[mine] = np.where(level[:, None, None], uv[mine], np.stack([around, down], -1))
    return uv


def read(path):
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20 : 20 + size]), raw[28 + size :]


KIND = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def write(path):
    doc, data = read(path)
    blobs, views, accessors = [], [], []

    def table(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        kind, wide = KIND[a["componentType"]], WIDTH[a["type"]]
        return np.frombuffer(data, kind, a["count"] * wide, start).reshape(a["count"], wide), a

    def keep(values, like, kind, target):
        views.append({"buffer": 0, "byteOffset": sum(map(len, blobs)), "byteLength": values.nbytes, "target": target})
        blobs.append(values.tobytes() + b"\0" * (-values.nbytes % 4))
        entry = {k: like[k] for k in ("componentType", "normalized") if k in like}
        entry.update(bufferView=len(views) - 1, count=len(values), type=kind)
        if kind == "VEC3":
            entry.update(min=values.min(0).tolist(), max=values.max(0).tolist())
        accessors.append(entry)
        return len(accessors) - 1

    for mesh in doc["meshes"]:
        for part in mesh["primitives"]:
            index = table(part["indices"])[0].astype(np.int64).ravel()
            steel = doc["materials"][part["material"]]["name"] == "hot_steel"
            told = {k: table(i) for k, i in part["attributes"].items() if k != "TEXCOORD_0"}
            corners = told["POSITION"][0][index].reshape(-1, 3, 3).astype(np.float64)
            # Glass and lamps wear no sheet, and the game tells by the missing UV.
            uv = lay(mesh["name"], corners).reshape(-1, 2).astype(np.float32) if steel else np.zeros((len(index), 2), np.float32)
            # One vertex for each old one and each place it has on the sheet.
            key = np.column_stack([index, np.round(uv * 8192.0).astype(np.int64)])
            _, first, fresh = np.unique(key, axis=0, return_index=True, return_inverse=True)
            fresh = fresh.ravel()
            part["attributes"] = {k: keep(t[index[first]], a, a["type"], 34962) for k, (t, a) in told.items()}
            if steel:
                part["attributes"]["TEXCOORD_0"] = keep(uv[first], {"componentType": 5126}, "VEC2", 34962)
            small = len(first) < 65536
            part["indices"] = keep(fresh.astype(np.uint16 if small else np.uint32)[:, None], {"componentType": 5123 if small else 5125}, "SCALAR", 34963)
            print(f"{path.stem} {mesh['name']}: {len(told['POSITION'][0])} -> {len(first)} vertices")
    doc["bufferViews"], doc["accessors"] = views, accessors
    body = b"".join(blobs)
    doc["buffers"] = [{"byteLength": len(body)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    head = struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(body))
    path.write_bytes(head + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(body), b"BIN\0") + body)


if __name__ == "__main__":
    for model in MODELS:
        for end in ("", "_lod60"):
            write(Path(sys.argv[1]) / f"flume_pump_{model}{end}.glb")
