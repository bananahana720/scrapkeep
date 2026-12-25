# smoke: solo fixed-fps=60 timeout=420s
extends SceneTree

# What a guard's machine shows after a charge that missed: counter.look_on_after_miss() on the real brute in the running
# game, at 60, 90 and 120 steps a second.
# (a) asked for it, the model looks along its charge for the time asked, hangs, without the mark of a stun, and then
#     looks round to the ball;
# (b) unasked, it looks round at once and does not hang, and both take the same steps and strike in the same moment;
# (c) a charge that hits the ball leaves no open back;
# (d) a wind-up that comes early finds the model turning straight to its mark, never away from it, and one that comes
#     after a shorter pause finds it there already;
# (e) a charge that is broken off is no miss: no open back and no puff of steam, nor when the machine is put away;
# (f) held on a line it leans as any other machine does, and does not hang as well;
# (g) the real post (part_guard.gd) in the running game: its guard misses, a ram into the open back takes the part off
#     and closes it;
# (h) hooked off at any moment of a warning, the model still faces the mark when the strike comes.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const Counter := preload("res://src/combat/counter.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const PartGuard := preload("res://src/world/part_guard.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")

const RATES: Array[int] = [60, 90, 120]
const AWAY_M := 11.0
const ALONG := 0.97
const PUFF := "steam_puff"
const LEFT_AT: Array[float] = [0.1, 0.25, 0.55]

var _t := T.new("guard_open_back_test")
var _game
var _lane := Vector3.ZERO
var _hz := 60
var _hits := 0
var _post: PartGuard
var _posts := 0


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
		await _broken_off()
		await _on_the_line()
		await _rammed()
		for left_at: float in LEFT_AT:
			await _hooked_off(left_at)
	Engine.physics_ticks_per_second = normal
	EnemyMotion.headless_idle = false
	_game.free()
	quit(_t.verdict())


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _clear() -> void:
	if is_instance_valid(_post):
		_post.free()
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


# The same with the slope it stands on taken out, which turns what one sees of a heading by some degrees.
func _heading(brute) -> Vector3:
	var model: Basis = brute.crowd_model_root().global_basis.orthonormalized()
	return _flat(Quaternion(model.y, Vector3.UP) * model.z).normalized()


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


# How many puffs of steam the machine's world has made. The pool counts them round and round.
func _puffs(world: Node) -> int:
	return int(world.get_meta("_fx_burst_pools", {}).get(PUFF, {}).get("next", 0))


# The guard of a real post, wearing its part.
func _guard():
	await _put_ball(_on_ground(_lane))
	_posts += 1
	_post = PartGuard.new()
	_game.world.add_child(_post)
	_post.setup(_game.ctx, {"id": "open_back_%d" % _posts, "enemy": "plated_brute", "at": [_lane.x + AWAY_M, _lane.z], "wears": "missing_half"}, true)
	_game.ctx.calm = false
	for i in _hz:
		if _post.state == PartGuard.WORN:
			break
		await physics_frame
	_game.ctx.calm = true
	return _post.guard


# A brute that has just ended a charge, and the way it went. `dodged`: the ball stepped aside in time.
func _charged(asked: bool, dodged := true, pause := 0.0, posted := false) -> Array:
	var made: Array = await _charging(asked, dodged, pause, posted)
	var brute = made[0]
	await _until(brute, Counter.Phase.ROAM)
	_t.check("%d Hz: it slammed, charged and ended on clear ground" % _hz, [brute.slams, brute.charges, brute.charge_crashes] == [1, 1, 0], str([brute.slams, brute.charges, brute.charge_crashes]))
	return made


# The same up to the first tick of the charge.
func _charging(asked: bool, dodged := true, pause := 0.0, posted := false) -> Array:
	_clear()
	# A part the ball takes counts its health anew, and a dead ball is attacked by nobody.
	_game.run.set_max_hp(99999.0)
	# Which way it walks round the ball depends on how many stood there before.
	_game.ctx.root.set_meta("counter_spawn_serial", 0)
	var brute = await _guard() if posted else _game.combat.spawn_enemy("plated_brute", _game.ctx.terrain.drop_point(_lane.x + AWAY_M, _lane.z, 1.8))
	brute.hp = 100000.0
	if asked and not posted:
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
	await _until(brute, Counter.Phase.LIVE)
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


