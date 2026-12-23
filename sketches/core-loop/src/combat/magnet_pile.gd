extends Node3D

# What a magnet draws together round its disc: loose scrap, sheets off the floor and the small machines
# standing near. The pile lies there until the field turns round and throws it outwards, or until a rolling
# ball takes it along.

const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Roster := preload("res://src/combat/roster.gd")
const Flail := preload("res://src/combat/flail.gd")

const REACH := 12.0
# A machine heavier than this keeps its feet.
const SMALL := 1.0
const MOST := 5
const DRAG := 7.5
const DRAG_EVERY := 0.1
# Between a drawn machine's middle and the ball's: they pile up round a ball that stands there.
const CLEAR := 3.4
const SCRAP_EVERY := 3
# How near the middle a machine counts as part of the pile.
const PILED := 5.0
const THROW := 13.0
const DOWN_S := 1.0
# A pile taken along flies ahead of the ball.
const AHEAD := 9.0
const FAN := 0.35
const SHEETS := 14
const FALL := 26.0
const FLY_S := 1.1
const FADE_S := 0.35

var taken := 0

var _middle := Vector3.ZERO
var _terrain
var _scrap
var _crew: Array = []
var _drag_left := 0.0
var _ticks := 0
var _outward := 0.0
var _sheets: MultiMesh
var _from: Array[Vector3] = []
var _slot: Array[Vector3] = []
var _at: Array[Vector3] = []
var _fly: Array[Vector3] = []
var _turn: Array[Basis] = []
var _age := 0.0
var _motion := 1.0
var _loose := -1.0


func start(owner_unit: Node3D, middle: Vector3, terrain, scrap, motion: float) -> void:
	name = "MagnetPile"
	_middle = middle
	_terrain = terrain
	_scrap = scrap
	_motion = motion
	for other in get_tree().get_nodes_in_group("enemy"):
		if other != owner_unit and _movable(other) and _flat(middle - other.global_position).length() <= REACH:
			_crew.append(other)
	_crew.sort_custom(func(a, b): return _flat(middle - a.global_position).length() < _flat(middle - b.global_position).length())
	_crew.resize(mini(_crew.size(), MOST))
	_lay_sheets()


static func _movable(other) -> bool:
	return not other.is_dead() and other.get("weight") != null and float(other.weight) <= SMALL and not other.winding_up() \
			and String(Roster.CHASSIS.get(String(other.kind), {}).get("move_class", "fixed")) != "fixed"


static func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)


func crew() -> Array:
	return _crew.filter(func(other): return is_instance_valid(other) and not other.is_dead())


func piled() -> Array:
	return crew().filter(func(other): return _flat(_middle - other.global_position).length() <= PILED)


func draw_in(delta: float, ball: Vector3) -> void:
	_drag_left -= delta
	if _drag_left <= 0.0:
		_drag_left = DRAG_EVERY
		for other in crew():
			var way := _flat(_middle - other.global_position)
			var room := minf(way.length(), other.global_position.distance_to(ball) - CLEAR)
			if way.length() > 1.0 and room > 0.1:
				other.knock(way, minf(DRAG, room * 3.0) * float(other.weight))
	_carry_scrap(delta, 1.0)


func _carry_scrap(delta: float, sense: float) -> void:
	_ticks += 1
	if _scrap == null or _terrain == null or _ticks % SCRAP_EVERY != 0:
		return
	var drift := func(from: Vector3) -> Vector3:
		var way := _flat(_middle - from)
		if way.length() > REACH or way.length() < 0.6:
			return Vector3.ZERO
		return way.normalized() * minf(DRAG, way.length() * 3.0) * sense
	_scrap.carry(drift, Callable(_terrain, "height"), delta * SCRAP_EVERY)


# The field turned round. A ball that stands gets the pile thrown its way.
func throw_out(at_ball: Vector3) -> void:
	var toward := _flat(at_ball - _middle).normalized()
	for other in piled():
		var way := _flat(other.global_position - _middle).normalized() + toward * 0.8
		other.knockdown(DOWN_S, way, THROW * float(other.weight))
	_outward = 0.35
	_let_fly(func(i: int) -> Vector3: return (_flat(_at[i] - _middle).normalized() + toward * 0.5) * THROW + Vector3.UP * (5.0 + 0.4 * float(i % 7)))


