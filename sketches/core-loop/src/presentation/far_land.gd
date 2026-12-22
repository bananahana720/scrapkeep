extends Node3D

# Real ground from a park's edge to the horizon: a collar that meets the park's own rim and
# two wider rings the parks of one world share. tools/far_land.py makes the shapes and maps.
# Everything loads on worker threads with the park. No collision, no shadows, three draws.

const NAME := "FarLand"
const DIR := "res://assets/far/"
const LAND := "res://assets/shaders/far_land.gdshader"
const WATER := "res://assets/shaders/far_water.gdshader"
const SKY := "res://assets/shaders/far_sky.gdshader"
const CLOUD := "res://assets/shaders/far_cloud.gdshader"
# The scans and where in their width the sun stands (tools/far_sky.py prints it).
const SKIES := {"dawn": 0.6068, "morning": 0.5972, "noon": 0.5951, "afternoon": 0.6003, "golden": 0.6383, "dusk": 0.6012}
# land: the world's shared rings, turned by quarter turns and set at a height to suit the park.
# lake: height of the drowned valley's water on that land. sea: height of the cloud sea.
const ROWS := {
	"park_dam": {"land": "plateau", "sky": "dawn", "lake": 124.0},
	"park_flume": {"land": "plateau", "sky": "morning", "turn": 1, "y": -92.0, "lake": 124.0},
	"park_pit": {"land": "mine", "sky": "noon"},
	"park_sinkhole": {"land": "mine", "sky": "afternoon", "turn": 2, "y": -100.0},
	"park_islands": {"land": "high", "sky": "golden", "sea": -330.0},
	"park_crown": {"land": "high", "sky": "dusk", "turn": 1, "sea": -300.0},
}
const LEVELS := {"Collar": ["collar", 1400.0], "Near": ["near", 3072.0], "Wide": ["wide", 12288.0]}

var _waiting: Array[String] = []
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
	for level in LEVELS.values():
		paths.append(DIR + "%s_%s.png" % [map, level[0]])
	paths.append_array([SKY, WATER, CLOUD, DIR + "sky/%s_fine.png" % _row.sky, DIR + "sky/%s_light.hdr" % _row.sky])
	for path in paths:
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			_waiting.append(path)


func is_ready() -> bool:
	return not _paints.is_empty()


func _process(_delta: float) -> void:
	if not is_ready():
		for path in _waiting:
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
		finish()
	follow_light()


func finish() -> void:
	if is_ready():
		return
	var got := {}
	for path in _waiting:
		got[path] = ResourceLoader.load_threaded_get(path)
	_waiting.clear()
	for file in [_row.land, _map + "_collar"]:
		var scene: PackedScene = got.get(DIR + file + ".glb")
		if scene == null:
			continue
		var model := scene.instantiate()
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var level: Array = LEVELS[String(view.name)]
			var paint := ShaderMaterial.new()
			paint.shader = got[LAND]
			paint.set_shader_parameter("form", got.get(DIR + "%s_%s.png" % [_map, level[0]]))
			paint.set_shader_parameter("half_m", level[1])
			view.material_override = paint
			_always_drawn(view)
			_paints.append(paint)
		if file == _row.land:
			model.transform = _placed()
		add_child(model)
	if _row.has("lake"):
		_sheet("Lake", got[WATER], Vector2(9000, 11500), Vector2i(11, 13), _placed() * Vector3(700, _row.lake, 6560))
	if _row.has("sea"):
		_sheet("CloudSea", got[CLOUD], Vector2(26000, 26000), Vector2i(150, 150), Vector3.ZERO)
		for paint in _paints:
			paint.set_shader_parameter("sea_level", _row.sea)
	_dome(got)
	follow_light()


func _placed() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -0.5 * PI * _row.get("turn", 0)), Vector3(0, _row.get("y", 0.0), 0))


func _sheet(label: String, shader: Shader, size: Vector2, cuts: Vector2i, at: Vector3) -> void:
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
	paint.set_shader_parameter("sky_fine", got.get(DIR + "sky/%s_fine.png" % _row.sky))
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
	for path in _waiting:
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
	var now := [weakref(sun), sun.light_color, sun.light_energy, sun.global_basis.z, _environment.fog_light_color,
		_environment.fog_density, _environment.ambient_light_color, _environment.ambient_light_energy]
	if _seen.size() == now.size() and _seen.slice(1) == now.slice(1):
		return
	_seen = now
	for paint in _paints:
		paint.set_shader_parameter("sun_colour", sun.light_color)
		paint.set_shader_parameter("sun_energy", sun.light_energy)
		paint.set_shader_parameter("sun_way", sun.global_basis.z)
		paint.set_shader_parameter("sky_turn", SKIES[_row.sky] + atan2(sun.global_basis.z.x, sun.global_basis.z.z) / TAU)
		paint.set_shader_parameter("sky_colour", _environment.ambient_light_color)
