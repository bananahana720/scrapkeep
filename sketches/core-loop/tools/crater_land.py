"""Make the land between the very old hole's rim and the plateau the Dam stands on.

  python crater_land.py

Writes assets/far/hole_collar.glb and hole.webp, the same pair far_land.py writes for a park.
Run `python far_land.py plateau --shape` and tools/crater_bake.gd first: the first leaves the
shared land in artifacts/local/far/, the second the crater's ground in artifacts/local/crater/.
"""

from pathlib import Path

import numpy as np
from scipy import ndimage

import far_land as fl

LOCAL = Path(__file__).resolve().parents[3] / "artifacts" / "local"
# The crater draws its own ground this far (src/presentation/crater_land.gd).
EDGE = 320.0
# The shared land is set this low, so that its tables lie level with the crater's (far_land.gd).
DROP = -162.0
# The sun of the hole's light (src/presentation/world_look.gd).
SUN = (-36.0, -128.0)


def crater_heights(_name):
    """The crater's ground, one sample a metre and 2048 wide, as far_land.py takes a park's."""
    two = np.fromfile(LOCAL / "crater" / "heights.f32", np.float32).reshape(801, 801)
    c = (np.arange(2048) - 1024 + 800) / 2.0
    z, x = np.meshgrid(c, c, indexing="ij")
    return ndimage.map_coordinates(two, [z, x], order=1, mode="nearest").astype(np.float32)


def main():
    kept = np.load(LOCAL / "far" / "plateau.npz")
    wide, near = kept["wide"].astype(np.float32), kept["near"].astype(np.float32)
    world = fl.Plateau()
    world.parks = {"hole": {"sun": SUN, "y": DROP}}
    world.lake = None
    fl.PARK = EDGE
    fl.park_heights = crater_heights
    collar, land, _ = fl.make_collar(world, near, "hole")
    ring = fl.net(collar, fl.JOIN, EDGE, 8, 24, 20000, 0, 1e-4)
    fl.write_glb(fl.OUT / "hole_collar.glb", {"Collar": ring})
    sun = fl.sun_of(SUN)
    fl.write_layers(fl.OUT / "hole.webp", [fl.clearance(wide, fl.WIDE, sun), fl.clearance(land, fl.NEAR, sun)]
                    + fl.shape_of(collar, fl.JOIN) + [fl.shore_of(collar - DROP, fl.JOIN, None), fl.clearance(collar, fl.JOIN, sun)],
                    1024)


if __name__ == "__main__":
    main()
