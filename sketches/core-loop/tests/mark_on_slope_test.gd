extends SceneTree

# Raised GuideMarks landing discs conform once at load onto the static surface under them:
# - Tilted 8 deg plate 7 m above flat ground: every ring vertex lies within 0.05 m of lift above the plate.
# - Flat plate 7 m above flat ground: every ring vertex lies within 0.05 m of lift above the plate.
# - RigidBody3D ball and AnimatableBody3D slab sitting on the plate (including at centre) change nothing.
# - Rim points past a narrow plate edge blend evenly along the ring between the hits at each end, not target.y.
# - Ground mark (_on_deck == false) produces a byte-for-byte identical mesh to the old ground formula.
# - Planted check: the old flat disc fails on the tilted 8 deg plate by ~0.54 m.

const GuideMarks := preload("res://src/world/guide_marks.gd")
const T := preload("res://tests/support/t.gd")

const RADIUS_M := 3.85
const TOL_M := 0.05
const PLATE_Y := 7.0
const PLATE_THICK := 0.4
const TILT_DEG := 8.0

var _t := T.new("mark_on_slope_test")


func _initialize() -> void:
	_run.call_deferred()


func _make_plate(parent: Node3D, at: Vector3, size: Vector3, tilt_deg: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))
	# Place so the top surface passes cleanly through `at`.
	body.transform = Transform3D(basis, at - basis.y * (size.y * 0.5))
	parent.add_child(body)
	return body


func _plate_top_y(origin: Vector3, tilt_deg: float, z: float) -> float:
	# Rotation around +X by tilt_deg tilts normal to (0, cos, sin) -> y(z) = origin.y - (z - origin.z) * tan(tilt_deg).
	return origin.y - (z - origin.z) * tan(deg_to_rad(tilt_deg))


func _max_err(mesh: ArrayMesh, want_y: Callable) -> float:
	var worst := 0.0
	for v: Vector3 in mesh.get_faces():
		var err := absf(v.y - (float(want_y.call(v.x, v.z)) + GuideMarks.LANDING_LIFT_M))
		if err > worst:
			worst = err
	return worst


func _outer_ring_points(mesh: ArrayMesh, centre: Vector2) -> Array[Vector3]:
	var best: Dictionary = {}
	for v: Vector3 in mesh.get_faces():
		var r := Vector2(v.x - centre.x, v.z - centre.y).length()
		if r < RADIUS_M - 0.1:
			continue
		var ang := atan2(v.z - centre.y, v.x - centre.x)
		var slot := posmod(int(round(ang * float(GuideMarks.LANDING_SEGS) / TAU)), GuideMarks.LANDING_SEGS)
		if not best.has(slot):
			best[slot] = v
	var out: Array[Vector3] = []
	for s in GuideMarks.LANDING_SEGS:
		if best.has(s):
			out.append(best[s])
	return out


