# smoke: solo fixed-fps=60 timeout=420s
extends SceneTree

# What a guard's machine shows after a charge that missed: counter.look_on_after_miss() on the real brute in the running
# game, at 60, 90 and 120 steps a second.
# (a) asked for it, the model looks along its charge for the time asked, hangs, without the mark of a stun, and then
#     looks round to the ball;
# (b) unasked, it looks round at once and does not hang, and both take the same steps and strike in the same moment;
# (c) a charge that hits the ball leaves no open back;
# (d) a wind-up that comes early finds the model turning straight to its mark, never away from it, and one that comes
#     after a shorter pause finds it there already.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Counter := preload("res://src/combat/counter.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const AWAY_M := 11.0
const ALONG := 0.97

var _t := T.new("guard_open_back_test")
var _game
var _lane := Vector3.ZERO
var _hz := 60
var _hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	EnemyMotion.headless_idle = true
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.ctx.rng.seed = 17
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _ticks(3)
	var spawn: Vector3 = _game.ctx.terrain.spawn_point(1)
	_lane = _game.ctx.terrain.drop_point(spawn.x, spawn.z + 6.0, 1.05)
	var normal := Engine.physics_ticks_per_second
	for hz in RATES:
		_hz = hz
		Engine.physics_ticks_per_second = hz
		await _miss()
		await _hit()
		await _early()
	Engine.physics_ticks_per_second = normal
	EnemyMotion.headless_idle = false
	_game.free()
	quit(_t.verdict())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _clear() -> void:
	_game.combat.fleet.holds.clear()
	for group in ["enemy", "enemy_shot", "telegraph"]:
		for node in get_nodes_in_group(group):
			if is_instance_valid(node):
				node.free()
	root.remove_meta(AttackBudget.LAST_META)
	root.remove_meta(AttackBudget.VOLLEY_META)


# The ball stands there, but was rolling just before, so an attack need not wait for its turn.
func _put_ball(at: Vector3) -> void:
	_game.player.body().freeze = false
	_game.player.reset_to(at, Vector3(14.0, 0.0, 0.0))
	await physics_frame
	_game.player.reset_to(at)
	_game.player.body().freeze = true


func _seen(brute) -> Vector3:
	var front: Vector3 = brute.crowd_model_root().global_basis.z
	return Vector3(front.x, 0.0, front.z).normalized()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# How far the model leans off the ground it stands on, in degrees.
func _hang(brute) -> float:
	return rad_to_deg(brute.crowd_model_root().global_basis.y.angle_to(brute.get_floor_normal() if brute.is_on_floor() else Vector3.UP))


func _on_ground(at: Vector3) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.z, 1.05)


func _until(brute, phase: int, seconds := 3.0) -> void:
	for i in roundi(seconds * _hz):
		await physics_frame
		if brute.phase == phase:
			return


# A brute that has just ended a charge, and the way it went. `dodged`: the ball stepped aside in time.
func _charged(asked: bool, dodged := true, pause := 0.0) -> Array:
	_clear()
	# Which way it walks round the ball depends on how many stood there before.
	_game.ctx.root.set_meta("counter_spawn_serial", 0)
	var brute = _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(_lane.x + AWAY_M, _lane.z, 1.8))
	brute.hp = 100000.0
	if asked:
		brute.look_on_after_miss(PartGuard.OPEN_BACK_S)
	# Only one that has slammed charges.
	await _put_ball(_on_ground(brute.global_position + Vector3.RIGHT * 4.0))
	brute.prime_attack()
	await _until(brute, Counter.Phase.LIVE)
	await _until(brute, Counter.Phase.ROAM)
	await _put_ball(_on_ground(brute.global_position + Vector3.LEFT * AWAY_M))
	brute.prime_attack()
	await _until(brute, Counter.Phase.WARN)
	if pause > 0.0:
		brute.rest_seconds = pause
	_hits = 0
	brute.hit_player.connect(func(_damage: float, _push: Vector3): _hits += 1)
	var way: Vector3 = _flat(_game.player.shown_position() - brute.global_position).normalized()
	if dodged:
		_game.player.reset_to(_on_ground(brute.global_position + way * 16.0 + way.cross(Vector3.UP) * 5.5))
	await _until(brute, Counter.Phase.ROAM)
	_t.check("%d Hz: it slammed, charged and ended on clear ground" % _hz, [brute.slams, brute.charges, brute.charge_crashes] == [1, 1, 0], str([brute.slams, brute.charges, brute.charge_crashes]))
	return [brute, way]


