extends SceneTree

# What a stay costs beside a park's place (world/stay_place.gd). First the lightning alone: how often it strikes near the
# thing you hit in 30 s, how long each strike warns, and whether a ball that rolls off at the warning gets away, with
# the kites held and with them cut free. A bolt picked up is counted apart from health: it is a find, not a cost. Then the
# machines too: the health a stay of 20 s costs at each step, on the same seeds. The health is given back every tick, so
# a stay is never cut short. The ball circles the place at speed and does not fight or dodge: this is a steady player's
# upper bound, not a played stay.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/stay_cost_probe.gd -- --stage=6 --part=held|free|0|1|2|3 [--seeds=4]
# One part a run, so the parts can run side by side: the lightning with the kites held or free, or the stay at a step.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StayPlace := preload("res://src/world/stay_place.gd")
const HZ := 90
const LONE_S := 30.0
const STAY_S := 20.0
# The first machines are on their way before the clock starts.
const LEAD_S := 6.0
const NEAR_M := 40.0
const RING_M := 14.0
const CIRCLE_MPS := 12.0
# The Crown sends nobody in the first 10 s of a stage (world/crown_crews.gd).
const OPENING_S := 10.5

var g
var stage := 6
var seeds := 4
var part := "held"
var lost := {}
var hits := 0
# How long the ball circled, and how long it was beside the place: a figure from a ball that rolled away says nothing.
var circled := 0
var beside := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			stage = int(arg.trim_prefix("--stage="))
		elif arg.begins_with("--seeds="):
			seeds = int(arg.trim_prefix("--seeds="))
		elif arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	Engine.physics_ticks_per_second = HZ
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.events.player_hit.connect(func(amount: float, source: String):
		lost[source] = float(lost.get(source, 0.0)) + amount
		hits += 1)
	await physics_frame
	await _enter(1)
	if part.is_valid_int():
		await _stays(int(part))
	elif g.world.strike_field() != null:
		await _lightning(false, part == "free")
		await _lightning(true, part == "free")
		await _get_away(part == "free")
	g.free()
	quit(0)


func _enter(number: int) -> void:
	seed(number)
	g.ctx.rng.seed = number
	g.ctx.calm = false
	g.flow.enter_stage(stage, Vector3.ZERO, false)
	g.ctx.calm = true
	for i in 10:
		await physics_frame


func _place() -> Node3D:
	for child in g.world.get_children():
		if child is StayPlace and not child.is_queued_for_deletion():
			return child
	return null


func _to_place(away := Vector3.ZERO) -> void:
	var at: Vector3 = _place().hit_at() + away
	at.y = g.ctx.terrain.height(at.x, at.z) + 1.3
	g.player.reset_to(at, Vector3.ZERO)
	await physics_frame


func _steer(wish: Vector3) -> void:
	var ahead: Vector3 = g.ctx.heading()
	var flat := Vector3(ahead.x, 0, ahead.z).normalized()
	g.player.source.hold["move"] = Vector2(wish.dot(flat.cross(Vector3.UP)), wish.dot(flat)).limit_length(1.0)


# Hold a circle round the place at a steady speed, on a slope too: push towards the speed the ball should have here.
func _circle() -> void:
	var ball: Vector3 = g.player.shown_position()
	var out: Vector3 = ball - _place().hit_at()
	out.y = 0.0
	var way: Vector3 = out.normalized() if out.length() > 0.1 else Vector3.RIGHT
	var want := way.cross(Vector3.UP) * CIRCLE_MPS + way * clampf(RING_M - out.length() - 2.0, -8.0, 8.0)
	_steer((want - g.player.planar_velocity()) / 3.0)
	circled += 1
	beside += int(out.length() < NEAR_M * 0.5)


# One step raised, and the kites cut free or not: free kites make the storm run faster (events/carried_strike.gd).
func _storm(free: bool) -> void:
	await _enter(1)
	_place().raise()
	if free:
		g.world.strike_field().carry.free_kites()


func _tick() -> void:
	await physics_frame
	g.run.heal(g.run.max_hp)


