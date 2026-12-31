extends RefCounted

const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const SetDressing := preload("res://src/presentation/set_dressing.gd")
const Augments := preload("res://src/movement/augments.gd")
const HighdraftMap := preload("res://src/world/map_highdraft.gd")
const HighdraftFx := preload("res://src/presentation/highdraft_fx.gd")
const SkyNet := preload("res://src/presentation/sky_net.gd")
const Secrets := preload("res://src/core/secrets.gd")
const IsleCrown := preload("res://src/presentation/isle_crown.gd")
const Skyline := preload("res://src/presentation/highdraft_skyline.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const Finishes := preload("res://src/presentation/highdraft_finishes.gd")
const Cloth := preload("res://src/presentation/highdraft_cloth.gd")
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const WorldThreeScenes := preload("res://src/presentation/world3_scenes.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")

const DIR := "res://assets/models/highdraft/"
const NODE_NAME := "HighdraftScenery"
const ISLAND_LIFT := 0.03
const STRIP_LIFT := 0.05
const RIM_DEPTH := 1.2
const NET_TILE := 4.0
const NET_MARGIN := 36.0
const NET_LIFT := 0.125
const CHUNK := 32.0
const EYE_HEIGHT := 16.6
const ANCHOR_REACH := 1.8
const SKY_RING := 460.0
const CLOUD_DECK_Y := -32.0
const CLOUD_DECK_SIZE := 1600.0
const PARK_DECK_DROP := 40.0
# How far the deepest gaps in the clouds lie under a net. The heads rise to where the net is stretched the most.
const CLOUD_UNDER_NET_M := 28.0
const LOOK := Finishes.LOOK

# The heavy files of a park's scenery, by its landmark. A park that is built ahead has them read in the background.
const HEAVY_BOTH := [
	"models/highdraft/wind_fleet.glb", "models/highdraft/wind_harp_a.glb", "models/highdraft/wind_harp_a_far.glb",
	"models/highdraft/wind_harp_b.glb", "models/highdraft/wind_harp_b_far.glb", "models/world_three/hd_bullwheel.glb",
	"models/world_three/hd_canvas_edge.glb", "models/world_three/hd_deck_edge.glb", "models/world_three/hd_mast.glb",
	"textures/highdraft_clouds.png", "textures/pbr/nb3_w3_braided_net_albedo.png", "textures/pbr/nb3_w3_braided_net_normal.png",
	"textures/pbr/nb3_w3_braided_net_roughness.png", "textures/pbr/nb3_w3_cloud_stone_roughness.png",
	"textures/pbr/nb3_w3_wind_ribbon_mask.png", "textures/pbr/w3_ash_planks_normal.png", "textures/pbr/w3_ash_planks_roughness.png",
]
const HEAVY := {
	"sky_island": HEAVY_BOTH + ["models/world_three/crown_meter_house.glb", "models/world_three/hd_bullwheel_lod1.glb",
		"models/world_three/hd_mast_lod1.glb"],
	"spire": HEAVY_BOTH + ["models/world_three/crown_meter_cabinet.glb", "models/world_three/hd_canvas_end.glb",
		"models/world_three/hd_warp_frame.glb", "models/world_three/secret_storm_shelter.glb",
		"models/world_three/secret_storm_shelter_door.glb", "models/world_three/secret_under_edge_ledge.glb",
		"models/world_three/secret_under_edge_rim_eye.glb", "models/world_three/w3_glove_bench.glb",
		"models/world_three/w3_lightning_hut.glb"],
}

static var dir := DIR
static var _sky: PanoramaSkyMaterial
static var _cloud: StandardMaterial3D
static var _cloud_image: Image
static var _cloud_task := -1
static var _warned := {}
static var _coloured := {}


static func reset_for_tests() -> void:
	if _cloud_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_cloud_task)
		_cloud_task = -1
	dir = DIR
	_sky = null
	_cloud = null
	_cloud_image = null
	_warned.clear()
	_coloured.clear()
	Finishes.reset_for_tests()


static func is_highdraft(map) -> bool:
	if map == null or map.get_script() == null:
		return false
	var path: String = (map.get_script() as Script).resource_path
	return path == "res://src/world/map_highdraft.gd" or path == "res://src/world/map_highdraft_crown.gd"


static func hook(ctx, connect_stage_entered := true) -> void:
	if connect_stage_entered:
		ctx.events.stage_entered.connect(_on_stage_entered.bind(ctx))
	_start_cloud()
	if "stages" in ctx and ctx.terrain != null and ctx.terrain.has_signal("stage_built"):
		ctx.terrain.stage_built.connect(_on_stage_built_weak.bind(weakref(ctx)))
		# This scenery is hooked while the last park before its world is played, so its first park can stand already.
		for row in ctx.stages.DEFS:
			if int(row.get("world", 0)) == 3 and ctx.terrain.is_built(int(row["stage"])):
				_on_stage_built(int(row["stage"]), ctx)


static func on_stage_entered(stage: int, retry: bool, ctx) -> void:
	_on_stage_entered(stage, retry, ctx)


static func _on_stage_built_weak(stage: int, ctx_ref: WeakRef) -> void:
	var ctx = ctx_ref.get_ref()
	if ctx != null:
		_on_stage_built(stage, ctx)


# A park that is built ahead gets its scenery ahead too, a step at a time, so nothing of it is left for the picture in
# which the ball comes in.
static func _on_stage_built(stage: int, ctx) -> void:
	var map = ctx.terrain.map_for(stage)
	if not ctx.terrain.built_threaded(stage) or not ParkSites.is_park(map) or _world(ctx, stage) != 3:
		return
	var root: Node3D = ctx.terrain.geometry_root(stage)
	if root.visible or root.get_node_or_null(NODE_NAME) != null:
		return
	var scenery := build_ahead(root, map, ctx.terrain.ground_callable(stage),
			ctx.flow.can_dress_ahead.bind(stage) if ctx.flow != null else Callable(), ctx.player)
	scenery.get_node("ParkBuild").dress_machines = _dress_machines.bind(scenery, weakref(ctx), stage)


static func _on_stage_entered(stage: int, _retry: bool, ctx) -> void:
	var terrain = ctx.terrain
	var map = terrain.map_for(stage)
	var park := ParkSites.is_park(map) and _world(ctx, stage) == 3
	if not is_highdraft(map) and not park:
		restore_environment(terrain)
		return
	var root: Node3D = terrain.geometry_root(stage)
	var ahead := root.get_node_or_null(NODE_NAME + "/ParkBuild") as ParkBuild
	if ahead != null and not ahead.is_queued_for_deletion():
		ahead.finish()
	if root.get_node_or_null(NODE_NAME) == null:
		var contraptions := _machines(ctx, stage)
		var ground: Callable = terrain.ground_callable(stage)
		if park:
			build_park(root, map, contraptions, ground, ctx.player)
		else:
			build(root, map, contraptions, ground, ctx.player)
	var dressed := root.get_node_or_null(NODE_NAME)
	var effects := dressed.get_node_or_null("WindEffects")
	if effects != null and not effects.beat_offset.is_valid():
		if ctx.player != null and ctx.events.has_signal("landed"):
			ctx.events.connect("landed", effects.on_landed.bind(ctx.player))
		if ctx.events.has_signal("world_fact"):
			ctx.events.connect("world_fact", effects.on_world_fact)
		effects.beat_offset = _beat_offset.bind(ctx)
		effects.bind_events(ctx.events)
	var live_contraptions := _machines(ctx, stage)
	if dressed != null and park:
		var rig := dressed.get_node_or_null("Presence") as Updater
		if rig != null:
			rig.reset_fronts(ctx.events)
		var sails := dressed.get_node_or_null("HighdraftCloth/DeckSails")
		if sails != null:
			sails.watch(ctx.events, ctx.run)
	if dressed != null and live_contraptions != null:
		var presence := dressed.get_node_or_null("Presence")
		if presence != null:
			_sync_contraptions(dressed, presence, live_contraptions)
	var live := dressed.get_node_or_null("WindEffects") if dressed != null else null
	if live != null and park:
		live.bind_events(ctx.events)
		live.on_stage_entered(landmark_kind(map), _retry)
	if park:
		restore_environment(terrain)
	else:
		apply_environment(terrain, root)


static func landmark_kind(map) -> String:
	if map == null or not ("park" in map):
		return ""
	return String((map.park as Dictionary).get("landmark", {}).get("kind", ""))


static func _beat_offset(ctx) -> float:
	var game = ctx.root if ctx != null else null
	var sound = game.audio() if game != null and game.has_method("audio") else null
	return float(sound.beat_offset_s()) if sound != null and sound.has_method("beat_offset_s") else INF


static func _world(ctx, stage: int) -> int:
	for row in ctx.stages.DEFS:
		if int(row["stage"]) == stage:
			return int(row.get("world", 0))
	return 0


static func apply_environment(terrain, root: Node3D) -> void:
	var env: Environment = terrain.environment
	if env == null:
		return
	var sun := _sun(root)
	var look: Dictionary = WorldLook.ROWS[3]
	var values := {"ambient_light_color": LOOK["ambient"], "fog_light_color": LOOK["fill"],
		"tonemap_exposure": look.exposure, "adjustment_saturation": look.saturation}
	if look.sky == "own":
		if _sky == null:
			_sky = sky_material()
		var sky := Sky.new()
		sky.sky_material = _sky
		values["sky"] = sky
	var lights := []
	var key_rotation: Vector3 = LOOK["key_rotation"]
	if sun != null:
		lights.append({"object": sun, "values": {"light_color": LOOK["key"], "shadow_enabled": true,
			"rotation": Vector3(deg_to_rad(key_rotation.x), deg_to_rad(key_rotation.y), 0.0)}})
		var fill := sun.get_parent().get_node_or_null("SkyFill") as DirectionalLight3D
		if fill != null:
			lights.append({"object": fill, "values": {"light_color": LOOK["fill"],
				"rotation": Vector3(deg_to_rad(-40.0), deg_to_rad(key_rotation.y + 180.0), 0.0)}})
	GraphicsPreset.set_lighting(root, env, values, lights, "highdraft")


static func restore_environment(terrain) -> void:
	var env: Environment = terrain.environment
	if env != null:
		GraphicsPreset.clear_lighting(env, "highdraft")


static func _sun(root: Node3D) -> DirectionalLight3D:
	var holder := root.get_parent()
	if holder == null:
		return null
	for light in holder.find_children("*", "DirectionalLight3D", false, false):
		if light.name != "SkyFill":
			return light
	return null


