extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd step
# guards: src/combat/machine_throw.gd _throw

# Ram, then answer. The first press after a ram throws the rammed machine where the player looks. On the beat it goes
# through several machines and wrecks them, off the beat it stops in the first. Held fire throws nothing, and the ball
# keeps the speed that it has without the throw.
# PLANT --plant-off -> [a press after a ram throws the machine]: the dial beat.answer stands at 0
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
const Hands := preload("res://src/movement/intent.gd")
const MusicBeat := preload("res://src/core/music_beat.gd")
const RAM_MPS := 24.0
const BEAT_S := 0.4
const WAIT_S := 0.3
const ROW_M := 4.0

var _source := Hands.Scripted.new()
var _since_beat := 0.0
var _hit: Array[int] = []
var _threw: Array[bool] = []


func _suite() -> String:
	return "machine_throw_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	ChallengeDials.set_overrides({"beat.answer": 0.0 if T.plant_active("--plant-off") else 1.0}, true)
	_game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: _hit.append(victim.get_instance_id()))
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for side: float in [-30.0, 40.0]:
			var label := "%d Hz, %.0f degrees aside: " % [hz, side]
			var idle := await _play(hz, side, 0.0, "")
			_t.check(label + "without a press nothing is thrown", idle.threw.is_empty())
			var held := await _play(hz, side, 0.0, "held")
			_t.check(label + "held fire throws nothing", held.threw.is_empty(), str(held.threw))
			var beat := await _play(hz, side, 0.0, "press")
			_t.check(label + "a press after a ram throws the machine", beat.threw == [true], str(beat.threw))
			_t.check(label + "on the beat it goes through several and wrecks", beat.row >= 2 and beat.wrecked >= 1, "%d met, %d wrecked" % [beat.row, beat.wrecked])
			_t.check(label + "the throw does not touch the ball", beat.going.distance_to(idle.going) < 0.6, "%s and %s" % [beat.going, idle.going])
			var off := await _play(hz, side, BEAT_S * 0.5, "press")
			_t.check(label + "off the beat it is thrown too", off.threw == [false], str(off.threw))
			_t.check(label + "and stops in the first machine", off.row >= 1 and off.first and off.wrecked < beat.wrecked, "%d met, %d wrecked" % [off.row, off.wrecked])
	_window()


func _still(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	_stand(enemy, at.x, at.z)
	return enemy


# The row stands beside the ball's own way, or the ball would ram it too. One ram at a machine 9 m off, and one press WAIT_S later at a row of three.
func _play(hz: int, side: float, since: float, does: String) -> Dictionary:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	for i in 2:
		await physics_frame
	_since_beat = since
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var met := -1
	var ids: Array[int] = []
	var going := Vector3.ZERO
	var due := int(WAIT_S * hz)
	for i in 3 * hz:
		await physics_frame
		if met < 0:
			if not is_instance_valid(first) or first.is_dead() or first.hp < first.max_hp:
				met = i
				if is_instance_valid(first):
					first.set_physics_process(true)
				_hit.clear()
				_threw.clear()
				if does == "held":
					_source.hold = {"fire_held": true}
			continue
		if i == met + due:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(side))
			var rings: Object = _game.combat.machine_throw.ringing
			var from: Vector3 = rings.at() if rings != null else _game.player.ball_position() + Vector3.BACK * 4.0
			for n in 3:
				ids.append(_still(from + way * (6.0 + ROW_M * n)).get_instance_id())
			_game.camera.snap((instance_from_id(ids[0]).global_position - _game.player.ball_position()).slide(Vector3.UP))
		if i == met + due + 1 and does == "press":
			_source.press = {"fire_pressed": true}
		if i == met + due + int(0.2 * hz):
			going = _game.player.state.velocity
		if i > met + due + int(1.2 * hz):
			break
	_source.hold = {}
	var struck := ids.filter(func(id: int) -> bool: return id in _hit)
	return {"threw": _threw.duplicate(), "row": struck.size(), "first": not ids.is_empty() and ids[0] in struck, "going": going,
		"wrecked": struck.filter(func(id: int) -> bool: return not is_instance_id_valid(id) or instance_from_id(id).is_dead()).size()}


func _window() -> void:
	for since: float in [0.0, 0.05, BEAT_S - 0.05]:
		_since_beat = since
		_t.check("%.2f s after a beat of %.1f s is on it" % [since, BEAT_S], MusicBeat.on_time())
	for since: float in [0.09, 0.2, BEAT_S - 0.09]:
		_since_beat = since
		_t.check("%.2f s after a beat is not" % since, not MusicBeat.on_time())
	_since_beat = 0.1
	var ends := MusicBeat.past_a_beat(1.2)
	_t.check("the ring ends just after a beat", ends >= 1.2 and absf(fposmod(_since_beat + ends, BEAT_S) - MusicBeat.window()) < 0.001, "%.2f s" % ends)
	MusicBeat.heard = Callable()
	_t.check("without music no press is on the beat", not MusicBeat.on_time())


func _rates() -> Array:
	return rates if "--hz" in " ".join(OS.get_cmdline_user_args()) else [60, 120]
