extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/combat.gd _pin_step

# A throw hits what it goes for, and it goes for a kite drone as for any other machine. The kite hovers 6 m above the
# ball, and 11 m above it at a thermal. Nor does a throw from a jump pass over the machine on the ground that it goes for.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")

const JUMP_M := 12.0

var _jumps := false
var _below := 0.0


func _suite() -> String:
	return "throw_hits_its_goal_test"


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
			var hit := await _throw_at(above)
			_t.check("%s thrown at a kite %.0f m above the ball hits it" % ["a wreck" if weak else "a machine", above], hit and _threw == [true], "threw %s, hit %s" % [_threw, hit])
	_weak = false
	_jumps = true
	var down := await _throw_at(0.0)
	_t.check("a machine thrown from a jump hits the one on the ground", down and _threw == [true] and _below > 6.0, "%.1f m below, threw %s, hit %s" % [_below, _threw, down])
	# The engine aborts as it closes if this is still set.
	MusicBeat.heard = Callable()


func _throw_at(above: float) -> bool:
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
	var goal := 0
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
		if i == met + 3 and _jumps:
			_game.player.reset_to(_game.player.ball_position() + Vector3.UP * JUMP_M, Vector3(0.0, 4.0, RAM_MPS))
		if i == met + due:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(-30.0))
			var rings: Object = _game.combat.machine_throw.ringing
			var from: Vector3 = rings.at() if rings != null else _game.player.ball_position() + Vector3.BACK * 4.0
			var hovers := from + way * 8.0
			hovers.y = _game.player.ball_position().y + above
			var foe: Node3D
			if _jumps:
				foe = _still(hovers)
				_below = from.y - foe.global_position.y
			else:
				foe = _game.ctx.spawner.spawn_enemy("kite_drone", hovers)
				foe.set_physics_process(false)
				foe.global_position = hovers
			goal = foe.get_instance_id()
			_game.camera.snap((hovers - _game.player.ball_position()).slide(Vector3.UP))
		if i == met + due + 1:
			_source.press = {"fire_pressed": true}
		if i > met + due + 72:
			break
	return goal in _hit
