extends SceneTree

# A hand on W+D or W+A still turns the ball above cruise, and below cruise nothing changed.
# PLANT --plant-faded-steer -> [a push half across turns the ball at speed]
# PLANT --plant-kick-at-cruise -> [the push has no step at cruise]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rules := preload("res://src/movement/ball_rules.gd")

const W := Vector2(0, 1)
const D := Vector2(1, 0)
const WD := Vector2(1, 1)
const WA := Vector2(-1, 1)
const RATES := [60, 90, 120]
const SETTLE_TICKS := 6
const SPACING := 90.0
const FAST := [20, 25, 30, 40]
# W+D turned the ball 0 degrees from 25 m/s up while D alone turned it 28.
const SHARE_OF_D := 0.75

var t := T.new("steer_at_speed_test")
var _rate := -1
var _tick := 0
var _balls := []
var _done := {}


func _initialize() -> void:
	_rules_below_cruise()
	_rules_above_cruise()
	_no_step()
	_other_pushes()
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)


func _tuning(way := "on"):
	var tuning := Tuning.new()
	if tuning.options_of("steer_at_speed").is_empty():
		return tuning
	tuning.set_option("steer_at_speed", "off" if T.plant_active("--plant-faded-steer") else way)
	return tuning


func _state(speed: float, grounded := true, sprint := 1.0):
	var state := BallState.new()
	state.velocity = Vector3(0, 0, -speed)
	state.grounded = grounded
	state.cruise_boost = sprint
	return state


func _wish(deg: float) -> Vector3:
	return Vector3(sin(deg_to_rad(deg)), 0, -cos(deg_to_rad(deg)))


func _push(state, tuning, deg: float, brake := false) -> Vector3:
	var intent := Intent.new()
	intent.brake_held = brake
	intent.move = Vector2(sin(deg_to_rad(deg)), cos(deg_to_rad(deg)))
	var push: Vector3 = Rules.drive_accel(state, tuning, _wish(deg), intent)
	if T.plant_active("--plant-kick-at-cruise") and state.velocity.length() > 14.0:
		push.x = sin(deg_to_rad(deg)) * tuning.f("drive_accel")
	return push


# The rule as it was, written out here so that the shipped one is compared with it bit by bit.
func _old_push(state, tuning, deg: float, brake := false) -> Vector3:
	var wish := _wish(deg)
	var head := clampf(1.0 - state.velocity.dot(wish) / (tuning.f("cruise") * state.cruise_boost), 0.0, 1.0)
	var scale: float = tuning.f("air_control") if not state.grounded else (Tuning.BRAKE_TURN_BOOST if brake else 1.0)
	return wish * tuning.f("drive_accel") * head * scale


func _rules_below_cruise() -> void:
	var tuning = _tuning()
	var off_by := 0
	var checked := 0
	for sprint in [1.0, 1.25]:
		for grounded in [true, false]:
			for brake in [true, false]:
				for step in 141:
					var state = _state(0.1 * step * sprint, grounded, sprint)
					for deg in range(-180, 181, 5):
						checked += 1
						if _push(state, tuning, deg, brake) != _old_push(state, tuning, deg, brake):
							off_by += 1
	t.check("up to cruise every push is the old one, bit for bit", off_by == 0, "%d of %d differ" % [off_by, checked])


func _rules_above_cruise() -> void:
	var tuning = _tuning()
	var full: float = tuning.f("drive_accel")
	var least := INF
	var most := 0.0
	var ahead := 0.0
	var mirror := 0.0
	for speed in [20.0, 25.0, 30.0, 40.0]:
		var state = _state(speed)
		for deg in range(5, 76, 5):
			var push := _push(state, tuning, deg)
			least = minf(least, push.x / (full * sin(deg_to_rad(deg))))
			most = maxf(most, push.x / full)
			ahead = maxf(ahead, absf(push.z - _old_push(state, tuning, deg).z))
			mirror = maxf(mirror, absf(push.x + _push(state, tuning, -deg).x))
	t.check("the part across does not fade at speed", least > 0.999, "at least %.2f of what the keys ask for" % least)
	t.check("nor is it ever more than D alone pushes", most < 1.001, "at most %.2f of D" % most)
	t.check("left mirrors right", mirror < 0.001, "off by %.5f m/s2" % mirror)
	t.check("the part ahead fades as it did", ahead < 0.001, "off by %.5f m/s2" % ahead)


func _no_step() -> void:
	var tuning = _tuning()
	var full: float = tuning.f("drive_accel")
	var by_speed := 0.0
	var by_angle := 0.0
	for sprint in [1.0, 1.25]:
		for deg in range(-180, 181, 3):
			var before := _push(_state(12.0, true, sprint), tuning, deg)
			for step in range(1, 1400):
				var push := _push(_state(12.0 + step * 0.01, true, sprint), tuning, deg)
				by_speed = maxf(by_speed, before.distance_to(push))
				before = push
		for speed in [13.99, 14.01, 15.0, 17.0, 19.6, 25.0, 40.0]:
			var before := _push(_state(speed, true, sprint), tuning, -180.0)
			for step in range(1, 3601):
				var push := _push(_state(speed, true, sprint), tuning, -180.0 + step * 0.1)
				by_angle = maxf(by_angle, before.distance_to(push))
				before = push
	t.check("the push has no step at cruise", by_speed < full * 0.02, "largest change over 0.01 m/s: %.3f m/s2" % by_speed)
	t.check("the push has no step in the key angle", by_angle < full * 0.01, "largest change over 0.1 degree: %.3f m/s2" % by_angle)


