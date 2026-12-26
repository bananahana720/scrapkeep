extends Node3D

const Scatter := preload("res://src/world/scatter.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const Palette := preload("res://src/core/palette.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Interactables := preload("res://src/world/interactables.gd")
const Features := preload("res://src/world/features.gd")
const Reach := preload("res://src/world/map_reach.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Stamps := preload("res://src/world/park/park_stamps.gd")
const LitterKits := preload("res://src/presentation/litter_kits.gd")
const TARGET_AIR_SHADER := preload("res://assets/shaders/target_air.gdshader")
const DUST_SHADER := preload("res://assets/shaders/air_dust.gdshader")
const ParkDefs := preload("res://src/core/park_defs.gd")
const KIT_PATH := "res://assets/models/world_one/clutter_kit.glb"
const ROUTES := "res://src/world/reach_routes.json"
const KIT_ORDER := ["rock_a", "rock_b", "rock_c", "slab_a", "slab_b", "plate_a", "plate_b", "stub_a", "tuft_a", "tuft_b"]
const KIT_FOOTPRINT := {"rock_a": 0.48, "rock_b": 0.30, "rock_c": 0.58, "slab_a": 1.05, "slab_b": 0.79,
	"plate_a": 0.64, "plate_b": 0.50, "stub_a": 0.21, "tuft_a": 0.11, "tuft_b": 0.11}
const ANCHORS := ["rock_a", "rock_b", "rock_b", "rock_c", "slab_a", "slab_b", "slab_b", "plate_b", "stub_a"]
const ANCHOR_SCALE := {"rock_a": Vector2(6.0, 10.0), "rock_b": Vector2(6.0, 9.0), "rock_c": Vector2(6.0, 10.0),
	"slab_a": Vector2(3.5, 6.0), "slab_b": Vector2(4.0, 6.5), "plate_b": Vector2(5.0, 7.5), "stub_a": Vector2(5.0, 8.0)}
const SMALL := ["rock_a", "rock_c", "rock_c", "plate_a", "plate_b", "stub_a", "tuft_a", "tuft_a", "tuft_b", "tuft_b", "slab_a"]
const SMALL_SCALE := {"rock_a": Vector2(1.5, 3.0), "rock_c": Vector2(1.5, 3.0), "plate_a": Vector2(1.5, 3.0),
	"plate_b": Vector2(1.5, 3.0), "stub_a": Vector2(1.5, 3.0), "tuft_a": Vector2(2.2, 4.0),
	"tuft_b": Vector2(2.2, 4.0), "slab_a": Vector2(1.5, 2.5)}
const CLUSTER_SMALL := Vector2i(6, 12)
const WIND := Vector2(0.93, 0.367)
static var _route_warned := false

var ctx
var map_id := ""
var world_id := 0
var seed_value := 0
var batches: Array[MultiMeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _air_materials: Array[ShaderMaterial] = []
var _protected_count := -1
var _protected_rects: Array[Vector4] = []
var _protected_for: Array[ShaderMaterial] = []
var _dust: MultiMeshInstance3D
var _clock := 0.0
var _active := true
var _ground: Callable
var _built_for := []
var last_entry_usec := 0
var _prep := {}
var _prep_checked_stage := -1
var _kept := {}
const KEPT_PLANS := 3
var _dress_when_planned := false
var built_from_worker := false
var entry_deferred := false
var last_process_usec := 0
var last_process_frame := -1
var _kit := {}
var _kit_materials: Array[ShaderMaterial] = []
var _kit_loading := false
var _pending_planned := {}
var _batch_queue: Array = []
var _entry_skip_frame := -1
const BATCH_SLICE_USEC := 1500
# A park has over a thousand patches of litter. Two a frame left the last of them out for ten seconds.
const BATCHES_A_FRAME := 8
static var _broken_rock: ArrayMesh

class Plan:
	extends RefCounted
	var rng := RandomNumberGenerator.new()
	var ground: Callable
	var spacing := 0.0
	var stop: Array = []
	# Land lower than this lies under a catch net, where nobody rolls.
	var sky := -INF
	# A ball's track leads the eye: a piece that would lie on one is left out. Its place stays taken, so that no other
	# piece of the park moves.
	var tracks: Array = []
	# Built skins (drape, liner, seat wash) cover the ground; pieces over one are left out without shifting the rng.
	var covers: Array = []

	func stopped() -> bool:
		return not stop.is_empty() and stop[0]

	func over_sky(x: float, z: float) -> bool:
		return sky > -INF and (ground.call(x, z, 0.0) as Vector3).y < sky

func setup(context) -> void:
	ctx = context
	name = "TargetSetDressing"
	ctx.events.stage_entered.connect(_stage_entered)
	ctx.events.stage_content_cleared.connect(_clear_stage)
	if ctx.terrain.is_ready(ctx.terrain.stage):
		_build_stage()
	else:
		_dress_when_planned = true
	if Terrain.worker_builds() and not AppShell.headless() and _kit.is_empty() and not _kit_loading and ResourceLoader.exists(KIT_PATH):
		BackgroundLoads.request(KIT_PATH)
		_kit_loading = true

func _stage_entered(_stage: int, _retry: bool) -> void:
	var started := Time.get_ticks_usec()
	_active = true
	entry_deferred = false
	_build_stage(true)
	last_entry_usec = Time.get_ticks_usec() - started

func _clear_stage(_reason: String) -> void:
	_active = false
	visible = false

func _build_stage(defer := false) -> void:
	_dress_when_planned = false
	var stage: int = ctx.terrain.stage
	var root: Node3D = ctx.terrain.geometry_root(stage)
	_active = root.visible
	var key := _key(stage, root)
	if key == _built_for and (get_child_count() > 0 or not _batch_queue.is_empty()):
		sync_camera(_active_camera())
		return
	if not _prep.is_empty() and _prep.key == key and not WorkerThreadPool.is_task_completed(_prep.task):
		_clear_children()
		_built_for = []
		_dress_when_planned = true
		entry_deferred = true
		return
	var from_worker: bool = not _prep.is_empty() and _prep.key == key
	var planned := _take_plan(key)
	built_from_worker = from_worker
	var from_kept := false
	if not from_worker:
		planned = _kept.get(key, {})
		from_kept = not planned.is_empty()
	_clear_children()
	if planned.is_empty() and defer and not from_worker:
		_built_for = []
		_dress_when_planned = true
		entry_deferred = true
		return
	_built_for = key
	map_id = ctx.stages.of(stage).map
	world_id = int(ctx.stages.of(stage).get("world", 1))
	seed_value = map_id.hash()
	_ground = ctx.terrain.ground_callable(stage)
	if planned.is_empty() and not from_worker:
		var map = ctx.terrain.map_for(stage)
		var wid := world_id if (map.get("park") is Dictionary) else 0
		planned = plan(map_rows(map), keepouts(map, stage), _ground, seed_value, _flags(map_id), [], wid)
	_keep(key, planned)
	if defer and Terrain.worker_builds() and not from_kept:
		_queue_batches(planned)
		sync_camera(_active_camera())
		return
	if planned.has("rock"):
		_build_props(planned)
	if planned.has("dust"):
		_dust = _batch("DustMotes", _quad(Vector2.ONE), planned.dust, Palette.SAND, true)
		_air_materials.append(_dust.material_override)
	if planned.has("streaks"):
		var streaks := _batch("SandStreaks", _quad(Vector2(1.8, 0.10)), planned.streaks, Palette.SAND, true)
		streaks.material_override.set_shader_parameter("ground_streak", true)
		streaks.material_override.set_shader_parameter("opacity", 0.018)
		_air_materials.append(streaks.material_override)
	sync_camera(_active_camera())


func _queue_batches(planned: Dictionary) -> void:
	_pending_planned = planned
	_batch_queue.clear()
	_entry_skip_frame = Engine.get_process_frames() + 3
	if planned.has("rock"):
		if planned.has("world_litter"):
			for cell_key: String in planned.world_litter:
				var entry: Dictionary = planned.world_litter[cell_key]
				var lid := String(entry["id"])
				if LitterKits.has_lods(lid):
					for lod in 3:
						_batch_queue.append({"kind": "world_litter", "key": cell_key, "id": lid, "lod": lod})
				else:
					_batch_queue.append({"kind": "world_litter", "key": cell_key, "id": lid, "lod": 0})
		else:
			if not AppShell.headless() and _kit.is_empty() and not _kit_loading and ResourceLoader.exists(KIT_PATH):
				BackgroundLoads.request(KIT_PATH)
				_kit_loading = true
			for kit_name in KIT_ORDER:
				_batch_queue.append({"kind": "clutter", "name": kit_name})
		_batch_queue.append({"kind": "rock"})
	if planned.has("dust"):
		_batch_queue.append({"kind": "dust"})
	if planned.has("streaks"):
		_batch_queue.append({"kind": "streaks"})


func is_built() -> bool:
	return not _dress_when_planned and _batch_queue.is_empty()


func finish_build() -> void:
	_settle_kit_load()
	while not _batch_queue.is_empty():
		_run_batch_step(_batch_queue.pop_front())
	_pending_planned = {}
	sync_camera(_active_camera())


func _step_batch_queue() -> void:
	if _batch_queue.is_empty():
		return
	if Engine.get_process_frames() <= _entry_skip_frame:
		return
	_entry_skip_frame = -1
	if _kit_loading:
		var status := BackgroundLoads.status(KIT_PATH)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_settle_kit_load()
		return
	var deadline := Time.get_ticks_usec() + BATCH_SLICE_USEC
	var built := 0
	while not _batch_queue.is_empty() and built < BATCHES_A_FRAME:
		_run_batch_step(_batch_queue.pop_front())
		built += 1
		if Time.get_ticks_usec() >= deadline:
			break
	if _batch_queue.is_empty():
		_pending_planned = {}
		sync_camera(_active_camera())


func _run_batch_step(step: Dictionary) -> void:
	match String(step["kind"]):
		"world_litter":
			var cell_key := String(step["key"])
			var lid := String(step["id"])
			var lod := int(step["lod"])
			var entry: Dictionary = _pending_planned.world_litter[cell_key]
			var suf := LitterKits.lod_suffix(lod) if LitterKits.has_lods(lid) else ""
			_world_litter_batch("Litter_" + cell_key + suf, lid, entry["buf"], lod)
		"clutter":
			var meshes := _kit_meshes()
			var kit_name := String(step["name"])
			_clutter_batch("Clutter_" + kit_name, meshes.get(kit_name), _pending_planned.clutter[kit_name])
		"rock":
			_batch("BrokenRock", _rock_mesh(), _pending_planned.rock, Palette.SANDSTONE.lerp(Palette.CHARCOAL, 0.28), false)
		"dust":
			_dust = _batch("DustMotes", _quad(Vector2.ONE), _pending_planned.dust, Palette.SAND, true)
			_air_materials.append(_dust.material_override)
		"streaks":
			var streaks := _batch("SandStreaks", _quad(Vector2(1.8, 0.10)), _pending_planned.streaks, Palette.SAND, true)
			streaks.material_override.set_shader_parameter("ground_streak", true)
			streaks.material_override.set_shader_parameter("opacity", 0.018)
			_air_materials.append(streaks.material_override)


func _settle_kit_load() -> void:
	if not _kit_loading:
		return
	_kit_loading = false
	if BackgroundLoads.status(KIT_PATH) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		var packed := BackgroundLoads.take(KIT_PATH) as PackedScene
		if packed != null and _kit.is_empty():
			_extract_kit_meshes(packed)

func _keep(key: Array, planned: Dictionary) -> void:
	_kept.erase(key)
	_kept[key] = planned
	while _kept.size() > KEPT_PLANS:
		_kept.erase(_kept.keys()[0])

func _clear_children() -> void:
	_batch_queue.clear()
	_pending_planned = {}
	var dying: Array = []
	for child in get_children():
		if child.name != StageReaper.HOLDER_NAME:
			dying.append(child)
	if Terrain.worker_builds() and is_inside_tree():
		StageReaper.take(self, dying, 1000)
	else:
		for child in dying:
			child.free()
	batches.clear()
	_materials.clear()
	_air_materials.clear()
	_dust = null
	_prep_checked_stage = -1

func _key(stage: int, root: Node3D) -> Array:
	return [stage, ctx.stages.of(stage).map, Preset.current, root.get_instance_id()]

func _flags(park := "") -> Dictionary:
	var preset: Dictionary = Preset.PRESETS[Preset.current]
	# A park with a gallery is under rock: no wind, so neither dust nor sand hangs or runs in its air.
	var open_air: bool = not ParkDefs.FLOOR_PATCHES.get(park, {}).has("gallery")
	return {"props": preset.get("set_dressing", false), "dust": open_air and preset.get("air_motes", false),
		"streaks": open_air and preset.get("air_streaks", false)}

static func map_rows(map) -> Dictionary:
	var work: Array[Vector2] = []
	var lane_mask := {}
	var tracks := []
	if map.get("park") is Dictionary:
		for mark in map.park.get("trace_rows", []):
			if mark.has("points"):
				tracks.append(_row("ball track", mark["points"].map(func(at: Array) -> Vector2: return Vector2(at[0], at[1])), 1.5))
		var worked_ids := {}
		for key in ["home_rows", "contraption_rows", "activity_rows"]:
			for entry in map.park.get(key, []):
				if entry is Dictionary and entry.has("site"):
					worked_ids[String(entry["site"])] = true
		for slot in map.gate_slots:
			_add_work_site(work, slot.at)
		for site in map.activity_sites:
			_add_work_site(work, site.at)
		for row in map.park.get("park_rows", []):
			if not (row is Dictionary):
				continue
			var rid := String(row.get("id", ""))
			var recipe := String(row.get("recipe", ""))
			var element := String(row.get("element", ""))
			var authored := recipe != "" and recipe != "scatter" and recipe != "ground" and not recipe.begins_with("greybox") and element not in ["ground", "anchor_field", "bank", "drop", "sky_island", "half_pipe"]
			if not worked_ids.has(rid) and not authored:
				continue
			var at_arr = row.get("at", [])
			if at_arr is Array and at_arr.size() >= 2:
				_add_work_site(work, Vector2(float(at_arr[0]), float(at_arr[1])))
		if "path" in map and not String(map.path).is_empty():
			lane_mask = ParkMap.lane_mask_for(map.path, map.park)
	return {"play_rect": map.play_rect, "scatter": map.scatter.duplicate(true), "structures": structure_points(map),
		"work_sites": work, "lane_mask": lane_mask, "sky_below": map.sky_below(), "tracks": tracks, "covers": covers(map)}


static func _add_work_site(work: Array[Vector2], at: Vector2) -> void:
	for existing in work:
		if existing.distance_to(at) < 10.0:
			return
	work.append(at)

func _take_plan(key: Array) -> Dictionary:
	if _prep.is_empty() or _prep.key != key:
		return {}
	WorkerThreadPool.wait_for_task_completion(_prep.task)
	var planned: Dictionary = _prep.out
	_prep = {}
	return planned

func _prepare_next() -> void:
	var terrain = ctx.terrain
	if not "maps" in terrain or not terrain.has_method("is_ready") or not "stage" in terrain:
		return
	# In a replay, publish scenery on the first ready frame, independent of worker timing.
	if not Terrain.worker_builds() and ctx.dev:
		if _dress_when_planned and terrain.is_ready(terrain.stage):
			_build_stage()
		return
	var next: int = terrain.stage + (0 if _dress_when_planned else 1)
	if _prep.is_empty() and _prep_checked_stage == next and not _dress_when_planned:
		return
	var key := _key(next, terrain.geometry_root(next)) if next <= terrain.maps.size() and terrain.is_ready(next) else []
	if not _prep.is_empty():
		if _prep.key != key and WorkerThreadPool.is_task_completed(_prep.task):
			WorkerThreadPool.wait_for_task_completion(_prep.task)
			_prep = {}
		return
	if key.is_empty():
		return
	_prep_checked_stage = next
	if key == _built_for:
		return
	var map = terrain.map_for(next)
	var rows := map_rows(map)
	var keep := keepouts(map, next)
	var ground: Callable = terrain.ground_callable(next)
	var seed_next: int = String(ctx.stages.of(next).map).hash()
	var wid: int = int(ctx.stages.of(next).get("world", 1)) if ("park" in map and map.park is Dictionary) else 0
	var flags := _flags(String(ctx.stages.of(next).map))
	var out := {}
	var stop := [false]
	_prep = {"key": key, "out": out, "stop": stop,
		"task": WorkerThreadPool.add_task(_plan_task.bind(rows, keep, ground, seed_next, flags, stop, out, wid), false, "set dressing plan")}


static func _plan_task(rows: Dictionary, keep: Array, ground: Callable, seed_next: int, flags: Dictionary, stop: Array, out: Dictionary, wid := 0) -> void:
	out.merge(plan(rows, keep, ground, seed_next, flags, stop, wid))

func _exit_tree() -> void:
	_settle_kit_load()
	StageReaper.flush(self)
	if not _prep.is_empty():
		_prep.stop[0] = true
		WorkerThreadPool.wait_for_task_completion(_prep.task)
		_prep = {}

static func release_shared() -> void:
	_broken_rock = null

static func plan(map: Dictionary, rows: Array, ground: Callable, seed_number: int, flags: Dictionary, stop: Array = [], wid := 0) -> Dictionary:
	var p := Plan.new()
	p.rng.seed = seed_number
	p.ground = ground
	p.stop = stop
	p.sky = float(map.get("sky_below", -INF))
	p.tracks = map.get("tracks", [])
	p.covers = map.get("covers", [])
	var out := {}
	if p.stopped():
		return out
	if flags.props:
		var rect: Rect2 = map.play_rect
		if wid > 0:
			var wkit := LitterKits.kit_for(wid)
			var lane_mask: Dictionary = map.get("lane_mask", {})
			var cells := {}
			var fans := _cliff_fans(p, rect, rows)
			for fan: Dictionary in fans:
				if p.stopped():
					return out
				_place_world_fan(p, fan, rect, rows, wkit, cells, lane_mask)
			# Scrap lies ONLY in touching piles (5-15 pieces with one big piece) at worked sites,
			# spaced so piles stay distinct heaps rather than continuous clutter across a district.
			var work_sites: Array = map.get("work_sites", [])
			var pile_spots: Array[Vector2] = []
			for wp: Vector2 in work_sites:
				if p.stopped():
					return out
				var too_close := false
				for used in pile_spots:
					if used.distance_to(wp) < 36.0:
						too_close = true
						break
				if too_close:
					continue
				if _place_scrap_pile(p, wp, rect, rows, wkit, cells):
					pile_spots.append(wp)
			var cell_keys := cells.keys()
			cell_keys.sort()
			out.world_litter = {}
			for cell_key: String in cell_keys:
				var entry: Dictionary = cells[cell_key]
				out.world_litter[cell_key] = {"id": entry["id"], "buf": _instance_buffer(p, entry["list"], "")}
			out.clutter = {}
			out.rock = PackedFloat32Array()
		else:
			var clusters := _cluster_centres(p, map, rect, rows)
			var lists := {}
			for kit_name in KIT_ORDER:
				lists[kit_name] = []
			for centre: Vector2 in clusters:
				if p.stopped():
					return out
				_place_cluster(p, centre, rect, rows, lists)
			out.clutter = {}
			for kit_name in KIT_ORDER:
				out.clutter[kit_name] = _instance_buffer(p, lists[kit_name], "")
			var rocks := []
			for i in 700:
				if p.stopped():
					return out
				var x := p.rng.randf_range(-192.0, 192.0)
				var z := p.rng.randf_range(-192.0, 192.0)
				var at := Vector2(x, z)
				if rect.grow(10.0).has_point(at) or _normal(p, x, z).y >= Tuning.MAX_SLOPE_DOT or not _near_flat(p, at):
					continue
				var size := p.rng.randf_range(0.75, 1.9)
				var tr := Transform3D(Basis(Vector3.UP, p.rng.randf_range(0.0, TAU)) * Basis.from_scale(Vector3(size, size * 0.7, size * 0.8)), p.ground.call(x, z, size * 0.15))
				rocks.append(tr)
			out.rock = _instance_buffer(p, rocks, "shade")
	if flags.dust:
		var transforms := []
		for i in 160:
			var size := p.rng.randf_range(0.03, 0.07)
			transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3(p.rng.randf_range(-10.0, 10.0), p.rng.randf_range(-2.0, 5.0), -p.rng.randf_range(2.0, 29.0))))
		out.dust = _instance_buffer(p, transforms, "air")
	if flags.streaks:
		var transforms := []
		var rect: Rect2 = map.play_rect
		var wind_angle := atan2(-WIND.y, WIND.x)
		for i in 800:
			if p.stopped():
				return out
			var x := p.rng.randf_range(rect.position.x, rect.end.x)
			var z := p.rng.randf_range(rect.position.y, rect.end.y)
			if _normal(p, x, z).y < 0.98 or _normal(p, x + WIND.x * 4.0, z + WIND.y * 4.0).y < 0.98 or blocked(rows, Vector2(x, z), 0.0) != "" or p.over_sky(x, z):
				continue
			var basis := Basis(Vector3.UP, wind_angle) * Basis(Vector3.RIGHT, -PI / 2.0)
			transforms.append(Transform3D(basis, p.ground.call(x, z, 0.07)))
		out.streaks = _instance_buffer(p, transforms, "air")
	return out

static func _instance_buffer(p: Plan, transforms: Array, extra: String) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	for tr: Transform3D in transforms:
		buffer.append_array(PackedFloat32Array([
			tr.basis.x.x, tr.basis.y.x, tr.basis.z.x, tr.origin.x,
			tr.basis.x.y, tr.basis.y.y, tr.basis.z.y, tr.origin.y,
			tr.basis.x.z, tr.basis.y.z, tr.basis.z.z, tr.origin.z]))
		if extra == "air":
			buffer.append_array(PackedFloat32Array([p.rng.randf(), 0.0, 0.0, 0.0]))
		elif extra == "shade":
			var shade := p.rng.randf_range(0.85, 1.0)
			buffer.append_array(PackedFloat32Array([shade, shade, shade, 1.0]))
	return buffer

func _build_props(planned: Dictionary) -> void:
	if planned.has("world_litter"):
		for cell_key: String in planned.world_litter:
			var entry: Dictionary = planned.world_litter[cell_key]
			var lid := String(entry["id"])
			var buf: PackedFloat32Array = entry["buf"]
			if LitterKits.has_lods(lid):
				for lod in 3:
					_world_litter_batch("Litter_" + cell_key + LitterKits.lod_suffix(lod), lid, buf, lod)
			else:
				_world_litter_batch("Litter_" + cell_key, lid, buf, 0)
		return
	var meshes := _kit_meshes()
	for kit_name in KIT_ORDER:
		_clutter_batch("Clutter_" + kit_name, meshes.get(kit_name), planned.clutter[kit_name])
	_batch("BrokenRock", _rock_mesh(), planned.rock, Palette.SANDSTONE.lerp(Palette.CHARCOAL, 0.28), false)


func _world_litter_batch(label: String, lid: String, buffer: PackedFloat32Array, lod := 0) -> MultiMeshInstance3D:
	var mesh := LitterKits.load_mesh(lid, lod)
	if mesh == null or buffer.is_empty():
		return null
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = buffer.size() / 12
	multi.buffer = buffer
	var view := MultiMeshInstance3D.new()
	view.add_to_group(Scatter.ON_GROUND)
	view.name = label
	view.multimesh = multi
	view.set_meta("instance_buffer", buffer)
	view.set_meta("clutter", true)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	LitterKits.dress_batch(lid, view, lod)
	add_child(view)
	batches.append(view)
	return view

static func _quad(size: Vector2) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	return mesh

func _kit_meshes() -> Dictionary:
	if _kit_loading:
		_settle_kit_load()
	if _kit.is_empty():
		_extract_kit_meshes(load(KIT_PATH) as PackedScene)
	for material in _kit_materials:
		if material not in _materials:
			_materials.append(material)
	return _kit


func _extract_kit_meshes(packed: PackedScene) -> void:
	if packed == null:
		return
	var scene := packed.instantiate()
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := view.mesh.duplicate() as ArrayMesh
		for surface in mesh.get_surface_count():
			var material := Palette.target_clutter_material(view.mesh.surface_get_material(surface))
			if material not in _kit_materials:
				_kit_materials.append(material)
			mesh.surface_set_material(surface, material)
		_kit[String(view.name)] = mesh
	scene.free()

static func _cluster_centres(p: Plan, map: Dictionary, rect: Rect2, rows: Array) -> Array[Vector2]:
	var centres: Array[Vector2] = []
	p.spacing = float(map.scatter["spacing"])
	for point in map.structures:
		_try_centre(p, centres, point, rect, rows, 4.0)
	for row in rows:
		if not bool(row.ride) or row.get("no_edge", false):
			continue
		var points: PackedVector2Array = row.points
		for i in points.size() - 1:
			var length := points[i].distance_to(points[i + 1])
			var steps := int(length / 9.0)
			var along := (points[i + 1] - points[i]).normalized()
			for k in steps:
				if p.rng.randf() > float(map.scatter["edge_share"]):
					continue
				var side := Vector2(-along.y, along.x) * (1.0 if p.rng.randf() < 0.5 else -1.0)
				var at: Vector2 = points[i] + along * (float(k) + p.rng.randf()) * 9.0 + side * (float(row.radius) + p.rng.randf_range(2.0, 5.0))
				_try_centre(p, centres, at, rect, rows, 4.0)
	var limit := centres.size() + int(map.scatter["clusters"])
	for i in 40000:
		if centres.size() >= limit or p.stopped():
			break
		var at := Vector2(p.rng.randf_range(rect.position.x, rect.end.x), p.rng.randf_range(rect.position.y, rect.end.y))
		if _at_cliff_foot(p, at):
			_try_centre(p, centres, at, rect, rows, 4.0)
	return centres

static func _try_centre(p: Plan, centres: Array[Vector2], at: Vector2, rect: Rect2, rows: Array, margin: float) -> void:
	if not rect.grow(-6.0).has_point(at) or _normal(p, at.x, at.y).y < 0.9 or blocked(rows, at, margin) != "" or p.over_sky(at.x, at.y):
		return
	for other in centres:
		if other.distance_to(at) < p.spacing:
			return
	centres.append(at)

static func _at_cliff_foot(p: Plan, at: Vector2) -> bool:
	if _normal(p, at.x, at.y).y < 0.93:
		return false
	for k in 8:
		for reach: float in [3.0, 5.0, 7.0]:
			var probe: Vector2 = at + Vector2.from_angle(k * TAU / 8.0) * reach
			if _normal(p, probe.x, probe.y).y < 0.6:
				return true
	return false

static func _near_ride_line(rows: Array, at: Vector2, dist_m := 14.0, lane_mask := {}) -> bool:
	for row in rows:
		if row.get("ride", false) and distance_to_row(row, at) < dist_m:
			return true
	if not lane_mask.is_empty():
		var cells: PackedByteArray = lane_mask["cells"]
		var side := int(lane_mask["side"])
		var step := float(lane_mask["step"])
		var half := float(lane_mask["half"])
		var r := maxi(1, ceili(dist_m / step))
		var ci := clampi(roundi((at.x + half) / step), 0, side - 1)
		var cj := clampi(roundi((at.y + half) / step), 0, side - 1)
		var dist_sq := dist_m * dist_m
		for j in range(maxi(0, cj - r), mini(side - 1, cj + r) + 1):
			var dz := (-half + step * j) - at.y
			for i in range(maxi(0, ci - r), mini(side - 1, ci + r) + 1):
				if cells[j * side + i] == 0:
					continue
				var dx := (-half + step * i) - at.x
				if dx * dx + dz * dz < dist_sq:
					return true
	return false


static func _cliff_fans(p: Plan, rect: Rect2, rows: Array) -> Array[Dictionary]:
	# Find wall/steep-slope feet across the park, with outward direction pointing into the flat.
	# Start fans 5 m beyond the wall foot (where the cliffs skirt ends) and run out to 25 m.
	var fans: Array[Dictionary] = []
	var spacing := 22.0
	var max_fans := 90
	for _i in 35000:
		if fans.size() >= max_fans or p.stopped():
			break
		var at := Vector2(p.rng.randf_range(rect.position.x + 8.0, rect.end.x - 8.0), p.rng.randf_range(rect.position.y + 8.0, rect.end.y - 8.0))
		if _normal(p, at.x, at.y).y < 0.88 or p.over_sky(at.x, at.y):
			continue
		var wall_dir := _steep_wall_dir(p, at)
		if wall_dir == Vector2.ZERO:
			continue
		var too_close := false
		for existing in fans:
			if (existing["at"] as Vector2).distance_to(at) < spacing:
				too_close = true
				break
		if too_close:
			continue
		# Skip feet whose flat toe runs straight into a keepout immediately at the start of the fan.
		var out_dir := -wall_dir
		if blocked(rows, at + out_dir * 6.0, 2.0) != "":
			continue
		fans.append({"at": at, "out": out_dir})
	return fans


static func _steep_wall_dir(p: Plan, at: Vector2) -> Vector2:
	# Return unit vector toward the steepest wall face within 3..9 m (zero if none).
	var best_ny := 0.62
	var best_dir := Vector2.ZERO
	for k in 8:
		var d := Vector2.from_angle(k * TAU / 8.0)
		for reach: float in [3.0, 6.0, 9.0]:
			var probe: Vector2 = at + d * reach
			var ny := _normal(p, probe.x, probe.y).y
			if ny < best_ny:
				best_ny = ny
				best_dir = d
	return best_dir


static func _append_cell_xf(cells: Dictionary, id: String, xf: Transform3D) -> void:
	var cx := floori(xf.origin.x / LitterKits.CELL_M)
	var cz := floori(xf.origin.z / LitterKits.CELL_M)
	var key := "%s@%d,%d" % [id, cx, cz]
	if not cells.has(key):
		cells[key] = {"id": id, "list": []}
	(cells[key]["list"] as Array).append(xf)


static func _cell_pick(pool: Array, foot: Vector2, seed_offset: int) -> String:
	var cx := floori(foot.x / LitterKits.CELL_M)
	var cz := floori(foot.y / LitterKits.CELL_M)
	var h := absi(cx * 73856093 ^ cz * 19349663 ^ seed_offset * 83492791)
	if pool.size() <= 2:
		return String(pool[posmod(h, pool.size())])
	return String(pool[posmod(h + (seed_offset & 1), pool.size())])


static func _place_world_fan(p: Plan, fan: Dictionary, rect: Rect2, rows: Array, kit: Dictionary, cells: Dictionary, lane_mask := {}) -> void:
	var foot: Vector2 = fan["at"]
	var out_dir: Vector2 = fan["out"]
	var base_ang := out_dir.angle()
	var placed: Array = []
	var anchors: Array = kit.anchors
	var mids: Array = kit.mid
	var smalls: Array = kit.small
	var tufts: Array = kit.tufts
	if anchors.is_empty():
		return
	# Pick up to 2 rock variants per 100 m cell so MultiMesh batch counts stay lean while neighbouring cells still vary.
	var c_anchors := [_cell_pick(anchors, foot, 1), _cell_pick(anchors, foot, 2)]
	var c_mids := [_cell_pick(mids, foot, 3), _cell_pick(mids, foot, 4)]
	var c_smalls := [_cell_pick(smalls, foot, 5), _cell_pick(smalls, foot, 6)]
	# 1. Fine stuff / scree right beyond the cliffs skirt (5..11 m out), dense.
	for _i in p.rng.randi_range(5, 8):
		var pool: Array = tufts if (not tufts.is_empty() and p.rng.randf() < 0.25) else c_smalls
		var sm_id: String = pool[posmod(p.rng.randi(), pool.size())]
		for _a in 4:
			var at := foot + Vector2.from_angle(base_ang + p.rng.randf_range(-0.68, 0.68)) * p.rng.randf_range(5.0, 11.5)
			if _place_world_piece(p, sm_id, at, rect, rows, cells, placed, _near_ride_line(rows, at, 14.0, lane_mask), 0.65):
				break
	# 2. Middle stones fanning further out (10..17 m), thinning.
	for _i in p.rng.randi_range(3, 5):
		var mid_id: String = c_mids[posmod(p.rng.randi(), c_mids.size())]
		for _a in 4:
			var at := foot + Vector2.from_angle(base_ang + p.rng.randf_range(-0.62, 0.62)) * p.rng.randf_range(10.0, 17.5)
			if _place_world_piece(p, mid_id, at, rect, rows, cells, placed, _near_ride_line(rows, at, 14.0, lane_mask), 0.68):
				break
	# 3. Biggest blocks furthest out (15..25 m), each accompanied by 2-4 smaller stones so none sit alone.
	for _b in p.rng.randi_range(1, 2):
		var block_at := foot + Vector2.from_angle(base_ang + p.rng.randf_range(-0.55, 0.55)) * p.rng.randf_range(15.0, 25.0)
		var near_line := _near_ride_line(rows, block_at, 14.0, lane_mask)
		var pool: Array = c_mids if near_line else c_anchors
		var bid: String = pool[posmod(p.rng.randi(), pool.size())]
		if not _place_world_piece(p, bid, block_at, rect, rows, cells, placed, near_line, 0.72):
			continue
		var reach: float = placed[-1].z
		for _s in p.rng.randi_range(2, 4):
			var sid: String = c_smalls[posmod(p.rng.randi(), c_smalls.size())]
			for _a in 3:
				var sat := block_at + Vector2.from_angle(p.rng.randf_range(0.0, TAU)) * (reach + p.rng.randf_range(0.2, 2.2))
				if _place_world_piece(p, sid, sat, rect, rows, cells, placed, _near_ride_line(rows, sat, 14.0, lane_mask), 0.60):
					break


static func _place_scrap_pile(p: Plan, site: Vector2, rect: Rect2, rows: Array, kit: Dictionary, cells: Dictionary) -> bool:
	var scrap_pool: Array = kit.scrap
	var big_pool: Array = kit.get("big_scrap", scrap_pool)
	if scrap_pool.is_empty():
		return false
	var anchor := Vector2.INF
	for _a in 8:
		var cand := site + Vector2.from_angle(p.rng.randf_range(0.0, TAU)) * p.rng.randf_range(6.5, 16.0)
		if rect.grow(-4.0).has_point(cand) and _normal(p, cand.x, cand.y).y >= 0.88 and blocked(rows, cand, 2.0) == "":
			anchor = cand
			break
	if anchor == Vector2.INF:
		return false
	var placed: Array = []
	var pile_cells := {}
	var big_id: String = big_pool[posmod(p.rng.randi(), big_pool.size())]
	if not _place_world_piece(p, big_id, anchor, rect, rows, pile_cells, placed, false, 0.22):
		return false
	# Pack 4..14 more pieces right up against the big piece so they touch in a single pile (5..15 total).
	var extras := p.rng.randi_range(4, 14)
	for _i in extras:
		var sid: String = scrap_pool[posmod(p.rng.randi(), scrap_pool.size())]
		for _a in 6:
			var ref: Vector3 = placed[posmod(p.rng.randi(), placed.size())]
			var ref_pos := Vector2(ref.x, ref.y)
			var at := ref_pos + Vector2.from_angle(p.rng.randf_range(0.0, TAU)) * p.rng.randf_range(0.35, ref.z * 0.95 + 0.55)
			if _place_world_piece(p, sid, at, rect, rows, pile_cells, placed, false, 0.22):
				break
	if placed.size() < 5:
		return false
	for key: String in pile_cells:
		if not cells.has(key):
			cells[key] = {"id": pile_cells[key]["id"], "list": []}
		(cells[key]["list"] as Array).append_array(pile_cells[key]["list"])
	return true


static func _place_world_piece(p: Plan, id: String, at: Vector2, rect: Rect2, rows: Array, cells: Dictionary, placed: Array, cap_low: bool, min_sep_frac := 0.72) -> bool:
	if not LitterKits.SPECS.has(id):
		return false
	var spec: Array = LitterKits.SPECS[id]
	var scale_u := p.rng.randf_range(0.75, 1.24)
	var height_m: float = float(spec[2]) * scale_u
	if cap_low and height_m > 0.58:
		return false
	var footprint: float = float(spec[1]) * scale_u
	if not rect.grow(-4.0).has_point(at) or _normal(p, at.x, at.y).y < 0.85 or blocked(rows, at, footprint) != "" or p.over_sky(at.x, at.y):
		return false
	for other: Vector3 in placed:
		if Vector2(other.x, other.y).distance_to(at) < (other.z + footprint) * min_sep_frac:
			return false
	var basis := Basis(Vector3.UP, p.rng.randf_range(0.0, TAU))
	if String(spec[5]) == "rock":
		basis = basis * Basis(Vector3.RIGHT, p.rng.randf_range(-0.07, 0.07)) * Basis(Vector3.FORWARD, p.rng.randf_range(-0.07, 0.07))
	elif String(spec[5]) == "scrap" and min_sep_frac < 0.4:
		# Leaning slightly inside a scrap heap so pieces touch naturally.
		basis = basis * Basis(Vector3.RIGHT, p.rng.randf_range(-0.14, 0.14)) * Basis(Vector3.FORWARD, p.rng.randf_range(-0.14, 0.14))
	basis = basis.scaled_local(Vector3.ONE * scale_u)
	var low := (p.ground.call(at.x, at.y, 0.0) as Vector3).y
	for k in 4:
		var spot: Vector2 = at + Vector2.from_angle(k * TAU / 4.0) * footprint * 0.65
		low = minf(low, (p.ground.call(spot.x, spot.y, 0.0) as Vector3).y)
	var sink_m: float = float(spec[3]) * height_m
	if blocked(p.tracks, at, footprint) == "" and blocked(p.covers, at, footprint) == "":
		_append_cell_xf(cells, id, Transform3D(basis, Vector3(at.x, low - sink_m, at.y)))
	placed.append(Vector3(at.x, at.y, footprint))
	return true


static func _place_cluster(p: Plan, centre: Vector2, rect: Rect2, rows: Array, lists: Dictionary) -> void:
	var placed: Array = []
	var anchor: String = ANCHORS[posmod(p.rng.randi(), ANCHORS.size())]
	_place_piece(p, anchor, centre, ANCHOR_SCALE[anchor], rect, rows, lists, placed)
	if placed.is_empty():
		return
	var reach: float = placed[0].z
	for i in p.rng.randi_range(CLUSTER_SMALL.x, CLUSTER_SMALL.y):
		var kit_name: String = SMALL[posmod(p.rng.randi(), SMALL.size())]
		for attempt in 4:
			var at := centre + Vector2.from_angle(p.rng.randf_range(0.0, TAU)) * (reach + p.rng.randf_range(0.2, 3.2))
			if _place_piece(p, kit_name, at, SMALL_SCALE[kit_name], rect, rows, lists, placed):
				break

static func _place_piece(p: Plan, kit_name: String, at: Vector2, span: Vector2, rect: Rect2, rows: Array, lists: Dictionary, placed: Array) -> bool:
	var size := p.rng.randf_range(span.x, span.y)
	var stretch := Vector3(p.rng.randf_range(0.9, 1.15), p.rng.randf_range(0.9, 1.15), p.rng.randf_range(0.9, 1.15)) * size
	var footprint: float = float(KIT_FOOTPRINT[kit_name]) * size * 0.5
	if not rect.grow(-4.0).has_point(at) or _normal(p, at.x, at.y).y < 0.85 or blocked(rows, at, footprint) != "" or p.over_sky(at.x, at.y):
		return false
	for other: Vector3 in placed:
		if Vector2(other.x, other.y).distance_to(at) < (other.z + footprint) * 0.75:
			return false
	var basis := Basis(Vector3.UP, p.rng.randf_range(0.0, TAU))
	basis = basis * Basis(Vector3.RIGHT, p.rng.randf_range(-0.08, 0.08)) * Basis(Vector3.FORWARD, p.rng.randf_range(-0.08, 0.08))
	basis = basis.scaled_local(stretch)
	var low := INF
	for k in 8:
		var spot: Vector2 = at + Vector2.from_angle(k * TAU / 8.0) * footprint * 0.8
		low = minf(low, (p.ground.call(spot.x, spot.y, 0.0) as Vector3).y)
	low = minf(low, (p.ground.call(at.x, at.y, 0.0) as Vector3).y)
	lists[kit_name].append(Transform3D(basis, Vector3(at.x, low - 0.03 * size, at.y)))
	placed.append(Vector3(at.x, at.y, footprint))
	return true

static func keepouts(map, stage: int) -> Array:
	var rows := []
	rows.append(_row("spawn", [map.spawn], 6.0))
	rows.append(_row("warden bowl", [map.beacon], Features.BOWL_FLAT + 3.0))
	rows.append(_row("vault", [map.vault], 11.0))
	for line in map.scrap_lines:
		rows.append(_row("scrap line", line, 3.0, true))
	for kicker in map.kickers:
		var dir: Vector2 = kicker.dir
		var width := float(kicker.width)
		var klen := float(kicker.get("length", Reach.KICKER_LENGTH))
		if width > 40.0:
			# Full-width step lips run transversely; a radius = width/2 circle would wipe the whole map.
			var perp := Vector2(-dir.y, dir.x)
			var lip := _row("kicker ramp", [(kicker.at as Vector2) - perp * width * 0.5, (kicker.at as Vector2) + perp * width * 0.5], klen * 0.5 + 4.0, true)
			lip["no_edge"] = true
			rows.append(lip)
		else:
			rows.append(_row("kicker ramp", [(kicker.at as Vector2) - dir * klen, (kicker.at as Vector2) + dir * 5.0], width * 0.5 + 3.0, true))
	for slot in map.gate_slots:
		rows.append(_row("reward gate slot", [slot.at], 6.0))
	for site in map.activity_sites:
		rows.append(_row("activity site", [site.at], 11.0))
	for row in Interactables.PLACEMENTS.get(stage, []):
		rows.append(_row("device", [row.at], 7.0))
	if map.get("park") is Dictionary:
		# A cut beside a routed slope looks like a cliff foot to the clutter planner.
		# Reserve the riding line down the ramp, leaving its shoulders open to scatter.
		for row in map.park.get("park_rows", []):
			if String(row.get("element", "")) == "half_pipe" and String(row.get("recipe", "")).begins_with("liner_"):
				var pipe := Stamps.frame(row)
				var half_pipe_run: Vector2 = (pipe.along as Vector2) * float(pipe.length) * 0.5
				rows.append(_row("half pipe", [(pipe.at as Vector2) - half_pipe_run, (pipe.at as Vector2) + half_pipe_run], float(pipe.width) * 0.5 + 1.5, true))
				continue
			if String(row.get("stamp", "")) != "talus_ramp" or row.get("routes", []).is_empty():
				continue
			var ramp := Stamps.frame(row)
			var half_run: Vector2 = (ramp.along as Vector2) * float(ramp.length) * 0.5
			rows.append(_row("talus ramp", [(ramp.at as Vector2) - half_run, (ramp.at as Vector2) + half_run], ParkMap.LANE_REACH_M))
		var crew := AmbientKinds.pipe_crew(String(map.park.get("map", "")))
		if not crew.is_empty():
			rows.append(_row("workers on their pipe", [Vector2(crew["at"][0], crew["at"][1])], float(crew["keep_m"])))
		for group in map.park.get("smash_rows", []):
			for spot in group["at"]:
				rows.append(_row("thing to smash", [Vector2(float(spot[0]), float(spot[1]))], 6.0))
	if is_same(map.get_script(), Reach):
		rows.append_array(pilot_rows(load_routes()))
		rows.append(_arc_row("sweeper ramp", Reach.SWEEP_CENTRE, Reach.SWEEP_ARC, Reach.SWEEP_WIDTH + Reach.SWEEP_BANK, Reach.SWEEP_FROM, Reach.SWEEP_TO))
		rows.append(_arc_row("berm ramp", Reach.BERM_CENTRE, Reach.BERM_RADIUS, Reach.BERM_WIDTH + Reach.BERM_BANK, Reach.BERM_FROM, Reach.BERM_TO))
		var dive := PackedVector2Array([Reach.MOUTH + Reach.DIVE_DIR * Reach.DIVE_FROM, Reach.MOUTH + Reach.DIVE_DIR * (Reach.DIVE_TO + Reach.DIVE_OUT)])
		rows.append(_row("dive ramp", dive, Reach.DIVE_HALF + Reach.DIVE_SIDE + 3.0, true))
		rows.append(_row("cable line", [Reach.CABLE_FROM, Reach.CABLE_TO], Reach.CABLE_RADIUS + 3.0, true))
		rows.append(_row("skylight halfpipe", [Vector2(Reach.SKYLIGHT_X, Reach.SKYLIGHT_Z.x), Vector2(Reach.SKYLIGHT_X, Reach.SKYLIGHT_Z.y)], 9.0, true))
		for id in Reach.TUNNELS:
			rows.append(_row("tunnel floor " + String(id), Reach.TUNNELS[id], Reach.TUNNEL_HALF + 3.0, true))
		for thermal in [Reach.THERMAL_A, Reach.THERMAL_B]:
			rows.append(_row("thermal", [thermal], 8.0))
	return rows

static func load_routes() -> Variant:
	if not FileAccess.file_exists(ROUTES):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(ROUTES))

