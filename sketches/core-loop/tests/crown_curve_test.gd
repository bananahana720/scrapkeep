extends SceneTree
# smoke: timeout=300s

# The two landing curves of the Crown take a ball that falls short of a deck and are no wall for one that does not:
#   - from standing still at the foot, half way up and at both outer ends it gets back over the rim by its own steering;
#   - a ball that misses the curve too is caught by the big net and thrown back onto a deck;
#   - both throws fly clear over the curve and land on the deck, from the slowest ball to the fastest, at 60, 90 and 120 Hz.
# Planted: a ball that does not steer stays off the rim, and a curve as high as a wall would stand in every flight.
# catch_curve_test flies balls onto these curves at speed.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 6
const RATES := [60, 90, 120]
# The throw onto the deck behind each curve.
const THROWS := {"yard_apron": "thrower_landing", "drum_apron": "thrower_yard"}
const RADIUS := 1.15
# The ground is cut in cells, so it may end up to three metres in from the foot.
const LOWEST_M := 3.5
# Metres to the side of the middle; the curves are 180 m wide.
const LANES := [-86.0, -45.0, 0.0, 45.0, 86.0]
const BACK_WITHIN_S := 8.0
const NET_WITHIN_S := 14.0
const SPEEDS := [2.0, 25.0, 80.0]
# A flight comes down on the deck just behind the rim, so it is measured over the curve up to here.
const BEFORE_RIM_M := 10.0
# The fastest ball comes in flattest and touches down at the rim itself.
const CLEAR_M := {2.0: 3.0, 25.0: 3.0, 80.0: 0.5}
# So long after it touched down a thrown ball is past the rim, not under the deck, and still has this share of its speed. The deck falls away from the rim, so a fast ball may fly on over it.
const ROLLED_S := 0.5
const KEEPS := 0.8
const WALL_M := 40.0

var _t := T.new("crown_curve_test")
var _g
var _hz := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
	if _hz == 0:
		_compare.call_deferred()
	else:
		_roll.call_deferred()


func _compare() -> void:
	var base := OS.get_user_data_dir().path_join("crown-curve-%d" % OS.get_process_id())
	var jobs := RATES.map(func(hz: int) -> Dictionary:
		return {"script": "res://tests/crown_curve_test.gd", "fps": 15, "home": base.path_join(str(hz)), "args": ["--hz=%d" % hz]})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 280.0):
		for line in String(result["log"]).split("\n"):
			if line.begins_with("CURVE ") or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print("%d Hz %s" % [RATES[i], line])
		_t.check("%d Hz child" % RATES[i], result["code"] == 0 and not result["timed_out"])
		i += 1
	ChildRuns.remove_tree(base)
	quit(_t.verdict())


func _roll() -> void:
	seed(1)
	Engine.physics_ticks_per_second = _hz
	StageLocks.active = false
	_g = Game.new()
	_g.test_mode = true
	_g.table = "park"
	root.add_child(_g)
	while _g.flow == null:
		await physics_frame
	_g.player.source = Intent.Scripted.new()
	_g.flow.press_start()
	_g.flow.choose_class(0)
	_g.ctx.calm = true
	_g.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 240:
		await physics_frame
	_g.run.set_max_hp(99999.0)
	var curves: Array = _g.ctx.terrain.map().park["park_rows"].filter(func(row: Dictionary) -> bool: return row["stamp"] == "catch")
	_t.eq("a curve before each deck that is thrown at", curves.map(func(row: Dictionary) -> String: return row["id"]), THROWS.keys())
	for row: Dictionary in curves:
		await _stand(row)
		await _miss(row)
		for speed: float in SPEEDS:
			await _throw(row, speed)
	quit(_t.verdict())


func _stand(row: Dictionary) -> void:
	var f := ParkStamps.frame(row)
	for lane: float in LANES:
		for in_m: float in ([LOWEST_M, f["length"] * 0.5] if lane != 0.0 else [LOWEST_M, f["length"] * 0.5, f["length"] - 4.0]):
			var r := await _climb(f, in_m, lane, true)
			print("CURVE %s stands %.0f m in, %+.0f m aside: %s after %.1f s, %.1f m/s at the rim" % [row["id"], in_m, lane, "back" if r["back"] else "NOT BACK", r["seconds"], r["speed"]])
			_t.check("%s: from standing %.0f m in from the foot, %+.0f m aside, it steers back over the rim" % [row["id"], in_m, lane], r["back"], str(r))
	_t.check("%s: planted, a ball that does not steer does not come up" % row["id"], not (await _climb(f, LOWEST_M, 0.0, false))["back"])