func _lightning(moving: bool, free: bool) -> void:
	await _storm(free)
	g.world.strike_field().carry.reset()
	await _to_place()
	lost.clear()
	circled = 0
	beside = 0
	var carry = g.world.strike_field().carry
	var began := 0
	var taken := 0
	var warnings: Array[float] = []
	var hum := -1.0
	var held := false
	for i in int(LONE_S * HZ):
		if moving:
			_circle()
		await _tick()
		var up: bool = carry.needle().is_finite() and carry.needle().distance_to(_place().hit_at()) < NEAR_M
		if up and hum < 0.0:
			began += 1
			hum = 0.0
		if up and not carry.live():
			hum += 1.0 / HZ
		elif up and hum > 0.0 and (warnings.is_empty() or warnings.size() < began):
			warnings.append(snappedf(hum, 0.01))
		if not up:
			hum = -1.0
		var holds: bool = carry.seconds_left() > 0.0
		taken += int(holds and not held)
		held = holds
	print("LIGHTNING step=1 kites=%s ball=%s seconds=%d began=%d bolts picked up=%d warnings=%s shortest=%s health lost=%s" % [
		"free" if free else "held", "circling" if moving else "still", int(LONE_S), began, taken, warnings, warnings.min(), lost])
	if moving:
		print("BESIDE the ball was beside the place for %d%% of that time" % roundi(100.0 * beside / maxi(1, circled)))


# From rest and from cruise, eight ways: full stick away from the rod as soon as the warning begins.
func _get_away(free: bool) -> void:
	await _storm(free)
	var carry = g.world.strike_field().carry
	var rod: Vector3 = g.ctx.terrain.map().park.stay_rows[0].strikes.map(func(s): return Vector3(s.at[0], 0, s.at[1]))[0]
	for speed in [0.0, g.player.tuning.tier_cruise()]:
		var away := 0
		var near: Array[float] = []
		for k in 8:
			var dir := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
			carry.reset()
			var start: Vector3 = rod + dir * 4.0
			start.y = g.ctx.terrain.height(start.x, start.z) + 1.3
			g.player.reset_to(start, dir * speed)
			var ticks := 0
			while not carry.needle().is_finite() and ticks < HZ * 3:
				await _tick()
				ticks += 1
			while carry.needle().is_finite() and carry.seconds_left() == 0.0:
				_steer(dir)
				await _tick()
				if carry.live() and near.size() == k:
					var at: Vector3 = g.player.shown_position()
					near.append(snappedf(Vector2(at.x - rod.x, at.z - rod.z).length(), 0.1))
			away += int(carry.seconds_left() == 0.0)
		g.player.source.hold = {}
		print("GET AWAY kites=%s from %.0f m/s: %d of 8 ways, metres from the rod when it goes live %s" % ["free" if free else "held", speed, away, near])


func _stays(step: int) -> void:
	var costs: Array[float] = []
	var by := {}
	var near := 0
	var bolts := 0
	var came := {}
	var most := 0
	var limit := 0
	circled = 0
	beside = 0
	for number in range(1, seeds + 1):
		await _enter(number)
		await _to_place(Vector3(RING_M, 0, 0))
		for i in int(OPENING_S * HZ):
			_circle()
			await _tick()
		for i in step:
			_place().raise()
		g.ctx.calm = false
		for i in int(LEAD_S * HZ):
			_circle()
			await _tick()
		lost.clear()
		var field = g.world.strike_field()
		var held: bool = field != null and field.carry.seconds_left() > 0.0
		for i in int(STAY_S * HZ):
			_circle()
			await _tick()
			var holds: bool = field != null and field.carry.seconds_left() > 0.0
			bolts += int(holds and not held)
			held = holds
			most = maxi(most, get_nodes_in_group("enemy").size())
			limit = maxi(limit, g.world.director.cap())
			if i % HZ == 0:
				near = maxi(near, g.world.get_tree().get_nodes_in_group("enemy").filter(func(e):
					return e.global_position.distance_to(g.player.shown_position()) < NEAR_M).size())
		for enemy in get_nodes_in_group("enemy"):
			if enemy.has_meta("called_by"):
				came[enemy.kind] = int(came.get(enemy.kind, 0)) + 1
		g.ctx.calm = true
		var total := 0.0
		for source in lost:
			if source != "lightning":
				total += lost[source]
			by[source] = snappedf(float(by.get(source, 0.0)) + lost[source], 0.1)
		costs.append(snappedf(total, 0.1))
	var mean: float = costs.reduce(func(a, b): return a + b, 0.0) / costs.size()
	print("STAY step=%d seconds=%d health lost to machines mean=%.1f of %.0f each=%s most near=%d most alive at once=%d with a limit of %d for the ordinary ones, bolts picked up=%d by=%s beside the place %d%% of the time, its own machines standing at the end, all seeds %s" % [
		step, int(STAY_S), mean, g.run.max_hp, costs, near, most, limit, bolts, by, roundi(100.0 * beside / maxi(1, circled)), came])
