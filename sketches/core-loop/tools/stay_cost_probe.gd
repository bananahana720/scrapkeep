extends SceneTree

# What a stay costs beside a park's place (world/stay_place.gd). First the lightning alone: how often it strikes near the
# thing you hit in 30 s, how long each strike warns, and whether a ball that rolls off at the warning gets away, with
# the kites held and with them cut free. A bolt picked up is counted apart from health: it is a find, not a cost. Then the
# machines too: the health a stay of 20 s costs at each step, on the same seeds. The health is given back every tick, so
# a stay is never cut short. The ball circles the place at speed and does not fight or dodge: this is a steady player's
# upper bound, not a played stay.
# The circle lies wholly on ground: where the place stands near an edge its middle moves in. A ball thrown off is put back.
# --company tries other machines than the row's, without a bake: a JSON list as in stay_rows. A ball that does not fight
# never meets a second wave, which only replaces what is gone. --clear breaks each called machine that many seconds
# after it landed, and --stay makes the stay long enough to see how often they come.
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/stay_cost_probe.gd -- --stage=6 --part=held|free|0|1|2|3 [--seeds=4] [--first=1] [--ball=swing|circle|rest] [--company=JSON] [--clear=8 --stay=60]
# --ball says what the ball does in the stay. swing: it rolls past the place, stops, waits a second and rolls back, as
# someone does who hits the place and turns. circle: always at speed, so hardly anything meets it. rest: it stands still.
# A row whose ball was beside the place for less than USABLE of the time gives no number. --no-shift leaves the circle
# round the place itself, also over an edge: that must come out as NOT USABLE.
# tools/stay_cost_table.mjs runs the rows of both parks and prints one table.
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
# Ground this far outside the circle, and how far below the place it may lie before it counts as an edge.
const EDGE_M := 4.0
const DROP_M := 6.0
const SHIFT_MAX_M := 16
const BESIDE_M := 25.0
const USABLE := 0.8
# The line of the swing passes the place at this distance, so it never hits it and raises no step.
const PASS_M := 7.0
const TURN_S := 1.0
# The Crown sends nobody in the first 10 s of a stage (world/crown_crews.gd).
const OPENING_S := 10.5

var g
var stage := 6
var seeds := 4
var first := 1
var part := "held"
var company := []
var clear_s := 0.0
var stay_s := STAY_S
var middle := Vector3.ZERO
var put_back := 0
var no_shift := false
var ball_does := "circle"
var swing := 1.0
var waited := 0.0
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
		elif arg.begins_with("--first="):
			first = int(arg.trim_prefix("--first="))
		elif arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
		elif arg.begins_with("--company="):
			company = JSON.parse_string(arg.trim_prefix("--company="))
		elif arg.begins_with("--ball="):
			ball_does = arg.trim_prefix("--ball=")
		elif arg == "--no-shift":
			no_shift = true
		elif arg.begins_with("--clear="):
			clear_s = float(arg.trim_prefix("--clear="))
		elif arg.begins_with("--stay="):
			stay_s = float(arg.trim_prefix("--stay="))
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
	if not company.is_empty():
		g.ctx.terrain.map_for(stage).park.stay_rows[0].company = company
	await _enter(1)
	middle = _middle()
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


# The nearest middle for the circle with ground all round it, and the place itself where that has it.
func _middle() -> Vector3:
	var hit: Vector3 = _place().hit_at()
	for shift in 0 if no_shift else SHIFT_MAX_M:
		for k in 16:
			var at := hit + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 16.0) * shift
			if range(24).all(func(i):
				var rim := at + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 24.0) * (RING_M + EDGE_M)
				return g.ctx.terrain.height(rim.x, rim.z) > hit.y - DROP_M):
				return at
	if not no_shift:
		push_error("stay_cost_probe: no ground for a circle round the place")
	return hit


func _to_place(away := Vector3.ZERO) -> void:
	var at: Vector3 = _place().hit_at() + away
	at.y = g.ctx.terrain.height(at.x, at.z) + 1.3
	g.player.reset_to(at, Vector3.ZERO)
	await physics_frame


func _steer(wish: Vector3) -> void:
	var ahead: Vector3 = g.ctx.heading()
	var flat := Vector3(ahead.x, 0, ahead.z).normalized()
	g.player.source.hold["move"] = Vector2(wish.dot(flat.cross(Vector3.UP)), wish.dot(flat)).limit_length(1.0)


