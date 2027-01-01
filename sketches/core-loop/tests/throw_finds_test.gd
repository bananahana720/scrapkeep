extends "res://tests/machine_throw_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# slow: every throw flies out for real, at 60 and at 120 steps a second, as a machine and as a wreck
# guards: src/combat/machine_throw.gd bounces live_walled comes_back _live_comes_back
# guards: src/combat/combat.gd _hulk_step

# Two finds change how a thrown machine flies and nothing else. With the cushion rail it bounces off one wall and hits what
# stands beyond. With the yo-yo reel a throw on the beat comes back once and can be thrown again, as hard as the first time.
# PLANT --plant-no-finds -> [off the wall it hits what stands round the corner]: the run holds neither
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const Parts := preload("res://src/build/parts.gd")
const BANK_MPS := 16.0
const WALL_M := 9.0
const BEYOND_M := 9.0
# Back enough that what only slides along the wall does not get there.
const TURNS_DEG := 120.0

var _walls: Array[Node3D] = []
var _walled := 0
var _first := 0


func _suite() -> String:
	return "throw_finds_test"


func _all() -> void:
	_listen()
	_cards()
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		for weak: bool in [true, false]:
			var label := "%d Hz, %s: " % [hz, "a wreck" if weak else "a machine"]
			_t.check(label + "without the rail it stops at the wall", not await _bank(hz, weak, []))
			_t.check(label + "off the wall it hits what stands round the corner", await _bank(hz, weak, ["cushion_rail"]))
			var plain := await _again(hz, weak, [], 0.0)
			_t.check(label + "without the reel it does not come back", plain.threw == 1 and not plain.back, str(plain))
			var off := await _again(hz, weak, ["yo_yo_reel"], BEAT_S * 0.5)
			_t.check(label + "off the beat it does not come back", off.threw == 1 and not off.back, str(off))
			var beat := await _again(hz, weak, ["yo_yo_reel"], 0.0)
			_t.check(label + "on the beat it comes back and is thrown again", beat.back and beat.threw == 2, str(beat))
			_t.check(label + "but only once", not beat.third, str(beat))
			_t.check(label + "and hits no harder the second time", beat.mults.size() < 2 or is_equal_approx(beat.mults[0], beat.mults[1]), str(beat))
			_t.check(label + "the ball rolls on as without the reel", beat.going.distance_to(plain.going) < 0.6, "%s and %s" % [beat.going, plain.going])
		await _bounces_once(hz)
		await _play_stops(hz)
	_hold([])
	MusicBeat.heard = Callable()


func _listen() -> void:
	_game.combat.heft_override = 1.0
	_game.player.source = _source
	MusicBeat.heard = func() -> Vector2: return Vector2(_since_beat, BEAT_S)
	ChallengeDials.set_overrides({"beat.answer": 1.0}, true)
	_game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: _hit.append(victim.get_instance_id()))
	_game.events.machine_thrown.connect(func(_e: Node3D, _f: Vector3, _w: Vector3, on_beat: bool) -> void: _threw.append(on_beat))
	_game.events.enemy_walled.connect(func(enemy: Node3D, _at: Vector3, _n: Vector3, _mps: float) -> void: _walled += int(enemy == null))


func _cards() -> void:
	for id: String in ["cushion_rail", "yo_yo_reel"]:
		_t.check(id + " lies in the parks", Parts.has(id) and preload("res://src/core/park_defs.gd").part_in_play(id))


func _hold(parts: Array) -> void:
	_game.run.parts.assign([] if T.plant_active("--plant-no-finds") else parts)
	_game.ctx.build.recompute()


# The ball has rammed a machine that rings 0.3 s later. Returns where it rings.
func _rings_at(hz: int, weak: bool) -> Vector3:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	# What the last play threw is done.
	_game.combat.machine_throw.clear()
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, 9.0))
	_first = first.get_instance_id()
	first.max_hp = 5.0 if weak else 1000.0
	first.hp = first.max_hp
	for i in 2:
		await physics_frame
	_game.player.reset_to(spot, Vector3(0.0, 0.0, BANK_MPS))
	for i in 2 * hz:
		await physics_frame
		if not is_instance_valid(first) or first.is_dead() or first.hp < first.max_hp:
			if is_instance_valid(first):
				first.set_physics_process(true)
			break
	for i in int(WAIT_S * hz):
		await physics_frame
	_hit.clear()
	_threw.clear()
	_walled = 0
	var rings: RefCounted = _game.combat.machine_throw.ringing
	return rings.at() if rings != null else Vector3.INF


