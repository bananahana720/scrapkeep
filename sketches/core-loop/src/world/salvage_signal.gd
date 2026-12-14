extends Node3D

const Hardware := preload("res://src/world/salvage_hardware.gd")
const Shower := preload("res://src/world/salvage_shower.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

var _face: MeshInstance3D
var _enabled := true
var _calm := false


static func mount(parent: Node3D, at: Vector3, shape: String, size := 1.0) -> Node3D:
	var mark := new()
	mark.name = "SalvageSignal"
	mark.position = at
	mark.scale = Vector3.ONE * size
	parent.add_child(mark)
	mark._face = Hardware.badge(mark, shape)
	mark._face.extra_cull_margin = 1.4
	mark._face.set_instance_shader_parameter("follow", 1.0)
	mark._sync()
	return mark


func available(enabled: bool) -> void:
	if enabled != _enabled:
		_enabled = enabled
		_sync()


func top_height() -> float:
	# Reserve the whole coin and its bob even while an unaffordable offer is contracted.
	return position.y + scale.y * (_face.mesh.get_aabb().end.y + 0.14)


func finish(won: bool) -> void:
	if not visible:
		return
	hide()
	set_process(false)
	if won:
		Shower.spill(get_parent(), position, 0.0, 0.38 * scale.x)


func _process(_delta: float) -> void:
	if _calm != (MotionPrefs.reduced_motion or FlashGuard.on):
		_sync()


func _sync() -> void:
	_calm = MotionPrefs.reduced_motion or FlashGuard.on
	_face.scale = Vector3.ONE * (1.0 if _enabled else 0.72)
	_face.set_instance_shader_parameter("lit", 1.0 if _enabled else 0.06)
	_face.set_instance_shader_parameter("motion", 1.0 if _enabled and not _calm else 0.0)
