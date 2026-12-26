extends RefCounted
# The cream of a hit on a body too large to turn cream whole: a layer over its painted plates that shows only round
# the place struck. The archetype shaders mask their own flash; this covers every plain painted surface.
# Each plate under it is drawn a second time, and a Warden has some two hundred: only those the struck place reaches
# are laid with it, for on any other it would not be seen.

const SimClock := preload("res://src/core/sim_clock.gd")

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

# The parts of a body are looked for again after this long, for it can gain some.
const PARTS_KEPT_MS := 2000
# While one place glows, only parts this near to it are asked whether it reaches them. None moves further in that time.
const NEAR_M := 2.0
const SAME_PLACE_M := 0.01

static var _shader_cache: Shader

var _material: ShaderMaterial
var _covered: Array[MeshInstance3D] = []
var _parts: Array[MeshInstance3D] = []
var _parts_at_ms := -PARTS_KEPT_MS
var _near: Array[MeshInstance3D] = []
# The place `_near` was chosen for, in the body's own frame, and its reach. No reach: none is chosen.
var _place := Vector4.ZERO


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
static func is_plate(mesh: MeshInstance3D) -> bool:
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
	if _material == null:
		_material = _make_material()
	_choose_near(body, spot, reach)
	for part in _near:
		if not is_instance_valid(part):
			continue
		var under := _covered.has(part)
		if _reaches(part, spot, reach) == under:
			continue
		if under:
			_uncover(part)
			_covered.erase(part)
		elif is_plate(part):
			part.material_overlay = _material
			_covered.append(part)
	_material.set_shader_parameter("spot", Vector4(spot.x, spot.y, spot.z, reach))
	_material.set_shader_parameter("cream", cream)
	_material.set_shader_parameter("weight", weight)
	_material.set_shader_parameter("glow", glow)
	_material.set_shader_parameter("glow_energy", energy)


func lift() -> void:
	for part in _covered:
		_uncover(part)
	_covered.clear()
	_near.clear()
	_place = Vector4.ZERO


## The plates drawn a second time just now.
func laid() -> Array[MeshInstance3D]:
	return _covered


## Look for the body's parts again at the next blow.
func forget_parts() -> void:
	_parts.clear()
	_parts_at_ms = -PARTS_KEPT_MS


func _uncover(part) -> void:
	if is_instance_valid(part) and part.material_overlay == _material:
		part.material_overlay = null


# A second blow while the first still glows moves the place, and what the first alone reached is bare again.
func _choose_near(body: Node3D, spot: Vector3, reach: float) -> void:
	var at := body.global_transform.affine_inverse() * spot
	if _place.w == reach and at.distance_to(Vector3(_place.x, _place.y, _place.z)) < SAME_PLACE_M:
		return
	lift()
	_place = Vector4(at.x, at.y, at.z, reach)
	_find_parts(body)
	for part in _parts:
		if is_instance_valid(part) and _reaches(part, spot, reach + NEAR_M):
			_near.append(part)


func _find_parts(body: Node3D) -> void:
	var now := SimClock.display_msec()
	if now - _parts_at_ms < PARTS_KEPT_MS and _parts.all(func(part) -> bool: return is_instance_valid(part) and part.is_inside_tree()):
		return
	_parts_at_ms = now
	_parts.assign(body.find_children("*", "MeshInstance3D", true, false))


# By the box round it, which is never smaller than the part. Bones can carry a skinned part out of its box.
static func _reaches(part: MeshInstance3D, spot: Vector3, reach: float) -> bool:
	if part.mesh == null:
		return false
	if part.skin != null:
		return true
	var box := part.global_transform * part.get_aabb()
	return spot.distance_squared_to(spot.clamp(box.position, box.end)) <= reach * reach
