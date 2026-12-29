extends Node3D
## Beams of day through the openings of a dark room, and the patches they throw on what stands inside. They follow
## the stage's own sun, unless the room has a `day` of its own. An opening the light does not reach has none.

const SHAFT := preload("res://assets/shaders/sun_shaft.gdshader")
const DUST := preload("res://assets/textures/pbr/works_steel_wear.webp")
const WindowLamps := preload("res://src/presentation/window_lamps.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const LEAST_FACING := 0.12
## The lamps serve the one wall the day comes from.
const LAMP_FACING := 0.4
const REACH_M := 70.0
## A hole in the roof stands in still dust, so its beam shows more than a window's.
const ROOF_HAZE := 0.07
const REDUCED_MOTION_SCALE := 0.15

class Opening:
	var corner: Vector3
	var wide: Vector3
	var tall: Vector3
	var out: Vector3
	var view: MeshInstance3D


var floor_y := 0.0
## The way the light falls in, or zero for the sun's own way.
var day := Vector3.ZERO

var _openings: Array[Opening] = []
var _material: ShaderMaterial
var _box: ArrayMesh
var _sun: DirectionalLight3D
var _towards := Vector3.ZERO
var _lamps: WindowLamps


## Lets the sun in through a rectangle. `out` points to the day.
func open(corner: Vector3, wide: Vector3, tall: Vector3, out: Vector3) -> void:
	var hole := Opening.new()
	hole.corner = corner
	hole.wide = wide
	hole.tall = tall
	hole.out = out
	_openings.append(hole)


func _ready() -> void:
	add_to_group(MotionPrefs.FOLLOWERS)
	_material = ShaderMaterial.new()
	_material.shader = SHAFT
	_material.set_shader_parameter("dust_tex", DUST)
	comfort_changed()
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var corners := SurfaceTool.new()
	corners.append_from(unit, 0, Transform3D(Basis(), Vector3.ONE * 0.5))
	_box = corners.commit()
	for hole in _openings:
		hole.view = MeshInstance3D.new()
		hole.view.mesh = _box
		hole.view.material_override = _material
		hole.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if hole.out.y > 0.7:
			hole.view.set_instance_shader_parameter("haze", ROOF_HAZE)
		add_child(hole.view)
	var windows: Array[Vector3] = []
	for hole in _openings:
		if day != Vector3.ZERO and absf(hole.out.y) < 0.1 and -day.dot(hole.out) > LAMP_FACING:
			windows.append(hole.corner + (hole.wide + hole.tall) * 0.5)
	_lamps = get_tree().get_first_node_in_group(WindowLamps.GROUP) as WindowLamps
	if _lamps != null and not windows.is_empty():
		_lamps.aim(self, windows, day)


func comfort_changed() -> void:
	if _material != null:
		_material.set_shader_parameter("motion_scale", REDUCED_MOTION_SCALE if MotionPrefs.reduced_motion else 1.0)


func _exit_tree() -> void:
	if is_instance_valid(_lamps):
		_lamps.leave(self)


func _process(_delta: float) -> void:
	if not is_instance_valid(_sun):
		_sun = _find_sun()
		if _sun == null:
			return
	var towards := day if day != Vector3.ZERO else -_sun.global_basis.z
	if towards.is_equal_approx(_towards):
		return
	_towards = towards
	_material.set_shader_parameter("sunlight", _sun.light_color.lerp(Color.WHITE, 0.45))
	for hole in _openings:
		hole.view.visible = -towards.dot(hole.out) > LEAST_FACING and towards.y < -0.05
		var top := maxf(hole.corner.y, (hole.corner + hole.wide + hole.tall).y)
		var length := minf(REACH_M, (top - floor_y) / maxf(0.05, -towards.y))
		var turn := Basis(hole.wide, hole.tall, towards * length)
		var corner := hole.corner
		if turn.determinant() < 0.0:
			turn = Basis(hole.tall, hole.wide, towards * length)
		hole.view.transform = Transform3D(turn, corner)


func _find_sun() -> DirectionalLight3D:
	for light: DirectionalLight3D in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if light.shadow_enabled and light.is_visible_in_tree() and light.get_viewport() == get_viewport():
			return light
	return null
