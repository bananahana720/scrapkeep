extends RefCounted

# The run-out of a housing's floor slab. A hut, a pier or an adit stands on a flat slab, level where its middle meets the
# ground; on ground that falls a little its edge stands a few centimetres proud, right on the ball's way into the mouth.
# Wherever the slab stands at most RunOut.FROM_M over the ground it gets a flat run-out, solid and drawn. Where it stands
# higher, or the ground falls away faster than a run-out does, its side stays the wall that it is.

const RunOut := preload("res://src/world/run_out.gd")

const STEP_M := 1.0
const SIDE_M := 2.5
const LEVEL_M := 0.01
# The ground's fall beside the slab is taken over this far, and steeper ground than this gets no run-out.
const FALL_OVER_M := 4.0
const MOST_FALL := 0.2
# A run-out shorter than this along the rim would be an obstacle of its own.
const LEAST_STEPS := 3


# Rebuilds the slab in `body`, the solid of a housing whose floor lies at y = 0 of `root`, and draws the run-out
# in the slab's own stone: `material` with the vertex colour `colour`.
# `ground` gives the height at (x, z) of the world. Returns the faces of the run-out in the space of `root`.
static func lay(root: Node3D, body: StaticBody3D, ground: Callable, material: Material, colour: Color) -> PackedVector3Array:
	for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", false, false):
		var solid := shape.shape as ConcavePolygonShape3D
		if solid == null:
			continue
		var faces := shape.transform * solid.get_faces()
		var slab := _slab(faces)
		if not slab.has_area():
			continue
		var laid := _around(slab, root.global_transform, ground)
		if laid.apron.is_empty():
			return laid.apron
		var whole := _without_slab(faces, slab)
		whole.append_array(laid.slab)
		whole.append_array(laid.apron)
		# One mesh with shared corners: at a seam between two shapes a ball is kicked.
		var cut := ConcavePolygonShape3D.new()
		cut.backface_collision = solid.backface_collision
		cut.set_faces(whole)
		shape.shape = cut
		shape.transform = Transform3D.IDENTITY
		_draw(root, laid.apron, material, colour)
		return laid.apron
	return PackedVector3Array()


# The floor slab from above: what faces up at floor height.
static func _slab(faces: PackedVector3Array) -> Rect2:
	var out := Rect2()
	for i in range(0, faces.size(), 3):
		if not _level(faces, i) or absf(faces[i].y) > LEVEL_M or (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).y <= 0.0:
			continue
		for k in 3:
			var p := Vector2(faces[i + k].x, faces[i + k].z)
			out = out.expand(p) if out.has_area() or out.position != Vector2.ZERO else Rect2(p, Vector2.ZERO)
	return out


static func _level(faces: PackedVector3Array, i: int) -> bool:
	return absf(faces[i].y - faces[i + 1].y) < LEVEL_M and absf(faces[i].y - faces[i + 2].y) < LEVEL_M


# Everything but the slab's top and its four sides.
static func _without_slab(faces: PackedVector3Array, slab: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var tri := [faces[i], faces[i + 1], faces[i + 2]]
		var low: bool = tri.all(func(p: Vector3) -> bool: return p.y < LEVEL_M)
		var top: bool = low and tri.all(func(p: Vector3) -> bool: return p.y > -LEVEL_M) and (tri[2] - tri[0]).cross(tri[1] - tri[0]).y > 0.0
		var side := false
		for line: Array in [["x", slab.position.x], ["x", slab.end.x], ["z", slab.position.y], ["z", slab.end.y]]:
			side = side or low and tri.all(func(p: Vector3) -> bool: return absf((p.x if line[0] == "x" else p.z) - float(line[1])) < LEVEL_M)
		if not top and not side:
			out.append_array(tri)
	return out


# The slab cut at every step of its rim, and the run-outs where it takes one: {slab, apron}, in the space of `place`.
static func _around(slab: Rect2, place: Transform3D, ground: Callable) -> Dictionary:
	var corners := [slab.position, Vector2(slab.end.x, slab.position.y), slab.end, Vector2(slab.position.x, slab.end.y)]
	var outs := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
	var into := place.affine_inverse()
	var top := PackedVector3Array()
	var apron := PackedVector3Array()
	var runs := []
	var middle := slab.get_center()
	for side in 4:
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % 4]
		var out := (place.basis * _up(outs[side])).normalized()
		var steps := ceili(from.distance_to(to) / STEP_M)
		var slope := RunOut.SLOPE + _fall(place * _up((from + to) * 0.5), out, ground)
		var rim := PackedVector3Array()
		for i in steps + 1:
			rim.append(_up(from.lerp(to, float(i) / steps)))
		runs.append({"rim": rim, "out": out, "slope": slope, "takes": _takes(place * rim, out, ground, slope)})
	for side in 4:
		var run: Dictionary = runs[side]
		var before: Dictionary = runs[(side + 3) % 4]
		for i in run.takes.size():
			var edge: PackedVector3Array = run.rim.slice(i, i + 2)
			top.append_array([_up(middle), edge[0], edge[1]])
			if run.takes[i]:
				apron.append_array(into * RunOut.beside(place * edge, run.out, ground, run.slope))
			else:
				var down := Vector3.DOWN * SIDE_M
				top.append_array([edge[0], edge[0] + down, edge[1] + down, edge[0], edge[1] + down, edge[1]])
		if before.takes[-1] and run.takes[0]:
			apron.append_array(into * RunOut.round_corner(place * _up(corners[side]), before.out, run.out, ground, before.slope, run.slope))
	return {"slab": top, "apron": apron}


static func _up(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.0, p.y)


# How much the ground falls for each metre away from the slab.
static func _fall(p: Vector3, out: Vector3, ground: Callable) -> float:
	var far := p + out * FALL_OVER_M
	return clampf((float(ground.call(p.x, p.z)) - float(ground.call(far.x, far.z))) / FALL_OVER_M, 0.0, MOST_FALL)


# Which steps of the rim take a run-out: those that stand low over the ground, where it also gets under the ground.
static func _takes(rim: PackedVector3Array, out: Vector3, ground: Callable, slope: float) -> Array[bool]:
	var takes: Array[bool] = []
	for i in rim.size() - 1:
		var proud := false
		var low := true
		for p in [rim[i], rim[i + 1]]:
			var over := float(p.y) - float(ground.call(p.x, p.z))
			low = low and over <= RunOut.FROM_M and RunOut.lands(p, out, ground, slope)
			proud = proud or over > -RunOut.FOOT_M
		takes.append(low and proud)
	var from := 0
	for i in takes.size() + 1:
		if i < takes.size() and takes[i]:
			continue
		if i - from < LEAST_STEPS:
			for k in range(from, i):
				takes[k] = false
		from = i + 1
	return takes


static func _draw(root: Node3D, faces: PackedVector3Array, material: Material, colour: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in faces:
		tool.set_color(colour)
		tool.add_vertex(p)
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "RunOut"
	view.mesh = tool.commit()
	view.material_override = material
	root.add_child(view)
