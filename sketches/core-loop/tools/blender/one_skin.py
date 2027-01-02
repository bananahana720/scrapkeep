"""Folds parts of a model that move apart into one skin with a bone for each, so that all of them are one draw.

Every part hangs wholly on its own bone, so nothing bends. A bone stands where the part's origin stood, unturned, and has the
part's name. Several parts have to share one material, and no parent of theirs may be turned or scaled.
"""
import json
import struct

FLOAT = 5126
FORM = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", FLOAT: "f"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
ARRAY, ELEMENTS = 34962, 34963
# In the second picture place, above everything a real one holds: the first place and this one are where the spot was at rest.
AT_REST = 2.0


def read(path):
    with open(path, "rb") as f:
        data = f.read()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), data[28 + size:]


def write(path, doc, blob):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def rows(doc, blob, index):
    a = doc["accessors"][index]
    view = doc["bufferViews"][a["bufferView"]]
    wide, form = WIDE[a["type"]], FORM[a["componentType"]]
    step = view.get("byteStride", wide * struct.calcsize(form))
    at = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    return [struct.unpack_from("<%d%s" % (wide, form), blob, at + i * step) for i in range(a["count"])]


def fold(path, name, parts, middles=None, keeps_rest=False):
    """`parts`: the node of each part -> the name of its bone. `middles`: where a bone stands, if not at its part's origin.
    `keeps_rest`: every corner also carries where it was at rest (UV, UV2.x, and UV2.y = AT_REST), for a grain that stays on it."""
    doc, blob = read(path)
    nodes = doc["nodes"]
    parent = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}
    by_name = {node["name"]: i for i, node in enumerate(nodes)}

    def stands(i):
        at = [0.0, 0.0, 0.0]
        while i is not None:
            assert not {"rotation", "scale", "matrix"} & set(nodes[i]), nodes[i]["name"] + " is turned or scaled"
            at = [a + b for a, b in zip(at, nodes[i].get("translation", [0, 0, 0]))]
            i = parent.get(i)
        return at

    joined, kinds, order, bones = {}, {}, [], []
    materials = set()
    for k, (part, bone) in enumerate(parts.items()):
        i = by_name[part]
        at = stands(i)
        for prim in doc["meshes"][nodes[i]["mesh"]]["primitives"]:
            materials.add(prim.get("material"))
            start = len(joined.get("POSITION", []))
            for what, index in prim["attributes"].items():
                a = doc["accessors"][index]
                kind = (a["type"], a["componentType"], a.get("normalized", False))
                assert kinds.setdefault(what, kind) == kind, part + ": " + what
                here = rows(doc, blob, index)
                joined.setdefault(what, []).extend([tuple(x + y for x, y in zip(row, at)) for row in here] if what == "POSITION" else here)
            order += [start + row[0] for row in rows(doc, blob, prim["indices"])]
            joined.setdefault("JOINTS_0", []).extend([(k, 0, 0, 0)] * (len(joined["POSITION"]) - start))
        bones.append((bone, list(middles[part]) if middles else at))
    assert len(materials) == 1 and len({len(v) for v in joined.values()}) == 1, "the parts do not fit into one skin"
    kinds["JOINTS_0"] = ("VEC4", 5121, False)
    kinds["WEIGHTS_0"] = ("VEC4", FLOAT, False)
    joined["WEIGHTS_0"] = [(1.0, 0.0, 0.0, 0.0)] * len(joined["POSITION"])
    if keeps_rest:
        assert "TEXCOORD_0" not in joined
        kinds["TEXCOORD_0"] = kinds["TEXCOORD_1"] = ("VEC2", FLOAT, False)
        joined["TEXCOORD_0"] = [(x, y) for x, y, _z in joined["POSITION"]]
        joined["TEXCOORD_1"] = [(z, AT_REST) for _x, _y, z in joined["POSITION"]]

    # Only what is still used goes into the new file.
    chunks, views, accessors = [], [], []

    def put(data, target=None):
        view = {"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        chunks.append(data + b"\0" * (-len(data) % 4))
        return len(views) - 1

    def add(data, kind, code, normalized=False, target=ARRAY, bounds=False):
        flat = [x for row in data for x in row]
        a = {"bufferView": put(struct.pack("<%d%s" % (len(flat), FORM[code]), *flat), target), "componentType": code, "count": len(data), "type": kind}
        if normalized:
            a["normalized"] = True
        if bounds:
            a["min"], a["max"] = [min(c) for c in zip(*data)], [max(c) for c in zip(*data)]
        accessors.append(a)
        return len(accessors) - 1

    gone = {by_name[part] for part in parts}
    for i in range(len(nodes) - 1, -1, -1):
        up = parent.get(i)
        while up is not None and "mesh" not in nodes[up] and set(nodes[up].get("children", [])) <= gone:
            gone.add(up)
            up = parent.get(up)
    kept = [i for i in range(len(nodes)) if i not in gone]
    new = {old: at for at, old in enumerate(kept)}
    meshes = []
    for i in kept:
        node = nodes[i]
        if "children" in node:
            node["children"] = [new[c] for c in node["children"] if c in new]
        if "mesh" in node:
            mesh = doc["meshes"][node["mesh"]]
            for prim in mesh["primitives"]:
                for what, index in prim["attributes"].items():
                    a = doc["accessors"][index]
                    prim["attributes"][what] = add(rows(doc, blob, index), a["type"], a["componentType"], a.get("normalized", False), ARRAY, what == "POSITION")
                a = doc["accessors"][prim["indices"]]
                prim["indices"] = add(rows(doc, blob, prim["indices"]), "SCALAR", a["componentType"], target=ELEMENTS)
            meshes.append(mesh)
            node["mesh"] = len(meshes) - 1
    out = [nodes[i] for i in kept]
    roots = [new[i] for i in doc["scenes"][0]["nodes"] if i in new]
    first = len(out)
    out += [{"name": bone, "translation": at} for bone, at in bones]
    code = 5125 if len(joined["POSITION"]) > 65535 else 5123
    meshes.append({"name": name, "primitives": [{"material": materials.pop(), "indices": add([(k,) for k in order], "SCALAR", code, target=ELEMENTS),
                   "attributes": {what: add(data, *kinds[what], ARRAY, what == "POSITION") for what, data in joined.items()}}]})
    out.append({"name": name, "mesh": len(meshes) - 1, "skin": 0})
    added = list(range(first, len(out)))
    if len(roots) == 1 and "mesh" not in out[roots[0]]:
        out[roots[0]].setdefault("children", []).extend(added)
    else:
        roots += added
    back = [(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -x, -y, -z, 1) for _bone, (x, y, z) in bones]
    doc["skins"] = [{"name": name, "joints": added[:-1], "inverseBindMatrices": add(back, "MAT4", FLOAT, target=None)}]
    for image in doc.get("images", []):
        view = doc["bufferViews"][image["bufferView"]]
        image["bufferView"] = put(blob[view.get("byteOffset", 0):view.get("byteOffset", 0) + view["byteLength"]])
    doc.update(nodes=out, meshes=meshes, accessors=accessors, bufferViews=views, scenes=[{**doc["scenes"][0], "nodes": roots}])
    blob = b"".join(chunks)
    doc["buffers"] = [{"byteLength": len(blob)}]
    write(path, doc, blob)
