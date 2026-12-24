extends SceneTree

# The boiler of the gate crane's first fight, at 60, 90 and 120 Hz: carried and lying it opens round the
# ball and goes near the lens, stands on its base and is not red.

const Game := preload("res://src/game.gd")
const NearLens := preload("res://src/combat/near_lens.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")

# The flat bed of the canal: level from z -10 to 34 and 16 m wide, so a ball rolls in straight.
const CANAL_X := 140.0
const CRANE_Z := 20.0

var failures := 0
var game
var lens: Camera3D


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
	lens = Camera3D.new()
	root.add_child(lens)
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for _i in 600:
			await physics_frame
			if is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
				break
		_check(is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz), "%d Hz: bodies move at the rate the test steps" % hz)
		_boiler_in_flight(hz)
		await _boiler_lying(hz)
	Engine.physics_ticks_per_second = usual
	print("crane_first_fight_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _floor(x: float, z: float, clearance: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, clearance)


# A crane in its fight, on the canal floor.
func _crane() -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", _floor(CANAL_X, CRANE_Z, 4.8))
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place({})
	rogue.started = true
	return rogue


# The ball this far down the canal from the crane, rolling at it. A speed under 0 rolls away.
func _ball(rogue: Node3D, metres: float, speed: float) -> void:
	game.player.reset_to(_floor(rogue.global_position.x, rogue.global_position.z - metres, 1.05), Vector3(0.0, 0.0, speed))


func _boilers() -> Array:
	return get_nodes_in_group(NearLens.STANDS).filter(func(node): return node is MeshInstance3D and not node.is_queued_for_deletion() \
		and node.mesh != null and node.mesh.get_surface_count() > 0 and node.mesh.surface_get_name(0) == "rogue_boiler")


# Looks at the boiler from `metres` beyond it, the ball on the near side of it.
func _look(near_lens: NearLens, boiler: Node3D, ball: Vector3, metres: float) -> bool:
	var away := boiler.global_position - ball
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.BACK
	lens.global_position = boiler.global_position + away * metres + Vector3.UP * 0.4
	lens.look_at(ball, Vector3.UP)
	near_lens.step([], lens, ball, 0.5, [boiler])
	return near_lens.hides(boiler)


func _clear_boilers() -> void:
	for boiler in _boilers():
		boiler.free()


func _boiler_in_flight(hz: int) -> void:
	_clear_boilers()
	var rogue := _crane()
	_ball(rogue, 22.0, 0.0)
	rogue.begin_act(rogue.Act.LIFT)
	var found := _boilers()
	_check(found.size() == 1, "%d Hz: with nobody to lift it takes its boiler up" % hz)
	if found.size() != 1:
		rogue.free()
		return
	var boiler: MeshInstance3D = found[0]
	var paint := boiler.material_override as ShaderMaterial
	_check(not boiler.top_level and paint != null and EnemyModelKit.uses_sightline(paint.shader), "%d Hz: it wears the paint that opens round the ball and draws its ink line" % hz)
	var colors: PackedColorArray = boiler.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_check(not colors.is_empty() and not Array(colors).any(func(c): return c.r > 0.5 and c.g < c.r * 0.6), "%d Hz: nothing on it is red" % hz)
	var near_lens := NearLens.new()
	var lowest := INF
	var seconds := 0.0
	var ring_seen := true
	while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
		var mark: Node3D = rogue.telegraph()
		if mark != null:
			ring_seen = ring_seen and mark.is_visible_in_tree()
			# The ball stays where the boiler comes down.
			game.player.reset_to(_floor(mark.center.x, mark.center.z, 1.05), Vector3.ZERO)
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
		if rogue.act == rogue.Act.THROW and is_instance_valid(boiler):
			var base: float = boiler.global_position.y - boiler.mesh.get_aabb().size.y * 0.5
			lowest = minf(lowest, base - game.ctx.terrain.height(boiler.global_position.x, boiler.global_position.z))
			if seconds > 0.0 and boiler.global_position.distance_to(game.player.ball_position()) < 2.5:
				var gone := _look(near_lens, boiler, game.player.ball_position(), 3.0)
				_check(gone, "%d Hz: coming down on the ball, it goes from before the lens" % hz)
				_check(mark == null or mark.is_visible_in_tree(), "%d Hz: and its red mark stays" % hz)
				break
	_check(ring_seen, "%d Hz: the mark on the ground is up all the way" % hz)
	_check(lowest > -0.4, "%d Hz: carried down, it does not sink into the floor (%.2f m)" % [hz, lowest])
	rogue.free()
	near_lens.clear()


func _boiler_lying(hz: int) -> void:
	_clear_boilers()
	var rogue := _crane()
	_ball(rogue, 22.0, 0.0)
	rogue.begin_act(rogue.Act.LIFT)
	var seconds := 0.0
	while rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] and seconds < 6.0:
		rogue.step_sim(1.0 / hz)
		seconds += 1.0 / hz
	rogue.free()
	for _i in hz * 3:
		await physics_frame
	var found := _boilers()
	_check(found.size() == 1, "%d Hz: thrown, one boiler lies there (%d)" % [hz, found.size()])
	if found.size() != 1:
		return
	var boiler: MeshInstance3D = found[0]
	var floor_y: float = game.ctx.terrain.height(boiler.global_position.x, boiler.global_position.z)
	var base: float = boiler.global_position.y - boiler.mesh.get_aabb().size.y * 0.5 - floor_y
	_check(boiler.global_basis.y.dot(Vector3.UP) > 0.99 and absf(base) < 0.3, "%d Hz: it stands on its base (%.2f m off the floor)" % [hz, base])
	var beside := Vector2(boiler.global_position.x + 0.6, boiler.global_position.z)
	var ball := _floor(beside.x, beside.y, 1.0)
	var near_lens := NearLens.new()
	_check(_look(near_lens, boiler, ball, 3.0), "%d Hz: lying, with the ball beside it, it goes from before the lens" % hz)
	_check(not _look(near_lens, boiler, ball, 12.0), "%d Hz: and is drawn again from further off" % hz)
	near_lens.clear()
	boiler.free()
