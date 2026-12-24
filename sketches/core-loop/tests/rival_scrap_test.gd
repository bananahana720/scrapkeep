extends SceneTree

const Game := preload("res://src/game.gd")
const Scrap := preload("res://src/combat/rival_scrap.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

# A piece torn off the crane (combat/rival_scrap.gd) at 60, 90 and 120 Hz, on level ground and on
# a slope of 20 degrees: thrown standing nearly on edge, it comes to rest flat on the ground,
# turning over without a jump. A piece a ram tears off is one of the things that are not drawn
# when they stand between the lens and the ball (combat/near_lens.gd).

const THICK := 0.12
# The plate's middle is off its origin, as a part cut out of a machine has it.
const OFF := Vector3(0.5, 0.3, 0.2)
# The fastest a piece may be seen to turn: its tumble off the machine and its turning over.
const FASTEST_RAD_S := 12.0


class Slope:
	var pitch := 0.0

	func height(x: float, _z: float) -> float:
		return x * tan(pitch)


var failures := 0
var game


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for _i in 600:
			await physics_frame
			if is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
				break
		for degrees in [0.0, 20.0]:
			await _lies_flat(hz, degrees)
	Engine.physics_ticks_per_second = usual
	_torn_off_is_hidden_near_the_lens()
	print("rival_scrap_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _plate() -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = Vector3(1.6, THICK, 1.1)
	var arrays := box.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] += OFF
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _lies_flat(hz: int, degrees: float) -> void:
	var ground := Slope.new()
	ground.pitch = deg_to_rad(degrees)
	var holder := Node3D.new()
	root.add_child(holder)
	var from := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(80.0)), Vector3(0.0, 3.0, 0.0))
	var piece: MeshInstance3D = Scrap.throw_off(holder, ground, _plate(), null, from, Vector3(3.0, 6.0, 1.0))
	var turned := piece.global_basis.get_rotation_quaternion()
	var jump := 0.0
	var late := 0.0
	var at := piece.global_position
	for i in hz * 5:
		await physics_frame
		var now := piece.global_basis.get_rotation_quaternion()
		jump = maxf(jump, turned.angle_to(now))
		turned = now
		if i >= hz * 4:
			late = maxf(late, piece.global_position.distance_to(at))
		at = piece.global_position
	var faces := Vector3(-tan(ground.pitch), 1.0, 0.0).normalized()
	var off_flat := rad_to_deg(acos(clampf(absf(piece.global_basis.y.normalized().dot(faces)), 0.0, 1.0)))
	var low := INF
	var high := -INF
	var box := piece.mesh.get_aabb()
	for k in 8:
		var corner := piece.global_transform * box.get_endpoint(k)
		var over := corner.dot(faces)
		low = minf(low, over)
		high = maxf(high, over)
	var where := "%d Hz, %d degrees" % [hz, roundi(degrees)]
	_check(late < 0.001, "%s: it lies still after four seconds (%.4f m a tick)" % [where, late])
	_check(off_flat <= 1.0, "%s: it lies flat to the ground (%.2f degrees off)" % [where, off_flat])
	_check(absf(low) <= 0.02 and high <= THICK + 0.02, "%s: it lies on the ground, from %.3f to %.3f m over it" % [where, low, high])
	_check(jump <= FASTEST_RAD_S / hz, "%s: it never turns more than %.1f degrees in a tick (%.1f)" % [where, rad_to_deg(FASTEST_RAD_S / hz), rad_to_deg(jump)])
	holder.free()


func _pieces() -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(node): return node.get_script() == Scrap)


func _torn_off_is_hidden_near_the_lens() -> void:
	var at: Vector3 = game.ctx.terrain.drop_point(0.0, 0.0, 4.8)
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place({})
	rogue.started = true
	rogue.begin_act(rogue.Act.LEAP)
	var spot: Vector3 = rogue.global_position + Vector3(5.0, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.05), Vector3(-22.0, 0.0, 0.0))
	rogue.judge_afresh()
	var before := _pieces().size()
	game.ctx.spawner.strike(rogue, "ram", 22.0)
	var torn := _pieces()
	_check(torn.size() == before + 1, "(control) a good ram tears one piece off (%d)" % (torn.size() - before))
	_check(not torn.is_empty() and torn.all(func(piece): return piece.is_in_group(NearLens.STANDS)),
		"the piece torn off is hidden near the lens like anything that stands in the way")
	rogue.free()
