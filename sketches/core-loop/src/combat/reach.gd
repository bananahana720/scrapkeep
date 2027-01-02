extends RefCounted
# How high up a wall a blow on the floor reaches. The harm (telegraph.gd, hazard.gd) asks
# `reaches`; the mark (ground_light.gd) hands the same floor and numbers to its shader, so picture
# and blow agree.
#
# A blow's floor is taken along its middle line: the centre of a disc, the middle of a street or a
# slice. A disc aimed at a ball up a wall therefore lies up there with it, and its floor leans as
# that wall does (`lean`): it covers the wall all round its middle, and nothing that lies more than
# CLIMB_M off that plane, such as the ground on top or at the foot. A street or a slice
# walks its floor out from where it starts, and a wall it runs into does not lift that floor.
# Above the floor, a wall is reached no higher than CLIMB_M. Ground gentle enough to roll up as
# floor is never cut, but a ledge is: flat ground more than CLIMB_M above both the floor and the
# mark's own ground, and higher than a bank beside the middle line could have rolled up to.
# And nothing stands above `ceiling`, CLIMB_M over the highest floor walked out from the middle
# line: a cliff top is out of reach however wide the zone is.
# Down is the same as up: a blow on a ledge reaches CLIMB_M down its face, all the way down a bank,
# and never what lies at the foot of a cliff (`bottom`). Only a street or a slice goes down a drop
# it runs over itself.

const CLIMB_M := 2.0
# Up a wall the mark is filled only this high; above it, to CLIMB_M, only its outline runs.
const FILL_M := 0.2
# A face whose upright part is less than this, about 40 degrees from level, is a wall.
const WALL_Y := 0.766
# Floor heights kept along the middle line, and how finely the ground is walked between them.
const POSTS := 8
# Walks across a disc or a slice that find the ceiling.
const RAYS := 16
const WALK_M := 1.0
# Rise per metre at the angle of WALL_Y: the steepest the walked floor climbs.
const WALL_GRADE := 0.839
const SLOPE_STEP_M := 0.5
# A disc's own wall is measured this far to each side of its middle, and taken for no steeper than LEAN_MOST.
const LEAN_M := 1.0
const LEAN_MOST := 4.0
# A floor this high cuts nothing: the blow really goes up (a falling slab, a bolt, a swung boom).
const UNCUT := 1.0e5

var from := Vector3.ZERO
var to := Vector3.ZERO
var posts := PackedFloat64Array()
var ceiling := UNCUT
var bottom := -UNCUT
# Rise of the floor per metre along x and z, away from the middle of a disc on a wall. Zero elsewhere.
var lean := Vector2.ZERO
var _key := []
# What the zone's owner compares to know that this floor is still its own, without describing the
# zone again. Empty after every new walk.
var _place := []


# Lay the floor under the zone `d`, described as threat_grammar.gd describes one.
# `many` answers for many points of `ground` at once, where the ground can.
func lay(d: Dictionary, ground: Callable, many := Callable()) -> void:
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
	bottom = -UNCUT
	lean = Vector2.ZERO
	if tall:
		posts.fill(UNCUT)
	elif ground.is_valid():
		_walk(ground, many)
		if from == to:
			lean = _leaning(ground)
		if lean != Vector2.ZERO:
			return
		var ends_at := _ends(d, ground, many)
		ceiling = ends_at.y + CLIMB_M
		bottom = ends_at.x - CLIMB_M
	else:
		posts.fill(from.y)
		ceiling = from.y + CLIMB_M
		bottom = from.y - CLIMB_M


