# smoke: solo timeout=600s fixed-fps=360
extends SceneTree

# A stopped ball, through a real Game on the Dam (stage 1), pinned on a wall mount
# with five chasers round it, at 60, 90 and 120 physics ticks a second:
#   warning   every hit is booked on the ring at least the stage's warning ahead
#   spacing   no two hits land closer than the stage's gap, and no more than the
#             stage's attackers are booked at once
#   life      with the usual armour, death comes 3.5 to 4.5 s after the first hit
#   way out   no chaser stands in the open arc; one jump press at the first wedge
#             launches and takes no damage, also with the camera facing the rock
#   slope     while the pack attacks, a launch facing into a sloped mount leaves it
#   charge    a hit that lands while the slingshot charges leaves it charging
#   rolling   a hit changes a rolling ball's speed by no more than its shove
# PLANT --plant-gap -> [60 Hz: death comes 3.5 to 4.5 s after the first hit]: two hits are booked together
# PLANT --plant-cancel -> [60 Hz: a hit leaves the slingshot charging, and it still fires]: a hit throws the charge away

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const CHASERS := 5
const WATCH_S := 20.0
# The design's stage 1 life for a full-health ball with the usual armour: 7 to 9 s, at twice the blow (RunTier.BLOW_SIZE).
const LIFE_S := Vector2(3.5, 4.5)
const ARRIVE_MPS := 10.0
# How high a ball can hang and still be in a chaser\'s vault.
const PACK_REACH_M := 3.3
const UNDER_BALL_M := 2.0
# A hit lands within a few ticks of its booking: the lunge is timed from where
# the chaser stood when it started.
const SPACING_SLACK_S := 0.07
const CHASER_SHOVE := 6.32

var _test := T.new("stop_threat_test")
var _game
var _source := Intent.Scripted.new()
var _hits: Array = []
var _ticks := 0
var _rate := 90
var _death_tick := -1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(3)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.world.process_mode = Node.PROCESS_MODE_DISABLED
	_game.events.player_hit.connect(func(amount: float, source: String):
		_hits.append({"t": _now(), "tick": _ticks, "amount": amount, "source": source}))
	# Both signals arrive before _frames increments the clock.
	_game.events.player_died.connect(func(): _death_tick = _ticks)
	for rate in RATES:
		_rate = rate
		Engine.physics_ticks_per_second = rate
		Engine.max_physics_steps_per_frame = 8
		await _under_attack(rate)
		await _escape(rate, false)
		await _escape(rate, true)
		await _charging(rate)
	_slope()
	await _rolling()
	_game.free()
	quit(_test.verdict())


func _now() -> float:
	return float(_ticks) / float(_rate)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		_ticks += 1
		if T.plant_active("--plant-gap"):
			_plant_together()


# In the arc and out beyond the ball: a body walking out from directly under a
# hanging ball is not in the way of a launch.
func _blocks_the_way(at: Vector3) -> bool:
	var ball := LandingBook.ball_at()
	return LandingBook.in_exit(at) and Vector2(at.x - ball.x, at.z - ball.z).length() > UNDER_BALL_M


# Two booked hits moved onto one tick.
func _plant_together() -> void:
	var booked: Array = get_nodes_in_group("enemy").map(func(e: Node) -> Dictionary: return LandingBook.entry_of(e)).filter(
		func(entry: Dictionary) -> bool: return not entry.is_empty())
	if booked.size() >= 2:
		booked[1].tick = booked[0].tick


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await _frames(3)
	AttackBudget.reset_tree(self)


func _mount() -> Vector3:
	var terrain = _game.ctx.terrain
	var player = _game.player
	_game.ctx.calm = true
	await _clear()
	var rows: Array = terrain.map().park.park_rows
	var walls := rows.filter(func(row): return row.id == "canyon_wall_east")
	if walls.size() != 1:
		return Vector3.INF
	var wall: Dictionary = walls.front()
	var foot := float(wall.at[0]) - float(wall.size[0]) * 0.5
	# Try the middle of the wall first, then work outwards along its span.
	for i in 17:
		var fraction := float((i + 1) / 2) / 18.0 * (-1.0 if i % 2 else 1.0)
		var z := float(wall.at[1]) + fraction * float(wall.size[2])
		var x := foot - 6.0
		while x < foot + 12.0:
			for lift in [1.5, 2.0, 3.0]:
				var at := Vector3(x, terrain.height(x, z) + lift, z)
				player.reset_to(at, Vector3(ARRIVE_MPS, 0.0, 0.0))
				_source.press = {"mount_pressed": true}
				await _frames(4)
				var ball: Vector3 = player.shown_position()
				if player.kit.mounted and ball.y - terrain.height(ball.x, ball.z) <= PACK_REACH_M:
					_game.run.hp = _game.run.max_hp
					_game.run.mass = 40.0 * _game.run.scrap_per_hp
					_hits.clear()
					_source.press = {}
					_source.hold = {}
					_game.ctx.calm = false
					return player.kit.mount_point
			x += 1.0
	return Vector3.INF


