# smoke: solo timeout=1200s fixed-fps=360
extends SceneTree

# Whoever cannot attack does not keep the others waiting, through a real Game on the Dam, at 60, 90 and
# 120 physics ticks a second:
#   away      the first in the queue counts as far because 40 others are nearer, though still in range: the
#             next books its hit within the stage's gap
#   held      the same with one hung from a magnet, and with one frozen where it stands
#   slow      one that asks only every 16 ticks keeps its place
#   begun     a blow already begun keeps its turn and its landing time when its owner goes far
#   shoved    a hit that shoves the ball out of reach for a moment costs nobody a booked place, a ball that
#             rolls away frees them all, and one still out of reach when its warning is due gives its place up
#   restless  one that went near and far 20 times in 10 s attacks once it stays near
#   crowd     50 machines round a ball that stands for a minute: never 5 s without a hit while three are
#             within 12 m, and no two hits closer nor more booked at once than the stage allows
# Planted faults, each of which must fail: --plant-far lets a far machine keep its place, --plant-stunned
# one that is held or frozen, --plant-gives-up lets a chaser give its place up the moment the ball is out of reach.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# As hard as a hit shoves a ball that still counts as stopped, and a ball that rolls off.
const SHOVE_MPS := 8.0
const ROLLS_MPS := 16.0
const AWAY_M := 170.0
# The game tells near from far only among more than eight machines.
const BYSTANDERS := 10
# More than the game steps near and in the middle distance, so whoever stands behind them counts as far.
const RING := 40
# More than may book on a ball that still rolls.
const BLOCKERS := 12
const CROWD := 50
const CROWD_RATES := [60, 120]
const STAND_S := 60.0
const QUIET_S := 5.0
const NEAR_M := 12.0
const NEAR_COUNT := 3
# A shell or a lunge lands within a few ticks of its booking.
const SPACING_SLACK_S := 0.07

var _test := T.new("attack_queue_test")
var _game
var _source := Intent.Scripted.new()
var _spot := Vector3.ZERO
var _rate := 90
var _hits := 0
var _held: Array = []
var _frozen: Array = []
var _blockers: Array = []
# Who waited on the last tick, with the ticket held then.
var _tickets := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.world.process_mode = Node.PROCESS_MODE_DISABLED
	_game.run.set_max_hp(999999.0)
	_game.events.player_hit.connect(func(amount: float, _by: String): _hits += int(amount > 0.0))
	var at: Vector3 = _game.ctx.terrain.spawn_point(1)
	_spot = Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + Tuning.RADIUS, at.z)
	_source.hold = {"brake_held": true}
	for i in BLOCKERS + 2:
		var blocker := Node3D.new()
		root.add_child(blocker)
		_blockers.append(blocker)
	Engine.max_physics_steps_per_frame = 8
	var only := OS.get_cmdline_user_args()
	for rate in RATES if not "--crowd" in only else []:
		_rate = rate
		Engine.physics_ticks_per_second = rate
		for kind in ["lobber", "bola_thrower"]:
			await _next_in_line(kind, "far")
		await _next_in_line("lobber", "hung")
		await _next_in_line("bola_thrower", "frozen")
		await _slow_asker()
		for kind in ["lobber", "bola_thrower", "chaser"]:
			await _begun(kind)
		await _shoved()
		await _restless()
	for rate in CROWD_RATES if not "--lines" in only else []:
		_rate = rate
		Engine.physics_ticks_per_second = rate
		await _crowd()
	_game.free()
	quit(_test.verdict())


func _tick(count := 1) -> void:
	for i in count:
		await physics_frame
		if _game.player.ball_position().distance_to(_spot) > 4.0:
			_game.player.reset_to(_spot)
		_game.run.hp = 999999.0
		for unit in _held:
			unit.hang(unit.global_position, Basis.IDENTITY, 1.0 / _rate)
		_plant()


func _plant() -> void:
	var far := T.plant_active("--plant-far")
	var stunned := T.plant_active("--plant-stunned")
	if not far and not stunned:
		return
	for unit in _tickets:
		if not is_instance_valid(unit) or unit.is_dead() or unit.is_in_group(AttackBudget.ATTACKING):
			continue
		if (far and unit.lod_tier == EnemyBase.LodTier.FAR) or (stunned and (unit in _held or unit in _frozen)):
			unit.add_to_group(AttackBudget.WAITING)
			unit.set_meta(AttackBudget.WAITING, _tickets[unit])
			unit.set_meta(AttackBudget.ASKED_META, LandingBook.now())
	_tickets.clear()
	for unit in get_nodes_in_group(AttackBudget.WAITING).filter(func(u): return u is EnemyBase):
		_tickets[unit] = unit.get_meta(AttackBudget.WAITING)


