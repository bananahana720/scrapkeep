extends RefCounted
# The cream of a hit on a body too large to turn cream whole: a layer over its painted plates that shows only round
# the place struck. The archetype shaders mask their own flash; this covers every plain painted surface.

const _SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
#include "res://assets/shaders/ball_sight.gdshaderinc"
uniform vec4 spot = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 cream : source_color = vec4(1.0);
uniform float weight = 0.0;
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_energy = 0.0;
varying vec3 world;
varying flat vec3 ball_view;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	// The light opens round the ball and thins at the lens exactly where the plate under it does.
	if (sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, 0.0)) {
		discard;
	}
	float struck = 1.0 - smoothstep(spot.w * 0.7, spot.w, distance(world, spot.xyz));
	ALBEDO = cream.rgb;
	ROUGHNESS = 0.8;
	EMISSION = glow.rgb * glow_energy * struck;
	ALPHA = weight * struck;
}
"""

static var _shader_cache: Shader

var _material: ShaderMaterial
var _covered: Array[MeshInstance3D] = []


static func reset_for_tests() -> void:
	_shader_cache = null


static func _make_material() -> ShaderMaterial:
	if _shader_cache == null:
		_shader_cache = Shader.new()
		_shader_cache.code = _SHADER
	var mat := ShaderMaterial.new()
	mat.shader = _shader_cache
	return mat


static func warm_views() -> Array[Node3D]:
	var node := MeshInstance3D.new()
	node.mesh = BoxMesh.new()
	var mat := _make_material()
	mat.set_shader_parameter("weight", 0.01)
	node.material_override = mat
	return [node]


# Marks and lamps are unshaded or see-through and keep their own colour.
static func _is_plate(mesh: MeshInstance3D) -> bool:
	if mesh.mesh == null or mesh.material_overlay != null:
		return false
	for surface in mesh.mesh.get_surface_count():
		var mat := mesh.get_active_material(surface) as BaseMaterial3D
		if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				or mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			return false
	return true


## `spot` is the place struck in the world, `reach` how far round it the cream goes, in metres.
func paint(body: Node3D, spot: Vector3, reach: float, cream: Color, weight: float, glow: Color, energy: float) -> void:
	if _covered.is_empty():
		if _material == null:
			_material = _make_material()
		for node: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if _is_plate(node):
				node.material_overlay = _material
				_covered.append(node)
	_material.set_shader_parameter("spot", Vector4(spot.x, spot.y, spot.z, reach))
	_material.set_shader_parameter("cream", cream)
	_material.set_shader_parameter("weight", weight)
	_material.set_shader_parameter("glow", glow)
	_material.set_shader_parameter("glow_energy", energy)


func lift() -> void:
	for node in _covered:
		if is_instance_valid(node) and node.material_overlay == _material:
			node.material_overlay = null
	_covered.clear()
