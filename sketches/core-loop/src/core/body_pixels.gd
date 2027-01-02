extends RefCounted
# A danger mark is light on whatever the camera sees (assets/shaders/ground_light.gdshader), and it must stay on the
# ground. So whatever stands in it writes this number into the stencil while it is drawn, and the light leaves those
# pixels out. It costs no pass and no draw of its own.
# A shader of a body has the line itself: stencil_mode write, compare_always, 128;
# What a machine lays down on the ground, such as a ramp's plate, a net or slag, has no such line: the mark goes on over it.
# Who reads and writes the other numbers: threat_grammar.gd FILL_STENCIL (1 to 64), lens_line_mask.gdshader (96).

const FlashGuard := preload("res://src/core/flash_guard.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const NUMBER := 128


# This part of a machine is ground to the player, such as the earth it heaps up: it takes the light.
const GROUND := &"takes_marks"

# This paint is on scenery too, and a ball may ride on that. So a body wears a copy of it.
const SHARED := preload("res://assets/shaders/craft_master_weathering.gdshader")
const LINE := "\nstencil_mode write, compare_always, %d;" % NUMBER

static var _lit := {}
static var _copies := {}
static var _body_shader: Shader


static func reset_for_tests() -> void:
	_lit.clear()
	_copies.clear()
	_body_shader = null


# Whether a paint has this look, on a body or on scenery.
static func is_weathered(shader: Shader) -> bool:
	return shader == SHARED or (shader != null and shader == _body_shader)


# Every paint that this part is drawn with.
static func mark_part(part: GeometryInstance3D) -> void:
	if part.get_meta(GROUND, false):
		return
	if _weathered(part.material_override):
		part.material_override = _copy(part.material_override)
	var view := part as MeshInstance3D
	if view != null and view.mesh != null:
		for i in view.mesh.get_surface_count():
			if _weathered(view.get_active_material(i)):
				view.set_surface_override_material(i, _copy(view.get_active_material(i)))
	for paint in paints(part):
		mark(paint)


static func mark_all(body: Node3D) -> void:
	for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		mark_part(part)


# The same shader for what lies on the ground.
static func for_ground(shader: Shader) -> Shader:
	# The paint is shared, so the next machine hands over what this one made.
	if not shader.code.contains(LINE):
		return shader
	if not _lit.has(shader):
		var made := Shader.new()
		made.code = shader.code.replace(LINE, "")
		_lit[shader] = made
	return _lit[shader]


static func _weathered(paint: Material) -> bool:
	return paint is ShaderMaterial and (paint as ShaderMaterial).shader == SHARED


static func _copy(paint: Material) -> Material:
	if not _copies.has(paint):
		if _body_shader == null:
			_body_shader = Shader.new()
			_body_shader.code = SHARED.code.replace("shader_type spatial;", "shader_type spatial;" + LINE)
		var made := paint.duplicate() as ShaderMaterial
		made.shader = _body_shader
		_copies[paint] = made
	sync_flashes(FlashGuard.on)
	return _copies[paint]


# The makers of this paint tell it of the player's setting. They do not know the copies.
static func sync_flashes(reduced: bool) -> void:
	for made: ShaderMaterial in _copies.values():
		made.set_shader_parameter("reduce_flashes", reduced)


static func paints(part: GeometryInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	var single := part as MeshInstance3D
	var many := part as MultiMeshInstance3D
	if part.material_override != null:
		out.append(part.material_override)
	elif single != null and single.mesh != null:
		for i in single.mesh.get_surface_count():
			out.append(single.get_active_material(i))
	elif many != null and many.multimesh != null and many.multimesh.mesh != null:
		for i in many.multimesh.mesh.get_surface_count():
			out.append(many.multimesh.mesh.surface_get_material(i))
	var i := 0
	while i < out.size():
		if out[i] != null and out[i].next_pass != null:
			out.append(out[i].next_pass)
		i += 1
	return out.filter(func(paint: Material) -> bool: return paint != null)


# Glass and glow let the ground through, so they leave the light alone.
static func mark(paint: Material) -> void:
	var own := paint as BaseMaterial3D
	if own == null or own.stencil_mode != BaseMaterial3D.STENCIL_MODE_DISABLED or not solid(own):
		return
	own.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
	own.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
	own.stencil_compare = BaseMaterial3D.STENCIL_COMPARE_ALWAYS
	own.stencil_reference = NUMBER
	PaintKeep.hold(own as StandardMaterial3D)


static func solid(paint: BaseMaterial3D) -> bool:
	return paint.transparency not in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS] \
		and paint.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and not paint.no_depth_test
