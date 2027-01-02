# smoke: timeout=150s fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
# slow: each ball rolls up to its ring in real steps, at 60, 90 and 120 Hz and five speeds
extends SceneTree

# guards: src/combat/burrower.gd _wants_attack attack_lead _commit _head_off _follow_ring _go_live
# guards: src/combat/ground_striker.gd _may_head_off has_the_turn _is_fast _crossing _reaches
# PLANT --plant-ignored -> [90 Hz, 16 m/s: a ring comes], [90 Hz, 30 m/s: a ring comes], [90 Hz, 45 m/s: a ring comes]
# PLANT --plant-at-the-ball -> [90 Hz, 30 m/s: the ring lies ahead of the ball]
# PLANT --plant-straight -> [90 Hz, 16 m/s in a bend: the ring lies where the bend leads]
# PLANT --plant-short -> [90 Hz, 30 m/s: the ring stands 1.2 s]
# PLANT --plant-all-at-once -> [90 Hz: one at a time heads the ball off]
# PLANT --plant-keeps-its-turn -> [90 Hz: the second waits until the first may strike again]
# PLANT --plant-any-height -> [down a drop: no ring for a spot over 4 m off the ball's floor]
# PLANT --plant-any-way -> [past it: no ring for a spot over 30 m from it]
#
# A burrower heads off a ball at cruise or faster. Its ring stands for 1.2 s where the ball will be if it keeps its speed
# and its turn. A ball that keeps on is hit once. One that steers aside, jumps or brakes is not. One burrower at a time
# does it, for a ball on the floor only, and to a spot near enough and about as high as the ball. A slam or a thrown
# machine stops it. A slow ball meets the two old attacks with their own warnings.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlantLines := preload("res://tests/support/plant_lines.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const BURROWER := "res://src/combat/burrower.gd"
const STRIKER := "res://src/combat/ground_striker.gd"
# The design. Written down here, not read from the code.
const WARNS_S := 1.2
const SLOW_RING_S := 1.0
const SLOW_LANE_S := 0.9
const UP_S := 1.2
const RESTS_S := 3.0
const REACH_M := 30.0
const STEP_M := 4.0
const OFF_M := 1.5
const ASIDE_MPS := 7.0
const SEEN_S := 0.35
const JUMPS_AT := 0.72
const SPEEDS: Array[float] = [16.0, 30.0, 45.0]
# A long flat stretch of the yard, rolled along x.
const START := Vector2(-105.0, -62.0)
# The next one is there this soon once the way is free: sooner than one that has just come.
const SOON_S := 1.0
const BEND := 0.6


class YardGame extends Game:
	func _chosen_table() -> GDScript:
		return YardTable


var game: YardGame
var t := T.new("burrower_head_off_test")
var source := Intent.Scripted.new()
var units: Array[Node3D] = []
# By machine: which mark it shows, since which tick, and whether the ball was fast then.
var marks := {}
# By machine: the tick from which it may strike.
var wakes := {}
var hits: Array[Dictionary] = []
var fast_hits := 0
var unwarned: Array[String] = []
var pinned: Array[int] = []


func _initialize() -> void:
	PlantLines.lay({
		"--plant-ignored": [STRIKER, " and _reaches(_crossing())\n", " and false\n"],
		"--plant-at-the-ball": [STRIKER, "PackPressure.predict(target, HEAD_OFF_WARN)", "PackPressure.predict(target, 0.0)"],
		"--plant-straight": [STRIKER, "PackPressure.predict(target, HEAD_OFF_WARN)", "target.ball_position() + target.planar_velocity() * HEAD_OFF_WARN"],
		"--plant-short": [STRIKER, "const HEAD_OFF_WARN := 1.2\n", "const HEAD_OFF_WARN := 0.8\n"],
		"--plant-all-at-once": [STRIKER, "func has_the_turn() -> bool:\n	return phase != Phase.ROAM or _rest > 0.0", "func has_the_turn() -> bool:\n	return false"],
		"--plant-keeps-its-turn": [BURROWER, "-> bool:\n	remove_from_group(HEADING_OFF)\n", "-> bool:\n"],
		"--plant-any-height": [STRIKER, " and absf(spot.y - ball.y) <= HEAD_OFF_STEP", ""],
		"--plant-any-way": [STRIKER, ".length() <= HEAD_OFF_REACH", ".length() <= INF"],
	})
	_run.call_deferred()


