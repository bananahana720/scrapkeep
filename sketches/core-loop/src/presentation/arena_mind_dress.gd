extends Node3D

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const Face := preload("res://src/presentation/arena_mind_face.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MindSurfaces := preload("res://src/presentation/mind_surfaces.gd")
const MindShellView := preload("res://src/presentation/mind_shell_view.gd")
const DIR := "res://assets/models/highdraft/"
const BELL_GLB := "res://assets/models/world_three/mn_bell.glb"
const NODE_NAME := "MindArenaDress"
const PARTS := {
	"Island": ["island_large.glb", "IslandStone"],
}
const DISTANCE_MAP := "park_crown"
const FLOOR_LIFT := 0.02
const ISLAND_SINK := 0.4
const FLOOR_SIDES := 72
const BELL_COUNT := 12
const BELL_OUT := 45.3
const BELL_UP := 11.0
const GALLERY_IN := 44.15
const GALLERY_OUT := 46.40
const RAIL_H := 1.10
const RIB_HALF_W := 0.45
const BANK_R := 36.0
const BANK_TURN_R := 8.0
const DECK_ROUGHNESS := 0.46
const SKY_LIGHT := Color("fff3df")
const SKY_SHARE := 0.75
# The day that comes back is seen in the sky. In the room it stays darker than the fight was.
const DAY_SHARE := 0.55
const DIMMED := ["ambient_light_energy", "background_energy_multiplier", "fog_light_energy"]

static var dir := DIR
static var _sky_material: ShaderMaterial
static var _panorama_task := -1
static var _panorama_out := {}
static var _kit_ahead := {}
static var _boss_ceramic_cache := {}

var _saved := {}
var _env: Environment
var _values := {}
var _lamps := []
var _full := {}
var _far_dark := false
var _rest_shown := Vector3.INF
var _distance: Node3D
var _stage_root: WeakRef
var _greybox: Array[Dictionary] = []
var _module
var _edge_posts: MultiMeshInstance3D
var _post_base_xfs: Array[Transform3D] = []
var _ribs: MultiMeshInstance3D
var _rib_base_xfs: Array[Transform3D] = []
var _phase := 1
var _staggered := false
var _clock := 0.0
var _pylon_lift := 0.0
var _rib_flare := 0.0


static var _claims := {}


# Godot headless Dummy rasterizer mesh RIDs are not thread-safe; load on main thread when headless.
static func prepare() -> void:
	for key in PARTS:
		var path: String = dir.path_join(PARTS[key][0])
		if not AppShell.headless() and ResourceLoader.exists(path):
			BackgroundLoads.claim(_claims, path)
	if _sky_material == null and _panorama_task < 0:
		var out := {}
		_panorama_out = out
		_panorama_task = WorkerThreadPool.add_task(_paint_panorama_task.bind(out), false, "mind panorama")


static func _paint_panorama_task(out: Dictionary) -> void:
	out["image"] = _paint_panorama()


static func settle() -> void:
	if _panorama_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_panorama_task)
		_panorama_task = -1
		_panorama_out = {}
	BackgroundLoads.drop_claims(_claims)
	_kit_ahead = {}


static func reset_for_tests() -> void:
	settle()
	dir = DIR
	_sky_material = null
	_boss_ceramic_cache.clear()
	_claims.clear()


static func warm_kit() -> bool:
	for key in PARTS:
		var path: String = dir.path_join(PARTS[key][0])
		if _kit_ahead.has(path):
			continue
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		_kit_ahead[path] = _kit_part(key)
		return false
	return true


static func _take(path: String) -> Resource:
	var held := BackgroundLoads.take_claimed(_claims, path)
	return held if held != null else load(path)


static func attach(module):
	var dress = new()
	var meshes := dress._load_kit()
	if meshes.size() != PARTS.size():
		dress.free()
		push_warning("arena_mind_dress: kit missing or malformed; keeping the greybox arena")
		return null
	dress.name = NODE_NAME
	dress._module = module
	module.pad.add_child(dress)
	dress.position.y = module.PAD_THICK * 0.5
	dress._build(meshes, module.PAD_RADIUS, Vector2(module.MindRoom.rim_r(), module.MindRoom.rim_up()))
	for child in module.pad.get_children():
		if child is MeshInstance3D and child.name == "PadDeckMesh":
			dress._greybox.append({"view": child, "visible": child.visible})
			child.visible = false
	var room = module.get("room")
	var bank := room.get_node_or_null("Bank") as MeshInstance3D if room is Node else null
	if bank != null:
		dress._greybox.append({"view": bank, "visible": bank.visible, "material_override": bank.material_override})
		bank.material_override = MindSurfaces.material_for("hall_ashlar_bank")
	dress._apply_environment(module.ctx.terrain, module.ctx.root)
	module.gloves.landed.connect(func(at: Vector3): FxLibrary.burst(module.pad, "slam_dust", at))
	module.below.dust.connect(func(at: Vector3, motes: int): FxLibrary.burst(module.pad, "slam_dust", at, motes, Color.TRANSPARENT, Vector3.ZERO, true))
	dress._align_boss_ceramic.call_deferred()
	return dress