static func pilot_rows(routes: Variant) -> Array:
	var rows := []
	if not routes is Dictionary or not routes.get("pilots") is Dictionary:
		if not _route_warned:
			_route_warned = true
			push_warning("set_dressing: no pilot route file at " + ROUTES + "; clutter ignores the pilots' lines")
		return rows
	for pilot in routes.pilots:
		var line := PackedVector2Array()
		for pair in routes.pilots[pilot].get("waypoints", []):
			line.append(Vector2(float(pair[0]), float(pair[1])))
		if line.size() > 1:
			rows.append(_row("ride line " + String(pilot), line, 4.0, true))
	return rows

static func _arc_row(what: String, centre: Vector2, radius: float, band: float, from_deg: float, to_deg: float) -> Dictionary:
	var line := PackedVector2Array()
	var span := wrapf(to_deg - from_deg, 0.0, 360.0)
	for i in 24:
		var angle := deg_to_rad(from_deg + span * i / 23.0)
		line.append(centre + Vector2(cos(angle), sin(angle)) * (radius + band * 0.5))
	return _row(what, line, band * 0.5 + 3.0, true)

static func _row(what: String, points: Array, radius: float, ride := false) -> Dictionary:
	return {"what": what, "points": PackedVector2Array(points), "radius": radius, "ride": ride}

