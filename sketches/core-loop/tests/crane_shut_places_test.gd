# smoke: solo timeout=360s
extends SceneTree

# The gate crane picks no tight place to come down: nothing within 12 m of a pier of the Dam's stoplog gate or of
# its standing wall, and nothing that reaches into the Flume's trough, mouth to end, ridden or not, with the box on
# its hook counted. Asked of the running game: a ball rolls past, and each place the crane would take is measured here against the gate's row and the trough's shape.
# Once the wall has burst, only the piers stay shut.
# At 90 Hz beside the trough it never comes down in it: not straight away from the ball, not on a slab met on the way
# and not on the flight a ride saw hit the trough's wall. Knocked in, it is out again after a beat's warning without
# going over a ball close by.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Stoplogs := preload("res://src/world/stoplogs.gd")
const Fisher := preload("res://src/combat/rogue_fisher.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

const SEED := 31
const OFF_M := 12.0
const SPEEDS := [15.0, 22.0, 30.0]
# Where the crane is when it looks, beside the gate on either side of it.
const CRANE_AT := [Vector2(150.0, 70.0), Vector2(106.0, 118.0), Vector2(128.0, 60.0)]

var _game
var _gate := {}
# Times a crane stood in the trough with no way out, over every case run here.
var _stayed := 0
var _t := preload("res://tests/support/t.gd").new("crane_shut_places_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.rng.seed = SEED
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.ctx.calm = true
	for i in 4:
		await physics_frame
	_gate = ParkSchema.read_file("res://src/world/park/park_dam.json").data.stoplog_rows[0]
	await _by_the_gate()
	_after_the_burst()
	await _by_the_trough()
	await _out_of_the_trough()
	_game.free()
	await physics_frame
	quit(_t.verdict())


# How far a place is from the nearest pier, or from the wall while it holds, on the flat.
func _off_gate(place: Vector3) -> float:
	var bays := int(_gate.bays)
	var end := bays * 0.5 * Stoplogs.BAY_M
	var x := place.x - float(_gate.at[0])
	return Vector2(x - clampf(x, -end, end), place.z - float(_gate.at[1])).length()


func _crane(x: float, z: float) -> Node3D:
	var rogue = _game.ctx.spawner.spawn_enemy("rogue_crane", _game.ctx.terrain.drop_point(x, z, 4.0))
	rogue.set_physics_process(false)
	rogue.meet(1)
	return rogue


func _by_the_gate() -> void:
	var middle := Vector3(float(_gate.at[0]), 0.0, float(_gate.at[1]))
	for speed: float in SPEEDS:
		var asked := 0
		var near := INF
		for at: Vector2 in CRANE_AT:
			var crane := _crane(at.x, at.y)
			for back: float in [60.0, 45.0, 30.0, 15.0, 0.0, -15.0]:
				_game.player.reset_to(_game.ctx.terrain.drop_point(middle.x, middle.z - back, 1.05), Vector3.BACK * speed)
				_game.camera.snap(Vector3.BACK)
				await physics_frame
				for spot: Vector3 in [crane.landing_spot(), crane.stand_ahead()]:
					if spot.is_finite():
						asked += 1
						near = minf(near, _off_gate(spot))
			crane.free()
		_t.check("%.0f m/s: (control) by the gate it finds places at all (%d)" % [speed, asked], asked > 0)
		_t.check("%.0f m/s: none of them is within %.0f m of the gate (nearest %.1f m)" % [speed, OFF_M, near], near >= OFF_M)


# Ten metres before the middle of a bay: by the wall while it holds, clear of both piers once it has gone.
func _after_the_burst() -> void:
	var gate = get_nodes_in_group("crane_shut_places").filter(func(node): return node is Stoplogs)[0]
	var middle := Vector3(float(_gate.at[0]), 0.0, float(_gate.at[1]))
	var before_bay := middle + Vector3(0.0, 0.0, -10.0)
	var by_pier := middle + Vector3(Stoplogs.BAY_M * 0.5, 0.0, -6.0)
	_t.check("(control) before the burst a bay's approach is shut", gate.shuts(before_bay, 2.4) and gate.shuts(by_pier, 2.4))
	gate.flood.release()
	_t.check("after the burst the same approach is open, by a pier it is not", not gate.shuts(before_bay, 2.4) and gate.shuts(by_pier, 2.4))


func _by_the_trough() -> void:
	# The Flume's trough is a place of the stage: a calm game leaves it out, so calm comes after it is built.
	_game.ctx.calm = false
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	var course = _game.world.activities.site("surge_run").course
	while not course.ready_to_ride():
		await physics_frame
	_game.ctx.calm = true
	var trough = course.trough
	var sites: Dictionary = ParkSchema.read_file("res://assets/park/park_flume/sites.json").data
	var home: Array = sites.rogue_places[0].at
	var own := _crane(float(home[0]), float(home[1]))
	var from_home: float = trough.room_inside(own.global_position) + own.reach_m()
	_t.check("trough: the crane's own place is clear of it (%.1f m)" % from_home, from_home <= 0.0)
	own.free()
	for ridden: bool in [true, false]:
		for speed: float in SPEEDS:
			var asked := 0
			var inside := -INF
			for on: float in [20.0, 40.0, 75.0, 130.0]:
				var d: float = trough.mouth_m + on
				var way: Vector3 = (trough.line.tangent(d) * Vector3(1.0, 0.0, 1.0)).normalized()
				var beside: Vector3 = trough.line.at(d) + way.cross(Vector3.UP) * 24.0
				var crane := _crane(beside.x, beside.z)
				if ridden:
					course.model.begin()
				for back: float in [45.0, 30.0, 15.0]:
					_game.player.reset_to(trough.line.at(d - back) + Vector3.UP * 1.05, way * speed)
					_game.camera.snap(way)
					await physics_frame
					for spot: Vector3 in [crane.landing_spot(), crane.stand_ahead()]:
						if spot.is_finite():
							asked += 1
							inside = maxf(inside, trough.room_inside(spot) + crane.reach_m())
				if ridden:
					course.model.ready_again()
				crane.free()
			var name := "trough %s, %.0f m/s: " % ["ridden" if ridden else "at rest", speed]
			_t.check(name + "(control) beside it it finds places at all (%d)" % asked, asked > 0)
			_t.check(name + "no part of it reaches in from any of them (%.1f m at most)" % inside, inside <= 0.0)


# Unit 14 at work beside the trough's 75th metre, `off` metres to one side, with the ball at rest `ball_off` metres to it.
func _beside(trough, off: float, ball_off: float) -> Dictionary:
	var d: float = trough.mouth_m + 75.0
	var across: Vector3 = (trough.line.tangent(d) * Vector3(1.0, 0.0, 1.0)).normalized().cross(Vector3.UP)
	var middle: Vector3 = trough.line.at(d)
	var at := middle + across * off
	var crane := _crane(at.x, at.z)
	var ball := middle + across * ball_off
	_game.player.reset_to(_game.ctx.terrain.drop_point(ball.x, ball.z, 1.05), Vector3.ZERO)
	_game.camera.snap(across)
	return {"crane": crane, "across": across, "middle": middle}


# Runs it for `seconds` and counts what it did: ticks stood in the trough, leaps, and how near its first way came to the ball.
func _run_it(trough, crane, seconds: float) -> Dictionary:
	var seen := {"stood": 0, "leaps": 0, "clear": INF}
	var flew := false
	crane.set_physics_process(true)
	for tick in int(seconds * Engine.physics_ticks_per_second):
		var from: Vector3 = crane.global_position if is_instance_valid(crane) else Vector3.ZERO
		await physics_frame
		if not is_instance_valid(crane) or crane.is_queued_for_deletion():
			break
		if crane.in_flight() and not flew:
			seen.leaps += 1
			if seen.leaps == 1:
				var way: Vector3 = (crane.goes_to - from) * Vector3(1.0, 0.0, 1.0)
				var to: Vector3 = (_game.player.ball_position() - from) * Vector3(1.0, 0.0, 1.0)
				seen.clear = (to - way * clampf(to.dot(way) / way.length_squared(), 0.0, 1.0)).length()
		flew = crane.in_flight()
		if not flew and trough.room_inside(crane.global_position) + crane.reach_m() > 0.0:
			seen.stood += 1
	if is_instance_valid(crane):
		_stayed += crane.stayed_tight
	return seen


func _out_of_the_trough() -> void:
	var usual := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 90
	var trough = _game.world.activities.site("surge_run").course.trough
	var away := float(Fisher.FISH.leave_metres)

	# It leaves straight away from the ball, and there lies the trough.
	var at := _beside(trough, away, away + 10.0)
	var crane = at.crane
	for i in 9:
		await physics_frame
	var plain: Vector3 = _game.ctx.terrain.drop_point(at.middle.x, at.middle.z, crane.half_height + 0.1)
	_t.check("leave: (control) the place straight away from the ball lies in the trough", trough.room_inside(plain) > 0.0)
	crane.break_off()
	var seen := await _run_it(trough, crane, 4.0)
	_t.check("leave: it leapt (%d) and never stood in the trough (%.2f s)" % [seen.leaps, seen.stood / 90.0], seen.leaps > 0 and seen.stood == 0)
	if is_instance_valid(crane):
		crane.free()

	# The place beyond the trough is clear, and a slab over the trough meets it on the way there.
	at = _beside(trough, away * 0.5, away * 0.5 + 10.0)
	crane = at.crane
	for i in 9:
		await physics_frame
	var far: Vector3 = at.middle - at.across * away * 0.5
	far = _game.ctx.terrain.drop_point(far.x, far.z, crane.half_height + 0.1)
	_t.check("cut short: (control) with nothing in the way it may leap across", crane.may_leap_to(far, Fisher.FISH.leave_seconds) and not crane.meets_shut(far, crane.seconds_over(far, Fisher.FISH.leave_seconds)))
	var slab := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(24.0, 1.0, 24.0)
	slab.add_child(box)
	_game.add_child(slab)
	var seconds: float = crane.seconds_over(far, Fisher.FISH.leave_seconds)
	var apex: float = (crane.global_position.y + far.y) * 0.5 + crane.GRAVITY * seconds * seconds / 8.0
	slab.global_basis = Basis.looking_at(at.across)
	slab.global_position = Vector3(at.middle.x, apex - crane.half_height - 3.0, at.middle.z) - at.across * 3.0
	await physics_frame
	await physics_frame
	_t.check("cut short: (control) the slab is in the way of the usual arc, and the place beyond it is itself clear", crane.meets_shut(far, seconds) and not crane.shut_out(far))
	crane.break_off()
	seen = await _run_it(trough, crane, 4.0)
	_t.check("cut short: it leapt (%d) and never stood in the trough (%.2f s)" % [seen.leaps, seen.stood / 90.0], seen.leaps > 0 and seen.stood == 0)
	if is_instance_valid(crane):
		crane.free()
	slab.free()

	# The flight a ride saw: across the trough to a free place, down its wall and in.
	var start := Vector3(-195.0, 49.7, -171.4)
	var aim := Vector3(-202.2, 37.3, -108.5)
	crane = _crane(start.x, start.z)
	crane.global_position = start
	_game.player.reset_to(_game.ctx.terrain.drop_point(start.x, start.z - 30.0, 1.05), Vector3.ZERO)
	await physics_frame
	_t.check("across: (control) the place aimed at is free, and the usual arc there meets the trough", not crane.shut_out(aim) and crane.meets_shut(aim, 2.14))
	var clear: float = crane.clear_seconds(aim, 2.14) if crane.may_leap_to(aim, 2.14) else INF
	crane.begin_act(Fisher.Act.LEAP)
	if is_finite(clear):
		crane.leap_to(aim, clear)
	seen = await _run_it(trough, crane, clear + 1.0 if is_finite(clear) else 4.0)
	_t.check("across: %s, and it never stood in the trough (%.2f s)" % ["on a higher arc of %.2f s" % clear if is_finite(clear) else "not taken", seen.stood / 90.0], seen.stood == 0)
	crane.free()

	# Lying open beside it with the ball close by, it is knocked in.
	at = _beside(trough, 24.0, 17.0)
	crane = at.crane
	for i in 9:
		await physics_frame
	crane.begin_act(Fisher.Act.OPEN)
	crane.knock(-at.across, 600.0)
	var most: float = crane.beat() + 1.0
	seen = await _run_it(trough, crane, 6.0)
	_t.check("knock: (control) it was knocked into the trough", seen.stood > 0)
	_t.check("knock: out again after %.2f s standing there, at most a beat and a second (%.2f s)" % [seen.stood / 90.0, most], seen.leaps > 0 and seen.stood / 90.0 <= most)
	_t.check("knock: its way out passes %.1f m from the ball" % seen.clear, seen.clear >= crane.radius + 1.0)
	crane.free()
	_t.check("everywhere here a way out was found: what a crane does without one was not reached (%d times)" % _stayed, _stayed == 0)
	Engine.physics_ticks_per_second = usual
