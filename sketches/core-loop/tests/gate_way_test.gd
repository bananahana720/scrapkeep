# smoke: fixed-fps=60 timeout=900s (paths at three clocks, then six parks with one Continue each)
extends SceneTree

# After the win a player who looks at a wall sees no gate. Arrows on the ground light up one after another from the ball
# to the gate the goal lamp marks, wherever the camera looks, and then the gate calls from its own place. A ball that is
# on its way there, or nearly there, gets none. They touch nothing. Continue sends the player to the same gate again.
#
# PLANT --plant-no-way -> [park_pit: arrows lead from the ball to the gate]
# PLANT --plant-other-gate -> [park_dam: after Continue it is the same gate]

const Continued := preload("res://tests/support/continued_run.gd")
const GateWay := preload("res://src/build/gate_way.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const PARKS := 6
const GATE := Vector3(0.0, 0.0, -60.0)

var _t := T.new("gate_way_test")
var _c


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
	_c.close()
	quit(_t.verdict())


# How often the gate called in so many seconds, when first, and the arrows of the first run once all are lit.
func _lit(hz: int, from: Vector3, velocity: Vector3, seconds: float) -> Dictionary:
	var way := GateWay.new()
	root.add_child(way)
	way.setup(func(_x: float, _z: float) -> float: return 0.0)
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
	if T.plant_active("--plant-no-way"):
		gates.way_lamps()
		gates.get_node("GateWay").queue_free()
	var called: Array = []
	game.events.world_fact.connect(func(kind: String, at: Vector3) -> void:
		if kind == "gate_calls":
			called.append(at))
	game.camera.snap(away)
	var lamps: Array = []
	for i in 6 * Engine.physics_ticks_per_second:
		await _c.roll_to(spot, 1)
		if called.size() == 1 and lamps.is_empty():
			lamps = gates.way_lamps()
	var goal: Vector3 = gates.goal_at(spot)
	_t.check(tag + "arrows lead from the ball to the gate", lamps.size() > 4 and lamps[0].distance_to(spot) < 9.0 and lamps[-1].distance_to(goal) < 9.0,
		"%d from %s to %s, ball %s, gate %s" % [lamps.size(), lamps.front(), lamps.back(), spot, goal])
	var off := lamps.filter(func(at: Vector3) -> bool: return absf(at.y - game.ctx.terrain.height(at.x, at.z)) > 0.2)
	_t.eq(tag + "they lie on the ground", off, [])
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