static func covers(map) -> Array:
	var rows := []
	if map.get("park") is Dictionary:
		for row in map.park.get("park_rows", []):
			if ParkRecipes.lines_ground(row):
				var margin := 1.5 if row.get("element", "") == "half_pipe" else 0.5
				rows.append(_box_row(String(row.get("id", "liner")), Stamps.frame(row), margin, row.get("element", "") == "half_pipe"))
	return rows


static func _box_row(what: String, frame: Dictionary, radius := 0.5, ride := false) -> Dictionary:
	var at: Vector2 = frame.at
	var along: Vector2 = frame.along
	var across: Vector2 = frame.across
	var hl := float(frame.length) * 0.5
	var hw := float(frame.width) * 0.5
	var ext_x := absf(along.x) * hl + absf(across.x) * hw
	var ext_z := absf(along.y) * hl + absf(across.y) * hw
	return {
		"what": what,
		"points": PackedVector2Array([at]),
		"radius": radius,
		"ride": ride,
		"box": true,
		"bx": at.x, "bz": at.y,
		"alx": along.x, "alz": along.y,
		"acx": across.x, "acz": across.y,
		"hl": hl, "hw": hw,
		"min_x": at.x - ext_x, "max_x": at.x + ext_x,
		"min_z": at.y - ext_z, "max_z": at.y + ext_z,
	}

