extends SceneTree
# guards: src/movement/augment_kit.gd lifted_by_air can_glide
# guards: src/movement/augments.gd _glide
# smoke: fixed-fps=90

# Rising air (a park's "thermal" row) and the sail of a pilot who glides, at 60, 90 and 120 ticks a second:
#   - a sail that is open when the ball enters the air stays open for as long as the air lifts it;
#   - it shuts above the top of the air, where nothing lifts any more;
#   - rising air opens no sail: a ball that climbs through it after a jump gets one only once it sinks;
#   - away from rising air a sail still shuts as soon as the ball climbs;
#   - every rate gives the same height.
# The air is the test park's own row over a flat floor. `UPDRAFT` lines give the heights in metres over the vent.
# PLANT --plant-unheard -> [at 60 a second the sail stays open all the way up]: the air's word never reaches the sail
# PLANT --plant-gone -> [the test park has a column of rising air]: the park has no column
# PLANT --plant-breaks -> [the test ran to its end]: the run stops halfway as a script error does

const T := preload("res://tests/support/t.gd")
const Augments := preload("res://src/movement/augments.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Events := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PARK := "res://src/world/park/park_test.json"
const RATES := [60, 90, 120]
# All flights together take under a minute of game time.
const ENDS_WITHIN_S := 180.0


class OneVent:
	extends RefCounted
	var title := "park_test"
	var contraptions: Array = []


var t := T.new("sail_in_updraft_test")
var world: Node3D
var rig
var row: Dictionary
var _passed_s := 0.0


func _initialize() -> void:
	_run.call_deferred()


# A script error ends _run() without a word, and then nobody else would call quit().
func _physics_process(delta: float) -> bool:
	_passed_s += delta
	if _passed_s > ENDS_WITHIN_S:
		_passed_s = -INF
		t.check("the test ran to its end", false, "still not over after %.0f s" % ENDS_WITHIN_S)
		quit(t.verdict())
	return false


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	world.add_child(Camera3D.new())
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARK))
	var columns := (park["contraption_rows"] as Array).filter(func(r: Dictionary) -> bool:
		return r["kind"] == "thermal" and not T.plant_active("--plant-gone"))
	t.check("the test park has a column of rising air", not columns.is_empty())
	if columns.is_empty():
		quit(t.verdict())
		return
	row = columns[0].duplicate(true)
	row["at"] = Vector2(row["at"][0], row["at"][1])
	var map := OneVent.new()
	map.contraptions = [row]
	rig = Contraptions.new()
	world.add_child(rig)
	rig.setup(map, func(x: float, z: float, _y: float) -> Vector3: return Vector3(x, 0.0, z), 14.0, 26.0)
	var usual := Engine.physics_ticks_per_second
	var tops := []
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		if T.plant_active("--plant-breaks"):
			return
		tops.append(await _at_rate(rate))
	Engine.physics_ticks_per_second = usual
	for key: String in tops[1]:
		for i in [0, 2]:
			t.near("%s at %d a second against 90" % [key, RATES[i]], tops[i][key], tops[1][key], 1.0)
	quit(t.verdict())


func _at_rate(rate: int) -> Dictionary:
	var at := "at %d a second " % rate
	var high: float = row["height"]
	var carried := await _fly(Vector3(0.0, 20.0, 0.0), Vector3(0.0, -6.0, 0.0), 8.0)
	t.check(at + "the air carries an open sail to its top", carried.top > high, "%.1f of %.0f m" % [carried.top, high])
	t.check(at + "the sail stays open all the way up", carried.shut_in_air == 0, "shut on %d ticks" % carried.shut_in_air)
	t.check(at + "it shuts above the air", carried.open_above_s < 0.05, "%.2f s" % carried.open_above_s)
	var jumped := await _fly(Vector3(0.0, 3.0, 0.0), Vector3(0.0, 14.0, 0.0), 0.4)
	t.check(at + "a jump through the air opens no sail on the way up", jumped.open_s == 0.0, "%.2f s" % jumped.open_s)
	var kicked := await _fly(Vector3(60.0, 60.0, 0.0), Vector3(0.0, -6.0, 14.0), 1.0, 20.0)
	t.check(at + "away from the air a sail shuts when the ball climbs", kicked.climbing_open_s < 0.03, "%.2f s" % kicked.climbing_open_s)
	print("UPDRAFT %d %s" % [rate, JSON.stringify({"carried": carried, "jumped": jumped, "kicked": kicked}, "", true, true)])
	return {"top": carried.top, "kicked_top": kicked.top}


# A flight with jump held, in air that has not carried anyone since the last ground. `from` is measured from the vent. After half a second `kick` is added to the climb.
func _fly(from: Vector3, speed: Vector3, seconds: float, kick := 0.0) -> Dictionary:
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	var vent := Vector3(row["at"].x, 0.0, row["at"].y)
	rig.rest_air()
	ball.setup(Tuning.new(), events, vent + from)
	ball.source = Intent.Scripted.new()
	ball.source.hold = {"jump_held": true}
	ball.set_process(false)
	ball.kit.set_on(Augments.GLIDE, true)
	ball.reset_to(vent + from, speed)
	ball.state.air_actions = 0
	var step := 1.0 / Engine.physics_ticks_per_second
	var seen := {"top": 0.0, "end": 0.0, "open_s": 0.0, "climbing_open_s": 0.0, "shut_in_air": 0, "open_above_s": 0.0}
	var opened := false
	for k in roundi(seconds / step):
		if k == roundi(0.5 / step) and kick != 0.0:
			ball.set_velocity_now(ball.state.velocity + Vector3.UP * kick)
		await physics_frame
		var place: Vector3 = ball.ball_position() - vent
		var climb: float = ball.state.velocity.y
		var open: bool = ball.kit.gliding
		opened = opened or open
		var inside: bool = Vector2(place.x, place.z).length() < row["radius"] and place.y < row["height"] - 1.0
		seen.top = maxf(seen.top, place.y)
		seen.end = place.y
		seen.open_s += step * float(open)
		seen.climbing_open_s += step * float(open and climb > 1.0)
		seen.shut_in_air += int(opened and inside and not open)
		seen.open_above_s += step * float(open and place.y > row["height"] + 1.0 and climb > 0.0)
		for fact: Dictionary in rig.step(step, ball.ball_position(), ball.state.velocity, ball.kit, false):
			if fact["kind"] == "accel":
				ball.add_external_accel(fact["accel"])
		if T.plant_active("--plant-unheard"):
			ball.kit.in_updraft = false
	ball.queue_free()
	events.queue_free()
	await physics_frame
	return seen
