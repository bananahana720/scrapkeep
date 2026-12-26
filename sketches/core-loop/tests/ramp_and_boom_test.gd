extends SceneTree
# smoke: fixed-fps=90 timeout=300s
# PLANT --plant-late-push -> [the beam's rise is even at 60 Hz]

# Two machines that strike what stands and are a way up for what rolls. The flipper's plate throws a standing
# ball and is a ramp for a rolling one, also while it still stands after the attack. The tender's boom strikes
# a standing ball, misses a rolling one and sticks in the ground, where it carries a ball from its tip over the tug.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Flipper := preload("res://src/combat/ramp_flipper.gd")
const Tender := preload("res://src/combat/boom_tender.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(-20.0, -40.0)
const RISE_SPEED := 14.0
# The beam rises 0.41 m on each metre, and the ball may catch up with it by 2 m/s.
const RISE_MOST := 8.5


class YardGame extends Game:
	func _chosen_table():
		return YardTable


var game
var t := T.new("ramp_and_boom_test")
var hz := 90
var hits := []


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_tender")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	hz = Engine.physics_ticks_per_second
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass


func _ground(x: float, z: float) -> Vector3:
	return game.ctx.terrain.drop_point(x, z, 1.05)


static func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


# The machine beside a standing ball, `far` along the lane, with its warning running.
func _warning(kind: String, far: float):
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	hits.clear()
	game.player.reset_to(_ground(START.x, START.y))
	await _frames(roundi(hz * 0.4))
	var at := _ground(START.x, START.y + far)
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.4
	var unit = game.combat.spawn_enemy(kind, at)
	unit.hp = 10000.0
	unit.hit_player.connect(func(amount: float, _shove: Vector3): hits.append(amount))
	for tick in hz * 4:
		if unit.phase == unit.Phase.WARN:
			break
		unit.prime_attack()
		await physics_frame
	return unit


func _strikes_standing(kind: String, far: float, damage: float, way_least: float, up_least: float) -> void:
	var unit = await _warning(kind, far)
	var from: Vector3 = game.player.ball_position()
	var strayed := 0.0
	while unit.phase == unit.Phase.WARN:
		strayed = _flat(game.player.ball_position() - from)
		await physics_frame
	await _frames(3)
	t.check("%s leaves the ball alone while it warns, for 0.9 s or more" % kind, strayed < 0.05 and unit.last_warn >= 0.9, "%.3f m, %.2f s" % [strayed, unit.last_warn])
	t.eq("%s hurts a standing ball once" % kind, hits, [damage])
	var top := 0.0
	for tick in hz:
		await physics_frame
		top = maxf(top, game.player.ball_position().y - from.y)
	t.check("%s throws it off" % kind, _flat(game.player.ball_position() - from) > way_least and top > up_least, "%.1f m away, %.1f m up" % [_flat(game.player.ball_position() - from), top])
	t.eq("%s holds nothing" % kind, game.combat.fleet.holds.catches, 0)


# Rolls along +x through `at`, there in `lead_s`, and gives the slowest and highest of it.
func _roll(at: Vector3, speed: float, lead_s: float, watch_s: float, way := Vector3.RIGHT) -> Dictionary:
	var start := at - way * speed * lead_s
	game.player.reset_to(_ground(start.x, start.z), way * speed)
	var out := {"low": INF, "top": 0.0, "turned": 0.0}
	var floor_y: float = game.player.ball_position().y
	for tick in roundi(watch_s * hz):
		await physics_frame
		var motion: Vector3 = game.player.planar_velocity()
		out["low"] = minf(out["low"], motion.length())
		out["turned"] = maxf(out["turned"], rad_to_deg(motion.angle_to(way)))
		out["top"] = maxf(out["top"], game.player.ball_position().y - floor_y)
	return out


func _plate_is_a_ramp() -> void:
	for speed in [12.0, 25.0]:
		var unit = await _warning("ramp_flipper", 12.0)
		var at: Vector3 = unit.telegraph().center
		while unit.phase == unit.Phase.WARN and unit.windup_run() < 0.7:
			await physics_frame
		var row := await _roll(at, speed, 0.3, 0.7, unit.up_way())
		t.check("%.0f m/s goes up the snapping plate with all its speed" % speed, unit.rides == 1 and hits.is_empty() and row["low"] > speed - 1.0 and row["turned"] < 1.0 and row["top"] > 1.0,
			"rides %d, slowest %.1f m/s, %.1f m up, turned %.1f" % [unit.rides, row["low"], row["top"], row["turned"]])
	var late = await _warning("ramp_flipper", 12.0)
	var where: Vector3 = late.telegraph().center
	t.check("the plate is seen lying on the mark, and is gone from the machine's back", _plate_lies(late, where) and _flap_size(late) < 0.01, "flap %.3f" % _flap_size(late))
	# Away from the plate at the snap.
	game.player.reset_to(_ground(START.x - 14.0, START.y))
	while not late.is_ramp():
		await physics_frame
	t.check("the plate stands on after the attack without a red mark", late.phase == late.Phase.ROAM and late.telegraph() == null, "")
	var row := await _roll(where, 14.0, 0.3, 0.7, late.up_way())
	t.check("and lifts a ball that rolls over it", late.rides == 1 and row["top"] > 1.0 and row["low"] > 13.0, "rides %d, %.1f m up" % [late.rides, row["top"]])
	await _frames(roundi(hz * Flipper.STANDS_S))
	t.check("then it folds", not late.is_ramp(), "")
	await _frames(roundi(hz * (Flipper.FOLD_S + 0.1)))
	t.check("and the machine has it on its back again, once", not _plate_of(late).is_visible_in_tree() and _flap_size(late) > 0.99, "flap %.3f" % _flap_size(late))


func _plate_lies(unit, at: Vector3) -> bool:
	var plate := _plate_of(unit)
	return plate.is_visible_in_tree() and plate.top_level and plate.global_position.distance_to(at) < 0.5


func _plate_of(unit) -> Node3D:
	return unit.find_child("RampPlate", true, false)


# The bone the machine's own flap hangs on; next to nothing means it is not drawn.
func _flap_size(unit) -> float:
	var bones: Skeleton3D = unit.machine.skeleton
	return bones.get_bone_pose_scale(bones.find_bone("RampPlate")).x


func _boom_misses_and_sticks() -> void:
	var unit = await _warning("boom_tender", 6.0)
	while unit.phase == unit.Phase.WARN and unit.windup_run() < 0.6:
		await physics_frame
	var row := await _roll(_ground(START.x, START.y), 12.0, 0.35, 0.7)
	t.check("the boom does a rolling ball no harm", hits.is_empty() and unit.struck == 0 and row["low"] > 11.0 and row["turned"] < 1.0, "slowest %.1f m/s, hits %s" % [row["low"], hits])
	while unit.phase == unit.Phase.LIVE:
		await physics_frame
	t.check("and sticks in the ground", unit.is_stuck() and unit.telegraph() == null, "")
	# From the tip towards the tug.
	var tug: Vector3 = unit.global_position
	var tip: Vector3 = unit.float_position(4)
	var way := Vector3(tug.x - tip.x, 0.0, tug.z - tip.z).normalized()
	row = await _roll(tip, 14.0, 0.25, 1.1, way)
	var past: float = (game.player.ball_position() - tug).dot(way)
	t.check("a ball from its tip rolls up it and over the tug", unit.climbs == 1 and past > 2.0 and row["top"] > 2.4, "climbs %d, %.1f m past the tug, %.1f m up" % [unit.climbs, past, row["top"]])
	t.check("with all its speed, straight on", row["low"] > 13.0 and row["turned"] < 1.0, "slowest %.1f m/s, turned %.1f" % [row["low"], row["turned"]])
	t.check("and bursts the floats on the way", unit.pops >= 4, "%d" % unit.pops)
	await _frames(roundi(hz * Tender.STUCK_S))
	t.check("then the boom comes free", not unit.is_stuck(), "")


# The beam lifts a ball as fast as it is steep. A push that forgets the one before it shakes the ball up and down.
func _boom_rises_evenly() -> void:
	var original := Engine.physics_ticks_per_second
	for rate: int in [60, 90, 120]:
		hz = rate
		Engine.physics_ticks_per_second = rate
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / rate):
			await physics_frame
		var unit = await _warning("boom_tender", 6.0)
		while not unit.is_stuck():
			await physics_frame
		var tip: Vector3 = unit.float_position(4)
		var way: Vector3 = (unit.global_position - tip) * Vector3(1.0, 0.0, 1.0)
		way = way.normalized()
		var from: Vector3 = tip - way * RISE_SPEED * 0.25
		game.player.reset_to(_ground(from.x, from.z), way * RISE_SPEED)
		var least := INF
		var most := -INF
		var on := 0
		for tick in rate:
			await physics_frame
			if not unit.on_beam():
				continue
			on += 1
			if T.plant_active("--plant-late-push"):
				game.player.add_external_accel(Vector3.UP * (RISE_MOST - game.player.state.velocity.y) * rate)
			# The first ticks bring the ball from the ground on to the beam.
			if on > 3:
				least = minf(least, game.player.state.velocity.y)
				most = maxf(most, game.player.state.velocity.y)
		t.check("the beam's rise is even at %d Hz" % rate, on > rate / 5.0 and least > 0.0 and most < RISE_MOST, "%d ticks, %.1f to %.1f m/s" % [on, least, most])
	Engine.physics_ticks_per_second = original
	hz = original


func _run() -> void:
	await _boot()
	await _strikes_standing("ramp_flipper", 12.0, Flipper.FLING_DAMAGE, 5.0, 2.0)
	await _plate_is_a_ramp()
	await _strikes_standing("boom_tender", 6.0, Tender.BOOM_DAMAGE, 4.0, 0.2)
	await _boom_misses_and_sticks()
	await _boom_rises_evenly()
	game.free()
	quit(t.verdict())
