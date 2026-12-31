extends SceneTree
# smoke: solo timeout=600s

# Rivet's cuts search the faces of every convex shape they reach, and the search grows with the fourth
# power of the distinct corners. A few hundred run for hours and keep the game from quitting. So no
# convex shape in a park, an arena or a piece made later may hold more than MOST_CORNERS.
# With MOST_CORNERS below 145 the conveyor's spoil heap is red.

const Game := preload("res://src/game.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const Pump := preload("res://src/combat/warden_flume.gd")
const DigScenery := preload("res://src/presentation/dig_scenery.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const ShapeBounds := preload("res://src/core/shape_bounds.gd")
const MOST_CORNERS := 150
const ARENA_STAGES := [2, 4, 6]

var _game
var _seen := {}
var _most := 0
var _largest := PackedVector3Array()
var _where := ""
var _flat: Array[String] = []
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage in range(1, 7):
		await _enter(stage)
		_scan(_game, "park %d" % stage)
		if stage in ARENA_STAGES:
			var before := _seen.size()
			_game.flow.enter_boss(Vector3.ZERO)
			for i in 180:
				await physics_frame
			_scan(_game, "arena %d" % stage)
			print("arena %d: %d new shapes, state %s" % [stage, _seen.size() - before, _game.flow.state_name()])
	_later_pieces()
	_report("no convex shape is too large for the face search", _most > 0 and _most <= MOST_CORNERS,
		"%d shapes, largest %d corners (%s), limit %d" % [_seen.size(), _most, _where, MOST_CORNERS])
	var faces: Array = SectorCarver.convex_faces_uncached(_largest)
	_report("the largest one's search ends", not faces.is_empty(), "%d faces" % faces.size())
	print("flat shapes: %s" % (", ".join(_flat) if not _flat.is_empty() else "none"))
	print("convex_shape_size_test: %s" % ("PASS" if _failures == 0 else "FAIL"))
	quit(1 if _failures > 0 else 0)


func _enter(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = _game.ctx.terrain
	for i in 3600:
		await process_frame
		if terrain.rows_ready(stage) and terrain.is_ready(stage):
			break
	_report("park %d loaded" % stage, terrain.is_ready(stage), "")
	for i in 90:
		await physics_frame


# Shapes that are only made once a fight or a set piece begins.
func _later_pieces() -> void:
	var winch := Winch.new()
	winch.build(StandardMaterial3D.new())
	_scan(winch, "winch")
	winch.free()
	for kind in ["basalt_cliff_a", "basalt_cliff_b", "basalt_stand_a"]:
		var piece := DigScenery.basalt_cliff_piece(kind, 1.0)
		_scan(piece, kind)
		piece.free()
	var skirt := PackedVector3Array()
	for ring in Pump.SKIRT_RINGS:
		for i in 24:
			skirt.append(Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * ring.x + Vector3.UP * ring.y)
	_note(skirt, "Flume pump skirt")


func _scan(top: Node, place: String) -> void:
	var bodies := top.find_children("*", "CollisionObject3D", true, false)
	if top is CollisionObject3D:
		bodies.append(top)
	for body: CollisionObject3D in bodies:
		# Only the camera meets such a hull: no cut searches its faces.
		if body.collision_layer == ChaseCamera.HULL_BIT:
			continue
		for id in body.get_shape_owners():
			for i in body.shape_owner_get_shape_count(id):
				# A closed mesh brings its faces along, and no cut searches them.
				var corners := ShapeBounds.corners_to_search(body.shape_owner_get_shape(id, i))
				if not corners.is_empty():
					_note(corners, "%s %s" % [place, body.name])


func _note(points: PackedVector3Array, place: String) -> void:
	var once := {}
	for point in points:
		once[point] = true
	var corners := PackedVector3Array(once.keys())
	var key := hash(corners)
	if _seen.has(key):
		return
	_seen[key] = true
	if corners.size() > _most:
		_most = corners.size()
		_largest = points
		_where = place
	if _is_flat(corners):
		_flat.append("%s (%d corners)" % [place, corners.size()])


static func _is_flat(corners: PackedVector3Array) -> bool:
	var first := corners[0]
	var along := Vector3.ZERO
	var normal := Vector3.ZERO
	for corner in corners:
		var step := corner - first
		if along.length_squared() < step.length_squared():
			along = step
	for corner in corners:
		var across := along.cross(corner - first)
		if normal.length_squared() < across.length_squared():
			normal = across
	normal = normal.normalized()
	for corner in corners:
		if absf(normal.dot(corner - first)) > 0.001:
			return false
	return true


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])