static func structure_points(map) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if map.get_script() != Reach:
		return result
	for post in Reach.POSTS:
		result.append(post.at + Vector2(3.0, 2.0))
	for wall in Reach.WALLS:
		result.append(wall.at + Vector2(0.0, 5.0))
	result.append(Vector2(Reach.TOWER.x, Reach.TOWER.z) + Vector2(Reach.TOWER_RADIUS + 5.0, 0.0))
	for sat in Reach.SATELLITES:
		result.append(sat.at + Vector2(float(sat.radius) + 4.0, 0.0))
	return result

static func blocked(rows: Array, at: Vector2, margin: float) -> String:
	for row in rows:
		var reach := float(row.radius) + margin
		if row.has("box"):
			if at.x < float(row.min_x) - reach or at.x > float(row.max_x) + reach \
					or at.y < float(row.min_z) - reach or at.y > float(row.max_z) + reach:
				continue
		if distance_to_row(row, at) < reach:
			return String(row.what)
	return ""

static func distance_to_row(row: Dictionary, at: Vector2) -> float:
	if row.has("box"):
		var dx_w := at.x - float(row.bx)
		var dz_w := at.y - float(row.bz)
		var dx := maxf(absf(dx_w * float(row.alx) + dz_w * float(row.alz)) - float(row.hl), 0.0)
		var dz := maxf(absf(dx_w * float(row.acx) + dz_w * float(row.acz)) - float(row.hw), 0.0)
		return sqrt(dx * dx + dz * dz)
	var points: PackedVector2Array = row.points
	if points.size() == 1:
		return at.distance_to(points[0])
	var best := INF
	for i in points.size() - 1:
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, points[i], points[i + 1])))
	return best

