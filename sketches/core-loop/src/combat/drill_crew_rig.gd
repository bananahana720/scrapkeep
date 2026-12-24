extends RefCounted

const Forge := preload("res://src/combat/creature_forge.gd")
const Geo := preload("res://src/combat/projectile.gd")
const Kit := preload("res://src/combat/enemy_model_kit.gd")
const Paint := preload("res://src/core/palette.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")

var _shoulders: Forge.Assembly
var _cutters: Forge.Assembly
var _body: Node3D
var _rest: Transform3D
var _chassis := Transform3D.IDENTITY
var _brace := -1.0
var _drive := -1.0
var _kick := -1.0
var _heat := -1.0


func _init(actor: Node3D, body: Node3D, cutters: Forge.Assembly, height: float) -> void:
	_body = body
	_rest = body.transform
	_cutters = cutters
	_shoulders = _pair(body, "DrillYokes", _armor)
	_shoulders.transform = _rest.affine_inverse()
	_shoulders.material_override = Kit.shared_archetype_material("drill_carapace", {
		"use_vertex_color": true, "mask_reaction": true, "metallic": 0.38, "roughness": 0.32,
		"specular": 0.74, "albedo": Color(1.85, 1.85, 1.88),
	})
	_shoulders.set_instance_shader_parameter(&"inst_emit_color", Color("ff9224").srgb_to_linear())
	var shade := _pair(actor, "DrillContacts", _contact)
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.vertex_color_use_as_albedo = true
	PaintKeep.hold(ink)
	shade.material_override = ink
	for index in 2:
		shade.place(index, Transform3D(Basis.IDENTITY, Vector3(0.57 - 1.14 * index, 0.022 - height, 0.0)))
	pose(0.0, 0.0, 0.0, 0.0)


static func _pair(parent: Node3D, label: String, builder: Callable) -> Forge.Assembly:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = Kit.cached_mesh(label, builder)
	batch.instance_count = 2
	var pair := Forge.Assembly.new(batch)
	pair.name = label
	pair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(pair)
	return pair


static func _armor() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color(Color("1e232a").srgb_to_linear(), 0.0))
	Geo.add_bevel_box(surface, Vector3(0, -0.12, 0), Vector3(0.51, 0.55, 1.32), 0.09)
	var axle := Basis(Vector3.BACK, PI * 0.5)
	surface.set_color(Color(Color("7b8fa3").srgb_to_linear(), 0.0))
	Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.37, 0.37, 0.8, 10, 0.045, Transform3D(axle, Vector3.ZERO))
	surface.set_color(Color(Color("8ea0b2").srgb_to_linear(), 0.05))
	Geo.add_bevel_box(surface, Vector3.ZERO, Vector3(0.7, 0.45, 1.54), 0.12,
		Transform3D(Basis(Vector3.BACK, -0.22), Vector3(0.02, 0.3, 0)))
	surface.set_color(Color(Color("e89b32").srgb_to_linear(), 0.08))
	Geo.add_bevel_box(surface, Vector3.ZERO, Vector3(0.72, 0.14, 1.56), 0.03,
		Transform3D(Basis(Vector3.BACK, -0.22), Vector3(0.04, 0.48, 0)))
	surface.set_color(Color(Color("262d36").srgb_to_linear(), 0.0))
	Geo.add_bevel_box(surface, Vector3(0, -0.31, 0), Vector3(0.59, 0.2, 1.05), 0.06)
	surface.set_color(Color(Color("5d6f80").srgb_to_linear(), 0.08))
	Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.24, 0.24, 0.09, 8, 0.025, Transform3D(axle, Vector3(0.4, 0, 0)))
	surface.set_color(Color(Color("ff881a").srgb_to_linear(), 1.0))
	Geo.add_bevel_cyl(surface, Vector3.ZERO, 0.14, 0.14, 0.075, 6, 0.015, Transform3D(axle, Vector3(0.46, 0, 0)))
	for side in [-1.0, 1.0]:
		Geo.add_bevel_box(surface, Vector3(0, 0.28, side * 0.77), Vector3(0.44, 0.11, 0.05), 0.014)
	surface.index()
	return surface.commit()


static func _contact() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 16:
		surface.set_color(Color(0.025, 0.018, 0.01, 0.83))
		surface.add_vertex(Vector3.ZERO)
		surface.set_color(Color(0, 0, 0, 0))
		for corner in [index, index + 1]:
			var angle := TAU * float(corner) / 16.0
			surface.add_vertex(Vector3(0.61 * cos(angle), 0.0, 0.86 * sin(angle)))
	return surface.commit()


func pose(brace: float, drive: float, kick: float, heat: float) -> Transform3D:
	if brace != _brace or drive != _drive:
		var pitch := Basis(Vector3.RIGHT, 0.34 * drive - 0.24 * brace)
		_chassis = Transform3D(pitch, Vector3(0.0, -0.18 * drive + 0.06 * brace, 0.26 * drive - 0.20 * brace))
		_body.transform = _chassis * _rest
		_drive = drive
	if brace != _brace or kick != _kick:
		var hinge := Basis(Vector3.RIGHT, -0.56 * kick)
		var mount := Vector3(0.92 + 0.20 * brace, 0.53 + 0.22 * kick, 0.82 - 0.44 * kick)
		_shoulders.place(0, Transform3D(hinge, mount))
		mount.x = -mount.x
		_shoulders.place(1, Transform3D(hinge * Basis(Vector3.UP, PI), mount))
		_brace = brace
		_kick = kick
	if heat != _heat:
		_shoulders.set_instance_shader_parameter(&"inst_emit_energy", 0.65 + 3.2 * heat)
		_cutters.set_instance_shader_parameter(&"inst_emit_energy", 0.78 + 3.8 * heat)
		_heat = heat
	return _chassis
