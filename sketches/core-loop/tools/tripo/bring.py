#!/usr/bin/env python3
"""One command from a bought mesh to a model in the game.

python3 tools/tripo/bring.py NAME --raw FILE.glb [--again shape|bake|heal|finish|prop|look|put]

NAME is a recipe, tools/tripo/models/NAME.json. All steps run one after the other in artifacts/local/bring/NAME, and a step
whose inputs did not change is not run again. It needs a python with bpy, numpy, scipy, xatlas and Pillow (BRING_PYTHON) and the
engine (GODOT). The recipe:
  to         where the GLB goes, below assets/models/
  tall|wide  its height or its longer side on the ground, in metres; turn: degrees about the up axis until it faces +Y
  stretch    [x, y, z] after that, where it has to fill another body's place; foot: how high above the origin it stands
  booms      lattice booms to add to it, which no picture gives well (bring/shape.py, add_booms)
  solid      cast it as one solid first, its longest side in so many grains: for coils and nets, whose strands hide each other
  without    boxes [[x, y, z], [x, y, z]] in metres whose scraps are taken out first, where a bought mesh left some in the air
  thin       for a thing of cloth: how many metres its skin is padded before the far version is cast from it
  triangles  how many it may have close up; keep: balls [x, y, z, radius, share] that lose less, such as a face
  near_m     how near a player comes: sets the size of its pictures; colours: a law of bring/paint.py
  joints     {name: [parent, from, to]} for a body that moves; face: a ball [x, y, z, radius] kept in one piece of picture
  states     {letter: {...}} for a thing that stands still in several ways, one picture set for all: scale (one number or three,
             a negative one mirrors), turn: degrees about x, y and z, sink: metres into the ground. Each gets its far versions
             (near, 10 m, 30 m) and its row in the park's list and the registry (put.py), in place of the old file
  registry   the file in assets/registry.d for a thing outside the parks' lists, with its class and its loader; part: the one part of an
             older model there that it replaces, whose other parts and named points stay
"""
import argparse
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import time

GAME = pathlib.Path(__file__).resolve().parents[2]
STEPS = GAME / "tools/tripo/bring"
# Which files decide whether a step has to run again.
NEEDS = {
    "shape": ["common.py", "mend.py", "shape.py"],
    "bake": ["bake.py"],
    "heal": ["paint.py", "heal.py"],
    "finish": ["finish.py"],
    "prop": ["prop.py"],
    "look": ["look.py"],
    "put": ["put.py"],
}


def _sha(*files):
    made = hashlib.sha256()
    for file in files:
        made.update(pathlib.Path(file).read_bytes())
    return made.hexdigest()


def _run(python, work, recipe, step):
    log = work / (step + ".log")
    with open(log, "w") as out:
        bad = subprocess.call([python, str(STEPS / (step + ".py")), str(work), str(recipe)], stdout=out, stderr=subprocess.STDOUT)
    if bad:
        sys.exit("bring: %s failed\n%s" % (step, log.read_text()[-1500:]))


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("name")
    ask.add_argument("--raw")
    ask.add_argument("--again", choices=NEEDS)
    ask.add_argument("--stay", action="store_true", help="stop before the engine")
    args = ask.parse_args()
    python = os.environ.get("BRING_PYTHON", sys.executable)
    recipe = GAME / "tools/tripo/models" / (args.name + ".json")
    row = json.loads(recipe.read_text())
    work = GAME / "artifacts/local/bring" / args.name
    work.mkdir(parents=True, exist_ok=True)
    (work.parent / ".gdignore").touch()  # or the engine chokes on the bought mesh and then silently imports nothing at all
    if args.raw:
        shutil.copyfile(args.raw, work / "raw.glb")
    done_file = work / "done.json"
    done = json.loads(done_file.read_text()) if done_file.exists() else {}
    sofar = _sha(work / "raw.glb") + json.dumps({key: row[key] for key in row if key != "states"})
    fresh = True
    for step, files in NEEDS.items():
        if step == "prop" and "states" not in row or step == "put" and (args.stay or not {"states", "registry"} & row.keys()):
            continue
        sofar = hashlib.sha256((sofar + _sha(*(STEPS / file for file in files)) + (json.dumps(row["states"]) if step == "prop" else "")).encode()).hexdigest()
        fresh = fresh and done.get(step) == sofar and args.again != step
        if fresh:
            continue
        begin = time.time()
        _run(python, work, recipe, step)
        done[step] = sofar
        done_file.write_text(json.dumps(done))
        print("%-7s %4.0f s" % (step, time.time() - begin), flush=True)
    print((work / "facts.json").read_text())
    return row, work, args.stay


if __name__ == "__main__":
    main()
