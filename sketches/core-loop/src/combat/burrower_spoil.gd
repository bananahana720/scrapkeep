extends RefCounted

const Forge := preload("res://src/combat/creature_forge.gd")
const Kit := preload("res://src/combat/enemy_model_kit.gd")
const Geo := preload("res://src/combat/projectile.gd")
const STONES := 14
const PLUMES := 7
const SETTLE := 0.55

var _stones: Forge.Assembly
var _haze: Forge.Assembly
var _breach := Vector3.ZERO
var _wake := Vector3.ZERO


func _init(parent: Node3D) -> void:
	_stones = _batch(parent, "BasaltClods", STONES + PLUMES, _clod)
	_stones.material_override = Kit.shared_archetype_material("burrow_basalt", {
		"use_vertex_color": true, "mask_reaction": true, "use_painted_tex": false, "roughness": 0.93,
	})
	_stones.set_instance_shader_parameter(&"inst_emit_color", Color("ff9220").srgb_to_linear())
	_haze = _batch(parent, "BurrowContact", PLUMES + 1, _falloff)


func _batch(parent: Node3D, label: String, count: int, build: Callable) -> Forge.Assembly:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = label == "BurrowContact"
	batch.mesh = Kit.cached_mesh(label, build)
	batch.instance_count = count
	var part := Forge.Assembly.new(batch)
	part.name = label
	part.top_level = true
	part.visible = false
	part.set_meta("no_shadow", true)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _clod() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_color(Color(0.085, 0.105, 0.130, 0.0))
	Geo.add_bevel_cyl(surface, Vector3.DOWN * 0.14, 0.44, 0.49, 0.46, 5, 0.06)
	surface.set_color(Color(1.0, 0.44, 0.06, 1.0))
	Geo.add_bevel_cyl(surface, Vector3.UP * 0.095, 0.47, 0.41, 0.075, 5, 0.0)
	surface.set_color(Color(0.145, 0.175, 0.210, 0.0))
	Geo.add_bevel_cyl(surface, Vector3(0.04, 0.28, -0.02), 0.42, 0.18, 0.34, 5, 0.05)
	return surface.commit()


func _falloff() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 16:
		surface.set_color(Color.WHITE)
		surface.add_vertex(Vector3.ZERO)
		surface.set_color(Color.TRANSPARENT)
		for edge in [index, index + 1]:
			surface.add_vertex(Vector3.RIGHT.rotated(Vector3.UP, TAU * edge / 16.0))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.set_material(material)
	return surface.commit()


func breach(point: Vector3) -> void:
	_breach = point


func dive(point: Vector3) -> void:
	_wake = point


func hide() -> void:
	_stones.visible = false
	_haze.visible = false


func pose(point: Vector3, clock: float, charge: float, live: float, wake: float, motion: float) -> void:
	var surfaced := live >= 0.0
	var trailing := wake >= 0.0 and wake < SETTLE and motion > 0.0
	var eject := surfaced and live < SETTLE and motion > 0.0
	_haze.visible = surfaced or trailing
	if _haze.visible:
		_haze.global_position = point
		_haze.multimesh.visible_instance_count = PLUMES + 1 if trailing or eject else 1
		_haze.place(0, Transform3D(Basis.from_scale(Vector3(1.38, 1.0, 1.15)), Vector3.UP * 0.045))
		_haze.multimesh.set_instance_color(0, Color(0.022, 0.013, 0.017, 0.85 if surfaced else 0.0))
	_stones.visible = not surfaced or eject
	if not _stones.visible:
		return
	_stones.global_position = _breach if eject else point
	_stones.multimesh.visible_instance_count = STONES + PLUMES if trailing else STONES
	_stones.set_instance_shader_parameter(&"inst_emit_energy", 0.38 + 2.4 * charge * charge)
	var age := clampf((live if eject else wake) / SETTLE, 0.0, 1.0)
	if eject or trailing:
		_scatter((_breach if eject else _wake) - point, age, trailing)
	for index in STONES:
		var inner := index < 5
		var turn := TAU * (index / 5.0 if inner else (index - 5) / 9.0)
		var seed_angle := index * 2.4
		var beat := sin(clock * 9.0 + seed_angle) * motion
		var radius := 0.37 if inner else 0.94
		var height := (0.19 if inner else 0.02) + 0.075 * beat + charge * (0.28 if inner else 0.12)
		var size := 0.85 + 0.18 * cos(seed_angle)
		var tall := (1.32 + 0.16 * sin(seed_angle)) if inner else (0.76 + 0.16 * absf(sin(seed_angle)))
		var roll := (0.34 if inner else 0.54) * sin(seed_angle) + 0.24 * beat - (0.28 if inner else 0.12)
		if eject:
			var arc := 4.0 * age * (1.0 - age)
			radius += age * 1.5
			height = 0.15 + arc * 1.55 * size
			size *= 1.0 - smoothstep(0.0, 0.95, age) * 0.94
			roll += age * 5.0
		var radial := Basis(Vector3.UP, turn + 0.62 * clock * motion)
		var stone := radial * Basis(Vector3.BACK, roll) * Basis.from_scale(Vector3(1.0, tall, 0.86) * size)
		_stones.place(index, Transform3D(stone, radial * Vector3(radius, height, 0.0)))


func _scatter(offset: Vector3, age: float, trailing: bool) -> void:
	for index in PLUMES:
		var drift := Vector3.RIGHT.rotated(Vector3.UP, TAU * index / PLUMES)
		var center := offset + drift * (0.46 + age * 1.3) + Vector3.UP * (0.13 + 0.38 * age)
		var puff := Basis(drift, 0.72) * Basis.from_scale(Vector3.ONE * (0.62 + age * 0.72))
		_haze.place(index + 1, Transform3D(puff, center))
		_haze.multimesh.set_instance_color(index + 1, Color(0.62, 0.41, 0.25, 0.60 * (1.0 - age)))
		if trailing:
			var chip := Basis(drift, age * 7.0).scaled(Vector3.ONE * (0.32 - 0.28 * age))
			var hop := age * (1.0 - age) * (1.4 + 0.5 * sin(index * 2.4))
			_stones.place(STONES + index, Transform3D(chip, offset + drift * (0.87 + age) + Vector3.UP * hop))
