# smoke: fixed-fps=90 timeout=300s
extends SceneTree
# guards: src/combat/enemy.gd needs_whole_step watch_arrival _stands_in_crowd pose_ticks on_its_feet
# guards: src/combat/counter.gd _fits_now
# guards: src/presentation/machine_body.gd _may_wait _rock_lift

# In a crowd (more than CrowdPace.FROM about) each machine costs less. What that saves, and what it may not lose:
#   arrival  one nobody has seen yet takes the crowd's steps, and is still seen or heard when it always was.
#   ranks    only one near the ball takes full steps for nothing but its place.
#   floor    one that stands still looks for its floor now and then. It still falls, and rides a floor that moves.
#   solid    far from the ball its solid parts are refitted every third step.
#   pose     a resting body far off is drawn anew every few steps. It loses no time by that.
# PLANT --plant-frames -> [90 Hz: one in view is let in after the same time of play across a pause and in slow motion]
# PLANT --plant-unseen -> [90 Hz: the ones nobody has seen take the crowd's steps]
# PLANT --plant-watch -> [60 Hz: they call out and are let in when they always were]: it then looks only when it thinks
# PLANT --plant-rank -> [90 Hz: of 12 none takes full steps for its place alone]
# PLANT --plant-near -> [90 Hz: one by the ball still takes them]
# PLANT --plant-stand -> [90 Hz: standing ones ask for their floor only now and then]
# PLANT --plant-blind -> [90 Hz: standing ones whose floor goes fall within a few steps]
# PLANT --plant-belt -> [90 Hz: on a moving floor one rides with every step]
# PLANT --plant-fit -> [90 Hz: far from the ball a solid is refitted every third step]
# PLANT --plant-fit-near -> [90 Hz: by the ball it is refitted every step]
# PLANT --plant-fit-few -> [90 Hz: with 8 it is refitted every step]
# PLANT --plant-pose -> [90 Hz: a resting body far off is posed every few steps]
# PLANT --plant-time -> [90 Hz: a pose loses no time]
# PLANT --plant-pose-near -> [90 Hz: a body near the ball is posed every step]
# PLANT --plant-pose-few -> [90 Hz: with 8 every body is posed every step]
# PLANT --plant-warn -> [90 Hz: a warning is posed from its first step on]
# PLANT --plant-walks -> [a body that only rocks from its walk looks for no ground]
# PLANT --plant-feet -> [a body that only rocks from its walk looks for no ground]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const CrowdPace := preload("res://src/core/crowd_pace.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const ENEMY := "res://src/combat/enemy.gd"
const SOA := "res://src/combat/horde_soa.gd"
const COUNTER := "res://src/combat/counter.gd"
const BODY := "res://src/presentation/machine_body.gd"
const PLANTS := {
	"--plant-frames": [ENEMY, "_LandingBook.now()", "float(Engine.get_physics_frames())"],
	"--plant-unseen": [ENEMY, "(not _arrival_ready and _arrival_was_visible)", "not _arrival_ready"],
	"--plant-watch": [SOA, "on_its_way.watch_arrival(tick)", "pass"],
	"--plant-rank": [SOA, "0 if EnemyBase.crowded and LandingBook.fight_cap() <= 0 else mini", "mini"],
	"--plant-near": [SOA, " or d2 < full_d2", ""],
	"--plant-stand": [ENEMY, "(_lod_horde_active or _stands_in_crowd())", "_lod_horde_active"],
	"--plant-blind": [ENEMY, "crowded and (Engine.get_physics_frames() + _unit_serial) % STAND_LOOK_TICKS != 0", "crowded"],
	"--plant-belt": [ENEMY, " and get_platform_velocity() == Vector3.ZERO", ""],
	"--plant-fit": [COUNTER, "return not crowded or ", "return true or "],
	"--plant-fit-near": [COUNTER, " or global_position.distance_squared_to(_real_ball()) < FIT_NEAR_M * FIT_NEAR_M", ""],
	"--plant-fit-few": [COUNTER, "return not crowded or ", "return "],
	"--plant-pose": [BODY, "var every := mini(_lasts, before)", "var every := 1"],
	"--plant-time": [BODY, "delta = _owed\n", "delta = delta\n"],
	"--plant-pose-near": [ENEMY, "(POSE_S if far > POSE_M * POSE_M else 0.0)", "POSE_S"],
	"--plant-pose-few": [ENEMY, "if not crowded or _is_priority or", "if _is_priority or"],
	"--plant-warn": [ENEMY, "_is_priority or is_telegraphing() or is_in_group(_AttackBudget.ATTACKING) or ", "_is_priority or "],
	"--plant-walks": [BODY, "pivot.basis.y.y > WALKS):", "pivot.basis.y.y > UPRIGHT):"],
	"--plant-feet": [BODY, "var stands: bool = enemy.call(&\"on_its_feet\")", "var stands: bool = enemy.is_on_floor()"],
}

