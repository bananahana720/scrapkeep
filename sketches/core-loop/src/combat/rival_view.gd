extends RefCounted

# What the player's camera shows, for a machine that wants to land where it is seen.
# The camera is only read here, never moved.

const Hitscan := preload("res://src/combat/hitscan.gd")

# Of the half width of the picture, how far to the side still counts as well in it.
const WITHIN := 0.85
# Past the ball, seen from the camera, and this far beside the line between the two.
const PAST_BALL := 4.0
const OFF_LINE := 12.0
# A camera further from the ball than this has not caught up yet: the usual place behind it stands in.
const FOLLOWS := 40.0
const USUAL_BACK := 12.0
const USUAL_UP := 5.0

# "blind" lets every place pass, so a test can show what the rule prevents. "nowhere" lets none pass.
static var plant := ""


static func reset_for_tests() -> void:
	plant = ""


static func ahead(cam: Camera3D) -> Vector3:
	var way := -cam.global_basis.z
	way.y = 0.0
	return way.normalized() if way.length() > 0.01 else Vector3.FORWARD


# Where the camera is once the ball has come to `ball`.
static func eye(cam: Camera3D, ball_now: Vector3, ball: Vector3) -> Vector3:
	if cam.global_position.distance_to(ball_now) <= FOLLOWS:
		return cam.global_position + ball - ball_now
	return ball - ahead(cam) * USUAL_BACK + Vector3.UP * USUAL_UP


static func shows(cam: Camera3D, from: Vector3, ball: Vector3, spot: Vector3) -> bool:
	if cam == null or plant == "blind":
		return true
	if plant == "nowhere":
		return false
	var way := ahead(cam)
	var to := Vector2(spot.x - from.x, spot.z - from.z)
	var size := cam.get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(cam.fov * 0.5)) * size.x / maxf(size.y, 1.0))
	if absf(Vector2(way.x, way.z).angle_to(to)) > half * WITHIN or (spot - ball).dot(way) < PAST_BALL:
		return false
	var flat := Vector2(spot.x, spot.z)
	var line := Geometry2D.get_closest_point_to_segment(flat, Vector2(from.x, from.z), Vector2(ball.x, ball.z))
	return flat.distance_to(line) >= OFF_LINE


static func unhidden(cam: Camera3D, from: Vector3, spot: Vector3) -> bool:
	if cam == null or plant == "blind":
		return true
	return cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, spot, Hitscan.WORLD)).is_empty()
