"""Name what every face of a Tripo park prop is made of.

python3 tools/tripo/name_stuff.py prop_tripo.glb prop_lod1_tripo.glb ... [--stuff "b7ada4=wood,e05836=paint"]

The park props carry their material on the corners, in the alpha of COLOR_0 (STUFFS in tools/blender/park/props/kit.py),
and scripts/prop-stuff.test.mjs refuses a prop without one. The other scripts here give a mesh flat colours only, so run
this on their output last. Each face takes the stuff of the nearest named colour. Without --stuff those are the kit's
palette, petrol and oxide, which fits a mesh whose faces were snapped to it. Name the colours of any other mesh: this
prints each one it found, what it took it for, and how far off that was.
"""
import argparse
import ast
import json
from pathlib import Path
import struct

import numpy as np

KIT = Path(__file__).resolve().parents[1] / "blender" / "park" / "props" / "kit.py"
TYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def kit_tables():
    """STUFFS, STUFF_STEPS and the palette, read from the kit's text: the kit itself only loads inside Blender."""
    found, palette = {}, {"365754": "paint", "9b513a": "paint"}
    for node in ast.parse(KIT.read_text()).body:
        if isinstance(node, ast.Assign) and ast.unparse(node.targets[0]) in ("STUFFS", "STUFF_STEPS"):
            found[ast.unparse(node.targets[0])] = ast.literal_eval(node.value)
        if isinstance(node, ast.Expr) and ast.unparse(node).startswith("C.update("):
            for call in node.value.args[0].values:
                stuff, colours = (ast.literal_eval(a) for a in call.args)
                palette.update({c: stuff for c in colours.values()})
    return found["STUFFS"], found["STUFF_STEPS"], palette


def srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def name_file(path, named, codes, steps):
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    gltf, data = json.loads(raw[20:20 + size]), raw[28 + size:]
    (mesh,) = gltf["meshes"]
    (prim,) = mesh["primitives"]

    def read(i):
        acc = gltf["accessors"][i]
        view = gltf["bufferViews"][acc["bufferView"]]
        assert "byteStride" not in view, path.name + ": interleaved buffers"
        width = WIDTHS[acc["type"]]
        at = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return np.frombuffer(data, TYPES[acc["componentType"]], acc["count"] * width, at).reshape(-1, width)

    columns = {k: read(i) for k, i in prim["attributes"].items()}
    faces = read(prim["indices"]).reshape(-1, 3)
    colour = columns["COLOR_0"]
    assert colour.dtype == np.dtype("<u2") and colour.shape[1] == 4, path.name + ": COLOR_0 is not 16-bit RGBA"
    of_face = srgb(colour[faces][:, :, :3].mean(axis=1) / 65535)
    names = list(named)
    table = np.array([[int(n[i:i + 2], 16) / 255 for i in (0, 2, 4)] for n in names])
    gap = np.linalg.norm(of_face[:, None] - table[None], axis=2)
    nearest = gap.argmin(axis=1)
    code = np.array([codes[named[n]] for n in names])[nearest]
    # A corner that two stuffs share becomes two.
    keys, back = np.unique(np.stack([faces.ravel(), np.repeat(code, 3)], axis=1), axis=0, return_inverse=True)
    columns = {k: v[keys[:, 0]].copy() for k, v in columns.items()}
    columns["COLOR_0"][:, 3] = np.round(keys[:, 1] / steps * 65535)
    chunks, views = [], []
    for key, i in [*prim["attributes"].items(), ("", prim["indices"])]:
        values = columns[key] if key else back.reshape(-1, 1).astype("<u2" if len(keys) < 65535 else "<u4")
        gltf["accessors"][i].update(bufferView=len(views), count=len(values),
                                    componentType=next(t for t, d in TYPES.items() if np.dtype(d) == values.dtype))
        gltf["accessors"][i].pop("byteOffset", None)
        block = values.tobytes()
        views.append({"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(block), "target": 34962 if key else 34963})
        chunks.append(block + b"\0" * (-len(block) % 4))
    gltf["bufferViews"] = views
    body = b"".join(chunks)
    gltf["buffers"] = [{"byteLength": len(body)}]
    head = json.dumps(gltf, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    path.write_bytes(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(head) + len(body), len(head), b"JSON") + head
                     + struct.pack("<I4s", len(body), b"BIN\0") + body)
    print(path.name, len(faces), "faces")
    for n in np.unique(nearest):
        mine = nearest == n
        mean = (of_face[mine].mean(axis=0) * 255).round().astype(int)
        print("  #%02x%02x%02x" % tuple(mean), "%5d faces -> %-5s as #%s, off by up to %.2f" % (
            mine.sum(), named[names[n]], names[n], gap[mine, n].max()))


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("files", nargs="+", type=Path)
    ap.add_argument("--stuff", default="")
    opts = ap.parse_args()
    stuffs, stuff_steps, colours = kit_tables()
    if opts.stuff:
        colours = dict(item.strip().lstrip("#").split("=") for item in opts.stuff.split(","))
        unknown = set(colours.values()) - set(stuffs)
        if unknown:
            raise SystemExit("name_stuff: unknown stuff %s, want %s" % (sorted(unknown), ", ".join(stuffs)))
    for file in opts.files:
        name_file(file, colours, stuffs, stuff_steps)
