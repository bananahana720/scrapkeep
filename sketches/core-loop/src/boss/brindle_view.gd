extends Node

const ClearViewProps := preload("res://src/world/clear_view_props.gd")

# Run after frame_pod and the victory dolly. An unobstructed spring end is
# insufficient when the whole arm has crossed a plate, or starts inside one.
var rout := false
var focus: Node3D
var _props: Array[MeshInstance3D] = []
var _arena
var _player
var _panels: Array[MeshInstance3D] = []
var _hidden := {}
var _ribs: MultiMesh
var _frames: Array[Transform3D] = []
var _occluded := {}


func bind(arena, player, ship: Node3D) -> void:
	process_priority = 110
	_arena = arena
	_player = player
	# The ramp cheeks are solid, double-sided wedges in the arena, outside
	# Requisition's contact-subject hierarchy. The lens can be inside one.
	var braces := arena.get_node_or_null("RivetedRampChevrons") as MultiMeshInstance3D
	if braces != null:
		_ribs = braces.multimesh
		for i in _ribs.instance_count:
			_frames.append(_ribs.get_instance_transform(i))
	for child in arena.get_children():
		if child is MeshInstance3D and child.get_meta("bowl_surface", "") in ["Ramp", "Kicker", "Mast", "Crossbar"]:
			guard(child)
			for brace in child.find_children("*", "MeshInstance3D", true, false):
				guard(brace)
		elif child is MeshInstance3D and child.name.begins_with("VentNozzle_"):
			# The decorative riser has no collider. Seat its lip below the
			# ball centre, keeping the full width of the outlet and flange.
			var bounds: AABB = child.get_aabb()
			child.scale.y = 0.8 / bounds.size.y
			child.global_position.y = arena.ground(child.global_position) - bounds.position.y * child.scale.y
			ClearViewProps.mark(child)
		elif child.name.begins_with("KickerWedge"):
			for shell in child.find_children("*", "MeshInstance3D", true, false):
				guard(shell)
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
		var framed := camera.get_camera_transform().affine_inverse() * rider.global_position
		var area := camera.get_viewport().get_visible_rect().size
		var half_height := tan(deg_to_rad(camera.fov * 0.5))
		var half_width := half_height * area.aspect()
		# The airborne rider spans about four metres. Leave room for
		# his tumble even if he skids across the outer third of the shot.
		var side := (absf(framed.x) + 2.4) / (0.78 * half_width)
		var top := (absf(framed.y) + 1.2) / (0.87 * half_height)
		var retreat := clampf(maxf(6.5, maxf(side, top)) + framed.z, 0.0, 18.0)
		if retreat > 0.0:
			camera.global_position += back * retreat
			lens += back * retreat
	# A shove can put the spring endpoint in empty space beyond the
	# 60 m rim. The sightline then cuts through the riveted inner wall.
	# Retract along the lens-to-ball segment, keeping the ball centred.
	var edge: float = _arena.BANK_R - 0.65
	var flat: Vector3 = (lens - _arena.global_position).slide(Vector3.UP)
	if flat.length_squared() > edge * edge:
		var toward := (ball - lens).slide(Vector3.UP)
		var a := toward.length_squared()
		var b := flat.dot(toward)
		var disc := b * b - a * (flat.length_squared() - edge * edge)
		var shift := flat.limit_length(edge) - flat
		if a > 0.001 and disc >= 0.0 and b < 0.0:
			var share := (-b - sqrt(disc)) / a
			if share < 0.66:
				shift = (ball - lens) * share
		camera.global_position += shift
		lens += shift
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
		if mesh in _props:
			margin += 0.65
		var aim := rider if rider != null else focus
		var covers_target := is_instance_valid(aim) and mesh in _props and blocks(mesh, lens, aim.global_position, margin)
		if covers_target or blocks(mesh, lens, ball, margin):
			if not faded:
				_hidden[mesh] = mesh.layers
				_set_braces(mesh, false)
			mesh.layers = 0
		elif faded:
			mesh.layers = _hidden[mesh]
			_hidden.erase(mesh)
			_set_braces(mesh, true)


# Riveted supports share one draw call across all ramps. Compact the
# visible instances only when a wedge enters or leaves the sightline.
func _set_braces(mesh: MeshInstance3D, show: bool) -> void:
	if _ribs == null or not mesh.has_meta("ramp_index"):
		return
	var index: int = mesh.get_meta("ramp_index")
	if show:
		_occluded.erase(index)
	else:
		_occluded[index] = true
	var count := 0
	for i in _frames.size():
		if not _occluded.has(i):
			_ribs.set_instance_transform(count, _frames[i])
			count += 1
	_ribs.visible_instance_count = count
