extends "res://tests/rivet_full_cut_late_test.gd"  # old map: none, it sets the table to park itself

# In a player's game nobody waits for the workers of a Full Cut. When they are late, the cut lands CUT_LATEST ticks
# after the blow on whoever stands in it with nothing between, once, and its scar follows when they are done.



func _initialize() -> void:
	_t = T.new("rivet_cut_bound_test")
	_expected_checks = 17
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
func _run() -> void:
	await _boot()
	var at: Vector3 = _player.ball_position()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 30.0, 30.0)
	collision.shape = box
	wall.add_child(collision)
	_game.add_child(wall)
	wall.global_position = at + Vector3.RIGHT * 9.0
	# The first cut here reads the shapes of the ground, on workers of its own.
	_kit.full_cut(at, Vector3.LEFT, 1.0)
	_kit.full_cut(at, Vector3.RIGHT, 1.0)
	await _fresh()
	_kit.cut_ticks = Kit.CUT_TICKS
	_kit.cuts_wait = false
	var open: Node3D = await _stand()
	var hidden := _enemy("chaser", 14.0)
	hidden.set_physics_process(false)
	await physics_frame

	var gate := Semaphore.new()
	var held: Array[int] = []
	# Only the places for work that is not urgent, which is what the cells are.
	for _i: int in OS.get_processor_count():
		held.append(WorkerThreadPool.add_task(gate.wait, false))
	at = _player.ball_position()
	var blow := Engine.get_physics_frames()
	_kit.full_cut(at, Vector3.RIGHT, 1.0)
	_kit.step_cuts(blow + Kit.CUT_LATEST - 1)
	_t.check("the game goes on while the workers are late", _kit.cuts_due.size() == 1 and _hits(open).is_empty())
	_kit.step_cuts(blow + Kit.CUT_LATEST)
	_t.eq("at the latest tick it lands on who stands in the open", _hits(open).size(), 1)
	_t.check("not on who stands behind the wall", _hits(hidden).is_empty())
	_t.check("its scar waits for the workers", _kit.cuts_due.size() == 1 and not _kit.blade.shapes.has("rivet_scar"))
	for _i: int in held.size():
		gate.post()
	for task: int in held:
		WorkerThreadPool.wait_for_task_completion(task)
	for _i: int in 300:
		if _kit.cuts_due.is_empty():
			break
		await physics_frame
		_kit.step_cuts(blow + Kit.CUT_LATEST + 1)
	_t.check("then it is drawn", _kit.cuts_due.is_empty() and _kit.blade.shapes.has("rivet_scar"))
	_t.eq("and hits nobody twice", _hits(open).size(), 1)
	_t.check("nor whom the wall covers", _hits(hidden).is_empty())
	await _late_landing()
	await _landing_on_rough_ground()
	_finish()


# The same for the landing of an ultimate that needs more than its own step to be carved.
func _late_landing() -> void:
	await _fresh()
	var open: Node3D = await _stand()
	var hidden := _enemy("chaser", 14.0)
	hidden.set_physics_process(false)
	await physics_frame
	var gate := Semaphore.new()
	var held: Array[int] = []
	for _i: int in OS.get_processor_count():
		held.append(WorkerThreadPool.add_task(gate.wait, false))
	_piece("foundry_cutter", Vector3.RIGHT)
	_kit.late_work = 1
	var landed := Engine.get_physics_frames()
	_kit.landing("foundry_cutter", _player.ball_position(), 1.0, 1.0)
	_kit.late_work = Kit.LATE_WORK
	_kit.step_breaches(landed + Kit.CUT_LATEST - 1)
	_t.check("a landing: the game goes on while the workers are late", _kit.breaches_due.size() == 1 and _hits(open).is_empty())
	_kit.step_breaches(landed + Kit.CUT_LATEST)
	_t.eq("a landing: at the latest tick it lands on who stands in the open", _hits(open).size(), 1)
	_t.check("a landing: not on who stands behind the wall", _hits(hidden).is_empty())
	_t.check("a landing: its scar waits for the workers", _kit.breaches_due.size() == 1 and not _kit.blade.shapes.has("rivet_breach"))
	for _i: int in held.size():
		gate.post()
	for task: int in held:
		WorkerThreadPool.wait_for_task_completion(task)
	for _i: int in 300:
		if _kit.breaches_due.is_empty():
			break
		await physics_frame
		_kit.step_breaches(landed + Kit.CUT_LATEST + 1)
	_t.check("a landing: then it is drawn", _kit.breaches_due.is_empty() and _kit.blade.shapes.has("rivet_breach"))
	_t.eq("a landing: and hits nobody twice", _hits(open).size(), 1)
	_t.check("a landing: nor whom the wall covers", _hits(hidden).is_empty())


# An ultimate that flies to a spot lands on the ground itself, not at the ball's height. Late, it hits whom it would have hit.
func _landing_on_rough_ground() -> void:
	await _fresh()
	var slope := _plate(Vector3(0.0, 400.0, 0.0), 12.0, 0.6, 7304)
	((slope.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).backface_collision = true
	await physics_frame
	await physics_frame
	var at := _foot(Vector3(0.0, 400.0, 0.0))
	_player.reset_to(at + Vector3.UP)
	var machines: Array[Node3D] = []
	for spot: Vector2 in [Vector2(2.6, 0.0), Vector2(4.0, 1.4), Vector2(4.2, -1.4), Vector2(5.8, 0.3), Vector2(6.0, 2.4), Vector2(6.1, -2.4)]:
		var machine := _enemy("chaser", spot.x)
		machine.set_physics_process(false)
		machine.global_position = _foot(at + Vector3(spot.x, 0.0, spot.y)) + Vector3.UP * 0.7
		machines.append(machine)
	await physics_frame
	var count := func() -> Array: return machines.map(func(machine: Node3D) -> int: return _hits(machine).size())
	_kit.late_work = 1
	_kit.cuts_wait = true
	_piece("foundry_cutter", Vector3.RIGHT)
	_kit.landing("foundry_cutter", at, 1.0, 0.01)
	_kit.step_breaches(Engine.get_physics_frames() + Kit.LATE_TICKS)
	var in_time: Array = count.call()
	_t.check("rough ground: in time it hits those that stand on it", _kit.breaches_due.is_empty() and in_time.count(0) <= 1, str(in_time))
	_kit.cuts_wait = false
	var gate := Semaphore.new()
	var held: Array[int] = []
	for _i: int in OS.get_processor_count():
		held.append(WorkerThreadPool.add_task(gate.wait, false))
	_piece("foundry_cutter", Vector3.RIGHT)
	_kit.landing("foundry_cutter", at, 1.0, 0.01)
	_kit.step_breaches(Engine.get_physics_frames() + Kit.CUT_LATEST)
	var both: Array = count.call()
	var late: Array = range(both.size()).map(func(i: int) -> int: return both[i] - in_time[i])
	_t.eq("rough ground: late it hits the same", late, in_time)
	for _i: int in held.size():
		gate.post()
	for task: int in held:
		WorkerThreadPool.wait_for_task_completion(task)
	_kit.late_work = Kit.LATE_WORK
	slope.queue_free()


func _foot(under: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(under + Vector3.UP * 20.0, under + Vector3.DOWN * 20.0, 1)
	return root.world_3d.direct_space_state.intersect_ray(ray)["position"]