# MindBase/MindKit carry petrol/bone/flute ceramic tints in COLOR_0 multiplied by MindCastWear.
# BossModel skips vertex_color_use_as_albedo when albedo_texture is present, so align it here
# with one cached shared override per source material (zero extra draw calls).
func _align_boss_ceramic() -> void:
	if _module == null or not is_instance_valid(_module):
		return
	var roots: Array[Node] = [_module]
	if "warden" in _module and _module.warden is Node and is_instance_valid(_module.warden):
		roots.append(_module.warden)
	for branch in roots:
		for view: MeshInstance3D in branch.find_children("*", "MeshInstance3D", true, false):
			if view.mesh == null:
				continue
			for i in view.mesh.get_surface_count():
				var cur := view.get_surface_override_material(i) as StandardMaterial3D
				var base := cur if cur != null else (view.mesh.surface_get_material(i) as StandardMaterial3D)
				if base == null or base.resource_name != "ancient_enamel" or base.vertex_color_use_as_albedo:
					continue
				var key := base.get_instance_id()
				var aligned := _boss_ceramic_cache.get(key) as StandardMaterial3D
				if aligned == null:
					aligned = base.duplicate() as StandardMaterial3D
					aligned.vertex_color_use_as_albedo = true
					_boss_ceramic_cache[key] = aligned
				view.set_surface_override_material(i, aligned)


func _load_kit() -> Dictionary:
	var meshes := {}
	var ahead := _kit_ahead
	_kit_ahead = {}
	for key in PARTS:
		var path: String = dir.path_join(PARTS[key][0])
		var mesh: Mesh = ahead[path] if ahead.has(path) else _kit_part(key)
		if mesh == null:
			return {}
		meshes[key] = mesh
	return meshes


static func _kit_part(key: String) -> Mesh:
	var path: String = dir.path_join(PARTS[key][0])
	if not ResourceLoader.exists(path):
		return null
	var packed := _take(path) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate()
	if not instance is Node3D:
		if instance != null:
			instance.free()
		return null
	var scene := instance as Node3D
	var view := scene.find_child(PARTS[key][1], true, false) as MeshInstance3D
	var mesh := _rebuild_mesh(view.mesh) if view != null and view.transform.is_equal_approx(Transform3D.IDENTITY) else null
	var cosmetic := scene.find_children("*", "CollisionObject3D", true, false).is_empty() \
		and scene.find_children("*", "CollisionShape3D", true, false).is_empty()
	scene.free()
	if mesh == null or not cosmetic:
		return null
	if key == "Rim":
		var skirt := _rim_skirt(mesh)
		for surface in skirt.get_surface_count():
			Palette.fade_scenery(skirt.surface_get_material(surface) as BaseMaterial3D)
		return skirt
	return mesh


static func _rebuild_mesh(source: Mesh) -> ArrayMesh:
	if source == null or source.get_surface_count() == 0:
		return null
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var original := source.surface_get_material(surface) as BaseMaterial3D
		if original == null:
			return null
		# World rock's vertex colours are a mask for its shader, not a colour.
		var material: Material = WorldSurface.model_rock(original)
		if material == null:
			material = _slot_material(String(original.resource_name), original.albedo_texture)
		if material == null:
			return null
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if vertices.is_empty() or normals.size() != vertices.size() or indices.is_empty() or indices.size() % 3 != 0 \
			or source.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES \
			or (colors.size() != vertices.size() and original.albedo_texture == null):
			return null
		for index in indices:
			if index < 0 or index >= vertices.size():
				return null
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		mesh.surface_set_material(surface, material)
	return mesh


static func warm_materials() -> Array[Material]:
	return [Face.floor_material(), _slot_material("stone", null), _slot_material("steel", null), _slot_material("glass", null)]


