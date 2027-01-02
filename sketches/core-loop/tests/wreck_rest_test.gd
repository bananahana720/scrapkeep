extends SceneTree
# guards: src/combat/off_shift.gd _comes_to_rest _leaning _topples
# A machine that falls flat lies on both its ends, in whatever step it was struck. With one corner a little shorter it
# does that only with some roll. A search from its straight poses alone left it standing on one end.
# wreck_pose_test.gd sees the whole machine fall in the game. Here only its lying points fall, a few hundred times.
# PLANT --plant-straight -> [struck in any step it lies on both its ends]

const OffShift := preload("res://src/combat/off_shift.gd")
const T := preload("res://tests/support/t.gd")

# What a ballast machine can lie on, taken from one that was struck in the middle of a step.
const POINTS: Array[Vector3] = [Vector3(1.694, -1.103, 1.176), Vector3(1.33, -1.249, 0.885), Vector3(-1.33, -1.265, 0.884),
	Vector3(-1.696, -1.123, 1.175), Vector3(1.691, -0.521, -0.987), Vector3(1.328, -0.824, -0.742), Vector3(-1.332, -0.839, -0.743),
	Vector3(-1.699, -0.541, -0.988), Vector3(1.569, -0.999, 1.287), Vector3(-1.574, -0.405, -1.107), Vector3(1.694, -1.009, 1.253),
	Vector3(-1.696, -1.029, 1.252), Vector3(1.565, -0.349, -1.127), Vector3(-1.605, -0.376, -1.099), Vector3(1.388, -0.807, 1.339),
	Vector3(1.468, 1.592, 1.642), Vector3(-1.502, 1.575, 1.642), Vector3(1.564, -0.156, -1.075), Vector3(-0.954, 1.457, -0.274),
	Vector3(-1.667, -0.054, -0.873), Vector3(1.306, 1.461, -0.074), Vector3(-1.105, 1.443, -0.227)]
# So far each of them goes up or down and to the front or back in another step.
const STEP_M := 0.1
const TRIES := 300
# As in wreck_pose_test.gd: how far its middle may be from over what it lies on.
const CARRIED_M := 0.15

var t := T.new("wreck_rest_test")


class Fallen extends OffShift:
	var straight := false

	func lie_ready() -> void:
		set_physics_process(false)
		_row = MANNERS.grounded
		_art = Node3D.new()
		_tilt.add_child(_art)
		if _tilt.get_parent() == null:
			add_child(_tilt)
		half_height = 1.1
		radius = 0.8
		_own = Basis.IDENTITY

	func off_its_ends(points: PackedVector3Array) -> float:
		var box := AABB(points[0], Vector3.ZERO)
		for at in points:
			box = box.expand(at)
		_feet = points
		_middle = box.get_center()
		var turn := _comes_to_rest(Vector2(0.0, -1.0))
		return _topples(Vector2i(roundi(rad_to_deg(turn.x)), roundi(rad_to_deg(-turn.y))), -1.0)

	func _leaning(best: Vector2i, side: float, least: Vector2i, farthest: Vector2i) -> Vector2i:
		return best if straight else super(best, side, least, farthest)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := Fallen.new()
	root.add_child(body)
	body.lie_ready()
	body.straight = T.plant_active("--plant-straight")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tipped := 0
	var worst := 0.0
	for n in TRIES:
		var points := PackedVector3Array()
		for at in POINTS:
			var _full := points.append(at + Vector3(0.0, rng.randf_range(-STEP_M, STEP_M), rng.randf_range(-STEP_M, STEP_M)))
		var off := body.off_its_ends(points)
		worst = maxf(worst, off)
		tipped += int(off > CARRIED_M)
	var _ok := t.check("struck in any step it lies on both its ends", tipped == 0, "%d of %d do not, the worst is %.2f m outside" % [tipped, TRIES, worst])
	body.free()
	quit(t.verdict())
