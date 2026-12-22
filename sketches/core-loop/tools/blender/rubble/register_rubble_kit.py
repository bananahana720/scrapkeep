"""Generate sketches/core-loop/assets/registry.d/look_rubble_kit.json for all built rubble/spire/driftwood assets."""
import json
import os

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
RUBBLE_DIR = os.path.join(ROOT, "assets", "models", "rubble")
OUT_JSON = os.path.join(ROOT, "assets", "registry.d", "look_rubble_kit.json")

SOURCES = {
    "w1_block_a": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_boulder_05"], "W1 sandstone block, flat beds, sharp fresh breaks (B=0), textureless world_rock.", 3100),
    "w1_block_b": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_boulder_03"], "W1 sandstone block, flat beds, sharp fresh breaks (B=0), textureless world_rock.", 3100),
    "w1_block_c": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_boulder_04"], "W1 sandstone block, flat beds, sharp fresh breaks (B=0), textureless world_rock.", 3100),
    "w1_block_d": ("tools/blender/rubble/build_w1_rubble.py", ["boulder_01"], "W1 sandstone block, flat beds, sharp fresh breaks (B=0), textureless world_rock.", 3100),
    "w1_stone_a": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_boulder_05"], "W1 sandstone stone (1.58 m), textureless world_rock.", 0),
    "w1_stone_b": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_boulder_06"], "W1 sandstone stone (1.88 m, +solid), textureless world_rock.", 0),
    "w1_stone_c": ("tools/blender/rubble/build_w1_rubble.py", ["rock_07"], "W1 sandstone stone (1.16 m), textureless world_rock.", 0),
    "w1_stone_d": ("tools/blender/rubble/build_w1_rubble.py", ["stone_01"], "W1 sandstone stone (0.92 m), textureless world_rock.", 0),
    "w1_scree_a": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_stones_01", "namaqualand_rocks_01", "rock_07", "rock_09", "stone_01"], "W1 sandstone scree heap (6x4 m, 74 stones, flat below, no solid), textureless world_rock.", 5100),
    "w1_scree_b": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_stones_01", "namaqualand_rocks_01", "rock_07", "rock_09", "stone_01"], "W1 sandstone scree heap (8x5 m, 96 stones, flat below, no solid), textureless world_rock.", 5100),
    "w1_scree_c": ("tools/blender/rubble/build_w1_rubble.py", ["namaqualand_stones_01", "namaqualand_rocks_01", "rock_07", "rock_09", "stone_01"], "W1 sandstone scree heap (10x6 m, 118 stones, flat below, no solid), textureless world_rock.", 5100),
    "w1_spire_a": ("tools/blender/rubble/build_w1_spires_drift.py", ["namaqualand_boulder_03", "namaqualand_boulder_04", "namaqualand_boulder_05"], "W1 standing sandstone spire (8 m high, overhanging cap, pinched neck), visual replacement for anchor_hoodoo_a, textureless world_rock.", 3100),
    "w1_spire_b": ("tools/blender/rubble/build_w1_spires_drift.py", ["namaqualand_cliff_01", "namaqualand_boulder_03", "namaqualand_boulder_06", "boulder_01"], "W1 standing sandstone spire (11 m high, overhanging cap, pinched neck), visual replacement for anchor_hoodoo_b, textureless world_rock.", 3100),
    "w1_spire_c": ("tools/blender/rubble/build_w1_spires_drift.py", ["namaqualand_cliff_01", "boulder_01", "namaqualand_boulder_04", "namaqualand_boulder_05", "namaqualand_boulder_03"], "W1 standing sandstone spire (14 m high, overhanging cap, pinched neck), visual replacement for anchor_hoodoo_c, textureless world_rock.", 3100),
    "w1_drift_a": ("tools/blender/rubble/build_w1_spires_drift.py", ["dead_tree_trunk_02", "dead_tree_trunk", "dry_branches_medium_01"], "W1 flood driftwood tangle (4.8 m) with reeds & broken plank, shared 1024 wood sheet.", 3100),
    "w1_drift_b": ("tools/blender/rubble/build_w1_spires_drift.py", ["dead_tree_trunk_02", "dead_tree_trunk", "dry_branches_medium_01"], "W1 flood driftwood tangle (6.4 m) with reeds & faded sign board, shared 1024 wood sheet.", 3100),
    "w1_drift_c": ("tools/blender/rubble/build_w1_spires_drift.py", ["dead_tree_trunk_02", "dead_tree_trunk", "tree_stump_01", "dry_branches_medium_01"], "W1 flood driftwood tangle (7.8 m) with reeds & broken plank, shared 1024 wood sheet.", 3100),
    "w2_column_a": ("tools/blender/rubble/build_w2_w3_rubble.py", [], "W2 irregular 6-sided basalt columns, upright cluster of five (procedural columnar jointing), textureless world_rock.", 3100),
    "w2_column_b": ("tools/blender/rubble/build_w2_w3_rubble.py", [], "W2 irregular 6-sided fallen basalt columns pair (procedural columnar jointing), textureless world_rock.", 3100),
    "w2_column_c": ("tools/blender/rubble/build_w2_w3_rubble.py", [], "W2 irregular 6-sided snapped basalt stubs (procedural columnar jointing), textureless world_rock.", 3100),
    "w2_column_d": ("tools/blender/rubble/build_w2_w3_rubble.py", [], "W2 irregular 6-sided long fractured basalt column (5.8 m, procedural columnar jointing), textureless world_rock.", 3100),
    "w2_block_a": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_boulder_04"], "W2 sharp volcanic basalt/cinder block, textureless world_rock.", 3100),
    "w2_block_b": ("tools/blender/rubble/build_w2_w3_rubble.py", ["boulder_01"], "W2 sharp volcanic basalt/cinder block, textureless world_rock.", 3100),
    "w2_block_c": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_boulder_03"], "W2 sharp volcanic basalt/cinder block, textureless world_rock.", 3100),
    "w2_scree_a": ("tools/blender/rubble/build_w2_w3_rubble.py", ["rock_07", "rock_09", "namaqualand_rocks_01", "namaqualand_stones_01"], "W2 sharp basalt/cinder scree heap (6x4 m, 76 shards, no solid), textureless world_rock.", 5100),
    "w2_scree_b": ("tools/blender/rubble/build_w2_w3_rubble.py", ["rock_07", "rock_09", "namaqualand_rocks_01", "namaqualand_stones_01"], "W2 sharp basalt/cinder scree heap (8x5 m, 98 shards, no solid), textureless world_rock.", 5100),
    "w2_scree_c": ("tools/blender/rubble/build_w2_w3_rubble.py", ["rock_07", "rock_09", "namaqualand_rocks_01", "namaqualand_stones_01"], "W2 sharp basalt/cinder scree heap (10x6 m, 120 shards, no solid), textureless world_rock.", 5100),
    "w3_slab_a": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_boulder_05", "namaqualand_boulder_03"], "W3 pale wind-worn slabs lying like books (2.8 m), textureless world_rock.", 3100),
    "w3_slab_b": ("tools/blender/rubble/build_w2_w3_rubble.py", ["boulder_01", "namaqualand_boulder_04", "namaqualand_boulder_06"], "W3 pale wind-worn slabs lying like books (4.0 m), textureless world_rock.", 3100),
    "w3_slab_c": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_boulder_03", "namaqualand_boulder_05"], "W3 pale wind-worn slabs lying like books (4.9 m), textureless world_rock.", 3100),
    "w3_slab_d": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_boulder_04", "boulder_01"], "W3 pale wind-worn slabs lying like books (3.3 m), textureless world_rock.", 3100),
    "w3_cap_a": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_boulder_05", "namaqualand_boulder_03"], "W3 balanced cap rock on narrow neck (4.5 m), textureless world_rock.", 3100),
    "w3_cap_b": ("tools/blender/rubble/build_w2_w3_rubble.py", ["namaqualand_cliff_01", "boulder_01"], "W3 balanced cap rock on narrow neck (6.1 m), textureless world_rock.", 3100),
}


