"""Generate sketches/core-loop/assets/registry.d/look_litter.json for Part A litter assets."""
import glob
import json
import os

SKETCH_ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
OUT_JSON = os.path.join(SKETCH_ROOT, "assets", "registry.d", "look_litter.json")


def main():
    assets = []
    # Missing small rubble stones (w2_stone_*, w3_stone_*)
    for pat in ("w2_stone_*.glb", "w3_stone_*.glb"):
        for path in sorted(glob.glob(os.path.join(SKETCH_ROOT, "assets", "models", "rubble", pat))):
            name = os.path.basename(path)
            stem = name[:-4]
            assets.append({
                "id": stem,
                "path": f"res://assets/models/rubble/{name}",
                "class": "prop",
                "ships": True,
                "loader": "set_dressing.gd (WorldSurface.dress)",
                "provenance": {
                    "recipe": "tools/blender/litter/build_litter_scrap.py",
                    "source": "Poly Haven CC0 scans: rock_07, rock_09, namaqualand_boulder_05, stone_01",
                    "licence": "CC0 1.0 Universal",
                    "note": "Small loose rockfall stone filling size gap for set_dressing, textureless world_rock_loose, COLOR_0 only.",
                },
            })
    # Per-world scrap pieces
    for path in sorted(glob.glob(os.path.join(SKETCH_ROOT, "assets", "models", "litter", "*.glb"))):
        name = os.path.basename(path)
        stem = name[:-4]
        assets.append({
            "id": stem,
            "path": f"res://assets/models/litter/{name}",
            "class": "prop",
            "ships": True,
            "loader": "set_dressing.gd (PBR tile binding)",
            "provenance": {
                "recipe": "tools/blender/litter/build_litter_scrap.py",
                "source": "authored procedural (CC0 project source; textures from existing assets/textures/pbr/)",
                "licence": "CC0 1.0 Universal",
                "note": "Per-world scrap litter with real thickness and metre-scale UV0, placed only near worked sites.",
            },
        })
    # Reused plant tufts from t3/look-plants
    for name, src in (
        ("w1_bunchgrass_a.glb", "t3/look-plants authored procedural bunchgrass"),
        ("w1_sagebrush_a.glb", "t3/look-plants authored procedural sagebrush"),
    ):
        if os.path.exists(os.path.join(SKETCH_ROOT, "assets", "plants", name)):
            assets.append({
                "id": name[:-4],
                "path": f"res://assets/plants/{name}",
                "class": "prop",
                "ships": True,
                "loader": "set_dressing.gd (flora shaders)",
                "provenance": {
                    "recipe": "tools/blender/plants/models.py (origin/t3/look-plants)",
                    "source": src,
                    "licence": "CC0 1.0 Universal",
                    "note": "Reused vegetation tuft from look-plants branch.",
                },
            })
    for name in ("w1_bark.png", "w1_bark_n.png", "w1_leaf.png", "w1_leaf_n.png"):
        if os.path.exists(os.path.join(SKETCH_ROOT, "assets", "plants", name)):
            assets.append({
                "id": "plant_" + name[:-4],
                "path": f"res://assets/plants/{name}",
                "class": "texture",
                "ships": True,
                "loader": "set_dressing.gd (flora shaders)",
                "provenance": {
                    "recipe": "tools/blender/plants/textures.py (origin/t3/look-plants)",
                    "source": "t3/look-plants authored plant texture",
                    "licence": "CC0 1.0 Universal",
                    "note": "Shared texture for w1_bunchgrass_a / w1_sagebrush_a.",
                },
            })
    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as fh:
        json.dump({"assets": assets}, fh, indent=1)
        fh.write("\n")
    print(f"REGISTERED {len(assets)} litter assets -> {OUT_JSON}")


if __name__ == "__main__":
    main()
