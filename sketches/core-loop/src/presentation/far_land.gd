extends Node3D

# Real ground from a park's edge to the horizon: a collar that meets the park's own rim and
# two wider rings the parks of one world share. tools/far_land.py makes the shapes and maps.
# Everything loads and unpacks on worker threads with the park. No collision, no shadows,
# three draws.

const RockBeds := preload("res://src/core/rock_beds.gd")

const NAME := "FarLand"
const DIR := "res://assets/far/"
const LAND := "res://assets/shaders/far_land.gdshader"
const WATER := "res://assets/shaders/far_water.gdshader"
const SKY := "res://assets/shaders/far_sky.gdshader"
const SEA := DIR + "sea.webp"
const CLOUD := "res://assets/shaders/far_cloud.gdshader"
# The scans and where in their width the sun stands (tools/far_sky.py prints it).
const SKIES := {"dawn": 0.6068, "morning": 0.5972, "noon": 0.5951, "afternoon": 0.6003, "golden": 0.6383, "dusk": 0.6012, "evening": 0.6}
# land: the world's shared rings, turned by quarter turns and set at a height to suit the park.
# home: where the middle of the place lies. sun: a sun of its own, where the place itself is already in shade.
# beds: the rock is the country of src/core/rock_beds.gd. lake: height of the drowned valley's water on that land. sea: height of the cloud sea.
const ROWS := {
	"park_dam": {"land": "plateau", "sky": "dawn", "beds": true, "lake": 124.0},
	"park_flume": {"land": "plateau", "sky": "morning", "turn": 1, "y": -92.0, "beds": true, "lake": 124.0},
	"park_pit": {"land": "mine", "sky": "noon", "mined": true},
	"park_sinkhole": {"land": "mine", "sky": "afternoon", "turn": 2, "y": -100.0, "mined": true},
	"park_islands": {"land": "high", "sky": "golden", "sea": -330.0},
	"park_crown": {"land": "high", "sky": "dusk", "turn": 1, "sea": -300.0},
	"camp": {"land": "plateau", "sky": "evening", "y": -150.0, "beds": true, "home": Vector3(3000.0, 0.0, 3000.0),
		"sun": {"rotation": Vector3(-4.0, 110.0, 0.0), "colour": Color("ff8f4e"), "energy": 1.9}},
}
# Each ring's half width, its first layer of shape (slopes, open sky, shore), its sun layer in the park's own file
# and its marks: washes and tracks, or in mining country spoil at 0 and lava at 1.
const LEVELS := {"Collar": [1400.0, 2, 6, 7], "Near": [3072.0, 0, 1, 4], "Wide": [12288.0, 0, 0, 4]}

var _waiting: Array[String] = []
var _maps := {}
var _unpacking := -1
var _row: Dictionary
var _map := ""
var _paints: Array[ShaderMaterial] = []
var _environment: Environment
var _seen := []


static func stand(stage_root: Node3D, map: String, environment: Environment) -> void:
	if not ROWS.has(map) or stage_root == null or stage_root.get_node_or_null(NAME) != null:
		return
	var land: Node3D = new()
	land.name = NAME
	stage_root.add_child(land)
	land.start(map, environment)


func start(map: String, environment: Environment) -> void:
	_map = map
	_row = ROWS[map]
	_environment = environment
	var paths: Array[String] = [LAND, DIR + _row.land + ".glb", DIR + map + "_collar.glb"]
	paths.append_array(_pictures())
	paths.append_array([SKY, WATER, CLOUD, DIR + "sky/%s_light.hdr" % _row.sky])
	for path in paths:
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_waiting.append(path)


func is_ready() -> bool:
	return not _paints.is_empty()


func _pictures() -> Array[String]:
	var all: Array[String] = [DIR + _row.land + "_wide.webp", DIR + _row.land + "_near.webp", DIR + _map + ".webp",
		DIR + "sky/%s_fine.webp" % _row.sky]
	if _row.has("sea"):
		all.append(SEA)
	return all


func _process(_delta: float) -> void:
	if not is_ready():
		for path in _waiting:
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		if _unpacking < 0:
			_unpacking = WorkerThreadPool.add_task(_unpack.bind(_ready_pictures(), _maps), false, "far land maps")
		if not WorkerThreadPool.is_task_completed(_unpacking):
			return
		finish()
	follow_light()


func _ready_pictures() -> Array[String]:
	return _pictures().filter(func(path: String) -> bool: return path in _waiting)


