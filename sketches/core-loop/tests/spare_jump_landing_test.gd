extends SceneTree
# smoke: fixed-fps=60

# A jump pressed just before the ball lands is the jump off the ground that the player meant. It comes at once and
# leaves the spare jump, at 60, 90 and 120 ticks a second. Higher up, and over no floor, the spare jump is spent.
# PLANT --plant-blind -> [a press just before landing keeps the spare jump]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const FROM := Vector3(0.0, 9.0, 0.0)
const GOES := Vector3(0.0, -6.0, -14.0)
const VOID := Vector3(0.0, 9.0, 500.0)
const WALL := Vector3(300.0, 9.0, 0.0)

var t := T.new("spare_jump_landing_test")
var _player
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(Tuning.new(), events, FROM)
	_player.source = _source
	_box(Vector3(0.0, -1.0, 0.0), Vector3(200.0, 2.0, 200.0))
	_box(WALL + Vector3(0.0, 0.0, -4.0), Vector3(40.0, 60.0, 2.0))
	if T.plant_active("--plant-blind"):
		for node in _player.body().get_children():
			if node is ShapeCast3D:
				node.collision_mask = 0
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _rate(hz)
	quit(t.verdict())


func _rate(hz: int) -> void:
	var lands := await _lands_after()
	for early: float in [0.03, 0.06, 0.1, 0.13]:
		var seen := await _press(FROM, lands - roundi(early * hz))
		var what := "%d Hz, %.2f s before landing: %s" % [hz, early, seen]
		t.check("a press just before landing jumps at once", seen.rises, what)
		t.check("a press just before landing keeps the spare jump", seen.spare == 1, what)
		t.check("the jump leaves the level speed alone", absf(seen.level - GOES.z) < 0.05, what)
	var high := await _press(FROM, lands - roundi(0.25 * hz))
	t.check("a press well above the floor spends the spare jump", high.rises and high.spare == 0, "%d Hz: %s" % [hz, high])
	var out := await _press(VOID, roundi(0.2 * hz))
	t.check("a press over no floor spends the spare jump", out.rises and out.spare == 0, "%d Hz: %s" % [hz, out])
	_player.kit.set_on("vault", false)
	var beside := await _press(WALL, roundi(0.05 * hz))
	_player.kit.set_on("vault", true)
	t.check("a wall ahead is no floor", beside.rises and beside.spare == 0, "%d Hz: %s" % [hz, beside])


func _lands_after() -> int:
	await _drop(FROM)
	for tick in 400:
		await physics_frame
		if _player.state.grounded:
			return tick
	return -1


func _drop(from: Vector3) -> void:
	_source.press = {}
	await physics_frame
	_player.reset_to(from, GOES)


func _press(from: Vector3, after: int) -> Dictionary:
	await _drop(from)
	for tick in after:
		await physics_frame
	_source.press = {"jump_pressed": true}
	for tick in 3:
		await physics_frame
	return {"rises": _player.state.velocity.y > 5.0, "spare": _player.state.air_actions, "level": _player.state.velocity.z}


func _box(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