func _press(way: Vector3) -> void:
	_game.camera.snap(way)
	await physics_frame
	_source.press = {"fire_pressed": true}


# A wall across the line of flight, turned so that what flies along `way` leaves it along `off`.
func _wall_across(at: Vector3, way: Vector3, off: Vector3) -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.0, 12.0, 0.6)
	shape.shape = box
	wall.add_child(shape)
	_game.ctx.root.add_child(wall)
	wall.global_position = at
	wall.look_at(at + (off - way).normalized())
	_walls.append(wall)


func _tear_down() -> void:
	for wall in _walls:
		wall.free()
	_walls.clear()


func _bank(hz: int, weak: bool, parts: Array) -> bool:
	_hold(parts)
	_since_beat = 0.0
	var from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(40.0))
	var off := way.rotated(Vector3.UP, deg_to_rad(TURNS_DEG))
	var flies: Vector3 = (_game.player.ball_position() + way * 18.0 - from).slide(Vector3.UP).normalized()
	_wall_across(from + flies * WALL_M, flies, off)
	var beyond := _still(from + flies * (WALL_M - 1.0) + off * BEYOND_M)
	beyond.max_hp = 1000.0
	beyond.hp = 1000.0
	var id := beyond.get_instance_id()
	await _press(way)
	for i in 2 * hz:
		await physics_frame
		if id in _hit:
			break
	_tear_down()
	return id in _hit


# Two walls that face each other: it leaves the first and ends at the second.
func _bounces_once(hz: int) -> void:
	_hold(["cushion_rail"])
	_since_beat = 0.0
	var from := await _rings_at(hz, true)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(40.0))
	var flies: Vector3 = (_game.player.ball_position() + way * 18.0 - from).slide(Vector3.UP).normalized()
	var off := way.rotated(Vector3.UP, deg_to_rad(TURNS_DEG))
	_wall_across(from + flies * WALL_M, flies, off)
	_wall_across(from + flies * (WALL_M - 1.0) + off * 6.0, off, -off)
	await _press(way)
	for i in 2 * hz:
		await physics_frame
	_t.check("%d Hz, it bounces off one wall, not off two" % hz, _walled == 1, "%d walls" % _walled)
	_tear_down()


# What flew when play ended is gone when play goes on.
func _play_stops(hz: int) -> void:
	_hold(["yo_yo_reel"])
	_since_beat = 0.0
	var _from := await _rings_at(hz, true)
	await _press(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(20.0)))
	for i in int(0.2 * hz):
		await physics_frame
	var throws: RefCounted = _game.combat.machine_throw
	throws.clear()
	var back := false
	for i in hz:
		await physics_frame
		back = back or (throws.ringing != null and throws.ringing.id == _first)
	_t.check("%d Hz, what flew when play ended does not come back" % hz, _threw.size() == 1 and not back)


func _again(hz: int, weak: bool, parts: Array, since: float) -> Dictionary:
	_hold(parts)
	_since_beat = since
	var _from := await _rings_at(hz, weak)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(20.0))
	var throws: RefCounted = _game.combat.machine_throw
	var out := {"back": false, "third": false, "threw": 0, "mults": [], "going": Vector3.ZERO}
	await _press(way)
	for i in int(4.5 * hz):
		await physics_frame
		if i == int(0.2 * hz):
			out.going = _game.player.state.velocity
		for hulk: Dictionary in throws.sent:
			if hulk.has("thrown") and out.mults.size() < _threw.size():
				out.mults.append(hulk["mult"])
		if throws.ringing != null and throws.ringing.id == _first and not _threw.is_empty():
			if _threw.size() > 1:
				out.third = true
			elif not out.back:
				out.back = true
				# It is on its way. Once it is near the ball it is thrown a second time.
				for n in int(0.9 * hz):
					await physics_frame
				await _press(way)
	out.threw = _threw.size()
	return out
