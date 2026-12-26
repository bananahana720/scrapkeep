# smoke: fixed-fps=60 timeout=900s (paths at three clocks, then six parks with one Continue each)
extends SceneTree

# After the win a player who looks at a wall sees no gate. Arrows on the ground light up one after another from the ball
# to the gate the goal lamp marks, wherever the camera looks, and then the gate calls from its own place. A ball that is
# on its way there, or nearly there, gets none. They touch nothing. Continue sends the player to the same gate again.
# Where rock stands between, they lead round it: a ball that follows them comes to a gate from behind a ridge, too.
#
# PLANT --plant-straight -> [60 Hz: round a wall]
# PLANT --plant-no-way -> [park_pit: arrows lead from the ball to the gate]
# PLANT --plant-other-gate -> [park_dam: after Continue it is the same gate]

const Continued := preload("res://tests/support/continued_run.gd")
const GateWay := preload("res://src/build/gate_way.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const PARKS := 6
const GATE := Vector3(0.0, 0.0, -60.0)
# A wall across the straight way, open 25 m to one side.
const WALL_Z := -30.0
const WALL_X := Vector2(-60.0, 25.0)
# Behind the ridge beside the gates of the Sinkhole a ball that is steered straight at its gate is held for good.
const RIDGE_STAGE := 4
const RIDGE := Vector3(-48.0, 0.0, 309.0)
const RIDGE_S := 25.0
const FLOOR_OVER_M := 4.4
const FLOOR_UP_S := 40
const POOL := Vector3(0.0, 0.0, 345.0)

var _t := T.new("gate_way_test")
var _c
var _hands := Intent.Scripted.new()


func _initialize() -> void:
	if _t.refused:
		return
	_c = Continued.new(self, "gate_way_test")
	_run.call_deferred()


func _run() -> void:
	for hz: int in RATES:
		_paths(hz)
	await _c.start(1)
	for stage in range(1, PARKS + 1):
		await _park(stage)
	await _behind_the_ridge()
	_c.close()
	quit(_t.verdict())


# How often the gate called in so many seconds, when first, and the arrows of the first run once all are lit.
func _lit(hz: int, from: Vector3, velocity: Vector3, seconds: float, blocked := Callable()) -> Dictionary:
	var way := GateWay.new()
	root.add_child(way)
	way.setup(func(_x: float, _z: float) -> float: return 0.0, Callable() if T.plant_active("--plant-straight") else blocked)
	var got := {"calls": 0, "first_s": INF, "spots": [], "at": Vector3.INF}
	way.arrived.connect(func(at: Vector3) -> void:
		got.calls += 1
		got.at = at)
	var ball := from
	for i in roundi(seconds * hz):
		ball += velocity / hz
		way.step(ball, velocity, GATE, 1.0 / hz)
		if got.calls == 1 and got.spots.is_empty():
			got.first_s = float(i + 1) / hz
			got.spots = way.spots()
	way.free()
	return got


func _paths(hz: int) -> void:
	var tag := "%d Hz: " % hz
	var still := _lit(hz, Vector3.ZERO, Vector3.ZERO, 7.0)
	_t.check(tag + "a ball at rest is shown the way, again and again", still.calls == 3 and absf(still.first_s - 1.0) < 0.05 and still.at == GATE, str(still))
	_t.check(tag + "from the ball to the gate", still.spots.size() > 10 and still.spots[0].length() < 4.0 and still.spots[-1].distance_to(GATE) < 5.0, str(still.spots))
	_t.eq(tag + "a ball that rolls away is shown it too", _lit(hz, Vector3.ZERO, Vector3(0.0, 0.0, 12.0), 2.0).calls, 1)
	_t.eq(tag + "a ball on its way there is not", _lit(hz, Vector3.ZERO, Vector3(0.0, 0.0, -20.0), 2.5).calls, 0)
	_t.eq(tag + "nor one that is nearly there", _lit(hz, GATE + Vector3(0.0, 0.0, 10.0), Vector3.ZERO, 4.0).calls, 0)
	var wall := func(from: Vector3, to: Vector3) -> bool:
		if (from.z - WALL_Z) * (to.z - WALL_Z) > 0.0 or is_equal_approx(from.z, to.z):
			return false
		var x := lerpf(from.x, to.x, (WALL_Z - from.z) / (to.z - from.z))
		return x > WALL_X.x and x < WALL_X.y
	var round_it: Array = _lit(hz, Vector3.ZERO, Vector3.ZERO, 5.0, wall).spots
	var through := range(1, round_it.size()).filter(func(i: int) -> bool: return wall.call(round_it[i - 1], round_it[i]))
	_t.check(tag + "round a wall", round_it.size() > 10 and through.is_empty() and round_it[0].length() < 4.0 and round_it[-1].distance_to(GATE) < 5.0, str(round_it))
	var shut := _lit(hz, Vector3.ZERO, Vector3.ZERO, 5.0, func(_from: Vector3, _to: Vector3) -> bool: return true)
	_t.check(tag + "where nothing leads there, straight to the gate", shut.calls > 0 and shut.spots[-1].distance_to(GATE) < 5.0, str(shut.spots))


func _park(stage: int) -> void:
	var game = _c.game
	if game.run.stage != stage:
		game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	var tag := "%s: " % game.ctx.terrain.map().park.map
	if not _t.check(tag + "(premise) a Warden stands", is_instance_valid(game.flow.warden)):
		return
	game.flow.unseal()
	var gates = game.build.gates
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if gates.is_open() and gates.visible:
			break
	if not _t.check(tag + "(premise) the gates stand", gates.is_open() and gates.visible, game.flow.state_name()):
		return
	# In front of the arches with the back to them, as a player who still pushes at the place of the fight.
	var middle: Vector3 = gates.offers[gates.offers.size() / 2]["at"]
	var away: Vector3 = -gates.offers[0]["facing"]
	var spot: Vector3 = game.ctx.terrain.drop_point(middle.x + away.x * 45.0, middle.z + away.z * 45.0, 1.1)
	var called: Array = []
	game.events.world_fact.connect(func(kind: String, at: Vector3) -> void:
		if kind == "gate_calls":
			called.append(at))
	game.camera.snap(away)
	var lamps: Array = []
	for i in 6 * Engine.physics_ticks_per_second:
		await _c.roll_to(spot, 1)
		if T.plant_active("--plant-no-way"):
			gates.get_node("GateWay").stop()
		if called.size() == 1 and lamps.is_empty():
			lamps = gates.way_lamps()
	var goal: Vector3 = gates.goal_at(spot)
	_t.check(tag + "arrows lead from the ball to the gate", lamps.size() > 4 and lamps[0].distance_to(spot) < 9.0 and lamps[-1].distance_to(goal) < 9.0,
		"%d from %s to %s, ball %s, gate %s" % [lamps.size(), lamps.front(), lamps.back(), spot, goal])
	var off := lamps.filter(func(at: Vector3) -> bool: return absf(at.y - _floor(at).y) > 0.2)
	_t.eq(tag + "they lie on the ground, and nothing lies over them", off, [])
	_t.check(tag + "and the gate calls from its place", called.size() >= 2 and called.all(func(at: Vector3) -> bool: return at.is_equal_approx(goal)), str(called))
	var marks: Array = game.hud.edge_markers.targets().filter(func(target: Dictionary) -> bool: return target.has("over"))
	_t.check(tag + "it is the gate with the goal lamp", marks.size() == 1 and marks[0].at.distance_to(goal) < 0.1, str(marks))
	game.flow.keep_now()
	_t.check(tag + "Continue goes on", await _c.again())
	game = _c.game
	await _c.built()
	gates = game.build.gates
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if gates.is_open() and gates.visible:
			break
	if T.plant_active("--plant-other-gate"):
		gates.send_to((gates.goal() + 1) % gates.offers.size())
	_t.check(tag + "after Continue it is the same gate", gates.goal_at(game.player.shown_position()).distance_to(goal) < 0.5,
		"%s, was %s" % [gates.goal_at(game.player.shown_position()), goal])


# What a ball at this place rolls on.
func _floor(at: Vector3) -> Vector3:
	var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * FLOOR_OVER_M, at + Vector3.DOWN * FLOOR_OVER_M, 1))
	return at if hit.is_empty() else hit.position


