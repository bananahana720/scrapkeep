extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/toller.gd _commit _go_live _shake_pack on_struck _pose _swing
# guards: src/combat/pourer.gd _commit _go_live _on_burned _burn_crew _die drop_everything on_struck
# guards: src/combat/slag_tongue.gd run_out _lay contains _physics_process go_cold cool
# guards: src/combat/tail_loader.gd _wants_attack _commit _bury on_struck _jam
# guards: src/combat/powder_car.gd _go_live _try_send _where_sent _wants_attack _feed _die _work_gate_and_handle
# guards: src/combat/powder_keg.gd send _blow
# guards: src/combat/big_drum.gd _commit _go_live _take_ball _hold_ball _boom _on_jumped _pose _die
# guards: src/combat/crew_machine.gd _crew_near _hit_crew _step_counter

# Four machines that also hit their own crew. Each plays its real loop against a ball that lies still:
# - toller: a ram while the bell stands mouth up starts the warning, its mark stays up, and the bell is down one second
#   later at 60, 90 and 120 Hz;
# - pourer: the warning runs to its end, the slag burns the ball, and slag that stopped glowing burns nobody;
# - tail loader: it only commits to a ball behind it, and a ram on its nose jams it, one on its tail does not;
# - each blow costs another machine that stands in it health;
# - far down a crowd, where a machine is stepped on few ticks, slag cools and a bell rings itself up as fast as alone;
# - a pourer that is broken over its slag leaves it cold, and the slag goes by itself;
# - powder car: the keg is home before the blow and the handle is down with it; a fast ball sends the loose keg onto a
#   machine in its way and pays nothing, a slow one does not; a broken car spills its kegs over its crew alone; an empty
#   rack throws nothing until a keg has rolled to the front, in a crowd as well;
# - slag lies and burns only where its mark lay, not on a ledge; a toller left alone strikes again and again without a
#   long wait; a tail loader jammed with its rocks in the air shows none;
# - a machine that hits its crew by itself says so, and only what a ram set off counts as the player's blow; a pourer
#   whose fight is called off leaves no hot slag.
# - big drum: its skin is up before the beat, which hits what is in the lane; the skin throws a ball back along the way it
#   faces, up or out, and that costs no health; a jump right after takes the throw along; every throw booms through the
#   crew as the player's blow; stunned or broken it throws nobody.

