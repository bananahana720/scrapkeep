extends Node3D
## Beams of sun through the openings of a dark room. They follow the stage's own sun, and an opening it does not
## reach has none.

const SHAFT := preload("res://assets/shaders/sun_shaft.gdshader")
const DUST := preload("res://assets/textures/pbr/works_steel_wear.webp")
const LEAST_FACING := 0.12
const REACH_M := 70.0
## A hole in the roof stands in still dust, so its beam shows more than a window's.
const ROOF_HAZE := 0.035

class Opening:
	var corner: Vector3
	var wide: Vector3
	var tall: Vector3
	var out: Vector3
	var view: MeshInstance3D


var floor_y := 0.0

var _openings: Array[Opening] = []
var _material: ShaderMaterial
var _box: ArrayMesh
var _sun: DirectionalLight3D
var _towards := Vector3.ZERO


## Lets the sun in through a rectangle. `out` points to the day.
func open(corner: Vector3, wide: Vector3, tall: Vector3, out: Vector3) -> void:
	var hole := Opening.new()
	hole.corner = corner
	hole.wide = wide
	hole.tall = tall
	hole.out = out
	_openings.append(hole)


func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHAFT
	_material.set_shader_parameter("dust_tex", DUST)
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


func _process(_delta: float) -> void:
	if not is_instance_valid(_sun):
		_sun = _find_sun()
		if _sun == null:
			return
	var towards := -_sun.global_basis.z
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