# The pictures are grey tiles side by side. The card gets one byte a pixel.
static func _unpack(paths: Array[String], into: Dictionary) -> void:
	for path in paths:
		var picture: Image = ResourceLoader.load_threaded_get(path)
		var high := picture.get_height()
		if path.contains("/sky/"):
			var sky: Image = picture.duplicate()
			sky.convert(Image.FORMAT_L8)
			into[path] = ImageTexture.create_from_image(sky)
			continue
		var tiles: Array[Image] = []
		for i in roundi(float(picture.get_width()) / high):
			var tile := picture.get_region(Rect2i(i * high, 0, high, high))
			tile.convert(Image.FORMAT_L8)
			tile.generate_mipmaps()
			tiles.append(tile)
		var stack := Texture2DArray.new()
		stack.create_from_images(tiles)
		into[path] = stack


func finish() -> void:
	if is_ready():
		return
	if _unpacking < 0:
		_unpack(_ready_pictures(), _maps)
	else:
		WorkerThreadPool.wait_for_task_completion(_unpacking)
		_unpacking = -1
	var got := _maps
	for path in _waiting:
		if not path in _pictures():
			got[path] = ResourceLoader.load_threaded_get(path)
	_waiting.clear()
	_maps = {}
	var beds := bed_strip() if _row.get("beds", false) else null
	for file in [_row.land, _map + "_collar"]:
		var scene: PackedScene = got.get(DIR + file + ".glb")
		if scene == null:
			continue
		var model := scene.instantiate()
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if not LEVELS.has(String(view.name)):
				view.material_override = _iron()
				view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				continue
			var level: Array = LEVELS[String(view.name)]
			var paint := ShaderMaterial.new()
			paint.shader = got[LAND]
			var own: Texture2DArray = got.get(DIR + _map + ".webp")
			var shared: Texture2DArray = got.get(DIR + "%s_%s.webp" % [_row.land, String(view.name).to_lower()], own)
			paint.set_shader_parameter("shape", shared)
			paint.set_shader_parameter("clear", own)
			paint.set_shader_parameter("half_m", level[0])
			paint.set_shader_parameter("shape_layer", level[1])
			paint.set_shader_parameter("clear_layer", level[2])
			paint.set_shader_parameter("mark_layer", level[3])
			paint.set_shader_parameter("home", _row.get("home", Vector3.ZERO))
			paint.set_shader_parameter("mined", 1.0 if _row.get("mined", false) else 0.0)
			if beds != null:
				paint.set_shader_parameter("country_beds", beds)
				paint.set_shader_parameter("country_dip", Vector3(RockBeds.DIP.x, RockBeds.DIP.y, RockBeds.PERIOD))
				paint.set_shader_parameter("country_share", 1.0)
			view.material_override = paint
			_always_drawn(view)
			_paints.append(paint)
		if file == _row.land:
			model.transform = _placed()
		add_child(model)
	if _row.has("lake"):
		const MIDDLE := Vector2(700, 6560)
		var level := _placed() * Vector3(MIDDLE.x, _row.lake, MIDDLE.y)
		for paint in _paints:
			paint.set_shader_parameter("lake_level", level.y)
		var water := _sheet("Lake", got[WATER], Vector2(9000, 11500), Vector2i(11, 13), level)
		water.set_shader_parameter("sheet_at", MIDDLE)
		water.set_shader_parameter("clear", got.get(DIR + _map + ".webp"))
		for ring in ["near", "wide"]:
			water.set_shader_parameter("shape_" + ring, got.get(DIR + "%s_%s.webp" % [_row.land, ring]))
	if _row.has("sea"):
		_sheet("CloudSea", got[CLOUD], Vector2(25000, 25000), Vector2i(87, 87), Vector3.ZERO)
		for paint in _paints:
			paint.set_shader_parameter("sea_level", _row.sea)
			paint.set_shader_parameter("sea_shape", got.get(SEA))
	_dome(got)
	follow_light()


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


func _dome(got: Dictionary) -> void:
	var light: Texture2D = got.get(DIR + "sky/%s_light.hdr" % _row.sky)
	if light == null:
		return
	var paint := ShaderMaterial.new()
	paint.shader = got[SKY]
	paint.set_shader_parameter("sky_fine", got.get(DIR + "sky/%s_fine.webp" % _row.sky))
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
		each.set_shader_parameter("sky_light", light)


func _exit_tree() -> void:
	if _unpacking >= 0:
		WorkerThreadPool.wait_for_task_completion(_unpacking)
		_unpacking = -1
	for path in _waiting:
		if not _maps.has(path):
			ResourceLoader.load_threaded_get(path)
	_waiting.clear()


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
