extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd _joins _throw _drop

# More than one machine for one throw. The ball rams three in a row and carries them all: one before it and one on each
# side. On the beat they all fly, off the beat only the first. With each one more the ring is shorter, and there is always
# a beat left in it. The ball rolls on as if it carried nothing.
# PLANT --plant-one -> [the ball carries three]: the dial beat.load stands at 1
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "integer_division")
const TOLD: Array[int] = [2, 3]


# How many it rams before it throws at the brute, or 0 for the three without one.
var _count := 0
var _brute: Node3D
var _brute_full := 0.0
var _hammers := false
# The brute outlives the throw, so nothing rolls back over the ones that were thrown.
var _outlives := false
# How long a throw is on its way. After that they tumble and may bump.
var _flies_s := 0.6
# As the dial beat.load stands.
var _room := 3


func _suite() -> String:
	return "machine_load_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	TornTools.on = false
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	ChallengeDials.set_overrides({"beat.load": 1.0 if T.plant_active("--plant-one") else 3.0}, true)
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	var usual: Callable = _game.combat.machine_throw.style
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
			_t.check(label + "each wears its mark", idle.marks == 3, "%d marks" % idle.marks)
			_t.check(label + "without a press all are let go", idle.threw.is_empty() and idle.left == 0, "%s, %d left" % [idle.threw, idle.left])
			var beat := await _loads(hz, 0.0, true)
			_t.check(label + "on the beat all three fly", beat.threw == [true, true, true], str(beat.threw))
			_t.check(label + "and none hits another of the same throw", beat.mates_hit == 0, "%d times" % beat.mates_hit)
			_t.check(label + "the throw does not touch the ball", beat.going.distance_to(idle.going) < 0.6, "%s and %s" % [beat.going, idle.going])
			var off := await _loads(hz, BEAT_S * 0.5, true)
			_t.check(label + "off the beat only the first flies", off.threw == [false] and off.left == 0, "%s, %d left" % [off.threw, off.left])
		_weak = false
		var one := await _at_a_brute(hz, 1)
		var three := await _at_a_brute(hz, 3)
		_t.check("%d Hz: one machine on the beat does not end a brute" % hz, one.threw == [true] and not one.ends, str(one))
		_t.check("%d Hz: three do" % hz, three.threw == [true, true, true] and three.ends, str(three))
		_t.check("%d Hz: and go through each other to it" % hz, three.mates_hit == 0, "%d times" % three.mates_hit)
		_outlives = true
		for style: String in ["", "lobs", "skips"]:
			_game.combat.machine_throw.style = func() -> String: return style
			_flies_s = 1.2 if style == "lobs" else 0.6
			var mates := await _at_a_brute(hz, 3)
			_t.check("%d Hz: nor do they hit each other at one that stands, style '%s'" % [hz, style], mates.threw == [true, true, true] and mates.hp < mates.full and mates.mates_hit == 0, str(mates))
		_outlives = false
		_flies_s = 0.6
		_game.combat.machine_throw.style = usual
		await _hammered(hz)
		await _holds_one(hz)
		await _too_far(hz)
		for far: float in [7.0, 17.0, 25.0]:
			var has := await _breaks_near(hz, far)
			_t.check("%d Hz: a machine that a blow breaks %.0f m ahead %s" % [hz, far, "joins" if far < 20.0 else "does not take the place of the first"],
				has == ([true, true] if far < 20.0 else [true, false]), str(has))
	MusicBeat.heard = Callable()


# Nobody hits every beat by hammering a key: a press counts only if none came right before it.
func _hammered(hz: int) -> void:
	_hammers = true
	var out := await _loads(hz, 0.0, true)
	_hammers = false
	_t.check("%d Hz: a hammered key does not find the beat" % hz, not out.threw.is_empty() and not true in out.threw, str(out.threw))


# With the dial at 1 the old rule stands: the last one rammed takes the place, and a hammered key finds beats.
func _holds_one(hz: int) -> void:
	_room = 1
	ChallengeDials.set_overrides({"beat.load": 1.0}, true)
	var beat := await _loads(hz, 0.0, true)
	_t.check("%d Hz, dial at 1: it carries one and throws it" % hz, beat.most == 1 and beat.told.is_empty() and beat.threw == [true], str([beat.most, beat.told, beat.threw]))
	_hammers = true
	var hammered := await _loads(hz, 0.0, true)
	_hammers = false
	_t.check("%d Hz, dial at 1: a hammered key finds the beat" % hz, true in hammered.threw, str(hammered.threw))
	_room = 3
	ChallengeDials.set_overrides({"beat.load": 3.0}, true)


# The ball carries one machine, and a blow ends another ahead. Whether it still has the first, and has the other too.
func _breaks_near(hz: int, far: float) -> Array:
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	first.hp = 5.0
	var id := first.get_instance_id()
	for i in 2:
		await physics_frame
	var throws: RefCounted = _game.combat.machine_throw
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	for i in hz:
		await physics_frame
		if throws.carries(id):
			break
	for i in int(0.3 * hz):
		await physics_frame
	var other := _still(_game.player.ball_position() + Vector3(0.0, 0.0, far))
	var other_id := other.get_instance_id()
	_game.combat.strike(other, "slam", 500.0)
	return [throws.carries(id), throws.carries(other_id)]


