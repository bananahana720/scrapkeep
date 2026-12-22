extends Node3D

# Real ground from a park's edge to the horizon: a collar that meets the park's own rim and
# two wider rings the parks of one world share. tools/far_land.py makes the shapes and maps.
# Every ring is cut into slices and only those in view are drawn. One bundle a park (tools/far_bundle.py)
# loads and unpacks on a worker thread with the park. No collision, no shadows.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const RockBeds := preload("res://src/core/rock_beds.gd")

const NAME := "FarLand"
const DIR := "res://assets/far/"
const LAND := "res://assets/shaders/far_land.gdshader"
# The scans and where in their width the sun stands (tools/far_sky.py prints it).
const SKIES := {"dawn": 0.6068, "morning": 0.5972, "noon": 0.5951, "afternoon": 0.6003, "golden": 0.6383, "dusk": 0.6012, "evening": 0.6}
# The last light over Camp, after its own sun has left the ground.
const LATE := {"rotation": Vector3(-4.0, 110.0, 0.0), "colour": Color("ff8f4e"), "energy": 1.9}
# land: the world's shared rings, turned by quarter turns and set at a height to suit the park.
# home: where the middle of the place lies. sun: a sun of its own, where the place itself is already in shade.
# Without land a park is closed all round, and only its openings show sky.
# beds: the rock is the country of src/core/rock_beds.gd. lake: height of the drowned valley's water on that land. sea: height of the cloud sea.
const ROWS := {
	"park_dam": {"land": "plateau", "sky": "dawn", "beds": true, "lake": 124.0},
	"park_flume": {"land": "plateau", "sky": "morning", "turn": 1, "y": -92.0, "beds": true, "lake": 124.0},
	"park_pit": {"land": "mine", "sky": "noon", "mined": true},
	"park_sinkhole": {"sky": "afternoon"},
	"park_islands": {"land": "high", "sky": "golden", "sea": -330.0},
	"park_crown": {"land": "high", "sky": "dusk", "turn": 1, "sea": -300.0},
	"hole": {"land": "plateau", "sky": "golden", "y": -162.0, "beds": true, "lake": 124.0},
	"camp": {"land": "plateau", "sky": "evening", "y": -150.0, "beds": true, "home": Vector3(3000.0, 0.0, 3000.0), "sun": LATE},
}
# Each ring's half width, its first layer of shape (slopes, open sky, shore), its sun layer in the park's own file
# and its marks: washes and tracks, or in mining country spoil at 0 and lava at 1.
const LEVELS := {"Collar": [1400.0, 2, 6, 7], "Near": [3072.0, 0, 1, 4], "Wide": [12288.0, 0, 0, 4]}

var _bundle := ""
var _files := {}
var _maps := {}
var _unpacking := -1
var _row: Dictionary
var _map := ""
var _paints: Array[ShaderMaterial] = []
var _slices: Array[MeshInstance3D] = []
var _environment: Environment
var _seen := []
var _guests: Array[MeshInstance3D] = []


# `guests` are views of the place's own that stand out there, drawn in this land's light and air.
static func stand(stage_root: Node3D, map: String, environment: Environment, guests: Array[MeshInstance3D] = []) -> void:
	if not ROWS.has(map) or stage_root == null or stage_root.get_node_or_null(NAME) != null:
		for view in guests:
			view.free()
		return
	var land: Node3D = new()
	land.name = NAME
	stage_root.add_child(land)
	land._guests = guests
	land.start(map, environment)


func start(map: String, environment: Environment) -> void:
	_map = map
	_row = ROWS[map]
	_environment = environment
	var path := DIR + map + ".tres"
	if ResourceLoader.exists(path):
		BackgroundLoads.request(path)
		_bundle = path


# What a map's far land is loaded from, for whoever means to have it in hand early.
static func files(map: String) -> Array[String]:
	return [DIR + map + ".tres"]


func is_ready() -> bool:
	return not _paints.is_empty()


func _process(_delta: float) -> void:
	if not is_ready():
		if _bundle.is_empty():
			return
		if _unpacking < 0:
			if BackgroundLoads.status(_bundle) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
			_take()
			_unpacking = WorkerThreadPool.add_task(_unpack.bind(_files, _maps), false, "far land maps")
		if not WorkerThreadPool.is_task_completed(_unpacking):
			return
		finish()
	follow_light()


# Taken here: the unpacking runs on a worker, and loads belong to the main thread.
func _take() -> void:
	var bundle := BackgroundLoads.take(_bundle)
	_files = bundle.get_meta("files") if bundle != null else {}


