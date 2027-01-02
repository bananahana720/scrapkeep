extends RefCounted

const EventGround := preload("res://src/world/events/event_ground.gd")

const Palette := preload("res://src/core/palette.gd")
const PylonBite := preload("res://src/world/pylon_bite.gd")
const Spillway := preload("res://src/world/map_spillway.gd")
const Gorge := preload("res://src/world/map_gorge.gd")
const Reach := preload("res://src/world/map_reach.gd")
const Dig := preload("res://src/world/map_dig.gd")
const Highdraft := preload("res://src/world/map_highdraft.gd")
const DigDeep := preload("res://src/world/map_dig_deep.gd")
const HighdraftCrown := preload("res://src/world/map_highdraft_crown.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const Scatter := preload("res://src/world/scatter.gd")
const Flora := preload("res://src/world/flora.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const PerchPoints := preload("res://src/world/perch_points.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BackPlaces := preload("res://src/world/back_places.gd")
const SafeGround := preload("res://src/world/safe_ground.gd")

const FREE_RUN_STEPS := 4
const FREE_RUN_STEP_M := 2.5
const FREE_RUN_SLOPE := 0.5
const FREE_RUN_LIFT_M := 1.6
const PARK_FILES := ["res://src/world/park/%s.json", "res://assets/park/%s_stage1.json"]
const MAPS := {"spillway": Spillway, "gorge": Gorge, "reach": Reach, "dig": Dig, "highdraft": Highdraft, "dig_deep": DigDeep, "highdraft_crown": HighdraftCrown}


const HALF := 200.0
const STEP := 2.0
const CELLS := int(2.0 * HALF / STEP)
const SIDE := CELLS + 1
const PARK_CELLS := ParkTerrain.CELLS
const PARK_HALF := ParkTerrain.HALF
const PARK_SIDE := ParkTerrain.SIDE
const INV_STEP := 1.0 / STEP
# More than a far machine's longest step (0.7 s at 4.5 m/s), its own width and the ground it looks at ahead.
const FIRM_KEEP_M := 8.0
const PYLON_FACE := PylonBite.FACE
const PARK_DEPTH := 5000.0

var maps: Array = []
var stage := 1
var flood
# Water that stands in the park itself, each with water_surface(point), -INF where it is dry.
var _waters: Array = []
var environment: Environment
var overlays: Array[String] = []
var _firm := {}
var _firm_of := Vector3i(-1, -1, -1)
var _firm_least := 0.0

var range_errors := {}
var error_sink: Callable

class StageRoot extends Node3D:
	var parked := false

	func park(value: bool) -> void:
		if value == parked:
			return
		parked = value
		if parked:
			hide()
		else:
			show()
		position = Vector3.DOWN * PARK_DEPTH if parked else Vector3.ZERO
		if is_inside_tree():
			watch_additions(parked)
		for body: CollisionObject3D in find_children("*", "CollisionObject3D", true, false):
			_set_collision(body)

	func _enter_tree() -> void:
		if parked:
			watch_additions(true)

	func _exit_tree() -> void:
		watch_additions(false)

	# Tiles and props arrive over several frames after the root is parked.
	func watch_additions(active: bool) -> void:
		var added := get_tree().node_added
		if active and not added.is_connected(_on_added):
			added.connect(_on_added)
		elif not active and added.is_connected(_on_added):
			added.disconnect(_on_added)

	func _on_added(node: Node) -> void:
		if node is CollisionObject3D and is_ancestor_of(node):
			_set_collision(node)

	func _set_collision(body: CollisionObject3D) -> void:
		if parked:
			if not body.has_meta("_park_col"):
				body.set_meta("_park_col", [body.collision_layer, body.collision_mask])
			body.collision_layer = 0
			body.collision_mask = 0
		elif body.has_meta("_park_col"):
			var saved: Array = body.get_meta("_park_col")
			body.collision_layer = int(saved[0])
			body.collision_mask = int(saved[1])
			body.remove_meta("_park_col")


var _roots: Array[StageRoot] = []
var _veiled := false
var _heights: Array[PackedFloat32Array] = []
var _worlds: Array[int] = []
var _parent: Node3D
var _used_frame := -1000
var _changed_frame := -1000
var _stage_rev := 0
var _safe
var _arena := false
var _is_park: Array[bool] = []
var _grounds: Array = []
var _holes: Array[PackedByteArray] = []
var _under: Array[PackedFloat32Array] = []
var _cave_roofs := {}
var _placement_holes := {}
# The closed tubes of each park stage that carry rock on their back: [course, half width of the rock,
# the rectangle that holds it].
var _tubes := {}

# Bind the current surface once. Distant movement and telegraphs read it every tick.
var _sample_stage := 0
var _sample_grid := PackedFloat32Array()
var _sample_holes := PackedByteArray()
var _sample_under := PackedFloat32Array()
var _sample_roofs := false
var _sample_roof_areas: Array[Rect2] = []
var _sample_tubes: Array = []
# Blocks that stand on the current stage and are ground until they go: id -> [Rect2, top y].
var _lids := {}
var _render: Array[Node3D] = []
var _render_owner: Array[int] = []
var last_use_usec := 0
const SWAP_METER_FRAMES := 120
var publish: Callable
var _threaded: Array[bool] = []
var _perches := {}
var _plants := {}		# stage index -> its Flora
var _perch_ahead := {}
var _perch_patch := {}

signal stage_freed(index: int)
signal stage_built(index: int)
signal surface_changed

var _threaded_first := false


func _init(table = StageDefs) -> void:
	var parks := _read_parks_together(table)
	for row in table.DEFS:
		var id := String(row["map"])
		if row.has("map_script"):
			maps.append(row["map_script"].new())
		else:
			maps.append(parks.get(id) if parks.has(id) else map_named(id, int(row["stage"])))
		parks.erase(id)
		_is_park.append(maps[-1] is ParkMap)
		_worlds.append(int(row.get("world", 1)))
		_roots.append(null)
		_heights.append(PackedFloat32Array())
		_grounds.append(null)
		_holes.append(PackedByteArray())
		_under.append(PackedFloat32Array())
		_threaded.append(false)


static func _read_parks_together(table) -> Dictionary:
	var paths := {}
	for row in table.DEFS:
		var id := String(row["map"])
		if not id.begins_with("park_") or paths.has(id):
			continue
		for pattern: String in PARK_FILES:
			if FileAccess.file_exists(pattern % id):
				paths[id] = pattern % id
				break
	ParkSchema._registry()
	ParkRecipes.origin("")
	if paths.size() < 2:
		return {}
	var ids: Array = paths.keys()
	var read := []
	read.resize(ids.size())
	# Godot 4.7.2 caches untyped operators lazily without locking; warm ParkMap once before WorkerThreadPool reads it.
	read[0] = ParkMap.new(paths[ids[0]])
	var task := WorkerThreadPool.add_group_task(func(n: int): read[n + 1] = ParkMap.new(paths[ids[n + 1]]), ids.size() - 1, -1, true, "park files")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var parks := {}
	for n in ids.size():
		if is_instance_valid(read[n]) and read[n].ok:
			parks[ids[n]] = read[n]
	return parks


static func map_named(id: String, stage_number: int) -> RefCounted:
	if id.begins_with("park_"):
		return _park_map(id, stage_number)
	assert(MAPS.has(id), "terrain: stage %s names an unknown map '%s'" % [stage_number, id])
	return MAPS[id].new()


static func _park_map(id: String, stage_number: int) -> RefCounted:
	for pattern: String in PARK_FILES:
		var path: String = pattern % id
		if FileAccess.file_exists(path):
			var park = ParkMap.new(path)
			assert(park.ok, "terrain: %s fails the park schema: %s" % [path, str(park.errors)])
			return park
	var old: String = StageDefs.DEFS[clampi(stage_number, 1, StageDefs.COUNT) - 1]["map"]
	return map_named(old, stage_number)


func return_courses() -> Array:
	var courses := []
	for row in map().contraptions:
		if row.kind == WaterTube.KIND and row.has("return_m"):
			courses.append(WaterTube.Course.new(row))
	return courses


func map() -> RefCounted:
	return maps[stage - 1]


func world() -> int:
	return _worlds[_index(stage)]


func map_for(index: int) -> RefCounted:
	return maps[_index(index)]


func build(parent: Node3D, threaded_first := false, staged := false) -> void:
	_parent = parent
	_threaded_first = threaded_first
	_build_sky(parent)
	_pad_rows()
	if _is_park.has(true) and parent.is_inside_tree():
		var next_park := _is_park.find(true, stage)
		for n in mini(2, _is_park.count(true)):
			if staged:
				await parent.get_tree().process_frame
			var floor_id := String(maps[0].title) if n == 0 and _is_park[0] else ""
			var ahead := String(maps[next_park].title) if n == 1 and next_park >= 0 else ""
			_render.append(ParkTerrain.make_render(parent, "ParkRender%d" % (n + 1), floor_id, ahead))
			_render_owner.append(-1)
	if staged:
		await parent.get_tree().process_frame
	for i in maps.size():
		if _worlds[i] == _worlds[0] and (not _is_park[i] or i == 0):
			if _is_park[i] and threaded_first and worker_builds():
				_build_park_stage(i, true)
			else:
				_build_stage(i)
	if staged:
		await parent.get_tree().process_frame
	_prewarm_next_park()


func _prewarm_next_park() -> void:
	var free_slot := _render_owner.find(-1)
	if free_slot < 0:
		return
	for i in range(stage, maps.size()):
		if _is_park[i]:
			ParkTerrain.prewarm_render(_render[free_slot], String(maps[i].title))
			return


# Paints the free ground for the park that comes next. That stops the game for a tenth of a second and more, so it is done
# on the way into this park, under its cover, and not when the next one begins: that is as the Warden wakes.
func dress_ahead() -> void:
	var slot := _render_owner.find(-1)
	if slot < 0 or stage >= maps.size() or not _is_park[stage] or _roots[stage] != null:
		return
	var id := String(maps[stage].title)
	_render[slot] = ParkTerrain.rested(_render[slot], id)
	ParkTerrain.dress_ahead(_render[slot], id)


func is_built(index: int) -> bool:
	return is_ready(index)


func is_ready(index: int) -> bool:
	var i := _index(index)
	return _roots[i] != null and (not _is_park[i] or _grounds[i].is_ready())


func built_threaded(index: int) -> bool:
	return _threaded[_index(index)]


func park_ground(index: int) -> Node3D:
	return _grounds[_index(index)]


func prepare(index: int) -> void:
	var i := _index(index)
	if not _is_park[i] or _roots[i] != null or _parent == null:
		return
	_build_park_stage(i, worker_builds())


# A run is over and only its last picture still stands. The first park is built behind it, in the place of
# the park that would have come next.
func prepare_new_run() -> void:
	if not _is_park[0] or _roots[0] != null or _parent == null or not worker_builds():
		return
	for i in _roots.size():
		if _roots[i] != null and _is_park[i] and i != stage - 1:
			free_stage(i + 1)
	prepare(1)
	_grounds[0].build_while_held()


# On its way in the background. Whoever enters it now waits for the rest with the game frozen.
func under_way(index: int) -> bool:
	return _roots[_index(index)] != null and not is_ready(index)


static func worker_builds() -> bool:
	return threaded_in_bot_runs or not SimClock.ticks


static var threaded_in_bot_runs := false
# A stage reuses its sampled hills, with independent resources for each world.
static var _ground_templates := {}
var _owner_key := ""


static func reset_for_tests() -> void:
	threaded_in_bot_runs = false
	_ground_templates.clear()


func _build_stage(i: int) -> void:
	if _is_park[i]:
		_build_park_stage(i, false)
		return
	var m = maps[i]
	var holder := StageRoot.new()
	holder.name = _hold_name(i)
	var heights := _build_ground(holder, m)
	m.build_props(holder, _ground_at.bind(heights))
	_build_scatter(holder, m, heights)
	_roots[i] = holder
	_heights[i] = heights
	_parent.add_child(holder)
	holder.park(_arena or i != stage - 1)
	holder.process_mode = Node.PROCESS_MODE_DISABLED if _arena else Node.PROCESS_MODE_INHERIT


func _hold_name(i: int) -> String:
	var stage_name := "Stage%d" % (i + 1)
	var old := _parent.get_node_or_null(NodePath(stage_name)) if _parent != null else null
	if old != null and old.get_node_or_null("Reaper") != null:
		Reaper.yield_name(old)
	return stage_name


func _build_park_stage(i: int, threaded: bool) -> void:
	var m = maps[i]
	var holder := StageRoot.new()
	holder.name = _hold_name(i)
	_roots[i] = holder
	_parent.add_child(holder)
	holder.park(_arena or i != stage - 1)
	var ground := ParkTerrain.new()
	_grounds[i] = ground
	_threaded[i] = threaded
	holder.add_child(ground)
	ground.built.connect(_on_park_built.bind(i), CONNECT_ONE_SHOT)
	var slot := _render_owner.find(-1)
	if slot >= 0:
		_render_owner[slot] = i
		_render[slot] = ParkTerrain.rested(_render[slot], String(m.title))
	ground.start(String(m.title), m, threaded, _render[slot] if slot >= 0 else null)
	_show_render()
	holder.process_mode = Node.PROCESS_MODE_DISABLED if _arena else Node.PROCESS_MODE_INHERIT


func _on_park_built(i: int) -> void:
	var ground = _grounds[i]
	_heights[i] = ground.heights
	_holes[i] = ground.holes
	_under[i] = ground.under.duplicate()
	_placement_holes[i] = _holes[i].duplicate()
	_cave_roofs[i] = {}
	_tubes[i] = maps[i].park.contraption_rows.filter(func(row): return row.kind == WaterTube.KIND and float(row.roof) > 0.0) \
		.map(func(row): return _tube_rock(row))
	for row in maps[i].park.event_rows:
		if row.kind != "cave_in":
			continue
		var sites: Array = maps[i].park.park_rows.filter(func(site): return site.id == row.site and bool(site.hole))
		if sites.is_empty():
			continue
		var roof := EventGround.cave_roof(_heights[i], _holes[i], sites[0], _roots[i], ParkTerrain.loose_ground_material(String(maps[i].park.map)),
				float(row.effect.depth_m))
		roof.body.name = "CaveRoof_" + row.id
		_cave_roofs[i][row.id] = roof
		for cell: Vector2i in roof.baseline.cells:
			var i_cell := cell.x + int(ParkTerrain.HALF / ParkTerrain.STEP)
			var j_cell := cell.y + int(ParkTerrain.HALF / ParkTerrain.STEP)
			var k := j_cell * ParkTerrain.CELLS + i_cell
			var floor_y := INF
			for face in roof.baseline.cells[cell]:
				for vertex in range(face, face + 3):
					floor_y = minf(floor_y, roof.baseline.vertices[vertex].y - float(row.effect.depth_m))
			_under[i][k] = floor_y
			_placement_holes[i][k] = 0
	maps[i].build_props(_roots[i], ground_callable(i + 1))
	if maps[i] is ParkMap:
		ParkRecipes.build_placed(_roots[i], maps[i].park, _park_floor_at.bind(_heights[i], _placement_holes[i], _under[i]), publish, _threaded[i], maps[i].line_within)
	Scatter.build_chunked(_roots[i], maps[i], ground_callable(i + 1), worker_builds())
	_plants[i] = Flora.build(_roots[i], Flora.stands_for(maps[i]), ground_callable(i + 1), maps[i].sky_below(), _threaded[i])
	_perch_read_ahead(i)
	# Whoever hears of a new park may count on all of it, the rock too.
	if ground.is_ready():
		_tell_built(i)
	else:
		# By then the park can be gone, or another one stand in its place.
		ground.rock_hung.connect(func() -> void:
			if _grounds[i] == ground:
				_tell_built(i), CONNECT_ONE_SHOT)


func _tell_built(i: int) -> void:
	_show_render()
	stage_built.emit(i + 1)


func finish_scatter(index: int) -> void:
	var scatter := geometry_root(index).get_node_or_null("GroundScatter") as Scatter.Chunked
	if scatter != null:
		scatter.finish()


func park_rows(index: int) -> Node:
	var root: Node3D = _roots[_index(index)]
	return root.get_node_or_null("ParkRows") if root != null else null


func rows_ready(index: int) -> bool:
	var rows := park_rows(index)
	return not _is_park[_index(index)] or (rows != null and rows.is_ready())


func _ensure(index: int) -> int:
	var i := _index(index)
	if _roots[i] == null:
		assert(_parent != null, "terrain: build() has not run")
		if _is_park[i]:
			_build_stage(i)
		else:
			for j in maps.size():
				if _worlds[j] == _worlds[i] and _roots[j] == null and not _is_park[j]:
					_build_stage(j)
	# Whoever asks for a height needs the ground, not the rock on it. The park's own parts ask while the rock still comes.
	elif _is_park[i] and not _grounds[i].stands():
		if i == 0 and _threaded_first:
			_threaded[i] = false
		_grounds[i].finish()
	return i


func use(index: int) -> void:
	var started := Time.get_ticks_usec()
	_used_frame = Engine.get_physics_frames()
	var target := _index(index)
	for i in _roots.size():
		if _roots[i] != null and _is_park[i] and i != target and i != target + 1:
			free_stage(i + 1)
	_ensure(target + 1)
	if _is_park[target]:
		# Shown from now on, so its rock has to hang too.
		_grounds[target].finish()
		var plants: Flora = _plants.get(target)
		if is_instance_valid(plants):
			plants.finish()
	stage = target + 1
	_arena = false
	_stage_rev += 1
	_safe = null
	var m = map()
	overlays.clear()
	if "start_overlays" in m:
		overlays.append_array(m.start_overlays)
	for i in _roots.size():
		if _roots[i] == null:
			continue
		_roots[i].park(i != stage - 1)
		_roots[i].process_mode = Node.PROCESS_MODE_INHERIT
	veil(_veiled)
	if _is_park[stage - 1]:
		_grounds[stage - 1].meter(SWAP_METER_FRAMES)
	last_use_usec = Time.get_ticks_usec() - started


# Leaves the stage where it is, solid and loading, and only stops drawing it: Camp has land of its own.
func veil(on: bool) -> void:
	_veiled = on
	_show_render()
	for i in _roots.size():
		if _roots[i] != null:
			_roots[i].visible = not _roots[i].parked and not on


func _show_render() -> void:
	for n in _render.size():
		_render[n].visible = not _arena and not _veiled and _render_owner[n] == stage - 1 and is_ready(stage)


# A park nobody plays goes. Whoever asks for it again gets a new one.
func free_stage(index: int) -> void:
	var i := _index(index)
	if _sample_stage == i + 1:
		_sample_stage = 0
		_sample_grid = PackedFloat32Array()
		_sample_holes = PackedByteArray()
		_sample_under = PackedFloat32Array()
	var slot := _render_owner.find(i)
	if slot >= 0:
		_render_owner[slot] = -1
		ParkTerrain.clear_render(_render[slot])
	if _grounds[i] != null:
		_grounds[i].stop_build()
	if worker_builds():
		Reaper.take(_roots[i])
	else:
		_roots[i].queue_free()
	_roots[i] = null
	_grounds[i] = null
	_cave_roofs.erase(i)
	_tubes.erase(i)
	_perches.erase(i)
	_take_perch_ahead(i)
	_take_perch_patch(i)
	_placement_holes.erase(i)
	_heights[i] = PackedFloat32Array()
	_holes[i] = PackedByteArray()
	_under[i] = PackedFloat32Array()
	_stage_rev += 1
	stage_freed.emit(i + 1)


func stage_revision() -> int:
	return _stage_rev


func is_parked_root(node: Node) -> bool:
	return node is StageRoot and (_arena or node != _roots[stage - 1])


func is_parked(node: Node) -> bool:
	while node != null and node != _parent:
		if node is StageRoot:
			return _arena or node != _roots[stage - 1]
		node = node.get_parent()
	return false


func park_all() -> void:
	_arena = true
	_stage_rev += 1
	for root in _roots:
		if root == null:
			continue
		root.park(true)
		root.process_mode = Node.PROCESS_MODE_DISABLED
	_show_render()


class Reaper extends Node:
	const BUDGET_USEC := 3000

	static func take(root: Node3D) -> void:
		if root is StageRoot:
			root.park(true)
			if root.is_inside_tree():
				root.watch_additions(false)
		if root.visible:
			root.hide()
		root.process_mode = Node.PROCESS_MODE_DISABLED
		var reaper := Reaper.new()
		reaper.name = "Reaper"
		reaper.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child(reaper)
		root.move_child(reaper, 0)

	func _process(_delta: float) -> void:
		var root := get_parent()
		var deadline := Time.get_ticks_usec() + BUDGET_USEC
		yield_name(root)
		while Time.get_ticks_usec() < deadline:
			if root.get_child_count() <= 1:
				set_process(false)
				root.queue_free()
				return
			var node: Node = root.get_child(root.get_child_count() - 1)
			while node.get_child_count() > 0 and not node is CollisionObject3D:
				node = node.get_child(node.get_child_count() - 1)
			# Godot locks scripted nodes with pending calls against synchronous free(); detach and queue_free them.
			if node.get_script() != null:
				node.get_parent().remove_child(node)
				node.queue_free()
			else:
				node.free()

	static func yield_name(root: Node) -> void:
		if not String(root.name).begins_with("Freed"):
			root.name = "Freed%s" % root.name


# Whether a stage's root is on its way out, so that nothing more belongs under it.
static func is_leaving(root: Node) -> bool:
	return not root.is_inside_tree() or root.is_queued_for_deletion() or root.has_node("Reaper")


func geometry_root(index: int) -> Node3D:
	return _roots[_ensure(index)]


## While a lid lies on `area`, everything that asks for the ground there gets at least `top`. -INF takes it off.
func set_lid(id: String, area: Rect2, top: float) -> void:
	if top == -INF:
		_lids.erase(id)
	else:
		_lids[id] = [area, top]


func _on_lids(x: float, z: float, ground: float) -> float:
	for lid: Array in _lids.values():
		if (lid[0] as Rect2).has_point(Vector2(x, z)):
			ground = maxf(ground, lid[1])
	return ground


# The plants of a stage give way to a rolling ball; returns where something broke.
func roll_through_plants(index: int, centre: Vector3, radius: float, velocity: Vector3) -> Array[Vector3]:
	var broken: Array[Vector3] = []
	var root := _roots[index - 1] if index >= 1 and index <= _roots.size() else null
	if not is_instance_valid(root):
		return broken
	# The park's own holder, and any a recipe has perched under this stage.
	for plants: Node3D in root.get_tree().get_nodes_in_group(Flora.GROUP):
		if root.is_ancestor_of(plants):
			broken.append_array(plants.roll_through(centre, radius, velocity))
	return broken


func height(x: float, z: float) -> float:
	var h := _on_lids(x, z, _under_rock(x, z, floor_height(x, z)))
	if overlays.is_empty():
		return h
	var ground := h
	var m = maps[_sample_stage - 1]
	for id in overlays:
		h = maxf(h, m.overlay_height(id, x, z, ground))
	return h


## `height` of a built stage as it is before anything lies on its ground, for threads: it reads copies of its own.
## Nothing where the stage does not stand yet, or where a roof or a cover makes the height more than that.
func still_height(index: int) -> Callable:
	var i := index - 1
	if not is_built(index) or _heights[i].is_empty() or not _cave_roofs.get(i, {}).is_empty() \
			or not (maps[i].get("start_overlays") if "start_overlays" in maps[i] else []).is_empty():
		return Callable()
	var open := _open_grid.bind(_heights[i], _holes[i] if GroundSquares.any_special(_holes[i]) else PackedByteArray(), _under[i])
	var tubes: Array = _tubes.get(i, [])
	return func(x: float, z: float) -> float:
		var ground: float = open.call(x, z)
		for tube in tubes:
			if tube[2].has_point(Vector2(x, z)):
				ground = maxf(ground, tube[0].cover(x, z, tube[1], open))
		return ground


static func _open_grid(x: float, z: float, grid: PackedFloat32Array, holes: PackedByteArray, under: PackedFloat32Array) -> float:
	return grid_height(grid, x, z, holes, under)


# The rock over a closed tube is ground to anything set down there. The hollow cut for the tube
# lies under it, and nothing that lands in that could ever get out.
func _under_rock(x: float, z: float, ground: float) -> float:
	for tube in _sample_tubes:
		if tube[2].has_point(Vector2(x, z)):
			ground = maxf(ground, tube[0].cover(x, z, tube[1], _open_floor))
	return ground


static func _tube_rock(row: Dictionary) -> Array:
	var course := WaterTube.Course.new(row)
	return [course, float(row.roof), course.bounds()]


func _open_floor(x: float, z: float) -> float:
	return grid_height(_sample_grid, x, z, _sample_holes, _sample_under)


# The ground under a body where it is now: in a closed tube that is the tube's own wall.
func ground_below(point: Vector3) -> float:
	var h := height(point.x, point.z)
	for tube in _sample_tubes:
		if tube[0].contains(point):
			return tube[0].bed(point)
		if tube[0].under_lip(point):
			return _open_floor(point.x, point.z)
	return h


func has_tubes() -> bool:
	if _sample_stage != stage or _sample_grid.is_empty():
		_bind_samples()
	return not _sample_tubes.is_empty()


func in_tube(point: Vector3) -> bool:
	if not has_tubes():
		return false
	for tube: Array in _sample_tubes:
		if tube[0].holds(point):
			return true
	return false


# Whether a square of `size` metres, and all within FIRM_KEEP_M of it, is plain ground no lower than `least`: no hole, no
# tube, no roof that can come down, nothing laid over it. There a machine's whole step needs the ground's height alone.
func firm_square(cx: int, cz: int, size: float, least: float) -> bool:
	if not overlays.is_empty():
		return false
	if _sample_stage != stage or _sample_grid.is_empty():
		_bind_samples()
	if _firm_of != firm_key() or _firm_least != least:
		_firm.clear()
		_firm_of = firm_key()
		_firm_least = least
	var key := Vector2i(cx, cz)
	var known: Variant = _firm.get(key)
	if known != null:
		return known
	var firm := _is_firm(Rect2(cx * size, cz * size, size, size).grow(FIRM_KEEP_M), least)
	_firm[key] = firm
	return firm


# Changes with everything firm_square() looks at.
func firm_key() -> Vector3i:
	return Vector3i(stage, _stage_rev, overlays.size())


func _is_firm(area: Rect2, least: float) -> bool:
	for tube: Array in _sample_tubes:
		var over: Rect2 = tube[2]
		if over.intersects(area, true):
			return false
	for roof: Rect2 in _sample_roof_areas:
		if roof.intersects(area, true):
			return false
	var is_park := _sample_grid.size() == PARK_SIDE * PARK_SIDE
	var half := PARK_HALF if is_park else HALF
	var cells := PARK_CELLS if is_park else CELLS
	var side := PARK_SIDE if is_park else SIDE
	var from := Vector2i(((area.position + Vector2(half, half)) * INV_STEP).floor())
	var to := Vector2i(((area.end + Vector2(half, half)) * INV_STEP).ceil())
	if from.x < 0 or from.y < 0 or to.x > cells or to.y > cells:
		return false
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			if _sample_grid[z * side + x] < least:
				return false
			if x < cells and z < cells and not _sample_holes.is_empty() and _sample_holes[z * cells + x] == GroundSquares.HOLE:
				return false
	return true


func heights(points: PackedVector2Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(points.size())
	if points.is_empty():
		return out
	if _sample_stage != stage or _sample_grid.is_empty():
		_bind_samples()
	var m = null
	var ids: Array[String] = []
	var bounds := Rect2(points[0], Vector2.ZERO)
	if _sample_roofs or not overlays.is_empty():
		for p in points:
			bounds = bounds.expand(p)
	if not overlays.is_empty():
		m = map()
		for id in overlays:
			if m is EventGround.OverlayMap and m.profiles.has(id):
				var site: Dictionary = m.profiles[id].site
				var centre := ParkMap._v2(site.at)
				var nearest := centre.clamp(bounds.position, bounds.end)
				if centre.distance_to(nearest) > ParkMap.footprint_half_extents(site).length() + 0.01:
					continue
			ids.append(id)
	var has_ids := not ids.is_empty()
	var tube_ground := Rect2()
	for tube in _sample_tubes:
		tube_ground = tube[2] if tube_ground.size == Vector2.ZERO else tube_ground.merge(tube[2])
	if not _sample_roofs or not _near_roof(bounds):
		var half := HALF
		var cells := CELLS
		var side := SIDE
		if _sample_grid.size() == PARK_SIDE * PARK_SIDE:
			half = PARK_HALF
			cells = PARK_CELLS
			side = PARK_SIDE
		var max_cell := cells - 0.001
		var has_holes := not _sample_holes.is_empty()
		for k in points.size():
			var p := points[k]
			var gx := clampf((p.x + half) * INV_STEP, 0.0, max_cell)
			var gz := clampf((p.y + half) * INV_STEP, 0.0, max_cell)
			var gi := int(gx)
			var gj := int(gz)
			var ground: float
			var what := _sample_holes[gj * cells + gi] if has_holes else 0
			if what == GroundSquares.HOLE:
				ground = _sample_under[gj * cells + gi]
			else:
				var fx := gx - gi
				var fz := gz - gj
				var base := gj * side + gi
				var a := _sample_grid[base]
				var b := _sample_grid[base + 1]
				var c := _sample_grid[base + side]
				var d := _sample_grid[base + side + 1]
				ground = GroundSquares.height(a, b, c, d, fx, fz, what == GroundSquares.TURNED)
			var h := _under_rock(p.x, p.y, ground) if tube_ground.has_point(p) else ground
			if not _lids.is_empty():
				h = _on_lids(p.x, p.y, h)
			if has_ids:
				for id in ids:
					h = maxf(h, m.overlay_height(id, p.x, p.y, ground))
			out[k] = h
		return out
	for k in points.size():
		var p := points[k]
		var ground := floor_height(p.x, p.y)
		var h := _on_lids(p.x, p.y, _under_rock(p.x, p.y, ground) if tube_ground.has_point(p) else ground)
		if has_ids:
			for id in ids:
				h = maxf(h, m.overlay_height(id, p.x, p.y, ground))
		out[k] = h
	return out


# Whether the roof of a cave can lie in `area`. Everywhere else the ground is the park's own grid.
func _near_roof(area: Rect2) -> bool:
	for roof in _sample_roof_areas:
		if roof.intersects(area, true):
			return true
	return false


func _bind_samples() -> void:
	var i := stage - 1
	if i < 0 or i >= _heights.size() or i >= _holes.size() or _heights[i].is_empty():
		i = _ensure(stage)
	_sample_stage = i + 1
	_sample_grid = _heights[i]
	_sample_holes = _holes[i] if GroundSquares.any_special(_holes[i]) else PackedByteArray()
	_sample_under = _under[i]
	var roofs: Dictionary = _cave_roofs.get(i, {})
	_sample_roofs = not roofs.is_empty()
	_sample_roof_areas.clear()
	for roof in roofs.values():
		var area := Rect2()
		for cell: Vector2i in roof.baseline.cells:
			var own := Rect2(Vector2(cell) * STEP, Vector2(STEP, STEP))
			area = own if area.size == Vector2.ZERO else area.merge(own)
		_sample_roof_areas.append(area.grow(STEP))
	_sample_tubes = _tubes.get(i, [])


func floor_height(x: float, z: float) -> float:
	if _sample_stage != stage or _sample_grid.is_empty():
		_bind_samples()
	if _sample_roofs and _near_roof(Rect2(x, z, 0.0, 0.0)):
		return _floor(_sample_stage - 1, x, z)
	return grid_height(_sample_grid, x, z, _sample_holes, _sample_under)


func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
	return Vector3(x, height(x, z) + clearance, z)


const LOOT_STEP_M := 4.0
const LOOT_REACH_M := 40.0
const LOOT_WIDE_M := 240.0
const LOOT_CLIMB_M := 3.0


# Where the loot of something that broke at `at` comes to rest. Over ground that is `at` itself. Over open sky it is a
# place a player at `ball` can roll to: near the edge of the deck the ball is on, or else on the deck nearest to `at`.
func loot_point(at: Vector3, ball: Vector3) -> Vector3:
	var sky: float = map().sky_below() if stage > 0 else -INF
	if height(at.x, at.z) >= sky:
		return at
	var here := Vector2(ball.x, ball.z)
	var level := height(here.x, here.y)
	if level >= sky:
		var way := (Vector2(at.x, at.z) - here).limit_length(LOOT_REACH_M)
		var spot := here
		for k in int(way.length() / LOOT_STEP_M):
			var next := here + way.normalized() * LOOT_STEP_M * (k + 1)
			var h := height(next.x, next.y)
			if absf(h - level) > LOOT_CLIMB_M:
				break
			spot = here + way.normalized() * LOOT_STEP_M * k
			level = h
		return Vector3(spot.x, height(spot.x, spot.y), spot.y)
	var reach := LOOT_STEP_M
	while reach <= LOOT_WIDE_M:
		var inside := reach + LOOT_STEP_M * 2.0
		for k in SURFACE_RING:
			var way := Vector2.from_angle(TAU * k / SURFACE_RING)
			var edge := Vector2(at.x, at.z) + way * reach
			var spot := Vector2(at.x, at.z) + way * inside
			if height(edge.x, edge.y) >= sky and absf(height(spot.x, spot.y) - height(edge.x, edge.y)) <= LOOT_CLIMB_M:
				return Vector3(spot.x, height(spot.x, spot.y), spot.y)
		reach += LOOT_STEP_M
	return ball


const SURFACE_REACH_M := 40.0
const SURFACE_BELOW_M := 0.05
const SURFACE_SKIPS := 8
const SETTLE_FRAMES := 2
const SURFACE_RING := 16


func top_surface(x: float, z: float, radius := 0.0, from_y := INF) -> Dictionary:
	if not rows_ready(stage) or Engine.get_physics_frames() < maxi(_used_frame, _changed_frame) + SETTLE_FRAMES:
		return {}
	var space: PhysicsDirectSpaceState3D = null
	if _parent != null and _parent.is_inside_tree():
		space = _parent.get_world_3d().direct_space_state
	var centre := _surface_hit(space, x, z, from_y)
	if radius <= 0.0:
		return centre
	var samples: Array[Vector3] = [centre.point]
	for k in SURFACE_RING:
		var angle := TAU * float(k) / float(SURFACE_RING)
		samples.append(_surface_hit(space, x + cos(angle) * radius, z + sin(angle) * radius, from_y).point)
	var sxx := 0.0
	var szz := 0.0
	var sxy := 0.0
	var szy := 0.0
	var mean_y := 0.0
	for p in samples:
		mean_y += p.y
	mean_y /= float(samples.size())
	for p in samples:
		sxx += (p.x - x) * (p.x - x)
		szz += (p.z - z) * (p.z - z)
		sxy += (p.x - x) * (p.y - mean_y)
		szy += (p.z - z) * (p.y - mean_y)
	var b := sxy / sxx
	var c := szy / szz
	var lowest := INF
	for p in samples:
		lowest = minf(lowest, p.y - (mean_y + b * (p.x - x) + c * (p.z - z)))
	return {"point": Vector3(x, mean_y + lowest, z), "normal": Vector3(-b, 1.0, -c).normalized()}


func surface_moved() -> void:
	_changed_frame = Engine.get_physics_frames()
	surface_changed.emit()


func _surface_hit(space: PhysicsDirectSpaceState3D, x: float, z: float, from_y: float) -> Dictionary:
	var ground := height(x, z)
	if space != null:
		var top := Vector3(x, clampf(from_y, ground + SURFACE_BELOW_M, ground + SURFACE_REACH_M), z)
		var query := PhysicsRayQueryParameters3D.create(top, Vector3(x, ground - SURFACE_BELOW_M, z), 1)
		for i in SURFACE_SKIPS:
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			if _is_surface(hit.collider):
				return {"point": hit.position, "normal": hit.normal}
			query.exclude = query.exclude + [hit.rid]
	var e := STEP * 0.25
	var normal := Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()
	return {"point": Vector3(x, ground, z), "normal": normal}


func _is_surface(collider: Object) -> bool:
	if not (collider is StaticBody3D) or collider is AnimatableBody3D or ParkRecipes.moves(collider as Node):
		return false
	var i := _index(stage)
	var owners: Array[Node] = []
	if _is_park[i]:
		owners = [_grounds[i], park_rows(stage)]
	elif _roots[i] != null:
		owners = [_roots[i].get_node_or_null("Ground")]
	for owner in owners:
		if owner != null and (owner == collider or owner.is_ancestor_of(collider as Node)):
			return true
	return false


func perch_near(point: Vector3, salt := 0) -> Vector3:
	var m = map()
	if not (m is ParkMap) or not m.ok:
		return Vector3.INF
	var i := _index(stage)
	if not _perches.has(i):
		_ensure(stage)
		var ahead := _take_perch_ahead(i)
		var patch: Dictionary = _perch_patch.get(i, {})
		_perch_patch.erase(i)
		var discs = _overlay_discs(m) if not ahead.is_empty() and EventGround.pristine(self, i + 1) else null
		if discs != null and (discs as Array).is_empty():
			_perches[i] = ahead
		elif discs != null:
			if patch.get("sig") == _overlay_sig(m):
				_settle_perch_read(patch)
				_perches[i] = {"tops": patch.out.tops, "blockers": ahead.blockers, "ledges": patch.out.ledges}
			else:
				_perches[i] = {"tops": PerchPoints.derive(m.park, height), "blockers": ahead.blockers,
					"ledges": PerchPoints.patched_ledges(m.park, height, ahead.found, discs)}
		else:
			_perches[i] = {"tops": PerchPoints.derive(m.park, height), "blockers": PerchPoints.blockers(m.park), "ledges": PerchPoints.ledges(m.park, height)}
	return PerchPoints.pick(_perches[i]["tops"], point, height, _perches[i]["blockers"], salt, _perches[i]["ledges"])


func prepare_perches() -> void:
	var m = map()
	if not (m is ParkMap) or not m.ok or overlays.is_empty():
		return
	var i := _index(stage)
	if _perches.has(i) or not _perch_ahead.has(i) or not EventGround.pristine(self, i + 1):
		return
	var discs = _overlay_discs(m)
	if discs == null:
		return
	var ahead: Dictionary = _perch_ahead[i]
	if not _read_done(ahead):
		return
	var sig := _overlay_sig(m)
	if _perch_patch.has(i) and (_perch_patch[i].sig == sig or not _read_done(_perch_patch[i])):
		return
	_take_perch_patch(i)
	_settle_perch_read(ahead)
	if ahead.out.is_empty():
		return
	var snap := EventGround.snapshot(self, i + 1, false)
	for id in overlays:
		snap = snap.with_profile({"site": m.profiles[id].site, "surface": m.profiles[id].surface})
	var out := {}
	var patch := {"sig": sig, "out": out, "task": _queue_perch_patch(m.park, snap, ahead.out.found, discs, out)}
	_perch_patch[i] = patch
	_settle_on_exit(_roots[i], patch)


func _overlay_sig(m) -> Array:
	return overlays.map(func(id: String) -> Array: return [id, m.profiles[id].surface] if m.profiles.has(id) else [id])


static func _queue_perch_patch(park: Dictionary, snap: RefCounted, bare_found: Array, discs: Array, out: Dictionary) -> int:
	var ground := func(x: float, z: float) -> float: return snap.terrain.height(x, z)
	return WorkerThreadPool.add_task(func():
		snap.copy_roofs()
		out.merge({"tops": PerchPoints.derive(park, ground), "ledges": PerchPoints.patched_ledges(park, ground, bare_found, discs)}),
		true, "perch patch")


static func _read_done(read: Dictionary) -> bool:
	return not read.has("task") or WorkerThreadPool.is_task_completed(read.task)


func _take_perch_patch(i: int) -> Dictionary:
	if not _perch_patch.has(i):
		return {}
	var patch: Dictionary = _perch_patch[i]
	_perch_patch.erase(i)
	_settle_perch_read(patch)
	return patch


func _overlay_discs(m) -> Variant:
	var discs: Array = []
	for id in overlays:
		if not (m is EventGround.OverlayMap) or not m.profiles.has(id):
			return null
		var site: Dictionary = m.profiles[id].site
		discs.append(Vector3(float(site.at[0]), float(site.at[1]), ParkMap.footprint_half_extents(site).length()))
	return discs


func _perch_read_ahead(i: int) -> void:
	var m = maps[i]
	if not (m is ParkMap) or not m.ok or _perch_ahead.has(i) or _perches.has(i):
		return
	var out := {}
	var ahead := {"out": out, "task": _queue_perch_read(m.park, EventGround.snapshot(self, i + 1, false), out)}
	_perch_ahead[i] = ahead
	_settle_on_exit(_roots[i], ahead)


static func _queue_perch_read(park: Dictionary, floor_snapshot: RefCounted, out: Dictionary) -> int:
	var ground := func(x: float, z: float) -> float: return floor_snapshot.terrain.height(x, z)
	return WorkerThreadPool.add_task(func():
		floor_snapshot.copy_roofs()
		var found := PerchPoints.found(park, ground)
		out.merge({"tops": PerchPoints.derive(park, ground), "blockers": PerchPoints.blockers(park), "found": found, "ledges": PerchPoints.thin(found)}),
		true, "perch read")


static func _settle_on_exit(root: Node, ahead: Dictionary) -> void:
	root.tree_exiting.connect(func(): _settle_perch_read(ahead), CONNECT_ONE_SHOT)


static func _settle_perch_read(ahead: Dictionary) -> void:
	if ahead.has("task"):
		WorkerThreadPool.wait_for_task_completion(ahead.task)
		ahead.erase("task")


func _take_perch_ahead(i: int) -> Dictionary:
	if not _perch_ahead.has(i):
		return {}
	var ahead: Dictionary = _perch_ahead[i]
	_perch_ahead.erase(i)
	_settle_perch_read(ahead)
	return ahead.out


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for read: Dictionary in _perch_ahead.values():
			_settle_perch_read(read)
		for read: Dictionary in _perch_patch.values():
			_settle_perch_read(read)


func spawn_point(index: int) -> Vector3:
	var s: Vector2 = map_for(index).spawn
	return Vector3(s.x, _floor(_ensure(index), s.x, s.y) + 2.0, s.y)


func entry_heading(index: int) -> Vector3:
	return (map_for(index).heading as Vector3).normalized()


func beacon_point(index: int) -> Vector3:
	var b: Vector2 = map_for(index).beacon
	return Vector3(b.x, _floor(_ensure(index), b.x, b.y), b.y)


func scrap_lines(index: int) -> Array:
	return map_for(index).scrap_lines


func scrap_trail(index: int) -> Dictionary:
	return map_for(index).scrap_trail


func contains(point: Vector3) -> bool:
	_pad_rows()
	var half := ParkTerrain.HALF if _is_park[stage - 1] else HALF
	return absf(point.x) < half - 1.0 and absf(point.z) < half - 1.0


# What a park remembers of the ground the ball rolled over, for `way_back`.
func rolled(delta: float, ball: Vector3, velocity: Vector3, on_floor: bool) -> void:
	if _safe_ground() != null:
		_safe.roll(delta, ball, velocity, on_floor)


# Whether the ball has been for a while where no way leads back into the park.
func strayed() -> bool:
	return _safe != null and _safe.strayed()


# From 0, where a way leads back into the park, to 1, where the ball has strayed.
func astray(ball: Vector3) -> float:
	return _safe.astray(ball, map().air().has("net_y")) if _safe != null else 0.0


# Where a ball that fell out goes, and how it moves there. In a park that is ground it stood on.
# `harms(at)` says where a ball would be hurt now.
func way_back(ball: Vector3, velocity: Vector3, harms := Callable()) -> Dictionary:
	if _safe_ground() == null:
		return {"at": rescue_point(ball), "velocity": Vector3(velocity.x, 0.0, velocity.z)}
	_safe.came_back()
	if harms.is_valid():
		var ground: SafeGround = _safe
		ground.settle(func(spot: Vector2) -> bool: return harms.call(drop_point(spot.x, spot.y)))
	var at: Vector2 = _safe.place()
	return {"at": drop_point(at.x, at.y), "velocity": _safe.velocity()}


func _safe_ground() -> Variant:
	if _safe == null and _is_park[stage - 1]:
		var m = map()
		var graph = load("res://src/world/activities.gd").shared_graph("res://assets/park/%s/graph.bin" % m.park["map"])
		if graph != null:
			_safe = SafeGround.new(graph, m.play_rect, m.spawn, entry_heading(stage), free_run, BackPlaces.of(m.park["map"]))
	return _safe


# Whether a ball can roll off from here: no step, wall or rock in the first metres of that way.
func free_run(at: Vector2, way: Vector3) -> bool:
	var points := PackedVector2Array()
	for i in FREE_RUN_STEPS + 1:
		points.append(at + Vector2(way.x, way.z) * FREE_RUN_STEP_M * i)
	var ground := heights(points)
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS
	query.shape = ball
	query.collision_mask = ParkRecipes.WORLD_LAYER
	var space := _parent.get_world_3d().direct_space_state
	for i in FREE_RUN_STEPS:
		if ground[i + 1] - ground[i] > FREE_RUN_STEP_M * FREE_RUN_SLOPE:
			return false
		var from := Vector3(points[i].x, ground[i] + FREE_RUN_LIFT_M, points[i].y)
		query.transform = Transform3D(Basis.IDENTITY, from)
		query.motion = Vector3(points[i + 1].x, ground[i + 1] + FREE_RUN_LIFT_M, points[i + 1].y) - from
		if space.cast_motion(query)[0] < 1.0:
			return false
	return true


# Whether a ball can fly along these points without meeting a wall, a mast or a frame. The last one is where it lands.
func open_way(from: Vector3, points: PackedVector3Array) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = Tuning.RADIUS * 1.5
	query.shape = ball
	query.collision_mask = ParkRecipes.WORLD_LAYER
	var space := _parent.get_world_3d().direct_space_state
	for i in points.size():
		var to := points[i] if i < points.size() - 1 else points[i] + Vector3.UP * Tuning.RADIUS * 2.0
		query.transform = Transform3D(Basis.IDENTITY, from)
		query.motion = to - from
		if space.cast_motion(query)[0] < 1.0:
			return false
		from = to
	return true


func rescue_point(near: Vector3) -> Vector3:
	var r: Rect2 = map().play_rect
	return drop_point(clampf(near.x, r.position.x, r.end.x), clampf(near.z, r.position.y, r.end.y), 3.0)


func material_at(point: Vector3) -> Dictionary:
	if not contains(point):
		return {}
	var ground := height(point.x, point.z)
	if flood != null and flood.in_basin(point):
		var surface: float = flood.surface_y()
		if surface > ground:
			return {"material": "water", "surface_y": surface}
	var standing := _standing_water(point)
	if standing > ground:
		return {"material": "water", "surface_y": standing}
	return {"material": map().material_at(point.x, point.z), "surface_y": ground}


func add_water(source: Object) -> void:
	if not _waters.has(source):
		_waters.append(source)


func remove_water(source: Object) -> void:
	_waters.erase(source)


func _standing_water(point: Vector3) -> float:
	var top := -INF
	for source in _waters:
		top = maxf(top, source.water_surface(point))
	return top


func _field_owner_key(field) -> String:
	if _owner_key == "":
		_owner_key = String(field.next_owner_key("terrain")) if field != null and field.has_method("next_owner_key") else "terrain"
	return _owner_key


func register_with_field(field) -> void:
	if field == null or not field.has_method("register_dynamic_material"):
		return
	var owner := _field_owner_key(field)
	field.register_dynamic_material("water", owner, Callable(self, "_water_material_at"))


func unregister_field(field) -> void:
	if field != null and field.has_method("unregister_material"):
		field.unregister_material("water", _field_owner_key(field))


func _water_material_at(point: Vector3) -> Dictionary:
	if not contains(point):
		return {}
	var surface := _standing_water(point)
	if flood != null and flood.in_basin(point):
		surface = maxf(surface, flood.surface_y())
	if surface > height(point.x, point.z):
		return {"material": "water", "surface_y": surface}
	return {}


func landmark_point(index: int) -> Vector3:
	var m = map_for(index)
	return m.landmark if "landmark" in m else Vector3.INF


func layer_at(point: Vector3) -> String:
	_pad_rows()
	var i := stage - 1
	if _is_park[i] and not is_nan(ParkTerrain.hole_floor(_holes[_ensure(stage)], _under[i], point.x, point.z)):
		return "under"
	var m = map()
	return m.layer_at(point) if m.has_method("layer_at") else ""


func ground_callable(index: int) -> Callable:
	var i := _ensure(index)
	if _is_park[i]:
		return park_ground_callable(_heights[i], _placement_holes.get(i, _holes[i]), _under[i])
	return _ground_at.bind(_heights[i])


func cave_roof(id: String) -> Dictionary:
	return _cave_roofs.get(stage - 1, {}).get(id, {})


func roofs_pristine(index: int) -> bool:
	for roof in _cave_roofs.get(_index(index), {}).values():
		if roof.surface != roof.baseline:
			return false
	return true


func cave_roof_surfaces(index: int) -> Array:
	return _cave_roofs.get(_index(index), {}).values().map(func(roof): return roof.surface)


func roof_offsets(index: int) -> Array[float]:
	var offsets: Array[float] = []
	for roof in _cave_roofs.get(_index(index), {}).values():
		offsets.append(roof.surface.y_offset)
	return offsets


func native_floor_parts(index: int) -> Dictionary:
	var parts := stage_floor_parts(index, false)
	# Roof faces use the original grid vertices. A lowered cell needs its own
	# offset because its neighbours still share the intact rim vertices.
	if parts.roofs.is_empty():
		return parts
	var holes: PackedByteArray = parts.holes.duplicate()
	var under: PackedFloat32Array = parts.under.duplicate()
	var origin := int(PARK_HALF / STEP)
	for roof: EventGround.Surface in parts.roofs:
		for cell: Vector2i in roof.cells:
			var k := (cell.y + origin) * PARK_CELLS + cell.x + origin
			holes[k] = 0 if roof.y_offset == 0.0 else 2
			under[k] = roof.y_offset
	return {"heights": parts.heights, "holes": holes, "under": under}


func stage_floor_parts(index: int, copy_roofs := true) -> Dictionary:
	var i := _index(index)
	var roofs := []
	for roof in _cave_roofs.get(i, {}).values():
		roofs.append(roof.surface.copy() if copy_roofs else roof.surface)
	return {"heights": _heights[i], "holes": _holes[i], "under": _under[i], "roofs": roofs}


func can_plan_overlays() -> bool:
	var i := _index(stage)
	return overlays.is_empty() and _is_park[i] and not _heights[i].is_empty()


func bare_grid_height(x: float, z: float) -> float:
	var i := _index(stage)
	return grid_height(_heights[i], x, z, _holes[i], _under[i], true) if not _heights[i].is_empty() else height(x, z)


func hole_floor_at(x: float, z: float) -> float:
	var i := _index(stage)
	return ParkTerrain.hole_floor(_holes[i], _under[i], x, z) if not _holes[i].is_empty() else NAN


static func floor_from_parts(parts: Dictionary, x: float, z: float) -> float:
	var roof_y := -INF
	for roof in parts.roofs:
		roof_y = maxf(roof_y, roof.height(Vector2(x, z)))
	if roof_y > -INF:
		return maxf(roof_y, retained_park_height(parts.heights, parts.holes, x, z))
	return grid_height(parts.heights, x, z, parts.holes, parts.under)


func _floor(i: int, x: float, z: float) -> float:
	var roofs: Dictionary = _cave_roofs.get(i, {})
	if not roofs.is_empty():
		var roof_y := -INF
		for id in roofs:
			roof_y = maxf(roof_y, roofs[id].surface.height(Vector2(x, z)))
		if roof_y > -INF:
			return maxf(roof_y, retained_park_height(_heights[i], _holes[i], x, z))
	return grid_height(_heights[i], x, z, _holes[i], _under[i])


static func retained_park_height(heights: PackedFloat32Array, holes: PackedByteArray, x: float, z: float) -> float:
	var grid := Vector2((x + ParkTerrain.HALF) / ParkTerrain.STEP, (z + ParkTerrain.HALF) / ParkTerrain.STEP)
	var cell := Vector2i(floori(grid.x), floori(grid.y))
	var result := -INF
	for delta: Vector2i in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1)]:
		var at: Vector2i = cell + delta
		if at.x < 0 or at.y < 0 or at.x >= ParkTerrain.CELLS or at.y >= ParkTerrain.CELLS:
			continue
		var what := holes[at.y * ParkTerrain.CELLS + at.x]
		if what == GroundSquares.HOLE:
			continue
		var f := grid - Vector2(at)
		if f.x < 0.0 or f.y < 0.0 or f.x > 1.0 or f.y > 1.0:
			continue
		var k := at.y * ParkTerrain.SIDE + at.x
		var a := heights[k]
		var b := heights[k + 1]
		var c := heights[k + ParkTerrain.SIDE]
		var d := heights[k + ParkTerrain.SIDE + 1]
		var y := GroundSquares.height(a, b, c, d, f.x, f.y, what == GroundSquares.TURNED)
		result = maxf(result, y)
	return result


static func park_ground_callable(heights: PackedFloat32Array, holes: PackedByteArray, under: PackedFloat32Array) -> Callable:
	return func(x: float, z: float, clearance: float) -> Vector3:
		return Vector3(x, grid_height(heights, x, z, holes, under) + clearance, z)


static func _park_floor_at(x: float, z: float, heights: PackedFloat32Array, holes: PackedByteArray, under: PackedFloat32Array) -> float:
	return grid_height(heights, x, z, holes, under)


func vault_point(index: int) -> Vector3:
	var v: Vector2 = map_for(index).vault
	return Vector3(v.x, _floor(_ensure(index), v.x, v.y), v.y)


func _index(index: int) -> int:
	_pad_rows()
	if index < 1 or index > maps.size():
		_range_error(index)
	return clampi(index, 1, maps.size()) - 1


func _pad_rows() -> void:
	while _is_park.size() < maps.size():
		_is_park.append(maps[_is_park.size()] is ParkMap)
		_grounds.append(null)
		_holes.append(PackedByteArray())
		_under.append(PackedFloat32Array())


func _range_error(index: int) -> void:
	if range_errors.has(index):
		return
	range_errors[index] = true
	var text := "terrain: stage %d is outside the table (1 to %d); reading the nearest stage" % [index, maps.size()]
	if error_sink.is_valid():
		error_sink.call(text)
	else:
		push_error(text)


# `bare` reads the height map over a hole too.
static func grid_height(heights: PackedFloat32Array, x: float, z: float, holes := PackedByteArray(), under := PackedFloat32Array(), bare := false) -> float:
	var half := HALF
	var cells := CELLS
	var side := SIDE
	if heights.size() == PARK_SIDE * PARK_SIDE:
		half = PARK_HALF
		cells = PARK_CELLS
		side = PARK_SIDE
	var gx := clampf((x + half) * INV_STEP, 0.0, cells - 0.001)
	var gz := clampf((z + half) * INV_STEP, 0.0, cells - 0.001)
	var i := int(gx)
	var j := int(gz)
	var turned := false
	if not holes.is_empty():
		var cell := j * cells + i
		if holes[cell] == GroundSquares.HOLE and not bare:
			return under[cell]
		turned = holes[cell] == GroundSquares.TURNED
	var fx := gx - i
	var fz := gz - j
	var base := j * side + i
	var a := heights[base]
	var b := heights[base + 1]
	var c := heights[base + side]
	var d := heights[base + side + 1]
	return GroundSquares.height(a, b, c, d, fx, fz, turned)


static func _ground_at(x: float, z: float, clearance: float, heights: PackedFloat32Array) -> Vector3:
	return Vector3(x, grid_height(heights, x, z) + clearance, z)


static func _build_scatter(holder: Node3D, m: RefCounted, heights: PackedFloat32Array) -> void:
	var scatter: Dictionary = m.get("scatter") if m.get("scatter") is Dictionary else {}
	if (scatter.get("kit", []) as Array).is_empty():
		return
	var relief: Dictionary = scatter.get("relief", {})
	var ground := _ground_at.bind(heights)
	if not relief.is_empty():
		ground = _relief_at.bind(heights, _relief_noise(relief), float(relief["amp"]))
	Scatter.build(holder, m, ground)


static func _relief_at(x: float, z: float, clearance: float, heights: PackedFloat32Array, noise: FastNoiseLite, amp: float) -> Vector3:
	return Vector3(x, grid_height(heights, x, z) + noise.get_noise_2d(x, z) * amp + clearance, z)


static func _relief_noise(row: Dictionary) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = String(row["seed"]).hash()
	noise.frequency = 1.0 / float(row["period"])
	noise.fractal_octaves = 2
	return noise


func _build_ground(parent: Node3D, m: RefCounted) -> PackedFloat32Array:
	var scatter: Dictionary = m.get("scatter") if m.get("scatter") is Dictionary else {}
	var relief: Dictionary = scatter.get("relief", {})
	var baked := _ground_data(m, relief)
	var view := MeshInstance3D.new()
	view.mesh = baked.view
	view.material_override = Palette.ground_material()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preload("res://src/presentation/graphics_preset.gd").register_ground(view)
	var body := StaticBody3D.new()
	body.name = "Ground"
	var shape := CollisionShape3D.new()
	shape.shape = baked.collision
	body.add_child(shape)
	body.add_child(view)
	parent.add_child(body)
	return baked.heights


static func _ground_data(m: RefCounted, relief: Dictionary) -> Dictionary:
	var script := m.get_script() as Script
	if not m.has_method("ground_inputs") or MAPS.find_key(script) == null:
		return _bake_ground(m, relief)
	var inputs := [m.ground_inputs(), relief]
	var baked: Dictionary = _ground_templates.get(script, {})
	if baked.get("inputs") != inputs:
		baked = _bake_ground(m, relief)
		baked["inputs"] = inputs.duplicate(true)
		_ground_templates[script] = baked
	return {
		"view": baked.view.duplicate(),
		"collision": baked.collision.duplicate(),
		"heights": baked.heights.duplicate(),
	}


static func _bake_ground(m: RefCounted, relief: Dictionary) -> Dictionary:
	var heights := PackedFloat32Array()
	heights.resize(SIDE * SIDE)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(SIDE * SIDE)
	colors.resize(SIDE * SIDE)
	uvs.resize(SIDE * SIDE)

	for j in SIDE:
		var z := -HALF + j * STEP
		for i in SIDE:
			var x := -HALF + i * STEP
			var s: Array = m.sample(x, z)
			var idx := j * SIDE + i
			heights[idx] = s[0]
			verts[idx] = Vector3(x, s[0], z)
			uvs[idx] = Vector2(x, z) * 0.1
			colors[idx] = s[1]

	var pylon_tint := PylonBite.tint()
	var normals := PackedVector3Array()
	normals.resize(SIDE * SIDE)
	for j in SIDE:
		for i in SIDE:
			var idx := j * SIDE + i
			var left: float = heights[idx - (1 if i > 0 else 0)]
			var right: float = heights[idx + (1 if i < SIDE - 1 else 0)]
			var back: float = heights[idx - (SIDE if j > 0 else 0)]
			var front: float = heights[idx + (SIDE if j < SIDE - 1 else 0)]
			var n := Vector3(left - right, 2.0 * STEP, back - front).normalized()
			normals[idx] = n
			if n.y < PYLON_FACE:
				colors[idx] = colors[idx].lerp(pylon_tint, PylonBite.weight(n.y))

	var indices := PackedInt32Array()
	indices.resize(CELLS * CELLS * 6)
	var w := 0
	for j in CELLS:
		for i in CELLS:
			var a := j * SIDE + i
			var b := a + 1
			var c := a + SIDE
			var d := c + 1
			indices[w] = a
			indices[w + 1] = b
			indices[w + 2] = c
			indices[w + 3] = b
			indices[w + 4] = d
			indices[w + 5] = c
			w += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	return {
		"view": _relief_mesh(relief, heights, colors) if not relief.is_empty() else mesh,
		"collision": mesh.create_trimesh_shape(),
		"heights": heights,
	}


static func _relief_mesh(row: Dictionary, heights: PackedFloat32Array, coarse: PackedColorArray) -> ArrayMesh:
	var sub: int = row["sub"]
	var amp: float = row["amp"]
	var shade: float = row["shade"]
	var noise := _relief_noise(row)
	var cells := CELLS * sub
	var side := cells + 1
	var step := STEP / sub
	var fine := PackedFloat32Array()
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	fine.resize(side * side)
	verts.resize(side * side)
	colors.resize(side * side)
	uvs.resize(side * side)
	for j in side:
		var z := -HALF + j * step
		for i in side:
			var x := -HALF + i * step
			var idx := j * side + i
			var n := noise.get_noise_2d(x, z)
			fine[idx] = grid_height(heights, x, z) + n * amp
			verts[idx] = Vector3(x, fine[idx], z)
			uvs[idx] = Vector2(x, z) * 0.1
			var ci := mini(i / sub, CELLS - 1)
			var cj := mini(j / sub, CELLS - 1)
			var fx := float(i - ci * sub) / sub
			var fz := float(j - cj * sub) / sub
			var top := coarse[cj * SIDE + ci].lerp(coarse[cj * SIDE + ci + 1], fx)
			var bottom := coarse[(cj + 1) * SIDE + ci].lerp(coarse[(cj + 1) * SIDE + ci + 1], fx)
			colors[idx] = top.lerp(bottom, fz).darkened(clampf(-n, 0.0, 1.0) * shade)
	var normals := PackedVector3Array()
	normals.resize(side * side)
	for j in side:
		for i in side:
			var idx := j * side + i
			var left: float = fine[idx - (1 if i > 0 else 0)]
			var right: float = fine[idx + (1 if i < side - 1 else 0)]
			var back: float = fine[idx - (side if j > 0 else 0)]
			var front: float = fine[idx + (side if j < side - 1 else 0)]
			normals[idx] = Vector3(left - right, 2.0 * step, back - front).normalized()
	var indices := PackedInt32Array()
	indices.resize(cells * cells * 6)
	var w := 0
	for j in cells:
		for i in cells:
			var a := j * side + i
			var c := a + side
			indices[w] = a
			indices[w + 1] = a + 1
			indices[w + 2] = c
			indices[w + 3] = a + 1
			indices[w + 4] = c + 1
			indices[w + 5] = c
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var fine_mesh := ArrayMesh.new()
	fine_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return fine_mesh


func _build_sky(parent: Node3D) -> void:
	var sky_material := Palette.workshop_sky_later()
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.85
	environment.fog_enabled = true
	environment.fog_density = 0.0009
	environment.fog_light_color = Palette.SAND.lerp(Palette.VERDIGRIS, 0.35)
	var world_env := WorldEnvironment.new()
	world_env.environment = environment
	parent.add_child(world_env)
	Palette.settle_sky_on_exit(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 118.0, 0.0)
	sun.light_energy = 1.15
	sun.light_color = Palette.AMBER.lerp(Color.WHITE, 0.45)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	parent.add_child(sun)
	preload("res://src/presentation/graphics_preset.gd").bind(environment, sun, parent.get_viewport())
