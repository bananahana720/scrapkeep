"""Materials, solids and the light stage for the display's instruments.

Every part is rendered four times from the front: sun from the left, sun from the right, open sky, and its
own small lamp. The game adds the four together with the colours of the place it is in, so a baked part is
lit by the park it hangs in (assets/ui/instruments/part.gdshader).
"""
import math
import os
import random
import sys

import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import cycles_device  # noqa: E402

PASSES = ("left", "right", "sky", "lamp")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = int(os.environ.get("BAKE_SAMPLES", "96"))
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 6
    s.render.film_transparent = True
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    cycles_device.use(s)
    return s


# --- materials -------------------------------------------------------------------------------------

def _new(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n = m.node_tree.nodes
    return m, n, m.node_tree.links, n["Principled BSDF"]


def _noise(n, scale, detail=6.0, rough=0.6, seed=0.0):
    t = n.new("ShaderNodeTexNoise")
    t.noise_dimensions = "4D"
    t.inputs["W"].default_value = seed
    t.inputs["Scale"].default_value = scale
    t.inputs["Detail"].default_value = detail
    t.inputs["Roughness"].default_value = rough
    return t.outputs[0]


def _ramp(n, l, src, stops):
    r = n.new("ShaderNodeValToRGB")
    e = r.color_ramp.elements
    while len(e) < len(stops):
        e.new(0.5)
    for i, (at, col) in enumerate(stops):
        e[i].position = at
        e[i].color = (*col, 1.0) if isinstance(col, tuple) else (col, col, col, 1.0)
    l.new(src, r.inputs[0])
    return r.outputs[0]


def _math(n, l, op, a, b):
    m = n.new("ShaderNodeMath")
    m.operation = op
    for i, v in enumerate((a, b)):
        if isinstance(v, (int, float)):
            m.inputs[i].default_value = v
        else:
            l.new(v, m.inputs[i])
    return m.outputs[0]


def _mix(n, l, fac, a, b):
    m = n.new("ShaderNodeMix")
    m.data_type = "RGBA"
    for sock, v in ((m.inputs[0], fac), (m.inputs[6], a), (m.inputs[7], b)):
        if isinstance(v, (int, float)):
            sock.default_value = v
        elif isinstance(v, tuple):
            sock.default_value = (*v, 1.0)
        else:
            l.new(v, sock)
    return m.outputs[2]


def _edges(n, l, radius):
    """1 on convex edges, where hands and stones take the paint off first."""
    b = n.new("ShaderNodeBevel")
    b.inputs["Radius"].default_value = radius
    g = n.new("ShaderNodeNewGeometry")
    d = n.new("ShaderNodeVectorMath")
    d.operation = "DOT_PRODUCT"
    l.new(b.outputs[0], d.inputs[0])
    l.new(g.outputs["Normal"], d.inputs[1])
    return _ramp(n, l, d.outputs["Value"], [(0.90, 1.0), (0.998, 0.0)])


def _hollows(n, l, dist):
    a = n.new("ShaderNodeAmbientOcclusion")
    a.inputs["Distance"].default_value = dist
    return _ramp(n, l, a.outputs["AO"], [(0.25, 1.0), (0.85, 0.0)])


def metal(name, base, tarnish, rough=0.26, grime=0.8, scale=5.0, seed=0.0):
    m, n, l, p = _new(name)
    blotch = _ramp(n, l, _noise(n, scale, seed=seed), [(0.38, 0.0), (0.60, 1.0)])
    dirt = _math(n, l, "MAXIMUM", _math(n, l, "MULTIPLY", blotch, 0.60), _math(n, l, "MULTIPLY", _hollows(n, l, 0.16), grime))
    worn = _edges(n, l, 0.02)
    dirt = _math(n, l, "MULTIPLY", dirt, _math(n, l, "SUBTRACT", 1.0, _math(n, l, "MULTIPLY", worn, 0.8)))
    l.new(_mix(n, l, dirt, base, tarnish), p.inputs["Base Color"])
    p.inputs["Metallic"].default_value = 1.0
    fine = _noise(n, 60.0, 3.0, 0.7, seed + 3.0)
    l.new(_math(n, l, "ADD", rough, _math(n, l, "ADD", _math(n, l, "MULTIPLY", dirt, 0.35), _math(n, l, "MULTIPLY", fine, 0.12))), p.inputs["Roughness"])
    b = n.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = 0.12
    b.inputs["Distance"].default_value = 0.01
    l.new(_noise(n, 22.0, 8.0, 0.65, seed + 7.0), b.inputs["Height"])
    l.new(b.outputs[0], p.inputs["Normal"])
    return m


def paint(name, coat, under=(0.16, 0.075, 0.04), rough=0.32, chips=0.6, gloss=0.5, seed=0.0, edge=0.05):
    """Enamel or paint on steel: glossy coat, chipped to rust and bare metal on the edges."""
    m, n, l, p = _new(name)
    grain = _noise(n, 9.0, 9.0, 0.68, seed)
    worn = _math(n, l, "MULTIPLY", _edges(n, l, edge), _ramp(n, l, grain, [(0.36, 0.0), (0.52, 1.0)]))
    spots = _ramp(n, l, _noise(n, 3.2, 10.0, 0.72, seed + 5.0), [(0.66 - 0.06 * chips, 0.0), (0.68 - 0.06 * chips, 1.0)])
    bare = _ramp(n, l, _math(n, l, "MAXIMUM", _math(n, l, "MULTIPLY", worn, 0.4 + chips), _math(n, l, "MULTIPLY", spots, chips)), [(0.38, 0.0), (0.46, 1.0)])
    dull = _math(n, l, "MULTIPLY", _hollows(n, l, 0.2), 0.7)
    stain = _math(n, l, "MULTIPLY", _ramp(n, l, _noise(n, 1.7, 6.0, 0.6, seed + 9.0), [(0.4, 0.0), (0.75, 1.0)]), 0.28)
    dark = tuple(c * 0.28 for c in coat)
    c = _mix(n, l, _math(n, l, "MAXIMUM", dull, stain), coat, dark)
    l.new(_mix(n, l, bare, c, _mix(n, l, _ramp(n, l, grain, [(0.45, 0.0), (0.6, 1.0)]), under, (0.36, 0.33, 0.30))), p.inputs["Base Color"])
    l.new(_math(n, l, "ADD", rough, _math(n, l, "MULTIPLY", bare, 0.4)), p.inputs["Roughness"])
    l.new(_math(n, l, "MULTIPLY", bare, 0.45), p.inputs["Metallic"])
    p.inputs["Coat Weight"].default_value = gloss
    p.inputs["Coat Roughness"].default_value = 0.12
    b = n.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = 0.35
    b.inputs["Distance"].default_value = 0.012
    l.new(_math(n, l, "SUBTRACT", _math(n, l, "MULTIPLY", _noise(n, 4.0, 3.0, 0.5, seed + 2.0), 0.35), bare), b.inputs["Height"])
    l.new(b.outputs[0], p.inputs["Normal"])
    return m


def printed(name, path, rough=0.4):
    """A dial or card printed by a picture (object XY, 2 units wide)."""
    m, n, l, p = _new(name)
    t = n.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path)
    c = n.new("ShaderNodeTexCoord")
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.5, 0.5, 1.0)
    mp.inputs["Location"].default_value = (0.5, 0.5, 0.0)
    l.new(c.outputs["Object"], mp.inputs[0])
    l.new(mp.outputs[0], t.inputs[0])
    l.new(t.outputs[0], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rough
    return m


def plain(name, col, rough=0.5, metallic=0.0, emit=0.0):
    m, n, l, p = _new(name)
    p.inputs["Base Color"].default_value = (*col, 1.0)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metallic
    if emit:
        p.inputs["Emission Color"].default_value = (*col, 1.0)
        p.inputs["Emission Strength"].default_value = emit
    return m


def glass_sheen():
    """Only what glass throws back. The game adds it over whatever lies behind the glass."""
    m, n, l, p = _new("sheen")
    p.inputs["Base Color"].default_value = (0, 0, 0, 1)
    p.inputs["Roughness"].default_value = 0.04
    p.inputs["IOR"].default_value = 1.5
    return m


# --- solids ----------------------------------------------------------------------------------------

def _done(ob, mat, bevel=0.0, seg=3, smooth=True):
    if mat is not None:
        ob.data.materials.append(mat)
    if bevel:
        b = ob.modifiers.new("b", "BEVEL")
        b.width = bevel
        b.segments = seg
        b.limit_method = "ANGLE"
    if smooth:
        for f in ob.data.polygons:
            f.use_smooth = True
        ob.modifiers.new("w", "WEIGHTED_NORMAL")
    return ob


def lathe(rings, mat, at=(0, 0, 0), seg=96, axis="Z", closed=False):
    """Turned on a lathe: (radius, height) from the bottom to the top."""
    verts, faces = [], []
    k = len(rings)
    for i in range(seg):
        a = math.tau * i / seg
        for r, z in rings:
            verts.append((math.cos(a) * r, math.sin(a) * r, z))
    for i in range(seg):
        j = (i + 1) % seg
        for q in range(k - 1 + (1 if closed else 0)):
            w = (q + 1) % k
            faces.append((i * k + q, j * k + q, j * k + w, i * k + w))
    me = bpy.data.meshes.new("lathe")
    me.from_pydata(verts, [], faces)
    me.validate()
    ob = bpy.data.objects.new("lathe", me)
    bpy.context.collection.objects.link(ob)
    ob.location = at
    if axis == "Y":
        ob.rotation_euler = (-math.pi / 2, 0, 0)
    elif axis == "X":
        ob.rotation_euler = (0, math.pi / 2, 0)
    _done(ob, mat, smooth=False)
    for f in me.polygons:
        f.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(38))
    return ob