func _other_pushes() -> void:
	var tuning = _tuning()
	var off = _tuning("off")
	var kept := true
	var back := true
	var fall := true
	for speed in [16.0, 20.0, 25.0, 40.0]:
		for grounded in [true, false]:
			var state = _state(speed, grounded)
			for deg in [0, 90, -90, 135, -135, 180]:
				kept = kept and _push(state, tuning, deg).is_equal_approx(_old_push(state, tuning, deg))
			for deg in range(-180, 181, 5):
				back = back and _push(state, off, deg) == _old_push(state, off, deg)
				fall = fall and (grounded or _push(state, tuning, deg) == _old_push(state, tuning, deg))
	t.check("W, A, D, S, S+A and S+D push as before at speed", kept)
	t.check("a fall is steered as before, bit for bit", fall)
	t.check("the switch brings the old rule back, bit for bit", back)


func _ball(name: String, keys: Vector2, speed: float, way := "on", lane := _balls.size()) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := GameEvents.new()
	world.add_child(events)
	var player := PlayerBall.new()
	world.add_child(player)
	player.setup(_tuning(way), events, Vector3.ZERO)
	var source := Intent.Scripted.new()
	player.source = source
	player.reset_to(Vector3(SPACING * (lane - 14), 1.02, 0), Vector3(0, 0, -speed))
	_balls.append({"name": name, "keys": keys, "player": player, "source": source, "world": world, "top": 0.0, "path": []})


# One second of real rolling per rate, every case at once and far apart. The view looks along -Z.
func _physics_process(_delta: float) -> bool:
	if _balls.is_empty():
		_rate += 1
		if _rate >= RATES.size():
			_rolled()
			quit(t.verdict())
			return true
		Engine.physics_ticks_per_second = RATES[_rate]
		_tick = 0
		for speed in FAST:
			_ball("W+D%d" % speed, WD, speed)
			_ball("W+A%d" % speed, WA, speed)
			_ball("W%d" % speed, W, speed)
			_ball("D%d" % speed, D, speed)
			_ball("off%d" % speed, WD, speed, "off")
			_ball("D_old%d" % speed, D, speed, "off", _balls.size() - 2)
		# The same place for both, so that they roll through the same numbers.
		_ball("slow_on", WD, 8.0)
		_ball("slow_off", WD, 8.0, "off", _balls.size() - 1)
		return false
	_tick += 1
	for ball in _balls:
		var v: Vector3 = ball["player"].state.velocity
		if _tick == SETTLE_TICKS:
			ball["source"].hold = {"move": ball["keys"]}
		ball["top"] = maxf(ball["top"], v.length())
		ball["path"].append(v)
	if _tick < SETTLE_TICKS + int(RATES[_rate]):
		return false
	var seen := {}
	for ball in _balls:
		var v: Vector3 = ball["player"].state.velocity
		seen[ball["name"]] = {"deg": rad_to_deg(Vector2(0, -1).angle_to(Vector2(v.x, v.z))), "speed": v.length(), "top": ball["top"], "path": ball["path"]}
		ball["world"].queue_free()
	_balls.clear()
	_done[RATES[_rate]] = seen
	return false


func _rolled() -> void:
	for hz in RATES:
		var seen: Dictionary = _done[hz]
		for speed in FAST:
			var at := "(%d m/s, %d Hz)" % [speed, hz]
			var both: Dictionary = seen["W+D%d" % speed]
			var ahead: Dictionary = seen["W%d" % speed]
			var across: Dictionary = seen["D%d" % speed]
			t.check("a push half across turns the ball at speed %s" % at, both["deg"] >= SHARE_OF_D * across["deg"],
				"W+D %.1f degrees in a second, D %.1f" % [both["deg"], across["deg"]])
			t.near("W+A mirrors W+D %s" % at, seen["W+A%d" % speed]["deg"], -both["deg"], 0.5)
			t.near("same turn as at 90 Hz %s" % at, both["deg"], _done[90]["W+D%d" % speed]["deg"], 1.0)
			t.check("it costs no speed and gives none %s" % at, both["speed"] >= ahead["speed"] - 0.05 and both["speed"] <= across["speed"] + 0.05,
				"W %.2f, W+D %.2f, D %.2f m/s" % [ahead["speed"], both["speed"], across["speed"]])
			t.near("W alone rolls straight on %s" % at, ahead["deg"], 0.0, 0.01)
			t.near("D alone is the old one %s" % at, across["deg"], seen["D_old%d" % speed]["deg"], 0.01)
			t.check("the switch brings the old way back %s" % at, absf(seen["off%d" % speed]["deg"]) < 2.0, "%.1f degrees" % seen["off%d" % speed]["deg"])
		t.check("a roll below cruise is the old one, bit for bit (%d Hz)" % hz,
			seen["slow_on"]["path"] == seen["slow_off"]["path"] and seen["slow_on"]["top"] < 14.0, "top %.2f m/s" % seen["slow_on"]["top"])
