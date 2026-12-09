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

var _value := {}
var _age := {}
var _cogs := {}
var _units := {}
var _cog_material: Material
var _cog_mesh: Mesh
var _cluster_material: Material
var _cluster_mesh: Mesh
var _items: Array[MeshInstance3D] = []
var _hidden_pool: Array[MeshInstance3D] = []
var _offtree_pool: Array[MeshInstance3D] = []
const POOL_CAP := 320
const WARM_POOL := 160
var _caught := {}
var _phase := {}
var _base_y := {}
var _catch_serial := 0
var _material: Material
var _mesh: BoxMesh
var _spin := 0.0


func setup() -> void:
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
	_prewarm_hidden_pool(WARM_POOL)


# Scrap along a map's trail, laid to the beat (ruling cd): one piece every spacing_m of ground rolled, in phrases of
# `phrase` pieces with `rest` empty beats between, so a ball holding its speed takes them in time and the pickup ladder
# climbs once a phrase. Adds to what lay_out laid. It draws no rng and lays no gears: the same stage always has the same
# trail. A piece is a pickup like any other (1 scrap and 1 mass, and it fires the on-pickup procs), so a whole trail is
# about 100 mass, a fifth of a heft step: something to follow and hear far more than power.
func lay_trail(terrain, trail: Dictionary) -> void:
	for spot in trail_spots(trail, func(x: float, z: float) -> float: return terrain.height(x, z)):
		_trail[_add(spot + Vector3.UP * TRAIL_OVER_GROUND)] = true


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
	for item in _offtree_pool:
		if is_instance_valid(item):
			item.free()
	_offtree_pool.clear()
	_hidden_pool.clear()


func _make_pickup_node(is_panel: bool) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not is_panel:
		item.visibility_range_end = PICKUP_VIEW_END_M
		item.visibility_range_end_margin = PICKUP_VIEW_MARGIN_M
		item.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return item


func _prewarm_hidden_pool(want: int) -> void:
	var cap := maxi(0, max_pieces + max_gears - _items.size())
	var target := mini(want, cap)
	while _hidden_pool.size() < target:
		var item: MeshInstance3D = _offtree_pool.pop_back() if not _offtree_pool.is_empty() else _make_pickup_node(false)
		item.mesh = _pickup_mesh_cache[0] if not _pickup_mesh_cache.is_empty() else _mesh
		item.material_override = _material
		item.visible = false
		add_child(item)
		_hidden_pool.append(item)


func _recycle(item: MeshInstance3D, is_panel: bool) -> void:
	if is_panel or _hidden_pool.size() >= POOL_CAP or item.get_child_count() > 0:
		item.queue_free()
		return
	if _items.size() + _hidden_pool.size() >= max_pieces + max_gears:
		_detach_to_offtree(item, false)
		return
	item.visible = false
	item.scale = Vector3.ONE
	item.rotation = Vector3.ZERO
	if item.has_meta("scrap_variant"):
		item.remove_meta("scrap_variant")
	if item.has_meta("bot_side"):
		item.remove_meta("bot_side")
	_hidden_pool.append(item)


func _detach_to_offtree(item: MeshInstance3D, is_panel: bool) -> void:
	if is_panel or _offtree_pool.size() >= POOL_CAP or item.get_child_count() > 0:
		item.queue_free()
		return
	if item.get_parent() == self:
		remove_child(item)
	item.visible = true
	item.scale = Vector3.ONE
	item.rotation = Vector3.ZERO
	if item.has_meta("scrap_variant"):
		item.remove_meta("scrap_variant")
	if item.has_meta("bot_side"):
		item.remove_meta("bot_side")
	_offtree_pool.append(item)


func clear() -> void:
	for item in _items:
		_detach_to_offtree(item, _panels.has(item))
	_items.clear()
	for item in _hidden_pool:
		_detach_to_offtree(item, false)
	_hidden_pool.clear()
	_caught.clear()
	_phase.clear()
	_base_y.clear()
	_catch_serial = 0
	_value.clear()
	_age.clear()
	_cogs.clear()
	_units.clear()
	_panels.clear()
	_caches.clear()
	_trail.clear()


# Scrap pieces and recovery clusters on the field; gears and panels are counted apart.
func count() -> int:
	return _items.size() - _cogs.size() - _panels.size()


func panel_count() -> int:
	return _panels.size()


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
			pulled += 1
	return pulled


