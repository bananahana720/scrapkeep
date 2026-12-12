extends Node3D

const Palette := preload("res://src/core/palette.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Panels := preload("res://src/build/panels.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PICKUP_GLB := "res://assets/models/world_one/scrap_pickups.glb"
const PICKUP_VARIANTS := ["BentPlate", "GearSegment", "PipeStub", "BoltCluster"]
const COG_PART := "Cog"
const REDUCED_FLASH_SCALE := 0.55
static var _pickup_mesh_cache: Array[Mesh] = []
static var _recovery_mesh_cache: Array[Mesh] = []
static var _cog_model: Mesh = null
static var model_path := PICKUP_GLB
static var _pickup_assets := {}
static var _flash_materials: Array[WeakRef] = []
static var reduce_flashes := false:
	set(value):
		if reduce_flashes == value:
			return
		reduce_flashes = value
		_sync_flash_materials()


static func set_reduce_flashes(on: bool) -> void:
	reduce_flashes = on


static func _flash_scale() -> float:
	return REDUCED_FLASH_SCALE if reduce_flashes else 1.0


static func _track_flash_material(material: ShaderMaterial) -> ShaderMaterial:
	material.set_shader_parameter("flash_scale", _flash_scale())
	_flash_materials.append(weakref(material))
	return material


static func _sync_flash_materials() -> void:
	var scale := _flash_scale()
	var kept: Array[WeakRef] = []
	for ref in _flash_materials:
		var mat := ref.get_ref() as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("flash_scale", scale)
			kept.append(ref)
	_flash_materials = kept


static func reset_for_tests() -> void:
	model_path = PICKUP_GLB
	reduce_flashes = false
	_pickup_mesh_cache.clear()
	_recovery_mesh_cache.clear()
	_cog_model = null
	_pickup_assets.clear()
	_ground_plates.clear()
	_flash_materials.clear()


const MAGNET_PER_ROOT_HEFT := 6.0
const MAGNET_CAP := 18.0
const MAGNET_PER_SPEED := 0.3
const COLLECT := 2.0
const HOME_SPEED := 16.0
const HOME_OVER_BALL := 1.4
const SPACING := 8.0
const MAX_PER_LINE := 14
const TRAIL_OVER_GROUND := 1.4
const TRAIL_STEP_M := 1.0
const TRAIL_DROP := 1.0
const ARC_SIDE := 0.6
const ARC_LIFT := 0.3
const MAX_PIECES := 400
const MAX_GEARS := 200
const PICKUP_VIEW_END_M := 300.0
const PICKUP_VIEW_MARGIN_M := 20.0
var max_pieces := MAX_PIECES
var max_gears := MAX_GEARS
var horde_active := false


const HORDE_PANEL_CAP := 8


func _piece_cap() -> int:
	return mini(max_pieces, 96) if (horde_active and max_pieces == MAX_PIECES) else max_pieces


func _gear_cap() -> int:
	return mini(max_gears, 48) if (horde_active and max_gears == MAX_GEARS) else max_gears

var magnet_scale := 1.0
var heft := 1.0

const RECOVERY_LIFE := 20.0
const RECOVERY_MAX_CLUSTERS := 6
const RECOVERY_AHEAD := Vector2(6.0, 16.0)
const RECOVERY_SIDE := 4.5
signal recovered(value: int)
var recovered_values: Array[int] = []
var expired_values: Array[int] = []

const COG_LINE_EVERY := 2
const COG_LINE_VALUE := 2
const COG_LINE_SIDE := 1.5
const COG_RING := 1.8
var cog_values: Array[int] = []
var _panels := {}
var _panel_stacks := {}
var panel_takes: Array[Dictionary] = []
var _panel_mesh: Mesh
var _panel_material: Material
var _panel_column: Mesh
var _panel_column_material: Material
const GROUND_PLATE := 2.0
const PANEL_COLUMN := 2.4
static var _ground_plates := {}
var _caches := {}
var _trail := {}
var _cache_column: Mesh
const CACHE_COLUMN := 14.0
const CACHE_HEAR := 45.0
const SPIN_RANGE := 120.0

class PickupItem:
	extends RefCounted
	const KIND_PIECE := 0
	const KIND_RECOVERY := 1
	const KIND_COG := 2

	var _field: Node3D
	var position := Vector3.ZERO
	var rotation := Vector3.ZERO
	var scale := Vector3.ONE
	var mesh: Mesh
	var material_override: Material
	var kind := KIND_PIECE
	var variant := 0
	var is_caught := false
	var is_recovery := false
	var phase := 0.0
	var base_y := 0.0
	var bucket_kind := KIND_PIECE
	var bucket_idx := 0
	var mm_slot := -1
	var mm_dirty := false
	var cached_variant := -1
	var grid_key := 0
	var in_grid := false
	var items_slot := -1
	var moving_slot := -1
	var global_position: Vector3:
		get:
			if _field != null and is_instance_valid(_field) and _field.is_inside_tree():
				return _field.global_position + position
			return position
		set(value):
			if _field != null and is_instance_valid(_field) and _field.is_inside_tree():
				position = value - _field.global_position
			else:
				position = value

	func find_children(_pattern: String, _type := "", _recursive := true, _owned := true) -> Array:
		return []


var _value := {}
var _age := {}
var _cogs := {}
var _units := {}
var _cog_material: Material
var _cog_mesh: Mesh
var _cluster_material: Material
var _cluster_mesh: Mesh
var _items: Array = []
var _piece_mms: Array[MultiMeshInstance3D] = []
var _recovery_mms: Array[MultiMeshInstance3D] = []
var _cog_mm: MultiMeshInstance3D
var _piece_buckets: Array = []
var _rec_buckets: Array = []
var _cog_bucket: Array = []
var _dirty_items: Array[PickupItem] = []
var _pickup_pool: Array[PickupItem] = []
const PICKUP_POOL_MAX := 512
const GRID_CELL := 8.0
const IDLE_ANIM_BUDGET := 32
var _grid_cells := {}
var _moving_items: Array = []
var _step_candidates: Array = []
var _idle_cursor := 0
var _mm_counts_dirty := false
var _motion_snapped := false
var _batch_depth := 0
var _mm_dirty := false
var _defer_mm_sync := false
var _fold_dirty := false
var _last_mm_sync_frame := -1
var _caught := {}
var _phase := {}
var _base_y := {}
var _catch_serial := 0
var _material: Material
var _mesh: BoxMesh
var _spin := 0.0
var _idle_step := 0


func setup() -> void:
	_idle_step = 0
	_material = Palette.solid(Palette.ARC, 1.6)
	_mesh = BoxMesh.new()
	_mesh.size = Vector3(0.8, 0.8, 0.8)
	_cluster_material = Palette.solid(Palette.AMBER, 2.2)
	_cluster_mesh = PropMeshes.bevel_prop_box(Vector3(1.4, 1.4, 1.4))
	_cog_material = Palette.solid(Palette.STEEL, 1.8)
	_cog_mesh = PropMeshes.lore_plate_face(0.45, 0.18)
	_panel_mesh = PropMeshes.bevel_prop_box(Vector3(0.9, 0.16, 0.7))
	_panel_material = Palette.solid(Palette.SLATE, 0.9)
	_panel_column = PropMeshes.scrap_beacon_column(0.16, 0.06, PANEL_COLUMN)
	_panel_column_material = _beacon_material()
	_cache_column = PropMeshes.scrap_beacon_column(0.20, 0.03, CACHE_COLUMN)
	if not _pickup_meshes().is_empty():
		_material = _pickup_material(Palette.ARC)
		_cluster_material = _pickup_material(Palette.AMBER)
		_material.resource_name = "field"
		_cluster_material.resource_name = "field"
	if _cog_model != null:
		_cog_mesh = _cog_model
		_cog_material = _cog_glow()
	_rebuild_multimeshes()


static func _pickup_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/pickup.gdshader")
	material.set_shader_parameter("glow_color", color)
	material.set_shader_parameter("face_energy", 0.06)
	material.set_shader_parameter("rim_energy", 1.25)
	material.set_shader_parameter("emission_ceiling", 1.35)
	material.set_shader_parameter("body_tone", 0.72)
	material.set_shader_parameter("ink_strength", 0.94)
	material.set_shader_parameter("glint_strength", 0.42)
	return _track_flash_material(material)


static func _cog_glow() -> ShaderMaterial:
	var material := _pickup_material(Palette.SAND)
	material.set_shader_parameter("face_energy", 0.08)
	material.set_shader_parameter("rim_energy", 1.35)
	material.set_shader_parameter("emission_ceiling", 1.35)
	material.set_shader_parameter("body_tone", 0.40)
	material.set_shader_parameter("metal_boost", 0.62)
	material.set_shader_parameter("ink_strength", 1.0)
	material.set_shader_parameter("glint_strength", 0.58)
	return material


static func beacon_material() -> ShaderMaterial:
	return _beacon_material()


static func _beacon_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/pickup_beacon.gdshader")
	material.render_priority = -4
	material.set_shader_parameter("beam_color", Palette.SAND)
	material.set_shader_parameter("ink_colour", Palette.CHARCOAL)
	return _track_flash_material(material)


static func warm_views() -> Array[Node3D]:
	var views: Array[Node3D] = []
	var meshes: Array[Mesh] = _pickup_meshes()
	if meshes.is_empty():
		return views
	var material := _pickup_material(Palette.ARC)
	for mesh in meshes + _recovery_mesh_cache:
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.material_override = material
		views.append(view)
	if _cog_model != null:
		var cog := MeshInstance3D.new()
		cog.mesh = _cog_model
		cog.material_override = _cog_glow()
		views.append(cog)
	return views


static func extra_warm_views() -> Array[Node3D]:
	var views: Array[Node3D] = []
	var meshes: Array[Mesh] = _pickup_meshes()
	if not meshes.is_empty():
		var material := _pickup_material(Palette.ARC)
		var rec_material := _pickup_material(Palette.AMBER)
		for mesh in meshes:
			views.append(_warm_mm_node(mesh, material))
		for mesh in _recovery_mesh_cache:
			views.append(_warm_mm_node(mesh, rec_material))
		if _cog_model != null:
			views.append(_warm_mm_node(_cog_model, _cog_glow()))
	var seen_plates := {}
	for pid in Panels.ids():
		var plate := ground_plate(String(pid))
		if plate != null and not seen_plates.has(plate):
			seen_plates[plate] = true
			var item := MeshInstance3D.new()
			item.mesh = plate
			item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			item.visibility_range_end = PICKUP_VIEW_END_M
			item.visibility_range_end_margin = PICKUP_VIEW_MARGIN_M
			item.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			views.append(item)
	var beacon := MeshInstance3D.new()
	beacon.mesh = PropMeshes.scrap_beacon_column(0.16, 0.06, PANEL_COLUMN)
	beacon.material_override = _beacon_material()
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	views.append(beacon)
	return views


static func _warm_mm_node(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 1
	mm.visible_instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = PICKUP_VIEW_END_M
	node.visibility_range_end_margin = PICKUP_VIEW_MARGIN_M
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return node


static func _pickup_meshes() -> Array[Mesh]:
	if _pickup_assets.has(model_path):
		_pickup_mesh_cache = _pickup_assets[model_path]["meshes"]
		_recovery_mesh_cache = _pickup_assets[model_path]["recovery"]
		_cog_model = _pickup_assets[model_path]["cog"]
		return _pickup_mesh_cache
	_pickup_mesh_cache = []
	_recovery_mesh_cache = []
	_cog_model = null
	var packed := load(model_path) as PackedScene if ResourceLoader.exists(model_path) else null
	if packed != null:
		var scene := packed.instantiate()
		if scene != null:
			var parts := scene.find_children("*", "MeshInstance3D", true, false)
			if parts.size() == PICKUP_VARIANTS.size() + 1:
				for variant in PICKUP_VARIANTS:
					var part := scene.find_child(variant, true, false) as MeshInstance3D
					if not _valid_pickup(part):
						_pickup_mesh_cache.clear()
						break
					_pickup_mesh_cache.append(part.mesh)
				var cog := scene.find_child(COG_PART, true, false) as MeshInstance3D
				_cog_model = cog.mesh if _valid_pickup(cog) else null
			scene.free()
	if _cog_model == null:
		push_warning("scrap field: missing or malformed cog model; using cog disc fallback")
	if _pickup_mesh_cache.is_empty():
		push_warning("scrap field: missing or malformed model; using scrap box fallback")
	else:
		for mesh in _pickup_mesh_cache:
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in vertices.size():
				vertices[i] *= 1.75
			arrays[Mesh.ARRAY_VERTEX] = vertices
			var cluster := ArrayMesh.new()
			cluster.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			cluster.surface_set_material(0, mesh.surface_get_material(0))
			_recovery_mesh_cache.append(cluster)
	_pickup_assets[model_path] = {"meshes": _pickup_mesh_cache, "recovery": _recovery_mesh_cache, "cog": _cog_model}
	return _pickup_mesh_cache


static func _valid_pickup(part: MeshInstance3D) -> bool:
	if part == null or not part.mesh is ArrayMesh or part.mesh.get_surface_count() != 1 \
			or not part.transform.is_equal_approx(Transform3D.IDENTITY):
		return false
	var mesh := part.mesh
	var material := mesh.surface_get_material(0) as BaseMaterial3D
	if material == null or material.resource_name != "field" \
			or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var triangles := (indices.size() if not indices.is_empty() else vertices.size()) / 3
	if vertices.is_empty() or vertices.size() > 610 or colors.size() != vertices.size() or triangles > 270:
		return false
	for vertex in vertices:
		if vertex.abs().x > 0.401 or vertex.abs().y > 0.401 or vertex.abs().z > 0.401:
			return false
	for color in colors:
		if color.a < 0.999:
			return false
	return true


func lay_out(terrain, lines: Array, density: float, rng: RandomNumberGenerator) -> void:
	clear()
	_batch_depth += 1
	for line in lines:
		var from: Vector2 = line[0]
		var to: Vector2 = line[1]
		var n := clampi(int(from.distance_to(to) / SPACING * density), 4, int(MAX_PER_LINE * density))
		for i in n:
			var t := (i + 0.5) / float(n)
			var spot := from.lerp(to, t)
			spot += Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-3.0, 3.0))
			_add(terrain.drop_point(spot.x, spot.y, 1.4))
			if i % COG_LINE_EVERY == COG_LINE_EVERY - 1:
				var across := (to - from).orthogonal().normalized() * COG_LINE_SIDE
				var gear := spot + across
				_add_cog(terrain.drop_point(gear.x, gear.y, 1.4), COG_LINE_VALUE)
	_batch_depth -= 1
	_sync_multimeshes()


