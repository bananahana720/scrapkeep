extends Node

# Run after frame_pod and the victory dolly. An unobstructed spring end is
# insufficient when the whole arm has crossed a plate, or starts inside one.
var rout := false
var focus: Node3D
var _props: Array[MeshInstance3D] = []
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
			guard(child)
	for mesh: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.get_aabb().size.length() >= 1.0:
			_panels.append(mesh)


func guard(prop: MeshInstance3D) -> void:
	_props.append(prop)
	_panels.append(prop)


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
	# Let the wreck skid downhill without taking the rider through the lens.
	# Back along the existing optical axis, preserving both player angles.
	var rider := get_tree().get_first_node_in_group("brindle_rout_focus") as Node3D if rout else null
	if rider != null:
		var back := camera.global_basis.z
		var separation := (lens - rider.global_position).dot(back)
		var retreat := clampf(6.5 - separation, 0.0, 12.0)
		if retreat > 0.0:
			camera.global_position += back * retreat
			lens += back * retreat
	# A hull probe may choose an empty point beneath the thin, double-sided
	# riveted bowl floor. Keep the near plane on the playing side of the bank.
	var lift: float = _arena.ground(lens) + 0.42 - lens.y
	if lift > 0.0:
		camera.global_position.y += lift
		lens.y += lift
	for mesh in _panels:
		if not is_instance_valid(mesh) or (not mesh.is_visible_in_tree() and not _hidden.has(mesh)):
			continue
		var faded := _hidden.has(mesh)
		var margin := 0.55 if faded else 0.28
		var aim := rider if rider != null else focus
		var covers_target := is_instance_valid(aim) and mesh in _props and blocks(mesh, lens, aim.global_position, margin)
		if covers_target or blocks(mesh, lens, ball, margin):
			if not faded:
				_hidden[mesh] = mesh.layers
			mesh.layers = 0
		elif faded:
			mesh.layers = _hidden[mesh]
			_hidden.erase(mesh)