func _surround(at: Vector3) -> Array:
	var terrain = _game.ctx.terrain
	var out: Array = []
	# A pack that has been chasing is already seen, so it spawns free to attack.
	_game.ctx.calm = true
	for i in CHASERS:
		var yaw := -PI * 0.5 + (float(i) - (CHASERS - 1) * 0.5) * 0.5
		var spot := at + Vector3(sin(yaw), 0.0, cos(yaw)) * 8.0
		spot.y = terrain.height(spot.x, spot.z) + 1.6
		out.append(_game.combat.spawn_enemy("chaser", spot))
	_game.ctx.calm = false
	return out


func _under_attack(rate: int) -> void:
	var at := await _mount()
	_test.check("%d Hz: the ball mounts on the Dam's east wall" % rate, at != Vector3.INF)
	if at == Vector3.INF:
		return
	_ticks = 0
	var chasers := _surround(at)
	var rules: Dictionary = LandingBook.STAGES[0]
	var first_wedge := {}
	var most := 0
	var in_the_way := 0
	var samples := 0
	_death_tick = -1
	while _now() < WATCH_S and _death_tick < 0:
		await _frames(1)
		var incoming: Array = LandingBook.incoming()
		most = maxi(most, incoming.size())
		for hit in incoming:
			if not first_wedge.has(hit.id) and hit.left <= hit.warn:
				first_wedge[hit.id] = hit.left
		if _now() > 2.0 and LandingBook.exit_open():
			samples += 1
			for chaser in chasers:
				if is_instance_valid(chaser) and chaser.state == Chaser.State.CHASE and _blocks_the_way(chaser.global_position):
					in_the_way += 1
	var died_at := float(_death_tick) / rate
	var gaps: Array = []
	for i in range(1, _hits.size()):
		gaps.append(_hits[i].t - _hits[i - 1].t)
	var first_hit: float = _hits[0].t if not _hits.is_empty() else -1.0
	var seen: Array = first_wedge.values()
	print("%d Hz: %d hits, first at %.2f s, gaps %s, died at %.2f s" % [rate, _hits.size(), first_hit,
		str(gaps.map(func(g): return snappedf(g, 0.01))), died_at])
	_test.check("%d Hz: the pack hits a stopped ball" % rate, _hits.size() >= 3, "%d hits" % _hits.size())
	_test.check("%d Hz: the first hit comes no sooner than its warning" % rate, first_hit >= rules.warn - 0.05, "first hit %.2f s after the pack arrived, warning %.1f s" % [first_hit, rules.warn])
	_test.check("%d Hz: every wedge shows for the whole warning" % rate, not seen.is_empty() and seen.min() >= rules.warn - 0.05, "shortest %.2f s of %.1f s" % [seen.min() if not seen.is_empty() else -1.0, rules.warn])
	_test.check("%d Hz: no two hits land inside the gap" % rate, not gaps.is_empty() and gaps.min() >= rules.gap - SPACING_SLACK_S, "closest %.2f s, gap %.2f s" % [gaps.min() if not gaps.is_empty() else -1.0, rules.gap])
	_test.check("%d Hz: no more than the stage's attackers are booked" % rate, most <= rules.attackers, "%d at once" % most)
	_test.check("%d Hz: waiting chasers keep the way out clear" % rate, samples > 0 and float(in_the_way) / maxf(samples, 1.0) < 0.1, "%d chaser ticks in the arc over %d ticks" % [in_the_way, samples])
	var life := float(_death_tick - int(_hits[0].tick)) / rate if not _hits.is_empty() else -1.0
	_test.check("%d Hz: death comes %.1f to %.1f s after the first hit" % [rate, LIFE_S.x, LIFE_S.y],
		not _game.run.alive() and died_at >= 0.0 and life >= LIFE_S.x and life <= LIFE_S.y, "%.2f s, %d hits" % [life if died_at >= 0.0 else -1.0, _hits.size()])
	_game.ctx.calm = true
	_game.flow.retry_stage()
	await _frames(3)


