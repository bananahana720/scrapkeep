extends Node

# Brindle's hull with room for the near plane, in his own frame.
const CHASSIS := AABB(Vector3(-5.1, -1.0, -7.6), Vector3(10.2, 7.0, 15.2))
const CLOSE_UP := 5.5
# Metres over the rim's lip, and how low in the picture the ball may sink to get there.
const LIP_ROOM := 0.35
const LIP_LOW := 0.48
# The lens counts as outside the bowl past the first radius, and inside again below the second.
const OUT_AT := 59.9
const IN_AT := 59.5
# The fastest the lens slides between the place the camera gave it and the one it is moved to, in metres a second.
const PACE := 20.0
# A ball that is farther on than this in one picture was put there, and the lens is put there with it.
const CUT := 4.0

# Run after frame_pod and the victory dolly. An unobstructed spring end is
# insufficient when the whole arm has crossed a plate, or starts inside one.
var rout := false
var _props: Array[MeshInstance3D] = []
var _arena
var _player
var _panels: Array[MeshInstance3D] = []
var _ship: Node3D
var _hidden := {}
var _softened := {}
var _flat := Vector4.ZERO
var _rise := 0.0
var _outside := false
# How far the last picture's lens stood from the camera's own place, as the lens looks, and where its ball was.
var _moved := Vector3.ZERO
var _last_ball := Vector3.INF


func bind(arena, player, ship: Node3D) -> void:
	process_priority = 110
	_arena = arena
	_player = player
	_ship = ship
	var curve: Dictionary = arena.ground_curve()
	_flat = curve.flat
	_rise = curve.rise
	_show_ground(_flat, _rise)
	var lip: Vector3 = arena.global_position + Vector3.UP * arena.surface_height(arena.BANK_R)
	RenderingServer.global_shader_parameter_set(&"bowl_rim", Vector4(lip.x, lip.y, lip.z, arena.BANK_R))
	for child in arena.get_children():
		if child is MeshInstance3D and child.get_meta("bowl_surface", "") in ["Ramp", "Kicker", "Mast", "Crossbar"]:
			guard(child)
			for brace in child.find_children("*", "MeshInstance3D", true, false):
				guard(brace)
		elif child.name.begins_with("KickerWedge"):
			for shell in child.find_children("*", "MeshInstance3D", true, false):
				guard(shell)
	for mesh: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.get_aabb().size.length() >= 1.0:
			_panels.append(mesh)


func _exit_tree() -> void:
	_show_ground(Vector4.ZERO, 0.0)
	RenderingServer.global_shader_parameter_set(&"bowl_rim", Vector4.ZERO)


# The see-through hole around the ball opens masts, ramps and hulls. It never opens the bowl itself.
static func _show_ground(flat: Vector4, rise: float) -> void:
	RenderingServer.global_shader_parameter_set(&"bowl_ground", flat)
	RenderingServer.global_shader_parameter_set(&"bowl_rise", rise)


func guard(prop: MeshInstance3D) -> void:
	_props.append(prop)


static func blocks(panel: MeshInstance3D, lens: Vector3, ball: Vector3, margin := 0.25) -> bool:
	var pose := panel.global_transform
	if absf(pose.basis.determinant()) < 0.000001:
		return false
	var local := pose.affine_inverse()
	var box := panel.get_aabb().grow(margin)
	return box.has_point(local * lens) or box.intersects_segment(local * lens, local * ball) != null


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(_player):
		return
	clear_view(camera, _player.shown_position(), delta)


# The next picture starts afresh and is not eased from the last one.
func forget_lens() -> void:
	_last_ball = Vector3.INF


# `delta` is the time since the last picture. Without one the lens goes to its place at once.
func clear_view(camera: Camera3D, ball: Vector3, delta := INF) -> void:
	var lens := camera.get_camera_transform().origin
	var given := lens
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
		# The focus follows his hat. Fit the boots and the wreck below it
		# when the pilot rolls uphill past the tumbling admiral.
		var height := maxf(framed.y + 1.35, 3.25 - framed.y) / (0.80 * half_height)
		# Limit the shot size, not the distance the winner can roll past him.
		var retreat := maxf(0.0, framed.z + clampf(maxf(side, height), 6.5, 24.0))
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
	# Near the rim a steep bank may consume the entire spring arm.
	# Slide along the slope rather than shrink the picture into the
	# ability bar, and always end on the playing side of the bank.
	if not rout:
		var framed := _bank_eye(camera, lens, ball)
		camera.global_position += framed - lens
		lens = framed
		var outside := _out_of_hull(camera, lens, ball)
		camera.global_position += outside - lens
		lens = outside
		var over := _over_lip(camera, lens, ball)
		var slid := _slide(camera, given, over, ball, delta)
		camera.global_position += slid - lens
		lens = slid
	else:
		forget_lens()
	_look_in(_arena.radius_of(lens))
	# Solid scenery already has the shared per-pixel ball cutaway. Only
	# soften the whole prop for the airborne rider during the rout.
	if rout:
		for prop in _props:
			if not is_instance_valid(prop):
				continue
			var soft := _softened.has(prop)
			var cover := rider != null and blocks(prop, lens, rider.global_position, 1.2 if soft else 0.93)
			if soft == cover:
				continue
			prop.set_instance_shader_parameter("rout_fade", 0.82 if cover else 0.0)
			if cover:
				_softened[prop] = true
			else:
				_softened.erase(prop)
	for mesh in _panels:
		if not is_instance_valid(mesh) or (not mesh.is_visible_in_tree() and not _hidden.has(mesh)):
			continue
		var faded := _hidden.has(mesh)
		if blocks(mesh, lens, ball, 0.55 if faded else 0.28):
			if not faded:
				_hidden[mesh] = mesh.layers
			mesh.layers = 0
		elif faded:
			mesh.layers = _hidden[mesh]
			_hidden.erase(mesh)


