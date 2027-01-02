# smoke: timeout=150s fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
# slow: each ball rolls up to its ring in real steps, at three speeds and three rates, and two machines wait their turns out
extends SceneTree

# guards: src/combat/drill_crew.gd _wants_attack _use_core_jet _commit _go_live
# guards: src/combat/ground_striker.gd _may_head_off has_the_turn _is_fast _crossing _reaches
# PLANT --plant-ignored -> [90 Hz, 16 m/s: a ring comes], [90 Hz, 30 m/s: a ring comes], [90 Hz, 45 m/s: a ring comes]
# PLANT --plant-old-lead -> [90 Hz, 30 m/s: it lies where a ball that keeps on will be]
# PLANT --plant-tells-nobody -> [drill crew first: one at a time heads the ball off]
# PLANT --plant-no-rest -> [drill crew first: the second waits until the first may strike again]
# PLANT --plant-slow-too -> [a slow ball: the old cave-in comes up 0.8 s ahead]
# PLANT --plant-no-jet -> [a fast ball within 20 m: the jet in its turn]
#
# A drill crew heads off a ball at cruise or faster with its cave-in. The ring stands for 1.2 s where the ball will be if
# it keeps its speed and its turn. A ball that keeps on is hit once. One that steers aside or jumps is not. Of drill crews
# and burrowers together one at a time does it. A slow ball meets the old cave-in and the old jet, and within 20 m a fast
# ball still meets the jet when it is the jet's turn.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const DRILL := "res://src/combat/drill_crew.gd"
const STRIKER := "res://src/combat/ground_striker.gd"
# The design. Written down here, not read from the code.
const WARNS_S := 1.2
const JET_WARNS_S := 0.9
const SLOW_LEAD_S := 0.8
const JET_REACH_M := 20.0
const REACH_M := 30.0
const RESTS_S := 3.0
const OFF_M := 1.5
const ASIDE_MPS := 7.0
const SEEN_S := 0.35
const JUMPS_AT := 0.72
const SLOW_MPS := 6.0
# The drill crew's strike lasts 0.2 s, the burrower's 1.2 s.
const LONGEST_STRIKE_S := 1.2
# The next one is there this soon once the way is free.
const SOON_S := 1.0
const BEND := 0.6
const SPEEDS: Array[float] = [16.0, 30.0, 45.0]
# A long flat stretch of the yard, rolled along x.
const START := Vector2(-105.0, -62.0)


class YardGame extends Game:
	func _chosen_table() -> GDScript:
		return YardTable


var game: YardGame
var t := T.new("drill_head_off_test")
var source := Intent.Scripted.new()
var units: Array[Node3D] = []
# By machine: the tick from which it may strike.
var wakes := {}
var hits := 0


func _initialize() -> void:
	PlantLines.lay({
		"--plant-ignored": [DRILL, "return _on_its_feet() and _may_head_off() or ", "return "],
		"--plant-old-lead": [DRILL, "		aim = _crossing()\n", ""],
		"--plant-tells-nobody": [DRILL, "		add_to_group(HEADING_OFF)\n", ""],
		"--plant-no-rest": [STRIKER, "return phase != Phase.ROAM or _rest > 0.0", "return phase != Phase.ROAM"],
		"--plant-slow-too": [DRILL, "	if _is_fast():\n		aim", "	if true:\n		aim"],
		"--plant-no-jet": [DRILL, "(not _is_fast() or to_ball.length() <= attack_range)", "not _is_fast()"],
	})
	_run.call_deferred()


func _run() -> void:
	await _boot()
	var old_rate := Engine.physics_ticks_per_second
	for rate: int in PlantLines.rates([90, 60, 120]):
		Engine.physics_ticks_per_second = rate
		for mps in SPEEDS:
			if rate == 90 or mps == 30.0:
				await _heads_off("%d Hz, %.0f m/s" % [rate, mps], mps)
	Engine.physics_ticks_per_second = 90
	await _in_a_bend()
	await _too_far()
	await _one_at_a_time("drill crew first", "drill_crew", "burrower")
	await _one_at_a_time("burrower first", "burrower", "drill_crew")
	await _next_after_a_kill()
	await _slow_ball()
	await _jet_turn()
	Engine.physics_ticks_per_second = old_rate
	_clear_away()
	game.free()
	quit(t.verdict())


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard := Yard.hook(game, "one_chaser", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.ctx.calm = true
	game.player.source = source
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float) -> void: pass
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	# Looks and sounds decide nothing here and take half of the time.
	for node: Node in [game.audio(), game.presentation]:
		node.process_mode = Node.PROCESS_MODE_DISABLED


