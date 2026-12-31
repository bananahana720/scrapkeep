extends RefCounted

# Where a throw may come down: where the ball will be, and in plain sight for the whole warning. With a
# closed gate, a wall or a bend between, the spot moves to the near side, and since the ball is
# there sooner the warning is that much shorter. Under the least warning there is no spot at all, nor
# where the picture does not show it.

const View := preload("res://src/combat/rival_view.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const LEAST_S := 0.9
# What hurts needs longer: a ball that starts to turn 0.7 s after the mark is out of a throw's ring at 1.8 s, at any speed.
const LEAST_HURTS_S := 1.8
const STEP_S := 0.1
# How high over the ground the mark, and what falls on it, has to be seen.
const MARK_UP := 1.0
const FALLS_UP := 2.5
# Of the mark's radius, how much is seen of it before and behind its middle.
const NEAR_EDGE := -0.8
const FAR_EDGE := 0.5
# On the way there the ball looks again from here.
const LOOKS_FROM := [0.0, 0.5]

# {"at", "seconds"}, or empty while nothing the player would see is there to aim at.
static func find(cam: Camera3D, space: PhysicsDirectSpaceState3D, terrain, target, seconds: float, radius: float, least := LEAST_S) -> Dictionary:
	var left := seconds
	while true:
		var at := _on_ground(terrain, PackPressure.predict(target, left))
		if in_picture(cam, at) and in_sight(cam, space, terrain, target, at, left, radius):
			return {"at": at, "seconds": left}
		if left <= least:
			return {}
		# The last look is at the least warning itself, wherever the steps fall.
		left = maxf(left - STEP_S, least)
	return {}


# The mark lies in the picture when it comes up.
static func in_picture(cam: Camera3D, at: Vector3) -> bool:
	return cam == null or View.plant == "blind" or cam.is_position_in_frustum(at + Vector3.UP * MARK_UP)


static func in_sight(cam: Camera3D, space: PhysicsDirectSpaceState3D, terrain, target, at: Vector3, seconds: float, radius: float) -> bool:
	# As for where it lands: a test can show what the rule prevents.
	if View.plant == "blind":
		return true
	var now: Vector3 = target.ball_position()
	var way := at - now
	way.y = 0.0
	way = way.normalized() if way.length() > radius else Vector3.ZERO
	for share in LOOKS_FROM:
		var ball := now if share == 0.0 else _on_ground(terrain, PackPressure.predict(target, seconds * share)) + Vector3.UP * Tuning.RADIUS
		if _blocked(space, ball + Vector3.UP * 0.5, at + Vector3.UP * FALLS_UP):
			return false
		var eye := View.eye(cam, now, ball) if cam != null else ball - way * View.USUAL_BACK + Vector3.UP * View.USUAL_UP
		for edge in [0.0, NEAR_EDGE, FAR_EDGE]:
			var spot := _on_ground(terrain, at + way * radius * edge)
			if _blocked(space, eye, spot + Vector3.UP * MARK_UP):
				return false
	return true


static func _on_ground(terrain, at: Vector3) -> Vector3:
	return Vector3(at.x, terrain.height(at.x, at.z), at.z)


static func _blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Hitscan.WORLD)).is_empty()
