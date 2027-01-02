extends RefCounted
## Typed polymorphic Contraption hierarchy (10 live kinds) and host adapter (F11).

const Heavy := preload("res://src/core/heavy.gd")
const Palette := preload("res://src/core/palette.gd")
const Lean := preload("res://src/core/lean.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SteamCycle := preload("res://src/world/steam_cycle.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const LiftBreathShader := preload("res://src/world/lift_breath.gdshader")
const DustDevil := preload("res://src/world/dust_devil.gd")
const RisingAir := preload("res://src/world/rising_air.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const TramCar := preload("res://src/world/tram_car.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const StrikeRig := preload("res://src/world/strike_rig.gd")
const CableHoop := preload("res://src/world/cable_hoop.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const CatchWall := preload("res://src/world/catch_wall.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const SmashKits := preload("res://src/world/smash_kits.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const SteelRope := preload("res://src/world/steel_rope.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const WayVane := preload("res://src/world/way_vane.gd")
const WorldFacts := preload("res://src/world/world_facts.gd")

const RAM_REACH := 2.8
const SLAM_REACH := 4.5
const THERMAL_LIFT := 34.0
const THERMAL_RISE := 16.0
const THERMAL_DRAWN := 0.9
const THERMAL_GAP := 1.5
const WALL_REACH := 3.6
const WALL_SPEED := 8.0
const DOOR_SINK := 6.5
const DOOR_SECONDS := 0.6
const DOOR_MODEL := "res://assets/models/world_one/valve_door.glb"
const DOOR_MODEL_SIZE := Vector3(12.0, 6.0, 1.0)
const ZIP_RING_OUTER_REF_R := 3.9
const CABLE_REST := 1.0
const HAND_ON_S := 1.0
const SAME_WHEEL_M := 1.0
const KEEP_STATION := 4.0
const GLAZE_REACH := 1.4
const GLAZE_FROM := 4.0
const BARGE_TILT := 3.0
const SKIN_BARGE_SIDE := 14.0
const SKIN_LIFT_RADIUS := 4.5
const LIFT_PROFILE: Array[Vector2] = [Vector2(0.0, 0.5), Vector2(2.7, 0.5), Vector2(4.5, 0.2)]
const PLATE_SPEED := 56.0
const LIFT_SIDES := 32
const LIFT_PLATE_FLOOR := -0.5
const LIFT_REST_SINK := 0.45
const WEIGHED_LIFT := {"slow_mps": 4.0, "rest_s": 0.6}
const LIFT_GIVE := 0.04
const LIFT_GIVE_MPS := 0.6
const LIFT_RIM_SHARES := Vector2(0.76, 1.15)
const LIFT_RIM_MARKS := 16
const LIFT_RIM_DASH := 0.55
const LIFT_RIM_OVER := 0.045
const LIFT_RIM_REACH := 0.25
const LIFT_BREATH_EVERY := 3.5
const LIFT_BREATH_S := 1.8
const LIFT_BREATH_FIRST_S := 1.0
const LIFT_BREATH_NEAR_M := 45.0
const LIFT_BREATH_ALPHA := 0.25
const LIFT_BREATH_HEIGHT := 0.6
const LIFT_ON_M := 1.6
const LIFT_BESIDE_M := 2.0
const LIFT_CATCH_M := 3.0
const LIFT_THROW_MPS := 18.0
const LIFT_MIN_FLIGHT_S := 2.2
const LIFT_DRUM_BELOW := 2.5
const LIFT_BAND := 0.35
const LIFT_BAND_EVERY := 2.5
const CABLE_HANG := 1.3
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
const DIAL_VIEW_END_M := 250.0
const STYLE_RECIPE := {"cannon": "cannon", "trebuchet": "trebuchet", "geyser": "geyser_vent"}


class ContraptionInput extends RefCounted:
	var delta := 0.0
	var ball := Vector3.ZERO
	var was_ball := Vector3.ZERO
	var velocity := Vector3.ZERO
	var planar := 0.0
	var kit: Object = null
	var riding := false
	var steering := false
	var held := Vector3.ZERO
	var glazed := false
	var lens_tube: Node3D = null


class ContraptionHost extends RefCounted:
	var owner_node: Node3D
	var map: Object = null
	var ground: Callable
	var cruise := 14.0
	var gravity := 26.0
	var ram_min_per_cruise := 0.75
	var world_num := 1
	var strike: Strike = null
	var guide_marks: GuideMarks = null
	var cache_rules: Variant = null
	var slams: Array[Vector3] = []
	var loose_grates: Array[Dictionary] = []
	var cable_ride: Object = null
	var since_ride := INF
	var thermal_quiet := 0.0
	var glaze_quiet := 0.0
	var tube_ball := Vector3.INF
	var puff_rng: RandomNumberGenerator
	var cable_heads_for_another: Callable
	var gauge_mat: Material
	var needle_mat: Material
	var rust_mat: Material
	var copper_mat: Material
	var hook_mat: Material
	var cable_bite_mat: ShaderMaterial
	var beacon_ready_color: Color = Color.WHITE
	var skin_views: Callable
	var recipe_base: Callable
	var recipe_shells: Callable
	var place_effect: Callable
	var erosion_atlas: Callable
	var instantiate_landmark: Callable
	var instantiate_zip_ring: Callable
	var paint_hoop_by_name: Callable
	var dress_grapple_glb: Callable
	var build_cable_mast: Callable
	var dial: Callable
	var set_needle: Callable
	var puff: Callable
	var dashed_ring: Callable
	var make_bite_body: Callable
	var set_bite_enabled: Callable
	var attach_bite_collar: Callable
	var range_part: Callable
	var range_tree: Callable
	var rising_air_mat: Callable
	var painted_unshaded: Callable
	var start_glaze_sheen: Callable
	var ctx_field: Callable
	var ensure_caches: Callable
	var seal_cache: Callable
	var open_cache: Callable
	var watch_cache_pickup: Callable
	var take_planned_tube: Callable
	var finish_wall_build: Callable
	var drop_wall_body: Callable

	func clear() -> void:
		owner_node = null
		map = null
		ground = Callable()
		strike = null
		guide_marks = null
		cache_rules = null
		slams.clear()
		loose_grates.clear()
		cable_ride = null
		puff_rng = null
		cable_heads_for_another = Callable()
		gauge_mat = null
		needle_mat = null
		rust_mat = null
		copper_mat = null
		hook_mat = null
		cable_bite_mat = null
		skin_views = Callable()
		recipe_base = Callable()
		recipe_shells = Callable()
		place_effect = Callable()
		erosion_atlas = Callable()
		instantiate_landmark = Callable()
		instantiate_zip_ring = Callable()
		paint_hoop_by_name = Callable()
		dress_grapple_glb = Callable()
		build_cable_mast = Callable()
		dial = Callable()
		set_needle = Callable()
		puff = Callable()
		dashed_ring = Callable()
		make_bite_body = Callable()
		set_bite_enabled = Callable()
		attach_bite_collar = Callable()
		range_part = Callable()
		range_tree = Callable()
		rising_air_mat = Callable()
		painted_unshaded = Callable()
		start_glaze_sheen = Callable()
		ctx_field = Callable()
		ensure_caches = Callable()
		seal_cache = Callable()
		open_cache = Callable()
		watch_cache_pickup = Callable()
		take_planned_tube = Callable()
		finish_wall_build = Callable()
		drop_wall_body = Callable()

	func ground_at(x: float, z: float, lift := 0.0) -> Vector3:
		var pt: Vector3 = ground.call(x, z, lift)
		return pt

	func make_bite(body_name: String, at: Vector3, r: float) -> StaticBody3D:
		var b: StaticBody3D = make_bite_body.call(body_name, at, r, owner_node)
		return b

	func make_collar(bite: StaticBody3D, scale_f: float) -> MeshInstance3D:
		var m: MeshInstance3D = attach_bite_collar.call(bite, scale_f)
		return m

	func make_dial(at: Vector3, spec: Dictionary) -> MeshInstance3D:
		var m: MeshInstance3D = dial.call(at, spec)
		return m

	func make_rising_air(h: float, a: float, s: float) -> ShaderMaterial:
		var m: ShaderMaterial = rising_air_mat.call(h, a, s)
		return m

	func make_painted(col: Color, e: float) -> StandardMaterial3D:
		var m: StandardMaterial3D = painted_unshaded.call(col, e)
		return m


static func recipe_of(spec: Dictionary) -> String:
	return Contraption.recipe_of(spec)


static func cable_hang(end_y: float, ground_y: float) -> float:
	return Contraption.cable_hang(end_y, ground_y)


static func barge_offset(spec: Dictionary, t: float) -> float:
	return Contraption.barge_offset(spec, t)


static func barge_tilt(local: Vector3, size: Vector3) -> Vector2:
	return Contraption.barge_tilt(local, size)


static func sealed_wall(spec: Dictionary) -> bool:
	return Contraption.sealed_wall(spec)


static func at_mouth(ball: Vector3, mouth: Vector3, radius: float, height := 3.0) -> bool:
	return Contraption.at_mouth(ball, mouth, radius, height)


static func _skin_glb_paths(recipe: String, skin_dir: String, skins: Dictionary) -> Array[String]:
	var paths: Array[String] = []
	var row: Dictionary = skins.get(recipe, {})
	for group: String in ["base", "shells", "arm"]:
		for file: String in row.get(group, []):
			paths.append(skin_dir + file + ".glb")
	var g_row: Dictionary = skins.get("gauge", {})
	for group: String in ["base", "shells"]:
		for file: String in g_row.get(group, []):
			paths.append(skin_dir + file + ".glb")
	return paths


static func glb_paths_for(spec: Dictionary, skin_dir: String, landmark_models: Dictionary, skins: Dictionary) -> Array[String]:
	var paths: Array[String] = []
	if spec.has("finish"):
		paths.append(skin_dir + Contraption.recipe_of(spec) + ".glb")
	match String(spec.get("kind", "")):
		"thermal":
			paths.append(String(landmark_models["highdraft_wind_pylon"]))
		"valve":
			paths.append(DOOR_MODEL)
		"barge":
			paths.append_array(_skin_glb_paths("barge", skin_dir, skins))
		"lift":
			paths.append_array(_skin_glb_paths("lift_platform", skin_dir, skins))
		"launcher":
			paths.append_array(_skin_glb_paths(String(STYLE_RECIPE.get(String(spec.get("style", "")), "")), skin_dir, skins))
	return paths


@abstract
class Contraption extends RefCounted:
	var id := ""
	var spec: Dictionary = {}
	var view: Dictionary = {}

	func _init(p_spec: Dictionary) -> void:
		spec = p_spec
		id = String(p_spec.get("id", ""))

	static func at_mouth(ball: Vector3, mouth: Vector3, radius: float, height := 3.0) -> bool:
		return Vector2(ball.x - mouth.x, ball.z - mouth.z).length() <= radius and absf(ball.y - mouth.y) < height

	static func aim_basis(aim: Vector3) -> Basis:
		return Basis(Vector3.UP, atan2(aim.x, aim.z))

	static func recipe_of(s: Dictionary) -> String:
		return String(s.get("recipe", ""))

	static func cable_hang(end_y: float, ground_y: float) -> float:
		return clampf(end_y - ground_y - CABLE_LAND_CLEAR, 0.0, CABLE_HANG)

	static func barge_offset(s: Dictionary, t: float) -> float:
		var travel := float(s["travel"])
		var dwell := float(s["dwell"])
		var period := 2.0 * (travel + dwell)
		var pos := fposmod(t, period)
		if pos < dwell:
			return 0.0
		if pos < dwell + travel:
			return smoothstep(0.0, 1.0, (pos - dwell) / travel)
		if pos < 2.0 * dwell + travel:
			return 1.0
		return 1.0 - smoothstep(0.0, 1.0, (pos - 2.0 * dwell - travel) / travel)

	static func barge_tilt(local: Vector3, size: Vector3) -> Vector2:
		var fx := clampf(local.x / (size.x * 0.5), -1.0, 1.0)
		var fz := clampf(local.z / (size.z * 0.5), -1.0, 1.0)
		return Vector2(fz, -fx) * deg_to_rad(BARGE_TILT)

	static func weighing(s: Dictionary) -> Dictionary:
		return {} if bool(s.get("waits", false)) or bool(s.get("clocked", false)) else WEIGHED_LIFT

	static func lift_cycle(s: Dictionary) -> SteamCycle:
		var is_waits := bool(s.get("waits", false))
		var weighed := not weighing(s).is_empty()
		var cycle := SteamCycle.new(SteamCycle.WAITING if is_waits or weighed else SteamCycle.PERIODIC, 0.0 if weighed else float(s["charge"]), float(s["offset"]))
		var travel := float(s["rise"]) / PLATE_SPEED
		cycle.rise = maxf(float(s.get("rise_seconds", 0.85)), 2.0 * travel)
		cycle.sink = maxf(cycle.sink, travel)
		return cycle

	static func sealed_wall(s: Dictionary) -> bool:
		var cache: Variant = s.get("cache")
		if cache is Dictionary:
			var cache_dict: Dictionary = cache
			return cache_dict.has("face")
		return false

	static func _lathe(st: SurfaceTool, outline: Array[Vector2], shade_bottom := INF, shade_top := INF) -> void:
		var shaded := is_finite(shade_bottom) and is_finite(shade_top) and shade_top > shade_bottom + 0.001
		for i: int in outline.size() - 1:
			var p0 := outline[i]
			var p1 := outline[i + 1]
			var tangent := p1 - p0
			if tangent.length() < 0.0001:
				continue
			var n := Vector2(-tangent.y, tangent.x).normalized()
			var v0 := lerpf(0.76, 1.06, clampf((p0.y - shade_bottom) / (shade_top - shade_bottom), 0.0, 1.0)) if shaded else 1.0
			var v1 := lerpf(0.76, 1.06, clampf((p1.y - shade_bottom) / (shade_top - shade_bottom), 0.0, 1.0)) if shaded else 1.0
			var c0 := Color(v0, v0, v0, 1.0)
			var c1 := Color(v1, v1, v1, 1.0)
			var cols: Array[Color] = [c0, c0, c1, c1]
			for k: int in LIFT_SIDES:
				var a0 := TAU * float(k) / float(LIFT_SIDES)
				var a1 := TAU * float(k + 1) / float(LIFT_SIDES)
				var quad: Array[Vector3] = [Vector3(p0.x * cos(a0), p0.y, p0.x * sin(a0)), Vector3(p0.x * cos(a1), p0.y, p0.x * sin(a1)),
					Vector3(p1.x * cos(a1), p1.y, p1.x * sin(a1)), Vector3(p1.x * cos(a0), p1.y, p1.x * sin(a0))]
				var normals: Array[Vector3] = [Vector3(n.x * cos(a0), n.y, n.x * sin(a0)), Vector3(n.x * cos(a1), n.y, n.x * sin(a1)),
					Vector3(n.x * cos(a1), n.y, n.x * sin(a1)), Vector3(n.x * cos(a0), n.y, n.x * sin(a0))]
				for j: int in [0, 2, 1, 0, 3, 2]:
					if shaded:
						st.set_color(cols[j])
					st.set_normal(normals[j])
					st.add_vertex(quad[j])

	@abstract func kind() -> String
	@abstract func step_order() -> int
	@abstract func build(contraptions: ContraptionHost, incremental: bool) -> void
	@abstract func reset(contraptions: ContraptionHost) -> void
	@abstract func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void

	func bite_body() -> Node3D: return null
	func grapple_target() -> Dictionary: return {}
	func machine_frame_spec(_contraptions: ContraptionHost) -> Dictionary: return {}
	func process_visual(_delta: float) -> void: pass
	func has_sealed_cache() -> bool: return false
	func stand_unsealed(_contraptions: ContraptionHost) -> void: pass


static func create(spec: Dictionary, planned_tube: WaterTube = null) -> Contraption:
	match String(spec.get("kind", "")):
		"barge": return BargeContraption.new(spec)
		"lift": return LiftContraption.new(spec)
		"launcher": return LauncherContraption.new(spec)
		"cable": return CableContraption.new(spec)
		"valve": return ValveContraption.new(spec)
		"cracked_wall": return CrackedWallContraption.new(spec)
		"thermal": return ThermalContraption.new(spec)
		"glaze": return GlazeContraption.new(spec)
		WaterTube.KIND: return WaterTubeContraption.new(spec, planned_tube)
		CatchWall.KIND: return CatchWallContraption.new(spec)
	assert(false, "Unknown contraption kind: %s" % String(spec.get("kind", "")))
	return null


class BargeContraption extends Contraption:
	var body: AnimatableBody3D
	var deck: MeshInstance3D
	var time := 0.0
	var tilt := Vector2.ZERO
	var last := Vector3.INF
	var velocity := Vector3.ZERO
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var size := Vector3.ZERO
	var offset := 0.0

	func kind() -> String: return "barge"
	func step_order() -> int: return 0

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		a = spec["a"]
		b = spec["b"]
		size = spec["size"]
		offset = float(spec["offset"])
		body = AnimatableBody3D.new()
		body.name = id
		body.sync_to_physics = true
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		deck = MeshInstance3D.new()
		body.add_child(deck)
		var floor_at := Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5 - 1.0, 0.0))
		var skin_at := Transform3D(Basis.from_scale(Vector3(size.x / SKIN_BARGE_SIDE, 1.0, size.z / SKIN_BARGE_SIDE)), floor_at.origin)
		var barge_skins: Array = contraptions.skin_views.call(spec, "barge", deck, skin_at, "base", true) if recipe_of(spec) == "barge" else []
		if not barge_skins.is_empty():
			pass
		else:
			var barge_base: Array = contraptions.recipe_base.call("barge", deck, floor_at)
			if barge_base.is_empty():
				deck.mesh = PropMeshes.barge_hull(size)
				deck.material_override = PropMeshes.weathered_material(Palette.SANDSTONE, 0.78, 0.18, 0.0, "barge_hull")
			else:
				contraptions.recipe_shells.call("barge", deck, floor_at)
		contraptions.owner_node.add_child(body)
		view = {"spec": spec, "body": body, "deck": deck, "time": 0.0, "tilt": Vector2.ZERO, "last": Vector3.INF, "velocity": Vector3.ZERO}

	func reset(contraptions: ContraptionHost) -> void:
		time = offset
		last = Vector3.INF
		velocity = Vector3.ZERO
		place(contraptions, Vector3.INF)
		_sync()

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		time += input.delta
		place(contraptions, input.ball)
		var at := body.global_position
		var v := (at - last) / input.delta if last != Vector3.INF else Vector3.ZERO
		var accel := (v - velocity) / input.delta if last != Vector3.INF else Vector3.ZERO
		last = at
		velocity = v
		_sync()
		if on_barge(input.ball):
			var keep := Vector3.ZERO if input.steering else (v - input.velocity) * KEEP_STATION
			out.add_carry(accel + keep)

	func on_barge(ball: Vector3) -> bool:
		var local := ball - body.global_position
		return absf(local.x) <= size.x * 0.5 + 0.5 and absf(local.z) <= size.z * 0.5 + 0.5 \
			and local.y > size.y * 0.5 and local.y < size.y * 0.5 + 1.8

	func place(contraptions: ContraptionHost, ball: Vector3) -> void:
		var at := a.lerp(b, barge_offset(spec, time))
		var target := Vector2.ZERO
		if ball != Vector3.INF:
			var parent_node := contraptions.owner_node.get_parent() as Node3D
			var local := ball - (parent_node.global_position + at)
			if absf(local.x) < size.x * 0.5 and absf(local.z) < size.z * 0.5 and local.y > 0.0 and local.y < size.y + 2.5:
				target = barge_tilt(local, size)
		tilt = tilt.lerp(target, 0.05)
		body.transform = Transform3D(Basis.IDENTITY, at)
		deck.basis = Basis.from_euler(Vector3(tilt.x, 0.0, tilt.y))

	func _sync() -> void:
		view["time"] = time
		view["tilt"] = tilt
		view["last"] = last
		view["velocity"] = velocity


class LiftContraption extends Contraption:
	var body: AnimatableBody3D
	var home := Vector3.ZERO
	var foot := Vector3.ZERO
	var needle: MeshInstance3D
	var plate: Node3D
	var cycle: SteamCycle
	var layer := 0
	var radius := 0.0
	var rise := 0.0
	var waits := false
	var weigh: Dictionary = {}
	var aim: Dictionary = {}
	var rested := 0.0
	var laden := false
	var still := false
	var breath := 0.0
	var rim: Node3D
	var closers: Array[MeshInstance3D] = []
	var haze: MeshInstance3D

	func kind() -> String: return "lift"
	func step_order() -> int: return 1

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		var at_2d: Vector2 = spec["at"]
		radius = float(spec["radius"])
		rise = float(spec["rise"])
		waits = bool(spec.get("waits", false))
		weigh = weighing(spec).duplicate()
		foot = contraptions.ground_at(at_2d.x, at_2d.y, 0.0)
		body = AnimatableBody3D.new()
		body.name = id
		body.sync_to_physics = true
		var skin_scale := radius / SKIN_LIFT_RADIUS
		var outline: Array[Vector2] = []
		for p: Vector2 in LIFT_PROFILE:
			outline.append(Vector2(p.x * skin_scale, p.y))
		var plate_points := PackedVector3Array()
		var hull_outline: Array[Vector2] = outline.duplicate()
		hull_outline.append(Vector2(outline[outline.size() - 1].x, LIFT_PLATE_FLOOR))
		for p: Vector2 in hull_outline:
			if p.x > 0.0:
				for k: int in LIFT_SIDES:
					var ang := TAU * float(k) / float(LIFT_SIDES)
					var _app := plate_points.append(Vector3(p.x * cos(ang), p.y, p.x * sin(ang)))
		var plate_shape := CollisionShape3D.new()
		plate_shape.name = "Plate"
		var hull := ConvexPolygonShape3D.new()
		hull.points = plate_points
		plate_shape.shape = hull
		body.add_child(plate_shape)
		var drum_r := outline[outline.size() - 1].x
		var drum_top := outline[outline.size() - 1].y
		var drum_len := rise + LIFT_DRUM_BELOW - LIFT_REST_SINK + drum_top
		var drum := CollisionShape3D.new()
		drum.name = "Drum"
		var cyl := CylinderShape3D.new()
		cyl.radius = drum_r
		cyl.height = drum_len
		drum.shape = cyl
		drum.position = Vector3.UP * (drum_top - drum_len * 0.5)
		body.add_child(drum)
		plate = Node3D.new()
		plate.name = "PlateView"
		body.add_child(plate)
		var lift_skins: Array = contraptions.skin_views.call(spec, "lift_platform", plate,
			Transform3D(Basis.from_scale(Vector3(skin_scale, 1.0, skin_scale)), Vector3.ZERO), "base", true) if recipe_of(spec) == "lift_platform" else []
		var skinned := not lift_skins.is_empty()
		if not skinned:
			var plate_mesh := MeshInstance3D.new()
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_lathe(st, outline)
			plate_mesh.mesh = st.commit()
			plate_mesh.material_override = Palette.striped(Palette.COPPER, Palette.CHARCOAL)
			plate.add_child(plate_mesh)
		var drum_view := _build_drum(contraptions, drum_r, drum_top, drum_len)
		body.add_child(drum_view)
		Heavy.mark(body, "wood", drum_len, [drum_view], false, drum_top)
		contraptions.owner_node.add_child(body)
		home = foot + Vector3.DOWN * LIFT_REST_SINK
		needle = contraptions.make_dial(foot + Vector3(radius + 1.6, 0.0, 0.0), spec)
		layer = body.collision_layer
		view = {"spec": spec, "body": body, "home": home, "needle": needle, "cycle": null,
			"plate": plate, "layer": layer, "weigh": weigh, "rested": 0.0, "laden": false, "still": false, "aim": aim}
		if not weigh.is_empty():
			_build_rim(contraptions)
			view["foot"] = foot
			view["breath"] = 0.0
			view["rim"] = rim
			view["closers"] = closers
			view["haze"] = haze

	func reset(contraptions: ContraptionHost) -> void:
		cycle = lift_cycle(spec)
		aim = {}
		rested = 0.0
		laden = false
		plate.position = Vector3.ZERO
		if not weigh.is_empty():
			set_still(contraptions, false)
			_close_rim(0.0)
			_breathe(0.0, false)
		place()
		_sync()

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		if not weigh.is_empty():
			_step_weighed(contraptions, input, out)
			_sync()
			return
		var what: String = cycle.step(input.delta)
		place()
		if what == "fired":
			out.add_fact("lift_fired", home)
			contraptions.puff.call(home + Vector3.UP * 0.5, 4.0)
		contraptions.set_needle.call(needle, cycle.gauge() if not waits or not aim.is_empty() else 0.0)
		if input.riding or aim.is_empty() or not at_mouth(input.ball, home + Vector3.UP * LIFT_REST_SINK, radius, LIFT_CATCH_M):
			_sync()
			return
		if cycle.trigger():
			_throw(contraptions, input.ball, input.velocity, out)
			contraptions.puff.call(home + Vector3.UP * 1.5, 6.0)
			input.riding = true
		_sync()

	func set_still(contraptions: ContraptionHost, value: bool) -> void:
		if still == value:
			return
		still = value
		if rim != null:
			rim.visible = not value
		for view_node: MeshInstance3D in plate.find_children("*", "MeshInstance3D", true, false):
			view_node.material_overlay = contraptions.needle_mat if value else null
		view["still"] = still

	func aim_at(contraptions: ContraptionHost, to: Vector3, heading: Vector3) -> Vector3:
		aim = {} if heading == Vector3.ZERO else {"to": to, "heading": heading}
		view["aim"] = aim
		if not aim.is_empty():
			set_still(contraptions, false)
		return home + Vector3.UP * LIFT_REST_SINK

	func place() -> void:
		var ext := cycle.extension() if cycle != null else 0.0
		if not weigh.is_empty():
			body.collision_layer = layer if ext > 0.0 else 0
		body.transform = Transform3D(Basis.IDENTITY, home + Vector3.UP * rise * ext)

	func top_y() -> float:
		return body.global_position.y + 0.5

	func _slammed(contraptions: ContraptionHost) -> bool:
		return contraptions.slams.any(func(at: Vector3) -> bool:
			return Vector2(at.x - home.x, at.z - home.z).length() <= radius + Tuning.RADIUS and absf(at.y - home.y) <= LIFT_CATCH_M)

	func _throw(contraptions: ContraptionHost, ball: Vector3, velocity: Vector3, out: WorldFacts.ContraptionFrame) -> void:
		var aim_to: Vector3 = aim["to"]
		var ride := RideRail.arc("lift", ball, aim_to, Vector2(velocity.x, velocity.z).length(),
			LIFT_THROW_MPS, LIFT_MIN_FLIGHT_S, contraptions.gravity, {"release_heading": aim["heading"]})
		out.add_ride(ride)
		out.add_fact("lift_fired", home)

	func _step_weighed(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		var top := body.global_position.y + LIFT_PROFILE[0].y
		var dist_out := Vector2(input.ball.x - home.x, input.ball.z - home.z).length()
		var held := dist_out <= radius + LIFT_BESIDE_M
		if not (held and cycle.phase in [SteamCycle.HOLDING, SteamCycle.RETURNING]):
			var _step_res := cycle.step(input.delta)
		var on := not still and not input.riding and dist_out <= radius and absf(input.ball.y - top - Tuning.RADIUS) <= LIFT_ON_M - Tuning.RADIUS
		var taken := on and Vector2(input.velocity.x, input.velocity.z).length() < float(weigh["slow_mps"])
		if taken and not laden:
			out.add_fact("lift_weighed", input.ball)
		laden = taken
		rested = rested + input.delta if taken else 0.0
		var asks := rested >= float(weigh["rest_s"]) - input.delta * 0.5 or (not aim.is_empty() and not input.riding and _slammed(contraptions))
		if asks and not aim.is_empty() and cycle.trigger():
			_throw(contraptions, input.ball, input.velocity, out)
			contraptions.puff.call(home + Vector3.UP * 0.5, 4.0)
		elif asks and cycle.trigger():
			out.add_fact("lift_fired", home)
			contraptions.puff.call(home + Vector3.UP * 0.5, 4.0)
		place()
		var resting := cycle.phase in [SteamCycle.CHARGING, SteamCycle.READY]
		var hold := clampf(rested / float(weigh["rest_s"]), 0.0, 1.0) if resting else cycle.gauge()
		contraptions.set_needle.call(needle, hold)
		_close_rim(hold)
		_breathe(input.delta, resting and not taken and not still and dist_out <= LIFT_BREATH_NEAR_M)

	func _close_rim(share: float) -> void:
		var shut := int(share * closers.size() + 0.001)
		for i: int in closers.size():
			closers[i].visible = i < shut

	func _breathe(delta: float, near: bool) -> void:
		breath = fposmod(breath + delta, LIFT_BREATH_EVERY) if near else LIFT_BREATH_EVERY - LIFT_BREATH_FIRST_S
		var share := breath / LIFT_BREATH_S
		var show_haze := near and share < 1.0
		haze.visible = show_haze
		if show_haze:
			var mat := haze.material_override as ShaderMaterial
			mat.set_shader_parameter("alpha", sin(share * PI) * LIFT_BREATH_ALPHA)
			mat.set_shader_parameter("climb", share * 1.5)
		var give := LIFT_GIVE if laden else (LIFT_GIVE * sin(share * PI) if show_haze else 0.0)
		plate.position.y = move_toward(plate.position.y, -give, LIFT_GIVE_MPS * delta)
		rim.position.y = foot.y + plate.position.y * 0.75

	func _build_drum(contraptions: ContraptionHost, r: float, top: float, length: float) -> Node3D:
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
		var drum_view := Node3D.new()
		drum_view.name = "DrumView"
		for part: Array in [["Copper", copper, contraptions.copper_mat], ["Bands", charcoal, contraptions.needle_mat]]:
			var mi := MeshInstance3D.new()
			mi.name = String(part[0])
			var st_part: SurfaceTool = part[1]
			var mat_part: Material = part[2]
			mi.mesh = st_part.commit()
			mi.material_override = mat_part
			contraptions.range_part.call(mi, -1.0)
			drum_view.add_child(mi)
		return drum_view

	func _rim_strip(contraptions: ContraptionHost, st: SurfaceTool, from: float, to: float, inner: float, outer: float, height := 0.0) -> void:
		var across := 1 if height > 0.0 else 4
		var along := maxi(2, ceili((to - from) * 96.0))
		var at_pt := func(i: int, k: int) -> Vector3:
			var turn := lerpf(from, to, float(i) / along) * TAU
			var r := outer if height > 0.0 else lerpf(inner, outer, float(k) / across)
			var x := cos(turn) * r
			var z := sin(turn) * r
			var y := contraptions.ground_at(foot.x + x, foot.z + z, 0.0).y - foot.y
			y = clampf(y, -LIFT_RIM_REACH, LIFT_RIM_REACH) + LIFT_RIM_OVER
			return Vector3(x, y + (height * k if height > 0.0 else 0.0), z)
		for i: int in along:
			for k: int in across:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					st.set_uv(Vector2(lerpf(from, to, float(i + corner.x) / along), float(k + corner.y) / across))
					st.set_normal(Vector3.UP)
					var vtx: Vector3 = at_pt.call(i + corner.x, k + corner.y)
					st.add_vertex(vtx)

	func _rim_part(contraptions: ContraptionHost, parent: Node3D, st: SurfaceTool, mat: Material) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		contraptions.range_part.call(mi, -1.0)
		parent.add_child(mi)
		return mi

	func _build_rim(contraptions: ContraptionHost) -> void:
		rim = Node3D.new()
		rim.name = id + "_rim"
		rim.position = foot
		contraptions.owner_node.add_child(rim)
		var inner := radius * LIFT_RIM_SHARES.x
		var outer := radius * LIFT_RIM_SHARES.y
		var cream := PropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.8, 0.0, 0.0, "lift_rim")
		var dashes := SurfaceTool.new()
		dashes.begin(Mesh.PRIMITIVE_TRIANGLES)
		closers = []
		for i: int in LIFT_RIM_MARKS:
			var from := float(i) / LIFT_RIM_MARKS
			var mid := from + LIFT_RIM_DASH / LIFT_RIM_MARKS
			_rim_strip(contraptions, dashes, from, mid, inner, outer)
			var gap := SurfaceTool.new()
			gap.begin(Mesh.PRIMITIVE_TRIANGLES)
			_rim_strip(contraptions, gap, mid, from + 1.0 / LIFT_RIM_MARKS, inner, outer)
			var closer := _rim_part(contraptions, rim, gap, cream)
			closer.visible = false
			closers.append(closer)
		var _dashes_view := _rim_part(contraptions, rim, dashes, cream)
		var steam := SurfaceTool.new()
		steam.begin(Mesh.PRIMITIVE_TRIANGLES)
		_rim_strip(contraptions, steam, 0.0, 1.0, outer, outer, LIFT_BREATH_HEIGHT)
		var mat := ShaderMaterial.new()
		mat.shader = LiftBreathShader
		haze = _rim_part(contraptions, rim, steam, mat)
		haze.visible = false

	func _sync() -> void:
		view["cycle"] = cycle
		view["aim"] = aim
		view["rested"] = rested
		view["laden"] = laden
		view["still"] = still
		if not weigh.is_empty():
			view["breath"] = breath


class LauncherContraption extends Contraption:
	var root: Node3D
	var mouth := Vector3.ZERO
	var aim := Vector3.ZERO
	var target := Vector3.ZERO
	var radius := 0.0
	var style := ""
	var wants := ""
	var floor_speed := 0.0
	var min_flight := 0.0
	var charge := 0.0
	var cradle: StrikeRig
	var ring: MeshInstance3D
	var needle: MeshInstance3D
	var arm: MeshInstance3D
	var lid: MeshInstance3D
	var guide: Node3D
	var cycle: SteamCycle
	var bite: StaticBody3D
	var collar: MeshInstance3D

	func kind() -> String: return "launcher"
	func step_order() -> int: return 2
	func bite_body() -> Node3D: return bite

	func grapple_target() -> Dictionary:
		return {"id": id, "kind": "launcher", "point": mouth, "to": target}

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		var at_2d: Vector2 = spec["at"]
		radius = float(spec["radius"])
		target = spec["target"]
		style = String(spec["style"])
		wants = String(spec.get("wants", ""))
		floor_speed = float(spec["floor"])
		min_flight = float(spec["min_flight"])
		charge = float(spec["charge"])
		mouth = contraptions.ground_at(at_2d.x, at_2d.y, 1.0)
		root = Node3D.new()
		root.name = id
		contraptions.owner_node.add_child(root)
		ring = MeshInstance3D.new()
		ring.mesh = PropMeshes.launcher_mouth_ring(radius)
		ring.material_override = GuideMarks.make_mouth_ring_material(contraptions.world_num, radius)
		ring.position = mouth + Vector3.DOWN * 0.8
		root.add_child(ring)
		aim = Vector3(target.x - mouth.x, 0.0, target.z - mouth.z).normalized()
		var skin_xf := Transform3D(aim_basis(aim), mouth)
		var skinned := false
		if spec.has("wants"):
			cradle = StrikeRig.new()
			root.add_child(cradle)
			cradle.setup(StrikeRig.CRADLE, mouth - aim * 4.0 - Vector3.UP)
			cradle.basis = aim_basis(-aim)
			skinned = true
		elif String(STYLE_RECIPE.get(style, "")) != "" and recipe_of(spec) == String(STYLE_RECIPE[style]):
			var skin_arr: Array = contraptions.skin_views.call(spec, recipe_of(spec), root, skin_xf, "base", true)
			skinned = not skin_arr.is_empty()
		match style:
			"cannon" when skinned:
				pass
			"trebuchet" when skinned:
				arm = MeshInstance3D.new()
				arm.name = "TrebuchetArm"
				arm.position = mouth - aim * 6.0 + Vector3.UP * 10.5
				root.add_child(arm)
				contraptions.skin_views.call(spec, "trebuchet", arm, Transform3D.IDENTITY, "arm", false)
			"geyser" when skinned:
				var steam := MeshInstance3D.new()
				steam.mesh = PropMeshes.fluted_plume_column(1.6, 2.4, 10.0)
				steam.material_override = contraptions.make_rising_air(5.0, 0.52, 2.0)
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
				barrel.material_override = contraptions.rust_mat
				barrel.position = mouth - aim * 5.0 + Vector3.UP * 2.0
				barrel.basis = Basis.looking_at(aim + Vector3.UP * 0.9, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
				root.add_child(barrel)
				arm = barrel
				var band := MeshInstance3D.new()
				band.mesh = PropMeshes.cannon_band_collar()
				band.material_override = contraptions.copper_mat
				band.position = barrel.position
				band.basis = barrel.basis
				root.add_child(band)
			"trebuchet":
				for side: float in [-1.0, 1.0]:
					var post := MeshInstance3D.new()
					var pm := BoxMesh.new()
					pm.size = Vector3(1.0, 12.0, 1.0)
					post.mesh = pm
					post.material_override = contraptions.rust_mat
					post.position = mouth - aim * 6.0 + aim.cross(Vector3.UP) * side * 3.0 + Vector3.UP * 5.0
					root.add_child(post)
				arm = MeshInstance3D.new()
				var am := BoxMesh.new()
				am.size = Vector3(1.0, 1.0, 20.0)
				arm.mesh = am
				arm.material_override = contraptions.copper_mat
				arm.position = mouth - aim * 6.0 + Vector3.UP * 10.5
				root.add_child(arm)
			"geyser":
				var column := MeshInstance3D.new()
				column.mesh = PropMeshes.fluted_plume_column(1.6, 2.4, 10.0)
				column.material_override = contraptions.make_rising_air(5.0, 0.52, 2.0)
				column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				column.position = mouth + Vector3.UP * 4.0
				root.add_child(column)
				arm = column
		contraptions.range_tree.call(root, -1.0)
		needle = contraptions.make_dial(mouth + aim.cross(Vector3.UP) * (radius + 2.0) + Vector3.DOWN * 1.0, spec)
		bite = contraptions.make_bite(id + "_bite", mouth + Vector3.UP * LAUNCHER_BITE_LIFT, LAUNCHER_BITE_R)
		collar = contraptions.make_collar(bite, 1.35)
		var ride := RideRail.arc(style, mouth, target, floor_speed, floor_speed, min_flight, contraptions.gravity)
		if contraptions.guide_marks != null and is_instance_valid(contraptions.guide_marks):
			guide = contraptions.guide_marks.flight(id, mouth, ride, target, radius, spec)
		view = {"spec": spec, "guide": guide, "lid": null, "root": root, "mouth": mouth, "aim": aim, "cradle": cradle,
			"ring": ring, "needle": needle, "arm": arm, "cycle": null, "bite_body": bite, "bite_collar": collar}

	func reset(contraptions: ContraptionHost) -> void:
		if cradle != null:
			cradle.reset()
		cycle = SteamCycle.new(SteamCycle.ON_DEMAND, charge, 0.0)
		view["cycle"] = cycle
		set_shut(contraptions, false)
		contraptions.set_bite_enabled.call(bite, true)

	func is_shut() -> bool:
		return lid != null and lid.visible

	func is_behind(ball: Vector3) -> bool:
		return (mouth - ball).dot(aim) < -radius

	func set_shut(contraptions: ContraptionHost, shut: bool) -> void:
		if is_shut() == shut:
			return
		if lid == null:
			var plate := CylinderMesh.new()
			plate.top_radius = radius * 0.8
			plate.bottom_radius = radius
			plate.height = LID_M
			lid = MeshInstance3D.new()
			lid.mesh = plate
			lid.material_override = contraptions.rust_mat
			lid.position = mouth + Vector3.DOWN * (1.0 - LID_M * 0.5)
			root.add_child(lid)
			view["lid"] = lid
		lid.visible = shut
		ring.visible = not shut
		if arm != null:
			arm.visible = not shut
		if is_instance_valid(guide):
			guide.visible = not shut
		contraptions.set_bite_enabled.call(bite, not shut)

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		var what: String = cycle.step(input.delta)
		if what == "charging":
			out.add_fact("launcher_charging", mouth)
		var powered := wants.is_empty() or (contraptions.strike != null and contraptions.strike.powered(id))
		if is_shut():
			contraptions.set_needle.call(needle, 0.0)
			return
		contraptions.set_needle.call(needle, cycle.gauge() if powered else 0.0)
		if not wants.is_empty():
			ring.visible = powered
			cradle.light(powered)
			cradle.swing(input.delta, input.ball)
		_pose()
		if not powered:
			return
		var hooked_launcher: bool = input.kit != null and bite != null and bool(input.kit.get("hooked")) and input.kit.get("anchor_body") == bite
		var reach := radius * (LAUNCHER_SNAP_SCALE if hooked_launcher else 1.0)
		if not hooked_launcher and not wants.is_empty():
			reach += Tuning.RADIUS
		var height := 6.0 if hooked_launcher else 3.0
		if input.riding or not at_mouth(input.ball, mouth, reach, height):
			return
		if cycle.trigger():
			if not wants.is_empty():
				contraptions.strike.fire(id, wants == "strike_once")
				cradle.throw_ball()
			if hooked_launcher and input.kit.has_method("drop_line"):
				input.kit.call("drop_line", "ride")
			var ride := RideRail.arc(style, input.ball, target, input.planar, floor_speed, min_flight, contraptions.gravity)
			out.add_ride(ride)
			out.add_fact(style + "_fired", mouth)
			if hooked_launcher:
				out.add_fact("launcher_grapple_chained", mouth)
			contraptions.puff.call(mouth + Vector3.UP * 1.5, 6.0)
			input.riding = true

	func _pose() -> void:
		if arm == null:
			return
		var g: float = cycle.gauge()
		match style:
			"trebuchet":
				arm.basis = Basis.looking_at(aim.rotated(aim.cross(Vector3.UP).normalized(), lerpf(-0.9, 0.7, g)), Vector3.UP)
			"geyser":
				arm.scale = Vector3(1.0, lerpf(0.2, 1.3, g), 1.0)
			"cannon":
				arm.scale = Vector3(1.0 + 0.08 * g, 1.0 - 0.14 * g, 1.0 + 0.08 * g)


class CableContraption extends Contraption:
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var radius := 0.0
	var floor_speed := 0.0
	var still := false
	var rest := 0.0
	var shunned := 0.0
	var bite_was_hooked := false
	var lamps: Node3D
	var vane: WayVane
	var ring: Node3D
	var bite: StaticBody3D
	var collar: MeshInstance3D
	var car: TramCar

	func kind() -> String: return "cable"
	func step_order() -> int: return 3
	func bite_body() -> Node3D: return bite

	func grapple_target() -> Dictionary:
		return {"id": id, "kind": "cable", "point": from, "to": to}

	func machine_frame_spec(contraptions: ContraptionHost) -> Dictionary:
		var at := contraptions.ground_at(from.x, from.z, 0.0)
		if contraptions.map != null and contraptions.map.has_method("sky_below") and at.y < float(contraptions.map.call("sky_below")):
			return {"over_sky": true, "effect_at": from}
		return {"at": at, "parent": contraptions.owner_node, "width": 1.45, "height": 1.8, "rails": true, "effect_at": from}

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		from = spec["from"]
		to = spec["to"]
		radius = float(spec["radius"])
		floor_speed = float(spec["floor"])
		var roped := spec.has("sag_m")
		var sag_m := float(spec.get("sag_m", 0.0))
		var finish := String(spec.get("finish", ""))
		var has_bell := not roped and contraptions.guide_marks != null and is_instance_valid(contraptions.guide_marks) and from.distance_to(to) >= GuideMarks.LAMP_SPACING_M
		contraptions.owner_node.add_child(SteelRope.build(from, to, sag_m, finish))
		var from_dir := to - from
		var flat_from_dir := Vector3(from_dir.x, 0.0, from_dir.z)
		var ring_node: Node3D = contraptions.instantiate_zip_ring.call()
		if ring_node != null:
			ring = ring_node
			ring_node.name = id + "_ShackleRing"
			contraptions.dress_grapple_glb.call(ring_node)
			if spec.has("hoop"):
				contraptions.paint_hoop_by_name.call(ring_node, String(spec["hoop"]))
			var ring_scale := radius / ZIP_RING_OUTER_REF_R
			ring_node.position = from
			if flat_from_dir.length_squared() > 0.001:
				ring_node.basis = Basis.looking_at(-flat_from_dir.normalized(), Vector3.UP)
			ring_node.scale = Vector3.ONE * ring_scale
			contraptions.owner_node.add_child(ring_node)
			HoopFade.attach(ring_node, radius)
		else:
			var hook := MeshInstance3D.new()
			hook.mesh = PropMeshes.grapple_target_ring(radius)
			hook.material_override = contraptions.hook_mat
			hook.position = from
			hook.basis = Basis.looking_at(flat_from_dir.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			contraptions.range_part.call(hook, -1.0)
			contraptions.owner_node.add_child(hook)
			var shackle := MeshInstance3D.new()
			shackle.name = "GrappleShackle"
			shackle.mesh = PropMeshes.grapple_hook_anchor()
			shackle.material_override = PropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.08), 0.56, 0.52, 0.0, "grapple_shackle")
			shackle.basis = Basis(Vector3.RIGHT, -PI * 0.5)
			shackle.position = shackle.basis * (Vector3.UP * (radius + 0.35))
			contraptions.range_part.call(shackle, -1.0)
			hook.add_child(shackle)
		var floor_at := contraptions.ground_at(from.x, from.z, 0.0)
		var clearance := from.y - floor_at.y - BALL_CLEARANCE
		var bite_r := maxf(CABLE_BITE_MIN_R, minf(radius * 0.55, clearance))
		bite = contraptions.make_bite(id + "_bite", from, bite_r)
		collar = contraptions.make_collar(bite, clampf(bite_r * 0.9, 1.1, 2.4))
		if collar != null:
			collar.material_override = contraptions.cable_bite_mat
			HoopFade.attach(collar, GuideMarks.SHACKLE_R_M * collar.scale.x)
		if not bool(spec.get("hung", false)):
			contraptions.build_cable_mast.call(id + "_MastFrom", from, radius, to - from, false, String(spec.get("mast", "")))
		var mast_sy := float(contraptions.build_cable_mast.call(id + "_MastTo", to, 1.2, from - to, true, String(spec.get("mast", ""))))
		var clamp_node := SteelRope.build_end_clamp(from, to, sag_m, finish, has_bell, mast_sy)
		clamp_node.name = id + "_EndClamp"
		contraptions.owner_node.add_child(clamp_node)
		if not roped and contraptions.guide_marks != null and is_instance_valid(contraptions.guide_marks):
			lamps = contraptions.guide_marks.cable(id, from, to, spec)
		# A `hung` ring has no room over it.
		if not bool(spec.get("hung", false)) and WayVane.fits(from, to):
			vane = WayVane.new(from, to, radius, clampi(contraptions.world_num, 1, 3))
			contraptions.owner_node.add_child(vane)
			if ring != null:
				vane.stand_on(ring)
		var holds: Node3D = clamp_node
		if mast_sy > 0.0:
			holds = contraptions.owner_node.get_node(NodePath(id + "_MastTo")) as Node3D
			HoopFade.fix_to_post(holds, clamp_node)
		else:
			HoopFade.attach_beam(clamp_node, SteelRope.CLAMP_R_M, (from - to).normalized() * SteelRope.CLAMP_LONG_M)
		if lamps != null:
			HoopFade.fix_to_post(holds, GuideMarks.bell_of(lamps))
		if spec.has("car"):
			car = TramCar.new()
			car.name = id + "_Car"
			var car_spec: Dictionary = spec["car"]
			car.setup(from, to, car_spec)
			contraptions.owner_node.add_child(car)
		view = {"spec": spec, "still": false, "lamps": lamps, "vane": vane, "ring": ring, "from": from, "to": to,
			"rest": 0.0, "shunned": 0.0, "bite_body": bite, "bite_collar": collar, "bite_was_hooked": false, "car": car}

	func reset(contraptions: ContraptionHost) -> void:
		set_still(contraptions, false)
		rest = 0.0
		bite_was_hooked = false
		if car != null:
			car.reset()
		contraptions.set_bite_enabled.call(bite, true)
		_sync()

	func set_still(contraptions: ContraptionHost, value: bool) -> void:
		if still == value:
			return
		still = value
		view["still"] = still
		contraptions.set_bite_enabled.call(bite, not still)
		if contraptions.guide_marks != null and is_instance_valid(contraptions.guide_marks):
			contraptions.guide_marks.stand_still(lamps, still)
		if ring != null:
			HoopFade.darken(ring, still)

	func shun(seconds: float) -> void:
		shunned = seconds
		view["shunned"] = shunned

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		# Respect direct test writes to view["rest"] / view["shunned"] (cableway_hanger_test, wheel_ride_test).
		rest = float(view["rest"])
		shunned = float(view["shunned"])
		rest = maxf(0.0, rest - input.delta)
		shunned = maxf(0.0, shunned - input.delta)
		var hooked_cable: bool = input.kit != null and bite != null and bool(input.kit.get("hooked")) and input.kit.get("anchor_body") == bite
		var was_hooked := bite_was_hooked
		bite_was_hooked = hooked_cable
		var dist_from := input.ball.distance_to(from)
		var grapple_auto: bool = hooked_cable and dist_from <= maxf(radius * CABLE_SNAP_SCALE, 8.5)
		var grapple_release: bool = was_hooked and not hooked_cable and dist_from <= maxf(radius * CABLE_RELEASE_SNAP_SCALE, 12.0)
		var shuns := shunned > 0.0
		var through := not shuns and CableHoop.goes_through(input.was_ball, input.ball, from, to, radius)
		var wanted := through or (not shuns and _wants_cable(contraptions, input.was_ball, input.ball, input.velocity, input.held))
		if car != null:
			car.listen(contraptions.ctx_field.call("deep_beat", null))
			car.step(input.delta, input.ball, input.velocity, hooked_cable or (wanted and not input.riding))
		if input.riding or still or (rest > 0.0 and not through) or not (wanted or grapple_auto or grapple_release):
			_sync()
			return
		if not (grapple_auto or grapple_release) and _heads_for_another(contraptions, input.velocity):
			_sync()
			return
		if hooked_cable and input.kit.has_method("drop_line"):
			input.kit.call("drop_line", "ride")
		rest = CABLE_REST
		bite_was_hooked = false
		var hang := cable_hang(to.y, contraptions.ground_at(to.x, to.z, 0.0).y)
		var zip_in := input.planar * (CABLE_GRAPPLE_BOOST if (grapple_auto or grapple_release) else 1.0)
		var ride := RideRail.line("grapple_line", input.ball, to - Vector3.UP * hang, zip_in, maxf(floor_speed, car.pull() if car != null else 0.0))
		ride.set("cable_from", from)
		ride.set("cable_to", to)
		contraptions.cable_ride = ride
		out.add_ride(ride)
		out.add_fact("ride_grapple_line", from)
		if grapple_auto or grapple_release:
			out.add_fact("cable_grapple_chained", from)
		input.riding = true
		_sync()

	func step_vane(delta: float, ball: Vector3, velocity: Vector3, riding: bool) -> void:
		if vane != null:
			vane.step(delta, ball, velocity, not riding and not still and not bite_was_hooked)

	func _wants_cable(contraptions: ContraptionHost, was: Vector3, ball: Vector3, velocity: Vector3, held: Vector3) -> bool:
		if CableHoop.starts_in(was, ball, velocity, held, from, to, radius):
			return true
		if contraptions.cable_ride == null or not bool(contraptions.cable_ride.call("arrived")) or contraptions.since_ride > HAND_ON_S or ball.distance_to(from) > radius:
			return false
		var prev_to: Vector3 = contraptions.cable_ride.get("cable_to")
		return from.distance_to(prev_to) <= radius or CableHoop.steers_along(held, from, to)

	func _heads_for_another(contraptions: ContraptionHost, velocity: Vector3) -> bool:
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		var mine := heads_along(flat)
		return bool(contraptions.cable_heads_for_another.call(self, flat, mine))

	func heads_along(flat: Vector3) -> float:
		var way := to - from
		return flat.normalized().dot(Vector3(way.x, 0.0, way.z).normalized())

	func _sync() -> void:
		view["rest"] = rest
		view["shunned"] = shunned
		view["bite_was_hooked"] = bite_was_hooked
		view["still"] = still


class ValveContraption extends Contraption:
	var wheel: Node3D
	var door: StaticBody3D
	var door_home := Vector3.ZERO
	var plume: MeshInstance3D
	var at := Vector3.ZERO
	var lean: Lean
	var beacon_mat: StandardMaterial3D
	var bite: StaticBody3D
	var collar: MeshInstance3D
	var open := false
	var sink := 0.0
	var spin := 0.0

	func kind() -> String: return "valve"
	func step_order() -> int: return 4
	func bite_body() -> Node3D: return bite
	func has_sealed_cache() -> bool: return spec.has("cache")

	func grapple_target() -> Dictionary:
		if open:
			return {}
		return {"id": id, "kind": "valve", "point": at, "to": door_home}

	func process_visual(delta: float) -> void:
		if plume != null and is_instance_valid(plume) and plume.visible:
			plume.rotate_y(delta * 0.8)

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		var at_2d: Vector2 = spec["at"]
		var foot := contraptions.ground_at(at_2d.x, at_2d.y, 0.0)
		var stand := Node3D.new()
		stand.name = id + "_stand"
		stand.position = foot
		contraptions.owner_node.add_child(stand)
		wheel = Node3D.new()
		wheel.name = id + "_wheel"
		wheel.position = Vector3.UP * 1.6
		wheel.rotation.x = PI * 0.5
		stand.add_child(wheel)
		var wheel_parts: Array = contraptions.recipe_base.call("valve_wheel", wheel, Transform3D.IDENTITY)
		for v: Variant in wheel_parts:
			contraptions.range_part.call(v, -1.0)
		contraptions.recipe_shells.call("valve_wheel", wheel, Transform3D.IDENTITY)
		var mount_parts: Array = contraptions.recipe_base.call("valve_wheel_mount", stand, Transform3D.IDENTITY)
		for v: Variant in mount_parts:
			contraptions.range_part.call(v, -1.0)
		contraptions.recipe_shells.call("valve_wheel_mount", stand, Transform3D.IDENTITY)
		var d: Dictionary = spec["door"]
		var dat: Vector2 = d["at"]
		var door_foot := contraptions.ground_at(dat.x, dat.y, 0.0)
		var door_size: Vector3 = d["size"]
		door = StaticBody3D.new()
		door.name = id + "_door"
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = door_size
		shape.shape = box
		door.add_child(shape)
		var model_view := ModelKit.part(DOOR_MODEL, ["ValveDoor"], "ValveDoor", door)
		if model_view != null:
			model_view.scale = door_size / DOOR_MODEL_SIZE
		else:
			var mesh := MeshInstance3D.new()
			mesh.mesh = PropMeshes.valve_door_slab(door_size)
			mesh.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.68, 0.35, 0.0, "valve_door")
			door.add_child(mesh)
		door.position = door_foot + Vector3.UP * (door_size.y * 0.5 - 0.5)
		door.rotation.y = float(d["turn"])
		contraptions.range_tree.call(door, -1.0)
		contraptions.owner_node.add_child(door)
		door_home = door.position
		var vent: Variant = spec.get("vent")
		if vent is Dictionary:
			var vent_dict: Dictionary = vent
			var vat: Vector2 = vent_dict["at"]
			var vfoot := contraptions.ground_at(vat.x, vat.y, 0.0)
			plume = MeshInstance3D.new()
			plume.mesh = PropMeshes.fluted_plume_column(1.4, 3.0, 18.0)
			plume.material_override = contraptions.make_painted(Color(Palette.ANCIENT, 0.35), 2.4)
			plume.position = vfoot + Vector3.UP * 9.0
			plume.visible = false
			contraptions.owner_node.add_child(plume)
			contraptions.dashed_ring.call(vfoot + Vector3.UP * 0.1, float(vent_dict["radius"]))
		beacon_mat = contraptions.make_painted(contraptions.beacon_ready_color, 0.8)
		var lamp := MeshInstance3D.new()
		lamp.name = id + "_beacon"
		lamp.mesh = PropMeshes.beacon_cap_dome(0.26, 0.22, 0.34)
		lamp.material_override = beacon_mat
		lamp.position = Vector3.UP * 2.55
		contraptions.range_part.call(lamp, DIAL_VIEW_END_M)
		stand.add_child(lamp)
		bite = contraptions.make_bite(id + "_bite", foot + Vector3.UP * 1.8, VALVE_BITE_R)
		collar = contraptions.make_collar(bite, 1.15)
		at = foot + Vector3.UP * 1.6
		lean = Lean.new(stand, VALVE_LEANS)
		view = {"spec": spec, "wheel": wheel, "door": door, "door_home": door_home, "plume": plume, "open": false,
			"sink": 0.0, "spin": 0.0, "at": at, "lean": lean, "beacon_mat": beacon_mat, "bite_body": bite, "bite_collar": collar}

	func reset(contraptions: ContraptionHost) -> void:
		open = false
		sink = 0.0
		spin = 0.0
		door.position = door_home
		wheel.rotation.z = 0.0
		lean.rest()
		if beacon_mat != null:
			beacon_mat.albedo_color = contraptions.beacon_ready_color
		contraptions.set_bite_enabled.call(bite, true)
		if collar != null:
			collar.visible = true
		if plume != null:
			plume.visible = false
		_sync()

	func stand_unsealed(contraptions: ContraptionHost) -> void:
		turn_open(contraptions)
		spin = 1.0
		sink = 1.0
		wheel.rotation.z = TAU
		door.position = door_home + Vector3.DOWN * DOOR_SINK
		_sync()

	func turn_open(contraptions: ContraptionHost) -> void:
		open = true
		contraptions.set_bite_enabled.call(bite, false)
		if collar != null:
			collar.visible = false
		if beacon_mat != null:
			beacon_mat.albedo_color = Palette.CHARCOAL
		if spec.get("vent") != null and plume != null:
			plume.visible = true
		_sync()

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		var was_open := open
		_step_open(contraptions, input, out)
		_knock(input.delta, input.ball, input.velocity, open and not was_open, out)
		_sync()

	func _knock(delta: float, ball: Vector3, velocity: Vector3, opens: bool, out: WorldFacts.ContraptionFrame) -> void:
		lean.step(delta)
		var share := lean.touched(ball - at, velocity, RAM_REACH if opens else VALVE_TOUCH_M, VALVE_HIGH_M)
		if share <= 0.0:
			return
		lean.knock(velocity, share)
		if not opens:
			out.add_fact("wheel_knocked", ball)

	func _step_open(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		if open:
			if spin < 1.0:
				spin = minf(1.0, spin + input.delta / 0.45)
				var u := 1.0 - pow(1.0 - spin, 3.0)
				wheel.rotation.z = TAU * u
			if sink < 1.0:
				sink = minf(1.0, sink + input.delta / DOOR_SECONDS)
				door.position = door_home + Vector3.DOWN * DOOR_SINK * sink
			if sink >= 1.0 and view.has("cache_site"):
				contraptions.watch_cache_pickup.call(view["cache_site"], input.ball)
			return
		var smashed := input.planar >= contraptions.cruise and Vector2(input.ball.x - at.x, input.ball.z - at.z).length() <= RAM_REACH and absf(input.ball.y - at.y) < 3.0
		for s: Vector3 in contraptions.slams:
			if s.distance_to(at) <= SLAM_REACH:
				smashed = true
		var yanked: bool = input.kit != null and bite != null and bool(input.kit.get("hooked")) and input.kit.get("anchor_body") == bite \
			and (bool(input.kit.get("winching")) or input.planar >= VALVE_YANK_MIN_SPEED)
		if not smashed and not yanked:
			return
		turn_open(contraptions)
		spin = 0.08
		wheel.rotation.z = 0.5
		if yanked and input.kit.has_method("drop_line"):
			input.kit.call("drop_line", "yank")
			out.add_fact("valve_yanked", at)
		out.add_fact("valve_smashed", at)
		out.add_fact("route_opened", door_home)
		contraptions.open_cache.call(view, at, out)
		contraptions.puff.call(at, 5.0)
		var vent: Variant = spec.get("vent")
		if vent is Dictionary:
			var vent_dict: Dictionary = vent
			var vat: Vector2 = vent_dict["at"]
			out.add_fact("reactor_vented", plume.position)
			if Vector2(input.ball.x, input.ball.z).distance_to(vat) > float(vent_dict["radius"]):
				out.add_codex("do_not_open_until_clear", at)

	func _sync() -> void:
		view["open"] = open
		view["sink"] = sink
		view["spin"] = spin


class CrackedWallContraption extends Contraption:
	var body: StaticBody3D
	var home := Vector3.ZERO
	var size := Vector3.ZERO
	var turn := 0.0
	var break_at_cruise := true
	var broken := false
	var bite: StaticBody3D
	var collar: MeshInstance3D
	var wreck: Node3D
	var shatter: Callable

	func kind() -> String: return "cracked_wall"
	func step_order() -> int: return 5
	func bite_body() -> Node3D: return bite
	func has_sealed_cache() -> bool: return sealed_wall(spec)

	func grapple_target() -> Dictionary:
		if broken:
			return {}
		return {"id": id, "kind": "cracked_wall", "point": home, "to": home}

	func machine_frame_spec(_contraptions: ContraptionHost) -> Dictionary:
		return {"at": Vector3.DOWN * (size.y * 0.5 - 0.6), "parent": body, "width": size.x * 0.48, "height": size.y - 0.6}

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		var at_2d: Vector2 = spec["at"]
		var foot := contraptions.ground_at(at_2d.x, at_2d.y, 0.0)
		size = spec["size"]
		turn = float(spec["turn"])
		break_at_cruise = bool(spec.get("break_at_cruise", true))
		body = StaticBody3D.new()
		body.name = id
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		if spec.has("kit"):
			shatter = SmashKits.dress_wall(contraptions.owner_node, body, String(spec["kit"]), size)
			body.position = foot + Vector3.UP * (size.y * 0.5 - 0.6)
			body.rotation.y = turn
			contraptions.range_tree.call(body, -1.0)
			contraptions.owner_node.add_child(body)
			bite = contraptions.make_bite(id + "_bite", body.position + Vector3.UP * 0.8, WALL_BITE_R)
			collar = contraptions.make_collar(bite, 1.25)
		elif spec.has("model"):
			var model_scene := load(KIT_MODEL_PATH % String(spec["model"])) as PackedScene
			var model_view := model_scene.instantiate() as Node3D
			PieceSurfaces.dress(model_view)
			body.add_child(model_view)
			model_view.position = Vector3.DOWN * size.y * 0.5
			body.position = foot + Vector3.UP * size.y * 0.5
			body.rotation.y = turn
			contraptions.owner_node.add_child(body)
			var wreck_scene := load(KIT_MODEL_PATH % String(spec["wreck"])) as PackedScene
			wreck = wreck_scene.instantiate() as Node3D
			var stays: Array = spec["stays"]
			for part: Node in wreck.find_children("*", "MeshInstance3D", true, false):
				if String(part.name) not in stays:
					part.free()
			PieceSurfaces.dress(wreck)
			contraptions.owner_node.add_child(wreck)
			wreck.transform = Transform3D(Basis(Vector3.UP, turn), foot)
			wreck.visible = false
			bite = contraptions.make_bite(id + "_bite", foot + Vector3.UP * WALL_BITE_UP_M, WALL_BITE_R)
			collar = contraptions.make_collar(bite, 1.25)
		else:
			var panel := CrackedCache.model_part("CacheWall", body) if String(spec.get("finish", "sluice")) == "sluice" else null
			if panel != null:
				var aabb := panel.mesh.get_aabb()
				var fit := size / aabb.size * Vector3(1.0, 1.0, 0.5)
				var back := CrackedCache.model_part("CacheWall", body)
				back.name = "CacheWallBack"
				for face: Array in [[panel, 0.0], [back, PI]]:
					var rot := Basis(Vector3.UP, float(face[1]))
					var face_node: Node3D = face[0]
					face_node.transform = Transform3D(rot * Basis.from_scale(fit), rot * (-aabb.get_center() * fit + Vector3(0.0, 0.0, size.z * 0.25)))
			else:
				var mesh := MeshInstance3D.new()
				mesh.mesh = PropMeshes.cracked_wall_slab(size)
				mesh.material_override = PropMeshes.weathered_material(Palette.SANDSTONE, 0.84, 0.08, 0.0, "cracked_wall")
				body.add_child(mesh)
				for k: int in 3:
					var crack := MeshInstance3D.new()
					crack.mesh = PropMeshes.bevel_prop_box(Vector3(size.x * 0.7, 0.18, size.z + 0.1))
					crack.material_override = contraptions.needle_mat
					crack.position = Vector3(0.0, -1.5 + k * 1.4, 0.0)
					crack.rotation.z = 0.5 - k * 0.45
					body.add_child(crack)
			body.position = foot + Vector3.UP * (size.y * 0.5 - 0.6)
			body.rotation.y = turn
			contraptions.range_tree.call(body, -1.0)
			contraptions.owner_node.add_child(body)
			bite = contraptions.make_bite(id + "_bite", body.position + Vector3.UP * 0.8, WALL_BITE_R)
			collar = contraptions.make_collar(bite, 1.25)
		contraptions.finish_wall_build.call(self, foot)

	func reset(contraptions: ContraptionHost) -> void:
		broken = false
		var rubble := contraptions.owner_node.get_node_or_null(NodePath(String(body.name) + SmashKits.RUBBLE))
		if rubble != null:
			rubble.free()
		if wreck != null:
			wreck.visible = false
		body.position = home
		body.visible = true
		contraptions.set_bite_enabled.call(bite, true)
		if collar != null:
			collar.visible = true
		view["broken"] = false

	func stand_unsealed(contraptions: ContraptionHost) -> void:
		if not broken:
			drop_wall(contraptions, Vector3.ZERO)

	func drop_wall(contraptions: ContraptionHost, along: Vector3) -> void:
		contraptions.drop_wall_body.call(self, along)

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		if broken:
			if view.has("cache_site"):
				contraptions.watch_cache_pickup.call(view["cache_site"], input.ball)
			return
		if input.kit == null:
			return
		var centre := body.global_position
		var yanked: bool = bite != null and bool(input.kit.get("hooked")) and input.kit.get("anchor_body") == bite \
			and (bool(input.kit.get("winching")) or input.planar >= WALL_SPEED * 0.75)
		if not yanked:
			if not bool(input.kit.get("sprinting")) and not (break_at_cruise and input.planar >= contraptions.cruise * contraptions.ram_min_per_cruise):
				return
			var along := body.global_basis.z
			var rel := input.ball - centre
			var ahead := absf(rel.dot(along)) - size.z * 0.5
			var side := absf(rel.dot(body.global_basis.x))
			if input.planar < WALL_SPEED or ahead > WALL_REACH + input.planar / 30.0 or side > size.x * 0.5 + 1.0 or absf(rel.y) > 4.0:
				return
		drop_wall(contraptions, Vector3(input.velocity.x, 0.0, input.velocity.z).normalized())
		if yanked and input.kit.has_method("drop_line"):
			input.kit.call("drop_line", "yank")
			out.add_fact("wall_yanked", centre)
		out.add_fact("wall_crumbled", centre)
		out.add_fact("route_opened", centre)
		if sealed_wall(spec):
			contraptions.open_cache.call(view, centre, out)
		else:
			out.add_codex("sprint_through", centre)
		for _k: int in 5:
			var rng := contraptions.puff_rng
			contraptions.puff.call(centre + Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-1.5, 2.0), rng.randf_range(-1.0, 1.0)), 2.5)


