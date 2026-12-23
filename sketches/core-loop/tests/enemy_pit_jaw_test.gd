extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")

# The pit jaw (design-v3/WORLD-ROSTERS.md): it sets under a ball on the floor, bites it once
# and lets it roll on at its own speed, passes under a ball that is off the floor, and dies to a
# slam on its open jaw.

var game
var t := T.new("enemy_pit_jaw_test")
var ball := Vector3.ZERO
var facts := []
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)
	# The drop is on a bank: only on the brake does the ball stay where it is put.
	game.player.source.hold = {"brake_held": true}
	await _frames(30)
	ball = game.player.ball_position()


func _spawn(offset: Vector3):
	var at := Vector3(ball.x + offset.x, 0.0, ball.z + offset.z)
	at.y = game.ctx.terrain.height(at.x, at.z) + 0.5
	var unit = game.combat.spawn_enemy("pit_jaw", at)
	await _frames(2)
	return unit


func _bite() -> void:
	var unit = await _spawn(Vector3(10.0, 0.0, 3.0))
	t.check("spawns", unit != null and unit.kind == "pit_jaw", "")
	unit.attack_phase.connect(func(f: Dictionary): facts.append(f))
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): hits += 1)
	unit.hp = 100000.0
	unit._rest = 0.05
	var frames := 0
	# The ball sits still on the flat: a reset every tick would leave it ungrounded when the
	# enemy reads it, and the floor rule wants a ball on the floor.
	while unit.phase != unit.Phase.WARN and frames < 300:
		await physics_frame
		frames += 1
	t.check("it sets under a ball on the floor", unit.phase == unit.Phase.WARN, "%d frames" % frames)
	var drift: float = game.player.planar_velocity().length()
	t.check("and that ball is still", drift < 0.5, "%.2f m/s" % drift)
	var first: Dictionary = facts[0] if not facts.is_empty() else {}
	t.eq("first fact row", first.get("row"), "E30")
	t.eq("telegraph is a floor ring", first.get("geometry", {}).get("form"), "radial")
	frames = 0
	while unit.bitten == 0 and frames < 240:
		await physics_frame
		frames += 1
	if not t.eq("it bit the ball once", unit.bitten, 1):
		unit.free()
		return
	t.check("and does not hold it", unit.caught == 0, "caught %d" % unit.caught)
	t.check("the bite stung", hits == 1, "hits %d" % hits)
	game.events.slammed.emit(unit.telegraph().center, 1.0, 1.0)
	t.check("a slam on a jaw that has bitten does not kill it", not unit.is_dead() and unit.slam_kills == 0, "slam_kills %d" % unit.slam_kills)
	await _frames(45)
	t.check("one bite a strike, with the ball still sitting in it", unit.bitten == 1 and hits == 1, "bitten %d, hits %d" % [unit.bitten, hits])
	unit.free()


# A ball rolling through the jaws is hurt and keeps going: no tick slows or turns it.
func _through(rate: int, speed: float) -> void:
	Engine.physics_ticks_per_second = rate
	game.player.source.hold = {}
	game.player.reset_to(ball)
	await _frames(20)
	var unit = await _spawn(Vector3(0.0, 0.0, 12.0))
	var took := [0]
	unit.hit_player.connect(func(_amount: float, _shove: Vector3): took[0] += 1)
	unit.prime_attack()
	for tick in rate * 2:
		if unit.telegraph() != null:
			break
		await physics_frame
	var centre: Vector3 = unit.telegraph().center
	var dir := Vector3.RIGHT
	var start: Vector3 = game.ctx.terrain.drop_point(centre.x - 7.0, centre.z, 1.05)
	# The ball waits outside the mark through the warning, then rolls in as the jaws go live.
	game.player.reset_to(start)
	for tick in rate * 2:
		if unit.phase == unit.Phase.LIVE:
			break
		await physics_frame
	game.player.reset_to(start, dir * speed)
	var before := speed
	var frames := 0
	while unit.bitten == 0 and frames < rate:
		before = game.player.planar_velocity().length()
		await physics_frame
		frames += 1
	var label := "%d Hz, %d m/s" % [rate, int(speed)]
	t.check("%s the jaw bites the ball going through" % label, unit.bitten == 1 and took[0] == 1, "bitten %d, took %d" % [unit.bitten, took[0]])
	await _frames(roundi(rate * 0.1))
	var front := unit.find_child("PitJawA", true, false) as Node3D
	t.check("%s the bite snaps the jaws shut" % label, front != null and front.rotation.x < -1.2, "lip %s" % (front.rotation.x if front else "none"))
	await _frames(roundi(rate * 0.1))
	var after: Vector3 = game.player.planar_velocity()
	t.check("%s it keeps its speed" % label, after.length() >= before * 0.9, "before %.2f, after %.2f" % [before, after.length()])
	t.check("%s and its own way" % label, after.normalized().dot(dir) >= 0.98, "way %s" % after.normalized())
	unit.free()


