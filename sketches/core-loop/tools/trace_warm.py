#!/usr/bin/env python3
"""Writes assets/park/<park>/warm_traces.json: the pictures and models that the park's trace_rows show, so that they
load with the park. Run it after a change of trace_rows or a new bake: python3 tools/trace_warm.py"""
import glob
import json
import math
import os

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CELLS, HALF, STEP = 800, 800.0, 2.0
# As ParkStamps.SURFACE_SLOTS and GROUNDS in ground_traces.gd. A net takes no mark.
GROUND = ["dust", "dust", "hard", "dust", "hard", None]
RUN = ["start", "run_a", "run_b"]
TILES = {"track": RUN, "circle": RUN, "stop": RUN + ["stop"], "skid": ["skid_a", "skid_b"], "scratches": ["scratch"], "dent": ["dent"]}
FAR = ["run_left", "run_right", "start_left", "start_right"]
WALL = {"knocks": ["knock_a", "knock_b", "knock_c"], "arrow": ["arrow"], "hello": ["hello"], "chalk": ["line_a", "line_b"]}
THINGS = {"glove": "trace_glove_post", "crumbs": "trace_lunch_crate", "punched_board": "trace_board"}


def line(row):
    if "points" in row:
        points = row["points"]
    else:
        yaw = math.radians(row["yaw_deg"])
        points = [[row["at"][0] + math.sin(yaw) * k, row["at"][1] + math.cos(yaw) * k] for k in (-26, 26)]
    for (ax, az), (bx, bz) in zip(points, points[1:]):
        count = int(math.hypot(bx - ax, bz - az)) + 1
        for k in range(count + 1):
            yield ax + (bx - ax) * k / count, az + (bz - az) * k / count


def pictures(kind, tile):
    paths = ["assets/textures/traces/%s_%s_%s.png" % (kind, tile, part) for part in ("colour", "surface", "normal")]
    return [path for path in paths if os.path.exists(os.path.join(HERE, path))]


def shown(park, surface):
    for row in park["trace_rows"]:
        # On cloth a dent is a mat, and highdraft_cloth.gd draws it.
        if "air" in park and row["kind"] == "dent":
            continue
        grounds = {GROUND[surface[int((z + HALF) // STEP) * CELLS + int((x + HALF) // STEP)]] for x, z in line(row)} - {None}
        if park.get("chute_rows"):
            grounds.add("hard")
        for tile in TILES.get(row["kind"], []) + [t for t in ("boot_print", "grease") if row.get("beside") == t]:
            for kind in grounds:
                yield from pictures(kind, tile)
        if row["kind"] == "track" and grounds:
            for tile in FAR:
                yield from pictures("far", tile)
        for tile in WALL.get(row["kind"], []) + WALL.get(row.get("beside"), []):
            yield from pictures("wall", tile)
        if row.get("beside") in THINGS:
            yield "assets/models/camp/story/%s.glb" % THINGS[row["beside"]]


for path in sorted(glob.glob(HERE + "/src/world/park/park_*.json")):
    park = json.load(open(path))
    folder = "%s/assets/park/%s" % (HERE, os.path.basename(path)[:-5])
    if park.get("trace_rows"):
        paths = sorted({"res://" + p for p in shown(park, open(folder + "/surface.bin", "rb").read())})
        with open(folder + "/warm_traces.json", "w") as out:
            out.write(json.dumps(paths, indent=2) + "\n")
        print(os.path.basename(folder), len(paths))
