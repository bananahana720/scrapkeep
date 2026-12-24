"""Repeatable repair for tailwater_window-col inside tailwater_window.glb.

There is no original Blender generator script for tailwater_window.glb in tools/blender/.
The authored 65x24 lofted -col mesh omits the outer pinching rock shelves on both abutments,
leaving drawn rock up to 2.687 m outside -col (and up to 0.414 m of -col outside drawn)
in the band a ball can reach [ground - 0.1, ground + 6.0].

This script builds a new -col mesh directly from the drawn mesh using Blender's COLLAPSE
decimation restricted strictly to vertices outside the reachable band (every vertex within
[ground - 0.5, ground + 6.5] and its immediate neighbors stay pinned at exact 0.000 m error).
Only meshes[1] (tailwater_window-col) is replaced in the GLB; meshes[0] (tailwater_window)
keeps its original binary bytes verbatim (verified by SHA-256).

Usage (from repo root):
  python3 sketches/core-loop/tools/blender/park/repair_tailwater_window_col.py [--check-only]
"""
import argparse
import hashlib
import json
import math
import os
import shutil
import struct
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
GLB = os.path.join(SKETCH, "assets", "models", "park", "tailwater_window.glb")
GROUND_BIN = os.path.join(SKETCH, "assets", "park", "park_dam", "ground.bin")
PARK_JSON = os.path.join(SKETCH, "src", "world", "park", "park_dam.json")

SIDE = 801
HALF_M = 800.0
STEP_M = 2.0
REACH_LO = -0.1
REACH_HI = 6.0
PIN_LO = -0.6
PIN_HI = 6.8
TARGET_TRIS = 4500


def read_gcpf(path):
    with open(path, "rb") as f:
        raw = f.read()
    if raw[:4] != b"GCPF":
        return raw
    block = struct.unpack_from("<I", raw, 8)[0]
    total = struct.unpack_from("<I", raw, 12)[0]
    count = (total // block) + 1
    out = bytearray()
    at = 16 + 4 * count
    for i in range(count):
        sz = struct.unpack_from("<I", raw, 16 + 4 * i)[0]
        if sz > 0:
            out += subprocess.run(["zstd", "-d", "-q"], input=raw[at : at + sz], capture_output=True, check=True).stdout
        at += sz
    return bytes(out)


def load_height_fn():
    gb = read_gcpf(GROUND_BIN)
    heights = struct.unpack(f"<{SIDE * SIDE}f", gb[: 4 * SIDE * SIDE])

    def h(x, z):
        fx = max(0.0, min(SIDE - 1.0001, (x + HALF_M) / STEP_M))
        fz = max(0.0, min(SIDE - 1.0001, (z + HALF_M) / STEP_M))
        i, j = int(fx), int(fz)
        u, v = fx - i, fz - j
        a = heights[j * SIDE + i]
        b = heights[j * SIDE + i + 1]
        c = heights[(j + 1) * SIDE + i]
        d = heights[(j + 1) * SIDE + i + 1]
        return a + u * (b - a) + v * (c - a) if u + v <= 1.0 else d + (1.0 - u) * (c - d) + (1.0 - v) * (b - d)

    return h


def load_glb(path):
    with open(path, "rb") as f:
        raw = f.read()
    jlen = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20 : 20 + jlen].decode("utf-8"))
    blen = struct.unpack_from("<I", raw, 20 + jlen)[0]
    body = raw[28 + jlen : 28 + jlen + blen]
    return doc, body