func _run() -> void:
	await _boot()
	var old_rate := Engine.physics_ticks_per_second
	for rate: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		for mps in SPEEDS:
			# The ways out at every speed once, and at one speed in the other two rates.
			await _heads_off("%d Hz, %.0f m/s" % [rate, mps], mps, rate == 90 or mps == 30.0)
		await _one_at_a_time("%d Hz" % rate)
	Engine.physics_ticks_per_second = 90
	await _in_a_bend("90 Hz, 16 m/s in a bend")
	await _slow_ball("90 Hz")
	await _next_after("the first is killed", func(first: Node3D) -> void: first.take_damage(first.hp))
	await _next_after("the first is taken away", func(first: Node3D) -> void: first.free())
	# One that waited in the pool would keep its turn there.
	t.check("a burrower that is gone never waits in the pool", not game.combat.horde_pool.is_poolable_kind("burrower"))
	await _off_the_floor()
	await _spots()
	await _slammed()
	await _thrown_at()
	await _mixed_speeds()
	t.check("nobody is hit at cruise without the whole warning", fast_hits > 0 and unwarned.is_empty(), "%d hits at cruise, unwarned %s" % [fast_hits, unwarned])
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
	game.events.enemy_pinned.connect(func(victim: Node3D, _damage: float) -> void: pinned.append(victim.get_instance_id()))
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
	marks.clear()
	wakes.clear()
	hits.clear()
	pinned.clear()
	source.hold = {}


func _rate() -> float:
	return float(Engine.physics_ticks_per_second)


func _ticks(seconds: float) -> int:
	return ceili(seconds * _rate())


func _spawn(x: float, z: float, rest := 0.3) -> Node3D:
	var unit: Node3D = game.combat.spawn_enemy("burrower", game.ctx.terrain.drop_point(x, z, 0.5))
	unit.hp = 1000000.0
	wakes[unit.get_instance_id()] = Engine.get_physics_frames() + _ticks(rest)
	unit.hit_player.connect(_on_hit.bind(unit))
	units.append(unit)
	return unit


func _on_hit(_amount: float, _shove: Vector3, unit: Node3D) -> void:
	hits.append({"by": unit, "tick": Engine.get_physics_frames()})
	if game.player.speed_tier() < SpeedTier.CRUISE:
		return
	fast_hits += 1
	var mark: Dictionary = marks.get(unit.get_instance_id(), {})
	var stood := 0.0 if mark.is_empty() else (Engine.get_physics_frames() - int(mark.since)) / _rate()
	var wants := INF if mark.is_empty() else float(mark.wants)
	if stood < wants - 1.5 / _rate():
		unwarned.append("%.3f s of %.1f s" % [stood, wants])


# One step. Every mark that is new is written down.
func _tick() -> void:
	await physics_frame
	for unit: Variant in units:
		if not is_instance_valid(unit):
			continue
		var id: int = unit.get_instance_id()
		if Engine.get_physics_frames() >= int(wakes.get(id, 0)) and wakes.erase(id):
			unit.prime_attack()
		var tele: Node3D = unit.telegraph()
		if tele == null:
			marks.erase(id)
		elif not marks.has(id) or marks[id].mark != tele.get_instance_id():
			var fast: bool = game.player.speed_tier() >= SpeedTier.CRUISE
			var ring: bool = tele.shape == Telegraph.Shape.RING
			marks[id] = {"mark": tele.get_instance_id(), "since": Engine.get_physics_frames(),
				"wants": (WARNS_S if fast else SLOW_RING_S) if ring else SLOW_LANE_S}


func _rest_at(x: float, z: float) -> void:
	source.hold = {}
	game.player.reset_to(game.ctx.terrain.drop_point(x, z, 1.05))
	for i in _ticks(0.3):
		await physics_frame


