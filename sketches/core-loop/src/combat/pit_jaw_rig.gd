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
		"use_vertex_color": true, "mask_reaction": true, "metallic": 0.62,
		"roughness": 0.30, "specular": 0.78, "albedo": Color(2.2, 2.2, 2.2),
		"use_painted_tex": true, "tex_scale": 1.6,
	})
	_anchor.name = "Anvil"
	_anchor.mesh = Kit.cached_mesh("jaw_anvil", _anvil)
	_anchor.material_override = metal
	pivot.add_child(_anchor)
	_anchor.set_instance_shader_parameter(&"inst_emit_color", Color("ff8c1a").srgb_to_linear())
	_anchor.set_instance_shader_parameter(&"inst_emit_energy", 1.35)
	_chips = _batch(_anchor, "StrikeChips", CHIPS, Kit.cached_mesh("jaw_chip", _chip), metal)
	_chips.set_instance_shader_parameter(&"inst_emit_color", Color("ff9e24").srgb_to_linear())
	_chips.set_instance_shader_parameter(&"inst_emit_energy", 5.5)
	_chips.visible = false
	for lip in lips:
		var side := 1.0 if lip.name == &"PitJawA" else -1.0
		var teeth := _batch(lip, "Cutters", 7, Kit.cached_mesh("jaw_tooth", _tooth), metal)
		teeth.set_instance_shader_parameter(&"inst_flash_albedo", Color(1.0, 0.78, 0.42, 0.08))
		_rows.append(teeth)
		for index in 7:
			var arc := (index - 3) * PI / 7.0
			var dist_from_mid := absi(index - 3)
			var h_scale := 1.58 if dist_from_mid == 0 else (1.26 if dist_from_mid == 1 else (0.98 if dist_from_mid == 2 else 0.78))
			var w_scale := 1.28 if dist_from_mid == 0 else (1.08 if dist_from_mid == 1 else (0.96 if dist_from_mid == 2 else 0.86))
			var inward := 0.20 if dist_from_mid == 0 else (0.14 if dist_from_mid == 1 else 0.08)
			var point := Vector3(1.215 * sin(arc), 0.09, side * 1.965 * cos(arc))
			var aim := Basis(Vector3.UP, atan2(sin(arc) * 1.965, side * cos(arc) * 1.215)) * Basis(Vector3.RIGHT, -inward)
			teeth.multimesh.set_instance_transform(index, Transform3D(aim.scaled_local(Vector3(w_scale, h_scale, w_scale)), point))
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
	row.set_instance_shader_parameter(&"inst_emit_color", Color("ff8820").srgb_to_linear())
	return row


static func _anvil() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axle := Basis(Vector3.BACK, PI * 0.5)
	for side in [-1.0, 1.0]:
		var hub := Vector3(1.47 * side, 0.22, 0.0)
		surface.set_color(Color(Paint.CHARCOAL.srgb_to_linear(), 0.0))
		Geo.add_bevel_box(surface, hub - Vector3.UP * 0.18, Vector3(0.78, 0.24, 1.48), 0.08)
		Geo.add_bevel_box(surface, Vector3(0.78 * side, 0.04, 1.18 * side), Vector3(0.68, 0.11, 1.02), 0.03,
			Transform3D(Basis(Vector3.UP, -0.58), Vector3.ZERO))
		Geo.add_bevel_box(surface, Vector3(0.78 * side, 0.04, -1.18 * side), Vector3(0.68, 0.11, 1.02), 0.03,
			Transform3D(Basis(Vector3.UP, 0.58), Vector3.ZERO))
		surface.set_color(Color(Color("687c8e").srgb_to_linear(), 0.0))
		Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.36, 0.36, 0.62, 12, 0.05, Transform3D(axle, hub))
		surface.set_color(Color(Color("8ea2b5").srgb_to_linear(), 0.0))
		Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.29, 0.29, 0.68, 12, 0.03, Transform3D(axle, hub))
		surface.set_color(Color(Color("ff921e").srgb_to_linear(), 0.72))
		Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.17, 0.17, 0.79, 6, 0.025, Transform3D(axle, hub))
		for end in [-0.54, 0.54]:
			Geo.add_bevel_cyl(surface, hub + Vector3(0.12 * side, -0.035, end), 0.1, 0.1, 0.12, 6, 0.015)
	return surface.commit()


static func _tooth() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color(Paint.CHARCOAL.srgb_to_linear(), 0.0))
	Geo.add_bevel_box(surface, Vector3.ZERO, Vector3(0.41, 0.19, 0.32))
	surface.set_color(Color(Color("ff7a18").srgb_to_linear(), 0.62))
	Geo.add_bevel_box(surface, Vector3.UP * 0.12, Vector3(0.40, 0.08, 0.32), 0.012)
	surface.set_color(Color(Color("9cb0c2").srgb_to_linear(), 0.0))
	Geo.add_bevel_cyl(surface, Vector3.UP * 0.34, 0.21, 0.09, 0.39, 4, 0.025)
	surface.set_color(Color(Paint.CHARCOAL.srgb_to_linear(), 0.0))
	Geo.add_bevel_box(surface, Vector3.UP * 0.36, Vector3(0.30, 0.065, 0.23), 0.01)
	surface.set_color(Color(Color("ff941e").srgb_to_linear(), 0.45))
	Geo.add_bevel_cyl(surface, Vector3.UP * 0.57, 0.105, 0.028, 0.18, 4, 0.01)
	return surface.commit()


static func _chip() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color("ff9e24").srgb_to_linear())
	Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.045, 0.017, 0.34, 4, 0.0)
	surface.set_color(Color(Color("7d90a3").srgb_to_linear(), 0.0))
	Geo.add_bevel_cyl(surface, Vector3(0.07, -0.16, 0.0), 0.085, 0.04, 0.12, 5, 0.0)
	return surface.commit()


func set_load(charge: float) -> void:
	for teeth in _rows:
		teeth.set_instance_shader_parameter(&"inst_emit_energy", 0.52 + 3.8 * charge)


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
