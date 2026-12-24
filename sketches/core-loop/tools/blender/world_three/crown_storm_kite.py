"""Crown breakable #7: crown_storm_kite (6.0 x 1.2 x 4.0 m).

A flat canvas storm kite on pale-ash cross-spars with a cast-bronze collector wire
running straight down the spine and a scorched dark tip. `_broken`: folded cleanly in
two along the spine with the wire trailing slack behind it.

Outputs:
  assets/models/world_three/crown_storm_kite.glb
  assets/models/world_three/crown_storm_kite_broken.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


C_BURN = (0.28, 0.17, 0.10)  # warm dark-brown ragged scorch baked into canvas nose (weave stays readable)


def build_whole():
    w3.setup_w3_slots()
    root = common.empty("crown_storm_kite")
    base = Part("Base")

    # Wide diamond sailcloth kite lifted on a 0.8 m deep keel fin & curved belly (reads from below and side!)
    # Left wing passes spine first and wingtip doubled (p10 == p11) so canvas_sheet has a non-zero normal.
    w3.canvas_sheet(base, "canvas", (0.0, 1.45, 1.95), (-2.92, 0.62, -0.35), (-2.92, 0.62, -0.35), (0.0, 1.05, -1.95),
                    thick=0.10, sag=0.34, nx=7, nz=7, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, 1, 0))
    w3.canvas_sheet(base, "canvas", (0.0, 1.05, -1.95), (2.92, 0.62, -0.35), (2.92, 0.62, -0.35), (0.0, 1.45, 1.95),
                    thick=0.10, sag=0.34, nx=7, nz=7, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 1, 0))
    # Deep 0.8 m triangular cloth keel fin hanging along the centerline spine down to ground
    w3.canvas_sheet(base, "canvas", (0.0, 0.26, -1.65), (0.0, 0.06, 0.45), (0.0, 1.32, 1.72), (0.0, 1.02, -1.85),
                    thick=0.09, sag=0.06, nx=6, nz=5, stripe_v=None, color=w3.C_HD_CANVAS_DK, sag_dir=(1, 0, 0))
    # Pale-ash spine spar & cross-spar frame
    gbeam(base, "ash_beam", (0.0, 1.05, -1.95), (0.0, 1.45, 1.95), 0.14, w3.C_DECK_LT)
    gbeam(base, "ash_beam", (-2.95, 0.62, -0.35), (0.0, 1.22, -0.35), 0.13, w3.C_DECK)
    gbeam(base, "ash_beam", (0.0, 1.22, -0.35), (2.95, 0.62, -0.35), 0.13, w3.C_DECK)
    # Wingtip drop legs & bronze ferrules seated cleanly on y = 0.0
    for sx in (-1.0, 1.0):
        gcyl(base, "cast_bronze", 0.10, 0.10, 0.66, segs=8, at=(sx * 2.90, 0.33, -0.35), color=w3.C_BRONZE_DK)
    # Gleaming copper/bronze lightning collector wire down the spine & trailing behind
    w3.rope_poly(base, "cast_bronze", [(0.0, 1.52, 1.92), (0.0, 1.28, -0.35), (0.0, 1.08, -1.95)], r=0.048, segs=6, color=w3.C_BRONZE_LT)
    w3.rope_poly(base, "tarred_rope", [(0.0, 1.08, -1.95), (0.08, 0.45, -1.15), (0.0, 0.08, 0.0)], r=0.055, segs=6, color=w3.C_ROPE_DK)
    w3.shackle(base, (0.0, 1.52, 1.90), s=0.85, slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    # Paint the burn directly into the nose cloth after weathering so no flat box sticks out past the outline.
    obj = [c for c in root.children if c.type == "MESH"][0]
    _burn_obj_nose(obj, z_start=0.55, z_end=1.50)
    return root


def _burn_obj_nose(obj, z_start=0.55, z_end=1.50):
    """Darken the last metre of exported canvas mesh toward the nose (+Z Godot / -Y Blender) with a ragged warm brown edge."""
    mesh = obj.data
    col = mesh.color_attributes.get("Color")
    if col is None:
        return
    burn_lin = common.to_linear(C_BURN)
    mat_names = [m.name if m else "" for m in mesh.materials]
    for poly in mesh.polygons:
        if mat_names[poly.material_index] != "canvas":
            continue
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            gx, gz = v.x, -v.y
            rag = 0.34 * math.sin(gx * 6.7 + gz * 4.9) + 0.19 * math.cos(gx * 13.1 - gz * 3.7)
            t = max(0.0, min(1.0, (gz + rag - z_start) / max(0.01, z_end - z_start)))
            if t <= 0.0:
                continue
            s = (t * t * (3.0 - 2.0 * t)) * 0.84
            cur = col.data[li].color
            # Blend in perceptual space via sqrt so mid-edge reads dark and ragged instead of staying bright tan.
            col.data[li].color = (
                (math.sqrt(max(0.0, cur[0])) * (1.0 - s) + math.sqrt(burn_lin[0]) * s) ** 2,
                (math.sqrt(max(0.0, cur[1])) * (1.0 - s) + math.sqrt(burn_lin[1]) * s) ** 2,
                (math.sqrt(max(0.0, cur[2])) * (1.0 - s) + math.sqrt(burn_lin[2]) * s) ** 2,
                cur[3],
            )


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("crown_storm_kite_broken")
    base = Part("Base")
    # Folded cleanly in two along spine (narrow V shape resting flat on deck, <= 1.15 m!)
    w3.canvas_sheet(base, "canvas", (0.0, 0.98, 1.85), (-1.15, 0.10, -0.25), (-1.15, 0.10, -0.25), (0.0, 0.92, -1.85),
                    thick=0.09, sag=0.10, nx=6, nz=6, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, -1, 0))
    w3.canvas_sheet(base, "canvas", (0.0, 0.92, -1.85), (0.95, 0.14, -0.45), (0.95, 0.14, -0.45), (0.0, 0.98, 1.85),
                    thick=0.09, sag=0.10, nx=6, nz=6, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, -1, 0))
    # Snapped cross-spar ribs
    gbeam(base, "ash_beam", (0.0, 0.92, -1.85), (0.0, 0.98, 1.85), 0.13, w3.C_DECK_DK)
    gbeam(base, "ash_beam", (-1.15, 0.10, -0.25), (0.0, 0.92, -0.35), 0.12, w3.C_DECK)
    gbeam(base, "ash_beam", (0.0, 0.92, -0.35), (0.95, 0.14, -0.45), 0.12, w3.C_DECK_DK)
    # Trailing slack copper wire slumped onto ground
    w3.rope_poly(base, "cast_bronze", [(0.0, 0.98, 1.82), (0.45, 0.25, 0.65), (0.95, 0.06, -0.85), (0.42, 0.06, -1.95)], r=0.045, segs=5, color=w3.C_BRONZE_LT)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    obj = [c for c in root.children if c.type == "MESH"][0]
    _burn_obj_nose(obj, z_start=0.50, z_end=1.45)
    return root


def main():
    w3.export_w3(build_whole(), "crown_storm_kite", max_tris=4000, max_draws=8)
    w3.export_w3(build_broken(), "crown_storm_kite_broken", is_remains=True, max_tris=2000, max_draws=6)


if __name__ == "__main__":
    main()
