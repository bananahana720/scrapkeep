"""Make the land between the very old hole's rim and the plateau the Dam stands on.

  python crater_land.py

Writes assets/far/hole/, the same slices and maps far_land.py writes for a park; far_bundle.py then
lists them in assets/far/hole.tres. Run `python far_land.py plateau --shape` and tools/wall_bake.gd
first: the first leaves the shared land in artifacts/local/far/, the second the crater's ground in
artifacts/local/crater/.
"""

from pathlib import Path

import numpy as np
from scipy import ndimage

import far_land as fl

LOCAL = Path(__file__).resolve().parents[3] / "artifacts" / "local"
# The crater draws its own ground this far (src/presentation/crater_land.gd).
EDGE = 320.0
# This land runs on under the crater's ground from here, a little below it, and shows through as
# that ground thins out (assets/shaders/crater_ground.gdshader).
UNDER = 190.0
SUNK = 1.2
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
    lake = fl.Plateau.lake
    world = fl.Plateau()
    # No crumbled strip of an old park lies round the crater, so nothing has to cover one.
    world.parks = {"hole": {"sun": SUN, "y": DROP, "strip": False}}
    # No dam stands on this collar: a lake far below every height keeps its ridges from rising.
    world.lake = -600.0
    fl.PARK = EDGE
    fl.park_heights = crater_heights
    collar, land, mark = fl.make_collar(world, near, kept["near_m"], "hole")
    c = np.linspace(-fl.JOIN, fl.JOIN, collar.shape[0], dtype=np.float32)
    x, z = np.meshgrid(c, c)
    far = np.maximum(np.abs(x), np.abs(z))
    own = ndimage.map_coordinates(crater_heights("hole"), [z + 1024, x + 1024], order=1, mode="nearest")
    # Just beyond its own ground the land never dips under the crater's edge.
    beyond = (far > EDGE) & (far < EDGE + 224)
    collar = np.where(beyond, np.maximum(collar, own + 3.0 * fl.smooth(0, 26, far - EDGE)), collar)
    # Its triangles are wide: under the crater's ground it follows the low points, not the buttes.
    low = ndimage.gaussian_filter(ndimage.minimum_filter(collar, 31), 6)
    under = (collar + (np.minimum(low, collar) - SUNK - collar) * fl.smooth(EDGE, EDGE - 12.0, far)).astype(np.float32)
    ring = fl.net(under, fl.JOIN, UNDER, 8, 24, 20000, 0, 1e-4)
    fl.write_wedges(fl.OUT / "hole", "Collar", ring)
    sun = fl.sun_of(SUN)
    # Its maps are of the lowered land too, or a butte's shadow would lie blue across the flat.
    fl.write_layers(fl.OUT / "hole", "own", [fl.clearance(np.maximum(wide, lake), fl.WIDE, sun),
                    fl.clearance(np.maximum(land, lake + DROP), fl.NEAR, sun)] + fl.shape_of(under, fl.JOIN)
                    + [fl.shore_of(under - DROP, fl.JOIN, lake), fl.clearance(under, fl.JOIN, sun), mark], 1024, 2)


if __name__ == "__main__":
    main()