func _clear() -> void:
	seed(20261224)
	_held.clear()
	_frozen.clear()
	_tickets.clear()
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _tick(3)
	AttackBudget.reset_tree(self)
	_game.player.reset_to(_spot)
	# Long enough for the ball to count as stopped.
	await _tick(_rate * 3 / 2)


# On one side of the ball, so nobody stands in the way out it is left.
func _spawn(kind: String, yaw: float, away: float):
	_game.ctx.calm = true
	var at := _spot + Vector3(sin(yaw), 0.0, cos(yaw)) * away
	at.y = _game.ctx.terrain.height(at.x, at.z) + 1.6
	var unit = _game.combat.spawn_enemy(kind, at)
	_game.ctx.calm = false
	return unit


func _bystanders() -> void:
	for i in BYSTANDERS:
		_spawn("chaser", TAU * i / BYSTANDERS, AWAY_M)


# Set down on the ground at rest, or it would keep the speed of a fall.
func _move_to(unit, away: float, yaw := 0.0) -> void:
	var at := _spot + Vector3(sin(yaw), 0.0, cos(yaw)) * away
	unit.global_position = Vector3(at.x, _game.ctx.terrain.height(at.x, at.z) + 1.6, at.z)
	unit.velocity = Vector3.ZERO


# Every booking taken, so whoever wants to attack has to queue.
func _block() -> void:
	for blocker in _blockers.slice(0, BLOCKERS):
		blocker.global_position = _spot
		LandingBook.claim(blocker, 2.0)


func _unblock() -> void:
	for blocker in _blockers:
		LandingBook.cancel(blocker)


func _waits(unit) -> bool:
	return is_instance_valid(unit) and unit.is_in_group(AttackBudget.WAITING)


func _booked(unit) -> bool:
	return is_instance_valid(unit) and (unit.is_in_group(AttackBudget.ATTACKING) or not LandingBook.entry_of(unit).is_empty())


# One of `kind` and at least one of two chasers queue, `kind` in front. Then it cannot attack any more.
func _next_in_line(kind: String, how: String) -> void:
	var first
	var others: Array = []
	var ring: Array = []
	var queued := false
	# A machine that is pushed about while it waits may not come to ask. The scene is then set up again.
	for attempt in 3:
		await _clear()
		ring.clear()
		# They stand frozen, so none of them asks or walks.
		if how == "far":
			for i in RING:
				ring.append(_spawn("chaser", TAU * i / RING, 60.0))
				ring[i].set_hitstop_frozen(true)
		first = _spawn(kind, 0.0, 16.0)
		others = [_spawn("chaser", -0.5, 8.0), _spawn("chaser", 0.5, 8.0)]
		for i in _rate * 8:
			_block()
			await _tick()
			if not is_instance_valid(first):
				break
			queued = first.is_in_group(AttackBudget.WAITING) and others.any(_waits)
			if queued:
				break
		if queued:
			break
	var label := "%d Hz, %s %s" % [_rate, kind, how]
	if not _test.check(label + ": it queues and so does another", queued):
		return
	first.set_meta(AttackBudget.WAITING, 0)
	_tickets[first] = 0
	match how:
		"far":
			for i in RING:
				_move_to(ring[i], 11.0 + i % 3, TAU * i / RING)
			for i in _rate * 2:
				_block()
				await _tick()
				if first.lod_tier == EnemyBase.LodTier.FAR:
					break
			_test.eq(label + ": the game counts it as far", first.lod_tier, EnemyBase.LodTier.FAR)
		"hung":
			_held.append(first)
		"frozen":
			first.set_hitstop_frozen(true)
			_frozen.append(first)
	if how != "far":
		for i in ceili(_rate * (AttackBudget.LAPSE_S + 0.1)):
			_block()
			await _tick()
	_unblock()
	var gap: float = LandingBook.STAGES[0].gap
	var took := -1.0
	for i in _rate * 4:
		await _tick()
		if others.any(_booked):
			took = float(i + 1) / _rate
			break
	_test.check(label + ": the next one books within the stage's gap", took >= 0.0 and took <= gap, "%.2f s, gap %.2f s" % [took, gap])


