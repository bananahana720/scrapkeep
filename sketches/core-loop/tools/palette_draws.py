#!/usr/bin/env python3
"""Folds the plain-coloured parts of a model into one draw.

Every material without a picture becomes one small square of two shared pictures, colour and
roughness with metal, and the parts that wore them become one part. The model looks as before.
Materials with a picture, and Camp's own camp_* slots that the game paints, stay as they are.

  python3 tools/palette_draws.py model.glb [more.glb ...]
"""

import json
import struct
import sys
import zlib
from pathlib import Path

SQUARE = 4


def png(rows):
    """8 bit RGB, one list of (r, g, b) a row."""
    raw = b"".join(b"\0" + bytes(v for pixel in row for v in pixel) for row in rows)
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    head = struct.pack(">IIBBBBB", len(rows[0]), len(rows), 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def srgb(v):
    return round(255 * (12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055))


def plain(material):
    skin = material.get("pbrMetallicRoughness", {})
    return (not any("exture" in key for key in [*skin, *material]) and not material.get("name", "").startswith("camp_")
            and material.get("alphaMode", "OPAQUE") == "OPAQUE" and not any(material.get("emissiveFactor", [])) and "extensions" not in material)


def fold(path):
    data = path.read_bytes()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    old = data[28 + size:]
    materials = doc.get("materials", [])
    slots = [k for k, m in enumerate(materials) if plain(m)]
    if len(slots) < 2:
        return None

    def read(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        code = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        assert view.get("byteStride", 0) in (0, wide * struct.calcsize(code)), "interleaved"
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return list(struct.unpack_from(f"<{a['count'] * wide}{code}", old, start))

    views, accessors, blob = [], [], bytearray()

    def add_view(raw, **more):
        blob.extend(b"\0" * (-len(blob) % 4))
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), **more})
        blob.extend(raw)
        return len(views) - 1

    def add(values, code, kind, target):
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[kind]
        row = {"bufferView": add_view(struct.pack(f"<{len(values)}{code}", *values), target=target),
               "componentType": {"B": 5121, "H": 5123, "I": 5125, "f": 5126}[code], "count": len(values) // wide, "type": kind}
        if kind == "VEC3":
            row["min"] = [min(values[i::3]) for i in range(3)]
            row["max"] = [max(values[i::3]) for i in range(3)]
        accessors.append(row)
        return len(accessors) - 1

    keep = [k for k in range(len(materials)) if k not in slots]
    place = {k: n for n, k in enumerate(keep)}
    palette = len(keep)
    for mesh in doc["meshes"]:
        parts, points, normals, spots, faces = [], [], [], [], []
        for part in mesh["primitives"]:
            given = part["attributes"]
            if part.get("material") in slots:
                first = len(points) // 3
                own = read(given["POSITION"])
                points += own
                normals += read(given["NORMAL"])
                spots += [(slots.index(part["material"]) + 0.5) / len(slots), 0.5] * (len(own) // 3)
                faces += [first + k for k in read(part["indices"])]
                continue
            fresh = {name: add(read(k), {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[doc["accessors"][k]["componentType"]], doc["accessors"][k]["type"], 34962)
                     for name, k in given.items()}
            line = read(part["indices"])
            parts.append({"attributes": fresh, "indices": add(line, "H" if max(line) < 65535 else "I", "SCALAR", 34963), "material": place[part["material"]]})
        if points:
            parts.append({"attributes": {"POSITION": add(points, "f", "VEC3", 34962), "NORMAL": add(normals, "f", "VEC3", 34962), "TEXCOORD_0": add(spots, "f", "VEC2", 34962)},
                          "indices": add(faces, "H" if max(faces) < 65535 else "I", "SCALAR", 34963), "material": palette})
        mesh["primitives"] = parts

    for image in doc.get("images", []):
        view = doc["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        image["bufferView"] = add_view(old[start:start + view["byteLength"]])
    colours, shines = [], []
    for k in slots:
        skin = materials[k].get("pbrMetallicRoughness", {})
        colours += [tuple(srgb(v) for v in skin.get("baseColorFactor", [1, 1, 1])[:3])] * SQUARE
        shines += [(255, round(255 * skin.get("roughnessFactor", 1)), round(255 * skin.get("metallicFactor", 1)))] * SQUARE
    images, samplers, textures = doc.setdefault("images", []), doc.setdefault("samplers", []), doc.setdefault("textures", [])
    samplers.append({"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071})
    for name, line in (("palette", colours), ("palette_orm", shines)):
        images.append({"bufferView": add_view(png([line] * SQUARE)), "mimeType": "image/png", "name": name})
        textures.append({"sampler": len(samplers) - 1, "source": len(images) - 1})
    doc["materials"] = [materials[k] for k in keep] + [{"name": "palette", "doubleSided": any(materials[k].get("doubleSided") for k in slots),
        "pbrMetallicRoughness": {"baseColorTexture": {"index": len(textures) - 2}, "metallicRoughnessTexture": {"index": len(textures) - 1}}}]
    doc["bufferViews"], doc["accessors"] = views, accessors
    blob.extend(b"\0" * (-len(blob) % 4))
    doc["buffers"] = [{"byteLength": len(blob)}]
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    body = struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    return len(slots)


def main():
    for name in sys.argv[1:]:
        done = fold(Path(name))
        print(f"{name}: {f'{done} plain materials in one draw' if done else 'nothing to fold'}")


if __name__ == "__main__":
    main()
