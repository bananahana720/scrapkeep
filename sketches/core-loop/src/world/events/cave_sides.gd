extends RefCounted

# The broken rock round the hole a cave-in leaves. It is built with the park, under the lid where nothing shows it, and
# turns solid when the lid starts down. What a ball meets is one smooth bank with round corners, so that nothing pinches
# it. What is drawn is that bank broken by less than the eye reads as floating or sinking.
# The banks sink with the lid: halfway down they are half as deep and half as steep. So the lid always runs out into the
# foot of a bank, and a ball that crosses it while it sinks never meets a slope that juts out of flat ground.
const Scatter := preload("res://src/world/scatter.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const CaveBreak := preload("res://src/world/events/cave_break.gd")
const CaveGive := preload("res://src/world/events/cave_give.gd")
const Faces := preload("res://src/world/events/rock_faces.gd")

# How much ground a bank takes from its edge down to the floor, which makes it 12 degrees steep, the same nearly all the
# way: a ball that flies over the hole comes down anywhere on it, and the flatter it lies there, the more of its speed the
# ball keeps. Longer banks would meet under the middle, where the lid must lie the whole way down.
const BANK_M := 14.2
# This share of a bank is its foot, which bends up out of the floor, and this share its lip, which bends into the ground
# round the hole. A ball that all but clears the hole comes down there.
const FOOT := 0.1
const LIP := 0.15
# A corner is round out to this many banks from its two sides.
const ROUND := 1.1
# Firm rock: it gives a ball that lands on it back a part of what the slope would take.
const BOUNCE := 0.25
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
static func build(lid, heights: PackedFloat32Array, depth_m: float, look: Material, dust: Color) -> StaticBody3D:
	var work := begin(lid, heights, depth_m, look, dust)
	for step: Callable in work.steps:
		step.call()
	return work.body


# The same build in small pieces, for a caller that may not hold the frame: call every one of `steps` once, in their
# order. Until then `body` is not whole, and it must not stand in the tree.
static func begin(lid, heights: PackedFloat32Array, depth_m: float, look: Material, dust: Color) -> Dictionary:
	var cells := {}
	for cell: Vector2i in lid.cells:
		cells[cell] = true
	var hole := _hole(lid)
	var low := hole.position
	var high := hole.end
	var size := hole.size
	if cells.size() != roundi(size.x * size.y / (ParkTerrain.STEP * ParkTerrain.STEP)):
		push_error("cave_sides: the hole of a cave-in must be a rectangle")
	var ramp := _ramp_side(cells, heights)
	var body := StaticBody3D.new()
	body.name = "Sides"
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.bounce = BOUNCE
	body.set_meta("ramp", ramp)
	body.set_meta("depth", depth_m)
	# The plane of the edge, square to which the banks are drawn out as they sink.
	var tilt := Vector3(lid.height(low) - lid.height(Vector2(high.x, low.y)), size.x, 0.0) / size.x \
			+ Vector3(0.0, 0.0, lid.height(low) - lid.height(Vector2(low.x, high.y))) / size.y
	var edge := Transform3D(Basis(Quaternion(Vector3.UP, tilt.normalized())), Vector3(low.x, lid.height(low) - LIP_UNDER_M, low.y))
	body.set_meta("edge", edge)
	var view := MeshInstance3D.new()
	view.name = "Faces"
	view.material_override = look
	body.add_child(view)
	var collider := CollisionShape3D.new()
	collider.transform = edge
	collider.disabled = true
	body.add_child(collider)

	var ground := Ground.new(low, Vector2i((size / SPACING_M).round()), depth_m)
	body.set_meta("ground", ground)
	# By corner of a square of the banks: where it is drawn. Then the triangles, in one list each for the solid and the drawing.
	var shown := PackedVector3Array()
	var solid := PackedVector3Array()
	var drawn := Faces.new()
	var steps: Array[Callable] = []
	for j in ground.count.y + 1:
		steps.append(func() -> void:
			for i in ground.count.x + 1:
				var at := low + Vector2(i, j) * SPACING_M
				var old: float = lid.height(at)
				var share := _share(at, low, high)
				ground.old.append(old)
				ground.deep.append(_deep(share, depth_m))
				var point := Vector3(at.x, old - LIP_UNDER_M - ground.deep[-1], at.y)
				# The edge stays where the ground ends, and so does the flat ground in a round corner.
				if share > 0.0:
					var y := point.y
					point += (Vector3(_chance(at, 5) - 0.5, _chance(at, 6) - 0.5, _chance(at, 7) - 0.5) * 2.0 * RAGGED_M).limit_length(RAGGED_M)
					point.y = minf(point.y, y)
				shown.append(point))
	var wide := ground.count.x + 1
	for j in ground.count.y:
		steps.append(func() -> void:
			for i in ground.count.x:
				var k := j * wide + i
				var corners: Array[int] = [k, k + 1, k + wide + 1, k + wide]
				if corners.all(func(c: int) -> bool: return ground.deep[c] > depth_m + FOOT_UNDER_M - 0.0001):
					continue
				for n: int in [0, 1, 2, 0, 2, 3]:
					var c := corners[n]
					var at := low + Vector2(c % wide, floori(float(c) / wide)) * SPACING_M
					solid.append(Vector3(at.x, ground.old[c] - LIP_UNDER_M - ground.deep[c], at.y))
				drawn.put(shown[corners[0]], shown[corners[1]], shown[corners[2]])
				drawn.put(shown[corners[0]], shown[corners[2]], shown[corners[3]]))
	steps.append(func() -> void: view.mesh = drawn.mesh())
	steps.append(func() -> void:
		var shape := ConcavePolygonShape3D.new()
		# In the frame of the edge, so that its height alone grows as the lid sinks.
		shape.set_faces(edge.affine_inverse() * solid)
		collider.shape = shape)
	steps.append(func() -> void:
		# How far under the ground that was there the bank lies in the middle of each cell.
		var under := {}
		for cell: Vector2i in cells:
			var middle := (Vector2(cell) + Vector2.ONE * 0.5) * ParkTerrain.STEP
			under[cell] = -LIP_UNDER_M - ground.deep_at(middle)
		body.set_meta("under", under))
	steps.append(func() -> void:
		var rubble: Array[Transform3D] = []
		for cell: Vector2i in cells:
			for out: Vector2i in OUT:
				if cells.has(cell + out) or out == ramp:
					continue
				var mid := (Vector2(cell) + Vector2(0.5, 0.5) + Vector2(out) * 0.5) * ParkTerrain.STEP
				if _chance(mid, 1) >= RUBBLE_SHARE:
					continue
				var spot := mid - Vector2(out) * (BANK_M + lerpf(-0.2, 0.7, _chance(mid, 2)))
				var scaled := lerpf(RUBBLE_M.x, RUBBLE_M.y, _chance(mid, 3))
				rubble.append(Transform3D(Basis(Vector3.UP, TAU * _chance(mid, 4)).scaled(Vector3.ONE * scaled),
						Vector3(spot.x, lid.height(mid) - depth_m, spot.y)))
		body.add_child(_rubble(rubble, look)))
	var broken := CaveBreak.new()
	body.add_child(broken)
	body.add_child(CaveGive.new(ground, body))
	steps.append_array(broken.begin(ground, heights, look, dust))
	return {"body": body, "steps": steps}


# The ground of the hole by a grid of squares, which are cut into triangles as the solid is, so that it says where the
# solid lies and not nearly so.
class Ground extends RefCounted:
	var low: Vector2
	var high: Vector2
	var count: Vector2i
	var depth_m: float
	# By corner: the ground that was there, and how deep under it the bank lies once the lid is down.
	var old := PackedFloat32Array()
	var deep := PackedFloat32Array()

	func _init(at: Vector2, squares: Vector2i, deep_m: float) -> void:
		low = at
		count = squares
		high = low + Vector2(squares) * SPACING_M
		depth_m = deep_m

	func old_at(at: Vector2) -> float:
		return _read(old, at)

	func deep_at(at: Vector2) -> float:
		return _read(deep, at)

	# The bank there, by the share the lid is down.
	func bank(at: Vector2, share: float) -> float:
		return _read(old, at) - LIP_UNDER_M - share * _read(deep, at)

	# The solid ground there, bank or lid.
	func floor_at(at: Vector2, share: float) -> float:
		return _read(old, at) - minf(LIP_UNDER_M + share * _read(deep, at), share * depth_m)

	func _read(of: PackedFloat32Array, at: Vector2) -> float:
		var x := clampf((at.x - low.x) / SPACING_M, 0.0, count.x - 0.0001)
		var z := clampf((at.y - low.y) / SPACING_M, 0.0, count.y - 0.0001)
		var i := int(x)
		var j := int(z)
		x -= i
		z -= j
		var k := j * (count.x + 1) + i
		var far := of[k + count.x + 2]
		if x >= z:
			return of[k] + (of[k + 1] - of[k]) * x + (far - of[k + 1]) * z
		return of[k] + (far - of[k + count.x + 1]) * x + (of[k + count.x + 1] - of[k]) * z


# The solver builds a solid when it first stands in a space, which takes longer than a whole step of the lid. A body that
# nothing meets lets it do that ahead of time, and the solver keeps the result.
static func build_solid(sides: Node3D) -> void:
	for child in sides.get_children():
		if child is CollisionShape3D:
			var body := PhysicsServer3D.body_create()
			PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_collision_layer(body, 0)
			PhysicsServer3D.body_set_collision_mask(body, 0)
			PhysicsServer3D.body_add_shape(body, child.shape.get_rid())
			PhysicsServer3D.body_set_space(body, sides.get_world_3d().space)
			PhysicsServer3D.free_rid(body)


# Only the collider waits: drawn from the start, their pipelines are built with the park and not as it falls.
static func open(sides: Node3D, is_open: bool) -> void:
	for child in sides.get_children():
		if child is CollisionShape3D:
			child.disabled = not is_open


# The fall as it is drawn, and whether the banks can give way: the share the lid is down, 0 while it is whole.
static func break_to(sides: Node3D, share: float) -> void:
	(sides.get_node("Break") as CaveBreak).sink_to(share)
	(sides.get_node("Give") as CaveGive).ready_at(share)


# The ball the broken plates make way for, and that the banks give way to.
static func watch(sides: Node3D, player) -> void:
	(sides.get_node("Break") as CaveBreak).watch(player)
	(sides.get_node("Give") as CaveGive).watch(player)


# The banks as they stand when the lid is this share of its way down, in the solid and the drawing alike.
static func sink_to(sides: Node3D, share: float) -> void:
	var edge: Transform3D = sides.get_meta("edge")
	var drawn_out := edge * Transform3D(Basis.from_scale(Vector3(1.0, share, 1.0)), Vector3.ZERO)
	(sides.get_node("Faces") as Node3D).transform = drawn_out * edge.affine_inverse()
	(sides.get_node("Rubble") as Node3D).transform = drawn_out * edge.affine_inverse()
	for child in sides.get_children():
		if child is CollisionShape3D:
			child.transform = drawn_out


# By cell, how far under the ground that was there the banks lie in its middle, by the share the lid is down.
static func cells_under(sides: Node3D, share: float) -> Dictionary:
	var whole: Dictionary = sides.get_meta("under")
	var out := {}
	for cell: Vector2i in whole:
		out[cell] = (whole[cell] + LIP_UNDER_M) * share - LIP_UNDER_M
	return out


# How deep a bank lies under its edge, once the lid is down, at a share of the way to its foot.
static func _deep(share: float, depth_m: float) -> float:
	var at := clampf(share, 0.0, 1.0)
	var fallen := at - 0.5 * LIP
	if at < LIP:
		fallen = at * at / (2.0 * LIP)
	elif at > 1.0 - FOOT:
		fallen -= (at - 1.0 + FOOT) * (at - 1.0 + FOOT) / (2.0 * FOOT)
	return (depth_m + FOOT_UNDER_M) * fallen / (1.0 - 0.5 * FOOT - 0.5 * LIP)


# How far down its bank a point of the hole lies: 0 at the edge, 1 at the floor. Where two sides meet the two are
# rounded into each other, never into a sharp valley.
static func _share(at: Vector2, low: Vector2, high: Vector2) -> float:
	var x := minf(at.x - low.x, high.x - at.x) / BANK_M
	var z := minf(at.y - low.y, high.y - at.y) / BANK_M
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
# the frame the lid starts down. A worker reads them while the lid still warns: `found` gives what it came to.
static func search(tree: SceneTree, lid) -> Dictionary:
	var hole := _hole(lid)
	var batches := []
	for node: MultiMeshInstance3D in tree.get_nodes_in_group(Scatter.ON_GROUND):
		if not node.is_visible_in_tree():
			continue
		var bounds := node.global_transform * node.get_aabb()
		# Nothing drawn, as in a headless run, gives no bounds to go by.
		if bounds.has_volume() and not hole.intersects(Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)):
			continue
		batches.append({"node": node, "xf": node.global_transform, "buffer": node.get_meta("instance_buffer")})
	var read := func() -> void:
		for batch: Dictionary in batches:
			batch.lying = _lying(batch.buffer, batch.xf, lid, hole)
	return {"batches": batches, "task": WorkerThreadPool.add_task(read, true, "what lies on a cave-in")}