func _slow_asker() -> void:
	await _clear()
	var slow: Node3D = _blockers[BLOCKERS]
	var quick: Node3D = _blockers[BLOCKERS + 1]
	slow.global_position = LandingBook.ball_at()
	_block()
	AttackBudget.ask(slow, 1.0)
	var first := ""
	for i in _rate * 4:
		await _tick()
		# Right by the ball nobody stands in the way out, wherever a late shell has pushed it.
		slow.global_position = LandingBook.ball_at()
		quick.global_position = LandingBook.ball_at()
		if i < _rate * 3:
			_block()
		else:
			_unblock()
		AttackBudget.ask(quick, 1.0)
		if not LandingBook.entry_of(quick).is_empty():
			first = "quick"
			break
		if i % 16 == 15:
			AttackBudget.ask(slow, 1.0)
		if not LandingBook.entry_of(slow).is_empty():
			first = "slow"
			break
	_test.eq("%d Hz: one that asks every 16 ticks keeps its place" % _rate, first, "slow")
	for asker in [slow, quick]:
		AttackBudget.forget(asker)


# Three chasers on one side of a stopped ball, every place booked and no blow begun.
func _three_booked() -> Array:
	var units: Array = []
	for attempt in 3:
		await _clear()
		units = [-0.4, 0.0, 0.4].map(func(yaw: float): return _spawn("chaser", yaw, 8.0))
		for i in _rate * 3:
			await _tick()
			if units.all(_holds_place):
				return units
	return []


func _holds_place(unit) -> bool:
	return is_instance_valid(unit) and not unit.is_in_group(AttackBudget.ATTACKING) and not LandingBook.entry_of(unit).is_empty()


func _shoved() -> void:
	var label := "%d Hz, the ball is shoved" % _rate
	for push in [SHOVE_MPS, ROLLS_MPS]:
		var units: Array = await _three_booked()
		if not _test.check(label + ": three have a place booked", units.size() == 3):
			return
		var beyond := 0
		_game.player.reset_to(_game.player.ball_position(), Vector3.FORWARD * push)
		for i in ceili(_rate * 0.25):
			await _tick()
			for unit in units:
				var out: bool = unit.strike_point().distance_to(unit.global_position) >= unit.LUNGE_RANGE
				beyond += int(out)
				if out and T.plant_active("--plant-gives-up"):
					AttackBudget.withdraw(unit)
		if push == SHOVE_MPS:
			_test.check(label + ": it is beyond reach for a moment", beyond > 0 and LandingBook.stopped(), "%d ticks" % beyond)
			_test.eq(label + ": everybody keeps its place", units.filter(_booked).size(), 3)
		else:
			_test.eq("%d Hz, the ball rolls away: every place is free" % _rate, units.filter(_booked).size(), 0)
	var units: Array = await _three_booked()
	if not _test.check(label + ": three have a place booked again", units.size() == 3):
		return
	var far = units[0]
	_move_to(far, 26.0, -0.4)
	var kept := 0
	var begun := false
	for i in _rate * 8:
		await _tick()
		if far.is_in_group(AttackBudget.ATTACKING):
			begun = far.global_position.distance_to(_game.player.ball_position()) > far.LUNGE_RANGE
			break
		if LandingBook.entry_of(far).is_empty():
			break
		kept += 1
	_test.check("%d Hz, out of reach when it is due: it walks after the ball first, then gives its place up without a blow" % _rate, kept > 3 and not begun, "%d ticks" % kept)


func _begun(kind: String) -> void:
	await _clear()
	var unit = _spawn(kind, 0.0, 8.0 if kind == "chaser" else 16.0)
	var struck := [0]
	unit.attack_phase.connect(func(facts: Dictionary) -> void:
		if facts.phase == unit.PHASE_STRIKE:
			struck[0] += 1)
	for i in _rate * 10:
		await _tick()
		if unit.is_in_group(AttackBudget.ATTACKING):
			break
	var label := "%d Hz, %s goes far with its blow begun" % [_rate, kind]
	if not _test.check(label + ": it had begun", unit.is_in_group(AttackBudget.ATTACKING)):
		return
	var before := struck[0] as int
	var lands: float = LandingBook.entry_of(unit).get("tick", -1.0)
	unit.set_lod_tier(EnemyBase.LodTier.FAR)
	_test.check(label + ": it keeps its turn and its landing time",
		unit.is_in_group(AttackBudget.ATTACKING) and lands > 0.0 and is_equal_approx(LandingBook.entry_of(unit).get("tick", -1.0), lands))
	unit.set_lod_tier(EnemyBase.LodTier.NEAR)
	for i in _rate * 4:
		await _tick()
		if struck[0] > before:
			break
	_test.check(label + ": the blow comes", struck[0] > before)


