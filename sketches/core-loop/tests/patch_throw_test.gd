extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd _pull_all _pulls _comes_home _show_wires coming has_met
# guards: src/combat/combat.gd _show_wire

# What Patch throws hangs on a wire, and the next press of the gun pulls it home to where the ball is then. On its way it
# strikes each machine on that line once. Pulled on the beat and through somebody it rings again, three times at most, else it is lost.
# A wall between cuts the wire. The ball keeps its speed, and what rides before it is spared.
# PLANT --plant-no-pull -> [pulled on the beat it rings again]: every pilot throws as Sable does
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const ClassDef := preload("res://src/core/class_def.gd")
const PATCH := "line_splicer"
const NEVER := -1.0
const OFF := BEAT_S * 0.5
# Where it is when the second press comes, from where it rang, and how far off the ball is put then.
const PULL_AT_M := 8.0
const BALL_M := 20.0
# Along the line from the machine to the ball, and aside of it. Far enough apart that none is knocked into the next.
const ON_LINE: Array[Vector2] = [Vector2(6.0, 0.0), Vector2(12.0, 0.0)]
const ASIDE: Array[Vector2] = [Vector2(6.0, 5.0), Vector2(12.0, -5.0)]
const RETURNS := 3
# A level floor far over the park: on a slope the line would pass over those that stand on it.
const FLOOR_UP_M := 200.0
const FLOOR_M := 160.0
const LEDGE_M := 6.0
# So near that those of one throw, which fly side by side, meet one each.
const IN_WAY_M := 2.5

var _wires := 0
var _shots := 0


func _suite() -> String:
	return "patch_throw_test"


func _all() -> void:
	var def: Resource = ClassDef.by_id(PATCH)
	_t.check("Patch's row says pulls", def.throws == "pulls", def.throws)
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.player.tree.reset(PATCH)
	_listen()
	_lay_floor()
	# Nothing here asks what is shown or heard, and without them a step takes half the time.
	for shows_only: Node in [_game.presentation, _game.hud]:
		shows_only.process_mode = Node.PROCESS_MODE_DISABLED
	# The tools torn off the last wrecks would strike those that stand there as well.
	TornTools.on = false
	_game.events.shot_fired.connect(func(_w: String, _from: Vector3, _to: Vector3) -> void: _shots += 1)
	var shows: Callable = _game.combat.machine_throw.wire
	_game.combat.machine_throw.wire = func(from: Vector3, to: Vector3) -> void:
		_wires += 1
		shows.call(from, to)
	for hz: int in [60, 120]:
		Engine.physics_ticks_per_second = hz
		for weak: bool in [true, false]:
			await _comes_home(hz, weak, "%d Hz, %s: " % [hz, "a wreck" if weak else "a machine"])
		if T.plant_active("--plant-no-pull"):
			break
	Engine.physics_ticks_per_second = 60
	if not T.plant_active("--plant-no-pull"):
		for weak: bool in [true, false]:
			await _plays(60, weak, "a wreck: " if weak else "a machine: ")
		await _at_one_rate(60)
		await _others(60)
		await _nothing_flies(60)
	_game.combat.machine_throw.style = Callable()
	MusicBeat.heard = Callable()


func _comes_home(hz: int, weak: bool, label: String) -> void:
	var beat := await _pull(hz, weak, {"stands": ON_LINE + ASIDE})
	_t.check(label + "pulled on the beat it rings again", beat.pulled == 1 and beat.rings, str(beat))
	if T.plant_active("--plant-no-pull"):
		return
	_t.check(label + "it strikes each on its line once and none beside it", beat.hits == [1, 1, 0, 0], str(beat.hits))
	_t.check(label + "the wire shows while it flies and while it comes", beat.wires_out > 0 and beat.wires_home > 5, str(beat))
	_t.check(label + "that press fires no shot and throws nothing", beat.shots == 0 and beat.threw == [true], str(beat))


func _plays(hz: int, weak: bool, label: String) -> void:
	# The ball is put elsewhere when it has come half-way: what stands on the old line is spared, on the new one not.
	var off := await _pull(hz, weak, {"since": OFF, "stands": [Vector2(5.0, 0.0), Vector2(16.0, 0.0), Vector2(9.5, 6.5)], "moves_at": 7.0, "moves_to": Vector2(11.5, 15.0)})
	_t.check(label + "off the beat it strikes too, and the line goes to where the ball is now", off.pulled == 1 and off.hits == [1, 0, 1], str(off))
	_t.check(label + "but it is lost", not off.rings and off.over and off.down, str(off))
	var wall := await _pull(hz, weak, {"stands": ON_LINE, "wall": 9.0})
	_t.check(label + "a wall cuts the wire", wall.pulled == 1 and wall.hits == [0, 0] and not wall.rings and wall.over and wall.down, str(wall))
	await _wears_out(hz, weak, label)
	var high := await _pull(hz, weak, {"ledge": true, "each": true})
	_t.check(label + "it comes up to a ball that is %.0f m higher" % LEDGE_M, high.pulled == 1 and high.rings, str(high))
	var three := await _pull(hz, weak, {"load": 3, "each": true})
	_t.check(label + "a load of three comes home and rings", three.threw == [true, true, true] and three.pulled == 3 and three.load == 3, str(three))
	_t.check(label + "and none of it strikes another", three.others == 0, str(three))
	var stops := await _pull(hz, weak, {"clear_at": 8.0})
	_t.check(label + "when play ends nothing is left hanging", stops.cleared and stops.over and stops.down and not stops.rings and stops.wires_after == 0, str(stops))