static func _near_flat(p: Plan, at: Vector2) -> bool:
	for k in 12:
		for reach: float in [3.0, 6.0]:
			var probe: Vector2 = at + Vector2.from_angle(k * TAU / 12.0) * reach
			if _normal(p, probe.x, probe.y).y > 0.8:
				return true
	return false

static func _normal(p: Plan, x: float, z: float) -> Vector3:
	var dx: float = (p.ground.call(x + 0.25, z, 0.0) as Vector3).y - (p.ground.call(x - 0.25, z, 0.0) as Vector3).y
	var dz: float = (p.ground.call(x, z + 0.25, 0.0) as Vector3).y - (p.ground.call(x, z - 0.25, 0.0) as Vector3).y
	return Vector3(-dx, 0.5, -dz).normalized()

static func _broken_mesh(source: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for vertex in source.get_faces():
		var worn := 0.90 + 0.10 * sin(vertex.x * 17.0 + vertex.y * 11.0 + vertex.z * 23.0)
		st.add_vertex(vertex * worn)
	st.generate_normals()
	return st.commit()

static func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for angle in [0.0, PI / 3.0, PI * 2.0 / 3.0]:
		var side := Vector3(cos(angle), 0.0, sin(angle)) * 0.5
		st.add_vertex(-side + Vector3.DOWN * 0.5)
		st.add_vertex(Vector3(0.08, 0.5, 0.0))
		st.add_vertex(side + Vector3.DOWN * 0.5)
	st.generate_normals()
	return st.commit()

static func _rock_mesh() -> ArrayMesh:
	if _broken_rock == null:
		var pebble := SphereMesh.new()
		pebble.radius = 0.5
		pebble.height = 1.0
		pebble.radial_segments = 7
		pebble.rings = 3
		_broken_rock = _broken_mesh(pebble)
	return _broken_rock


# Broken rock, dust in the air and sand on the ground. The pieces come one by one, long after the park is open.
static func warm_views() -> Array[Node3D]:
	var one := PackedFloat32Array()
	one.resize(16)
	return [_batch_view("BrokenRock", _rock_mesh(), one, Palette.SANDSTONE, false),
		_batch_view("DustMotes", _quad(Vector2.ONE), one, Palette.SAND, true),
		_batch_view("SandStreaks", _quad(Vector2.ONE), one, Palette.SAND, true)]


func _batch(label: String, mesh: Mesh, buffer: PackedFloat32Array, color: Color, air: bool) -> MultiMeshInstance3D:
	var view := _batch_view(label, mesh, buffer, color, air)
	add_child(view)
	batches.append(view)
	_materials.append(view.material_override)
	return view


static func _batch_view(label: String, mesh: Mesh, buffer: PackedFloat32Array, color: Color, air: bool) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = not air
	multi.use_custom_data = air
	multi.mesh = mesh
	multi.instance_count = buffer.size() / 16
	multi.buffer = buffer
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/target_air.gdshader") if air else preload("res://assets/shaders/target_dressing.gdshader")
	if label == "DustMotes":
		material.shader = DUST_SHADER
	material.set_shader_parameter("base_color", color)
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = multi
	# Godot headless Dummy renderer has no MultiMesh buffer readback.
	view.set_meta("instance_buffer", buffer)
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Godot measures visibility_range from the MultiMesh bounds center, not per instance.
	view.visibility_range_end = 50.0 if air and label == "DustMotes" else 0.0
	return view

func _clutter_batch(label: String, mesh: Mesh, buffer: PackedFloat32Array) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = buffer.size() / 12
	multi.buffer = buffer
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = multi
	view.set_meta("instance_buffer", buffer)
	view.set_meta("clutter", true)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	batches.append(view)
	return view

var _sd_idle_accum := 0.0
var _sd_last_pframe := -1
var _sd_since_refresh := 0


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	# The next park keeps its plan until entry. Only a pending build here needs every frame.
	if (_prot_hidden or not visible) and not _dress_when_planned and _batch_queue.is_empty() and root != null and bool(root.get_meta("horde_active", false)):
		_sd_idle_accum += delta
		if _sd_idle_accum + 1.0e-8 < 0.10:
			return
		delta = _sd_idle_accum
		_sd_idle_accum = 0.0
	else:
		_sd_idle_accum = 0.0
	var started := Time.get_ticks_usec()
	_work(delta)
	last_process_usec = Time.get_ticks_usec() - started
	last_process_frame = Engine.get_process_frames()

func _work(delta: float) -> void:
	if _kit_loading and BackgroundLoads.status(KIT_PATH) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_settle_kit_load()
		if not _active:
			return
	_prepare_next()
	if _dress_when_planned and not _prep.is_empty() and WorkerThreadPool.is_task_completed(_prep.task):
		_build_stage(true)
	if not _batch_queue.is_empty():
		_step_batch_queue()
	if not _active or not ctx.flow.in_play():
		visible = false
		return
	_clock += delta
	for material in _air_materials:
		material.set_shader_parameter("effect_clock", _clock)
	var pf := Engine.get_physics_frames()
	var ran_phys := pf != _sd_last_pframe
	_sd_last_pframe = pf
	_sd_since_refresh += 1
	var tree := get_tree() if is_inside_tree() else null
	var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))
	var do_refresh := ((not ran_phys and _sd_since_refresh >= 3) or _sd_since_refresh >= 6) if horde_on else (Engine.get_process_frames() % 3 == 0)
	if do_refresh:
		_sd_since_refresh = 0
	sync_camera(_active_camera(), do_refresh)