# Scrap along a map's trail, laid to the beat (ruling cd): one piece every spacing_m of ground rolled, in phrases of
# `phrase` pieces with `rest` empty beats between, so a ball holding its speed takes them in time and the pickup ladder
# climbs once a phrase. Adds to what lay_out laid. It draws no rng and lays no gears: the same stage always has the same
# trail. A piece is a pickup like any other (1 scrap and 1 mass, and it fires the on-pickup procs), so a whole trail is
# about 100 mass, a fifth of a heft step: something to follow and hear far more than power.
func lay_trail(terrain, trail: Dictionary) -> void:
	_batch_depth += 1
	for spot in trail_spots(trail, func(x: float, z: float) -> float: return terrain.height(x, z)):
		_trail[_add(spot + Vector3.UP * TRAIL_OVER_GROUND)] = true
	_batch_depth -= 1
	_sync_multimeshes()


# Where the trail's pieces still on the field float, in the order laid.
func trail_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for item in _items:
		if _trail.has(item):
			out.append(item.position)
	return out


# Where a trail's pieces stand on the ground, in line order. The line is walked in TRAIL_STEP_M steps and measured over
# the ground it crosses (ground: Callable (x, z) -> height), so a slope keeps the same rolled distance between pieces.
# The beats keep counting where no piece can stand, and that beat stays empty:
#   a ledge   a step steeper than TRAIL_DROP is flown, not rolled: its run counts only up to a step short of the next
#             beat, so no piece stands on its face and the piece due there stands a step past its foot instead (the
#             beat slips by that much, and a long face holds one beat, not several);
#   a gap     trail["gaps"], [from, to] in metres of plan distance along the line: a built ramp over the ground.
# Beat 0 is the line's start and stays empty (the drop-in); a phrase the line ends inside is left out whole.
static func trail_spots(trail: Dictionary, ground: Callable) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var points: PackedVector2Array = trail.get("points", PackedVector2Array())
	var spacing := float(trail.get("spacing_m", 0.0))
	var phrase := int(trail.get("phrase", 0))
	var period := phrase + int(trail.get("rest", 0))
	var gaps: Array = trail.get("gaps", [])
	if points.size() < 2 or spacing <= 0.0 or phrase <= 0:
		return spots
	var last := Vector3(points[0].x, ground.call(points[0].x, points[0].y), points[0].y)
	var rolled := 0.0
	var plan := 0.0
	var beat := 1
	var whole := 0
	for i in range(1, points.size()):
		var leg := points[i] - points[i - 1]
		var steps := maxi(1, ceili(leg.length() / TRAIL_STEP_M))
		for s in range(1, steps + 1):
			var p := points[i - 1] + leg * (float(s) / steps)
			var here := Vector3(p.x, ground.call(p.x, p.y), p.y)
			var run := Vector2(here.x - last.x, here.z - last.z).length()
			if absf(here.y - last.y) > run * TRAIL_DROP:
				rolled = minf(rolled + run, spacing * beat - TRAIL_STEP_M)
			else:
				var stride := last.distance_to(here)
				while stride > 0.0 and rolled + stride >= spacing * beat:
					var t := (spacing * beat - rolled) / stride
					var at := plan + run * t
					if (beat - 1) % period < phrase and not gaps.any(func(g: Array) -> bool: return at >= g[0] and at <= g[1]):
						spots.append(last.lerp(here, t))
					if (beat - 1) % period == phrase - 1:
						whole = spots.size()
					beat += 1
				rolled += stride
			plan += run
			last = here
	spots.resize(whole)
	return spots


