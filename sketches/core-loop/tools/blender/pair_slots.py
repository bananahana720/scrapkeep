"""Join two materials of a finished GLB into one draw. Plain Python with numpy, no Blender.

    python3 pair_slots.py flag   FILE FIRST SECOND     # both looks kept: COLOR_0 alpha is 1 on FIRST and 0 on SECOND
    python3 pair_slots.py plain  FILE FIRST SECOND NEW # near plain colours: NEW is halfway between them

With flag the new material is called FIRST+SECOND, and the game's shader reads the alpha to tell the two apart
(src/combat/elite_attachment_materials.gd). No vertex and no triangle changes. A second run changes nothing.
"""
import json
import struct
import sys

import numpy as np

TYPES = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read(path):
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    return doc, data[28 + size:]


def column(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    kind = np.dtype(TYPES[acc["componentType"]])
    width = WIDTHS[acc["type"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    step = view.get("byteStride", kind.itemsize * width)
    rows = np.ndarray((acc["count"], width), kind, blob, start, (step, kind.itemsize))
    return rows.copy()


def write(path, doc, columns):
    """columns: accessor index -> (rows, is it an index list)."""
    blob = bytearray()
    views = []
    for index, acc in enumerate(doc["accessors"]):
        rows, indices = columns[index]
        while len(blob) % 4:
            blob.append(0)
        raw = rows.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": 34963 if indices else 34962})
        blob += raw
        acc["bufferView"] = index
        acc.pop("byteOffset", None)
        acc["count"] = len(rows)
    while len(blob) % 4:
        blob.append(0)
    doc["bufferViews"] = views
    doc["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        out.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        out.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


def join(path, first, second, name, plain):
    doc, blob = read(path)
    names = [m["name"] for m in doc["materials"]]
    if first not in names or second not in names:
        print("PAIRED", path, "has nothing to join")
        return
    if doc.get("images"):
        raise SystemExit(path + ": a file with pictures of its own is not for this tool")
    pair = (names.index(first), names.index(second))
    columns, accessors = [], []

    def keep(rows, like, indices=False):
        acc = {k: v for k, v in like.items() if k in ("componentType", "type", "normalized")}
        if "min" in like and not indices:
            acc["min"], acc["max"] = rows.min(0).tolist(), rows.max(0).tolist()
        accessors.append(acc)
        columns.append((rows, indices))
        return len(accessors) - 1

    for mesh in doc["meshes"]:
        out = []
        for prim in mesh["primitives"]:
            attrs = {k: (column(doc, blob, a), doc["accessors"][a]) for k, a in prim["attributes"].items()}
            if not plain:
                colours = attrs["COLOR_0"][0]
                colours[:, 3] = 0 if prim.get("material") == pair[1] else np.iinfo(colours.dtype).max
            faces = column(doc, blob, prim["indices"]).astype("<u4")
            slot = prim.get("material")
            twin = next((o for o in out if o["slot"] in pair and slot in pair), None)
            if twin is None:
                out.append({"slot": slot, "attrs": attrs, "faces": faces, "rest": prim})
                continue
            faces = faces + len(twin["attrs"]["POSITION"][0])
            twin["attrs"] = {k: (np.concatenate([v[0], attrs[k][0]]), v[1]) for k, v in twin["attrs"].items()}
            twin["faces"] = np.concatenate([twin["faces"], faces])
        mesh["primitives"] = []
        for o in out:
            prim = dict(o["rest"])
            prim["attributes"] = {k: keep(rows, like) for k, (rows, like) in o["attrs"].items()}
            wide = len(o["attrs"]["POSITION"][0]) > 65535
            prim["indices"] = keep(o["faces"].astype("<u4" if wide else "<u2"),
                                   {"componentType": 5125 if wide else 5123, "type": "SCALAR"}, True)
            if o["slot"] in pair:
                prim["material"] = pair[0]
            mesh["primitives"].append(prim)

    one = doc["materials"][pair[0]]
    one["name"] = name
    if plain:
        looks = [doc["materials"][p]["pbrMetallicRoughness"] for p in pair]
        for key in ("metallicFactor", "roughnessFactor"):
            one["pbrMetallicRoughness"][key] = sum(look.get(key, 1.0) for look in looks) / 2
        one["pbrMetallicRoughness"]["baseColorFactor"] = [
            sum(both) / 2 for both in zip(*(look.get("baseColorFactor", [1, 1, 1, 1]) for look in looks))]
    del doc["materials"][pair[1]]
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            if prim.get("material", 0) > pair[1]:
                prim["material"] -= 1
    doc["accessors"] = accessors
    write(path, doc, columns)
    print("PAIRED", path, name)


def main(args):
    if len(args) == 4 and args[0] == "flag":
        join(args[1], args[2], args[3], args[2] + "+" + args[3], False)
    elif len(args) == 5 and args[0] == "plain":
        join(args[1], args[2], args[3], args[4], True)
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
