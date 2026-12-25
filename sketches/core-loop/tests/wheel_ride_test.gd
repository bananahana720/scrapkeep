extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const T := preload("res://tests/support/t.gd")

# The cables over the bullwheels of the player's fifth park are one long ride, at 60, 90 and 120 Hz:
#   - the ball goes on over every wheel, never slower than it came, and comes down in the bowl;
#   - Rivet's sprint along a cable and the cable's own ride never hold the ball together;
#   - letting go of the sprint does not drop the ball from the park's cable;
#   - a jump leaves the ride at any wheel, and the next cable does not catch the ball again;
#   - a ball that rides a cable back to its start is not turned round by the ring there.
# Planted: --plant-two (both rides at once), --plant-caught (a jump does not keep the cables off).

const STAGE := 5
const RATES := [60, 90, 120]
const RIVET := "runner_gunner"
const OTHER := "remembered_cannon"
const EAST := ["bullwheel_east_1", "bullwheel_east_2", "bullwheel_east_3", "bullwheel_east_4"]
const WEST := ["bullwheel_west_1", "bullwheel_west_2", "bullwheel_west_3", "bullwheel_west_4"]
# Starts where the third one does, and stands still while that one runs.
const BRANCH := "bullwheel_west_5"
const BOWL := Vector3(0, 47, 520)
const BOWL_M := 180.0
const SPEED := 24.0
# A cable is left this near its wheel, just before the next one would take the ball.
const AT_WHEEL_M := 9.0
const FREE_S := 0.6
const WAIT_M := 40.0

var _t := T.new("wheel_ride_test")
var _game
var _source := Intent.Scripted.new()
var _rows := {}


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
	for i in 60:
		await physics_frame
	_game.run.set_max_hp(1.0e6)
	for row: Dictionary in _game.ctx.terrain.map().contraptions:
		if row["kind"] == "cable" and row["id"] != BRANCH:
			_rows[row["id"]] = row
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for way: Array in [EAST, WEST]:
			_whole("%d Hz, Rivet sprints onto %s" % [rate, way[0]], way, await _ride(RIVET, way[0], 5.0, true, rate))
			_whole("%d Hz, Rivet rolls into %s" % [rate, way[0]], way, await _ride(RIVET, way[0], 0.0, true, rate, -1, 0.5))
			_whole("%d Hz, another pilot rolls into %s" % [rate, way[0]], way, await _ride(OTHER, way[0], 0.0, false, rate))
			for wheel in 3:
				var off := await _ride(RIVET, way[0], 5.0 if wheel == 0 else 0.0, true, rate, wheel)
				_t.check("%d Hz: a jump leaves %s at its wheel" % [rate, way[wheel]], off["cables"] == way.slice(0, wheel + 1), str(off))
		await _back(rate)
	Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


func _whole(what: String, way: Array, out: Dictionary) -> void:
	_t.check("%s: it goes over every wheel" % what, out["cables"] == way, str(out))
	_t.check("%s: no wheel slows it" % what, out["lost"] <= 0.5, str(out))
	_t.check("%s: one ride at a time" % what, out["both"] <= 1, str(out))
	_t.check("%s: it comes down in the bowl" % what, out["down"].distance_to(BOWL) < BOWL_M, str(out))


# Which cable has the ball: Rivet's own ride, or the park's.
func _cable() -> String:
	var world = _game.world
	if world.on_cable():
		for id: String in _rows:
			if (_rows[id]["from"] as Vector3).is_equal_approx(world.ride.cable_from):
				return id
	return _game.combat.get_node("RivetKit").ridden_rail()


func _start(pilot: String, at: Vector3, way: Vector3, sprint: bool, rate: int) -> void:
	var def: Resource = ClassDef.by_id(pilot)
	_source.press = {}
	_source.hold = {}
	_game.run.class_def = def
	_game.player.fit_class(def)
	_game.world.let_ride_go()
	_game.camera.snap(way, 0.0)
	# Out of every ring's reach, and long enough that each takes a ball again.
	for i in rate * 5 / 4:
		_game.player.reset_to(at + Vector3.UP * WAIT_M)
		await physics_frame
	_game.player.reset_to(at, way * SPEED)
	_source.press = {"shift_pressed": sprint}
	_source.hold = {"shift_held": sprint, "move": Vector2(0, 1)}


# From the ring of `first`, or so many metres behind it, until the ball is down. `leave`: the wheel at which it jumps.
func _ride(pilot: String, first: String, behind: float, sprint: bool, rate: int, leave := -1, let_go_s := INF) -> Dictionary:
	var player = _game.player
	var kit = _game.combat.get_node("RivetKit")
	var from: Vector3 = _rows[first]["from"]
	var along: Vector3 = (_rows[first]["to"] - from).normalized()
	await _start(pilot, from + along * behind + Vector3.DOWN * 0.6, (along * Vector3(1, 0, 1)).normalized(), sprint, rate)
	var out := {"cables": [], "lost": 0.0, "both": 0, "down": Vector3.INF}
	var fastest := 0.0
	var jumped := INF
	for i in rate * 25:
		await physics_frame
		_source.press = {}
		var clock := float(i) / rate
		if clock > let_go_s:
			_source.hold = {"move": Vector2(0, 1)}
		var on := _cable()
		var cables: Array = out["cables"]
		if T.plant_active("--plant-two") and kit.ridden_rail() != "" and not _game.world.on_cable():
			_game.world.ride = kit.rail_ride["ride"]
		if on != "":
			if cables.is_empty() or cables[-1] != on:
				cables.append(on)
			out["both"] += int(kit.ridden_rail() != "" and _game.world.on_cable())
			# On the line itself: the ball's speed, against the fastest so far.
			var speed: float = player.planar_velocity().length()
			out["lost"] = maxf(out["lost"], fastest - speed)
			fastest = maxf(fastest, speed)
			if leave >= 0 and is_inf(jumped) and cables.size() == leave + 1 \
					and player.ball_position().distance_to(_rows[on]["to"]) < AT_WHEEL_M:
				_source.press = {"jump_pressed": true}
				jumped = clock
		if clock > jumped + FREE_S:
			break
		if T.plant_active("--plant-caught") and not is_inf(jumped):
			_game.world.contraptions[STAGE].cables.map(func(c: Dictionary) -> void: c["shunned"] = 0.0)
		if on == "" and not cables.is_empty() and player.state.grounded:
			out["down"] = player.ball_position()
			break
	return out


# Down the first cable toward its ring.
func _back(rate: int) -> void:
	var row: Dictionary = _rows[EAST[0]]
	var way: Vector3 = ((row["from"] - row["to"]) as Vector3).normalized()
	await _start(RIVET, row["from"] - way * 40.0 + Vector3.DOWN * 0.6, (way * Vector3(1, 0, 1)).normalized(), true, rate)
	var rode := false
	var turned := false
	for i in rate * 2:
		await physics_frame
		_source.press = {}
		rode = rode or _cable() != ""
		turned = turned or _game.player.state.velocity.dot(way) < 0.0
	_t.check("%d Hz: Rivet rides the first cable back to its ring" % rate, rode)
	_t.check("%d Hz: the ring does not turn the ball round" % rate, not turned)
