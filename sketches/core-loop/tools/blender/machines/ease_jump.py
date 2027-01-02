"""Spreads a jump between two keys of a finished clip over the keys before it. Times, other clips and the model stay as they are.

python3 ease_jump.py <glb> <clip> <from> <to> [--straight]
Between the two moments, in seconds, every part eases from what it was doing into its pose at <to>.
--straight: places and sizes go evenly from <from> to <to> instead, and turns stay, for a blow whose whip is right.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "pilots"))
from reclip import Glb


def main(path, name, start, end, straight):
    glb = Glb(path)
    clip = next(a for a in glb.j["animations"] if a["name"] == name)
    for s in clip["samplers"]:
        at, rows = glb.read(s["input"]).ravel().copy(), glb.read(s["output"]).copy()
        if len(at) < 3:
            continue
        goal = rows[int(np.abs(at - end).argmin())].copy()
        turn = glb.j["accessors"][s["output"]]["type"] == "VEC4"
        if straight and turn:
            continue
        first = rows[int(np.abs(at - start).argmin())].copy()
        for i, t in enumerate(at):
            if start < t < end - 1e-4:
                u = (t - start) / (end - start)
                if straight:
                    rows[i] = first * (1 - u) + goal * u
                    continue
                u = u * u * (3 - 2 * u)
                to = -goal if turn and goal @ rows[i] < 0 else goal
                rows[i] = rows[i] * (1 - u) + to * u
                if turn:
                    rows[i] /= np.linalg.norm(rows[i])
        s["output"] = glb.add(rows, glb.j["accessors"][s["output"]]["type"])
    glb.write(path)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), "--straight" in sys.argv)
