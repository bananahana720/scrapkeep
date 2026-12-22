"""World 2 Pit breakable #2: Drop Deck (16 x 24 m) and Square Timber Props (0.6 x 0.6 x 6.0 m).

Exports (assets/models/world_two/):
  - pit_drop_deck.glb         (timber + steel = 2 draws; origin at uphill hinge edge (0,0,0), axis +X;
                               planks have clear 0.22 m gaps so lamplight shines through from underneath!)
  - pit_deck_prop.glb         (timber + steel = 2 draws; 0.6 x 0.6 x 6.0 m square prop with shoes & braces)
  - pit_deck_prop_snapped.glb (timber + steel = 2 draws; splintered lower stump + fallen upper half)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_drop_deck.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g  # noqa: E402
import common  # noqa: E402


def build_deck():
    """16 m wide (X: -8..+8) x 24 m long (Z: 0..+24), origin right on uphill hinge edge (0,0,0)."""
    w2.setup_w2_slots()
    root = common.empty("PitDropDeck")

    timber = Part("DeckTimber")
    # Three massive longitudinal stringer beams running full 24 m length under the planks
    for sx in (-6.8, 0.0, 6.8):
        cbox(timber, "timber", (0.56, 0.56, 23.8), (sx, -0.46, 11.9), w2.C_TIMBER_DK, ch=0.03)
    # Cross-beams tying stringers every 6 m
    for cz in (0.6, 6.0, 12.0, 18.0, 23.4):
        cbox(timber, "timber", (15.6, 0.38, 0.42), (0.0, -0.42, cz), w2.C_TIMBER_DK, ch=0.025)
    # Thick transverse deck planks with crisp 0.24 m light gaps between them!
    plank_w = 0.72
    gap = 0.24
    pitch = plank_w + gap
    z = plank_w * 0.5 + 0.08
    idx = 0
    while z + plank_w * 0.5 <= 23.98:
        col = w2.C_TIMBER if idx % 3 == 0 else (w2.C_TIMBER_LT if idx % 3 == 1 else w2.C_TIMBER_DK)
        cbox(timber, "timber", (15.8, 0.18, plank_w), (0.0, -0.09, z), col, ch=0.02)
        z += pitch
        idx += 1
    # Side wheel-guide timber curbs along X = ±7.75 m
    for sx in (-1.0, 1.0):
        cbox(timber, "timber", (0.42, 0.32, 23.8), (sx * 7.75, 0.16, 11.9), w2.C_TIMBER_DK, ch=0.025)
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)

    steel = Part("DeckSteel")
    # Heavy bolted hinge barrels right along the uphill hinge edge z = 0.0 (axis Godot +X!)
    for hx in (-6.8, -3.4, 0.0, 3.4, 6.8):
        gcyl(steel, "steel", 0.24, 0.24, 1.15, (hx, 0.0, 0.0), w2.C_IRON_DK, segs=12, rot=(0.0, math.pi * 0.5, 0.0))
        cbox(steel, "steel", (0.95, 0.24, 1.35), (hx, -0.06, 0.55), w2.C_RUST, ch=0.02)
    # Cross-braced steel tie rods underneath deck bays (staggered slightly so endpoints stay cleanly manifold!)
    for z0, z1 in ((0.6, 6.0), (6.0, 12.0), (12.0, 18.0), (18.0, 23.4)):
        for x0, x1 in ((-6.8, 0.0), (0.0, 6.8)):
            rod_g(steel, "steel", (x0 + 0.08, -0.44, z0 + 0.06), (x1 - 0.08, -0.44, z1 - 0.06), 0.06, segs=6, color=w2.C_IRON_DK)
            rod_g(steel, "steel", (x1 - 0.08, -0.52, z0 + 0.06), (x0 + 0.08, -0.52, z1 - 0.06), 0.06, segs=6, color=w2.C_IRON_DK)
    # Cap-lamp yellow edge warning strips along side curbs
    for sx in (-1.0, 1.0):
        for cz in (3.0, 9.0, 15.0, 21.0):
            cbox(steel, "steel", (0.10, 0.20, 2.2), (sx * 7.98, 0.16, cz), w2.C_SAFETY_YELLOW, ch=0.015)
    # End steel nosing plate at downhill lip z = 23.95
    cbox(steel, "steel", (15.8, 0.22, 0.18), (0.0, -0.08, 23.92), w2.C_SAFETY_YELLOW, ch=0.02)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.0)

    print("AXIS pit_drop_deck hinge=(0.0, 0.0, 0.0) axis_godot=(1.0, 0.0, 0.0)")
    w2.export_w2_camp(root, "pit_drop_deck", max_tris=8000, max_draws=6)


def build_prop():
    """Single square mine prop 0.6 x 0.6 x 6.0 m with steel shoe, cap, and brace collars."""
    w2.setup_w2_slots()
    root = common.empty("PitDeckProp")

    timber = Part("PropTimber")
    cbox(timber, "timber", (0.60, 5.88, 0.60), (0.0, 2.98, 0.0), w2.C_TIMBER, ch=0.03)
    # Short diagonal cross-brace stub ears at top head (connect solidly into prop)
    for sx in (-1.0, 1.0):
        w2.wedge(timber, "timber", (0.48, 0.42, 0.50), (sx * 0.46, 5.52, 0.0), color=w2.C_TIMBER_DK)
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)

    steel = Part("PropSteel")
    # Heavy iron base shoe (bottom flush at y=0.0) & cap plate (top at y=6.0)
    cbox(steel, "steel", (0.76, 0.14, 0.76), (0.0, 0.07, 0.0), w2.C_IRON_DK, ch=0.015)
    cbox(steel, "steel", (0.76, 0.14, 0.76), (0.0, 5.93, 0.0), w2.C_IRON_DK, ch=0.015)
    # Iron clamping strap bands with seated hex bolts
    for by in (1.55, 3.00, 4.45):
        cbox(steel, "steel", (0.68, 0.18, 0.68), (0.0, by, 0.0), w2.C_RUST, ch=0.015)
        w2.hex_bolt(steel, "steel", (0.0, by, 0.31), (0, 0, 1), r=0.042, h=0.065)
        w2.hex_bolt(steel, "steel", (0.0, by, -0.31), (0, 0, -1), r=0.042, h=0.065)
    # Faint yellow strike band at player eye/ram height
    cbox(steel, "steel", (0.66, 0.28, 0.66), (0.0, 2.15, 0.0), w2.C_SAFETY_YELLOW, ch=0.012)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.2)

    w2.export_w2_camp(root, "pit_deck_prop", max_tris=2000, max_draws=4)


def build_prop_snapped():
    """Snapped prop: splintered 2.4 m standing stump + fallen 3.2 m upper half resting beside it."""
    w2.setup_w2_slots()
    root = common.empty("PitDeckPropSnapped")

    timber = Part("SnappedTimber")
    # Standing stump with jagged broken wedges at top
    cbox(timber, "timber", (0.60, 2.15, 0.60), (0.0, 1.12, 0.0), w2.C_TIMBER_DK, ch=0.025)
    cbox(timber, "timber", (0.30, 0.62, 0.42), (-0.14, 2.38, -0.06), w2.C_TIMBER_END, ch=0.015, rot=(0.0, 0.0, 0.12))
    cbox(timber, "timber", (0.26, 0.46, 0.38), (0.15, 2.28, 0.08), w2.C_TIMBER_LT, ch=0.015, rot=(0.0, 0.0, -0.10))
    # Fallen upper broken shaft resting flat on ground y=0 beside stump (horizontal yaw around Blender Z!)
    cbox(timber, "timber", (3.25, 0.56, 0.56), (1.95, 0.28, 0.55), w2.C_TIMBER, ch=0.025, rot=(0.0, 0.0, -0.22))
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)

    steel = Part("SnappedSteel")
    cbox(steel, "steel", (0.76, 0.14, 0.76), (0.0, 0.07, 0.0), w2.C_IRON_DK, ch=0.015)
    cbox(steel, "steel", (0.66, 0.22, 0.66), (0.0, 1.48, 0.0), w2.C_RUST, ch=0.015)
    cbox(steel, "steel", (0.16, 0.66, 0.66), (3.48, 0.33, 0.90), w2.C_IRON_DK, ch=0.015, rot=(0.0, 0.0, -0.22))
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.4)

    w2.export_w2_camp(root, "pit_deck_prop_snapped", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_deck()
    build_prop()
    build_prop_snapped()
