"""Cockpit surfaces in millimetres. Positive Y points out of the pilot's visor."""

import math

import bpy
import common
from mathutils import Vector
from mathutils.geometry import tessellate_polygon

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
INK = "241d24"
COPPER, BRASS, GLINT = "9a5534", "dc9c51", "ffe2a5"
BOOT, HIDE, SEAM = "302936", "6b4230", "b57b4c"
SEA, CUFF, TEAL = "244956", "397281", "568e92"


def blend(a, b, weight):
    return {a: 1 - weight, b: weight}


class Suit:
    def __init__(self):
        self.points = []
        self.faces = []
        self.paints = []
        self.bones = []
        self.shapes = {}
        self.rims = set()
        self.region = ""
        self.surfaces = {0: "pilot"}

    def material(self, slot):
        self.surfaces[len(self.faces)] = slot

    def vertex(self, p, color, bone):
        i = len(self.points)
        self.points.append(Vector(p))
        self.paints.append(common.rgba(color))
        self.bones.append({bone: 1} if isinstance(bone, str) else bone)
        if self.region:
            self.shapes.setdefault(self.region, []).append(i)
        return i

    def loft(self, bone, color, rings, n=10, *, axis=Z, side=X, form=None, phase=0.0, tips=None):
        """Cross sections are (x,y,z,half-width,half-depth[,paint[,weights]])."""
        centres = [Vector(r[:3]) for r in rings]
        begin = len(self.faces)
        last = []
        for j, row in enumerate(rings):
            at = centres[j]
            along = (
                axis
                if axis is not None
                else (centres[min(j + 1, len(rings) - 1)] - centres[max(0, j - 1)]).normalized()
            )
            up = along.cross(side).normalized()
            right = up.cross(along).normalized()
            assert right.length > 0.9
            loop = []
            for k in range(n):
                t = math.tau * k / n + phase
                a, b = math.cos(t), math.sin(t)
                point = at + right * (a * row[3]) + up * (b * row[4])
                paint = row[5] if len(row) > 5 else color
                if form:
                    point, paint = form(point, paint, j, a, b)
                loop.append(self.vertex(point, paint, row[6] if len(row) > 6 else bone))
            if last:
                self.faces.extend((last[i - 1], last[i], loop[i], loop[i - 1]) for i in range(n))
            else:
                self.faces.append(tuple(reversed(loop)))
            last = loop
        self.faces.append(tuple(last))
        if tips:
            for at, (point, paint) in zip((-1, begin), reversed(tips)):
                edge = self.faces.pop(at)
                apex = self.vertex(point, paint, self.bones[edge[0]])
                self.faces.extend((edge[i - 1], edge[i], apex) for i in range(len(edge)))

    def cord(self, bone, color, rows, n=6, side=X):
        self.loft(bone, color, [(*r[:3], r[3], r[3], *r[4:]) for r in rows], n, axis=None, side=side)

    def ovoid(self, bone, color, centre, radius, n=10, steps=5, side=X, axis=Z):
        c = Vector(centre)
        rows = []
        # Stop the latitude rings short of the pole. Even the smallest triangular
        # ear of an end cap must cover at least half a square millimetre.
        arc = math.tau / n
        unit = 2 * math.sin(arc) * (1 - math.cos(arc)) * radius[0] * radius[1]
        end = min(1.435, math.acos(math.sqrt(1.8 / unit)))
        for i in range(steps + 1):
            t = (2 * i / steps - 1) * end
            at = c + axis * (radius[2] * math.sin(t))
            rows.append((*at, radius[0] * math.cos(t), radius[1] * math.cos(t)))
        self.loft(bone, color, rows, n, axis=axis, side=side)

    def plate(self, bone, color, path, thickness=5, normal=Y):
        """Closed, curved patch with a raised centre."""
        front = [Vector(p) for p in path]
        centre = sum(front, Vector()) / len(front)
        winding = sum((a - centre).cross(b - centre).dot(normal) for a, b in zip(front, front[1:] + front[:1]))
        if winding < 0:
            front.reverse()
        a = [self.vertex(p, color, bone) for p in front]
        b = [self.vertex(p - thickness * normal, color, bone) for p in front]
        # A fan from the centre cuts across notches in the silhouette. Split the
        # projected shape first, then crown the broadest facet.
        along = normal.orthogonal().normalized()
        across = normal.cross(along)
        flat = [Vector((p.dot(along), p.dot(across))) for p in front]
        tris = tessellate_polygon([flat])

        def area(face):
            i, j, k = face
            return (flat[j] - flat[i]).cross(flat[k] - flat[i])

        crown = max(tris, key=area)
        i, j, k = crown
        top = self.vertex((front[i] + front[j] + front[k]) / 3 + normal * thickness * 0.36, color, bone)
        for tri in tris:
            i, j, k = tri
            self.faces.append((b[k], b[j], b[i]))
            if tri == crown:
                self.faces.extend(((a[i], a[j], top), (a[j], a[k], top), (a[k], a[i], top)))
            else:
                self.faces.append((a[i], a[j], a[k]))
        for i in range(len(front)):
            self.rims.add(len(self.faces))
            self.faces.append((a[i], a[i - 1], b[i - 1], b[i]))

    def pose(self, obj, name, regions, move):
        """Move only the landmarks named by the sculpt, in bind space."""
        key = obj.shape_key_add(name=name, from_mix=False)
        key.value = 0.0
        for region in regions:
            for i in self.shapes[region]:
                p = self.points[i].copy()
                move(p, region, 1 if p.x >= 0 else -1)
                key.data[i].co = p * 0.001

    def build(self, arm, name="Pilot"):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([p * 0.001 for p in self.points], [], self.faces)
        if mesh.validate():
            raise ValueError(f"{name}: invalid geometry")
        slots = list(dict.fromkeys(self.surfaces.values()))
        for slot in slots:
            mesh.materials.append(common.material(slot))
        if len(slots) > 1:
            current = 0
            for face in mesh.polygons:
                if face.index in self.surfaces:
                    current = slots.index(self.surfaces[face.index])
                face.material_index = current
        mesh.polygons.foreach_set("use_smooth", [i not in self.rims for i in range(len(mesh.polygons))])
        col = mesh.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
        col.data.foreach_set("color", [v for lp in mesh.loops for v in self.paints[lp.vertex_index]])
        mesh.color_attributes.active_color = col
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        groups = {b.name: obj.vertex_groups.new(name=b.name) for b in arm.data.bones}
        for i, weights in enumerate(self.bones):
            if abs(sum(weights.values()) - 1) > 1e-5 or min(weights.values()) <= 0:
                raise ValueError(f"{name}: invalid weights at vertex {i}")
            for key, w in weights.items():
                groups[key].add([i], w, "REPLACE")
        obj.parent = arm
        obj.modifiers.new("Cockpit", "ARMATURE").object = arm
        return obj
