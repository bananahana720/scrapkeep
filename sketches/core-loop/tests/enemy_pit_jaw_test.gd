extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Motion := preload("res://src/presentation/enemy_motion.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const PitJaw := preload("res://src/combat/pit_jaw.gd")
const Grip := preload("res://src/movement/grip.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")

# Flat, empty ground, wherever the parks begin.
const MIDDLE := Vector2(0.0, -40.0)
const BESIDE := 2.2

# The pit jaw digs its way under a ball on the floor. It hurts a standing ball once and throws it
# up without touching its speed over the ground, leaves it alone for four seconds after that, shuts on
# nothing behind a rolling one and is stuck, comes out of the floor on a hook, dies to a slam on its open
# jaw and strikes nobody on ground kept clear of it. It plays on the yard's flat ground: on a
# slope a resting ball rolls out of the mark before the snap.


class YardGame extends Game:
	func _chosen_table():
		return YardTable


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
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_jaw", 11)
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	ball = game.ctx.terrain.drop_point(MIDDLE.x, MIDDLE.y, 1.05)
	game.player.reset_to(ball)
	await _frames(30)
	ball = game.player.ball_position()


func _spawn(offset: Vector3):
	game.player.remove_meta(PitJaw.TURN)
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
	unit.prime_attack()
	var home: Vector3 = unit.global_position
	var frames := 0
	# The ball sits still on the flat: a reset every tick would leave it ungrounded when the
	# enemy reads it, and the floor rule wants a ball on the floor.
	while unit.phase != unit.Phase.WARN and frames < 300:
		await physics_frame
		frames += 1
	t.check("it sets under a ball on the floor", unit.phase == unit.Phase.WARN, "%d frames" % frames)
	var first: Dictionary = facts[0] if not facts.is_empty() else {}
	t.eq("first fact row", first.get("row"), "E30")
	t.eq("telegraph is a floor ring", first.get("geometry", {}).get("form"), "radial")
	var mark: Vector3 = unit.telegraph().center
	var lay: Vector3 = game.player.ball_position()
	var slid := 0.0
	var step := 0.0
	var was := home
	frames = 0
	while unit.phase == unit.Phase.WARN and frames < 240:
		slid = _flat(game.player.ball_position() - lay)
		await physics_frame
		step = maxf(step, was.distance_to(unit.global_position))
		was = unit.global_position
		frames += 1
	t.check("the ball lay still through the warning", slid < 0.3, "%.2f m slid, at %.1f m/s" % [slid, game.ctx.player.state.velocity.length()])
	t.eq("it bit the ball once", unit.bitten, 1)
	t.eq("the bite stung once", hits, 1)
	t.check("the machine itself has dug its way to the mark", _flat(unit.global_position - mark) < 0.1, "%.2f m off" % _flat(unit.global_position - mark))
	t.check("in steps, not in one leap", step < _flat(mark - home) * 0.25, "longest %.2f of %.1f m" % [step, _flat(mark - home)])
	var from: Vector3 = game.player.ball_position()
	var top := 0.0
	for frame in roundi(Engine.physics_ticks_per_second * 1.6):
		await physics_frame
		top = maxf(top, game.player.ball_position().y - from.y)
	t.check("the ball is thrown 5 to 6 m up", top >= 5.0 and top <= 6.0, "%.2f m" % top)
	t.check("straight up", _flat(game.player.ball_position() - from) < 1.0, "%.1f m aside" % _flat(game.player.ball_position() - from))
	var clear := _flat(unit.global_position - game.player.ball_position())
	t.check("and comes down on open ground: the jaw has dug itself aside", clear > PitJaw.CLEAR, "%.1f m between them" % clear)
	t.check("standing on the floor again, and solid", unit.get_collision_layer_value(3)
		and absf(unit.global_position.y - unit.half_height - game.ctx.terrain.height(unit.global_position.x, unit.global_position.z)) < 0.2, "")
	t.eq("nothing held it", game.combat.fleet.holds.catches, 0)
	t.check("a jaw that bit is not stuck", not unit.is_stuck() and unit.stuck == 0, "")
	unit.free()
	game.player.reset_to(ball)
	await _frames(30)


# The throw only adds lift: whatever speed the ball had over the ground it still has, and no more. A ball at
# 20 m/s is past the jaw and is left alone altogether.
func _keeps_its_way() -> void:
	for speed in [3.0, 6.5, 20.0]:
		var unit = await _spawn(Vector3(12.0, 0.0, 6.0))
		unit.hp = 100000.0
		game.player.reset_to(ball + Vector3(-12.0, 0.0, 0.0), Vector3(speed, 0.0, 0.0))
		unit.prime_attack()
		var before := Vector3.ZERO
		for tick in Engine.physics_ticks_per_second * 4:
			before = game.player.body().linear_velocity
			await physics_frame
			if unit.bitten > 0 or unit.is_stuck():
				break
		await _frames(2)
		var after: Vector3 = game.player.body().linear_velocity
		var seen := "before %.1f across %.1f up, after %.1f across %.1f up" % [_flat(before), before.y, _flat(after), after.y]
		if speed < 7.0:
			t.check("%.1f m/s: thrown up, as fast over the ground as before, straight on" % speed, unit.bitten == 1 and after.y > 14.0 and absf(_flat(after) - _flat(before)) < 0.3 and after.x > 0.98 * _flat(after), seen)
		else:
			t.check("%.1f m/s: past the jaw, neither lifted nor slowed" % speed, unit.bitten == 0 and absf(after.y) < 0.5 and _flat(after) > _flat(before) - 0.2, seen)
		unit.free()
		game.player.reset_to(ball)
		await _frames(30)


func _heard(cue: String) -> int:
	return game.presentation.audio.cue_log.filter(func(entry): return entry[0] == cue).size()


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


static func _jaw_rx(unit, bone_name: String) -> float:
	if unit.machine != null and unit.machine.skeleton != null:
		var idx: int = unit.machine.skeleton.find_bone(bone_name)
		if idx >= 0:
			var q: Quaternion = unit.machine.skeleton.get_bone_pose_rotation(idx)
			var rest: Quaternion = unit.machine.skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
			return (q * rest.inverse()).get_euler().x
	var pivot := unit.find_child("PitJawPivot", true, false) as Node3D
	return (pivot.get_node(bone_name) as Node3D).rotation.x if pivot != null else 0.0


# A ball at cruise or faster rolls over it. Speed and line stay as they are, the jaw is stuck for two seconds.
func _rolled_over(speed: float) -> void:
	var rate := Engine.physics_ticks_per_second
	var at := "%d Hz, %d m/s:" % [rate, int(speed)]
	var unit = await _spawn(Vector3(8.0, 0.0, 2.0))
	unit.hp = 100000.0
	unit.prime_attack()
	for tick in rate * 5:
		if unit.phase == unit.Phase.WARN:
			break
		await physics_frame
	while unit.phase == unit.Phase.WARN and unit.windup_run() < 0.7:
		await physics_frame
	var mark: Vector3 = unit.telegraph().center
	game.player.reset_to(Vector3(mark.x - speed * 0.3, ball.y, mark.z), Vector3(speed, 0.0, 0.0))
	while unit.phase == unit.Phase.WARN:
		await physics_frame
	var fast: Vector3 = game.player.planar_velocity()
	game.presentation.audio.cue_log.clear()
	t.check("%s a rolling ball keeps its speed and line over the jaw" % at, fast.x > speed * 0.92 and absf(fast.z) < 0.2, str(fast))
	t.eq("%s and is not bitten" % at, unit.bitten, 0)
	await _frames(roundi(rate * 0.3))
	t.check("%s the jaw is stuck" % at, unit.is_stuck() and unit.stuck == 1, "")
	var front_x := _jaw_rx(unit, "PitJawA")
	var rear_x := _jaw_rx(unit, "PitJawB")
	t.check("%s with its lips crossed" % at, absf(front_x) > 0.02 and absf(rear_x) > 0.9 if unit.machine != null else (front_x < -1.2 and rear_x > 0.9 and absf(front_x) - rear_x > 0.1), "%.2f and %.2f" % [front_x, rear_x])
	var stuck_for := 0.3
	while _flat(game.player.ball_position() - unit.global_position) < PitJaw.CLEAR + 0.5 and stuck_for < 1.0:
		await physics_frame
		stuck_for += 1.0 / rate
	await _frames(2)
	stuck_for += 2.0 / rate
	t.check("%s and solid once the ball is clear of it" % at, unit.is_stuck() and unit.get_collision_layer_value(3), "%.2f s after the snap" % stuck_for)
	if speed <= 12.0:
		await _shakes_free(unit, at, stuck_for)
	unit.free()
	game.player.reset_to(ball)
	await _frames(30)


func _shakes_free(unit, at: String, stuck_for: float) -> void:
	var rate := Engine.physics_ticks_per_second
	while unit.is_stuck() and stuck_for < 4.0:
		await physics_frame
		stuck_for += 1.0 / rate
	t.check("%s for about two seconds" % at, absf(stuck_for - 2.2) < 0.15, "%.2f s" % stuck_for)
	var knocks := _heard("jaw_rattle")
	t.check("%s and rattles all that time" % at, knocks >= 9, str(knocks))
	await _frames(rate)
	t.eq("%s and no longer" % at, _heard("jaw_rattle"), knocks)


# Stuck, it comes out on a hook that is held, hangs behind the ball and strikes what it meets.
func _pulled_out() -> void:
	var rate := Engine.physics_ticks_per_second
	var unit = await _spawn(Vector3(8.0, 0.0, 2.0))
	unit.hp = 100000.0
	unit.prime_attack()
	while unit.phase != unit.Phase.WARN:
		await physics_frame
	t.eq("a jaw at work is hooked like any other", Grip.of(unit, game.player.heft(), false), Grip.REEL)
	game.player.reset_to(ball + Vector3(-9.0, 0.0, 0.0))
	while not unit.is_stuck():
		await physics_frame
	t.eq("a stuck one comes loose", Grip.of(unit, game.player.heft(), false), Grip.FLAIL)
	await _frames(5)
	var hole: Vector3 = unit.global_position
	var start: Vector3 = game.player.ball_position()
	# Beside the ball's line by more than both bodies, near enough for the jaw behind it, and far enough on
	# for the hook to have caught the jaw and drawn it up behind the ball.
	var friend = await _bystander(start + Vector3(-18.0, 0.0, BESIDE))
	var full: float = friend.hp
	var flail = game.combat.flail
	var thrown: int = flail.thrown
	game.player.source.hold = {"harpoon_held": true}
	game.player.set_velocity_now(Vector3(-16.0, 0.0, 0.0), "test")
	game.player.grapple_to(unit.global_position, Vector3.UP, unit)
	var low := INF
	var low_at := Vector3.ZERO
	for tick in roundi(rate * 1.9):
		await physics_frame
		var speed: float = game.player.planar_velocity().length()
		if speed < low:
			low = speed
			low_at = game.player.ball_position() - start
	t.check("a hook pulls it out of the floor", flail.flailed > 0 and _flat(unit.global_position - hole) > 8.0, "%.1f m from its hole" % _flat(unit.global_position - hole))
	t.check("it hangs behind the ball", _flat(unit.global_position - game.player.ball_position()) < 8.0, "%.1f m" % _flat(unit.global_position - game.player.ball_position()))
	t.check("the ball rolls on", low > 12.0, "slowest %.1f m/s, %s from its start" % [low, low_at])
	t.check("it strikes the machine it is swung into", friend.hp < full, "%.0f of %.0f" % [friend.hp, full])
	game.player.source.hold = {}
	await _frames(roundi(rate * 1.6))
	t.check("and is thrown when the line goes", flail.thrown > thrown, "")
	unit.free()
	friend.free()
	game.player.reset_to(ball)
	await _frames(30)


func _bystander(at: Vector3):
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.2
	var unit = game.combat.spawn_enemy("chaser", at)
	await _frames(2)
	unit.set_physics_process(false)
	unit.hp = 100000.0
	return unit


# Two jaws at one ball: never two warnings at once, and four seconds of peace after a throw.
func _one_at_a_time() -> void:
	var rate := Engine.physics_ticks_per_second
	var pair := [await _spawn(Vector3(9.0, 0.0, 3.0)), await _spawn(Vector3(-9.0, 0.0, 3.0))]
	for jaw in pair:
		jaw.hp = 100000.0
	var both := 0
	var thrown_at := -1
	var next_at := -1
	for tick in rate * 12:
		for jaw in pair:
			jaw.prime_attack()
		await physics_frame
		var busy := pair.filter(func(jaw): return jaw.phase != jaw.Phase.ROAM)
		both += 1 if busy.size() > 1 else 0
		if thrown_at < 0:
			if pair[0].bitten + pair[1].bitten > 0:
				thrown_at = tick
		elif tick > thrown_at + rate * 2:
			if not busy.is_empty():
				next_at = tick
				break
	t.eq("never two jaws at once", both, 0)
	t.check("one of them throws it", thrown_at >= 0, "")
	t.check("no jaw warns for four seconds after a throw", next_at < 0 or next_at - thrown_at >= rate * 4 - 1, "%.2f s" % (float(next_at - thrown_at) / rate))
	t.check("and then they do again", next_at > 0, "ball %s, on the floor %s, phases %s" % [game.player.ball_position() - ball, game.player.state.grounded, pair.map(func(jaw): return jaw.phase)])
	for jaw in pair:
		jaw.free()
	game.player.reset_to(ball)
	await _frames(30)


# A standing ball that sets off just before the snap is gone in time.
func _gets_away() -> void:
	var unit = await _spawn(Vector3(9.0, 0.0, 3.0))
	unit.hp = 100000.0
	unit.prime_attack()
	for tick in Engine.physics_ticks_per_second * 5:
		await physics_frame
		if unit.windup_run() > 0.85:
			game.player.source.hold = {"move": Vector2(0.0, 1.0)}
		if unit.bitten > 0 or unit.is_stuck():
			break
	t.check("a ball that sets off just before the snap gets away", unit.bitten == 0 and unit.is_stuck(), "%d bites, at %.1f m/s" % [unit.bitten, game.player.planar_velocity().length()])
	game.player.source.hold = {}
	unit.free()
	game.player.reset_to(ball)
	await _frames(30)


# A closed jaw in the way of a rolling ball: struck, and the ball goes on as fast as it came.
func _crossed() -> void:
	var unit = await _spawn(Vector3(8.0, 0.0, 0.0))
	unit.hp = 100000.0
	unit.set_physics_process(false)
	await _frames(5)
	game.player.reset_to(Vector3(unit.global_position.x - 7.0, ball.y, unit.global_position.z + 0.4), Vector3(13.0, 0.0, 0.0))
	var low := INF
	for tick in Engine.physics_ticks_per_second:
		await physics_frame
		low = minf(low, game.player.planar_velocity().length())
	t.check("a rolling ball crosses a closed jaw at full speed", low > 11.5 and game.player.ball_position().x > unit.global_position.x + 3.0, "slowest %.1f m/s" % low)
	t.check("and strikes it", unit.hp < 100000.0, "")
	unit.free()
	game.player.reset_to(ball)
	await _frames(30)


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
	unit.free()


# Jumping over the mark is an answer too: the jaw shuts under the ball and is stuck.
func _jumped() -> void:
	var unit = await _spawn(Vector3(8.0, 0.0, 2.0))
	unit.hp = 100000.0
	unit.prime_attack()
	while unit.phase != unit.Phase.WARN:
		await physics_frame
	while unit.phase == unit.Phase.WARN and unit.windup_run() < 0.8:
		await physics_frame
	game.player.reset_to(ball + Vector3.UP * 1.0, Vector3.UP * 8.0)
	await _frames(roundi(Engine.physics_ticks_per_second * 0.5))
	t.check("a ball over the jaw but off the floor passes", unit.bitten == 0 and unit.is_stuck(), "bitten %d" % unit.bitten)
	unit.free()
	game.player.reset_to(ball)
	await _frames(30)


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
	if unit.machine != null:
		var a_warn := _jaw_rx(unit, "PitJawA")
		var b_warn := _jaw_rx(unit, "PitJawB")
		t.check("%d Hz jaws stand in a clear V within 0.3 s" % rate, unit.phase == unit.Phase.WARN and absf(a_warn) >= 0.55 and absf(b_warn) >= 0.55, "A=%.2f B=%.2f" % [a_warn, b_warn])
		for tick in rate:
			if unit.phase == unit.Phase.LIVE:
				break
			await physics_frame
		t.check("%d Hz full warning" % rate, absf(unit.last_warn - 1.0) <= 1.01 / rate, str(unit.last_warn))
		await _frames(roundi(rate * 0.1))
		var a_snap := _jaw_rx(unit, "PitJawA")
		var b_snap := _jaw_rx(unit, "PitJawB")
		t.check("%d Hz strike shuts both jaws" % rate, absf(a_snap) >= 1.2 and absf(b_snap) >= 1.2, "A=%.2f B=%.2f" % [a_snap, b_snap])
		unit.free()
		return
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
	seated = anchor.global_transform if anchor else Transform3D.IDENTITY
	t.check("%d Hz jaws load before contact" % rate, unit.phase == unit.Phase.WARN and front.rotation.x > -0.6 and teeth.get_instance_shader_parameter(&"inst_emit_energy") > glow and (not burst or not burst.visible), "")
	for tick in rate:
		if unit.phase == unit.Phase.LIVE:
			break
		await physics_frame
	t.check("%d Hz full warning" % rate, absf(unit.last_warn - 1.0) <= 1.01 / rate, str(unit.last_warn))
	await _frames(roundi(rate * 0.1))
	seated.origin = anchor.global_position if anchor else Vector3.ZERO
	t.check("%d Hz strike at fixed axle" % rate, front.rotation.x < -1.2 and rear.rotation.x > 1.2 and burst and burst.visible and anchor.global_transform.is_equal_approx(seated), "")
	unit.free()


func _run() -> void:
	var old_clips := EnemyClips.headless
	EnemyClips.headless = true
	await _boot()
	await _bite()
	await _keeps_its_way()
	await _one_at_a_time()
	await _gets_away()
	await _crossed()
	await _off_floor()
	await _jumped()
	await _pulled_out()
	await _slam()
	await _kept_clear()
	var original_rate := Engine.physics_ticks_per_second
	var old_idle := Motion.headless_idle
	Motion.headless_idle = true
	for rate in [60, 90, 120]:
		await _snap(rate)
		for speed in [12.0, 14.0, 26.0]:
			await _rolled_over(speed)
	Engine.physics_ticks_per_second = original_rate
	Motion.headless_idle = old_idle
	EnemyClips.headless = old_clips
	game.free()
	quit(t.verdict())
