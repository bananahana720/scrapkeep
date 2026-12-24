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
# And nothing stands above `ceiling`, CLIMB_M over the highest floor walked out from the middle
# line: a cliff top is out of reach however wide the zone is.

const CLIMB_M := 2.0
# Up a wall the mark is filled only this high; above it, to CLIMB_M, only its outline runs.
const FILL_M := 0.2
# A face whose upright part is less than this, about 40 degrees from level, is a wall.
const WALL_Y := 0.766
# Above FILL_M the light leaves a face whose upright part is less than this, about 74 degrees from level: no
# ball rides it, and a mark up a cliff reads as a second blow.
const CLIFF_Y := 0.28
# Floor heights kept along the middle line, and how finely the ground is walked between them.
const POSTS := 8
# Walks across a disc or a slice that find the ceiling.
const RAYS := 16
const WALK_M := 1.0
# Rise per metre at the angle of WALL_Y: the steepest the walked floor climbs.
const WALL_GRADE := 0.839
const SLOPE_STEP_M := 0.5
# A floor this high cuts nothing: the blow really goes up (a falling slab, a bolt, a swung boom).
const UNCUT := 1.0e5

var from := Vector3.ZERO
var to := Vector3.ZERO
var posts := PackedFloat64Array()
var ceiling := UNCUT
var _key := []
# What the zone's owner compares to know that this floor is still its own, without describing the
# zone again. Empty after every new walk.
var _place := []


# Lay the floor under the zone `d`, described as threat_grammar.gd describes one.
func lay(d: Dictionary, ground: Callable) -> void:
	var ends := middle_line(d)
	var tall: bool = d.get("tall", false)
	var lane: bool = d["form"] == "lane"
	var key := [ends[0], ends[1], tall, d["half_width"] if lane else d["r_out"]]
	if key == _key:
		return
	_key = key
	_place = []
	from = ends[0]
	to = ends[1]
	posts.resize(POSTS)
	ceiling = UNCUT
	if tall:
		posts.fill(UNCUT)
	elif ground.is_valid():
		_walk(ground)
		ceiling = _top(d, ground) + CLIMB_M
	else:
		posts.fill(from.y)
		ceiling = from.y + CLIMB_M


# `lay` for an owner that asks often: `place` holds all that shapes its zone.
func lay_for(place: Array, describe: Callable, ground: Callable) -> void:
	if place != _place:
		lay(describe.call(), ground)
		_place = place


# `to` seen from above, or the last ground before the first wall on the way there: a rise the
# walked floor cannot take and that stands more than CLIMB_M above it.
static func foot(from: Vector3, to: Vector3, ground: Callable) -> Vector3:
	if not ground.is_valid():
		return to
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	var strides := maxi(1, ceili(length / SLOPE_STEP_M))
	var climb := WALL_GRADE * length / strides
	var level := float(ground.call(from))
	var last := from
	for i in range(1, strides + 1):
		var point := from.lerp(to, i / float(strides))
		var height := float(ground.call(point))
		if height - level > CLIMB_M:
			return last
		if height - level <= climb:
			last = point
		level = _stride(level, height, climb)
	return to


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
			level = _stride(level, float(ground.call(from.lerp(to, (i - 1 + stride / float(strides)) / (POSTS - 1)))), climb)
		posts[i] = level


# One step of the walked floor onto ground `height` high, climbing at most `climb`.
static func _stride(level: float, height: float, climb: float) -> float:
	if height - level <= climb:
		return height
	return level + climb if height - level <= CLIMB_M else level


# The highest floor walked from the middle line out to the zone's edge: up a bank it follows, at
# a cliff it stays.
func _top(d: Dictionary, ground: Callable) -> float:
	var top := from.y
	for post in posts:
		top = maxf(top, post)
	var walks := []
	if d["form"] == "lane":
		var along: Vector3 = d["dir"]
		var side := Vector3(-along.z, 0.0, along.x) * float(d["half_width"])
		for i in POSTS:
			var start := from.lerp(to, i / float(POSTS - 1))
			walks.append([start, start + side])
			walks.append([start, start - side])
	else:
		var a0: float = d["a0"]
		var a1: float = d["a1"]
		for i in RAYS:
			var a := lerpf(a0, a1, i / float(RAYS - 1))
			walks.append([from, from + Vector3(cos(a), 0.0, sin(a)) * float(d["r_out"])])
	for walk: Array in walks:
		var start: Vector3 = walk[0]
		var end: Vector3 = walk[1]
		var length := Vector2(end.x - start.x, end.z - start.z).length()
		var strides := maxi(1, ceili(length / WALK_M))
		var under := floor_at(start)
		var level := under
		for i in range(1, strides + 1):
			level = maxf(under, _stride(level, float(ground.call(start.lerp(end, i / float(strides)))), WALL_GRADE * length / strides))
			top = maxf(top, level)
	return top


# The ground changed under the mark.
func forget() -> void:
	_key = []
	_place = []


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
	if height > ceiling or height - maxf(under, from.y) > CLIMB_M + WALL_GRADE * aside(point):
		return false
	var east := Vector3(SLOPE_STEP_M, 0.0, 0.0)
	var south := Vector3(0.0, 0.0, SLOPE_STEP_M)
	var rise := Vector2(float(ground.call(point + east)) - float(ground.call(point - east)),
		float(ground.call(point + south)) - float(ground.call(point - south))) / (2.0 * SLOPE_STEP_M)
	return 1.0 / sqrt(1.0 + rise.length_squared()) >= WALL_Y


# The height paint takes over `point`, where the ground there stands `height` high: the ground
# itself, or no higher than CLIMB_M over the floor where the blow does not reach that far.
func held(point: Vector3, height: float, ground: Callable) -> float:
	var under := floor_at(point)
	if height - under <= CLIMB_M or reaches(point, ground):
		return height
	return under + CLIMB_M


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
