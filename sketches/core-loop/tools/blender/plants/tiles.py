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


# The broad-leaved trees have an atlas of their own: four squares, three sprays of
# cottonwood and one fan of rabbitbrush.
BROAD = 1024
RABBIT = 3


# What grows in the Sinkhole has one too, cut the same way: two maidenhair fronds,
# moss seen from above and the hair of a hanging root.
FRONDS = (0, 1)
MOSS = 2
HAIR = 3


def broad_uv(slot, u, v):
    return ((slot % 2 + u) * TILE / BROAD, (slot // 2 + 1.0 - v) * TILE / BROAD)


def uv(slot, u, v):
    """u to the right and v up inside a tile, as glTF texture coordinates."""
    return ((slot % 4 + u) * TILE / ATLAS, (slot // 4 + 1.0 - v) * TILE / ATLAS)