func _clear_away() -> void:
	for unit: Variant in units:
		if is_instance_valid(unit):
			(unit as Node3D).free()
	units.clear()
	wakes.clear()
	hits = 0
	source.hold = {}


func _rate() -> float:
	return float(Engine.physics_ticks_per_second)


func _ticks(seconds: float) -> int:
	return ceili(seconds * _rate())


func _spawn(kind: String, x: float, z: float, rest := 0.3) -> Node3D:
	var unit: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(x, z, 0.5))
	unit.hp = 1000000.0
	wakes[unit.get_instance_id()] = Engine.get_physics_frames() + _ticks(rest)
	unit.hit_player.connect(func(_amount: float, _shove: Vector3) -> void: hits += 1)
	units.append(unit)
	return unit


func _tick() -> void:
	await physics_frame
	for unit: Variant in units:
		if is_instance_valid(unit):
			var id: int = unit.get_instance_id()
			if Engine.get_physics_frames() >= int(wakes.get(id, 0)) and wakes.erase(id):
				unit.prime_attack()


# The ball starts at START with this velocity.
func _roll(velocity: Vector3) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05), velocity)


func _rest_at_start() -> void:
	_clear_away()
	_roll(Vector3.ZERO)
	for i in _ticks(0.1):
		await physics_frame


func _push(velocity: Vector3) -> void:
	var body: RigidBody3D = game.player.body()
	body.linear_velocity = Vector3(velocity.x, body.linear_velocity.y, velocity.z)