# What is in the way can change from one picture to the next, and then the best place is metres off, even on the other
# side of his hull. The lens goes there and never jumps. On its way it stays over the bowl.
func _slide(camera: Camera3D, given: Vector3, to: Vector3, ball: Vector3, delta: float) -> Vector3:
	var cut := not _last_ball.is_finite() or _last_ball.distance_to(ball) > CUT
	_last_ball = ball
	var view := camera.global_basis.orthonormalized()
	var goal := (to - given) * view
	if cut or _moved.distance_to(goal) <= PACE * delta:
		_moved = goal
		return to
	var at := given + view * _moved.move_toward(goal, PACE * delta)
	at.y = maxf(at.y, _arena.ground(at) + 0.42)
	_moved = (at - given) * view
	return at


# The lens never rests inside his hull. It comes out on the ball's side while that leaves the ball
# room in the picture, otherwise it backs out along its own axis and the hull before it is lifted away.
func _out_of_hull(camera: Camera3D, lens: Vector3, ball: Vector3) -> Vector3:
	if not is_instance_valid(_ship) or not _ship.is_inside_tree():
		return lens
	var pose := _ship.global_transform.orthonormalized()
	var local := pose.affine_inverse() * lens
	if not CHASSIS.has_point(local):
		return lens
	var ahead: Variant = CHASSIS.intersects_segment(pose.affine_inverse() * ball, local)
	if ahead != null and (pose * (ahead as Vector3)).distance_to(ball) >= CLOSE_UP:
		return pose * (ahead as Vector3)
	var back := camera.global_basis.z
	for step in 40:
		lens += back * 0.5
		lens.y = maxf(lens.y, _arena.ground(lens) + 0.42)
		if not CHASSIS.has_point(pose.affine_inverse() * lens):
			break
	return lens


# Behind a ball at the rim there is no room inside the bowl. Out there the lens looks in over the lip.
func _over_lip(camera: Camera3D, lens: Vector3, ball: Vector3) -> Vector3:
	var out: float = _arena.radius_of(lens)
	var rim: float = _arena.BANK_R
	if out <= rim or _arena.radius_of(ball) >= rim:
		return lens
	var from := Vector2(ball.x - _arena.global_position.x, ball.z - _arena.global_position.z)
	var toward := Vector2(lens.x - ball.x, lens.z - ball.z)
	var a := toward.length_squared()
	var b := from.dot(toward)
	var share := (-b + sqrt(maxf(b * b - a * (from.length_squared() - rim * rim), 0.0))) / maxf(a, 0.001)
	var lip: float = _arena.global_position.y + _arena.surface_height(rim) + LIP_ROOM
	var need := ball.y + (lip - ball.y) / clampf(share, 0.05, 1.0) - lens.y
	if need <= 0.0:
		return lens
	var half := tan(deg_to_rad(camera.fov * 0.5))
	var framed := camera.global_basis.inverse() * (ball - lens)
	var up := camera.global_basis.inverse() * Vector3.UP
	# Solve framed.y - h * up.y = -LIP_LOW * half * depth, with the depth moving along.
	var room := (framed.y - LIP_LOW * half * framed.z) / maxf(up.y - LIP_LOW * half * up.z, 0.05)
	return lens + Vector3.UP * clampf(need, 0.0, maxf(room, 0.0))


# From outside, the lip and the wall stand before the ball like a mast does, so the hole opens them too.
func _look_in(radius: float) -> void:
	var out := radius > (IN_AT if _outside else OUT_AT)
	if out == _outside:
		return
	_outside = out
	_show_ground(Vector4.ZERO if out else _flat, 0.0 if out else _rise)


func looking_in() -> bool:
	return _outside


func _bank_eye(camera: Camera3D, lens: Vector3, ball: Vector3) -> Vector3:
	var local := camera.global_basis.inverse() * (lens - ball)
	var half := tan(deg_to_rad(camera.fov * 0.5))
	if local.z <= 0.0:
		return lens
	var depth := maxf(local.z, 4.6 / half)
	var ceiling := depth * half * 0.38
	if local.y <= ceiling and depth == local.z:
		return lens
	var eye := ball + camera.global_basis * Vector3(local.x, minf(local.y, ceiling), depth)
	# A bank steepens outward and the sightline does not. Closer to the ball the lens clears it
	# at the same place in the picture.
	for step in 6:
		if eye.y >= _arena.ground(eye) + 0.42 or depth <= 4.6 / half:
			break
		depth = maxf(depth * 0.92, 4.6 / half)
		eye = ball + camera.global_basis * Vector3(local.x, minf(local.y, depth * half * 0.38), depth)
	# On a cross-slope pass, slide downhill in the picture plane.
	var ground: float = _arena.ground(eye) + 0.42
	if eye.y < ground:
		var across := camera.global_basis.x
		var radial: Vector3 = (eye - _arena.global_position).slide(Vector3.UP)
		var dot := radial.normalized().dot(across)
		var room := depth * half * 0.52
		var slide := minf(room, (ground - eye.y) / maxf(absf(dot), 0.25))
		eye -= across * signf(dot) * slide * smoothstep(0.15, 0.55, absf(dot))
		eye.y = maxf(eye.y, _arena.ground(eye) + 0.42)
	return eye
