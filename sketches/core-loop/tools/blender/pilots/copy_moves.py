"""Gives a pilot's spare model the moves of the one in the craft. Nothing else in the file changes.

python3 copy_moves.py <pilot craft glb> <pilot anim glb> [clip ...]
Turns are taken as they are, places as the way from rest, sizes as the change from the idle clip: both skeletons rest
unturned but may differ in length, and in the size of a head. Ears, crest and tail keep the moves they had: what
plays between two clips is measured by them. So does the seat: the boots hang on it, and these bodies are bigger in the ball.
A clip keeps the seconds it had.
"""
import sys

import numpy as np

from reclip import Glb, bones


KEEP = ("ear", "crest", "tail", "goggles", "root", "pelvis")


def main(source, target, only):
    near, far = Glb(source), Glb(target)
    bones(near.j), bones(far.j)
    rest = lambda g, name: np.array(next(n for n in g.j["nodes"] if n["name"] == name).get("translation", (0, 0, 0)))
    clips = {a["name"]: a for a in near.j["animations"]}
    sizes = [{g.j["nodes"][c["target"]["node"]]["name"]: g.read(a["samplers"][c["sampler"]]["output"])[0].copy()
              for a in g.j["animations"] if a["name"] == "idle_loop" for c in a["channels"] if c["target"]["path"] == "scale"} for g in (near, far)]
    for clip in far.j["animations"]:
        if only and clip["name"] not in only:
            continue
        have = {(near.j["nodes"][c["target"]["node"]]["name"], c["target"]["path"]): clips[clip["name"]]["samplers"][c["sampler"]] for c in clips[clip["name"]]["channels"]}
        end = lambda g, a: max(float(g.read(s["input"])[-1, 0]) for s in a["samplers"])
        samplers, times, longer = [], {}, end(far, clip) / end(near, clips[clip["name"]])
        for c in clip["channels"]:
            name, what = far.j["nodes"][c["target"]["node"]]["name"], c["target"]["path"]
            from_it = None if name.startswith(KEEP) else have.get((name, what))
            if from_it is None:
                samplers.append(clip["samplers"][c["sampler"]])
            else:
                rows = near.read(from_it["output"])
                if what == "translation":
                    rows = rows - rest(near, name) + rest(far, name)
                if what == "scale":
                    rows = rows / sizes[0].get(name, 1.0) * sizes[1].get(name, 1.0)
                if from_it["input"] not in times:
                    times[from_it["input"]] = far.add(near.read(from_it["input"]) * longer, "SCALAR")
                kind = {"rotation": "VEC4", "weights": "SCALAR"}.get(what, "VEC3")
                samplers.append({"input": times[from_it["input"]], "output": far.add(rows, kind), "interpolation": from_it.get("interpolation", "LINEAR")})
            c["sampler"] = len(samplers) - 1
        clip["samplers"] = samplers
    far.write(target)
    print("%s has the moves of %s" % (target, source))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
