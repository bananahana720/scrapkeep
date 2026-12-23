"""Clothes that hang for real: a cloth run over the body gives the folds, a light net carries them as a normal map.

A run takes a minute or two, so sewn pieces are kept as .npz beside the bench output and made again only when missing.
"""
import math
import os
import time

import bmesh
import bpy
import numpy as np

import clay
from clay import F, Clay, length, only, points, put


def sew(out, solid, box, cell, body, body_box, keep, pin, faces=10000, grow=-0.2, stiff=2.0, frames=30):
    """solid: Clay of the garment. body(p): distance to what is under it. keep(p): False where the cloth is open.
    pin(p): 1 where it is held (belt, cuffs, collar). Writes the hung cloth to out."""
    t0 = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = solid.mesh("cloth", box[0], box[1], cell, faces, snap=2)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    stay = keep(points(ob.data))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not stay[v.index]], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    under = Clay(False).add(body)
    core = under.mesh("core", body_box[0], body_box[1], 0.008, 5000, snap=1)
    only(core)
    bpy.ops.object.modifier_add(type="COLLISION")
    core.collision.thickness_outer = 0.003
    core.collision.cloth_friction = 12
    only(ob)
    start = points(ob.data)
    held = np.clip(pin(start), 0, 1)
    group = ob.vertex_groups.new(name="pin")
    for i in np.nonzero(held > 0.001)[0]:
        group.add([int(i)], float(held[i]), "REPLACE")
    run = ob.modifiers.new("cloth", "CLOTH")
    s, c = run.settings, run.collision_settings
    s.quality, s.mass, s.air_damping = 6, 0.25, 3
    s.tension_stiffness = s.compression_stiffness = 25
    s.shear_stiffness, s.bending_stiffness = 8, stiff
    s.shrink_min = grow
    s.vertex_group_mass, s.pin_stiffness = "pin", 1
    c.use_self_collision = True
    c.self_distance_min = c.distance_min = 0.003
    c.collision_quality = 3
    run.point_cache.frame_end = frames
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, frames
    for f in range(1, frames + 1):
        scene.frame_set(f)
    hung = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    p = points(hung)
    far = float(length(p - start).max())
    if not np.isfinite(p).all() or far > 0.25:
        raise RuntimeError(f"the cloth for {out} flew off ({far:.2f} m)")
    # One light pass takes the weave of the net out, not the folds.
    e = np.empty(len(hung.edges) * 2, np.int32)
    hung.edges.foreach_get("vertices", e)
    e = e.reshape(-1, 2)
    for _ in range(2):
        mean, n = np.zeros_like(p), np.zeros(len(p), F)
        np.add.at(mean, e[:, 0], p[e[:, 1]])
        np.add.at(mean, e[:, 1], p[e[:, 0]])
        np.add.at(n, e.ravel(), 1)
        p = p + (mean / np.maximum(n, 1)[:, None] - p) * 0.45
    quads = np.array([list(f.vertices) if len(f.vertices) == 4 else list(f.vertices) + [f.vertices[2]] for f in hung.polygons], np.int32)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    np.savez_compressed(out, p=p, f=quads)
    print("SEWN", os.path.basename(out), len(quads), "faces, moved up to", round(far, 3), "m,", round(time.time() - t0, 1), "s", flush=True)


def wear(name, path, quads, hem=0.010):
    """The hung cloth as a light net with turned-in hems, and a Cast that remembers every fold."""
    z = np.load(path)
    faces = [tuple(q[:3]) if q[2] == q[3] else tuple(q) for q in z["f"].tolist()]
    me = bpy.data.meshes.new(name)
    me.from_pydata(z["p"].tolist(), [], faces)
    me.update()
    cast = clay.Cast(me)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    only(ob)
    clay.clean(me)
    bpy.ops.object.quadriflow_remesh(mode="FACES", target_faces=quads, use_mesh_symmetry=False, use_preserve_boundary=True)
    me = ob.data
    if len(me.polygons) > quads * 3:
        raise RuntimeError(f"{name}: the quad net failed")
    at, n = cast.find(points(me))
    put(me, at)
    f = me.polygons[len(me.polygons) // 2]
    if float(np.dot(np.array(f.normal), n[f.vertices[0]])) < 0:
        me.flip_normals()
    turn_in(ob, hem)
    return ob, cast


def turn_in(ob, depth):
    """Fold every open edge inwards, so a hem or cuff has a thickness and no see-through border."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    rim = [e for e in bm.edges if e.is_boundary]
    for step in (0.5, 1.0):
        way = {v: -v.normal * depth * 0.55 for e in rim for v in e.verts}
        new = bmesh.ops.extrude_edge_only(bm, edges=rim)["geom"]
        pairs = [v for v in new if isinstance(v, bmesh.types.BMVert)]
        olds = {}
        for v in pairs:
            for e in v.link_edges:
                o = e.other_vert(v)
                if o in way:
                    olds[v] = o
        for v, o in olds.items():
            v.co = o.co + way[o]
            if step == 1.0:
                inner = [e.other_vert(o) for e in o.link_edges if e.other_vert(o) is not v and e.other_vert(o) not in olds]
                if inner:
                    v.co += (inner[0].co - o.co) * 0.4
        rim = [e for e in new if isinstance(e, bmesh.types.BMEdge)]
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
