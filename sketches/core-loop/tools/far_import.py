"""Godot import settings for the files far_land.py and far_sky.py write. An existing file is left alone."""

from pathlib import Path

PICTURE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
compress/hdr_compression=0
compress/normal_map=0
mipmaps/generate=false
roughness/mode=0
process/fix_alpha_border=false
process/premult_alpha=false
process/hdr_as_srgb=false
process/size_limit=0
detect_3d/compress_to=0
"""
RAW = """[remap]

importer="image"
type="Image"

[params]

"""
MODEL = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

meshes/ensure_tangents=false
meshes/generate_lods=false
meshes/create_shadow_meshes=false
meshes/light_baking=0
meshes/force_disable_compression=true
animation/import=false
"""


def settings(path, kind):
    note = Path(str(path) + ".import")
    if note.exists():
        return
    note.write_text({
        "model": MODEL,
        "raw": RAW,
        "exact": PICTURE,
    }[kind])
