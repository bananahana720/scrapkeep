"""Where each picture sits in the leaf atlas: sixteen squares, counted left to right
from the top."""
ATLAS = 2048
TILE = 512
TILES = {
    "needles": [0, 1, 2, 3],
    "sage": [4, 5, 6, 7],
    "dead": [8, 9],
    "litter": [10],
    "clump": [11],
    "blades": [12],
    "seed_head": [13],
    "leaf": [14, 15],
}


def uv(slot, u, v):
    """u to the right and v up inside a tile, as glTF texture coordinates."""
    return ((slot % 4 + u) * TILE / ATLAS, (slot // 4 + 1.0 - v) * TILE / ATLAS)