func _broken_off() -> void:
	var ways := {
		"nothing": func(_brute): pass,
		"a stagger": func(brute): brute.stagger(),
		"a break": func(brute): brute.break_attack(),
		"a knockdown": func(brute): brute.knockdown(0.2),
		"the pool": func(brute): brute.reset_for_pool(),
	}
	for how: String in ways:
		var made: Array = await _charging(true)
		var brute = made[0]
		var world: Node = brute.world_root
		await _ticks(roundi(0.3 * _hz))
		var before := _puffs(world)
		_t.check("(e) %d Hz, %s: in the middle of its charge" % [_hz, how], brute.is_charging())
		ways[how].call(brute)
		if how == "nothing":
			await _until(brute, Counter.Phase.ROAM)
			_t.check("(e) %d Hz: a miss opens the back and puffs once" % _hz, brute.looking_on() and _puffs(world) != before)
		else:
			_t.check("(e) %d Hz, %s: no open back and no puff" % [_hz, how], brute.phase == Counter.Phase.ROAM and not brute.looking_on() and _puffs(world) == before,
				"looking on %s, puffs %d to %d" % [brute.looking_on(), before, _puffs(world)])


func _on_the_line() -> void:
	var brute = (await _charged(true))[0]
	await _ticks(roundi(0.4 * _hz))
	var free := _hang(brute)
	brute.on_reaction_line("latched_body", brute, brute.global_position, "")
	await _ticks(roundi(0.3 * _hz))
	var held := _hang(brute)
	_t.check("(f) %d Hz: it hangs while its back is open, and on the line only leans" % _hz,
		brute.looking_on() and free > 9.0 and absf(held - brute.LINE_LEAN) < 3.0, "%.1f degrees, then %.1f" % [free, held])


func _rammed() -> void:
	var made: Array = await _charged(true, true, 0.0, true)
	var brute = made[0]
	var way: Vector3 = made[1]
	_t.check("(g) %d Hz: the post's own guard shows its back" % _hz, _post.state == PartGuard.WORN and brute.looking_on() and _seen(brute).dot(way) > ALONG)
	_game.player.body().freeze = false
	_game.player.reset_to(_on_ground(brute.global_position - way * 7.0), way * 18.0)
	for i in _hz:
		if _post.state != PartGuard.WORN:
			break
		await physics_frame
	_t.check("(g) %d Hz: a ram into it takes the part off, and the back closes" % _hz, _post.state != PartGuard.WORN and not brute.looking_on() and not brute.is_dead(), "state %d" % _post.state)


func _hooked_off(left_at: float) -> void:
	var made: Array = await _charged(true, true, 0.0, true)
	var brute = made[0]
	await _put_ball(_on_ground(brute.global_position - (made[1] as Vector3) * 5.0))
	brute.prime_attack()
	await _until(brute, Counter.Phase.WARN)
	var mark: Vector3 = _flat(_game.player.shown_position() - brute.global_position).normalized()
	await _ticks(roundi(left_at * _hz))
	var body: Vector3 = _flat(brute.global_basis.z).normalized()
	_game.ctx.events.harpoon_bit.emit(brute.get_meta(Augments.WORN)[0], brute.global_position)
	var off := _post.state != PartGuard.WORN
	await _until(brute, Counter.Phase.LIVE)
	_t.check("(h) %d Hz: hooked off %.2f s into the warning, it faces the mark at the strike" % [_hz, left_at], off and rad_to_deg(_heading(brute).angle_to(mark)) < 5.0,
		"off %s; the body had %.0f degrees to go; at the strike the model is %.1f and the body %.1f degrees off" % [off, rad_to_deg(body.angle_to(mark)), rad_to_deg(_heading(brute).angle_to(mark)), rad_to_deg(_flat(brute.global_basis.z).normalized().angle_to(mark))])
