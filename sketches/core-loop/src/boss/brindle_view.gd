extends Node

# Run after frame_pod and the victory dolly. An unobstructed spring end is
# insufficient when the whole arm has crossed a plate, or starts inside one.
var _arena
var _player
var _panels: Array[MeshInstance3D] = []
var _hidden := {}


func bind(arena, player, ship: Node3D) -> void:
	process_priority = 110
	_arena = arena
	_player = player
	# The ramp cheeks are solid, double-sided wedges in the arena, outside
	# Requisition's contact-subject hierarchy. The lens can be inside one.
	for child in arena.get_children():
		if child is MeshInstance3D and child.get_meta("bowl_surface", "") in ["Ramp", "Kicker", "Mast", "Crossbar"]:
			_panels.append(child)
	for mesh: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.get_aabb().size.length() >= 1.0:
			_panels.append(mesh)


static func blocks(panel: MeshInstance3D, lens: Vector3, ball: Vector3, margin := 0.25) -> bool:
	var pose := panel.global_transform
	if absf(pose.basis.determinant()) < 0.000001:
		return false
	var local := pose.affine_inverse()
	var box := panel.get_aabb().grow(margin)
	return box.has_point(local * lens) or box.intersects_segment(local * lens, local * ball) != null


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(_player):
		return
	clear_view(camera, _player.shown_position())


func clear_view(camera: Camera3D, ball: Vector3) -> void:
	var lens := camera.get_camera_transform().origin
	# A hull probe may choose an empty point beneath the thin, double-sided
	# riveted bowl floor. Keep the near plane on the playing side of the bank.
	var lift: float = _arena.ground(lens) + 0.42 - lens.y
	if lift > 0.0:
		camera.global_position.y += lift
		lens.y += lift
	for mesh in _panels:
		if not is_instance_valid(mesh) or not mesh.is_visible_in_tree():
			continue
		var faded := _hidden.has(mesh)
		if blocks(mesh, lens, ball, 0.55 if faded else 0.28):
			if not faded:
				_hidden[mesh] = mesh.transparency
			mesh.transparency = 1.0
		elif faded:
			mesh.transparency = _hidden[mesh]
			_hidden.erase(mesh)
