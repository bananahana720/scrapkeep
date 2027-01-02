extends Node3D

const StrikeRig := preload("res://src/world/strike_rig.gd")
const Heavy := preload("res://src/core/heavy.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Palette := preload("res://src/core/palette.gd")
const SteamCycle := preload("res://src/world/steam_cycle.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RisingAirShader := preload("res://src/world/rising_air.gdshader")
const LiftBreathShader := preload("res://src/world/lift_breath.gdshader")
const DustDevil := preload("res://src/world/dust_devil.gd")
const RisingAir := preload("res://src/world/rising_air.gd")
const SteamPuff := preload("res://src/world/steam_puff.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Lean := preload("res://src/core/lean.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const TramCar := preload("res://src/world/tram_car.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const CableHoop := preload("res://src/world/cable_hoop.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const CatchWall := preload("res://src/world/catch_wall.gd")
const Activities := preload("res://src/world/activities.gd")
const RecipeProps := preload("res://src/presentation/recipe_props.gd")
const DeckGround := preload("res://src/world/park/deck_ground.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Interactables := preload("res://src/world/interactables.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Augments := preload("res://src/movement/augments.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SteelRope := preload("res://src/world/steel_rope.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const WayVane := preload("res://src/world/way_vane.gd")


class ContraptionBiteBody extends StaticBody3D:
	func anchor_velocity() -> Vector3:
		return Vector3.ZERO

	func anchor_point(_point: Vector3, _from = null) -> Vector3:
		return global_position


class SluicePayDevice extends "res://src/world/device.gd":
	var owner_contraptions
	var valve_id := ""

	func _init() -> void:
		family = "ally"

	func build() -> void:
		pass

	func ready_now() -> bool:
		return owner_contraptions != null and is_instance_valid(owner_contraptions) \
			and bool(owner_contraptions.sluice_pay_read(valve_id)["can_pay"])

	func gauge() -> float:
		return float(owner_contraptions.sluice_pay_read(valve_id)["gauge"]) \
			if owner_contraptions != null and is_instance_valid(owner_contraptions) else -1.0

	func show_prompt(_targeted: bool) -> void:
		if prompt == null or _prompt_anchor == null:
			return
		_prompt_anchor.global_position = reach_point() + Vector3.UP * 2.2
		var info: Dictionary = owner_contraptions.sluice_pay_read(valve_id) \
			if owner_contraptions != null and is_instance_valid(owner_contraptions) else {"active": false}
		if not bool(info["active"]):
			prompt.set_interact("", "", "", -1.0)
			return
		var icon: String = Interactables.row(family)["icon"]
		prompt.set_interact(icon, "", "", float(info["gauge"]) if not bool(info["can_pay"]) else -1.0)

	func fire() -> bool:
		return owner_contraptions != null and is_instance_valid(owner_contraptions) \
			and owner_contraptions.pay_sluice(valve_id)


const RAM_REACH := 2.8
const SLAM_REACH := 4.5
const THERMAL_LIFT := 34.0
const THERMAL_RISE := 16.0
# Drawn almost to where it stops lifting, so a ball that hangs at the top still sees it thin out.
const THERMAL_DRAWN := 0.9
const THERMAL_GAP := 1.5
const WALL_REACH := 3.6
const WALL_SPEED := 8.0
const SURGE_WARN_S := 1.0
const SURGE_MIN_WARN := 0.6
const SURGE_LIVE_S := 0.6
const SURGE_DEFAULT_CHARGE := 12.0
const SURGE_DEFAULT_LENGTH := 24.0
const SURGE_DEFAULT_HALF_WIDTH := 4.5
const SURGE_REACH := 3.0
const SURGE_ENEMY_DAMAGE := 25.0
const SURGE_ENEMY_TOSS := 18.0
const SURGE_BALL_DAMAGE := 16.0
const SURGE_BALL_TOSS := 16.0
const SURGE_ACCEL := 80.0
const SURGE_BALL_LIFT := 8.0
const SURGE_SOURCE := "works_surge"
const DOOR_SINK := 6.5
const DOOR_SECONDS := 0.6
const DOOR_MODEL := "res://assets/models/world_one/valve_door.glb"
const DOOR_MODEL_SIZE := Vector3(12.0, 6.0, 1.0)
const ZIP_MAST_MODEL := "res://assets/models/grapple/zip_anchor_mast.glb"
const ZIP_RING_MODEL := "res://assets/models/grapple/zip_shackle_ring.glb"
# What the ring of a cable row with a "hoop" field is made of. Without one it is plain painted metal.
const HOOP_PAINTS := {"ash": "res://assets/materials/highdraft/ash_hoop.tres"}
const MAST_PAINTS := {"iron": "res://assets/materials/highdraft/iron_mast.tres"}
const ZIP_MAST_SOCKET_Y := 10.0
const ZIP_MAST_R := 0.78
const ZIP_RING_OUTER_REF_R := 3.9
const LANDMARK_MODELS := {
	"sluice_gauge_tower": "res://assets/models/world_props/w1_sluice_gauge_tower.glb",
	"dig_bore_thumper": "res://assets/models/world_props/w2_dig_bore_thumper.glb",
	"highdraft_wind_pylon": "res://assets/models/world_props/w3_highdraft_wind_pylon.glb",
}

static var _landmark_scenes := {}
static var _landmark_mats := {}
static var _skin_scenes := {}
static var _loading_glbs: Array[String] = []
static var _grapple_mats := {}
static var _zip_mast_scene: PackedScene
static var _zip_ring_scene: PackedScene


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
	var paths: Array[String] = []
	if spec.has("finish"):
		paths.append(SKIN_DIR + _recipe_of(spec) + ".glb")
	match String(spec.get("kind", "")):
		"sluice_valve":
			paths.append(LANDMARK_MODELS["sluice_gauge_tower"])
			paths.append(SKIN_DIR + "gauge.glb")
			paths.append(SKIN_DIR + "gauge_detail1.glb")
			paths.append(SKIN_DIR + "gauge_detail2.glb")
		"cinder":
			paths.append(LANDMARK_MODELS["dig_bore_thumper"])
		"thermal":
			paths.append(LANDMARK_MODELS["highdraft_wind_pylon"])
		"valve":
			paths.append(DOOR_MODEL)
		"barge", "lift", "launcher":
			var kind := String(spec.get("kind", ""))
			var recipe := "barge" if kind == "barge" else ("lift_platform" if kind == "lift" else String(STYLE_RECIPE.get(String(spec.get("style", "")), "")))
			var row: Dictionary = SKINS.get(recipe, {})
			for group in ["base", "shells", "arm"]:
				for file: String in row.get(group, []):
					paths.append(SKIN_DIR + file + ".glb")
			var g_row: Dictionary = SKINS.get("gauge", {})
			for group in ["base", "shells"]:
				for file: String in g_row.get(group, []):
					paths.append(SKIN_DIR + file + ".glb")
	return paths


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
const CABLE_REST := 1.0
const STRIKE_WANTS := ["strike", "strike_once"]
# A ball that rests in a dark thrower's mouth this long waits there for the storm. A faster one rolls, and is left alone.
const WAITS_S := 2.5
const RESTS_MPS := 1.0
# A ball that has fallen back before a dark thrower for this long gets the help there, not at the one further on.
const FELL_BACK_S := 3.0
# So long after a ride has reached its end the next hoop near by takes a ball that is steered along its cable.
const HAND_ON_S := 1.0
# Cables whose starts are this near each other start at the same wheel.
const SAME_WHEEL_M := 1.0
const KEEP_STATION := 4.0
const CINDER_REACH := 1.4
const GLAZE_FROM := 4.0
const GLAZE_GAP := 1.2
const CINDER_SHADER := preload("res://assets/materials/dig_stone/cinder.gdshader")
const CINDER_GRAIN := preload("res://assets/textures/packed-sand-floor.webp")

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
const STYLE_RECIPE := {"cannon": "cannon", "trebuchet": "trebuchet", "geyser": "geyser_vent"}
const SKIN_LIFT_RADIUS := 4.5
const LIFT_PROFILE := [Vector2(0.0, 0.5), Vector2(2.7, 0.5), Vector2(4.5, 0.2)]
const PLATE_SPEED := 56.0
const LIFT_SIDES := 32
const LIFT_PLATE_FLOOR := -0.5
const LIFT_REST_SINK := 0.45
# A lift stays down until a ball has rested on its plate: rest_s on it, slower than slow_mps over the ground. A ball
# that rolls across never raises it. A row with "waits" is thrown by a ride instead, and a "clocked" row rises by itself.
const WEIGHED_LIFT := {"slow_mps": 4.0, "rest_s": 0.6}
# The plate drawn this much lower under a ball slow enough to be taken; its collider stays put.
const LIFT_GIVE := 0.04
const LIFT_GIVE_MPS := 0.6
# The rim lies on the ground round a resting plate, in the cream that marks what a ball can use: a dashed ring whose gaps
# close one by one while the plate takes hold. Its radii are shares of the plate's own.
const LIFT_RIM_SHARES := Vector2(0.76, 1.15)
const LIFT_RIM_MARKS := 16
const LIFT_RIM_DASH := 0.55
const LIFT_RIM_OVER := 0.045
# A ground this far from the lift's foot is a wall or a drop, and the rim does not climb it.
const LIFT_RIM_REACH := 0.25
# With a ball near, a resting lift breathes: a thin steam along the rim, and the plate gives a little with it.
const LIFT_BREATH_EVERY := 3.5
const LIFT_BREATH_S := 1.8
const LIFT_BREATH_FIRST_S := 1.0
const LIFT_BREATH_NEAR_M := 45.0
const LIFT_BREATH_ALPHA := 0.25
const LIFT_BREATH_HEIGHT := 0.6
# Where a ball's centre counts as on the plate, over the plate's top.
const LIFT_ON_M := 1.6
# A raised plate stays up while a ball is within this of its rim at any height: it throws its rider high over itself.
const LIFT_BESIDE_M := 2.0
const LIFT_CATCH_M := 3.0
const LIFT_THROW_MPS := 18.0
const LIFT_MIN_FLIGHT_S := 2.2
const LIFT_DRUM_BELOW := 2.5
const LIFT_BAND := 0.35
const LIFT_BAND_EVERY := 2.5
const SKIN_BARGE_SIDE := 14.0
const PART_VIEW_END_M := 420.0
const DIAL_VIEW_END_M := 250.0
const PART_VIEW_MARGIN_M := 30.0

var map
var ground: Callable
var cruise := 14.0
var gravity := 26.0

const CABLE_HANG := 1.3
const GRATE_SIZES: Array[float] = [1.0, 0.8, 0.62, 0.5]
const GRATE_GAP_M := 0.12
const GRATE_REACH_M := 1.6
const CABLE_LAND_CLEAR := 1.05
const CABLE_GRAPPLE_BOOST := 1.15
const CABLE_SNAP_SCALE := 1.65
const CABLE_RELEASE_SNAP_SCALE := 2.6
const CABLE_BITE_MIN_R := 2.2
const BALL_CLEARANCE := 2.0 * Tuning.RADIUS + 0.1
const LAUNCHER_BITE_R := 1.5
const LAUNCHER_BITE_LIFT := 2.4
const LAUNCHER_SNAP_SCALE := 2.0
const LID_M := 0.5
const VALVE_BITE_R := 1.35
const VALVE_YANK_MIN_SPEED := 7.0
const VALVE_TOUCH_M := 1.6
const VALVE_HIGH_M := 3.0
const VALVE_LEANS := 0.38
const WALL_BITE_R := 1.4
const WALL_BITE_UP_M := 3.2
const KIT_MODEL_PATH := "res://assets/models/%s.glb"
const MAST_MIN_H := 1.2
const MAST_MAX_H := 55.0

var barges: Array[Dictionary] = []
var lifts: Array[Dictionary] = []
var launchers: Array[Dictionary] = []
var _strike: Strike
var _rests_at := ""
var _rested := 0.0
var _back_at := ""
var _back := 0.0
signal item_built(kind: String, item: Dictionary)

var cables: Array[Dictionary] = []
var valves: Array[Dictionary] = []
var sluice_valves: Array[Dictionary] = []
var walls: Array[Dictionary] = []
var thermals: Array[Dictionary] = []
var cinders: Array[Dictionary] = []
var glazes: Array[Dictionary] = []
var tubes: Array[Dictionary] = []
var test_no_warn := false
var _cinder_mat: ShaderMaterial = null
var _cinder_glow := 0.0
var live := true

var _puffs: Array[SteamPuff] = []
var _slams: Array[Vector3] = []
var _pending_facts: Array[Dictionary] = []
var _ctx: Variant = null
var _thermal_quiet := 0.0
var _glaze_quiet := 0.0
var _gauge_mat: Material
var _needle_mat: Material
var _rust_mat: Material
var _copper_mat: Material
var _ring_mat: Material
var _hook_mat: Material
var _bite_ring_mat: ShaderMaterial
var _cable_bite_mat: ShaderMaterial
var _mast_mat: StandardMaterial3D
var _bite_collar_mesh: ArrayMesh
var guide_marks: GuideMarks
var _last_ball := Vector3.ZERO
# What thins before the ball knows its place from here.
var _tells_ball := false
# The last ride on a cable, and how long ago it ended.
var _cable_ride = null
var _since_ride := INF
var _loose_grates: Array[Dictionary] = []
var _cache_rules
var _puff_rng := RandomNumberGenerator.new()
var _unbuilt: Array = []
var _glaze_job: Dictionary = {}
var _planned := {}
var _lens_tube: Node3D
var _tube_ball := Vector3.INF
var _activated := false
var _bite_collars: Array[Dictionary] = []
var _fx_clock := 0.0

const GLAZE_SLICE_USEC := 2000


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
	if spec.has("lane") and spec["lane"] is Dictionary:
		var lf = spec["lane"].get("from", Vector2.ZERO)
		if lf is Vector2:
			return lf
		if lf is Vector3:
			return Vector2(lf.x, lf.z)
	return Vector2.ZERO


func _init() -> void:
	_puff_rng.seed = 0x50FF


static func cable_hang(end_y: float, ground_y: float) -> float:
	return clampf(end_y - ground_y - CABLE_LAND_CLEAR, 0.0, CABLE_HANG)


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
	_loose_grates.clear()
	_fx_clock = 0.0
	_last_ball = Vector3(spawn_xz.x, 0.0, spawn_xz.y) if spawn_xz.is_finite() else Vector3.ZERO
	_drop_ball()
	var world_num := _world_for_map(map)
	_gauge_mat = GuideMarks.make_world_pbr_material(world_num, Palette.SAND, 0.22, 0.72, 2.2)
	_needle_mat = GuideMarks.make_world_pbr_material(world_num, Palette.CHARCOAL, 0.68, 0.48, 1.8)
	_rust_mat = GuideMarks.make_world_pbr_material(world_num, Palette.RUST, 0.34, 0.76, 2.6)
	_copper_mat = GuideMarks.make_world_pbr_material(world_num, Palette.COPPER, 0.62, 0.50, 2.4)
	_ring_mat = GuideMarks.make_mouth_ring_material(world_num, 3.5)
	_hook_mat = _styled_solid(Palette.AMBER, 1.2)
	_bite_ring_mat = GuideMarks.make_shackle_material()
	_cable_bite_mat = GuideMarks.make_thinning_shackle_material()
	_mast_mat = PropMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.STEEL, 0.25), 0.58, 0.52, 0.0, "zip_mast")
	_mast_mat.vertex_color_use_as_albedo = true
	_bite_collar_mesh = GuideMarks.shackle_mesh()
	if guide_marks != null and is_instance_valid(guide_marks):
		guide_marks.queue_free()
		guide_marks = null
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
	var built := _build_spec(spec, true)
	if _activated and not built.is_empty():
		_reset_built_item(kind, built)
	if not built.is_empty():
		item_built.emit(kind, built)


func _build_spec(spec: Dictionary, incremental := false) -> Dictionary:
	# The first device pays for its guides inside the same build budget.
	if guide_marks == null:
		guide_marks = GuideMarks.new()
		add_child(guide_marks)
		guide_marks.setup(ground, _world_for_map(map))
	var item := {}
	match spec["kind"]:
		"barge":
			item = _build_barge(spec)
			barges.append(item)
		"lift":
			item = _build_lift(spec)
			lifts.append(item)
		"launcher":
			item = _build_launcher(spec)
			launchers.append(item)
		"cable":
			item = _build_cable(spec)
			cables.append(item)
		"valve":
			item = _build_valve(spec)
			valves.append(item)
		"sluice_valve":
			item = _build_sluice_valve(spec)
			sluice_valves.append(item)
		"cracked_wall":
			item = _build_wall(spec)
			var standing: StaticBody3D = item["body"]
			Heavy.mark(standing, "rock", (spec["size"] as Vector3).y, Heavy.views(standing), true)
			walls.append(item)
		"thermal":
			item = _build_thermal(spec)
			thermals.append(item)
		"cinder":
			item = _build_cinder(spec)
			cinders.append(item)
		"glaze":
			item = _build_glaze(spec, incremental)
			glazes.append(item)
		WaterTube.KIND:
			item = {"spec": spec, "tube": _planned[spec["id"]]}
			item["tube"].build()
			tubes.append(item)
		CatchWall.KIND:
			item = {"spec": spec, "wall": CatchWall.new()}
			add_child(item["wall"])
			item["wall"].build(spec, ground)
	if spec.has("finish") and not spec.has("model"):
		_machine_frame(spec, item)
	return item


func _machine_frame(spec: Dictionary, item: Dictionary) -> void:
	var recipe := _recipe_of(spec)
	var finish := String(spec.finish)
	var kit := IndustrialKit.new()
	var at := Vector3.ZERO
	var parent: Node3D = self
	var width := 1.1
	var height := 1.45
	match spec.kind:
		"cable":
			at = ground.call(spec.from.x, spec.from.z, 0)
			if map.has_method("sky_below") and at.y < map.sky_below():
				# A rope that hangs over the cloud has no ground for its machine.
				var _made := RecipeProps.place_effect(self, map.title, "contraption", spec.id, spec.from)
				return
			width = 1.45
			height = 1.8
		"thermal":
			var rim: Vector2 = spec.at + Vector2.RIGHT * float(spec.radius) * 0.78
			at = ground.call(rim.x, rim.y, 0)
			height = 3.2
		"cracked_wall":
			parent = item.body
			at = Vector3.DOWN * (spec.size.y * 0.5 - 0.6)
			width = spec.size.x * 0.48
			height = spec.size.y - 0.6
		"sluice_valve":
			at = ground.call(spec.at.x, spec.at.y, 0)
			height = 3.4
			width = 2.1
		"glaze", "cinder":
			var strip: Array = spec.strips[0]
			var edge := Vector2(strip[0], strip[1]) + Vector2.RIGHT.rotated(-deg_to_rad(strip[2])) * float(strip[4])
			at = ground.call(edge.x, edge.y, 0)
			height = 0.46
	var head := Vector3.UP * height
	for side: float in [-1, 1]:
		kit.pier(head + Vector3.RIGHT * side * width, -0.55, 0.34)
	IndustrialKit.beam(kit.paint, head - Vector3.RIGHT * width, head + Vector3.RIGHT * width, 0.42)
	if spec.kind == "cable":
		for i in range(-3, 4):
			PropMeshes.bevel_box(kit.steel, Vector3(i * 0.35, 0.85, 0), Vector3(0.29, 0.92, 1.25))
	var frame := kit.mount(parent, recipe, finish, at)
	var offset := Vector3(0, height, 0)
	if recipe == "gauge":
		offset = Vector3(width, 0, 0.28)
	var scale := 0.58 if recipe == "gauge" else 0.42
	_skin_views(spec, recipe, frame, Transform3D(Basis.from_scale(Vector3.ONE * scale), offset), "base", false)
	if spec.kind in ["thermal", "cable"]:
		item["effects"] = RecipeProps.place_effect(self, map.title, "contraption", spec.id, spec.from if spec.kind == "cable" else item.base)


# A lift eases out quadratically and returns linearly. Scale both
# strokes to the shaft to keep the peak below 56 m/s.
static func _lift_cycle(spec: Dictionary) -> SteamCycle:
	var waits: bool = spec.get("waits", false)
	var weighed := not _weighing(spec).is_empty()
	var cycle := SteamCycle.new(SteamCycle.WAITING if waits or weighed else SteamCycle.PERIODIC, 0.0 if weighed else float(spec.charge), spec.offset)
	var travel := float(spec.rise) / PLATE_SPEED
	cycle.rise = maxf(spec.get("rise_seconds", 0.85), 2.0 * travel)
	cycle.sink = maxf(cycle.sink, travel)
	return cycle


static func _weighing(spec: Dictionary) -> Dictionary:
	return {} if spec.get("waits", false) or spec.get("clocked", false) else WEIGHED_LIFT


func _reset_built_item(kind: String, d: Dictionary) -> void:
	match kind:
		"barge":
			d["time"] = d["spec"]["offset"]
			d["last"] = Vector3.INF
			d["velocity"] = Vector3.ZERO
			_place_barge(d, Vector3.INF)
		"lift":
			_rest_lift(d)
		"launcher":
			d["cycle"] = SteamCycle.new(SteamCycle.ON_DEMAND, d["spec"]["charge"], 0.0)
		"cable":
			d["rest"] = 0.0
			d["bite_was_hooked"] = false
			_set_bite_enabled(d.get("bite_body"), true)
		"valve":
			d["open"] = false
			d["sink"] = 0.0
			d["spin"] = 0.0
			d["door"].position = d["door_home"]
			d["wheel"].rotation.z = 0.0
			var bmat: StandardMaterial3D = d.get("beacon_mat")
			if bmat != null:
				bmat.albedo_color = Palette.AMBER
			_set_bite_enabled(d.get("bite_body"), true)
			if d.get("bite_collar") != null:
				(d["bite_collar"] as Node3D).visible = true
			if d["plume"] != null:
				d["plume"].visible = false
			if d["spec"].has("cache"):
				if _cache_rules == null:
					_setup_caches()
				elif d["spec"].has("codex"):
					_cache_rules.ctx.codex.declare(d["spec"]["codex"])
				_seal_cache(d)
		"sluice_valve":
			_reset_sluice_valve(d)
			_register_sluice_device(d)
		"cracked_wall":
			d["broken"] = false
			d["body"].position = d["home"]
			d["body"].visible = true
			_set_bite_enabled(d.get("bite_body"), true)
			if d.get("bite_collar") != null:
				(d["bite_collar"] as Node3D).visible = true
			if sealed_wall(d["spec"]):
				if _cache_rules == null:
					_setup_caches()
				elif d["spec"].has("codex"):
					_cache_rules.ctx.codex.declare(d["spec"]["codex"])
				_seal_cache(d)


func finish() -> void:
	settle_loads()
	if not _glaze_job.is_empty():
		_step_glaze_job(-1)
	while not _unbuilt.is_empty():
		var spec: Dictionary = _unbuilt.pop_front()
		var built := _build_spec(spec, false)
		if _activated and not built.is_empty():
			_reset_built_item(String(spec["kind"]), built)
	if not _glaze_job.is_empty():
		_step_glaze_job(-1)
	if _cache_rules == null:
		_setup_caches()
	if not _activated:
		reset()
		_activated = true


func _sealed() -> Array:
	return valves.filter(func(d): return d["spec"].has("cache")) + walls.filter(func(d): return sealed_wall(d["spec"]))


static func sealed_wall(spec: Dictionary) -> bool:
	return spec.get("cache") is Dictionary and spec["cache"].has("face")


func _setup_caches() -> void:
	if _sealed().is_empty():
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
	for d in _sealed():
		if d["spec"].has("codex"):
			_cache_rules.ctx.codex.declare(d["spec"]["codex"])


func bind_strike(strike) -> void:
	_strike = strike


func _next_thrower(ball: Vector3, dark_only := false) -> Dictionary:
	var next := {}
	var distance := INF
	for l in launchers:
		if l.spec.get("wants", "") not in STRIKE_WANTS:
			continue
		if dark_only and _strike.powered(l.spec.id):
			continue
		var d := ball.distance_squared_to(l.mouth)
		if _behind(l, ball) or d >= distance:
			continue
		distance = d
		next = l
	return next


static func _behind(launcher: Dictionary, ball: Vector3) -> bool:
	return (launcher.mouth - ball).dot(launcher.aim) < -float(launcher.spec.radius)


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
	if _has_rested() or _has_fallen_back(ball, mouth, delta) or launchers.any(func(l): return l.spec.id == _strike.rescued() and _behind(l, ball)):
		_strike.rescue("")


# While the storm is about to light the thrower the ball rests in: the share of the warning still to run, from 1 to 0.
# Below 0 it warns of nothing.
func storm_warning() -> float:
	var warned := _rested - (WAITS_S - Strike.HUM_S)
	return clampf(1.0 - warned / Strike.HUM_S, 0.0, 1.0) if warned > Strike.CLOCK_EPS else -1.0


# The clock runs on while the ball rolls through the mouth, but the help moves only once it is out of there.
func _has_fallen_back(ball: Vector3, mouth: String, delta: float) -> bool:
	var next := _next_thrower(ball)
	var id := "" if _strike.rescued().is_empty() or next.is_empty() or _is_shut(next) or _strike.powered(next.spec.id) else String(next.spec.id)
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
	var next: Dictionary = _next_thrower(ball, true) if here.is_empty() else launchers.filter(func(l): return l.spec.id == here)[0]
	if next.is_empty():
		return Vector3.INF
	_strike.rescue(next.spec.id)
	_rested = 0.0
	return next.mouth


# As near as the lit ring would take the ball.
func _dark_mouth(ball: Vector3) -> String:
	for l in launchers:
		if l.spec.get("wants", "") in STRIKE_WANTS and not _strike.powered(l.spec.id) and not _is_shut(l) \
				and _at_mouth(ball, l.mouth, float(l.spec.radius) + Tuning.RADIUS):
			return l.spec.id
	return ""


func strike_target(ball: Vector3) -> Vector3:
	if _strike == null:
		return Vector3.INF
	var next := _next_thrower(ball)
	if next.is_empty():
		return Vector3.INF
	var mouth: Vector3 = next.mouth
	if _strike.powered(next.spec.id):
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
	_cable_ride = null
	rest_air()
	for b in barges:
		b["time"] = b["spec"]["offset"]
		b["last"] = Vector3.INF
		b["velocity"] = Vector3.ZERO
		_place_barge(b, Vector3.INF)
	for l in lifts:
		_rest_lift(l)
	for l in launchers:
		if l.cradle != null:
			l.cradle.reset()
		l["cycle"] = SteamCycle.new(SteamCycle.ON_DEMAND, l["spec"]["charge"], 0.0)
		shut_launcher(l.spec.id, false)
		_set_bite_enabled(l.get("bite_body"), true)
	for c in cables:
		stand_still(c["spec"]["id"], false)
		c["rest"] = 0.0
		c["bite_was_hooked"] = false
		if c.get("car") != null:
			c["car"].reset()
		_set_bite_enabled(c.get("bite_body"), true)
	for v in valves:
		v["open"] = false
		v["sink"] = 0.0
		v["spin"] = 0.0
		v["door"].position = v["door_home"]
		v["wheel"].rotation.z = 0.0
		(v["lean"] as Lean).rest()
		var bmat: StandardMaterial3D = v.get("beacon_mat")
		if bmat != null:
			bmat.albedo_color = Palette.AMBER
		_set_bite_enabled(v.get("bite_body"), true)
		if v.get("bite_collar") != null:
			(v["bite_collar"] as Node3D).visible = true
		if v["plume"] != null:
			v["plume"].visible = false
	for s in sluice_valves:
		_reset_sluice_valve(s)
	_register_sluice_devices()
	for w in walls:
		w["broken"] = false
		var rubble := get_node_or_null(NodePath(String(w["body"].name) + SmashKits.RUBBLE))
		if rubble != null:
			rubble.free()
		if w.has("wreck"):
			(w["wreck"] as Node3D).visible = false
		w["body"].position = w["home"]
		w["body"].visible = true
		_set_bite_enabled(w.get("bite_body"), true)
		if w.get("bite_collar") != null:
			(w["bite_collar"] as Node3D).visible = true
	for d in _sealed():
		_seal_cache(d)
	for t in tubes:
		t["tube"].reset()
	_slams.clear()
	_lens_tube = null
	_tube_ball = Vector3.INF
	_pending_facts.clear()
	for p in _puffs:
		p.free()
	_puffs.clear()
	for child in get_children():
		if child is GPUParticles3D:
			child.free()
	_thermal_quiet = 0.0
	_glaze_quiet = 0.0
	glazes.assign(glazes.filter(func(g: Dictionary) -> bool: return not g.has("spilt")))
	if map.get_script().resource_path == "res://src/world/map_reach.gd":
		load("res://src/presentation/spillway_scenery.gd").dress_props(self)


static func _base_map(m) -> Variant:
	while m != null and "source" in m and m.source != null:
		m = m.source
	return m


func _seal_cache(d: Dictionary) -> void:
	if _cache_rules == null:
		return
	if is_instance_valid(d.get("cache_site")):
		d["cache_site"].free()
	d.erase("cache_site")
	if _base_map(_cache_rules.ctx.terrain.map()) != _base_map(map):
		return
	var cache: Dictionary = d["spec"]["cache"]
	var room := {}
	if cache.has("face"):
		room["face"] = cache["face"]
	var s = _cache_rules._build("cracked_cache", cache["at"], room)
	s.wall.free()
	s.wall = null
	s.view.hide()
	s.set_meta("sealed", String(d["spec"]["id"]))
	d["cache_site"] = s
	if _cache_rules.stand_as_left(s, "cache/" + String(d["spec"]["id"])):
		_stand_unsealed(d)


# A continued run finds an opened locker open: the wheel is turned and its door down, or the wall is gone.
func _stand_unsealed(d: Dictionary) -> void:
	if d.has("door"):
		_turn_open(d)
		d["spin"] = 1.0
		d["sink"] = 1.0
		d["wheel"].rotation.z = TAU
		d["door"].position = (d["door_home"] as Vector3) + Vector3.DOWN * DOOR_SINK
	elif not d["broken"]:
		_drop_wall(d, Vector3.ZERO)


func _open_cache(d: Dictionary, at: Vector3, facts: Array) -> void:
	if _cache_rules == null or not d.has("cache_site"):
		return
	var s = d["cache_site"]
	var world = _cache_rules.ctx.root.get("world") if _cache_rules.ctx.root != null else null
	_cache_rules.piece_owner = world.get("activities") if world != null else null
	_cache_rules._finish(s, s.pedestal)
	if d["spec"].has("codex"):
		facts.append({"kind": "codex", "id": d["spec"]["codex"]["id"], "at": at})


func note_slam(at: Vector3) -> void:
	_slams.append(at)


func bind_context(ctx_ref: Variant) -> void:
	_ctx = ctx_ref
	_register_sluice_devices()


func pay_sluice(id: String, run_ref: Variant = null) -> bool:
	if not _sluice_active():
		return false
	for s in sluice_valves:
		if String(s["spec"]["id"]) == id:
			return _try_pay_sluice(s, run_ref if run_ref != null else _ctx_field("run"), _pending_facts)
	return false


func sluice_state(id: String) -> Dictionary:
	for s in sluice_valves:
		if String(s["spec"]["id"]) == id:
			var h: Hazard = s["hazard"]
			var warn_vis := h != null and is_instance_valid(h) and h.state == Hazard.WARN and h.visible and h.painter() != null
			return {
				"state": String(s["state"]),
				"warn_elapsed": float(s["warn_elapsed"]),
				"warn_seconds": float(s["warn_seconds"]),
				"last_warn_visible_s": float(s["last_warn_visible_s"]),
				"charge_left": float(s["charge_left"]),
				"charges_fired": int(s["charges_fired"]),
				"times_paid": int(s["times_paid"]),
				"enemies_thrown": int(s["enemies_thrown"]),
				"ball_hits": int(s["ball_hits"]),
				"props_broken": int(s["props_broken"]),
				"warning_visible": warn_vis,
				"last_ball_toss": s["last_ball_toss"],
				"lane_front": h.lane_front if h != null and is_instance_valid(h) else -1.0,
				"device": s.get("device"),
			}
	return {}


func telegraphs(ball: Vector3) -> Array:
	var out: Array = []
	if not _sluice_active():
		return out
	for s in sluice_valves:
		if _delegated_to_grapple_sluice(String(s["spec"]["id"])):
			continue
		var h: Hazard = s["hazard"]
		if h != null and is_instance_valid(h) and not h.is_done():
			out.append({"id": h.get_instance_id(), "cause": SURGE_SOURCE, "covers": h.contains(ball)})
	return out


func _sluice_active() -> bool:
	return live and is_inside_tree() and is_visible_in_tree()


func _delegated_to_grapple_sluice(id: String) -> bool:
	var world_ref = _ctx_field("world")
	if world_ref == null or not is_instance_valid(world_ref):
		return false
	var flood_ref = world_ref.get("flood")
	if flood_ref == null or not is_instance_valid(flood_ref):
		return false
	var sv = flood_ref.get("sluice_valves")
	if sv == null or not is_instance_valid(sv) or not sv.has_method("valve_of"):
		return false
	return not (sv.valve_of(id) as Dictionary).is_empty()


func in_tube(ball: Vector3) -> bool:
	return live and tubes.any(func(t: Dictionary) -> bool: return t["tube"].contains(ball))


func step(delta: float, ball: Vector3, velocity: Vector3, kit, riding: bool, steering := false, held := Vector3.ZERO) -> Array:
	var was := _last_ball
	_last_ball = ball
	if ball.is_finite():
		_tells_ball = true
		HoopFade.set_ball(ball, Tuning.RADIUS)
	else:
		_drop_ball()
	_since_ride = 0.0 if riding else _since_ride + delta
	if not _loose_grates.is_empty():
		_seat_grates()
	var facts := []
	if not _pending_facts.is_empty():
		facts.append_array(_pending_facts)
		_pending_facts.clear()
	for b in barges:
		b["time"] += delta
		_place_barge(b, ball)
		var at: Vector3 = b["body"].global_position
		var v: Vector3 = (at - (b["last"] as Vector3)) / delta if b["last"] != Vector3.INF else Vector3.ZERO
		var a: Vector3 = (v - (b["velocity"] as Vector3)) / delta if b["last"] != Vector3.INF else Vector3.ZERO
		b["last"] = at
		b["velocity"] = v
		if on_barge(b, ball):
			var keep := Vector3.ZERO if steering else (v - velocity) * KEEP_STATION
			facts.append({"kind": "carry", "accel": a + keep})
	for l in lifts:
		if not l["weigh"].is_empty():
			_step_weighed(l, delta, ball, velocity, riding, facts)
			continue
		var what: String = l["cycle"].step(delta)
		_place_lift(l)
		if what == "fired":
			var top: Vector3 = l["home"]
			facts.append({"kind": "fact", "fact": "lift_fired", "at": top})
			_puff(top + Vector3.UP * 0.5, 4.0)
		_needle(l["needle"], l["cycle"].gauge() if not l["spec"].get("waits", false) or not l["aim"].is_empty() else 0.0)
		if riding or l["aim"].is_empty() or not _at_mouth(ball, l["home"] + Vector3.UP * LIFT_REST_SINK, float(l["spec"]["radius"]), LIFT_CATCH_M):
			continue
		if l["cycle"].trigger():
			facts.append_array(_lift_throw(l, ball, velocity))
			_puff(l["home"] + Vector3.UP * 1.5, 6.0)
			riding = true
	var planar := Vector2(velocity.x, velocity.z).length()
	for l in launchers:
		var what: String = l["cycle"].step(delta)
		if what == "charging":
			facts.append({"kind": "fact", "fact": "launcher_charging", "at": l["mouth"]})
		var wants := String(l.spec.get("wants", ""))
		var powered: bool = wants.is_empty() or (_strike != null and _strike.powered(l.spec.id))
		if _is_shut(l):
			_needle(l["needle"], 0.0)
			continue
		_needle(l["needle"], l["cycle"].gauge() if powered else 0.0)
		if not wants.is_empty():
			l.ring.visible = powered
			l.cradle.light(powered)
			l.cradle.swing(delta, ball)
		_launcher_pose(l)
		if not powered:
			continue
		var l_bite: Node3D = l.get("bite_body")
		var hooked_launcher: bool = kit != null and l_bite != null and bool(kit.hooked) and kit.anchor_body == l_bite
		var l_reach: float = float(l["spec"]["radius"]) * (LAUNCHER_SNAP_SCALE if hooked_launcher else 1.0)
		# Touching the lip of a lit ring with the shell is enough.
		if not hooked_launcher and not wants.is_empty():
			l_reach += Tuning.RADIUS
		var l_height := 6.0 if hooked_launcher else 3.0
		if riding or not _at_mouth(ball, l["mouth"], l_reach, l_height):
			continue
		if l["cycle"].trigger():
			if not wants.is_empty():
				_strike.fire(l.spec.id, wants == "strike_once")
				l.cradle.throw_ball()
			if hooked_launcher and kit.has_method("drop_line"):
				kit.drop_line("ride")
			var spec: Dictionary = l["spec"]
			var ride = RideRail.arc(spec["style"], ball, spec["target"], planar, spec["floor"], spec["min_flight"], gravity)
			facts.append({"kind": "ride", "ride": ride})
			facts.append({"kind": "fact", "fact": String(spec["style"]) + "_fired", "at": l["mouth"]})
			if hooked_launcher:
				facts.append({"kind": "fact", "fact": "launcher_grapple_chained", "at": l["mouth"]})
			_puff(l["mouth"] + Vector3.UP * 1.5, 6.0)
			riding = true
	for c in cables:
		c["rest"] = maxf(0.0, c["rest"] - delta)
		c["shunned"] = maxf(0.0, c["shunned"] - delta)
		var c_bite: Node3D = c.get("bite_body")
		var hooked_cable: bool = kit != null and c_bite != null and bool(kit.hooked) and kit.anchor_body == c_bite
		var was_hooked: bool = bool(c.get("bite_was_hooked", false))
		c["bite_was_hooked"] = hooked_cable
		var dist_from := ball.distance_to(c["from"])
		var base_r: float = float(c["spec"]["radius"])
		var grapple_auto := hooked_cable and dist_from <= maxf(base_r * CABLE_SNAP_SCALE, 8.5)
		var grapple_release := was_hooked and not hooked_cable and dist_from <= maxf(base_r * CABLE_RELEASE_SNAP_SCALE, 12.0)
		var shuns: bool = c["shunned"] > 0.0
		var through := not shuns and CableHoop.goes_through(was, ball, c["from"], c["to"], base_r)
		var wanted := through or not shuns and _wants_cable(c, was, ball, velocity, held)
		var car: TramCar = c.get("car")
		if car != null:
			car.listen(_ctx_field("deep_beat"))
			car.step(delta, ball, velocity, hooked_cable or (wanted and not riding))
		if riding or c["still"] or c["rest"] > 0.0 and not through or not (wanted or grapple_auto or grapple_release):
			continue
		if not (grapple_auto or grapple_release) and _heads_for_another(c, velocity):
			continue
		if hooked_cable and kit.has_method("drop_line"):
			kit.drop_line("ride")
		c["rest"] = CABLE_REST
		c["bite_was_hooked"] = false
		var end: Vector3 = c["to"]
		var hang := cable_hang(end.y, (ground.call(end.x, end.z, 0.0) as Vector3).y)
		var zip_in := planar * (CABLE_GRAPPLE_BOOST if (grapple_auto or grapple_release) else 1.0)
		var ride = RideRail.line("grapple_line", ball, end - Vector3.UP * hang, zip_in, maxf(c["spec"]["floor"], car.pull() if car != null else 0.0))
		ride.cable_from = c["from"]
		ride.cable_to = c["to"]
		_cable_ride = ride
		facts.append({"kind": "ride", "ride": ride})
		facts.append({"kind": "fact", "fact": "ride_grapple_line", "at": c["from"]})
		if grapple_auto or grapple_release:
			facts.append({"kind": "fact", "fact": "cable_grapple_chained", "at": c["from"]})
		riding = true
	# Once it is known whether a cable takes the ball: no arrow calls a ball that rides or hangs on the hoop by its hook.
	for c in cables:
		var vane: WayVane = c["vane"]
		if vane != null:
			vane.step(delta, ball, velocity, not riding and not c["still"] and not c["bite_was_hooked"])
	for v in valves:
		var opened: bool = v["open"]
		_step_valve(v, delta, ball, planar, kit, facts)
		_knock_valve(v, delta, ball, velocity, v["open"] and not opened, facts)
	if not sluice_valves.is_empty():
		var motion := {"pos": ball, "vel": velocity, "planar": planar, "riding": riding}
		for s in sluice_valves:
			_step_sluice_valve(s, delta, motion, facts)
	for w in walls:
		_step_wall(w, ball, velocity, kit, facts)
	_thermal_quiet = maxf(0.0, _thermal_quiet - delta)
	for t in thermals:
		_show_air(t, delta)
		var air: RisingAir = t["air"]
		var base: Vector3 = t["base"]
		if kit == null or not kit.gliding or Vector2(ball.x - base.x, ball.z - base.z).length() > t["spec"]["radius"] \
				or ball.y < base.y or ball.y > base.y + t["spec"]["height"]:
			air.leave(delta)
			continue
		air.carry(delta)
		if air.lift() <= 0.0:
			continue
		kit.lifted_by_air()
		var lift := clampf((THERMAL_RISE - velocity.y) / maxf(delta, 0.0001), 0.0, THERMAL_LIFT) * air.lift()
		facts.append({"kind": "accel", "accel": Vector3.UP * lift})
		if _thermal_quiet <= 0.0:
			_thermal_quiet = THERMAL_GAP
			facts.append({"kind": "fact", "fact": "thermal_ride", "at": ball, "loud": air.shown})
			facts.append({"kind": "codex", "id": "steam_thermal", "at": ball})
	if not riding:
		var glazed := false
		for g in glazes:
			if _on_glaze(g, ball, velocity):
				facts.append({"kind": "carry", "accel": Vector3(velocity.x, 0.0, velocity.z).normalized() * float(g["spec"]["push"])})
				glazed = true
				break
		if not glazed:
			_glaze_quiet = 0.0
		else:
			_glaze_quiet -= delta
			if _glaze_quiet <= 0.0:
				_glaze_quiet = GLAZE_GAP
				facts.append({"kind": "fact", "fact": "glaze_skim", "at": ball})
		for c in cinders:
			if _on_cinder(c, ball):
				facts.append({"kind": "drag", "accel": -Vector3(velocity.x, 0.0, velocity.z) * float(c["spec"]["drag"])})
				break
	var lens: Node3D = null
	for t in tubes:
		t["tube"].light(ball, delta)
		var found: Dictionary = t["tube"].takes(ball, velocity, delta)
		if not found.is_empty():
			facts.append(found.merged({"kind": "find", "id": t["spec"]["id"]}))
	for t in tubes:
		if _tube_ball.is_finite() and t["tube"].leaves(_tube_ball, ball):
			facts.append({"kind": "off_water"})
		var push: Vector3 = t["tube"].push(ball, velocity, held) + t["tube"].steer(ball, velocity, held)
		if push != Vector3.ZERO:
			facts.append({"kind": "water", "accel": push})
		if t["tube"].steers(ball):
			facts.append({"kind": "steered"})
		if t["tube"].has_lens(ball):
			lens = t["tube"]
			break
	if lens != _lens_tube:
		_lens_tube = lens
		facts.append({"kind": "lens_room", "room": lens})
	_tube_ball = ball
	_slams.clear()
	return facts


func set_cinder_glow(glow: float) -> void:
	if _cinder_mat == null or is_equal_approx(glow, _cinder_glow):
		return
	_cinder_glow = glow
	_cinder_mat.set_shader_parameter("glow", glow)


func steam(at: Vector3) -> void:
	_puff(at + Vector3.UP * 0.5, 2.5)


func _build_cinder(spec: Dictionary) -> Dictionary:
	if _cinder_mat == null:
		_cinder_mat = ShaderMaterial.new()
		_cinder_mat.shader = CINDER_SHADER
		_cinder_mat.set_shader_parameter("tex_grain", CINDER_GRAIN)
		_cinder_mat.set_shader_parameter("ember", Vector3(Palette.HAZARD.r, Palette.HAZARD.g, Palette.HAZARD.b))
	var mat := _cinder_mat
	var strips := []
	for s: Array in spec["strips"]:
		var yaw := deg_to_rad(float(s[2]))
		var along := Vector3(sin(yaw), 0.0, cos(yaw))
		var half := float(s[3]) * 0.5
		var a: Vector3 = ground.call(float(s[0]) - along.x * half, float(s[1]) - along.z * half, 0.0)
		var b: Vector3 = ground.call(float(s[0]) + along.x * half, float(s[1]) + along.z * half, 0.0)
		var band := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(float(s[4]) * 2.0, a.distance_to(b))
		band.mesh = plane
		band.material_override = mat
		var mid := (a + b) * 0.5 + Vector3.UP * 0.04
		var fwd := (b - a).normalized()
		var up := (Vector3.UP - fwd * fwd.dot(Vector3.UP)).normalized()
		band.transform = Transform3D(Basis(up.cross(fwd).normalized(), up, fwd), mid)
		add_child(band)
		strips.append({"centre": Vector2(float(s[0]), float(s[1])), "along": Vector2(along.x, along.z), "half": half, "side": float(s[4])})
	if not strips.is_empty():
		var thumper := instantiate_landmark("dig_bore_thumper")
		if thumper != null:
			thumper.name = "DigBoreThumper"
			var s0: Dictionary = strips[0]
			var c0: Vector2 = s0["centre"]
			var a0: Vector2 = s0["along"]
			var side0 := Vector2(a0.y, -a0.x)
			var anchor_2d := c0 + side0 * (float(s0["side"]) + 1.8)
			thumper.position = ground.call(anchor_2d.x, anchor_2d.y, 0.0)
			_range_tree(thumper)
			add_child(thumper)
	return {"spec": spec, "strips": strips}


func _build_glaze(spec: Dictionary, incremental := false) -> Dictionary:
	var strips := []
	for s: Array in spec["strips"]:
		var yaw := deg_to_rad(float(s[2]))
		strips.append({"centre": Vector2(float(s[0]), float(s[1])), "along": Vector2(sin(yaw), cos(yaw)), "half": float(s[3]) * 0.5, "inner": float(s[4]), "outer": float(s[5])})
	var finish := String(spec.get("finish", ""))
	if bool(spec.get("sheen", false)) and not strips.is_empty() and GLAZE_FINISHES.has(finish):
		if not _glaze_job.is_empty():
			_step_glaze_job(-1)
		_start_glaze_sheen(strips, finish, bool(spec.get("ends_at_walls", false)))
		_step_glaze_job(Time.get_ticks_usec() + GLAZE_SLICE_USEC if incremental else -1)
	return {"spec": spec, "strips": strips}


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


static func glaze_material_for(finish: String) -> Material:
	if not GLAZE_FINISHES.has(finish):
		return null
	return load(String(GLAZE_FINISHES[finish])) as Material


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
	# Build control points: start end of first strip, all strip centres, end of last strip.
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


func _start_glaze_sheen(strips: Array, finish: String, ends_at_walls := false) -> void:
	_glaze_job = {
		"deck": DeckGround.without_terraces(map.park["park_rows"], ground) if ends_at_walls else Callable(),
		"child_index": get_child_count(),
		"chains": _group_glaze_chains(strips),
		"finish": finish,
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
			var total: float = float(chain["total"])
			var n_pts := pts.size()
			if n_pts >= 2:
				while int(_glaze_job["side_idx"]) < 2:
					var sign_v := -1.0 if int(_glaze_job["side_idx"]) == 0 else 1.0
					var ri: int = int(_glaze_job["row_idx"])
					var prev_base: int = int(_glaze_job["row_base"])
					while ri < n_pts:
						var p: Vector2 = pts[ri]
						var p_prev: Vector2 = pts[maxi(0, ri - 1)]
						var p_next: Vector2 = pts[mini(n_pts - 1, ri + 1)]
						var tan_v := p_next - p_prev
						var along := tan_v.normalized() if tan_v.length_squared() > 0.00001 else Vector2.DOWN
						var side := Vector2(along.y, -along.x) * sign_v
						var inner: float = float(ins[ri])
						var outer: float = float(outs[ri])
						var arc_m: float = float(arcs[ri])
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
	var finish: String = String(_glaze_job["finish"])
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
	var slick := _build_glaze({"strips": [strip], "push": push, "cap": cap})
	slick["spilt"] = true
	glazes.append(slick)


func _on_glaze(g: Dictionary, ball: Vector3, velocity: Vector3) -> bool:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < GLAZE_FROM or speed > float(g["spec"]["cap"]):
		return false
	if ball.y - ground.call(ball.x, ball.z, 0.0).y > CINDER_REACH:
		return false
	var p := Vector2(ball.x, ball.z)
	for s: Dictionary in g["strips"]:
		var rel: Vector2 = p - s["centre"]
		var v := absf(rel.dot(Vector2(s["along"].y, -s["along"].x)))
		if absf(rel.dot(s["along"])) <= s["half"] and v >= s["inner"] and v <= s["outer"]:
			return true
	return false


func _on_cinder(c: Dictionary, ball: Vector3) -> bool:
	var floor_y: float = ground.call(ball.x, ball.z, 0.0).y
	if ball.y - floor_y > CINDER_REACH:
		return false
	var p := Vector2(ball.x, ball.z)
	for s: Dictionary in c["strips"]:
		var rel: Vector2 = p - s["centre"]
		var u: float = rel.dot(s["along"])
		var v: float = rel.dot(Vector2(s["along"].y, -s["along"].x))
		if absf(u) <= s["half"] and absf(v) <= s["side"]:
			return true
	return false


var _contr_accum := 0.0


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
	for v in valves:
		var plume = v.get("plume")
		if plume != null and is_instance_valid(plume) and plume.visible:
			plume.rotate_y(delta * 0.8)
	for s in sluice_valves:
		var wheel = s.get("wheel")
		if (s["state"] == "warning" or s["state"] == "surging") and wheel != null and is_instance_valid(wheel):
			(wheel as Node3D).rotation.z += delta * 4.0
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


func _notification(what: int) -> void:
	if what != NOTIFICATION_VISIBILITY_CHANGED or is_visible_in_tree():
		return
	for s in sluice_valves:
		if s["state"] == "warning" or s["state"] == "surging":
			_enter_sluice_charge(s)


func _exit_tree() -> void:
	_drop_ball()
	for s in sluice_valves:
		_drop_sluice_hazard(s)
		var dev = s.get("device")
		if dev != null and is_instance_valid(dev) and dev.system != null and is_instance_valid(dev.system) and dev.system.has_method("unregister"):
			dev.system.unregister(dev)
			dev.system = null
		s["device"] = null


static func _at_mouth(ball: Vector3, mouth: Vector3, radius: float, height := 3.0) -> bool:
	return Vector2(ball.x - mouth.x, ball.z - mouth.z).length() <= radius and absf(ball.y - mouth.y) < height


static func _recipe_of(spec: Dictionary) -> String:
	return String(spec.get("recipe", ""))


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
			var shell_index: int = int(entry[1])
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


static func _aim_basis(aim: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(aim.x, aim.z))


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


func _build_barge(spec: Dictionary) -> Dictionary:
	var body := AnimatableBody3D.new()
	body.name = spec["id"]
	body.sync_to_physics = true
	var size: Vector3 = spec["size"]
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var deck := MeshInstance3D.new()
	body.add_child(deck)
	var floor_at := Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5 - 1.0, 0.0))
	var skin_at := Transform3D(Basis.from_scale(Vector3(size.x / SKIN_BARGE_SIDE, 1.0, size.z / SKIN_BARGE_SIDE)), floor_at.origin)
	if _recipe_of(spec) == "barge" and not _skin_views(spec, "barge", deck, skin_at).is_empty():
		pass
	elif RecipeProps.base("barge", deck, floor_at).is_empty():
		deck.mesh = PropMeshes.barge_hull(size)
		deck.material_override = PropMeshes.weathered_material(Palette.SANDSTONE, 0.78, 0.18, 0.0, "barge_hull")
	else:
		RecipeProps.shells("barge", deck, floor_at)
	add_child(body)
	return {"spec": spec, "body": body, "deck": deck, "time": 0.0, "tilt": Vector2.ZERO, "last": Vector3.INF, "velocity": Vector3.ZERO}


func on_barge(b: Dictionary, ball: Vector3) -> bool:
	var body: AnimatableBody3D = b["body"]
	var size: Vector3 = b["spec"]["size"]
	var local := ball - body.global_position
	return absf(local.x) <= size.x * 0.5 + 0.5 and absf(local.z) <= size.z * 0.5 + 0.5 \
		and local.y > size.y * 0.5 and local.y < size.y * 0.5 + 1.8


static func barge_offset(spec: Dictionary, t: float) -> float:
	var travel: float = spec["travel"]
	var dwell: float = spec["dwell"]
	var period := 2.0 * (travel + dwell)
	var s := fposmod(t, period)
	if s < dwell:
		return 0.0
	if s < dwell + travel:
		return smoothstep(0.0, 1.0, (s - dwell) / travel)
	if s < 2.0 * dwell + travel:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (s - 2.0 * dwell - travel) / travel)


