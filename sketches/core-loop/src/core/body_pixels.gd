extends RefCounted
# A danger mark is light on whatever the camera sees (assets/shaders/ground_light.gdshader), and it must stay on the
# ground. So whatever stands in it writes this number into the stencil while it is drawn, and the light leaves those
# pixels out. It costs no pass and no draw of its own.
# A shader of a body has the line itself: stencil_mode write, compare_always, 128;
# What a machine lays down on the ground, such as a ramp's plate, a net or slag, has no such line: the mark goes on over it.
# Who reads and writes the other numbers: threat_grammar.gd FILL_STENCIL (1 to 64), lens_line_mask.gdshader (96).

const PaintKeep := preload("res://src/core/paint_keep.gd")
const NUMBER := 128


# Every paint that this part is drawn with.
static func mark_part(part: GeometryInstance3D) -> void:
	for paint in paints(part):
		mark(paint)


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
