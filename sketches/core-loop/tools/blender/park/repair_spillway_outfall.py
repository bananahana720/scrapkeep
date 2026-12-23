"""Repeatable repair for spillway_outfall.glb (no original Blender recipe in tools/blender/).

Takes the middle outlet out of its Foundry surface: the ball rides through it, and sluice_mouth.py draws what lies
there now. Takes the Outlet surface out whole: those are the jets of the four falls, and the yard is dry. Every other
triangle keeps its bytes. Plain Python, no Blender:

  python3 sketches/core-loop/tools/blender/park/repair_spillway_outfall.py
"""
import json
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
GLB = os.path.join(HERE, "..", "..", "..", "assets", "models", "park", "spillway_outfall.glb")
# World metres: everything connected that lies wholly inside is the middle outlet.
HALF_WIDE = 20.0
FROM_Z = 611.0
SIZE = {5121: 1, 5123: 2, 5125: 4, 5126: 4}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
INDEX = {5121: "B", 5123: "H", 5125: "I"}


def pieces(points, faces):
    """Vertex groups joined by a triangle or by lying on the same spot."""
    parent = list(range(len(points)))

    def root(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    spot = {}
    for i, p in enumerate(points):
        key = tuple(round(v, 3) for v in p)
        parent[root(i)] = root(spot.setdefault(key, i))
    for a, b, c in faces:
        parent[root(a)] = root(b)
        parent[root(b)] = root(c)
    found = {}
    for i in range(len(points)):
        found.setdefault(root(i), []).append(i)
    return found.values()


def main():
    raw = open(GLB, "rb").read()
    size = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20 + size])
    data = raw[28 + size:]
    views = [data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in doc["bufferViews"]]
    names = [m["name"] for m in doc["materials"]]
    parts = doc["meshes"][0]["primitives"]
    for jets in [p for p in parts if names[p["material"]] == "Outlet"]:
        parts.remove(jets)
    part = next(p for p in parts if names[p["material"]] == "Foundry")
    move = doc["nodes"][0]["translation"]

    def rows(index):
        a = doc["accessors"][index]
        assert not a.get("byteOffset") and "byteStride" not in doc["bufferViews"][a["bufferView"]]
        step = SIZE[a["componentType"]] * WIDE[a["type"]]
        return [views[a["bufferView"]][i * step:(i + 1) * step] for i in range(a["count"])]

    points = [tuple(v + m for v, m in zip(struct.unpack("<3f", r), move)) for r in rows(part["attributes"]["POSITION"])]
    kind = INDEX[doc["accessors"][part["indices"]]["componentType"]]
    flat = [struct.unpack("<" + kind, r)[0] for r in rows(part["indices"])]
    faces = [flat[i:i + 3] for i in range(0, len(flat), 3)]
    gone, taken = set(), 0
    for group in pieces(points, faces):
        if all(abs(points[i][0]) < HALF_WIDE and points[i][2] > FROM_Z for i in group):
            gone.update(group)
            taken += 1
    kept = [i for i in range(len(points)) if i not in gone]
    new = {old: i for i, old in enumerate(kept)}

    def store(index, blobs):
        a = doc["accessors"][index]
        views[a["bufferView"]] = b"".join(blobs)
        a["count"] = len(blobs)

    for index in part["attributes"].values():
        old = rows(index)
        store(index, [old[i] for i in kept])
    place = doc["accessors"][part["attributes"]["POSITION"]]
    local = [struct.unpack("<3f", r) for r in rows(part["attributes"]["POSITION"])]
    place["min"] = [min(p[c] for p in local) for c in range(3)]
    place["max"] = [max(p[c] for p in local) for c in range(3)]
    store(part["indices"], [struct.pack("<" + kind, new[i]) for f in faces if f[0] not in gone for i in f])

    # Only what a surface still uses goes back into the file.
    out, accessors, buffer_views = b"", [], []
    for used in parts:
        for holder, key in [(used["attributes"], k) for k in used["attributes"]] + [(used, "indices")]:
            entry = doc["accessors"][holder[key]]
            view, blob = doc["bufferViews"][entry["bufferView"]], views[entry["bufferView"]]
            holder[key], entry["bufferView"] = len(accessors), len(buffer_views)
            view["byteOffset"], view["byteLength"] = len(out), len(blob)
            accessors.append(entry)
            buffer_views.append(view)
            out += blob + b"\0" * (-len(blob) % 4)
    doc["accessors"], doc["bufferViews"] = accessors, buffer_views
    doc["materials"] = [m for m in doc["materials"] if m["name"] != "Outlet"]
    doc["buffers"][0]["byteLength"] = len(out)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(GLB, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(out), b"BIN\0") + out)
    print("took out %d pieces, %d triangles; %d left" % (taken, sum(f[0] in gone for f in faces), sum(f[0] not in gone for f in faces)))


if __name__ == "__main__":
    main()
