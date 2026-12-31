extends MeshInstance3D

# How much the player has shot into an open core for the next blow: teal teeth round it, which close to one whole ring.
# The light of the core itself lies inside most bodies, so it can't carry that.

const Palette := preload("res://src/core/palette.gd")
const RADIUS := 5.0

var _mat := ShaderMaterial.new()


func _init() -> void:
	name = "CoreLoadRing"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * RADIUS * 2.0
	mesh = quad
	custom_aabb = AABB(Vector3.ONE * -RADIUS, Vector3.ONE * RADIUS * 2.0)
	_mat.shader = preload("res://src/combat/core_load_ring.gdshader")
	_mat.set_shader_parameter("mine", Palette.ARC)
	_mat.set_shader_parameter("edge", Palette.CHARCOAL)
	material_override = _mat


func show_load(stored: float, at: Vector3) -> void:
	visible = stored > 0.0
	if not visible:
		return
	global_position = at
	_mat.set_shader_parameter("stored", stored)


# A sliver of it, so that its first use in a fight costs nothing.
static func warm_view() -> MeshInstance3D:
	var view := new()
	view._mat.set_shader_parameter("stored", 0.1)
	view.show()
	return view
