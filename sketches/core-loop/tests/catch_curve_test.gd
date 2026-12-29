# smoke: solo timeout=360s
extends SceneTree

# Every landing curve of a park (park_rows with a "catch" field) carries a ball that comes in low up over its edge. One
# that runs right round a deck is flown from one side, and from three with --full.
# Balls arrive from 20 to 55 m/s, 15 m too high to 15 m too low, 20 m to each side, sailing or falling. At least nine
# of ten must stand on the deck within two seconds with 70 % of their level speed, at 60, 90 and 120 Hz. Nothing pushes them.
# --full flies the whole fan and prints it. Without it a thinner fan runs. --row=<id> flies one curve.

const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const T := preload("res://tests/support/t.gd")

# The parks with landing curves.
const STAGES := [5, 6]
const RATES := [60, 90, 120]
# How a sailing ball and one that let go of Space sink, in m/s. A sailing ball passes the edges this far above them.
const SINK := {"sail": -6.0, "fall": -18.0}
const PASSES_M := 5.0
const HIGHS := [-15.0, -10.0, -5.0, 0.0, 5.0, 10.0, 15.0]
const RADIUS := 1.15
const WITHIN_S := 2.0
const KEEPS := 0.7
const SHARE := 0.9
const ROUND_FROM := [0.0, 40.0, -40.0]

var _t := T.new("catch_curve_test")
var _g
var _hz := 0
var _full := false
var _only := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			_hz = int(arg.trim_prefix("--hz="))
		elif arg == "--full":
			_full = true
		elif arg.begins_with("--row="):
			_only = arg.trim_prefix("--row=")
	if _hz == 0:
		_compare.call_deferred()
	else:
		_fly.call_deferred()


func _compare() -> void:
	var base := OS.get_user_data_dir().path_join("catch-curve-%d" % OS.get_process_id())
	var jobs := RATES.map(func(hz: int) -> Dictionary:
		var args := ["--hz=%d" % hz]
		if _full:
			args.append("--full")
		if _only != "":
			args.append("--row=" + _only)
		return {"script": "res://tests/catch_curve_test.gd", "home": base.path_join(str(hz)), "args": args, "fps": 15})
	var i := 0
	for result: Dictionary in ChildRuns.run(jobs, 1200.0 if _full else 360.0):
		for line in String(result["log"]).split("\n"):
			if line.begins_with("CATCH ") or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print("%d Hz %s" % [RATES[i], line])
		_t.check("%d Hz child" % RATES[i], result["code"] == 0 and not result["timed_out"])
		i += 1
	ChildRuns.remove_tree(base)
	quit(_t.verdict())


func _fly() -> void:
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
	var flown := 0
	for stage: int in STAGES:
		_g.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 240:
			await physics_frame
		_g.run.set_max_hp(99999.0)
		var curves: Array = _g.ctx.terrain.map().park["park_rows"].filter(func(row: Dictionary) -> bool: return row.has("catch"))
		_t.check("stage %d has landing curves" % stage, not curves.is_empty())
		for row: Dictionary in curves:
			if _only in ["", row["id"]]:
				flown += 1
				for side: Dictionary in _sides(row):
					await _fan(side)
	_t.check("a landing curve was flown", flown > 0)
	quit(_t.verdict())


# A curve that runs round a deck, as the straight curve a ball meets when it comes in at each of these headings.
func _sides(row: Dictionary) -> Array:
	if row["stamp"] == "catch":
		return [row]
	var f := ParkStamps.frame(row)
	var length := ParkStamps.butte_side_m(f)
	return (ROUND_FROM if _full else ROUND_FROM.slice(0, 1)).map(func(yaw: float) -> Dictionary:
		var in_way := Vector2(sin(deg_to_rad(yaw)), cos(deg_to_rad(yaw)))
		var at: Vector2 = f["at"] - in_way * (f["width"] * 0.5 - length * 0.5)
		return row.merged({"id": "%s_%+.0f" % [row["id"], yaw], "stamp": "catch", "at": [at.x, at.y], "yaw_deg": yaw, "size": [length, row["size"][1], 60.0]}, true))


func _fan(row: Dictionary) -> void:
	var speeds := range(20, 56, 5) if _full else [20, 35, 55]
	var lanes := [-20.0, 0.0, 20.0]
	for how: String in SINK:
		var good := 0
		var all := 0
		for high: float in HIGHS:
			var line := []
			for v: float in speeds:
				for lane: float in (lanes if _full else [lanes[all % 3]]):
					var r := await _land(row, high + PASSES_M, v, lane, SINK[how])
					all += 1
					good += int(r["good"])
					if lane == 0.0 or not _full:
						line.append("%d:%s%.0f%%/%.1fs" % [v, "" if r["good"] else "BAD ", r["kept"] * 100.0, r["seconds"]])
			print("CATCH %s %s %+.0f m  %s" % [row["id"], how, high, "  ".join(line)])
		_t.check("%s, %s: the game was still being played after the last flight" % [row["id"], how], _g.flow.in_play() and not _g.player.frozen())
		_t.check("%s, a ball that comes in on the %s: nine of ten stand on the deck" % [row["id"], how], good >= SHARE * all, "%d of %d" % [good, all])


# A straight way in that would pass `over` metres above the edge. The ball is let go just before it meets the ground.
func _land(row: Dictionary, over: float, v: float, lane: float, sink: float) -> Dictionary:
	var f := ParkStamps.frame(row)
	var along: Vector2 = f["along"]
	var edge: Vector2 = f["at"] + along * (f["length"] * 0.5 + 1.0) + f["across"] * lane
	var deck: float = _ground(edge + along)
	var s := -float(f["length"]) - 6.0
	while s < -3.0 and deck + over + sink * s / v - RADIUS > _ground(edge + along * (s + 3.0)) + 0.5:
		s += 0.5
	var from := edge + along * s
	var way := Vector3(along.x, 0.0, along.y)
	_g.world.ride = null
	# A ball that is always at top speed overheats and burns its own hull, which would end the game halfway through the fan.
	_g.run.heal(_g.run.max_hp)
	_g.player.source.hold = {"move": Vector2(0, 1)}
	_g.player.reset_to(Vector3(from.x, deck + over + sink * s / v, from.y), way * v + Vector3.UP * sink)
	_g.camera.snap(way)
	var clock := 0.0
	while clock < 4.0:
		await physics_frame
		clock += 1.0 / _hz
		var ball: Vector3 = _g.player.ball_position()
		var velocity: Vector3 = _g.player.state.velocity
		var past := (Vector2(ball.x, ball.z) - edge).dot(along)
		var kept := Vector2(velocity.x, velocity.z).dot(along) / v
		if past > 1.0 and _g.player.state.grounded:
			return {"good": clock <= WITHIN_S and kept >= KEEPS, "kept": kept, "seconds": clock}
		if ball.y < deck - 40.0:
			break
	return {"good": false, "kept": 0.0, "seconds": clock}


func _ground(at: Vector2) -> float:
	return _g.ctx.terrain.height(at.x, at.y)
