extends SceneTree

const Game := preload("res://src/game.gd")
const GoalStops := preload("res://src/core/goal_stops.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

# Where rock stands between the ball and the Warden, a park's layout names places one can roll to.
# The goal lamp shows them in order. A stop once done stays done, also when the ball rolls back; a
# ball that lands in a later box has done the earlier ones. A death or a new start begins again.
#
# PLANT --plant-no-rock -> [nor does rock before it change that], [nor another short look]

const FIRST := {"at": [40, -300], "until": [20, -320, 60, -280]}
const SECOND := {"at": [80, -200], "until": [60, -220, 100, -180], "mast": true}
const ALONG := Vector2(150.0, -400.0)

var _t := preload("res://tests/support/t.gd").new("goal_stops_test")
var _game


func _initialize() -> void:
	_order()
	_layout()
	_run()


func _order() -> void:
	var way := GoalStops.new([FIRST, SECOND])
	_t.eq("the first stop comes first", way.at(), Vector2(40.0, -300.0))
	_t.check("a ball beside the box has not done it", not way.pass_by(Vector2(61.0, -300.0)))
	_t.check("a ball in the box has", way.pass_by(Vector2(25.0, -315.0)))
	_t.eq("then comes the second", way.at(), Vector2(80.0, -200.0))
	_t.check("rolling back through the first box changes nothing", not way.pass_by(Vector2(40.0, -300.0)))
	_t.eq("and the second stays", way.at(), Vector2(80.0, -200.0))
	way.pass_by(Vector2(80.0, -200.0))
	_t.check("after the last there is no stop", not way.at().is_finite())
	way = GoalStops.new([FIRST, SECOND])
	way.pass_by(Vector2(80.0, -200.0))
	_t.check("whoever lands in the later box skips the earlier stop", not way.at().is_finite())
	_t.check("a park without stops has none", not GoalStops.new([]).at().is_finite())


func _layout() -> void:
	var fixture: Dictionary = ParkSchema.load_park("res://src/world/park/park_test.json")["data"]
	var said := func(stops) -> bool:
		var park := fixture.duplicate(true)
		park["landmark"]["goal_stops"] = stops
		return not ParkSchema.validate(park).is_empty()
	_t.check("a layout may name stops", not said.call([FIRST, SECOND]))
	_t.check("a box with its corners the wrong way round is refused", said.call([{"at": [0, 0], "until": [10, 10, -10, 20]}]))
	_t.check("a mast is asked for with true or false", said.call([{"at": [0, 0], "until": [-1, -1, 1, 1], "mast": "tall"}]))
	_t.check("a stop without a box is refused", said.call([{"at": [0, 0]}]))


func _roll_to(at: Vector2) -> void:
	_game.player.reset_to(Vector3(at.x, _game.ctx.terrain.height(at.x, at.y) + 1.2, at.y))
	for i in 2:
		_game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame


# Holds the ball where the camera sees the Warden for so long, with or without a wall in between. The eye
# stands clear of the ground, so that nothing else is in the way.
func _before_eyes(seconds: float, wall: Node3D) -> void:
	var cam: Camera3D = _game.camera.cam
	var warden: Node3D = _game.flow.warden
	var point: Vector3 = warden.family_point_at()
	# From the Warden's own place, as the game measures it: the machine itself may hang before that.
	var at := Vector3(point.x, point.y + 6.0, warden.home.z - float(warden.get_meta("sight_radius")) * 0.9)
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		_game.player.reset_to(at)
		_game.camera.snap(Vector3.BACK, -0.3)
		if wall != null:
			wall.global_position = cam.global_position + cam.global_position.direction_to(point) * 20.0
		await physics_frame


# The one place the goal marks point to.
func _goal() -> Vector2:
	var goals: Array = _game.hud.edge_markers.targets().filter(func(target): return target.kind == "warden_engaged")
	return Vector2(goals[0].at.x, goals[0].at.z) if goals.size() == 1 else Vector2.INF


# Where the goal mark leads without a stop: to the place the Warden names, or to the Warden.
func _lead() -> Vector2:
	var place = _game.flow.warden.where_now()
	var at: Vector3 = place if place != null else _game.flow.warden.global_position
	return Vector2(at.x, at.z)


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var flow = _game.flow
	flow.press_start()
	flow.choose_class(0)
	_game.ctx.calm = true
	flow.force_warden = true
	# What a park shows before its Warden is park_lead_test's.
	_game.world.park_lead.set_physics_process(false)
	_game.ctx.terrain.map_for(1).goal_stops = [FIRST, SECOND]
	flow.enter_stage(1, Vector3.ZERO, false)
	var first := Vector2(40.0, -300.0)
	var second := Vector2(80.0, -200.0)
	await _roll_to(ALONG)
	_t.eq("the lamp shows the first stop", _goal(), first)
	_game.hud.edge_markers._process(0.1)
	_t.check("a stop has no mast of its own", not _game.world.goal_mast.visible)
	await _roll_to(first)
	_t.eq("then the second", _goal(), second)
	_game.hud.edge_markers._process(0.1)
	var mast: Vector3 = _game.world.goal_mast.global_position
	_t.check("unless the park asks for one", _game.world.goal_mast.visible and Vector2(mast.x, mast.z).distance_to(second) < 20.0)
	await _roll_to(ALONG)
	_t.eq("and keeps it when the ball rolls back", _goal(), second)

	flow.retry_stage()
	await _roll_to(ALONG)
	_t.eq("after a death the way begins again", _goal(), first)
	await _roll_to(second)
	_t.check("past the last stop the Warden is the goal", _goal().is_equal_approx(_lead()), str(_goal()))

	# The lamp says the same as the eyes: a Warden in plain view is the goal, whatever stops are left.
	flow.enter_stage(1, Vector3.ZERO, false)
	_game.camera.snap(Vector3.FORWARD)
	await _roll_to(Vector2(flow.warden.home.x, flow.warden.home.z) + Vector2(0.0, -float(flow.warden.get_meta("sight_radius")) * 0.9))
	_t.eq("near the Warden the stop is still the goal while it is not seen", _goal(), first)
	var told: Array[int] = []
	_game.events.warden_sighted.connect(func(stage: int): told.append(stage))
	await _before_eyes(flow.SEEN_S * 0.5, null)
	_t.eq("one short look announces it and leaves the stop", [told.size(), _goal()], [1, first])
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 8.0
	wall.add_child(shape)
	_game.add_child(wall)
	await _before_eyes(flow.SEEN_S * 2.0, null if "--plant-no-rock" in OS.get_cmdline_user_args() else wall)
	_t.eq("nor does rock before it change that", _goal(), first)
	wall.free()
	await _before_eyes(flow.SEEN_S * 0.5, null)
	_t.eq("nor another short look", _goal(), first)
	await _before_eyes(flow.SEEN_S, null)
	_t.check("a Warden in plain view is the goal", not flow.goal_stop().is_finite() and _goal().is_finite() and _goal() != first, str(_goal()))

	flow.enter_stage(1, Vector3.ZERO, false)
	await _roll_to(ALONG)
	_t.eq("a new start begins again too", _goal(), first)
	_game.events.enemy_struck.emit(flow.warden, "ram", 1.0)
	_t.check("once the fight has begun no stop is left", not flow.goal_stop().is_finite())

	_game.ctx.terrain.map_for(1).goal_stops = []
	flow.enter_stage(1, Vector3.ZERO, false)
	await _roll_to(ALONG)
	_t.check("a park without stops shows the Warden from the start", _goal().is_equal_approx(_lead()), str(_goal()))
	_game.queue_free()
	quit(_t.verdict())
