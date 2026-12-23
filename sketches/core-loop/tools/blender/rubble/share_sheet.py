"""Points a driftwood GLB at the one wood sheet in place of the copy the exporter packs into it, which
the import would unpack into a picture of its own beside every model. Plain Python, no Blender:

  python3 -I tools/blender/rubble/share_sheet.py assets/models/rubble/w1_drift_*.glb
"""
import json
import os
import struct
import sys

SKETCH = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
SHEET = os.path.join(SKETCH, "assets", "textures", "rubble", "w1_drift_wood_albedo.jpg")


def share(path):
    """True if the file was changed. The packed picture has to be the sheet itself, byte for byte."""
    data = open(path, "rb").read()
    length = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + length])
    binary = data[28 + length:]
    packed = [image for image in gltf.get("images", []) if "bufferView" in image]
    if not packed:
        return False
    assert len(packed) == 1 and len(gltf["images"]) == 1, path + " holds more pictures than the sheet"
    index = packed[0].pop("bufferView")
    assert index == len(gltf["bufferViews"]) - 1, path + ": the picture is not the last thing in the file"
    view = gltf["bufferViews"].pop()
    start = view.get("byteOffset", 0)
    with open(SHEET, "rb") as sheet:
        assert binary[start:start + view["byteLength"]] == sheet.read(), path + " packs another picture"
    packed[0]["uri"] = os.path.relpath(SHEET, os.path.dirname(os.path.abspath(path))).replace(os.sep, "/")
    binary = binary[:start] + b"\0" * (-start % 4)
    gltf["buffers"][0]["byteLength"] = len(binary)
    text = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    text += b" " * (-len(text) % 4)
    total = 12 + 8 + len(text) + 8 + len(binary)
    with open(path, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(text), 0x4E4F534A) + text
                  + struct.pack("<II", len(binary), 0x004E4942) + binary)
    return True


if __name__ == "__main__":
    for name in sys.argv[1:]:
        print("shares the sheet" if share(name) else "already does", name)