const STAGE := 2
const RATES := [60, 90, 120]
const CROWD := 12
const FEW := CrowdPace.FROM
# Behind or before the ball, farther than the fillers and near enough to be heard.
const OFF_M := 24.0
const STOOD_UP_M := 1.5
const UP_M := 6.0
const WARNS_STEPS := 5
const WARNS_S := 1
const BELT_MPS := 2.0
const WINDOW := 48
# Steps one pose lasts, at each rate, so far from the ball.
const POSE_STEPS := {60: {6.0: 1, 20.0: 1, 40.0: 2}, 90: {6.0: 1, 20.0: 2, 40.0: 3}, 120: {6.0: 1, 20.0: 2, 40.0: 4}}

var _t := T.new("crowd_step_share_test")
var _game: Game
var _flat := Vector3.ZERO
var _ahead := Vector3.FORWARD


@warning_ignore_start("integer_division", "unsafe_method_access", "unsafe_property_access")
func _initialize() -> void:
	# Without this a headless run gives no machine its moving body.
	EnemyClips.headless = true
	for plant: String in PLANTS:
		if T.plant_active(plant):
			var script: GDScript = load(PLANTS[plant][0])
			# Not an assert: that would leave the run standing.
			if not _t.check("the planted line is there", script.source_code.contains(PLANTS[plant][1]), plant):
				quit(_t.verdict())
				return
			script.source_code = script.source_code.replace(PLANTS[plant][1], PLANTS[plant][2])
			var _reloaded: Error = script.reload()
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(999999.0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.world.director.paused = true
	for i in 30:
		await physics_frame
	_clear()
	_flat = _find_flat()
	await _frames(90)
	var look: Vector3 = -_game.camera.cam.global_basis.z
	_ahead = Vector3(look.x, 0.0, look.z).normalized()
	await _a_rocking_body_looks_for_no_ground()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _arrivals(hz)
		await _floors(hz)
		await _belt(hz)
		await _poses(hz)
	# These count steps, so one rate is enough.
	var hz: int = RATES[1]
	Engine.physics_ticks_per_second = hz
	await _pauses(hz)
	await _ranks(hz)
	await _solids(hz)
	await _warnings(hz)
	_game.free()
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_flat + Vector3.UP * Tuning.RADIUS, Vector3.ZERO)
		await physics_frame


func _clear() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	Enemy.reset_for_tests()
	# None of them strikes while it is measured.
	AttackBudget.make_peace(600.0)


# The place of the park that is flattest as far out as any machine here stands.
func _find_flat() -> Vector3:
	var home: Vector3 = _game.player.ball_position()
	var offs: Array[Vector2] = [Vector2.ZERO]
	for far: float in [6.0, 14.0, 22.0, 30.0]:
		for i in 12:
			offs.append(Vector2.RIGHT.rotated(TAU * i / 12.0) * far)
	var best := home
	var least := INF
	for x in range(-120, 121, 8):
		for z in range(-120, 121, 8):
			var low := INF
			var high := -INF
			for off: Vector2 in offs:
				var y: float = _game.combat.ground.height(home.x + x + off.x, home.z + z + off.y)
				low = minf(low, y)
				high = maxf(high, y)
				if high - low >= least:
					break
			if high - low < least:
				least = high - low
				best = Vector3(home.x + x, _game.combat.ground.height(home.x + x, home.z + z), home.z + z)
	print("the ground within 30 m differs by %.1f m" % least)
	return best


