"""What the steps of bring.py share: the recipe, the folder they work in, and reading meshes as tables."""
import json
import os
import sys

import numpy as np

WORK, RECIPE = sys.argv[-2], json.load(open(sys.argv[-1]))
NAME = RECIPE["name"]
JOINTS = RECIPE.get("joints", {})
STILL = "still"
SIZE = int(RECIPE.get("picture", 0))
# What one pixel covers a metre away: PIXEL in src/core/detail_chain.gd.
PIXEL = 0.00164


def work(file):
    return os.path.join(WORK, file)


def note(**facts):
    """Adds to the facts that the last step prints."""
    path = work("facts.json")
    known = json.load(open(path)) if os.path.exists(path) else {}
    known.update(facts)
    json.dump(known, open(path, "w"), indent=1)


def fact(name):
    return json.load(open(work("facts.json")))[name]


def table(rows, key, wide=3, kind=float):
    flat = np.empty(len(rows) * wide, kind)
    rows.foreach_get(key, flat)
    return flat.reshape(-1, wide) if wide > 1 else flat


def main_bone(mesh, names):
    """For every face the bone that holds most of it; 0 for a thing without bones."""
    if not names:
        return np.zeros(len(mesh.polygons), int)
    held = np.zeros((len(mesh.vertices), len(names)))
    for vert in mesh.vertices:
        for group in vert.groups:
            held[vert.index, group.group] = group.weight
    return held[table(mesh.polygons, "vertices", 3, np.int32)].sum(1).argmax(1)


def weigh(ob):
    """Vertex group "give": how much may be taken away at each place. The recipe's `keep` names balls [x, y, z, radius, share]."""
    at = table(ob.data.vertices, "co")
    give = np.ones(len(at))
    for x, y, z, radius, share in RECIPE.get("keep", []):
        near = np.linalg.norm(at - np.array((x, y, z)), axis=1) < radius
        give[near] = np.minimum(give[near], share)
    group = ob.vertex_groups.new(name="give")
    for share in np.unique(give):
        group.add([int(i) for i in np.nonzero(give == share)[0]], float(share), "REPLACE")
