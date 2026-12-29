# smoke: solo timeout=300s
extends "res://tests/rogue_locked_test.gd"

# A machine on its way home that a ball clips flies to the side it already stands on, clear of the ball's line, so that
# the ball does not meet it a second time. At 60, 90 and 120 Hz: every kind is clipped off its middle on both sides, turned
# four ways, on open ground. In the Sinkhole a skip is clipped where rock stands a few metres beside it.
# PLANT --plant-other-side -> [60 Hz, rogue_skip: clipped off its middle it flies to its own side]
# PLANT --plant-feet-catch -> [90 Hz, rogue_crane: clipped off its middle the ball never rolls through it]
# PLANT --plant-solid-at-once -> [90 Hz, rogue_crane: that acts freely is hit once]

const CLIPPED_MPS := 27.0
const TURNS := [0.0, 90.0, 180.0, 270.0]
const OFF_M := [-3.5, -1.5, 1.5, 3.5]
const RUN_UP := 7.0
const WATCH_S := 1.3
# As soon as the throw is over the crane may leap away, and in the air it lets the ball pass without a blow.
const CRANE_HELD_S := 0.45
# At this pace and from there a crane that is free was hit twice: its throw was over with the ball still beside it.
const CRANE_CLIPPED_MPS := 20.0
const CRANE_CLIPPED := Vector2(1.5, 90.0)
const PLANTS := {
	"--plant-feet-catch": ["	_fly_aside(delta)\n", "	_slide_body()\n"],
	"--plant-solid-at-once": ["	if not _ball_passes():\n", "	if true:\n"],
}
const SINKHOLE := "park_sinkhole"
const ParkDefs := preload("res://src/core/park_defs.gd")
# Where the ball and the skip stood when it was thrown across the ball's line.
const BY_ROCK_BALL := Vector2(18.7, 268.8)
const BY_ROCK_SKIP := Vector2(20.7, 265.0)

var stage := 1


func _initialize() -> void:
	t = T.new("rogue_thrown_side_test")
	for plant: String in PLANTS:
		if T.plant_active(plant):
			var script: GDScript = load("res://src/combat/rogue.gd")
			assert(script.source_code.contains(PLANTS[plant][0]), "the planted line is gone")
			script.source_code = script.source_code.replace(PLANTS[plant][0], PLANTS[plant][1])
			script.reload()
	super._initialize()


func _enter() -> void:
	game.ctx.calm = true
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 500:
		await physics_frame
		if i > 5 and game.ctx.terrain.rows_ready(stage) and game.ctx.terrain.is_ready(stage) and game.flow.in_play():
			break


func _goes_home(hz: int, kind: String) -> void:
	var says := "%d Hz, %s: " % [hz, kind]
	var rogue := await _sent_home(kind)
	if not t.check(says + "it goes home", is_instance_valid(rogue) and rogue.leaving):
		return
	var across := []
	var twice := []
	var through := []
	var met := 0
	for turn: float in TURNS:
		for off: float in OFF_M:
			var way := await _clip(rogue, OPEN_GROUND + Vector2(0.0, -RUN_UP), OPEN_GROUND + Vector2(off, 0.0), Vector3.BACK, turn)
			met += int(way.hits > 0)
			if way.hits > 0 and way.aside < 0.0:
				across.append("%.1f m off, turned %d: %.1f m" % [off, turn, way.aside])
			if way.nearest < -TOUCHES_M - 2.0 * CLIPPED_MPS / hz:
				through.append("%.1f m off, turned %d: %.2f m" % [off, turn, way.nearest])
			if way.hits > 1:
				twice.append("%.1f m off, turned %d: %d" % [off, turn, way.hits])
	t.check(says + "clipped off its middle it flies to its own side", met >= 12 and across.is_empty(), "%d met; across: %s" % [met, ", ".join(across)])
	t.check(says + "clipped off its middle the ball never rolls through it", through.is_empty(), ", ".join(through))
	t.check(says + "clipped off its middle it is hit once", twice.is_empty(), ", ".join(twice))
	rogue.queue_free()
	game.world.rogue = null
	if kind == "rogue_crane":
		await _enter()
		rogue = await _sent_home(kind)
		var free := await _clip(rogue, OPEN_GROUND + Vector2(0.0, -RUN_UP), OPEN_GROUND + Vector2(CRANE_CLIPPED.x, 0.0), Vector3.BACK, CRANE_CLIPPED.y, INF)
		t.eq(says + "that acts freely is hit once", free.hits, 1)
		rogue.queue_free()
		game.world.rogue = null
		await _enter()
		await _check_end_throw_and_fight_on(says)
	if kind != "rogue_skip":
		return
	stage = range(1, ParkDefs.PARKS.size() + 1).filter(func(n): return ParkDefs.of(n).map == SINKHOLE)[0]
	await _enter()
	rogue = await _sent_home(kind)
	var by_rock := []
	for turn: float in TURNS:
		var way := await _clip(rogue, BY_ROCK_BALL - Vector2(RUN_UP, 0.0), BY_ROCK_SKIP, Vector3.RIGHT, turn)
		by_rock.append([way.hits, way.aside])
	t.check(says + "beside rock it flies to its own side and is hit once", by_rock.all(func(way): return way[0] <= 1 and way[1] >= 0.0)
		and by_rock.any(func(way): return way[0] == 1), str(by_rock))
	stage = 1