# `ahead` metres before the ball as the camera looks, behind it when negative, and `side` metres to its right.
func _spot(ahead: float, side: float) -> Vector3:
	var at := _flat + _ahead * ahead + _ahead.cross(Vector3.UP) * side
	at.y = _game.combat.ground.height(at.x, at.z)
	return at


# Standing still, on the ground there, or with its feet at `floor_y`.
func _stand(at: Vector3, kind := "mag_trapper", floor_y := NAN) -> Enemy:
	var feet := Vector3(at.x, at.y if is_nan(floor_y) else floor_y, at.z)
	var enemy: Enemy = _game.combat.spawn_enemy(kind, feet)
	enemy.hp = 1000000.0
	enemy.walk_speed = 0.0
	enemy.global_position = feet + Vector3.UP * enemy.half_height
	return enemy


# Side by side, `apart` metres from one another.
func _row(count: int, ahead: float, apart := 3.0) -> Array[Enemy]:
	var made: Array[Enemy] = []
	for i in count:
		made.append(_stand(_spot(ahead, (i - (count - 1) * 0.5) * apart)))
	return made


func _near_ones(machines: Array[Enemy]) -> int:
	return machines.filter(func(e: Enemy) -> bool: return e.lod_tier == Enemy.LodTier.NEAR).size()


func _arrivals(hz: int) -> void:
	_clear()
	# Eight that are in already and nearer than the others make the crowd.
	var _crowd := _row(FEW, 11.0)
	_game.ctx.calm = false
	# Close enough together that one call speaks for all of them.
	var unseen := _row(CROWD - FEW, -OFF_M, 2.0)
	var seen := _row(2, OFF_M)
	var calls: Array[bool] = []
	var hear := func(kind: String, _at: Vector3) -> void:
		if kind == "machine_calls":
			calls.append(true)
	var _heard: int = _game.events.world_fact.connect(hear)
	var called_s := INF
	var seen_s := INF
	var all_in_s := INF
	var whole_steps := 0
	for i in ceili((Enemy.CALL_AFTER_S + Enemy.CALL_LEAD_S + 1.0) * hz):
		await _frames(1)
		var clock := float(i + 1) / hz
		if clock > 0.25:
			whole_steps += _near_ones(unseen)
		if called_s == INF and not calls.is_empty():
			called_s = clock
		if seen_s == INF and seen.all(func(e: Enemy) -> bool: return not e.is_arriving()):
			seen_s = clock
		if unseen.all(func(e: Enemy) -> bool: return not e.is_arriving()):
			all_in_s = clock
			break
	_game.events.world_fact.disconnect(hear)
	_game.ctx.calm = true
	var _took_steps: bool = _t.check("%d Hz: the ones nobody has seen take the crowd's steps" % hz, whole_steps == 0, "%d full steps of %d machines" % [whole_steps, unseen.size()])
	var _called: bool = _t.check("%d Hz: they call out and are let in when they always were" % hz,
		calls.size() == 1 and absf(called_s - Enemy.CALL_AFTER_S) < 0.15 and absf(all_in_s - called_s - Enemy.CALL_LEAD_S) < 0.2,
		"%d calls, the first at %.2f s, all in %.2f s later" % [calls.size(), called_s, all_in_s - called_s])
	var _in_view: bool = _t.check("%d Hz: one in view is let in when it always was" % hz, seen_s < Enemy.ARRIVAL_LEAD_S + 0.3, "at %.2f s" % seen_s)


# One in view, in a crowd. After a little play the game is paused for a while, or runs slowly. The time of play until
# it may attack.
func _let_in_after(hz: int, held: bool) -> float:
	_clear()
	var _crowd := _row(FEW, 11.0)
	await _frames(hz / 5)
	_game.ctx.calm = false
	var one := _stand(_spot(OFF_M, 0.0))
	var played := 0.0
	for i in hz / 5:
		await _frames(1)
		played += root.get_physics_process_delta_time()
	if held:
		paused = true
		for i in hz:
			await physics_frame
		paused = false
	else:
		Engine.time_scale = 0.3
	for i in 5 * hz:
		if not one.is_arriving():
			break
		await _frames(1)
		played += root.get_physics_process_delta_time()
	Engine.time_scale = 1.0
	_game.ctx.calm = true
	return played