class ThermalContraption extends Contraption:
	var base := Vector3.ZERO
	var radius := 0.0
	var height := 0.0
	var air: RisingAir
	var looks: Array[ShaderMaterial] = []

	func kind() -> String: return "thermal"
	func step_order() -> int: return 6

	func machine_frame_spec(contraptions: ContraptionHost) -> Dictionary:
		var spec_at: Vector2 = spec["at"]
		var rim := spec_at + Vector2.RIGHT * radius * 0.78
		return {"at": contraptions.ground_at(rim.x, rim.y, 0.0), "parent": contraptions.owner_node, "width": 1.1, "height": 3.2, "effect_at": base}

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		var at_2d: Vector2 = spec["at"]
		radius = float(spec["radius"])
		height = float(spec["height"])
		base = contraptions.ground_at(at_2d.x, at_2d.y, 0.0)
		air = RisingAir.new(spec)
		if recipe_of(spec) == "dust_devil":
			var devil := DustDevil.new()
			devil.name = "DustDevil"
			devil.position = base
			var atlas: Texture2D = contraptions.erosion_atlas.call()
			devil.build(radius, height, atlas)
			contraptions.owner_node.add_child(devil)
			looks = devil.looks
			var placed: Array = contraptions.place_effect.call(id, base)
			view = {"spec": spec, "base": base, "air": air, "looks": looks, "effects": placed}
			return
		var column := MeshInstance3D.new()
		column.mesh = PropMeshes.fluted_plume_column(radius * 0.5, radius * 1.3, height)
		var mat := contraptions.make_rising_air(height * 0.5, 0.34, 1.3)
		mat.set_shader_parameter("fades_from", THERMAL_DRAWN)
		column.material_override = mat
		column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		column.position = base + Vector3.UP * height * 0.5
		contraptions.owner_node.add_child(column)
		var grate := MeshInstance3D.new()
		grate.mesh = PropMeshes.thermal_grate(radius * 0.6)
		grate.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.64, 0.42, 0.0, "thermal_grate")
		grate.position = base + Vector3.UP * 0.1
		contraptions.owner_node.add_child(grate)
		contraptions.loose_grates.append({"view": grate, "base": base, "radius": radius * 0.6})
		var pylon: Node3D = contraptions.instantiate_landmark.call("highdraft_wind_pylon") if String(spec.get("finish", "wind")) == "wind" else null
		if pylon != null:
			pylon.name = "HighdraftWindPylon"
			pylon.position = base + Vector3(radius * 0.78, 0.0, 0.0)
			contraptions.range_tree.call(pylon, -1.0)
			contraptions.owner_node.add_child(pylon)
		looks = [mat]
		view = {"spec": spec, "base": base, "air": air, "looks": looks}

	func reset(_contraptions: ContraptionHost) -> void:
		air.rest()

	func rest_air() -> void:
		air.rest()

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		_show_air(input.delta)
		if input.kit == null or not bool(input.kit.get("gliding")) \
				or Vector2(input.ball.x - base.x, input.ball.z - base.z).length() > radius \
				or input.ball.y < base.y or input.ball.y > base.y + height:
			air.leave(input.delta)
			return
		air.carry(input.delta)
		if air.lift() <= 0.0:
			return
		input.kit.call("lifted_by_air")
		var lift := clampf((THERMAL_RISE - input.velocity.y) / maxf(input.delta, 0.0001), 0.0, THERMAL_LIFT) * air.lift()
		out.add_thermal(Vector3.UP * lift)
		if contraptions.thermal_quiet <= 0.0:
			contraptions.thermal_quiet = THERMAL_GAP
			out.add_fact("thermal_ride", input.ball, air.shown)
			out.add_codex("steam_thermal", input.ball)

	func _show_air(delta: float) -> void:
		var was := air.shown
		air.step_shown(delta)
		if was < 1.0 or air.shown < 1.0:
			for look: ShaderMaterial in looks:
				look.set_shader_parameter("shown", air.shown)
				look.set_shader_parameter("lag_s", air.lag_s)
			for effect: Node3D in view.get("effects", []):
				effect.call("set_level", air.shown)