# One grey panel dropped at `at`, waiting for the ball like a gear: the panel's own kit plate, lying flat.
func drop_panel(at: Vector3, panel_id: String, jackpot := false, cache := false) -> void:
	var plate := ground_plate(panel_id)
	var item := _add(at + Vector3.UP * 1.2, plate if plate != null else _panel_mesh, _panel_material)
	if plate != null:
		item.material_override = null
	var column := MeshInstance3D.new()
	column.mesh = _cache_column if cache else _panel_column
	column.material_override = _panel_column_material
	column.position = Vector3.UP * ((CACHE_COLUMN if cache else PANEL_COLUMN) * 0.5 + 0.1)
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.add_child(column)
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
			_items.erase(item)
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
	for i in amount:
		var angle := TAU * i / float(maxi(1, amount))
		_add_cog(at + Vector3(cos(angle) * COG_RING, 1.2, sin(angle) * COG_RING), 1)
	_fold_gears()


# A Warden's cogs along the same line as its scrap, offset to one side.
func drop_cogs_line(at: Vector3, heading: Vector3, length: float, amount: int) -> void:
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	var side := flat.cross(Vector3.UP).normalized() * COG_LINE_SIDE
	for i in amount:
		var t := (i + 0.5) / float(maxi(1, amount))
		_add_cog(at + flat * length * t + side + Vector3.UP * 1.2, 1)
	_fold_gears()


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
		var item := _add(terrain.drop_point(spot.x, spot.z, 1.4) if terrain != null else spot, _cluster_mesh, _cluster_material)
		_value[item] = base + (1 if i < extra else 0)
		_age[item] = 0.0


func drop(at: Vector3, amount: int, rng: RandomNumberGenerator) -> void:
	for i in amount:
		_add(at + Vector3(rng.randf_range(-2.0, 2.0), 1.2, rng.randf_range(-2.0, 2.0)))
	_fold_pieces()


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
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	for i in amount:
		var t := (i + 0.5) / float(maxi(1, amount))
		_add(at + flat * length * t + Vector3(rng.randf_range(-1.5, 1.5), 1.2, rng.randf_range(-1.5, 1.5)))
	_fold_pieces()


# Returns where each piece was taken this tick; the run state owns the total.
func step(ball: Vector3, ball_speed: float, delta: float) -> Array[Vector3]:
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
	var active_range := maxf(maxf(reach, SPIN_RANGE), COLLECT)
	var active_sq := active_range * active_range
	var aware_reach := reach * 1.65
	var aware_span := maxf(1.0, aware_reach - reach)
	var off_origin := global_position != Vector3.ZERO
	var i := _items.size() - 1
	while i >= 0:
		var item := _items[i]
		var item_pos := item.global_position if off_origin else item.position
		var offset := ball - item_pos
		var is_caught := _caught.has(item)
		var is_recovery := _value.has(item)
		if is_recovery and not is_caught:
			_age[item] += delta
			if _age[item] >= RECOVERY_LIFE:
				expired_values.append(int(_value[item]))
				_forget(item)
				_items.remove_at(i)
				_recycle(item, false)
				i -= 1
				continue
		var dist_sq := offset.length_squared()
		if not is_caught and dist_sq > active_sq:
			i -= 1
			continue
		var distance := sqrt(dist_sq)
		if distance <= COLLECT or (is_caught and distance <= home * delta):
			var is_panel := _panels.has(item)
			if is_recovery:
				recovered_values.append(int(_value[item]))
				recovered.emit(int(_value[item]))
			elif _cogs.has(item):
				cog_values.append(int(_cogs[item]))
			elif is_panel:
				panel_takes.append((_panels[item] as Dictionary).merged({"at": item_pos}))
			else:
				for _unit in 1 + int(_units.get(item, 0)):
					taken.append(item_pos)
			_forget(item)
			_items.remove_at(i)
			_caught.erase(item)
			_recycle(item, is_panel)
		else:
			if distance < reach and not is_caught:
				_caught[item] = _catch_side(item)
				is_caught = true
			var phase := float(_phase.get(item, 0.0))
			var is_panel := _panels.has(item)
			if is_caught:
				var far := clampf(distance / reach, 0.0, 1.0)
				var side := offset.cross(Vector3.UP)
				side = side.normalized() * float(_caught[item]) if side.length_squared() > 0.0001 else Vector3.ZERO
				var move := (offset / distance + side * ARC_SIDE * far + Vector3.UP * ARC_LIFT * far) * home * delta
				if off_origin:
					item.global_position += move
				else:
					item.position += move
				item.scale = Vector3.ONE * clampf(distance / reach, 0.45, 1.0)
			elif motion_on and distance <= SPIN_RANGE and _base_y.has(item):
				var hum_bob := sin(_spin * 1.45 + phase) * 0.11
				item.position.y = float(_base_y[item]) + hum_bob
			elif not motion_on and _base_y.has(item):
				item.position.y = float(_base_y[item])
			# A panel turns upright so its light column stays a column.
			if distance <= SPIN_RANGE or is_caught:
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
				else:
					item.rotation = Vector3.ZERO
		i -= 1
	return taken


