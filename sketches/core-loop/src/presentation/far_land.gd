extends Node3D

# Real ground from a park's edge to the horizon: a collar that meets the park's own rim and
# two wider rings the parks of one world share. tools/far_land.py makes the shapes and maps.
# Everything loads on worker threads with the park. No collision, no shadows, three draws.

const NAME := "FarLand"
const DIR := "res://assets/far/"
const LAND := "res://assets/shaders/far_land.gdshader"
# land: the world's shared rings. y and turn place them for this park.
const ROWS := {
	"park_dam": {"land": "plateau", "y": 0.0, "turn": 0.0, "lake": 124.0},
	"park_flume": {"land": "plateau", "y": -92.0, "turn": 90.0, "lake": 124.0},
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
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			# It lies on every side of the lens and past its clip plane, so it is never culled.
			view.custom_aabb = AABB(Vector3(-1500, -1500, -1500), Vector3(3000, 3000, 3000))
			_paints.append(paint)
		if file == _row.land:
			model.position.y = _row.y
			model.rotation_degrees.y = _row.turn
		add_child(model)
	follow_light()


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
		paint.set_shader_parameter("air_sun", sun.global_basis.z)
		paint.set_shader_parameter("air_colour", _environment.fog_light_color)
		paint.set_shader_parameter("sky_colour", _environment.ambient_light_color)
