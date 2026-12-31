extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/toller.gd _commit _go_live _shake_pack on_struck _pose
# guards: src/combat/pourer.gd _commit _go_live _on_burned _burn_crew _die
# guards: src/combat/slag_tongue.gd contains _physics_process go_cold
# guards: src/combat/tail_loader.gd _wants_attack _commit _bury on_struck
# guards: src/combat/crew_machine.gd _crew_near _hit_crew _step_counter

# Three machines that also hit their own crew. Each plays its real loop against a ball that lies still:
# - toller: a ram while the bell stands mouth up starts the warning, its mark stays up, and the bell is down one second
#   later at 60, 90 and 120 Hz;
# - pourer: the warning runs to its end, the slag burns the ball, and slag that stopped glowing burns nobody;
# - tail loader: it only commits to a ball behind it, and a ram on its nose jams it, one on its tail does not;
# - each blow costs another machine that stands in it health;
# - far down a crowd, where a machine is stepped on few ticks, slag cools and a bell rings itself up as fast as alone;
# - a pourer that is broken over its slag leaves it cold, and the slag goes by itself.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")
const Crew := preload("res://src/combat/counter.gd")
const Foe := preload("res://src/combat/enemy.gd")
const Toller := preload("res://src/combat/toller.gd")
const Pourer := preload("res://src/combat/pourer.gd")
const TailLoader := preload("res://src/combat/tail_loader.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Slag := preload("res://src/combat/slag_tongue.gd")
const AWAY := 9.0
const FOE_AT := 5.5
const LIMIT_S := 9.0
const WARN_S := 1.0
# The slag burns so long and is gone so long after it ran out.
const BURNS_S := 4.0
const GONE_S := 5.0
# This place in a crowd is stepped on every fifth tick or fewer.
const CROWD_RANK := 5
# More than one such step.
const SPARE_S := 0.3

var _t := T.new("crew_machine_blows_test")
var _arena := Node3D.new()
var _ground := FlatGround.new()
var _ball := Ball.new()
var _holds := Holds.new()
var _fleet := Fleet.new()
var _ball_at := Vector3(0.0, 1.0, 0.0)
var _hits := 0
# The machine that stands far down a crowd.
var _crowded: Crew


class FlatGround extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, lift := 0.0) -> Vector3:
		return Vector3(x, lift, z)


class Ball extends Node3D:
	var class_def: Object = null

	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Holds extends Node:
	@warning_ignore("unused_signal")
	signal released(source_id: int, kind: String, reason: String)
	const PLAYER_BREAKS: Array[String] = []
	var player: Node3D

	func held(_unit: Node) -> bool:
		return false


class Strikes extends Node:
	func strike(foe: Foe, _kind: String, damage: float) -> void:
		var _dealt: Variant = foe.take_damage(damage)


class Fleet extends Node:
	var combat := Strikes.new()

	func discover(_id: String, _at: Vector3) -> void:
		pass


func _initialize() -> void:
	root.add_child(_arena)
	# No machine waits for its turn to strike.
	_arena.set_meta(AttackBudget.OFF_META, true)
	var floor_body := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(plane)
	_fleet.add_child(_fleet.combat)
	_holds.player = _ball
	for node: Node in [floor_body, _ball, _holds, _fleet]:
		_arena.add_child(node)
	_play.call_deferred()


func _play() -> void:
	for hz: int in [60, 90, 120]:
		await _toller(hz)
	Engine.physics_ticks_per_second = 60
	await _pourer()
	await _loader()
	await _crowd()
	await _broken_pourer()
	_arena.free()
	quit(_t.verdict())


func _check(what: String, good: bool, more := "") -> void:
	var _said: bool = _t.check(what, good, more)


func _eq(what: String, got: Variant, want: Variant) -> void:
	var _said: bool = _t.eq(what, got, want)


func _near(what: String, got: float, want: float, off: float) -> void:
	var _said: bool = _t.near(what, got, want, off)


func _tick() -> void:
	_ball.global_position = _ball_at
	await physics_frame
	if is_instance_valid(_crowded):
		_crowded.step_near_due(1.0 / Engine.physics_ticks_per_second, Engine.get_physics_frames())