# `lay` for an owner that asks often: `place` holds all that shapes its zone.
func lay_for(place: Array, describe: Callable, ground: Callable, many := Callable()) -> void:
	if place != _place:
		lay(describe.call(), ground, many)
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
func _walk(ground: Callable, many: Callable) -> void:
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	var strides := maxi(1, ceili(length / ((POSTS - 1) * WALK_M)))
	var climb := WALL_GRADE * length / ((POSTS - 1) * strides)
	var points := PackedVector3Array([from])
	for i in range(1, POSTS):
		for stride in range(1, strides + 1):
			points.append(from.lerp(to, (i - 1 + stride / float(strides)) / (POSTS - 1)))
	var heights := read(points, ground, many)
	var level := heights[0]
	posts[0] = level
	var n := 0
	for i in range(1, POSTS):
		for stride in strides:
			n += 1
			level = _stride(level, heights[n], climb)
		posts[i] = level


# The height of the ground under every point: in one call where it takes many, else one by one.
static func read(points: PackedVector3Array, ground: Callable, many: Callable) -> PackedFloat64Array:
	if many.is_valid():
		var flat := PackedVector2Array()
		flat.resize(points.size())
		for i in points.size():
			flat[i] = Vector2(points[i].x, points[i].z)
		var heights: PackedFloat64Array = many.call(flat)
		if heights.size() == points.size():
			return heights
	var out := PackedFloat64Array()
	out.resize(points.size())
	for i in points.size():
		out[i] = ground.call(points[i])
	return out


# One step of the walked floor onto ground `height` high, climbing at most `climb`.
static func _stride(level: float, height: float, climb: float) -> float:
	if height - level <= climb:
		return height
	return level + climb if height - level <= CLIMB_M else level


# How the wall under a disc's middle leans. Zero where the middle stands on ground that is no wall, and beside a step:
# there the ground rises on one side only, so the gentler of both sides counts.
func _leaning(ground: Callable) -> Vector2:
	var here := float(ground.call(from))
	var rise := Vector2.ZERO
	for axis in 2:
		var aside := Vector3(LEAN_M, 0.0, 0.0) if axis == 0 else Vector3(0.0, 0.0, LEAN_M)
		var ahead := float(ground.call(from + aside)) - here
		var behind := here - float(ground.call(from - aside))
		if ahead * behind > 0.0:
			rise[axis] = signf(ahead) * minf(absf(ahead), absf(behind)) / LEAN_M
	return rise.limit_length(LEAN_MOST) if rise.length() > WALL_GRADE else Vector2.ZERO


static func _rise(point: Vector3, over: float, ground: Callable) -> Vector2:
	var east := Vector3(over, 0.0, 0.0)
	var south := Vector3(0.0, 0.0, over)
	return Vector2(float(ground.call(point + east)) - float(ground.call(point - east)),
		float(ground.call(point + south)) - float(ground.call(point - south))) / (2.0 * over)


# The lowest (x) and the highest (y) floor walked from the middle line out to the zone's edge: a bank
# it follows, at a cliff it stays.
func _ends(d: Dictionary, ground: Callable, many: Callable) -> Vector2:
	var top := from.y
	var low := from.y
	for post in posts:
		top = maxf(top, post)
		low = minf(low, post)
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
	var points := PackedVector3Array()
	for walk: Array in walks:
		var strides := _strides(walk[0], walk[1])
		for i in range(1, strides + 1):
			points.append((walk[0] as Vector3).lerp(walk[1], i / float(strides)))
	var heights := read(points, ground, many)
	var n := 0
	for walk: Array in walks:
		var start: Vector3 = walk[0]
		var end: Vector3 = walk[1]
		var length := Vector2(end.x - start.x, end.z - start.z).length()
		var strides := _strides(start, end)
		var climb := WALL_GRADE * length / strides
		var under := floor_at(start)
		var level := under
		var sunk := -under
		for i in strides:
			level = maxf(under, _stride(level, heights[n], climb))
			sunk = maxf(-under, _stride(sunk, -heights[n], climb))
			n += 1
			top = maxf(top, level)
			low = minf(low, -sunk)
	return Vector2(low, top)


static func _strides(start: Vector3, end: Vector3) -> int:
	return maxi(1, ceili(Vector2(end.x - start.x, end.z - start.z).length() / WALK_M))