func _old_ground_mesh(centre: Vector2, radius: float, lift_m: float, _fallback_y: float, ground_cb: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for ri in range(GuideMarks.LANDING_RINGS + 1):
		var frac := float(ri) / float(GuideMarks.LANDING_RINGS)
		var rr := radius * frac
		var ring: PackedVector3Array = []
		ring.resize(GuideMarks.LANDING_SEGS + 1)
		for si in range(GuideMarks.LANDING_SEGS + 1):
			var a := TAU * float(si) / float(GuideMarks.LANDING_SEGS)
			var wx := centre.x + cos(a) * rr
			var wz := centre.y + sin(a) * rr
			var wy := float((ground_cb.call(wx, wz, 0.0) as Vector3).y) + lift_m
			ring[si] = Vector3(wx, wy, wz)
		rings.append(ring)
	for ri in GuideMarks.LANDING_RINGS:
		var r0: PackedVector3Array = rings[ri]
		var r1: PackedVector3Array = rings[ri + 1]
		var v0 := float(ri) / float(GuideMarks.LANDING_RINGS)
		var v1 := float(ri + 1) / float(GuideMarks.LANDING_RINGS)
		for si in GuideMarks.LANDING_SEGS:
			var u0 := float(si) / float(GuideMarks.LANDING_SEGS)
			var u1 := float(si + 1) / float(GuideMarks.LANDING_SEGS)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(r0[si])
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(r0[si + 1])
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(r1[si + 1])
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(r0[si])
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(r1[si + 1])
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(r1[si])
	return st.commit()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)

	var flat_ground := func(x: float, z: float, _pad: float) -> Vector3:
		return Vector3(x, sin(x * 0.05) * 0.4 + cos(z * 0.05) * 0.3, z)

	var zero_ground := func(x: float, z: float, _pad: float) -> Vector3:
		return Vector3(x, 0.0, z)

	# 1. Tilted 8 deg plate 7 m above ground.
	var tilt_at := Vector3(0.0, PLATE_Y, 0.0)
	_make_plate(holder, tilt_at, Vector3(12.0, PLATE_THICK, 12.0), TILT_DEG)
	var marks_tilt := GuideMarks.new()
	marks_tilt.setup(zero_ground, 1)
	holder.add_child(marks_tilt)
	var tilt_node: MeshInstance3D = marks_tilt.landing("tilted", tilt_at, RADIUS_M)
	marks_tilt.add_child(tilt_node)
	await physics_frame
	await physics_frame
	var tilt_want := func(_x: float, z: float) -> float: return _plate_top_y(tilt_at, TILT_DEG, z)
	var tilt_err := _max_err(tilt_node.mesh as ArrayMesh, tilt_want)
	_t.check("tilted 8 deg plate mark visible and within 0.05 m of lift",
		tilt_node.visible and tilt_err <= TOL_M, "visible=%s max_err=%.4f m" % [str(tilt_node.visible), tilt_err])

	# 2. Flat plate 7 m above ground.
	var flat_at := Vector3(30.0, PLATE_Y, 0.0)
	_make_plate(holder, flat_at, Vector3(12.0, PLATE_THICK, 12.0), 0.0)
	var marks_flat := GuideMarks.new()
	marks_flat.setup(zero_ground, 1)
	holder.add_child(marks_flat)
	var flat_node: MeshInstance3D = marks_flat.landing("flat", flat_at, RADIUS_M)
	marks_flat.add_child(flat_node)
	await physics_frame
	await physics_frame
	var flat_want := func(_x: float, _z: float) -> float: return PLATE_Y
	var flat_err := _max_err(flat_node.mesh as ArrayMesh, flat_want)
	_t.check("flat raised plate mark visible and within 0.05 m of lift",
		flat_node.visible and flat_err <= TOL_M, "visible=%s max_err=%.4f m" % [str(flat_node.visible), flat_err])

	# 3. RigidBody3D ball and AnimatableBody3D slab sitting inside the circle at load change nothing.
	var mov_at := Vector3(60.0, PLATE_Y, 0.0)
	_make_plate(holder, mov_at, Vector3(12.0, PLATE_THICK, 12.0), TILT_DEG)
	var ball := RigidBody3D.new()
	ball.collision_layer = 1
	ball.collision_mask = 1
	ball.freeze = true
	var bshape := CollisionShape3D.new()
	var bsph := SphereShape3D.new()
	bsph.radius = 1.0
	bshape.shape = bsph
	ball.add_child(bshape)
	ball.position = mov_at + Vector3(0.0, 0.4, 0.0)
	holder.add_child(ball)
	var slab := AnimatableBody3D.new()
	slab.collision_layer = 1
	slab.collision_mask = 1
	var sshape := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(2.5, 0.8, 2.5)
	sshape.shape = sbox
	slab.add_child(sshape)
	slab.position = mov_at + Vector3(2.0, 0.4, 1.5)
	holder.add_child(slab)
	var marks_mov := GuideMarks.new()
	marks_mov.setup(zero_ground, 1)
	holder.add_child(marks_mov)
	var mov_node: MeshInstance3D = marks_mov.landing("moving", mov_at, RADIUS_M)
	marks_mov.add_child(mov_node)
	await physics_frame
	await physics_frame
	var mov_want := func(_x: float, z: float) -> float: return _plate_top_y(mov_at, TILT_DEG, z)
	var mov_err := _max_err(mov_node.mesh as ArrayMesh, mov_want)
	_t.check("moving RigidBody3D and AnimatableBody3D at load change nothing",
		mov_node.visible and mov_err <= TOL_M, "visible=%s max_err=%.4f m" % [str(mov_node.visible), mov_err])

	# 4. Plate whose edge cuts through the circle on an 8 deg slope (target.y offset +1.2 m above plate,
	#    clear of the disc's ~0.54 m rise): missed rim rays blend evenly by steps between the end hits.
	var edge_at := Vector3(90.0, PLATE_Y, 0.0)
	_make_plate(holder, Vector3(92.0, _plate_top_y(edge_at, TILT_DEG, 0.0), 0.0), Vector3(6.0, PLATE_THICK, 12.0), TILT_DEG)
	var marks_edge := GuideMarks.new()
	marks_edge.setup(zero_ground, 1)
	holder.add_child(marks_edge)
	var edge_target := Vector3(90.0, PLATE_Y + 1.2, 0.0)
	var edge_node: MeshInstance3D = marks_edge.landing("edge", edge_target, RADIUS_M)
	marks_edge.add_child(edge_node)
	await physics_frame
	await physics_frame
	var edge_mesh := edge_node.mesh as ArrayMesh
	var outer := _outer_ring_points(edge_mesh, Vector2(edge_target.x, edge_target.z))
	var max_jump := 0.0
	for i in outer.size():
		var nxt := outer[(i + 1) % outer.size()]
		max_jump = maxf(max_jump, absf(nxt.y - outer[i].y))
	var missed_not_target := true
	for v: Vector3 in outer:
		if v.x < 89.0 and absf(v.y - (edge_target.y + GuideMarks.LANDING_LIFT_M)) < 0.1:
			missed_not_target = false
	_t.check("cut-edge 8 deg plate outline has no jump > 0.15 m and ignores target.y",
		edge_node.visible and outer.size() == GuideMarks.LANDING_SEGS and max_jump <= 0.15 and missed_not_target,
		"visible=%s segs=%d max_jump=%.4f m missed_not_target=%s" % [str(edge_node.visible), outer.size(), max_jump, str(missed_not_target)])

	# 5. Ground mark (_on_deck == false) is byte-for-byte identical to the old mesh.
	var marks_gnd := GuideMarks.new()
	marks_gnd.setup(flat_ground, 1)
	holder.add_child(marks_gnd)
	var gnd_pt := Vector3(120.0, float((flat_ground.call(120.0, 20.0, 0.0) as Vector3).y), 20.0)
	var gnd_node: MeshInstance3D = marks_gnd.landing("ground_check", gnd_pt, RADIUS_M)
	marks_gnd.add_child(gnd_node)
	await physics_frame
	await physics_frame
	var new_arr := (gnd_node.mesh as ArrayMesh).surface_get_arrays(0)
	var old_arr := _old_ground_mesh(Vector2(gnd_pt.x, gnd_pt.z), RADIUS_M, GuideMarks.LANDING_LIFT_M, gnd_pt.y, flat_ground).surface_get_arrays(0)
	_t.check("ground mark is byte-for-byte identical to the old mesh",
		var_to_bytes(new_arr) == var_to_bytes(old_arr),
		"bytes=%d vs %d" % [var_to_bytes(new_arr).size(), var_to_bytes(old_arr).size()])

	# 6. Planted check: the old flat disc fails on the tilted 8 deg plate by ~0.54 m.
	var tilt_plane := func(x: float, z: float, _pad: float) -> Vector3: return Vector3(x, tilt_at.y, z)
	var flat_disc := _old_ground_mesh(Vector2(tilt_at.x, tilt_at.z), RADIUS_M, GuideMarks.LANDING_LIFT_M, tilt_at.y, tilt_plane)
	var plant_err := _max_err(flat_disc, tilt_want)
	_t.check("planted: old flat disc misses tilted 8 deg plate by ~0.54 m",
		plant_err > 0.45 and plant_err < 0.65, "max_err=%.4f m" % plant_err)

	holder.queue_free()
	await process_frame
	quit(_t.verdict())