func _push(velocity: Vector3) -> void:
	var body: RigidBody3D = game.player.body()
	body.linear_velocity = Vector3(velocity.x, body.linear_velocity.y, velocity.z)


static func _flat(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()


# Rolls along x past one burrower until its burst and a little longer. `does`: keeps, steers, jumps, brakes.
func _play(mps: float, does: String) -> Dictionary:
	_clear_away()
	await _rest_at(START.x, START.y)
	var unit := _spawn(START.x + mps * (WARNS_S + 0.4), START.y + 8.0)
	var velocity := Vector3(mps, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05), velocity)
	var out := {"ring": false, "ahead": 0.0, "off": INF, "stood": 0.0, "keeps": INF, "hits": 0}
	var due := Vector3.INF
	var centre := Vector3.INF
	var pressed := false
	var shown := 0
	for i in _ticks(1.5):
		await _tick()
		if unit.telegraph() != null:
			break
		_push(velocity)
	if unit.telegraph() == null:
		return out
	out.ring = true
	centre = unit.telegraph().center
	due = game.player.ball_position() + velocity * WARNS_S
	out.ahead = centre.x - game.player.ball_position().x
	out.off = _flat(centre, due)
	while unit.phase == unit.Phase.WARN and shown < _ticks(3.0):
		var share := shown / (_rate() * WARNS_S)
		match does:
			"keeps":
				_push(velocity)
			"steers":
				_push(velocity + (Vector3.BACK * ASIDE_MPS if shown >= _ticks(SEEN_S) else Vector3.ZERO))
			"jumps":
				_push(velocity)
				if share >= JUMPS_AT and not pressed:
					pressed = true
					source.hold = {"jump_held": true}
					source.press = {"jump_pressed": true}
			"brakes":
				if shown >= _ticks(SEEN_S):
					source.hold = {"brake_held": true}
				else:
					_push(velocity)
		await _tick()
		shown += 1
	out.stood = shown / _rate()
	out.keeps = _flat(unit.global_position, game.player.ball_position())
	source.hold = {}
	for i in _ticks(1.0 if does == "keeps" else 0.3):
		await _tick()
	out.hits = hits.size()
	return out


func _heads_off(label: String, mps: float, dodges: bool) -> void:
	var kept := await _play(mps, "keeps")
	t.check(label + ": a ring comes", kept.ring, str(kept))
	t.check(label + ": the ring lies ahead of the ball", kept.ahead > mps * WARNS_S - OFF_M, "%.1f m" % kept.ahead)
	t.check(label + ": the ring stands 1.2 s", absf(kept.stood - WARNS_S) <= 1.001 / _rate(), "%.3f s" % kept.stood)
	t.check(label + ": it bursts where a ball that keeps on is", kept.off <= OFF_M and kept.keeps <= OFF_M, "%.2f m off the way, %.2f m from the ball" % [kept.off, kept.keeps])
	t.check(label + ": a ball that keeps on is hit once", kept.hits == 1, "%d hits" % kept.hits)
	for does: String in ["steers", "jumps", "brakes"] if dodges else []:
		var dodged := await _play(mps, does)
		t.check("%s: a ball that %s is not hit" % [label, {"steers": "steers aside", "jumps": "jumps", "brakes": "brakes hard"}[does]],
			dodged.ring and dodged.hits == 0, str(dodged))


# The ball has turned for a second when the burrower may strike.
func _in_a_bend(label: String) -> void:
	_clear_away()
	await _rest_at(START.x, START.y)
	var velocity := Vector3(16.0, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05), velocity)
	var unit := _spawn(START.x + 18.0, START.y + 18.0, 1.2)
	var turn := BEND / _rate()
	var ring := false
	for i in _ticks(4.0):
		await _tick()
		if unit.telegraph() != null and not ring:
			ring = true
		if ring and unit.phase != unit.Phase.WARN:
			break
		# Positive from x towards z.
		velocity = velocity.rotated(Vector3.UP, -turn)
		_push(velocity)
	var off := _flat(unit.global_position, game.player.ball_position())
	t.check(label + ": the ring lies where the bend leads", ring and unit.bursts == 1 and off <= OFF_M, "%.2f m from the ball at the burst" % off)


