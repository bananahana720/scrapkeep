extends SceneTree
# guards: src/combat/resting_pose.gd find _roll_over _pull _open_side
# A machine that falls flat comes to rest as a real body does: its middle hangs over what it touches, in whatever step it
# was struck. wreck_pose_test.gd sees the whole machine fall in the game. Here only its points fall, a few hundred times.
# PLANT --plant-one-corner -> [struck in any step it lies safely]
# PLANT --plant-one-corner -> [a brick comes to lie flat]

const RestingPose := preload("res://src/combat/resting_pose.gd")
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
const TOUCH_M := 0.05
# As in wreck_pose_test.gd: how far its middle may be from over what it lies on.
const CARRIED_M := 0.15
const BRICK := Vector3(0.8, 1.2, 0.5)
const LEVEL_BOX := [[-1.5, 1.0, -0.9], [1.5, 1.0, -0.9], [1.5, -1.0, -0.9], [-1.5, -1.0, -0.9], [-1.5, -1.0, 0.9], [-1.5, 1.0, 0.9], [1.5, -1.0, 0.9], [1.5, 1.0, 0.9]]
const SLOPE := deg_to_rad(20.0)
# So little that two faces of the same back carry it nearly as well.
const SLIGHT_SLOPE := deg_to_rad(3.1)

var t := T.new("wreck_rest_test")


func _initialize() -> void:
	_lies_safely("struck in any step it lies safely", Vector3.DOWN)
	for way in 8:
		_lies_safely("and so it does on a slope, %d degrees round" % (way * 45), Vector3.DOWN.rotated(Vector3.RIGHT.rotated(Vector3.UP, TAU * way / 8.0), SLOPE))
	_on_its_back()
	_brick()
	_level_corners()
	quit(t.verdict())


func _lies_safely(what: String, weight: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tipped := 0
	var leaning := 0
	var worst := 0.0
	var most := 0
	for n in TRIES:
		var points := PackedVector3Array()
		for at in POINTS:
			var _full := points.append(at + Vector3(0.0, rng.randf_range(-STEP_M, STEP_M), rng.randf_range(-STEP_M, STEP_M)))
		var box := AABB(points[0], Vector3.ZERO)
		for at in points:
			box = box.expand(at)
		var rest := _fall(points, box.get_center(), -1.0 if n % 2 == 0 else 1.0, weight)
		var off := _off_its_feet(points, box.get_center(), rest, weight)
		worst = maxf(worst, off)
		tipped += int(off > CARRIED_M)
		leaning += int(Vector3.UP.angle_to(_turned(rest) * Vector3.UP) < RestingPose.LIES_FROM)
		most = maxi(most, rest.turns)
	var _ok := t.check(what, tipped == 0 and leaning == 0, "%d of %d do not and %d only lean, the worst is %.2f m outside, %d turns at the most" % [tipped, TRIES, leaning, worst, most])


# Between two faces that carry it nearly as well it settles on one. It never goes to and fro until it is laid on its side.
func _on_its_back() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var aside := 0
	for n in TRIES:
		var points := PackedVector3Array()
		for at in POINTS:
			var _full := points.append(at + Vector3(0.0, rng.randf_range(-STEP_M, STEP_M), rng.randf_range(-STEP_M, STEP_M)))
		var box := AABB(points[0], Vector3.ZERO)
		for at in points:
			box = box.expand(at)
		for way in 8:
			var rest := _fall(points, box.get_center(), -1.0 if n % 2 == 0 else 1.0, Vector3.DOWN.rotated(Vector3.RIGHT.rotated(Vector3.UP, TAU * way / 8.0), SLIGHT_SLOPE))
			aside += int(absf(rest.roll) > RestingPose.ONTO_A_SIDE)
	var _ok := t.check("a broad one comes to lie on its back or its face", aside == 0, "%d of %d on their side" % [aside, TRIES * 8])


# Thrown on a corner it ends on a whole face.
func _brick() -> void:
	var points := PackedVector3Array()
	for i in 8:
		var _full := points.append(AABB(-BRICK * 0.5, BRICK).get_endpoint(i))
	var rest := _fall(points, Vector3.ZERO, 1.0, Vector3.DOWN)
	var down := _turned(rest).inverse() * Vector3.DOWN
	var flat := maxf(absf(down.x), maxf(absf(down.y), absf(down.z)))
	var _ok := t.check("a brick comes to lie flat", flat > 0.9999 and absf(down.y) < 0.01, str(down))


# Two corners exactly level with each other: whichever comes first, none of the box ends up in the ground.
func _level_corners() -> void:
	var points := PackedVector3Array()
	for at: Array in LEVEL_BOX:
		var _full := points.append(Vector3(at[0], at[1], at[2]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var deepest := 0.0
	for n in TRIES:
		for falls: float in [-1.0, 1.0]:
			var rest := _fall(points, Vector3.ZERO, falls, Vector3.DOWN)
			for at in points:
				deepest = maxf(deepest, -(_turned(rest) * at).y - rest.high)
		for i in points.size():
			var other := rng.randi_range(i, points.size() - 1)
			var kept := points[i]
			points[i] = points[other]
			points[other] = kept
	var _ok := t.check("no corner is left in the ground", deepest < TOUCH_M, "%.2f m deep" % deepest)


func _fall(points: PackedVector3Array, middle: Vector3, falls: float, weight: Vector3) -> RestingPose.Rest:
	if not T.plant_active("--plant-one-corner"):
		return RestingPose.find(points, middle, Vector3.UP, falls, weight)
	var rest := RestingPose.Rest.new()
	rest.pitch = falls * RestingPose.THROWN
	return rest


static func _turned(rest: RestingPose.Rest) -> Basis:
	return Basis(Vector3.BACK, rest.roll) * Basis(Vector3.RIGHT, rest.pitch)


# Worked out another way than the game does: how far its middle is, along its weight, from over what it touches.
static func _off_its_feet(points: PackedVector3Array, middle: Vector3, rest: RestingPose.Rest, weight: Vector3) -> float:
	var turned := _turned(rest)
	var low := INF
	for at in points:
		low = minf(low, (turned * at).y)
	var over := turned * middle
	over += weight * ((low - over.y) / weight.y)
	var most := 0.0
	for look in 32:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * look / 32.0)
		var reach := -INF
		for at in points:
			if (turned * at).y < low + TOUCH_M:
				reach = maxf(reach, way.dot(turned * at))
		most = maxf(most, way.dot(over) - reach)
	return most
