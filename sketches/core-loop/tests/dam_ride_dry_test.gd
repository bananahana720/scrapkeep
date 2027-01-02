extends SceneTree

# A ball that fell off the side of the Dam's water and stands on the dry yard again is free: nothing pushes it, and the
# ride does not count it as carried. In the water, and on the way up, the river still takes it.

const DamRide := preload("res://src/world/park/dam_ride.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("dam_ride_dry_test")


class Tuning:
	const RADIUS := 1.0

	func f(_key: String) -> float:
		return 30.0


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO, "grounded": true, "contact_normal": Vector3.UP}
	var intent := {"move": Vector2.ZERO, "brake_held": true, "harpoon_held": false, "winch_held": false}
	var tuning := Tuning.new()
	var pushed := Vector3.ZERO

	func shown_position() -> Vector3:
		return at

	func held_heading() -> Vector3:
		return Vector3.ZERO

	func add_external_accel(accel: Vector3) -> void:
		pushed += accel


func _initialize() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var ride := DamRide.new(park["exit"], 14.0, null, Vector3.BACK)
	var ball := Ball.new()
	var beside := ride.width * 0.5 + 5.0
	while ride.still > 0.0:
		ride.step(0.1, ball, [], false)
	_put(ride, ball, Vector3(0.0, 0.0, 4.0))
	_t.check("past the foot the river lifts the ball", ride.carrying() and ball.pushed.y > 0.0, str(ball.pushed))
	_put(ride, ball, Vector3(0.0, 0.0, DamRide.APRON + 5.0))
	_t.check("rolling back through the shallow water, the river still pulls", ride.carrying() and ball.pushed.z > 0.0, str(ball.pushed))
	_put(ride, ball, Vector3(beside, 0.0, 4.0))
	_t.check("off the side nothing pushes", not ride.carrying() and ball.pushed == Vector3.ZERO, str(ball.pushed))
	_put(ride, ball, Vector3(0.0, 0.0, DamRide.APRON - 22.0))
	_t.check("on the dry yard nothing pushes", ball.pushed == Vector3.ZERO, str(ball.pushed))
	_t.check("on the dry yard the ball is not carried", not ride.carrying())
	_put(ride, ball, Vector3(0.0, 0.0, 4.0))
	_t.check("back at the foot the river takes it again", ride.carrying() and ball.pushed.y > 0.0, str(ball.pushed))
	quit(_t.verdict())


func _put(ride: DamRide, ball: Ball, from_foot: Vector3) -> void:
	ball.at = ride.foot + from_foot
	ball.pushed = Vector3.ZERO
	ride.step(1.0 / 60.0, ball, [], false)