func _active_camera() -> Camera3D:
	var camera := get_viewport().get_camera_3d()
	return camera if camera != null else ctx.camera.cam

var _prot_hidden := false


func sync_camera(camera: Camera3D, refresh := true) -> void:
	if _dust != null:
		_dust.global_transform = camera.global_transform
	if refresh or _prot_hidden or _protected_for != _materials:
		_update_protection(camera)
	visible = _active and ctx.flow.in_play() and not _prot_hidden


func _update_protection(camera: Camera3D) -> void:
	if _materials.is_empty():
		_prot_hidden = false
		return
	var cam_inv := camera.global_transform.affine_inverse()
	var cam_proj := camera.get_camera_projection()
	var inv_m00 := 1.0 / maxf(absf(cam_proj[0][0]), 0.001)
	var inv_m11 := 1.0 / maxf(absf(cam_proj[1][1]), 0.001)
	var eye := camera.global_position
	var rects: Array[Vector4] = []
	_add_rect(rects, cam_proj, cam_inv, inv_m00, inv_m11, ctx.player.body())
	for group in ["enemy", "telegraph"]:
		for subject in get_tree().get_nodes_in_group(group):
			_add_rect(rects, cam_proj, cam_inv, inv_m00, inv_m11, subject)
			if rects.size() > 64:
				_prot_hidden = true
				return
	_prot_hidden = false
	if rects.size() < 32 and ctx.build != null and ctx.build.get("scrap") != null:
		var scrap: Array = ctx.build.scrap.get_children()
		var pieces: Array[Node3D] = []
		var distances := PackedFloat64Array()
		for piece in scrap:
			if piece is Node3D and (piece as Node3D).is_visible_in_tree():
				var pos: Vector3 = (piece as Node3D).global_position
				var vp := cam_inv * pos
				if vp.z >= 0.0:
					continue
				var depth := -vp.z
				if absf(vp.x) > depth * inv_m00 + 6.5 or absf(vp.y) > depth * inv_m11 + 6.5:
					continue
				pieces.append(piece)
				distances.append(pos.distance_squared_to(eye))
		if not pieces.is_empty():
			var ranked := distances.duplicate()
			if pieces.size() > 64 - rects.size():
				ranked.sort()
			else:
				ranked = PackedFloat64Array([INF])
			var taken_upto := -INF
			var r := 0
			while rects.size() < 64 and r < ranked.size():
				var upto := ranked[mini(r + 64 - rects.size(), ranked.size()) - 1]
				for k in pieces.size():
					if rects.size() >= 64:
						break
					if distances[k] > taken_upto and distances[k] <= upto:
						var area := _protection_rect_proj(cam_proj, cam_inv, inv_m00, inv_m11, pieces[k].global_position, 2.5)
						if area.z >= 0.0:
							rects.append(area)
				taken_upto = upto
				r = ranked.bsearch(upto, false)
	var count := rects.size()
	while rects.size() < 64:
		rects.append(Vector4(-1.0, -1.0, -1.0, -1.0))
	if count == _protected_count and rects == _protected_rects and _materials == _protected_for:
		return
	_protected_count = count
	_protected_rects = rects
	_protected_for = _materials.duplicate()
	for material in _materials:
		material.set_shader_parameter("protected_count", count)
		material.set_shader_parameter("protected_rects", rects)