def box(size, at, mat, bevel=0.03, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=rot)
    ob = bpy.context.object
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _done(ob, mat, bevel)


def plate(points, depth, at, mat, bevel=0.02, holes=()):
    """A flat piece cut from sheet: outline in XY, thick in Z."""
    cu = bpy.data.curves.new("plate", "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = depth * 0.5
    cu.bevel_depth = bevel
    cu.bevel_resolution = 3
    for loop in (points, *holes):
        sp = cu.splines.new("POLY")
        sp.points.add(len(loop) - 1)
        for i, q in enumerate(loop):
            sp.points[i].co = (q[0], q[1], 0, 1)
        sp.use_cyclic_u = True
    ob = bpy.data.objects.new("plate", cu)
    ob.location = at
    bpy.context.collection.objects.link(ob)
    cu.materials.append(mat)
    return ob


def wire(points, radius, mat, cyclic=False):
    cu = bpy.data.curves.new("wire", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 4
    sp = cu.splines.new("NURBS")
    sp.points.add(len(points) - 1)
    for i, q in enumerate(points):
        sp.points[i].co = (*q, 1)
    sp.use_endpoint_u = True
    sp.order_u = 3
    sp.use_cyclic_u = cyclic
    ob = bpy.data.objects.new("wire", cu)
    bpy.context.collection.objects.link(ob)
    cu.materials.append(mat)
    return ob


def circle(r, seg=64, at=(0, 0), start=0.0, end=math.tau):
    full = abs(end - start - math.tau) < 1e-6
    return [(at[0] + math.cos(start + (end - start) * i / (seg if full else seg - 1)) * r,
             at[1] + math.sin(start + (end - start) * i / (seg if full else seg - 1)) * r) for i in range(seg)]


def rounded(w, h, r, at=(0, 0), seg=8):
    out = []
    for cx, cy, a in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(seg + 1):
            t = math.radians(a + 90 * i / seg)
            out.append((at[0] + cx + math.cos(t) * r, at[1] + cy + math.sin(t) * r))
    return out


def rivet(at, r, mat, flat=0.55):
    pts = [(math.cos(t) * r, math.sin(t) * r * flat) for t in [math.pi / 2 * i / 8 for i in range(9)]]
    return lathe([(r * 1.12, -0.02), (r * 1.12, 0.0), *pts[:-1], (0.0001, r * flat)], mat, at, 28)


def screw(at, r, mat, dark, turn=None):
    turn = random.uniform(0, math.pi) if turn is None else turn
    lathe([(r, -0.03), (r, r * 0.35), (r * 0.86, r * 0.52), (0.0001, r * 0.56)], mat, at, 32)
    box((r * 1.7, r * 0.26, r * 0.3), (at[0], at[1], at[2] + r * 0.52), dark, 0.0, (0, 0, turn))


def hexbolt(at, r, mat, turn=None):
    turn = random.uniform(0, 1) if turn is None else turn
    plate([(math.cos(turn + math.tau * i / 6) * r, math.sin(turn + math.tau * i / 6) * r) for i in range(6)], r * 0.7,
          (at[0], at[1], at[2] + r * 0.35), mat, r * 0.12)
    lathe([(r * 1.35, -0.02), (r * 1.35, r * 0.1), (r * 1.2, r * 0.16), (0.0001, r * 0.16)], mat, at, 32)


# --- the light stage -------------------------------------------------------------------------------

def _area(name, at, size, power, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, "AREA")
    d.shape = "DISK"
    d.size = size
    d.energy = power
    d.color = color
    ob = bpy.data.objects.new(name, d)
    ob.location = at
    c = ob.constraints.new("TRACK_TO")
    aim = bpy.data.objects.new(name + "_aim", None)
    bpy.context.collection.objects.link(aim)
    c.target = aim
    c.track_axis, c.up_axis = "TRACK_NEGATIVE_Z", "UP_Y"
    bpy.context.collection.objects.link(ob)
    return ob


def _sky():
    w = bpy.data.worlds.new("sky")
    bpy.context.scene.world = w
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    g = n.new("ShaderNodeTexCoord")
    s = n.new("ShaderNodeSeparateXYZ")
    l.new(g.outputs["Generated"], s.inputs[0])
    # Screen up is Y here: bright sky above, a pale band at the horizon, dim ground below.
    r = _ramp(n, l, _math(n, l, "ADD", _math(n, l, "MULTIPLY", s.outputs["Y"], 0.5), 0.5),
              [(0.0, 0.10), (0.44, 0.20), (0.50, 0.95), (0.58, 0.62), (1.0, 1.0)])
    l.new(r, n["Background"].inputs[0])
    return n["Background"].inputs[1]


def stage(width, height, px, lamp=None, scene=None):
    """Camera and lights for a part `width` x `height` units, `px` pixels to the unit."""
    s = scene or bpy.context.scene
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(width, height)
    cam.location = (0, 0, 20)
    bpy.context.collection.objects.link(cam)
    s.camera = cam
    s.render.resolution_x = round(width * px)
    s.render.resolution_y = round(height * px)
    k = max(width, height, 2.0)
    lights = {
        "left": [_area("l", (-3.2 * k, 3.6 * k, 3.6 * k), 1.5 * k, 235 * k * k)],
        "right": [_area("r", (3.2 * k, 3.6 * k, 3.6 * k), 1.5 * k, 235 * k * k)],
        "lamp": lamp() if lamp else [],
    }
    return lights, _sky()


def shoot(out, lights, sky, passes=PASSES):
    s = bpy.context.scene
    for p in passes:
        for name, group in lights.items():
            for ob in group:
                ob.hide_render = name != p
        sky.default_value = 0.62 if p == "sky" else 0.0
        s.render.filepath = "%s.%s.png" % (out, p)
        bpy.ops.render.render(write_still=True)


def point(at, power, size=0.1, color=(1, 1, 1)):
    d = bpy.data.lights.new("lamp", "POINT")
    d.energy = power
    d.shadow_soft_size = size
    d.color = color
    ob = bpy.data.objects.new("lamp", d)
    ob.location = at
    bpy.context.collection.objects.link(ob)
    return ob