const BARGE_TILT := 3.0


static func barge_tilt(local: Vector3, size: Vector3) -> Vector2:
	var fx := clampf(local.x / (size.x * 0.5), -1.0, 1.0)
	var fz := clampf(local.z / (size.z * 0.5), -1.0, 1.0)
	return Vector2(fz, -fx) * deg_to_rad(BARGE_TILT)


func _place_barge(b: Dictionary, ball: Vector3) -> void:
	var spec: Dictionary = b["spec"]
	var at: Vector3 = (spec["a"] as Vector3).lerp(spec["b"], barge_offset(spec, b["time"]))
	var size: Vector3 = spec["size"]
	var target := Vector2.ZERO
	if ball != Vector3.INF:
		var local: Vector3 = ball - ((get_parent() as Node3D).global_position + at)
		if absf(local.x) < size.x * 0.5 and absf(local.z) < size.z * 0.5 and local.y > 0.0 and local.y < size.y + 2.5:
			target = barge_tilt(local, size)
	b["tilt"] = (b["tilt"] as Vector2).lerp(target, 0.05)
	var tilt: Vector2 = b["tilt"]
	var body: AnimatableBody3D = b["body"]
	body.transform = Transform3D(Basis.IDENTITY, at)
	(b["deck"] as MeshInstance3D).basis = Basis.from_euler(Vector3(tilt.x, 0.0, tilt.y))