def source_str(scans):
    if not scans:
        return "authored procedural (CC0 project source)"
    if len(scans) == 1:
        return f"Poly Haven CC0: https://polyhaven.com/a/{scans[0]}"
    return "Poly Haven CC0 scans: " + ", ".join(scans)


def main():
    assets = []
    # Shared driftwood atlas texture
    wood_tex = os.path.join(ROOT, "assets", "textures", "rubble", "w1_drift_wood_albedo.jpg")
    if os.path.exists(wood_tex):
        assets.append({
            "id": "w1_drift_wood_albedo",
            "path": "res://assets/textures/rubble/w1_drift_wood_albedo.jpg",
            "class": "texture",
            "ships": True,
            "loader": "shared 1024x1024 albedo sheet for w1_drift_a..c (look-rubble-kit)",
            "provenance": {
                "recipe": "tools/blender/rubble/build_w1_spires_drift.py",
                "source": "Poly Haven CC0 scans: dead_tree_trunk, dead_tree_trunk_02, root_cluster_01, dry_branches_medium_01",
                "licence": "CC0 1.0 Universal",
                "note": "Shared 1024x1024 driftwood texture sheet (see w1_drift_wood_albedo.jpg.LICENSE.txt)."
            }
        })

    for stem, (recipe, scans, note, exc_tris) in SOURCES.items():
        base_glb = os.path.join(RUBBLE_DIR, f"{stem}.glb")
        if not os.path.exists(base_glb):
            continue
        for suffix in ("", "_lod1", "_lod2", "_solid"):
            glb = os.path.join(RUBBLE_DIR, f"{stem}{suffix}.glb")
            if not os.path.exists(glb):
                continue
            aid = f"{stem}{suffix}"
            entry = {
                "id": aid,
                "path": f"res://assets/models/rubble/{aid}.glb",
                "class": "prop",
                "ships": True,
                "loader": "rubble instancing kit (look-rubble-kit, placed by look-cliffs)" + (" & anchor_hoodoo visual override" if stem.startswith("w1_spire_") and suffix == "" else ""),
                "provenance": {
                    "recipe": recipe,
                    "source": source_str(scans),
                    "licence": "CC0 1.0 Universal",
                    "note": (f"Closed collision solid for {stem} (within 0.2 m of LOD0). " if suffix == "_solid" else "") + note,
                },
            }
            if suffix == "" and exc_tris > 0:
                entry["exception"] = {"tris": exc_tris, "verts": exc_tris * 3, "draws": 1}
                entry["exception_why"] = f"Rubble kit LOD0 target is {exc_tris - 100} tris per brief (single draw)."
            assets.append(entry)

    with open(OUT_JSON, "w", encoding="utf-8") as fh:
        json.dump({"assets": assets}, fh, indent=1)
        fh.write("\n")
    print(f"REGISTERED {len(assets)} rubble assets -> {OUT_JSON}")


if __name__ == "__main__":
    main()