func _miss() -> void:
	var tracks := []
	for asked: bool in [true, false]:
		var made: Array = await _charged(asked)
		var brute = made[0]
		var way: Vector3 = made[1]
		var along := 0
		var turned := -1
		var hangs: Array[float] = []
		var marked := false
		var track := PackedVector3Array()
		for i in 5 * _hz:
			if brute.phase != Counter.Phase.ROAM:
				break
			track.append(brute.global_position)
			var front := _seen(brute)
			if along == i and front.dot(way) > ALONG:
				along += 1
			if turned < 0 and front.dot(_flat(_game.player.shown_position() - brute.global_position).normalized()) > ALONG:
				turned = i
			if i > 0.4 * _hz and i < 1.1 * _hz:
				hangs.append(_hang(brute))
			marked = marked or brute.diegetic_status_active("stagger")
			await physics_frame
		tracks.append(track)
		var looked := float(along) / _hz
		var hung: float = hangs.reduce(func(sum: float, one: float): return sum + one, 0.0) / hangs.size()
		if asked:
			_t.check("(a) %d Hz: the back stays open for the time asked" % _hz, absf(looked - PartGuard.OPEN_BACK_S) < 0.1, "%.3f s" % looked)
			_t.check("(a) %d Hz: then it looks round to the ball" % _hz, turned > along and float(turned - along) / _hz < 0.6, "%.3f s later" % (float(turned - along) / _hz))
			_t.check("(a) %d Hz: it hangs, less than the 24 degrees of a stunned one, and wears no mark" % _hz, hung > 9.0 and hung < 19.0 and not marked, "%.1f degrees" % hung)
			_t.check("(a) %d Hz: upright again before it strikes" % _hz, absf(_hang(brute)) < 10.0, "%.1f degrees" % _hang(brute))
		else:
			_t.check("(b) %d Hz: unasked it looks round at once and stands up" % _hz, looked < 0.12 and hung < 8.0, "%.3f s, %.1f degrees" % [looked, hung])
	var apart := 0.0
	for i in mini(tracks[0].size(), tracks[1].size()):
		apart = maxf(apart, tracks[0][i].distance_to(tracks[1][i]))
	_t.check("(b) %d Hz: the same steps and the same pause" % _hz, apart < 0.05 and absi(tracks[0].size() - tracks[1].size()) <= 1 and tracks[0].size() < 5 * _hz,
		"%.3f m apart, %d and %d ticks to the next strike" % [apart, tracks[0].size(), tracks[1].size()])


func _hit() -> void:
	var made: Array = await _charged(true, false)
	_t.check("(c) %d Hz: a charge that hit the ball leaves no open back" % _hz, _hits == 1 and not made[0].looking_on(), "%d hits" % _hits)


func _early() -> void:
	for pause: float in [0.0, 1.1]:
		var made: Array = await _charged(true, true, pause)
		var brute = made[0]
		var way: Vector3 = made[1]
		# In its back, where the wind-up has farthest to turn.
		await _put_ball(_on_ground(brute.global_position - way * 5.0))
		await _ticks(roundi(0.2 * _hz))
		_t.check("(d) %d Hz, pause %.1f: it still shows its back" % [_hz, pause], brute.looking_on() and _seen(brute).dot(way) > ALONG)
		if pause == 0.0:
			brute.prime_attack()
		await _until(brute, Counter.Phase.WARN)
		var mark: Vector3 = _flat(_game.player.shown_position() - brute.global_position).normalized()
		var first := _seen(brute).angle_to(mark)
		var off := first
		var away := 0.0
		var late := 0.0
		for i in roundi(0.8 * _hz):
			await physics_frame
			var now := _seen(brute).angle_to(mark)
			away = maxf(away, now - off)
			off = now
			if i >= roundi(0.6 * _hz):
				late = maxf(late, now)
		_t.check("(d) %d Hz, pause %.1f: the warning turns the model straight to its mark" % [_hz, pause],
			brute.phase == Counter.Phase.WARN and away < 0.12 and late < 0.25, "%.2f rad at first, %.3f away, %.3f left after 0.6 s" % [first, away, late])
		if pause > 0.0:
			_t.check("(d) %d Hz, pause %.1f: it had looked round before" % [_hz, pause], first < 0.25, "%.2f rad" % first)
