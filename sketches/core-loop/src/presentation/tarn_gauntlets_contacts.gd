extends RefCounted

const Glyph := preload("res://assets/shaders/fx_glyph.gdshader")
const KillMark := preload("res://src/presentation/kill_mark.gd")

var _meter: Node3D
var _effects: Node3D
var _marks: Node3D


func _init(world: Node) -> void:
	if world == null:
		return
	_meter = world.get_node_or_null("PlayerFxRoot/DunkGlow")
	_effects = world.get_node_or_null("PresentationFx")
	_marks = world.get_node_or_null("PresentationFx/KillMark")


func seat_meter(center: Vector3) -> void:
	if is_instance_valid(_meter) and _meter.visible:
		_meter.global_position = center - Vector3.UP * 0.53


func plant(at: Vector3, normal: Vector3, strength: float) -> void:
	if not is_instance_valid(_effects):
		return
	var axis := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var camera := _effects.get_viewport().get_camera_3d()
	var across := camera.global_basis.x if camera != null else Vector3.RIGHT
	across = across.slide(axis).normalized()
	if across.is_zero_approx():
		across = axis.cross(Vector3.BACK).normalized()
	var floor_hit := at - axis * 0.91
	var ring := at + Vector3.UP * 0.15
	var center := at + Vector3.UP * 0.2
	var reach := across * 1.64
	for node in _effects.get_children():
		if not node is Node3D or not node.visible:
			continue
		var origin: Vector3 = node.global_position
		if node is GPUParticles3D and origin.is_equal_approx(ring):
			if node.name.begins_with("Fx_slam_ring_"):
				node.global_position = floor_hit
			elif node.name.begins_with("Fx_slam_dust_"):
				node.global_position = floor_hit + reach
		elif node is CPUParticles3D and strength >= 0.65:
			if node.name.begins_with("Burst_dust_") and origin.is_equal_approx(center + axis * 0.2):
				node.global_position = floor_hit - reach
			elif node.name.begins_with("Burst_debris_") and origin.is_equal_approx(center + axis * 0.35):
				node.global_position = floor_hit + reach
		elif node is MeshInstance3D and node.material_override is ShaderMaterial and ((node.material_override as ShaderMaterial).shader == Glyph or node.get_instance_shader_parameter(&"tint") != null):
			if origin.is_equal_approx(ring):
				node.global_position = floor_hit
			elif strength >= 0.65:
				_spread_glyph(node, center, axis, floor_hit, reach)
	if strength >= 0.65 and is_instance_valid(_marks):
		for mark in _marks.get_children():
			if mark.visible and mark.global_position.is_equal_approx(center + axis * 0.25) and mark.material_override.get_shader_parameter("mode") == KillMark.MODE_SHOCKWAVE:
				mark.global_position = floor_hit - reach * 1.19


static func _spread_glyph(node: Node3D, center: Vector3, axis: Vector3, floor_hit: Vector3, reach: Vector3) -> void:
	var origin := node.global_position
	var ray := origin - (center + axis * 0.45)
	if origin.is_equal_approx(center + axis * 0.14):
		node.global_position = floor_hit + axis * 0.05
	elif origin.is_equal_approx(center + axis * 0.65):
		node.global_position = floor_hit + reach * 1.2
	elif origin.is_equal_approx(center + axis * 0.5):
		node.global_position = floor_hit - reach
	elif absf(ray.length() - 0.35) < 0.001 and absf(ray.dot(axis) - 0.1515) < 0.001:
		node.global_position = floor_hit + ray + (reach if ray.dot(reach) >= 0 else -reach)
