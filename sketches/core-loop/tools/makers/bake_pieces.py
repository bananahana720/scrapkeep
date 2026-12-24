"""Models the pieces the four makers' panels are put together from and renders each one straight on.

  blender -b --factory-startup -P tools/makers/bake_pieces.py -- OUT_DIR [piece ...]

One lamp for all of them: warm, from above and a little to the right, with a weak cool sky. Sizes are in panel
pixels at 1600x900. Every piece is drawn SCALE times larger, with PAD pixels round it for its own shadow.
"""

import math
import os
import random
import sys

import bpy

SCALE = 2
PAD = 24
FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "fonts")
SAMPLES = int(os.environ.get("MAKERS_SAMPLES", "96"))


# ---- materials


def material(name, color, metal=0.0, rough=0.5, wear=None, wear_width=0.02, stain=None, stain_amount=0.4,
             bump=0.05, grain=9.0, coat=0.0, streak=False, glow=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    out = n["Principled BSDF"]
    out.inputs["Metallic"].default_value = metal
    out.inputs["Roughness"].default_value = rough
    out.inputs["Coat Weight"].default_value = coat
    out.inputs["Coat Roughness"].default_value = 0.08
    if glow:
        out.inputs["Emission Color"].default_value = (*color, 1)
        out.inputs["Emission Strength"].default_value = glow
    at = n.new("ShaderNodeTexCoord")
    place = n.new("ShaderNodeMapping")
    if streak:
        place.inputs["Scale"].default_value = (1.0, 0.12, 1.0)
    l.new(at.outputs["Object"], place.inputs["Vector"])

    def noise(scale, detail=8.0, stretched=False):
        t = n.new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        t.inputs["Roughness"].default_value = 0.65
        l.new((place if stretched else at).outputs["Vector" if stretched else "Object"], t.inputs["Vector"])
        return t.outputs["Fac"]

    def ramp(value, low, high):
        r = n.new("ShaderNodeMapRange")
        r.inputs["From Min"].default_value = low
        r.inputs["From Max"].default_value = high
        l.new(value, r.inputs["Value"])
        return r.outputs["Result"]

    def mix(fac, a, b):
        x = n.new("ShaderNodeMix")
        x.data_type = "RGBA"
        l.new(fac, x.inputs["Factor"])
        for socket, value in ((x.inputs[6], a), (x.inputs[7], b)):
            if isinstance(value, tuple):
                socket.default_value = (*value, 1)
            else:
                l.new(value, socket)
        return x.outputs[2]

    def times(a, b):
        x = n.new("ShaderNodeMath")
        x.operation = "MULTIPLY"
        l.new(a, x.inputs[0])
        if isinstance(b, float):
            x.inputs[1].default_value = b
        else:
            l.new(b, x.inputs[1])
        return x.outputs[0]

    dark = tuple(c * 0.72 for c in color)
    light = tuple(min(1.0, c * 1.18) for c in color)
    shade = mix(ramp(noise(0.9), 0.32, 0.68), dark, light)
    if stain is not None:
        shade = mix(times(ramp(noise(1.7, 10.0, streak), 0.50, 0.74), stain_amount), shade, stain)
    if wear is not None:
        # Worn where the edge is: the bevel node sees a rounded normal there, the true one stays flat.
        bevel = n.new("ShaderNodeBevel")
        bevel.samples = 6
        bevel.inputs["Radius"].default_value = wear_width * 3
        geo = n.new("ShaderNodeNewGeometry")
        dot = n.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        l.new(bevel.outputs["Normal"], dot.inputs[0])
        l.new(geo.outputs["True Normal"], dot.inputs[1])
        edge = ramp(dot.outputs["Value"], 0.995, 0.90)
        chipped = times(edge, ramp(noise(grain * 0.7, 6.0), 0.40, 0.56))
        shade = mix(chipped, shade, wear)
        rougher = n.new("ShaderNodeMapRange")
        rougher.inputs["To Min"].default_value = rough
        rougher.inputs["To Max"].default_value = 0.42
        l.new(chipped, rougher.inputs["Value"])
        l.new(rougher.outputs["Result"], out.inputs["Roughness"])
        if metal < 0.5:
            l.new(times(chipped, 0.8), out.inputs["Metallic"])
    l.new(shade, out.inputs["Base Color"])
    b = n.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = bump
    b.inputs["Distance"].default_value = 0.05
    l.new(noise(grain, 12.0), b.inputs["Height"])
    l.new(b.outputs["Normal"], out.inputs["Normal"])
    return m


STEEL = (0.34, 0.33, 0.31)
RUST = (0.16, 0.055, 0.022)


def materials():
    return {
        "black": material("black", (0.030, 0.034, 0.036), 0.0, 0.42, STEEL, 0.02, RUST, 0.45, 0.10, 11.0),
        "pit": material("pit", (0.010, 0.011, 0.012), 0.0, 0.8, bump=0.05),
        "flap": material("flap", (0.013, 0.013, 0.014), 0.0, 0.40, (0.20, 0.19, 0.17), 0.010, (0.035, 0.031, 0.027), 0.35, 0.05, 22.0),
        "steel": material("steel", (0.36, 0.35, 0.33), 1.0, 0.38, (0.62, 0.60, 0.56), 0.02, (0.13, 0.085, 0.055), 0.55, 0.06, 12.0, streak=True),
        "oxide": material("oxide", (0.225, 0.052, 0.024), 0.0, 0.55, (0.40, 0.36, 0.32), 0.024, (0.075, 0.020, 0.012), 0.65, 0.16, 9.0),
        "brass": material("brass", (0.72, 0.43, 0.13), 1.0, 0.30, (0.95, 0.70, 0.32), 0.02, (0.20, 0.11, 0.035), 0.55, 0.05, 14.0),
        "enamel": material("enamel", (0.012, 0.092, 0.080), 0.0, 0.22, bump=0.0, coat=1.0),
        "enamel_dark": material("enamel_dark", (0.006, 0.032, 0.030), 0.0, 0.16, bump=0.0, coat=1.0),
        "cream": material("cream", (0.62, 0.54, 0.38), 0.0, 0.36, (0.10, 0.035, 0.016), 0.030, (0.30, 0.14, 0.055), 0.40, 0.04, 7.0, coat=0.3),
        "amber": material("amber", (0.72, 0.265, 0.022), 0.0, 0.40, (0.12, 0.045, 0.02), 0.030, (0.30, 0.080, 0.014), 0.45, 0.06, 7.0, coat=0.3),
        "card": material("card", (0.60, 0.47, 0.285), 0.0, 0.93, (0.72, 0.62, 0.44), 0.02, (0.36, 0.235, 0.11), 0.42, 0.12, 6.0),
        "manila": material("manila", (0.57, 0.405, 0.205), 0.0, 0.93, (0.66, 0.52, 0.32), 0.016, (0.33, 0.205, 0.09), 0.38, 0.10, 6.0),
        "blued": material("blued", (0.030, 0.050, 0.082), 0.0, 0.50, (0.42, 0.40, 0.36), 0.022, (0.060, 0.038, 0.028), 0.50, 0.12, 9.0),
        "cream_b": material("cream_b", (0.47, 0.47, 0.38), 0.0, 0.42, (0.10, 0.035, 0.016), 0.040, (0.24, 0.12, 0.055), 0.62, 0.05, 5.0, coat=0.2),
        "cream_c": material("cream_c", (0.66, 0.49, 0.27), 0.0, 0.40, (0.10, 0.035, 0.016), 0.026, (0.26, 0.11, 0.04), 0.52, 0.05, 11.0, coat=0.2),
        "bulb": material("bulb", (1.0, 0.50, 0.14), 0.0, 0.3, glow=1.5),
    }


M = {}


# ---- shapes. One unit is 100 panel pixels; the middle of the piece is the origin; +y is up.


def u(px):
    return px / 100.0


def rounded(w, h, r, cx=0.0, cy=0.0, corner=7):
    pts = []
    for sx, sy, start in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(corner + 1):
            a = math.radians(start + 90 * i / corner)
            pts.append((cx + sx * (w / 2 - r) + r * math.cos(a), cy + sy * (h / 2 - r) + r * math.sin(a)))
    return pts


def circle(r, cx, cy, n=28):
    return [(cx + r * math.cos(math.tau * i / n), cy + r * math.sin(math.tau * i / n)) for i in range(n)]


def slab(mat, outlines, thick, z=0.0, bevel=2.0, wave=0.0):
    """A plate cut to the first outline, holed by the others. `z` is its lower face."""
    c = bpy.data.curves.new("slab", "CURVE")
    c.dimensions = "2D"
    c.fill_mode = "BOTH"
    for pts in outlines:
        s = c.splines.new("POLY")
        s.points.add(len(pts) - 1)
        for p, (x, y) in zip(s.points, pts):
            p.co = (u(x), u(y), 0, 1)
        s.use_cyclic_u = True
    c.bevel_depth = u(bevel)
    c.bevel_resolution = 3
    c.offset = -u(bevel)
    c.extrude = max(0.0001, u(thick) / 2 - u(bevel))
    o = bpy.data.objects.new("slab", c)
    bpy.context.collection.objects.link(o)
    o.location.z = u(z) + u(thick) / 2
    c.materials.append(M[mat])
    return o


def rivet(x, y, r=7.0, mat="steel", z=0.0, slot=False):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=u(r), location=(u(x), u(y), u(z)))
    o = bpy.context.object
    o.scale.z = 0.55
    bpy.ops.object.shade_smooth()
    o.data.materials.append(M[mat])
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=u(r * 1.45), depth=u(2.4), location=(u(x), u(y), u(z)))
    bpy.context.object.data.materials.append(M[mat])
    if slot:
        bpy.ops.mesh.primitive_cube_add(size=1, location=(u(x), u(y), u(z + r * 0.52)))
        b = bpy.context.object
        b.scale = (u(r * 1.5), u(1.6), u(1.6))
        b.rotation_euler.z = random.uniform(0, math.pi)
        b.data.materials.append(M["pit"])


