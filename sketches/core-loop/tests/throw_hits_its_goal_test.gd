extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/combat.gd _pin_step
# guards: src/combat/tarn_claw.gd _launch_seized

# A throw hits what it goes for, and it goes for a kite drone as for any other machine. The kite hovers 6 m above the
# ball, and 11 m above it at a thermal. Nor does a throw from a jump pass over the machine on the ground that it goes for,
# nor one that Tarn's claw throws, nor one that a throw sends on. At 60, 90 and 120 Hz, on the beat and off it.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")

const ClassDef := preload("res://src/core/class_def.gd")
const JUMP_M := 12.0
# So far aside that the thrown one does not reach it, and well within the 20 degrees in which one that is sent on looks.
const NEXT_M := 15.5
const NEXT := deg_to_rad(14.0)

var _jumps := false
var _below := 0.0
var _sends := false
var _next: Node3D
var _first: Node3D
var _by_first := false


func _suite() -> String:
	return "throw_hits_its_goal_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	TornTools.on = false
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	_game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: _hit.append(victim.get_instance_id()))
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for on_beat: bool in [true, false]:
			_since_beat = 0.0 if on_beat else BEAT_S * 0.5
			var label := "%d Hz, %s the beat: " % [hz, "on" if on_beat else "off"]
			for weak: bool in [false, true]:
				_weak = weak
				for above: float in [6.0, 11.0]:
					var hit := await _throw_at(above)
					_t.check(label + "%s thrown at a kite %.0f m above the ball hits it" % ["a wreck" if weak else "a machine", above], hit and _threw == [on_beat], "threw %s, hit %s" % [_threw, hit])
			_weak = false
			_jumps = true
			var down := await _throw_at(0.0)
			_jumps = false
			_t.check(label + "a machine thrown from a jump hits the one on the ground", down and _threw == [on_beat] and _below > 6.0, "%.1f m below, threw %s, hit %s" % [_below, _threw, down])
		_since_beat = 0.0
		await _sends_down(hz)
	await _claw_throws()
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
	var due := int(WAIT_S * Engine.physics_ticks_per_second)
	for i in 3 * Engine.physics_ticks_per_second:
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
			if _sends:
				foe = _still(hovers)
				foe.global_position = hovers
			elif _jumps:
				foe = _still(hovers)
				_below = from.y - foe.global_position.y
			else:
				foe = _game.ctx.spawner.spawn_enemy("kite_drone", hovers)
				foe.set_physics_process(false)
				foe.global_position = hovers
			goal = foe.get_instance_id()
			if _sends:
				# It hangs there until it is hit, then it flies by itself.
				foe.max_hp = 1000.0
				foe.hp = 1000.0
				_first = foe
				_next = _still(hovers + way.rotated(Vector3.UP, NEXT) * NEXT_M)
				_next.max_hp = 1000.0
				_next.hp = 1000.0
				_below = foe.global_position.y - _next.global_position.y
			_game.camera.snap((hovers - _game.player.ball_position()).slide(Vector3.UP))
		if i == met + due + 1:
			_source.press = {"fire_pressed": true}
		if i > met + due + int(1.2 * Engine.physics_ticks_per_second):
			break
	return goal in _hit



# A throw on the beat sends the machine that it hits on into another one. Here that stands so far below that only a throw
# still hits it, and nothing that was merely flung.
func _sends_down(hz: int) -> void:
	var throws: Object = _game.combat.machine_throw
	throws.fly_on = func() -> int: return 1
	throws.take_fly_on = func() -> int: return 1
	_by_first = false
	var flies := func(victim: Node3D, _damage: float) -> void:
		if victim == _first:
			victim.set_physics_process(true)
		elif victim == _next:
			# The one that was thrown comes by as well. Only the one that it sent on counts.
			_by_first = _by_first or (_first.global_position - victim.global_position).slide(Vector3.UP).length() < 3.5
	_game.events.enemy_pinned.connect(flies)
	_sends = true
	var hit := await _throw_at(20.0)
	_sends = false
	_game.events.enemy_pinned.disconnect(flies)
	throws.fly_on = func() -> int: return 0
	throws.take_fly_on = func() -> int: return 0
	_t.check("%d Hz, one that is sent on from up there hits the next one on the ground" % hz, hit and _below > 21.0 and _by_first, "%.1f m below, first %s, next %s" % [_below, hit, _by_first])


# The claw has its own throw: it seizes a machine, and with the first turn of Tarn a press throws it.
func _claw_throws() -> void:
	var def: Resource = ClassDef.by_id("tarn")
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.player.tree.reset("tarn")
	_game.player.tree.restore_turns(["turn_t_carry"])
	_clear_away()
	var ball := _spot("open") + Vector3.UP * JUMP_M
	_game.player.reset_to(ball, Vector3(0.0, 6.0, RAM_MPS))
	_game.camera.snap(Vector3.BACK)
	var held := _still(_spot("open") + Vector3(0.0, 0.0, 4.0))
	held.global_position = ball + Vector3(0.0, 0.0, 4.0)
	held.set_physics_process(true)
	var claw: Object = _game.combat.get_node("TarnClaw")
	held.max_hp = 1000.0
	held.hp = 1000.0
	claw.try_seize([held])
	await physics_frame
	await physics_frame
	var goal := _still(_spot("open") + Vector3(0.0, 0.0, 14.0))
	goal.max_hp = 1000.0
	goal.hp = 1000.0
	_hit.clear()
	_source.press = {"fire_pressed": true, "fire_held": true}
	var below := 0.0
	var threw := false
	for i in 40:
		await physics_frame
		threw = threw or not claw.clamp_hurls.is_empty()
		if is_instance_valid(held) and goal.get_instance_id() not in _hit:
			below = held.global_position.y - goal.global_position.y
	_t.check("a machine that the claw throws from a jump hits the one on the ground", threw and below > 6.0 and goal.get_instance_id() in _hit, "threw %s, %.1f m below, hit %s" % [threw, below, goal.get_instance_id() in _hit])
