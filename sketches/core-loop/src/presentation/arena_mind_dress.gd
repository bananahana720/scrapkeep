extends Node3D

const AppShell := preload("res://src/core/app_shell.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const Finishes := preload("res://src/presentation/highdraft_finishes.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const DIR := "res://assets/models/highdraft/"
const NODE_NAME := "MindArenaDress"
const PARTS := {
	"Island": ["island_large.glb", "IslandStone"],
	"Rim": ["island_rim.glb", "HardwareSkin"],
	"Rib": ["island_rib.glb", "HardwareSkin"],
	"Cloud": ["sky_cloud.glb", "CloudHull"],
	"Mesa": ["sky_mesa.glb", "MesaHull"],
	"Post": ["w3_deck_post.glb", "DeckPost"],
}
const FLOOR_LIFT := 0.02
const ISLAND_SINK := 0.4
const FLOOR_TILE := 6.4
const FLOOR_SIDES := 72
const SKY_RING := 460.0
const INLAY_LIFT := 0.035
const INLAY_WIDTH := 0.78
const INLAY_RINGS := [6.5, 13.5, 22.0, 30.0, 34.2]
const INLAY_THRESHOLD_RING := 33.1
const INLAY_SPOKES := 12
const INLAY_IRON := Color("272d30")
const INLAY_COPPER := Color("84603e")
const POST_COUNT := 32
const POST_OUT := 1.05
const DECK_ROUGHNESS := 0.46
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
var _sky_back := false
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


# Godot headless Dummy rasterizer mesh RIDs are not thread-safe; load on main thread when headless.
static func prepare() -> void:
	for key in PARTS:
		var path: String = dir.path_join(PARTS[key][0])
		if not AppShell.headless() and ResourceLoader.exists(path) \
				and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)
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
	for key in PARTS:
		var path: String = dir.path_join(PARTS[key][0])
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(path)
	_kit_ahead = {}


static func reset_for_tests() -> void:
	settle()
	dir = DIR
	_sky_material = null
	_boss_ceramic_cache.clear()


static func warm_kit() -> bool:
	for key in PARTS:
		var path: String = dir.path_join(PARTS[key][0])
		if _kit_ahead.has(path):
			continue
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		_kit_ahead[path] = _kit_part(key)
		return false
	return true


static func _take(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path)
	return load(path)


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
	dress._apply_environment(module.ctx.terrain, module.ctx.root)
	module.gloves.landed.connect(func(at: Vector3): FxLibrary.burst(module.pad, "slam_dust", at))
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
	if key == "Mesa":
		var aerial := Finishes.aerial_mesh(mesh)
		return _terraced_spire(aerial) if aerial != null else null
	return mesh


static func _rebuild_mesh(source: Mesh) -> ArrayMesh:
	if source == null or source.get_surface_count() == 0:
		return null
	var mesh := ArrayMesh.new()
	for surface in source.get_surface_count():
		var original := source.surface_get_material(surface) as BaseMaterial3D
		if original == null:
			return null
		var material := _slot_material(String(original.resource_name), original.albedo_texture)
		if material == null:
			return null
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if vertices.is_empty() or normals.size() != vertices.size() or indices.is_empty() or indices.size() % 3 != 0 \
			or source.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES \
			or (colors.size() != vertices.size() and material.albedo_texture == null):
			return null
		for index in indices:
			if index < 0 or index >= vertices.size():
				return null
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		mesh.surface_set_material(surface, material)
	return mesh


