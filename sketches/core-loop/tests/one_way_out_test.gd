# PLANT --plant-nearest-edge -> [one direction until the blow]
# PLANT --plant-forgets-the-open-side -> [a mark right over a stopped ball: the way out is the side the pack leaves open]
extends SceneTree

# A ball that hardly moves in the middle of a red mark, where every side is about as far. It rolls to and fro over the
# middle line, and the way out (near_miss.gd escape) stays the one it was shown first until the blow lands. Every
# shape a warning can have (telegraph.gd, hazard.gd), at 60, 90 and 120 Hz. A mark right over a ball that has stopped
# does not turn the way out away from the side the pack already leaves open (landing_book.gd), or whoever stands on the
# new side may not strike and the arrow jumps. A side that is really sooner still wins.
#
# Evidence limit: level open ground, no signs drawn. one_way_out_signs_test.gd has those.

const Hazard := preload("res://src/boss/hazard.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const WARN := 1.6
# The ball rolls so far to each side of the middle, once in SHAKE_S.
const SHAKE_M := 0.25
const SHAKE_S := 0.6
const SAME := deg_to_rad(60.0)

var _t := T.new("one_way_out_test")
var _nearest := OS.get_cmdline_user_args().has("--plant-nearest-edge")
var _at := Vector3.ZERO
var _speed := Vector3.ZERO


class _Bus:
	signal player_hit(amount: float, source: String)
	signal near_miss(kind: String, at: Vector3)


class _Level:
	func height(_x: float, _z: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for row: Array in _marks():
		for hz in [60, 90, 120]:
			_still(row, hz)
	for hz in [60, 90, 120]:
		_stopped(hz)
	quit(_t.verdict())


# name, maker, the middle of what it covers, the way the ball shakes.
func _marks() -> Array:
	var kinds := {"instant": Threat.Type.INSTANT, "shell": Threat.Type.PROJECTILE, "run": Threat.Type.LANE}
	var level := _Level.new()
	var rows := []
	for kind: String in kinds:
		var type: int = kinds[kind]
		rows.append_array([
			["%s ring" % kind, func() -> Node: return Telegraph.ring(root, level, type, Vector3.ZERO, 6.0), Vector3.ZERO, Vector3.RIGHT],
			["%s lane" % kind, func() -> Node: return Telegraph.lane(root, level, type, Vector3.ZERO, Vector3.FORWARD, 24.0, 6.0), Vector3(0.0, 0.0, -12.0), Vector3.RIGHT],
			["%s wedge" % kind, func() -> Node: return Telegraph.wedge(root, level, type, Vector3.ZERO, Vector3.FORWARD, 9.0, 45.0), Vector3(0.0, 0.0, -5.0), Vector3.RIGHT],
			["%s disc" % kind, func() -> Node: return _hazard(func(h: Hazard) -> void: h.commit_annulus("slam", type, Vector3.ZERO, Vector2(0.0, 7.0), 4.0, WARN, 1.0)), Vector3.ZERO, Vector3.RIGHT],
			["%s band" % kind, func() -> Node: return _hazard(func(h: Hazard) -> void: h.commit_annulus("slam", type, Vector3.ZERO, Vector2(6.0, 14.0), 4.0, WARN, 1.0)), Vector3(10.0, 0.0, 0.0), Vector3.RIGHT],
			["%s sector" % kind, func() -> Node: return _hazard(func(h: Hazard) -> void: h.commit_sector("slam", type, Vector3.ZERO, Vector2(0.0, 12.0), -0.5, 0.5, 4.0, WARN, 1.0)), Vector3(7.0, 0.0, 0.0), Vector3.BACK],
			["%s cut-out sector" % kind, func() -> Node: return _hazard(func(h: Hazard) -> void: h.commit_sector("slam", type, Vector3.ZERO, Vector2(5.0, 13.0), -0.6, 0.6, 4.0, WARN, 1.0)), Vector3(9.0, 0.0, 0.0), Vector3.BACK],
			["%s street" % kind, func() -> Node: return _hazard(func(h: Hazard) -> void: h.commit_lane("stamp", type, Vector3.ZERO, Vector3.FORWARD, 3.0, 40.0, 4.0, 5.0, WARN, 1.0)), Vector3(0.0, 0.0, -20.0), Vector3.RIGHT],
			["%s short street" % kind, func() -> Node: return _hazard(func(h: Hazard) -> void: h.commit_lane("stamp", type, Vector3.ZERO, Vector3.FORWARD, 5.0, 5.0, 5.0, 5.0, WARN, 1.0)), Vector3.ZERO, Vector3(1.0, 0.0, 1.0).normalized()],
		])
	# A shell comes down on a round mark only.
	rows = rows.filter(func(row: Array) -> bool: return not row[0].begins_with("shell") or row[0] in ["shell ring", "shell disc"])
	rows.append(["wave", func() -> Node: return Telegraph.wave(root, level, Vector3.ZERO, 16.0, 12.0, WARN), Vector3(8.0, 0.0, 0.0), Vector3.RIGHT])
	return rows


func _hazard(commit: Callable) -> Hazard:
	var mark := Hazard.new()
	commit.call(mark)
	root.add_child(mark)
	return mark


func _still(row: Array, hz: int) -> void:
	var mark: Node = row[1].call()
	mark.set_physics_process(false)
	mark.set_process(false)
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return _at, func() -> Vector3: return _speed)
	root.add_child(watch)
	watch.set_physics_process(false)
	var shown := []
	var missing := 0
	var ticks := int(WARN * hz)
	for tick in ticks:
		var age := float(tick) / hz
		if mark is Hazard:
			mark.age = age
		else:
			mark.progress = age / WARN
		var turn := TAU * age / SHAKE_S
		_at = row[2] + Vector3.UP + row[3] * SHAKE_M * sin(turn)
		_speed = row[3] * SHAKE_M * cos(turn) * TAU / SHAKE_S
		watch.step(1.0 / hz)
		var out: Dictionary = watch.escape()
		var way: Vector3 = out.get("dir", Vector3.ZERO)
		if _nearest:
			way = NearMiss.way_out(mark.descriptor(), _at)
		if way == Vector3.ZERO:
			missing += 1
		elif shown.is_empty() or shown[-1].angle_to(way) > SAME:
			shown.append(way)
	_t.check("%s, %d Hz: one direction until the blow" % [row[0], hz], shown.size() == 1 and missing == 0, "shown %s, %d of %d ticks without" % [shown, missing, ticks])
	watch.free()
	mark.free()


func _stopped(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var astray := []
	for i in 12:
		var open := Vector3.BACK.rotated(Vector3.UP, TAU * i / 12.0 + 0.1)
		var way := _first_way(open, 0.0)
		if way.angle_to(open) > 0.01:
			astray.append([open, way])
	_t.check("%d Hz: a mark right over a stopped ball: the way out is the side the pack leaves open" % hz, astray.is_empty(), "%d of 12: %s" % [astray.size(), astray.slice(0, 3)])
	var sooner := _first_way(Vector3.LEFT, 2.0)
	_t.check("%d Hz: beside the middle the sooner side is the way out" % hz, sooner.angle_to(Vector3.RIGHT) < SAME, str(sooner))


# The way first shown to a ball that lies `off` metres right of a ring's middle, while the pack leaves `open` free.
func _first_way(open: Vector3, off: float) -> Vector3:
	_at = Vector3(off, 1.0, 0.0)
	_speed = Vector3.ZERO
	# A ball that comes off a mount has stopped at once.
	LandingBook.watch(_at, 0.0, true, 1)
	LandingBook.watch(_at, 0.0, false, 1)
	if not T.plant_active("--plant-forgets-the-open-side"):
		LandingBook.lead_out(open)
	var mark: Node3D = Telegraph.ring(root, _Level.new(), Threat.Type.INSTANT, Vector3.ZERO, 6.0)
	var watch := NearMiss.new()
	watch.setup(_Bus.new(), func() -> Vector3: return _at, func() -> Vector3: return _speed)
	root.add_child(watch)
	watch.set_physics_process(false)
	watch.step(1.0 / Engine.physics_ticks_per_second)
	var way: Vector3 = watch.escape().get("dir", Vector3.ZERO)
	watch.free()
	mark.free()
	LandingBook.watch(_at, LandingBook.GO_SPEED, false, 1)
	return way
