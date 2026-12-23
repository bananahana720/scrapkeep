extends RefCounted
# How high up a wall a blow on the floor reaches. The harm (telegraph.gd, hazard.gd) asks
# `reaches`; the mark (ground_light.gd) hands the same floor and numbers to its shader, so picture
# and blow agree.
#
# A blow's floor is taken along its middle line: the centre of a disc, the middle of a street or a
# slice. A disc aimed at a ball up a wall therefore lies up there with it. A street or a slice
# walks its floor out from where it starts, and a wall it runs into does not lift that floor.
# Above the floor, a wall is reached no higher than CLIMB_M. Ground gentle enough to roll up as
# floor is never cut, but a ledge is: flat ground more than CLIMB_M above both the floor and the
# mark's own ground, and higher than a bank beside the middle line could have rolled up to.

const CLIMB_M := 2.0
# Up a wall the mark is filled only this high; above it, to CLIMB_M, only its outline runs.
const FILL_M := 0.2
# A face whose upright part is less than this, about 40 degrees from level, is a wall.
const WALL_Y := 0.766
# Floor heights kept along the middle line, and how finely the ground is walked between them.
const POSTS := 8
const WALK_M := 1.0
# Rise per metre at the angle of WALL_Y: the steepest the walked floor climbs.
const WALL_GRADE := 0.839
const SLOPE_STEP_M := 0.5
# A floor this high cuts nothing: the blow really goes up (a falling slab, a bolt, a swung boom).
const UNCUT := 1.0e5

var from := Vector3.ZERO
var to := Vector3.ZERO
var posts := PackedFloat64Array()
var _key := []


# Lay the floor under the zone `d`, described as threat_grammar.gd describes one.
func lay(d: Dictionary, ground: Callable) -> void:
	var ends := middle_line(d)
	var tall: bool = d.get("tall", false)
	var key := [ends[0], ends[1], tall]
	if key == _key:
		return
	_key = key
	from = ends[0]
	to = ends[1]
	posts.resize(POSTS)
	if tall:
		posts.fill(UNCUT)
	elif ground.is_valid():
		_walk(ground)
	else:
		posts.fill(from.y)


# The floor falls with the ground and climbs it no steeper than a wall's angle. A rise higher than
# CLIMB_M above it is a wall or a ledge, and the floor stays where it was.
func _walk(ground: Callable) -> void:
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	var strides := maxi(1, ceili(length / ((POSTS - 1) * WALK_M)))
	var climb := WALL_GRADE * length / ((POSTS - 1) * strides)
	var level := float(ground.call(from))
	posts[0] = level
	for i in range(1, POSTS):
		for stride in range(1, strides + 1):
			var height := float(ground.call(from.lerp(to, (i - 1 + stride / float(strides)) / (POSTS - 1))))
			if height - level <= climb:
				level = height
			elif height - level <= CLIMB_M:
				level += climb
		posts[i] = level


# The ground changed under the mark.
func forget() -> void:
	_key = []


func floor_at(point: Vector3) -> float:
	var at := _share(point) * (POSTS - 1)
	var i := mini(int(at), POSTS - 2)
	return lerpf(posts[i], posts[i + 1], at - i)


# How far to the side of the middle line a point lies, seen from above.
func aside(point: Vector3) -> float:
	return Vector2(point.x - from.x, point.z - from.z).distance_to(Vector2(to.x - from.x, to.z - from.z) * _share(point))


func _share(point: Vector3) -> float:
	var line := Vector2(to.x - from.x, to.z - from.z)
	if line.length_squared() <= 0.0001:
		return 0.0
	return clampf(Vector2(point.x - from.x, point.z - from.z).dot(line) / line.length_squared(), 0.0, 1.0)


# Whether the blow reaches the ground under `point`.
func reaches(point: Vector3, ground: Callable) -> bool:
	if not ground.is_valid():
		return true
	var height := float(ground.call(point))
	var under := floor_at(point)
	if height - under <= CLIMB_M:
		return true
	if height - maxf(under, from.y) > CLIMB_M + WALL_GRADE * aside(point):
		return false
	var east := Vector3(SLOPE_STEP_M, 0.0, 0.0)
	var south := Vector3(0.0, 0.0, SLOPE_STEP_M)
	var rise := Vector2(float(ground.call(point + east)) - float(ground.call(point - east)),
		float(ground.call(point + south)) - float(ground.call(point - south))) / (2.0 * SLOPE_STEP_M)
	return 1.0 / sqrt(1.0 + rise.length_squared()) >= WALL_Y


static func middle_line(d: Dictionary) -> Array[Vector3]:
	var c: Vector3 = d["centre"]
	if d["form"] == "lane":
		var along: Vector3 = d["dir"]
		return [c - along * float(d["back"]), c + along * float(d["length"])]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	if absf(a1 - a0) >= TAU - 0.01:
		return [c, c]
	var mid := (a0 + a1) * 0.5
	return [c, c + Vector3(cos(mid), 0.0, sin(mid)) * float(d["r_out"])]
