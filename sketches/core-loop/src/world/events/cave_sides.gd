extends RefCounted

# The broken rock round the hole a cave-in leaves. It is built with the park, under the lid where nothing shows it, and
# turns solid when the lid starts down. What a ball meets is one smooth bank with round corners, so that nothing pinches
# it, and the side over the lowest ground is a long ramp. What is drawn is that bank broken by less than the eye reads as
# floating or sinking.
const Scatter := preload("res://src/world/scatter.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

# How much ground a bank takes from its edge down to the floor: about 35 degrees, and 20 on the long ramp.
const BANK_M := 3.6
const RAMP_M := 7.0
# A corner is round out to this many banks from its two sides.
const ROUND := 2.0
const SPACING_M := 1.0
# How far the drawn rock stands from the solid bank at most.
const RAGGED_M := 0.25
# The edge hangs this far under the ground, and a foot goes this far into the floor, so that neither leaves a slit.
const LIP_UNDER_M := 0.02
const FOOT_UNDER_M := 0.15
const LIES_WITHIN_M := 2.0
const RUBBLE_SHARE := 0.6
const RUBBLE_M := Vector2(0.35, 0.95)
const OUT := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


# `lid` is the unbroken cap: its cells are the hole, which is a rectangle, and its height is the ground that was there.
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
	var size := high - low
	if cells.size() != roundi(size.x * size.y / (ParkTerrain.STEP * ParkTerrain.STEP)):
		push_error("cave_sides: the hole of a cave-in must be a rectangle")
	var ramp := _ramp_side(cells, heights)
	var ramp_m := minf(RAMP_M, 0.2 * size.dot(Vector2(absi(ramp.x), absi(ramp.y))))
	# In the order of OUT: the ground each bank takes.
	var banks := PackedFloat32Array()
	for out: Vector2i in OUT:
		banks.append(maxf(ramp_m, BANK_M) if out == ramp else BANK_M)
	var rubble: Array[Transform3D] = []
	# The faces go into a list, which the halves share: what a ball meets and what is drawn.
	var faces := [PackedVector3Array(), PackedVector3Array()]
	var side := func(cell: Vector2i) -> void:
		var own := _faces(lid, cell, low, high, banks, depth_m)
		faces[0].append_array(own[0])
		faces[1].append_array(own[1])
		for k in OUT.size():
			var out: Vector2i = OUT[k]
			if cells.has(cell + out) or out == ramp:
				continue
			var mid := (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(out) * 0.5) * ParkTerrain.STEP
			if _chance(mid, 1) >= RUBBLE_SHARE:
				continue
			var spot := mid - Vector2(out) * (banks[k] + lerpf(-0.2, 0.7, _chance(mid, 2)))
			var scaled := lerpf(RUBBLE_M.x, RUBBLE_M.y, _chance(mid, 3))
			rubble.append(Transform3D(Basis(Vector3.UP, TAU * _chance(mid, 4)).scaled(Vector3.ONE * scaled),
					Vector3(spot.x, lid.height(mid) - depth_m, spot.y)))
	return {"cells": cells.keys(), "side": side, "body": func() -> StaticBody3D: return _body(faces[0], faces[1], rubble, low, ramp, look)}


# The bank over one cell of the lid: what a ball meets, and the broken rock that is drawn.
static func _faces(lid, cell: Vector2i, low: Vector2, high: Vector2, banks: PackedFloat32Array, depth_m: float) -> Array[PackedVector3Array]:
	var solid := PackedVector3Array()
	var drawn := PackedVector3Array()
	var first := Vector2i(((Vector2(cell) * ParkTerrain.STEP - low) / SPACING_M).round())
	var per := roundi(ParkTerrain.STEP / SPACING_M)
	for j in range(first.y, first.y + per):
		for i in range(first.x, first.x + per):
			var corners: Array[Vector2i] = [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			if corners.all(func(c): return _share(low + Vector2(c) * SPACING_M, low, high, banks) >= 1.0):
				continue
			# In a round corner the cut runs along the bank, or it folds the lip inwards.
			var middle := low + (Vector2(i, j) + Vector2(0.5, 0.5)) * SPACING_M
			var along := (middle.x < (low.x + high.x) * 0.5) == (middle.y < (low.y + high.y) * 0.5)
			for k in ([0, 1, 3, 1, 2, 3] if along else [0, 1, 2, 0, 2, 3]):
				var at := low + Vector2(corners[k]) * SPACING_M
				var y: float = lid.height(at)
				var point := Vector3(at.x, y - LIP_UNDER_M - (depth_m + FOOT_UNDER_M) * clampf(_share(at, low, high, banks), 0.0, 1.0), at.y)
				solid.append(point)
				# The edge itself stays where the ground ends.
				if at.x > low.x and at.x < high.x and at.y > low.y and at.y < high.y:
					var off := Vector3(_chance(at, 5) - 0.5, _chance(at, 6) - 0.5, _chance(at, 7) - 0.5) * 2.0 * RAGGED_M
					point += off.limit_length(RAGGED_M)
					point.y = minf(point.y, y - LIP_UNDER_M)
				drawn.append(point)
	return [solid, drawn]


static func _body(solid: PackedVector3Array, drawn: PackedVector3Array, rubble: Array[Transform3D], low: Vector2, ramp: Vector2i, look: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Sides"
	body.set_meta("ramp", ramp)
	var view := MeshInstance3D.new()
	view.name = "Faces"
	view.mesh = _mesh(drawn)
	view.material_override = look
	body.add_child(view)
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	# Local to the hole, as the lid's cells are, so that Jolt's packed corners stay on shared edges.
	var origin := Vector3(low.x, solid[0].y, low.y)
	var local := PackedVector3Array()
	for vertex in solid:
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


# How far down its bank a point of the hole lies: 0 at the edge, 1 at the floor. Where two sides meet the two are
# rounded into each other, never into a sharp valley.
static func _share(at: Vector2, low: Vector2, high: Vector2, banks: PackedFloat32Array) -> float:
	var x := minf((at.x - low.x) / banks[0], (high.x - at.x) / banks[1])
	var z := minf((at.y - low.y) / banks[2], (high.y - at.y) / banks[3])
	if x < ROUND and z < ROUND:
		return ROUND - Vector2(ROUND - x, ROUND - z).length()
	return minf(x, z)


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