static func _slot_material(slot: String, texture: Texture2D) -> StandardMaterial3D:
	if slot not in ["stone", "M1_stone", "steel", "glass"]:
		return null
	var craft := preload("res://src/presentation/world23_chunk_craft.gd")
	var material := StandardMaterial3D.new()
	material.resource_name = slot
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = texture
	material.roughness = 0.92 if slot in ["stone", "M1_stone"] else 0.52
	if slot == "steel":
		material.metallic = 0.32
		material.metallic_specular = 0.65
	if slot == "glass":
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(1.0, 1.0, 1.0, 0.62)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	else:
		craft.enrich_standard_pbr(material, 0.42 if slot == "steel" else 0.34, 0.18)
	return material


# `rim` is how far out and how high the top of the bank stands round the floor.
func _build(meshes: Dictionary, radius: float, rim: Vector2) -> void:
	var island := MeshInstance3D.new()
	island.name = "SummitIsland"
	island.mesh = meshes["Island"]
	var scale_xz: float = radius / (island.mesh.get_aabb().size.x * 0.5)
	island.scale = Vector3(scale_xz, 2.0, scale_xz)
	island.position.y = FLOOR_LIFT - ISLAND_SINK
	add_child(island)
	_deck(radius)
	_wet_deck(island)
	_inlays()
	_build_hour_ribs()
	_build_outer_case(rim)
	_build_gallery(rim)
	_build_underside_ribs(radius, rim)
	_build_rock_collar(rim)
	_build_bells(rim)
	_build_hall_lamps(rim)
	_build_keeper_props(rim)
	_open_to_the_lens(rim)


# From outside the room the lens looks in at the ball. What stands on the wall opens by its own paint.
func _open_to_the_lens(rim: Vector2) -> void:
	var shell: Array[MeshInstance3D] = []
	for part: String in ["OuterCase", "UndersideRibs", "RockCollar"]:
		shell.append(get_node(part))
	var view := MindShellView.new()
	view.name = "ShellView"
	add_child(view)
	view.bind(shell, rim, _module.ctx.camera, _module.ctx.player)