const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Combat := preload("res://src/combat/combat.gd")
const T := preload("res://tests/support/t.gd")
const Crew := preload("res://src/combat/counter.gd")
const Foe := preload("res://src/combat/enemy.gd")
const Toller := preload("res://src/combat/toller.gd")
const Pourer := preload("res://src/combat/pourer.gd")
const TailLoader := preload("res://src/combat/tail_loader.gd")
const PowderCar := preload("res://src/combat/powder_car.gd")
const BigDrum := preload("res://src/combat/big_drum.gd")
const ThreatGrammar := preload("res://src/combat/threat_grammar.gd")
const PowderKeg := preload("res://src/combat/powder_keg.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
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
# A keg that lies still, and a handle that is home, are off by no more than this.
const HOME_M := 0.02
const KEGS := 3
const FAST := Vector3(0.0, 0.0, 12.0)
const SLOW := Vector3(0.0, 0.0, 3.0)
# So near that a keg that flew on past it would not reach it.
const IN_THE_WAY_M := 4.0
const SPILL_GONE_S := 2.0
# The ground is so much higher from here on, away from the machine.
const LEDGE_X := 2.0
const LEDGE_M := 3.0
# The slag is laid in rows, and a row may stand out over the edge a little.
const ROW_M := 0.6
const BLOWS_APART_S := 12.0
# The skin counts as upright when it is this near to it, in radians.
const UPRIGHT := 0.03
# What comes at the skin: so fast, once under what a least throw needs, and so much of it sideways.
const COMES_MPS: Array[float] = [20.0, 6.0]
const SIDE_MPS := 3.0
const BESIDE_M := 4.0
const NEAR_MPS := 0.05
const CROWD_BALLS := 6
const CROWD_MPS := 30.0
# Their tricks, which tests/combat_codex_test.gd leaves to this test.
const PAGES := ["bell_tip", "slag_spill", "belt_throw", "keg_back", "drum_vault"]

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
	var ledge := 0.0

	func height(x: float, _z: float) -> float:
		return ledge if x < LEDGE_X else 0.0

	func drop_point(x: float, z: float, lift := 0.0) -> Vector3:
		return Vector3(x, lift, z)


class State extends RefCounted:
	var velocity := Vector3.ZERO


class Jump extends RefCounted:
	func f(_key: String) -> float:
		return 9.0


class Events extends Node:
	@warning_ignore("unused_signal")
	signal jumped(air: bool)


class Context extends RefCounted:
	var events := Events.new()


class Ball extends Node3D:
	var class_def: Object = null
	var state := State.new()
	var tuning := Jump.new()
	# It moves by its own speed, and not where the test holds it.
	var rolls := false
	var speed: Vector3:
		get:
			return state.velocity
		set(value):
			state.velocity = value

	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return speed

	func crowd_control(_kind: String) -> bool:
		return true

	func set_velocity_now(velocity: Vector3) -> void:
		speed = velocity

	func end_smash() -> void:
		pass


# The car, that also tells how high its handle stands and whether a keg stands ready in front.
class Car extends PowderCar:
	func handle_up() -> float:
		return _handle

	func keg_in_front() -> bool:
		return _full[0] and _short[0] <= 0.0


# The drum, that also tells where its skin is and which way it faces.
class Drum extends BigDrum:
	func skin_way() -> Vector3:
		return _faces()

	func skin_middle() -> Vector3:
		return _middle()


class Holds extends Node:
	@warning_ignore("unused_signal")
	signal released(source_id: int, kind: String, reason: String)
	const PLAYER_BREAKS: Array[String] = []
	var player: Node3D
	var ctx := Context.new()
	var refunds := 0

	func gift_refund() -> void:
		refunds += 1

	func held(_unit: Node) -> bool:
		return false


class Strikes extends Node:
	var sources: Array[String] = []

	func strike(foe: Foe, _kind: String, damage: float, _part := "", source := "") -> void:
		sources.append(source)
		var _dealt: Variant = foe.take_damage(damage)


class Fleet extends Node:
	var combat := Strikes.new()
	var known: Array[String] = []

	func discover(id: String, _at: Vector3) -> void:
		known.append(id)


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
	_holds.add_child(_holds.ctx.events)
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
	for hz: int in [60, 90, 120]:
		await _powder_blow(hz)
	Engine.physics_ticks_per_second = 60
	await _keg_sent(FAST)
	await _keg_sent(SLOW)
	for yours: bool in [true, false]:
		await _broken_car(yours)
	await _empty_rack()
	await _slag_at_a_ledge()
	await _toller_left_alone()
	await _jam_with_rocks_out()
	await _boiled()
	await _called_off()
	for hz: int in [60, 90, 120]:
		await _drum_beats(hz)
		for comes: float in COMES_MPS:
			await _drum_throws(hz, comes)
		await _drum_lies_back(hz)
	Engine.physics_ticks_per_second = 60
	await _drum_jump()
	await _drum_stunned()
	await _drum_dies_holding()
	await _drum_jump_early()
	await _drum_in_a_crowd()
	for id: String in PAGES:
		_check("the logbook hears of %s" % id, id in _fleet.known)
	_arena.free()
	quit(_t.verdict())


func _check(what: String, good: bool, more := "") -> void:
	var _said: bool = _t.check(what, good, more)


func _eq(what: String, got: Variant, want: Variant) -> void:
	var _said: bool = _t.eq(what, got, want)


func _near(what: String, got: float, want: float, off: float) -> void:
	var _said: bool = _t.near(what, got, want, off)


func _tick() -> void:
	if _ball.rolls:
		_ball.global_position += _ball.speed / Engine.physics_ticks_per_second
	else:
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
	_fleet.combat.sources.clear()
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


# Whose blow the crew took since this machine came: its own, or the player's. False when nobody was struck.
func _blow_is(own: bool) -> bool:
	var sources := _fleet.combat.sources
	return not sources.is_empty() and sources.all(func(source: String) -> bool: return (source in Combat.BY_ITSELF) == own)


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
	_check("toller %d Hz: a ring that a ram set off is the player's blow" % hz, _blow_is(false), str(_fleet.combat.sources))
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
	_check("pourer: slag is its own blow", _blow_is(true), str(_fleet.combat.sources))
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
	_check("tail loader: the rock is its own blow", _blow_is(true), str(_fleet.combat.sources))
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


func _powder_blow(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var car := Car.new()
	_attacker(car, "powder_car")
	var warned: bool = await _until(func() -> bool: return car.phase == car.Phase.WARN)
	var foe := _bystander(car)
	var off := INF
	while car.phase == car.Phase.WARN:
		var mark := car.telegraph() as Telegraph
		if car.keg != null and mark != null:
			off = ((car.keg.global_position - mark.center) * Vector3(1.0, 0.0, 1.0)).length()
		await _tick()
	_check("powder car %d Hz: the keg lies in the middle of its mark before the blow" % hz, warned and off <= HOME_M, "%.3f m off" % off)
	_check("powder car %d Hz: the handle is down in the tick of the blow" % hz, car.phase == car.Phase.LIVE and car.handle_up() <= HOME_M, "%.3f m up" % car.handle_up())
	var _done: bool = await _until(func() -> bool: return car.phase == car.Phase.ROAM)
	_eq("powder car %d Hz: the blow hits the ball once" % hz, _hits, 1)
	_check("powder car %d Hz: the blow hurts another machine" % hz, _hurt(foe))
	_check("powder car %d Hz: the keg is its own blow" % hz, _blow_is(true), str(_fleet.combat.sources))
	await _clear([car, foe])


# A ball that touches the keg where it lies, at this speed, with another machine in its way.
func _keg_sent(speed: Vector3) -> void:
	var car := Car.new()
	_attacker(car, "powder_car")
	var home := _ball_at
	var lies: bool = await _until(func() -> bool: return car.keg != null and car.attack_progress() > 0.7)
	var foe := _bystander(car)
	foe.global_position = car.keg.global_position + speed.normalized() * IN_THE_WAY_M
	_ball_at = car.keg.global_position
	_ball.speed = speed
	for i in 3:
		await _tick()
	if speed == FAST:
		_check("fast ball: it sends the keg, and the car is stunned", lies and car.sent == 1 and car.stunned() and car.telegraph() == null)
		var rings: Array[Telegraph] = []
		for node in root.find_children("*", "Node3D", true, false):
			var mark := node as Telegraph
			if mark != null and mark.visible:
				rings.append(mark)
		_check(
			"fast ball: the mark where the keg comes down is the player's own, not danger",
			rings.size() == 1 and ThreatGrammar.stance(rings[0].color) == ThreatGrammar.STANCE_OWNED, str(rings)
		)
		var _came: bool = await _until(func() -> bool: return _hurt(foe), 1.5)
		_check("fast ball: the keg goes off on the machine in its way", _hurt(foe))
		_check("fast ball: that is the player's blow", _blow_is(false), str(_fleet.combat.sources))
		_eq("fast ball: it is not hurt and keeps its speed", [_hits, _ball.speed], [0, FAST])
	else:
		_check("slow ball: it does not send the keg", lies and car.sent == 0 and car.keg != null and not car.stunned())
	_ball_at = home
	_ball.speed = Vector3.ZERO
	car.break_attack()
	await _clear([car, foe])


# Kegs and their rings that lie in the world by themselves.
func _loose() -> int:
	return _arena.get_children().filter(func(node: Node) -> bool: return node is PowderKeg or node is Telegraph).size()


# Broken by the player, or by its own crew.
func _broken_car(yours: bool) -> void:
	var car := Car.new()
	_attacker(car, "powder_car")
	var home := _ball_at
	var foe := _bystander(car)
	foe.global_position = car.global_position + Vector3(0.0, 0.0, 2.5)
	_ball_at = car.global_position + Vector3(0.0, 0.0, -2.5)
	var others := _loose()
	if yours:
		car.note_hand()
	var _dealt: Variant = car.take_damage(car.max_hp * 10.0)
	var spilled := [car.spilled, _loose() - others]
	_eq("broken car: every keg comes down, each with its ring", spilled, [KEGS, KEGS * 2])
	var _gone: bool = await _until(func() -> bool: return false, SPILL_GONE_S)
	_check("broken car: the kegs hurt another machine", _hurt(foe))
	_check("broken car: its kegs are the player's blow only if the player broke it, %s" % yours, _blow_is(not yours), str(_fleet.combat.sources))
	_eq("broken car: they do not hurt the ball", _hits, 0)
	_eq("broken car: nothing of it stays", [is_instance_valid(car), _loose()], [false, others])
	_ball_at = home
	await _clear([foe])


# Seconds between the warnings, the last one after the rack ran empty.
func _empty_rack() -> void:
	var waits: Array[float] = []
	for crowd: bool in [false, true]:
		var car := Car.new()
		_attacker(car, "powder_car")
		if crowd:
			_into_crowd(car)
		for i in KEGS:
			var _thrown: bool = await _until(func() -> bool: return car.kegs_out > i)
			var _over: bool = await _until(func() -> bool: return car.phase == car.Phase.ROAM)
		var ready := [car.keg_in_front(), car.warned]
		waits.append(await _seconds(func() -> bool: return car.warned > KEGS))
		_eq("empty rack%s: no keg in front, no warning" % (" in a crowd" if crowd else ""), ready, [false, KEGS])
		_check("empty rack%s: it warns again when a keg stands in front, no sooner" % (" in a crowd" if crowd else ""),
			car.warned > KEGS and car.keg_in_front() and waits[-1] > car.rest_seconds + SPARE_S, "after %.2f s" % waits[-1])
		await _clear([car])
	_near("empty rack: the wait in a crowd, as alone", waits[1], waits[0], SPARE_S)


func _slag_at_a_ledge() -> void:
	var home := _ball_at
	_ground.ledge = LEDGE_M
	_ball_at = home + Vector3.UP * LEDGE_M
	var unit := Pourer.new()
	_attacker(unit, "pourer")
	var _warned: bool = await _until(func() -> bool: return unit.phase == unit.Phase.WARN)
	var mark := unit.telegraph() as Telegraph
	var in_strip := mark != null and mark.center.distance_to(home) < mark.length
	var marked := mark != null and mark.contains(_ball_at)
	var slag: Slag = unit.slag
	var _ran: bool = await _until(func() -> bool: return slag.lies() and slag.front() >= slag.length, 3.0)
	for i in 30:
		await _tick()
	_eq("ledge: a ball on it is in the strip, outside the mark, and is not burned", [in_strip, marked, slag.contains(_ball_at), _hits], [true, false, false, 0])
	var picture := slag.get_child(0) as MeshInstance3D
	var least := INF
	for corner in picture.mesh.get_faces():
		least = minf(least, slag.from.x + corner.x)
	_check("ledge: no slag lies on it", least >= LEDGE_X - ROW_M and least < slag.from.x, "as far as %.2f" % least)
	_ball_at = home + Vector3.RIGHT * (LEDGE_X + 2.0)
	for i in 3:
		await _tick()
	_check("ledge: a ball before it is burned", slag.contains(_ball_at) and _hits > 0, "hits %d" % _hits)
	_ground.ledge = 0.0
	_ball_at = home
	await _clear([unit])


func _toller_left_alone() -> void:
	var bell := Toller.new()
	_attacker(bell, "toller")
	var foe := _bystander(bell)
	var apart: Array[float] = []
	var _first: bool = await _until(func() -> bool: return bell.tolls > 0)
	for blow: int in [2, 3]:
		var from := Engine.get_physics_frames()
		var _next: bool = await _until(func() -> bool: return bell.tolls >= blow, BLOWS_APART_S * 2.0)
		apart.append(float(Engine.get_physics_frames() - from) / Engine.physics_ticks_per_second)
	_check("toller left alone: strikes again soon", bell.tolls == 3 and apart.max() <= BLOWS_APART_S, "%.2f s and %.2f s apart" % apart)
	_check("toller left alone: the ring is its own blow", _blow_is(true), str(_fleet.combat.sources))
	await _clear([bell, foe])


func _rocks_shown(unit: TailLoader) -> int:
	return unit.find_children("Rock*", "MeshInstance3D", true, false).filter(func(rock: MeshInstance3D) -> bool: return rock.visible).size()


func _jam_with_rocks_out() -> void:
	var unit := TailLoader.new()
	_attacker(unit, "tail_loader")
	var home := _ball_at
	var late := 1.0 - 0.2 / unit.WARN
	var _late: bool = await _until(func() -> bool: return unit.phase == unit.Phase.WARN and unit.attack_progress() >= late)
	var out := _rocks_shown(unit)
	_ball_at = unit.global_position * 2.0 - home
	_ball_at.y = home.y
	await _tick()
	unit.on_struck("ram", "", {})
	await _tick()
	_check("tail loader: jammed with its rocks in the air, it shows none", out == 3 and unit.jams == 1 and _rocks_shown(unit) == 0,
		"%d in the air, %d after" % [out, _rocks_shown(unit)])
	_ball_at = home
	await _clear([unit])


func _boiled() -> void:
	var unit := Pourer.new()
	_attacker(unit, "pourer")
	var home := _ball_at
	var _warned: bool = await _until(func() -> bool: return unit.phase == unit.Phase.WARN)
	_ball_at = unit.global_position * 2.0 - home
	_ball_at.y = home.y
	await _tick()
	unit.on_struck("ram", "", {})
	await _tick()
	_check("pourer: a ram from behind boils it, and that is the player's blow", unit.boiled == 1 and _hurt(unit) and _blow_is(false), str(_fleet.combat.sources))
	_ball_at = home
	await _clear([unit])


func _called_off() -> void:
	var unit := Pourer.new()
	_attacker(unit, "pourer")
	var foe := _bystander(unit)
	foe.max_hp = 1.0e6
	foe.hp = foe.max_hp
	var slag: Slag = unit.slag
	var hot: bool = await _until(func() -> bool: return _hits > 0 and _hurt(foe) and slag.contains(_ball_at))
	unit.drop_everything()
	# So it does not begin a new pour.
	unit.set_physics_process(false)
	var before := [_hits, foe.hp]
	var gone: bool = await _until(func() -> bool: return not slag.lies(), SPILL_GONE_S)
	_check("called off: hot slag burns neither ball nor machine any more", hot and [_hits, foe.hp] == before, "%s, before %s" % [[_hits, foe.hp], before])
	_check("called off: the slag is soon gone", hot and gone)
	await _clear([unit, foe])


func _drum_beats(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var home := _ball_at
	for beside: bool in [false, true]:
		var drum := Drum.new()
		_attacker(drum, "big_drum")
		var warned: bool = await _until(func() -> bool: return drum.phase == drum.Phase.WARN)
		var foe := _bystander(drum)
		var knocks := foe.knocks
		if beside:
			_ball_at = home + Vector3.BACK * BESIDE_M
		var ticks := 0
		var marked := true
		var last := INF
		while drum.phase == drum.Phase.WARN and ticks < hz * 3:
			var lane := drum.telegraph() as Telegraph
			marked = marked and lane != null and lane.contains(_ball_at) != beside
			last = drum.tipped
			await _tick()
			ticks += 1
		if beside:
			_eq("big drum %d Hz: a ball beside the lane is not hit" % hz, [marked, drum.beats, _hits], [true, 1, 0])
		else:
			_check("big drum %d Hz: its lane is marked all through the warning" % hz, warned and marked)
			_near("big drum %d Hz: seconds from the mark to the beat" % hz, float(ticks) / hz, drum.WARN, 2.5 / hz)
			_check("big drum %d Hz: the skin is upright before the beat" % hz, absf(last) <= UPRIGHT, "%.3f off" % last)
			var _over: bool = await _until(func() -> bool: return drum.phase == drum.Phase.ROAM)
			_eq("big drum %d Hz: the beat hits a ball in the lane once" % hz, [drum.beats, _hits], [1, 1])
			_check("big drum %d Hz: the beat shoves another machine, as its own blow" % hz, _hurt(foe) and foe.knocks > knocks and _blow_is(true), str(_fleet.combat.sources))
		_ball_at = home
		await _clear([drum, foe])


# A drum that stands upright after its beat, with the ball out of its way.
func _drum_up() -> Drum:
	var drum := Drum.new()
	_attacker(drum, "big_drum")
	var _beat: bool = await _until(func() -> bool: return drum.beats > 0)
	_fleet.combat.sources.clear()
	_hits = 0
	_holds.refunds = 0
	return drum


# The ball comes at the skin's middle, from so far before it.
func _comes_at(drum: Drum, speed: Vector3, from_m: float) -> void:
	_ball.global_position = drum.skin_middle() - speed.normalized() * from_m
	_ball.speed = speed
	_ball.rolls = true


# Plays until the skin has let the ball go again.
func _let_go(drum: Drum) -> bool:
	var met: bool = await _until(func() -> bool: return drum.thrown > 0, 1.0)
	for i in ceili(drum.PRESS_S * Engine.physics_ticks_per_second) + 2:
		await _tick()
	return met


func _ball_rests() -> void:
	_ball.rolls = false
	_ball.speed = Vector3.ZERO


func _drum_throws(hz: int, comes: float) -> void:
	Engine.physics_ticks_per_second = hz
	var drum: Drum = await _drum_up()
	var way := drum.skin_way()
	var side := way.cross(Vector3.UP)
	var foe := _bystander(drum)
	foe.global_position = drum.global_position + side * FOE_AT
	_comes_at(drum, side * SIDE_MPS - way * comes, 3.0)
	var met: bool = await _let_go(drum)
	var label := "big drum %d Hz, %.0f m/s: " % [hz, comes]
	_near(label + "the skin throws the ball back", _ball.speed.dot(way), maxf(drum.LEAST_THROW, comes * 0.9), NEAR_MPS)
	_near(label + "its sideways speed stays", _ball.speed.dot(side), SIDE_MPS, NEAR_MPS)
	_eq(label + "one throw, and no health lost", [met, drum.thrown, _hits], [true, 1, 0])
	_check(label + "the boom hurts another machine, as the player's blow", _hurt(foe) and _blow_is(false), str(_fleet.combat.sources))
	_ball_rests()
	await _clear([drum, foe])


func _drum_lies_back(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var drum := Drum.new()
	_spawn(drum, "big_drum")
	var _stands: bool = await _until(func() -> bool: return drum.is_on_floor(), 1.0)
	var ahead := drum.global_basis.orthonormalized().z
	_comes_at(drum, Vector3.DOWN * 12.0, 3.0)
	var met: bool = await _let_go(drum)
	_check("big drum %d Hz: a ball that falls on the skin is thrown up and out" % hz, met and drum.phase == drum.Phase.ROAM and _ball.speed.y > 5.0 and _ball.speed.dot(ahead) > 3.0, str(_ball.speed))
	_ball_rests()
	await _clear([drum])


func _drum_jump() -> void:
	for late: bool in [false, true]:
		var drum: Drum = await _drum_up()
		_comes_at(drum, drum.skin_way() * -COMES_MPS[0], 3.0)
		var _met: bool = await _let_go(drum)
		if late:
			var _waited: bool = await _until(func() -> bool: return false, drum.JUMP_S)
		var thrown := _ball.speed
		_holds.ctx.events.jumped.emit(true)
		if late:
			_eq("big drum: a late jump is a jump like any other", [drum.vaults, _holds.refunds, _ball.speed], [0, 0, thrown])
		else:
			_check("big drum: a jump right after the throw takes it along and refunds", drum.vaults == 1 and _holds.refunds == 1 and _ball.speed.length() >= thrown.length() - NEAR_MPS and _ball.speed.y > 1.0 and _ball.speed.dot(thrown) > 0.0, "%s, thrown %s" % [_ball.speed, thrown])
		_ball_rests()
		await _clear([drum])


func _drum_stunned() -> void:
	var drum: Drum = await _drum_up()
	drum.stagger()
	var comes := drum.skin_way() * -COMES_MPS[0]
	_comes_at(drum, comes, 3.0)
	for i in 20:
		await _tick()
	_eq("big drum: stunned it throws nobody", [drum.stunned(), drum.thrown, _ball.speed], [true, 0, comes])
	_ball_rests()
	await _clear([drum])


func _drum_dies_holding() -> void:
	var drum: Drum = await _drum_up()
	_comes_at(drum, drum.skin_way() * -COMES_MPS[0], 3.0)
	var met: bool = await _until(func() -> bool: return drum.thrown > 0, 1.0)
	await _tick()
	var _dealt: Variant = drum.take_damage(drum.max_hp * 10.0)
	_near("big drum: broken under the ball it still gives the throw", _ball.speed.length(), COMES_MPS[0] * 0.9, NEAR_MPS)
	await _tick()
	_ball.speed = Vector3.RIGHT
	for i in 20:
		await _tick()
	_check("big drum: broken while it holds the ball it lets it go", met and _ball.speed == Vector3.RIGHT, str(_ball.speed))
	_ball_rests()
	await _clear([drum])


# Jump is pressed while the skin still holds the ball.
func _drum_jump_early() -> void:
	var drum: Drum = await _drum_up()
	_comes_at(drum, drum.skin_way() * -COMES_MPS[0], 3.0)
	var met: bool = await _until(func() -> bool: return drum.thrown > 0, 1.0)
	_holds.ctx.events.jumped.emit(false)
	_eq("big drum: a jump on the way in waits for the throw", [met, drum.vaults], [true, 0])
	var _let: bool = await _let_go(drum)
	_check("big drum: and is taken with it", drum.vaults == 1 and _holds.refunds == 1 and _ball.speed.y > 3.0, str(_ball.speed))
	_ball_rests()
	await _clear([drum])


# Far down a crowd a machine has its turn every tenth tick. The skin still meets every ball, whichever tick it comes on.
func _drum_in_a_crowd() -> void:
	var met := 0
	for late in CROWD_BALLS:
		var drum := Drum.new()
		_spawn(drum, "big_drum")
		var _stands: bool = await _until(func() -> bool: return drum.is_on_floor(), 1.0)
		# It lies there and does not start a beat of its own.
		drum.attack_range = 0.0
		drum.walk_speed = 0.0
		_into_crowd(drum)
		_ball.rolls = true
		_ball.speed = Vector3.ZERO
		_ball.global_position = drum.skin_middle() + drum.skin_way() * 40.0
		for i in 12 + late:
			await _tick()
		_comes_at(drum, drum.skin_way() * -CROWD_MPS, 14.0)
		var came: bool = await _let_go(drum)
		met += int(came)
		_crowded = null
		_ball_rests()
		await _clear([drum])
	_eq("big drum: in a crowd its skin meets every ball", met, CROWD_BALLS)
