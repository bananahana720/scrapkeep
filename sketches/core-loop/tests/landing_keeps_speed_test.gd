extends SceneTree
# A landing on flat ground keeps the ball's flat speed. In the air the spin died down or stayed behind the way the ball
# was thrown, and the ground then took up to two sevenths of the speed to turn it up again.
# PLANT --plant=spin -> [60 Hz, 10 m, 25 flat thrown aside: keeps its flat speed]: the spin in the air is left to itself, as before

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const FALLS := [3.0, 10.0, 25.0]
# The last is what the river at the Flume's end can give. Jolt's own limit let no body turn faster than a ball rolls at 47 m/s.
const FLAT := [15.0, 25.0, 67.0]
const HZ := [60, 90, 120]
const KEEPS := 0.9
const LOOK_S := 0.5
const HOLDS := {"stick ahead": {"move": Vector2(1.0, 0.0)}, "stick back": {"move": Vector2(-1.0, 0.0)}, "slam": {"brake_held": true}}

var _t := T.new("landing_keeps_speed_test")
var _world := Node3D.new()
var _player
var _tuning


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_world)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(900.0, 4.0, 900.0)
	body.position.y = -2.0
	body.add_child(shape)
	_world.add_child(body)
	var events := GameEvents.new()
	_world.add_child(events)
	_tuning = Tuning.new()
	_player = PlayerBall.new()
	_world.add_child(_player)
	_player.setup(_tuning, events, Vector3(0.0, 50.0, 0.0))
	_player.source = Intent.Scripted.new()
	if T.plant_active("--plant=spin"):
		_body().set("free_spin", true)
	var hz_before := Engine.physics_ticks_per_second
	for hz: int in HZ:
		Engine.physics_ticks_per_second = hz
		for flat: float in FLAT:
			await _land(hz, 0.0, flat, "roll")
			for fall: float in FALLS:
				await _land(hz, fall, flat, "")
				await _land(hz, fall, flat, "thrown aside")
			var coasts: float = await _land(hz, 10.0, flat, "")
			for how: String in ["stick ahead", "slam"]:
				await _land(hz, 10.0, flat, how)
			var braked: float = await _land(hz, 10.0, flat, "stick back")
			_t.check("%d Hz, %.0f flat: the stick held back in the air still brakes the landing" % [hz, flat], braked < coasts - 1.0, "%.2f against %.2f m/s" % [braked, coasts])
		await _land(hz, 10.0, 0.0, "")
		await _launched_anew(hz)
	Engine.physics_ticks_per_second = hz_before
	quit(_t.verdict())


# It falls the whole way, as from an edge. "roll" is the same half second without a fall.
func _land(hz: int, fall: float, flat: float, how: String) -> float:
	_player.source.hold = HOLDS.get(how, {})
	_player.reset_to(Vector3(-200.0, Tuning.RADIUS + 0.02 + fall, 0.0), Vector3(flat, 0.0, 0.0))
	var before := Vector3.ZERO
	var spin := Vector3.ZERO
	var fell := 0.0
	var touched := fall == 0.0
	for i in hz * 6:
		await physics_frame
		var velocity: Vector3 = _player.state.velocity
		if i == 3 and how == "thrown aside":
			# A kick through the flat speed only: the spin still turns the old way.
			_body().linear_velocity = Vector3(0.0, velocity.y, flat)
			continue
		if touched and i > 3:
			before = velocity
			break
		if velocity.y > fell * 0.5 and fell < -5.0:
			break
		fell = minf(fell, velocity.y)
		before = velocity
		spin = _body().angular_velocity
	var at_once := _flat(_player.state.velocity)
	for i in ceili(LOOK_S * hz):
		await physics_frame
	var was := _flat(before)
	var after := _flat(_player.state.velocity)
	var word := "%d Hz, %.0f m, %.0f flat %s" % [hz, fall, flat, how]
	print("land %s: down %.1f, flat %.2f -> %.2f at once, %.2f after (%.1f %%), spin x radius %.2f" % [word, -fell, was, at_once, after, 100.0 * after / maxf(was, 0.01), Vector2(spin.x, spin.z).length() * Tuning.RADIUS])
	if HOLDS.has(how):
		return after
	if flat == 0.0:
		_t.check("%s: gets no flat speed" % word, after < 0.05, "%.2f" % after)
	else:
		_t.check("%s: keeps its flat speed" % word, after >= was * KEEPS and after <= was + 0.05, "%.2f of %.2f m/s" % [after, was])
	return after


# A launch in mid-air sets the spin anew. What the stick had turned before it is spent.
func _launched_anew(hz: int) -> void:
	_player.source.hold = HOLDS["stick ahead"]
	_player.reset_to(Vector3(-200.0, 40.0, 0.0), Vector3.ZERO)
	for i in hz / 2:
		await physics_frame
	_player.source.hold = {}
	_player.reset_to(Vector3(-200.0, 11.0, 0.0), Vector3(5.0, 0.0, 0.0))
	for i in 4:
		await physics_frame
	var spin := _body().angular_velocity
	_t.near("%d Hz: launched anew in the air, it spins as fast as it flies" % hz, -spin.z * Tuning.RADIUS, 5.0, 0.1)


func _flat(velocity: Vector3) -> float:
	return Vector2(velocity.x, velocity.z).length()


func _body() -> RigidBody3D:
	return _player.find_children("*", "RigidBody3D", true, false)[0]
