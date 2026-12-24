extends "res://src/boss/hazard.gd"

# The dry warning and the poured metal share the very same ground footprint.
const GroundMark := preload("res://src/combat/ground_mark.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Pour := preload("res://assets/park/foundry_pour.gdshader")
# The crust stays on the bank this long after the last burn, and sets this fast.
const CRUST_S := 0.7
const SET_S := 0.35
# Black and safe, it lies there this long after its time is up, and crumbles away at the end of it.
const LIES_S := 0.5
const CRUMBLE_S := 0.35
# Where the slag shows. The shader cuts its sheet by these and the burn keeps inside them: the upper
# edge is ragged, biting this far below the rim at its least and most; the lit front runs down the
# bank this fast and wanders this many metres ahead of or behind itself.
const JAG_TOP := Vector2(0.25, 1.8)
const FRONT_MPS := 33.0
const FRONT_JAG := 1.3

@onready var _iron := MeshInstance3D.new()
@onready var _material := ShaderMaterial.new()
var _glow: OmniLight3D
var _dry := Vector3.ZERO


func _ready() -> void:
	warning_only = true
	super()
	_iron.name = "MoltenIron"
	_material.shader = Pour
	_iron.material_override = _material
	_iron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_iron.hide()
	add_child(_iron)
	_iron.global_position = centre
	_glow = get_parent().get_node("BowlLighting").pour_light()
	tree_exiting.connect(_cool, CONNECT_ONE_SHOT)
	if not aiming():
		_cast()


# The iron is cast to the ground it will cover, so it waits until the edge has stopped.
func _cast() -> void:
	var fill := Threat.marks(descriptor(), false).filter(func(m): return m.layer == "fill")
	var fitted := GroundMark.new().fit(fill, ground_at, ground_many, DRAW_LIFT)
	var vertices: PackedVector3Array = fitted[0].tris.duplicate()
	for i in vertices.size():
		var p := vertices[i]
		vertices[i] = Vector3(p.x, ground_at(p) + DRAW_LIFT, p.z) - centre
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_iron.mesh = surface


# Clear the renderer's light overlaps before it releases the bowl meshes.
func _cool() -> void:
	if not is_instance_valid(_glow) or not _glow.is_inside_tree():
		return
	_glow.light_energy = 0.0
	_glow.global_position = centre + Vector3.DOWN * 100.0
	_glow.hide()


# Replace the general impact flash with the advancing white lip of the pour.
func land() -> void:
	_iron.show()


# The metal runs off round the wreck and leaves dry ground there. Paint and burn share the circle.
func part(at: Vector3, radius: float) -> void:
	_dry = Vector3(at.x - centre.x, at.z - centre.z, radius)
	_material.set_shader_parameter("dry", _dry)


# He moves off while it burns. The dry circle grows until it holds his new place as well: ground that was
# dry never burns again.
func widen(at: Vector3, radius: float) -> void:
	if _dry.z <= 0.0:
		part(at, radius)
		return
	var here := Vector2(_dry.x, _dry.y)
	var there := Vector2(at.x - centre.x, at.z - centre.z)
	var apart := here.distance_to(there)
	if apart + radius <= _dry.z:
		return
	var reach := (apart + radius + _dry.z) * 0.5
	var middle := here.move_toward(there, reach - _dry.z)
	part(centre + Vector3(middle.x, 0.0, middle.y), reach)


# The drawn edge and front as they stand now: the shader's numbers and the burn's limits.
func _look() -> Dictionary:
	# Iron that has set runs no further.
	return {"rim": r_out, "jag_top": JAG_TOP, "front_mps": FRONT_MPS, "front_jag": FRONT_JAG,
		"seconds": minf(age, _safe_from()) - warn_seconds}


# From this age on it burns nobody.
func _safe_from() -> float:
	return warn_seconds + live_seconds - CRUST_S


# Ground the sheet surely covers: below the deepest jag, between its cut ends, and, once it burns,
# behind the slowest reach of the front.
func _shows(point: Vector3) -> bool:
	var look := _look()
	var off := point - centre
	var drop: float = look.rim - Vector2(off.x, off.z).length()
	if drop < look.jag_top.y:
		return false
	if state != WARN and drop > look.front_mps * look.seconds - look.front_jag:
		return false
	var along := sweep_offset(point)
	return along >= 0.0 and along <= absf(a_to - a_from)


# Leave the tail of the cooling animation on the bank after it is safe.
func contains(point: Vector3) -> bool:
	if Vector2(point.x - centre.x - _dry.x, point.z - centre.z - _dry.y).length() < _dry.z:
		return false
	return age < _safe_from() and super(point) and _shows(point)


# How hot the metal looks, 1 to 0. It holds its colour to the last burn and is black with the first
# safe moment, so what the player sees is the rule.
func heat() -> float:
	return smoothstep(0.0, SET_S, _safe_from() - age) if is_live() else 0.0


# The red left in its cracks, 1 to 0. Glow means harm: it fades from the first safe moment on, and is out before the iron goes.
func ember() -> float:
	return 1.0 - clampf((age - _safe_from()) / CRUST_S, 0.0, 1.0)


func step(delta: float) -> void:
	super(delta)
	if _iron.mesh == null and not aiming():
		_cast()
	var left := warn_seconds + live_seconds + LIES_S - age
	_iron.visible = state != WARN and left > 0.0
	if _glow.visible and not is_live():
		_cool()
	var aperture := heat()
	if _iron.visible:
		var look := _look()
		for key: String in look:
			_material.set_shader_parameter(key, look[key])
		_material.set_shader_parameter("open_heat", aperture)
		_material.set_shader_parameter("ember", ember())
		_material.set_shader_parameter("crumbled", 1.0 - clampf(left / CRUMBLE_S, 0.0, 1.0))
		_material.set_shader_parameter("brightness", FlashGuard.spike(0.36, 1.0))
	if is_live():
		_glow.show()
		_glow.light_energy = FlashGuard.spike(0.35, 1.85) * aperture * smoothstep(0.0, 0.35, age - warn_seconds)


# One local bounce under the nearest part of the pour, even from the dry side.
func light_near(ball: Vector3) -> void:
	var relative := ball - centre
	var mid := (a_from + a_to) * 0.5
	var half := absf(a_to - a_from) * 0.5
	var angle := mid + clampf(angle_difference(mid, atan2(relative.z, relative.x)), -half, half)
	var radius := clampf(Vector2(relative.x, relative.z).length(), r_in, r_out)
	var at := centre + Vector3(cos(angle), 0, sin(angle)) * radius
	_glow.global_position = Vector3(at.x, ground_at(at) + 0.32, at.z)