func barge_position(index: int) -> Vector3:
	return barges[index]["body"].global_position


# A ball that rolls across an aimed lift on its way elsewhere is let be. One that rests on it or slams onto it wants up.
func _slammed_lift(l: Dictionary) -> bool:
	return _slams.any(func(at: Vector3) -> bool:
		return Vector2(at.x - l["home"].x, at.z - l["home"].z).length() <= float(l["spec"]["radius"]) + Tuning.RADIUS \
			and absf(at.y - l["home"].y) <= LIFT_CATCH_M)


func _lift_throw(l: Dictionary, ball: Vector3, velocity: Vector3) -> Array:
	var ride = RideRail.arc("lift", ball, l["aim"]["to"], Vector2(velocity.x, velocity.z).length(), LIFT_THROW_MPS, LIFT_MIN_FLIGHT_S, gravity,
		{"release_heading": l["aim"]["heading"]})
	return [{"kind": "ride", "ride": ride}, {"kind": "fact", "fact": "lift_fired", "at": l["home"]}]


func _step_weighed(l: Dictionary, delta: float, ball: Vector3, velocity: Vector3, riding: bool, facts: Array) -> void:
	var cycle: SteamCycle = l["cycle"]
	var weigh: Dictionary = l["weigh"]
	var radius := float(l["spec"]["radius"])
	var top: float = l["body"].global_position.y + LIFT_PROFILE[0].y
	var out := Vector2(ball.x - l["home"].x, ball.z - l["home"].z).length()
	var held := out <= radius + LIFT_BESIDE_M
	if not (held and cycle.phase in [SteamCycle.HOLDING, SteamCycle.RETURNING]):
		cycle.step(delta)
	var on: bool = not l["still"] and not riding and out <= radius and absf(ball.y - top - Tuning.RADIUS) <= LIFT_ON_M - Tuning.RADIUS
	# A ball that rolls across fast gets no answer: nothing moves or sounds that could read as a hit.
	var taken := on and Vector2(velocity.x, velocity.z).length() < float(weigh["slow_mps"])
	if taken and not l["laden"]:
		facts.append({"kind": "fact", "fact": "lift_weighed", "at": ball})
	l["laden"] = taken
	l["rested"] = l["rested"] + delta if taken else 0.0
	var asks: bool = l["rested"] >= float(weigh["rest_s"]) - delta * 0.5 or not l["aim"].is_empty() and not riding and _slammed_lift(l)
	if asks and not l["aim"].is_empty() and cycle.trigger():
		facts.append_array(_lift_throw(l, ball, velocity))
		_puff(l["home"] + Vector3.UP * 0.5, 4.0)
	elif asks and cycle.trigger():
		facts.append({"kind": "fact", "fact": "lift_fired", "at": l["home"]})
		_puff(l["home"] + Vector3.UP * 0.5, 4.0)
	_place_lift(l)
	var resting := cycle.phase in [SteamCycle.CHARGING, SteamCycle.READY]
	var hold: float = clampf(l["rested"] / float(weigh["rest_s"]), 0.0, 1.0) if resting else cycle.gauge()
	_needle(l["needle"], hold)
	_close_rim(l, hold)
	_breathe(l, delta, resting and not taken and not l["still"] and out <= LIFT_BREATH_NEAR_M)


