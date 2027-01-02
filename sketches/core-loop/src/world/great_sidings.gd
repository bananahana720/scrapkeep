extends Node3D
# The points of the great ball's sidings, and the walls across them. A bell that is rung hard sets the points of its siding, the
# harder the longer. The bell that was rung last counts. The next time the great ball comes to points that are set it goes in,
# breaks the wall of brick in the arch over that siding, and comes back to its round. An open arch stays open for the run and
# gives what lies behind it: air that is drawn along the siding, or a prize that hung over the wall.
#
# Rows are the "sidings" of a ball, great_rows.gd:
#   "id"    what the bells and the park's own ways know it by, see great_round.gd
#   "wall_m"  how many metres along the siding its wall stands
#   "draught" what it draws: from "from_m" to "to_m" along the siding, against its way if the second is the smaller one, "wide_m",
#             "push" and "speed" as a draught of heat_works.gd has them
#   "prize"   what hung over the wall: "rarities"
# It hangs under its stone and is stepped after it, so both speak of the same moment.

const GreatRound := preload("res://src/world/great_round.gd")
const GreatWays := preload("res://src/world/great_ways.gd")

# A bell has set the points, for so many seconds. And they went back by themselves, or for another bell.
signal set_to(which: int, seconds: float)
signal fell_back(which: int)
# The great ball went through a wall. `way` and `speed` are its own.
signal broke(which: int, at: Vector3, way: Vector3, speed: float)
signal opened(which: int)

# A soft touch only sounds. From there on a hit holds the points for this long, up to the hardest there is.
const HARD_FROM := 0.3
const HOLDS_S := Vector2(20.0, 100.0)
# The arch is so wide and so high inside, and its wall so thick.
const ARCH_M := Vector3(22.0, 22.0, 1.6)
const DRAUGHT_BIT_M := 40.0
const DRAUGHT_UP_M := 12.0

# The post of the points stands beside where the siding leaves the round, on the side it leaves to, clear of the great ball. Its
# parts as [half as thick, how high].
const POST_AT_M := 6.0
const POST_BESIDE_M := 17.0
const PARTED_M := 70.0
const POST: Array[Vector2] = [Vector2(1.3, 1.6), Vector2(0.35, 9.0)]


class Place:
	extends RefCounted
	var id := ""
	var row := {}
	# The foot of its wall, and its way there.
	var at := Vector3.ZERO
	var way := Vector3.BACK
	# The foot of the post at its points, the way there, and the side the siding leaves to.
	var post := Vector3.ZERO
	var post_way := Vector3.BACK
	var side := Vector3.RIGHT
	var open := false
	# null once it is open.
	var wall: StaticBody3D


# In the order of the stone's `ways.sidings`.
var sidings: Array[Place] = []
var stone: GreatRound
var _which := -1
var _until := 0.0
var _keep := Callable()


# `ground` tells the height at x, z. `had` says of an id whether this run was given it before, `keep` marks it.
func lay(from: GreatRound, rows: Array, ground: Callable, had: Callable, keep: Callable) -> void:
	stone = from
	_keep = keep
	for siding in stone.ways.sidings:
		var row: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r.id == siding.id)[0]
		var spot := siding.line.along(row.wall_m)
		var one := Place.new()
		one.id = siding.id
		one.row = row
		one.at = spot.at
		one.way = spot.way
		_stand_post(one, siding, ground)
		one.open = bool(had.call(name_of(siding.id)))
		if not one.open:
			one.wall = _wall(spot.at, spot.way)
		sidings.append(one)


# What the run remembers an open siding by.
static func name_of(id: String) -> String:
	return "siding/" + id