func _sent_home(kind: String) -> Node3D:
	game.world.rogue_plan.kind = kind
	var plan: Dictionary = game.world.rogue_plan
	game.player.reset_to(game.ctx.terrain.drop_point(plan.at.x + BESIDE_M, plan.at.y, Tuning.RADIUS + 0.05))
	game.ctx.calm = false
	for i in 30:
		await physics_frame
		if is_instance_valid(game.world.rogue):
			break
	game.ctx.calm = true
	var rogue: Node3D = game.world.rogue
	if not is_instance_valid(rogue):
		return null
	if rogue.has_method("begin_act"):
		rogue.begin_act(rogue.Act.OPEN)
	await _wait(0.2)
	game.flow.open_warden_fight()
	await _wait(0.1)
	rogue.set_physics_process(kind != "rogue_crane")
	await _wait(FOLDED_S)
	return rogue


# How often the ball hits the machine on one pass, and how far aside of the ball's line it ends, to the side it stood on
# or with a minus across it.
func _clip(rogue: Node3D, from: Vector2, at: Vector2, way: Vector3, turn: float, held_s := CRANE_HELD_S) -> Dictionary:
	# Held still, or it would step aside or leap away before the ball is there. So it flies one tick later than in play.
	rogue.set_physics_process(false)
	rogue.velocity = Vector3.ZERO
	rogue.end_throw()
	rogue.global_position = game.ctx.terrain.drop_point(at.x, at.y, rogue.half_height + 0.1)
	rogue.rotation.y = deg_to_rad(turn)
	game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.y, Tuning.RADIUS + 0.05), way * (CLIPPED_MPS if held_s == CRANE_HELD_S else CRANE_CLIPPED_MPS))
	game.camera.snap(way)
	game.player.exceptions.release(rogue)
	var side := way.cross(Vector3.UP)
	var stood := _middle_beside(rogue, side)
	var began := rogue.global_position
	deflected = 0
	var wakes := func(_e, _k, _p, _pl): rogue.set_physics_process(true)
	game.events.strike_deflected.connect(wakes)
	var aside := 0.0
	var nearest := INF
	var flies := 0
	for i in roundi(WATCH_S * Engine.physics_ticks_per_second):
		await physics_frame
		nearest = minf(nearest, Footprint.gap(rogue, game.player.ball_position()) - Tuning.RADIUS)
		flies += int(deflected > 0)
		if rogue.kind == "rogue_crane" and flies > held_s * Engine.physics_ticks_per_second:
			rogue.set_physics_process(false)
		if deflected > 0 and rogue.is_flung():
			aside = (rogue.global_position - began).dot(side)
			if T.plant_active("--plant-other-side"):
				aside = -aside
	game.events.strike_deflected.disconnect(wakes)
	var hits := deflected
	return {"hits": hits, "aside": aside * signf(stood), "nearest": nearest}