# What is the same for a wreck and for a machine that lives.
func _at_one_rate(hz: int) -> void:
	var plain := await _pull(hz, false, {"rolls": true, "since": NEVER, "each": true})
	var pulls := await _pull(hz, false, {"rolls": true, "each": true})
	var apart := 0.0
	for i in mini(plain.going.size(), pulls.going.size()):
		apart = maxf(apart, plain.going[i].distance_to(pulls.going[i]))
	_t.check("a pull does not change the ball's way", pulls.rings and pulls.going.size() > 30 and apart < 0.3,
		"%.2f m/s apart at most in %d steps, rings %s" % [apart, pulls.going.size(), pulls.rings])
	_t.check("without a second press it flies out as ever", plain.pulled == 0 and not plain.rings, "%d pulled, rings %s" % [plain.pulled, plain.rings])
	var rides := await _pull(hz, false, {"stands": [ON_LINE[0], Vector2(16.0, 0.0)], "rides": true})
	_t.check("what rings before the ball is not struck, the other is", rides.hits == [1, 0], str(rides))
	_t.check("and both are the next throw", rides.load == 2, str(rides))
	# The second press comes less than 0.2 s after the first: hammering the gun is no answer to the beat.
	var quick := await _pull(hz, false, {"far": 2.0, "stands": ON_LINE})
	_t.check("a pull right after the throw is not on the beat", quick.pulled == 1 and quick.hits == [1, 1] and quick.over and not quick.rings, str(quick))
	var empty := await _pull(hz, false, {})
	_t.check("pulled on the beat along an empty line it is lost", empty.pulled == 1 and empty.any_hit == 0 and empty.over and empty.down and not empty.rings, str(empty))
	# Those it breaks on its way must not take its place.
	var breaks := await _pull(hz, false, {"stands": [Vector2(4.0, 0.0), Vector2(8.0, 0.0), Vector2(12.0, 0.0)], "hp": 5.0, "toward": true})
	_t.check("it rings again also when it broke three on its way", breaks.hits == [1, 1, 1] and breaks.rings, str(breaks))
	# A machine that lives and two wrecks in one throw.
	var mixed := await _pull(hz, false, {"load": 3, "mixed": true, "each": true})
	_t.check("a machine and two wrecks of one throw come home and ring", mixed.pulled == 3 and mixed.load == 3, str(mixed))
	_t.check("and the wrecks do not strike the machine", mixed.others == 0, str(mixed))
	# Pulled right after the throw they still fly close side by side.
	var close := await _pull(hz, false, {"load": 3, "mixed": true, "far": 2.0})
	_t.check("nor right after the throw", close.pulled == 3 and close.any_hit == 0, str(close))


# A throw flies, and the gun is pressed once as each of the other pilots. Kest comes last, whose press bursts it.
func _others(hz: int) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style("")
	_since_beat = 0.0
	var _from := await _rings_at(hz, false)
	await _press(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0)))
	for i in int(0.15 * hz):
		await physics_frame
	for style: String in ["", "skips", "lobs", "fetches", "plants", "bursts"]:
		_set_style(style)
		_wires = 0
		var flew: bool = throws.flying(0) != null
		_source.press = {"fire_pressed": true}
		for i in 3:
			await physics_frame
		_t.check("no press pulls a throw that %s" % (style if style != "" else "flies straight"),
			flew and throws.returning.is_empty() and _wires == 0 and (throws.flying(0) != null) == (style != "bursts"),
			"flew %s, %d on the way home, %d wires, flies %s" % [flew, throws.returning.size(), _wires, throws.flying(0) != null])


# The corners and walls of the other tests would stand on the floor.
func _build_places() -> void:
	pass


func _spot(_which: String) -> Vector3:
	return super("open") + Vector3.UP * FLOOR_UP_M


func _lay_floor() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(FLOOR_M, 1.0, FLOOR_M)
	floor_body.add_child(shape)
	_game.ctx.root.add_child(floor_body)
	floor_body.global_position = _spot("open") + Vector3.DOWN * (Tuning.RADIUS + 0.52)


