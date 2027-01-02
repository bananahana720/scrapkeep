extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# Rivet's sprint and a cable of the player's fourth park: a ball that comes near a rail, or crosses it, keeps its
# own way to the last degree. One that rolls along the rail and touches it is taken along, no slower than it came.

const PlayerBall := preload("res://src/movement/player_ball.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const RivetKit := preload("res://src/combat/rivet_kit.gd")

# guards: src/combat/rivet_kit.gd _end_rail_ride _leave_rail
const STAGE := 4
const RAIL := "great_room_cenote_zip"
const RATES := [60, 90, 120]
const SPEED := 14.0
# Where on the rail nothing else stands in the way.
const WHERE := 0.4
const CROSS_DEG := 50.0
# The sprint may bend the way of the ball this much more than the same pass without it.
const BEND_DEG := 3.0

var _t := T.new("rivet_rail_touch_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var def: Resource = ClassDef.by_id("runner_gunner")
	_game.run.class_def = def
	_game.player.fit_class(def)
	for i in 60:
		await physics_frame
	var kit = _game.combat.get_node("RivetKit")
	var rails: Array = kit.map_rails().filter(func(r): return r["id"] == RAIL)
	if _t.eq("the park has its rail", rails.size(), 1):
		var usual := Engine.physics_ticks_per_second
		for rate in RATES:
			Engine.physics_ticks_per_second = rate
			await _passes(kit, rails[0], rate)
		Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


func _passes(kit, rail: Dictionary, rate: int) -> void:
	var along: Vector3 = ((rail["to"] - rail["from"]) * Vector3(1, 0, 1)).normalized()
	var across := along.rotated(Vector3.UP, deg_to_rad(CROSS_DEG))
	var beside := along.cross(Vector3.UP).normalized()
	var half: Vector2 = rail.get("half", Vector2.ZERO)
	var middle: Vector3 = rail["from"].lerp(rail["to"], WHERE)
	var top := Vector3.UP * (half.y + 1.05)
	var plain := await _sprint(kit, middle - across * 8.0 + top, across, rate, false)
	var crossed := await _sprint(kit, middle - across * 8.0 + top, across, rate)
	_t.check("%d Hz: the way across is free" % rate, plain["bend"] <= BEND_DEG, str(plain))
	_t.check("%d Hz: a sprint across the rail is not taken" % rate, not crossed["taken"], str(crossed))
	_t.check("%d Hz: a sprint across the rail keeps its way" % rate, crossed["bend"] <= plain["bend"] + BEND_DEG, "%s, plain %s" % [crossed, plain])
	var near := await _sprint(kit, middle + beside * (half.x + 3.0) + top, along, rate)
	_t.check("%d Hz: a sprint three metres beside the rail is not taken" % rate, not near["taken"], str(near))
	var on := await _sprint(kit, middle + top, along, rate)
	_t.check("%d Hz: a sprint along the rail and on it is taken" % rate, on["taken"], str(on))
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: put elsewhere, it is off the rail at once" % rate, _put_off(kit, rail))
	_t.check("%d Hz: the rail never slows it" % rate, on["slowest"] >= SPEED - 0.5, str(on))


func _put_off(kit: RivetKit, rail: Dictionary) -> bool:
	var ball: PlayerBall = _game.player
	var from: Vector3 = rail["from"]
	kit.rail_ride = {"ride": RideRail.line("zip", from, rail["to"], SPEED, SPEED), "via": "haul"}
	ball.reset_to(from + Vector3.UP * 20.0)
	return kit.rail_ride.is_empty()


# A short sprint from `at` along `way`: whether a rail took the ball, the biggest turn in one step, and its lowest speed.
func _sprint(kit, at: Vector3, way: Vector3, rate: int, shift := true) -> Dictionary:
	var player = _game.player
	player.fit_class(ClassDef.by_id("runner_gunner"))
	# Off the last rail, and long enough that the next one may be taken at once.
	_source.press = {}
	_source.hold = {}
	for i in rate:
		player.reset_to(at)
		await physics_frame
	_t.check("%d Hz: it starts free of any rail" % rate, kit.rail_ride.is_empty())
	player.reset_to(at, way * SPEED)
	_source.press = {"shift_pressed": shift}
	_source.hold = {"shift_held": shift}
	var out := {"taken": false, "bend": 0.0, "slowest": INF, "sprinted": false}
	var last := way
	# Until it is over the middle of the rail; what stands behind it is not the rail's doing.
	for i in int(rate * 8.0 / SPEED):
		await physics_frame
		var v: Vector3 = player.planar_velocity()
		if v.length() > 1.0:
			out["bend"] = maxf(out["bend"], rad_to_deg(last.angle_to(v)))
			last = v
		out["slowest"] = minf(out["slowest"], v.length())
		out["taken"] = out["taken"] or not kit.rail_ride.is_empty()
		out["sprinted"] = out["sprinted"] or player.kit.sprinting
	_t.check("%d Hz: the ball %s" % [rate, "sprints" if shift else "does not sprint"], out["sprinted"] == shift, str(out))
	return out