static func sky_material() -> PanoramaSkyMaterial:
	var image := Image.create_empty(512, 256, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 301006
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var haze := Color("798c9e")
	var high := Color("a9b6c0")
	var cream := Color("ece7da")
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
	var material := PanoramaSkyMaterial.new()
	material.panorama = ImageTexture.create_from_image(image)
	return material


static func build(stage_root: Node3D, map, contraptions = null, ground := Callable(), player = null) -> Node3D:
	var scenery := Node3D.new()
	scenery.name = NODE_NAME
	stage_root.add_child(scenery)
	var state := Updater.new()
	state.name = "Presence"
	state.player = player
	scenery.add_child(state)
	_islands(scenery, map, ground)
	_bridges_and_ramps(scenery, map)
	if contraptions != null:
		_barges(contraptions)
		_thermals(scenery, state, map, contraptions)
	_net_deck(scenery, map)
	_anchors(scenery, state, stage_root, map, ground)
	_props(scenery, map)
	_offshore(_sky_pieces(scenery))
	_archipelago(scenery, state, map)
	_relief(scenery, stage_root, map)
	state.fx = HighdraftFx.install(scenery, state, map)
	Finishes.bind_fx_textures(state.fx)
	if contraptions != null:
		state.attach_contraptions(contraptions, _on_contraption_built.bind(scenery, state, contraptions))
	return scenery


static func build_park(stage_root: Node3D, map, contraptions = null, ground := Callable(), player = null) -> Node3D:
	for step: Callable in _begin_park(stage_root, map, contraptions, ground, player):
		step.call()
	return stage_root.get_node(NODE_NAME)


# Starts a park's scenery under `stage_root`, a piece in a picture, in the pictures in which `may_go` says yes.
static func build_ahead(stage_root: Node3D, map, ground: Callable, may_go := Callable(), player = null) -> Node3D:
	var works := ParkBuild.new()
	works.name = "ParkBuild"
	works.fetch(HEAVY.get(landmark_kind(map), []))
	works.steps = _begin_park(stage_root, map, null, ground, player)
	works.may_go = may_go
	var scenery: Node3D = stage_root.get_node(NODE_NAME)
	scenery.add_child(works)
	return scenery


# Puts the bare scenery under `stage_root` and hands out its pieces, in the order they are put up.
static func _begin_park(stage_root: Node3D, map, contraptions, ground: Callable, player) -> Array[Callable]:
	var scenery := Node3D.new()
	scenery.name = NODE_NAME
	stage_root.add_child(scenery)
	var state := Updater.new()
	state.name = "Presence"
	state.player = player
	scenery.add_child(state)
	var steps: Array[Callable] = []
	if contraptions != null:
		steps.append(_barges.bind(contraptions))
		steps.append(_thermals.bind(scenery, state, map, contraptions))
	steps.append(_park_sky.bind(scenery, state, map, ground))
	steps.append_array(_valley(scenery, state, map, ground))
	if "park" in map:
		steps.append_array(Cloth.pieces(scenery, map, ground))
	steps.append(_park_effects.bind(scenery, state, map))
	if contraptions != null:
		steps.append(state.attach_contraptions.bind(contraptions, _on_contraption_built.bind(scenery, state, contraptions)))
	return steps


# Puts up a park's pieces ahead, one in a picture and only when it may, once their files are in.
class ParkBuild extends Node:
	var _asked := {}
	var _held: Array[Resource] = []
	var steps: Array[Callable] = []
	var may_go := Callable()
	# Dresses the park's machines. False while they are not in yet: then the entry dresses them.
	var dress_machines := func() -> bool: return true

	func _process(_delta: float) -> void:
		if (may_go.is_valid() and not may_go.call()) or BuildBudget.priority_active() or not BuildBudget.has_room():
			return
		for path: String in _asked.keys():
			if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
			_held.append(BackgroundLoads.take_claimed(_asked, path))
		var from := Time.get_ticks_usec()
		if steps.is_empty():
			if dress_machines.call():
				finish()
		else:
			(steps.pop_front() as Callable).call()
		BuildBudget.record(Time.get_ticks_usec() - from)

	func fetch(files: Array) -> void:
		for file: String in files:
			BackgroundLoads.claim(_asked, "res://assets/" + file)

	func _exit_tree() -> void:
		BackgroundLoads.drop_claims(_asked)

	func finish() -> void:
		for path: String in _asked.keys():
			_held.append(BackgroundLoads.take_claimed(_asked, path))
		while not steps.is_empty():
			(steps.pop_front() as Callable).call()
		queue_free()
		set_process(false)


static func _machines(ctx, stage: int) -> Node:
	var world = ctx.root.get("world") if ctx.root != null else null
	return world.contraptions.get(stage) if world != null and "contraptions" in world else null


static func _dress_machines(scenery: Node3D, ctx_ref: WeakRef, stage: int) -> bool:
	var ctx = ctx_ref.get_ref()
	var machines := _machines(ctx, stage) if ctx != null else null
	if machines != null:
		_sync_contraptions(scenery, scenery.get_node("Presence"), machines)
	return machines != null


static func _park_sky(scenery: Node3D, state: Updater, map, ground: Callable) -> void:
	var rect: Rect2 = map.play_rect
	var net_y: float = map.sky_below() if map.has_method("sky_below") else -INF
	if net_y > -INF:
		state.sky = _sky_pieces(scenery, net_y - CLOUD_UNDER_NET_M - CLOUD_DECK_Y, false)
		state.net = SkyNet.build(scenery, rect, net_y, ground)
		return
	var low := INF
	for i in 17:
		for j in 17:
			low = minf(low, _height(ground, map, rect.position.x + rect.size.x * i / 16.0, rect.position.y + rect.size.y * j / 16.0))
	state.sky = _sky_pieces(scenery, minf(0.0, low - PARK_DECK_DROP - CLOUD_DECK_Y))


static func _park_effects(scenery: Node3D, state: Updater, map) -> void:
	state.fx = HighdraftFx.install(scenery, state, map)
	Finishes.bind_fx_textures(state.fx)


static func _scene(file: String) -> Node:
	var packed: PackedScene = load(dir + file) as PackedScene if ResourceLoader.exists(dir + file) else null
	if packed == null:
		if not _warned.has(dir + file):
			_warned[dir + file] = true
			push_warning("highdraft_scenery: %s missing, its piece stays on the greybox" % file)
		return null
	var scene := packed.instantiate()
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if view.mesh != null:
			for i in view.mesh.get_surface_count():
				var source := view.mesh.surface_get_material(i)
				var drawn := Finishes.for_piece(file, _vertex_coloured(source))
				if drawn != source:
					view.set_surface_override_material(i, drawn)
			if file in Finishes.DISTANT:
				var coloured := view.mesh.duplicate() as Mesh
				for i in coloured.get_surface_count():
					coloured.surface_set_material(i, view.get_active_material(i))
				view.mesh = Finishes.aerial_mesh(coloured)
	return scene


static func _vertex_coloured(source: Material) -> Material:
	if not (source is BaseMaterial3D):
		return source
	var base := source as BaseMaterial3D
	if base.vertex_color_use_as_albedo:
		return source
	# Keyed by the paint itself: held here, it is the same one when the park is built again.
	if not _coloured.has(base):
		var copy := base.duplicate() as BaseMaterial3D
		copy.vertex_color_use_as_albedo = true
		_coloured[base] = copy
	return _coloured[base]


static func _loop(scene: Node, choices: Array[String]) -> void:
	for player: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for clip in choices:
			if player.has_animation(clip):
				if player.get_animation(clip).loop_mode != Animation.LOOP_LINEAR:
					var library_name := player.find_animation_library(player.get_animation(clip))
					var library := player.get_animation_library(library_name).duplicate(true) as AnimationLibrary
					var key := clip.get_slice("/", clip.get_slice_count("/") - 1)
					library.get_animation(key).loop_mode = Animation.LOOP_LINEAR
					player.remove_animation_library(library_name)
					player.add_animation_library(library_name, library)
				player.play(clip)
				return


static func _mesh(file: String, node_name := "*") -> Mesh:
	var scene := _scene(file)
	if scene == null:
		return null
	var found: Mesh = null
	for view: MeshInstance3D in scene.find_children(node_name, "MeshInstance3D", true, false):
		if view.mesh != null:
			found = view.mesh.duplicate() as Mesh
			for i in found.get_surface_count():
				found.surface_set_material(i, view.get_active_material(i))
			break
	scene.free()
	return found


static func _height(ground: Callable, map, x: float, z: float) -> float:
	if ground.is_valid():
		return (ground.call(x, z, 0.0) as Vector3).y
	return float(map.sample(x, z)[0])


static func _multi(parent: Node3D, label: String, mesh: Mesh, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	if mesh == null or transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var bounds := AABB()
	var local := mesh.get_aabb()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		var placed: AABB = transforms[i] * local
		bounds = placed if i == 0 else bounds.merge(placed)
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.custom_aabb = bounds
	node.set_meta("placements", transforms)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	GraphicsPreset.register_scenery(node)
	return node


static func _islands(parent: Node3D, map, ground: Callable) -> void:
	var isles: Dictionary = map.islands()
	for id in isles:
		var isle: Dictionary = isles[id]
		var radius: float = isle["radius"]
		var file := "island_large.glb" if radius >= 20.0 else ("island_medium.glb" if radius >= 15.0 else "island_small.glb")
		var skin := _island_mesh(file, isle, map, ground)
		if skin == null:
			continue
		var view := MeshInstance3D.new()
		view.name = "IslandSkin_%s" % id
		view.mesh = skin
		parent.add_child(view)
		GraphicsPreset.register_scenery(view)


static func _island_mesh(file: String, isle: Dictionary, map, ground: Callable) -> ArrayMesh:
	var source := _mesh(file, "IslandStone")
	if source == null or source.get_surface_count() == 0:
		return _reject_island(file)
	var arrays := source.surface_get_arrays(0)
	var material := source.surface_get_material(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var original_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if material == null or vertices.is_empty() or colors.size() != vertices.size() or original_normals.size() != vertices.size() \
			or indices.is_empty() or indices.size() % 3 != 0 or source.get_aabb().size.x <= 0.0:
		return _reject_island(file)
	for index in indices:
		if index < 0 or index >= vertices.size():
			return _reject_island(file)
	var centre: Vector2 = isle["at"]
	var radius: float = isle["radius"]
	var top: float = isle["top"]
	var scale := radius / (source.get_aabb().size.x * 0.5)
	var remap := {}
	var out_vertices := PackedVector3Array()
	var out_uvs := PackedVector2Array()
	var out_colors := PackedColorArray()
	var out_normals := PackedVector3Array()
	var out_indices := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var keep := true
		var centroid := Vector3.ZERO
		for k in 3:
			var v := vertices[indices[t + k]]
			centroid += v / 3.0
			if v.y < -1.3 or (v.y < -0.02 and Vector2(v.x, v.z).length() * scale < radius - 1.5):
				keep = false
		if not keep:
			continue
		var normal := (vertices[indices[t + 1]] - vertices[indices[t]]).cross(vertices[indices[t + 2]] - vertices[indices[t]])
		if centroid.y < -0.05 and normal.normalized().y < -0.5:
			continue
		for k in 3:
			var index := indices[t + k]
			if not remap.has(index):
				remap[index] = out_vertices.size()
				out_vertices.append(_fit(vertices[index], centre, radius, top, scale, map, ground))
				out_uvs.append(uvs[index] if index < uvs.size() else Vector2.ZERO)
				out_colors.append(_stone(colors[index], vertices[index].y))
				out_normals.append(original_normals[index])
			out_indices.append(remap[index])
	if out_indices.is_empty():
		return null
	var normals := PackedVector3Array()
	normals.resize(out_vertices.size())
	for t in range(0, out_indices.size(), 3):
		var face := (out_vertices[out_indices[t + 1]] - out_vertices[out_indices[t]]).cross(out_vertices[out_indices[t + 2]] - out_vertices[out_indices[t]])
		if face.dot(out_normals[out_indices[t]]) < 0.0:
			face = -face
		for k in 3:
			normals[out_indices[t + k]] += face
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.000001 else Vector3.UP
	var built := []
	built.resize(Mesh.ARRAY_MAX)
	built[Mesh.ARRAY_VERTEX] = out_vertices
	built[Mesh.ARRAY_NORMAL] = normals
	built[Mesh.ARRAY_TEX_UV] = out_uvs
	built[Mesh.ARRAY_COLOR] = out_colors
	built[Mesh.ARRAY_INDEX] = out_indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built)
	mesh.surface_set_material(0, Finishes.island_material())
	return mesh


static func _stone(authored: Color, local_y: float) -> Color:
	var band: Color = LOOK["stone"] if local_y > -0.02 else LOOK["fascia"]
	return authored.lerp(band.srgb_to_linear(), 0.55 if local_y > -0.02 else 0.7)


static func _reject_island(file: String) -> ArrayMesh:
	if not _warned.has(dir + file):
		_warned[dir + file] = true
		push_warning("highdraft_scenery: %s malformed; keeping greybox island" % file)
	return null


static func _fit(v: Vector3, centre: Vector2, radius: float, top: float, scale: float, map, ground: Callable) -> Vector3:
	var flat := Vector2(v.x, v.z) * scale
	if v.y > -0.02:
		var spot := centre + flat
		return Vector3(spot.x, minf(top, _height(ground, map, spot.x, spot.y)) + ISLAND_LIFT, spot.y)
	var dir := flat.normalized() if flat.length() > 0.001 else Vector2.RIGHT
	# Stretch the three courses of the stone facing all the way to the net.
	# A bridge can cover part of the skirt, so sample the actual surface too.
	var edge := clampf(-v.y / RIM_DEPTH, 0.0, 1.0)
	var place := centre + dir * (radius + edge * HighdraftMap.SKIRT)
	var target := lerpf(top, map.net_deck_height(), smoothstep(0.0, 1.0, edge))
	return Vector3(place.x, minf(target, _height(ground, map, place.x, place.y)) + ISLAND_LIFT, place.y)


static func _bridges_and_ramps(parent: Node3D, map) -> void:
	var isles: Dictionary = map.islands()
	var bays: Array[Transform3D] = []
	for pair in map.bridges():
		var a: Dictionary = isles[pair[0]]
		var b: Dictionary = isles[pair[1]]
		var way: Vector2 = ((b["at"] as Vector2) - (a["at"] as Vector2)).normalized()
		var from: Vector2 = (a["at"] as Vector2) + way * float(a["radius"])
		var to: Vector2 = (b["at"] as Vector2) - way * float(b["radius"])
		_strip(bays, from, to, float(a["top"]), float(b["top"]))
	_multi(parent, "BridgeSkins", _mesh("bridge_skin.glb", "HardwareSkin"), bays)
	var slopes: Array[Transform3D] = []
	for ramp in map.ramps():
		var line: Dictionary = map.ramp_line(ramp)
		_strip(slopes, line["foot"], line["rim"], HighdraftMap.NET_H, float(line["top"]))
	_multi(parent, "ReturnRampSkins", _mesh("return_ramp_skin.glb", "HardwareSkin"), slopes)


static func _strip(into: Array[Transform3D], from: Vector2, to: Vector2, from_y: float, to_y: float) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var way := (to - from) / length
	var count := maxi(1, roundi(length / 4.0))
	var slope := (to_y - from_y) / length
	var z_axis := Vector3(way.x, slope, way.y).normalized()
	var x_axis := Vector3(way.y, 0.0, -way.x)
	var y_axis := z_axis.cross(x_axis)
	var stretch := length / count / 4.0 * 1.04
	for k in count:
		var t := (k + 0.5) / count
		var at := from.lerp(to, t)
		var basis := Basis(x_axis, y_axis, z_axis * stretch)
		into.append(Transform3D(basis, Vector3(at.x, lerpf(from_y, to_y, t), at.y) + y_axis * STRIP_LIFT))


static func _barges(contraptions: Node) -> void:
	var bare: Array = contraptions.barges.filter(func(barge: Dictionary) -> bool: return not barge["deck"].has_node("HighdraftWeatherSail"))
	if bare.is_empty():
		return
	var hull := _mesh("ferry_cradle.glb", "Cradle")
	for barge in bare:
		_dress_barge(barge, hull)


static func _dress_barge(barge: Dictionary, hull: Mesh) -> void:
	var deck: MeshInstance3D = barge["deck"]
	if deck.get_node_or_null("HighdraftWeatherSail") != null:
		return
	if hull != null and not deck.has_node("FerryCradle"):
		var cradle := MeshInstance3D.new()
		cradle.name = "FerryCradle"
		cradle.mesh = hull
		cradle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deck.add_child(cradle)
	for marker in [
		{"name": "HighdraftWeatherSail", "at": Vector3(5.5, 1.0, -5.5), "scale": 1.0},
		{"name": "HighdraftPennant", "at": Vector3(-5.5, 1.0, 5.5), "scale": 0.5},
	]:
		var sail := _scene("prop_sail.glb")
		if sail != null:
			sail.name = marker.name
			sail.position = marker.at
			sail.scale = Vector3.ONE * marker.scale
			deck.add_child(sail)
			_loop(sail, ["wind", "wind_loop"])


static func _thermals(parent: Node3D, state: Node, _map, contraptions: Node) -> void:
	for thermal in contraptions.thermals:
		_attach_thermal(parent, state, contraptions, thermal)


static func _attach_thermal(parent: Node3D, state: Node, contraptions: Node, thermal: Dictionary) -> Dictionary:
	var spec: Dictionary = thermal["spec"]
	if parent.get_node_or_null("Vent_%s" % spec["id"]) != null:
		return {}
	var base: Vector3 = thermal["base"]
	var vent := _scene("thermal_vent.glb")
	var air := _scene("thermal_air.glb")
	if vent == null or air == null:
		if vent != null:
			vent.free()
		if air != null:
			air.free()
		return {}
	_hide_thermal_greybox(contraptions, base, float(spec["height"]))
	vent.name = "Vent_%s" % spec["id"]
	vent.position = base
	parent.add_child(vent)
	air.name = "Air_%s" % spec["id"]
	air.position = base
	air.scale = Vector3(1.0, float(spec["height"]) / 40.0, 1.0)
	parent.add_child(air)
	_loop(air, ["rise", "rise_loop"])
	var vent_player := vent.find_children("*", "AnimationPlayer", true, false)
	var row := {"base": base, "radius": float(spec["radius"]), "height": float(spec["height"]),
		"air": thermal["air"], "air_view": air,
		"player": vent_player[0] if not vent_player.is_empty() else null, "state": ""}
	state.thermals.append(row)
	return row


static func _on_contraption_built(kind: String, item: Dictionary, scenery: Node3D, state: Node, contraptions: Node) -> void:
	if not is_instance_valid(scenery) or not is_instance_valid(state) or not is_instance_valid(contraptions):
		return
	if kind == "barge":
		_dress_barge(item, _mesh("ferry_cradle.glb", "Cradle"))
	elif kind == "thermal":
		var row := _attach_thermal(scenery, state, contraptions, item)
		if not row.is_empty():
			if state.fx != null and state.fx.has_method("attach_thermal"):
				state.fx.attach_thermal(row)
				Finishes.bind_fx_textures(state.fx)
			_rebuild_kite_rings(state)


static func _sync_contraptions(scenery: Node3D, state: Node, contraptions: Node) -> void:
	_barges(contraptions)
	var added := false
	for thermal in contraptions.thermals:
		var row := _attach_thermal(scenery, state, contraptions, thermal)
		if not row.is_empty():
			added = true
			if state.fx != null and state.fx.has_method("attach_thermal"):
				state.fx.attach_thermal(row)
	if added:
		Finishes.bind_fx_textures(state.fx)
		_rebuild_kite_rings(state)
	state.attach_contraptions(contraptions, _on_contraption_built.bind(scenery, state, contraptions))


static func _rebuild_kite_rings(state: Node) -> void:
	if not is_instance_valid(state.valley_root):
		return
	var valley: Node3D = state.valley_root
	var old: Node = valley.get_node_or_null("KiteRings")
	if old != null:
		valley.remove_child(old)
		old.free()
	state.rings.clear()
	_kite_rings(valley, state)


static func _hide_thermal_greybox(contraptions: Node, base: Vector3, height: float) -> void:
	for child in contraptions.get_children():
		if child is MeshInstance3D and (child.mesh is CylinderMesh or child.mesh is ArrayMesh):
			var near_column: bool = (child.position - (base + Vector3.UP * height * 0.5)).length() < 0.05
			var near_grate: bool = (child.position - (base + Vector3.UP * 0.1)).length() < 0.05
			if near_column or near_grate:
				child.visible = false


static func _relief(scenery: Node3D, stage_root: Node3D, map) -> void:
	var body := stage_root.get_node_or_null("Ground")
	if body == null:
		return
	var views := body.find_children("*", "MeshInstance3D", true, false)
	if views.is_empty() or (views[0] as MeshInstance3D).mesh == null:
		return
	var grid: MeshInstance3D = views[0]
	var arrays := grid.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_INDEX] == null:
		GraphicsPreset.set_ground_material(grid, _catch_material())
		return
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var rect: Rect2 = map.play_rect
	var deck: float = HighdraftMap.NET_H + 0.05
	var kept := PackedInt32Array()
	kept.resize(indices.size())
	var count := 0
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		if a.y > deck or b.y > deck or c.y > deck or rect.has_point(Vector2(a.x + b.x + c.x, a.z + b.z + c.z) / 3.0):
			kept[count] = indices[t]
			kept[count + 1] = indices[t + 1]
			kept[count + 2] = indices[t + 2]
			count += 3
	kept.resize(count)
	arrays[Mesh.ARRAY_INDEX] = kept
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var relief := MeshInstance3D.new()
	relief.name = "IslandRelief"
	relief.mesh = mesh
	scenery.add_child(relief)
	grid.name = "GridFloor"
	grid.visible = false
	GraphicsPreset.set_ground_material(relief, _catch_material())


static func _catch_material() -> ShaderMaterial:
	return Finishes.catch_floor_material(HighdraftMap.NET_H, 4.0)


static func _net_deck(parent: Node3D, map) -> void:
	var tile := _mesh("net_tile.glb", "Weave")
	if tile == null:
		return
	var isles: Dictionary = map.islands()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for id in isles:
		var at: Vector2 = isles[id]["at"]
		var extent: float = float(isles[id]["radius"]) + HighdraftMap.SKIRT
		low = Vector2(minf(low.x, at.x - extent), minf(low.y, at.y - extent))
		high = Vector2(maxf(high.x, at.x + extent), maxf(high.y, at.y + extent))
	var rect := Rect2(low, high - low).grow(NET_MARGIN).intersection(map.play_rect)
	var chunks := {}
	var x0 := floorf(rect.position.x / NET_TILE) * NET_TILE
	var z0 := floorf(rect.position.y / NET_TILE) * NET_TILE
	var net_h: float = HighdraftMap.NET_H
	var x := x0
	while x < rect.end.x:
		var z := z0
		while z < rect.end.y:
			var c := Vector2(x + NET_TILE * 0.5, z + NET_TILE * 0.5)
			var open := true
			for probe in [Vector2.ZERO, Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
				if float(map.sample(c.x + probe.x, c.y + probe.y)[0]) > net_h + 0.05:
					open = false
					break
			if open:
				var key := Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))
				if not chunks.has(key):
					var list: Array[Transform3D] = []
					chunks[key] = list
				(chunks[key] as Array[Transform3D]).append(Transform3D(Basis.IDENTITY, Vector3(c.x, net_h + NET_LIFT, c.y)))
			z += NET_TILE
		x += NET_TILE
	var deck := Node3D.new()
	deck.name = "NetDeck"
	parent.add_child(deck)
	for key in chunks:
		_multi(deck, "Tiles_%d_%d" % [key.x, key.y], tile, chunks[key])
	var edge := _mesh("net_edge.glb", "Hardware")
	var edges: Array[Transform3D] = []
	var span := Rect2(Vector2(x0, z0), Vector2(ceilf((rect.end.x - x0) / NET_TILE) * NET_TILE, ceilf((rect.end.y - z0) / NET_TILE) * NET_TILE))
	IndustrialKit.new().net_bollards(deck, span, net_h + NET_LIFT)
	var steps_x := roundi(span.size.x / NET_TILE)
	var steps_z := roundi(span.size.y / NET_TILE)
	for i in steps_x:
		var px := span.position.x + NET_TILE * (i + 0.5)
		edges.append(Transform3D(Basis.IDENTITY, Vector3(px, net_h + NET_LIFT, span.position.y)))
		edges.append(Transform3D(Basis(Vector3.UP, PI), Vector3(px, net_h + NET_LIFT, span.end.y)))
	for i in steps_z:
		var pz := span.position.y + NET_TILE * (i + 0.5)
		edges.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(span.position.x, net_h + NET_LIFT, pz)))
		edges.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(span.end.x, net_h + NET_LIFT, pz)))
	var kept: Array[Transform3D] = []
	for placement in edges:
		if float(map.sample(placement.origin.x, placement.origin.z)[0]) <= net_h + 0.05:
			kept.append(placement)
	var padded := _multi(deck, "NetEdges", edge, kept)
	if padded != null:
		padded.material_override = Palette.nosing_material()
	var shoes: Array[Transform3D] = []
	for corner in [span.position, Vector2(span.end.x, span.position.y), Vector2(span.position.x, span.end.y), span.end]:
		shoes.append(Transform3D(Basis.IDENTITY, Vector3(corner.x, net_h, corner.y)))
	_multi(deck, "NetShoes", _mesh("net_shoe.glb", "Hardware"), shoes)