func _off_floor() -> void:
	var unit = await _spawn(Vector3(8.0, 0.0, 2.0))
	unit.set_physics_process(false)
	var state = game.player.state
	var to: Vector3 = unit._flat_to_ball()
	state.grounded = true
	state.contact_normal = Vector3.UP
	t.check("wants a ball on the floor", unit._wants_attack(to), "")
	state.contact_normal = Vector3(0.6, 0.8, 0.0).normalized()
	t.check("leaves a ball on a bank alone", not unit._wants_attack(to), "")
	state.grounded = false
	state.contact_normal = Vector3.UP
	t.check("leaves an airborne ball alone", not unit._wants_attack(to), "")
	state.grounded = true
	unit._warn(to)
	unit.phase = unit.Phase.LIVE
	unit._go_live()
	state.grounded = false
	unit._live(1.0 / 60.0)
	t.eq("a ball over the jaw but off the floor passes", unit.bitten, 0)
	unit.free()


func _kept_clear() -> void:
	game.player.reset_to(ball)
	await _frames(20)
	var unit = await _spawn(Vector3(8.0, 0.0, 2.0))
	unit.spec["clear_ground"] = {"centre": Vector3(ball.x + 80.0, 0.0, ball.z), "radius": 90.0, "instead": "burrower"}
	unit.prime_attack()
	await _frames(45)
	t.check("strikes nobody on kept-clear ground", unit.telegraph() == null, "")
	unit.spec["clear_ground"]["centre"].x = ball.x + 100.0
	for tick in 180:
		if unit.telegraph() != null:
			break
		await physics_frame
	t.check("and strikes again beyond it", unit.telegraph() != null, "")
	unit.free()


func _slam() -> void:
	var unit = await _spawn(Vector3(8.0, 0.0, -2.0))
	unit.set_physics_process(false)
	unit._warn(unit._flat_to_ball())
	var centre: Vector3 = unit.telegraph().center
	game.events.slammed.emit(centre + Vector3(8.0, 0.0, 0.0), 1.0, 1.0)
	t.check("a slam 8 m off the jaw leaves it", not unit.is_dead(), "")
	game.events.slammed.emit(centre, 1.0, 1.0)
	t.check("a slam on the open jaw shuts it", unit.is_dead() and unit.slam_kills == 1, "slam_kills %d" % unit.slam_kills)
	t.check("and the codex learns it", game.combat.discovered.has("jaw_slam"), "")
	var idle = await _spawn(Vector3(-8.0, 0.0, 2.0))
	idle.set_physics_process(false)
	game.events.slammed.emit(idle.global_position, 1.0, 1.0)
	t.check("a closed jaw at rest is not killed by a slam", not idle.is_dead(), "")
	idle.free()


func _snap(rate: int) -> void:
	Engine.physics_ticks_per_second = rate
	game.player.reset_to(ball)
	await _frames(20)
	var unit = await _spawn(Vector3.RIGHT * 8.0)
	unit.prime_attack()
	for tick in rate * 4:
		if unit.windup_run() >= 0.3:
			break
		await physics_frame
	var pivot := unit.find_child("PitJawPivot", true, false) as Node3D
	var front := pivot.get_node("PitJawA") as Node3D
	var rear := pivot.get_node("PitJawB") as Node3D
	var teeth := front.get_node("Cutters") as MultiMeshInstance3D
	var anchor := pivot.get_node_or_null("Anvil") as Node3D
	var burst := pivot.get_node_or_null("Anvil/StrikeChips") as Node3D
	t.check("%d Hz planted hardware" % rate, anchor != null and burst != null, "")
	var seated := anchor.global_transform if anchor else Transform3D.IDENTITY
	var glow: float = teeth.get_instance_shader_parameter(&"inst_emit_energy")
	game.player.reset_to(ball + Vector3.LEFT * 9.0)
	await _frames(roundi(rate * 0.6))
	t.check("%d Hz jaws load before contact" % rate, unit.phase == unit.Phase.WARN and front.rotation.x > -0.6 and teeth.get_instance_shader_parameter(&"inst_emit_energy") > glow and (not burst or not burst.visible), "")
	for tick in rate:
		if unit.phase == unit.Phase.LIVE:
			break
		await physics_frame
	t.check("%d Hz full warning" % rate, absf(unit.last_warn - 1.0) <= 1.01 / rate, str(unit.last_warn))
	await _frames(roundi(rate * 0.1))
	t.check("%d Hz strike at fixed axle" % rate, front.rotation.x < -1.2 and rear.rotation.x > 1.2 and burst and burst.visible and anchor.global_transform.is_equal_approx(seated), "")
	await _frames(roundi(rate * 0.2))
	t.check("%d Hz trailing spring" % rate, rear.rotation.x > absf(front.rotation.x) + 0.2 and burst and not burst.visible, "")
	await _frames(roundi(rate * 0.19))
	t.check("%d Hz missed bite settles" % rate, unit.bitten == 0 and is_zero_approx(front.rotation.x) and is_zero_approx(rear.rotation.x), "")
	unit.free()


func _run() -> void:
	await _boot()
	await _bite()
	await _off_floor()
	await _slam()
	await _kept_clear()
	var original_rate := Engine.physics_ticks_per_second
	var old_idle := Motion.headless_idle
	Motion.headless_idle = true
	for rate in [60, 90, 120]:
		for speed in [14.0, 26.0]:
			await _through(rate, speed)
	for rate in [60, 90, 120]:
		await _snap(rate)
	Engine.physics_ticks_per_second = original_rate
	Motion.headless_idle = old_idle
	game.free()
	quit(t.verdict())