# How far beside the ball's line the middle of its solids lies. A long arm puts it elsewhere than the feet.
func _middle_beside(rogue: Node3D, side: Vector3) -> float:
	var low := INF
	var high := -INF
	for id in rogue.get_shape_owners():
		if rogue.is_shape_owner_disabled(id):
			continue
		var at: Transform3D = rogue.global_transform * rogue.shape_owner_get_transform(id)
		var box: AABB = at * rogue.shape_owner_get_shape(id, 0).get_debug_mesh().get_aabb()
		for k in 8:
			var beside: float = (box.get_endpoint(k) - game.player.ball_position()).dot(side)
			low = minf(low, beside)
			high = maxf(high, beside)
	return (low + high) * 0.5


func _check_end_throw_and_fight_on(says: String) -> void:
	# 1) end_throw() must still call _solid_again() after _lets_by ticks <= 0 while _ball_passes() stays true.
	var crane: Node3D = game.ctx.spawner.spawn_enemy("rogue_crane", game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, 4.8))
	crane.live = func() -> bool: return true
	crane.meet(1)
	crane.started = true
	crane.take_place({"at": [OPEN_GROUND.x, OPEN_GROUND.y]})
	crane.go_home()
	var gate_id: int = crane.get_shape_owners()[-1]
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x, OPEN_GROUND.y, Tuning.RADIUS + 0.05))
	game.player.exceptions.release(crane)
	crane.knock(Vector3.RIGHT, 20.0)
	for i in roundi(1.7 * Engine.physics_ticks_per_second):
		crane.take_place({"at": [crane.global_position.x, crane.global_position.z]})
		game.player.reset_to(game.ctx.terrain.drop_point(crane.global_position.x, crane.global_position.z, Tuning.RADIUS + 0.05))
		await physics_frame
	var held_late: bool = game.player.exceptions.holding(crane)
	var gate_off_late: bool = crane.is_shape_owner_disabled(gate_id)
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x + BESIDE_M, OPEN_GROUND.y, Tuning.RADIUS + 0.05))
	crane.end_throw()
	var gate_still_off: bool = crane.is_shape_owner_disabled(gate_id)
	t.check(says + "end_throw releases hold and gate after _lets_by <= 0",
		held_late and gate_off_late and not crane.is_flung() and not game.player.exceptions.holding(crane) and not gate_still_off,
		"held_late=%s gate_off_late=%s flung=%s held_after=%s gate_after=%s" % [held_late, gate_off_late, crane.is_flung(), game.player.exceptions.holding(crane), gate_still_off])

	# 2) fight_on() must end an active throw rather than leaking flung/hold/disabled gate into combat.
	game.player.reset_to(game.ctx.terrain.drop_point(crane.global_position.x, crane.global_position.z, Tuning.RADIUS + 0.05))
	crane.knock(Vector3.RIGHT, 20.0)
	await _wait(0.15)
	var flung_mid: bool = crane.is_flung()
	game.player.reset_to(game.ctx.terrain.drop_point(OPEN_GROUND.x + BESIDE_M, OPEN_GROUND.y, Tuning.RADIUS + 0.05))
	game.flow.unseal()
	var fought: bool = crane.fight_on()
	var gate_after_fight: bool = crane.is_shape_owner_disabled(gate_id)
	t.check(says + "fight_on ends active throw cleanly",
		flung_mid and fought and not crane.leaving and not crane.is_flung() and not game.player.exceptions.holding(crane) and not gate_after_fight,
		"flung_mid=%s fought=%s leaving=%s flung=%s held=%s gate=%s" % [flung_mid, fought, crane.leaving, crane.is_flung(), game.player.exceptions.holding(crane), gate_after_fight])
	game.player.exceptions.release(crane)
	crane.free()