static func _anchors(parent: Node3D, state: Node, stage_root: Node3D, map, ground: Callable) -> void:
	var posts: Array = map.posts()
	for post in posts:
		var at: Vector2 = post["at"]
		var height: float = post["height"]
		var foot := Vector3(at.x, _height(ground, map, at.x, at.y) - 0.5, at.y)
		var mast := _scene("anchor_mast.glb")
		var eye := _scene("anchor_eye.glb")
		if mast == null or eye == null:
			if mast != null:
				mast.free()
			if eye != null:
				eye.free()
			continue
		_hide_post_greybox(stage_root, foot, height)
		mast.name = "AnchorMast_%d" % state.anchors.size()
		mast.position = foot
		parent.add_child(mast)
		eye.name = "AnchorEye_%d" % state.anchors.size()
		eye.position = foot + Vector3.UP * (height + 0.6)
		parent.add_child(eye)
		var collars: Array = []
		for socket in ["collar_lb", "collar_lt", "collar_rb", "collar_rt"]:
			var anchor_point := eye.find_child(socket, true, false) as Node3D
			var collar := _scene("anchor_collar.glb")
			if anchor_point == null or collar == null:
				if collar != null:
					collar.free()
				continue
			collar.position = anchor_point.position
			collar.rotation.z = atan2(anchor_point.position.y, anchor_point.position.x) - PI * 0.25
			eye.add_child(collar)
			var players := collar.find_children("*", "AnimationPlayer", true, false)
			if not players.is_empty():
				collars.append(players[0])
		var eye_players := eye.find_children("*", "AnimationPlayer", true, false)
		state.anchors.append({"eye": eye, "foot": foot, "height": height, "collars": collars,
			"player": eye_players[0] if not eye_players.is_empty() else null, "state": ""})


static func _hide_post_greybox(stage_root: Node3D, foot: Vector3, height: float) -> void:
	var shaft_at := foot + Vector3.UP * height * 0.5
	var cap_at := foot + Vector3.UP * (height + 0.6)
	for child in stage_root.get_children():
		if child is StaticBody3D and ((child as Node3D).position - shaft_at).length() < 0.05:
			for part in child.get_children():
				if part is MeshInstance3D:
					part.visible = false
		elif child is MeshInstance3D and child.mesh is SphereMesh and ((child as Node3D).position - cap_at).length() < 0.05:
			child.visible = false


const PROPS := [
	{"file": "prop_spool.glb", "node": "Surface", "weight": 2, "size": 1.8},
	{"file": "prop_bearing.glb", "node": "Surface", "weight": 2, "size": 1.2},
	{"file": "prop_crate.glb", "node": "Surface", "weight": 3, "size": 1.5},
	{"file": "prop_pot.glb", "node": "Surface", "weight": 2, "size": 1.2},
	{"file": "prop_clamp.glb", "node": "Surface", "weight": 2, "size": 1.0},
	{"file": "prop_ballast.glb", "node": "Surface", "weight": 3, "size": 1.3},
	{"file": "prop_bench.glb", "node": "Surface", "weight": 1, "size": 2.0},
	{"file": "prop_lamp_body.glb", "node": "Surface", "weight": 1, "size": 0.7},
]


static func _props(parent: Node3D, map) -> void:
	var rows := _keepouts(map)
	var isles: Dictionary = map.islands()
	var lists := {}
	for id in isles:
		var isle: Dictionary = isles[id]
		var radius: float = isle["radius"]
		var centre: Vector2 = isle["at"]
		var top: float = isle["top"]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(String(id)) ^ int(radius * 100.0)
		var want: int = map.scatter["per_preset"]["large" if radius >= 20.0 else ("medium" if radius >= 15.0 else "small")]
		var placed: Array[Vector2] = []
		var tries := 0
		while placed.size() < want and tries < 80:
			tries += 1
			var pick := _pick_prop(rng)
			var angle := rng.randf() * TAU
			var reach := radius - rng.randf_range(2.5, 6.0)
			var at := centre + Vector2.from_angle(angle) * reach
			var size: float = float(PROPS[pick]["size"])
			if SetDressing.blocked(rows, at, size * 0.5 + 0.5) != "":
				continue
			var crowded := false
			for other in placed:
				if other.distance_to(at) < 4.0:
					crowded = true
					break
			if crowded:
				continue
			placed.append(at)
			var turn := rng.randf() * TAU
			if not lists.has(pick):
				var list: Array[Transform3D] = []
				lists[pick] = list
			(lists[pick] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, top, at.y)))
		var sail_at := Vector2.ZERO
		var found := false
		for k in 40:
			sail_at = centre + Vector2.from_angle(rng.randf() * TAU) * (radius - rng.randf_range(2.5, 5.0))
			if SetDressing.blocked(rows, sail_at, 1.5) == "":
				var clear := true
				for other in placed:
					clear = clear and other.distance_to(sail_at) >= 4.0
				if clear:
					found = true
					break
		if found:
			var sail := _scene("prop_sail.glb")
			if sail != null:
				sail.name = "Sail_%s" % id
				sail.position = Vector3(sail_at.x, top, sail_at.y)
				sail.rotation.y = rng.randf() * TAU
				parent.add_child(sail)
				_loop(sail, ["wind", "wind_loop"])
				_sail_capture(parent, sail)
			# Place weathered cream sailcloth awnings on visible island flanks (clear of keepouts) for NB3 silhouettes
			if radius >= 14.0:
				var max_awnings := 2 if radius >= 16.0 else 1
				var placed_awnings := 0
				var flank_angles: Array[float] = [-0.15 * PI, 1.15 * PI, 0.18 * PI, 0.82 * PI, -0.32 * PI, 1.32 * PI]
				for idx in flank_angles.size() + 24:
					if placed_awnings >= max_awnings:
						break
					var a_ang: float = flank_angles[idx] if idx < flank_angles.size() else rng.randf() * TAU
					var alt_at := centre + Vector2.from_angle(a_ang) * (radius - rng.randf_range(2.2, 4.4))
					if SetDressing.blocked(rows, alt_at, 1.5) == "" and alt_at.distance_to(sail_at) >= 6.5:
						var clear2 := true
						for other in placed:
							clear2 = clear2 and other.distance_to(alt_at) >= 4.0
						if clear2:
							var awning := _scene("prop_sail.glb")
							if awning != null:
								awning.name = "SailAwning_%s_%d" % [id, placed_awnings]
								awning.position = Vector3(alt_at.x, top, alt_at.y)
								awning.rotation.y = a_ang + PI * 0.5
								awning.scale = Vector3(1.38, 1.24, 1.38)
								parent.add_child(awning)
								_loop(awning, ["wind", "wind_loop"])
								placed.append(alt_at)
								placed_awnings += 1
		if radius >= 15.0:
			var taken := placed.duplicate()
			if found:
				taken.append(sail_at)
			_fan(parent, rows, taken, id, centre, radius, top)
	var yard := Node3D.new()
	yard.name = "Props"
	parent.add_child(yard)
	for pick in lists:
		var row: Dictionary = PROPS[pick]
		_multi(yard, String(row["file"]).get_basename(), _mesh(row["file"], row["node"]), lists[pick])
		if row["file"] == "prop_lamp_body.glb":
			_multi(yard, "prop_lamp_glass", _mesh("prop_lamp_glass.glb", "Surface"), lists[pick])


static func _fan(parent: Node3D, rows, taken: Array[Vector2], id, centre: Vector2, radius: float, top: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(id) + ":fan") ^ int(radius * 100.0)
	for k in 40:
		var at := centre + Vector2.from_angle(rng.randf() * TAU) * (radius - rng.randf_range(2.5, 6.0))
		if SetDressing.blocked(rows, at, 1.5) != "":
			continue
		var clear := true
		for other in taken:
			clear = clear and other.distance_to(at) >= 4.0
		if not clear:
			continue
		var fan := _scene("prop_fan.glb")
		if fan == null:
			return
		fan.name = "Fan_%s" % id
		fan.position = Vector3(at.x, top, at.y)
		fan.rotation.y = rng.randf() * TAU
		parent.add_child(fan)
		_loop(fan, ["spin", "spin_loop"])
		return


static func _sail_capture(parent: Node3D, sail: Node3D) -> void:
	if parent.has_node("SailCapture"):
		return
	var face := sail.transform * Vector3(0.9, 1.2, 0.0)
	var view := Marker3D.new()
	view.name = "SailCapture"
	view.transform = Transform3D(Basis.IDENTITY, sail.transform * Vector3(1.5, 2.4, 6.0)).looking_at(face, Vector3.UP)
	parent.add_child(view)


static func _pick_prop(rng: RandomNumberGenerator) -> int:
	var total := 0
	for row in PROPS:
		total += int(row["weight"])
	var roll := rng.randi_range(0, total - 1)
	for i in PROPS.size():
		roll -= int(PROPS[i]["weight"])
		if roll < 0:
			return i
	return 0


static func _keepouts(map) -> Array:
	var isles: Dictionary = map.islands()
	var row := func(what: String, points: Array, radius: float) -> Dictionary:
		return {"what": what, "points": PackedVector2Array(points), "radius": radius, "ride": false}
	var rows := []
	rows.append(row.call("spawn", [map.spawn], 7.0))
	rows.append(row.call("warden ground", [map.beacon], 16.0))
	rows.append(row.call("vault", [map.vault], 8.0))
	for slot in map.gate_slots:
		rows.append(row.call("reward gate slot", [slot["at"]], 6.0))
	for site in map.activity_sites:
		rows.append(row.call("activity site", [site["at"]], 8.0))
	rows.append(row.call("relic", [map.relic_spot], 7.0))
	for pair in map.bridges():
		var a: Dictionary = isles[pair[0]]
		var b: Dictionary = isles[pair[1]]
		rows.append(row.call("bridge mouth", [a["at"], b["at"]], HighdraftMap.BRIDGE_HALF + 4.0))
	for ramp in map.ramps():
		var line: Dictionary = map.ramp_line(ramp)
		rows.append(row.call("return ramp", [line["foot"], line["rim"]], HighdraftMap.RAMP_HALF + 4.0))
	for post in map.posts():
		rows.append(row.call("anchor", [post["at"]], 6.0))
	for spec in map.contraptions:
		match spec["kind"]:
			"thermal":
				rows.append(row.call("thermal", [spec["at"]], float(spec["radius"]) + 4.0))
			"barge":
				var a3: Vector3 = spec["a"]
				var b3: Vector3 = spec["b"]
				rows.append(row.call("barge lane", [Vector2(a3.x, a3.z), Vector2(b3.x, b3.z)], 12.0))
			"cable":
				var f: Vector3 = spec["from"]
				var t: Vector3 = spec["to"]
				rows.append(row.call("cable", [Vector2(f.x, f.z), Vector2(t.x, t.z)], float(spec["radius"]) + 3.0))
	return rows


# Shelves give a lip, signed crosswind reach and fall to the lower bank.
# Traffic gives a centre, scale and (orbit X, orbit Z, phase, radians/second).
const VALLEY := {
	"sky_island": {
		"skyline": {
			"sunlight": Color("fff8e5"), "shadow": Color("789ac6"), "pools": false,
			# Wind washing over each deck\'s edges: the lip, how far to the side, how far down.
			"shelves": [
				[Vector3(-60, 98, -640), -52, 26], [Vector3(60, 98, -640), 55, 26],
				[Vector3(-70, 78, -430), -65, 24], [Vector3(70, 78, -430), 62, 22],
				[Vector3(-174, 80, 10), -57, 27], [Vector3(140, 80, 10), 55, 27],
				[Vector3(-346, 72, 30), -74, 30], [Vector3(330, 68, -15), 63, 30],
				[Vector3(-174, 74, 110), -61, 36], [Vector3(140, 74, 110), 52, 36],
				[Vector3(-206, 48, 520), -69, 20], [Vector3(206, 48, 520), 72, 20],
				[Vector3(0, 48, 728), -74, 18],
			],
			"collectors": [],
			"traffic": [
				[Vector3(1, 196, -252), 1.62, Vector4(95, 20, 0.27, 0.148)],
				[Vector3(-209, 193, -371), 1.48, Vector4(95, 33, 0.6, 0.13)],
				[Vector3(235, 143, -262), 1.34, Vector4(89, 20, 1.3, 0.105)],
				[Vector3(0, 100, 38), 1.04, Vector4(133, 42, 4.2, 0.12)],
				[Vector3(-358, 141, 322), 1.15, Vector4(144, 74, 0.5, 0.095)],
				[Vector3(278, 84, 232), 1.46, Vector4(136, 69, 3.5, 0.11)],
				[Vector3(0, 49, 712), 1.27, Vector4(131, 49, 2.1, 0.084)],
			],
			"wisps": [
				[Vector3(26, 112, -594), 23, 1.8, 0.73], [Vector3(-30, 108, -570), 23, 2.1, 0.64],
				[Vector3(34, 100, -540), 29, 1.6, 0.63], [Vector3(-26, 94, -512), 25, 1.5, 0.71],
				[Vector3(24, 120, -290), 29, 2.0, 0.61], [Vector3(-22, 112, -200), 25, 1.7, 0.63],
				[Vector3(28, 86, 190), 31, 2.3, 0.70], [Vector3(-34, 78, 250), 22, 2.1, 0.70],
			],
			"flight_line": Vector4(0, 100, -606, -0.053),
		},
		"isle_crown": true,
		"tram_ends": [["tramway", 0], ["long_tram", 0], ["roost_line", 0], ["kite_string", 0]],
		"haul_line": [[625.0, -720.0], [625.0, -480.0], [625.0, -240.0], [625.0, 0.0], [625.0, 240.0], [625.0, 470.0]],
	},
	"spire": {
		"skyline": {
			"sunlight": Color("ffdfc5"), "shadow": Color("646f9e"), "pools": false,
			"shelves": [
				# Cloud collars hugging terrace undersides and hiding the sheer south drop-offs.
				[Vector3(-75, 44, -710), -95, 30], [Vector3(75, 44, -710), 95, 30],
				[Vector3(-75, 32, -550), -85, 28], [Vector3(75, 32, -550), 85, 28],
				[Vector3(0, 24, -412), 115, 24],
				[Vector3(-85, 62, -335), -88, 42], [Vector3(85, 62, -335), 88, 42],
				[Vector3(0, 48, -342), 110, 38],
				[Vector3(105, 66, -195), 92, 36], [Vector3(-240, 34, -245), -96, 30],
				[Vector3(-240, 34, -110), -88, 28],
				[Vector3(-88, 86, 22), -95, 48], [Vector3(88, 86, 22), 95, 48],
				[Vector3(0, 74, 18), 118, 42],
				[Vector3(-108, 98, 145), -90, 40], [Vector3(108, 98, 145), 90, 40],
				[Vector3(-148, 114, 385), -110, 48], [Vector3(148, 114, 385), 110, 48],
				[Vector3(0, 92, 315), 135, 44],
				[Vector3(-175, 118, 485), -120, 46], [Vector3(175, 118, 485), 120, 46],
				[Vector3(0, 88, 635), 125, 42],
			],
			"collectors": [],
			"traffic": [
				[Vector3(-240, 148, -539), 1.2, Vector4(82, 35, 4.8, 0.135)],
				[Vector3(240, 134, -280), 0.93, Vector4(113, 51, 1.3, 0.145)],
				[Vector3(245, 129, -127), 1.2, Vector4(125, 15, 0.6, 0.123)],
				[Vector3(-268, 182, -39), 1.62, Vector4(132, 29, 3.5, 0.11)],
				[Vector3(-323, 210, 281), 1.38, Vector4(147, 80, 5.2, 0.113)],
				[Vector3(322, 194, 213), 1.55, Vector4(114, 38, 1.7, 0.089)],
				[Vector3(-226, 156, 308), 1.11, Vector4(158, 43, 3.8, 0.105)],
				[Vector3(220, 164, 650), 1.29, Vector4(163, 49, 1.6, 0.087)],
			],
		},
		"hoodoos": [],
		"rods": [],
		"field": {"x": [625.0, 660.0, 695.0, 730.0], "z": [-380.0, -300.0, -220.0, -140.0, -60.0], "scale": 0.8},
	},
}
const RING_STEP := 45.0
const RING_FIRST := 28.0
const RING_RADIUS := 7.0
const ROD_TIP := 31.5
const TOWER_SHEAVE := 20.1
const TOWER_OUT := 6.0
const HAUL_OFFSET := 3.6
# Where the ground under a tower lies below the park's net there is only cloud to look at: legs run on down into it.
const TRESTLE_FOOT_Y := -70.0
const TRESTLE_BAY_M := 11.0
const TRESTLE_LEAN := Vector2(0.09, 0.055)
const TOWER_FEET := Vector2(3.4, 2.2)
const ROD_FEET := Vector2(6.0, 6.0)
const BUCKETS_PER_LINE := 4
const ROPE_WIDTH := 0.16
const ROPE_COLOUR := Color("5a5146")
const GROUNDING_COLOUR := Color("8a5f3c")


