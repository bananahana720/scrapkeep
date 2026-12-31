extends SceneTree
# A ball that rolls up a wall and under its bent lip keeps its spin for a moment when it comes off, so the next touch
# does not take its speed. It does not carry the spin of a roof down to the floor.
# PLANT --plant=turned -> [the lip gives the speed back] (the spin suits a floor at once, as before).
# PLANT --plant=long -> [the roof's spin does not reach the floor] (it stays half a second).
# guards: src/movement/rigid_ball.gd _spin_with_travel _mark_face
# slow: many runs under the lip, one per place where the ball can meet it
# Evidence limit: straight walls, 20 m/s, nobody at the controls.

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const HZ: Array[int] = [60, 90, 120]
const SPEED := 20.0
const BEND := 4.2
const TURN := 2.2
const STEPS := 14
const ROOF := 3.2
const PASSAGE := Vector3(1000.0, 0.0, 0.0)
# The least share of its speed a ball brings back from the lip, and has left after two seconds in the passage.
const LIP_KEEPS := 0.45
const PASSAGE_KEEPS := 0.32

var _t := T.new("spin_under_lip_test")
var _world := Node3D.new()
var _player: PlayerBall


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	var lip := PackedVector2Array([Vector2(-60.0, 0.0)])
	for i in STEPS + 1:
		var a := TURN * i / STEPS
		@warning_ignore("return_value_discarded")
		lip.append(Vector2(sin(a), 1.0 - cos(a)) * BEND)
	_solid(Vector3.ZERO, lip)
	for y: float in [0.0, ROOF]:
		_solid(PASSAGE, PackedVector2Array([Vector2(-60.0, y), Vector2(60.0, y)]))
	var events := GameEvents.new()
	_world.add_child(events)
	_player = PlayerBall.new()
	_world.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3(0.0, 50.0, 0.0))
	_player.source = Intent.Scripted.new()
	var body: RigidBody3D = _player.find_children("*", "RigidBody3D", true, false)[0]
	if T.plant_active("--plant=turned"):
		body.set("steep_spin_s", 0.0)
	if T.plant_active("--plant=long"):
		body.set("steep_spin_s", 0.5)
	var hz_before := Engine.physics_ticks_per_second
	for hz: int in HZ:
		Engine.physics_ticks_per_second = hz
		var back: Array[float] = []
		var through: Array[float] = []
		# Three slants, each from three places a third of a step apart.
		for slant: float in [0.0, 20.0, 40.0]:
			for i in 3:
				back.append(await _lip(hz, deg_to_rad(slant), i / 3.0))
		for up: float in [6.0, 9.0, 12.0]:
			through.append(await _passage(hz, up))
		print("%d Hz: back from the lip %s, through the passage %s" % [hz, _shares(back), _shares(through)])
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: the lip gives the speed back" % hz, back.min() >= LIP_KEEPS and back.max() <= 1.0, "least %.2f, wanted %.2f" % [back.min(), LIP_KEEPS])
		@warning_ignore("return_value_discarded")
		_t.check("%d Hz: the roof's spin does not reach the floor" % hz, through.min() >= PASSAGE_KEEPS, "least %.2f, wanted %.2f" % [through.min(), PASSAGE_KEEPS])
	Engine.physics_ticks_per_second = hz_before
	quit(_t.verdict())


# The share of its speed the ball has when it is back on the floor before the wall, 0 when it does not come back.
func _lip(hz: int, slant: float, part: float) -> float:
	_player.reset_to(Vector3(-4.0 + part * SPEED / hz, Tuning.RADIUS + 0.02, 0.0), Vector3(cos(slant), 0.0, sin(slant)) * SPEED)
	var went := false
	for i in 4 * hz:
		await physics_frame
		var at: Vector3 = _player.ball_position()
		went = went or at.x > 1.0
		if went and at.x < -0.5 and at.y < Tuning.RADIUS + 0.3:
			return _player.state.velocity.length() / SPEED
	return 0.0


# Thrown up against a low roof, and down from it.
func _passage(hz: int, up: float) -> float:
	_player.reset_to(PASSAGE + Vector3(-30.0, Tuning.RADIUS + 0.02, 0.0), Vector3(SPEED, up, 0.0))
	for i in 2 * hz:
		await physics_frame
	return Vector2(_player.state.velocity.x, _player.state.velocity.z).length() / SPEED


func _shares(of: Array[float]) -> String:
	return " ".join(of.map(func(share: float) -> String: return "%.0f" % (100.0 * share)))


func _solid(at: Vector3, cut: PackedVector2Array) -> void:
	var long := Vector3(0.0, 0.0, 400.0)
	var faces := PackedVector3Array()
	for i in cut.size() - 1:
		var a := Vector3(cut[i].x, cut[i].y, -200.0)
		var b := Vector3(cut[i + 1].x, cut[i + 1].y, -200.0)
		faces.append_array([a, b, b + long, a, b + long, a + long])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var hold := CollisionShape3D.new()
	hold.shape = shape
	var body := StaticBody3D.new()
	body.position = at
	body.add_child(hold)
	_world.add_child(body)
