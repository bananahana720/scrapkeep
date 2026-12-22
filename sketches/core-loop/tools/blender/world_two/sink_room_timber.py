"""World 2 Sinkhole piece #1: sink_room_timber.glb + sink_room_timber_snap.glb.

1.2 x 18 x 1.2 m square cavern roof prop with iron collar straps (lighter steel edge contrast),
heavy base shoe & timber wedge at the foot (y=0), and cap plate + roof wedge at y=18.0.
`_snap`: two separate nodes (`BotHalf`, `TopHalf`) with long jagged wood splinters meeting at ~9 m.

Origin: ground center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_room_timber.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, hn  # noqa: E402
import common  # noqa: E402


def _add_wedge_pair(timber, steel, y_base, flip=1.0):
    # Heavy base/cap bearing shoe plate (lighter edge contrast!)
    cbox(steel, "steel", (1.68, 0.34, 1.68), (0.0, y_base + flip * 0.17, 0.0), w2.C_IRON_LT, ch=0.03)
    # Opposing lighter hardwood wedge block hammered tight under/over the squared trunk
    cbox(timber, "timber", (1.42, 0.42, 1.32), (0.0, y_base + flip * 0.52, 0.06 * flip), w2.C_TIMBER_END, ch=0.03)
    cbox(timber, "timber", (1.50, 0.24, 0.92), (0.0, y_base + flip * 0.44, -0.26 * flip), w2.C_TIMBER_LT, ch=0.025)
    # Tight iron clamping collar right above/below wedge
    cbox(steel, "steel", (1.36, 0.28, 1.36), (0.0, y_base + flip * 0.96, 0.0), w2.C_IRON_LT, ch=0.02)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkRoomTimber")
    timber = Part("Timber")
    steel = Part("Steel")

    # Main 1.2 x 16.6 x 1.2 m squared trunk (between base & cap shoes -> total exact 18.0 m height!)
    cbox(timber, "timber", (1.18, 16.84, 1.18), (0.0, 9.0, 0.0), w2.C_TIMBER_DK, ch=0.04)
    # Lighter vertical corner chamfer trim strips so dark Sinkhole shade still reads edges crisply
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cbox(timber, "timber", (0.14, 16.2, 0.14), (sx * 0.54, 9.0, sz * 0.54), w2.C_TIMBER_LT, ch=0.015)

    # Foot (y=0) and roof cap (y=18.0) wedges + shoes
    _add_wedge_pair(timber, steel, 0.0, flip=1.0)
    _add_wedge_pair(timber, steel, 18.0, flip=-1.0)

    # Five horizontal lighter steel tension straps + corner bolt bosses up the shaft
    for i, sy in enumerate((3.6, 6.4, 9.0, 11.6, 14.4)):
        col = w2.C_IRON_LT if i % 2 == 0 else w2.C_RUST
        cbox(steel, "steel", (1.32, 0.34, 1.32), (0.0, sy, 0.0), col, ch=0.025)
        for sx in (-1.0, 1.0):
            w2.hex_bolt(steel, "steel", (sx * 0.64, sy, 0.0), (sx, 0, 0), r=0.075, h=0.10, color=w2.C_IRON_LT)
            w2.hex_bolt(steel, "steel", (0.0, sy, sx * 0.64), (0, 0, sx), r=0.075, h=0.10, color=w2.C_IRON_LT)
    # Cap-lamp yellow painted high-visibility warning band at ball-eye height (y=2.2 m)
    cbox(steel, "steel", (1.28, 0.52, 1.28), (0.0, 2.2, 0.0), w2.C_SAFETY_YELLOW, ch=0.02)

    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.8)
    w2.export_w2_camp(root, "sink_room_timber", max_tris=2600, max_draws=2)


def _splinter_cluster(part, y_base, direction=1.0):
    # Long jagged pale-endgrain splinters bursting out of the snapped face
    offsets = [
        (-0.34, -0.32, 2.35), (0.28, -0.30, 1.75), (-0.30, 0.30, 1.45),
        (0.32, 0.28, 2.55), (0.0, 0.0, 2.85), (0.06, -0.36, 1.25),
    ]
    for i, (ox, oz, slen) in enumerate(offsets):
        tilt_x = (hn(i, 1, 9) - 0.5) * 0.20
        tilt_z = (hn(i, 3, 17) - 0.5) * 0.20
        p0 = (ox, y_base - direction * 0.45, oz)
        p1 = (ox + tilt_x, y_base + direction * slen, oz + tilt_z)
        gbeam(part, "timber", p0, p1, 0.24 if i == 4 else 0.19, w2.C_TIMBER_END)


def build_snap():
    """Two separate nodes: BotHalf (standing splintered stump) & TopHalf (hanging broken upper shaft)."""
    w2.setup_w2_slots()
    root = common.empty("SinkRoomTimberSnap")

    # BotHalf: y=0..~9.4 m (1 draw `timber` so single-node break/drop keeps BotHalf & TopHalf independent!)
    bot = Part("BotHalf")
    cbox(bot, "timber", (1.64, 0.34, 1.64), (0.0, 0.17, 0.0), w2.C_IRON_LT, ch=0.03)
    cbox(bot, "timber", (1.42, 0.42, 1.32), (0.0, 0.52, 0.06), w2.C_TIMBER_END, ch=0.03)
    cbox(bot, "timber", (1.18, 6.45, 1.18), (0.0, 3.60, 0.0), w2.C_TIMBER_DK, ch=0.04)
    cbox(bot, "timber", (1.30, 0.34, 1.30), (0.0, 3.60, 0.0), w2.C_IRON_LT, ch=0.02)
    cbox(bot, "timber", (1.28, 0.48, 1.28), (0.0, 2.20, 0.0), w2.C_SAFETY_YELLOW, ch=0.02)
    _splinter_cluster(bot, 6.75, direction=1.0)
    w2.finish_pivot(bot, (0.0, 0.0, 0.0), parent=root)

    # TopHalf: hanging from y=18.0 down to ~10.2 m, slightly kicked sideways so snap gap reads at 90 m!
    top = Part("TopHalf")
    cbox(top, "timber", (1.64, 0.34, 1.64), (0.0, 17.83, 0.0), w2.C_IRON_LT, ch=0.03)
    cbox(top, "timber", (1.42, 0.42, 1.32), (0.0, 17.48, -0.06), w2.C_TIMBER_END, ch=0.03)
    cbox(top, "timber", (1.18, 5.85, 1.18), (0.18, 14.40, 0.06), w2.C_TIMBER_DK, ch=0.04, rot=(0.0, 0.04, 0.0))
    cbox(top, "timber", (1.30, 0.34, 1.30), (0.16, 14.40, 0.06), w2.C_IRON_LT, ch=0.02)
    _splinter_cluster(top, 11.45, direction=-1.0)
    # Offset local top node cleanly near its upper pivot (0, 18, 0) so game code can swing it too!
    w2.finish_pivot(top, (0.0, 18.0, 0.0), parent=root)

    w2.export_w2_camp(root, "sink_room_timber_snap", max_tris=1800, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_snap()
