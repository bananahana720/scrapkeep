extends SceneTree
# smoke: fixed-fps=60

# As the game ships, a boost pressed while W holds against a backward slide goes where W holds, and the ball turns sooner
# than without a boost. A boost along the roll or across it goes on along the roll. With boost_by_key off, every boost does.
# PLANT --plant-off -> [as it ships, the boost turns the slide sooner]

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const Bindings := preload("res://src/core/bindings.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const SLIDE := 14.0
# Two rides from the same start end this near to each other.
const SAME_MPS := 0.05

var t := T.new("boost_by_key_test")
var _player
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Bindings.register_actions()
	var events := GameEvents.new()
	root.add_child(events)
	_player = PlayerBall.new()
	root.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3.UP)
	_player.fit_class(ClassDef.by_id("pylon_engineer"))
	_player.source = _source
	_floor()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		var plain := await _turns_after(hz, false)
		FeelTuning.live().boost_by_key = 0.0
		var off := await _turns_after(hz, true)
		t.check("with the switch off, the boost goes on along the slide", off > plain, "%d Hz: %.2f s, without a boost %.2f s" % [hz, off, plain])
		var ahead := await _after_boost(hz, Vector2(0.0, 1.0), -SLIDE)
		var across := await _after_boost(hz, Vector2(1.0, 0.0), -SLIDE)
		FeelTuning.live().restore()
		if T.plant_active("--plant-off"):
			FeelTuning.live().boost_by_key = 0.0
		var turned := await _turns_after(hz, true)
		t.check("as it ships, the boost turns the slide sooner", turned < plain * 0.5, "%d Hz: %.2f s, without a boost %.2f s" % [hz, turned, plain])
		var ahead_now := await _after_boost(hz, Vector2(0.0, 1.0), -SLIDE)
		var across_now := await _after_boost(hz, Vector2(1.0, 0.0), -SLIDE)
		t.check("a boost along the roll stays the same", ahead_now.distance_to(ahead) < SAME_MPS, "%d Hz: %s and %s" % [hz, ahead, ahead_now])
		t.check("a boost with the key held across stays the same", across_now.distance_to(across) < SAME_MPS, "%d Hz: %s and %s" % [hz, across, across_now])
	FeelTuning.live().restore()
	quit(t.verdict())


func _start(way: Vector2, speed_z: float) -> void:
	_source.hold = {}
	_source.press = {}
	_player.reset_to(Vector3.UP, Vector3(0.0, 0.0, speed_z))
	for tick in 6:
		await physics_frame
	_player.abilities.refill()
	_player.state.boost_cooldown = 0.0
	_source.hold = {"move": way}


# Seconds until a ball that slides back goes forward, with W held.
func _turns_after(hz: int, boosts: bool) -> float:
	await _start(Vector2(0.0, 1.0), SLIDE)
	if boosts:
		_source.press = {"shift_pressed": true}
	for tick in 3 * hz:
		await physics_frame
		if _player.state.velocity.z < 0.0:
			return (tick + 1.0) / hz
	return INF


func _after_boost(hz: int, way: Vector2, speed_z: float) -> Vector3:
	await _start(way, speed_z)
	_source.press = {"shift_pressed": true}
	for tick in floori(hz * 0.25):
		await physics_frame
	return _player.state.velocity


func _floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(600.0, 2.0, 600.0)
	body.add_child(shape)
	root.add_child(body)
	body.global_position = Vector3.DOWN