func _escape(rate: int, facing_rock: bool) -> void:
	var at := await _mount()
	var view := "camera facing the rock" if facing_rock else "camera along the wall"
	if at == Vector3.INF:
		_test.check("%d Hz: mounted to escape, %s" % [rate, view], false)
		return
	_game.camera.snap(Vector3.RIGHT if facing_rock else Vector3.BACK)
	_surround(at)
	_ticks = 0
	while _now() < 8.0 and not LandingBook.incoming().any(func(h: Dictionary) -> bool: return h.left <= h.warn):
		await _frames(1)
	var wedge_at := _now()
	_source.press = {"jump_pressed": true}
	_source.hold = {"jump_held": true}
	await _frames(roundi(rate * 0.1))
	_test.check("%d Hz: the slingshot knows the pack is on the ball, %s" % [rate, view], _game.player.kit.hemmed_in)
	_source.hold = {}
	var launched := false
	for i in roundi(rate * 4.0):
		await _frames(1)
		launched = launched or not _game.player.kit.mounted
	var gone := Vector2(_game.player.shown_position().x - at.x, _game.player.shown_position().z - at.z).length()
	_test.check("%d Hz: one press at the first wedge gets away, %s" % [rate, view], launched and gone > 10.0, "wedge at %.2f s, launched %s, %.0f m away 4 s later" % [wedge_at, launched, gone])
	_test.check("%d Hz: and takes no hit doing it, %s" % [rate, view], _hits.is_empty(), str(_hits))


func _charging(rate: int) -> void:
	var at := await _mount()
	if at == Vector3.INF:
		_test.check("%d Hz: mounted to charge" % rate, false)
		return
	var player = _game.player
	_source.press = {"jump_pressed": true}
	_source.hold = {"jump_held": true}
	await _frames(roundi(rate * 0.3))
	var charging: bool = player.kit.slingshot.charging
	player.crowd_control("knock", Vector3.UP * 20.0)
	if T.plant_active("--plant-cancel"):
		player.kit.slingshot.cancel()
	await _frames(3)
	var held_on: bool = player.kit.slingshot.charging and player.kit.mounted
	_source.hold = {}
	await _frames(3)
	_test.check("%d Hz: a hit leaves the slingshot charging, and it still fires" % rate, charging and held_on and not player.kit.mounted,
		"charging %s, after the hit %s, mounted after release %s" % [charging, held_on, player.kit.mounted])


# A rock face leaning back 30 degrees, seen head on and from along it.
func _slope() -> void:
	var normal := Vector3(cos(PI / 6.0), sin(PI / 6.0), 0.0)
	var into := Basis.looking_at(Vector3.LEFT)
	var along := Basis.looking_at(Vector3.BACK)
	var hemmed := Augments.mount_exit_direction(normal, into, true)
	var free := Augments.mount_exit_direction(normal, into)
	_test.check("facing into a sloped face, an attacked ball launches away from it", hemmed.x > 0.8 and hemmed.y > 0.4 and free.x < 0.2,
		"attacked %s, not attacked %s" % [hemmed, free])
	_test.check("looking along the face, the attack changes nothing", Augments.mount_exit_direction(normal, along, true).is_equal_approx(Augments.mount_exit_direction(normal, along)),
		"%s" % Augments.mount_exit_direction(normal, along, true))


func _rolling() -> void:
	await _clear()
	var player = _game.player
	var terrain = _game.ctx.terrain
	_game.ctx.calm = false
	_source.press = {}
	_source.hold = {}
	var at: Vector3 = terrain.spawn_point(1)
	var changes: Array = []
	for hit in [false, true]:
		player.reset_to(Vector3(at.x, terrain.height(at.x, at.z) + Tuning.RADIUS, at.z), Vector3(0.0, 0.0, -14.0))
		await _frames(20)
		var before: float = player.planar_velocity().length()
		if hit:
			player.crowd_control("knock", Vector3(1.0, 0.0, 0.0) * CHASER_SHOVE / (1.0 / _rate))
		await _frames(3)
		changes.append(player.planar_velocity().length() - before)
	_test.check("a hit changes a rolling ball's speed by no more than its shove", absf(changes[1] - changes[0]) <= CHASER_SHOVE and changes[1] > changes[0] - 1.0,
		"%.2f m/s with the hit, %.2f without" % [changes[1], changes[0]])