# Sets a ball down on the curve and holds the stick toward the deck.
func _climb(f: Dictionary, in_m: float, lane: float, steers: bool) -> Dictionary:
	var along: Vector2 = f["along"]
	var foot: Vector2 = f["at"] - along * f["length"] * 0.5 + f["across"] * lane
	var from := foot + along * in_m
	var low := _ground(foot + along * LOWEST_M)
	_place(Vector3(from.x, _ground(from) + RADIUS, from.y), Vector3.ZERO, along)
	_g.player.source.hold = {"move": Vector2(0, 1 if steers else 0)}
	var clock := 0.0
	while clock < BACK_WITHIN_S:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		if (Vector2(ball.x, ball.z) - foot).dot(along) > f["length"] + 3.0 and _g.player.state.grounded:
			return {"back": true, "seconds": clock, "speed": _g.player.planar_velocity().length()}
		if ball.y < low - 5.0:
			break
	return {"back": false, "seconds": clock, "speed": 0.0}


# Falls just outside the foot. Only the net can bring it back up.
func _miss(row: Dictionary) -> void:
	var f := ParkStamps.frame(row)
	var out: Vector2 = f["at"] - f["along"] * (f["length"] * 0.5 + 6.0)
	var low := _ground(f["at"] - f["along"] * (f["length"] * 0.5 - LOWEST_M))
	_place(Vector3(out.x, low, out.y), Vector3.DOWN, f["along"])
	_g.player.source.hold = {"move": Vector2.ZERO}
	var clock := 0.0
	var under := false
	var back := false
	while clock < NET_WITHIN_S and not back:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		under = under or ball.y < low - 20.0
		back = under and _g.player.state.grounded and ball.y < _ground(Vector2(ball.x, ball.z)) + 3.0
	print("CURVE %s missed: %s after %.1f s at %s" % [row["id"], "on a deck again" if back else "NOT BACK", clock, _g.player.ball_position().round()])
	_t.check("%s: a ball that misses the curve too is thrown back by the net" % row["id"], back)


func _throw(row: Dictionary, speed: float) -> void:
	var f := ParkStamps.frame(row)
	var along: Vector2 = f["along"]
	var id: String = THROWS[row["id"]]
	var machines = _g.world.contraptions.get(STAGE)
	var launcher: Dictionary = machines.launchers.filter(func(l: Dictionary) -> bool: return l["spec"]["id"] == id).front()
	var mouth: Vector3 = launcher["mouth"]
	_g.world.strike_field().carry.rescue(id)
	_place(mouth + Vector3.UP * RADIUS, Vector3(along.x, 0.0, along.y) * speed, along)
	_g.player.source.hold = {"move": Vector2.ZERO}
	var foot: Vector2 = f["at"] - along * f["length"] * 0.5
	var over := INF
	var clock := 0.0
	var landed := Vector3.INF
	var flew := 0.0
	while clock < 7.0 and not landed.is_finite():
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		var in_m := (Vector2(ball.x, ball.z) - foot).dot(along)
		if in_m >= 0.0 and in_m <= f["length"] - BEFORE_RIM_M:
			over = minf(over, ball.y - RADIUS - _ground(Vector2(ball.x, ball.z)))
		if in_m > -40.0 and _g.player.state.grounded:
			landed = ball
		elif not _g.player.state.grounded:
			flew = _g.player.planar_velocity().length()
	var touched: float = (Vector2(landed.x, landed.z) - foot).dot(along) - f["length"] if landed.is_finite() else -INF
	for i in int(ROLLED_S * _hz):
		await physics_frame
	var ball_after: Vector3 = _g.player.ball_position()
	var past: float = (Vector2(ball_after.x, ball_after.z) - foot).dot(along) - f["length"]
	var kept: float = _g.player.planar_velocity().length() / maxf(flew, 1.0)
	print("CURVE %s thrown by %s, in at %.0f m/s: %.1f m over the curve at the least, touches down %.1f m behind the rim at %.0f m/s and keeps %.0f %%" % [row["id"], id, speed, over, touched, flew, kept * 100.0])
	_t.check("%s: thrown at %.0f m/s it is over the deck %.1f s after the landing and still fast" % [row["id"], speed, ROLLED_S],
		landed.is_finite() and past > 0.0 and ball_after.y > _ground(Vector2(ball_after.x, ball_after.z)) and kept >= KEEPS, "%.1f m behind the rim, %.2f kept" % [past, kept])
	_t.check("%s: thrown at %.0f m/s it flies clear over the curve" % [row["id"], speed], over < INF and over > CLEAR_M[speed], "%.1f m" % over)
	_t.check("%s: planted, a wall of %.0f m would stand in that flight" % [row["id"], WALL_M], over - WALL_M < 0.0, "%.1f m" % over)


func _place(at: Vector3, velocity: Vector3, along: Vector2) -> void:
	_g.world.ride = null
	_g.run.heal(_g.run.max_hp)
	_g.player.reset_to(at, velocity)
	_g.camera.snap(Vector3(along.x, 0.0, along.y))


func _ground(at: Vector2) -> float:
	return _g.ctx.terrain.height(at.x, at.y)