func _restless() -> void:
	await _clear()
	_bystanders()
	var unit = _spawn("chaser", 0.0, 8.0)
	var changes := 0
	var tier: int = unit.lod_tier
	for turn in 20:
		_move_to(unit, AWAY_M if turn % 2 == 0 else 8.0)
		for i in _rate / 2:
			await _tick()
			changes += int(unit.lod_tier != tier)
			tier = unit.lod_tier
	_move_to(unit, 8.0)
	var took := -1.0
	for i in _rate * 8:
		await _tick()
		if unit.is_in_group(AttackBudget.ATTACKING):
			took = float(i + 1) / _rate
			break
	_test.check("%d Hz: it changed between near and far" % _rate, changes >= 19, "%d changes" % changes)
	_test.check("%d Hz: after 20 changes it attacks once it stays near" % _rate, took >= 0.0 and took <= QUIET_S, "%.2f s" % took)


func _crowd() -> void:
	await _clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var units: Array = []
	for n in CROWD:
		var kind := "lobber" if n % 10 == 3 else ("bola_thrower" if n % 10 == 7 else "chaser")
		# The throwers queue first. The chasers then close in, and the throwers count as far.
		var away := rng.randf_range(42.0, 62.0) if kind == "chaser" else rng.randf_range(34.0, 40.0)
		units.append(_spawn(kind, rng.randf() * TAU, away))
	var rules: Dictionary = LandingBook.STAGES[0]
	var quiet := 0
	var longest := 0
	var heard := _hits
	var first := _hits
	var over := 0
	var pending := 0
	var stopped := false
	var last := -1
	var closest := INF
	var in_reach := 0
	for i in int(STAND_S * _rate):
		await _tick()
		# What was booked while the ball still rolled stays booked. A stopped ball gets no more than its due.
		if stopped and LandingBook.stopped() and LandingBook.pending() > maxi(pending, int(rules.attackers)):
			over += 1
		pending = LandingBook.pending()
		stopped = LandingBook.stopped()
		var near := 0
		for unit in units:
			if is_instance_valid(unit) and not unit.is_dead() and unit.global_position.distance_to(_spot) < NEAR_M:
				near += 1
		in_reach += int(near >= NEAR_COUNT)
		quiet = quiet + 1 if near >= NEAR_COUNT and _hits == heard else 0
		longest = maxi(longest, quiet)
		if quiet == int((QUIET_S - 1.0) * _rate):
			_tell_silence(units)
		if _hits != heard:
			heard = _hits
			if last >= 0:
				closest = minf(closest, float(i - last) / _rate)
			last = i
	var label := "%d Hz, 50 machines" % _rate
	print("%s: %d hits in %d s, longest quiet %.1f s, closest two hits %.2f s, three near for %.0f s"
		% [label, _hits - first, STAND_S, float(longest) / _rate, closest, float(in_reach) / _rate])
	_test.check(label + ": three are near long enough to tell", in_reach > QUIET_S * _rate, "%.0f s" % (float(in_reach) / _rate))
	_test.check(label + ": never long without a hit", longest <= QUIET_S * _rate, "%.1f s" % (float(longest) / _rate))
	_test.check(label + ": hits keep the stage's gap", closest >= float(rules.gap) - SPACING_SLACK_S, "%.2f s" % closest)
	_test.check(label + ": no more booked on a stopped ball than the stage allows", over == 0, "%d ticks over" % over)


# Who keeps a long silence going.
func _tell_silence(units: Array) -> void:
	var waiting := get_nodes_in_group(AttackBudget.WAITING)
	waiting.sort_custom(func(a, b): return a.get_meta(AttackBudget.WAITING) < b.get_meta(AttackBudget.WAITING))
	var line := func(u) -> String: return "%s %.0f m tier %d %s" % [u.kind, u.global_position.distance_to(_spot), u.lod_tier,
		u.state_name() if u.has_method("state_name") else ("phase %s" % u.get("phase"))]
	print("silent for %.0f s: stopped %s, ball %.1f m/s, booked %d, attacking %s, waiting %d: %s, near: %s" % [QUIET_S - 1.0,
		LandingBook.stopped(), _game.player.planar_velocity().length(), LandingBook.pending(),
		get_nodes_in_group(AttackBudget.ATTACKING).map(line), waiting.size(), waiting.slice(0, 4).map(line),
		units.filter(func(u): return is_instance_valid(u) and not u.is_dead() and u.global_position.distance_to(_spot) < NEAR_M).slice(0, 8).map(line)])