# Over a park the rock stands on its own feet and one sea of cloud reaches the horizon (far_land.gd), so none hangs here.
static func _airspace(root: Node3D, state: Node, light: Dictionary, gusts: PackedVector3Array, hanging := true) -> void:
	var formations := _scene("wind_mesas.glb") if hanging else null
	var horizon := _scene("wind_horizon.glb") if hanging else null
	var fleet := _scene("wind_fleet.glb")
	state.banks = Skyline.build(root, light, formations, horizon, gusts, hanging)
	state.fleet = Skyline.fleet(root, light, fleet)
	for source in [horizon, formations, fleet]:
		if source != null:
			source.free()


static func _park_gusts(map, ground: Callable) -> PackedVector3Array:
	var gusts := PackedVector3Array()
	for lip: Dictionary in map.park.get("park_rows", []):
		if lip.element != "kicker":
			continue
		var yaw := deg_to_rad(float(lip.yaw_deg))
		var at := Vector2(lip.at[0], lip.at[1])
		var foot := float(lip.y) if lip.y != null else _height(ground, map, at.x, at.y)
		at += Vector2(sin(yaw), cos(yaw)) * (float(lip.size[0]) * 0.5 + 6.0)
		gusts.append(Vector3(at.x, foot + float(lip.size[1]) + 2.0, at.y))
	for line: Dictionary in map.park.get("contraption_rows", []):
		if line.kind == "barge" or line.kind == "cable":
			var ends: Array = [line.a, line.b] if line.kind == "barge" else [line.from, line.to]
			var a := Vector3(ends[0][0], ends[0][1], ends[0][2])
			var b := Vector3(ends[1][0], ends[1][1], ends[1][2])
			var steps := ceili(a.distance_to(b) / 64.0)
			for i in steps:
				gusts.append(a.lerp(b, (i + 0.5) / steps) + Vector3.UP * 3.0)
		elif line.kind in ["thermal", "lift"]:
			var floor_y := _height(ground, map, line.at[0], line.at[1])
			var rise := float(line.get("height", line.get("rise", 0.0)))
			for h in range(15, int(rise), 45):
				gusts.append(Vector3(line.at[0], floor_y + h, line.at[1]))
	return gusts


static func _archipelago(root: Node3D, state: Node, map) -> void:
	var light: Dictionary = map.sky_moorings()
	light.sunlight = Color("fff0d6")
	light.shadow = Color("7799c3")
	light.mist_level = map.net_deck_height()
	light.shelves = []
	var gusts := PackedVector3Array()
	var islands: Dictionary = map.islands()
	for id in islands:
		var isle: Dictionary = islands[id]
		var point := Vector3(isle.at.x, isle.top, isle.at.y)
		var across := -1.0 if isle.at.x < 0 else 1.0
		light.shelves.append([point, (isle.radius + 17.0) * across, (isle.top - light.mist_level) * 0.67])
	for link in map.bridges():
		var a: Dictionary = islands[link[0]]
		var b: Dictionary = islands[link[1]]
		var from := Vector3(a.at.x, a.top, a.at.y)
		var to := Vector3(b.at.x, b.top, b.at.y)
		for t in [0.25, 0.5, 0.75]:
			gusts.append(from.lerp(to, t) + Vector3.UP * 1.9)
	_airspace(root, state, light, gusts)


# The pieces of the ground, in the order they are put up.
static func _valley(parent: Node3D, state: Updater, map, ground: Callable) -> Array[Callable]:
	var dress: Dictionary = VALLEY.get(landmark_kind(map), {})
	var root := Node3D.new()
	root.name = "ValleyDress"
	parent.add_child(root)
	state.valley_root = root
	var steps: Array[Callable] = []
	if dress.has("skyline"):
		steps.append(func() -> void:
			var sky_light: Dictionary = dress.skyline.duplicate()
			sky_light["deck_rects"] = _playable_deck_rects(map)
			_airspace(root, state, sky_light, _park_gusts(map, ground), false))
	if dress.get("isle_crown", false):
		steps.append(_isle_crown.bind(parent.get_parent(), state, map, ground))
	steps.append(func() -> void:
		_seated(root, "ShiprockDikes", _mesh("w3_shiprock_dike.glb", "ShiprockDike"), dress.get("dikes", []), map, ground))
	steps.append(func() -> void:
		_seated(root, "BalancedHoodoos", _mesh("w3_balanced_hoodoo.glb", "BalancedHoodoo"), dress.get("hoodoos", []), map, ground))
	steps.append(_launch_beacons.bind(root, map, ground))
	steps.append(_canopy_rigging.bind(root, map, ground))
	steps.append_array(_built_examples(root, map, ground))
	steps.append_array(_crown_secrets_and_trace(root, state, map, ground))
	steps.append(WorldThreeScenes.place.bind(root, map, ground))
	steps.append(_tramways.bind(root, state, map, ground, dress))
	steps.append(_rods.bind(root, state, map, ground, dress))
	steps.append(_kite_rings.bind(root, state))
	if dress.has("gypsum"):
		steps.append(_gypsum.bind(root, state, dress["gypsum"]))
	return steps


static func _isle_crown(stage_root: Node3D, state: Updater, map, ground: Callable) -> void:
	var spawn := Vector3(map.spawn.x, _height(ground, map, map.spawn.x, map.spawn.y), map.spawn.y)
	# A park built ahead hangs far below its place.
	var on_the_isle := func(rig: Node) -> void:
		IsleCrown.dress(rig.landmark, stage_root.global_transform * spawn)
	var rig := stage_root.find_child("IsleRig", true, false)
	if rig != null:
		on_the_isle.call(rig)
	else:
		var rows := stage_root.get_node_or_null("ParkRows")
		if rows != null and rows.has_signal("built") and (not rows.has_method("is_ready") or not rows.is_ready()):
			var attach_keel := func() -> void:
				if not is_instance_valid(stage_root) or not is_instance_valid(state):
					return
				var deferred_rig := stage_root.find_child("IsleRig", true, false)
				if deferred_rig != null:
					on_the_isle.call(deferred_rig)
			rows.built.connect(attach_keel, CONNECT_ONE_SHOT)


# Data-driven Highdraft kit along canopy terraces and cables (zero colliders, batched MultiMesh).
const HD_DIR := "res://assets/models/world_three/"
# How far the feet and stays of a mast reach.
const MAST_FOOT_M := 8.0
const HD_TILE_M := 20.0
const HD_MIN_LINE_CLEAR_M := 14.0
# A landing curve belongs to a deck when its edge ends this near the middle of the deck's edge.
const CURVE_JOINS_M := 4.0
# The wheel is 8 m from its middle to its rim. The rest is room for the camera.
const WHEEL_OFF_M := 12.5
const WHEEL_REACH_M := 12.0
const WHEEL_NEAR_M := 40.0
const WHEEL_RUN_M := 40.0
# What the big wheel fills: its rim with the covers, its shaft, and the planks and struts it stands on.
const WHEEL_DRUMS: Array[Vector3] = [Vector3(7.0, 4.4, 6.2), Vector3(1.6, 0.0, 9.0), Vector3(3.9, 0.0, 2.2)]


static func _crown_secrets_and_trace(parent: Node3D, state: Node, map, ground: Callable) -> Array[Callable]:
	if not ("park" in map) or not (map.park is Dictionary):
		return []
	var rows: Array = (map.park as Dictionary).get("park_rows", [])
	var has_bowl := false
	for r: Dictionary in rows:
		if String(r.get("id", "")) == "crown_bowl":
			has_bowl = true
			break
	if not has_bowl:
		return []
	return [_build_deaf_needle.bind(parent, state, map, ground), _build_under_edge_ledge.bind(parent, state, map, ground),
		_build_storm_shelter.bind(parent, state, map, ground), _build_runner_trace.bind(parent, map, ground)]


# Secret 1: The Deaf Needle — silent leaning hollow needle with cracked amber seam.
static func _build_deaf_needle(parent: Node3D, state: Updater, map, ground: Callable) -> void:
	var find: Dictionary = ParkDefs.WORLD_FINDS.crown_meander_seep
	var spot: Dictionary = find.spots[0]
	var at := Vector2(spot.at[0], spot.at[1])
	var by: float = _height(ground, map, at.x, at.y)
	var holder := Node3D.new()
	holder.name = "SecretDeafNeedle"
	# The 25 m mast rises above the breakable lower section.
	holder.scale = Vector3(find.size[0] / 3.04, 1.0, find.size[2] / 3.04)
	holder.position = Vector3(at.x, by - 0.4, at.y)
	holder.rotation = Vector3(0.0, deg_to_rad(-28.0), deg_to_rad(-7.0))
	parent.add_child(holder)
	var glb := HD_DIR + "hd_needle.glb"
	if ResourceLoader.exists(glb):
		var sc := (load(glb) as PackedScene).instantiate() as Node3D
		sc.name = "HollowNeedleBody"
		CampSurfaces.apply_to_node(sc, 3, false)
		for m in sc.find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(sc)
	state.fronts[at] = holder
	# A warm jagged split distinguishes the silent mast from the blue live ones.
	var seam := MeshInstance3D.new()
	seam.name = "HollowCrackSeam"
	seam.mesh = _build_needle_crack_mesh()
	seam.position = Vector3(0.0, 10.5, 0.0)
	var seam_mat := StandardMaterial3D.new()
	seam_mat.albedo_color = Color(0.95, 0.58, 0.18)
	seam_mat.emission_enabled = true
	seam_mat.emission = Color(1.0, 0.62, 0.18)
	FlashGuard.set_emission(seam_mat, 1.0, 2.0)
	seam_mat.roughness = 0.65
	seam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	seam.material_override = seam_mat
	seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(seam)
	ClearViewProps.mark(holder)


# Tapered, zig-zag lightning fissure wrapped through the needle shaft (pinches to sharp tips, never a flat box end).
static func _build_needle_crack_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(0.00, -4.60, 0.00),
		Vector3(0.06, -3.55, 0.00),
		Vector3(-0.08, -2.30, 0.00),
		Vector3(0.10, -0.95, 0.00),
		Vector3(-0.06, 0.45, 0.00),
		Vector3(0.09, 1.85, 0.00),
		Vector3(-0.07, 3.15, 0.00),
		Vector3(0.04, 4.10, 0.00),
		Vector3(0.00, 4.95, 0.00),
	]
	var widths := [0.008, 0.042, 0.075, 0.095, 0.11, 0.088, 0.064, 0.036, 0.006]
	var depths := [0.46, 0.56, 0.60, 0.58, 0.54, 0.50, 0.46, 0.43, 0.36]
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var wa: float = widths[i]
		var wb: float = widths[i + 1]
		var da: float = depths[i]
		var db: float = depths[i + 1]
		# Front/back jagged blade ribbon passing through the shaft so it reads from every azimuth.
		var a0 := a + Vector3(-wa, 0.0, -da)
		var a1 := a + Vector3(wa, 0.0, -da)
		var a2 := a + Vector3(wa, 0.0, da)
		var a3 := a + Vector3(-wa, 0.0, da)
		var b0 := b + Vector3(-wb, 0.0, -db)
		var b1 := b + Vector3(wb, 0.0, -db)
		var b2 := b + Vector3(wb, 0.0, db)
		var b3 := b + Vector3(-wb, 0.0, db)
		for quad in [
			[a0, a1, b1, b0],
			[a2, a3, b3, b2],
			[a1, a2, b2, b1],
			[a3, a0, b0, b3],
		]:
			st.add_vertex(quad[0])
			st.add_vertex(quad[1])
			st.add_vertex(quad[2])
			st.add_vertex(quad[0])
			st.add_vertex(quad[2])
			st.add_vertex(quad[3])
	st.generate_normals()
	return st.commit()


# Local to the ledge radio. The six breakable meters share the same GLB.
static func _light_receiver(relay: Node3D) -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.28, 0.29, 0.31)
	iron.roughness = 0.54
	iron.metallic = 0.46
	for part: MeshInstance3D in relay.find_children("*", "MeshInstance3D", true, false):
		if part.name != "Glass" and part.name != "Needle":
			part.material_override = iron
	var pane := relay.find_child("Glass", true, false) as MeshInstance3D
	var glass := pane.get_active_material(0).duplicate() as BaseMaterial3D
	glass.albedo_color = Color("44586652")
	glass.roughness = 0.32
	glass.metallic_specular = 0.18
	pane.material_override = glass
	var needle := relay.find_child("Needle", true, false) as MeshInstance3D
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color("0a0806")
	ink.roughness = 0.95
	needle.material_override = ink
	# Inside the bezel, behind the original tick marks and pointer.
	var lamp := MeshInstance3D.new()
	var dial := CylinderMesh.new()
	dial.top_radius = 0.4
	dial.bottom_radius = 0.4
	dial.radial_segments = 18
	dial.height = 0.01
	lamp.mesh = dial
	lamp.rotation.x = PI * 0.5
	lamp.position = Vector3(0.0, 2.02, 0.275)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("ffd26a")
	glow.emission_enabled = true
	glow.emission = Color("d89b2b")
	FlashGuard.set_emission(glow, 1.2, 2.0)
	lamp.material_override = glow
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	relay.add_child(lamp)


