#!/usr/bin/env python3
"""Turns build_all.sh's AMBIENT_EXPORT rows into a registry.d fragment (rows sorted by path).

By default emits the duplicate-free NB3 in-place rebuild fragment (`assets/registry.d/nb3_wildlife.json`,
preserving existing `ambient_life.json` registry ids without duplication in `fold_registry.py`).
Pass `--full` to emit full `assets` rows (for regenerating `ambient_life.json`).

  python3 registry_fragment.py BUILD_LOG > assets/registry.d/nb3_wildlife.json
  python3 registry_fragment.py --full BUILD_LOG > assets/registry.d/ambient_life.json
"""
import json
import sys


def main():
    argv = sys.argv[1:]
    full = "--full" in argv
    paths = [a for a in argv if not a.startswith("--")]
    exports = []
    for line in open(paths[0]):
        if not line.startswith("AMBIENT_EXPORT "):
            continue
        exports.append(json.loads(line[len("AMBIENT_EXPORT "):]))
    exports.sort(key=lambda r: r["file"])
    if full:
        rows = []
        for r in exports:
            stem = r["file"][:-4]
            rows.append({
                "id": "ambient_" + stem,
                "path": "res://assets/models/ambient/" + r["file"],
                "class": "ambient",
                "ships": True,
                "loader": "src/core/ambient_kinds.gd",
                "provenance": {
                    "recipe": "tools/blender/ambient/%s.py" % r["kind"],
                    "note": "Ambient life kit (PR-15 Tier-1 earth/slate rebuild). Authored procedurally in this repository "
                             "(tools/blender/ambient/_life.py), one skinned mesh, one vertex-colour material with UVMap and "
                             "edge=0.0, clips idle, move and react baked in; palette, height and triangle band read from "
                             "src/core/ambient_kinds.gd. sha256 " + r["sha256"],
                },
            })
        print(json.dumps({"assets": rows}, indent=1))
        return
    rebuilt = [
        {
            "path": "res://assets/models/ambient/" + r["file"],
            "kind": r["kind"],
            "tris": r["tris"],
            "verts": r["verts"],
            "draws": r["draws"],
            "joints": r["joints"],
            "sha256": r["sha256"],
            "reference": "NB3 PR-01B ambient_%s_ref.png" % r["kind"],
        }
        for r in exports
    ]
    doc = {
        "assets": [],
        "note": "PR-15 sculptural NB3 rebuilds of all 11 Tier-1 desaturated earth/slate ambient wildlife and local civilian "
                "species across Worlds 1, 2, and 3 (all 11 GLBs rebuilt in place; existing ambient_life.json registry ids "
                "preserved without duplication).",
        "rebuilt_in_place": rebuilt,
    }
    print(json.dumps(doc, indent=1))


if __name__ == "__main__":
    main()
