"""One draw for a small prop: folds a model's flat materials and its one textured material into an atlas.

    python3 tools/one_material.py assets/models/camp/story/lunch_tin_closed.glb

Run after the model's builder. The left half of the atlas is the textured material's picture, the right half a block
per flat material; a second small picture holds each region's roughness (green) and metal (blue), so every point keeps
its colour and shine. Geometry is unchanged. Godot unpacks both pictures beside the model; list new ones in the registry.
"""
import json
import struct
import sys
import zlib


def read_png(data):
    """8-bit RGB or RGBA, not interlaced, as Blender writes it -> (width, height, rows of RGB bytearrays)."""
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    at, body = 8, b""
    while at < len(data):
        size = struct.unpack_from(">I", data, at)[0]
        tag, chunk = data[at + 4:at + 8], data[at + 8:at + 8 + size]
        if tag == b"IHDR":
            width, height, depth, kind, _, _, lace = struct.unpack(">IIBBBBB", chunk)
            assert depth == 8 and kind in (2, 6) and lace == 0, "8-bit RGB or RGBA only"
            step = 3 if kind == 2 else 4
        elif tag == b"IDAT":
            body += chunk
        at += 12 + size
    raw, stride = zlib.decompress(body), width * step
    rows, above = [], bytearray(stride)
    for y in range(height):
        how, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for x in range(stride):
            a = line[x - step] if x >= step else 0
            b = above[x]
            c = above[x - step] if x >= step else 0
            if how == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
            elif how:
                line[x] = (line[x] + (a, b, (a + b) // 2)[how - 1]) & 255
        above = line
        rows.append(bytearray(v for i in range(0, stride, step) for v in line[i:i + 3]))
    return width, height, rows


def write_png(rows):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    head = struct.pack(">IIBBBBB", len(rows[0]) // 3, len(rows), 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", head) + chunk(b"IDAT", zlib.compress(b"".join(b"\x00" + bytes(r) for r in rows), 9)) + chunk(b"IEND", b"")


def srgb(linear):
    return round(255 * (linear * 12.92 if linear <= 0.0031308 else 1.055 * linear ** (1 / 2.4) - 0.055))


def merge(path):
    data = open(path, "rb").read()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    binary = data[28 + size:]

    def view(i):
        v = doc["bufferViews"][i]
        return binary[v.get("byteOffset", 0):][:v["byteLength"]]

    def read(i):
        a = doc["accessors"][i]
        code = {5123: "H", 5125: "I", 5126: "f"}[a["componentType"]]
        count = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        step = doc["bufferViews"][a["bufferView"]].get("byteStride", struct.calcsize(code) * count)
        raw = view(a["bufferView"])[a.get("byteOffset", 0):]
        return [struct.unpack_from("<%d%s" % (count, code), raw, step * e) for e in range(a["count"])]

    assert len(doc["meshes"]) == 1 and len(doc["images"]) == 1, "one mesh and one picture expected"
    mesh = doc["meshes"][0]
    materials = doc["materials"]
    textured = [i for i, m in enumerate(materials) if "baseColorTexture" in m["pbrMetallicRoughness"]]
    assert len(textured) == 1, "one textured material expected"
    flat = [i for i in range(len(materials)) if i not in textured]
    wide, high, picture = read_png(view(doc["images"][0]["bufferView"]))

    # The picture is rolled down so that UVs reaching just above it (they wrap) stay inside its half.
    uvs = {p["material"]: read(p["attributes"]["TEXCOORD_0"]) for p in mesh["primitives"]}
    lift = max(0, -int(min(v for _, v in uvs[textured[0]]) * high - 1)) if min(v for _, v in uvs[textured[0]]) < 0 else 0
    assert max(v for _, v in uvs[textured[0]]) + lift / high <= 1.0, "the textured UVs span more than the picture"
    assert all(0.0 <= u <= 1.0 for u, _ in uvs[textured[0]]), "textured u outside the picture"

    block = wide // max(1, len(flat))
    atlas = []
    finish = materials[textured[0]]["pbrMetallicRoughness"]
    for y in range(high):
        row = picture[(y - lift) % high]
        line = bytearray(row) + bytearray(row[:3 * 32])
        for n, i in enumerate(flat):
            colour = materials[i]["pbrMetallicRoughness"].get("baseColorFactor", [1, 1, 1, 1])
            start = 32 if n == 0 else 0
            line += bytes(srgb(c) for c in colour[:3]) * ((block if n + 1 < len(flat) else wide - block * n) - start)
        atlas.append(line)
    shine = []
    for y in range(64):
        line = bytearray()
        for x in range(128):
            i = textured[0] if x < 64 else flat[min(len(flat) - 1, (x - 64) * len(flat) // 64)]
            pbr = materials[i]["pbrMetallicRoughness"]
            line += bytes((255, round(255 * pbr.get("roughnessFactor", 1)), round(255 * pbr.get("metallicFactor", 1))))
        shine.append(line)

    positions, normals, coords, indices = [], [], [], []
    for p in mesh["primitives"]:
        base = len(positions)
        positions += read(p["attributes"]["POSITION"])
        normals += read(p["attributes"]["NORMAL"])
        if p["material"] == textured[0]:
            coords += [(u / 2, v + lift / high) for u, v in uvs[p["material"]]]
        else:
            n = flat.index(p["material"])
            middle = (wide + block * n + block / 2) / (2 * wide)
            coords += [(middle, 0.5)] * len(uvs[p["material"]])
        indices += [base + i[0] for i in read(p["indices"])]

    pictures = [write_png(atlas), write_png(shine)]
    chunks, views, accessors = [], [], []

    def add(payload, target=None):
        offset = sum(len(c) for c in chunks)
        chunks.append(payload + b"\x00" * (-len(payload) % 4))
        views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(payload), **({"target": target} if target else {})})
        return len(views) - 1

    def column(rows, code, component, kind, target, **extra):
        payload = b"".join(struct.pack("<%d%s" % (len(r), code), *r) for r in rows)
        accessors.append({"bufferView": add(payload, target), "componentType": component, "count": len(rows), "type": kind, **extra})
        return len(accessors) - 1

    primitive = {
        "attributes": {
            "POSITION": column(positions, "f", 5126, "VEC3", 34962,
                               min=[min(p[k] for p in positions) for k in range(3)], max=[max(p[k] for p in positions) for k in range(3)]),
            "NORMAL": column(normals, "f", 5126, "VEC3", 34962),
            "TEXCOORD_0": column(coords, "f", 5126, "VEC2", 34962),
        },
        "indices": column([(i,) for i in indices], "H" if len(positions) < 65536 else "I", 5123 if len(positions) < 65536 else 5125, "SCALAR", 34963),
        "material": 0,
    }
    name = materials[textured[0]]["name"]
    doc["images"] = [{"bufferView": add(png), "mimeType": "image/png", "name": n}
                     for png, n in zip(pictures, (doc["images"][0]["name"], name.split("_")[0] + "_finish"))]
    doc["textures"] = [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}]
    doc["materials"] = [{"name": name, "doubleSided": materials[textured[0]].get("doubleSided", False), "pbrMetallicRoughness": {
        "baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}}}]
    mesh["primitives"] = [primitive]
    doc["accessors"], doc["bufferViews"] = accessors, views
    body = b"".join(chunks)
    doc["buffers"] = [{"byteLength": len(body)}]
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head
                           + struct.pack("<I4s", len(body), b"BIN\x00") + body)
    for png, image in zip(pictures, doc["images"]):
        open(path[:-4] + "_" + image["name"] + ".png", "wb").write(png)
    print(f"{path}: {len(materials)} materials in 1 draw, {len(indices) // 3} triangles")


if __name__ == "__main__":
    for model in sys.argv[1:]:
        merge(model)