# Secret 2: Ledge Under the Edge — blinking amber radio lamp visible beneath thrower 1's arc.
static func _build_under_edge_ledge(parent: Node3D, state: Node, map, ground: Callable) -> void:
	# The shelf hangs out of reach. Its relay on the lip takes the hit.
	var find: Dictionary = ParkDefs.WORLD_FINDS.crown_apron_radio
	var spot: Dictionary = find.spots[0]
	var at := Vector2(spot.at[0], spot.at[1])
	var relay := (load(HD_DIR + "crown_meter_cabinet.glb") as PackedScene).instantiate() as Node3D
	relay.name = "LedgeReceiver"
	# Fit the cabinet to the whole receiver solid, including its depth.
	relay.scale = Vector3(find.size[0], find.size[1], find.size[2]) / Vector3(1.42, 3.03, 0.98)
	relay.rotation.y = atan2(spot.face[0], spot.face[1])
	relay.position = Vector3(at.x, _height(ground, map, at.x, at.y) - 0.25, at.y)
	_light_receiver(relay)
	parent.add_child(relay)
	ClearViewProps.mark(relay)
	state.fronts[at] = relay
	var lip_y: float = _height(ground, map, at.x, at.y - 3.0)
	var shelf_pos := Vector3(at.x, lip_y - 11.5, at.y - 12.0)
	var holder := Node3D.new()
	holder.name = "SecretUnderEdgeLedge"
	holder.position = shelf_pos
	parent.add_child(holder)
	# Ash-plank listening cradle with field radio, aerial mast, folded linen, stool, rope coil, and rim eyes.
	var ledge_model := (load(HD_DIR + "secret_under_edge_ledge.glb") as PackedScene).instantiate() as Node3D
	var ledge_mat := StandardMaterial3D.new()
	ledge_mat.vertex_color_use_as_albedo = true
	ledge_mat.roughness = 0.90
	ledge_mat.metallic = 0.04
	for part: MeshInstance3D in ledge_model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = ledge_mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(ledge_model)
	# Lean the caged lens up the approach so it is visible from the throw.
	var mount := Node3D.new()
	mount.name = "LedgeRadio"
	mount.position = Vector3(0, 9.15, -0.42)
	mount.rotation.x = 0.36
	mount.scale = Vector3.ONE * 3.15
	holder.add_child(mount)
	var cage := MeshInstance3D.new()
	cage.mesh = _mesh("prop_lamp_body.glb", "Surface")
	mount.add_child(cage)
	var lamp := MeshInstance3D.new()
	lamp.name = "BlinkingRadioLamp"
	lamp.mesh = _mesh("prop_lamp_glass.glb", "Surface")
	var lmat := lamp.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	lmat.albedo_color = Color("ffd875")
	lmat.emission_enabled = true
	lmat.emission = Color("d89b2b")
	FlashGuard.set_emission(lmat, 0.95, 4.2)
	lamp.material_override = lmat
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mount.add_child(lamp)
	# Two twisted pale straw-grey hemp suspension ropes with tarred whipping bands + dark wire to LedgeReceiver.
	var cables: Array[Transform3D] = [
		_rope_xf(Vector3(-3.8, 0.72, 2.8), Vector3(-3.8, 11.88, 8.8), 0.24),
		_rope_xf(Vector3(3.8, 0.72, 2.8), Vector3(3.8, 11.88, 8.8), 0.24),
	]
	var cm := _twisted_hemp_mesh()
	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.roughness = 0.96
	cmat.metallic = 0.0
	_add_mm(holder, "LedgeCables", cm, cmat, cables)
	var wire_xfs: Array[Transform3D] = [
		_rope_xf(Vector3(-0.02, 2.34, 0.96), relay.position - shelf_pos + Vector3.UP * 1.6, 0.08),
	]
	_add_mm(holder, "LedgeLeadWire", _dark_wire_mesh(), ledge_mat, wire_xfs)
	var eyes: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-3.8, 11.45, 8.8)),
		Transform3D(Basis.IDENTITY, Vector3(3.8, 11.45, 8.8)),
	]
	var eye_scene := (load(HD_DIR + "secret_under_edge_rim_eye.glb") as PackedScene).instantiate() as Node3D
	var eye_node := eye_scene.find_child("Base", true, false) as MeshInstance3D
	if eye_node != null and eye_node.mesh != null:
		_add_mm(holder, "LedgeRimEyes", eye_node.mesh, ledge_mat, eyes)
	eye_scene.free()
	if state != null and "secret_lamp_mat" in state:
		state.secret_lamp_mat = lmat


static func _dark_wire_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.12, 0.13, 0.15)
	var segs := 6
	for k in segs:
		var a0 := float(k) * TAU / float(segs)
		var a1 := float(k + 1) * TAU / float(segs)
		var p0 := Vector3(cos(a0) * 0.5, -0.5, sin(a0) * 0.5)
		var p1 := Vector3(cos(a1) * 0.5, -0.5, sin(a1) * 0.5)
		var p2 := Vector3(cos(a1) * 0.5, 0.5, sin(a1) * 0.5)
		var p3 := Vector3(cos(a0) * 0.5, 0.5, sin(a0) * 0.5)
		for q in [p0, p1, p2, p0, p2, p3]:
			st.set_color(col)
			st.add_vertex(q)
	st.generate_normals()
	return st.commit()


# Matte 3-strand twisted undyed hemp rope segment (pale straw-grey + tarred whipping bands).
static func _twisted_hemp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hemp_hi := Color(0.68, 0.66, 0.60)
	var hemp_lo := Color(0.45, 0.43, 0.39)
	var tar := Color(0.10, 0.09, 0.09)
	var rings := 44
	var segs := 10
	var rows: Array = []
	for i in rings + 1:
		var t := float(i) / float(rings)
		var y := t - 0.5
		var is_tar := (t < 0.07) or (t > 0.93) or (absf(t - 0.5) < 0.022)
		var row: Array = []
		for k in segs:
			var a := float(k) * TAU / float(segs)
			var twist := sin(t * TAU * 18.0 + a * 3.0)
			var r := 0.56 if is_tar else 0.45 + 0.11 * twist
			var c := tar if is_tar else hemp_lo.lerp(hemp_hi, 0.5 + 0.5 * twist)
			var v := Vector3(cos(a) * r, y, sin(a) * r)
			var n := Vector3(cos(a), 0.0, sin(a))
			row.append([v, n, c])
		rows.append(row)
	for i in rings:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		for k in segs:
			var k1 := (k + 1) % segs
			for q in [r0[k], r0[k1], r1[k1], r0[k], r1[k1], r1[k]]:
				st.set_color(q[2])
				st.set_normal(q[1])
				st.add_vertex(q[0])
	st.generate_normals()
	return st.commit()


# Smooth radial amber lamplight baked into interior vertex colors (no runtime Light3D).
static func _shelter_lit_interior_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	float warmth = clamp((COLOR.r - COLOR.b - 0.015) * 3.8, 0.0, 1.0);
	EMISSION = vec3(1.0, 0.66, 0.20) * warmth * 1.15;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


# Secret 3: Storm Shelter — wind-beaten pale ash-and-iron hut + swinging door + baked amber lamp wash.
static func _build_storm_shelter(parent: Node3D, state: Node, map, ground: Callable) -> void:
	var room: Dictionary = Secrets.STAGE_ROOMS.highdraft_storm_bunker
	var at := Vector2(room.at[0], room.at[1])
	var by: float = _height(ground, map, at.x, at.y)
	var holder := Node3D.new()
	holder.name = "SecretStormShelter"
	var facing := Vector2(room.face[0], room.face[1]).normalized()
	var size := Vector3(room.size[0], room.size[1], room.size[2])
	var front := at + facing * (size.z * 0.5)
	holder.position = Vector3(front.x, by - 0.25, front.y)
	state.fronts[at] = holder
	holder.rotation.y = atan2(facing.x, facing.y)
	parent.add_child(holder)
	# Hut body: pitched roof, stone footing sill, slight wind lean, baked warm amber interior, crew items.
	var hut_mat := StandardMaterial3D.new()
	hut_mat.vertex_color_use_as_albedo = true
	hut_mat.roughness = 0.90
	hut_mat.metallic = 0.06
	var lit_mat := _shelter_lit_interior_mat()
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color("ffc258")
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color("e0a030")
	FlashGuard.set_emission(lamp_mat, 0.95, 2.8)
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var hut := (load(HD_DIR + "secret_storm_shelter.glb") as PackedScene).instantiate() as Node3D
	for part: MeshInstance3D in hut.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in part.mesh.get_surface_count():
			var orig := part.mesh.surface_get_material(s)
			var mname := orig.resource_name if orig != null else ""
			if mname == "lamp":
				part.set_surface_override_material(s, lamp_mat)
			elif mname == "hut_lit":
				part.set_surface_override_material(s, lit_mat)
			else:
				part.set_surface_override_material(s, hut_mat)
	holder.add_child(hut)
	# Hinged planked ash-and-iron door pivoting cleanly along the left jamb.
	var hinge := Node3D.new()
	hinge.name = "ShelterDoorHinge"
	hinge.position = Vector3(-1.95, 0.0, 0.14)
	holder.add_child(hinge)
	var door := (load(HD_DIR + "secret_storm_shelter_door.glb") as PackedScene).instantiate() as Node3D
	for part: MeshInstance3D in door.find_children("*", "MeshInstance3D", true, false):
		part.material_override = hut_mat
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hinge.add_child(door)
	ClearViewProps.mark(holder)
	# Soft spatial clank sound when door bangs shut (reuse SfxBank synthesized stream).
	var stream: AudioStreamWAV = SfxBank.stream("dock_click")
	var clank: AudioStreamPlayer3D = null
	if stream != null:
		clank = AudioStreamPlayer3D.new()
		clank.name = "ShelterBangSound"
		clank.stream = stream
		clank.bus = FoleyAudio.sfx_bus()
		clank.volume_db = -6.0
		clank.unit_size = 18.0
		clank.max_distance = 75.0
		holder.add_child(clank)
	if state != null and "shelter_hinge" in state:
		state.shelter_hinge = hinge
		state.shelter_clank = clank