# One that is still far off on its way back cannot be thrown. Once it is near again, the same press throws it.
func _too_far(hz: int) -> void:
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var one := _still(spot + Vector3(0.0, 0.0, 9.0))
	one.hp = 1000.0
	one.max_hp = 1000.0
	for i in 2:
		await physics_frame
	var throws: RefCounted = _game.combat.machine_throw
	_since_beat = 0.0
	_threw.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	for i in hz:
		await physics_frame
		if throws.carries(one.get_instance_id()):
			break
	var had: bool = throws.carries(one.get_instance_id())
	var threw: Array[int] = []
	for away: float in [40.0, 4.0]:
		one.global_position = _game.player.ball_position() + Vector3(0.0, 0.0, away)
		_source.press = {"fire_pressed": true}
		for i in 3:
			await physics_frame
		threw.append(_threw.size())
	_t.check("%d Hz: a machine 40 m off is not thrown, a near one is" % hz, had and threw == [0, 1], str([had, threw]))


# The ball carries `count` machines and throws them on the beat at a brute ahead.
func _at_a_brute(hz: int, count: int) -> Dictionary:
	_count = count
	var out := await _loads(hz, 0.0, true)
	_count = 0
	return {"threw": out.threw, "mates_hit": out.mates_hit, "full": _brute_full, "ends": not is_instance_valid(_brute) or _brute.is_dead(), "hp": _brute.hp if is_instance_valid(_brute) else 0.0}


# How many of the carried machines wear a mark in the picture.
func _marks(has: Array) -> int:
	var worn := 0
	for mark: Node in _game.find_children("ThrowMark*", "MeshInstance3D", true, false):
		mark._process(0.0)
		var shows: float = mark.material_override.get_shader_parameter("shows")
		worn += int(mark.visible and shows > 0.5 and has.any(func(one: RefCounted) -> bool: return one.at().distance_to(mark.global_position) < 0.1))
	return worn


func _still_brute(at: Vector3) -> Node3D:
	var brute: Node3D = _game.ctx.spawner.spawn_enemy("plated_brute", at + Vector3(0.0, 30.0, 0.0))
	brute.velocity = Vector3.ZERO
	brute.set_physics_process(false)
	if _outlives:
		brute.max_hp = 9000.0
		brute.hp = 9000.0
	_brute_full = brute.hp
	_stand(brute, at.x, at.z)
	return brute


func _loads(hz: int, since: float, press: bool) -> Dictionary:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	var spot := _spot("open")
	var row: Array[Node3D] = []
	var wanted := _count if _count > 0 else 3
	for n in wanted:
		var one := _still(spot + Vector3(0.3 * n, 0.0, 9.0 + 7.0 * n))
		one.hp = 5.0 if _weak else 1000.0
		one.max_hp = maxf(one.max_hp, one.hp)
		row.append(one)
	for i in 2:
		await physics_frame
	_since_beat = since
	_threw.clear()
	var throws: RefCounted = _game.combat.machine_throw
	var out := {"most": 0, "told": [] as Array[int], "lasts": [] as Array[float], "apart": INF, "behind": 0, "going": Vector3.ZERO, "left": -1, "threw": [], "marks": 0, "mates_hit": 0}
	var told := func(_e: Node3D, count: int) -> void: out.told.append(count)
	_game.events.machine_loaded.connect(told)
	var flew_by := [0]
	# On their way: until one hits something else. What they break may well roll back over them.
	var on_way := [true]
	var hit := func(victim: Node3D, _damage: float) -> void:
		if not _threw.is_empty():
			on_way[0] = on_way[0] and (victim in row or _outlives) and Engine.get_physics_frames() < flew_by[0]
			out.mates_hit += int(on_way[0] and victim in row)
	_game.events.enemy_pinned.connect(hit)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, RAM_MPS))
	var full := -1
	for i in 4 * hz:
		await physics_frame
		if _hammers and i % maxi(1, hz / 10) == 0:
			_source.press = {"fire_pressed": true}
			full = maxi(full, i - hz)
		for one: Variant in row:
			if is_instance_valid(one) and one.hp < one.max_hp and not _weak:
				one.set_physics_process(true)
		var has: Array = [0, 1, 2].map(func(n: int) -> RefCounted: return throws.carried(n)).filter(func(r: RefCounted) -> bool: return r != null)
		if has.size() > out.most:
			out.most = has.size()
			out.lasts.append(has[0].left)
		if has.size() == mini(wanted, _room) and full < 0:
			full = i
		if full < 0:
			continue
		if i >= full + int(0.25 * hz) and has.size() == 3:
			out.marks = maxi(out.marks, _marks(has))
			for n in 3:
				out.apart = minf(out.apart, (has[n].at() as Vector3).distance_to(has[(n + 1) % 3].at()))
				out.behind += int(has[n].at().z < _game.player.ball_position().z)
		if i == full + int(0.3 * hz) - 1:
			# Aside, or the ball would ram the thrown one again.
			var aside := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
			_game.camera.snap(aside)
			if _count > 0:
				_brute = _still_brute(_game.player.ball_position() + aside * 13.0)
		if press and not _hammers and i == full + int(0.3 * hz):
			_source.press = {"fire_pressed": true}
			flew_by[0] = Engine.get_physics_frames() + int(_flies_s * hz)
		if i == full + int(0.4 * hz):
			out.going = _game.player.state.velocity
		if i > full + int(1.5 * hz):
			out.left = has.size()
			break
	_game.events.machine_loaded.disconnect(told)
	_game.events.enemy_pinned.disconnect(hit)
	out.threw = _threw.duplicate()
	return out
