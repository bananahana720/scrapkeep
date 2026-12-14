extends MeshInstance3D

const FieldShader := preload("res://src/boss/crane_field.gdshader")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

var _spill := OmniLight3D.new()


func _init() -> void:
	name = "CraneField"
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = FieldShader
	material.set_shader_parameter("danger", Palette.HAZARD)
	material.render_priority = Threat.LINE_PRIORITY + 1
	material_override = material
	mesh = _ribbons()
	_spill.light_color = Palette.HAZARD
	_spill.omni_range = 8.0
	_spill.shadow_enabled = false
	add_child(_spill)


func place(hazard, pivot: Vector3, head: Vector3, calm: bool) -> void:
	visible = is_instance_valid(hazard) and not hazard.is_done()
	if not visible:
		return
	var angle: float = hazard.sweep_angle()
	var ray := Vector3(cos(angle), 0.0, sin(angle))
	global_transform = Transform3D(Basis(ray, Vector3.UP, ray.cross(Vector3.UP)), head)
	var mast := to_local(pivot)
	var half_span: float = (hazard.r_out - hazard.r_in) * 0.5
	var floor_y: float = hazard.ground_at(head) - head.y
	var age: float = 0.0 if calm else hazard.age
	var live_age: float = hazard.age - hazard.warn_seconds if hazard.is_live() else -1.0
	var charge: float = hazard.warn_fraction()
	var strength := FlashGuard.spike(0.5, 1.0)
	# Light the working winch while it loads, then the floor beneath the magnet.
	_spill.position = Vector3.DOWN * 1.6 if hazard.is_live() else mast + Vector3.UP * 0.35
	_spill.light_energy = strength * (4.0 if hazard.is_live() else 0.9 + 5.5 * charge * charge)
	set_instance_shader_parameter("mast", mast)
	set_instance_shader_parameter("sweep", Vector3(half_span, floor_y, signf(hazard.a_to - hazard.a_from)))
	set_instance_shader_parameter("pulse", Vector4(charge, live_age, age, strength))
	# The arch rises over the deck even when the working magnet passes behind the hull.
	custom_aabb = AABB(Vector3(-half_span, floor_y, 0.0), Vector3(half_span * 2.0, -floor_y, 0.0)).expand(mast).grow(7.0)


static func _ribbons() -> ArrayMesh:
	# A single indexed surface. The shader bends each strip around the live hardpoints.
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# Feed, coils, discharge, floor contact, filings, winch sparks.
	var strips := [[3, 32], [3, 48], [7, 24], [1, 32], [40, 2], [30, 3]]
	for family in strips.size():
		var row: Array = strips[family]
		for k in row[0]:
			for i in row[1] + 1:
				var t := float(i) / float(row[1])
				var j := verts.size()
				for side in [-1.0, 1.0]:
					verts.append(Vector3(t, k, side))
					uvs.append(Vector2(family, 0.0))
				if i > 0:
					indices.append_array([j - 2, j - 1, j, j, j - 1, j + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
