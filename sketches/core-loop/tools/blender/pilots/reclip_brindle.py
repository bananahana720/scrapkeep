"""Gives the finished Brindle new moves and leaves the rest of his file as it is: no painting, no sewing, a few seconds.

python3 reclip_brindle.py <brindle glb> <clip> [clip ...]
The moves come from brindle_moves.py, on the same moments as brindle.py writes them. --check writes nothing and prints how far
each named clip of the file is from the recipe.
"""
import sys

import numpy as np

import brindle_moves as moves
from reclip import Glb


def frames(seconds):
    last = round(seconds * 30)
    return [f / 30 for f in sorted(set(range(0, last, 2)) | {last})]


def quat(m):
    """A turn as x, y, z, w."""
    from mathutils import Matrix

    q = Matrix(m.tolist()).to_quaternion()
    return np.array([q.x, q.y, q.z, q.w])


def rows(name, seconds, rest):
    """(bone, path) to its values at every frame."""
    _seconds, keys = moves.CLIPS[name]
    out = {}
    for t in frames(seconds):
        for bone, (turn, move, size) in moves.solve(moves.pose_at(keys, t)).items():
            q = quat(turn)
            before = out.setdefault((bone, "rotation"), [])
            before.append(-q if before and q @ before[-1] < 0 else q)
            out.setdefault((bone, "translation"), []).append(rest[bone] + move)
            out.setdefault((bone, "scale"), []).append(np.broadcast_to(size, 3))
    return {k: np.array(v) for k, v in out.items()}


def main(path, names, check):
    glb = Glb(path)
    nodes = glb.j["nodes"]
    rest = {n["name"]: np.array(n.get("translation", (0, 0, 0))) for n in nodes}
    clips = {a["name"]: a for a in glb.j["animations"]}
    for name in names:
        clip, seconds = clips[name], moves.CLIPS[name][0]
        new, times = rows(name, seconds, rest), np.array(frames(seconds))
        all_, ends = None, None
        samplers, far = [], (0.0, "")
        for c in clip["channels"]:
            bone, what = nodes[c["target"]["node"]]["name"], c["target"]["path"]
            old = clip["samplers"][c["sampler"]]
            if bone == "root":  # the exporter's own quarter turn
                samplers.append(old)
            else:
                v = new[bone, what]
                if check:
                    t, have = glb.read(old["input"]).ravel().copy(), glb.read(old["output"]).copy()
                    want = np.stack([np.interp(t, times, side) for side in v.T], 1)
                    gap = np.abs(have - want).max(1)
                    if what == "rotation":
                        gap = np.minimum(gap, np.abs(have + want).max(1))
                    far = max(far, (float(gap.max()), bone + " " + what))
                still = bool((np.ptp(v, axis=0) < 1e-6).all())
                if still:
                    ends = glb.add([0.0, seconds], "SCALAR") if ends is None else ends
                else:
                    all_ = glb.add(times, "SCALAR") if all_ is None else all_
                samplers.append({"input": ends if still else all_, "output": glb.add(v[[0, -1]] if still else v, "VEC4" if what == "rotation" else "VEC3"), "interpolation": "STEP" if still else "LINEAR"})
            c["sampler"] = len(samplers) - 1
        clip["samplers"] = samplers
        print("%s: %s" % (name, "%.4f off at %s" % far if check else "written"))
    if not check:
        glb.write(path)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--check"]
    main(args[0], args[1:] or list(moves.CLIPS), "--check" in sys.argv)
