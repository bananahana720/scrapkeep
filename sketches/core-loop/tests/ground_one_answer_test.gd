# smoke: solo timeout=240s
extends SceneTree

# The solid ground splits each 2 m square along the better of its two diagonals (turned.bin). Everybody who asks how high
# the ground is must mean that same surface: Terrain.height(), heights(), the ball's ray, the horde's native library, and
# what is drawn. Looked at on the squares where the two ways lie farthest apart, where a wrong one shows.

const T := preload("res://tests/support/t.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const DrawnSquares := preload("res://src/world/park/drawn_squares.gd")
const HordeSoa := preload("res://src/combat/horde_soa.gd")

const PARKS := ["park_flume", "park_sinkhole", "park_crown"]
# It has no turned.bin: there all squares keep the one way.
const UNCUT := "park_crown"
const MOST := 600
const CLOSE := 0.01
const SIDE := ParkTerrain.SIDE
const CELLS := ParkTerrain.CELLS

var _t := T.new("ground_one_answer_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	for park: String in PARKS:
		await _one_surface(park)
	await _carved()
	await _without_the_file()
	_what_is_drawn()
	quit(_t.verdict())


func _built(park: String) -> Array:
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain = Terrain.new({"DEFS": [{"stage": 1, "world": 1, "map": park}]})
	terrain.build(holder)
	terrain.use(1)
	for k in 3:
		await physics_frame
	return [holder, terrain, terrain.park_ground(1)]


func _over(made: Array) -> void:
	made[0].queue_free()
	for k in 3:
		await process_frame
	Terrain.reset_for_tests()
	ParkTerrain.reset_for_tests()


# How far apart the two ways to split a square lie at its middle.
static func _apart(heights: PackedFloat32Array, cell: int) -> float:
	@warning_ignore("integer_division")
	var k := cell / CELLS * SIDE + cell % CELLS
	return absf(heights[k] + heights[k + SIDE + 1] - heights[k + 1] - heights[k + SIDE]) * 0.5


# The turned squares with the greatest difference, the worst first.
static func _worst_turned(ground) -> Array:
	var out := []
	for cell in ground.holes.size():
		if ground.holes[cell] == GroundSquares.TURNED:
			out.append([_apart(ground.heights, cell), cell])
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out.slice(0, MOST).map(func(row): return row[1])


# Two points of each square, one in each of its triangles however it is split.
static func _points(cells: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for cell: int in cells:
		@warning_ignore("integer_division")
		var at := Vector2(cell % CELLS, cell / CELLS) * ParkTerrain.STEP - Vector2.ONE * ParkTerrain.HALF
		out.append(at + Vector2(1.1, 0.8))
		out.append(at + Vector2(0.8, 1.3))
	return out


static func _said(ground, p: Vector2) -> float:
	return Terrain.grid_height(ground.heights, p.x, p.y, ground.holes, ground.under)


# How often the solid ground does not lie where grid_height() says.
func _wrong(terrain, ground, points: PackedVector2Array) -> int:
	var out := 0
	var space: PhysicsDirectSpaceState3D = ground.get_world_3d().direct_space_state
	var others: Array[RID] = []
	var rows: Node = terrain.park_rows(1)
	if rows != null:
		for body in rows.find_children("*", "CollisionObject3D", true, false):
			others.append(body.get_rid())
	for p in points:
		var y := _said(ground, p)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 1.0, p.y), Vector3(p.x, y - 3.0, p.y), 0xFFFFFFFF, others))
		out += int(hit.is_empty() or absf(hit.position.y - y) > CLOSE)
	return out


func _one_surface(park: String) -> void:
	var made: Array = await _built(park)
	var terrain = made[1]
	var ground = made[2]
	var cells := _worst_turned(ground)
	if park == UNCUT:
		_t.check(park + ": no square is split the other way", not ground.holes.has(GroundSquares.TURNED))
		cells = _bent(ground, 11)
	_t.check(park + ": squares to look at", cells.size() >= 100, str(cells.size()))
	var points := _points(cells)
	_t.eq(park + ": points where the solid ground is not where grid_height() says", _wrong(terrain, ground, points), 0)
	var squares: PackedByteArray = terrain.native_floor_parts(1).holes
	_t.eq("the crowds know a turned square by the same number", HordeSoa.TURNED_SQUARE, GroundSquares.TURNED)
	_t.eq(park + ": a library from before the turned squares is used where there are none", HordeSoa.knows_ground(RefCounted.new(), squares), park == UNCUT)
	var native = ClassDB.instantiate(&"HordeStepperNative") if ClassDB.class_exists(&"HordeStepperNative") else null
	var has_native: bool = native != null and native.has_method("height_at")
	if has_native:
		var parts: Dictionary = terrain.native_floor_parts(1)
		native.set_heightfield(parts.heights, parts.holes, parts.under, ParkTerrain.HALF, CELLS, SIDE, 1.0 / ParkTerrain.STEP)
	var all: PackedFloat64Array = terrain.heights(points)
	var apart := 0
	var horde := 0
	for k in points.size():
		var p := points[k]
		apart += int(absf(all[k] - terrain.height(p.x, p.y)) > 0.0001 or terrain.height(p.x, p.y) < _said(ground, p) - 0.0001)
		horde += int(has_native and absf(native.height_at(p.x, p.y) - _said(ground, p)) > 0.0001)
	_t.eq(park + ": points where height() and heights() differ", apart, 0)
	if has_native:
		_t.eq(park + ": points where the horde's library stands elsewhere", horde, 0)
	else:
		print("ground_one_answer_test: no library here that knows the turned squares")
	await _over(made)


