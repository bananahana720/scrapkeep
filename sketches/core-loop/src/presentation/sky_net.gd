extends MeshInstance3D

# The visible net of a park with open sky. It dents under the ball and springs back; the push
# itself belongs to world/catch_net.gd.

const NET := preload("res://assets/materials/highdraft/rope_net.gdshader")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")

const CELL_M := 16.0
const MARGIN_M := 120.0
const MAX_DENT_M := 18.0
const SPRING := 90.0
const DAMP := 5.0

var _net_y := 0.0
var _heights := Callable()
var _material: ShaderMaterial
var _depth := 0.0
var _speed := 0.0
var _at := Vector2.ZERO


# `ground` is the scenery's height call: (x, z, _) -> Vector3.
static func build(parent: Node3D, rect: Rect2, net_y: float, ground: Callable) -> MeshInstance3D:
	var net: MeshInstance3D = load("res://src/presentation/sky_net.gd").new()
	net.name = "SkyNet"
	net._net_y = net_y
	net._heights = ground
	var spread := rect.grow(MARGIN_M)
	var plane := PlaneMesh.new()
	plane.size = spread.size
	plane.subdivide_width = int(spread.size.x / CELL_M)
	plane.subdivide_depth = int(spread.size.y / CELL_M)
	net.mesh = plane
	net._material = ShaderMaterial.new()
	net._material.shader = NET
	net.material_override = net._material
	net.position = Vector3(spread.get_center().x, net_y, spread.get_center().y)
	net.extra_cull_margin = MAX_DENT_M
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(net)
	GraphicsPreset.register_scenery(net)
	return net


func step(delta: float, ball: Vector3) -> void:
	var held := ball.is_finite() and ball.y < _net_y and ball.y > _net_y - MAX_DENT_M * 2.0 \
		and (_heights.call(ball.x, ball.z, 0.0) as Vector3).y < _net_y
	if held:
		_at = Vector2(ball.x, ball.z)
		_speed = 0.0
		_depth = minf(_net_y - ball.y, MAX_DENT_M)
	elif absf(_depth) > 0.02 or absf(_speed) > 0.05:
		# Two half steps keep the spring steady at a low frame rate.
		for i in 2:
			_speed -= (_depth * SPRING + _speed * DAMP) * minf(delta, 0.05) * 0.5
			_depth += _speed * minf(delta, 0.05) * 0.5
	else:
		_depth = 0.0
		_speed = 0.0
	_material.set_shader_parameter("dent", Vector4(_at.x, _at.y, _depth, 46.0))


func depth() -> float:
	return _depth