func _close_rim(l: Dictionary, share: float) -> void:
	var closers: Array = l["closers"]
	var shut := int(share * closers.size() + 0.001)
	if shut == l["shut"]:
		return
	l["shut"] = shut
	for i in closers.size():
		(closers[i] as MeshInstance3D).visible = i < shut


func _breathe(l: Dictionary, delta: float, near: bool) -> void:
	l["breath"] = fposmod(l["breath"] + delta, LIFT_BREATH_EVERY) if near else LIFT_BREATH_EVERY - LIFT_BREATH_FIRST_S
	var share: float = l["breath"] / LIFT_BREATH_S
	var out := near and share < 1.0
	var haze: MeshInstance3D = l["haze"]
	haze.visible = out
	if out:
		var mat := haze.material_override as ShaderMaterial
		mat.set_shader_parameter("alpha", sin(share * PI) * LIFT_BREATH_ALPHA)
		mat.set_shader_parameter("climb", share * 1.5)
	var give := LIFT_GIVE if l["laden"] else (LIFT_GIVE * sin(share * PI) if out else 0.0)
	var plate: Node3D = l["plate"]
	plate.position.y = move_toward(plate.position.y, -give, LIFT_GIVE_MPS * delta)
	# The rim gives less than the plate, so that it never sinks into the ground it lies on.
	(l["rim"] as Node3D).position.y = (l["foot"] as Vector3).y + plate.position.y * 0.75


# A strip round `foot` following the ground, from angle `from` to `to` (shares of a turn): flat between two radii, or
# standing on one of them when `height` is given.
func _rim_strip(st: SurfaceTool, foot: Vector3, from: float, to: float, inner: float, outer: float, height := 0.0) -> void:
	var across := 1 if height > 0.0 else 4
	var along := maxi(2, ceili((to - from) * 96.0))
	var at := func(i: int, k: int) -> Vector3:
		var turn := lerpf(from, to, float(i) / along) * TAU
		var r := outer if height > 0.0 else lerpf(inner, outer, float(k) / across)
		var x := cos(turn) * r
		var z := sin(turn) * r
		var y: float = (ground.call(foot.x + x, foot.z + z, 0.0) as Vector3).y - foot.y
		y = clampf(y, -LIFT_RIM_REACH, LIFT_RIM_REACH) + LIFT_RIM_OVER
		return Vector3(x, y + (height * k if height > 0.0 else 0.0), z)
	for i in along:
		for k in across:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				st.set_uv(Vector2(lerpf(from, to, float(i + corner.x) / along), float(k + corner.y) / across))
				st.set_normal(Vector3.UP)
				st.add_vertex(at.call(i + corner.x, k + corner.y))


func _rim_part(parent: Node3D, st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = st.commit()
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(view)
	parent.add_child(view)
	return view


# The rim, its closing marks (hidden) and the breath (hidden) of a weighed lift.
func _build_rim(spec: Dictionary, foot: Vector3) -> Dictionary:
	var rim := Node3D.new()
	rim.name = String(spec["id"]) + "_rim"
	rim.position = foot
	add_child(rim)
	var radius := float(spec["radius"])
	var inner := radius * LIFT_RIM_SHARES.x
	var outer := radius * LIFT_RIM_SHARES.y
	var cream := PropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.8, 0.0, 0.0, "lift_rim")
	var dashes := SurfaceTool.new()
	dashes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var closers: Array[MeshInstance3D] = []
	for i in LIFT_RIM_MARKS:
		var from := float(i) / LIFT_RIM_MARKS
		var mid := from + LIFT_RIM_DASH / LIFT_RIM_MARKS
		_rim_strip(dashes, foot, from, mid, inner, outer)
		var gap := SurfaceTool.new()
		gap.begin(Mesh.PRIMITIVE_TRIANGLES)
		_rim_strip(gap, foot, mid, from + 1.0 / LIFT_RIM_MARKS, inner, outer)
		closers.append(_rim_part(rim, gap, cream))
		closers[i].visible = false
	_rim_part(rim, dashes, cream)
	var steam := SurfaceTool.new()
	steam.begin(Mesh.PRIMITIVE_TRIANGLES)
	_rim_strip(steam, foot, 0.0, 1.0, outer, outer, LIFT_BREATH_HEIGHT)
	var mat := ShaderMaterial.new()
	mat.shader = LiftBreathShader
	var haze := _rim_part(rim, steam, mat)
	haze.visible = false
	return {"rim": rim, "closers": closers, "haze": haze}


