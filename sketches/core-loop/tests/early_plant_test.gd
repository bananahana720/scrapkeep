extends SceneTree
# smoke: fixed-fps=60

# Rolling at a wall at 20 m/s, the ball has it in reach for a few hundredths of a second. A use key pressed up to 0.1 s
# too early still plants the ball there, at 60, 90 and 120 ticks a second. Pressed earlier it is refused once, a slow ball
# is refused at once, and a jump or a throw meanwhile ends the wait. Where something to open stands by the wall, the early
# press opens it, as a press at the wall does. The wait leaves the ball's way and speed alone.
# PLANT --plant-forgets -> [a press a little too early still plants]
# PLANT --plant-forgets -> [and is refused once]
# PLANT --plant-keeps-waiting -> [a press much too early does not plant]
# PLANT --plant-keeps-waiting -> [a jump meanwhile ends the wait]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const SPEEDS := [10.0, 20.0, 35.0]
const HIGH := 25.0
const WALL_Z := -59.0
const RUN_UP_S := 0.6

var t := T.new("early_plant_test")
var _player
var _source := Intent.Scripted.new()
var _fails: Array[String] = []
# Something to open that the ball reaches together with the wall.
var _chest_by_wall := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3.ZERO)
	_player.fit_class(ClassDef.by_id("pylon_engineer"))
	_player.source = _source
	_player.interact_claim = func(_wall_first: bool) -> bool: return _chest_by_wall and _player.face_in_reach()
	_wall(Vector3(0.0, HIGH, WALL_Z - 1.0), Vector3(60.0, 80.0, 2.0))
	events.verb_failed.connect(func(verb: String, reason: String, _at): _fails.append("%s %s" % [verb, reason]))
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			await _speed(hz, speed)
		await _others(hz)
	quit(t.verdict())


func _speed(hz: int, speed: float) -> void:
	var reach := await _in_reach_after(speed)
	var untouched := await _press(speed, -1, reach)
	for early: float in [0.03, 0.06, 0.1]:
		var seen := await _press(speed, reach - roundi(early * hz), reach)
		var what := "%d Hz, %.0f m/s, %.2f s before the wall is in reach: %s" % [hz, speed, early, seen]
		t.check("a press a little too early still plants", seen.planted and seen.fails.is_empty(), what)
		t.check("the wait leaves the ball's way and speed alone", seen.at.is_equal_approx(untouched.at) and seen.velocity.is_equal_approx(untouched.velocity), what)
	_chest_by_wall = true
	for off: float in [-0.05, 0.02]:
		var opens := await _press(speed, reach + roundi(off * hz), reach)
		t.check("something to open by the wall goes before the plant", opens.opened and not opens.planted, "%d Hz, %.0f m/s, pressed at %.2f s: %s" % [hz, speed, off, opens])
	_chest_by_wall = false
	var soon := await _press(speed, reach - ceili(0.2 * hz), reach)
	t.check("a press much too early does not plant", not soon.planted, "%d Hz, %.0f m/s: %s" % [hz, speed, soon])
	t.check("and is refused once", soon.fails == ["interact nothing"], "%d Hz, %.0f m/s: %s" % [hz, speed, soon])


func _others(hz: int) -> void:
	await _start(20.0)
	_player.set_velocity_now(Vector3(0.0, 0.0, -2.0))
	_source.press = {"mount_pressed": true}
	await physics_frame
	await physics_frame
	t.check("a slow ball is refused at once", _fails == ["interact nothing"], "%d Hz: %s" % [hz, _fails])
	var reach := await _in_reach_after(20.0)
	for other: String in ["jump_pressed", "harpoon_pressed"]:
		var seen := await _press(20.0, reach - roundi(0.08 * hz), reach, other)
		t.check("a jump meanwhile ends the wait" if other == "jump_pressed" else "a throw meanwhile ends the wait", not seen.planted, "%d Hz: %s" % [hz, seen])


func _start(speed: float) -> void:
	_player.kit.mounted = false
	_source.press = {}
	await physics_frame
	_player.reset_to(Vector3(0.0, HIGH, WALL_Z + 1.0 + speed * RUN_UP_S), Vector3(0.0, 0.0, -speed))
	_fails.clear()


func _in_reach_after(speed: float) -> int:
	await _start(speed)
	for tick in 400:
		await physics_frame
		if _player.face_in_reach():
			return tick
	return -1


# Presses on tick `press`, -1 never, and looks whether the ball was planted. `other` is pressed two ticks later.
# "at" and "velocity" are the ball's on the tick before the wall is in reach.
func _press(speed: float, press: int, reach: int, other := "") -> Dictionary:
	await _start(speed)
	var seen := {"planted": false, "opened": false, "fails": [], "at": Vector3.ZERO, "velocity": Vector3.ZERO}
	for tick in reach + 4:
		if tick == press:
			_source.press = {"mount_pressed": true}
		elif other != "" and tick == press + 2:
			_source.press = {other: true}
		if T.plant_active("--plant-forgets") and tick > press:
			_source.press["cancel_pressed"] = true
		if T.plant_active("--plant-keeps-waiting") and press >= 0 and tick > press + 2:
			_source.press["mount_pressed"] = true
		await physics_frame
		seen.planted = seen.planted or _player.kit.mounted
		seen.opened = seen.opened or _player.intent.interact_pressed
		if tick == reach - 1:
			seen.at = _player.ball_position()
			seen.velocity = _player.state.velocity
	seen.fails = _fails.duplicate()
	return seen


func _wall(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