# Rolls 40 m again and again past three burrowers that could all reach its way.
func _three() -> void:
	_clear_away()
	await _rest_at(START.x, START.y)
	for i in 3:
		_spawn(START.x + 35.0 + i * 4.0, START.y + 6.0 + i * 5.0)


func _again(mps: float) -> void:
	var velocity := Vector3(mps, 0.0, 0.0)
	if game.player.ball_position().x > START.x + 40.0 or game.player.ball_position().x < START.x - 5.0:
		game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05), velocity)
	else:
		_push(velocity)
	await _tick()


func _striking() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for unit: Variant in units:
		if is_instance_valid(unit) and not unit.is_dead() and unit.phase != unit.Phase.ROAM:
			out.append(unit)
	return out


func _first_ring() -> Node3D:
	for i in _ticks(2.0):
		await _again(16.0)
		if not _striking().is_empty():
			return _striking()[0]
	return null


func _one_at_a_time(label: String) -> void:
	await _three()
	var first := await _first_ring()
	if not t.check(label + ": (premise) one of three heads the ball off", first != null):
		return
	var most := 1
	var second_s := INF
	var down_s := INF
	for i in _ticks(WARNS_S + UP_S + RESTS_S + SOON_S):
		await _again(16.0)
		var now := _striking()
		most = maxi(most, now.size())
		if down_s == INF and first.phase == first.Phase.ROAM:
			# Out of reach, or it would be the first again. The ball may have rammed it down before its time was over.
			down_s = (i + 1) / _rate()
			first.global_position += Vector3(0.0, 0.0, -70.0)
		if now.any(func(unit: Node3D) -> bool: return unit != first):
			second_s = (i + 1) / _rate()
			break
	t.check(label + ": one at a time heads the ball off", most == 1, "%d at once" % most)
	t.check(label + ": the second waits until the first may strike again", second_s < INF and second_s - down_s >= RESTS_S - 2.0 / _rate(),
		"%.2f s after the first, which went down after %.2f s and rests %.1f s" % [second_s, down_s, RESTS_S])


func _next_after(label: String, ends: Callable) -> void:
	await _three()
	var first := await _first_ring()
	if not t.check(label + ": (premise) it heads the ball off", first != null):
		return
	for i in _ticks(WARNS_S * 0.5):
		await _again(16.0)
	t.check(label + ": (premise) the others wait", _striking() == [first], "%d strike" % _striking().size())
	units.erase(first)
	ends.call(first)
	var next_s := INF
	for i in _ticks(SOON_S):
		await _again(16.0)
		if not _striking().is_empty():
			next_s = (i + 1) / _rate()
			break
	t.check(label + ": the next one may", next_s <= SOON_S, "after %.2f s" % next_s)


func _off_the_floor() -> void:
	var velocity := Vector3(16.0, 0.0, 0.0)
	_clear_away()
	# In the air: it hangs 6 m up for as long as it rolls past.
	await _rest_at(START.x, START.y)
	var unit := _spawn(START.x + 30.0, START.y + 8.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 6.0), velocity)
	var drew := 0
	for i in _ticks(1.5):
		await _tick()
		(game.player.body() as RigidBody3D).linear_velocity = velocity
		drew += int(unit.telegraph() != null)
	t.check("a fast ball in the air draws none", drew == 0 and not game.player.state.grounded, "%d steps with a ring" % drew)
	# On a bank: the yard's rim, rolled along at one height.
	_clear_away()
	var x := 120.0
	while x < 169.0 and _steep(x) < 0.65:
		x += 0.25
	await _rest_at(x - 20.0, -20.0)
	unit = _spawn(x - 12.0, 5.0)
	game.player.reset_to(game.ctx.terrain.drop_point(x, -20.0, 1.2), Vector3(0.0, 0.0, 16.0))
	drew = 0
	var banked := 0
	for i in _ticks(1.5):
		await _tick()
		# Just so much into the bank that it stays on it.
		(game.player.body() as RigidBody3D).linear_velocity = Vector3((x - game.player.ball_position().x) * 4.0, -1.0, 16.0)
		var state: RefCounted = game.player.state
		banked += int(state.grounded and state.contact_normal.y < 0.9 and game.player.speed_tier() >= SpeedTier.CRUISE)
		drew += int(unit.telegraph() != null)
	t.check("a fast ball on a bank draws none", banked > _ticks(0.8) and drew == 0, "%d steps on the bank, %d with a ring" % [banked, drew])


