extends Node3D

const Heavy := preload("res://src/core/heavy.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RisingAirShader := preload("res://src/world/rising_air.gdshader")
const SteamPuff := preload("res://src/world/steam_puff.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const Activities := preload("res://src/world/activities.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const DeckGround := preload("res://src/world/park/deck_ground.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Augments := preload("res://src/movement/augments.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SteelRope := preload("res://src/world/steel_rope.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const ContraptionBase := preload("res://src/world/contraption_base.gd")
const WorldFacts := preload("res://src/world/world_facts.gd")


class ContraptionBiteBody extends StaticBody3D:
	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position


const WALL_SPEED := ContraptionBase.WALL_SPEED
const DOOR_MODEL := ContraptionBase.DOOR_MODEL
const ZIP_MAST_MODEL := "res://assets/models/grapple/zip_anchor_mast.glb"
const ZIP_RING_MODEL := "res://assets/models/grapple/zip_shackle_ring.glb"
# What the ring of a cable row with a "hoop" field is made of. Without one it is plain painted metal.
const HOOP_PAINTS := {"ash": "res://assets/materials/highdraft/ash_hoop.tres"}
const MAST_PAINTS := {"iron": "res://assets/materials/highdraft/iron_mast.tres"}
const ZIP_MAST_SOCKET_Y := 10.0
const ZIP_MAST_R := 0.78
const LANDMARK_MODELS := {
	"sluice_gauge_tower": "res://assets/models/world_props/w1_sluice_gauge_tower.glb",
	"dig_bore_thumper": "res://assets/models/world_props/w2_dig_bore_thumper.glb",
	"highdraft_wind_pylon": "res://assets/models/world_props/w3_highdraft_wind_pylon.glb",
}

const CABLE_REST := ContraptionBase.CABLE_REST
const CABLE_HANG := ContraptionBase.CABLE_HANG
const CABLE_LAND_CLEAR := ContraptionBase.CABLE_LAND_CLEAR
const CABLE_GRAPPLE_BOOST := ContraptionBase.CABLE_GRAPPLE_BOOST
const BARGE_TILT := ContraptionBase.BARGE_TILT
const STRIKE_WANTS := ["strike", "strike_once"]
# A ball that rests in a dark thrower's mouth this long waits there for the storm. A faster one rolls, and is left alone.
const WAITS_S := 2.5
const RESTS_MPS := 1.0
# A ball that has fallen back before a dark thrower for this long gets the help there, not at the one further on.
const FELL_BACK_S := 3.0
const SAME_WHEEL_M := ContraptionBase.SAME_WHEEL_M
const GLAZE_GAP := 1.2

const SKIN_DIR := "res://assets/models/park/contraptions/"
const SKIN_META := "contraption_recipe"
const SKIN_ID_META := "contraption_id"
const SKINS := {
	"gauge": {"budget": "detail", "base": ["gauge"], "shells": ["gauge_detail1", "gauge_detail2"]},
	"geyser_vent": {"budget": "detail", "base": ["geyser_vent"], "shells": ["geyser_vent_detail1", "geyser_vent_detail2"]},
	"lift_platform": {"budget": "detail", "base": ["lift_platform"], "shells": ["lift_platform_detail1", "lift_platform_detail2"]},
	"cannon": {"budget": "landform", "base": ["cannon"], "shells": ["cannon_detail1", "cannon_detail2"]},
	"trebuchet": {"budget": "landform", "base": ["trebuchet"], "shells": ["trebuchet_detail1", "trebuchet_detail2"], "arm": ["trebuchet_arm"]},
	"barge": {"budget": "landform", "base": ["barge"], "shells": ["barge_detail1", "barge_detail2"]},
}
const STYLE_RECIPE := ContraptionBase.STYLE_RECIPE
const PART_VIEW_END_M := 420.0
const DIAL_VIEW_END_M := 250.0
const PART_VIEW_MARGIN_M := 30.0
const GRATE_SIZES: Array[float] = [1.0, 0.8, 0.62, 0.5]
const GRATE_GAP_M := 0.12
const GRATE_REACH_M := 1.6
const MAST_MIN_H := 1.2
const MAST_MAX_H := 55.0
const GLAZE_SLICE_USEC := 2000
# Single finish-keyed look table for glaze speed strips across all worlds (zero park-name branches).
const GLAZE_FINISHES := {
	"sluice": "res://assets/park/spillway_glaze.tres",
	"bore": "res://assets/park/bore_glaze.tres",
	"wind": "res://assets/park/wind_glaze.tres",
}
const SHEEN_STEP_M := 2.0
const SHEEN_COLS := 4
const SHEEN_LIFT := 0.16
# A piece that is lifted unevenly by more than this lies against a terrace's wall.
const SHEEN_WALL_M := 0.5

static var _landmark_scenes := {}
static var _landmark_mats := {}
static var _skin_scenes := {}
static var _loading_glbs: Array[String] = []
static var _grapple_mats := {}
static var _zip_mast_scene: PackedScene
static var _zip_ring_scene: PackedScene

signal item_built(kind: String, item: Dictionary)

var map
var ground: Callable
var cruise := 14.0
var gravity := 26.0

# Public live-synced Dictionary views for external readers (highdraft_scenery, edge_markers, tools, tests).
var barges: Array[Dictionary] = []
var lifts: Array[Dictionary] = []
var launchers: Array[Dictionary] = []
var cables: Array[Dictionary] = []
var valves: Array[Dictionary] = []
var walls: Array[Dictionary] = []
var thermals: Array[Dictionary] = []
var glazes: Array[Dictionary] = []
var tubes: Array[Dictionary] = []
var test_no_warn := false
var _cinder_mat: ShaderMaterial = null
var _cinder_glow := 0.0
var live := true
var guide_marks: GuideMarks

var _items: Array[ContraptionBase.Contraption] = []
var _barges: Array[ContraptionBase.BargeContraption] = []
var _lifts: Array[ContraptionBase.LiftContraption] = []
var _launchers: Array[ContraptionBase.LauncherContraption] = []
var _cables: Array[ContraptionBase.CableContraption] = []
var _valves: Array[ContraptionBase.ValveContraption] = []
var _thermals: Array[ContraptionBase.ThermalContraption] = []
var _glazes: Array[ContraptionBase.GlazeContraption] = []
var _tubes: Array[ContraptionBase.WaterTubeContraption] = []
var _host := ContraptionBase.ContraptionHost.new()
var _step_input := ContraptionBase.ContraptionInput.new()

var _strike: Strike
var _rests_at := ""
var _rested := 0.0
var _back_at := ""
var _back := 0.0
var _puffs: Array[SteamPuff] = []
var _ctx: Variant = null
var _gauge_mat: Material
var _needle_mat: Material
var _rust_mat: Material
var _copper_mat: Material
var _hook_mat: Material
var _bite_ring_mat: ShaderMaterial
var _cable_bite_mat: ShaderMaterial
var _mast_mat: StandardMaterial3D
var _bite_collar_mesh: ArrayMesh
var _last_ball := Vector3.ZERO
# What thins before the ball knows its place from here.
var _tells_ball := false
var _cache_rules
var _puff_rng := RandomNumberGenerator.new()
var _unbuilt: Array = []
var _glaze_job: Dictionary = {}
var _planned := {}
var _lens_tube: Node3D
var _activated := false
var _bite_collars: Array[Dictionary] = []
var _fx_clock := 0.0
var _contr_accum := 0.0


func _init() -> void:
	_puff_rng.seed = 0x50FF
	_bind_host()


func _bind_host() -> void:
	_host.owner_node = self
	_host.ram_min_per_cruise = Activities.RAM_MIN_PER_CRUISE
	_host.puff_rng = _puff_rng
	_host.cable_heads_for_another = _cable_heads_for_another
	_host.beacon_ready_color = Palette.AMBER
	_host.skin_views = _skin_views
	_host.recipe_base = _host_recipe_base
	_host.recipe_shells = _host_recipe_shells
	_host.place_effect = _host_place_effect
	_host.erosion_atlas = _host_erosion_atlas
	_host.instantiate_landmark = instantiate_landmark
	_host.instantiate_zip_ring = _instantiate_zip_ring
	_host.paint_hoop_by_name = _paint_hoop_by_name
	_host.dress_grapple_glb = _dress_grapple_glb
	_host.build_cable_mast = _build_cable_mast
	_host.dial = _dial
	_host.set_needle = _needle
	_host.puff = _puff
	_host.dashed_ring = _dashed_ring
	_host.make_bite_body = _make_bite_body
	_host.set_bite_enabled = _set_bite_enabled
	_host.attach_bite_collar = _attach_bite_collar
	_host.range_part = _host_range_part
	_host.range_tree = _host_range_tree
	_host.rising_air_mat = _rising_air_mat
	_host.painted_unshaded = _painted_unshaded
	_host.start_glaze_sheen = _host_start_glaze_sheen
	_host.ctx_field = _ctx_field
	_host.ensure_caches = _ensure_caches_for
	_host.seal_cache = _seal_cache_view
	_host.open_cache = _open_cache
	_host.watch_cache_pickup = _watch_cache_pickup
	_host.take_planned_tube = _take_planned_tube
	_host.finish_wall_build = _build_wall
	_host.drop_wall_body = _drop_wall


func _cable_heads_for_another(me: ContraptionBase.CableContraption, flat: Vector3, mine: float) -> bool:
	for other: ContraptionBase.CableContraption in _cables:
		if other != me and not other.still and other.rest <= 0.0 and other.shunned <= 0.0 \
				and other.from.distance_to(me.from) <= ContraptionBase.SAME_WHEEL_M and other.heads_along(flat) > mine + 0.01:
			return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _host != null:
			_host.clear()
		_step_input = null
		_ctx = null


func _sync_host() -> void:
	_host.map = map
	_host.ground = ground
	_host.cruise = cruise
	_host.gravity = gravity
	_host.strike = _strike
	_host.guide_marks = guide_marks
	_host.cache_rules = _cache_rules
	_host.gauge_mat = _gauge_mat
	_host.needle_mat = _needle_mat
	_host.rust_mat = _rust_mat
	_host.copper_mat = _copper_mat
	_host.hook_mat = _hook_mat
	_host.cable_bite_mat = _cable_bite_mat


static func reset_for_tests() -> void:
	settle_loads()
	_loading_glbs.clear()
	_landmark_scenes.clear()
	_landmark_mats.clear()
	_skin_scenes.clear()
	_grapple_mats.clear()
	HoopFade.reset_for_tests()
	SteelRope.reset_for_tests()
	_zip_mast_scene = null
	_zip_ring_scene = null


static func settle_loads() -> void:
	for path: String in _loading_glbs:
		if BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			var loaded := BackgroundLoads.take(path) as PackedScene
			if loaded != null:
				_store_loaded_glb(path, loaded)
	_loading_glbs.clear()


static func _request_glb(path: String) -> void:
	if AppShell.headless() or path.is_empty() or _skin_scenes.has(path) or _loading_glbs.has(path):
		return
	for lid in LANDMARK_MODELS:
		if LANDMARK_MODELS[lid] == path and _landmark_scenes.has(lid):
			return
	if ResourceLoader.exists(path):
		BackgroundLoads.request(path)
		_loading_glbs.append(path)


static func _poll_glbs() -> void:
	for path: String in _loading_glbs.duplicate():
		var status := BackgroundLoads.status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var loaded := BackgroundLoads.take(path) as PackedScene
			if loaded != null:
				_store_loaded_glb(path, loaded)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(path)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_loading_glbs.erase(path)


static func _store_loaded_glb(path: String, packed: PackedScene) -> void:
	_skin_scenes[path] = packed
	for lid in LANDMARK_MODELS:
		if LANDMARK_MODELS[lid] == path:
			_landmark_scenes[lid] = packed


static func _spec_glb_paths(spec: Dictionary) -> Array[String]:
	return ContraptionBase.glb_paths_for(spec, SKIN_DIR, LANDMARK_MODELS, SKINS)


static func _styled_solid(color: Color, emit := 0.0) -> StandardMaterial3D:
	var mat := Palette.solid(color, emit)
	mat.vertex_color_use_as_albedo = true
	return mat


static func _rising_air_mat(half_h: float, alpha := 0.48, speed := 1.9) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = RisingAirShader
	mat.set_shader_parameter("tint", Color(0.90, 0.96, 0.94, 1.0))
	mat.set_shader_parameter("alpha", alpha)
	mat.set_shader_parameter("half_height", maxf(half_h, 0.5))
	mat.set_shader_parameter("speed", speed)
	return mat


static func _painted_unshaded(color: Color, tile_m := 1.6) -> StandardMaterial3D:
	var mat := Palette.unshaded(color)
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / tile_m
	if color.a < 1.0:
		# Steam columns signal lift from the approach, not from inside.
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = 4.0
		mat.distance_fade_max_distance = 8.0
	return mat


static func steam_view() -> MeshInstance3D:
	return SteamPuff.new()


static func instantiate_landmark(landmark_id: String) -> Node3D:
	var path := String(LANDMARK_MODELS.get(landmark_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	if not _landmark_scenes.has(landmark_id):
		if _loading_glbs.has(path):
			_loading_glbs.erase(path)
			_landmark_scenes[landmark_id] = BackgroundLoads.take(path) as PackedScene
		else:
			_landmark_scenes[landmark_id] = ResourceLoader.load(path) as PackedScene
	var packed: PackedScene = _landmark_scenes.get(landmark_id)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var m := mi.mesh
		if m == null:
			continue
		for s in m.get_surface_count():
			var mat_s := m.surface_get_material(s) as StandardMaterial3D
			if mat_s == null:
				continue
			var key := mat_s.get_instance_id()
			if not _landmark_mats.has(key) or not is_instance_valid(_landmark_mats[key]):
				var copy := mat_s.duplicate() as StandardMaterial3D
				copy.vertex_color_use_as_albedo = true
				copy.metallic = 0.42
				copy.roughness = 0.44
				if copy.albedo_texture == null:
					copy.albedo_texture = Palette.painted_texture()
					copy.uv1_triplanar = true
					copy.uv1_scale = Vector3.ONE / 1.8
				_landmark_mats[key] = copy
			mi.set_surface_override_material(s, _landmark_mats[key])
	return inst


static func cable_hang(end_y: float, ground_y: float) -> float:
	return ContraptionBase.cable_hang(end_y, ground_y)


static func barge_offset(spec: Dictionary, t: float) -> float:
	return ContraptionBase.barge_offset(spec, t)


static func barge_tilt(local: Vector3, size: Vector3) -> Vector2:
	return ContraptionBase.barge_tilt(local, size)


static func sealed_wall(spec: Dictionary) -> bool:
	return ContraptionBase.sealed_wall(spec)


static func glaze_material_for(finish: String) -> Material:
	if not GLAZE_FINISHES.has(finish):
		return null
	return load(String(GLAZE_FINISHES[finish])) as Material


static func _spec_pos_xz(spec: Dictionary) -> Vector2:
	if spec.has("at"):
		var a = spec["at"]
		if a is Vector2:
			return a
		if a is Vector3:
			return Vector2(a.x, a.z)
	if spec.has("from"):
		var f = spec["from"]
		if f is Vector2:
			return f
		if f is Vector3:
			return Vector2(f.x, f.z)
	return Vector2.ZERO


func setup(map_ref, ground_ref: Callable, cruise_speed: float, g: float) -> void:
	begin(map_ref, ground_ref, cruise_speed, g)
	finish()


func begin(map_ref, ground_ref: Callable, cruise_speed: float, g: float, spawn_xz := Vector2.INF) -> void:
	map = map_ref
	ground = ground_ref
	cruise = cruise_speed
	gravity = g
	name = "Contraptions"
	_activated = false
	_bite_collars.clear()
	_host.loose_grates.clear()
	_fx_clock = 0.0
	_last_ball = Vector3(spawn_xz.x, 0.0, spawn_xz.y) if spawn_xz.is_finite() else Vector3.ZERO
	_drop_ball()
	var world_num := _world_for_map(map)
	_host.world_num = world_num
	_gauge_mat = GuideMarks.make_world_pbr_material(world_num, Palette.SAND, 0.22, 0.72, 2.2)
	_needle_mat = GuideMarks.make_world_pbr_material(world_num, Palette.CHARCOAL, 0.68, 0.48, 1.8)
	_rust_mat = GuideMarks.make_world_pbr_material(world_num, Palette.RUST, 0.34, 0.76, 2.6)
	_copper_mat = GuideMarks.make_world_pbr_material(world_num, Palette.COPPER, 0.62, 0.50, 2.4)
	_hook_mat = _styled_solid(Palette.AMBER, 1.2)
	_bite_ring_mat = GuideMarks.make_shackle_material()
	_cable_bite_mat = GuideMarks.make_thinning_shackle_material()
	_mast_mat = PropMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.STEEL, 0.25), 0.58, 0.52, 0.0, "zip_mast")
	_mast_mat.vertex_color_use_as_albedo = true
	_bite_collar_mesh = GuideMarks.shackle_mesh()
	if guide_marks != null and is_instance_valid(guide_marks):
		guide_marks.queue_free()
		guide_marks = null
	_sync_host()
	_unbuilt = map.contraptions.duplicate()
	_planned.clear()
	for spec in _unbuilt:
		if spec["kind"] == WaterTube.KIND:
			var tube := WaterTube.new()
			add_child(tube)
			tube.plan(spec, ground)
			_planned[spec["id"]] = tube
	if spawn_xz.is_finite():
		_unbuilt.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _spec_pos_xz(a).distance_squared_to(spawn_xz) < _spec_pos_xz(b).distance_squared_to(spawn_xz))
	if not AppShell.headless():
		for spec in _unbuilt:
			for path in _spec_glb_paths(spec):
				_request_glb(path)


func unbuilt() -> bool:
	return not _unbuilt.is_empty() or not _glaze_job.is_empty()


func unbuilt_count() -> int:
	return _unbuilt.size()


func is_built() -> bool:
	return _unbuilt.is_empty() and _glaze_job.is_empty()


func next_ready() -> bool:
	if not _glaze_job.is_empty():
		return true
	if not _unbuilt.is_empty() and _planned.has(_unbuilt[0]["id"]) and not _planned[_unbuilt[0]["id"]].planned():
		return false
	if _unbuilt.is_empty() or _loading_glbs.is_empty():
		return true
	_poll_glbs()
	for path in _spec_glb_paths(_unbuilt[0]):
		if _loading_glbs.has(path):
			return false
	return true


func build_next() -> void:
	if not _glaze_job.is_empty():
		_step_glaze_job(Time.get_ticks_usec() + GLAZE_SLICE_USEC)
		return
	if _unbuilt.is_empty():
		return
	if _planned.has(_unbuilt[0]["id"]) and _planned[_unbuilt[0]["id"]].build_next():
		return
	var spec: Dictionary = _unbuilt.pop_front()
	var kind := String(spec["kind"])
	var item := _build_spec(spec, true)
	if item != null:
		if _activated:
			_reset_built_item(item)
		item_built.emit(kind, item.view)


func _build_spec(spec: Dictionary, incremental := false) -> ContraptionBase.Contraption:
	# The first device pays for its guides inside the same build budget.
	if guide_marks == null:
		guide_marks = GuideMarks.new()
		add_child(guide_marks)
		guide_marks.setup(ground, _world_for_map(map))
	_sync_host()
	var planned_tube: WaterTube = _planned.get(spec.get("id"))
	var item := ContraptionBase.create(spec, planned_tube)
	if item == null:
		return null
	item.build(_host, incremental)
	_add_item(item)
	if spec.has("finish") and not spec.has("model"):
		_machine_frame(spec, item)
	return item


func _add_item(item: ContraptionBase.Contraption) -> void:
	var order := item.step_order()
	var at := _items.size()
	while at > 0 and _items[at - 1].step_order() > order:
		at -= 1
	var _err := _items.insert(at, item)
	if item is ContraptionBase.BargeContraption:
		_barges.append(item as ContraptionBase.BargeContraption)
		barges.append(item.view)
	elif item is ContraptionBase.LiftContraption:
		_lifts.append(item as ContraptionBase.LiftContraption)
		lifts.append(item.view)
	elif item is ContraptionBase.LauncherContraption:
		_launchers.append(item as ContraptionBase.LauncherContraption)
		launchers.append(item.view)
	elif item is ContraptionBase.CableContraption:
		_cables.append(item as ContraptionBase.CableContraption)
		cables.append(item.view)
	elif item is ContraptionBase.ValveContraption:
		_valves.append(item as ContraptionBase.ValveContraption)
		valves.append(item.view)
	elif item is ContraptionBase.CrackedWallContraption:
		walls.append(item.view)
	elif item is ContraptionBase.ThermalContraption:
		_thermals.append(item as ContraptionBase.ThermalContraption)
		thermals.append(item.view)
	elif item is ContraptionBase.GlazeContraption:
		_glazes.append(item as ContraptionBase.GlazeContraption)
		glazes.append(item.view)
	elif item is ContraptionBase.WaterTubeContraption:
		_tubes.append(item as ContraptionBase.WaterTubeContraption)
		tubes.append(item.view)


func _machine_frame(spec: Dictionary, item: ContraptionBase.Contraption) -> void:
	var layout := item.machine_frame_spec(_host)
	var recipe := ContraptionBase.recipe_of(spec)
	var finish := String(spec["finish"])
	if bool(layout.get("over_sky", false)):
		# A rope that hangs over the cloud has no ground for its machine.
		var _made := RecipeProps.place_effect(self, map.title, "contraption", spec["id"], layout["effect_at"] as Vector3)
		return
	var at: Vector3 = layout.get("at", Vector3.ZERO) as Vector3
	var parent: Node3D = layout.get("parent", self) as Node3D
	var width := float(layout.get("width", 1.1))
	var height := float(layout.get("height", 1.45))
	var kit := IndustrialKit.new()
	var head := Vector3.UP * height
	for side: float in [-1.0, 1.0]:
		kit.pier(head + Vector3.RIGHT * side * width, -0.55, 0.34)
	IndustrialKit.beam(kit.paint, head - Vector3.RIGHT * width, head + Vector3.RIGHT * width, 0.42)
	if bool(layout.get("rails", false)):
		for i: int in range(-3, 4):
			PropMeshes.bevel_box(kit.steel, Vector3(i * 0.35, 0.85, 0.0), Vector3(0.29, 0.92, 1.25))
	var frame := kit.mount(parent, recipe, finish, at)
	var offset := Vector3(width, 0.0, 0.28) if recipe == "gauge" else Vector3(0.0, height, 0.0)
	var scale := 0.58 if recipe == "gauge" else 0.42
	_skin_views(spec, recipe, frame, Transform3D(Basis.from_scale(Vector3.ONE * scale), offset), "base", false)
	if layout.has("effect_at"):
		item.view["effects"] = RecipeProps.place_effect(self, map.title, "contraption", spec["id"], layout["effect_at"] as Vector3)


func _reset_built_item(item: ContraptionBase.Contraption) -> void:
	_sync_host()
	item.reset(_host)
	if item.has_sealed_cache():
		_ensure_caches_for(item.spec)
		_seal_cache(item)


func finish() -> void:
	settle_loads()
	if not _glaze_job.is_empty():
		_step_glaze_job(-1)
	while not _unbuilt.is_empty():
		var spec: Dictionary = _unbuilt.pop_front()
		var item := _build_spec(spec, false)
		if _activated and item != null:
			_reset_built_item(item)
	if not _glaze_job.is_empty():
		_step_glaze_job(-1)
	if _cache_rules == null:
		_setup_caches()
	if not _activated:
		reset()
		_activated = true


func _sealed_items() -> Array[ContraptionBase.Contraption]:
	var out: Array[ContraptionBase.Contraption] = []
	for item: ContraptionBase.Contraption in _items:
		if item.has_sealed_cache():
			out.append(item)
	return out


func _ensure_caches_for(spec: Dictionary) -> void:
	if _cache_rules == null:
		_setup_caches()
	elif spec.has("codex"):
		_cache_rules.ctx.codex.declare(spec["codex"])


func _setup_caches() -> void:
	var sealed := _sealed_items()
	if sealed.is_empty():
		return
	var owner_node := get_parent()
	while owner_node != null and not "ctx" in owner_node:
		owner_node = owner_node.get_parent()
	if owner_node == null or owner_node.get("ctx") == null:
		return
	_cache_rules = Activities.new()
	_cache_rules.ctx = owner_node.get("ctx")
	_cache_rules.set_physics_process(false)
	add_child(_cache_rules)
	_host.cache_rules = _cache_rules
	for item: ContraptionBase.Contraption in sealed:
		if item.spec.has("codex"):
			_cache_rules.ctx.codex.declare(item.spec["codex"])


func bind_strike(strike) -> void:
	_strike = strike
	_host.strike = strike


func _next_thrower(ball: Vector3, dark_only := false) -> ContraptionBase.LauncherContraption:
	var next: ContraptionBase.LauncherContraption = null
	var distance := INF
	for l: ContraptionBase.LauncherContraption in _launchers:
		if l.wants not in STRIKE_WANTS:
			continue
		if dark_only and _strike.powered(l.id):
			continue
		var d := ball.distance_squared_to(l.mouth)
		if l.is_behind(ball) or d >= distance:
			continue
		distance = d
		next = l
	return next


# The storm lights one dark thrower for a ball that found no bolt. A ball that has gone past that one gets the next,
# one that has fallen back before another gets it there, and so does one that rests in the mouth of another.
func pass_on_rescue(ball: Vector3, velocity: Vector3, delta: float) -> void:
	var mouth := _dark_mouth(ball)
	if mouth.is_empty() or mouth != _rests_at or velocity.length() >= RESTS_MPS:
		_rested = 0.0
	else:
		# The last second is the warning, and it runs only when the storm is ready to strike.
		_rested = minf(_rested + delta, WAITS_S if _strike.storm_ready() else WAITS_S - Strike.HUM_S)
	_rests_at = mouth
	if _has_rested() or _has_fallen_back(ball, mouth, delta) or _launchers.any(func(l: ContraptionBase.LauncherContraption) -> bool: return l.id == _strike.rescued() and l.is_behind(ball)):
		_strike.rescue("")


# While the storm is about to light the thrower the ball rests in: the share of the warning still to run, from 1 to 0.
# Below 0 it warns of nothing.
func storm_warning() -> float:
	var warned := _rested - (WAITS_S - Strike.HUM_S)
	return clampf(1.0 - warned / Strike.HUM_S, 0.0, 1.0) if warned > Strike.CLOCK_EPS else -1.0


# The clock runs on while the ball rolls through the mouth, but the help moves only once it is out of there.
func _has_fallen_back(ball: Vector3, mouth: String, delta: float) -> bool:
	var next := _next_thrower(ball)
	var id := "" if _strike.rescued().is_empty() or next == null or next.is_shut() or _strike.powered(next.id) else next.id
	_back = _back + delta if id == _back_at and not id.is_empty() else 0.0
	_back_at = id
	return _back + Strike.CLOCK_EPS >= FELL_BACK_S and mouth.is_empty()


func _has_rested() -> bool:
	return _rested + Strike.CLOCK_EPS >= WAITS_S


# No thrower is lit under a ball that rolls: the storm holds back until the ball is out of the mouth or has rested there.
func rescue_thrower(ball: Vector3) -> Vector3:
	var here := _dark_mouth(ball)
	if not here.is_empty() and not _has_rested():
		return Vector3.INF
	var next: ContraptionBase.LauncherContraption = _next_thrower(ball, true) if here.is_empty() else _launcher_by_id(here)
	if next == null:
		return Vector3.INF
	_strike.rescue(next.id)
	_rested = 0.0
	return next.mouth


func _launcher_by_id(id: String) -> ContraptionBase.LauncherContraption:
	for l: ContraptionBase.LauncherContraption in _launchers:
		if l.id == id:
			return l
	return null


# As near as the lit ring would take the ball.
func _dark_mouth(ball: Vector3) -> String:
	for l: ContraptionBase.LauncherContraption in _launchers:
		if l.wants in STRIKE_WANTS and not _strike.powered(l.id) and not l.is_shut() \
				and ContraptionBase.at_mouth(ball, l.mouth, l.radius + Tuning.RADIUS):
			return l.id
	return ""


func strike_target(ball: Vector3) -> Vector3:
	if _strike == null:
		return Vector3.INF
	var next := _next_thrower(ball)
	if next == null:
		return Vector3.INF
	var mouth := next.mouth
	if _strike.powered(next.id):
		return mouth
	var needle: Vector3 = _strike.needle()
	if needle.is_finite() and (needle - ball).dot(mouth - ball) > 0.0 and needle.distance_to(mouth) < ball.distance_to(mouth):
		return needle
	return mouth


func reset() -> void:
	_strike = null
	_rests_at = ""
	_rested = 0.0
	_back_at = ""
	_back = 0.0
	_host.cable_ride = null
	_sync_host()
	for item: ContraptionBase.Contraption in _items:
		item.reset(_host)
	for item: ContraptionBase.Contraption in _sealed_items():
		_seal_cache(item)
	_host.slams.clear()
	_lens_tube = null
	_host.tube_ball = Vector3.INF
	for p: SteamPuff in _puffs:
		p.free()
	_puffs.clear()
	for child in get_children():
		if child is GPUParticles3D:
			child.free()
	_host.thermal_quiet = 0.0
	_host.glaze_quiet = 0.0
	if _glazes.any(func(g: ContraptionBase.GlazeContraption) -> bool: return g.spilt):
		_items.assign(_items.filter(func(i: ContraptionBase.Contraption) -> bool: return not (i is ContraptionBase.GlazeContraption and (i as ContraptionBase.GlazeContraption).spilt)))
		_glazes.assign(_glazes.filter(func(g: ContraptionBase.GlazeContraption) -> bool: return not g.spilt))
		glazes.assign(glazes.filter(func(g: Dictionary) -> bool: return not g.has("spilt")))
	if map.get_script().resource_path == "res://src/world/map_reach.gd":
		load("res://src/presentation/spillway_scenery.gd").dress_props(self)


static func _base_map(m) -> Variant:
	while m != null and "source" in m and m.source != null:
		m = m.source
	return m


func _seal_cache(item: ContraptionBase.Contraption) -> void:
	if _cache_rules == null:
		return
	var d := item.view
	if is_instance_valid(d.get("cache_site")):
		(d["cache_site"] as Node).free()
	d.erase("cache_site")
	if _base_map(_cache_rules.ctx.terrain.map()) != _base_map(map):
		return
	var cache: Dictionary = item.spec["cache"]
	var room := {}
	if cache.has("face"):
		room["face"] = cache["face"]
	var s = _cache_rules._build("cracked_cache", cache["at"], room)
	s.wall.free()
	s.wall = null
	s.view.hide()
	s.set_meta("sealed", item.id)
	d["cache_site"] = s
	if _cache_rules.stand_as_left(s, "cache/" + item.id):
		item.stand_unsealed(_host)


func _seal_cache_view(d: Dictionary) -> void:
	for item: ContraptionBase.Contraption in _items:
		if is_same(item.view, d):
			_seal_cache(item)
			return


func _open_cache(d: Dictionary, at: Vector3, out: WorldFacts.ContraptionFrame) -> void:
	if _cache_rules == null or not d.has("cache_site"):
		return
	var s = d["cache_site"]
	var world = _cache_rules.ctx.root.get("world") if _cache_rules.ctx.root != null else null
	_cache_rules.piece_owner = world.get("activities") if world != null else null
	_cache_rules._finish(s, s.pedestal)
	if (d["spec"] as Dictionary).has("codex"):
		out.add_codex(String((d["spec"]["codex"] as Dictionary)["id"]), at)


func _watch_cache_pickup(site: Node, ball: Vector3) -> void:
	if _cache_rules != null:
		_cache_rules._watch_pickup(site, ball)


func _build_wall(wall: ContraptionBase.CrackedWallContraption, _foot: Vector3) -> void:
	Heavy.mark(wall.body, "rock", wall.size.y, Heavy.views(wall.body), true)
	wall.home = wall.body.position
	wall.view = {"spec": wall.spec, "body": wall.body, "home": wall.home, "broken": false,
		"bite_body": wall.bite, "bite_collar": wall.collar}
	if wall.shatter.is_valid():
		wall.view["shatter"] = wall.shatter
	if wall.wreck != null:
		wall.view["wreck"] = wall.wreck


func _drop_wall(wall: ContraptionBase.CrackedWallContraption, along: Vector3) -> void:
	wall.broken = true
	wall.view["broken"] = true
	if wall.shatter.is_valid():
		wall.shatter.call(wall.body.global_transform, along)
	if wall.wreck != null:
		wall.wreck.visible = true
	wall.body.position = wall.home + Vector3.DOWN * 400.0
	wall.body.visible = false
	_set_bite_enabled(wall.bite, false)
	if wall.collar != null:
		wall.collar.visible = false


func note_slam(at: Vector3) -> void:
	_host.slams.append(at)


func in_tube(ball: Vector3) -> bool:
	return live and _tubes.any(func(t: ContraptionBase.WaterTubeContraption) -> bool: return t.contains(ball))


func step_typed(delta: float, ball: Vector3, velocity: Vector3, kit, riding: bool, steering := false, held := Vector3.ZERO) -> WorldFacts.ContraptionFrame:
	_sync_host()
	var was := _last_ball
	_last_ball = ball
	if ball.is_finite():
		_tells_ball = true
		HoopFade.set_ball(ball, Tuning.RADIUS)
	else:
		_drop_ball()
	_host.since_ride = 0.0 if riding else _host.since_ride + delta
	if not _host.loose_grates.is_empty():
		_seat_grates()
	_host.thermal_quiet = maxf(0.0, _host.thermal_quiet - delta)
	_step_input.delta = delta
	_step_input.ball = ball
	_step_input.was_ball = was
	_step_input.velocity = velocity
	_step_input.planar = Vector2(velocity.x, velocity.z).length()
	_step_input.kit = kit
	_step_input.riding = riding
	_step_input.steering = steering
	_step_input.held = held
	_step_input.glazed = false
	_step_input.lens_tube = null
	var frame := WorldFacts.ContraptionFrame.new()
	for item: ContraptionBase.Contraption in _items:
		item.step(_host, _step_input, frame)
	# Once it is known whether a cable takes the ball: no arrow calls a ball that rides or hangs on the hoop by its hook.
	for c: ContraptionBase.CableContraption in _cables:
		c.step_vane(delta, ball, velocity, _step_input.riding)
	if not _step_input.riding:
		if not _step_input.glazed:
			_host.glaze_quiet = 0.0
		else:
			_host.glaze_quiet -= delta
			if _host.glaze_quiet <= 0.0:
				_host.glaze_quiet = GLAZE_GAP
				frame.add_fact("glaze_skim", ball)
	if _step_input.lens_tube != _lens_tube:
		_lens_tube = _step_input.lens_tube
		frame.set_lens_room(_lens_tube)
	_host.tube_ball = ball
	_host.slams.clear()
	return frame


func step(delta: float, ball: Vector3, velocity: Vector3, kit, riding: bool, steering := false, held := Vector3.ZERO) -> Array:
	return step_typed(delta, ball, velocity, kit, riding, steering, held).to_dicts()


func set_cinder_glow(glow: float) -> void:
	if _cinder_mat == null or is_equal_approx(glow, _cinder_glow):
		return
	_cinder_glow = glow
	_cinder_mat.set_shader_parameter("glow", glow)


func steam(at: Vector3) -> void:
	_puff(at + Vector3.UP * 0.5, 2.5)


func steam_cloud(at: Vector3, size: float) -> void:
	_puff(at, size)


func _host_start_glaze_sheen(strips: Array, finish: String, ends_at_walls: bool, incremental: bool) -> void:
	if not GLAZE_FINISHES.has(finish):
		return
	if not _glaze_job.is_empty():
		_step_glaze_job(-1)
	_start_glaze_sheen(strips, finish, ends_at_walls)
	_step_glaze_job(Time.get_ticks_usec() + GLAZE_SLICE_USEC if incremental else -1)


static func _group_glaze_chains(strips: Array) -> Array:
	var chains: Array = []
	var cur: Array = []
	for s_var in strips:
		var s: Dictionary = s_var
		if not cur.is_empty():
			var prev: Dictionary = cur[cur.size() - 1]
			var p_end: Vector2 = (prev["centre"] as Vector2) + (prev["along"] as Vector2) * float(prev["half"])
			var s_start: Vector2 = (s["centre"] as Vector2) - (s["along"] as Vector2) * float(s["half"])
			var dot_a := (prev["along"] as Vector2).dot(s["along"] as Vector2)
			if p_end.distance_to(s_start) > 22.0 or dot_a < 0.25:
				chains.append(_sample_glaze_chain(cur))
				cur = []
		cur.append(s)
	if not cur.is_empty():
		chains.append(_sample_glaze_chain(cur))
	return chains


static func _catmull_rom(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _sample_glaze_chain(chain_strips: Array) -> Dictionary:
	var ctrl_p: Array[Vector2] = []
	var ctrl_in: Array[float] = []
	var ctrl_out: Array[float] = []
	var first: Dictionary = chain_strips[0]
	ctrl_p.append((first["centre"] as Vector2) - (first["along"] as Vector2) * float(first["half"]))
	ctrl_in.append(float(first["inner"]))
	ctrl_out.append(float(first["outer"]))
	for s_var in chain_strips:
		var s: Dictionary = s_var
		ctrl_p.append(s["centre"] as Vector2)
		ctrl_in.append(float(s["inner"]))
		ctrl_out.append(float(s["outer"]))
	var last: Dictionary = chain_strips[chain_strips.size() - 1]
	ctrl_p.append((last["centre"] as Vector2) + (last["along"] as Vector2) * float(last["half"]))
	ctrl_in.append(float(last["inner"]))
	ctrl_out.append(float(last["outer"]))
	var pts: Array[Vector2] = []
	var ins: Array[float] = []
	var outs: Array[float] = []
	var n_ctrl := ctrl_p.size()
	for i in n_ctrl - 1:
		var p1 := ctrl_p[i]
		var p2 := ctrl_p[i + 1]
		var p0 := p1 - (p2 - p1) if i == 0 else ctrl_p[i - 1]
		var p3 := p2 + (p2 - p1) if i + 2 >= n_ctrl else ctrl_p[i + 2]
		var seg_len := p1.distance_to(p2)
		var steps := maxi(1, ceili(seg_len / SHEEN_STEP_M))
		var start_k := 0 if i == 0 else 1
		for k in range(start_k, steps + 1):
			var t := float(k) / float(steps)
			pts.append(_catmull_rom(p0, p1, p2, p3, t))
			ins.append(lerpf(ctrl_in[i], ctrl_in[i + 1], t))
			outs.append(lerpf(ctrl_out[i], ctrl_out[i + 1], t))
	var arcs: Array[float] = [0.0]
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
		arcs.append(total)
	return {"pts": pts, "ins": ins, "outs": outs, "arcs": arcs, "total": total}


func _start_glaze_sheen(strips: Array, finish_name: String, ends_at_walls := false) -> void:
	_glaze_job = {
		"deck": DeckGround.without_terraces(map.park["park_rows"], ground) if ends_at_walls else Callable(),
		"child_index": get_child_count(),
		"chains": _group_glaze_chains(strips),
		"finish": finish_name,
		"phase": "build",
		"chain_idx": 0,
		"side_idx": 0,
		"row_idx": 0,
		"row_base": 0,
		"verts": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"uv2s": PackedVector2Array(),
		"indices": PackedInt32Array(),
	}


# Whether this piece of canvas hangs on the wall of a terrace, or is cut by it.
static func _climbs_wall(corners: Array[Vector3], deck: Callable) -> bool:
	var least := INF
	var most := -INF
	for at in corners:
		var up: float = at.y - (deck.call(at.x, at.z, SHEEN_LIFT) as Vector3).y
		least = minf(least, up)
		most = maxf(most, up)
	return most - least > SHEEN_WALL_M


func _step_glaze_job(deadline: int) -> void:
	if _glaze_job.is_empty():
		return
	var chains: Array = _glaze_job["chains"]
	var verts: PackedVector3Array = _glaze_job["verts"]
	var normals: PackedVector3Array = _glaze_job["normals"]
	var uvs: PackedVector2Array = _glaze_job["uvs"]
	var uv2s: PackedVector2Array = _glaze_job["uv2s"]
	var indices: PackedInt32Array = _glaze_job["indices"]
	var deck: Callable = _glaze_job["deck"]
	if String(_glaze_job.get("phase", "build")) == "build":
		var cols := SHEEN_COLS
		var stride := cols + 1
		while int(_glaze_job["chain_idx"]) < chains.size():
			var chain: Dictionary = chains[int(_glaze_job["chain_idx"])]
			var pts: Array = chain["pts"]
			var ins: Array = chain["ins"]
			var outs: Array = chain["outs"]
			var arcs: Array = chain["arcs"]
			var total := float(chain["total"])
			var n_pts := pts.size()
			if n_pts >= 2:
				while int(_glaze_job["side_idx"]) < 2:
					var sign_v := -1.0 if int(_glaze_job["side_idx"]) == 0 else 1.0
					var ri := int(_glaze_job["row_idx"])
					var prev_base := int(_glaze_job["row_base"])
					while ri < n_pts:
						var p: Vector2 = pts[ri]
						var p_prev: Vector2 = pts[maxi(0, ri - 1)]
						var p_next: Vector2 = pts[mini(n_pts - 1, ri + 1)]
						var tan_v := p_next - p_prev
						var along := tan_v.normalized() if tan_v.length_squared() > 0.00001 else Vector2.DOWN
						var side := Vector2(along.y, -along.x) * sign_v
						var inner := float(ins[ri])
						var outer := float(outs[ri])
						var arc_m := float(arcs[ri])
						var end_m := minf(arc_m, total - arc_m)
						var row_base := verts.size()
						for c in stride:
							var across := float(c) / float(cols)
							var v_dist := lerpf(inner, outer, across)
							var wp := p + side * v_dist
							verts.append(ground.call(wp.x, wp.y, SHEEN_LIFT) as Vector3)
							normals.append(Vector3.UP)
							uvs.append(Vector2(across, arc_m))
							# Two halves that meet on the middle line have no edge there.
							var side_m := minf(v_dist - inner if inner > 0.0 else INF, outer - v_dist)
							uv2s.append(Vector2(minf(side_m, end_m), sign_v * v_dist))
						if ri > 0:
							for c in cols:
								var a := prev_base + c
								var b := prev_base + c + 1
								var d := row_base + c
								var e := row_base + c + 1
								if deck.is_valid() and _climbs_wall([verts[a], verts[b], verts[d], verts[e]], deck):
									var first := verts.size()
									for corner: int in [a, b, d, e]:
										verts.append(deck.call(verts[corner].x, verts[corner].z, SHEEN_LIFT) as Vector3)
										normals.append(Vector3.UP)
										uvs.append(uvs[corner])
										uv2s.append(uv2s[corner])
									a = first
									b = first + 1
									d = first + 2
									e = first + 3
								for tri in [[a, b, d], [b, e, d]]:
									var i0: int = tri[0]
									var i1: int = tri[1]
									var i2: int = tri[2]
									var cross := (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
									if cross.y > 0.0:
										var tmp_i := i1
										i1 = i2
										i2 = tmp_i
										cross = -cross
									var n := (-cross).normalized() if cross.length_squared() > 0.00001 else Vector3.UP
									indices.append(i0)
									indices.append(i1)
									indices.append(i2)
									normals[i0] = n
									normals[i1] = n
									normals[i2] = n
						prev_base = row_base
						ri += 1
						if (ri & 3) == 0 and deadline >= 0 and Time.get_ticks_usec() >= deadline:
							_glaze_job["row_idx"] = ri
							_glaze_job["row_base"] = prev_base
							_glaze_job["verts"] = verts
							_glaze_job["normals"] = normals
							_glaze_job["uvs"] = uvs
							_glaze_job["uv2s"] = uv2s
							_glaze_job["indices"] = indices
							return
					_glaze_job["side_idx"] = int(_glaze_job["side_idx"]) + 1
					_glaze_job["row_idx"] = 0
					_glaze_job["row_base"] = 0
			_glaze_job["chain_idx"] = int(_glaze_job["chain_idx"]) + 1
			_glaze_job["side_idx"] = 0
			_glaze_job["row_idx"] = 0
			_glaze_job["row_base"] = 0
		_glaze_job["phase"] = "commit"
		_glaze_job["verts"] = verts
		_glaze_job["normals"] = normals
		_glaze_job["uvs"] = uvs
		_glaze_job["uv2s"] = uv2s
		_glaze_job["indices"] = indices
		if deadline >= 0:
			return
	var finish := String(_glaze_job["finish"])
	var mat := glaze_material_for(finish)
	if not verts.is_empty() and not indices.is_empty() and mat != null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var band := MeshInstance3D.new()
		band.name = "GlazeSheen"
		band.mesh = mesh
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		band.set_meta("glaze_finish", finish)
		if finish != "sluice":
			band.material_override = mat
		add_child(band)
		# The machine frame can arrive first when the sheen spans several slices.
		move_child(band, mini(int(_glaze_job["child_index"]), get_child_count() - 1))
	_glaze_job.clear()


# A slick that was not there at the start, such as spilt dye. A reset dries it up.
func add_slick(strip: Array, push: float, cap: float) -> void:
	_sync_host()
	var item := ContraptionBase.GlazeContraption.new({"kind": "glaze", "strips": [strip], "push": push, "cap": cap})
	item.spilt = true
	item.build(_host, false)
	_add_item(item)


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if _puffs.is_empty() and root != null and bool(root.get_meta("crowd_paced", false)):
		_contr_accum += delta
		if _contr_accum < 0.032:
			return
		delta = _contr_accum
		_contr_accum = 0.0
	else:
		_contr_accum = 0.0
	for p in _puffs.duplicate():
		if not p.step(delta):
			p.queue_free()
			_puffs.erase(p)
	for item: ContraptionBase.Contraption in _items:
		item.process_visual(delta)
	step_sightline_motion(delta)


# Only the park in play is stepped. One that stands ready beside it, or was left, leaves the ball's place alone.
func _drop_ball() -> void:
	if _tells_ball:
		_tells_ball = false
		HoopFade.set_ball(Vector3.ZERO, 0.0)


func step_sightline_motion(delta: float) -> void:
	if MotionPrefs.reduced_motion or delta <= 0.0:
		return
	_fx_clock += delta
	if guide_marks != null and is_instance_valid(guide_marks):
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		guide_marks.update(_last_ball, cam, delta)
	var cam_pos := Vector3.ZERO
	var cam_fwd := Vector3.FORWARD
	var has_cam := false
	if is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			cam_pos = cam.global_position
			cam_fwd = -cam.global_basis.z
			has_cam = true
	for entry in _bite_collars:
		var collar = entry["node"]
		if collar == null or not is_instance_valid(collar):
			continue
		var cnode := collar as GeometryInstance3D
		if not cnode.visible:
			continue
		# Gentle hanging shackle sway (reduced_motion already returned early above).
		var phase := float(entry["phase"])
		cnode.rotation.y = sin(_fx_clock * 0.72 + phase) * 0.35 + phase
		cnode.rotation.z = sin(_fx_clock * 1.15 + phase * 1.3) * 0.07
		cnode.scale = Vector3.ONE * float(entry["base_scale"])
		var focus := 0.0
		var pos := cnode.global_position
		var dist := _last_ball.distance_to(pos)
		if dist <= 46.0:
			var reach_w := 1.0 - smoothstep(26.0, 46.0, dist)
			var aim_w := 1.0
			if has_cam:
				var to_hook := pos - cam_pos
				if to_hook.length_squared() > 0.01:
					aim_w = smoothstep(0.80, 0.96, cam_fwd.dot(to_hook.normalized()))
			focus = reach_w * aim_w
		cnode.set_instance_shader_parameter("focus", focus)


func _exit_tree() -> void:
	_drop_ball()


static func _skin_views(spec: Dictionary, recipe: String, parent: Node3D, xform: Transform3D, part := "base", shells := true) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var row: Dictionary = SKINS.get(recipe, {})
	if row.is_empty() or not row.has(part):
		return out
	var files: Array = []
	for file: String in row[part]:
		files.append([file, 0])
	if shells:
		for file: String in row["shells"]:
			files.append([file, files.size() - row[part].size() + 1])
	for entry: Array in files:
		if not ResourceLoader.exists(SKIN_DIR + String(entry[0]) + ".glb"):
			push_warning("contraptions: %s missing, %s draws its primitive" % [entry[0], spec.get("id", "")])
			return out
	var ranges := ParkRecipes.ranges(String(row["budget"]))
	for entry: Array in files:
		var glb_path := SKIN_DIR + String(entry[0]) + ".glb"
		var packed: PackedScene = _skin_scenes.get(glb_path)
		if packed == null:
			if _loading_glbs.has(glb_path):
				_loading_glbs.erase(glb_path)
				packed = BackgroundLoads.take(glb_path) as PackedScene
			else:
				packed = load(glb_path) as PackedScene
			if packed != null:
				_skin_scenes[glb_path] = packed
		if packed == null:
			continue
		var scene := packed.instantiate()
		for source: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			if source.mesh == null:
				continue
			var view := MeshInstance3D.new()
			view.name = "Skin_%s_%s" % [recipe, source.name]
			view.mesh = source.mesh
			for i in source.mesh.get_surface_count():
				var original := source.mesh.surface_get_material(i)
				var material := RecipeProps.slot_material(String(original.resource_name) if original != null else "")
				if material != null:
					view.set_surface_override_material(i, material)
			# Tall launcher gauges sit right beside the rolling line.
			if recipe == "gauge":
				view.add_to_group(HordeCover.HULL_GROUP)
				HordeCover.NearLens.stand(view)
			view.set_meta(SKIN_META, recipe)
			view.set_meta(SKIN_ID_META, String(spec.get("id", "")))
			view.set_meta(RecipeProps.META_FADE, true)
			parent.add_child(view)
			view.transform = xform * RecipeProps.relative_transform(source, scene)
			var shell_index := int(entry[1])
			if shell_index == 0:
				view.visibility_range_end = float(ranges.get("base_end", 0.0))
				view.visibility_range_end_margin = float(ranges.get("base_margin", 0.0))
				view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				var shell_ranges: Array = ranges.get("shells", [])
				var sr: Array = shell_ranges[shell_index - 1] if shell_index - 1 < shell_ranges.size() else [0.0, 0.0]
				view.visibility_range_end = float(sr[0])
				view.visibility_range_end_margin = float(sr[1])
				view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			out.append(view)
		scene.free()
	return out


static func _range_part(view: GeometryInstance3D, end_m := PART_VIEW_END_M) -> void:
	if view == null or view.visibility_range_end > 0.0:
		return
	view.visibility_range_end = end_m
	view.visibility_range_end_margin = PART_VIEW_MARGIN_M
	view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _range_tree(root: Node, end_m := PART_VIEW_END_M) -> void:
	if root == null:
		return
	if root is GeometryInstance3D:
		_range_part(root as GeometryInstance3D, end_m)
	for child in root.get_children():
		_range_tree(child, end_m)


func _host_range_part(view: Variant, end_m: float) -> void:
	if view is GeometryInstance3D:
		var geo: GeometryInstance3D = view
		_range_part(geo, PART_VIEW_END_M if end_m < 0.0 else end_m)


func _host_range_tree(root: Node, end_m: float) -> void:
	_range_tree(root, PART_VIEW_END_M if end_m < 0.0 else end_m)


func _host_recipe_base(recipe: String, parent: Node3D, xform: Transform3D) -> Array:
	return RecipeProps.base(recipe, parent, xform)


func _host_recipe_shells(recipe: String, parent: Node3D, xform: Transform3D) -> void:
	RecipeProps.shells(recipe, parent, xform)


func _host_place_effect(spec_id: String, at: Vector3) -> Array:
	return RecipeProps.place_effect(self, map.title, "contraption", spec_id, at)


func _host_erosion_atlas() -> Texture2D:
	return FxLibrary.erosion_atlas()


func _instantiate_zip_ring() -> Node3D:
	if _zip_ring_scene == null and ResourceLoader.exists(ZIP_RING_MODEL):
		_zip_ring_scene = load(ZIP_RING_MODEL) as PackedScene
	return _zip_ring_scene.instantiate() as Node3D if _zip_ring_scene != null else null


func _paint_hoop_by_name(ring: Node3D, hoop_name: String) -> void:
	_paint_hoop(ring, load(String(HOOP_PAINTS[hoop_name])) as Material)


func _take_planned_tube(id: String) -> WaterTube:
	var tube: WaterTube = _planned[id]
	return tube


func on_barge(b: Dictionary, ball: Vector3) -> bool:
	var body: AnimatableBody3D = b["body"]
	var size: Vector3 = b["spec"]["size"]
	var local := ball - body.global_position
	return absf(local.x) <= size.x * 0.5 + 0.5 and absf(local.z) <= size.z * 0.5 + 0.5 \
		and local.y > size.y * 0.5 and local.y < size.y * 0.5 + 1.8


func barge_position(index: int) -> Vector3:
	return _barges[index].body.global_position


# Weighed lifts within `reach` of a fight throw nobody while it is on. Their plates are dark and their rims gone, or they
# would be the brightest target on the ground. One that is aimed for somebody keeps working.
func still_lifts(near: Vector3, reach: float, still: bool) -> void:
	_sync_host()
	for l: ContraptionBase.LiftContraption in _lifts:
		if l.weigh.is_empty() or Vector2(l.home.x - near.x, l.home.z - near.z).length() > reach:
			continue
		l.set_still(_host, still and l.aim.is_empty())


# Where a waiting lift throws whoever rolls onto it, and which way they land rolling. An empty heading disarms it.
# Says where its plate is, or INF when this map has no such lift.
func aim_lift(id: String, to: Vector3, heading: Vector3) -> Vector3:
	_sync_host()
	for l: ContraptionBase.LiftContraption in _lifts:
		if l.id == id:
			return l.aim_at(_host, to, heading)
	return Vector3.INF


func lift_top(index: int) -> float:
	return _lifts[index].top_y()


# A shut launcher wears a lid and throws nobody. Its steam, its ring and its painted landing are gone meanwhile.
func shut_launcher(id: String, shut: bool) -> void:
	_sync_host()
	for l: ContraptionBase.LauncherContraption in _launchers:
		if l.id == id:
			l.set_shut(_host, shut)


func valve_open(id: String) -> bool:
	return _valves.any(func(v: ContraptionBase.ValveContraption) -> bool: return v.id == id and v.open)


# The ball has touched something it can roll on, so every column carries it afresh.
func rest_air() -> void:
	for t: ContraptionBase.ThermalContraption in _thermals:
		t.rest_air()


func _resolve_ctx() -> Variant:
	if _ctx != null:
		return _ctx
	var owner_node := get_parent()
	while owner_node != null and not "ctx" in owner_node:
		owner_node = owner_node.get_parent()
	if owner_node != null and owner_node.get("ctx") != null:
		_ctx = owner_node.get("ctx")
	return _ctx


func _ctx_field(key: String, fallback: Variant = null) -> Variant:
	var c: Variant = _resolve_ctx()
	if c == null:
		return fallback
	if c is Dictionary:
		var dict: Dictionary = c
		return dict.get(key, fallback)
	if c is Object:
		var obj: Object = c
		var val: Variant = obj.get(key)
		return fallback if val == null else val
	return fallback


# A vent may open in a piece of the park, such as a plate over a hole, that stands a little over the ground and is
# narrower than the grate. Then the grate lies on that piece and is made small enough for it. The pieces' bodies are there
# once the game steps.
func _seat_grates() -> void:
	var space := get_world_3d().direct_space_state
	for loose: Dictionary in _host.loose_grates:
		var grate: MeshInstance3D = loose["view"]
		var middle := _solid_under(space, loose["base"] as Vector3)
		if middle.is_empty():
			continue
		var up: Vector3 = middle["normal"]
		var side := up.cross(Vector3.BACK).normalized()
		var flat := Basis(side, up, side.cross(up))
		var fits: float = GRATE_SIZES[-1]
		for size: float in GRATE_SIZES:
			var lies := true
			for i in 8:
				var turn := TAU * i / 8.0
				var rim: Vector3 = (middle["position"] as Vector3) + flat * Vector3(cos(turn), 0.0, sin(turn)) * float(loose["radius"]) * size
				var hit := _solid_under(space, rim)
				if hit.is_empty() or absf(((hit["position"] as Vector3) - rim).dot(up)) > GRATE_GAP_M:
					lies = false
					break
			if lies:
				fits = size
				break
		grate.transform = Transform3D(flat.scaled_local(Vector3(fits, 1.0, fits)), (middle["position"] as Vector3) + up * 0.1)
	_host.loose_grates.clear()


static func _solid_under(space: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * GRATE_REACH_M, at + Vector3.DOWN * GRATE_REACH_M)
	for _tries in 4:
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D:
			return hit
		ray.exclude = ray.exclude + [hit["rid"]]
	return {}


func _dial(at: Vector3, spec := {}) -> MeshInstance3D:
	if SKINS.has(ContraptionBase.recipe_of(spec)) and not _skin_views(spec, "gauge", self, Transform3D(Basis.IDENTITY, at)).is_empty():
		var needle := MeshInstance3D.new()
		needle.mesh = PropMeshes.dial_needle()
		needle.material_override = _needle_mat
		needle.position = at + Vector3.UP * 3.4 + Vector3(0.0, 0.0, 0.12)
		_range_part(needle, DIAL_VIEW_END_M)
		add_child(needle)
		_attach_dial_beacon(needle, at + Vector3.UP * 4.55)
		return needle
	var post := MeshInstance3D.new()
	post.mesh = PropMeshes.dial_post()
	post.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.62, 0.44, 0.0, "dial_post")
	post.position = at + Vector3.UP * 1.5
	_range_part(post, DIAL_VIEW_END_M)
	add_child(post)
	var face := MeshInstance3D.new()
	face.mesh = PropMeshes.dial_bezel()
	face.material_override = PropMeshes.weathered_material(Palette.SAND.darkened(0.08), 0.78, 0.10, 0.0, "dial_face")
	face.position = at + Vector3.UP * 3.4
	face.rotation.x = PI * 0.5
	_range_part(face, DIAL_VIEW_END_M)
	add_child(face)
	var redline := MeshInstance3D.new()
	redline.mesh = PropMeshes.dial_redline()
	redline.material_override = _rust_mat
	redline.position = face.position + Vector3(0.58, 0.44, 0.1)
	redline.rotation.z = -0.8
	_range_part(redline, DIAL_VIEW_END_M)
	add_child(redline)
	var needle := MeshInstance3D.new()
	needle.mesh = PropMeshes.dial_needle()
	needle.material_override = _needle_mat
	needle.position = face.position + Vector3(0.0, 0.0, 0.12)
	_range_part(needle, DIAL_VIEW_END_M)
	add_child(needle)
	_attach_dial_beacon(needle, face.position + Vector3.UP * 1.15)
	return needle


func _attach_dial_beacon(needle: MeshInstance3D, at: Vector3) -> void:
	var bmat := _painted_unshaded(Palette.AMBER, 0.8)
	var lamp := MeshInstance3D.new()
	lamp.name = "DialStateBeacon"
	lamp.mesh = PropMeshes.beacon_cap_dome(0.22, 0.18, 0.28)
	lamp.material_override = bmat
	lamp.position = at
	_range_part(lamp, DIAL_VIEW_END_M)
	add_child(lamp)
	needle.set_meta("beacon_mat", bmat)


static func _needle(needle: MeshInstance3D, g: float) -> void:
	var clamped := clampf(g, 0.0, 1.0)
	needle.rotation.z = -lerpf(-2.1, 2.1, clamped)
	var bmat: StandardMaterial3D = needle.get_meta("beacon_mat", null)
	if bmat != null:
		if clamped >= 0.92:
			bmat.albedo_color = Palette.ARC
		elif clamped >= 0.45:
			bmat.albedo_color = Palette.AMBER
		else:
			bmat.albedo_color = Palette.RUST.darkened(0.25)


func _puff(at: Vector3, size: float) -> void:
	var puff := SteamPuff.new(size, (ground.call(at.x, at.z, 0.0) as Vector3).y if ground.is_valid() else SteamPuff.NO_GROUND)
	puff.position = to_local(at) if is_inside_tree() else at
	add_child(puff)
	_puffs.append(puff)
	if is_inside_tree():
		FxLibrary.burst(self, "steam_puff", at, 8)


func _dashed_ring(at: Vector3, radius: float) -> void:
	var dash_mesh := PropMeshes.vent_dash_segment(radius * TAU / 32.0)
	for k in 16:
		var a := TAU * k / 16.0
		var dash := MeshInstance3D.new()
		dash.mesh = dash_mesh
		dash.material_override = _gauge_mat
		dash.position = at + Vector3(cos(a), 0.0, sin(a)) * radius
		dash.rotation.y = -a
		_range_part(dash)
		add_child(dash)


func bite_bodies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for item: ContraptionBase.Contraption in _items:
		var b := item.bite_body()
		if b != null and is_instance_valid(b):
			out.append(b)
	return out


func rode_cable(ride) -> void:
	_host.cable_ride = ride
	_host.since_ride = 0.0


# A cable that stands still takes nobody, by touch or by hook. Its lamps are out and its ring is dark.
func stand_still(id: String, still: bool) -> void:
	_sync_host()
	for c: ContraptionBase.CableContraption in _cables:
		if c.id == id:
			c.set_still(_host, still)


# For a moment this cable, or every one without an id, takes no ball that only touches it. A hook still gets on.
func shun_cable(id := "") -> void:
	for c: ContraptionBase.CableContraption in _cables:
		if id == "" or c.id == id:
			c.shun(CABLE_REST)


func shun_rings(ball: Vector3, but_from: Vector3) -> void:
	for c: ContraptionBase.CableContraption in _cables:
		if ball.distance_to(c.from) <= c.radius and c.from.distance_to(but_from) > SAME_WHEEL_M:
			c.shun(CABLE_REST)


func has_cable(id: String) -> bool:
	return _cables.any(func(c: ContraptionBase.CableContraption) -> bool: return c.id == id)


func grapple_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: ContraptionBase.Contraption in _items:
		var target := item.grapple_target()
		if not target.is_empty():
			out.append(target)
	return out


func _make_bite_body(body_name: String, at: Vector3, radius: float, parent: Node3D) -> ContraptionBiteBody:
	var body := ContraptionBiteBody.new()
	body.name = body_name
	body.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	body.collision_mask = 0
	body.add_to_group(Augments.WORLD_ANCHOR_GROUP)
	body.add_to_group(Augments.ANCHOR_GROUP)
	body.position = at
	var col := CollisionShape3D.new()
	# Only grapple rays read this volume. The device keeps its own physical shape.
	var hull := ConvexPolygonShape3D.new()
	hull.points = bite_points(radius)
	col.shape = hull
	body.add_child(col)
	parent.add_child(body)
	return body


# The corners of a round grip: two poles and three rings of eight. Counted here, because a hull made by the mesh itself
# reads it back from the graphics card, and one that is not there yet comes back as a single point.
static func bite_points(radius: float) -> PackedVector3Array:
	var points := PackedVector3Array([Vector3.UP * radius, Vector3.DOWN * radius])
	for ring: float in [0.25, 0.5, 0.75]:
		var down := Vector3.UP.rotated(Vector3.RIGHT, PI * ring) * radius
		for k in 8:
			points += PackedVector3Array([down.rotated(Vector3.UP, TAU * k / 8.0)])
	return points


static func _set_bite_enabled(body: Variant, enabled: bool) -> void:
	if body == null or not is_instance_valid(body) or not (body is CollisionObject3D):
		return
	var co := body as CollisionObject3D
	# A parked stage masks newly built handles until landing. A redundant reset
	# must leave that mask alone while the shape is already enabled.
	for child in co.get_children():
		if child is CollisionShape3D and child.disabled == enabled:
			co.collision_layer = Augments.GRAPPLE_HANDLE_MASK if enabled else 0
			child.disabled = not enabled


func _attach_bite_collar(body: Node3D, collar_scale: float) -> MeshInstance3D:
	if _bite_collar_mesh == null:
		return null
	var collar := MeshInstance3D.new()
	collar.name = "GrappleBiteCollar"
	collar.mesh = _bite_collar_mesh
	collar.material_override = _bite_ring_mat
	collar.scale = Vector3.ONE * collar_scale
	collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(collar, DIAL_VIEW_END_M)
	body.add_child(collar)
	_bite_collars.append({"node": collar, "base_scale": collar_scale,
		"phase": fmod(body.position.x * 0.07 + body.position.z * 0.05, TAU)})
	return collar


static func _world_for_map(stage_map) -> int:
	if stage_map != null and "park" in stage_map and stage_map.park is Dictionary:
		var map_id := String(stage_map.park.get("map", ""))
		for i in ParkDefs.PARKS.size():
			if String(ParkDefs.PARKS[i].get("map", "")) == map_id:
				return ParkDefs.world_of(i + 1)
	return 1


func _dress_grapple_glb(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		_range_part(mi, PART_VIEW_END_M)
		for s in mi.mesh.get_surface_count():
			var active := mi.get_active_material(s)
			if not (active is StandardMaterial3D):
				continue
			var std := active as StandardMaterial3D
			var mat_name := String(std.resource_name)
			var has_vc := (mi.mesh is ArrayMesh) and ((mi.mesh as ArrayMesh).surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR) != 0
			var wants_boost := mat_name.contains("zip_glow") or mat_name.contains("zip_metal") or mat_name.contains("zip_enamel")
			if (not has_vc or std.vertex_color_use_as_albedo) and not wants_boost:
				continue
			var key := std.get_instance_id()
			if not _grapple_mats.has(key) or not is_instance_valid(_grapple_mats[key]):
				var copy := std.duplicate() as StandardMaterial3D
				if has_vc:
					copy.vertex_color_use_as_albedo = true
				if mat_name.contains("zip_glow"):
					copy.emission_enabled = true
					copy.emission = Palette.ARC.lerp(Color.WHITE, 0.25)
					copy.emission_energy_multiplier = FlashGuard.info(2.1) if FlashGuard.on else 2.1
				elif mat_name.contains("zip_metal") or mat_name.contains("zip_enamel"):
					copy.rim_enabled = true
					copy.rim = 0.65 if mat_name.contains("zip_metal") else 0.55
					copy.rim_tint = 0.65
				_grapple_mats[key] = copy
			mi.set_surface_override_material(s, _grapple_mats[key])


# The lit strip inside the ring keeps its own paint.
static func _paint_hoop(ring: Node3D, paint: Material) -> void:
	for view: MeshInstance3D in ring.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			if view.mesh.surface_get_material(i).resource_name == "zip_metal":
				view.set_surface_override_material(i, paint)


static func _paint_mast(mast: Node3D, paint: Material) -> void:
	for view: MeshInstance3D in mast.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			view.set_surface_override_material(i, paint)


func _build_cable_mast(mast_name: String, anchor: Vector3, ring_r: float, face_dir: Vector3, cradle_cable := false, paint := "") -> float:
	if not ground.is_valid():
		return 0.0
	var foot_y := float((ground.call(anchor.x, anchor.z, 0.0) as Vector3).y)
	var top_y := anchor.y - (0.18 if cradle_cable else ring_r * 0.90)
	var raw_h := top_y - foot_y
	if raw_h < MAST_MIN_H or raw_h > MAST_MAX_H:
		return 0.0
	var base_y := foot_y - 1.0
	var total_h := top_y - base_y
	var flat_dir := Vector3(face_dir.x, 0.0, face_dir.z)
	if _zip_mast_scene == null and ResourceLoader.exists(ZIP_MAST_MODEL):
		_zip_mast_scene = load(ZIP_MAST_MODEL) as PackedScene
	if _zip_mast_scene != null:
		var mast_node := _zip_mast_scene.instantiate() as Node3D
		mast_node.name = mast_name
		_dress_grapple_glb(mast_node)
		if paint != "":
			_paint_mast(mast_node, load(MAST_PAINTS[paint]))
		var sy := total_h / ZIP_MAST_SOCKET_Y
		var sxz := clampf(maxf(sy, ring_r * 0.30), 1.0, 2.05)
		mast_node.position = Vector3(anchor.x, base_y, anchor.z)
		if flat_dir.length_squared() > 0.01:
			mast_node.basis = Basis.looking_at(-flat_dir.normalized(), Vector3.UP)
		mast_node.scale = Vector3(sxz, sy, sxz)
		add_child(mast_node)
		HoopFade.attach_post(mast_node, ZIP_MAST_R * sxz, ZIP_MAST_SOCKET_Y)
		return sy
	if _mast_mat == null:
		return 0.0
	var mesh := _make_anchor_mast_mesh(total_h, ring_r)
	var mast := MeshInstance3D.new()
	mast.name = mast_name
	mast.mesh = mesh
	mast.material_override = _mast_mat
	mast.position = Vector3(anchor.x, base_y, anchor.z)
	if flat_dir.length_squared() > 0.01:
		mast.basis = Basis.looking_at(flat_dir.normalized(), Vector3.UP)
	_range_part(mast, PART_VIEW_END_M)
	mast.add_to_group(HordeCover.HULL_GROUP)
	HordeCover.NearLens.stand(mast)
	add_child(mast)
	return 0.0


static func _make_anchor_mast_mesh(height: float, ring_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Palette.CHARCOAL.lerp(Palette.STEEL, 0.32)
	var teal := Palette.VERDIGRIS.lerp(Palette.STEEL, 0.25)
	var copper := Palette.COPPER.lightened(0.10)
	var dark := Palette.CHARCOAL.darkened(0.22)
	var top_r := clampf(ring_r * 0.22, 0.36, 0.68)
	var base_r := top_r * 1.95
	var sides := 8
	var levels := [
		[0.0, base_r * 1.45, dark],
		[1.4, base_r * 1.25, dark],
		[1.7, base_r, steel],
		[height * 0.45, lerpf(base_r, top_r, 0.45), steel],
		[height * 0.48, lerpf(base_r, top_r, 0.45) * 1.28, copper],
		[height * 0.56, lerpf(base_r, top_r, 0.55) * 1.28, copper],
		[height * 0.59, lerpf(base_r, top_r, 0.58), teal],
		[height - 0.85, top_r, teal],
		[height - 0.72, top_r * 1.42, copper],
		[height, top_r * 1.32, dark],
	]
	for li in range(levels.size() - 1):
		var y0 := float(levels[li][0])
		var r0 := float(levels[li][1])
		var c0: Color = levels[li][2]
		var y1 := float(levels[li + 1][0])
		var r1 := float(levels[li + 1][1])
		var c1: Color = levels[li + 1][2]
		for i in sides:
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p01 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p10 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n := (p01 - p00).cross(p10 - p00).normalized()
			st.set_normal(n)
			st.set_color(c0)
			st.add_vertex(p00)
			st.set_color(c0)
			st.add_vertex(p01)
			st.set_color(c1)
			st.add_vertex(p11)
			st.set_color(c0)
			st.add_vertex(p00)
			st.set_color(c1)
			st.add_vertex(p11)
			st.set_color(c1)
			st.add_vertex(p10)
	var cap_c := Vector3(0.0, height, 0.0)
	var cap_r := float(levels[-1][1])
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		st.set_normal(Vector3.UP)
		st.set_color(copper)
		st.add_vertex(cap_c)
		st.add_vertex(Vector3(cos(a1) * cap_r, height, sin(a1) * cap_r))
		st.add_vertex(Vector3(cos(a0) * cap_r, height, sin(a0) * cap_r))
	return st.commit()