# The ground changed under the mark.
func forget() -> void:
	_key = []
	_place = []


func floor_at(point: Vector3) -> float:
	var at := _share(point) * (POSTS - 1)
	var i := mini(int(at), POSTS - 2)
	return lerpf(posts[i], posts[i + 1], at - i) + lean.x * (point.x - from.x) + lean.y * (point.z - from.z)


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
	if absf(height - under) <= CLIMB_M or under >= UNCUT:
		return true
	if lean != Vector2.ZERO:
		return false
	var bank := CLIMB_M + WALL_GRADE * aside(point)
	if height > ceiling or height < bottom or height - maxf(under, from.y) > bank or minf(under, from.y) - height > bank:
		return false
	var rise := _rise(point, SLOPE_STEP_M, ground)
	return 1.0 / sqrt(1.0 + rise.length_squared()) >= WALL_Y


# The height paint takes over `point`, where the ground there stands `height` high: the ground
# itself, or no further than CLIMB_M over or under the floor where the blow does not reach that far.
func held(point: Vector3, height: float, ground: Callable) -> float:
	var under := floor_at(point)
	if absf(height - under) <= CLIMB_M or reaches(point, ground):
		return height
	return under + signf(height - under) * CLIMB_M


# `held` for many points and their heights. Without `many` the slopes are read point by point from `ground`.
func held_many(points: PackedVector2Array, heights: PackedFloat64Array, ground: Callable, many: Callable) -> PackedFloat64Array:
	if heights.size() != points.size():
		return heights
	var line := Vector2(to.x - from.x, to.z - from.z)
	if lean != Vector2.ZERO:
		for i in points.size():
			heights[i] = held(Vector3(points[i].x, 0.0, points[i].y), heights[i], ground)
		return heights
	var squared := line.length_squared()
	var on_line := squared > 0.0001
	var under := posts[0]
	var high := PackedInt32Array()
	var floors := PackedFloat64Array()
	for i in points.size():
		if on_line:
			var p := points[i]
			var at := clampf(Vector2(p.x - from.x, p.y - from.z).dot(line) / squared, 0.0, 1.0) * (POSTS - 1)
			var k := mini(int(at), POSTS - 2)
			under = lerpf(posts[k], posts[k + 1], at - k)
		if heights[i] - under > CLIMB_M:
			high.append(i)
			floors.append(under)
		elif under - heights[i] > CLIMB_M:
			heights[i] = held(Vector3(points[i].x, 0.0, points[i].y), heights[i], ground)
	if high.is_empty():
		return heights
	# Those up a wall or a bank also need the slope they stand on.
	var steep := PackedInt32Array()
	var beside := PackedVector3Array()
	for n in high.size():
		var i := high[n]
		var point := Vector3(points[i].x, 0.0, points[i].y)
		if not many.is_valid():
			if not reaches(point, ground):
				heights[i] = floors[n] + CLIMB_M
			continue
		if heights[i] > ceiling or heights[i] - maxf(floors[n], from.y) > CLIMB_M + WALL_GRADE * aside(point):
			heights[i] = floors[n] + CLIMB_M
			continue
		steep.append(n)
		beside.append(point + Vector3(SLOPE_STEP_M, 0.0, 0.0))
		beside.append(point - Vector3(SLOPE_STEP_M, 0.0, 0.0))
		beside.append(point + Vector3(0.0, 0.0, SLOPE_STEP_M))
		beside.append(point - Vector3(0.0, 0.0, SLOPE_STEP_M))
	var sides := read(beside, ground, many)
	for m in steep.size():
		var o := m * 4
		var rise := Vector2(sides[o] - sides[o + 1], sides[o + 2] - sides[o + 3]) / (2.0 * SLOPE_STEP_M)
		if 1.0 / sqrt(1.0 + rise.length_squared()) < WALL_Y:
			heights[high[steep[m]]] = floors[steep[m]] + CLIMB_M
	return heights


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