# A player who only follows the arrows, and the lamp while none are lit.
static func _warm(paint: Material) -> bool:
	return paint is BaseMaterial3D and paint.emission_enabled and paint.emission.r > paint.emission.b * 2.0


func _behind_the_ridge() -> void:
	var game = _c.game
	game.flow.enter_stage(RIDGE_STAGE, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()
	game.flow.warden.give_out()
	var gates = game.build.gates
	for i in 10 * Engine.physics_ticks_per_second:
		await physics_frame
		if gates.is_open() and gates.visible:
			break
	var name := "%s: from behind the ridge " % game.ctx.terrain.map().park.map
	if not _t.check(name + "(premise) the gates stand", gates.is_open() and gates.visible, game.flow.state_name()):
		return
	# After a win a floor closes the pool, where the ball is then. The arrows lie on it.
	var pool: Vector3 = game.ctx.terrain.drop_point(POOL.x, POOL.z, 0.0)
	var was := -INF
	for i in FLOOR_UP_S:
		was = _floor(pool).y
		await _c.ticks(Engine.physics_ticks_per_second)
		if i > 2 and is_equal_approx(was, _floor(pool).y):
			break
	# The fight's own lamps are as warm as the way to a gate. They are out by now, and the one that stays is pale.
	var warm: Array = game.find_children("Lamp", "MeshInstance3D", true, false).filter(func(lamp: MeshInstance3D) -> bool:
		return lamp.is_visible_in_tree() and "/Caisson/" in str(lamp.get_path()) and _warm(lamp.material_override))
	_t.check(name + "no lamp of the fight burns warm", warm.is_empty(), "%d do" % warm.size())
	var on := _floor(pool) + Vector3.UP * 1.1
	_t.check(name + "(premise) a floor lies over the pool", on.y > pool.y + 2.0, "%.1f over %.1f" % [on.y, pool.y])
	var over_pool: Array = []
	for i in 6 * Engine.physics_ticks_per_second:
		await _c.roll_to(on, 1)
		if not gates.way_lamps().is_empty():
			over_pool = gates.way_lamps()
	var hidden := over_pool.filter(func(at: Vector3) -> bool: return absf(at.y - _floor(at).y) > 0.2)
	_t.check(name + "arrows from the pool lie on its floor", over_pool.size() > 4 and hidden.is_empty(), "%d arrows, under it %s" % [over_pool.size(), hidden])
	var took: Array = []
	gates.chosen.connect(func(part: String) -> void: took.append(part))
	await _c.roll_to(game.ctx.terrain.drop_point(RIDGE.x, RIDGE.z, 1.1), 1)
	var way: Array = []
	var ticks := 0
	while took.is_empty() and ticks < RIDGE_S * Engine.physics_ticks_per_second:
		var ball: Vector3 = game.player.shown_position()
		if not gates.way_lamps().is_empty():
			way = gates.way_lamps().duplicate()
		while not way.is_empty() and way[0].distance_to(ball) < 5.0:
			way.pop_front()
		var to: Vector3 = (gates.goal_at(ball) if way.is_empty() or T.plant_active("--plant-straight") else way[0]) - ball
		game.camera.snap((to * Vector3(1.0, 0.0, 1.0)).normalized())
		_hands.hold = {"move": Vector2(0.0, 1.0)}
		game.player.source = _hands
		await physics_frame
		ticks += 1
	_t.check(name + "the arrows lead a ball to a gate", took.size() == 1, "%.1f s, ball at %.0v" % [float(ticks) / Engine.physics_ticks_per_second, game.player.shown_position()])
