#!/usr/bin/env python3
"""Seats the Spillway's flowers on their plants.

The canyon relief models ship with each flower as a ten-faced diamond held above its pad. This
rewrites every such shape in the plant surface into an open cup of six petals whose foot touches
the nearest leaf. Running it again changes nothing.

    python3 tools/spillway_flower_cups.py assets/models/park/spillway_*.glb
"""

import json
import math
import struct
import sys

SURFACE = "SeepGarden"
PETALS = 6
FORMATS = {5121: ("B", 1), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def load(path):
    data = open(path, "rb").read()
    length = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + length]), data[28 + length:]


def read(doc, blob, index):
    accessor = doc["accessors"][index]
    view = doc["bufferViews"][accessor["bufferView"]]
    code, size = FORMATS[accessor["componentType"]]
    width = WIDTHS[accessor["type"]]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    stride = view.get("byteStride", size * width)
    return [struct.unpack_from("<%d%s" % (width, code), blob, start + stride * row) for row in range(accessor["count"])]


def save(path, doc, rows):
    """Writes the model with one tightly packed view per accessor."""
    blob = bytearray()
    views = []
    for index, accessor in enumerate(doc["accessors"]):
        code, size = FORMATS[accessor["componentType"]]
        width = WIDTHS[accessor["type"]]
        stride = (size * width + 3) // 4 * 4
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": stride * len(rows[index])}
        target = doc["bufferViews"][accessor["bufferView"]].get("target")
        if target:
            view["target"] = target
        if target == 34962 and stride != size * width:
            view["byteStride"] = stride
        if target == 34963:
            stride = size * width
            view["byteLength"] = stride * len(rows[index])
        for row in rows[index]:
            packed = struct.pack("<%d%s" % (width, code), *row)
            blob += packed + b"\0" * (stride - len(packed))
        blob += b"\0" * (-len(blob) % 4)
        accessor["bufferView"] = len(views)
        accessor.pop("byteOffset", None)
        accessor["count"] = len(rows[index])
        if "min" in accessor:
            accessor["min"] = [min(row[k] for row in rows[index]) for k in range(width)]
            accessor["max"] = [max(row[k] for row in rows[index]) for k in range(width)]
        views.append(view)
    doc["bufferViews"] = views
    doc["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def shapes(points, faces):
    """Groups triangles that touch at a point."""
    parent = {}

    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for face in faces:
        a, b, c = (points[i] for i in face)
        parent[find(a)] = find(b)
        parent[find(b)] = find(c)
    groups = {}
    for face in faces:
        groups.setdefault(find(points[face[0]]), []).append(face)
    return list(groups.values())


def cup(foot, radius):
    """Triangles of one flower as (corner, corner, corner, is_heart)."""
    def ring(turn, out, up):
        return (foot[0] + math.cos(turn) * out, foot[1] + up, foot[2] + math.sin(turn) * out)

    step = math.tau / PETALS
    heart = (foot[0], foot[1] + radius * 0.3, foot[2])
    tris = []
    for petal in range(PETALS):
        turn = step * petal
        left, right = ring(turn - step / 2, radius * 0.3, radius * 0.2), ring(turn + step / 2, radius * 0.3, radius * 0.2)
        wide_left, wide_right = ring(turn - step * 0.42, radius * 0.82, radius * 0.55), ring(turn + step * 0.42, radius * 0.82, radius * 0.55)
        tip = ring(turn, radius, radius * 0.72)
        tris += [(left, wide_left, wide_right, False), (left, wide_right, right, False), (wide_left, tip, wide_right, False)]
        tris.append((heart, left, right, True))
        tris.append((foot, right, left, False))
    return tris


def face_normal(a, b, c):
    u = [b[k] - a[k] for k in range(3)]
    v = [c[k] - a[k] for k in range(3)]
    n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
    length = math.sqrt(sum(x * x for x in n)) or 1.0
    return tuple(x / length for x in n)


def reseat(path):
    doc, blob = load(path)
    rows = [read(doc, blob, i) for i in range(len(doc["accessors"]))]
    seated = 0
    for mesh in doc["meshes"]:
        for surface in mesh["primitives"]:
            if "material" not in surface or doc["materials"][surface["material"]]["name"] != SURFACE:
                continue
            attributes = surface["attributes"]
            position, normal = attributes["POSITION"], attributes["NORMAL"]
            colour, uv = attributes["COLOR_0"], attributes["TEXCOORD_0"]
            top = {5121: 255.0, 5123: 65535.0, 5126: 1.0}[doc["accessors"][colour]["componentType"]]
            points = [tuple(round(x, 3) for x in p) for p in rows[position]]
            index = [row[0] for row in rows[surface["indices"]]]
            faces = [tuple(index[t:t + 3]) for t in range(0, len(index), 3)]
            warm = [c[0] / top > 0.35 and c[1] < c[0] * 0.6 and c[2] / top < 0.15 for c in rows[colour]]
            flowers = [group for group in shapes(points, [f for f in faces if all(warm[i] for i in f)])
                       if len(group) == 10 and len({points[i] for f in group for i in f}) == 7]
            if not flowers:
                continue
            gone = {face for group in flowers for face in group}
            faces = [f for f in faces if f not in gone]
            stems = [rows[position][i] for i in set(index) if not warm[i]]
            for group in flowers:
                own = [rows[position][i] for f in group for i in f]
                low = min(own, key=lambda p: p[1])
                foot = min(stems, key=lambda p: math.dist(p, low))
                foot = (foot[0], foot[1] - 0.01, foot[2])
                wide = max(max(p[k] for p in own) - min(p[k] for p in own) for k in (0, 2))
                radius = min(max(wide * 0.6, 0.07), 0.15)
                petal = rows[colour][group[0][0]]
                heart = (petal[0], type(petal[0])(min(petal[1] * 3.0 + top * 0.12, petal[0]))) + tuple(petal[2:])
                for a, b, c, is_heart in cup(foot, radius):
                    face = []
                    for corner in (a, b, c):
                        face.append(len(rows[position]))
                        rows[position].append(corner)
                        rows[normal].append(face_normal(a, b, c))
                        rows[colour].append(heart if is_heart else petal)
                        rows[uv].append(rows[uv][group[0][0]])
                    faces.append(tuple(face))
                seated += 1
            used = sorted({i for f in faces for i in f})
            slot = {old: new for new, old in enumerate(used)}
            for accessor in (position, normal, colour, uv):
                rows[accessor] = [rows[accessor][i] for i in used]
            rows[surface["indices"]] = [(slot[i],) for f in faces for i in f]
            if len(used) > 65535:
                doc["accessors"][surface["indices"]]["componentType"] = 5125
    if seated:
        save(path, doc, rows)
    return seated


if __name__ == "__main__":
    for model in sys.argv[1:]:
        count = reseat(model)
        if count:
            print("%s: %d flowers seated" % (model, count))
