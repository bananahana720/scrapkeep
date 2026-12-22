"""Godot import settings for the files far_land.py and far_sky.py write. An existing file is left alone."""

from pathlib import Path

PICTURE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode={mode}
compress/high_quality={fine}
compress/hdr_compression=0
compress/normal_map=0
mipmaps/generate={mips}
roughness/mode=0
process/fix_alpha_border=false
process/premult_alpha=false
process/hdr_as_srgb=false
process/size_limit=0
detect_3d/compress_to=0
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
        "form": PICTURE.format(mode=2, fine="true", mips="true"),
        "one": PICTURE.format(mode=2, fine="false", mips="false"),
        "exact": PICTURE.format(mode=0, fine="false", mips="false"),
    }[kind])