def corners(w, h, inset, **kw):
    for sx in (-1, 1):
        for sy in (-1, 1):
            rivet(sx * (w / 2 - inset), sy * (h / 2 - inset), **kw)


# ---- the pieces: size and what stands there


def case(w, h):
    slab("black", [rounded(w, h, 10)], 14, 0, 3)
    slab("black", [rounded(w - 8, h - 8, 8), rounded(w - 56, h - 56, 5)[::-1]], 6, 13, 2)
    corners(w, h, 17, z=19, r=5.5, slot=True)


def well(w, h):
    slab("pit", [rounded(w - 6, h - 6, 4)], 2, -14, 0.4)
    slab("steel", [rounded(w, h, 7), rounded(w - 14, h - 14, 4)[::-1]], 20, -14, 2)


def flap(w, h):
    # Two leaves on one axle, with the edges of the ones behind them showing at the foot.
    for i in range(3):
        slab("flap", [rounded(w - 5, h * 0.5 - 3, 3, 0, -h * 0.25 - 1.0 + i * 1.6)], 1.2, i * 1.5, 0.4)
    notch_w, notch_h = w * 0.07, h * 0.06
    gap = 1.3
    for side in (1, -1):
        top = side * (h / 2 - 2)
        near = side * gap / 2
        x = w / 2 - 2.0
        r = 3.0
        pts = [(-x + notch_w, near), (x - notch_w, near), (x - notch_w, near + side * notch_h), (x, near + side * notch_h),
               (x, top - side * r), (x - r, top), (-x + r, top), (-x, top - side * r),
               (-x, near + side * notch_h), (-x + notch_w, near + side * notch_h)]
        slab("flap", [pts if side > 0 else pts[::-1]], 2.4, 5.5, 0.7)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=u(h * 0.026), depth=u(notch_w * 1.2),
                                            location=(u(sx * (w / 2 - notch_w * 0.6)), 0, u(6)), rotation=(0, math.pi / 2, 0))
        bpy.ops.object.shade_smooth()
        bpy.context.object.data.materials.append(M["steel"])