# One strip per leg, with UV.y in metres. Burn away the margins and
# whole spans of the strip. Cold black soot and grey ash, no glow.
static func _runner_ash() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
float coal(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}
float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(coal(i), coal(i+vec2(1,0)), f.x),
		mix(coal(i+vec2(0,1)), coal(i+vec2(1)), f.x), f.y);
}
void fragment() {
	vec2 p = vec2(UV.x * 2.6 - 1.3, UV.y);
	float dust = grain(p * 13.0);
	float scar = grain(p * vec2(3.5, 1.7));
	float sweep = grain(vec2(13.2, p.y * 0.44));
	float width = 0.04 + 1.05 * sweep + 0.56 * (scar - 0.5) + 0.28 * (dust - 0.5);
	float edge = abs(p.x + 0.25 * (grain(vec2(5.0, p.y * 0.9)) - 0.5));
	if (edge > min(1.23, width) || sweep + 0.22 * scar < 0.32) { discard; }
	float ash = smoothstep(0.05, 0.72, edge) * 0.54 + dust * 0.32;
	ALBEDO = mix(vec3(0.014, 0.015, 0.018), vec3(0.145, 0.148, 0.155), ash);
	ROUGHNESS = 1.0;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


static func _build_runner_trace(parent: Node3D, map, ground: Callable) -> void:
	var paths := [
		[Vector2(-14.0, -535.0), Vector2(0.0, -437.0)],
		[Vector2(14.0, -172.0), Vector2(0.0, -77.0)],
		[Vector2(-14.0, 150.0), Vector2(0.0, 233.0)],
		[Vector2(0.0, 412.0), Vector2(0.0, 515.0), Vector2(39.0, 447.5), Vector2(-39.0, 447.5), Vector2(0.0, 470.0)],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pts: Array in paths:
		var along := 0.0
		for seg_i in pts.size() - 1:
			var a: Vector2 = pts[seg_i]
			var b: Vector2 = pts[seg_i + 1]
			var length := a.distance_to(b)
			var side := (b - a).normalized().orthogonal() * 1.3
			var steps := ceili(length / 1.4)
			var prev: Array[Vector3] = []
			for k in steps + 1:
				var t := float(k) / steps
				var pair: Array[Vector3] = []
				for sign_x in [-1, 1]:
					var p: Vector2 = a.lerp(b, t) + side * sign_x
					pair.append(Vector3(p.x, _height(ground, map, p.x, p.y) + 0.055, p.y))
				if k > 0:
					for corner in [0, 1, 2, 1, 3, 2]:
						var end: bool = corner >= 2
						var metres := along + length * (k if end else k - 1) / steps
						st.set_normal(Vector3.UP)
						st.set_uv(Vector2(corner % 2, metres))
						st.add_vertex(pair[corner % 2] if end else prev[corner % 2])
				prev = pair
			along += length
	var mat := _runner_ash()
	var view := MeshInstance3D.new()
	view.name = "RunnerTrace"
	view.mesh = st.commit()
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)


static func _canopy_rigging(parent: Node3D, map, ground: Callable) -> void:
	if not ("park" in map) or not (map.park is Dictionary):
		return
	var park_data: Dictionary = map.park
	var edges: Array[Transform3D] = []
	var deck_edges: Array[Transform3D] = []
	var ends: Array[Transform3D] = []
	var masts: Array[Transform3D] = []
	var wheels: Array[Transform3D] = []
	var frames: Array[Transform3D] = []
	var ropes: Array[Transform3D] = []
	var fallback_masts: Array[Transform3D] = []
	var rows: Array = park_data.get("park_rows", [])
	var roads: Array = rows.filter(func(row: Dictionary) -> bool: return String(row.get("stamp", "")) == "lay")
	var has_mast_glb := ResourceLoader.exists(HD_DIR + "hd_mast.glb")

	for row: Dictionary in park_data.get("park_rows", []):
		if String(row.get("stamp", "")) != "canopy":
			continue
		var sz: Array = row.get("size", [0.0, 0.0, 0.0])
		if sz.size() < 3 or float(sz[0]) < 80.0 or float(sz[2]) < 80.0:
			continue
		var is_raft := float(sz[0]) < 160.0
		var at := Vector2(float(row["at"][0]), float(row["at"][1]))
		var yaw := deg_to_rad(float(row.get("yaw_deg", 0.0)))
		var along := Vector2(sin(yaw), cos(yaw))
		var across := Vector2(cos(yaw), -sin(yaw))
		var half_l := float(sz[0]) * 0.5
		var half_w := float(sz[2]) * 0.5
		var canopy: Dictionary = row.get("canopy", {})
		var curve := _has_curve(park_data, at - along * half_l)
		var gap_side := float(canopy.get("gap_side", 0.0))
		var gap_at := float(canopy.get("gap_at", 0.0))
		var gap_outer := float(canopy.get("gap_outer", 40.0))

		# Side edges: hd_canvas_edge on the slung sheets, hd_deck_edge on the side rafts.
		var edge_count := maxi(1, int(floor(float(sz[0]) / HD_TILE_M)))
		var edge_step := float(sz[0]) / float(edge_count)
		for side in [-1.0, 1.0]:
			var out_v: Vector2 = across * side
			for i in edge_count:
				var u := -half_l + (float(i) + 0.5) * edge_step
				if gap_side != 0.0 and signf(side) == signf(gap_side) and absf(u - gap_at) < gap_outer + edge_step * 0.5 - 2.0:
					continue
				if is_raft and side > 0.0:
					continue
				var p2: Vector2 = at + along * u + out_v * (half_w - 0.6)
				if on_road(roads, p2, edge_step * 0.5):
					continue
				(deck_edges if is_raft else edges).append(_rim_xf(ground, map, p2, along * edge_step, out_v))

		if is_raft:
			# Front/back timber deck edges on the side rafts.
			var z_count := maxi(1, int(floor(float(sz[2]) / HD_TILE_M)))
			var z_step := float(sz[2]) / float(z_count)
			for end_s in [-1.0, 1.0]:
				var out_e: Vector2 = along * end_s
				var tang_e := Vector2(-out_e.y, out_e.x)
				for j in z_count:
					var w_off := -half_w + (float(j) + 0.5) * z_step
					var p2: Vector2 = at + out_e * (half_l - 0.6) + across * w_off
					if on_road(roads, p2, z_step * 0.5):
						continue
					var py := _height(ground, map, p2.x, p2.y)
					deck_edges.append(_oriented_xf(Vector3(p2.x, py + 0.12, p2.y), Vector3(tang_e.x, 0.0, tang_e.y), Vector3(out_e.x, 0.0, out_e.y)))
		else:
			# Hauled-up far end catch wall (leaves a 36 m clear notch around x=0 for the thrower).
			# Tilt each 20 m panel to match the local cross-slope of the sagging sheet and seat it flush.
			var back_out := -along
			var tang_b := across
			var w_tiles := maxi(1, int(floor(float(sz[2]) / HD_TILE_M)))
			var w_step := float(sz[2]) / float(w_tiles)
			for j in w_tiles:
				var w_off := -half_w + (float(j) + 0.5) * w_step
				if absf(w_off) < 18.0:
					continue
				var p2: Vector2 = at + along * (half_l - 2.2) + across * w_off
				if on_road(roads, p2, w_step * 0.5):
					continue
				var p_lo: Vector2 = p2 - across * 9.0
				var p_hi: Vector2 = p2 + across * 9.0
				var y_lo := _height(ground, map, p_lo.x, p_lo.y)
				var y_hi := _height(ground, map, p_hi.x, p_hi.y)
				var py := minf(_height(ground, map, p2.x, p2.y), (y_lo + y_hi) * 0.5) - 1.15
				var sloped_x := Vector3(tang_b.x * 18.0, y_hi - y_lo, tang_b.y * 18.0).normalized()
				var end_xf := _oriented_xf(Vector3(p2.x, py, p2.y), sloped_x, Vector3(back_out.x, 0.0, back_out.y))
				# Overlap adjacent tiles slightly along X to close gaps on the parabolic curve.
				end_xf.basis = end_xf.basis.scaled_local(Vector3(1.12, 1.0, 1.0))
				ends.append(end_xf)

			# The bolt rope along the near end, where the cloth hangs over the stone. A landing curve brings its own.
			for sj in (0 if curve else w_tiles):
				var sw := -half_w + (float(sj) + 0.5) * w_step
				var sp2: Vector2 = at - along * (half_l - 0.6) + across * sw
				edges.append(_rim_xf(ground, map, sp2, across * w_step, -along))

			# Weavers' warp frames flanking the main rolling line (>= 26 m clear, well past 14 m rule).
			var frame_us: Array = [-105.0, 10.0] if float(sz[0]) >= 280.0 else [-45.0, 45.0]
			var frame_x := 36.0 if float(sz[0]) >= 280.0 else 44.0
			for fu in frame_us:
				for fs in [-1.0, 1.0]:
					var fw: float = float(fs) * frame_x
					if absf(fw) < HD_MIN_LINE_CLEAR_M + 4.0:
						continue
					var fp: Vector2 = at + along * float(fu) + across * fw
					var fy: float = _height(ground, map, fp.x, fp.y)
					frames.append(_oriented_xf(Vector3(fp.x, fy - 0.1, fp.y), Vector3(across.x, 0.0, across.y), Vector3(-along.x, 0.0, -along.y)))

		# Masts at corners & shoulders (skipping the undone lacing gaps).
		var mast_h := 35.0
		var steps := 3 if float(sz[0]) >= 200.0 else 2
		for side in [-1.0, 1.0]:
			var prev_top := Vector3.INF
			for i in steps:
				var u := lerpf(-(half_l - 4.0), half_l - 4.0, float(i) / float(maxi(steps - 1, 1)))
				if gap_side != 0.0 and signf(side) == signf(gap_side) and absf(u - gap_at) < gap_outer:
					prev_top = Vector3.INF
					continue
				var p2: Vector2 = at + along * u + across * (side * (half_w - 2.8))
				if on_road(roads, p2, MAST_FOOT_M):
					prev_top = Vector3.INF
					continue
				var base_y := _height(ground, map, p2.x, p2.y)
				var base := Vector3(p2.x, base_y - 0.4, p2.y)
				if curve and i == 0:
					# The mast of the landing curve stands at this corner and carries these ropes too.
					p2 = at - along * (half_l - 3.0) + across * side * (half_w + Cloth.MAST_OUT_M)
				elif has_mast_glb:
					masts.append(_oriented_xf(base, Vector3(along.x, 0.0, along.y), Vector3(across.x * side, 0.0, across.y * side)))
				else:
					fallback_masts.append(Transform3D(Basis.from_scale(Vector3(1.1, mast_h, 1.1)), base + Vector3(0.0, mast_h * 0.5, 0.0)))
				var top := Vector3(p2.x, base_y + 24.5, p2.y)
				var tie := Vector3(p2.x - across.x * side * 14.0, base_y + 0.5, p2.y - across.y * side * 14.0)
				ropes.append(_rope_xf(top, tie, 0.10))
				if prev_top != Vector3.INF:
					ropes.append(_rope_xf(prev_top, top, 0.10))
				prev_top = top

	for seat: Vector2 in drive_wheels(park_data, func(x: float, z: float) -> float: return _height(ground, map, x, z), map.sky_below()):
		wheels.append(Transform3D(Basis.IDENTITY, Vector3(seat.x, _height(ground, map, seat.x, seat.y) - 0.2, seat.y)))

	_place_hd_batch(parent, "HdCanvasEdges", "hd_canvas_edge", edges)
	_place_hd_batch(parent, "HdDeckEdges", "hd_deck_edge", deck_edges)
	_place_hd_batch(parent, "HdCanvasEnds", "hd_canvas_end", ends)
	_place_hd_batch(parent, "HdMasts", "hd_mast", masts)
	_place_wheels(parent, wheels)
	_place_hd_batch(parent, "HdWarpFrames", "hd_warp_frame", frames)

	if not fallback_masts.is_empty():
		var pole := CylinderMesh.new()
		pole.top_radius = 0.48
		pole.bottom_radius = 0.95
		pole.height = 1.0
		pole.radial_segments = 8
		var pole_mat := StandardMaterial3D.new()
		pole_mat.albedo_color = Color(0.28, 0.22, 0.17)
		pole_mat.roughness = 0.88
		_add_mm(parent, "CanopyMasts", pole, pole_mat, fallback_masts)
	if not ropes.is_empty():
		var cord := BoxMesh.new()
		cord.size = Vector3(1.0, 1.0, 1.0)
		var cord_mat := StandardMaterial3D.new()
		cord_mat.albedo_color = Color(0.42, 0.36, 0.30)
		cord_mat.roughness = 0.92
		_add_mm(parent, "CanopyRopes", cord, cord_mat, ropes)


# Whether a road laid by hand runs within `room` of this spot. No rim, wall or mast stands across a road.
static func on_road(roads: Array, at: Vector2, room: float) -> bool:
	for row: Dictionary in roads:
		var path: Array = row["lay"]["path"]
		for i in path.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(at, Vector2(path[i][0], path[i][1]), Vector2(path[i + 1][0], path[i + 1][1]))
			if at.distance_to(near) < float(row["size"][2]) * 0.5 + room:
				return true
	return false


# A tile of the rim, tilted the way the rim runs between its two ends.
static func _rim_xf(ground: Callable, map, at: Vector2, run: Vector2, out: Vector2) -> Transform3D:
	var a := at - run * 0.5
	var b := at + run * 0.5
	var low := _height(ground, map, a.x, a.y)
	var high := _height(ground, map, b.x, b.y)
	return _oriented_xf(Vector3(at.x, (low + high) * 0.5 + 0.12, at.y), Vector3(run.x, high - low, run.y).normalized(), Vector3(out.x, 0.0, out.y))


# Whether a landing curve comes up to the edge of a deck at `front`.
static func _has_curve(park_data: Dictionary, front: Vector2) -> bool:
	return park_data.get("park_rows", []).any(func(row: Dictionary) -> bool:
		if String(row.get("stamp", "")) != "catch":
			return false
		var f := ParkStamps.frame(row)
		return (f["at"] + f["along"] * f["length"] * 0.5).distance_to(front) < CURVE_JOINS_M)


static func _oriented_xf(origin: Vector3, x_axis: Vector3, z_axis: Vector3) -> Transform3D:
	var xn := x_axis.normalized()
	var zn := z_axis.normalized()
	var yn := zn.cross(xn).normalized()
	if yn.y < 0.0:
		yn = -yn
	xn = yn.cross(zn).normalized()
	return Transform3D(Basis(xn, yn, zn), origin)


static func _add_mm(parent: Node3D, label: String, mesh: Mesh, mat: Material, xfs: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = mm
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)


static func _built_examples(parent: Node3D, map, ground: Callable) -> Array[Callable]:
	if landmark_kind(map) != "sky_island":
		return []
	var holder := Node3D.new()
	holder.name = "World3BuiltExamples"
	parent.add_child(holder)
	# Colliders sit beside HighdraftScenery under stage_root (matching DigScenery._build_pit_swing_frames)
	# so decorative scenery stays collision-free and re-entry never doubles bodies.
	var scenery: Node = parent
	while scenery != null and scenery.name != "HighdraftScenery":
		scenery = scenery.get_parent()
	var stage_root := scenery.get_parent() as Node3D if scenery != null else null
	var col_holder: Node3D = null
	if stage_root != null:
		col_holder = stage_root.get_node_or_null("HighdraftBuiltColliders") as Node3D
		if col_holder == null:
			col_holder = Node3D.new()
			col_holder.name = "HighdraftBuiltColliders"
			stage_root.add_child(col_holder)
		else:
			for old_col in col_holder.get_children():
				col_holder.remove_child(old_col)
				old_col.queue_free()
	return [_sheerlegs.bind(holder, col_holder, map, ground), _cliff_walk.bind(holder, col_holder, map, ground),
		_weavers_houses.bind(holder, map, ground), _ropeway.bind(holder, map, ground)]


static func _sheerlegs(holder: Node3D, col_holder: Node3D, map, ground: Callable) -> void:
	# Piece #1: 40 m timber sheerlegs mast on lookout_mesa east shoulder (all 4 stays grounded, clear of bullwheel & 30 m flight line).
	# Round static colliders on the two splayed legs & rear stiffback so the ball glances off (feet: x 31.2..43.4, z -664.4..-655.0, clear of road & screens).
	var sy: float = _height(ground, map, 34.0, -660.0)
	var legs_node := _place_hd_one(holder, "SheerlegsExample", "hd_sheerlegs_40", Vector3(34.0, sy - 0.55, -660.0), deg_to_rad(-118.0), true)
	if legs_node != null and col_holder != null:
		_add_sheerlegs_colliders(col_holder, legs_node.transform)
	# Piece #2 (capstan, bitts, windlass) live in park_islands.json smash_rows so they break without stopping the ball.


static func _cliff_walk(holder: Node3D, col_holder: Node3D, map, ground: Callable) -> void:
	# Piece #4: Modular cliff plank walk hanging 1.6-3.0 m BELOW the east cliff rim of lookout_mesa.
	# Stairs descend DOWN from the upper rim deck onto the hanging cliff walk (every brace goes down-and-in into rock).
	# Per Islands' catch-net safety rule, static floor box sits ONLY on the deck side of the rim (|x| < 60).
	var rim_n: float = _height(ground, map, 57.5, -694.0)
	var y_top: float = rim_n - 1.35
	var y_low: float = y_top - 2.88
	for row: Array in [
		["hd_walk_deck", 60.4, y_top, -694.0, 0.0],
		["hd_walk_steps", 61.2, y_low, -687.0, PI],
		["hd_walk_straight", 61.2, y_low, -681.0, 0.0],
		["hd_walk_straight_broken", 61.2, y_low, -675.0, 0.0],
		["hd_walk_corner", 61.2, y_low, -669.0, 0.0],
	]:
		var w_node := _place_hd_one(holder, String(row[0]), String(row[0]), Vector3(float(row[1]), float(row[2]), float(row[3])), float(row[4]))
		if w_node != null and String(row[0]) == "hd_walk_deck" and col_holder != null:
			_add_box_collider(col_holder, w_node.transform, Vector3(3.6, 0.28, 8.0), Vector3(-2.2, -0.14, 0.0))


static func _weavers_houses(holder: Node3D, map, ground: Callable) -> void:
	# Piece #5: Three hanging weavers' houses tucked on raked rock braces off the west cliff rim of lookout_mesa,
	# each suspended by two taut hemp ropes reaching up to a mooring bitt on the deck rim.
	for row: Array in [
		["hd_weaver_house_a", -61.8, -682.0, -5.6, 5.8],
		["hd_weaver_house_b", -61.8, -668.0, -5.4, 5.6],
		["hd_weaver_house_c", -61.8, -654.0, -5.0, 5.2],
	]:
		var rim_w: float = _height(ground, map, -58.5, float(row[2]))
		var hy: float = rim_w + float(row[3])
		_place_hd_one(holder, String(row[0]), String(row[0]), Vector3(float(row[1]), hy, float(row[2])), PI, true)
		_place_hd_one(holder, String(row[0]) + "_Bitt", "hd_mooring_bitts", Vector3(-58.8, rim_w - 0.05, float(row[2])), PI * 0.5, true)


static func _ropeway(holder: Node3D, map, ground: Callable) -> void:
	# Piece #6: Taut ropeway cables carrying basket, sacks & cloth bale between lookout_mesa and tram_halt.
	var sy: float = _height(ground, map, 34.0, -660.0)
	var a_top := Vector3(34.0, sy + 33.5, -659.5)
	var bh: float = _height(ground, map, 48.0, -432.0)
	_place_hd_one(holder, "RopewayFarMast", "hd_mast", Vector3(48.0, bh - 0.15, -432.0), 0.0)
	var b_top := Vector3(48.0, bh + 24.4, -432.0)
	var cable_mat := CampSurfaces.resolve(3, "tarred_rope", false)
	var cables: Array[Transform3D] = []
	for offset_x: float in [-1.8, 1.8]:
		var pa := a_top + Vector3(offset_x, 0.0, 0.0)
		var pb := b_top + Vector3(offset_x, 0.0, 0.0)
		var prev := pa
		for s in range(1, 9):
			var t := float(s) / 8.0
			var cur := pa.lerp(pb, t) - Vector3.UP * (4.0 * 9.5 * t * (1.0 - t))
			cables.append(_rope_xf(prev, cur, 0.16))
			prev = cur
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE
	_add_mm(holder, "RopewayExampleCables", box_mesh, cable_mat, cables)
	for load_spec: Array in [
		["hd_ropeway_basket", 0.24, -1.8],
		["hd_ropeway_sacks", 0.50, 1.8],
		["hd_ropeway_bale", 0.72, -1.8],
	]:
		var t := float(load_spec[1])
		var ox := float(load_spec[2])
		var p_load := (a_top + Vector3(ox, 0.0, 0.0)).lerp(b_top + Vector3(ox, 0.0, 0.0), t) - Vector3.UP * (4.0 * 9.5 * t * (1.0 - t))
		_place_hd_one(holder, String(load_spec[0]), String(load_spec[0]), p_load, 0.0)


static func _playable_deck_rects(map) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if map == null or not ("park" in map) or not (map.park is Dictionary):
		return rects
	for r: Dictionary in (map.park as Dictionary).get("park_rows", []):
		if String(r.get("element", "")) not in ["ground", "sky_island", "bowl", "ledge"]:
			continue
		var at: Array = r.get("at", [])
		var sz: Array = r.get("size", [])
		if at.size() < 2 or sz.size() < 3:
			continue
		var cx := float(at[0])
		var cz := float(at[1])
		var hw := maxf(float(sz[0]), float(sz[2])) * 0.5
		rects.append(Rect2(cx - hw, cz - hw, hw * 2.0, hw * 2.0))
	return rects


static func _add_sheerlegs_colliders(parent: Node3D, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = "SheerlegsCol"
	body.transform = xf
	parent.add_child(body)
	var poles := [
		[Vector3(-5.2, 1.15, -0.45), Vector3(0.55, 36.8, 0.32), 0.50],
		[Vector3(5.2, 1.15, 0.45), Vector3(-0.55, 36.8, -0.32), 0.50],
		[Vector3(0.0, 1.15, -10.6), Vector3(0.0, 36.8, -0.55), 0.44],
	]
	for pole: Array in poles:
		var a: Vector3 = pole[0]
		var b: Vector3 = pole[1]
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = float(pole[2])
		cap.height = a.distance_to(b)
		cs.shape = cap
		var up := (b - a).normalized()
		var side := up.cross(Vector3.FORWARD).normalized()
		if side.length() < 0.1:
			side = Vector3.RIGHT
		cs.transform = Transform3D(Basis(side, up, side.cross(up).normalized()), (a + b) * 0.5)
		body.add_child(cs)


static func _add_box_collider(parent: Node3D, xf: Transform3D, sz: Vector3, offset: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "DeckCol"
	body.transform = xf
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	cs.position = offset
	body.add_child(cs)


static func _place_hd_one(parent: Node3D, label: String, asset: String, at: Vector3, yaw_rad: float, shadows := false) -> Node3D:
	var path := HD_DIR + asset + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	inst.name = label
	inst.position = at
	inst.rotation.y = yaw_rad
	CampSurfaces.apply_to_node(inst, 3, false)
	var has_lod1 := ResourceLoader.exists(HD_DIR + asset + "_lod1.glb")
	var has_lod2 := ResourceLoader.exists(HD_DIR + asset + "_lod2.glb")
	for m in inst.find_children("*", "GeometryInstance3D", true, false):
		var gi := m as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if has_lod1:
			gi.visibility_range_end = 45.0
			gi.visibility_range_end_margin = 5.0
	if has_lod1:
		var lod1 := (load(HD_DIR + asset + "_lod1.glb") as PackedScene).instantiate() as Node3D
		lod1.name = label + "_LOD1"
		CampSurfaces.apply_to_node(lod1, 3, false)
		for m in lod1.find_children("*", "GeometryInstance3D", true, false):
			var gi := m as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_begin = 45.0
			gi.visibility_range_begin_margin = 5.0
			gi.visibility_range_end = 135.0 if has_lod2 else 0.0
			gi.visibility_range_end_margin = 10.0
		inst.add_child(lod1)
	if has_lod2:
		var lod2 := (load(HD_DIR + asset + "_lod2.glb") as PackedScene).instantiate() as Node3D
		lod2.name = label + "_LOD2"
		CampSurfaces.apply_to_node(lod2, 3, false)
		for m in lod2.find_children("*", "GeometryInstance3D", true, false):
			var gi := m as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_begin = 135.0
			gi.visibility_range_begin_margin = 10.0
		inst.add_child(lod2)
	parent.add_child(inst)
	return inst


# A big wheel beside every cable that comes down to a deck. It stands square to the cable, on the side away from the road,
# so far out that neither the ball nor the camera behind it passes through its wood. A layout that has a wheel of its own
# there gets no second one.
static func drive_wheels(park_data: Dictionary, height: Callable, sky_below: float) -> Array[Vector2]:
	var seats: Array[Vector2] = []
	var cables: Array = park_data.get("contraption_rows", []).filter(func(row: Dictionary) -> bool: return row.get("kind") == "cable")
	var own: Array = park_data.get("smash_rows", []).filter(func(row: Dictionary) -> bool: return row.has("wheel"))
	for cable: Dictionary in cables:
		var foot := Vector2(cable["from"][0], cable["from"][2])
		if float(cable["from"][1]) - float(height.call(foot.x, foot.y)) > WHEEL_REACH_M \
				or own.any(func(row: Dictionary) -> bool: return foot.distance_to(Vector2(row["wheel"][0], row["wheel"][1])) < WHEEL_NEAR_M):
			continue
		var side := (Vector2(cable["to"][0], cable["to"][2]) - foot).normalized().orthogonal() * WHEEL_OFF_M
		var seat := foot + (side if side.x * foot.x >= 0.0 else -side)
		if absf(seat.x) >= HD_MIN_LINE_CLEAR_M + 8.0 and float(height.call(seat.x, seat.y)) >= sky_below \
				and cables.all(func(row: Dictionary) -> bool: return cable_gap(row, seat) > WHEEL_OFF_M - 0.1):
			seats.append(seat)
	return seats


# How far a spot is from the way a ball takes along a cable, its run-up and its flight off the end included.
static func cable_gap(cable: Dictionary, spot: Vector2) -> float:
	var from := Vector2(cable["from"][0], cable["from"][2])
	var to := Vector2(cable["to"][0], cable["to"][2])
	var way := (to - from).normalized() * WHEEL_RUN_M
	return Geometry2D.get_closest_point_to_segment(spot, from - way, to + way).distance_to(spot)


# Nothing of a big wheel is solid: the ball rolls in under its covers, and the camera with it. So each stands by itself
# and thins as one piece.
static func _place_wheels(parent: Node3D, places: Array[Transform3D]) -> void:
	if places.is_empty() or not ResourceLoader.exists(HD_DIR + "hd_bullwheel.glb"):
		return
	var holder := Node3D.new()
	holder.name = "HdBullwheels"
	parent.add_child(holder)
	for at in places:
		var wheel := (load(HD_DIR + "hd_bullwheel.glb") as PackedScene).instantiate() as Node3D
		CampSurfaces.apply_to_node(wheel, 3, false)
		for view: MeshInstance3D in wheel.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wheel.transform = at
		holder.add_child(wheel)
		HoopFade.attach_drums(wheel, WHEEL_DRUMS)


static func _place_hd_batch(parent: Node3D, group_name: String, asset: String, xfs: Array[Transform3D]) -> void:
	if xfs.is_empty():
		return
	var path := HD_DIR + asset + ".glb"
	if not ResourceLoader.exists(path):
		return
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	CampSurfaces.apply_to_node(inst, 3, false)
	var holder := Node3D.new()
	holder.name = group_name
	parent.add_child(holder)
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	for k in meshes.size():
		var src := meshes[k] as MeshInstance3D
		if src == null or src.mesh == null:
			continue
		var local_xf := _rel_xf(inst, src)
		var baked: Array[Transform3D] = []
		baked.resize(xfs.size())
		for i in xfs.size():
			baked[i] = xfs[i] * local_xf
		var mesh_copy := src.mesh.duplicate() as Mesh
		for s in mesh_copy.get_surface_count():
			var ov := src.get_surface_override_material(s)
			if ov != null:
				mesh_copy.surface_set_material(s, ov)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_copy
		mm.instance_count = baked.size()
		for i in baked.size():
			mm.set_instance_transform(i, baked[i])
		var view := MultiMeshInstance3D.new()
		view.name = "%s_%d" % [asset, k]
		view.multimesh = mm
		view.set_meta("placements", baked)
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if src.material_override != null:
			view.material_override = src.material_override
		holder.add_child(view)
	inst.free()


static func _rel_xf(root_node: Node, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _rope_xf(a: Vector3, b: Vector3, thick: float) -> Transform3D:
	var span := b - a
	var dist := maxf(span.length(), 0.01)
	var dir := span / dist
	var ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var side := dir.cross(ref).normalized()
	var up := side.cross(dir).normalized()
	return Transform3D(Basis(side * thick, up * thick, dir * dist), (a + b) * 0.5)


static func _island_col_y(recipe: String, lx: float, lz: float, cache: Dictionary) -> float:
	if not cache.has(recipe):
		var tm: TriangleMesh = null
		var path := "res://assets/models/park/%s.glb" % recipe
		if ResourceLoader.exists(path):
			var sc := (load(path) as PackedScene).instantiate()
			# Raycast the visible deck mesh (not the wider -col box) so plinths never overhang tapered cliffs.
			var deck := sc.find_child(recipe, true, false) as MeshInstance3D
			if deck == null:
				deck = sc.find_child(recipe + "-col", true, false) as MeshInstance3D
			if deck != null and deck.mesh != null:
				tm = TriangleMesh.new()
				tm.create_from_faces(deck.mesh.get_faces())
			sc.free()
		cache[recipe] = tm
	var mesh: TriangleMesh = cache[recipe]
	if mesh == null:
		return NAN
	var hit := mesh.intersect_ray(Vector3(lx, 20.0, lz), Vector3.DOWN)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN


static func _launch_beacons(root: Node3D, map, ground: Callable) -> void:
	var beacon := _mesh("sky_mooring_beacon.glb", "SkyMooringBeacon")
	if beacon == null or not ("park" in map) or not (map.park is Dictionary):
		return
	var placed: Array[Transform3D] = []
	var pads: Array[Transform3D] = []
	var col_cache := {}
	for row: Dictionary in (map.park as Dictionary).get("park_rows", []):
		var elem := String(row.get("element", ""))
		var sz: Array = row.get("size", [0.0, 0.0, 0.0])
		if sz.size() < 3:
			continue
		var w := float(sz[0])
		var h := float(sz[1])
		var d := float(sz[2])
		var is_isle := elem == "sky_island" and h >= 10.0 and d <= 60.0 and w >= 18.0
		var is_lip := elem == "kicker" and h >= 2.0 and d <= 100.0 and w >= 10.0
		if not is_isle and not is_lip:
			continue
		var at := Vector2(float(row["at"][0]), float(row["at"][1]))
		var yaw := deg_to_rad(float(row.get("yaw_deg", 0.0)))
		var fwd := Vector2(sin(yaw), cos(yaw))
		var right := Vector2(cos(yaw), -sin(yaw))
		if is_isle and row.get("y") != null and String(row.get("recipe", "")) != "":
			var recipe := String(row["recipe"])
			var base_y := float(row["y"])
			var origin_z := float((ParkRecipes.ride_frame(row)["origin"] as Vector3).z)
			var stations := [w - 10.0]
			var flank_x := clampf(d * 0.28, 6.0, 8.2)
			for lz: float in stations:
				for side in [-1.0, 1.0]:
					var lx := 0.0
					var dy := NAN
					for k: float in [1.0, 0.88, 0.76, 0.64]:
						lx = flank_x * k * float(side)
						var c := _island_col_y(recipe, lx, lz, col_cache)
						if is_nan(c):
							continue
						# Every corner of the 1.25m flared stone plinth must sit solidly on visible rock.
						var ok := true
						for off: Vector2 in [Vector2(1.25, 0), Vector2(-1.25, 0), Vector2(0, 1.25), Vector2(0, -1.25)]:
							var rim := _island_col_y(recipe, lx + off.x, lz + off.y, col_cache)
							if is_nan(rim) or c - rim > 0.65:
								ok = false
								break
						if ok:
							dy = c
							break
					if is_nan(dy):
						continue
					var wp := at + fwd * (origin_z + lz) + right * lx
					var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 1.15)
					placed.append(Transform3D(basis, Vector3(wp.x, base_y + dy - 0.35, wp.y)))
			# Frame both landing entry and launch crest with contrasting metal-rimmed pads aligned to the deck slope.
			for pad_lz: float in [clampf(w * 0.30, 11.0, 15.0), w - 10.0]:
				var pc := _island_col_y(recipe, 0.0, pad_lz, col_cache)
				var px1 := _island_col_y(recipe, 1.6, pad_lz, col_cache)
				var px0 := _island_col_y(recipe, -1.6, pad_lz, col_cache)
				var pz1 := _island_col_y(recipe, 0.0, pad_lz + 1.6, col_cache)
				var pz0 := _island_col_y(recipe, 0.0, pad_lz - 1.6, col_cache)
				if is_nan(pc) or is_nan(px1) or is_nan(px0) or is_nan(pz1) or is_nan(pz0):
					continue
				var tx := Vector3(3.2, px1 - px0, 0.0).normalized()
				var tz := Vector3(0.0, pz1 - pz0, 3.2).normalized()
				var up := tz.cross(tx).normalized()
				# Build orthonormal slope basis cleanly in local space then rotate by island yaw.
				var rx := up.cross(Vector3.BACK).normalized()
				var rz := rx.cross(up).normalized()
				var pbasis := Basis(Vector3.UP, yaw) * Basis(rx, up, rz)
				var pwp := at + fwd * (origin_z + pad_lz)
				pads.append(Transform3D(pbasis, Vector3(pwp.x, base_y + pc + 0.12, pwp.y)))
			continue
		var half_w := minf(w * 0.5 + 2.6, 16.0) if is_lip else clampf(w * 0.30, 8.5, maxf(8.5, d * 0.5 - 4.4))
		var lead := d * (0.28 if is_isle else 0.15)
		var deck_y := _height(ground, map, at.x, at.y)
		for side in [-1.0, 1.0]:
			var pos: Vector2 = at + fwd * lead + right * (half_w * float(side))
			var y := _height(ground, map, pos.x, pos.y)
			# Require the beacon and a 3 m collar all round to sit solidly on stone.
			if absf(y - deck_y) > 7.5:
				continue
			var on_rim := false
			for off: Vector2 in [Vector2(3.0, 0), Vector2(-3.0, 0), Vector2(0, 3.0), Vector2(0, -3.0)]:
				var near_y := _height(ground, map, pos.x + off.x, pos.y + off.y)
				if absf(near_y - y) > 1.2:
					on_rim = true
					break
			if on_rim:
				continue
			var scale := 1.25 if is_isle else 1.05
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
			placed.append(Transform3D(basis, Vector3(pos.x, y - 0.18, pos.y)))
	_multi(root, "LaunchBeacons", beacon, placed)
	_landing_pads(root, pads)


static func _landing_pads(root: Node3D, pads: Array[Transform3D]) -> void:
	if pads.is_empty():
		return
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(8.6, 8.6)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.015);
	float outer = 1.0 - smoothstep(0.94 - aa, 0.96 + aa, r);
	float bezel = smoothstep(0.76 - aa, 0.78 + aa, r) * (1.0 - smoothstep(0.92 - aa, 0.94 + aa, r));
	float cyan_ring = smoothstep(0.66 - aa, 0.69 + aa, r) * (1.0 - smoothstep(0.73 - aa, 0.76 + aa, r));
	float inner_ring = smoothstep(0.36 - aa, 0.39 + aa, r) * (1.0 - smoothstep(0.42 - aa, 0.45 + aa, r));
	float plate = 1.0 - smoothstep(0.74 - aa, 0.78 + aa, r);
	// Forward chevron notches pointing toward the next island (+Z -> UV.y < 0.5).
	float chev = smoothstep(0.08, 0.0, abs(abs(p.x) * 0.78 - (p.y + 0.16))) * step(0.18, r) * (1.0 - step(0.56, r)) * step(-0.22, p.y);
	vec3 iron = vec3(0.20, 0.19, 0.18);
	vec3 ochre_brass = vec3(0.68, 0.54, 0.30);
	vec3 linen_mark = vec3(0.78, 0.72, 0.58);
	vec3 col = mix(vec3(0.26, 0.23, 0.19), iron, bezel);
	col = mix(col, ochre_brass, max(inner_ring * 0.85, chev * 0.90));
	col = mix(col, linen_mark, cyan_ring * 0.85);
	ALBEDO = col;
	EMISSION = ochre_brass * max(inner_ring * 0.08, chev * 0.14);
	ROUGHNESS = mix(0.82, 0.52, max(bezel, cyan_ring));
	METALLIC = mix(0.18, 0.55, max(bezel, inner_ring));
	ALPHA = clamp(outer * max(max(plate * 0.62, bezel * 0.94), max(cyan_ring * 0.98, max(inner_ring * 0.88, chev * 0.90))), 0.0, 1.0);
}
"""
	mat.shader = sh
	mesh.material = mat
	_multi(root, "LandingPads", mesh, pads)


static func _seated(root: Node3D, label: String, mesh: Mesh, rows: Array, map, ground: Callable) -> MultiMeshInstance3D:
	if mesh == null or rows.is_empty():
		return null
	var placed: Array[Transform3D] = []
	for row in rows:
		var at := Vector2(float(row[0]), float(row[1]))
		var y := _height(ground, map, at.x, at.y)
		for k in 4:
			y = minf(y, _height(ground, map, at.x + cos(k * PI * 0.5) * 6.0, at.y + sin(k * PI * 0.5) * 6.0))
		var basis := Basis(Vector3.UP, deg_to_rad(float(row[2]))).scaled(Vector3.ONE * float(row[3]))
		placed.append(Transform3D(basis, Vector3(at.x, y, at.y)))
	return _multi(root, label, mesh, placed)


static func _tramways(root: Node3D, state: Node, map, ground: Callable, dress: Dictionary) -> void:
	var ends: Array = dress.get("tram_ends", [])
	var haul: Array = dress.get("haul_line", [])
	if ends.is_empty() and haul.is_empty():
		return
	var tower := _mesh("w3_tram_tower.glb", "TramTower")
	var bucket := _mesh("w3_ore_bucket.glb", "OreBucket")
	if tower == null or bucket == null:
		return
	var towers: Array[Transform3D] = []
	var cables := {}
	for row: Dictionary in (map.park as Dictionary).get("contraption_rows", []):
		if String(row.get("kind", "")) == "cable":
			cables[String(row["id"])] = row
	for pick in ends:
		var row: Dictionary = cables.get(String(pick[0]), {})
		if row.is_empty():
			continue
		var from := Vector3(float(row["from"][0]), float(row["from"][1]), float(row["from"][2]))
		var to := Vector3(float(row["to"][0]), float(row["to"][1]), float(row["to"][2]))
		var dir := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
		var tip := from if int(pick[1]) == 0 else to
		var end := tip + (dir * (-1.0 if int(pick[1]) == 0 else 1.0)) * TOWER_OUT
		var g := _height(ground, map, end.x, end.z)
		var lift := clampf((tip.y - g) / TOWER_SHEAVE, 0.5, 3.5)
		towers.append(Transform3D(Basis(Vector3.UP, atan2(-dir.z, dir.x)).scaled(Vector3(1.0, lift, 1.0)), Vector3(end.x, g, end.z)))
	var rope: Array[Vector3] = []
	for k in haul.size():
		var at := Vector3(float(haul[k][0]), 0.0, float(haul[k][1]))
		at.y = _height(ground, map, at.x, at.z)
		var next: Array = haul[mini(k + 1, haul.size() - 1)]
		var prev: Array = haul[maxi(k - 1, 0)]
		var dir := Vector3(float(next[0]) - float(prev[0]), 0.0, float(next[1]) - float(prev[1])).normalized()
		var basis := Basis(Vector3.UP, atan2(-dir.z, dir.x))
		towers.append(Transform3D(basis, at))
		var sheave := at + Vector3.UP * TOWER_SHEAVE + basis * Vector3(0.0, 0.0, HAUL_OFFSET)
		if not rope.is_empty():
			var span := _sag(rope[-1], sheave, 8)
			span.remove_at(0)
			rope.append_array(span)
		else:
			rope.append(sheave)
	_multi(root, "TramTowers", tower, towers)
	trestles(root, "TramTrestles", tower, towers, TOWER_FEET, map.sky_below())
	if rope.size() < 2:
		return
	root.add_child(_line_view("HaulRope", [rope], ROPE_WIDTH * 2.0, ROPE_COLOUR, 0.06))
	var count := BUCKETS_PER_LINE * (haul.size() - 1)
	var cable := HighdraftFx.HaulRope.new(rope)
	var hung: Array[Transform3D] = []
	for k in count:
		hung.append(Transform3D(Basis.IDENTITY, cable.along((k + 0.5) / float(count))))
	var view := _multi(root, "OreBuckets", bucket, hung)
	if view == null:
		return
	view.custom_aabb = view.custom_aabb.grow(40.0)
	state.buckets.append({"rope": cable, "view": view})


static func _rods(root: Node3D, state: Node, map, ground: Callable, dress: Dictionary) -> void:
	var mesh := _mesh("w3_lightning_rod.glb", "LightningRod")
	if mesh == null:
		return
	var placed: Array[Transform3D] = []
	var lines: Array = []
	for row in dress.get("rods", []):
		var at := Vector3(float(row[0]), 0.0, float(row[1]))
		at.y = _height(ground, map, at.x, at.z)
		var scale := float(row[3])
		placed.append(Transform3D(Basis(Vector3.UP, deg_to_rad(float(row[2]))).scaled(Vector3.ONE * scale), at))
		var tip := at + Vector3.UP * ROD_TIP * scale
		var stake := Vector3(float(row[4]), 0.0, float(row[5]))
		stake.y = _height(ground, map, stake.x, stake.z)
		lines.append(_sag(tip + Vector3.DOWN * 3.0 * scale, stake, 10))
		state.rods.append({"tip": tip, "ground": stake})
	var field: Dictionary = dress.get("field", {})
	for x in field.get("x", []):
		for z in field.get("z", []):
			var at := Vector3(float(x), 0.0, float(z))
			at.y = _height(ground, map, at.x, at.z)
			var scale := float(field["scale"])
			placed.append(Transform3D(Basis(Vector3.UP, deg_to_rad(fmod(float(x) * 7.0 + float(z) * 3.0, 360.0))).scaled(Vector3.ONE * scale), at))
			state.rods.append({"tip": at + Vector3.UP * ROD_TIP * scale, "ground": at})
	_multi(root, "GroundingRods", mesh, placed)
	trestles(root, "RodTrestles", mesh, placed, ROD_FEET, map.sky_below())
	if not lines.is_empty():
		root.add_child(_line_view("GroundingLines", lines, 0.22, GROUNDING_COLOUR, 0.4))


# Four leaning legs, ringed and cross-braced, under each of `placed` that stands lower than the net at `sky`, in the
# steel of `mesh`. `feet` is half the spread of that mesh's own feet.
static func trestles(root: Node3D, label: String, mesh: Mesh, placed: Array[Transform3D], feet: Vector2, sky: float) -> void:
	var under: Array[Transform3D] = []
	var deep := 0.0
	var wide := 0.0
	for at in placed:
		if at.origin.y < sky and at.origin.y > TRESTLE_FOOT_Y:
			under.append(Transform3D(at.basis.orthonormalized(), at.origin))
			deep = maxf(deep, at.origin.y - TRESTLE_FOOT_Y)
			wide = maxf(wide, at.basis.x.length())
	if under.is_empty():
		return
	var steel := SurfaceTool.new()
	steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	steel.set_color(_foot_colour(mesh))
	var bays := ceili(deep / TRESTLE_BAY_M)
	for k in bays:
		var top := _trestle_ring(feet * wide, deep * k / bays)
		var low := _trestle_ring(feet * wide, deep * (k + 1) / bays)
		for i in 4:
			var j := (i + 1) % 4
			_strut(steel, top[i], low[i], 0.42)
			_strut(steel, top[i], top[j], 0.24)
			_strut(steel, top[i] if k % 2 == 0 else top[j], low[j] if k % 2 == 0 else low[i], 0.2)
	var trestle := steel.commit()
	trestle.surface_set_material(0, mesh.surface_get_material(0))
	_multi(root, label, trestle, under)


static func _trestle_ring(feet: Vector2, down: float) -> Array[Vector3]:
	var half := feet + TRESTLE_LEAN * down
	return [Vector3(half.x, -down, half.y), Vector3(-half.x, -down, half.y), Vector3(-half.x, -down, -half.y), Vector3(half.x, -down, -half.y)]


# A square bar from a to b, open at its ends.
static func _strut(steel: SurfaceTool, a: Vector3, b: Vector3, thick: float) -> void:
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.8 else Vector3.RIGHT).normalized()
	var up := side.cross(along)
	for k in 4:
		var out := side.rotated(along, k * PI * 0.5)
		var next := up.rotated(along, k * PI * 0.5)
		var p := (out + next) * thick * 0.5
		var q := (out - next) * thick * 0.5
		steel.set_normal(out)
		for v: Vector3 in [a + p, b + p, b + q, a + p, b + q, a + q]:
			steel.add_vertex(v)


# The colour a mesh wears where it meets the ground.
static func _foot_colour(mesh: Mesh) -> Color:
	var arrays := mesh.surface_get_arrays(0)
	var colours = arrays[Mesh.ARRAY_COLOR]
	if colours == null:
		return Color.WHITE
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var sum := Color(0.0, 0.0, 0.0, 0.0)
	var count := 0
	for i in points.size():
		if points[i].y > 0.5 and points[i].y < 5.0:
			sum += colours[i]
			count += 1
	return sum / count if count > 0 else Color.WHITE


static func _sag(a: Vector3, b: Vector3, segments: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var span := Vector2(b.x - a.x, b.z - a.z).length()
	for k in segments + 1:
		var t := float(k) / segments
		out.append(a.lerp(b, t) + Vector3.DOWN * span * 0.04 * 4.0 * t * (1.0 - t))
	return out


static func _line_view(label: String, lines: Array, width: float, colour: Color, metal: float) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for line in lines:
		for i in (line as Array).size() - 1:
			var a: Vector3 = line[i]
			var b: Vector3 = line[i + 1]
			var along := (b - a).normalized()
			var side := along.cross(Vector3.UP).normalized()
			if side.length() < 0.5:
				side = Vector3.RIGHT
			for across in [side, along.cross(side).normalized()]:
				var off: Vector3 = across * width * 0.5
				var normal: Vector3 = along.cross(across).normalized()
				for p in [a - off, b - off, b + off, a - off, b + off, a + off]:
					vertices.append(p)
					normals.append(normal)
					colors.append(colour)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.7
	material.metallic = metal
	preload("res://src/presentation/world23_chunk_craft.gd").enrich_standard_pbr(material, 0.35, 0.40)
	mesh.surface_set_material(0, material)
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	GraphicsPreset.register_scenery(view)
	return view


static func _kite_rings(root: Node3D, state: Node) -> void:
	if state.thermals.is_empty():
		return
	var mesh := _mesh("w3_kite_ring.glb", "KiteRing")
	if mesh == null:
		return
	var placed: Array[Transform3D] = []
	for thermal in state.thermals:
		var base: Vector3 = thermal["base"]
		var scale := (float(thermal["radius"]) + 1.5) / RING_RADIUS
		var h := RING_FIRST
		while h <= float(thermal["height"]) - 12.0:
			var xf := Transform3D(Basis(Vector3.UP, h * 0.05).scaled(Vector3.ONE * scale), base + Vector3.UP * h)
			state.rings.append({"index": placed.size(), "rest": xf, "spin": 0.25 + 0.05 * float(placed.size() % 3)})
			placed.append(xf)
			h += RING_STEP
	var view := _multi(root, "KiteRings", mesh, placed)
	if view == null:
		state.rings.clear()
		return
	view.custom_aabb = view.custom_aabb.grow(4.0)
	for ring in state.rings:
		ring["view"] = view


static func _gypsum(root: Node3D, state: Node, spec: Dictionary) -> void:
	var mesh := _mesh("sky_cloud.glb", "CloudHull")
	if mesh == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7_490_005
	var placed: Array[Transform3D] = []
	var reach := float(spec["reach"])
	for k in int(spec["count"]):
		var t := float(k) / float(spec["count"])
		var edge := Vector2(-reach + 4.0 * reach * fposmod(t * 4.0, 1.0) * 0.5, -reach)
		match int(t * 4.0):
			1:
				edge = Vector2(reach, -reach + 2.0 * reach * fposmod(t * 4.0, 1.0))
			2:
				edge = Vector2(reach - 2.0 * reach * fposmod(t * 4.0, 1.0), reach)
			3:
				edge = Vector2(-reach, reach - 2.0 * reach * fposmod(t * 4.0, 1.0))
		var wide := rng.randf_range(1.4, 2.6)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(wide, rng.randf_range(0.7, 1.1), wide))
		placed.append(Transform3D(basis, Vector3(edge.x + rng.randf_range(-30.0, 30.0), float(spec["y"]) + rng.randf_range(-3.0, 3.0),
			edge.y + rng.randf_range(-30.0, 30.0))))
	state.gypsum = _multi(root, "GypsumSea", mesh, placed)
	if state.gypsum != null:
		state.gypsum.custom_aabb = state.gypsum.custom_aabb.grow(float(spec["rise"]) + 1.0)
		state.gypsum.set_meta("rise", float(spec["rise"]))


# The four machines travel with the ball. Over an open net they look like places to go to that never come closer, so a
# park with a net leaves them out.
static func _sky_pieces(parent: Node3D, drop := 0.0, machines := true) -> Node3D:
	var sky := Node3D.new()
	sky.name = "Sky"
	parent.add_child(sky)
	sky.position.y = drop
	if not machines:
		return sky
	var craft := preload("res://src/presentation/world23_chunk_craft.gd")
	var deck := MeshInstance3D.new()
	deck.name = "CloudPlane"
	deck.mesh = craft.get_cloud_sea_mesh(CLOUD_DECK_SIZE)
	deck.position = Vector3(0.0, CLOUD_DECK_Y, 0.0)
	deck.material_override = craft.build_cloud_sea_material(_cloud_material().albedo_texture, LOOK["cloud"], LOOK["fill"])
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.add_child(deck)
	return sky


# Only the net has an open view of the low offshore rocks. The parks have
# solid ground over this whole ring and their own banks at each shelf.
static func _offshore(sky: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7_310_006
	var clouds: Array[Transform3D] = []
	for k in 36:
		var angle := TAU * k / 36.0 + rng.randf_range(-0.05, 0.05)
		var reach := rng.randf_range(250.0, 560.0)
		var wide := rng.randf_range(1.6, 3.0)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(wide, 1.0, wide))
		clouds.append(Transform3D(basis, Vector3(cos(angle) * reach, -26.0, sin(angle) * reach)))
	_multi(sky, "CloudDeck", _mesh("sky_cloud.glb", "CloudHull"), clouds)
	var mesas: Array[Transform3D] = []
	for k in 7:
		var angle := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
		var reach := rng.randf_range(SKY_RING, SKY_RING + 80.0)
		var scale := rng.randf_range(2.0, 3.2)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(scale, scale, scale))
		mesas.append(Transform3D(basis, Vector3(cos(angle) * reach, -50.0, sin(angle) * reach)))
	_multi(sky, "DistantMesas", _mesh("sky_mesa.glb", "MesaHull"), mesas)


static func _cloud_material() -> StandardMaterial3D:
	if _cloud != null:
		return _cloud
	_start_cloud()
	WorkerThreadPool.wait_for_task_completion(_cloud_task)
	_cloud_task = -1
	_cloud = StandardMaterial3D.new()
	_cloud.albedo_texture = ImageTexture.create_from_image(_cloud_image)
	_cloud_image = null
	_cloud.uv1_scale = Vector3(6.0, 6.0, 1.0)
	_cloud.roughness = 1.0
	_cloud.metallic_specular = 0.0
	return _cloud


static func _start_cloud() -> void:
	if _cloud == null and _cloud_task < 0:
		_cloud_task = WorkerThreadPool.add_task(_bake_cloud, false, "Highdraft cloud deck")


static func _bake_cloud() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 7_310_032
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var image := noise.get_seamless_image(256, 256)
	image.convert(Image.FORMAT_RGB8)
	var cream: Color = LOOK["cloud"]
	var shade := cream.lerp(LOOK["fill"], 0.6)
	for y in image.get_height():
		for x in image.get_width():
			image.set_pixel(x, y, shade.lerp(cream, smoothstep(0.3, 0.7, image.get_pixel(x, y).r)))
	image.generate_mipmaps()
	_cloud_image = image


static func _landmark(parent: Node3D, file: String, hull: String, label: String, degrees: float, reach: float, base_y: float, scale: float) -> void:
	var angle := deg_to_rad(degrees)
	var xf := Transform3D(Basis(Vector3.UP, angle + PI * 0.5).scaled(Vector3.ONE * scale), Vector3(cos(angle) * reach, base_y, sin(angle) * reach))
	if file.begins_with("hd_"):
		var path := HD_DIR + file
		if not ResourceLoader.exists(path):
			return
		var sc := (load(path) as PackedScene).instantiate() as Node3D
		sc.name = label
		sc.transform = xf
		CampSurfaces.apply_to_node(sc, 3, false)
		for m in sc.find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			GraphicsPreset.register_scenery(m as GeometryInstance3D)
		parent.add_child(sc)
		return
	var mesh := _mesh(file, hull)
	if mesh == null:
		return
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.transform = xf
	parent.add_child(view)
	GraphicsPreset.register_scenery(view)


class Updater extends Node3D:
	var player = null
	var anchors: Array[Dictionary] = []
	var thermals: Array[Dictionary] = []
	var rings: Array[Dictionary] = []
	var buckets: Array[Dictionary] = []
	var rods: Array[Dictionary] = []
	var gypsum: MultiMeshInstance3D
	var banks: ShaderMaterial
	var fleet: ShaderMaterial
	var fx: Node3D
	var sky: Node3D
	var net: MeshInstance3D
	var valley_root: Node3D
	var fronts: Dictionary[Vector2, Node3D] = {}
	var secret_lamp_mat: StandardMaterial3D
	var shelter_hinge: Node3D
	var shelter_clank: AudioStreamPlayer3D
	var _secret_t := 0.0
	var _shelter_was_closed := false
	var _contraptions: Node
	var _on_built: Callable

	func reset_fronts(events) -> void:
		if fronts.is_empty():
			return
		for front: Node3D in fronts.values():
			front.show()
		if not events.world_fact.is_connected(_open_front):
			events.world_fact.connect(_open_front)

	func _open_front(kind: String, at: Vector3) -> void:
		if kind == "wall_crumbled" and is_visible_in_tree():
			var front := fronts.get(Vector2(at.x, at.z)) as Node3D
			if front != null:
				front.hide()

	func attach_contraptions(c: Node, handler: Callable) -> void:
		if c == _contraptions and is_instance_valid(_contraptions):
			return
		_detach_contraptions()
		if c == null or not is_instance_valid(c):
			return
		_contraptions = c
		_on_built = handler
		if c.has_signal("item_built") and not c.item_built.is_connected(_handle_built):
			c.item_built.connect(_handle_built)

	func _handle_built(kind: String, item: Dictionary) -> void:
		if _on_built.is_valid():
			_on_built.call(kind, item)

	func _detach_contraptions() -> void:
		if is_instance_valid(_contraptions) and _contraptions.has_signal("item_built") and _contraptions.item_built.is_connected(_handle_built):
			_contraptions.item_built.disconnect(_handle_built)
		_contraptions = null
		_on_built = Callable()

	func _exit_tree() -> void:
		_detach_contraptions()

	# Tiring air rises slower and thins out.
	func _show_air(row: Dictionary) -> void:
		var shown: float = row["air"].shown
		if shown == 1.0 and row.get("shown", 1.0) == 1.0:
			return
		row["shown"] = shown
		for part: Node in row["air_view"].find_children("*", "", true, false):
			if part is AnimationPlayer:
				part.speed_scale = shown
			elif part is GeometryInstance3D:
				part.set_instance_shader_parameter("shown", shown)
				part.set_instance_shader_parameter("lag_s", row["air"].lag_s)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var cam := get_viewport().get_camera_3d()
		var kit = player.kit if player != null and "kit" in player else null
		var ball := Vector3.INF
		if player != null and is_instance_valid(player):
			ball = player.shown_position() if player.has_method("shown_position") else player.global_position
		for row in anchors:
			var eye: Node3D = row["eye"]
			if cam != null:
				var toward := cam.global_position - eye.global_position
				eye.global_rotation.y = atan2(toward.x, toward.z)
			_set_anchor(row, _anchor_state(row, kit))
		for row in thermals:
			var base: Vector3 = row["base"]
			var inside: bool = ball != Vector3.INF and Vector2(ball.x - base.x, ball.z - base.z).length() <= float(row["radius"]) \
				and ball.y >= base.y and ball.y <= base.y + float(row["height"])
			var want := "occupied" if inside else "idle"
			if want != row["state"] and row["player"] != null:
				(row["player"] as AnimationPlayer).play(want, 0.15)
			row["state"] = want
			_show_air(row)
		if sky != null and ball != Vector3.INF:
			sky.position = Vector3(ball.x, sky.position.y, ball.z)
		if net != null:
			net.step(delta, ball)
		if fx != null:
			fx.step(delta, ball)
		_secret_t += delta
		if secret_lamp_mat != null:
			var pulse := 0.15 if fposmod(_secret_t, 1.1) > 0.42 else 1.0
			FlashGuard.set_emission(secret_lamp_mat, 0.85, 4.4 * pulse)
		if shelter_hinge != null and shelter_hinge.is_visible_in_tree():
			var gust := sin(_secret_t * 2.1) * 0.55 + sin(_secret_t * 5.3) * 0.22
			var angle := clampf(gust, -0.05, 1.05)
			shelter_hinge.rotation.y = -angle
			var closed := angle <= 0.02
			if closed and not _shelter_was_closed and shelter_clank != null and not shelter_clank.playing:
				if ball != Vector3.INF and ball.distance_to(shelter_hinge.global_position) < 75.0:
					shelter_clank.play()
			_shelter_was_closed = closed

	func _anchor_state(row: Dictionary, kit) -> String:
		if kit == null:
			return "idle"
		var foot: Vector3 = row["foot"]
		var eye_at := foot + Vector3.UP * EYE_HEIGHT
		if kit.line_state != Augments.LINE_IDLE and (kit.anchor as Vector3).distance_to(eye_at) < 4.0:
			return "attached"
		var aim: Dictionary = kit.aim
		if aim.get("state", Augments.AIM_NONE) != Augments.AIM_NONE:
			var point: Vector3 = aim["point"]
			if Vector2(point.x - foot.x, point.z - foot.z).length() <= ANCHOR_REACH and point.y >= foot.y - 1.0 and point.y <= foot.y + float(row["height"]) + 3.0:
				return "ready"
		return "idle"

	func _set_anchor(row: Dictionary, want: String) -> void:
		if want == row["state"]:
			return
		row["state"] = want
		if row["player"] != null:
			(row["player"] as AnimationPlayer).play(want, 0.15)
		for collar in row["collars"]:
			(collar as AnimationPlayer).play("open" if want == "idle" else "close", 0.1)