static func found(asked: Dictionary, lid) -> Array:
	WorkerThreadPool.wait_for_task_completion(asked.task)
	var out := []
	for batch: Dictionary in asked.batches:
		var node = batch.node
		if not is_instance_valid(node):
			continue
		# It may have changed since.
		var buffer: PackedFloat32Array = node.get_meta("instance_buffer")
		if buffer != batch.buffer:
			batch.lying = _lying(buffer, batch.xf, lid, _hole(lid))
		if not batch.lying.is_empty():
			out.append([node, batch.lying, buffer])
	return out


static func _hole(lid) -> Rect2:
	var low := Vector2.INF
	var high := -Vector2.INF
	for cell: Vector2i in lid.cells:
		low = low.min(Vector2(cell) * ParkTerrain.STEP)
		high = high.max(Vector2(cell + Vector2i.ONE) * ParkTerrain.STEP)
	return Rect2(low, high - low)


static func _lying(buffer: PackedFloat32Array, xf: Transform3D, lid, hole: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in range(0, buffer.size(), Scatter.FLOATS):
		var at := xf * Vector3(buffer[k + 3], buffer[k + 7], buffer[k + 11])
		var flat := Vector2(at.x, at.z)
		if not hole.has_point(flat):
			continue
		if lid.cells.has(Vector2i((flat / ParkTerrain.STEP).floor())) and absf(at.y - lid.height(flat)) < LIES_WITHIN_M:
			out.append(k)
	return out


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