# A ball rolled in: everything flies on ahead of it, in a fan.
func take_along(motion: Vector3, heft: float, combat) -> int:
	var speed := motion.length() + AHEAD
	var side := motion.normalized().cross(Vector3.UP)
	for other in piled():
		var off := clampf(_flat(other.global_position - _middle).dot(side) / PILED, -1.0, 1.0)
		var way := motion.normalized().rotated(Vector3.UP, -FAN * off)
		taken += 1
		combat.flail_hit(other, Flail.BASE_DAMAGE * maxf(1.0, heft), other.global_position - way, speed * float(other.weight))
	_let_fly(func(i: int) -> Vector3:
		return motion.normalized().rotated(Vector3.UP, FAN * (float(i % 5) - 2.0) * 0.6) * speed * (0.7 + 0.05 * float(i % 7)) + Vector3.UP * (4.0 + 0.6 * float(i % 4)))
	return taken


# The field is off: the sheets drop where they are.
func drop() -> void:
	if _loose < 0.0:
		_let_fly(func(_i: int) -> Vector3: return Vector3.ZERO)


func _let_fly(way: Callable) -> void:
	_loose = 0.0
	for i in SHEETS:
		_fly[i] = way.call(i)


func _physics_process(delta: float) -> void:
	if _outward > 0.0:
		_outward -= delta
		_carry_scrap(delta, -1.5)


func _lay_sheets() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.62, 0.07, 0.44), 0.02)
	st.set_material(Palette.solid(Palette.STEEL))
	_sheets = MultiMesh.new()
	_sheets.transform_format = MultiMesh.TRANSFORM_3D
	_sheets.mesh = st.commit()
	_sheets.instance_count = SHEETS
	for i in SHEETS:
		var turn := TAU * float(i) * 0.382
		var far := 2.6 + 3.4 * fposmod(float(i) * 0.618, 1.0)
		_from.append(_floor(_middle + Vector3(cos(turn), 0.0, sin(turn)) * far) + Vector3.UP * 0.05)
		var near := 0.35 + 0.9 * fposmod(float(i) * 0.414, 1.0)
		_slot.append(_floor(_middle + Vector3(cos(turn + 0.6), 0.0, sin(turn + 0.6)) * near) + Vector3.UP * (0.15 + 0.75 * fposmod(float(i) * 0.732, 1.0)))
		_at.append(_from[i])
		_fly.append(Vector3.ZERO)
		_turn.append(Basis(Vector3.UP, turn))
		_sheets.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _from[i]))
	var drawn := MultiMeshInstance3D.new()
	drawn.name = "Sheets"
	drawn.multimesh = _sheets
	drawn.custom_aabb = AABB(_middle - Vector3.ONE * 45.0, Vector3.ONE * 90.0)
	add_child(drawn)


func _floor(point: Vector3) -> Vector3:
	return Vector3(point.x, float(_terrain.height(point.x, point.z)) if _terrain != null else _middle.y, point.z)


func _process(delta: float) -> void:
	_age += delta
	if _loose < 0.0:
		_pose_pile()
		return
	_loose += delta
	if _loose >= FLY_S + FADE_S:
		queue_free()
		return
	var size := 1.0 - smoothstep(FLY_S, FLY_S + FADE_S, _loose)
	for i in SHEETS:
		_fly[i].y -= FALL * delta
		_at[i] += _fly[i] * delta
		var low := _floor(_at[i]).y + 0.05
		if _at[i].y < low:
			_at[i].y = low
			_fly[i] = Vector3(_fly[i].x * 0.6, absf(_fly[i].y) * 0.25, _fly[i].z * 0.6)
		else:
			_turn[i] = _turn[i].rotated(Vector3(1.0, 0.3 * float(i % 3), 0.5).normalized(), 9.0 * delta * _motion)
		_sheets.set_instance_transform(i, Transform3D(_turn[i].scaled(Vector3.ONE * maxf(size, 0.001)), _at[i]))


# Each sheet tears off the floor in its turn, slides in and stands on edge against the others.
func _pose_pile() -> void:
	for i in SHEETS:
		var begin := 0.05 * float(i)
		var up := smoothstep(begin, begin + 0.15, _age)
		var along := smoothstep(begin + 0.1, begin + 0.75, _age)
		var shiver := 0.05 * sin(_age * 31.0 + float(i) * 2.1) * along * _motion
		_at[i] = _from[i].lerp(_slot[i], along) + Vector3(shiver, 0.25 * sin(along * PI), 0.0)
		_turn[i] = Basis(Vector3.UP, TAU * float(i) * 0.382) * Basis(Vector3.RIGHT, 1.15 * along + shiver)
		_sheets.set_instance_transform(i, Transform3D(_turn[i].scaled(Vector3.ONE * maxf(up, 0.001)), _at[i]))
