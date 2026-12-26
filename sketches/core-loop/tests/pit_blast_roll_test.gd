extends SceneTree
# A fast ball rolls over the top of the Pit's blast block as over level ground: from behind onto it, across it from
# both sides, and off it again. The ground beside the block ends in a trench, as in the park.
# The planted fault takes the cover away: then the strips' edges and the trench throw the ball up.

const PitBlast := preload("res://src/world/pit_blast.gd")
const T := preload("res://tests/support/t.gd")

const ROW := {"id": "face", "at": [0, 0], "yaw_deg": 90, "size": [57, 20, 62], "post": [-5, 34], "siren_s": 9, "ground": "tailings"}
const SPEEDS: Array[float] = [26.0, 47.0, 60.0]
const LANES := [[Vector3(-24, 1, 5), Vector3(1, 0, 0), 60.0], [Vector3(14, 1, 56), Vector3(0, 0, -1), 105.0], [Vector3(20, 1, -56), Vector3(0, 0, 1), 105.0]]
const SHIFTS := 6
const MOST_UP := 2.0
const THROWN_UP := 4.0
const STEP := 2.0
const MAP_SIDE := 81

class Player extends RefCounted:
	func shown_position() -> Vector3:
		return Vector3(-60, 1, 0)


class Ground extends RefCounted:
	var at: Callable

	func height(x: float, z: float) -> float:
		return at.call(x, z)


var _t := T.new("pit_blast_roll_test")
var _blast: PitBlast


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_lay_ground()
	_blast = PitBlast.new()
	root.add_child(_blast)
	var ground := Ground.new()
	ground.at = _height
	_blast.build([ROW], {"height": _height, "terrain": ground, "player": Player.new(), "draw": false, "seed": 1}, {})
	for hz: int in [60, 90, 120]:
		var most := await _most_up(hz)
		_t.check("at %d Hz no ball is thrown up" % hz, most > 0.0 and most <= MOST_UP, "%.1f m/s" % most)
	for body: Node in _blast.find_children("Blast_*_cover", "StaticBody3D", true, false):
		body.free()
	var bare := await _most_up(90)
	_t.check("plant: without the cover it is", bare > THROWN_UP, "%.1f m/s" % bare)
	_blast.teardown()
	_blast.free()
	quit(_t.verdict())


# Level round the block, and a slope under it that already starts 1 m beside it.
func _height(x: float, z: float) -> float:
	return 0.0 if absf(z) >= 31.5 else -20.0 * clampf(x / 57.0, 0.0, 1.0)


func _lay_ground() -> void:
	var data := PackedFloat32Array()
	for j in MAP_SIDE:
		for i in MAP_SIDE:
			data.append(_height((i - MAP_SIDE / 2) * STEP, (j - MAP_SIDE / 2) * STEP))
	var shape := HeightMapShape3D.new()
	shape.map_width = MAP_SIDE
	shape.map_depth = MAP_SIDE
	shape.map_data = data
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.scale = Vector3(STEP, 1.0, STEP)
	var body := StaticBody3D.new()
	body.add_child(holder)
	root.add_child(body)


func _most_up(hz: int) -> float:
	Engine.physics_ticks_per_second = hz
	var balls: Array[RigidBody3D] = []
	var ends: Array[float] = []
	for speed in SPEEDS:
		for lane: Array in LANES:
			for shift in SHIFTS:
				var way: Vector3 = lane[1]
				# Shifted by parts of one step, so the edge meets the ball at every point of its step.
				balls.append(_ball(lane[0] - way * (speed / hz * shift / SHIFTS), way * speed))
				ends.append(lane[2] / speed)
	var most := 0.0
	for tick in ceili(ends.max() * hz):
		await physics_frame
		for i in balls.size():
			if tick < ends[i] * hz:
				most = maxf(most, balls[i].linear_velocity.y)
	for ball in balls:
		ball.free()
	return most


func _ball(at: Vector3, velocity: Vector3) -> RigidBody3D:
	var round_shape := SphereShape3D.new()
	round_shape.radius = PitBlast.BALL_R
	var holder := CollisionShape3D.new()
	holder.shape = round_shape
	var ball := RigidBody3D.new()
	ball.add_child(holder)
	ball.collision_layer = 0
	ball.collision_mask = 1
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.linear_damp = 0.0
	ball.angular_damp = 0.0
	ball.position = at
	root.add_child(ball)
	ball.linear_velocity = velocity
	ball.angular_velocity = Vector3.UP.cross(velocity)
	return ball