static func warm_materials() -> Array[StandardMaterial3D]:
	return [_slot_material("stone", null), _slot_material("steel", null), _slot_material("glass", null)]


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
	var fascia: Array[Transform3D] = []
	var count := 64
	var reach := rim.x - 0.2
	var pitch := TAU * reach / count
	for k in count:
		var angle := TAU * k / count
		var basis := Basis(Vector3.UP, PI * 0.5 - angle).scaled(Vector3(pitch / 4.0, 1.0, 1.0))
		fascia.append(Transform3D(basis, Vector3(cos(angle) * reach, rim.y, sin(angle) * reach)))
	_multi("EdgeFascia", meshes["Rim"], fascia)
	var ribs: Array[Transform3D] = []
	for k in 16:
		var angle := TAU * k / 16.0
		var basis := Basis(Vector3.UP, -angle).scaled(Vector3(1.65, 1.85, 1.65))
		ribs.append(Transform3D(basis, Vector3(cos(angle) * (radius - 6.0), -2.5, sin(angle) * (radius - 6.0))))
	_multi("UndersideRibs", meshes["Rib"], ribs)
	_ribs = get_node_or_null("UndersideRibs") as MultiMeshInstance3D
	_rib_base_xfs = ribs.duplicate()
	_wet_deck(island)
	_inlays(radius)
	var posts: Array[Transform3D] = []
	for k in POST_COUNT:
		var angle := TAU * (k + 0.5) / POST_COUNT
		var at := rim.x + POST_OUT
		var pylon := k % 4 == 0
		var scale_post := Vector3(1.18, 1.55, 1.18) if pylon else Vector3(0.95, 1.0, 0.95)
		posts.append(Transform3D(Basis(Vector3.UP, PI * 0.5 - angle).scaled(scale_post), Vector3(cos(angle) * at, rim.y - 0.55, sin(angle) * at)))
	_multi("EdgePosts", meshes["Post"], posts)
	_edge_posts = get_node_or_null("EdgePosts") as MultiMeshInstance3D
	_post_base_xfs = posts.duplicate()
	_sky_pieces(meshes)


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
			st.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
			st.set_uv(Vector2(p.x, p.z) / FLOOR_TILE)
			st.add_vertex(p)
	var view := MeshInstance3D.new()
	view.name = "DialFloor"
	view.mesh = st.commit()
	view.material_override = Finishes.deck_material()
	view.position.y = FLOOR_LIFT
	add_child(view)


func _wet_deck(island: MeshInstance3D) -> void:
	var mesh := island.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		var wet := (mesh.surface_get_material(i) as StandardMaterial3D).duplicate() as StandardMaterial3D
		wet.roughness = DECK_ROUGHNESS
		wet.metallic_specular = 0.75
		wet.albedo_color = Color("cfd4df")
		mesh.surface_set_material(i, wet)


func _inlays(radius: float) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var strip := func(a: Vector2, b: Vector2, colour: Color, width := INLAY_WIDTH) -> void:
		var side := (b - a).orthogonal().normalized() * width * 0.5
		var quad := [a - side, b - side, b + side, a - side, b + side, a + side]
		for p: Vector2 in quad:
			vertices.append(Vector3(p.x, INLAY_LIFT, p.y))
			normals.append(Vector3.UP)
			colors.append(colour)
	var all_rings: Array = INLAY_RINGS.duplicate()
	all_rings.append(INLAY_THRESHOLD_RING)
	for r: float in all_rings:
		var segments := int(ceil(TAU * r / 2.0))
		var col := INLAY_COPPER if r == INLAY_RINGS[-1] or r == INLAY_RINGS[2] else INLAY_IRON
		var width := INLAY_WIDTH * 1.15 if r == INLAY_RINGS[-1] or r == INLAY_THRESHOLD_RING else INLAY_WIDTH
		for k in segments:
			var a0 := TAU * k / segments
			var a1 := TAU * (k + 1) / segments
			strip.call(Vector2(cos(a0), sin(a0)) * r, Vector2(cos(a1), sin(a1)) * r, col, width)
	for k in INLAY_SPOKES:
		var angle := TAU * k / INLAY_SPOKES
		var dir := Vector2(cos(angle), sin(angle))
		var cardinal := k % 3 == 0
		var col := INLAY_COPPER if cardinal else INLAY_IRON
		strip.call(dir * INLAY_RINGS[0], dir * minf(INLAY_RINGS[-1], radius - 1.5), col, INLAY_WIDTH * (1.25 if cardinal else 0.85))
		if cardinal:
			var perp := dir.orthogonal()
			var base_pt := dir * INLAY_RINGS[3]
			strip.call(base_pt - perp * 1.9, dir * (INLAY_RINGS[3] + 1.8), INLAY_COPPER, INLAY_WIDTH * 0.85)
			strip.call(base_pt + perp * 1.9, dir * (INLAY_RINGS[3] + 1.8), INLAY_COPPER, INLAY_WIDTH * 0.85)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = "inlay"
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.34
	material.metallic = 0.58
	material.metallic_specular = 0.72
	preload("res://src/presentation/world23_chunk_craft.gd").enrich_standard_pbr(material, 0.36, 0.25)
	mesh.surface_set_material(0, material)
	var view := MeshInstance3D.new()
	view.name = "DeckInlays"
	view.mesh = mesh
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