func _exit_tree() -> void:
	_clear_multimeshes()


func _make_multimesh_node(mesh: Mesh, material: Material, capacity: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = maxi(1, capacity)
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = PICKUP_VIEW_END_M
	node.visibility_range_end_margin = PICKUP_VIEW_MARGIN_M
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(node)
	return node


func _clear_multimeshes() -> void:
	for mm_node in _piece_mms:
		if is_instance_valid(mm_node):
			mm_node.queue_free()
	_piece_mms.clear()
	for mm_node in _recovery_mms:
		if is_instance_valid(mm_node):
			mm_node.queue_free()
	_recovery_mms.clear()
	if _cog_mm != null and is_instance_valid(_cog_mm):
		_cog_mm.queue_free()
	_cog_mm = null


func _rebuild_multimeshes() -> void:
	_clear_multimeshes()
	if not _pickup_mesh_cache.is_empty():
		for mesh in _pickup_mesh_cache:
			_piece_mms.append(_make_multimesh_node(mesh, _material, maxi(1, max_pieces)))
		for mesh in _recovery_mesh_cache:
			_recovery_mms.append(_make_multimesh_node(mesh, _cluster_material, RECOVERY_MAX_CLUSTERS))
	else:
		_piece_mms.append(_make_multimesh_node(_mesh, _material, maxi(1, max_pieces)))
		_recovery_mms.append(_make_multimesh_node(_cluster_mesh, _cluster_material, RECOVERY_MAX_CLUSTERS))
	_cog_mm = _make_multimesh_node(_cog_mesh, _cog_material, maxi(1, max_gears))
	_piece_buckets.clear()
	for _i in _piece_mms.size():
		_piece_buckets.append([])
	_rec_buckets.clear()
	for _i in _recovery_mms.size():
		_rec_buckets.append([])
	_cog_bucket.clear()
	_dirty_items.clear()
	for entry in _items:
		if entry is PickupItem:
			var item := entry as PickupItem
			item.mm_slot = -1
			item.mm_dirty = false
			_bucket_add(item)
	_mm_counts_dirty = true
	_mm_dirty = true


func _mark_mm_dirty(item: PickupItem) -> void:
	if item.mm_slot < 0:
		return
	if not item.mm_dirty:
		item.mm_dirty = true
		_dirty_items.append(item)
	_mm_dirty = true


static func _cell_key(x: float, z: float) -> int:
	return (floori(x / GRID_CELL) << 20) ^ (floori(z / GRID_CELL) & 0xFFFFF)


func _grid_add(pi: PickupItem) -> void:
	if pi.in_grid:
		return
	var k := _cell_key(pi.position.x, pi.position.z)
	var cell: Variant = _grid_cells.get(k)
	if cell == null:
		var arr: Array[PickupItem] = [pi]
		_grid_cells[k] = arr
	else:
		(cell as Array[PickupItem]).append(pi)
	pi.grid_key = k
	pi.in_grid = true


func _grid_remove(pi: PickupItem) -> void:
	if not pi.in_grid:
		return
	var cell: Variant = _grid_cells.get(pi.grid_key)
	if cell != null:
		var arr := cell as Array[PickupItem]
		var idx := arr.find(pi)
		if idx >= 0:
			var last := arr.size() - 1
			if idx < last:
				arr[idx] = arr[last]
			arr.pop_back()
		if arr.is_empty():
			_grid_cells.erase(pi.grid_key)
	pi.in_grid = false


func _items_append(item) -> void:
	var idx := _items.size()
	_items.append(item)
	if item is PickupItem:
		(item as PickupItem).items_slot = idx


func _items_remove_at(idx: int) -> void:
	if idx < 0 or idx >= _items.size():
		return
	var removed = _items[idx]
	if removed is PickupItem:
		(removed as PickupItem).items_slot = -1
	var last := _items.size() - 1
	if idx < last:
		var swapped = _items[last]
		_items[idx] = swapped
		if swapped is PickupItem:
			(swapped as PickupItem).items_slot = idx
	_items.pop_back()


func _items_remove(item) -> void:
	if item is PickupItem:
		var pi := item as PickupItem
		if pi.items_slot >= 0 and pi.items_slot < _items.size() and _items[pi.items_slot] == pi:
			_items_remove_at(pi.items_slot)
			return
	var idx := _items.find(item)
	if idx >= 0:
		_items_remove_at(idx)


func _moving_append(item) -> void:
	var idx := _moving_items.size()
	_moving_items.append(item)
	if item is PickupItem:
		(item as PickupItem).moving_slot = idx


func _moving_remove(item) -> void:
	if item is PickupItem:
		var pi := item as PickupItem
		var idx := pi.moving_slot
		if idx >= 0 and idx < _moving_items.size() and _moving_items[idx] == pi:
			pi.moving_slot = -1
			var last := _moving_items.size() - 1
			if idx < last:
				var swapped = _moving_items[last]
				_moving_items[idx] = swapped
				if swapped is PickupItem:
					(swapped as PickupItem).moving_slot = idx
			_moving_items.pop_back()
			return
		pi.moving_slot = -1
	_moving_items.erase(item)


func _spatial_remove(item) -> void:
	if item is PickupItem:
		var pi := item as PickupItem
		if pi.in_grid:
			_grid_remove(pi)
		else:
			_moving_remove(pi)
	else:
		_moving_remove(item)


func _move_to_dynamic(pi: PickupItem) -> void:
	if pi.in_grid:
		_grid_remove(pi)
		_moving_append(pi)


func _bucket_add(item: PickupItem) -> void:
	if _cog_mm == null or item.mm_slot >= 0:
		return
	if item.kind == PickupItem.KIND_COG:
		item.bucket_kind = PickupItem.KIND_COG
		item.bucket_idx = 0
		item.mm_slot = _cog_bucket.size()
		_cog_bucket.append(item)
	elif item.kind == PickupItem.KIND_RECOVERY:
		if _rec_buckets.is_empty():
			return
		var ridx := mini(item.variant, _rec_buckets.size() - 1)
		var bucket: Array = _rec_buckets[ridx]
		item.bucket_kind = PickupItem.KIND_RECOVERY
		item.bucket_idx = ridx
		item.mm_slot = bucket.size()
		bucket.append(item)
	else:
		if _piece_buckets.is_empty():
			return
		var pidx := mini(item.variant, _piece_buckets.size() - 1)
		var bucket: Array = _piece_buckets[pidx]
		item.bucket_kind = PickupItem.KIND_PIECE
		item.bucket_idx = pidx
		item.mm_slot = bucket.size()
		bucket.append(item)
	_mm_counts_dirty = true
	_mark_mm_dirty(item)


func _bucket_remove(item: PickupItem) -> void:
	var slot := item.mm_slot
	if slot < 0:
		return
	var bucket: Array
	if item.bucket_kind == PickupItem.KIND_COG:
		bucket = _cog_bucket
	elif item.bucket_kind == PickupItem.KIND_RECOVERY:
		bucket = _rec_buckets[item.bucket_idx]
	else:
		bucket = _piece_buckets[item.bucket_idx]
	var last_idx := bucket.size() - 1
	if slot < last_idx:
		var tail := bucket[last_idx] as PickupItem
		bucket[slot] = tail
		tail.mm_slot = slot
		_mark_mm_dirty(tail)
	bucket.pop_back()
	item.mm_slot = -1
	item.mm_dirty = false
	_mm_counts_dirty = true
	_mm_dirty = true


func _ensure_multimesh_capacity(mm: MultiMesh, needed: int) -> void:
	if needed > mm.instance_count:
		mm.visible_instance_count = 0
		mm.instance_count = maxi(needed, mm.instance_count * 2)


func _flush_pending_folds() -> void:
	if _fold_dirty:
		var p_cap := _piece_cap()
		var g_cap := _gear_cap()
		var slack := 24 if (_defer_mm_sync and p_cap >= 100) else 0
		var need_pieces := _piece_total() > p_cap + slack
		var need_gears := _cogs.size() > g_cap + (16 if slack > 0 else 0)
		_fold_dirty = false
		if need_pieces:
			_fold_pieces()
		if need_gears:
			_fold_gears()


func set_deferred_sync(deferred: bool) -> void:
	_defer_mm_sync = deferred
	if not deferred:
		_flush_pending_folds()
		if _mm_dirty:
			_sync_multimeshes_now()


func flush_multimeshes() -> void:
	_flush_pending_folds()
	if _mm_dirty:
		_sync_multimeshes_now()


func _sync_multimeshes() -> void:
	if _defer_mm_sync or _batch_depth > 0:
		_mm_dirty = true
		return
	_sync_multimeshes_now()


func begin_batch() -> void:
	_batch_depth += 1


func end_batch() -> void:
	_batch_depth = maxi(0, _batch_depth - 1)
	if _batch_depth == 0:
		_sync_multimeshes()


func _sync_multimeshes_now() -> void:
	_mm_dirty = false
	if _cog_mm == null:
		return
	var resized := false
	for i in _piece_mms.size():
		var bucket: Array = _piece_buckets[i]
		var mm: MultiMesh = _piece_mms[i].multimesh
		if bucket.size() > mm.instance_count:
			mm.visible_instance_count = 0
			mm.instance_count = maxi(bucket.size(), mm.instance_count * 2)
			for entry in bucket:
				_mark_mm_dirty(entry as PickupItem)
			resized = true
	for i in _recovery_mms.size():
		var bucket: Array = _rec_buckets[i]
		var mm: MultiMesh = _recovery_mms[i].multimesh
		if bucket.size() > mm.instance_count:
			mm.visible_instance_count = 0
			mm.instance_count = maxi(bucket.size(), mm.instance_count * 2)
			for entry in bucket:
				_mark_mm_dirty(entry as PickupItem)
			resized = true
	if _cog_bucket.size() > _cog_mm.multimesh.instance_count:
		var mm: MultiMesh = _cog_mm.multimesh
		mm.visible_instance_count = 0
		mm.instance_count = maxi(_cog_bucket.size(), mm.instance_count * 2)
		for entry in _cog_bucket:
			_mark_mm_dirty(entry as PickupItem)
		resized = true
	var cog_mm := _cog_mm.multimesh
	for item in _dirty_items:
		item.mm_dirty = false
		if item.mm_slot < 0:
			continue
		var xf: Transform3D
		if item.rotation == Vector3.ZERO and item.scale == Vector3.ONE:
			xf = Transform3D(Basis.IDENTITY, item.position)
		elif item.rotation.x == 0.0 and item.rotation.z == 0.0 and item.scale == Vector3.ONE:
			var ry: float = item.rotation.y
			var c := cos(ry)
			var s := sin(ry)
			xf = Transform3D(Basis(Vector3(c, 0.0, -s), Vector3.UP, Vector3(s, 0.0, c)), item.position)
		elif item.scale == Vector3.ONE:
			xf = Transform3D(Basis.from_euler(item.rotation), item.position)
		else:
			xf = Transform3D(Basis.from_euler(item.rotation).scaled(item.scale), item.position)
		if item.bucket_kind == PickupItem.KIND_COG:
			cog_mm.set_instance_transform(item.mm_slot, xf)
		elif item.bucket_kind == PickupItem.KIND_RECOVERY:
			_recovery_mms[item.bucket_idx].multimesh.set_instance_transform(item.mm_slot, xf)
		else:
			_piece_mms[item.bucket_idx].multimesh.set_instance_transform(item.mm_slot, xf)
	_dirty_items.clear()
	_mm_dirty = false
	if _mm_counts_dirty or resized:
		_mm_counts_dirty = false
		for i in _piece_mms.size():
			_piece_mms[i].multimesh.visible_instance_count = (_piece_buckets[i] as Array).size()
		for i in _recovery_mms.size():
			_recovery_mms[i].multimesh.visible_instance_count = (_rec_buckets[i] as Array).size()
		_cog_mm.multimesh.visible_instance_count = _cog_bucket.size()


func _make_pickup_node(is_panel: bool) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.visibility_range_end = PICKUP_VIEW_END_M
	item.visibility_range_end_margin = PICKUP_VIEW_MARGIN_M
	item.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return item


func _prewarm_hidden_pool(_want: int) -> void:
	pass


func _acquire_pickup() -> PickupItem:
	if not _pickup_pool.is_empty():
		return _pickup_pool.pop_back()
	return PickupItem.new()


func _recycle(item, is_panel: bool) -> void:
	if is_panel or item is Node:
		if is_instance_valid(item):
			(item as Node).queue_free()
		return
	var pi := item as PickupItem
	if pi != null:
		pi.mm_slot = -1
		pi.mm_dirty = false
		pi.items_slot = -1
		pi.moving_slot = -1
		if _pickup_pool.size() < PICKUP_POOL_MAX:
			pi.rotation = Vector3.ZERO
			pi.scale = Vector3.ONE
			pi.is_caught = false
			pi.is_recovery = false
			pi.variant = 0
			pi.in_grid = false
			_pickup_pool.append(pi)


func _detach_to_offtree(item, is_panel: bool) -> void:
	if (is_panel or item is Node) and is_instance_valid(item):
		(item as Node).queue_free()


func clear() -> void:
	for item in _items:
		if item is Node and is_instance_valid(item):
			(item as Node).queue_free()
		elif item is PickupItem:
			var pi := item as PickupItem
			pi.mm_slot = -1
			pi.mm_dirty = false
			if _pickup_pool.size() < PICKUP_POOL_MAX:
				pi.rotation = Vector3.ZERO
				pi.scale = Vector3.ONE
				pi.is_caught = false
				pi.is_recovery = false
				pi.variant = 0
				pi.in_grid = false
				pi.items_slot = -1
				pi.moving_slot = -1
				_pickup_pool.append(pi)
	_items.clear()
	_grid_cells.clear()
	_moving_items.clear()
	for bucket in _piece_buckets:
		(bucket as Array).clear()
	for bucket in _rec_buckets:
		(bucket as Array).clear()
	_cog_bucket.clear()
	_dirty_items.clear()
	_mm_counts_dirty = true
	_mm_dirty = true
	_fold_dirty = false
	_caught.clear()
	_phase.clear()
	_base_y.clear()
	_catch_serial = 0
	_value.clear()
	_age.clear()
	_cogs.clear()
	_units.clear()
	_panels.clear()
	_panel_stacks.clear()
	_caches.clear()
	_trail.clear()
	_idle_step = 0
	_idle_cursor = 0
	_sync_multimeshes()


# Scrap pieces and recovery clusters on the field; gears and panels are counted apart.
func count() -> int:
	return _items.size() - _cogs.size() - _panels.size()


func panel_count() -> int:
	return _panels.size()


func panel_value() -> int:
	var total := _panels.size()
	for stack in _panel_stacks.values():
		total += (stack as Array).size()
	return total


# Vacuums pickups within `radius` of the line segment [from, to] toward `from` by `step_dist`,
# marking them caught so the normal magnet pull completes collection without exposing _items/_caught.
func pull_along_segment(from: Vector3, to: Vector3, radius: float, step_dist: float) -> int:
	var pulled := 0
	for item in _items:
		if not is_instance_valid(item):
			continue
		var closest := Geometry3D.get_closest_point_to_segment(item.global_position, from, to)
		if closest.distance_to(item.global_position) <= radius:
			item.global_position = item.global_position.move_toward(from, step_dist)
			if not _caught.has(item):
				_caught[item] = _catch_side(item)
				if item is PickupItem:
					var pi := item as PickupItem
					pi.is_caught = true
					_move_to_dynamic(pi)
			if item is PickupItem:
				_mark_mm_dirty(item as PickupItem)
			pulled += 1
	if pulled > 0:
		_sync_multimeshes()
	return pulled


func _attach_panel_column(item: MeshInstance3D, is_cache := false) -> void:
	if item.get_child_count() > 0:
		return
	var column := MeshInstance3D.new()
	column.mesh = _cache_column if is_cache else _panel_column
	column.material_override = _panel_column_material
	column.position = Vector3.UP * ((CACHE_COLUMN if is_cache else PANEL_COLUMN) * 0.5 + 0.1)
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.add_child(column)


# Folds oldest uncaught non-cache loose panels onto the newest loose panel so draw nodes stay capped without losing rewards.
func _fold_panels(host: MeshInstance3D = null) -> void:
	var loose_total := _panels.size() - _caches.size()
	var over := loose_total - HORDE_PANEL_CAP
	if over <= 0:
		return
	var n := _items.size()
	if host == null or not _panels.has(host) or _caches.has(host):
		var i := n - 1
		while i >= 0:
			var cand = _items[i]
			if _panels.has(cand) and not _caches.has(cand):
				host = cand as MeshInstance3D
				break
			i -= 1
	if host == null:
		return
	var host_stack: Array = _panel_stacks.get(host, []).duplicate()
	var has_jackpot := bool(_panels[host].get("jackpot", false))
	var removed := 0
	var to_remove: Array[int] = []
	for j in n:
		var old = _items[j]
		if old == host or not _panels.has(old) or _caches.has(old) or _caught.has(old):
			continue
		var old_entry: Dictionary = _panels[old]
		if bool(old_entry.get("jackpot", false)):
			has_jackpot = true
		host_stack.append({"id": String(old_entry["id"]), "jackpot": bool(old_entry["jackpot"])})
		if not _panel_stacks.is_empty() and _panel_stacks.has(old):
			for extra in _panel_stacks[old]:
				var extra_dict := extra as Dictionary
				if bool(extra_dict.get("jackpot", false)):
					has_jackpot = true
				host_stack.append(extra_dict)
		_forget(old)
		_spatial_remove(old)
		_caught.erase(old)
		_recycle(old, true)
		to_remove.append(j)
		removed += 1
		if removed >= over:
			break
	if not host_stack.is_empty():
		_panel_stacks[host] = host_stack
	if has_jackpot:
		_attach_panel_column(host, false)
	if not to_remove.is_empty():
		for k in range(to_remove.size() - 1, -1, -1):
			_items_remove_at(to_remove[k])


# One grey panel dropped at `at`, waiting for the ball like a gear: the panel's own kit plate, lying flat.
func drop_panel(at: Vector3, panel_id: String, jackpot := false, cache := false) -> void:
	var plate := ground_plate(panel_id)
	var item := _add_panel(at + Vector3.UP * 1.2, plate if plate != null else _panel_mesh, _panel_material)
	if plate != null:
		item.material_override = null
	if not horde_active or cache or jackpot:
		_attach_panel_column(item, cache)
	_panels[item] = {"id": panel_id, "jackpot": jackpot}
	if cache:
		_caches[item] = at
		var chime := AudioStreamPlayer3D.new()
		chime.name = "CacheChime"
		chime.stream = SfxBank.loop_stream("panel_cache")
		chime.bus = "SFX"
		chime.volume_db = SfxBank.trim_db("panel_cache")
		chime.unit_size = 10.0
		chime.max_distance = CACHE_HEAR
		chime.autoplay = true
		item.add_child(chime)
	elif horde_active and (_panels.size() - _caches.size()) > HORDE_PANEL_CAP:
		_fold_panels(item)


# The kit plate panel_shell.gd bolts onto the ball for this panel, GROUND_PLATE times larger with its own two
# materials; null when the plate does not load (panel_shell reports that), and the field draws its slate box.
static func ground_plate(panel_id: String) -> Mesh:
	var silhouette: String = Panels.ROWS[panel_id]["silhouette"] if Panels.ROWS.has(panel_id) else "tile"
	if _ground_plates.has(silhouette):
		return _ground_plates[silhouette]
	var source := PanelShell.plate_mesh(silhouette)
	if source == null:
		return null
	var plate := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			vertices[i] *= GROUND_PLATE
		arrays[Mesh.ARRAY_VERTEX] = vertices
		plate.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		plate.surface_set_material(surface, source.surface_get_material(surface))
	_ground_plates[silhouette] = plate
	return plate


# The rib caches still waiting on the ground.
func cache_count() -> int:
	return _caches.size()


# Where each waiting rib cache stands, with its panel id: [{at, foot, id, item}], foot the ground it was
# dropped on, which stays put while the magnet pulls the panel.
func caches() -> Array:
	var out := []
	for item in _caches:
		out.append({"at": item.global_position, "foot": _caches[item], "id": _panels[item]["id"], "item": item})
	return out


# Takes back every rib cache still waiting (a retry places the stage's caches again).
func clear_caches() -> void:
	for item in _caches.keys():
		if is_instance_valid(item):
			_items_remove(item)
			_moving_remove(item)
			_forget(item)
			item.queue_free()
	_caches.clear()


func cog_count() -> int:
	return _cogs.size()


# The cogs the field's gears hold.
func cog_value() -> int:
	var total := 0
	for v in _cogs.values():
		total += int(v)
	return total


# `amount` 1-cog gears in a ring around `at`, placed without the rng.
func drop_cogs(at: Vector3, amount: int) -> void:
	_batch_depth += 1
	for i in amount:
		var angle := TAU * i / float(maxi(1, amount))
		_add_cog(at + Vector3(cos(angle) * COG_RING, 1.2, sin(angle) * COG_RING), 1)
	if _defer_mm_sync and _items.size() <= _piece_cap() + _gear_cap() + 128:
		_fold_dirty = true
	else:
		_fold_gears()
	_batch_depth -= 1
	_sync_multimeshes()


# A Warden's cogs along the same line as its scrap, offset to one side.
func drop_cogs_line(at: Vector3, heading: Vector3, length: float, amount: int) -> void:
	_batch_depth += 1
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	var side := flat.cross(Vector3.UP).normalized() * COG_LINE_SIDE
	for i in amount:
		var t := (i + 0.5) / float(maxi(1, amount))
		_add_cog(at + flat * length * t + side + Vector3.UP * 1.2, 1)
	_fold_gears()
	_batch_depth -= 1
	_sync_multimeshes()


# Live recovery clusters, and the scrap they hold.
func recovery_count() -> int:
	return _value.size()


func recovery_value() -> int:
	var total := 0
	for v in _value.values():
		total += int(v)
	return total


# Lays `amount` out as at most `count` valued clusters ahead of and beside `heading`, on
# the ground. Never touches the ball: a spill is something to roll through, not a stop.
func drop_recovery(terrain, from: Vector3, heading: Vector3, amount: int, count: int, rng: RandomNumberGenerator) -> void:
	var n := clampi(mini(count, RECOVERY_MAX_CLUSTERS), 0, amount)
	if n <= 0:
		return
	_batch_depth += 1
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	if flat.length() < 0.1:
		flat = Vector3.FORWARD
	var side := flat.cross(Vector3.UP).normalized()
	var base := amount / n
	var extra := amount - base * n
	for i in n:
		var t := (i + 0.5) / float(n)
		var ahead := lerpf(RECOVERY_AHEAD.x, RECOVERY_AHEAD.y, rng.randf())
		var lateral := (t * 2.0 - 1.0) * RECOVERY_SIDE + rng.randf_range(-1.0, 1.0)
		var spot := from + flat * ahead + side * lateral
		var item := _add(terrain.drop_point(spot.x, spot.z, 1.4) if terrain != null else spot, _cluster_mesh, _cluster_material, PickupItem.KIND_RECOVERY)
		item.is_recovery = true
		if item.in_grid:
			_move_to_dynamic(item)
		_value[item] = base + (1 if i < extra else 0)
		_age[item] = 0.0
	_batch_depth -= 1
	_sync_multimeshes()


func drop(at: Vector3, amount: int, rng: RandomNumberGenerator) -> void:
	_batch_depth += 1
	for i in amount:
		_add(at + Vector3(rng.randf_range(-2.0, 2.0), 1.2, rng.randf_range(-2.0, 2.0)))
	if _defer_mm_sync and _items.size() <= _piece_cap() + _gear_cap() + 128:
		_fold_dirty = true
	else:
		_fold_pieces()
	_batch_depth -= 1
	_sync_multimeshes()


# The heft part of the reach, monotonic in heft and capped at 18 m.
func heft_reach() -> float:
	return minf(MAGNET_CAP, MAGNET_PER_ROOT_HEFT * sqrt(maxf(1.0, heft)) * magnet_scale)


func magnet_reach(ball_speed: float) -> float:
	return heft_reach() + MAGNET_PER_SPEED * ball_speed


# Pull scales by the same factor as the reach.
func pull_scale() -> float:
	return heft_reach() / MAGNET_PER_ROOT_HEFT


# Scrap scattered along a line, for a Warden's payout thrown toward the gates.
func drop_line(at: Vector3, heading: Vector3, length: float, amount: int, rng: RandomNumberGenerator) -> void:
	_batch_depth += 1
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	for i in amount:
		var t := (i + 0.5) / float(maxi(1, amount))
		_add(at + flat * length * t + Vector3(rng.randf_range(-1.5, 1.5), 1.2, rng.randf_range(-1.5, 1.5)))
	_fold_pieces()
	_batch_depth -= 1
	_sync_multimeshes()


# Lightweight panel/cache collection & pull pass used on staggered horde ticks so folded panels
# and caches collect on the exact tick the ball reaches them without running full scrap scans.
func step_panels(ball: Vector3, ball_speed: float, delta: float) -> void:
	panel_takes.clear()
	if _panels.is_empty():
		return
	var motion_on := not MotionPrefs.reduced_motion
	var reach := magnet_reach(ball_speed)
	var home := (HOME_SPEED + ball_speed * HOME_OVER_BALL) * pull_scale()
	var active_sq := maxf(reach, COLLECT) * maxf(reach, COLLECT)
	var off_origin := global_position != Vector3.ZERO
	for item in _panels.keys():
		if not is_instance_valid(item) or not _panels.has(item):
			continue
		var is_caught := not _caught.is_empty() and _caught.has(item)
		var item_pos: Vector3 = item.global_position if off_origin else item.position
		var offset := ball - item_pos
		var dist_sq := offset.length_squared()
		if not is_caught and dist_sq > active_sq:
			continue
		var distance := sqrt(dist_sq)
		if distance <= COLLECT or (is_caught and distance <= home * delta):
			panel_takes.append((_panels[item] as Dictionary).merged({"at": item_pos}))
			if not _panel_stacks.is_empty() and _panel_stacks.has(item):
				for stacked in _panel_stacks[item]:
					panel_takes.append((stacked as Dictionary).merged({"at": item_pos}))
			_forget(item)
			_spatial_remove(item)
			_items_remove(item)
			_caught.erase(item)
			_recycle(item, true)
		else:
			if distance < reach and not is_caught:
				_caught[item] = _catch_side(item)
				is_caught = true
			if is_caught:
				var far := clampf(distance / reach, 0.0, 1.0)
				var side := Vector3(-offset.z, 0.0, offset.x)
				side = side.normalized() * float(_caught[item]) if side.length_squared() > 0.0001 else Vector3.ZERO
				var move := (offset / distance + side * ARC_SIDE * far + Vector3.UP * ARC_LIFT * far) * home * delta
				if off_origin:
					item.global_position += move
				else:
					item.position += move
				item.scale = Vector3.ONE * clampf(distance / reach, 0.45, 1.0)
				if motion_on:
					var phase := float(_phase.get(item, 0.0))
					item.rotation = Vector3(0.0, _spin * 1.85 + phase, 0.0)
				elif item.rotation != Vector3.ZERO:
					item.rotation = Vector3.ZERO


# Returns where each piece was taken this tick; the run state owns the total.
func step(ball: Vector3, ball_speed: float, delta: float) -> Array[Vector3]:
	_flush_pending_folds()
	var motion_on := not MotionPrefs.reduced_motion
	if motion_on:
		_spin += delta * 2.4
	recovered_values.clear()
	expired_values.clear()
	cog_values.clear()
	panel_takes.clear()
	var taken: Array[Vector3] = []
	var reach := magnet_reach(ball_speed)
	var home := (HOME_SPEED + ball_speed * HOME_OVER_BALL) * pull_scale()
	var n_items := _items.size()
	if motion_on:
		if delta > 0.0 and n_items > 0:
			_idle_step += 1
		_motion_snapped = false
	var spin_cap := 24.0 if n_items > 64 else SPIN_RANGE
	var snap_all := not motion_on and not _motion_snapped
	var active_range := maxf(maxf(reach, spin_cap) if snap_all else reach, COLLECT)
	var active_sq := active_range * active_range
	var aware_reach := reach * 1.65
	var aware_span := maxf(1.0, aware_reach - reach)
	var off_origin := global_position != Vector3.ZERO
	var ball_local := ball - global_position if off_origin else ball
	var changed := false
	var cands := _step_candidates
	cands.clear()
	if snap_all:
		cands.append_array(_items)
	else:
		if _grid_cells.is_empty():
			cands.append_array(_moving_items)
		else:
			var scan_outer := (not horde_active) or (_idle_step % 3) == 0
			var scan_range := active_range if scan_outer else (COLLECT + 2.0)
			var x0 := floori((ball_local.x - scan_range) / GRID_CELL)
			var x1 := floori((ball_local.x + scan_range) / GRID_CELL)
			var z0 := floori((ball_local.z - scan_range) / GRID_CELL)
			var z1 := floori((ball_local.z + scan_range) / GRID_CELL)
			if _items.size() <= 40 or (x1 - x0 + 1) * (z1 - z0 + 1) > _items.size() * 2:
				cands.append_array(_items)
			else:
				cands.append_array(_moving_items)
				for cx in range(x0, x1 + 1):
					var row_hi := cx << 20
					for cz in range(z0, z1 + 1):
						var cell: Variant = _grid_cells.get(row_hi ^ (cz & 0xFFFFF))
						if cell != null:
							cands.append_array(cell as Array[PickupItem])
	var i := cands.size() - 1
	while i >= 0:
		var item = cands[i]
		var pi := item as PickupItem
		var is_caught: bool
		var is_recovery: bool
		var item_pos: Vector3
		var offset: Vector3
		var dist_sq: float
		if pi != null:
			is_caught = pi.is_caught
			is_recovery = pi.is_recovery
			var ip := pi.position
			if not is_caught and not is_recovery:
				var dx := ball_local.x - ip.x
				var dz := ball_local.z - ip.z
				if dx * dx + dz * dz > active_sq:
					i -= 1
					continue
			item_pos = ip + global_position if off_origin else ip
			offset = ball - item_pos
			dist_sq = offset.length_squared()
		else:
			is_caught = not _caught.is_empty() and _caught.has(item)
			is_recovery = not _value.is_empty() and _value.has(item)
			item_pos = item.global_position if off_origin else item.position
			offset = ball - item_pos
			dist_sq = offset.length_squared()
		if is_recovery and not is_caught:
			_age[item] += delta
			if _age[item] >= RECOVERY_LIFE:
				expired_values.append(int(_value[item]))
				_forget(item)
				_spatial_remove(item)
				_items_remove(item)
				if pi != null:
					_bucket_remove(pi)
				_recycle(item, false)
				changed = true
				i -= 1
				continue
		if not is_caught and dist_sq > active_sq:
			i -= 1
			continue
		var distance := sqrt(dist_sq)
		if distance <= COLLECT or (is_caught and distance <= home * delta):
			var is_panel := pi == null and _panels.has(item)
			if is_recovery:
				recovered_values.append(int(_value[item]))
				recovered.emit(int(_value[item]))
			elif not _cogs.is_empty() and _cogs.has(item):
				cog_values.append(int(_cogs[item]))
			elif is_panel:
				panel_takes.append((_panels[item] as Dictionary).merged({"at": item_pos}))
				if not _panel_stacks.is_empty() and _panel_stacks.has(item):
					for stacked in _panel_stacks[item]:
						panel_takes.append((stacked as Dictionary).merged({"at": item_pos}))
			else:
				for _unit in 1 + int(_units.get(item, 0)):
					taken.append(item_pos)
			_forget(item)
			_spatial_remove(item)
			_items_remove(item)
			if pi != null:
				_bucket_remove(pi)
			_caught.erase(item)
			_recycle(item, is_panel)
			changed = true
		else:
			if distance < reach and not is_caught:
				_caught[item] = _catch_side(item)
				is_caught = true
				if pi != null:
					pi.is_caught = true
					_move_to_dynamic(pi)
			var phase: float = pi.phase if pi != null else float(_phase.get(item, 0.0))
			var is_panel := pi == null and _panels.has(item)
			if is_caught:
				var far := clampf(distance / reach, 0.0, 1.0)
				var side := Vector3(-offset.z, 0.0, offset.x)
				side = side.normalized() * float(_caught[item]) if side.length_squared() > 0.0001 else Vector3.ZERO
				var move := (offset / distance + side * ARC_SIDE * far + Vector3.UP * ARC_LIFT * far) * home * delta
				if off_origin:
					item.global_position += move
				else:
					item.position += move
				item.scale = Vector3.ONE * clampf(distance / reach, 0.45, 1.0)
				if pi != null:
					_mark_mm_dirty(pi)
				changed = true
			elif not motion_on and (pi != null or _base_y.has(item)):
				var want_y: float = pi.base_y if pi != null else float(_base_y[item])
				if item.position.y != want_y:
					item.position.y = want_y
					if pi != null:
						_mark_mm_dirty(pi)
					changed = true
			# A panel turns upright so its light column stays a column.
			if is_caught or (not motion_on and not _motion_snapped):
				if motion_on:
					var lean_t := 1.0 if is_caught else clampf(1.0 - (distance - reach) / aware_span, 0.0, 1.0)
					var spin_now := _spin * (1.0 + 0.85 * lean_t) + phase
					if is_panel:
						item.rotation = Vector3(0.0, spin_now, 0.0)
					else:
						var lean_pitch := 0.0
						var lean_roll := 0.0
						if lean_t > 0.01:
							var flat_sq := offset.x * offset.x + offset.z * offset.z
							if flat_sq > 0.001:
								var inv_flat := 0.36 * lean_t / sqrt(flat_sq)
								lean_pitch = offset.z * inv_flat
								lean_roll = -offset.x * inv_flat
						item.rotation = Vector3(spin_now * 0.7 + lean_pitch, spin_now, lean_roll)
					if pi != null:
						_mark_mm_dirty(pi)
					changed = true
				else:
					if item.rotation != Vector3.ZERO:
						item.rotation = Vector3.ZERO
						if pi != null:
							_mark_mm_dirty(pi)
						changed = true
		i -= 1
	if motion_on and not _items.is_empty():
		var total_items := _items.size()
		var stride_ok := (_idle_step % 4) == 0 if total_items > 100 else ((_idle_step % 3) == 0 if total_items > 24 else (total_items <= 16 or (_idle_step & 1) == 0))
		if stride_ok:
			var idle_budget := mini(total_items, 8 if total_items > 100 else (12 if total_items > 24 else (24 if total_items > 16 else IDLE_ANIM_BUDGET)))
			var spin_cap_sq := spin_cap * spin_cap
			var has_caught := not _caught.is_empty()
			for _step_i in idle_budget:
				if _idle_cursor >= total_items:
					_idle_cursor = 0
				var item = _items[_idle_cursor]
				_idle_cursor += 1
				var pi := item as PickupItem
				if pi != null:
					if pi.is_caught:
						continue
					var ip := pi.position
					var dx := ball_local.x - ip.x
					var dz := ball_local.z - ip.z
					var flat_sq := dx * dx + dz * dz
					if flat_sq > spin_cap_sq:
						continue
					var dy := ball_local.y - ip.y
					var d2 := flat_sq + dy * dy
					if d2 > spin_cap_sq:
						continue
					var dist := sqrt(d2)
					var phase := pi.phase
					pi.position.y = pi.base_y + sin(_spin * 1.45 + phase) * 0.11
					var lean_t := clampf(1.0 - (dist - reach) / aware_span, 0.0, 1.0)
					var spin_now := _spin * (1.0 + 0.85 * lean_t) + phase
					var lean_pitch := 0.0
					var lean_roll := 0.0
					if lean_t > 0.01 and flat_sq > 0.001:
						var inv_flat := 0.36 * lean_t / sqrt(flat_sq)
						lean_pitch = dz * inv_flat
						lean_roll = -dx * inv_flat
					pi.rotation = Vector3(spin_now * 0.7 + lean_pitch, spin_now, lean_roll)
					_mark_mm_dirty(pi)
				else:
					if has_caught and _caught.has(item):
						continue
					var item_pos: Vector3 = item.global_position if off_origin else item.position
					var offset := ball - item_pos
					var d2 := offset.length_squared()
					if d2 > spin_cap_sq:
						continue
					var dist := sqrt(d2)
					var phase := float(_phase.get(item, 0.0))
					if _base_y.has(item):
						item.position.y = float(_base_y[item]) + sin(_spin * 1.45 + phase) * 0.11
					var lean_t := clampf(1.0 - (dist - reach) / aware_span, 0.0, 1.0)
					var spin_now := _spin * (1.0 + 0.85 * lean_t) + phase
					if _panels.has(item):
						item.rotation = Vector3(0.0, spin_now, 0.0)
					else:
						var lean_pitch := 0.0
						var lean_roll := 0.0
						if lean_t > 0.01:
							var flat_sq := offset.x * offset.x + offset.z * offset.z
							if flat_sq > 0.001:
								var inv_flat := 0.36 * lean_t / sqrt(flat_sq)
								lean_pitch = offset.z * inv_flat
								lean_roll = -offset.x * inv_flat
						item.rotation = Vector3(spin_now * 0.7 + lean_pitch, spin_now, lean_roll)
	if not motion_on and not _motion_snapped and not changed:
		_motion_snapped = true
	if changed or _mm_dirty:
		_sync_multimeshes()
	return taken


# The swirl side of a caught piece: the bot's sign when it set one, else this field's catch serial,
# so the sign alternates +1, -1, ... in catch order. Runtime identity never reaches the side.
func _catch_side(item) -> float:
	if item.has_meta("bot_side"):
		return float(item.get_meta("bot_side"))
	var side := 1.0 if _catch_serial % 2 == 0 else -1.0
	_catch_serial += 1
	return side


func _forget(item) -> void:
	if not _value.is_empty():
		_value.erase(item)
	if not _age.is_empty():
		_age.erase(item)
	if not _cogs.is_empty():
		_cogs.erase(item)
	if not _units.is_empty():
		_units.erase(item)
	if not _panels.is_empty():
		_panels.erase(item)
	if not _panel_stacks.is_empty():
		_panel_stacks.erase(item)
	if not _caches.is_empty():
		_caches.erase(item)
	if not _trail.is_empty():
		_trail.erase(item)
	if not _phase.is_empty():
		_phase.erase(item)
	if not _base_y.is_empty():
		_base_y.erase(item)


# Loose scrap pieces: no recovery cluster, no gear.
func _piece_total() -> int:
	return _items.size() - _cogs.size() - _value.size() - _panels.size()


# Folds the oldest uncaught loose pieces into the newest until the field is at the cap.
func _fold_pieces() -> void:
	var over := _piece_total() - _piece_cap()
	if over <= 0:
		return
	var newest = null
	var n := _items.size()
	var i := n - 1
	while i >= 0:
		var cand = _items[i]
		var pi := cand as PickupItem
		if (pi != null and pi.kind == PickupItem.KIND_PIECE) or (pi == null and not _cogs.has(cand) and not _value.has(cand) and not _panels.has(cand)):
			newest = cand
			break
		i -= 1
	if newest == null:
		return
	var newest_units: int = int(_units.get(newest, 0))
	var write := 0
	var removed := 0
	var to_remove: Array[int] = []
	for j in n:
		var item = _items[j]
		if item == newest:
			continue
		var pi := item as PickupItem
		var skip: bool = (pi.kind != PickupItem.KIND_PIECE or pi.is_caught or (not _trail.is_empty() and _trail.has(item))) if pi != null \
			else (_cogs.has(item) or _value.has(item) or _panels.has(item) or _caught.has(item) or _trail.has(item))
		if not skip:
			newest_units += 1 + int(_units.get(item, 0))
			_forget(item)
			_spatial_remove(item)
			if pi != null:
				_bucket_remove(pi)
			_recycle(item, false)
			to_remove.append(j)
			removed += 1
			if removed >= over:
				break
	if newest_units > 0:
		_units[newest] = newest_units
	if not to_remove.is_empty():
		for k in range(to_remove.size() - 1, -1, -1):
			_items_remove_at(to_remove[k])
	var _unused_w := write


# The same for gears: the folded gear's cogs add to the newest gear's value.
func _fold_gears() -> void:
	var over := _cogs.size() - _gear_cap()
	if over <= 0:
		return
	var newest = null
	var n := _items.size()
	var i := n - 1
	while i >= 0:
		if _cogs.has(_items[i]):
			newest = _items[i]
			break
		i -= 1
	if newest == null:
		return
	var newest_cogs: int = int(_cogs[newest])
	var removed := 0
	var to_remove: Array[int] = []
	for j in n:
		var item = _items[j]
		if item != newest and _cogs.has(item):
			var pi := item as PickupItem
			var is_caught: bool = pi.is_caught if pi != null else _caught.has(item)
			if not is_caught:
				newest_cogs += int(_cogs[item])
				_forget(item)
				_spatial_remove(item)
				if pi != null:
					_bucket_remove(pi)
				_recycle(item, false)
				to_remove.append(j)
				removed += 1
				if removed >= over:
					break
	_cogs[newest] = newest_cogs
	if not to_remove.is_empty():
		for k in range(to_remove.size() - 1, -1, -1):
			_items_remove_at(to_remove[k])


func _add_cog(at: Vector3, value: int) -> void:
	_cogs[_add(at, _cog_mesh, _cog_material, PickupItem.KIND_COG)] = value


func _add_panel(at: Vector3, mesh: Mesh = null, material: Material = null) -> MeshInstance3D:
	var panel_item := _make_pickup_node(true)
	panel_item.mesh = mesh if mesh != null else _mesh
	panel_item.material_override = material if material != null else _material
	panel_item.position = at
	panel_item.visible = true
	add_child(panel_item)
	_phase[panel_item] = 0.0
	_base_y[panel_item] = at.y
	_items_append(panel_item)
	_moving_append(panel_item)
	return panel_item


func _add(at: Vector3, mesh: Mesh = null, material: Material = null, explicit_kind := -1) -> PickupItem:
	var item := _acquire_pickup()
	item._field = self
	item.rotation = Vector3.ZERO
	item.scale = Vector3.ONE
	item.is_caught = false
	item.is_recovery = false
	item.mm_slot = -1
	item.mm_dirty = false
	item.mesh = mesh if mesh != null else _mesh
	item.material_override = material if material != null else _material
	if explicit_kind >= 0:
		item.kind = explicit_kind
	elif material == _cog_material or mesh == _cog_mesh:
		item.kind = PickupItem.KIND_COG
	elif material == _cluster_material or mesh == _cluster_mesh:
		item.kind = PickupItem.KIND_RECOVERY
	else:
		item.kind = PickupItem.KIND_PIECE
	if not _pickup_mesh_cache.is_empty() and (mesh == null or mesh == _cluster_mesh):
		var qx := roundi(at.x * 1000.0)
		var qy := roundi(at.y * 1000.0)
		var qz := roundi(at.z * 1000.0)
		var h := (qx * 73856093) ^ (qy * 19349663) ^ (qz * 83492791)
		h = ((h >> 16) ^ h) * 73244475
		h = (h >> 16) ^ h
		var variant := absi(h) % PICKUP_VARIANTS.size()
		item.variant = variant
		item.mesh = _recovery_mesh_cache[variant] if mesh == _cluster_mesh else _pickup_mesh_cache[variant]
		if item.cached_variant != variant:
			item.cached_variant = variant
			item.set_meta("scrap_variant", PICKUP_VARIANTS[variant])
	elif item.cached_variant >= 0:
		item.cached_variant = -1
		if item.has_meta("scrap_variant"):
			item.remove_meta("scrap_variant")
	item.position = at
	var px := roundi(at.x * 100.0)
	var py := roundi(at.y * 100.0)
	var pz := roundi(at.z * 100.0)
	var ph := (px * 73856093) ^ (py * 19349663) ^ (pz * 83492791)
	ph = ((ph >> 16) ^ ph) * 73244475
	ph = (ph >> 16) ^ ph
	var phase_val := float(absi(ph) % 628) * 0.01
	item.phase = phase_val
	item.base_y = at.y
	item.in_grid = false
	_items_append(item)
	if item.kind == PickupItem.KIND_RECOVERY:
		_moving_append(item)
	else:
		_grid_add(item)
	_bucket_add(item)
	_mm_dirty = true
	if _batch_depth == 0:
		_sync_multimeshes()
	return item
