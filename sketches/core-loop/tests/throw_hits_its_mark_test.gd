extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd quiet_the_gun leads _will_be
# guards: src/combat/machine_throw.gd _nearest_to
# guards: src/movement/player_ball.gd hold_fire

# A throw gets where it is meant to go. The gun is quiet for the press that throws, so a weak machine is there for the throw.
# A machine that walks is led. A machine behind a wall is not chosen. Each is played with its dial at 1 and at 0.
# PLANT --plant-loud -> [the throw hits the weak machine, not the shot of the same press]: the dial beat.throw_alone stands at 0
# PLANT --plant-no-lead -> [a machine that walks aside is hit]: the dial beat.leads stands at 0

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const AIM_M := 16.0
# A machine that lives slows as it flies: one that walks is set near enough for both kinds to get there.
const WALKER_M := 12.0
const WALKS_MPS := 10.0
const OFF_LINE := deg_to_rad(8.0)

var _way := Vector3.ZERO


func _suite() -> String:
	return "throw_hits_its_mark_test"


func _all() -> void:
	_listen()
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, way: Vector3, _b: bool) -> void: _way = way.slide(Vector3.UP))
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for weak: bool in [true, false]:
			var label := "%d Hz, thrown as %s: " % [hz, "a wreck" if weak else "a machine"]
			_dials(true, true)
			var alone := await _weak_mark(hz, weak)
			_t.check(label + "the throw hits the weak machine, not the shot of the same press", alone.hit, str(alone))
			_t.check(label + "and the gun fires again after it", alone.fires_again, str(alone))
			# A machine that lives rides before the ball and takes the shot itself, so only a wreck shows this side.
			if weak:
				_dials(false, true)
				var loud := await _weak_mark(hz, weak)
				_t.check(label + "with the gun let loose the throw misses it", not loud.hit, str(loud))
			_dials(true, true)
			_t.check(label + "a machine that walks aside is hit", await _walker(hz, weak))
			_dials(true, false)
			_t.check(label + "without the lead it is missed", not await _walker(hz, weak))
			_dials(true, true)
			var open := await _walled_mark(hz, weak)
			_t.check(label + "the open machine is chosen, not the one behind a wall", open < 2.0, "%.1f degrees off it" % open)
			_dials(true, false)
			var shut := await _walled_mark(hz, weak)
			_t.check(label + "without the dial it goes for the one behind the wall", shut > 5.0 and shut < 90.0, "%.1f degrees off the open one" % shut)
	ChallengeDials.set_overrides({"beat.answer": 1.0, "beat.throw_alone": 1.0, "beat.leads": 1.0}, true)
	# The engine aborts as it closes if this is still set.
	MusicBeat.heard = Callable()


func _dials(alone: bool, leads: bool) -> void:
	ChallengeDials.set_overrides({"beat.answer": 1.0,
		"beat.throw_alone": 1.0 if alone and not T.plant_active("--plant-loud") else 0.0,
		"beat.leads": 1.0 if leads and not T.plant_active("--plant-no-lead") else 0.0}, true)


func _sturdy_at(at: Vector3) -> Node3D:
	var enemy := _still(at)
	enemy.max_hp = 1000.0
	enemy.hp = 1000.0
	return enemy


# Off the beat, so that the throw stops in the first machine it meets.
func _ready_to_throw(hz: int, weak: bool) -> Vector3:
	_since_beat = BEAT_S * 0.5
	return await _rings_at(hz, weak)


func _flies(hz: int, seconds: float) -> void:
	for i in int(seconds * hz):
		await physics_frame


func _weak_mark(hz: int, weak: bool) -> Dictionary:
	await _ready_to_throw(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(20.0))
	var mark := _still(_game.player.ball_position() + way * AIM_M)
	mark.hp = 5.0
	var id := mark.get_instance_id()
	await _press(way)
	await _flies(hz, 1.2)
	var out := {"hit": id in _hit, "threw": _threw.size(), "fires_again": false}
	_clear_away()
	var on := (_game.player.state.velocity as Vector3).slide(Vector3.UP).normalized()
	var next := _sturdy_at(_game.player.ball_position() + on * AIM_M)
	await _press(next.global_position - _game.player.ball_position())
	await _flies(hz, 0.6)
	out.fires_again = next.hp < next.max_hp
	return out


func _walker(hz: int, weak: bool) -> bool:
	var from := await _ready_to_throw(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(20.0))
	var mark := _sturdy_at(_game.player.ball_position() + way * WALKER_M)
	var id := mark.get_instance_id()
	var aside := (mark.global_position - from).slide(Vector3.UP).normalized().rotated(Vector3.UP, PI * 0.5)
	mark.velocity = aside * WALKS_MPS
	await _press(mark.global_position - _game.player.ball_position())
	for i in int(1.2 * hz):
		await physics_frame
		if id in _hit:
			break
		var at: Vector3 = mark.global_position + aside * (WALKS_MPS / hz)
		_stand(mark, at.x, at.z)
	return id in _hit


# The one behind the wall stands right on the line of sight, the open one a little off it and farther.
# Returns how many degrees the throw leaves off the open one.
func _walled_mark(hz: int, weak: bool) -> float:
	var from := await _ready_to_throw(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(20.0))
	var ball: Vector3 = _game.player.ball_position()
	var hidden := _sturdy_at(ball + way * AIM_M)
	var open := _sturdy_at(ball + way.rotated(Vector3.UP, -OFF_LINE) * (AIM_M + 6.0))
	var flies := (hidden.global_position - from).slide(Vector3.UP).normalized()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 12.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	_game.ctx.root.add_child(wall)
	wall.global_position = hidden.global_position - flies * 2.0
	wall.look_at(wall.global_position + flies)
	_walls.append(wall)
	await _press(hidden.global_position - ball)
	var to := (open.global_position - (_game.combat.machine_throw.ringing.at() as Vector3)).slide(Vector3.UP)
	_way = Vector3.ZERO
	await _flies(hz, 0.1)
	_tear_down()
	return rad_to_deg(_way.angle_to(to)) if _way != Vector3.ZERO else INF
