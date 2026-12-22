"""Generate sketches/core-loop/assets/registry.d/look_hanging_rocks.json for all built hr_* assets."""
import glob
import json
import os

SKETCH_ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
HD_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "highdraft")
OUT_JSON = os.path.join(SKETCH_ROOT, "assets", "registry.d", "look_hanging_rocks.json")


def main():
    assets = []
    for path in sorted(glob.glob(os.path.join(HD_DIR, "hr_*.glb"))):
        name = os.path.basename(path)
        stem = name[:-4]
        is_plant = stem.startswith("hr_ledge_") or stem.startswith("hr_pine_")
        cls = "prop" if is_plant else "landform"
        assets.append({
            "id": stem,
            "path": f"res://assets/models/highdraft/{name}",
            "class": cls,
            "ships": True,
            "loader": "highdraft_skyline.gd (_place_rocks / WorldSurface.dress)",
            "provenance": {
                "recipe": "tools/blender/highdraft/build_hanging_rocks.py",
                "source": "authored procedural (CC0 project source; rock beds match src/core/rock_beds.gd)" if not is_plant else "Poly Haven CC0 scans (pine_tree_01, island_tree_01..03, grass_medium_01/02, shrub_02..04)",
                "licence": "CC0 1.0 Universal",
                "note": "World 3 jointed sandstone formation, textureless world_rock, COLOR_0 only." if not is_plant else "World 3 ledge vegetation instance.",
            },
        })
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as fh:
        json.dump({"assets": assets}, fh, indent=1)
        fh.write("\n")
    print(f"REGISTERED {len(assets)} hanging-rock assets -> {OUT_JSON}")


if __name__ == "__main__":
    main()