func _steep(x: float) -> float:
	return (game.ctx.terrain.height(x + 0.5, 0.0) - game.ctx.terrain.height(x - 0.5, 0.0)) as float


# How far the spot lies from the ball's floor, and how far from the burrower.
func _spot_now(unit: Node3D) -> Vector2:
	var ball: Vector3 = game.player.ball_position()
	var spot: Vector3 = ball + game.player.planar_velocity() * WARNS_S
	return Vector2(absf(game.ctx.terrain.height(spot.x, spot.z) - game.ctx.terrain.height(ball.x, ball.z)), _flat(unit.global_position, spot))


# Rolls on. The burrower wakes once the spot lies in `window` (height off the ball's floor, metres from the burrower),
# and is watched for as long as it does. Returns whether it showed a ring, and for how long it could have.
func _wakes_for(window: Rect2, from: Vector2, way: Vector3, at: Vector2, seconds: float) -> Dictionary:
	_clear_away()
	await _rest_at(from.x, from.y)
	var unit := _spawn(at.x, at.y)
	wakes.clear()
	unit.set_physics_process(false)
	game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.y, 1.05), way * 16.0)
	var out := {"ring": false, "steps": 0}
	for i in _ticks(seconds):
		await _tick()
		_push(way * 16.0)
		if unit.telegraph() != null:
			out.ring = true
			break
		var state: RefCounted = game.player.state
		if i < _ticks(0.2) or not state.grounded or state.contact_normal.y < 0.92:
			if out.steps > 0:
				break
		elif window.has_point(_spot_now(unit)):
			if out.steps == 0:
				unit.set_physics_process(true)
				unit.prime_attack()
			out.steps += 1
		elif out.steps > 0:
			break
	return out


func _spots() -> void:
	var near := REACH_M - 1.0
	var over := Rect2(STEP_M + 0.5, 0.0, 20.0, near)
	var level := await _wakes_for(Rect2(0.0, 0.0, 0.5, near), Vector2(60.0, 20.0), Vector3.BACK, Vector2(66.0, 50.0), 1.0)
	t.check("before a drop: a ring for a spot on its floor", level.ring, str(level))
	var down := await _wakes_for(over, Vector2(60.0, 20.0), Vector3.BACK, Vector2(66.0, 50.0), 2.2)
	t.check("down a drop: no ring for a spot over 4 m off the ball's floor", down.steps > _ticks(0.5) and not down.ring, str(down))
	var low := await _wakes_for(Rect2(2.2, 0.0, 1.5, near), Vector2(60.0, 64.0), Vector3.BACK, Vector2(66.0, 95.0), 2.2)
	t.check("up a slope: a ring for a spot up to 4 m over the ball's floor", low.ring, str(low))
	var up := await _wakes_for(over, Vector2(60.0, 64.0), Vector3.BACK, Vector2(66.0, 100.0), 2.2)
	t.check("up a slope: no ring for a spot over 4 m off the ball's floor", up.steps > _ticks(0.3) and not up.ring, str(up))
	var by := Vector2(START.x + 70.0, START.y + 5.0)
	var reached := await _wakes_for(Rect2(0.0, REACH_M - 4.0, 1.0, 3.0), START, Vector3.RIGHT, by, 3.0)
	t.check("past it: a ring for a spot up to 30 m from it", reached.ring, str(reached))
	var past := await _wakes_for(Rect2(0.0, REACH_M + 1.0, 1.0, 40.0), START, Vector3.RIGHT, by, 3.0)
	t.check("past it: no ring for a spot over 30 m from it", past.steps > _ticks(0.5) and not past.ring, str(past))


