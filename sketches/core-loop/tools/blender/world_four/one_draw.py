"""Folds a model's plain colours into one small picture, so that every moving part of it is one draw.

    python3 one_draw.py model.glb [part>into ...]

A part named before `>` is folded into the one after it: they move as one from then on, so both have to stand under the
same parent, or under parents that only shift them. Each colour is a column of PX pixels: colour, metal and roughness, glow.
"""
import json
import struct
import sys
import zlib

PX = 4
FLOAT = 5126
INDEX = {5121: "B", 5123: "H", 5125: "I"}


def png(columns):
    row = b"\0" + b"".join(bytes(c) * PX for c in columns)
    head = struct.pack(">IIBBBBB", len(columns) * PX, PX, 8, 2, 0, 0, 0)
    out = b"\x89PNG\r\n\x1a\n"
    for kind, data in ((b"IHDR", head), (b"IDAT", zlib.compress(row * PX, 9)), (b"IEND", b"")):
        out += struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return out


def byte(value):
    return max(0, min(255, round(value * 255)))


def srgb(value):
    return byte(12.92 * value if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055)


def glow_of(material):
    strength = material.get("extensions", {}).get("KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0)
    return [c * strength for c in material.get("emissiveFactor", [0, 0, 0])]


def read(path):
    with open(path, "rb") as f:
        data = f.read()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), data[28 + size:]


def values(doc, blob, index):
    accessor = doc["accessors"][index]
    view = doc["bufferViews"][accessor["bufferView"]]
    wide = 3 if accessor["type"] == "VEC3" else 1
    kind = "f" if accessor["componentType"] == FLOAT else INDEX[accessor["componentType"]]
    at = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    flat = struct.unpack_from("<%d%s" % (accessor["count"] * wide, kind), blob, at)
    return [flat[i:i + wide] for i in range(0, len(flat), wide)] if wide > 1 else list(flat)


def fold(path, joins):
    doc, blob = read(path)
    nodes = doc["nodes"]
    by_name = {node["name"]: i for i, node in enumerate(nodes)}
    parent = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}

    def shift(i):
        at = [0.0, 0.0, 0.0]
        while i in parent:
            assert "rotation" not in nodes[i] and "scale" not in nodes[i], nodes[i]["name"]
            at = [a + b for a, b in zip(at, nodes[i].get("translation", [0, 0, 0]))]
            i = parent[i]
        return at

    parts = {i: [(i, [0.0, 0.0, 0.0])] for i, node in enumerate(nodes) if "mesh" in node}
    for part, into in joins:
        a, b = by_name[part], by_name[into]
        parts[b].append((a, [x - y for x, y in zip(shift(a), shift(b))]))
        del parts[a]
    materials = doc["materials"]
    chunks, accessors, views, meshes = [], [], [], []

    def put(data, target=None):
        view = {"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        chunks.append(data + b"\0" * (-len(data) % 4))
        return len(views) - 1

    def add(rows, kind, form, code, target):
        flat = [x for row in rows for x in row] if kind != "SCALAR" else rows
        accessor = {"bufferView": put(struct.pack("<%d%s" % (len(flat), form), *flat), target), "componentType": code, "count": len(rows), "type": kind}
        if target == 34962 and kind == "VEC3":
            accessor["min"], accessor["max"] = [min(c) for c in zip(*rows)], [max(c) for c in zip(*rows)]
        accessors.append(accessor)
        return len(accessors) - 1

    for i, members in parts.items():
        spots, normals, uvs, order = [], [], [], []
        for member, off in members:
            for prim in doc["meshes"][nodes[member]["mesh"]]["primitives"]:
                start = len(spots)
                here = values(doc, blob, prim["attributes"]["POSITION"])
                spots += [[a + b for a, b in zip(spot, off)] for spot in here]
                normals += values(doc, blob, prim["attributes"]["NORMAL"])
                uvs += [((prim["material"] + 0.5) / len(materials), 0.5)] * len(here)
                order += [start + k for k in values(doc, blob, prim["indices"])]
        wide = ("I", 5125) if len(spots) > 65535 else ("H", 5123)
        meshes.append({"name": nodes[i]["name"], "primitives": [{"material": 0, "attributes": {
            "POSITION": add(spots, "VEC3", "f", FLOAT, 34962), "NORMAL": add(normals, "VEC3", "f", FLOAT, 34962),
            "TEXCOORD_0": add(uvs, "VEC2", "f", FLOAT, 34962)}, "indices": add(order, "SCALAR", *wide, 34963)}]})
        nodes[i]["mesh"] = len(meshes) - 1

    # Without the parts that went into others, and the empty parents they leave.
    gone = {by_name[part] for part, _into in joins}
    for i, node in enumerate(nodes):
        if "mesh" not in node and node.get("children") and set(node["children"]) <= gone:
            gone.add(i)
    kept = [i for i in range(len(nodes)) if i not in gone]
    new = {old: at for at, old in enumerate(kept)}
    for node in nodes:
        if "children" in node:
            node["children"] = [new[c] for c in node["children"] if c in new]
    for scene in doc["scenes"]:
        scene["nodes"] = [new[c] for c in scene["nodes"]]

    glow = [glow_of(m) for m in materials]
    brightest = max(max(g) for g in glow)
    how = [m["pbrMetallicRoughness"] for m in materials]
    pictures = {"colour": [[srgb(c) for c in h.get("baseColorFactor", [1, 1, 1, 1])[:3]] for h in how],
                "metal": [[0, byte(h.get("roughnessFactor", 1.0)), byte(h.get("metallicFactor", 1.0))] for h in how]}
    material = {"name": "colours", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}}}
    if brightest > 0:
        pictures["glow"] = [[srgb(c / brightest) for c in g] for g in glow]
        material |= {"emissiveTexture": {"index": 2}, "emissiveFactor": [1, 1, 1],
                     "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": brightest}}}
    images = [{"name": name, "mimeType": "image/png", "bufferView": put(png(columns))} for name, columns in pictures.items()]
    blob = b"".join(chunks)
    out = {"asset": doc["asset"], "scene": doc.get("scene", 0), "scenes": doc["scenes"], "nodes": [nodes[i] for i in kept],
           "meshes": meshes, "materials": [material], "accessors": accessors, "bufferViews": views, "images": images,
           "samplers": [{"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071}],
           "textures": [{"sampler": 0, "source": i} for i in range(len(images))], "buffers": [{"byteLength": len(blob)}]}
    if "extensions" in material:
        out["extensionsUsed"] = ["KHR_materials_emissive_strength"]
    text = json.dumps(out, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


if __name__ == "__main__":
    fold(sys.argv[1], [join.split(">") for join in sys.argv[2:]])