# The swirl side of a caught piece: the bot's sign when it set one, else this field's catch serial,
# so the sign alternates +1, -1, ... in catch order. Runtime identity never reaches the side.
func _catch_side(item: MeshInstance3D) -> float:
	if item.has_meta("bot_side"):
		return float(item.get_meta("bot_side"))
	var side := 1.0 if _catch_serial % 2 == 0 else -1.0
	_catch_serial += 1
	return side


func _forget(item: MeshInstance3D) -> void:
	_value.erase(item)
	_age.erase(item)
	_cogs.erase(item)
	_units.erase(item)
	_panels.erase(item)
	_caches.erase(item)
	_trail.erase(item)
	_phase.erase(item)
	_base_y.erase(item)


# Loose scrap pieces: no recovery cluster, no gear.
func _piece_total() -> int:
	return _items.size() - _cogs.size() - _value.size() - _panels.size()


# Folds the oldest uncaught loose pieces into the newest until the field is at the cap.
func _fold_pieces() -> void:
	var over := _piece_total() - max_pieces
	var newest: MeshInstance3D = null
	var i := _items.size() - 1
	while i >= 0 and newest == null:
		if not _cogs.has(_items[i]) and not _value.has(_items[i]) and not _panels.has(_items[i]):
			newest = _items[i]
		i -= 1
	var j := 0
	while over > 0 and newest != null and j < _items.size():
		var item := _items[j]
		if item == newest:
			break
		if _cogs.has(item) or _value.has(item) or _panels.has(item) or _caught.has(item) or _trail.has(item):
			j += 1
			continue
		_units[newest] = int(_units.get(newest, 0)) + 1 + int(_units.get(item, 0))
		_forget(item)
		_items.remove_at(j)
		_recycle(item, false)
		over -= 1


# The same for gears: the folded gear's cogs add to the newest gear's value.
func _fold_gears() -> void:
	var over := _cogs.size() - max_gears
	var newest: MeshInstance3D = null
	var i := _items.size() - 1
	while i >= 0 and newest == null:
		if _cogs.has(_items[i]):
			newest = _items[i]
		i -= 1
	var j := 0
	while over > 0 and newest != null and j < _items.size():
		var item := _items[j]
		if item == newest:
			break
		if not _cogs.has(item) or _caught.has(item):
			j += 1
			continue
		_cogs[newest] = int(_cogs[newest]) + int(_cogs[item])
		_forget(item)
		_items.remove_at(j)
		_recycle(item, false)
		over -= 1


func _add_cog(at: Vector3, value: int) -> void:
	_cogs[_add(at, _cog_mesh, _cog_material)] = value


func _add(at: Vector3, mesh: Mesh = null, material: Material = null) -> MeshInstance3D:
	var is_panel := material == _panel_material
	var item: MeshInstance3D
	var in_tree := false
	var reused := false
	if not is_panel and not _hidden_pool.is_empty():
		item = _hidden_pool.pop_back()
		in_tree = true
		reused = true
	elif not is_panel and not _offtree_pool.is_empty():
		item = _offtree_pool.pop_back()
		reused = true
	else:
		item = _make_pickup_node(is_panel)
	item.mesh = mesh if mesh != null else _mesh
	item.material_override = material if material != null else _material
	if not _pickup_mesh_cache.is_empty() and (mesh == null or mesh == _cluster_mesh):
		var qx := roundi(at.x * 1000.0)
		var qy := roundi(at.y * 1000.0)
		var qz := roundi(at.z * 1000.0)
		var h := (qx * 73856093) ^ (qy * 19349663) ^ (qz * 83492791)
		h = ((h >> 16) ^ h) * 73244475
		h = (h >> 16) ^ h
		var variant := absi(h) % PICKUP_VARIANTS.size()
		item.mesh = _recovery_mesh_cache[variant] if mesh == _cluster_mesh else _pickup_mesh_cache[variant]
		item.set_meta("scrap_variant", PICKUP_VARIANTS[variant])
	item.position = at
	var px := roundi(at.x * 100.0)
	var py := roundi(at.y * 100.0)
	var pz := roundi(at.z * 100.0)
	var ph := (px * 73856093) ^ (py * 19349663) ^ (pz * 83492791)
	ph = ((ph >> 16) ^ ph) * 73244475
	ph = (ph >> 16) ^ ph
	_phase[item] = float(absi(ph) % 628) * 0.01
	_base_y[item] = at.y
	if in_tree:
		item.visible = true
	else:
		item.visible = true
		add_child(item)
	if reused:
		item.reset_physics_interpolation()
	_items.append(item)
	return item