static func _flat(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()


# Rolls on until the machine shows its mark. Returns whether it did.
func _until_mark(unit: Node3D, velocity: Vector3, seconds: float) -> bool:
	for i in _ticks(seconds):
		await _tick()
		if unit.telegraph() != null:
			return true
		_push(velocity)
	return false


# Rolls along x past one drill crew until its blow and a little longer. `does`: keeps, steers, jumps.
# One whose cave-in came last has the jet next, but the ball is too far off for that here.
func _play(mps: float, does: String, bored := 0) -> Dictionary:
	await _rest_at_start()
	var unit := _spawn("drill_crew", START.x + mps * (WARNS_S + 0.4), START.y + 10.0)
	unit.bores = bored
	var velocity := Vector3(mps, 0.0, 0.0)
	_roll(velocity)
	var out := {"ring": false, "fast": false, "ahead": 0.0, "off": INF, "stood": 0.0, "keeps": INF, "hits": 0, "from": 0.0}
	if not await _until_mark(unit, velocity, 1.5):
		return out
	var centre: Vector3 = unit.telegraph().center
	var ball: Vector3 = game.player.ball_position()
	out.ring = unit.telegraph().shape == Telegraph.Shape.RING
	out.fast = game.player.speed_tier() >= SpeedTier.CRUISE
	out.from = _flat(unit.global_position, ball)
	out.ahead = centre.x - ball.x
	out.off = _flat(centre, ball + velocity * WARNS_S)
	var shown := 0
	var pressed := false
	while unit.phase == unit.Phase.WARN and shown < _ticks(3.0):
		var aside := does == "steers" and shown >= _ticks(SEEN_S)
		# Away from the machine, which stands on the other side.
		_push(velocity + (Vector3.FORWARD * ASIDE_MPS if aside else Vector3.ZERO))
		if does == "jumps" and not pressed and shown >= _rate() * WARNS_S * JUMPS_AT:
			pressed = true
			source.hold = {"jump_held": true}
			source.press = {"jump_pressed": true}
		await _tick()
		shown += 1
	out.stood = shown / _rate()
	out.keeps = _flat(centre, game.player.ball_position())
	source.hold = {}
	for i in _ticks(0.5 if does == "keeps" else 0.3):
		await _tick()
	out.hits = hits
	return out


func _heads_off(label: String, mps: float) -> void:
	var kept := await _play(mps, "keeps")
	t.check(label + ": a ring comes", kept.ring and kept.fast, str(kept))
	t.check(label + ": the ring lies ahead of the ball", kept.ahead > mps * WARNS_S - OFF_M, "%.1f m" % kept.ahead)
	t.check(label + ": it lies where a ball that keeps on will be", kept.off <= OFF_M and kept.keeps <= OFF_M,
		"%.2f m off the way, %.2f m from the ball at the blow" % [kept.off, kept.keeps])
	t.check(label + ": the ring stands 1.2 s", absf(kept.stood - WARNS_S) <= 1.001 / _rate(), "%.3f s" % kept.stood)
	t.check(label + ": a ball that keeps on is hit once", kept.hits == 1, "%d hits" % kept.hits)
	for does: String in ["steers", "jumps"]:
		var dodged := await _play(mps, does)
		t.check("%s: a ball that %s is not hit" % [label, "steers aside" if does == "steers" else "jumps"],
			dodged.ring and dodged.hits == 0, str(dodged))


# The ball has turned for a second when the drill crew may strike.
func _in_a_bend() -> void:
	await _rest_at_start()
	var velocity := Vector3(16.0, 0.0, 0.0)
	_roll(velocity)
	var unit := _spawn("drill_crew", START.x + 18.0, START.y + 18.0, 1.2)
	var centre := Vector3.INF
	for i in _ticks(4.0):
		await _tick()
		if centre == Vector3.INF and unit.telegraph() != null:
			centre = unit.telegraph().center
		if centre != Vector3.INF and unit.phase != unit.Phase.WARN:
			break
		# Positive from x towards z.
		velocity = velocity.rotated(Vector3.UP, -BEND / _rate())
		_push(velocity)
	var off := _flat(centre, game.player.ball_position())
	t.check("16 m/s in a bend: the ring lies where the bend leads", unit.bores == 1 and off <= OFF_M, "%.2f m from the ball at the blow" % off)


# Every spot on the way lies more than 30 m from it.
func _too_far() -> void:
	await _rest_at_start()
	var velocity := Vector3(16.0, 0.0, 0.0)
	_roll(velocity)
	var unit := _spawn("drill_crew", START.x + 30.0, START.y + REACH_M + 8.0)
	t.check("no ring for a spot over 30 m from it", not await _until_mark(unit, velocity, 1.0))


# Rolls 40 m again and again.
func _again() -> void:
	var velocity := Vector3(16.0, 0.0, 0.0)
	var x: float = game.player.ball_position().x
	if x > START.x + 40.0 or x < START.x - 5.0:
		_roll(velocity)
	else:
		_push(velocity)
	await _tick()


func _strikes(unit: Node3D) -> bool:
	return not unit.is_dead() and unit.phase != unit.Phase.ROAM


# Two that could both reach the ball's way. The first may strike a little sooner.
func _two(first: String, second: String) -> bool:
	await _rest_at_start()
	_roll(Vector3(16.0, 0.0, 0.0))
	_spawn(first, START.x + 35.0, START.y + 22.0, 0.3)
	_spawn(second, START.x + 43.0, START.y + 22.0, 0.5)
	for i in _ticks(2.0):
		await _again()
		if _strikes(units[0]) or _strikes(units[1]):
			break
	return _strikes(units[0]) and not _strikes(units[1])


func _one_at_a_time(label: String, first_kind: String, second_kind: String) -> void:
	if not t.check(label + ": (premise) it heads the ball off", await _two(first_kind, second_kind)):
		return
	var first := units[0]
	var second := units[1]
	var both := 0
	var second_s := INF
	var down_s := INF
	for i in _ticks(WARNS_S + LONGEST_STRIKE_S + RESTS_S + SOON_S):
		await _again()
		if down_s == INF and not _strikes(first):
			down_s = (i + 1) / _rate()
			# Out of reach, or it would be the first again.
			first.global_position += Vector3(0.0, 0.0, -70.0)
		both += int(_strikes(first) and _strikes(second))
		if second_s == INF and _strikes(second):
			second_s = (i + 1) / _rate()
			if down_s < INF:
				break
	t.check(label + ": one at a time heads the ball off", both == 0, "%d steps with both" % both)
	t.check(label + ": the second waits until the first may strike again", second_s < INF and second_s - down_s >= RESTS_S - 2.0 / _rate(),
		"it strikes after %.2f s, the first was done after %.2f s and rests %.1f s" % [second_s, down_s, RESTS_S])


func _next_after_a_kill() -> void:
	if not t.check("the first is killed: (premise) it heads the ball off", await _two("drill_crew", "burrower")):
		return
	for i in _ticks(WARNS_S * 0.5):
		await _again()
	var second := units[1]
	t.check("the first is killed: (premise) the other waits", not _strikes(second))
	var first: Node3D = units.pop_front()
	first.take_damage(first.hp)
	var next_s := INF
	for i in _ticks(SOON_S):
		await _again()
		if _strikes(second):
			next_s = (i + 1) / _rate()
			break
	t.check("the first is killed: the next one may", next_s <= SOON_S, "after %.2f s" % next_s)


# A slow ball rolls straight at the drill crew: it is still in the ring, or in the lane, at the blow.
func _slow_play(attack: String, far: float) -> Dictionary:
	await _rest_at_start()
	var velocity := Vector3(SLOW_MPS, 0.0, 0.0)
	var unit := _spawn("drill_crew", START.x + far, START.y)
	unit.next_attack = attack
	_roll(velocity)
	var out := {"mark": false, "ring": false, "slow": false, "ahead": 0.0, "stood": 0.0, "hits": 0}
	out.mark = await _until_mark(unit, velocity, 0.7)
	if not out.mark:
		return out
	out.ring = unit.telegraph().shape == Telegraph.Shape.RING
	out.slow = game.player.speed_tier() < SpeedTier.CRUISE
	if out.ring:
		out.ahead = unit.telegraph().center.x - game.player.ball_position().x
	var shown := 0
	while unit.phase == unit.Phase.WARN and shown < _ticks(3.0):
		_push(velocity)
		await _tick()
		shown += 1
	out.stood = shown / _rate()
	for i in _ticks(0.3):
		await _tick()
	out.hits = hits
	return out


func _slow_ball() -> void:
	var bore := await _slow_play("bore", 17.0)
	t.check("a slow ball: the old cave-in comes up 0.8 s ahead", bore.slow and bore.ring and absf(bore.ahead - SLOW_MPS * SLOW_LEAD_S) <= 0.5, str(bore))
	t.check("a slow ball: the old cave-in warns 1.2 s and hits once", absf(bore.stood - WARNS_S) <= 1.001 / _rate() and bore.hits == 1, str(bore))
	var jet := await _slow_play("core_jet", 17.0)
	t.check("a slow ball: the old jet warns 0.9 s and hits once",
		jet.slow and jet.mark and not jet.ring and absf(jet.stood - JET_WARNS_S) <= 1.001 / _rate() and jet.hits == 1, str(jet))
	# A machine measures to where the ball is heading, and both come closer until it is asked: still over 20 m.
	var far := await _slow_play("bore", JET_REACH_M + 16.0)
	t.check("a slow ball over 20 m off meets nothing", not far.mark, str(far))


func _jet_turn() -> void:
	for asked: bool in [false, true]:
		await _rest_at_start()
		var velocity := Vector3(16.0, 0.0, 0.0)
		var unit := _spawn("drill_crew", START.x + 18.0, START.y + 8.0)
		if asked:
			unit.next_attack = "core_jet"
		else:
			unit.bores = 1
		_roll(velocity)
		var came := await _until_mark(unit, velocity, 0.7)
		var fast: bool = game.player.speed_tier() >= SpeedTier.CRUISE
		var near := _flat(unit.global_position, game.player.ball_position())
		var lane: bool = came and unit.telegraph().shape != Telegraph.Shape.RING
		var shown := 0
		while unit.phase == unit.Phase.WARN and shown < _ticks(3.0):
			_push(velocity)
			await _tick()
			shown += 1
		t.check("a fast ball within 20 m: the jet %s" % ("when it is asked for" if asked else "in its turn"),
			fast and near <= JET_REACH_M and lane and absf(shown / _rate() - JET_WARNS_S) <= 1.001 / _rate() and unit.core_jets == 1,
			"lane %s, %.1f m off, %.3f s, %d jets" % [lane, near, shown / _rate(), unit.core_jets])
	var far := await _play(30.0, "keeps", 1)
	t.check("a fast ball over 20 m off: the cave-in, also in the jet's turn", far.ring and far.from > JET_REACH_M and far.hits == 1, str(far))