func _add_rect(rects: Array[Vector4], cam_proj: Projection, cam_inv: Transform3D, inv_m00: float, inv_m11: float, object: Node) -> void:
	if not object is Node3D or not (object as Node3D).is_visible_in_tree():
		return
	if object.is_in_group("telegraph"):
		_add_telegraph(rects, cam_proj, cam_inv, inv_m00, inv_m11, object)
		return
	var area := _protection_rect_proj(cam_proj, cam_inv, inv_m00, inv_m11, (object as Node3D).global_position, 2.5)
	if area.z >= 0.0:
		rects.append(area)

func _add_telegraph(rects: Array[Vector4], cam_proj: Projection, cam_inv: Transform3D, inv_m00: float, inv_m11: float, object: Node) -> void:
	var middle: Vector3 = object.center
	var reach := 3.0
	if object.is_hostile() or object.shape != 0:
		reach = maxf(3.0, maxf(object.radius, object.length + object.width))
		var area := _protection_rect_proj(cam_proj, cam_inv, inv_m00, inv_m11, middle, reach)
		if area.z >= 0.0:
			rects.append(area)
		return
	var steps := clampi(int(TAU * object.radius / 5.0), 8, 20)
	var inv_steps := TAU / float(steps)
	for k in steps:
		var a := float(k) * inv_steps
		var area := _protection_rect_proj(cam_proj, cam_inv, inv_m00, inv_m11, middle + Vector3(cos(a), 0.0, sin(a)) * object.radius, reach)
		if area.z >= 0.0:
			rects.append(area)
			if rects.size() > 64:
				return