func _pauses(hz: int) -> void:
	var across := await _let_in_after(hz, true)
	var slowed := await _let_in_after(hz, false)
	var _same: bool = _t.check("%d Hz: one in view is let in after the same time of play across a pause and in slow motion" % hz,
		absf(across - Enemy.ARRIVAL_LEAD_S) < 0.1 and absf(slowed - Enemy.ARRIVAL_LEAD_S) < 0.1,
		"after %.2f s across a pause and %.2f s slowed, want %.2f s" % [across, slowed, Enemy.ARRIVAL_LEAD_S])


func _ranks(hz: int) -> void:
	_clear()
	var close := _stand(_spot(5.0, 0.0))
	var others := _row(6, 14.0)
	others.append_array(_row(5, 19.0))
	await _frames(hz / 2)
	var full := 0
	var close_full := 0
	var bare := 0
	for i in hz / 2:
		await _frames(1)
		full += _near_ones(others)
		close_full += int(close.lod_tier == Enemy.LodTier.NEAR)
		bare += others.filter(func(e: Enemy) -> bool: return not e.drawn_near()).size()
	var _none_full: bool = _t.check("%d Hz: of 12 none takes full steps for its place alone" % hz, full == 0 and bare == 0, "%d full steps, %d steps not drawn whole" % [full, bare])
	var _close_full: bool = _t.check("%d Hz: one by the ball still takes them" % hz, close_full == hz / 2, "%d of %d steps" % [close_full, hz / 2])
	_clear()
	var few := _row(FEW, 14.0)
	await _frames(hz / 2)
	var _few_full: bool = _t.check("%d Hz: with 8 all take them" % hz, _near_ones(few) == FEW, "%d of %d" % [_near_ones(few), FEW])