# Outward-facing (cull_back) curved ashlar clock case wrapping the one-sided Bank so flights in from outside/below
# see a solid walled tower, never a floating rim; invisible from inside the bowl so it never blocks the chase camera.
func _build_outer_case(rim: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 72
	var r_top := rim.x + 0.18
	var r_bot := rim.x + 0.55
	var y_bot := -16.0
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		_add_quad(st, d0 * r_bot + Vector3.UP * y_bot, d1 * r_bot + Vector3.UP * y_bot,
			d1 * r_top + Vector3.UP * rim.y, d0 * r_top + Vector3.UP * rim.y, (d0 + d1).normalized())
	var view := MeshInstance3D.new()
	view.name = "OuterCase"
	view.mesh = st.commit()
	view.material_override = MindSurfaces.material_for("hall_ashlar_bank")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


# Twelve 3D riveted grey-brown iron buttress ribs (0.36 m proud, casting shadows) curving up the ashlar bank,
# with raised rivet rows and bolted iron foot shoes seated cleanly on the dry floor at every hour.
func _build_hour_ribs() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 12
	var proud := 0.36
	for hour in BELL_COUNT:
		var ang := TAU * hour / float(BELL_COUNT)
		var out := Vector3(-sin(ang), 0.0, cos(ang))
		var tan_v := Vector3(cos(ang), 0.0, sin(ang))
		# Bolted iron foot shoe resting on the dry dial floor at r=35.55..36.25
		var foot_c := out * (BANK_R - 0.12) + Vector3.UP * 0.16
		_add_box(st, foot_c, tan_v, out, Vector3(1.26, 0.28, 0.90))
		for sgn_x: float in [-0.46, 0.46]:
			for sgn_z: float in [-0.28, 0.28]:
				_add_box(st, foot_c + tan_v * sgn_x + out * sgn_z + Vector3.UP * 0.16, tan_v, out, Vector3(0.11, 0.08, 0.11))
		for j in steps:
			var t0 := PI * 0.5 * float(j) / float(steps)
			var t1 := PI * 0.5 * float(j + 1) / float(steps)
			var r0 := BANK_R + BANK_TURN_R * sin(t0)
			var y0 := BANK_TURN_R * (1.0 - cos(t0))
			var n0 := (-out * sin(t0) + Vector3.UP * cos(t0)).normalized()
			var r1 := BANK_R + BANK_TURN_R * sin(t1)
			var y1 := BANK_TURN_R * (1.0 - cos(t1))
			var n1 := (-out * sin(t1) + Vector3.UP * cos(t1)).normalized()
			var back0 := out * r0 + Vector3.UP * y0
			var back1 := out * r1 + Vector3.UP * y1
			var front0 := back0 + n0 * proud
			var front1 := back1 + n1 * proud
			var hw := RIB_HALF_W
			var f00 := front0 - tan_v * hw
			var f01 := front0 + tan_v * hw
			var f10 := front1 - tan_v * hw
			var f11 := front1 + tan_v * hw
			var b00 := back0 - tan_v * hw
			var b01 := back0 + tan_v * hw
			var b10 := back1 - tan_v * hw
			var b11 := back1 + tan_v * hw
			var n_front := (n0 + n1).normalized()
			# Front face (inward toward clock) + both side cheeks (throw & catch real shadows!)
			_add_quad(st, f00, f01, f11, f10, n_front)
			_add_quad(st, f00, f10, b10, b00, -tan_v)
			_add_quad(st, b01, b11, f11, f01, tan_v)
			# Pair of raised rivet heads on each segment near the front face edges
			var rm := (front0 + front1) * 0.5
			for sgn: float in [-0.30, 0.30]:
				_add_box(st, rm + tan_v * sgn + n_front * 0.03, tan_v, n_front, Vector3(0.08, 0.08, 0.06))
	var view := MeshInstance3D.new()
	view.name = "HourRibs"
	view.mesh = st.commit()
	view.material_override = MindSurfaces.material_for("hall_rib_iron")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(view)


# Riveted iron gallery around the top of the clock case (replaces floating dashed EdgeFascia B6_01).
func _build_gallery(rim: Vector2) -> void:
	var st_deck := SurfaceTool.new()
	st_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rail := SurfaceTool.new()
	st_rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 72
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		# Top deck (+Y UP, visible from above), underside soffit (-Y DOWN, visible from below), outer & inner edge beams.
		_add_quad(st_deck, d0 * GALLERY_OUT + Vector3.UP * rim.y, d1 * GALLERY_OUT + Vector3.UP * rim.y,
			d1 * GALLERY_IN + Vector3.UP * rim.y, d0 * GALLERY_IN + Vector3.UP * rim.y, Vector3.UP)
		_add_quad(st_deck, d0 * (GALLERY_IN - 0.12) + Vector3.UP * (rim.y - 0.45), d1 * (GALLERY_IN - 0.12) + Vector3.UP * (rim.y - 0.45),
			d1 * GALLERY_OUT + Vector3.UP * (rim.y - 0.45), d0 * GALLERY_OUT + Vector3.UP * (rim.y - 0.45), -Vector3.UP)
		_add_quad(st_deck, d0 * GALLERY_OUT + Vector3.UP * (rim.y - 0.45), d1 * GALLERY_OUT + Vector3.UP * (rim.y - 0.45),
			d1 * GALLERY_OUT + Vector3.UP * rim.y, d0 * GALLERY_OUT + Vector3.UP * rim.y, d0)
		_add_quad(st_deck, d0 * (GALLERY_IN - 0.12) + Vector3.UP * (rim.y - 0.35), d0 * (GALLERY_IN - 0.12) + Vector3.UP * rim.y,
			d1 * (GALLERY_IN - 0.12) + Vector3.UP * rim.y, d1 * (GALLERY_IN - 0.12) + Vector3.UP * (rim.y - 0.35), -d0)
		# Outer handrail (top & mid bars at 1.1 m and 0.55 m height; outer side ONLY!)
		for rh: float in [RAIL_H, RAIL_H * 0.5]:
			_add_bar(st_rail, d0 * (GALLERY_OUT - 0.10) + Vector3.UP * (rim.y + rh),
				d1 * (GALLERY_OUT - 0.10) + Vector3.UP * (rim.y + rh), 0.055)
		if i % 2 == 0:
			var sp := d0 * (GALLERY_OUT - 0.10)
			_add_bar(st_rail, sp + Vector3.UP * rim.y, sp + Vector3.UP * (rim.y + RAIL_H), 0.05)
	# 12 heavy brackets beneath gallery aligned directly with the 12 hour ribs (seated cleanly OUTSIDE the bank wall!).
	for hour in BELL_COUNT:
		var ang := TAU * hour / float(BELL_COUNT)
		var out := Vector3(-sin(ang), 0.0, cos(ang))
		var tan_v := Vector3(cos(ang), 0.0, sin(ang))
		_add_box(st_deck, out * 45.65 + Vector3.UP * (rim.y - 0.90), tan_v, out, Vector3(0.45, 1.55, 1.60))
	var deck_view := MeshInstance3D.new()
	deck_view.name = "GalleryDeck"
	deck_view.mesh = st_deck.commit()
	deck_view.material_override = MindSurfaces.material_for("mn_iron")
	add_child(deck_view)
	var rail_view := MeshInstance3D.new()
	rail_view.name = "GalleryRailing"
	rail_view.mesh = st_rail.commit()
	rail_view.material_override = MindSurfaces.material_for("mn_oiled_iron")
	rail_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rail_view)


