extends SceneTree
# A fast ball rides a leaning wall without friction and comes off it onto level ground. The wall can't turn the ball, so
# the ground must not make it pay for a spin that suited the wall: that took up to two sevenths of its speed.
# It keeps the flat speed it comes down with. Its own spin may give some back, but speed and spin over the
# ground together never come to more than before.
# PLANT --plant=spin -> [keeps its flat speed off the wall] (on the wall it turns as if it rolled on it, as before).
# guards: src/movement/rigid_ball.gd _spin_with_travel _slides

const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const CatchWall := preload("res://src/world/catch_wall.gd")
const HZ := [60, 90, 120]
const SPEEDS := [35.0, 45.0]
# How steeply the ball meets the wall, in degrees from the way along it.
const SLANTS := [25.0, 40.0, 55.0]
const KEEPS := 0.9
const LOOK_S := 0.2
const RADIUS := 240.0
const FOOT := 8.0
const WALL := {"id": "wall", "from": [0, 0], "heading_deg": 0, "radius": RADIUS, "turn_deg": -90, "lead": [30, 0],
	"height": 24, "foot": FOOT, "lean": 3, "taper_m": 20, "grip": 0}

var _t := T.new("wall_landing_test")
var _player: PlayerBall
var _wall: CatchWall


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200.0, 4.0, 1200.0)
	shape.shape = box
	ground.position.y = -2.0
	ground.add_child(shape)
	world.add_child(ground)
	_wall = CatchWall.new()
	world.add_child(_wall)
	_wall.build(WALL, func(x: float, z: float, _y := 0.0) -> Vector3: return Vector3(x, 0.0, z))
	var events := GameEvents.new()
	world.add_child(events)
	_player = PlayerBall.new()
	world.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3(0.0, 50.0, 0.0))
	_player.source = Intent.Scripted.new()
	if T.plant_active("--plant=spin"):
		_body().set("free_spin", true)
	var hz_before := Engine.physics_ticks_per_second
	for hz: int in HZ:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for slant: float in SLANTS:
				await _ride(hz, speed, slant)
	Engine.physics_ticks_per_second = hz_before
	quit(_t.verdict())


func _ride(hz: int, speed: float, slant: float) -> void:
	# The middle of the wall's arc, and the way out to the place the ball meets.
	var middle := Vector3(-RADIUS, 0.0, 0.0)
	var out := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(-40.0))
	var way := Vector3.UP.cross(-out) * cos(deg_to_rad(slant)) + out * sin(deg_to_rad(slant))
	var at := middle + out * (RADIUS - FOOT) - way * 12.0
	_player.reset_to(at + Vector3.UP * (Tuning.RADIUS + 0.02), way * speed)
	var word := "%d Hz, %.0f m/s at %.0f degrees" % [hz, speed, slant]
	var before := Vector3.ZERO
	var spin := Vector3.ZERO
	var high := 0.0
	var steep := false
	for i in hz * 8:
		await physics_frame
		var velocity: Vector3 = _player.state.velocity
		var on := _touch()
		steep = steep or on == _wall
		high = maxf(high, _player.ball_position().y)
		if steep and high > 3.0 and on != null and on != _wall:
			for k in ceili(LOOK_S * hz):
				await physics_frame
			var was := _flat(before)
			var had := _has(before, spin)
			var after := _flat(_player.state.velocity)
			print("wall %s: %.1f m up, down %.1f, flat %.2f -> %.2f at once, %.2f after (%.1f %%), spin %s" % [word, high, -before.y, was, _flat(velocity), after, 100.0 * after / was, spin.round()])
			@warning_ignore("return_value_discarded")
			_t.check("%s: keeps its flat speed off the wall" % word, after >= was * KEEPS, "%.2f of %.2f m/s" % [after, was])
			@warning_ignore("return_value_discarded")
			_t.check("%s: gets nothing on top" % word, had >= _has(_player.state.velocity, _body().angular_velocity) - 0.05, "%.2f before" % had)
			return
		before = velocity
		spin = _body().angular_velocity
	@warning_ignore("return_value_discarded")
	_t.check("%s: comes off the wall onto the ground" % word, false, "%.1f m up, touched the wall: %s, now at %s" % [high, steep, _player.ball_position()])


# The ground wins over the wall where the ball touches both.
func _touch() -> Node:
	var found: Node = null
	for body in _body().get_colliding_bodies():
		if not _wall.is_ancestor_of(body):
			return body
		found = _wall
	return found


# Its flat speed if all it rolls with over the ground were speed and none of it spin.
func _has(velocity: Vector3, spin: Vector3) -> float:
	return sqrt(pow(_flat(velocity), 2.0) + 0.4 * pow(Tuning.RADIUS * _flat(spin), 2.0))


func _flat(velocity: Vector3) -> float:
	return Vector2(velocity.x, velocity.z).length()


func _body() -> RigidBody3D:
	return _player.find_children("*", "RigidBody3D", true, false)[0]