func _stand_post(one: Place, siding: GreatWays.Siding, ground: Callable) -> void:
	var root := siding.line.along(POST_AT_M)
	var parted: Vector3 = siding.line.along(PARTED_M).at
	var on_round: Vector3 = stone.ways.along(siding.from + PARTED_M).at
	one.post_way = Vector3(root.way.x, 0.0, root.way.z).normalized()
	one.side = one.post_way.cross(Vector3.UP)
	if one.side.dot(parted - on_round) < 0.0:
		one.side = -one.side
	var at: Vector3 = root.at + one.side * POST_BESIDE_M
	at.y = float(ground.call(to_global(at).x, to_global(at).z)) - global_position.y
	one.post = at
	for part in POST:
		var body := StaticBody3D.new()
		var holder := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = part.x
		shape.height = part.y
		holder.shape = shape
		body.add_child(holder)
		add_child(body)
		body.position = at + Vector3.UP * part.y * 0.5


func _wall(at: Vector3, way: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = ARCH_M
	holder.shape = shape
	body.add_child(holder)
	add_child(body)
	body.transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), at + Vector3.UP * ARCH_M.y * 0.5)
	return body


func index_of(id: String) -> int:
	for i in sidings.size():
		if sidings[i].id == id:
			return i
	return -1


# A bell of that siding was hit, `hard` from 0 to 1.
func ring(id: String, hard: float) -> void:
	var which := index_of(id)
	if which < 0 or hard < HARD_FROM:
		return
	var before := _which
	_which = which
	var holds := remap(minf(hard, 1.0), HARD_FROM, 1.0, HOLDS_S.x, HOLDS_S.y)
	_until = stone.clock + holds
	stone.ways.set_points(which, _until, stone.clock)
	if before >= 0 and before != which:
		fell_back.emit(before)
	set_to.emit(which, holds)


# Whose points are set, -1 for nobody's, and for how long still.
func set_now() -> int:
	return _which


func left_s(which: int) -> float:
	return maxf(0.0, _until - stone.clock) if which == _which else 0.0


# Whether the tongue of that siding lies for it, which is the way the great ball will go next.
func lies_for(which: int) -> bool:
	return stone.ways.lies_for(which, stone.clock)


func open_count() -> int:
	return sidings.filter(func(one: Place) -> bool: return one.open).size()


func _physics_process(_delta: float) -> void:
	step()


func step() -> void:
	if _which >= 0 and stone.clock > _until:
		var was := _which
		_which = -1
		fell_back.emit(was)
	var on := stone.ways.on(stone.clock)
	var which: int = on[0]
	if which < 0 or which >= sidings.size() or sidings[which].open:
		return
	if float(on[1]) >= float(sidings[which].row.wall_m) - GreatRound.RADIUS:
		_open(which)


func _open(which: int) -> void:
	var one := sidings[which]
	one.open = true
	one.wall.queue_free()
	one.wall = null
	_keep.call(name_of(one.id))
	broke.emit(which, to_global(one.at), global_basis * stone.now.way, stone.now.speed)
	opened.emit(which)


# The draughts of an open siding as rows for heat_works.gd, bit by bit, so that they go round its bends.
func draughts(which: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var row: Dictionary = sidings[which].row.get("draught", {})
	if row.is_empty():
		return out
	var line := stone.ways.sidings[which].line
	var long := float(row.to_m) - float(row.from_m)
	var bits := ceili(absf(long) / DRAUGHT_BIT_M)
	for i in bits:
		var from: Vector3 = to_global(line.along(float(row.from_m) + long * i / bits).at)
		var to: Vector3 = to_global(line.along(float(row.from_m) + long * (i + 1) / bits).at)
		var way := from.direction_to(to)
		var up := way.cross(Vector3.UP).cross(way).normalized()
		var middle := (from + to) * 0.5 + up * (DRAUGHT_UP_M * 0.5 - 1.0)
		# Turned about the world's up and then tipped, as heat_works.gd builds its frames.
		out.append({"id": "%s_draught_%d" % [sidings[which].id, i], "kind": "draught", "at": [middle.x, middle.y, middle.z], "up": up,
			"size": [float(row.wide_m), DRAUGHT_UP_M, from.distance_to(to)], "yaw_deg": rad_to_deg(atan2(way.x, way.z)), "push": row.push, "speed": row.speed})
	return out