def post(w, h):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=u(w / 2), depth=u(h + 200), rotation=(math.pi / 2, 0, 0))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(M["oxide"])


def paper(mat, w, h, holes=(), cut=0.0, seed=3):
    r = 5
    outline = rounded(w, h, r)
    if cut:
        outline = [p for p in outline if not (p[0] < -w / 2 + cut and p[1] > h / 2 - cut)]
        # rounded() starts at the right, goes over the top: the cut belongs between its first and second corner.
        outline[8:8] = [(-w / 2 + cut, h / 2), (-w / 2, h / 2 - cut)]
    o = slab(mat, [outline] + [circle(rad, x, y)[::-1] for x, y, rad in holes], 1.6, 3, 0.4)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    remesh(o, 10)
    rng = random.Random(seed)
    # Handled stock is never flat: corners lift, one fold ran across it once.
    for v in o.data.vertices:
        x, y = v.co.x / u(w / 2), v.co.y / u(h / 2)
        lift = 0.0
        for k, (cx, cy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
            d = math.hypot((x - cx) * w / h, y - cy)
            lift += max(0.0, 0.42 - d) ** 2 * (20 + 26 * ((k * 7 + seed) % 5) / 4.0)
        fold = abs(y + 0.18 * x - 0.30)
        lift += 1.1 * math.exp(-(fold * 34) ** 2) + 1.4 * math.sin(x * 2.1 + seed) * math.cos(y * 1.7)
        v.co.z += u(lift)
    o.select_set(False)
    return o


def remesh(o, cell):
    """Cuts a flat plate into small squares so that it can bend."""
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(o.data)
    lo = [min(v.co[i] for v in bm.verts) for i in (0, 1)]
    hi = [max(v.co[i] for v in bm.verts) for i in (0, 1)]
    for axis in (0, 1):
        at = lo[axis] + u(cell)
        while at < hi[axis]:
            co = [0, 0, 0]
            no = [0, 0, 0]
            co[axis] = at
            no[axis] = 1
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
            at += u(cell)
    bm.to_mesh(o.data)
    bm.free()


def poster(w, h):
    paper("card", w, h)


def note(w, h):
    paper("card", w, h, seed=5)


def timecard(w, h):
    paper("manila", w, h, [(x, h / 2 - 22, 7.5) for x in (-w * 0.3, 0, w * 0.3)], seed=8)


def pocket(w, h):
    slab("steel", [rounded(w, h, 5)], 3, 0, 1)
    slab("steel", [rounded(w - 40, h, 5)], 14, 2, 4)
    slab("steel", [rounded(w - 40, 9, 4, 0, h / 2 - 5)], 9, 12, 3)
    for sx in (-1, 1):
        for sy in (-1, 1):
            rivet(sx * (w / 2 - 10), sy * (h / 2 - 16), r=4.6, z=3, slot=True)


def ledger(w, h):
    slab("blued", [rounded(w, h, 9)], 9, 0, 2.6)
    slab("blued", [rounded(w - 10, h - 10, 7), rounded(w - 50, h - 50, 5)[::-1]], 4, 8, 1.6)
    corners(w, h, 15, z=11.5, r=5.4)


def tag(w, h):
    slab("brass", [rounded(w, h, 9)], 5, 0, 1.8)
    corners(w, h, 12, z=5, r=3.6, mat="brass")


def glass(w, h):
    # The company's: one bezel, no screw to be seen, nothing out of true.
    slab("enamel", [rounded(w, h, 16), rounded(w - 40, h - 40, 7)[::-1]], 16, 0, 5)
    slab("enamel_dark", [rounded(w - 36, h - 36, 7)], 4, 0, 0.5)


def plate(w, h):
    slab("cream", [rounded(w, h, 7)], 6, 0, 2.4)


def switch(w, h):
    # What a row on a board is pressed on: black enamel on steel, worn through at the edge.
    slab("black", [rounded(w, h, 8)], 7, 0, 2.6)
    slab("black", [rounded(w - 7, h - 7, 6), rounded(w - 15, h - 15, 4)[::-1]], 1.6, 6.4, 0.7)
    corners(w, h, 14, z=8, r=4.0, slot=True)


def board(w, h):
    # A panel to read from: a rolled steel sheet in a riveted frame.
    slab("black", [rounded(w, h, 10)], 8, 0, 2.6)
    slab("blued", [rounded(w, h, 10), rounded(w - 30, h - 30, 5)[::-1]], 7, 7, 2.2)
    corners(w, h, 19, z=14, r=5.0)


def plate_b(w, h):
    slab("cream_b", [rounded(w, h, 7)], 6, 0, 2.4)


def plate_c(w, h):
    slab("cream_c", [rounded(w, h, 7)], 6, 0, 2.4)


def arrow_line(w, h):
    tip = h * 0.62
    return [(-w / 2, h * 0.32), (w / 2 - tip, h * 0.32), (w / 2 - tip, h / 2), (w / 2, 0), (w / 2 - tip, -h / 2),
            (w / 2 - tip, -h * 0.32), (-w / 2, -h * 0.32)]


def arrow(w, h):
    # The sockets stand empty: the game screws the lamps in (lamp_at in title_sign.gd has the same spacing).
    pts = arrow_line(w, h)
    slab("black", [pts[::-1]], 16, 0, 2)
    inner = [(x * (1 - 9 / w) - (4 if x > 0 else -2), y * (1 - 14 / h)) for x, y in pts]
    slab("amber", [inner[::-1]], 5, 15, 1.6)


def lamp(w, h):
    # A lamp screwed into its steel ring, burning.
    bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=16, radius=u(w * 0.36), location=(0, 0, u(10)))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(M["bulb"])
    bpy.ops.mesh.primitive_torus_add(major_radius=u(w * 0.42), minor_radius=u(w * 0.09), location=(0, 0, u(5)))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(M["steel"])