def accessor_raw_slice(doc, body, idx):
    a = doc["accessors"][idx]
    bv = doc["bufferViews"][a["bufferView"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    fmt = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[a["componentType"]]
    esize = struct.calcsize(fmt)
    stride = bv.get("byteStride", w * esize)
    return body[start : start + a["count"] * stride]


def read_accessor(doc, body, idx):
    a = doc["accessors"][idx]
    bv = doc["bufferViews"][a["bufferView"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    fmt = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}[a["componentType"]]
    esize = struct.calcsize(fmt)
    stride = bv.get("byteStride", w * esize)
    return [struct.unpack_from("<" + fmt * w, body, start + n * stride) for n in range(a["count"])]


def mesh_data(doc, body, mesh_idx):
    prim = doc["meshes"][mesh_idx]["primitives"][0]
    pts = read_accessor(doc, body, prim["attributes"]["POSITION"])
    idx = [x[0] for x in read_accessor(doc, body, prim["indices"])]
    faces = [(idx[k], idx[k + 1], idx[k + 2]) for k in range(0, len(idx), 3)]
    return pts, faces


def drawn_hashes(doc, body):
    prim = doc["meshes"][0]["primitives"][0]
    out = {}
    for key, ai in sorted(prim["attributes"].items()):
        out[key] = hashlib.sha256(accessor_raw_slice(doc, body, ai)).hexdigest()
    out["indices"] = hashlib.sha256(accessor_raw_slice(doc, body, prim["indices"])).hexdigest()
    return out


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm2(a):
    return a[0] * a[0] + a[1] * a[1] + a[2] * a[2]


def dist2_pt_tri(p, a, b, c):
    ab = sub(b, a)
    ac = sub(c, a)
    ap = sub(p, a)
    d1, d2 = dot(ab, ap), dot(ac, ap)
    if d1 <= 0.0 and d2 <= 0.0:
        return norm2(ap)
    bp = sub(p, b)
    d3, d4 = dot(ab, bp), dot(ac, bp)
    if d3 >= 0.0 and d4 <= d3:
        return norm2(bp)
    vc = d1 * d4 - d3 * d2
    if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
        v = d1 / (d1 - d3)
        return norm2((ap[0] - v * ab[0], ap[1] - v * ab[1], ap[2] - v * ab[2]))
    cp = sub(p, c)
    d5, d6 = dot(ab, cp), dot(ac, cp)
    if d6 >= 0.0 and d5 <= d6:
        return norm2(cp)
    vb = d5 * d2 - d1 * d6
    if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
        w = d2 / (d2 - d6)
        return norm2((ap[0] - w * ac[0], ap[1] - w * ac[1], ap[2] - w * ac[2]))
    va = d3 * d6 - d5 * d4
    if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
        w = (d4 - d3) / ((d4 - d3) + (d5 - d6))
        return norm2(sub(p, (b[0] + w * (c[0] - b[0]), b[1] + w * (c[1] - b[1]), b[2] + w * (c[2] - b[2]))))
    denom = 1.0 / (va + vb + vc)
    v, w = vb * denom, vc * denom
    return norm2(sub(p, (a[0] + ab[0] * v + ac[0] * w, a[1] + ab[1] * v + ac[1] * w, a[2] + ab[2] * v + ac[2] * w)))


def ray_hit_dist(orig, d, tris):
    best = math.inf
    for a, b, c in tris:
        e1, e2 = sub(b, a), sub(c, a)
        hv = cross(d, e2)
        det = dot(e1, hv)
        if abs(det) < 1e-8:
            continue
        inv = 1.0 / det
        sv = sub(orig, a)
        u = inv * dot(sv, hv)
        if u < 0.0 or u > 1.0:
            continue
        q = cross(sv, e1)
        v = inv * dot(d, q)
        if v < 0.0 or u + v > 1.0:
            continue
        tv = inv * dot(e2, q)
        if 1e-4 < tv < best:
            best = tv
    return best


def measure_passage(col_wtris, h_fn):
    # Path through tailwater_window from incline_apron_lane: (-24,405) -> (-8,455) -> (0,505)
    # Sample every 1 m in z across the arch span z=445..492.
    def path_x(z):
        if z <= 455.0:
            u = (z - 405.0) / 50.0
            return -24.0 + u * 16.0
        u = (z - 455.0) / 50.0
        return -8.0 + u * 8.0

    # Perpendicular to heading (-8,455)-(0,505) -> dir=(8,50) normalized
    l = math.hypot(8.0, 50.0)
    dx, dz = 8.0 / l, 50.0 / l
    rx, rz = dz, -dx
    narrow_w = (math.inf, 0.0, 0.0, 0.0)
    low_h = (math.inf, 0.0, 0.0)
    for zi in range(446, 492):
        z = float(zi)
        x = path_x(z)
        y = h_fn(x, z) + 1.05
        d_left = ray_hit_dist((x, y, z), (-rx, 0.0, -rz), col_wtris)
        d_right = ray_hit_dist((x, y, z), (rx, 0.0, rz), col_wtris)
        d_up = ray_hit_dist((x, y, z), (0.0, 1.0, 0.0), col_wtris)
        width = d_left + d_right
        if math.isfinite(width) and width < narrow_w[0]:
            narrow_w = (width, x, z, d_left)
        if math.isfinite(d_up) and d_up + 1.05 < low_h[0]:
            low_h = (d_up + 1.05, x, z)
    return narrow_w, low_h


def make_grid(tris, cell=3.0):
    grid = {}
    for ti, (a, b, c) in enumerate(tris):
        for gx in range(int(math.floor(min(a[0], b[0], c[0]) / cell)), int(math.floor(max(a[0], b[0], c[0]) / cell)) + 1):
            for gy in range(int(math.floor(min(a[1], b[1], c[1]) / cell)), int(math.floor(max(a[1], b[1], c[1]) / cell)) + 1):
                for gz in range(int(math.floor(min(a[2], b[2], c[2]) / cell)), int(math.floor(max(a[2], b[2], c[2]) / cell)) + 1):
                    grid.setdefault((gx, gy, gz), []).append(ti)
    return grid


def min_dist(p, tris, grid, cell=3.0, max_r=6.0):
    cx, cy, cz = int(math.floor(p[0] / cell)), int(math.floor(p[1] / cell)), int(math.floor(p[2] / cell))
    best2 = 1e18
    for r in range(0, int(math.ceil(max_r / cell)) + 1):
        seen = set()
        for dx in range(-r, r + 1):
            for dy in range(-r, r + 1):
                for dz in range(-r, r + 1):
                    if max(abs(dx), abs(dy), abs(dz)) != r:
                        continue
                    for ti in grid.get((cx + dx, cy + dy, cz + dz), ()):
                        if ti in seen:
                            continue
                        seen.add(ti)
                        d2 = dist2_pt_tri(p, *tris[ti])
                        if d2 < best2:
                            best2 = d2
        if r >= 1 and best2 <= (max(0, r - 1) * cell) ** 2:
            return math.sqrt(best2)
    return math.sqrt(best2)


def max_surface_error(src_tris, dst_tris, h_fn):
    grid = make_grid(dst_tris)
    worst = 0.0
    over = 0
    total = 0
    worst_pt = None
    for a, b, c in src_tris:
        m = ((a[0] + b[0] + c[0]) / 3.0, (a[1] + b[1] + c[1]) / 3.0, (a[2] + b[2] + c[2]) / 3.0)
        gm = h_fn(m[0], m[2])
        if not (gm + REACH_LO <= m[1] <= gm + REACH_HI):
            continue
        total += 1
        d = min_dist(m, dst_tris, grid)
        pt_w = m
        for pt in (a, b, c):
            gp = h_fn(pt[0], pt[2])
            if gp + REACH_LO <= pt[1] <= gp + REACH_HI:
                dp = min_dist(pt, dst_tris, grid)
                if dp > d:
                    d = dp
                    pt_w = pt
        if d > worst:
            worst = d
            worst_pt = pt_w
        if d > 0.15:
            over += 1
    return total, over, worst, worst_pt


def edge_stats(pts, faces):
    lo = math.inf
    hi = 0.0
    tiny = 0
    for a, b, c in faces:
        for i, j in ((a, b), (b, c), (c, a)):
            p, q = pts[i], pts[j]
            L = math.sqrt((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2)
            if L < lo:
                lo = L
            if L > hi:
                hi = L
            if L < 0.05:
                tiny += 1
    return lo, hi, tiny


def run_blender_decimate(pts, faces, pinned_indices, target_tris):
    blender = shutil.which("blender") or os.path.expanduser("~/.local/bin/blender")
    with tempfile.TemporaryDirectory() as td:
        in_json = os.path.join(td, "in.json")
        out_json = os.path.join(td, "out.json")
        py_path = os.path.join(td, "dec.py")
        with open(in_json, "w") as f:
            json.dump({"verts": pts, "faces": faces, "pinned": sorted(pinned_indices), "target": target_tris}, f)
        with open(py_path, "w") as f:
            f.write(
                """
import json, bpy, bmesh
with open(%r) as f:
    data = json.load(f)
bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new("col")
me.from_pydata(data["verts"], [], data["faces"])
me.update()
obj = bpy.data.objects.new("col", me)
bpy.context.collection.objects.link(obj)
bpy.context.view_layer.objects.active = obj
# Vertex group marks collapsible (NON-pinned) vertices with weight 1.0, pinned with 0.0.
pinned = set(data["pinned"])
vg = obj.vertex_groups.new(name="collapse")
free_idx = [i for i in range(len(data["verts"])) if i not in pinned]
vg.add(free_idx, 1.0, "REPLACE")
ratio = min(1.0, float(data["target"]) / float(len(data["faces"])))
# First try decimation strictly on non-pinned vertices; step ratio down if needed.
mod = obj.modifiers.new("dec", "DECIMATE")
mod.decimate_type = "COLLAPSE"
mod.ratio = ratio
mod.vertex_group = "collapse"
mod.invert_vertex_group = False
mod.use_collapse_triangulate = True
deps = bpy.context.evaluated_depsgraph_get()
ev = obj.evaluated_get(deps)
out_me = ev.to_mesh()
bm = bmesh.new()
bm.from_mesh(out_me)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
bm.verts.ensure_lookup_table()
bm.faces.ensure_lookup_table()
out_verts = [[v.co.x, v.co.y, v.co.z] for v in bm.verts]
out_faces = [[v.index for v in fc.verts] for fc in bm.faces]
bm.free()
ev.to_mesh_clear()
with open(%r, "w") as f:
    json.dump({"verts": out_verts, "faces": out_faces}, f)
"""
                % (in_json, out_json)
            )
        # Note: if free_ratio < desired, Blender computes ratio over the whole mesh; we retry with lower ratio until <= target.
        res = None
        for ratio_try in (target_tris, 3200, 2600, 2000, 1500, 1000):
            with open(in_json, "w") as f:
                json.dump({"verts": pts, "faces": faces, "pinned": sorted(pinned_indices), "target": ratio_try}, f)
            subprocess.run([blender, "--background", "--factory-startup", "--python", py_path], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            with open(out_json) as f:
                res = json.load(f)
            if len(res["faces"]) <= target_tris:
                break
        return [tuple(v) for v in res["verts"]], [tuple(fc) for fc in res["faces"]]


def pack_glb_replace_col(doc, body, new_pts, new_faces):
    # Preserve meshes[0] (tailwater_window) buffer views and accessors verbatim;
    # rebuild meshes[1] (tailwater_window-col) with fresh POSITION + indices at the end of a clean buffer.
    col_prim = doc["meshes"][1]["primitives"][0]
    pos_ai = col_prim["attributes"]["POSITION"]
    idx_ai = col_prim["indices"]
    col_bv_set = {doc["accessors"][pos_ai]["bufferView"], doc["accessors"][idx_ai]["bufferView"]}
    # Verify drawn mesh does NOT share bufferViews with col!
    drawn_prim = doc["meshes"][0]["primitives"][0]
    drawn_bvs = {doc["accessors"][ai]["bufferView"] for ai in drawn_prim["attributes"].values()}
    drawn_bvs.add(doc["accessors"][drawn_prim["indices"]]["bufferView"])
    assert drawn_bvs.isdisjoint(col_bv_set), "drawn and col share bufferView"

    def pad4(b):
        rem = len(b) % 4
        return b if rem == 0 else b + b"\x00" * (4 - rem)

    # Copy all non-col bufferViews verbatim so drawn mesh bytes are untouched.
    new_body = bytearray()
    bv_map = {}
    new_bvs = []
    for old_i, bv in enumerate(doc["bufferViews"]):
        if old_i in col_bv_set:
            continue
        start = bv.get("byteOffset", 0)
        chunk = body[start : start + bv["byteLength"]]
        off = len(new_body)
        new_body += pad4(chunk)
        nbv = dict(bv)
        nbv["byteOffset"] = off
        bv_map[old_i] = len(new_bvs)
        new_bvs.append(nbv)

    # Append new col POSITION (float32 VEC3) and INDICES (uint16/uint32 SCALAR).
    pos_bytes = b"".join(struct.pack("<3f", *p) for p in new_pts)
    min_p = [min(p[k] for p in new_pts) for k in range(3)]
    max_p = [max(p[k] for p in new_pts) for k in range(3)]
    pos_off = len(new_body)
    new_body += pad4(pos_bytes)
    pos_bv_i = len(new_bvs)
    new_bvs.append({"buffer": 0, "byteOffset": pos_off, "byteLength": len(pos_bytes), "target": 34962})

    flat_idx = [i for f in new_faces for i in f]
    use_u16 = len(new_pts) <= 65535
    idx_fmt = "<H" if use_u16 else "<I"
    idx_ct = 5123 if use_u16 else 5125
    idx_bytes = b"".join(struct.pack(idx_fmt, i) for i in flat_idx)
    idx_off = len(new_body)
    new_body += pad4(idx_bytes)
    idx_bv_i = len(new_bvs)
    new_bvs.append({"buffer": 0, "byteOffset": idx_off, "byteLength": len(idx_bytes), "target": 34963})

    new_doc = json.loads(json.dumps(doc))
    new_doc["bufferViews"] = new_bvs
    for ai, a in enumerate(new_doc["accessors"]):
        if ai == pos_ai:
            a["bufferView"] = pos_bv_i
            a["byteOffset"] = 0
            a["count"] = len(new_pts)
            a["min"] = min_p
            a["max"] = max_p
        elif ai == idx_ai:
            a["bufferView"] = idx_bv_i
            a["byteOffset"] = 0
            a["componentType"] = idx_ct
            a["count"] = len(flat_idx)
            a["min"] = [min(flat_idx)]
            a["max"] = [max(flat_idx)]
        else:
            a["bufferView"] = bv_map[a["bufferView"]]
    new_doc["buffers"][0]["byteLength"] = len(new_body)

    jbytes = json.dumps(new_doc, separators=(",", ":")).encode("utf-8")
    while len(jbytes) % 4 != 0:
        jbytes += b" "
    bbytes = bytes(pad4(new_body))
    total = 12 + 8 + len(jbytes) + 8 + len(bbytes)
    return struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(jbytes), 0x4E4F534A) + jbytes + struct.pack("<II", len(bbytes), 0x004E4942) + bbytes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check-only", action="store_true")
    args = ap.parse_args()

    with open(PARK_JSON) as f:
        park = json.load(f)
    row = next(r for r in park["park_rows"] if r["id"] == "tailwater_window")
    h_fn = load_height_fn()
    cx, cz = float(row["at"][0]), float(row["at"][1])
    base_y = h_fn(cx, cz)
    t = math.radians(float(row["yaw_deg"]))
    co, si = math.cos(t), math.sin(t)

    def xf(p):
        return (cx + p[0] * co + p[2] * si, base_y + p[1], cz - p[0] * si + p[2] * co)

    doc, body = load_glb(GLB)
    before_hashes = drawn_hashes(doc, body)
    d_pts, d_faces = mesh_data(doc, body, 0)
    old_pts, old_faces = mesh_data(doc, body, 1)
    d_wtris = [(xf(d_pts[a]), xf(d_pts[b]), xf(d_pts[c])) for a, b, c in d_faces]
    old_wtris = [(xf(old_pts[a]), xf(old_pts[b]), xf(old_pts[c])) for a, b, c in old_faces]

    old_edge = edge_stats(old_pts, old_faces)
    old_nw, old_lh = measure_passage(old_wtris, h_fn)
    print(f"OLD col: tris={len(old_faces)} verts={len(old_pts)} edge=[{old_edge[0]:.4f}, {old_edge[1]:.3f}] under5cm={old_edge[2]}")
    print(f"OLD passage: narrowest={old_nw[0]:.2f}m at=({old_nw[1]:.1f},{old_nw[2]:.1f}) lowest_soffit={old_lh[0]:.2f}m at=({old_lh[1]:.1f},{old_lh[2]:.1f})")

    if args.check_only:
        d2c = max_surface_error(d_wtris, old_wtris, h_fn)
        c2d = max_surface_error(old_wtris, d_wtris, h_fn)
        print(f"CHECK drawn->col: reach={d2c[0]} over0.15={d2c[1]} max={d2c[2]:.4f}m at={d2c[3]}")
        print(f"CHECK col->drawn: reach={c2d[0]} over0.15={c2d[1]} max={c2d[2]:.4f}m at={c2d[3]}")
        return

    # Pin every vertex within [ground + PIN_LO, ground + PIN_HI] AND its 1-ring neighbors so every
    # reachable triangle stays verbatim at 0.000 m error with zero boundary distortion.
    base_pin = set()
    for i, p in enumerate(d_pts):
        wp = xf(p)
        g = h_fn(wp[0], wp[2])
        if g + PIN_LO <= wp[1] <= g + PIN_HI:
            base_pin.add(i)
    pinned = set(base_pin)
    for a, b, c in d_faces:
        if a in base_pin or b in base_pin or c in base_pin:
            pinned.update((a, b, c))
    print(f"Pinned verts: {len(base_pin)} core, {len(pinned)} with 1-ring / {len(d_pts)} total")

    new_pts, new_faces = run_blender_decimate(d_pts, d_faces, pinned, TARGET_TRIS)
    new_edge = edge_stats(new_pts, new_faces)
    new_wtris = [(xf(new_pts[a]), xf(new_pts[b]), xf(new_pts[c])) for a, b, c in new_faces]
    new_nw, new_lh = measure_passage(new_wtris, h_fn)
    d2c = max_surface_error(d_wtris, new_wtris, h_fn)
    c2d = max_surface_error(new_wtris, d_wtris, h_fn)
    print(f"NEW col: tris={len(new_faces)} verts={len(new_pts)} edge=[{new_edge[0]:.4f}, {new_edge[1]:.3f}] under5cm={new_edge[2]}")
    print(f"NEW passage: narrowest={new_nw[0]:.2f}m at=({new_nw[1]:.1f},{new_nw[2]:.1f}) lowest_soffit={new_lh[0]:.2f}m at=({new_lh[1]:.1f},{new_lh[2]:.1f})")
    print(f"NEW drawn->col: reach={d2c[0]} over0.15={d2c[1]} max={d2c[2]:.4f}m")
    print(f"NEW col->drawn: reach={c2d[0]} over0.15={c2d[1]} max={c2d[2]:.4f}m")

    assert d2c[1] == 0 and c2d[1] == 0, f"surface error exceeded 0.15 m: d2c={d2c[2]:.4f} c2d={c2d[2]:.4f}"
    assert len(new_faces) <= 5000, f"too many tris: {len(new_faces)}"

    out_glb = pack_glb_replace_col(doc, body, new_pts, new_faces)
    with open(GLB, "wb") as f:
        f.write(out_glb)
    doc2, body2 = load_glb(GLB)
    after_hashes = drawn_hashes(doc2, body2)
    assert before_hashes == after_hashes, "DRAWN MESH CHANGED!"
    print(f"WROTE {GLB} ({len(out_glb)} bytes), drawn mesh SHA-256 IDENTICAL: {before_hashes}")


if __name__ == "__main__":
    main()