# Plays on until it is so. False when it never came.
func _until(done: Callable, seconds := LIMIT_S) -> bool:
	for i in int(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await _tick()
	return done.call()


func _spawn(unit: Foe, kind: String) -> void:
	_arena.add_child(unit)
	unit.global_position = Vector3(AWAY, 1.2, 0.0)
	unit.call(&"setup", _ball, _ground, _arena, Callable(), 1.0, {"kind": kind, "holds": _holds, "fleet": _fleet})


func _attacker(unit: Crew, kind: String) -> void:
	_spawn(unit, kind)
	unit.prime_attack()
	_hits = 0
	var _on := unit.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: _hits += 1)


# Another machine that only stands there, between this one and the ball.
func _bystander(unit: Crew) -> Foe:
	var way: Vector3 = ((_ball_at - unit.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	var foe: Foe = Chaser.new()
	_spawn(foe, "chaser")
	foe.set_physics_process(false)
	foe.global_position = unit.global_position + way * FOE_AT
	return foe


func _hurt(maybe_gone: Variant) -> bool:
	if not is_instance_valid(maybe_gone):
		return true
	var foe: Foe = maybe_gone
	return foe.is_dead() or foe.hp < foe.max_hp


func _clear(units: Array) -> void:
	for unit: Variant in units:
		if is_instance_valid(unit):
			var node: Node = unit
			node.queue_free()
	await _tick()


func _toller(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var unit := Toller.new()
	_attacker(unit, "toller")
	var stood: bool = await _until(func() -> bool: return unit.swing == unit.Swing.STANDS)
	_check("toller %d Hz: rings itself up to the stay, no warning yet" % hz, stood and unit.phase == unit.Phase.ROAM)
	var foe := _bystander(unit)
	unit.on_struck("ram", "", {})
	for i in 2:
		await _tick()
	_check("toller %d Hz: a ram while it stands starts the warning early" % hz, unit.phase == unit.Phase.WARN)
	var ticks := roundi(unit._t * hz)
	var marked := true
	var last := PI
	while unit.phase == unit.Phase.WARN and ticks < hz * 3:
		marked = marked and unit.telegraph() != null
		last = unit.turned
		await _tick()
		ticks += 1
	_check("toller %d Hz: the wave mark is there all through the warning" % hz, marked)
	_near("toller %d Hz: seconds from the crack to the blow" % hz, float(ticks) / hz, WARN_S, 1.5 / hz)
	# One tick before the blow it has at most two ticks of its top speed left to turn.
	_check("toller %d Hz: the bell comes down with the blow" % hz, unit.tolls == 1 and absf(last) <= 4.0 * unit.PACE / hz, "tolls %d, %.2f left" % [unit.tolls, last])
	var _done: bool = await _until(func() -> bool: return unit.phase == unit.Phase.ROAM)
	_eq("toller %d Hz: the ring hits the ball once" % hz, _hits, 1)
	_check("toller %d Hz: the ring hurts another machine" % hz, _hurt(foe))
	await _clear([unit, foe])


func _pourer() -> void:
	var unit := Pourer.new()
	_attacker(unit, "pourer")
	var warned: bool = await _until(func() -> bool: return unit.phase == unit.Phase.WARN)
	var foe := _bystander(unit)
	var poured: bool = await _until(func() -> bool: return unit.pours > 0, 2.0)
	_check("pourer: warns, then pours", warned and poured, "warned %d" % unit.warned)
	var slag: Slag = unit.slag
	var _burnt: bool = await _until(func() -> bool: return _hits > 0 and _hurt(foe), 2.0)
	_check("pourer: the slag burns a ball on it", _hits > 0 and slag.contains(_ball_at))
	_check("pourer: the slag hurts another machine", _hurt(foe))
	var cold: bool = await _until(func() -> bool: return slag.age >= slag.BURNS_S)
	var before := _hits
	_check("pourer: cold slag still lies there and holds nobody", cold and slag.lies() and not slag.contains(_ball_at))
	var _sunk: bool = await _until(func() -> bool: return not slag.lies())
	_eq("pourer: cold slag burns no ball", _hits, before)
	await _clear([unit, foe])


func _loader() -> void:
	var unit := TailLoader.new()
	_attacker(unit, "tail_loader")
	var to_ball: Vector3 = _ball_at - unit.global_position
	var early := []
	for turn: float in [PI * 0.5, PI]:
		for i in 30:
			unit.rotation.y = atan2(to_ball.x, to_ball.z) + turn
			await _tick()
			if unit.phase != unit.Phase.ROAM:
				early.append(turn)
				break
	_eq("tail loader: no throw at a ball beside it or at its nose", [unit.is_on_floor(), early], [true, []])
	unit.rotation.y = atan2(to_ball.x, to_ball.z)
	var warned: bool = await _until(func() -> bool: return unit.phase == unit.Phase.WARN)
	var foe := _bystander(unit)
	unit.on_struck("ram", "", {})
	_check("tail loader: a ram on its tail does not jam it", warned and unit.jams == 0 and unit.phase == unit.Phase.WARN)
	var threw: bool = await _until(func() -> bool: return unit.throws > 0, 2.0)
	_check("tail loader: the rock hits the ball and another machine", threw and _hits == 1 and _hurt(foe), "hits %d" % _hits)
	await _clear([unit, foe])

	unit = TailLoader.new()
	_attacker(unit, "tail_loader")
	warned = await _until(func() -> bool: return unit.phase == unit.Phase.WARN)
	var home := _ball_at
	_ball_at = unit.global_position * 2.0 - _ball_at
	_ball_at.y = home.y
	await _tick()
	unit.on_struck("ram", "", {})
	_check("tail loader: a ram on its nose jams it", warned and unit.jams == 1 and unit.stunned() and unit.telegraph() == null)
	var _threw: bool = await _until(func() -> bool: return unit.throws > 0, unit.WARN + 0.3)
	_eq("tail loader: jammed, it throws nothing", [unit.throws, _hits], [0, 0])
	_ball_at = home
	await _clear([unit])


func _into_crowd(unit: Crew) -> void:
	unit.set_lod_horde_context(CROWD_RANK, true)
	_crowded = unit


# Seconds until it is so.
func _seconds(done: Callable) -> float:
	var from := Engine.get_physics_frames()
	var _came: bool = await _until(done)
	return float(Engine.get_physics_frames() - from) / Engine.physics_ticks_per_second


func _crowd() -> void:
	var unit := Pourer.new()
	_attacker(unit, "pourer")
	var poured: bool = await _until(func() -> bool: return unit.pours > 0)
	var slag: Slag = unit.slag
	_into_crowd(unit)
	var lit: bool = await _until(func() -> bool: return slag.contains(_ball_at))
	var seldom: bool = await _until(func() -> bool: return not unit.is_physics_processing(), 2.0)
	var cold: float = slag.age + await _seconds(func() -> bool: return not slag.contains(_ball_at))
	_check("crowd: the pourer is not stepped on every tick", poured and lit and seldom)
	_near("crowd: seconds until the slag is cold", cold, BURNS_S, SPARE_S)
	_near("crowd: seconds until the slag is gone", cold + await _seconds(func() -> bool: return not slag.lies()), GONE_S, SPARE_S)
	await _clear([unit])

	var took: Array[float] = []
	for crowd: bool in [false, true]:
		var bell := Toller.new()
		_attacker(bell, "toller")
		if crowd:
			_into_crowd(bell)
		took.append(await _seconds(func() -> bool: return bell.swing == bell.Swing.STANDS))
		await _clear([bell])
	_near("crowd: seconds until a toller stands mouth up, as alone", took[1], took[0], SPARE_S)


func _broken_pourer() -> void:
	var unit := Pourer.new()
	_attacker(unit, "pourer")
	var slag: Slag = unit.slag
	var id := slag.get_instance_id()
	var burnt: bool = await _until(func() -> bool: return _hits > 0 and slag.contains(_ball_at))
	var _dealt: Variant = unit.take_damage(unit.max_hp * 10.0)
	if is_instance_valid(unit):
		unit.queue_free()
	await _tick()
	var left := is_instance_valid(slag)
	_check("broken pourer: its slag lies on, cold", burnt and left and slag.lies() and not slag.contains(_ball_at))
	var gone: bool = await _until(func() -> bool: return not is_instance_id_valid(id), 2.0)
	_check("broken pourer: the slag frees itself", left and gone)