# What the ball of a stay does for one tick (--ball).
func _roll() -> void:
	if ball_does == "circle":
		await _circle()
		return
	var hit: Vector3 = _place().hit_at()
	var side := (middle - hit).normalized() if middle.distance_to(hit) > 0.1 else Vector3.RIGHT
	var line := hit + side * PASS_M
	var want := line + side.cross(Vector3.UP) * (RING_M * swing if ball_does == "swing" else 0.0)
	var ball: Vector3 = g.player.shown_position()
	if ball.y < middle.y - DROP_M:
		put_back += 1
		await _to_place(line - hit)
		ball = g.player.shown_position()
	var go := want - ball
	go.y = 0.0
	if go.length() < 2.0:
		waited += 1.0 / HZ
		if waited > TURN_S:
			swing = -swing
			waited = 0.0
	_steer((go.limit_length(CIRCLE_MPS) - g.player.planar_velocity()) / 3.0)
	_note(ball)


func _note(ball: Vector3) -> void:
	var off: Vector3 = ball - _place().hit_at()
	circled += 1
	beside += int(Vector2(off.x, off.z).length() < BESIDE_M and absf(off.y) < DROP_M)


# Hold a circle round the place at a steady speed, on a slope too: push towards the speed the ball should have here.
func _circle() -> void:
	var ball: Vector3 = g.player.shown_position()
	if ball.y < middle.y - DROP_M:
		put_back += 1
		await _to_place(middle - _place().hit_at() + Vector3(RING_M, 0, 0))
		ball = g.player.shown_position()
	var out := ball - middle
	out.y = 0.0
	var way: Vector3 = out.normalized() if out.length() > 0.1 else Vector3.RIGHT
	var want := way.cross(Vector3.UP) * CIRCLE_MPS + way * clampf(RING_M - out.length() - 2.0, -8.0, 8.0)
	_steer((want - g.player.planar_velocity()) / 3.0)
	_note(ball)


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
			await _circle()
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
	var charged: Array[float] = []
	var called := {}
	circled = 0
	beside = 0
	put_back = 0
	for number in range(first, first + seeds):
		await _enter(number)
		await _to_place(middle - _place().hit_at() + Vector3(RING_M, 0, 0))
		swing = 1.0
		waited = 0.0
		for i in int(OPENING_S * HZ):
			await _roll()
			await _tick()
		for i in step:
			_place().raise()
		g.ctx.calm = false
		for i in int(LEAD_S * HZ):
			await _roll()
			await _tick()
		lost.clear()
		var field = g.world.strike_field()
		var held: bool = field != null and field.carry.seconds_left() > 0.0
		for i in int(stay_s * HZ):
			await _roll()
			await _tick()
			var holds: bool = field != null and field.carry.seconds_left() > 0.0
			bolts += int(holds and not held)
			held = holds
			for enemy in get_nodes_in_group("enemy"):
				if enemy.has_meta("called_by"):
					called[enemy.get_instance_id()] = true
			if clear_s > 0.0:
				_break_old()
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
		charged.append(snappedf(total + float(lost.get("lightning", 0.0)), 0.1))
	var mean: float = costs.reduce(func(a, b): return a + b, 0.0) / costs.size()
	var share := float(beside) / maxi(1, circled)
	var row := {"stage": stage, "step": step, "seconds": int(stay_s), "seeds": seeds, "first": first, "ball": ball_does, "beside": roundi(100.0 * share), "put_back": put_back,
		"middle_off_m": roundi(middle.distance_to(_place().hit_at())), "called": called.size() / float(seeds), "alive": most, "usable": share >= USABLE}
	if not row.usable:
		print("ROW " + JSON.stringify(row))
		print("NOT USABLE stage=%d step=%d: the ball was beside the place for %d%% of the time" % [stage, step, row.beside])
		return
	row.merge({"cost": charged.reduce(func(a, b): return a + b, 0.0) / charged.size(), "each": charged, "by": by})
	print("ROW " + JSON.stringify(row))
	print("STAY step=%d seconds=%d health lost to machines mean=%.1f of %.0f each=%s most near=%d most alive at once=%d with a limit of %d for the ordinary ones, bolts picked up=%d by=%s beside the place %d%% of the time, its own machines standing at the end, all seeds %s" % [
		step, int(stay_s), mean, g.run.max_hp, costs, near, most, limit, bolts, by, roundi(100.0 * beside / maxi(1, circled)), came])


# A machine a step called is broken this long after it landed, as by a player who fights.
func _break_old() -> void:
	for enemy in get_nodes_in_group("enemy"):
		if not enemy.has_meta("called_by"):
			continue
		var age := int(enemy.get_meta("probe_ticks", 0)) + 1
		enemy.set_meta("probe_ticks", age)
		if age > clear_s * HZ:
			enemy.queue_free()
