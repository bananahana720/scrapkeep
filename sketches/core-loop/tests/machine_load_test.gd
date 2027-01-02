extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd _joins _throw _drop

# More than one machine for one throw. The ball rams three in a row and carries them all: one before it and one on each
# side. On the beat they all fly, off the beat only the first. With each one more the ring is shorter, and there is always
# a beat left in it. The ball rolls on as if it carried nothing.
# PLANT --plant-one -> [the ball carries three]: the dial beat.load stands at 1
const TOLD: Array[int] = [2, 3]


func _suite() -> String:
	return "machine_load_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	TornTools.on = false
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	ChallengeDials.set_overrides({"beat.load": 1.0 if T.plant_active("--plant-one") else 3.0}, true)
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for weak: bool in [false, true]:
			_weak = weak
			var label := "%d Hz, %s: " % [hz, "wrecks" if weak else "machines"]
			var idle := await _loads(hz, 0.0, false)
			_t.check(label + "the ball carries three", idle.most == 3, "%d" % idle.most)
			_t.check(label + "and says so once for each", idle.told == TOLD, str(idle.told))
			_t.check(label + "each one leaves less time", idle.lasts.size() == 3 and idle.lasts[0] > idle.lasts[1] and idle.lasts[1] >= idle.lasts[2], str(idle.lasts))
			_t.check(label + "but a beat is always in it", idle.lasts.all(func(left: float) -> bool: return left >= 1.2 / 3.0), str(idle.lasts))
			_t.check(label + "they ride apart, and none behind the ball", idle.apart > 1.5 and idle.behind == 0, "%.1f m, %d steps behind" % [idle.apart, idle.behind])
			_t.check(label + "without a press all are let go", idle.threw.is_empty() and idle.left == 0, "%s, %d left" % [idle.threw, idle.left])
			var beat := await _loads(hz, 0.0, true)
			_t.check(label + "on the beat all three fly", beat.threw == [true, true, true], str(beat.threw))
			_t.check(label + "the throw does not touch the ball", beat.going.distance_to(idle.going) < 0.6, "%s and %s" % [beat.going, idle.going])
			var off := await _loads(hz, BEAT_S * 0.5, true)
			_t.check(label + "off the beat only the first flies", off.threw == [false] and off.left == 0, "%s, %d left" % [off.threw, off.left])
	MusicBeat.heard = Callable()


func _loads(hz: int, since: float, press: bool) -> Dictionary:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var row: Array[Node3D] = []
	for n in 3:
		var one := _still(spot + Vector3(0.3 * n, 0.0, 9.0 + 7.0 * n))
		one.hp = 5.0 if _weak else 1000.0
		one.max_hp = maxf(one.max_hp, one.hp)
		row.append(one)
	for i in 2:
		await physics_frame
	_since_beat = since
	_threw.clear()
	var throws: RefCounted = _game.combat.machine_throw
	var out := {"most": 0, "told": [] as Array[int], "lasts": [] as Array[float], "apart": INF, "behind": 0, "going": Vector3.ZERO, "left": -1, "threw": []}
	var told := func(_e: Node3D, count: int) -> void: out.told.append(count)
	_game.events.machine_loaded.connect(told)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var full := -1
	for i in 4 * hz:
		await physics_frame
		for one: Variant in row:
			if is_instance_valid(one) and one.hp < one.max_hp and not _weak:
				one.set_physics_process(true)
		var has: Array = [0, 1, 2].map(func(n: int) -> RefCounted: return throws.carried(n)).filter(func(r: RefCounted) -> bool: return r != null)
		if has.size() > out.most:
			out.most = has.size()
			out.lasts.append(has[0].left)
		if has.size() == 3 and full < 0:
			full = i
		if full < 0:
			continue
		if i >= full + int(0.25 * hz) and has.size() == 3:
			for n in 3:
				out.apart = minf(out.apart, (has[n].at() as Vector3).distance_to(has[(n + 1) % 3].at()))
				out.behind += int(has[n].at().z < _game.player.ball_position().z)
		if i == full + int(0.3 * hz) - 1:
			# Aside, or the ball would ram the thrown one again.
			_game.camera.snap(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0)))
		if press and i == full + int(0.3 * hz):
			_source.press = {"fire_pressed": true}
		if i == full + int(0.4 * hz):
			out.going = _game.player.state.velocity
		if i > full + int(1.5 * hz):
			out.left = has.size()
			break
	_game.events.machine_loaded.disconnect(told)
	out.threw = _threw.duplicate()
	return out
