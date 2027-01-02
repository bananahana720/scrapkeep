"""Closes a thinned mesh: every edge ends with exactly two faces, so no light falls through and the heat of `bind` can spread."""
import bmesh
from mathutils import Vector

NEAR = 2e-5
TURNS = 12


def _sweep(bm):
    bmesh.ops.delete(bm, geom=[edge for edge in bm.edges if not edge.link_faces], context="EDGES")
    bmesh.ops.delete(bm, geom=[vert for vert in bm.verts if not vert.link_faces], context="VERTS")


def _fans(vert):
    """The faces around a corner, in groups that hang together by an edge."""
    todo, out = set(vert.link_faces), []
    while todo:
        grow, fan = [todo.pop()], []
        while grow:
            face = grow.pop()
            fan.append(face)
            for edge in face.edges:
                if vert in edge.verts:
                    for other in edge.link_faces:
                        if other in todo:
                            todo.remove(other)
                            grow.append(other)
        out.append(fan)
    return sorted(out, key=len)


def _part_touching(bm, size):
    """A corner where two skins only touch becomes two corners."""
    for vert in list(bm.verts):
        if not vert.is_valid or vert.is_manifold or not vert.link_faces:
            continue
        for fan in _fans(vert)[:-1]:
            middle = sum((face.calc_center_median() for face in fan), Vector()) / len(fan)
            own = bm.verts.new(vert.co + (middle - vert.co).normalized() * 1e-4 * size)
            for face in fan:
                corners = [own if corner is vert else corner for corner in face.verts]
                bm.faces.remove(face)
                if not bm.faces.get(corners):
                    bm.faces.new(corners)


def _rings(rim):
    left = set(rim)
    while left:
        edge = left.pop()
        ring, (first, last) = [edge], edge.verts
        while last is not first:
            step = next((other for other in last.link_edges if other in left), None)
            if step is None:
                break
            left.remove(step)
            ring.append(step)
            last = step.other_vert(last)
        if last is first:
            yield ring


def _lid(bm, ring, fill):
    corners = list({vert for edge in ring for vert in edge.verts})
    if len(corners) < 3:
        return
    if len(ring) == 3 and len(corners) == 3:
        twin = bm.faces.get(corners)
        if twin:
            bm.faces.remove(twin)
        else:
            bm.faces.new(corners)[fill] = 1
        return
    top = bm.verts.new(sum((vert.co for vert in corners), Vector()) / len(corners))
    for edge in ring:
        bm.faces.new((edge.verts[0], edge.verts[1], top))[fill] = 1


def mend(mesh):
    """Returns how many faces were added. They carry 1 in the face layer `fill`."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    fill = bm.faces.layers.int.new("fill")
    size = max(max(vert.co) for vert in bm.verts)
    for _ in range(TURNS):
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=NEAR * size)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=NEAR * size)
        bmesh.ops.triangulate(bm, faces=[face for face in bm.faces if len(face.verts) > 3])
        _sweep(bm)
        while True:  # an edge on three faces loses its smallest
            bad = [edge for edge in bm.edges if len(edge.link_faces) > 2]
            if not bad:
                break
            bmesh.ops.delete(bm, geom=list({min(edge.link_faces, key=lambda face: face.calc_area()) for edge in bad}), context="FACES")
            _sweep(bm)
        _part_touching(bm, size)
        _sweep(bm)
        rim = [edge for edge in bm.edges if edge.is_boundary]
        if not rim:
            break
        for ring in _rings(rim):
            _lid(bm, ring, fill)
    open_edges = sum(len(edge.link_faces) != 2 for edge in bm.edges)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    added = sum(face[fill] for face in bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    if open_edges:
        raise SystemExit("bring: %d edges stay open after %d turns" % (open_edges, TURNS))
    return added
