#!/usr/bin/env python3
"""One picture for all of Camp's story things and the traces beside the tracks, so that each is one draw.

`build` lays the pictures and the plain colours of these models onto one sheet, with a small second
picture for occlusion, roughness and metal. `fold` moves the finished models onto it: every part whose
picture or colour is on the sheet becomes one part, joined over all nodes that never move by themselves.
What cannot lie on it (see-through pictures, cloth that repeats both ways) stays a part of its own and
names its picture beside the others, so that Godot unpacks no copies.

  /usr/bin/python3 tools/story_sheet.py build
  python3 tools/story_sheet.py fold [--moving=Lever,HandMinute] model.glb [more.glb ...]

The recipes in tools/blender/camp/story fold what they export. A new plain colour goes to the END of
PLAIN, then `build`: models keep their places on the sheet only while the order stays.
"""

import json
import math
import os
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from palette_draws import plain, srgb  # noqa: E402

PICTURES = Path(__file__).resolve().parents[1] / "assets/textures/camp/story"
SHEET = "story_sheet.png"
SHINE = "story_sheet_orm.png"
SIDE = 2048
# How much smaller the second picture is.
SHINE_STEP = 8
GUTTER = 16
TILE = 512
# Grain runs across the sheet and repeats with it: name, top edge, roughness, metal.
STRIPS = {"oak_wood": (0, 0.80, 0.0), "pine_wood": (544, 0.82, 0.0)}
# Name: left and top edge of the cell with its gutter, the picture's size in it, roughness, metal.
CELLS = {
    "leather_glove": (0, 1088, 480, 0.80, 0.0),
    "leather_glove_palm": (512, 1088, 480, 0.86, 0.0),
    "tin_enamel": (1024, 1088, 480, 0.38, 0.35),
    "punch_card": (1536, 1088, 480, 0.90, 0.0),
    "oak_end_grain": (0, 1600, 256, 0.86, 0.0),
}
SQUARE = 64
SQUARES_AT = (320, 1600)
SQUARES_ACROSS = 27
# Colour as in the recipes (linear), roughness, metal.
PLAIN = [
    ((0.16, 0.16, 0.18), 0.52, 0.74),  # cast iron
    ((0.68, 0.67, 0.64), 0.30, 0.88),  # bare tin
    ((0.36, 0.19, 0.12), 0.82, 0.25),  # rust
    ((0.74, 0.72, 0.68), 0.36, 0.72),  # inside of a tin
    ((0.78, 0.74, 0.66), 0.28, 0.92),  # torch cut
    ((0.74, 0.56, 0.26), 0.32, 0.88),  # brass
    ((0.68, 0.56, 0.40), 0.90, 0.00),  # butcher paper
    ((0.58, 0.48, 0.32), 0.94, 0.00),  # twine
    ((0.80, 0.72, 0.56), 0.90, 0.00),  # card
    ((0.54, 0.34, 0.17), 0.88, 0.00),  # crust
    ((0.82, 0.71, 0.50), 0.92, 0.00),  # crumb
    ((0.24, 0.38, 0.16), 0.78, 0.00),  # leaf
    ((0.24, 0.38, 0.14), 0.82, 0.00),  # stem
    ((0.72, 0.58, 0.39), 0.90, 0.00),  # glove seam
    ((0.20, 0.12, 0.06), 0.92, 0.00),  # glove seam against the sky
    ((0.14, 0.13, 0.12), 0.94, 0.00),  # thread
    ((0.56, 0.49, 0.40), 0.96, 0.00),  # dust
    ((0.68, 0.16, 0.12), 0.62, 0.00),  # pencil red
    ((0.14, 0.14, 0.16), 0.42, 0.35),  # graphite
    ((0.50, 0.38, 0.22), 0.94, 0.00),  # string of a tin
    ((0.80, 0.75, 0.62), 0.92, 0.00),  # note paper
    ((0.22, 0.14, 0.09), 0.68, 0.00),  # wooden grip
    ((0.82, 0.77, 0.66), 0.26, 0.08),  # cream enamel
    ((0.14, 0.15, 0.17), 0.34, 0.55),  # enamel rim
    ((0.24, 0.10, 0.04), 0.08, 0.00),  # tea
]
NUMBER = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def square_at(k):
    return SQUARES_AT[0] + k % SQUARES_ACROSS * SQUARE, SQUARES_AT[1] + k // SQUARES_ACROSS * SQUARE