class GlazeContraption extends Contraption:
	var strips: Array[Dictionary] = []
	var push := 0.0
	var cap := 0.0
	var spilt := false

	func kind() -> String: return "glaze"
	func step_order() -> int: return 7

	func machine_frame_spec(contraptions: ContraptionHost) -> Dictionary:
		var strip: Array = spec["strips"][0]
		var edge := Vector2(float(strip[0]), float(strip[1])) + Vector2.RIGHT.rotated(-deg_to_rad(float(strip[2]))) * float(strip[4])
		return {"at": contraptions.ground_at(edge.x, edge.y, 0.0), "parent": contraptions.owner_node, "width": 1.1, "height": 0.46}

	func build(contraptions: ContraptionHost, incremental: bool) -> void:
		push = float(spec["push"])
		cap = float(spec["cap"])
		strips = []
		for s: Array in spec["strips"]:
			var yaw := deg_to_rad(float(s[2]))
			strips.append({"centre": Vector2(float(s[0]), float(s[1])), "along": Vector2(sin(yaw), cos(yaw)),
				"half": float(s[3]) * 0.5, "inner": float(s[4]), "outer": float(s[5])})
		var finish := String(spec.get("finish", ""))
		if bool(spec.get("sheen", false)) and not strips.is_empty():
			contraptions.start_glaze_sheen.call(strips, finish, bool(spec.get("ends_at_walls", false)), incremental)
		view = {"spec": spec, "strips": strips}
		if spilt:
			view["spilt"] = true

	func reset(_contraptions: ContraptionHost) -> void:
		pass

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		if input.riding or input.glazed:
			return
		if contains(contraptions, input.ball, input.velocity):
			out.add_carry(Vector3(input.velocity.x, 0.0, input.velocity.z).normalized() * push)
			input.glazed = true

	func contains(contraptions: ContraptionHost, ball: Vector3, velocity: Vector3) -> bool:
		var speed := Vector2(velocity.x, velocity.z).length()
		if speed < GLAZE_FROM or speed > cap:
			return false
		if ball.y - contraptions.ground_at(ball.x, ball.z, 0.0).y > GLAZE_REACH:
			return false
		var p := Vector2(ball.x, ball.z)
		for s: Dictionary in strips:
			var along: Vector2 = s["along"]
			var centre: Vector2 = s["centre"]
			var rel := p - centre
			var v := absf(rel.dot(Vector2(along.y, -along.x)))
			if absf(rel.dot(along)) <= float(s["half"]) and v >= float(s["inner"]) and v <= float(s["outer"]):
				return true
		return false


