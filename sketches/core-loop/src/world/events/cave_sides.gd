extends RefCounted

# The broken rock round the hole a cave-in leaves. It is built with the park, under the lid where nothing shows it, and
# turns solid when the lid starts down. Every side is a bank a rolling ball rides up, and the side over the lowest ground
# is a long ramp it rolls out by.
const Scatter := preload("res://src/world/scatter.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

# How far the broken edge stands into the hole, and how much ground a side takes from there down to the floor.
const LIP_M := Vector2(0.3, 1.5)
const BANK_M := Vector2(2.8, 3.8)
const RAMP_M := 7.0
# A lip hangs this far under the ground, and a foot goes this far into the floor, so that neither leaves a slit.
const LIP_UNDER_M := 0.02
const FOOT_UNDER_M := 0.15
# How far across the side each ledge stands, and how far down it, as shares.
const LEDGES := [Vector2(0.2, 0.45), Vector2(0.5, 0.8)]
const LEDGE_JITTER := 0.12
const BREAK_M := 0.9
const LIES_WITHIN_M := 2.0
const RUBBLE_SHARE := 0.6
const RUBBLE_M := Vector2(0.35, 0.95)
const OUT := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


# `lid` is the unbroken cap: its cells are the hole and its height is the ground that was there.
static func build(lid, heights: PackedFloat32Array, depth_m: float, look: Material) -> StaticBody3D:
	var work := begin(lid, heights, depth_m, look)
	for cell: Vector2i in work.cells:
		work.side.call(cell)
	return work.body.call()


# The same build a cell at a time, for a caller that may not hold the frame: call `side` once for every one of
# `cells`, in their order, and then `body`.
static func begin(lid, heights: PackedFloat32Array, depth_m: float, look: Material) -> Dictionary:
	var cells := {}
	var low := Vector2.INF
	var high := -Vector2.INF
	for cell: Vector2i in lid.cells:
		cells[cell] = true
		low = low.min(Vector2(cell) * ParkTerrain.STEP)
		high = high.max(Vector2(cell + Vector2i.ONE) * ParkTerrain.STEP)
	var ramp := _ramp_side(cells, heights)
	var ramp_m := minf(RAMP_M, 0.4 * (high - low).dot(Vector2(absi(ramp.x), absi(ramp.y))))
	var faces := PackedVector3Array()
	var rubble: Array[Transform3D] = []
	# The faces go into a list of one, which the two halves share.
	var drawn := [faces]
	var side := func(cell: Vector2i) -> void:
		var own := PackedVector3Array()
		for out: Vector2i in OUT:
			if cells.has(cell + out):
				continue
			var mid := (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(out) * 0.5) * ParkTerrain.STEP
			var along := Vector2(-out.y, out.x) * ParkTerrain.STEP * 0.5
			var ends: Array = [mid - along, mid, mid + along]
			var profiles: Array[PackedVector3Array] = []
			for k in 3:
				var at: Vector2 = ends[k]
				var inward := -Vector2(out) if k == 1 else _inward(cells, at)
				profiles.append(_profile(lid, at, inward, ramp, ramp_m, depth_m, low, high))
			for k in 2:
				for row in profiles[k].size() - 1:
					# One winding all round: a facet that stands upright still looks into the hole.
					_face(own, profiles[k][row], profiles[k + 1][row], profiles[k + 1][row + 1])
					_face(own, profiles[k][row], profiles[k + 1][row + 1], profiles[k][row + 1])
			if out != ramp and _chance(mid, 1) < RUBBLE_SHARE:
				var foot: Vector3 = profiles[1][profiles[1].size() - 1]
				var spot := Vector2(foot.x, foot.z) - Vector2(out) * lerpf(-0.2, 0.7, _chance(mid, 2))
				var size := lerpf(RUBBLE_M.x, RUBBLE_M.y, _chance(mid, 3))
				rubble.append(Transform3D(Basis(Vector3.UP, TAU * _chance(mid, 4)).scaled(Vector3.ONE * size),
						Vector3(spot.x, foot.y + FOOT_UNDER_M, spot.y)))
		drawn[0].append_array(own)
	return {"cells": cells.keys(), "side": side, "body": func() -> StaticBody3D: return _body(drawn[0], rubble, low, ramp, look)}


static func _body(faces: PackedVector3Array, rubble: Array[Transform3D], low: Vector2, ramp: Vector2i, look: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Sides"
	body.set_meta("ramp", ramp)
	var view := MeshInstance3D.new()
	view.name = "Faces"
	view.mesh = _mesh(faces)
	view.material_override = look
	body.add_child(view)
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	# Local to the hole, as the lid's cells are, so that Jolt's packed corners stay on shared edges.
	var origin := Vector3(low.x, faces[0].y, low.y)
	var local := PackedVector3Array()
	for vertex in faces:
		local.append(vertex - origin)
	shape.set_faces(local)
	collider.shape = shape
	collider.position = origin
	body.add_child(collider)
	body.add_child(_rubble(rubble, look))
	open(body, false)
	return body


# Only the collider waits: drawn from the start, their pipelines are built with the park and not as it falls.
static func open(sides: Node3D, is_open: bool) -> void:
	for child in sides.get_children():
		if child is CollisionShape3D:
			child.disabled = not is_open


# From the ground's edge to the floor: the edge itself, the broken lip, two ledges in the rock and the foot.
static func _profile(lid, at: Vector2, inward: Vector2, ramp: Vector2i, ramp_m: float, depth_m: float,
		low: Vector2, high: Vector2) -> PackedVector3Array:
	var lip := lerpf(LIP_M.x, LIP_M.y, _chance(at, 5))
	var bank := lerpf(BANK_M.x, BANK_M.y, _chance(at, 6))
	var runs: Array[Vector2] = []
	for axis in 2:
		var on_ramp := int(inward[axis]) != 0 and -int(inward[axis]) == ramp[axis]
		runs.append(Vector2(LIP_M.x, ramp_m) if on_ramp else Vector2(lip, bank))
	var eased := runs.any(func(run): return run.y == ramp_m)
	var steps := [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0]]
	# Steep under the lip and easing to the floor, so that a fast ball is turned upward and not stopped.
	for ledge in LEDGES.size():
		var across: float = LEDGES[ledge].x + LEDGE_JITTER * (_chance(at, 7 + ledge) - 0.5)
		var sunk: float = LEDGES[ledge].y + LEDGE_JITTER * (_chance(at, 9 + ledge) - 0.5)
		steps.append([1.0, across, across if eased else sunk])
	steps.append([1.0, 1.0, 1.0])
	var out := PackedVector3Array()
	for k in steps.size():
		var off := Vector2(runs[0].x * steps[k][0] + runs[0].y * steps[k][1], runs[1].x * steps[k][0] + runs[1].y * steps[k][1])
		var point := at + inward * off
		# Rock breaks along the side too, which keeps the facets from standing in a row like planks.
		if k > 0:
			point += inward.orthogonal() * (_chance(at, 20 + k) - 0.5) * BREAK_M
		# Near a corner the two sides meet on the slant instead of crossing each other.
		if inward.x == 0.0:
			point.x = clampf(point.x, low.x + off.y, high.x - off.y)
		elif inward.y == 0.0:
			point.y = clampf(point.y, low.y + off.x, high.y - off.x)
		var y: float = lid.height(at) if k == 0 else lid.height(point) - depth_m * float(steps[k][2])
		if k == 1:
			y -= LIP_UNDER_M
		elif k == steps.size() - 1:
			y -= FOOT_UNDER_M
		out.append(Vector3(point.x, y, point.y))
	return out


# Which way the hole lies from a corner on its edge.
static func _inward(cells: Dictionary, at: Vector2) -> Vector2:
	var sum := Vector2.ZERO
	for delta in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var centre: Vector2 = at + delta * ParkTerrain.STEP * 0.5
		if cells.has(Vector2i((centre / ParkTerrain.STEP).floor())):
			sum += delta
	return sum.sign()


# The side whose ground outside lies lowest.
static func _ramp_side(cells: Dictionary, heights: PackedFloat32Array) -> Vector2i:
	var best := Vector2i.ZERO
	var lowest := INF
	for out: Vector2i in OUT:
		var sum := 0.0
		var count := 0
		for cell: Vector2i in cells:
			if cells.has(cell + out):
				continue
			var past: Vector2 = (Vector2(cell + out * 5) + Vector2.ONE * ParkTerrain.HALF / ParkTerrain.STEP)
			sum += heights[clampi(int(past.y), 0, ParkTerrain.SIDE - 1) * ParkTerrain.SIDE + clampi(int(past.x), 0, ParkTerrain.SIDE - 1)]
			count += 1
		if count > 0 and sum / count < lowest:
			lowest = sum / count
			best = out
	return best


# Where a corner of the rock meets itself there is no face to draw.
static func _face(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (c - a).cross(b - a).length_squared() > 0.000001:
		faces.append_array(PackedVector3Array([a, b, c]))


# Flat triangles: broken rock catches the light face by face, and the paint tells rock from floor by the slope.
static func _mesh(faces: PackedVector3Array) -> ArrayMesh:
	var normals := PackedVector3Array()
	for k in range(0, faces.size(), 3):
		var normal := (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k]).normalized()
		normals.append_array(PackedVector3Array([normal, normal, normal]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = faces
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# Fallen blocks along the foot. They are drawn only: a ball ploughs through them.
static func _rubble(stands: Array[Transform3D], look: Material) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = Scatter.kit_mesh("rubble")
	multi.instance_count = stands.size()
	for i in stands.size():
		multi.set_instance_transform(i, stands[i])
	var view := MultiMeshInstance3D.new()
	view.name = "Rubble"
	view.multimesh = multi
	view.material_override = look
	return view


# What lies on the lid: every instance over the hole, at the height of the ground, in a batch that lies on it. It is read
# from the copy each batch keeps, never from its MultiMesh, which would fetch every batch back from the graphics card in
# the frame the lid starts down.
static func loose(tree: SceneTree, lid) -> Array:
	var low := Vector2.INF
	var high := -Vector2.INF
	for cell: Vector2i in lid.cells:
		low = low.min(Vector2(cell) * ParkTerrain.STEP)
		high = high.max(Vector2(cell + Vector2i.ONE) * ParkTerrain.STEP)
	var found := []
	for node: MultiMeshInstance3D in tree.get_nodes_in_group(Scatter.ON_GROUND):
		if not node.is_visible_in_tree():
			continue
		var bounds := node.global_transform * node.get_aabb()
		# Nothing drawn, as in a headless run, gives no bounds to go by.
		if bounds.has_volume() and not Rect2(low, high - low).intersects(
				Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)):
			continue
		var buffer: PackedFloat32Array = node.get_meta("instance_buffer")
		var xf := node.global_transform
		var lying := PackedInt32Array()
		for k in range(0, buffer.size(), Scatter.FLOATS):
			var at := xf * Vector3(buffer[k + 3], buffer[k + 7], buffer[k + 11])
			if at.x < low.x or at.x > high.x or at.z < low.y or at.z > high.y:
				continue
			var flat := Vector2(at.x, at.z)
			if lid.cells.has(Vector2i((flat / ParkTerrain.STEP).floor())) and absf(at.y - lid.height(flat)) < LIES_WITHIN_M:
				lying.append(k)
		if not lying.is_empty():
			found.append([node, lying, buffer])
	return found


static func sink(found: Array, drop: float) -> void:
	for item: Array in found:
		var node: MultiMeshInstance3D = item[0]
		if not is_instance_valid(node):
			continue
		var down := node.global_basis.inverse() * (Vector3.DOWN * drop)
		var moved: PackedFloat32Array = (item[2] as PackedFloat32Array).duplicate()
		for k: int in item[1]:
			moved[k + 3] += down.x
			moved[k + 7] += down.y
			moved[k + 11] += down.z
		node.multimesh.buffer = moved
		node.set_meta("instance_buffer", moved)


static func _chance(at: Vector2, salt: int) -> float:
	return float(hash(Vector3i(roundi(at.x * 2.0), roundi(at.y * 2.0), salt)) % 1000) / 1000.0