func _build_lift(spec: Dictionary) -> Dictionary:
	var at: Vector2 = spec["at"]
	var foot: Vector3 = ground.call(at.x, at.y, 0.0)
	var body := AnimatableBody3D.new()
	body.name = spec["id"]
	body.sync_to_physics = true
	var skin_scale: float = float(spec["radius"]) / SKIN_LIFT_RADIUS
	var outline: Array[Vector2] = []
	for p: Vector2 in LIFT_PROFILE:
		outline.append(Vector2(p.x * skin_scale, p.y))
	var plate_points := PackedVector3Array()
	for p: Vector2 in outline + [Vector2(outline[outline.size() - 1].x, LIFT_PLATE_FLOOR)]:
		if p.x > 0.0:
			for k in LIFT_SIDES:
				var a := TAU * float(k) / float(LIFT_SIDES)
				plate_points.append(Vector3(p.x * cos(a), p.y, p.x * sin(a)))
	var plate_shape := CollisionShape3D.new()
	plate_shape.name = "Plate"
	var hull := ConvexPolygonShape3D.new()
	hull.points = plate_points
	plate_shape.shape = hull
	body.add_child(plate_shape)
	var drum_r: float = outline[outline.size() - 1].x
	var drum_top: float = outline[outline.size() - 1].y
	var drum_len := float(spec["rise"]) + LIFT_DRUM_BELOW - LIFT_REST_SINK + drum_top
	var drum := CollisionShape3D.new()
	drum.name = "Drum"
	var cyl := CylinderShape3D.new()
	cyl.radius = drum_r
	cyl.height = drum_len
	drum.shape = cyl
	drum.position = Vector3.UP * (drum_top - drum_len * 0.5)
	body.add_child(drum)
	var plate_view := Node3D.new()
	plate_view.name = "PlateView"
	body.add_child(plate_view)
	var skinned := _recipe_of(spec) == "lift_platform" and not _skin_views(spec, "lift_platform", plate_view,
		Transform3D(Basis.from_scale(Vector3(skin_scale, 1.0, skin_scale)), Vector3.ZERO)).is_empty()
	if not skinned:
		var plate := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_lathe(st, outline)
		plate.mesh = st.commit()
		plate.material_override = Palette.striped(Palette.COPPER, Palette.CHARCOAL)
		plate_view.add_child(plate)
	var drum_view := _drum_view(drum_r, drum_top, drum_len)
	body.add_child(drum_view)
	Heavy.mark(body, "wood", drum_len, [drum_view], false, drum_top)
	add_child(body)
	var home := foot + Vector3.DOWN * LIFT_REST_SINK
	var needle := _dial(foot + Vector3(float(spec["radius"]) + 1.6, 0.0, 0.0), spec)
	var item := {"spec": spec, "body": body, "home": home, "needle": needle, "cycle": null,
		"plate": plate_view, "layer": body.collision_layer, "weigh": _weighing(spec).duplicate(), "rested": 0.0, "laden": false, "still": false}
	if not item["weigh"].is_empty():
		item.merge({"foot": foot, "breath": 0.0, "shut": -1})
		item.merge(_build_rim(spec, foot))
	return item


func _drum_view(r: float, top: float, length: float) -> Node3D:
	var copper := SurfaceTool.new()
	var charcoal := SurfaceTool.new()
	copper.begin(Mesh.PRIMITIVE_TRIANGLES)
	charcoal.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := top
	var bottom := top - length
	_lathe(charcoal, [Vector2(r, y), Vector2(r, y - LIFT_BAND * 2.0)], bottom, top)
	y -= LIFT_BAND * 2.0
	while y > bottom:
		var y1 := maxf(y - (LIFT_BAND_EVERY - LIFT_BAND), bottom)
		_lathe(copper, [Vector2(r, y), Vector2(r, y1)], bottom, top)
		y = y1
		if y > bottom:
			y1 = maxf(y - LIFT_BAND, bottom)
			_lathe(charcoal, [Vector2(r, y), Vector2(r, y1)], bottom, top)
			y = y1
	var view := Node3D.new()
	view.name = "DrumView"
	for part: Array in [["Copper", copper, _copper_mat], ["Bands", charcoal, _needle_mat]]:
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = (part[1] as SurfaceTool).commit()
		mi.material_override = part[2]
		_range_part(mi)
		view.add_child(mi)
	return view


static func _lathe(st: SurfaceTool, outline: Array, shade_bottom := INF, shade_top := INF) -> void:
	var shaded := is_finite(shade_bottom) and is_finite(shade_top) and shade_top > shade_bottom + 0.001
	for i in outline.size() - 1:
		var p0: Vector2 = outline[i]
		var p1: Vector2 = outline[i + 1]
		var tangent := p1 - p0
		if tangent.length() < 0.0001:
			continue
		var n := Vector2(-tangent.y, tangent.x).normalized()
		var v0 := lerpf(0.76, 1.06, clampf((p0.y - shade_bottom) / (shade_top - shade_bottom), 0.0, 1.0)) if shaded else 1.0
		var v1 := lerpf(0.76, 1.06, clampf((p1.y - shade_bottom) / (shade_top - shade_bottom), 0.0, 1.0)) if shaded else 1.0
		var c0 := Color(v0, v0, v0, 1.0)
		var c1 := Color(v1, v1, v1, 1.0)
		var cols := [c0, c0, c1, c1]
		for k in LIFT_SIDES:
			var a0 := TAU * float(k) / float(LIFT_SIDES)
			var a1 := TAU * float(k + 1) / float(LIFT_SIDES)
			var quad := [Vector3(p0.x * cos(a0), p0.y, p0.x * sin(a0)), Vector3(p0.x * cos(a1), p0.y, p0.x * sin(a1)),
				Vector3(p1.x * cos(a1), p1.y, p1.x * sin(a1)), Vector3(p1.x * cos(a0), p1.y, p1.x * sin(a0))]
			var normals := [Vector3(n.x * cos(a0), n.y, n.x * sin(a0)), Vector3(n.x * cos(a1), n.y, n.x * sin(a1)),
				Vector3(n.x * cos(a1), n.y, n.x * sin(a1)), Vector3(n.x * cos(a0), n.y, n.x * sin(a0))]
			for j: int in [0, 2, 1, 0, 3, 2]:
				if shaded:
					st.set_color(cols[j])
				st.set_normal(normals[j])
				st.add_vertex(quad[j])


func _rest_lift(l: Dictionary) -> void:
	l["cycle"] = _lift_cycle(l["spec"])
	l["aim"] = {}
	l["rested"] = 0.0
	l["laden"] = false
	l["plate"].position = Vector3.ZERO
	if not l["weigh"].is_empty():
		_still_lift(l, false)
		_close_rim(l, 0.0)
		_breathe(l, 0.0, false)
	_place_lift(l)


# Weighed lifts within `reach` of a fight throw nobody while it is on. Their plates are dark and their rims gone, or they
# would be the brightest target on the ground. One that is aimed for somebody keeps working.
func still_lifts(near: Vector3, reach: float, still: bool) -> void:
	for l in lifts:
		if l["weigh"].is_empty() or Vector2(l["home"].x - near.x, l["home"].z - near.z).length() > reach:
			continue
		_still_lift(l, still and l["aim"].is_empty())


func _still_lift(l: Dictionary, still: bool) -> void:
	if l["still"] == still:
		return
	l["still"] = still
	l["rim"].visible = not still
	for view: MeshInstance3D in l["plate"].find_children("*", "MeshInstance3D", true, false):
		view.material_overlay = _needle_mat if still else null


func _place_lift(l: Dictionary) -> void:
	var ext: float = l["cycle"].extension() if l["cycle"] != null else 0.0
	var body: AnimatableBody3D = l["body"]
	# A weighed lift at rest is solid to nothing: a ball rolls on the ground it lies in, not on a lip over it.
	if not l["weigh"].is_empty():
		var layer: int = l["layer"] if ext > 0.0 else 0
		if body.collision_layer != layer:
			body.collision_layer = layer
	var place := Transform3D(Basis.IDENTITY, (l["home"] as Vector3) + Vector3.UP * float(l["spec"]["rise"]) * ext)
	if body.transform != place:
		body.transform = place


# Where a waiting lift throws whoever rolls onto it, and which way they land rolling. An empty heading disarms it.
# Says where its plate is, or INF when this map has no such lift.
func aim_lift(id: String, to: Vector3, heading: Vector3) -> Vector3:
	for l in lifts:
		if String(l["spec"]["id"]) == id:
			l["aim"] = {} if heading == Vector3.ZERO else {"to": to, "heading": heading}
			if not l["aim"].is_empty():
				_still_lift(l, false)
			return (l["home"] as Vector3) + Vector3.UP * LIFT_REST_SINK
	return Vector3.INF


# A cloud of the machines' own steam, for a neighbour of theirs that blows.
func steam_cloud(at: Vector3, size: float) -> void:
	_puff(at, size)


func lift_top(index: int) -> float:
	return lifts[index]["body"].global_position.y + 0.5


func _build_launcher(spec: Dictionary) -> Dictionary:
	var at: Vector2 = spec["at"]
	var mouth: Vector3 = ground.call(at.x, at.y, 1.0)
	var root := Node3D.new()
	root.name = spec["id"]
	add_child(root)
	var ring := MeshInstance3D.new()
	ring.mesh = PropMeshes.launcher_mouth_ring(float(spec["radius"]))
	ring.material_override = GuideMarks.make_mouth_ring_material(_world_for_map(map), float(spec["radius"]))
	ring.position = mouth + Vector3.DOWN * 0.8
	root.add_child(ring)
	var target: Vector3 = spec["target"]
	var aim := Vector3(target.x - mouth.x, 0.0, target.z - mouth.z).normalized()
	var arm: MeshInstance3D = null
	var style: String = spec["style"]
	var skin_xf := Transform3D(_aim_basis(aim), mouth)
	var skinned := false
	var cradle: StrikeRig
	if spec.has("wants"):
		cradle = StrikeRig.new()
		root.add_child(cradle)
		cradle.setup(StrikeRig.CRADLE, mouth - aim * 4.0 - Vector3.UP)
		cradle.basis = _aim_basis(-aim)
		skinned = true
	elif STYLE_RECIPE.get(style, "") != "" and _recipe_of(spec) == STYLE_RECIPE[style]:
		skinned = not _skin_views(spec, _recipe_of(spec), root, skin_xf).is_empty()
	match spec["style"]:
		"cannon" when skinned:
			pass
		"trebuchet" when skinned:
			arm = MeshInstance3D.new()
			arm.name = "TrebuchetArm"
			arm.position = mouth - aim * 6.0 + Vector3.UP * 10.5
			root.add_child(arm)
			_skin_views(spec, "trebuchet", arm, Transform3D.IDENTITY, "arm", false)
		"geyser" when skinned:
			var steam := MeshInstance3D.new()
			steam.mesh = PropMeshes.fluted_plume_column(1.6, 2.4, 10.0)
			steam.material_override = _rising_air_mat(5.0, 0.52, 2.0)
			steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			steam.position = mouth + Vector3.UP * 4.0
			root.add_child(steam)
			arm = steam
		"cannon":
			var barrel := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 2.0
			bm.bottom_radius = 2.8
			bm.height = 8.0
			barrel.mesh = bm
			barrel.material_override = _rust_mat
			barrel.position = mouth - aim * 5.0 + Vector3.UP * 2.0
			barrel.basis = Basis.looking_at(aim + Vector3.UP * 0.9, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			root.add_child(barrel)
			arm = barrel
			var band := MeshInstance3D.new()
			band.mesh = PropMeshes.cannon_band_collar()
			band.material_override = _copper_mat
			band.position = barrel.position
			band.basis = barrel.basis
			root.add_child(band)
		"steam_lift":
			var plate := MeshInstance3D.new()
			plate.mesh = PropMeshes.thermal_grate(float(spec["radius"]) - 0.8)
			plate.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.64, 0.42, 0.0, "steam_lift_plate")
			plate.position = mouth + Vector3.DOWN * 0.85
			root.add_child(plate)
			arm = MeshInstance3D.new()
			arm.mesh = PropMeshes.lift_piston()
			arm.scale = Vector3(1.2, 0.5, 1.2)
			arm.material_override = _copper_mat
			arm.position = mouth - aim * (float(spec["radius"]) + 1.5) + Vector3.UP * 2.0
			root.add_child(arm)
		"trebuchet":
			for side in [-1.0, 1.0]:
				var post := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = Vector3(1.0, 12.0, 1.0)
				post.mesh = pm
				post.material_override = _rust_mat
				post.position = mouth - aim * 6.0 + aim.cross(Vector3.UP) * side * 3.0 + Vector3.UP * 5.0
				root.add_child(post)
			arm = MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(1.0, 1.0, 20.0)
			arm.mesh = am
			arm.material_override = _copper_mat
			arm.position = mouth - aim * 6.0 + Vector3.UP * 10.5
			root.add_child(arm)
		"geyser":
			var column := MeshInstance3D.new()
			column.mesh = PropMeshes.fluted_plume_column(1.6, 2.4, 10.0)
			column.material_override = _rising_air_mat(5.0, 0.52, 2.0)
			column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			column.position = mouth + Vector3.UP * 4.0
			root.add_child(column)
			arm = column
	_range_tree(root)
	var needle := _dial(mouth + aim.cross(Vector3.UP) * (float(spec["radius"]) + 2.0) + Vector3.DOWN * 1.0, spec)
	var bite_body := _make_bite_body(String(spec["id"]) + "_bite", mouth + Vector3.UP * LAUNCHER_BITE_LIFT, LAUNCHER_BITE_R, self)
	var collar := _attach_bite_collar(bite_body, 1.35)
	var ride = RideRail.arc(String(spec["style"]), mouth, target, float(spec["floor"]), float(spec["floor"]), float(spec["min_flight"]), gravity)
	var guide: Node3D
	if guide_marks != null and is_instance_valid(guide_marks):
		guide = guide_marks.flight(String(spec["id"]), mouth, ride, target, float(spec["radius"]), spec)
	return {"spec": spec, "guide": guide, "lid": null, "root": root, "mouth": mouth, "aim": aim, "cradle": cradle, "ring": ring, "needle": needle, "arm": arm, "cycle": null,
		"bite_body": bite_body, "bite_collar": collar}


# A shut launcher wears a lid and throws nobody. Its steam, its ring and its painted landing are gone meanwhile.
func shut_launcher(id: String, shut: bool) -> void:
	for l in launchers:
		if l.spec.id != id or _is_shut(l) == shut:
			continue
		if l.lid == null:
			l.lid = _build_lid(l)
		l.lid.visible = shut
		l.ring.visible = not shut
		if l.arm != null:
			l.arm.visible = not shut
		if is_instance_valid(l.guide):
			l.guide.visible = not shut
		_set_bite_enabled(l.get("bite_body"), not shut)


func _is_shut(l: Dictionary) -> bool:
	return l.lid != null and l.lid.visible


# Only a launcher that is shut at some time has a lid.
func _build_lid(l: Dictionary) -> MeshInstance3D:
	var radius := float(l.spec.radius)
	var plate := CylinderMesh.new()
	plate.top_radius = radius * 0.8
	plate.bottom_radius = radius
	plate.height = LID_M
	var lid := MeshInstance3D.new()
	lid.mesh = plate
	lid.material_override = _rust_mat
	lid.position = l.mouth + Vector3.DOWN * (1.0 - LID_M * 0.5)
	l.root.add_child(lid)
	return lid


