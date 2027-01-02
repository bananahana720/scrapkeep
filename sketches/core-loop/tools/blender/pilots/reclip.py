"""Gives a finished pilot new moves and leaves the rest of the file as it is: no painting, no sewing, a second or two.

python3 reclip.py <recipe, such as rivet_moves> <pilot glb> [clip ...]
Writes every clip the recipe has, or only the named ones, as plain keys at 24 a second. Scales go back to those of the idle clip.
"""
import importlib
import json
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np

import acting

WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        with open(path, "rb") as f:
            raw = f.read()
        size = struct.unpack_from("<I", raw, 12)[0]
        self.j, self.b = json.loads(raw[20:20 + size]), bytearray(raw[28 + size:])

    def read(self, i):
        a = self.j["accessors"][i]
        view = self.j["bufferViews"][a["bufferView"]]
        wide = WIDTH[a["type"]]
        at = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(self.b, "<f4", a["count"] * wide, at).reshape(-1, wide)

    def add(self, rows, kind):
        rows = np.asarray(rows, "<f4").reshape(-1, WIDTH[kind])
        self.b += b"\0" * (-len(self.b) % 4)
        self.j["bufferViews"].append({"buffer": 0, "byteOffset": len(self.b), "byteLength": rows.nbytes})
        self.b += rows.tobytes()
        entry = {"bufferView": len(self.j["bufferViews"]) - 1, "componentType": 5126, "count": len(rows), "type": kind}
        if kind == "SCALAR":
            entry |= {"min": [float(rows.min())], "max": [float(rows.max())]}
        self.j["accessors"].append(entry)
        return len(self.j["accessors"]) - 1

    def tidy(self):
        """Leaves out the numbers no longer asked for, so that a file does not grow each time it gets new moves."""
        j = self.j
        used = {i for m in j.get("meshes", []) for p in m["primitives"] for i in [p["indices"], *p["attributes"].values(), *(v for t in p.get("targets", []) for v in t.values())]}
        used |= {s["inverseBindMatrices"] for s in j.get("skins", [])} | {s[k] for a in j["animations"] for s in a["samplers"] for k in ("input", "output")}
        new = {old: k for k, old in enumerate(sorted(used))}
        j["accessors"] = [j["accessors"][i] for i in sorted(used)]
        for m in j.get("meshes", []):
            for p in m["primitives"]:
                p["indices"] = new[p["indices"]]
                for group in [p["attributes"], *p.get("targets", [])]:
                    for k in group:
                        group[k] = new[group[k]]
        for s in j.get("skins", []):
            s["inverseBindMatrices"] = new[s["inverseBindMatrices"]]
        for a in j["animations"]:
            for s in a["samplers"]:
                s["input"], s["output"] = new[s["input"]], new[s["output"]]
        # A face's shapes only list the points that move, in two stretches of their own.
        holders = [*j["accessors"], *(a["sparse"][k] for a in j["accessors"] if "sparse" in a for k in ("indices", "values")), *j.get("images", [])]
        holders = [h for h in holders if "bufferView" in h]
        views = sorted({h["bufferView"] for h in holders})
        out, moved = bytearray(), {}
        for k, i in enumerate(views):
            v = j["bufferViews"][i]
            at = v.get("byteOffset", 0)
            out += b"\0" * (-len(out) % 4)
            moved[i], start = k, len(out)
            out += self.b[at:at + v["byteLength"]]
            v["byteOffset"] = start
        j["bufferViews"] = [j["bufferViews"][i] for i in views]
        for h in holders:
            h["bufferView"] = moved[h["bufferView"]]
        self.b = out

    def write(self, path):
        self.tidy()
        self.b += b"\0" * (-len(self.b) % 4)
        self.j["buffers"][0]["byteLength"] = len(self.b)
        head = json.dumps(self.j, separators=(",", ":"), ensure_ascii=False).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(self.b)))
            f.write(struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(self.b), 0x004E4942) + self.b)


def bones(j):
    """{bone: place in the seat}. Every bone of a pilot rests unturned, so places simply add up."""
    nodes, at = j["nodes"], {"root": np.zeros(3, "f4")}
    todo = [next(i for i, n in enumerate(nodes) if n["name"] == "root")]
    while todo:
        n = nodes[todo.pop()]
        for i in n.get("children", []):
            kid = nodes[i]
            if "rotation" in kid and not np.allclose(np.abs(kid["rotation"]), (0, 0, 0, 1), atol=1e-4):
                raise SystemExit("%s rests turned: these moves are for the pilots' skeleton" % kid["name"])
            at[kid["name"]] = at[n["name"]] + np.array(kid.get("translation", (0, 0, 0)), "f4")
            todo.append(i)
    return at


def steady(rows):
    return rows[:1].repeat(2, 0) if np.ptp(rows, axis=0).max() < 1e-6 else rows


def main(recipe, path, only):
    glb = Glb(path)
    j = glb.j
    stage = importlib.import_module(recipe).stage(bones(j))
    clips = {a["name"]: a for a in j["animations"]}
    name_of = lambda c: (j["nodes"][c["target"]["node"]]["name"], c["target"]["path"])
    idle = {name_of(c): glb.read(clips["idle_loop"]["samplers"][c["sampler"]]["output"])[:1].copy() for c in clips["idle_loop"]["channels"]}
    for name in only or stage.clips:
        poses, clip = stage.poses(name), clips[name]
        long = glb.add(np.arange(len(poses)) / acting.FPS, "SCALAR")
        ends = glb.add([0, (len(poses) - 1) / acting.FPS], "SCALAR")
        samplers = []
        for c in clip["channels"]:
            bone, what = name_of(c)
            if bone in poses[0] and what == "rotation":
                rows = []
                for p in poses:
                    q = acting.quat(p[bone][0])
                    if rows and np.dot(rows[-1], (q.x, q.y, q.z, q.w)) < 0:
                        q.negate()
                    rows.append((q.x, q.y, q.z, q.w))
                rows = np.array(rows)
            elif bone in poses[0] and what == "translation":
                rest = np.array(j["nodes"][c["target"]["node"]]["translation"])
                rows = np.array([rest + p[bone][1] for p in poses])
            else:
                rows = idle[bone, what]
            rows = steady(rows)
            if len(rows) == 1:
                rows = rows.repeat(2, 0)
            still = len(rows) == 2
            samplers.append({"input": ends if still else long, "output": glb.add(rows, "VEC4" if what == "rotation" else "VEC3"), "interpolation": "STEP" if still else "LINEAR"})
            c["sampler"] = len(samplers) - 1
        clip["samplers"] = samplers
        print("%s %.3f s" % (name, (len(poses) - 1) / acting.FPS))
    glb.write(path)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
