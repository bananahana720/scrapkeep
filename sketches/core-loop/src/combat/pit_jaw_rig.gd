extends RefCounted

const Kit := preload("res://src/combat/enemy_model_kit.gd")
const Geo := preload("res://src/combat/projectile.gd")
const Paint := preload("res://src/core/palette.gd")
const SNAP := 0.075
const CHIPS := 16

var _anchor := MeshInstance3D.new()
var _rows: Array[MultiMeshInstance3D] = []
var _chips: MultiMeshInstance3D


func _init(pivot: Node3D, lips: Array[Node3D]) -> void:
	var metal := Kit.shared_archetype_material("jaw_iron", {
		"use_vertex_color": true, "mask_reaction": true, "metallic": 0.48,
		"roughness": 0.34, "specular": 0.72, "albedo": Color(1.42, 1.38, 1.34), "use_painted_tex": false,
	})
	_anchor.name = "Anvil"
	_anchor.mesh = Kit.cached_mesh("jaw_anvil", _anvil)
	_anchor.material_override = metal
	pivot.add_child(_anchor)
	_anchor.set_instance_shader_parameter(&"inst_emit_color", Color("ff9e32").srgb_to_linear())
	_anchor.set_instance_shader_parameter(&"inst_emit_energy", 0.95)
	_chips = _batch(_anchor, "StrikeChips", CHIPS, Kit.cached_mesh("jaw_chip", _chip), metal)
	_chips.set_instance_shader_parameter(&"inst_emit_color", Paint.SODIUM.srgb_to_linear())
	_chips.set_instance_shader_parameter(&"inst_emit_energy", 5.0)
	_chips.visible = false
	for lip in lips:
		var side := 1.0 if lip.name == &"PitJawA" else -1.0
		var teeth := _batch(lip, "Cutters", 7, Kit.cached_mesh("jaw_tooth", _tooth), metal)
		teeth.set_instance_shader_parameter(&"inst_flash_albedo", Color(1.0, 0.78, 0.46, 0.08))
		_rows.append(teeth)
		for index in 7:
			var arc := (index - 3) * PI / 7.0
			var point := Vector3(1.215 * sin(arc), 0.09, side * 1.965 * cos(arc))
			var aim := Basis(Vector3.UP, atan2(sin(arc) * 1.965, side * cos(arc) * 1.215))
			var size := Vector3(1.0, 1.18 if index % 2 == 0 else 0.9, 1.0)
			teeth.multimesh.set_instance_transform(index, Transform3D(aim.scaled_local(size), point))
	set_load(0.0)


static func _batch(parent: Node3D, label: String, count: int, mesh: Mesh, metal: Material) -> MultiMeshInstance3D:
	var row := MultiMeshInstance3D.new()
	row.name = label
	row.multimesh = MultiMesh.new()
	row.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	row.multimesh.mesh = mesh
	row.multimesh.instance_count = count
	row.material_override = metal
	row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(row)
	row.set_instance_shader_parameter(&"inst_emit_color", Color("ff8c32").srgb_to_linear())
	return row


static func _anvil() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axle := Basis(Vector3.BACK, PI * 0.5)
	for side in [-1.0, 1.0]:
		var hub := Vector3(1.47 * side, 0.22, 0.0)
		surface.set_color(Color(Color("20252e").srgb_to_linear(), 0.0))
		Geo.add_bevel_box(surface, hub - Vector3.UP * 0.18, Vector3(0.78, 0.24, 1.48), 0.08)
		Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.36, 0.36, 0.62, 12, 0.05, Transform3D(axle, hub))
		surface.set_color(Color(Color("8f462c").srgb_to_linear(), 0.06))
		Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.29, 0.29, 0.68, 12, 0.03, Transform3D(axle, hub))
		surface.set_color(Color(Color("f2a944").srgb_to_linear(), 0.65))
		Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.17, 0.17, 0.79, 6, 0.025, Transform3D(axle, hub))
		for end in [-0.54, 0.54]:
			Geo.add_bevel_cyl(surface, hub + Vector3(0.12 * side, -0.035, end), 0.1, 0.1, 0.12, 6, 0.015)
	return surface.commit()


static func _tooth() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color(Color("20252e").srgb_to_linear(), 0.0))
	Geo.add_bevel_box(surface, Vector3.ZERO, Vector3(0.41, 0.19, 0.32))
	surface.set_color(Color(Color("e85c24").srgb_to_linear(), 0.18))
	Geo.add_bevel_box(surface, Vector3.UP * 0.12, Vector3(0.39, 0.075, 0.31), 0.012)
	surface.set_color(Color(Color("6d7278").srgb_to_linear(), 0.04))
	Geo.add_bevel_cyl(surface, Vector3.UP * 0.34, 0.21, 0.075, 0.39, 4, 0.025)
	surface.set_color(Color(Color("ffcf96").srgb_to_linear(), 0.30))
	Geo.add_bevel_box(surface, Vector3.UP * 0.54, Vector3(0.21, 0.09, 0.13), 0.014)
	return surface.commit()


static func _chip() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Paint.SODIUM.srgb_to_linear())
	Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.045, 0.017, 0.34, 4, 0.0)
	surface.set_color(Color(Color("7e3f2b").srgb_to_linear(), 0.0))
	Geo.add_bevel_cyl(surface, Vector3(0.07, -0.16, 0.0), 0.085, 0.04, 0.12, 5, 0.0)
	return surface.commit()


func set_load(charge: float) -> void:
	for teeth in _rows:
		teeth.set_instance_shader_parameter(&"inst_emit_energy", 0.35 + 3.4 * charge)


func plant(age: float, lift := 0.0) -> void:
	var pivot := _anchor.get_parent_node_3d()
	var inverse := pivot.basis.inverse() if pivot.top_level else Basis.IDENTITY
	_anchor.transform = Transform3D(inverse, inverse * Vector3.DOWN * lift)
	var progress := (age - SNAP) / 0.19
	_chips.visible = progress >= 0.0 and progress < 1.0
	if not _chips.visible:
		return
	for index in CHIPS:
		var side := 1.0 if index % 2 == 0 else -1.0
		var dir := Vector3(side, 0.0, sin(index * 2.4) * 2.0).normalized()
		var point := Vector3(side * 1.5, 0.16, 0.0) + dir * (0.36 + progress * 0.85)
		point.y += progress * (1.0 - progress) * (1.2 + index % 4 * 0.6)
		var flight := Basis(dir.cross(Vector3.UP), -progress * PI)
		_chips.multimesh.set_instance_transform(index, Transform3D(flight.scaled(Vector3.ONE * (1.0 - progress)), point))
