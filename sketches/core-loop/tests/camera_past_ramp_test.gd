extends SceneTree

# A ball rolls past a ramp, a beam and a rim wall in an arena, and they come between it and the lens. The lens goes round
# them or through them at its own pace, and never jumps to the next place that sees the ball. Past a thin beam the ball
# is soon in sight again. How long a long ramp hides it is up to what the ramp lets through, not to the lens's pace.
# PLANT --plant-jumps -> [past the ramp the picture never jumps]

const T := preload("res://tests/support/t.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const State := preload("res://src/movement/ball_state.gd")
const HEAR_S := 0.4
const ROLL_M := 22.0
# Metres a second the picture may move against the ball, as in camera_rock_test.
const PACE := 18.0
# So long may less than half the ball be in sight while the lens is on its way.
const HIDDEN_S := 0.35
const SPOTS := 13

var t := T.new("camera_past_ramp_test")
var ray := PhysicsRayQueryParameters3D.new()


class Ball:
	var at := Vector3.UP
	var state := State.new()

	func shown_position() -> Vector3:
		return at


# The planted fault: the next place that sees the ball is taken at once, as far off as it is.
class Jumps extends Chase:
	func _no_farther(_stay: Vector3, to: Vector3) -> Vector3:
		return to


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	ray.collision_mask = 1
	ray.hit_back_faces = false
	_solid(_box(Vector3(200, 1, 200)), Vector3(0, -0.5, 0))
	var ramp := ConvexPolygonShape3D.new()
	# As in the arena: 16 m long, 8 m wide and 6.5 m high at its end.
	ramp.points = PackedVector3Array([Vector3(-4, 0, 8), Vector3(4, 0, 8), Vector3(-4, 0, -8), Vector3(4, 0, -8), Vector3(-4, 6.5, -8), Vector3(4, 6.5, -8)])
	for row: Array in [["ramp", ramp, Vector3(-6.0, 0, 0)], ["beam", _box(Vector3(1.0, 8.0, 1.0)), Vector3(-4.5, 4.0, 0)], ["rim", _box(Vector3(2.0, 6.0, 14.0)), Vector3(-4.0, 3.0, 0)]]:
		var body := _solid(row[1], row[2])
		await physics_frame
		await physics_frame
		_past(row[0])
		body.free()
	quit(t.verdict())


func _box(size: Vector3) -> BoxShape3D:
	var box := BoxShape3D.new()
	box.size = size
	return box


func _solid(shape: Shape3D, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var part := CollisionShape3D.new()
	part.shape = shape
	body.add_child(part)
	body.position = at
	root.add_child(body)
	return body


# The thing stands to the left of the ball's way and the view looks to the right, or half ahead and half back.
func _past(label: String) -> void:
	var fastest := 0.0
	var note := ""
	var longest := 0.0
	var hidden_at := ""
	var frames := 0
	var met := 0
	for hz: int in [60, 90, 120]:
		for speed: float in [6.0, 12.0, 20.0]:
			for bearing: float in [-35.0, 0.0, 35.0]:
				for degrees: float in [-17.0, 0.0, 15.0]:
					for way: float in [1.0, -1.0]:
						var ball := Ball.new()
						ball.state.velocity = Vector3.BACK * speed * way
						ball.state.grounded = true
						ball.at = Vector3(0, 1, -ROLL_M * 0.5 * way) - ball.state.velocity * HEAR_S
						var rig: Chase = Jumps.new() if T.plant_active("--plant-jumps") else Chase.new()
						root.add_child(rig)
						rig.set_process(false)
						rig.setup(ball, Tuning.new())
						rig.cam.make_current()
						rig.snap(Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(bearing)), deg_to_rad(degrees))
						rig.arm.rest.position = Vector3.BACK * rig.arm.spring_length
						var before := Vector3.INF
						var hidden := 0.0
						for tick in int((HEAR_S + ROLL_M / speed) * hz):
							ball.at += ball.state.velocity / hz
							rig._process(1.0 / hz)
							rig.frame_pod()
							var eye := rig.cam.global_position
							var local := rig.cam.global_basis.inverse() * (eye - ball.at)
							if tick > HEAR_S * hz:
								frames += 1
								var words := "%d m/s, %.0f degrees aside, %.0f up, %d Hz" % [speed, bearing, degrees, hz]
								if local.distance_to(before) * hz > fastest:
									fastest = local.distance_to(before) * hz
									note = words
								var seen := _seen(rig.cam, ball.at)
								met += int(seen < 1.0)
								hidden = hidden + 1.0 / hz if seen < 0.5 else 0.0
								if hidden > longest:
									longest = hidden
									hidden_at = words
							before = local
						rig.free()
	t.check("the %s comes between the ball and the lens" % label, met > 0, "%d of %d pictures" % [met, frames])
	t.check("past the %s the picture never jumps" % label, fastest <= PACE, "%.1f m/s at %s" % [fastest, note])
	if label == "beam":
		t.check("past the %s the ball is soon in sight again" % label, longest <= HIDDEN_S, "%.2f s at %s" % [longest, hidden_at])


# The share of the ball's face that nothing solid hides.
func _seen(cam: Camera3D, ball: Vector3) -> float:
	var seen := 0
	ray.from = cam.global_position
	for k in SPOTS:
		var out := 0.9 * sqrt((k + 0.5) / SPOTS)
		ray.to = ball + (cam.global_basis.x * cos(TAU * 0.618034 * k) + cam.global_basis.y * sin(TAU * 0.618034 * k)) * out
		seen += int(cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
	return float(seen) / SPOTS
