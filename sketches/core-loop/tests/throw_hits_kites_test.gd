extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/combat.gd _pin_step

# A throw hits what it goes for, and it goes for a kite drone as for any other machine. The kite hovers 6 m above the
# ball, and 11 m above it at a thermal.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")


func _suite() -> String:
	return "throw_hits_kites_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	TornTools.on = false
	MusicBeat.heard = func() -> Vector2: return Vector2(0.0, BEAT_S)
	_game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: _hit.append(victim.get_instance_id()))
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	Engine.physics_ticks_per_second = 60
	for weak: bool in [false, true]:
		_weak = weak
		for above: float in [6.0, 11.0]:
			var hit := await _at_a_kite(above)
			_t.check("%s thrown at a kite %.0f m above the ball hits it" % ["a wreck" if weak else "a machine", above], hit and _threw == [true], "threw %s, hit %s" % [_threw, hit])
	# The engine aborts as it closes if this is still set.
	MusicBeat.heard = Callable()


func _at_a_kite(above: float) -> bool:
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	if _weak:
		first.hp = 5.0
	for i in 2:
		await physics_frame
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var met := -1
	var kite := 0
	var due := int(WAIT_S * 60)
	for i in 180:
		await physics_frame
		if met < 0:
			if not is_instance_valid(first) or first.is_dead() or first.hp < first.max_hp:
				met = i
				if is_instance_valid(first):
					first.set_physics_process(true)
				_hit.clear()
				_threw.clear()
			continue
		if i == met + due:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(-30.0))
			var rings: Object = _game.combat.machine_throw.ringing
			var from: Vector3 = rings.at() if rings != null else _game.player.ball_position() + Vector3.BACK * 4.0
			var hovers := from + way * 8.0
			hovers.y = _game.player.ball_position().y + above
			var drone: Node3D = _game.ctx.spawner.spawn_enemy("kite_drone", hovers)
			drone.set_physics_process(false)
			drone.global_position = hovers
			kite = drone.get_instance_id()
			_game.camera.snap((hovers - _game.player.ball_position()).slide(Vector3.UP))
		if i == met + due + 1:
			_source.press = {"fire_pressed": true}
		if i > met + due + 72:
			break
	return kite in _hit