def shade(w, h):
    # The workshop lamp over a line of posters, seen from the front.
    bpy.ops.mesh.primitive_cone_add(vertices=64, radius1=u(w / 2), radius2=u(w * 0.13), depth=u(h * 0.52),
                                    location=(0, u(h * 0.02), 0), rotation=(-math.pi / 2, 0, 0))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(M["black"])
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=u(w * 0.12), depth=u(h * 0.24), location=(0, u(h * 0.38), 0), rotation=(math.pi / 2, 0, 0))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(M["steel"])
    bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=16, radius=u(h * 0.17), location=(0, u(-h * 0.30), 0))
    bpy.ops.object.shade_smooth()
    bpy.context.object.data.materials.append(M["bulb"])


def clip(w, h):
    slab("steel", [[(-w * 0.32, h * 0.18), (w * 0.32, h * 0.18), (w / 2, -h / 2), (-w / 2, -h / 2)][::-1]], 9, 0, 2.2)
    slab("steel", [rounded(w, h * 0.16, 3, 0, -h * 0.42)], 13, 0, 2)
    for x in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=u(w * 0.17), minor_radius=u(1.6), location=(u(x * w * 0.13), u(h * 0.30), u(6)))
        bpy.ops.object.shade_smooth()
        bpy.context.object.data.materials.append(M["steel"])