class WaterTubeContraption extends Contraption:
	var tube: WaterTube

	func _init(p_spec: Dictionary, planned_tube: WaterTube = null) -> void:
		super._init(p_spec)
		tube = planned_tube

	func kind() -> String: return WaterTube.KIND
	func step_order() -> int: return 8

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		if tube == null:
			tube = contraptions.take_planned_tube.call(id)
		tube.build()
		view = {"spec": spec, "tube": tube}

	func reset(_contraptions: ContraptionHost) -> void:
		tube.reset()

	func step(contraptions: ContraptionHost, input: ContraptionInput, out: WorldFacts.ContraptionFrame) -> void:
		tube.light(input.ball, input.delta)
		var found: Dictionary = tube.takes(input.ball, input.velocity, input.delta)
		if not found.is_empty():
			var found_at: Vector3 = found["at"]
			var found_rarities: Array = found["rarities"]
			out.add_find(id, found_at, found_rarities)
		if input.lens_tube != null:
			return
		if contraptions.tube_ball.is_finite() and tube.leaves(contraptions.tube_ball, input.ball):
			out.mark_off_water()
		var push: Vector3 = tube.push(input.ball, input.velocity, input.held) + tube.steer(input.ball, input.velocity, input.held)
		if push != Vector3.ZERO:
			out.add_water(push)
		if tube.steers(input.ball):
			out.mark_steered()
		if tube.has_lens(input.ball):
			input.lens_tube = tube

	func contains(ball: Vector3) -> bool:
		return tube.contains(ball)


class CatchWallContraption extends Contraption:
	var wall: CatchWall

	func kind() -> String: return CatchWall.KIND
	func step_order() -> int: return 9

	func build(contraptions: ContraptionHost, _incremental: bool) -> void:
		wall = CatchWall.new()
		contraptions.owner_node.add_child(wall)
		wall.build(spec, contraptions.ground)
		view = {"spec": spec, "wall": wall}

	func reset(_contraptions: ContraptionHost) -> void:
		pass

	func step(_contraptions: ContraptionHost, _input: ContraptionInput, _out: WorldFacts.ContraptionFrame) -> void:
		pass