func _sky_pieces(meshes: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7_310_006
	var clouds: Array[Transform3D] = []
	for k in 36:
		var angle := TAU * k / 36.0 + rng.randf_range(-0.05, 0.05)
		var reach := rng.randf_range(250.0, 560.0)
		var wide := rng.randf_range(1.6, 3.0)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(wide, 1.0, wide))
		clouds.append(Transform3D(basis, Vector3(cos(angle) * reach, minf(-64.0, -26.0 - global_position.y), sin(angle) * reach)))
	_multi("CloudDeck", meshes["Cloud"], clouds)
	var mesas: Array[Transform3D] = []
	for k in 7:
		var angle := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
		var reach := rng.randf_range(SKY_RING, SKY_RING + 80.0)
		var scale := rng.randf_range(2.0, 3.2)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale)
		var base := Vector3(cos(angle) * reach, -100.0, sin(angle) * reach)
		mesas.append(Transform3D(basis, base))
	_multi("DistantMesas", meshes["Mesa"], mesas)


static func _terraced_spire(mesa: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(mesa, 0, Transform3D.IDENTITY)
	var height := mesa.get_aabb().size.y
	# The shoulder ends at 29 of the model's 50 m. Sink each narrower tier into it.
	for tier in range(1, 4):
		var wide := pow(0.71, tier)
		var basis := Basis(Vector3.UP, tier * 0.45).scaled(Vector3(wide, 0.52, wide))
		var foot := Vector3.UP * height * (0.54 + 0.28 * (tier - 1))
		st.append_from(mesa, 0, Transform3D(basis, foot))
	st.set_material(mesa.surface_get_material(0))
	return st.commit()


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


# The fight is over: its light goes down to `left` of itself, then the sky's own comes up from there by `back`.
func show_rest(left: float, back: float) -> void:
	if _env == null:
		return
	if back <= 0.0:
		_light(left)
		return
	if not _sky_back:
		_sky_back = true
		restore_environment()
		_values = {}
		for lamp in _lamps:
			lamp["values"] = {"light_energy": lamp["object"].light_energy}
	if back >= 1.0:
		restore_environment()
		_env = null
	else:
		_light(lerpf(left, 1.0, back))


func _light(share: float) -> void:
	if _full.is_empty() or _full["back"] != _sky_back:
		_full = {"back": _sky_back}
		for key in DIMMED:
			_full[key] = _env.get(key)
	var values := _values.duplicate()
	for key in DIMMED:
		values[key] = float(_full[key]) * share
	var lamps := []
	for lamp in _lamps:
		var dimmed: Dictionary = lamp["values"].duplicate()
		dimmed["light_energy"] = float(dimmed["light_energy"]) * share
		lamps.append({"object": lamp["object"], "values": dimmed})
	GraphicsPreset.set_lighting(self, _env, values, lamps, "arena", {}, true)


func restore_environment() -> void:
	GraphicsPreset.release_lighting(get_instance_id())
	_saved = {}


func release() -> void:
	restore_environment()
	for row in _greybox:
		if is_instance_valid(row["view"]):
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