static func _protection_rect_proj(cam_proj: Projection, cam_inv: Transform3D, inv_m00: float, inv_m11: float, at: Vector3, reach: float) -> Vector4:
	var view_at := cam_inv * at
	if view_at.z >= 0.0:
		return Vector4(-1.0, -1.0, -1.0, -1.0)
	var depth := -view_at.z
	var bound := reach * 2.5
	if depth > bound:
		if absf(view_at.x) > depth * inv_m00 + bound * 1.15 or absf(view_at.y) > depth * inv_m11 + bound * 1.15:
			return Vector4(-1.0, -1.0, -1.0, -1.0)
	var p0 := cam_proj * Vector4(view_at.x, view_at.y, view_at.z, 1.0)
	var inv_w0 := 1.0 / p0.w
	var low := Vector2(0.5 + 0.5 * p0.x * inv_w0, 0.5 - 0.5 * p0.y * inv_w0)
	var high := low
	var straddles := false
	var vx := cam_inv.basis.x * reach
	var vy_lo := cam_inv.basis.y * -0.5
	var vy_hi := cam_inv.basis.y * (reach * 2.0)
	var vz := cam_inv.basis.z * reach
	var px_lo := view_at - vx
	var px_hi := view_at + vx
	for ix in 2:
		var px: Vector3 = px_lo if ix == 0 else px_hi
		for iy in 2:
			var pxy: Vector3 = px + (vy_lo if iy == 0 else vy_hi)
			for iz in 2:
				var corner: Vector3 = pxy + (-vz if iz == 0 else vz)
				if corner.z >= 0.0:
					straddles = true
					if corner.x < 0.0:
						low.x = 0.0
					else:
						high.x = 1.0
					if corner.y > 0.0:
						low.y = 0.0
					else:
						high.y = 1.0
					continue
				var cp := cam_proj * Vector4(corner.x, corner.y, corner.z, 1.0)
				var inv_w := 1.0 / cp.w
				var pt := Vector2(0.5 + 0.5 * cp.x * inv_w, 0.5 - 0.5 * cp.y * inv_w)
				low = low.min(pt)
				high = high.max(pt)
	low -= Vector2(0.015, 0.015)
	high += Vector2(0.015, 0.015)
	if high.x < 0.0 or high.y < 0.0 or low.x > 1.0 or low.y > 1.0:
		return Vector4(-1.0, -1.0, -1.0, -1.0)
	if straddles:
		return Vector4(maxf(low.x, 0.0), maxf(low.y, 0.0), minf(high.x, 1.0), minf(high.y, 1.0))
	return Vector4(low.x, low.y, high.x, high.y)

static func protection_rect(camera: Camera3D, at: Vector3, reach: float) -> Vector4:
	if camera.is_position_behind(at):
		return Vector4(-1.0, -1.0, -1.0, -1.0)
	var size := camera.get_viewport().get_visible_rect().size
	var low := camera.unproject_position(at) / size
	var high := low
	var straddles := false
	for x in [-reach, reach]:
		for y in [-0.5, reach * 2.0]:
			for z in [-reach, reach]:
				var corner := at + Vector3(x, y, z)
				if camera.is_position_behind(corner):
					var side := camera.global_transform.affine_inverse() * corner
					straddles = true
					low.x = 0.0 if side.x < 0.0 else low.x
					high.x = 1.0 if side.x > 0.0 else high.x
					low.y = 0.0 if side.y > 0.0 else low.y
					high.y = 1.0 if side.y < 0.0 else high.y
					continue
				var point := camera.unproject_position(corner) / size
				low = low.min(point)
				high = high.max(point)
	low -= Vector2(0.015, 0.015)
	high += Vector2(0.015, 0.015)
	if high.x < 0.0 or high.y < 0.0 or low.x > 1.0 or low.y > 1.0:
		return Vector4(-1.0, -1.0, -1.0, -1.0)
	if straddles:
		return Vector4(maxf(low.x, 0.0), maxf(low.y, 0.0), minf(high.x, 1.0), minf(high.y, 1.0))
	return Vector4(low.x, low.y, high.x, high.y)