# Pictures become grey tiles on the card, one byte a pixel. The horizon's four quarters become one.
static func _unpack(files: Dictionary, into: Dictionary) -> void:
	for key: String in files:
		if not key.ends_with("_maps"):
			continue
		if key == "sky_maps":
			into[key] = _round(files[key])
			continue
		var tiles: Array[Image] = []
		for picture: Image in files[key]:
			var across := 2 if key in ["own_maps", "sea_maps"] else 1
			var side := picture.get_width() / across
			for i in across * across:
				var tile := picture.get_region(Rect2i(i % across * side, i / across * side, side, side))
				tile.convert(Image.FORMAT_L8)
				tile.generate_mipmaps()
				tiles.append(tile)
		var stack := Texture2DArray.new()
		stack.create_from_images(tiles)
		into[key] = stack


static func _round(quarters: Array) -> ImageTexture:
	var size: Vector2i = quarters[0].get_size()
	var whole := Image.create_empty(size.x * quarters.size(), size.y, false, Image.FORMAT_L8)
	for i in quarters.size():
		var quarter: Image = quarters[i].duplicate()
		quarter.convert(Image.FORMAT_L8)
		whole.blit_rect(quarter, Rect2i(Vector2i.ZERO, size), Vector2i(i * size.x, 0))
	return ImageTexture.create_from_image(whole)


func finish() -> void:
	if is_ready() or _bundle.is_empty():
		return
	if _unpacking < 0:
		_take()
		_unpack(_files, _maps)
	else:
		WorkerThreadPool.wait_for_task_completion(_unpacking)
		_unpacking = -1
	_bundle = ""
	for ring: String in LEVELS:
		_ring(ring)
	for scene: PackedScene in _files.get("works", []):
		var works := scene.instantiate()
		for view: MeshInstance3D in works.find_children("*", "MeshInstance3D", true, false):
			view.material_override = _iron()
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(works)
	if _row.has("lake"):
		const MIDDLE := Vector2(700, 6560)
		var level := _placed() * Vector3(MIDDLE.x, _row.lake, MIDDLE.y)
		for paint in _paints:
			paint.set_shader_parameter("lake_level", level.y)
		var water := _sheet("Lake", _files.water_shader, Vector2(9000, 11500), Vector2i(11, 13), level)
		water.set_shader_parameter("sheet_at", MIDDLE)
		water.set_shader_parameter("clear", _maps.own_maps)
		water.set_shader_parameter("shape_near", _maps.near_maps)
		water.set_shader_parameter("shape_wide", _maps.wide_maps)
	if _row.has("sea"):
		var cloud := _sheet("CloudSea", _files.cloud_shader, Vector2(25000, 25000), Vector2i(87, 87), Vector3.ZERO)
		cloud.render_priority = Material.RENDER_PRIORITY_MIN + 1
		for paint in _paints:
			paint.set_shader_parameter("sea_level", _row.sea)
			paint.set_shader_parameter("sea_shape", _maps.sea_maps)
	for view in _guests:
		_always_drawn(view)
		add_child(view)
		_paints.append(view.material_override)
	_dome()
	_files = {}
	_maps = {}
	follow_light()
	RenderingServer.frame_pre_draw.connect(_show_slices)


# A ring's slices share one paint.
func _ring(ring: String) -> void:
	var slices: Array = _files.get(ring.to_lower(), [])
	if slices.is_empty():
		return
	var level: Array = LEVELS[ring]
	var paint := ShaderMaterial.new()
	paint.shader = _files.land_shader
	paint.set_shader_parameter("shape", _maps.get(ring.to_lower() + "_maps", _maps.own_maps))
	paint.set_shader_parameter("clear", _maps.own_maps)
	paint.set_shader_parameter("half_m", level[0])
	paint.set_shader_parameter("shape_layer", level[1])
	paint.set_shader_parameter("clear_layer", level[2])
	paint.set_shader_parameter("mark_layer", level[3])
	paint.set_shader_parameter("home", _row.get("home", Vector3.ZERO))
	paint.set_shader_parameter("mined", 1.0 if _row.get("mined", false) else 0.0)
	if _row.get("beds", false):
		paint.set_shader_parameter("country_beds", bed_strip())
		paint.set_shader_parameter("country_dip", Vector3(RockBeds.DIP.x, RockBeds.DIP.y, RockBeds.PERIOD))
		paint.set_shader_parameter("country_share", 1.0)
	_paints.append(paint)
	for scene: PackedScene in slices:
		var model := scene.instantiate()
		if ring != "Collar":
			model.transform = _placed()
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			view.material_override = paint
			_always_drawn(view)
			_slices.append(view)
		add_child(model)


# The engine would drop slices behind its short clip plane, so the sides of the view decide here.
func _show_slices() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		show_slices(camera.get_frustum().slice(2))


func show_slices(sides: Array) -> void:
	for view in _slices:
		# A park the ball has left is freed piece by piece, over many frames.
		if not is_instance_valid(view):
			continue
		var box := view.global_transform * view.mesh.get_aabb()
		var seen := true
		for side: Plane in sides:
			seen = seen and not side.is_point_over(box.get_support(-side.normal))
		view.visible = seen


# A headframe and poles close behind the rim, in the engine's own light and fog.
static func _iron() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.36, 0.31, 0.27)
	paint.roughness = 0.9
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


