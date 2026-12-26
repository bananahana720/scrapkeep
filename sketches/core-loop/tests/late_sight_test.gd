extends SceneTree

# A late tick waits for a player who would notice it. In the running Islands, beside a machine at work, with a
# late tick long due: it comes to a ball that rolls slowly with the machine's arm before its eyes, and to no ball
# that is fast, in the air, looks away, stands too far from the arm to notice it, has a fight on or a warning running
# anywhere in the park. A warning that begins while the machines stand still ends the wait at once. Neither the ball nor the camera is touched by it.
# PLANT --plant-hasty -> [not to a fast ball beside the machine at 60 Hz]: a late tick does not mind how fast the ball is
# PLANT --plant-careless -> [a warning ends the wait at once at 60 Hz]: it minds no warning
# PLANT --plant-farsighted -> [it comes as far out as its limit and no farther]: it takes machines 5 m beyond its limit
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const LateSight := preload("res://src/world/late_sight.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const ISLANDS := 5
const WATCHED_S := 3.0
const PAST_DUE_S := 40.0
const BESIDE_M := 36.0
# The limit counts from the machine's middle, the test from the blade over it.
const BLADE_OFF_M := 3.0
# The park's own squalls and events go on in here. The longest warning of one is 10 s.
const QUIET_WITHIN_S := 30.0

var t := T.new("late_sight_test")
var g
var machine := Vector3.INF


class Hasty extends LateSight:
	func step(_delta: float, ctx, camera: Camera3D) -> bool:
		_slow_s = SLOW_FOR_S
		return super(0.0, _Slow.new(ctx), camera)


class Careless extends LateSight:
	func threatened(_ctx) -> bool:
		return false


# The same game with a ball that always says it is slow.
class _Slow:
	var player
	var destructibles
	var screen_busy
	var root
	func _init(ctx) -> void:
		root = ctx.root
		destructibles = ctx.destructibles
		screen_busy = ctx.screen_busy
		player = _Ball.new(ctx.player)


class _Ball:
	var state := {"grounded": true, "velocity": Vector3.ZERO}
	var back := Vector3.ZERO
	var _ball
	func _init(ball) -> void:
		_ball = ball
	func shown_position() -> Vector3:
		return _ball.shown_position() + back


class _Farther:
	var _real
	func _init(real) -> void:
		_real = real
	func arms_at_work(from: Vector3, near_m: float, far_m: float) -> Array[Vector3]:
		return _real.arms_at_work(from, near_m, far_m + 5.0)


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		g.flow.enter_stage(ISLANDS, Vector3.ZERO, false)
		await physics_frame
		await physics_frame
		# The opening beat has the right of way, so it goes first.
		var frames := 0
		while (g.world.beat_watch.clock_s < 4.0 or g.ctx.deep_beat.falling() or g.ctx.deep_beat.is_loose()) and frames < hz * 20:
			await physics_frame
			frames += 1
		g.world.beat_watch.rows = []
		if T.plant_active("--plant-hasty"):
			g.world.tick_watch.sight = Hasty.new()
		if T.plant_active("--plant-careless"):
			g.world.tick_watch.sight = Careless.new()
		await _cases(hz)
	g.free()
	quit(t.verdict())


func _cases(hz: int) -> void:
	var spot := _spot()
	t.check("a machine at work with open ground beside it at %d Hz" % hz, spot.is_finite(), str(spot))
	if not spot.is_finite():
		return
	g.player.reset_to(spot)
	for i in hz:
		await physics_frame
	spot = g.player.shown_position()
	var away := ((machine - spot) * Vector3(1, 0, 1)).normalized()
	var side := away.cross(Vector3.UP)
	await _quiet(hz)
	var seen: Dictionary = await _watch(hz, spot, side * 3.0, away)
	t.check("it comes to a slow ball that looks at the arm at %d Hz" % hz, seen["holds"] == 1 and seen["first_s"] >= LateSight.SLOW_FOR_S - 0.02, str(seen))
	t.check("the ball rolls on and the camera stays the player's", seen["jolt_mps"] < 1.0 and seen["turned"] < 0.02, str(seen))
	await _quiet(hz)
	var fast: Dictionary = await _watch(hz, spot, side * 18.0, away, true)
	t.check("not to a fast ball beside the machine at %d Hz" % hz, fast["holds"] == 0 and fast["ticks"] >= 3 and fast["slowest"] > LateSight.SLOW_MPS
		and fast["grounded"] > 0.6, str(fast))
	await _quiet(hz)
	var turned: Dictionary = await _watch(hz, spot, side * 3.0, -away)
	t.check("not to one that looks away", turned["holds"] == 0, str(turned))
	await _quiet(hz)
	await _reach(spot, away)
	await _quiet(hz)
	var high: Dictionary = await _watch(hz, spot + Vector3.UP * 50.0, Vector3.ZERO, away)
	t.check("not to one in the air", high["holds"] == 0, str(high))
	await _quiet(hz)
	g.ctx.events.boss_arena_entered.emit()
	var fight: Dictionary = await _watch(hz, spot, side * 3.0, away)
	t.check("not in a fight", fight["holds"] == 0, str(fight))
	g.ctx.screen_busy.fight_over()
	await _quiet(hz)
	var warning := Node3D.new()
	g.add_child(warning)
	warning.add_to_group(Threat.GROUP)
	warning.global_position = spot - away * 55.0
	var warned: Dictionary = await _watch(hz, spot, side * 3.0, away)
	t.check("not with a warning running behind its back", warned["holds"] == 0, str(warned))
	warning.free()
	await _quiet(hz)
	var after: Dictionary = await _watch(hz, spot, side * 3.0, away)
	t.check("and it comes once all that is over", after["holds"] == 1, str(after))
	await _quiet(hz)
	_every_warning(hz)
	await _gives_up(hz, spot, side * 3.0, away)


# How far from the arm the ball may stand. The camera keeps its view of the arm, only the ball's distance grows.
func _reach(spot: Vector3, away: Vector3) -> void:
	g.player.reset_to(spot)
	g.camera.snap(away)
	for i in 3:
		await physics_frame
	var ctx := _Slow.new(g.ctx)
	if T.plant_active("--plant-farsighted"):
		ctx.destructibles = _Farther.new(g.ctx.destructibles)
	var sight := LateSight.new()
	var camera := root.get_camera_3d()
	var reach := 0.0
	while sight.step(LateSight.SLOW_FOR_S, ctx, camera) and reach < LateSight.FAR_M * 2.0:
		reach = ctx.player.shown_position().distance_to(machine)
		ctx.player.back -= away * 0.5
	t.check("it comes as far out as its limit and no farther", absf(reach - LateSight.FAR_M) <= BLADE_OFF_M, "%.1f m" % reach)


# Waits until the park's own warnings are over, so that a case is about its own reason alone.
func _quiet(hz: int) -> void:
	var sight := LateSight.new()
	var met := {}
	var frames := 0
	while sight.threatened(g.ctx) and frames < hz * QUIET_WITHIN_S:
		for what: String in _threats():
			met[what] = true
		await physics_frame
		frames += 1
	if frames > 0:
		t.check("the park's own warning passes at %d Hz" % hz, not sight.threatened(g.ctx), "%s for %.1f s" % [met.keys(), float(frames) / hz])


func _threats() -> Array[String]:
	var out: Array[String] = []
	if g.ctx.screen_busy.fighting():
		out.append("fight")
	if g.world.events.squall_warning() > 0.0:
		out.append("squall")
	for state: Dictionary in g.world.events.park_states():
		if state.phase == EventDirector.ANNOUNCED:
			out.append(str(state.row.id))
	for group: StringName in LateSight.WARNINGS:
		for node: Node in get_nodes_in_group(group):
			out.append("%s %s" % [group, node.name])
	for node: Node in get_nodes_in_group("world_telegraphs"):
		if node.has_method("telegraphs"):
			for sign: Dictionary in node.telegraphs(g.player.shown_position()):
				out.append("%s %s" % [node.name, sign.cause])
	return out


# Each kind of warning and blow, for one moment: nobody but the late tick gets to see it.
func _every_warning(hz: int) -> void:
	var sight: LateSight = g.world.tick_watch.sight
	t.check("a quiet park threatens nobody at %d Hz" % hz, not sight.threatened(g.ctx), str(_threats()))
	for group: StringName in LateSight.WARNINGS:
		var sign := Node.new()
		sign.add_to_group(group)
		g.add_child(sign)
		t.check("a node in '%s' is a threat" % group, sight.threatened(g.ctx))
		sign.free()
	var states: Array = g.world.events.park_states()
	t.check("the park has events of its own", not states.is_empty())
	for state: Dictionary in states:
		var phase: int = state.phase
		state.phase = EventDirector.ANNOUNCED
		t.check("%s announced is a threat" % state.row.id, sight.threatened(g.ctx))
		state.phase = phase
	var camera := root.get_camera_3d()
	var ahead := camera.global_position - camera.global_basis.z * 30.0
	var card: Array[Rect2] = [Rect2(camera.unproject_position(ahead), Vector2.ONE)]
	t.check("an arm behind a card is not in view", LateSight.in_view(camera, ahead) and not LateSight.in_view(camera, ahead, card))


func _gives_up(hz: int, at: Vector3, velocity: Vector3, look: Vector3) -> void:
	var tick: WorkTick = g.ctx.work_tick
	await _overdue(tick, at, velocity, look)
	var frames := 0
	while not tick.holding() and frames < hz * 3:
		await physics_frame
		frames += 1
	var held := tick.holding()
	var warning := Node3D.new()
	warning.add_to_group(Threat.GROUP)
	g.add_child(warning)
	await physics_frame
	await physics_frame
	t.check("a warning ends the wait at once at %d Hz" % hz, held and not tick.holding(), "held %s" % held)
	warning.free()


# Open ground beside a machine, from where nothing hides its arm. Of all such places the one with the arm lowest over
# the ball: an arm on a ledge stands above the picture.
func _spot() -> Vector3:
	var best := Vector3.INF
	var lowest := INF
	for body: Node in g.ctx.destructibles.find_children("Arm", "MeshInstance3D", true, false):
		var from: Vector3 = (body as Node3D).global_position
		var arms: Array[Vector3] = g.ctx.destructibles.arms_at_work(from, 0.0, 8.0)
		if arms.is_empty():
			continue
		for k in 12:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 12.0)
			var at := from + way * BESIDE_M
			var drop: Vector3 = g.world.terrain.drop_point(at.x, at.z, 1.0)
			var eye := drop + way * 8.0 + Vector3.UP * 3.0
			var level := [Vector3.ZERO, way.cross(Vector3.UP) * 8.0, way.cross(Vector3.UP) * -8.0].all(func(by: Vector3) -> bool:
				return absf(g.world.terrain.drop_point(at.x + by.x, at.z + by.z, 1.0).y - drop.y) < 1.0)
			if level and arms[0].y - drop.y < lowest and _open(eye, arms[0]) and _open(drop, eye):
				lowest = arms[0].y - drop.y
				machine = arms[0]
				best = drop
	return best