func _set_style(style: String) -> void:
	_game.combat.machine_throw.style = func() -> String: return "" if T.plant_active("--plant-no-pull") else style


func _still(at: Vector3) -> Node3D:
	var enemy: Node3D = _game.ctx.spawner.spawn_enemy("chaser", at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	enemy.global_position = Vector3(at.x, _spot("open").y - Tuning.RADIUS + enemy.half_height, at.z)
	enemy.force_update_transform()
	return enemy


func _tough_at(at: Vector3, hp := 1000.0) -> Node3D:
	var stands := _still(at)
	stands.max_hp = hp
	stands.hp = hp
	return stands


# One that stands, or hangs, on the line from there to the ball.
func _in_its_way(from: Vector3) -> Node3D:
	var stands := _tough_at(from)
	stands.global_position = from + (_game.player.ball_position() - from).normalized() * IN_WAY_M
	stands.force_update_transform()
	return stands


func _ledge_under(ball: Vector3) -> void:
	_wall_across(ball, Vector3.BACK, Vector3.FORWARD)
	var ledge := _walls.back() as Node3D
	(ledge.get_child(0) as CollisionShape3D).shape.size = Vector3(4.0, 0.5, 4.0)
	ledge.global_position = ball + Vector3.DOWN * (Tuning.RADIUS + 0.27)


func _join(from: Vector3, aside: float, weak: bool) -> void:
	var other := _tough_at(from + Vector3(aside, 0.0, 0.0), 5.0 if weak else 1000.0)
	other.set_physics_process(true)
	_game.combat.machine_throw.rammed(other)
	if weak:
		_game.combat.strike(other, "slam", 500.0)


func _pulled() -> Array:
	return _game.combat.machine_throw.returning.filter(func(one: RefCounted) -> bool: return one.pulled != null)


func _at_of(one: RefCounted) -> Vector3:
	return instance_from_id(one.id).global_position if one.wreck.is_empty() else one.wreck["at"]


func _load() -> int:
	return range(3).filter(func(n: int) -> bool: return _game.combat.machine_throw.carried(n) != null).size()


func _rings_again() -> bool:
	return range(3).any(func(n: int) -> bool:
		var ring: RefCounted = _game.combat.machine_throw.carried(n)
		return ring != null and ring.id == _first)


# Whether it is let go: a wreck breaks up, a machine that lives is back on the ground.
func _is_down(wreck: Dictionary) -> bool:
	if not wreck.is_empty():
		return not wreck.has("whole") and not wreck.has("rides") and wreck["left"] <= 0.0
	return is_instance_id_valid(_first) and instance_from_id(_first).is_on_floor()


# One throw on the beat. Once it has flown far enough the ball is put BALL_M off, aside of its own way, and the second press
# comes `since` a beat. `stands` are places on the line between them.
func _pull(hz: int, weak: bool, how: Dictionary) -> Dictionary:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style(how.get("style", "pulls"))
	_hold([])
	_since_beat = 0.0
	var from := await _rings_at(hz, weak)
	for n in int(how.get("load", 1)) - 1:
		_join(from, 1.8 - 3.6 * n, weak != how.get("mixed", false))
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	_wires = 0
	await _press((from + way * 18.0 - _game.player.ball_position()).slide(Vector3.UP))
	var out := {"pulled": 0, "rings": false, "load": 0, "hits": [], "any_hit": 0, "others": 0, "over": false, "down": false, "shots": 0, "wires_out": 0,
		"wires_home": 0, "wires_after": 0, "cleared": false, "took": 0.0, "going": []}
	var at := Vector3.INF
	for i in hz:
		await physics_frame
		if throws.flying(0) != null:
			at = throws.flying(0).at()
			if at.distance_to(from) >= how.get("far", PULL_AT_M):
				break
	out.threw = _threw.duplicate()
	if throws.flying(0) == null:
		return out
	out.wires_out = _wires
	var ball: Vector3 = _game.player.ball_position()
	var line := (ball - at).slide(Vector3.UP).normalized()
	if not how.get("rolls", false):
		# Three fly side by side, and a line aside would lead one over the place of another.
		line = line.rotated(Vector3.UP, deg_to_rad(0.0 if how.has("load") and how.has("each") else 40.0))
	var aside := line.cross(Vector3.UP)
	var place := func(to: Vector2) -> Vector3: return Vector3(at.x, ball.y, at.z) + line * to.x + aside * to.y
	if not how.get("rolls", false):
		_game.player.reset_to(place.call(Vector2(BALL_M, 0.0)), -line * 8.0 if how.get("toward", false) else Vector3.ZERO)
	if how.get("ledge", false):
		_ledge_under(place.call(Vector2(BALL_M, 0.0)) + Vector3.UP * LEDGE_M)
		_game.player.reset_to(place.call(Vector2(BALL_M, 0.0)) + Vector3.UP * LEDGE_M)
	var ids: Array[int] = []
	for to: Vector2 in how.get("stands", []):
		ids.append(_tough_at(place.call(to), how.get("hp", 1000.0)).get_instance_id())
	if how.get("each", false):
		for n in int(how.get("load", 1)):
			ids.append(_in_its_way(throws.flying(n).at()).get_instance_id())
	if how.has("wall"):
		_wall_across(place.call(Vector2(how["wall"], 0.0)), line, -line)
		_walls.back().look_at(_walls.back().global_position + line)
	if how.get("rides", false):
		throws.rammed(instance_from_id(ids.back()))
	_hit.clear()
	_shots = 0
	_wires = 0
	var since: float = how.get("since", 0.0)
	if since != NEVER:
		_since_beat = since
		_source.press = {"fire_pressed": true}
		# Held for a moment and let go, which fires a gun that heard the press.
		_source.hold = {"fire_held": true}
	var wreck := {}
	var over := -1
	for i in int(0.8 * hz):
		await physics_frame
		if i == int(0.15 * hz):
			_source.hold = {}
		out.going.append(_game.player.state.velocity)
		var comes := _pulled()
		out.pulled = maxi(out.pulled, comes.size())
		if not comes.is_empty():
			var one: RefCounted = comes[0]
			wreck = one.wreck
			var gone := (_at_of(one) - at).slide(Vector3.UP).length()
			if how.has("moves_at") and gone >= how["moves_at"]:
				_game.player.reset_to(place.call(how["moves_to"]), Vector3.ZERO)
				how.erase("moves_at")
			if how.has("clear_at") and gone >= how["clear_at"]:
				throws.clear()
				_wires = 0
				how.erase("clear_at")
				out.cleared = true
		elif out.pulled > 0 and over < 0:
			over = i
			out.over = throws.returning.is_empty()
			out.took = float(i) / hz
			out.wires_home = _wires
			out.rings = _rings_again()
			out.load = _load()
		if over >= 0:
			out.rings = out.rings or _rings_again()
			if i == over + int(0.25 * hz) and not how.get("rolls", false):
				break
	out.rings = out.rings or (out.pulled == 0 and _rings_again())
	out.wires_after = _wires if out.cleared else 0
	out.hits = ids.map(func(id: int) -> int: return _hit.count(id))
	out.any_hit = _hit.size()
	out.others = _hit.filter(func(id: int) -> bool: return not id in ids).size()
	out.shots = _shots
	out.down = _is_down(wreck)
	_tear_down()
	if not how.get("rolls", false):
		out.erase("going")
	return out


# It is pulled on the beat each time and thrown again each time.
func _wears_out(hz: int, weak: bool, label: String) -> void:
	var throws: RefCounted = _game.combat.machine_throw
	_set_style("pulls")
	_since_beat = 0.0
	var _from := await _rings_at(hz, weak)
	var start := _spot("open")
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0))
	var returns := 0
	var pulls := 0
	for n in RETURNS + 2:
		if not _rings_again():
			break
		await _press(way)
		for i in int(0.22 * hz):
			await physics_frame
		if throws.flying(0) == null:
			break
		# Every throw begins at the same place, or the last ones would leave the park.
		_game.player.reset_to(start, Vector3.BACK * BANK_MPS)
		var stands := _in_its_way(throws.flying(0).at())
		_source.press = {"fire_pressed": true}
		await physics_frame
		await physics_frame
		pulls += _pulled().size()
		for i in hz:
			if _pulled().is_empty():
				break
			await physics_frame
		returns += int(_rings_again())
		stands.free()
		for i in int(0.1 * hz):
			await physics_frame
	_t.check(label + "it rings again three times and no more", returns == RETURNS and pulls == RETURNS + 1 and _threw.size() == RETURNS + 1,
		"%d returns, %d pulls, %d throws" % [returns, pulls, _threw.size()])


# A press with nothing in the air is one of the gun, as with every pilot.
func _nothing_flies(hz: int) -> void:
	var fired := []
	for style: String in ["", "pulls"]:
		_set_style(style)
		var _from := await _rings_at(hz, false)
		_game.combat.machine_throw.clear()
		_shots = 0
		_source.press = {"fire_pressed": true}
		_source.hold = {"fire_held": true}
		for i in int(0.4 * hz):
			await physics_frame
		_source.hold = {}
		for i in int(0.2 * hz):
			await physics_frame
		fired.append([_shots, _threw.size(), _pulled().size()])
	_t.check("a press with nothing in the air fires as ever", fired[0] == fired[1] and fired[1][0] > 0, str(fired))