def nail(w, h):
    rivet(0, 0, r=w * 0.42, z=0)


def name_letters(w, h):
    c = bpy.data.curves.new("name", "FONT")
    c.body = "SCRAPKEEP"
    c.font = bpy.data.fonts.load(os.path.abspath(os.path.join(FONTS, "ArchivoBlack-Regular.ttf")))
    c.align_x, c.align_y = "CENTER", "CENTER"
    c.size = 1.0
    c.space_character = 1.03
    c.extrude = u(9)
    c.bevel_depth = u(2.4)
    c.bevel_resolution = 3
    o = bpy.data.objects.new("name", c)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.update()
    k = u(w - 8) / o.dimensions.x
    c.size = k
    bpy.context.view_layer.update()
    top = max(v[1] for v in o.bound_box)
    low = min(v[1] for v in o.bound_box)
    o.location = (0, -(top + low) / 2, u(26))
    c.materials.append(M["amber"])
    for y in (0.24, -0.24):
        slab("black", [rounded(w - 30, 9, 3, 0, h * y)], 8, 2, 2)


PIECES = {
    "case": (240, 240, case), "well": (160, 110, well), "flap": (60, 92, flap), "post": (26, 200, post),
    "poster": (448, 524, poster), "note": (300, 200, note), "timecard": (240, 400, timecard), "pocket": (280, 130, pocket),
    "ledger": (320, 120, ledger), "tag": (150, 110, tag), "glass": (420, 180, glass), "plate": (380, 60, plate),
    "switch": (260, 64, switch), "board": (300, 260, board),
    "plate_b": (380, 60, plate_b), "plate_c": (380, 60, plate_c),
    "arrow": (560, 136, arrow), "lamp": (18, 18, lamp), "shade": (150, 84, shade), "clip": (44, 46, clip), "nail": (16, 16, nail), "name": (760, 122, name_letters),
}


def light():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.52, 0.68, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55

    def lamp(at, size, watts, color):
        d = bpy.data.lights.new("lamp", "AREA")
        d.size = size
        d.energy = watts
        d.color = color
        o = bpy.data.objects.new("lamp", d)
        bpy.context.collection.objects.link(o)
        o.location = at
        o.rotation_euler = (-o.location).to_track_quat("-Z", "Y").to_euler()

    lamp((3.2, 7.5, 6.5), 1.6, 900, (1.0, 0.80, 0.56))
    lamp((-1.5, 6.0, 12.0), 7.0, 420, (1.0, 0.90, 0.78))


def render(name, folder):
    w, h, build = PIECES[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(4)
    M.clear()
    M.update(materials())
    scene = bpy.context.scene
    light()
    build(w, h)
    ground = None
    if name != "post":
        bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, -0.16 if name == "well" else -0.04))
        ground = bpy.context.object
        ground.is_shadow_catcher = True
    if name == "well":
        ground.hide_render = True
    eye = bpy.data.cameras.new("eye")
    eye.type = "ORTHO"
    pad = 0 if name in ("post", "well", "flap") else PAD
    eye.ortho_scale = u(max(w, h) + 2 * pad)
    o = bpy.data.objects.new("eye", eye)
    scene.collection.objects.link(o)
    o.location = (0, 0, 20)
    scene.camera = o
    k = 4 if name == "flap" else SCALE
    scene.render.resolution_x = int((w + 2 * pad) * k)
    scene.render.resolution_y = int((h + 2 * pad) * k)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = int(os.environ.get("MAKERS_THREADS", "4"))
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = os.path.join(folder, name + ".png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for piece in args[1:] or PIECES:
        render(piece, os.path.abspath(args[0]))
