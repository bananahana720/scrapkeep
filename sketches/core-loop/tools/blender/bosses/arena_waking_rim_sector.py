"""Curved release rim for the Waking's existing 36 m floor radius. No collision.

Run: blender -b --python tools/blender/bosses/arena_waking_rim_sector.py
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "dig_mechanical"))
from kit import Surface, common, gltf_metrics

MODELS = HERE.parents[2] / "assets/models/bosses"
NAME = "arena_waking_rim_sector"


def _add_radial_box(surface, angle, r_lo, r_hi, y_lo, y_hi, half_w, color):
    """Closed watertight industrial rim anchor lug oriented along radial bearing angle."""
    sa, ca = math.sin(angle), math.cos(angle)
    tx, tz = ca, sa  # tangent perpendicular to radial (sa, -ca)
    pts = []
    for y in (y_lo, y_hi):
        for r in (r_lo, r_hi):
            for s in (-half_w, half_w):
                pts.append((r * sa + s * tx, y, -r * ca + s * tz))
    # 0:(y0,r0,-w), 1:(y0,r0,+w), 2:(y0,r1,-w), 3:(y0,r1,+w)
    # 4:(y1,r0,-w), 5:(y1,r0,+w), 6:(y1,r1,-w), 7:(y1,r1,+w)
    faces = [
        (0, 2, 3, 1), (4, 5, 7, 6),
        (0, 1, 5, 4), (2, 6, 7, 3),
        (0, 4, 6, 2), (1, 3, 7, 5),
    ]
    surface.add(pts, faces, color)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--write-fragment", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])

    common.reset()
    root = common.empty(NAME)
    surface = Surface("ReleaseRim", "steel")

    # Sculpted 10-point chamfered Old Works mechanical release rim with recessed top drainage groove
    # and beveled outer bullnose lip (exact radius 35.30..36.00 m, exact height 0.00..-0.65 m).
    angles = [math.radians(0.06 + i * 14.88 / 4.0) for i in range(5)]
    profile = [
        (35.30, -0.07),  # 0: inner chamfer shoulder
        (35.37, 0.00),   # 1: inner wear ridge (bone catchlight)
        (35.56, 0.00),   # 2: groove inner edge
        (35.60, -0.055), # 3: recessed drainage groove floor inner
        (35.75, -0.055), # 4: recessed drainage groove floor outer
        (35.79, 0.00),   # 5: outer bullnose crest inner (bone catchlight)
        (35.93, 0.00),   # 6: outer bullnose crest outer
        (36.00, -0.09),  # 7: outer vertical armor lip
        (36.00, -0.56),  # 8: outer lower bevel start
        (35.90, -0.65),  # 9: outer bottom flange
        (35.39, -0.65),  # 10: inner bottom flange
        (35.30, -0.55),  # 11: inner throat wall
        (35.30, -0.07),  # 12: closes profile cleanly
    ]
    rings = [lambda a, r=r, y=y: (r * math.sin(a), y, -r * math.cos(a)) for r, y in profile]

    def rim_palette(r, i):
        if r in (1, 2, 5, 6):
            return "bone"
        if r in (3, 4, 10, 11):
            return "charcoal"
        return "petrol"

    surface.rings(rings, angles, palette=rim_palette)

    # 2 heavy bolted mechanical release clamp anchor ribs per 15-degree sector (strictly inside bounds!)
    for deg in (3.75, 11.25):
        a = math.radians(deg)
        # Main riveted steel rib cradling the outer coping skirt
        _add_radial_box(surface, a, 35.33, 35.99, -0.63, -0.09, 0.16, "petrol")
        # Top stepped wear-cap clamp cleat seated cleanly across the recessed channel
        _add_radial_box(surface, a, 35.52, 35.84, -0.07, -0.005, 0.22, "bone")

    surface.finish(root)
    path = MODELS / (NAME + ".glb")
    common.export(root, str(path))
    metrics = gltf_metrics(path)
    assert metrics["triangles"] <= 270 and metrics["vertices"] <= 610 and metrics["draws"] == 1, metrics
    if args.write_fragment:
        row = {
            "id": path.name, "path": "res://assets/models/bosses/" + path.name,
            "class": "prop", "ships": True,
            "loader": "src/presentation/arena_waking_dress.gd:_load_parts",
            "provenance": {"recipe": "tools/blender/bosses/" + NAME + ".py",
                           "source": "authored curved casting following the Dig steel slot"},
            "recipe": "tools/blender/bosses/" + NAME + ".py", "budget_row": "prop",
            "material_slots": ["steel"], "root": NAME, "parts": ["ReleaseRim"],
            "collision": False, "units": "metres, Godot +Y up, -Z forward",
            "assembly": {"repeat": 24, "yaw_step_degrees": 15, "radius": 36, "height": .65},
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), **metrics,
        }
        (MODELS / "arena_waking.registry-fragment.json").write_text(
            json.dumps({"schema": "scrapkeep-arena-waking/1", "assets": [row]}, indent=2, sort_keys=True) + "\n")
    print("ARW_EXPORT: PASS " + json.dumps(metrics, sort_keys=True))


if __name__ == "__main__":
    main()