# Rolls until the burrower is so far into its warning.
func _under_way(share: float) -> Node3D:
	_clear_away()
	await _rest_at(START.x, START.y)
	var unit := _spawn(START.x + 30.0, START.y + 8.0)
	var velocity := Vector3(16.0, 0.0, 0.0)
	game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05), velocity)
	for i in _ticks(3.0):
		await _tick()
		_push(velocity)
		if unit.phase == unit.Phase.WARN and unit.attack_progress() >= share:
			return unit
	return null


func _slammed() -> void:
	var unit := await _under_way(0.5)
	if not t.check("a slam: (premise) it is under way below the ground", unit != null and unit.hidden):
		return
	game.events.slammed.emit(unit.global_position + Vector3(6.0, 0.0, 0.0), 1.0, 1.0)
	t.check("a slam 6 m beside the mound does nothing", not unit.is_dead())
	game.events.slammed.emit(unit.global_position, 1.0, 1.0)
	t.check("a slam on the mound kills it", unit.is_dead() and unit.slam_kills == 1)
	for i in _ticks(WARNS_S):
		await _tick()
		_push(Vector3(16.0, 0.0, 0.0))
	t.check("and its burst never comes", hits.is_empty(), "%d hits" % hits.size())


# A wreck and a machine that lives fly at the mound, from the side the ball is not on.
func _thrown_at() -> void:
	for alive: bool in [false, true]:
		var what := "a thrown machine" if alive else "a thrown wreck"
		var unit := await _under_way(0.5)
		if not t.check(what + ": (premise) the mound is under way", unit != null and unit.hidden):
			continue
		t.check(what + ": a throw goes for the mound", game.combat.machine_throw.meets.call(unit))
		var id := unit.get_instance_id()
		var from: Vector3 = unit.global_position + Vector3(0.0, 0.0, 5.0)
		var hp: float = unit.hp
		if alive:
			var carrier: Node3D = game.combat.spawn_enemy("chaser", from)
			units.append(carrier)
			carrier.hp = 1000.0
			carrier.redirect_knock(Vector3.FORWARD, 30.0)
		else:
			game.combat.bowl_body(from, Vector3.FORWARD * 30.0, 1.0)
		var below := false
		for i in _ticks(0.5):
			await _tick()
			_push(Vector3(16.0, 0.0, 0.0))
			if id in pinned:
				below = unit.hidden
				break
		t.check(what + " hits the mound below the ground", below and unit.hp < hp, "pinned %s, hp down %.0f" % [id in pinned, hp - unit.hp])


func _slow_ball(label: String) -> void:
	for attack: String in ["burst", "wall_skim"]:
		_clear_away()
		await _rest_at(START.x, START.y)
		var unit := _spawn(START.x + 12.0, START.y + 6.0)
		unit.next_attack = attack
		var shown := 0
		var ring := false
		for i in _ticks(5.0):
			await _tick()
			_push(Vector3(6.0, 0.0, 0.0))
			if unit.phase == unit.Phase.WARN:
				ring = unit.telegraph().shape == Telegraph.Shape.RING
				shown += 1
			elif shown > 0:
				break
		var wants := SLOW_RING_S if attack == "burst" else SLOW_LANE_S
		t.check("%s: a slow ball meets the old %s with %.1f s of warning" % [label, attack, wants],
			ring == (attack == "burst") and absf(shown / _rate() - wants) <= 1.001 / _rate(), "%s, %.3f s" % ["ring" if ring else "lane", shown / _rate()])


# Fast and slow by turns, past three that hardly rest: what hits it at cruise has shown its mark for the whole time.
func _mixed_speeds() -> void:
	await _three()
	var clock := 0.0
	while clock < 10.0:
		await _again(20.0 if fmod(clock, 2.6) < 1.7 else 7.0)
		clock += 1.0 / _rate()
		for unit in units:
			if unit.phase == unit.Phase.ROAM:
				unit.prime_attack()