func _floor_of(size: Vector3, middle: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = middle - Vector3.UP * size.y * 0.5
	_game.add_child(body)
	return body


# Six stand on a deck of the test's own, by the ball. Then the deck is gone.
func _floors(hz: int) -> void:
	_clear()
	var _others := _row(6, 20.0)
	var top := _flat.y + STOOD_UP_M
	var middle := Vector3(_flat.x, top, _flat.z) + _ahead * 5.0
	var deck := _floor_of(Vector3(11.0, 0.4, 7.0), middle)
	deck.look_at_from_position(deck.position, deck.position + _ahead)
	var standing: Array[Enemy] = []
	for i in 6:
		standing.append(_stand(_spot(3.5 + 3.0 * (i / 3), 3.5 * (i % 3 - 1)), "hooker", top))
	await _frames(hz / 2)
	var were := standing.map(func(e: Enemy) -> float: return e.global_position.y)
	var stood := standing.all(func(e: Enemy) -> bool: return e.lod_tier == Enemy.LodTier.NEAR and absf(e.global_position.y - e.half_height - top) < 0.1)
	deck.free()
	var fell := [0, 0, 0, 0, 0, 0]
	for step in range(1, 3 * Enemy.STAND_LOOK_TICKS):
		await _frames(1)
		for i in standing.size():
			if fell[i] == 0 and standing[i].global_position.y < were[i] - 0.0005:
				fell[i] = step
	var down := fell.filter(func(s: int) -> bool: return s > 0)
	var first: int = down.min() if not down.is_empty() else 0
	var _fell: bool = _t.check("%d Hz: standing ones whose floor goes fall within a few steps" % hz,
		stood and down.size() == standing.size() and down.max() <= Enemy.STAND_LOOK_TICKS + 1, "stood: %s, fell after %s steps" % [stood, fell])
	var _asked: bool = _t.check("%d Hz: standing ones ask for their floor only now and then" % hz, down.is_empty() or fell.count(first) <= 2, "fell after %s steps" % [fell])


func _belt(hz: int) -> void:
	_clear()
	var _crowd := _row(FEW, 20.0)
	var along := _ahead.cross(Vector3.UP)
	var top := _flat.y + STOOD_UP_M
	var belt := _floor_of(Vector3(14.0, 0.4, 3.0), Vector3(_flat.x, top, _flat.z) + _ahead * 3.5)
	belt.look_at_from_position(belt.position, belt.position + _ahead)
	belt.constant_linear_velocity = along * BELT_MPS
	var one := _stand(_spot(3.5, -4.0), "hooker", top)
	await _frames(hz / 2)
	var from: Vector3 = one.global_position
	await _frames(hz / 2)
	var went: float = (one.global_position - from).dot(along) * 2.0
	var _rode: bool = _t.check("%d Hz: on a moving floor one rides with every step" % hz, absf(went - BELT_MPS) < 0.15 * BELT_MPS, "%.2f m/s on a floor of %.1f m/s" % [went, BELT_MPS])
	belt.free()


# A part of its solid that is not there in this pose is switched on by hand before each step: the next refit switches it
# off again. So many of the steps had a refit, for each of the two.
func _refits(hz: int, fillers: int) -> Array:
	_clear()
	var far := _stand(_spot(16.0, 0.0), "mag_trapper")
	var close := _stand(_spot(5.0, 0.0), "mag_trapper")
	var _others := _row(fillers, 24.0)
	# One far from the ball takes full steps only with a need, such as an attack. Both have it.
	far.add_to_group(AttackBudget.ATTACKING)
	close.add_to_group(AttackBudget.ATTACKING)
	await _frames(hz / 2)
	var pair: Array[Enemy] = [far, close]
	var parts := pair.map(func(e: Enemy) -> Array: return Array(e.get_shape_owners()).filter(func(o: int) -> bool: return e.is_shape_owner_disabled(o)))
	var refits: Array[int] = [0, 0]
	var ready := parts.all(func(owners: Array) -> bool: return not owners.is_empty()) and _near_ones(pair) == 2
	for step in WINDOW if ready else 0:
		for i in 2:
			pair[i].shape_owner_set_disabled(parts[i][0], false)
		await _frames(1)
		for i in 2:
			refits[i] += int(pair[i].is_shape_owner_disabled(parts[i][0]))
	return [refits[0], refits[1], ready]


func _solids(hz: int) -> void:
	var crowd := await _refits(hz, CROWD - 2)
	var few := await _refits(hz, FEW - 2)
	var _far_third: bool = _t.check("%d Hz: far from the ball a solid is refitted every third step" % hz, crowd[2] and absi(crowd[0] - WINDOW / 3) <= 1, "%d times in %d steps" % [crowd[0], WINDOW])
	var _near_every: bool = _t.check("%d Hz: by the ball it is refitted every step" % hz, crowd[2] and crowd[1] == WINDOW, "%d times in %d steps" % [crowd[1], WINDOW])
	var _few_every: bool = _t.check("%d Hz: with 8 it is refitted every step" % hz, few[2] and few[0] == WINDOW, "%d times in %d steps" % [few[0], WINDOW])


# For each body: how often it was posed, the time its pose went on, and whether it only rested.
func _watch(machines: Array[Enemy]) -> Array:
	var seen: Array = machines.map(func(e: Enemy) -> Dictionary: return {"posed": 0, "was": e.machine.clip_time, "from": e.machine.clip_time, "rest": true})
	for step in WINDOW:
		await _frames(1)
		for i in machines.size():
			var body: Node3D = machines[i].machine
			seen[i].posed += int(body.clip_time != seen[i].was)
			seen[i].was = body.clip_time
			seen[i].rest = seen[i].rest and body.clip == "rest"
	for i in machines.size():
		var body: Node3D = machines[i].machine
		seen[i].time = body.clip_time - seen[i].from
	return seen


func _poses(hz: int) -> void:
	_clear()
	var at := {}
	for metres: float in [6.0, 20.0, 40.0]:
		var two: Array[Enemy] = [_stand(_spot(metres, -2.0)), _stand(_spot(metres, 2.0))]
		at[metres] = two
	var _others := _row(CROWD - 6, 28.0)
	await _frames(hz / 2)
	var watched: Array[Enemy] = []
	for metres: float in [20.0, 40.0, 6.0]:
		watched.append_array(at[metres])
	var seen := await _watch(watched)
	var steps: Dictionary = POSE_STEPS[hz]
	var want := [20.0, 20.0, 40.0, 40.0].map(func(m: float) -> int: return WINDOW / int(steps[m]))
	var got := seen.slice(0, 4).map(func(s: Dictionary) -> int: return s.posed)
	var _every_few: bool = _t.check("%d Hz: a resting body far off is posed every few steps" % hz, got == want and seen.all(func(s: Dictionary) -> bool: return s.rest), "posed %s times in %d steps, want %s" % [got, WINDOW, want])
	var passed := float(WINDOW) / hz
	var _no_time_lost: bool = _t.check("%d Hz: a pose loses no time" % hz, seen.all(func(s: Dictionary) -> bool: return absf(s.time - passed) < 0.00001),
		"of %.3f s the poses went on %s" % [passed, seen.map(func(s: Dictionary) -> float: return snappedf(s.time, 0.001))])
	var close := seen.slice(4).map(func(s: Dictionary) -> int: return s.posed)
	var _near_posed: bool = _t.check("%d Hz: a body near the ball is posed every step" % hz, close == [WINDOW, WINDOW], "posed %s times in %d steps" % [close, WINDOW])
	_clear()
	var few := _row(FEW - 2, 40.0)
	few.append_array(_row(2, 20.0))
	await _frames(hz / 2)
	var all := (await _watch(few)).map(func(s: Dictionary) -> int: return s.posed)
	var _few_posed: bool = _t.check("%d Hz: with 8 every body is posed every step" % hz, all.all(func(n: int) -> bool: return n == WINDOW), "posed %s times in %d steps" % [all, WINDOW])


# Machines that throw from far warn of their own accord. Those at rest are asked to, again and again. A warning broken
# off soon leaves time for the next.
func _warnings(hz: int) -> void:
	_clear()
	var far: Array[Enemy] = []
	for i in 6:
		far.append(_stand(_spot(18.0, (i - 2.5) * 3.0), "hooker"))
	var _others := _row(CROWD - 6, 28.0)
	await _frames(hz)
	var on: Array = far.map(func(_e: Enemy) -> int: return 0)
	var before: Array = far.map(func(e: Enemy) -> Array: return [e.machine.clip, e.machine.clip_time])
	var began := 0
	var with_it := 0
	var steps := 0
	var late := 0
	for step in WARNS_S * hz:
		# None waits for its turn behind another.
		AttackBudget.reset_tree(self)
		for i in far.size():
			if far[i].machine.clip == "rest":
				far[i].prime_attack()
		await _frames(1)
		for i in far.size():
			var body: Node3D = far[i].machine
			on[i] = on[i] + 1 if far[i].is_telegraphing() else 0
			if on[i] > 0:
				steps += 1
				late += int([body.clip, body.clip_time] == before[i])
			if on[i] == 1 and before[i][0] == "rest":
				began += 1
				with_it += int(body.clip == "windup")
			if on[i] == WARNS_STEPS:
				far[i].stagger()
			before[i] = [body.clip, body.clip_time]
	var _posed: bool = _t.check("%d Hz: a warning is posed from its first step on" % hz, began >= 5 and with_it == began and late == 0,
		"%d of %d began with it, %d of %d steps without a pose" % [with_it, began, late, steps])


# Hung well over the ground, where its rays still reach it: a body that looks for the ground finds it far below, and no
# longer lifts its drawing onto the edge it rocks on.
func _a_rocking_body_looks_for_no_ground() -> void:
	_clear()
	var enemy := _stand(_spot(20.0, 0.0), "hooker", _flat.y + UP_M)
	# Its first steps give it its body.
	await _frames(2)
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	enemy.set_lod_tier(Enemy.LodTier.MID)
	enemy.velocity = Vector3.ZERO
	Enemy.crowded = false
	var body: Node3D = enemy.machine
	var lifts: Array[float] = []
	# As far as a walk rocks it, and bowled over.
	for tilt: float in [0.1, 0.6]:
		(body.get_parent() as Node3D).rotation = Vector3(tilt, 0.0, 0.0)
		for i in Engine.physics_ticks_per_second:
			body.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		lifts.append(body.lifted().length())
	var _rocks: bool = _t.check("a body that only rocks from its walk looks for no ground", not enemy.is_on_floor() and lifts[0] > 0.06 and lifts[1] < 0.01,
		"lifted %.3f m rocked and %.3f m bowled over, %.0f m over the ground" % [lifts[0], lifts[1], UP_M])