func _open(from: Vector3, to: Vector3) -> bool:
	return g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


# Three seconds with a late tick due from the start. `keep` sends the ball over the same few metres again and again.
func _watch(hz: int, at: Vector3, velocity: Vector3, look: Vector3, keep := false) -> Dictionary:
	var tick: WorkTick = g.ctx.work_tick
	await _overdue(tick, at, velocity, look)
	var said := {"holds": 0, "ticks": 0, "first_s": INF, "slowest": INF, "jolt_mps": 0.0, "turned": 0.0, "grounded": 0.0}
	var now := [0.0]
	var on_hold := func(_turn: int):
		said["holds"] += 1
		said["first_s"] = minf(said["first_s"], now[0])
	var on_tick := func(_turn: int, _late: bool): said["ticks"] += 1
	tick.held.connect(on_hold)
	tick.struck.connect(on_tick)
	var was: Vector3 = g.player.state.velocity
	var faced: Vector3 = -g.camera.global_basis.z
	for i in int(WATCHED_S * hz):
		if keep and i % (hz / 5) == 0:
			g.player.reset_to(at, velocity)
			g.camera.snap(look)
			was = velocity
		await physics_frame
		now[0] += 1.0 / hz
		var is_now: Vector3 = g.player.state.velocity
		var faces: Vector3 = -g.camera.global_basis.z
		said["grounded"] += float(g.player.state.grounded) / int(WATCHED_S * hz)
		said["slowest"] = minf(said["slowest"], is_now.length())
		if tick.holding():
			said["jolt_mps"] = maxf(said["jolt_mps"], is_now.distance_to(was))
			said["turned"] = maxf(said["turned"], faces.angle_to(faced))
		was = is_now
		faced = faces
	tick.held.disconnect(on_hold)
	tick.struck.disconnect(on_tick)
	return said


func _overdue(tick: WorkTick, at: Vector3, velocity: Vector3, look: Vector3) -> void:
	tick.start(int(g.ctx.run.run_seed), ISLANDS)
	tick.put_off(PAST_DUE_S + 0.1)
	tick.step(PAST_DUE_S)
	g.player.reset_to(at, velocity)
	g.camera.snap(look)
	await physics_frame
