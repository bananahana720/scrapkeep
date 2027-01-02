extends MeshInstance3D

# A plain body that casts the shadow of a view in its place. It wears the mesh as it was imported, whose lower steps of
# detail the engine picks sooner here than for anything that is seen: a shadow shows the outline and nothing else.
# The skeleton moves it with its view. What the view wears in its own shapes and its fur in the wind is copied each frame.

const PictureLayers := preload("res://src/core/picture_layers.gd")

# How much sooner. At 7.5 m, where the ball is played, the shadow is then up to 27 mm out of true.
const SOONER := 0.45
const NODE_NAME := "ShadowBody"
# After whoever moves the view.
const LAST := 1000

var _view: MeshInstance3D
var _fur: ShaderMaterial
var _coat: ShaderMaterial


static func stand_in(view: MeshInstance3D, whole: Mesh, coats := {}) -> void:
	var body := new()
	body.name = NODE_NAME
	body.mesh = whole
	body.skin = view.skin
	body.lod_bias = SOONER
	body.cast_shadow = SHADOW_CASTING_SETTING_SHADOWS_ONLY
	PictureLayers.put(body, view.layers)
	body.set_meta("no_ink", true)
	if view.skin != null:
		body.skeleton = NodePath("../" + String(view.skeleton))
	for i in whole.get_surface_count():
		body.set_surface_override_material(i, coats.get(i, view.get_surface_override_material(i)))
		if coats.has(i):
			body._coat = coats[i]
			body._fur = view.get_surface_override_material(i)
	# Metadata outlives the instance. Without it the coat is gone first, and the engine still asks for it.
	body.set_meta("_coats", coats.values())
	body._view = view
	body.process_priority = LAST
	view.add_child(body)
	view.cast_shadow = SHADOW_CASTING_SETTING_OFF


# The engine turns this on by itself for every node that has it, so it is turned off here.
func _ready() -> void:
	set_process(get_blend_shape_count() > 0 or _coat != null)


func _process(_delta: float) -> void:
	follow()


func follow() -> void:
	for shape in get_blend_shape_count():
		var amount := _view.get_blend_shape_value(shape)
		if get_blend_shape_value(shape) != amount:
			set_blend_shape_value(shape, amount)
	if _coat != null:
		_coat.set_shader_parameter("drift", _fur.get_shader_parameter("drift"))