func _launcher_pose(l: Dictionary) -> void:
	var arm: MeshInstance3D = l["arm"]
	if arm == null:
		return
	var g: float = l["cycle"].gauge()
	match l["spec"]["style"]:
		"trebuchet":
			var aim: Vector3 = l["aim"]
			arm.basis = Basis.looking_at(aim.rotated(aim.cross(Vector3.UP).normalized(), lerpf(-0.9, 0.7, g)), Vector3.UP)
		"geyser", "steam_lift":
			arm.scale = Vector3(1.0, lerpf(0.2, 1.3, g), 1.0)
		"cannon":
			arm.scale = Vector3(1.0 + 0.08 * g, 1.0 - 0.14 * g, 1.0 + 0.08 * g)


func _build_cable(spec: Dictionary) -> Dictionary:
	var from: Vector3 = spec["from"]
	var to: Vector3 = spec["to"]
	var roped: bool = spec.has("sag_m")
	var sag_m := float(spec.get("sag_m", 0.0))
	var finish := String(spec.get("finish", ""))
	var has_bell: bool = not roped and guide_marks != null and is_instance_valid(guide_marks) and from.distance_to(to) >= GuideMarks.LAMP_SPACING_M
	add_child(SteelRope.build(from, to, sag_m, finish))
	var from_dir := to - from
	var flat_from_dir := Vector3(from_dir.x, 0.0, from_dir.z)
	if _zip_ring_scene == null and ResourceLoader.exists(ZIP_RING_MODEL):
		_zip_ring_scene = load(ZIP_RING_MODEL) as PackedScene
	var ring: Node3D
	if _zip_ring_scene != null:
		var ring_node := _zip_ring_scene.instantiate() as Node3D
		ring = ring_node
		ring_node.name = String(spec["id"]) + "_ShackleRing"
		_dress_grapple_glb(ring_node)
		if spec.has("hoop"):
			_paint_hoop(ring_node, load(HOOP_PAINTS[spec["hoop"]]))
		var ring_scale := float(spec["radius"]) / ZIP_RING_OUTER_REF_R
		ring_node.position = from
		if flat_from_dir.length_squared() > 0.001:
			ring_node.basis = Basis.looking_at(-flat_from_dir.normalized(), Vector3.UP)
		ring_node.scale = Vector3.ONE * ring_scale
		add_child(ring_node)
		HoopFade.attach(ring_node, float(spec["radius"]))
	else:
		var hook := MeshInstance3D.new()
		hook.mesh = PropMeshes.grapple_target_ring(float(spec["radius"]))
		hook.material_override = _hook_mat
		hook.position = from
		hook.basis = Basis.looking_at(flat_from_dir.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
		_range_part(hook)
		add_child(hook)
		var shackle := MeshInstance3D.new()
		shackle.name = "GrappleShackle"
		shackle.mesh = PropMeshes.grapple_hook_anchor()
		shackle.material_override = PropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.08), 0.56, 0.52, 0.0, "grapple_shackle")
		shackle.basis = Basis(Vector3.RIGHT, -PI * 0.5)
		shackle.position = shackle.basis * (Vector3.UP * (float(spec["radius"]) + 0.35))
		_range_part(shackle)
		hook.add_child(shackle)
	var floor_at: Vector3 = ground.call(from.x, from.z, 0.0)
	var clearance := from.y - floor_at.y - BALL_CLEARANCE
	var bite_r := maxf(CABLE_BITE_MIN_R, minf(float(spec["radius"]) * 0.55, clearance))
	var bite_body := _make_bite_body(String(spec["id"]) + "_bite", from, bite_r, self)
	var collar := _attach_bite_collar(bite_body, clampf(bite_r * 0.9, 1.1, 2.4))
	if collar != null:
		# It hangs where another cable may end.
		collar.material_override = _cable_bite_mat
		HoopFade.attach(collar, GuideMarks.SHACKLE_R_M * collar.scale.x)
	# A `hung` ring is held by what is built above it.
	if not spec.get("hung", false):
		_build_cable_mast(String(spec["id"]) + "_MastFrom", from, float(spec["radius"]), to - from, false, spec.get("mast", ""))
	var mast_sy := _build_cable_mast(String(spec["id"]) + "_MastTo", to, 1.2, from - to, true, spec.get("mast", ""))
	var clamp_node := SteelRope.build_end_clamp(from, to, sag_m, finish, has_bell, mast_sy)
	clamp_node.name = String(spec["id"]) + "_EndClamp"
	add_child(clamp_node)
	var lamps: Node3D
	if not roped and guide_marks != null and is_instance_valid(guide_marks):
		lamps = guide_marks.cable(String(spec["id"]), from, to, spec)
	var vane: WayVane = null
	# A `hung` ring has no room over it.
	if not spec.get("hung", false) and WayVane.fits(from, to):
		vane = WayVane.new(from, to, float(spec["radius"]), clampi(_world_for_map(map), 1, 3))
		add_child(vane)
		if ring != null:
			vane.stand_on(ring)
	# What hangs at the end thins before the lens and the ball: with the mast, or by itself where none stands.
	var holds: Node3D = clamp_node
	if mast_sy > 0.0:
		holds = get_node(NodePath(String(spec["id"]) + "_MastTo")) as Node3D
		HoopFade.fix_to_post(holds, clamp_node)
	else:
		HoopFade.attach_beam(clamp_node, SteelRope.CLAMP_R_M, (from - to).normalized() * SteelRope.CLAMP_LONG_M)
	if lamps != null:
		HoopFade.fix_to_post(holds, GuideMarks.bell_of(lamps))
	var car: TramCar = null
	if spec.has("car"):
		car = TramCar.new()
		car.name = String(spec["id"]) + "_Car"
		car.setup(from, to, spec["car"])
		add_child(car)
	return {"spec": spec, "still": false, "lamps": lamps, "vane": vane, "ring": ring, "from": from, "to": to, "rest": 0.0, "shunned": 0.0, "bite_body": bite_body, "bite_collar": collar,
		"bite_was_hooked": false, "car": car}


func valve_open(id: String) -> bool:
	return valves.any(func(v): return v["spec"]["id"] == id and v["open"])


func _build_valve(spec: Dictionary) -> Dictionary:
	var at: Vector2 = spec["at"]
	var foot: Vector3 = ground.call(at.x, at.y, 0.0)
	# Post, wheel and lamp lean together about the foot.
	var stand := Node3D.new()
	stand.name = String(spec["id"]) + "_stand"
	stand.position = foot
	add_child(stand)
	var wheel := Node3D.new()
	wheel.name = String(spec["id"]) + "_wheel"
	wheel.position = Vector3.UP * 1.6
	wheel.rotation.x = PI * 0.5
	stand.add_child(wheel)
	for v in RecipeProps.base("valve_wheel", wheel, Transform3D.IDENTITY):
		_range_part(v)
	RecipeProps.shells("valve_wheel", wheel, Transform3D.IDENTITY)
	for v in RecipeProps.base("valve_wheel_mount", stand, Transform3D.IDENTITY):
		_range_part(v)
	RecipeProps.shells("valve_wheel_mount", stand, Transform3D.IDENTITY)
	var d: Dictionary = spec["door"]
	var dat: Vector2 = d["at"]
	var door_foot: Vector3 = ground.call(dat.x, dat.y, 0.0)
	var size: Vector3 = d["size"]
	var door := StaticBody3D.new()
	door.name = String(spec["id"]) + "_door"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	door.add_child(shape)
	var view := ModelKit.part(DOOR_MODEL, ["ValveDoor"], "ValveDoor", door)
	if view != null:
		view.scale = size / DOOR_MODEL_SIZE
	else:
		var mesh := MeshInstance3D.new()
		mesh.mesh = PropMeshes.valve_door_slab(size)
		mesh.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.68, 0.35, 0.0, "valve_door")
		door.add_child(mesh)
	door.position = door_foot + Vector3.UP * (size.y * 0.5 - 0.5)
	door.rotation.y = d["turn"]
	_range_tree(door)
	add_child(door)
	var plume: MeshInstance3D = null
	var vent = spec.get("vent")
	if vent != null:
		var vat: Vector2 = vent["at"]
		var vfoot: Vector3 = ground.call(vat.x, vat.y, 0.0)
		plume = MeshInstance3D.new()
		plume.mesh = PropMeshes.fluted_plume_column(1.4, 3.0, 18.0)
		plume.material_override = _painted_unshaded(Color(Palette.ANCIENT, 0.35), 2.4)
		plume.position = vfoot + Vector3.UP * 9.0
		plume.visible = false
		add_child(plume)
		_dashed_ring(vfoot + Vector3.UP * 0.1, vent["radius"])
	var beacon_mat := _painted_unshaded(Palette.AMBER, 0.8)
	var lamp := MeshInstance3D.new()
	lamp.name = String(spec["id"]) + "_beacon"
	lamp.mesh = PropMeshes.beacon_cap_dome(0.26, 0.22, 0.34)
	lamp.material_override = beacon_mat
	lamp.position = Vector3.UP * 2.55
	_range_part(lamp, DIAL_VIEW_END_M)
	stand.add_child(lamp)
	var bite_body := _make_bite_body(String(spec["id"]) + "_bite", foot + Vector3.UP * 1.8, VALVE_BITE_R, self)
	var collar := _attach_bite_collar(bite_body, 1.15)
	return {"spec": spec, "wheel": wheel, "door": door, "door_home": door.position, "plume": plume, "open": false,
		"sink": 0.0, "spin": 0.0, "at": foot + Vector3.UP * 1.6, "lean": Lean.new(stand, VALVE_LEANS), "beacon_mat": beacon_mat, "bite_body": bite_body,
		"bite_collar": collar}


# Post and wheel lean from every touch, open or shut. The one that opens it has its own sound.
func _knock_valve(v: Dictionary, delta: float, ball: Vector3, velocity: Vector3, opens: bool, facts: Array) -> void:
	var lean: Lean = v["lean"]
	lean.step(delta)
	var share := lean.touched(ball - (v["at"] as Vector3), velocity, RAM_REACH if opens else VALVE_TOUCH_M, VALVE_HIGH_M)
	if share <= 0.0:
		return
	lean.knock(velocity, share)
	if not opens:
		facts.append({"kind": "fact", "fact": "wheel_knocked", "at": ball})


func _step_valve(v: Dictionary, delta: float, ball: Vector3, planar: float, kit, facts: Array) -> void:
	if v["open"]:
		if float(v["spin"]) < 1.0:
			v["spin"] = minf(1.0, float(v["spin"]) + delta / 0.45)
			var u := 1.0 - pow(1.0 - float(v["spin"]), 3.0)
			v["wheel"].rotation.z = TAU * u
		if v["sink"] < 1.0:
			v["sink"] = minf(1.0, v["sink"] + delta / DOOR_SECONDS)
			v["door"].position = (v["door_home"] as Vector3) + Vector3.DOWN * DOOR_SINK * v["sink"]
		if v["sink"] >= 1.0 and _cache_rules != null and v.has("cache_site"):
			_cache_rules._watch_pickup(v["cache_site"], ball)
		return
	var at: Vector3 = v["at"]
	var smashed := planar >= cruise and Vector2(ball.x - at.x, ball.z - at.z).length() <= RAM_REACH and absf(ball.y - at.y) < 3.0
	for s in _slams:
		if s.distance_to(at) <= SLAM_REACH:
			smashed = true
	var bite_body: Node3D = v.get("bite_body")
	var yanked: bool = kit != null and bite_body != null and bool(kit.hooked) and kit.anchor_body == bite_body \
		and (bool(kit.winching) or planar >= VALVE_YANK_MIN_SPEED)
	if not smashed and not yanked:
		return
	_turn_open(v)
	v["spin"] = 0.08
	v["wheel"].rotation.z = 0.5
	if yanked and kit.has_method("drop_line"):
		kit.drop_line("yank")
		facts.append({"kind": "fact", "fact": "valve_yanked", "at": at})
	facts.append({"kind": "fact", "fact": "valve_smashed", "at": at})
	facts.append({"kind": "fact", "fact": "route_opened", "at": v["door_home"]})
	_open_cache(v, at, facts)
	_puff(at, 5.0)
	var vent = v["spec"].get("vent")
	if vent != null:
		var vat: Vector2 = vent["at"]
		facts.append({"kind": "fact", "fact": "reactor_vented", "at": v["plume"].position})
		if Vector2(ball.x, ball.z).distance_to(vat) > float(vent["radius"]):
			facts.append({"kind": "codex", "id": "do_not_open_until_clear", "at": at})


func _turn_open(v: Dictionary) -> void:
	v["open"] = true
	_put_bite_away(v)
	var bmat: StandardMaterial3D = v.get("beacon_mat")
	if bmat != null:
		bmat.albedo_color = Palette.CHARCOAL
	if v["spec"].get("vent") != null:
		v["plume"].visible = true


func _put_bite_away(d: Dictionary) -> void:
	_set_bite_enabled(d.get("bite_body"), false)
	if d.get("bite_collar") != null:
		(d["bite_collar"] as Node3D).visible = false


func _build_sluice_valve(spec: Dictionary) -> Dictionary:
	var id := String(spec["id"])
	var at_2d := _vec2_of(spec.get("at", Vector2.ZERO))
	var foot: Vector3 = ground.call(at_2d.x, at_2d.y, 0.0)
	var holder := Node3D.new()
	holder.name = id
	add_child(holder)
	var wheel := Node3D.new()
	wheel.name = id + "_wheel"
	wheel.position = foot + Vector3.UP * 1.6
	wheel.rotation.x = PI * 0.5
	holder.add_child(wheel)
	if RecipeProps.base("valve_wheel", wheel, Transform3D.IDENTITY).is_empty():
		var rim := MeshInstance3D.new()
		rim.mesh = PropMeshes.sluice_wheel()
		rim.position = Vector3(0.0, 0.38, 0.0)
		rim.material_override = PropMeshes.weathered_material(Palette.RUST, 0.68, 0.38, 0.0, "sluice_wheel", true, 2.2)
		wheel.add_child(rim)
	else:
		RecipeProps.shells("valve_wheel", wheel, Transform3D.IDENTITY)
	if RecipeProps.base("valve_wheel_mount", holder, Transform3D(Basis.IDENTITY, foot)).is_empty():
		var post := MeshInstance3D.new()
		post.mesh = PropMeshes.sluice_post()
		post.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.62, 0.44, 0.0, "sluice_post", true, 2.2)
		post.position = foot + Vector3.UP * 0.8
		holder.add_child(post)
	else:
		RecipeProps.shells("valve_wheel_mount", holder, Transform3D(Basis.IDENTITY, foot))
	var lane: Dictionary = spec.get("lane", {})
	var from_2d := _vec2_of(lane.get("from", at_2d), at_2d)
	var lane_from: Vector3 = ground.call(from_2d.x, from_2d.y, 0.0)
	var dir := Vector3.FORWARD
	var length := SURGE_DEFAULT_LENGTH
	if lane.has("to"):
		var to_2d := _vec2_of(lane["to"], from_2d + Vector2(0.0, SURGE_DEFAULT_LENGTH))
		var span := to_2d - from_2d
		if span.length() > 0.01:
			dir = Vector3(span.x, 0.0, span.y).normalized()
			length = float(lane.get("length", span.length()))
	else:
		var dir_2d := _vec2_of(lane.get("dir", Vector2(0.0, 1.0)), Vector2(0.0, 1.0))
		if dir_2d.length() > 0.01:
			dir = Vector3(dir_2d.x, 0.0, dir_2d.y).normalized()
		length = float(lane.get("length", SURGE_DEFAULT_LENGTH))
	length = maxf(1.0, length)
	var half_width := maxf(0.5, float(lane.get("half_width", float(lane.get("width", SURGE_DEFAULT_HALF_WIDTH * 2.0)) * 0.5)))
	var reach := maxf(0.5, float(lane.get("reach", SURGE_REACH)))
	var charge := maxf(0.1, float(spec.get("charge", SURGE_DEFAULT_CHARGE)))
	var price := maxi(0, int(spec.get("price", 0)))
	var side := Vector3.UP.cross(dir).normalized()
	var needle := _dial(foot + side * 2.2, spec)
	var gauge_tower := instantiate_landmark("sluice_gauge_tower")
	if gauge_tower != null:
		gauge_tower.name = "SluiceGaugeTower"
		gauge_tower.position = foot - side * 2.4
		holder.add_child(gauge_tower)
	var pay_ring: MeshInstance3D = null
	var pay_device: SluicePayDevice = null
	if price > 0:
		pay_ring = MeshInstance3D.new()
		pay_ring.name = id + "_pay_ring"
		pay_ring.mesh = PropMeshes.sluice_pay_ring()
		pay_ring.material_override = _ring_mat
		pay_ring.position = foot + Vector3.UP * 0.45
		holder.add_child(pay_ring)
		pay_device = SluicePayDevice.new()
		pay_device.owner_contraptions = self
		pay_device.valve_id = id
		pay_device.position = foot
		holder.add_child(pay_device)
		pay_device.setup(_resolve_ctx(), _resolve_interact(), {"id": id})
	_range_tree(holder)
	if not is_in_group("world_telegraphs"):
		add_to_group("world_telegraphs")
	return {
		"spec": spec,
		"holder": holder,
		"wheel": wheel,
		"needle": needle,
		"pay_ring": pay_ring,
		"device": pay_device,
		"at": wheel.position,
		"lane_from": lane_from,
		"dir": dir,
		"length": length,
		"half_width": half_width,
		"reach": reach,
		"charge": charge,
		"price": price,
		"state": "ready",
		"charge_left": 0.0,
		"warn_elapsed": 0.0,
		"warn_seconds": SURGE_WARN_S,
		"last_warn_visible_s": 0.0,
		"hazard": null,
		"struck_enemies": {},
		"ball_hit": false,
		"props_broken_this_surge": false,
		"charges_fired": 0,
		"times_paid": 0,
		"enemies_thrown": 0,
		"ball_hits": 0,
		"props_broken": 0,
		"last_ball_toss": Vector3.ZERO,
	}