func _build_underside_ribs(radius: float, rim: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hour in BELL_COUNT:
		var ang := TAU * hour / float(BELL_COUNT)
		var out := Vector3(-sin(ang), 0.0, cos(ang))
		var tan_v := Vector3(cos(ang), 0.0, sin(ang))
		_add_box(st, out * (rim.x + 0.55) + Vector3.UP * (rim.y - 6.0), tan_v, out, Vector3(0.65, 11.2, 1.4))
		# Diagonal tie rod anchoring back to rock collar
		_add_bar(st, out * (radius + 6.0) + Vector3.UP * (rim.y - 7.8), out * (rim.x + 1.2) + Vector3.UP * (rim.y - 1.2), 0.14)
	var view := MeshInstance3D.new()
	view.name = "UndersideRibs"
	view.mesh = st.commit()
	view.material_override = MindSurfaces.material_for("mn_oiled_iron")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	_ribs = null
	_rib_base_xfs.clear()


# Watertight broken pale limestone rock collar wrapping the outside of the clock case below the gallery.
func _build_rock_collar(rim: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 301222
	var segs := 36
	var r_vals := PackedFloat32Array()
	var y_vals := PackedFloat32Array()
	for i in segs:
		r_vals.append(48.5 + rng.randf_range(0.0, 5.5))
		y_vals.append(rim.y - rng.randf_range(3.0, 5.8))
	var y_bot := -16.0
	for i in segs:
		var j := (i + 1) % segs
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(j) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		_add_quad(st, d0 * r_vals[i] + Vector3.UP * (y_vals[i] - 1.2), d1 * r_vals[j] + Vector3.UP * (y_vals[j] - 1.2),
			d1 * (rim.x + 0.12) + Vector3.UP * y_vals[j], d0 * (rim.x + 0.12) + Vector3.UP * y_vals[i], Vector3.UP)
		_add_quad(st, d0 * r_vals[i] + Vector3.UP * y_bot, d1 * r_vals[j] + Vector3.UP * y_bot,
			d1 * r_vals[j] + Vector3.UP * (y_vals[j] - 1.2), d0 * r_vals[i] + Vector3.UP * (y_vals[i] - 1.2), (d0 + d1).normalized())
	var view := MeshInstance3D.new()
	view.name = "RockCollar"
	view.mesh = st.commit()
	view.material_override = MindSurfaces.material_for("hall_ashlar_bank")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


# Twelve separate hour bells (Bells/Bell_1..Bell_12) matching mind_bells.gd & READY.md exactly!
func _build_bells(rim: Vector2) -> void:
	var packed := load(BELL_GLB) as PackedScene if ResourceLoader.exists(BELL_GLB) else null
	var bells_root := Node3D.new()
	bells_root.name = "Bells"
	add_child(bells_root)
	var st_frame := SurfaceTool.new()
	st_frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hour in range(1, BELL_COUNT + 1):
		var turn := TAU * float(hour) / float(BELL_COUNT)
		var way := Vector3(-sin(turn), 0.0, cos(turn))
		var tan_v := Vector3(cos(turn), 0.0, sin(turn))
		var pos := way * BELL_OUT + Vector3.UP * BELL_UP
		# Riveted steel gallows arch supporting the yoke from the gallery deck
		for sgn: float in [-1.0, 1.0]:
			_add_bar(st_frame, pos - Vector3.UP * (BELL_UP - rim.y) + tan_v * (sgn * 1.15),
				pos + Vector3.UP * 0.72 + tan_v * (sgn * 1.15), 0.16)
		_add_bar(st_frame, pos + Vector3.UP * 0.72 - tan_v * 1.25, pos + Vector3.UP * 0.72 + tan_v * 1.25, 0.18)
		if packed != null:
			var bell := packed.instantiate() as Node3D
			bell.name = "Bell_%d" % hour
			bell.transform = Transform3D(Basis.looking_at(-way, Vector3.UP), pos)
			bells_root.add_child(bell)
			MindSurfaces.dress(bell)
	var frames := MeshInstance3D.new()
	frames.name = "BellFrames"
	frames.mesh = st_frame.commit()
	frames.material_override = MindSurfaces.material_for("mn_oiled_iron")
	frames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(frames)


# Warm dimmable enamel work lamps on every second rib (3 m above gallery, zero new shadow casters).
func _build_hall_lamps(rim: Vector2) -> void:
	var st_pole := SurfaceTool.new()
	st_pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_shade := SurfaceTool.new()
	st_shade.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bulb := SurfaceTool.new()
	st_bulb.begin(Mesh.PRIMITIVE_TRIANGLES)
	for hour in [2, 4, 6, 8, 10, 12]:
		var turn := TAU * float(hour) / float(BELL_COUNT)
		var way := Vector3(-sin(turn), 0.0, cos(turn))
		var tan_v := Vector3(cos(turn), 0.0, sin(turn))
		var base := way * (GALLERY_OUT - 0.18) + Vector3.UP * rim.y
		var top := base + Vector3.UP * 3.10
		var head := top - way * 2.15 - Vector3.UP * 0.30
		_add_bar(st_pole, base, top, 0.09)
		_add_bar(st_pole, top, head + Vector3.UP * 0.14, 0.07)
		_add_box(st_shade, head + Vector3.UP * 0.08, tan_v, way, Vector3(0.58, 0.14, 0.58))
		_add_box(st_bulb, head - Vector3.UP * 0.12, tan_v, way, Vector3(0.26, 0.24, 0.26))
	for spec in [["HallLampPoles", st_pole, "mn_oiled_iron"], ["HallLampShades", st_shade, "mn_enamel"], ["HallLampBulbs", st_bulb, "mn_lamp_lit"]]:
		var view := MeshInstance3D.new()
		view.name = spec[0]
		view.mesh = spec[1].commit()
		view.material_override = MindSurfaces.material_for(spec[2])
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)


# Small clock-keeper's iron door, coal box & short access stair on the gallery (between hours 6 and 7).
func _build_keeper_props(rim: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ang := TAU * 6.5 / 12.0
	var way := Vector3(-sin(ang), 0.0, cos(ang))
	var tan_v := Vector3(cos(ang), 0.0, sin(ang))
	var base := way * 45.6 + Vector3.UP * rim.y
	# Coal box + iron service locker
	_add_box(st, base + tan_v * 1.4 + Vector3.UP * 0.55, tan_v, way, Vector3(1.4, 1.1, 0.9))
	_add_box(st, base - tan_v * 1.2 + Vector3.UP * 1.15, tan_v, way, Vector3(1.1, 2.3, 0.8))
	for s_i in 4:
		_add_box(st, base + way * (0.9 + s_i * 0.35) + Vector3.UP * (0.25 * (s_i + 1)), tan_v, way, Vector3(1.1, 0.22, 0.36))
	var view := MeshInstance3D.new()
	view.name = "KeeperProps"
	view.mesh = st.commit()
	view.material_override = MindSurfaces.material_for("mn_iron")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(Vector2(p.x + p.z, p.y) * 0.4)
		st.add_vertex(p)


static func _add_box(st: SurfaceTool, center: Vector3, ax: Vector3, az: Vector3, size: Vector3) -> void:
	var ay := Vector3.UP
	var hx := ax * size.x * 0.5
	var hy := ay * size.y * 0.5
	var hz := az * size.z * 0.5
	var c000 := center - hx - hy - hz
	var c100 := center + hx - hy - hz
	var c110 := center + hx + hy - hz
	var c010 := center - hx + hy - hz
	var c001 := center - hx - hy + hz
	var c101 := center + hx - hy + hz
	var c111 := center + hx + hy + hz
	var c011 := center - hx + hy + hz
	_add_quad(st, c010, c110, c111, c011, ay)
	_add_quad(st, c001, c101, c100, c000, -ay)
	_add_quad(st, c001, c011, c111, c101, az)
	_add_quad(st, c100, c110, c010, c000, -az)
	_add_quad(st, c101, c111, c110, c100, ax)
	_add_quad(st, c000, c010, c011, c001, -ax)


static func _add_bar(st: SurfaceTool, a: Vector3, b: Vector3, thick: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var dir := d / l
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized() * thick * 0.5
	var up := dir.cross(side).normalized() * thick * 0.5
	for face in [
		[a - side + up, b - side + up, b + side + up, a + side + up, up.normalized()],
		[a + side - up, b + side - up, b - side - up, a - side - up, -up.normalized()],
		[a + side + up, b + side + up, b + side - up, a + side - up, side.normalized()],
		[a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized()],
	]:
		_add_quad(st, face[0], face[1], face[2], face[3], face[4])


func phase_visual_state() -> Dictionary:
	return {
		"phase": _phase,
		"staggered": _staggered,
		"pylon_lift": _pylon_lift,
		"rib_flare": _rib_flare,
	}


func _process(delta: float) -> void:
	if _module == null or not is_instance_valid(_module):
		return
	var phase_val := clampi(int(_module.phase), 1, 4) if _module.get("phase") != null else 1
	var warden = _module.get("warden")
	var stag: bool = is_instance_valid(warden) and warden.has_method("staggered") and bool(warden.staggered())
	if phase_val == 1 and not stag and _phase == 1 and not _staggered:
		return
	_phase = phase_val
	_staggered = stag
	var calm := MotionPrefs.reduced_motion
	if not calm:
		_clock += delta * (0.5 if stag else (1.0 + 0.35 * float(phase_val - 1)))
	var wave := 0.0 if calm else sin(_clock * TAU * 1.25)
	var lift_target := -0.55 if stag else (0.0 if phase_val == 1 else (1.4 if phase_val == 2 else 2.55))
	var cant_rad := 0.0 if phase_val == 1 else (0.09 if phase_val == 2 else 0.18)
	_pylon_lift = lift_target
	if _edge_posts != null and _edge_posts.multimesh != null:
		var mm := _edge_posts.multimesh
		for k in mini(mm.instance_count, _post_base_xfs.size()):
			var base_xf: Transform3D = _post_base_xfs[k]
			var pylon := k % 4 == 0
			var dy := lift_target if pylon else (lift_target * 0.35 if lift_target > 0.0 else 0.0)
			var xf := base_xf
			xf.origin.y += dy + (0.0 if calm or not pylon else 0.10 * wave)
			if cant_rad > 0.001 and pylon:
				var out_dir := Vector3(base_xf.origin.x, 0.0, base_xf.origin.z).normalized()
				var tangent := Vector3.UP.cross(out_dir).normalized()
				xf.basis = Basis(tangent, cant_rad) * base_xf.basis
			mm.set_instance_transform(k, xf)
	_rib_flare = -0.14 if stag else (0.0 if phase_val == 1 else (0.14 if phase_val == 2 else 0.28))
	if _ribs != null and _ribs.multimesh != null:
		var rmm := _ribs.multimesh
		for k in mini(rmm.instance_count, _rib_base_xfs.size()):
			var rbase: Transform3D = _rib_base_xfs[k]
			var rxf := rbase
			rxf.origin.y += _rib_flare * 2.0
			rmm.set_instance_transform(k, rxf)


# The floor is laid in metres, so its plates keep one size from the axle to the rim.
func _deck(radius: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in FLOOR_SIDES:
		for p in [Vector3.ZERO, Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / FLOOR_SIDES) * radius, Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 1) / FLOOR_SIDES) * radius]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	var view := MeshInstance3D.new()
	view.name = "DialFloor"
	view.mesh = st.commit()
	view.material_override = Face.floor_material()
	view.position.y = FLOOR_LIFT
	# The island below throws the shadow; a sheet this flat would only stripe itself.
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _wet_deck(island: MeshInstance3D) -> void:
	var mesh := island.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		if not mesh.surface_get_material(i) is StandardMaterial3D:
			continue
		var wet := mesh.surface_get_material(i).duplicate() as StandardMaterial3D
		wet.roughness = DECK_ROUGHNESS
		wet.metallic_specular = 0.75
		wet.albedo_color = Color("cfd4df")
		mesh.surface_set_material(i, wet)


func _inlays() -> void:
	var view := MeshInstance3D.new()
	view.name = "DeckInlays"
	view.mesh = Face.marks()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


static func _rim_skirt(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var original_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in vertices.size():
			var point := vertices[i]
			point.z += 0.45 * smoothstep(0.0, 0.35, -point.y)
			vertices[i] = point
		var normals := PackedVector3Array()
		normals.resize(vertices.size())
		for t in range(0, indices.size(), 3):
			var face := (vertices[indices[t + 1]] - vertices[indices[t]]).cross(vertices[indices[t + 2]] - vertices[indices[t]])
			if face.dot(original_normals[indices[t]]) < 0.0:
				face = -face
			for k in 3:
				normals[indices[t + k]] += face
		for i in normals.size():
			normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.000001 else original_normals[i]
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	return mesh


func _multi(label: String, mesh: Mesh, transforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var bounds := AABB()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		var placed: AABB = transforms[i] * mesh.get_aabb()
		bounds = placed if i == 0 else bounds.merge(placed)
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = mm
	view.custom_aabb = bounds
	view.set_meta("placements", transforms)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _apply_environment(terrain, root: Node) -> void:
	if terrain == null or terrain.environment == null:
		return
	var env: Environment = terrain.environment
	var sun: DirectionalLight3D
	for light in root.find_children("*", "DirectionalLight3D", true, false):
		if light.name != "SkyFill":
			sun = light
			break
	var look: Dictionary = WorldLook.ARENAS.mind
	if _sky_material == null:
		_sky_material = Palette.time_sky_material(_make_panorama())
		var graded := WorldLook.grade(look)
		for key in graded:
			_sky_material.set(key, graded[key])
	var sky := Sky.new()
	sky.sky_material = _sky_material
	var values := WorldLook.environment(look, GraphicsPreset.PRESETS[GraphicsPreset.current].air)
	values["sky"] = sky
	_env = env
	_values = values
	_lamps = WorldLook.lights(look, sun)
	_saved = GraphicsPreset.set_lighting(self, env, values, _lamps, "arena", look)


# The fight is over: its light goes down to `left` of itself. By `back` the sky is as bright as it was, and the room gets a
# paler share of that.
func show_rest(left: float, back: float, notch := 1.0) -> void:
	if _env == null or _rest_shown == Vector3(left, back, notch):
		return
	_rest_shown = Vector3(left, back, notch)
	if _full.is_empty():
		for key in DIMMED:
			_full[key] = _env.get(key)
	var share := lerpf(left, DAY_SHARE, back) * notch
	MindSurfaces.set_dim(self, share)
	var values := _values.duplicate()
	for key in DIMMED:
		values[key] = float(_full[key]) * share
	values["background_energy_multiplier"] = float(_full["background_energy_multiplier"]) * lerpf(left, 1.0, back) * notch
	var lamps := []
	for lamp in _lamps:
		var dimmed: Dictionary = lamp["values"].duplicate()
		dimmed["light_energy"] = float(dimmed["light_energy"]) * share
		if dimmed.has("light_color"):
			dimmed["light_color"] = (dimmed["light_color"] as Color).lerp(SKY_LIGHT, back * SKY_SHARE)
		lamps.append({"object": lamp["object"], "values": dimmed})
	GraphicsPreset.set_lighting(self, _env, values, lamps, "arena", {}, true)


# The stage's own distance goes on behind the fight: the sea of cloud, the pillars, and dead clock towers far out.
func take_distance(stage_root: Node3D, environment: Environment) -> void:
	_stage_root = weakref(stage_root)
	_distance = FarLand.lend(stage_root, self, DISTANCE_MAP, environment)


# The fight is won: all lights out there go down one notch. Asked again it does nothing: a fade that starts over never ends.
func lights_down() -> void:
	if is_instance_valid(_distance) and not _far_dark:
		_far_dark = true
		_distance.lights_down()


func restore_environment() -> void:
	GraphicsPreset.release_lighting(get_instance_id())
	_saved = {}


func release() -> void:
	if is_instance_valid(_distance):
		var stage := _stage_root.get_ref() as Node3D
		_distance.give_back(null if stage == null or _module.ctx.terrain.is_leaving(stage) else stage)
	_distance = null
	restore_environment()
	for row in _greybox:
		if is_instance_valid(row["view"]):
			if row.has("material_override"):
				row["view"].material_override = row["material_override"]
			else:
				row["view"].visible = row["visible"]
	_greybox.clear()


func _exit_tree() -> void:
	release()


static func _make_panorama() -> ImageTexture:
	if _panorama_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_panorama_task)
		_panorama_task = -1
	var image: Image = _panorama_out.get("image")
	_panorama_out = {}
	if image == null:
		image = _paint_panorama()
	return ImageTexture.create_from_image(image)


static func _paint_panorama() -> Image:
	var image := Image.create_empty(512, 256, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 301006
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var haze := Color("72829c")
	var high := Color("566682")
	var cream := Color("f2dec4")
	for y in 256:
		var elevation := (0.5 - float(y) / 255.0) * PI
		for x in 512:
			var angle := float(x) / 512.0 * TAU
			var color := haze.lerp(high, clampf(elevation * 2.2, 0.0, 1.0))
			if elevation < 0.0:
				color = haze.lerp(cream, clampf(-elevation * 9.0, 0.0, 1.0))
			elif elevation > 0.05:
				var direction := Vector3(cos(angle) * cos(elevation), sin(elevation), sin(angle) * cos(elevation))
				var cloud := noise.get_noise_3d(direction.x * 4.0, direction.y * 9.0, direction.z * 4.0)
				color = color.lerp(cream, smoothstep(0.3, 0.55, cloud) * smoothstep(0.05, 0.25, elevation) * 0.7)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return image