func _carved() -> void:
	var made: Array = await _built("park_flume")
	var ground = made[2]
	var middle: Vector2 = _points(_worst_turned(ground).slice(0, 1))[0]
	var points := PackedVector2Array()
	for j in range(-7, 8):
		for i in range(-7, 8):
			points.append(middle + Vector2(i, j) * 1.3)
	# Rock and holes near by have their own height.
	points = PackedVector2Array(Array(points).filter(func(p): return _wrong(made[1], ground, PackedVector2Array([p])) == 0))
	_t.check("open ground round the place", points.size() > 150, str(points.size()))
	var was := _said(ground, middle)
	ground.carve_heights(middle, 8.0, 3.0)
	await physics_frame
	await physics_frame
	_t.check("the crater is there", was - _said(ground, middle) > 2.0, "%.2f m" % (was - _said(ground, middle)))
	_t.eq("points round a crater where the solid ground is not the carved one", _wrong(made[1], ground, points), 0)
	await _over(made)


# As if turned.bin were missing: every square is split the old way, for everybody.
func _without_the_file() -> void:
	GroundSquares.turns = false
	var made: Array = await _built("park_flume")
	var ground = made[2]
	_t.check("without the file no square is turned", not ground.holes.has(GroundSquares.TURNED))
	var cells := _bent(ground)
	_t.check("there are squares to look at", cells.size() > 50, str(cells.size()))
	_t.eq("points where the solid ground is not where grid_height() says", _wrong(made[1], ground, _points(cells)), 0)
	await _over(made)


# Squares where the two ways of splitting lie apart, all over the park.
func _bent(ground, step := 97) -> Array:
	return range(20000, 620000, step).filter(func(cell): return ground.holes[cell] == 0 and _apart(ground.heights, cell) > 0.05)


static func _heights_of(dir: String) -> PackedFloat32Array:
	return FileAccess.open_compressed(dir + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD).get_buffer(SIDE * SIDE * 4).to_float32_array()


# Every open square is drawn as it is solid: by the ground itself, or by the mesh that stands in for it.
func _what_is_drawn() -> void:
	for park: String in PARKS:
		var dir := "res://assets/park/" + park
		var heights := _heights_of(dir)
		var squares := GroundSquares.read(dir)
		var covered := ParkTerrain.covered_points(park)
		var own: DrawnSquares = DrawnSquares.of(heights, squares, covered)
		var off := 0
		var stands := 0
		for cell in squares.size():
			if own.mask[cell] != 0:
				stands += 1
				continue
			@warning_ignore("integer_division")
			var j := cell / CELLS
			var i := cell % CELLS
			if squares[cell] != GroundSquares.TURNED or _apart(heights, cell) <= DrawnSquares.SEEN_M:
				continue
			var k := j * SIDE + i
			off += int(covered[k] * covered[k + 1] * covered[k + SIDE] * covered[k + SIDE + 1] == 0)
		_t.eq(park + ": open squares drawn more than %.1f m off" % DrawnSquares.SEEN_M, off, 0)
		_t.eq(park + ": corners that stand in for the squares left out", own.corners.size(), stands * 6)
		var astray := 0
		for k in range(0, own.corners.size(), 3):
			var middle := (own.corners[k] + own.corners[k + 1] + own.corners[k + 2]) / 3.0
			astray += int(absf(Terrain.grid_height(heights, middle.x, middle.z, squares) - middle.y) > CLOSE)
			astray += int((own.corners[k + 1] - own.corners[k]).cross(own.corners[k + 2] - own.corners[k]).y >= 0.0)
		_t.eq(park + ": triangles off the solid ground or upside down", astray, 0)