func _reset_sluice_valve(s: Dictionary) -> void:
	_drop_sluice_hazard(s)
	var charge: float = s["charge"]
	var offset: float = float(s["spec"].get("offset", charge))
	var ready := offset >= charge
	s["state"] = "ready" if ready else "charging"
	s["charge_left"] = 0.0 if ready else clampf(charge - offset, 0.0, charge)
	s["warn_elapsed"] = 0.0
	s["warn_seconds"] = maxf(SURGE_MIN_WARN, float(s["spec"].get("warn", SURGE_WARN_S)))
	s["last_warn_visible_s"] = 0.0
	s["struck_enemies"] = {}
	s["ball_hit"] = false
	s["props_broken_this_surge"] = false
	s["charges_fired"] = 0
	s["times_paid"] = 0
	s["enemies_thrown"] = 0
	s["ball_hits"] = 0
	s["props_broken"] = 0
	s["last_ball_toss"] = Vector3.ZERO
	(s["wheel"] as Node3D).rotation.z = 0.0
	_needle(s["needle"], 1.0 if ready else 1.0 - float(s["charge_left"]) / charge)
	if s["pay_ring"] != null:
		(s["pay_ring"] as MeshInstance3D).visible = ready


func _drop_sluice_hazard(s: Dictionary) -> void:
	var h = s.get("hazard")
	if h != null and is_instance_valid(h):
		h.finish()
		if h.is_in_group(Threat.GROUP):
			h.remove_from_group(Threat.GROUP)
		h.queue_free()
	s["hazard"] = null


func _try_pay_sluice(s: Dictionary, run_ref: Variant, facts: Array) -> bool:
	if not _sluice_active() or s["state"] != "ready" or _delegated_to_grapple_sluice(String(s["spec"]["id"])):
		return false
	var price: int = int(s["price"])
	if price <= 0:
		return false
	if run_ref == null or not run_ref.has_method("spend_scrap") or not bool(run_ref.spend_scrap(price)):
		return false
	return _arm_sluice(s, facts, true)


func _arm_sluice(s: Dictionary, facts: Array, paid: bool) -> bool:
	if s["state"] != "ready" or _delegated_to_grapple_sluice(String(s["spec"]["id"])):
		return false
	_drop_sluice_hazard(s)
	var h := Hazard.new()
	var g := ground
	h.ground = func(point: Vector3) -> float: return (g.call(point.x, point.z, 0.0) as Vector3).y
	var warn := 0.0
	if test_no_warn:
		h.warn_floor = 0.0001
		warn = 0.0001
	else:
		h.warn_floor = SURGE_MIN_WARN
		warn = maxf(SURGE_MIN_WARN, float(s["spec"].get("warn", SURGE_WARN_S)))
	h.commit_lane(SURGE_SOURCE + "_" + String(s["spec"]["id"]), Threat.Type.LANE,
		s["lane_from"], s["dir"], 0.0, float(s["length"]), float(s["half_width"]),
		float(s["reach"]), warn, SURGE_LIVE_S)
	add_child(h)
	s["hazard"] = h
	s["state"] = "warning"
	s["warn_elapsed"] = 0.0
	s["warn_seconds"] = h.warn_seconds
	s["struck_enemies"] = {}
	s["ball_hit"] = false
	s["props_broken_this_surge"] = false
	if paid:
		s["times_paid"] = int(s["times_paid"]) + 1
	if s["pay_ring"] != null:
		(s["pay_ring"] as MeshInstance3D).visible = false
	facts.append({"kind": "fact", "fact": "sluice_warning", "at": s["at"]})
	_puff(s["at"], 4.5)
	return true


func _step_sluice_valve(s: Dictionary, delta: float, motion: Dictionary, facts: Array) -> void:
	if _delegated_to_grapple_sluice(String(s["spec"]["id"])):
		_drop_sluice_hazard(s)
		var delegated_dev = s.get("device")
		if delegated_dev != null and is_instance_valid(delegated_dev) and delegated_dev.system != null \
				and is_instance_valid(delegated_dev.system) and delegated_dev.system.has_method("unregister"):
			delegated_dev.system.unregister(delegated_dev)
			delegated_dev.system = null
		s["device"] = null
		var ring = s.get("pay_ring")
		if ring != null and is_instance_valid(ring):
			(ring as MeshInstance3D).visible = false
		return
	var live_dev = s.get("device")
	if live_dev != null and is_instance_valid(live_dev) and live_dev.system == null:
		_register_sluice_device(s)
	var ball: Vector3 = motion["pos"]
	var planar: float = float(motion["planar"])
	match String(s["state"]):
		"ready":
			var at: Vector3 = s["at"]
			var flat_dist := Vector2(ball.x - at.x, ball.z - at.z).length()
			var rammed := planar >= cruise * Activities.RAM_MIN_PER_CRUISE and flat_dist <= RAM_REACH and absf(ball.y - at.y) < 3.0
			for slam_at in _slams:
				if slam_at.distance_to(at) <= SLAM_REACH:
					rammed = true
			if rammed:
				_arm_sluice(s, facts, false)
		"warning":
			var h = s.get("hazard")
			if h == null or not is_instance_valid(h):
				_enter_sluice_charge(s)
				return
			var age_before: float = float(h.age)
			var vis_before: bool = h.state == Hazard.WARN and h.visible and h.painter() != null
			h.step(delta)
			if vis_before:
				s["warn_elapsed"] = float(s["warn_elapsed"]) + minf(delta, maxf(0.0, h.warn_seconds - age_before))
			if h.state == Hazard.WARN:
				return
			s["last_warn_visible_s"] = float(s["warn_elapsed"])
			s["state"] = "surging"
			s["charges_fired"] = int(s["charges_fired"]) + 1
			facts.append({"kind": "fact", "fact": "sluice_open", "at": s["lane_from"]})
			var lane_from: Vector3 = s["lane_from"]
			var lane_dir: Vector3 = s["dir"]
			var lane_len: float = float(s["length"])
			_puff(lane_from + Vector3.UP * 1.2, 5.0)
			_puff(lane_from + lane_dir * (lane_len * 0.5) + Vector3.UP * 1.2, 4.0)
			if is_inside_tree():
				for frac in [0.1, 0.38, 0.68, 0.94]:
					var spot := lane_from + lane_dir * (lane_len * float(frac)) + Vector3.UP * 0.9
					FxLibrary.burst(self, "steam_puff", spot, 8, Color("e8efe9"))
					FxLibrary.burst(self, "slam_dust", spot, 6)
			_apply_surge(s, h, motion, delta)
			if h.is_done():
				_enter_sluice_charge(s)
		"surging":
			var h: Hazard = s["hazard"]
			if h == null or not is_instance_valid(h):
				_enter_sluice_charge(s)
				return
			h.step(delta)
			if h.is_live():
				_apply_surge(s, h, motion, delta)
			if h.is_done():
				_enter_sluice_charge(s)
		"charging":
			var left := maxf(0.0, float(s["charge_left"]) - delta)
			s["charge_left"] = left
			_needle(s["needle"], 1.0 - left / float(s["charge"]))
			if left <= 0.0:
				s["state"] = "ready"
				_needle(s["needle"], 1.0)
				if s["pay_ring"] != null:
					(s["pay_ring"] as MeshInstance3D).visible = true


func _enter_sluice_charge(s: Dictionary) -> void:
	_drop_sluice_hazard(s)
	s["state"] = "charging"
	s["charge_left"] = float(s["charge"])
	s["struck_enemies"] = {}
	s["ball_hit"] = false
	s["props_broken_this_surge"] = false
	_needle(s["needle"], 0.0)


func _apply_surge(s: Dictionary, h: Hazard, motion: Dictionary, delta: float) -> void:
	var ball: Vector3 = motion["pos"]
	var velocity: Vector3 = motion["vel"]
	var planar: float = float(motion["planar"])
	var riding: bool = bool(motion["riding"])
	var dir: Vector3 = s["dir"]
	if not bool(s["props_broken_this_surge"]):
		s["props_broken_this_surge"] = true
		s["props_broken"] = int(s["props_broken"]) + _break_lane_props(h)
	var tree := get_tree() if is_inside_tree() else null
	if tree != null:
		var push := (dir + Vector3.UP * 0.35).normalized()
		var thrown := HazardHits.strike(tree, h.contains, SURGE_SOURCE, SURGE_ENEMY_DAMAGE, SURGE_ENEMY_TOSS,
			s["struck_enemies"], func(_p: Vector3) -> Vector3: return push)
		s["enemies_thrown"] = int(s["enemies_thrown"]) + thrown
	if riding or bool(_ctx_field("calm", false)) or not h.contains(ball):
		return
	var player_ref = _ctx_field("player")
	if bool(s["ball_hit"]):
		# The water that caught a slow ball carries it until it is out of the lane.
		if player_ref != null and player_ref.has_method("carry"):
			player_ref.carry(dir, SURGE_BALL_TOSS, SURGE_ACCEL, delta)
		return
	if SpeedTier.of(planar, cruise) >= SpeedTier.CRUISE:
		return
	s["ball_hit"] = true
	s["ball_hits"] = int(s["ball_hits"]) + 1
	var run_ref = _ctx_field("run")
	if run_ref != null and run_ref.has_method("damage"):
		run_ref.damage(SURGE_BALL_DAMAGE, SURGE_SOURCE)
	s["last_ball_toss"] = dir * SURGE_BALL_TOSS + Vector3.UP * SURGE_BALL_LIFT
	if player_ref != null and player_ref.has_method("shove"):
		player_ref.shove(Vector3.UP * maxf(0.0, SURGE_BALL_LIFT - velocity.y))
		player_ref.carry(dir, SURGE_BALL_TOSS, SURGE_ACCEL, delta)


func _break_lane_props(h: Hazard) -> int:
	var props = _ctx_field("destructibles")
	if props == null or not is_instance_valid(props) or not props.has_method("ids") or not props.has_method("on_blast"):
		return 0
	var run_ref = _ctx_field("run")
	var heft := int(run_ref.heft_class()) if run_ref != null and run_ref.has_method("heft_class") else -1
	var before: int = int(props.intact_count())
	for id: String in props.ids():
		if props.state_of(id) != "intact":
			continue
		var box: AABB = props.bounds_of(id)
		var centre := box.get_center()
		var foot := Vector3(centre.x, box.position.y + 0.1, centre.z)
		if h.contains(centre) or h.contains(foot):
			props.on_blast(centre, 0.25, SURGE_SOURCE, 1, heft)
	return maxi(0, before - int(props.intact_count()))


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
		return (c as Dictionary).get(key, fallback)
	if c is Object:
		var val: Variant = (c as Object).get(key)
		return fallback if val == null else val
	return fallback


func _sluice_by_id(id: String) -> Dictionary:
	for s in sluice_valves:
		if String(s["spec"]["id"]) == id:
			return s
	return {}


func sluice_pay_read(id: String) -> Dictionary:
	if _delegated_to_grapple_sluice(id):
		return {"active": false, "can_pay": false, "gauge": -1.0}
	var active := _sluice_active()
	var s := _sluice_by_id(id)
	if s.is_empty():
		return {"active": false, "can_pay": false, "gauge": -1.0}
	var price: int = int(s["price"])
	var run_ref = _ctx_field("run")
	var can_pay: bool = active and s["state"] == "ready" and price > 0 \
		and run_ref != null and run_ref.has_method("spend_scrap") and int(run_ref.get("scrap")) >= price
	var g := -1.0
	if s["state"] == "warning" or s["state"] == "surging":
		g = 0.0
	elif s["state"] == "charging":
		g = clampf(1.0 - float(s["charge_left"]) / float(s["charge"]), 0.0, 1.0)
	elif s["state"] == "ready" and price > 0 and run_ref != null:
		g = clampf(float(run_ref.get("scrap")) / float(price), 0.0, 1.0)
	return {"active": active, "can_pay": can_pay, "gauge": g}


func _resolve_interact() -> Variant:
	var direct = _ctx_field("interact")
	if direct != null and is_instance_valid(direct) and direct.has_method("register"):
		return direct
	var root_node = _ctx_field("root")
	if root_node is Node and is_instance_valid(root_node):
		var found := (root_node as Node).get_node_or_null("Interact")
		if found != null and found.has_method("register"):
			return found
	var walk := get_parent()
	while walk != null:
		var found := walk.get_node_or_null("Interact")
		if found != null and found.has_method("register"):
			return found
		walk = walk.get_parent()
	return null


func _register_sluice_devices() -> void:
	for s in sluice_valves:
		_register_sluice_device(s)


func _register_sluice_device(s: Dictionary) -> void:
	var dev: Node3D = s.get("device")
	if dev == null or not is_instance_valid(dev):
		return
	if _delegated_to_grapple_sluice(String(s["spec"]["id"])):
		if dev.system != null and is_instance_valid(dev.system) and dev.system.has_method("unregister"):
			dev.system.unregister(dev)
			dev.system = null
		if s.get("pay_ring") != null:
			(s["pay_ring"] as MeshInstance3D).visible = false
		return
	var interact = _resolve_interact()
	if interact == null or not is_instance_valid(interact) or not interact.has_method("register"):
		return
	if dev.system != null and dev.system != interact and is_instance_valid(dev.system) and dev.system.has_method("unregister"):
		dev.system.unregister(dev)
	dev.ctx = _resolve_ctx()
	dev.system = interact
	interact.register(dev)


