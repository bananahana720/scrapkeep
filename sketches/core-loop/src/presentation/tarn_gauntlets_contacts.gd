extends RefCounted

const Glyph := preload("res://assets/shaders/fx_glyph.gdshader")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

var _meter: Node3D
var _effects: Node3D


func _init(world: Node) -> void:
	if world == null:
		return
	_meter = world.get_node_or_null("PlayerFxRoot/DunkGlow")
	_effects = world.get_node_or_null("PresentationFx")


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
				FxLibrary.place(node, floor_hit)
			elif node.name.begins_with("Fx_slam_dust_"):
				node.global_position = floor_hit + reach
		elif node is CPUParticles3D and strength >= 0.65:
			if node.name.begins_with("Burst_dust_") and origin.is_equal_approx(center + axis * 0.2):
				node.global_position = floor_hit - reach
			elif node.name.begins_with("Burst_debris_") and origin.is_equal_approx(center + axis * 0.35):
				node.global_position = floor_hit + reach
		elif node is MeshInstance3D and origin.is_equal_approx(ring) and node.material_override is ShaderMaterial and ((node.material_override as ShaderMaterial).shader == Glyph or node.get_instance_shader_parameter(&"tint") != null):
			node.global_position = floor_hit
