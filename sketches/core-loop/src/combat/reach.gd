extends RefCounted
# How high up a wall a blow on the floor reaches. The harm (telegraph.gd, hazard.gd) asks
# `reaches`; the mark (ground_light.gd) hands the same floor and numbers to its shader, so picture
# and blow agree.
#
# A blow's floor is the ground along its middle line: the centre of a disc, the middle of a street
# or a slice. A blow aimed at a ball already up a wall therefore lies up there with it. Away from
# that line, a wall is reached no higher than CLIMB_M above the floor. Ground gentle enough to
# roll up as floor is never cut.

const CLIMB_M := 2.0
# Up a wall the mark is filled only this high; above it, to CLIMB_M, only its outline runs.
const FILL_M := 0.2
# A face whose upright part is less than this, about 40 degrees from level, is a wall.
const WALL_Y := 0.766
# Ground heights taken along the middle line.
const POSTS := 8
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
	for i in POSTS:
		if tall:
			posts[i] = UNCUT
		elif ground.is_valid():
			posts[i] = float(ground.call(from.lerp(to, i / float(POSTS - 1))))
		else:
			posts[i] = from.y


# The ground changed under the mark.
func forget() -> void:
	_key = []


func floor_at(point: Vector3) -> float:
	var line := Vector2(to.x - from.x, to.z - from.z)
	var share := 0.0
	if line.length_squared() > 0.0001:
		share = clampf(Vector2(point.x - from.x, point.z - from.z).dot(line) / line.length_squared(), 0.0, 1.0)
	var at := share * (POSTS - 1)
	var i := mini(int(at), POSTS - 2)
	return lerpf(posts[i], posts[i + 1], at - i)


# Whether the blow reaches the ground under `point`.
func reaches(point: Vector3, ground: Callable) -> bool:
	if not ground.is_valid() or float(ground.call(point)) - floor_at(point) <= CLIMB_M:
		return true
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