static func _vec2_of(value: Variant, fallback := Vector2.ZERO) -> Vector2:
	if value is Vector2:
		return value
	if value is Vector3:
		return Vector2((value as Vector3).x, (value as Vector3).z)
	if value is Array:
		var a := value as Array
		if a.size() == 2:
			return Vector2(float(a[0]), float(a[1]))
		if a.size() >= 3:
			return Vector2(float(a[0]), float(a[2]))
	return fallback


func _build_wall(spec: Dictionary) -> Dictionary:
	var at: Vector2 = spec["at"]
	var foot: Vector3 = ground.call(at.x, at.y, 0.0)
	var size: Vector3 = spec["size"]
	var body := StaticBody3D.new()
	body.name = spec["id"]
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if spec.has("kit"):
		return _dress_kit_wall(spec, body, foot)
	if spec.has("model"):
		return _build_model_wall(spec, body, foot)
	var panel := CrackedCache.model_part("CacheWall", body) if spec.get("finish", "sluice") == "sluice" else null
	if panel != null:
		var aabb := panel.mesh.get_aabb()
		var fit := size / aabb.size * Vector3(1.0, 1.0, 0.5)
		var back := CrackedCache.model_part("CacheWall", body)
		back.name = "CacheWallBack"
		for face in [[panel, 0.0], [back, PI]]:
			var turn := Basis(Vector3.UP, face[1])
			face[0].transform = Transform3D(turn * Basis.from_scale(fit), turn * (-aabb.get_center() * fit + Vector3(0.0, 0.0, size.z * 0.25)))
		body.position = foot + Vector3.UP * (size.y * 0.5 - 0.6)
		body.rotation.y = spec["turn"]
		_range_tree(body)
		add_child(body)
		var wb := _make_bite_body(String(spec["id"]) + "_bite", body.position + Vector3.UP * 0.8, WALL_BITE_R, self)
		var wc := _attach_bite_collar(wb, 1.25)
		return {"spec": spec, "body": body, "home": body.position, "broken": false, "bite_body": wb, "bite_collar": wc}
	var mesh := MeshInstance3D.new()
	mesh.mesh = PropMeshes.cracked_wall_slab(size)
	mesh.material_override = PropMeshes.weathered_material(Palette.SANDSTONE, 0.84, 0.08, 0.0, "cracked_wall")
	body.add_child(mesh)
	for k in 3:
		var crack := MeshInstance3D.new()
		crack.mesh = PropMeshes.bevel_prop_box(Vector3(size.x * 0.7, 0.18, size.z + 0.1))
		crack.material_override = _needle_mat
		crack.position = Vector3(0.0, -1.5 + k * 1.4, 0.0)
		crack.rotation.z = 0.5 - k * 0.45
		body.add_child(crack)
	body.position = foot + Vector3.UP * (size.y * 0.5 - 0.6)
	body.rotation.y = spec["turn"]
	_range_tree(body)
	add_child(body)
	var wb_fb := _make_bite_body(String(spec["id"]) + "_bite", body.position + Vector3.UP * 0.8, WALL_BITE_R, self)
	var wc_fb := _attach_bite_collar(wb_fb, 1.25)
	return {"spec": spec, "body": body, "home": body.position, "broken": false, "bite_body": wb_fb, "bite_collar": wc_fb}


## A cracked wall whose look is a smash kit's: whole until broken, then a ring of rock and thrown plates.
func _dress_kit_wall(spec: Dictionary, body: StaticBody3D, foot: Vector3) -> Dictionary:
	var size: Vector3 = spec["size"]
	var shatter := SmashKits.dress_wall(self, body, spec["kit"], size)
	body.position = foot + Vector3.UP * (size.y * 0.5 - 0.6)
	body.rotation.y = spec["turn"]
	_range_tree(body)
	add_child(body)
	var bite := _make_bite_body(String(spec["id"]) + "_bite", body.position + Vector3.UP * 0.8, WALL_BITE_R, self)
	var collar := _attach_bite_collar(bite, 1.25)
	return {"spec": spec, "body": body, "home": body.position, "broken": false, "bite_body": bite,
		"bite_collar": collar, "shatter": shatter}


# A wall with a model of its own. Broken, the parts of its wreck named in stays are left standing.
func _build_model_wall(spec: Dictionary, body: StaticBody3D, foot: Vector3) -> Dictionary:
	var size: Vector3 = spec["size"]
	var view: Node3D = load(KIT_MODEL_PATH % spec["model"]).instantiate()
	PieceSurfaces.dress(view)
	body.add_child(view)
	view.position = Vector3.DOWN * size.y * 0.5
	body.position = foot + Vector3.UP * size.y * 0.5
	body.rotation.y = spec["turn"]
	add_child(body)
	var wreck: Node3D = load(KIT_MODEL_PATH % spec["wreck"]).instantiate()
	for part: Node in wreck.find_children("*", "MeshInstance3D", true, false):
		if String(part.name) not in spec["stays"]:
			part.free()
	PieceSurfaces.dress(wreck)
	add_child(wreck)
	wreck.transform = Transform3D(Basis(Vector3.UP, spec["turn"]), foot)
	wreck.visible = false
	var bite := _make_bite_body(String(spec["id"]) + "_bite", foot + Vector3.UP * WALL_BITE_UP_M, WALL_BITE_R, self)
	return {"spec": spec, "body": body, "home": body.position, "broken": false, "bite_body": bite, "bite_collar": _attach_bite_collar(bite, 1.25), "wreck": wreck}


func _step_wall(w: Dictionary, ball: Vector3, velocity: Vector3, kit, facts: Array) -> void:
	if w["broken"]:
		if _cache_rules != null and w.has("cache_site"):
			_cache_rules._watch_pickup(w["cache_site"], ball)
		return
	if kit == null:
		return
	var flat := Vector2(velocity.x, velocity.z).length()
	var body: StaticBody3D = w["body"]
	var centre: Vector3 = body.global_position
	var bite_body: Node3D = w.get("bite_body")
	var yanked: bool = bite_body != null and bool(kit.hooked) and kit.anchor_body == bite_body \
		and (bool(kit.winching) or flat >= WALL_SPEED * 0.75)
	if not yanked:
		if not kit.sprinting and not (w["spec"].get("break_at_cruise", true) and flat >= cruise * Activities.RAM_MIN_PER_CRUISE):
			return
		var along: Vector3 = body.global_basis.z
		var rel := ball - centre
		var ahead := absf(rel.dot(along)) - float(w["spec"]["size"].z) * 0.5
		var side := absf(rel.dot(body.global_basis.x))
		if flat < WALL_SPEED or ahead > WALL_REACH + flat / 30.0 or side > float(w["spec"]["size"].x) * 0.5 + 1.0 or absf(rel.y) > 4.0:
			return
	_drop_wall(w, Vector3(velocity.x, 0.0, velocity.z).normalized())
	if yanked and kit.has_method("drop_line"):
		kit.drop_line("yank")
		facts.append({"kind": "fact", "fact": "wall_yanked", "at": centre})
	facts.append({"kind": "fact", "fact": "wall_crumbled", "at": centre})
	facts.append({"kind": "fact", "fact": "route_opened", "at": centre})
	if sealed_wall(w["spec"]):
		_open_cache(w, centre, facts)
	else:
		facts.append({"kind": "codex", "id": "sprint_through", "at": centre})
	for k in 5:
		_puff(centre + Vector3(_puff_rng.randf_range(-3.0, 3.0), _puff_rng.randf_range(-1.5, 2.0), _puff_rng.randf_range(-1.0, 1.0)), 2.5)


func _drop_wall(w: Dictionary, along: Vector3) -> void:
	var body: StaticBody3D = w["body"]
	w["broken"] = true
	if w.has("shatter"):
		w["shatter"].call(body.global_transform, along)
	if w.has("wreck"):
		(w["wreck"] as Node3D).visible = true
	body.position = (w["home"] as Vector3) + Vector3.DOWN * 400.0
	body.visible = false
	_put_bite_away(w)


func _build_thermal(spec: Dictionary) -> Dictionary:
	var at: Vector2 = spec["at"]
	var base: Vector3 = ground.call(at.x, at.y, 0.0)
	if _recipe_of(spec) == "dust_devil":
		var devil := DustDevil.new()
		devil.name = "DustDevil"
		devil.position = base
		devil.build(float(spec["radius"]), float(spec["height"]), FxLibrary.erosion_atlas())
		add_child(devil)
		return {"spec": spec, "base": base, "air": RisingAir.new(spec), "looks": devil.looks,
			"effects": RecipeProps.place_effect(self, map.title, "contraption", spec["id"], base)}
	var column := MeshInstance3D.new()
	var th := float(spec["height"])
	column.mesh = PropMeshes.fluted_plume_column(float(spec["radius"]) * 0.5, float(spec["radius"]) * 1.3, th)
	column.material_override = _rising_air_mat(th * 0.5, 0.34, 1.3)
	column.material_override.set_shader_parameter("fades_from", THERMAL_DRAWN)
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	column.position = base + Vector3.UP * th * 0.5
	add_child(column)
	var grate := MeshInstance3D.new()
	grate.mesh = PropMeshes.thermal_grate(float(spec["radius"]) * 0.6)
	grate.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.64, 0.42, 0.0, "thermal_grate")
	grate.position = base + Vector3.UP * 0.1
	add_child(grate)
	_loose_grates.append({"view": grate, "base": base, "radius": float(spec["radius"]) * 0.6})
	var pylon := instantiate_landmark("highdraft_wind_pylon") if spec.get("finish", "wind") == "wind" else null
	if pylon != null:
		pylon.name = "HighdraftWindPylon"
		pylon.position = base + Vector3(float(spec["radius"]) * 0.78, 0.0, 0.0)
		_range_tree(pylon)
		add_child(pylon)
	return {"spec": spec, "base": base, "air": RisingAir.new(spec), "looks": [column.material_override]}


# The ball has touched something it can roll on, so every column carries it afresh.
func rest_air() -> void:
	for t in thermals:
		(t["air"] as RisingAir).rest()


func _show_air(t: Dictionary, delta: float) -> void:
	var air: RisingAir = t["air"]
	var was := air.shown
	air.step_shown(delta)
	if was < 1.0 or air.shown < 1.0:
		for look: ShaderMaterial in t["looks"]:
			look.set_shader_parameter("shown", air.shown)
			look.set_shader_parameter("lag_s", air.lag_s)
		for effect: Node3D in t.get("effects", []):
			effect.call("set_level", air.shown)


# A vent may open in a piece of the park, such as a plate over a hole, that stands a little over the ground and is
# narrower than the grate. Then the grate lies on that piece and is made small enough for it. The pieces' bodies are there
# once the game steps.
func _seat_grates() -> void:
	var space := get_world_3d().direct_space_state
	for loose: Dictionary in _loose_grates:
		var grate: MeshInstance3D = loose["view"]
		var middle := _solid_under(space, loose["base"])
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
				var rim: Vector3 = middle["position"] + flat * Vector3(cos(turn), 0.0, sin(turn)) * float(loose["radius"]) * size
				var hit := _solid_under(space, rim)
				if hit.is_empty() or absf((hit["position"] - rim).dot(up)) > GRATE_GAP_M:
					lies = false
					break
			if lies:
				fits = size
				break
		grate.transform = Transform3D(flat.scaled_local(Vector3(fits, 1.0, fits)), middle["position"] + up * 0.1)
	_loose_grates.clear()


static func _solid_under(space: PhysicsDirectSpaceState3D, at: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * GRATE_REACH_M, at + Vector3.DOWN * GRATE_REACH_M)
	for tries in 4:
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit["collider"] is StaticBody3D:
			return hit
		ray.exclude = ray.exclude + [hit["rid"]]
	return {}


func _dial(at: Vector3, spec := {}) -> MeshInstance3D:
	if SKINS.has(_recipe_of(spec)) and not _skin_views(spec, "gauge", self, Transform3D(Basis.IDENTITY, at)).is_empty():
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
	var points: float = needle.get_meta(&"points", -1.0)
	if points == clamped:
		return
	needle.set_meta(&"points", clamped)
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
	for list in [cables, launchers, valves, walls]:
		for item: Dictionary in list:
			var b: Node3D = item.get("bite_body")
			if b != null and is_instance_valid(b):
				out.append(b)
	return out


func rode_cable(ride) -> void:
	_cable_ride = ride
	_since_ride = 0.0


# Whether the ball goes for this cable without a hook and without a way through its hoop. One that begins where the last ride ended, as the wheels do, goes on
# with the ball whatever way it turns. A ball that let go on purpose is handed to nothing.
func _wants_cable(c: Dictionary, was: Vector3, ball: Vector3, velocity: Vector3, held: Vector3) -> bool:
	var from: Vector3 = c["from"]
	var to: Vector3 = c["to"]
	var radius := float(c["spec"]["radius"])
	if CableHoop.starts_in(was, ball, velocity, held, from, to, radius):
		return true
	if _cable_ride == null or not _cable_ride.arrived() or _since_ride > HAND_ON_S or ball.distance_to(from) > radius:
		return false
	return from.distance_to(_cable_ride.cable_to) <= radius or CableHoop.steers_along(held, from, to)


# A cable that stands still takes nobody, by touch or by hook. Its lamps are out and its ring is dark.
func stand_still(id: String, still: bool) -> void:
	for c in cables:
		if String(c["spec"]["id"]) == id and bool(c["still"]) != still:
			c["still"] = still
			_set_bite_enabled(c["bite_body"], not still)
			if guide_marks != null and is_instance_valid(guide_marks):
				guide_marks.stand_still(c["lamps"], still)
			if c["ring"] != null:
				HoopFade.darken(c["ring"], still)


# For a moment this cable, or every one without an id, takes no ball that only touches it. A hook still gets on.
func shun_cable(id := "") -> void:
	for c in cables:
		if id == "" or String(c["spec"]["id"]) == id:
			c["shunned"] = CABLE_REST


func shun_rings(ball: Vector3, but_from: Vector3) -> void:
	for c in cables:
		if ball.distance_to(c["from"]) <= float(c["spec"]["radius"]) and (c["from"] as Vector3).distance_to(but_from) > SAME_WHEEL_M:
			c["shunned"] = CABLE_REST


# Where more than one cable starts at a wheel, the ball takes the one it heads along most.
func _heads_for_another(cable: Dictionary, velocity: Vector3) -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var mine := _heads_along(cable, flat)
	return cables.any(func(c: Dictionary) -> bool:
		return not is_same(c, cable) and not c["still"] and c["rest"] <= 0.0 and c["shunned"] <= 0.0 \
			and (c["from"] as Vector3).distance_to(cable["from"]) <= SAME_WHEEL_M and _heads_along(c, flat) > mine + 0.01)


static func _heads_along(cable: Dictionary, flat: Vector3) -> float:
	var way: Vector3 = cable["to"] - cable["from"]
	return flat.normalized().dot(Vector3(way.x, 0.0, way.z).normalized())


func has_cable(id: String) -> bool:
	return cables.any(func(c: Dictionary) -> bool: return String(c["spec"]["id"]) == id)


func grapple_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c in cables:
		out.append({"id": String(c["spec"]["id"]), "kind": "cable", "point": c["from"], "to": c["to"]})
	for l in launchers:
		out.append({"id": String(l["spec"]["id"]), "kind": "launcher", "point": l["mouth"], "to": l["spec"]["target"]})
	for v in valves:
		if not bool(v["open"]):
			out.append({"id": String(v["spec"]["id"]), "kind": "valve", "point": v["at"], "to": v["door_home"]})
	for w in walls:
		if not bool(w["broken"]):
			out.append({"id": String(w["spec"]["id"]), "kind": "cracked_wall", "point": w["home"], "to": w["home"]})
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