# The table as a strip one period high.
static func bed_strip() -> ImageTexture:
	const PIXELS := 256
	var strip := Image.create_empty(1, PIXELS, false, Image.FORMAT_RGBAH)
	for i in PIXELS:
		var bed := RockBeds.at(Vector3(0.0, (i + 0.5) / PIXELS * RockBeds.PERIOD, 0.0))
		strip.set_pixel(0, i, Color(bed.color, bed.hardness))
	strip.generate_mipmaps()
	return ImageTexture.create_from_image(strip)


func _placed() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -0.5 * PI * _row.get("turn", 0)), Vector3(0, _row.get("y", 0.0), 0))


func _sheet(label: String, shader: Shader, size: Vector2, cuts: Vector2i, at: Vector3) -> ShaderMaterial:
	var sheet := PlaneMesh.new()
	sheet.size = size
	sheet.subdivide_width = cuts.x
	sheet.subdivide_depth = cuts.y
	var paint := ShaderMaterial.new()
	paint.shader = shader
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = sheet
	view.material_override = paint
	view.transform = Transform3D(_placed().basis, at)
	_always_drawn(view)
	add_child(view)
	_paints.append(paint)
	return paint


# These surround the lens and reach past its clip plane, so they are never culled.
func _always_drawn(view: MeshInstance3D) -> void:
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	view.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)


func _dome() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = _files.sky_shader
	paint.set_shader_parameter("sky_fine", _maps.sky_maps)
	paint.set_shader_parameter("earth", 0.0 if _row.has("sea") else 1.0)
	paint.render_priority = Material.RENDER_PRIORITY_MIN
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0
	var dome := MeshInstance3D.new()
	dome.name = "Sky"
	dome.mesh = box
	dome.material_override = paint
	_always_drawn(dome)
	add_child(dome)
	_paints.append(paint)
	for each in _paints:
		each.set_shader_parameter("sky_light", _files.light)


# Guests join the tree once the land is unpacked. A place left before that still holds them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for view in _guests:
			if is_instance_valid(view) and view.get_parent() == null:
				view.free()


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_show_slices):
		RenderingServer.frame_pre_draw.disconnect(_show_slices)
	if _unpacking >= 0:
		WorkerThreadPool.wait_for_task_completion(_unpacking)
		_unpacking = -1
	elif not _bundle.is_empty():
		BackgroundLoads.drop(_bundle)
	_bundle = ""
	# Guests that still wait for the land's files are nobody's children yet.
	for view in _guests:
		if is_instance_valid(view) and view.get_parent() == null:
			view.free()
	_guests = []


# The far land takes the park's own sun, sky and fog, so weather and districts reach it too.
func follow_light() -> void:
	if _environment == null or _paints.is_empty():
		return
	var sun: DirectionalLight3D
	for light in get_tree().root.find_children("*", "DirectionalLight3D", true, false) if _seen.is_empty() else [_seen[0].get_ref()]:
		if light != null and light.get_node_or_null("GroundBounce") != null:
			sun = light
	if sun == null:
		_seen.clear()
		return
	var own: Dictionary = _row.get("sun", {})
	var way := Basis.from_euler(own.rotation * (PI / 180.0)).z if own.has("rotation") else sun.global_basis.z
	var now := [weakref(sun), own.get("colour", sun.light_color), own.get("energy", sun.light_energy), way, _environment.fog_light_color,
		_environment.fog_density if _environment.fog_enabled else 0.0, _environment.ambient_light_color, _environment.ambient_light_energy]
	if _seen.size() == now.size() and _seen.slice(1) == now.slice(1):
		return
	_seen = now
	var fill := sun.get_parent().get_node_or_null("SkyFill") as DirectionalLight3D
	var fog := _environment.fog_light_color.srgb_to_linear() * _environment.fog_light_energy
	var glare := (_seen[1] as Color).srgb_to_linear() * float(_seen[2]) * PI * _environment.fog_sun_scatter
	for paint in _paints:
		paint.set_shader_parameter("park_fog", _seen[5])
		paint.set_shader_parameter("park_fog_colour", Vector3(fog.r, fog.g, fog.b))
		paint.set_shader_parameter("park_fog_sun", Vector3(glare.r, glare.g, glare.b))
		paint.set_shader_parameter("park_sun_way", way)
		paint.set_shader_parameter("sun_colour", _seen[1])
		paint.set_shader_parameter("sun_energy", _seen[2])
		paint.set_shader_parameter("sun_way", way)
		if fill != null:
			paint.set_shader_parameter("fill_colour", fill.light_color)
			paint.set_shader_parameter("fill_energy", fill.light_energy if fill.visible else 0.0)
			paint.set_shader_parameter("fill_way", fill.global_basis.z)
		paint.set_shader_parameter("sky_turn", SKIES[_row.sky] + atan2(way.x, way.z) / TAU)
		paint.set_shader_parameter("sky_colour", _environment.ambient_light_color)