def build():
    import numpy
    from PIL import Image

    sheet = Image.new("RGB", (SIDE, SIDE), (128, 110, 90))
    shine = Image.new("RGB", (SIDE // SHINE_STEP, SIDE // SHINE_STEP), (255, 217, 0))

    def lay(box, rough, metal):
        shine.paste((255, round(255 * rough), round(255 * metal)), tuple(v // SHINE_STEP for v in box))

    for name, (top, rough, metal) in STRIPS.items():
        tile = Image.open(PICTURES / f"{name}.png").convert("RGB")
        assert tile.size == (TILE, TILE), name
        band = Image.new("RGB", (TILE, TILE + 2 * GUTTER))
        for y in (GUTTER - TILE, GUTTER, GUTTER + TILE):
            band.paste(tile, (0, y))
        for x in range(0, SIDE, TILE):
            sheet.paste(band, (x, top))
        lay((0, top, SIDE, top + band.height), rough, metal)
    for name, (left, top, size, rough, metal) in CELLS.items():
        tile = Image.open(PICTURES / f"{name}.png").convert("RGB").resize((size, size), Image.LANCZOS)
        whole = size + 2 * GUTTER
        # The gutter carries the picture's outermost row on.
        cell = Image.fromarray(numpy.pad(numpy.asarray(tile), ((GUTTER, GUTTER), (GUTTER, GUTTER), (0, 0)), "edge"))
        sheet.paste(cell, (left, top))
        lay((left, top, left + whole, top + whole), rough, metal)
    for k, (colour, rough, metal) in enumerate(PLAIN):
        x, y = square_at(k)
        sheet.paste(tuple(srgb(v) for v in colour), (x, y, x + SQUARE, y + SQUARE))
        lay((x, y, x + SQUARE, y + SQUARE), rough, metal)
    sheet.save(PICTURES / SHEET, optimize=True)
    shine.save(PICTURES / SHINE, optimize=True)


def square_of(material):
    skin = material["pbrMetallicRoughness"]
    wanted = [*skin.get("baseColorFactor", [1, 1, 1])[:3], skin.get("roughnessFactor", 1), skin.get("metallicFactor", 1)]
    for k, (colour, rough, metal) in enumerate(PLAIN):
        if all(abs(a - b) < 0.004 for a, b in zip(wanted, (*colour, rough, metal))):
            return k
    raise SystemExit(f"{material['name']}: {[round(v, 3) for v in wanted]} is not on the sheet; add it at the end of PLAIN and run build")


def pieces(points, spots, faces):
    """The corners that hang together in the picture, one list for each piece."""
    parent = list(range(len(points)))

    def find(k):
        while parent[k] != k:
            parent[k] = parent[parent[k]]
            k = parent[k]
        return k

    seen = {}
    for k, (p, s) in enumerate(zip(points, spots)):
        twin = seen.setdefault((*(round(v, 4) for v in p), *(round(v, 3) for v in s)), k)
        parent[find(k)] = find(twin)
    for a, b, c in faces:
        parent[find(a)] = find(b)
        parent[find(b)] = find(c)
    out = {}
    for k in range(len(points)):
        out.setdefault(find(k), []).append(k)
    return out.values()


def fitted(values):
    """Moved into 0 to 1. What is wider than that is drawn that much larger."""
    low, high = min(values), max(values)
    if low < 0.0 or high > 1.0:
        size = max(1.0, high - low)
        shift = min(low % 1.0, 1.0 - (high - low) / size)
        return [(v - low) / size + shift for v in values]
    return values


def on_strip(name, points, spots, faces):
    top = STRIPS[name][0] + GUTTER
    out = [None] * len(spots)
    for piece in pieces(points, spots, faces):
        left = math.floor(min(spots[k][0] for k in piece))
        for k, v in zip(piece, fitted([spots[k][1] for k in piece])):
            out[k] = ((spots[k][0] - left) * TILE / SIDE, (top + v * TILE) / SIDE)
    return out


def in_cell(name, points, spots, faces):
    left, top, size = CELLS[name][:3]
    out = [None] * len(spots)
    for piece in pieces(points, spots, faces):
        for k, u, v in zip(piece, *(fitted([spots[k][i] for k in piece]) for i in (0, 1))):
            out[k] = ((left + GUTTER + u * size) / SIDE, (top + GUTTER + v * size) / SIDE)
    return out


def matrix(node):
    if "matrix" in node:
        m = node["matrix"]
        return [[m[c * 4 + r] for c in range(4)] for r in range(3)]
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    s, t = node.get("scale", (1, 1, 1)), node.get("translation", (0, 0, 0))
    turn = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
            [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
            [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
    return [[*(turn[r][c] * s[c] for c in range(3)), t[r]] for r in range(3)]


def moved(m, v, w):
    return tuple(sum(m[r][c] * v[c] for c in range(3)) + m[r][3] * w for r in range(3))


def turned(m, n):
    # Normals under an uneven scale lean the other way.
    size = [sum(m[r][c] ** 2 for r in range(3)) for c in range(3)]
    out = moved([[m[r][c] / size[c] for c in range(3)] + [0] for r in range(3)], n, 0)
    long = math.sqrt(sum(v * v for v in out)) or 1.0
    return tuple(v / long for v in out)


def fold(path, moving=()):
    path = Path(path).resolve()
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    old = data[28 + size:]
    materials = doc["materials"]

    def read(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        code, wide = NUMBER[a["componentType"]], WIDE[a["type"]]
        assert view.get("byteStride", 0) in (0, wide * struct.calcsize(code)), "interleaved"
        line = struct.unpack_from(f"<{a['count'] * wide}{code}", old, view.get("byteOffset", 0) + a.get("byteOffset", 0))
        return line if wide == 1 else [line[k:k + wide] for k in range(0, len(line), wide)]

    def picture(material):
        look = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        return doc["images"][doc["textures"][look["index"]]["source"]]["name"] if look else None

    def place(part):
        """Which material of the finished model the part wears, and where its corners lie on the picture."""
        material = materials[part["material"]]
        name = picture(material)
        points, faces = read(part["attributes"]["POSITION"]), read(part["indices"])
        faces = [faces[k:k + 3] for k in range(0, len(faces), 3)]
        if name == Path(SHEET).stem:
            return -1, points, read(part["attributes"]["TEXCOORD_0"]), faces
        if name in STRIPS:
            return -1, points, on_strip(name, points, read(part["attributes"]["TEXCOORD_0"]), faces), faces
        if name in CELLS:
            return -1, points, in_cell(name, points, read(part["attributes"]["TEXCOORD_0"]), faces), faces
        if plain(material):
            x, y = square_at(square_of(material))
            return -1, points, [((x + SQUARE / 2) / SIDE, (y + SQUARE / 2) / SIDE)] * len(points), faces
        return part["material"], points, read(part["attributes"]["TEXCOORD_0"]), faces

    nodes = doc["nodes"]
    roots = doc["scenes"][doc.get("scene", 0)]["nodes"]
    assert len(roots) == 1 and "mesh" not in nodes[roots[0]] and not {"matrix", "rotation", "scale", "translation"} & nodes[roots[0]].keys(), "one empty root at rest"
    root = nodes[roots[0]]
    rest = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0]]
    groups = [({"name": f"{root['name']}_body"}, [])]

    def gather(node, stands, members):
        if "mesh" in node:
            members.append((stands, node["mesh"]))
        for child in (nodes[k] for k in node.get("children", [])):
            if child["name"] in moving:
                assert node is root, f"{child['name']} hangs below {node['name']}"
                groups.append(({k: v for k, v in child.items() if k not in ("mesh", "children")}, []))
                gather({k: v for k, v in child.items() if k != "name"}, rest, groups[-1][1])
            else:
                own = matrix(child)
                gather(child, [[sum(stands[r][i] * own[i][c] for i in range(3)) + (stands[r][3] if c == 3 else 0) for c in range(4)] for r in range(3)], members)

    gather(root, rest, groups[0][1])
    lost = set(moving) - {node["name"] for node, _ in groups}
    assert not lost, f"no node {lost}"

    views, accessors, blob = [], [], bytearray()

    def add(rows, code, kind, target):
        raw = struct.pack(f"<{len(rows) * WIDE[kind]}{code}", *(rows if kind == "SCALAR" else (v for row in rows for v in row)))
        blob.extend(b"\0" * (-len(blob) % 4))
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        row = {"bufferView": len(views) - 1, "componentType": {v: k for k, v in NUMBER.items()}[code], "count": len(rows), "type": kind}
        if kind == "VEC3":
            row["min"], row["max"] = ([f(p[i] for p in rows) for i in range(3)] for f in (min, max))
        accessors.append(row)
        return len(accessors) - 1

    worn, meshes, made = [], [], [{"name": root["name"], "children": list(range(1, len(groups) + 1))}]
    for node, members in groups:
        parts = {}
        for m, mesh in members:
            for part in doc["meshes"][mesh]["primitives"]:
                wears, points, spots, faces = place(part)
                corners, line = parts.setdefault(wears, ({}, []))
                normals = read(part["attributes"]["NORMAL"])
                own = [corners.setdefault((moved(m, p, 1), turned(m, n), tuple(s)), len(corners)) for p, n, s in zip(points, normals, spots)]
                line += [own[k] for face in faces for k in face]
        done = []
        for wears, (corners, line) in sorted(parts.items()):
            if wears not in worn:
                worn.append(wears)
            rows = list(corners)
            done.append({"attributes": {name: add([row[k] for row in rows], "f", kind, 34962)
                                        for k, (name, kind) in enumerate((("POSITION", "VEC3"), ("NORMAL", "VEC3"), ("TEXCOORD_0", "VEC2")))},
                         "indices": add(line, "H" if len(rows) < 65535 else "I", "SCALAR", 34963), "material": worn.index(wears)})
        meshes.append({"name": node["name"], "primitives": done})
        made.append({**node, "mesh": len(meshes) - 1})

    images = []

    def shows(name):
        file = PICTURES / name
        assert file.exists(), f"{file} is missing"
        uri = Path(os.path.relpath(file, path.parent)).as_posix()
        if uri not in images:
            images.append(uri)
        return {"index": images.index(uri)}

    looks = []
    for k in worn:
        if k == -1:
            looks.append({"name": "story_sheet", "doubleSided": True,
                          "pbrMetallicRoughness": {"baseColorTexture": shows(SHEET), "metallicRoughnessTexture": shows(SHINE)}})
            continue
        own = json.loads(json.dumps(materials[k]))
        own["pbrMetallicRoughness"]["baseColorTexture"] = shows(f"{picture(materials[k])}.png")
        looks.append(own)
    blob.extend(b"\0" * (-len(blob) % 4))
    doc = {"asset": doc["asset"], "scene": 0, "scenes": [{"name": "Scene", "nodes": [0]}], "nodes": made, "meshes": meshes, "materials": looks,
           "textures": [{"sampler": 0, "source": k} for k in range(len(images))], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
           "images": [{"name": Path(uri).stem, "uri": uri} for uri in images],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    body = struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    drawn = [doc["accessors"][p["indices"]]["count"] // 3 for mesh in meshes for p in mesh["primitives"]]
    corners = sum(doc["accessors"][p["attributes"]["POSITION"]]["count"] for mesh in meshes for p in mesh["primitives"])
    print(f"{path.name}: {sum(drawn)} triangles, {corners} vertices, {len(drawn)} draws")


def main():
    order, *names = sys.argv[1:] or [""]
    if order == "build":
        return build()
    if order != "fold":
        raise SystemExit(__doc__)
    moving = next((n.split("=", 1)[1].split(",") for n in names if n.startswith("--moving=")), ())
    for name in names:
        if not name.startswith("--"):
            fold(name, moving)


if __name__ == "__main__":
    main()
