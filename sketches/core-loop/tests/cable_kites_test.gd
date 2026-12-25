# smoke: solo fixed-fps=90 timeout=600s
# PLANT --plant-pull -> [90 Hz: a rider who does nothing meets no kite]
# PLANT --plant-again -> [after Continue: none hangs there any more]
extends SceneTree

# The three kites beside the raft's cable, in the real game at 60, 90 and 120 Hz. A rider who does nothing hangs
# straight under the cable and meets none. Who leans to a kite's side in time tears it, at no loss of speed, and who
# leans the other way does not. Leaning never lets go of the cable, a pull back does. Every kite pays once in a run.

const Continued := preload("res://tests/support/continued_run.gd")
const CableKites := preload("res://src/world/cable_kites.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const T := preload("res://tests/support/t.gd")

const CROWN := 6
const PACE := 30.0
# How long before a kite a player sees fit to lean.
const EARLY_S := 1.0

var _t := T.new("cable_kites_test")
var _c
var _game
var _paid := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "cable_kites_test")
	await _c.start(CROWN)
	_take()
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_t.eq("%d Hz: three kites hang there" % hz, _works().hanging().size(), 3)
		var idle: Dictionary = await _ride(0.0)
		_t.check("%d Hz: a rider who does nothing meets no kite" % hz, idle.torn == 0 and idle.lean < 0.01 and idle.arrived, str(idle))
		var wrong: Dictionary = await _ride(-1.0)
		_t.check("%d Hz: who leans the other way meets none, and stays on the cable" % hz, wrong.torn == 0 and wrong.lean > 2.5 and wrong.arrived, str(wrong))
		_paid = 0
		var right: Dictionary = await _ride(1.0)
		_t.check("%d Hz: who leans to them tears all three" % hz, right.torn == 3 and right.arrived, str(right))
		_t.check("%d Hz: at no loss of speed" % hz, right.slowest > idle.slowest - 0.1, "%.1f of %.1f" % [right.slowest, idle.slowest])
		_t.eq("%d Hz: and is paid for each" % hz, _paid, 3 * CableKites.SCRAP)
		if hz != 120:
			_game.run.extra.erase(RunFacts.KEY)
			await _enter()
	Engine.physics_ticks_per_second = 90
	var off: Dictionary = await _ride(0.0, true)
	_t.check("a pull back lets go of the cable", not off.arrived, str(off))
	if T.plant_active("--plant-again"):
		_game.run.extra.erase(RunFacts.KEY)
	_game.player.reset_to(_game.ctx.terrain.drop_point(0, -150, 1.05))
	_game.flow.keep_now()
	_t.check("the run continues", await _c.again())
	_take()
	await _c.built()
	_t.eq("after Continue: none hangs there any more", _works().hanging().size(), 0)
	await _enter()
	_t.eq("nor on a new visit in this run", _works().hanging().size(), 0)
	_c.close()
	quit(_t.verdict())


func _take() -> void:
	_game = _c.game
	_game.ctx.calm = true
	_game.run.set_max_hp(1.0e6)
	_game.events.scrap_collected.connect(func(amount: int, _at: Vector3, _all: int): _paid += amount if amount == CableKites.SCRAP else 0)


func _enter() -> void:
	_game.flow.enter_stage(CROWN, Vector3.ZERO, false)
	await _c.built()


func _works():
	return _game.world.crown_works.cable_kites


func _kites() -> Array:
	return _works().kites


# Rides the cable from its start. `to_kites`: 1 leans to the side of the next kite, -1 to the other side.
func _ride(to_kites: float, back := false) -> Dictionary:
	var spec: Dictionary = _game.ctx.terrain.map().park.contraption_rows.filter(func(row): return row.id == CableKites.CABLE)[0]
	var from := Vector3(spec.from[0], spec.from[1], spec.from[2])
	var to := Vector3(spec.to[0], spec.to[1], spec.to[2])
	var way := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	var source = _game.player.source
	_push(source, Vector2.ZERO)
	_game.player.reset_to(from - way * 3.0 - Vector3.UP * 0.5, way * PACE)
	_game.camera.snap(way)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if _game.world.ride != null:
			break
	var out := {"torn": 0, "lean": 0.0, "arrived": false, "slowest": INF, "rode": _game.world.ride != null}
	var ride = _game.world.ride
	var before: int = _kites().filter(func(kite): return kite.torn >= 0.0).size()
	while ride != null and _game.world.ride == ride:
		var push := Vector2.ZERO
		for kite: Dictionary in _kites():
			var ahead: float = (kite.node.position - _game.player.ball_position()).dot(way)
			if kite.torn < 0.0 and ahead > -2.0 and ahead < PACE * EARLY_S:
				push.x = signf(kite.out.dot(way.cross(Vector3.UP))) * to_kites
				break
		if back and ride.time > 1.0:
			push = Vector2(0, -1)
		if T.plant_active("--plant-pull"):
			push.x = signf(sin(ride.time))
		_push(source, push)
		await physics_frame
		out.lean = maxf(out.lean, absf(ride.leaned))
		if ride.active:
			out.slowest = minf(out.slowest, _game.player.body().linear_velocity.dot(ride.velocity.normalized()))
	_push(source, Vector2.ZERO)
	out.torn = _kites().filter(func(kite): return kite.torn >= 0.0).size() - before
	out.arrived = ride != null and ride.arrived()
	out.end = "%s after %.1f of %.1f s" % [_game.player.ball_position().round(), ride.time, ride.flight] if ride != null else "no ride"
	return out


func _push(source, stick: Vector2) -> void:
	source.hold["move"] = stick
