extends Node3D

signal bolt(from: Vector3, to: Vector3)
signal fracture(at: Vector3)
# One beat of the post that waits for the bolt, and how much of the fuse is gone.
signal called(at: Vector3, burnt: float)

const Rig := preload("res://src/world/events/perch_rig.gd")
const Mind := preload("res://src/combat/warden_mind.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const FOOT := Mind.FOOT_M
const GAP := Mind.GAP_M
const FALL_S := 0.68
const STONE_SCALE := 0.16
const HELP_S := 20.0
# Before the first delivery the help comes sooner.
const FIRST_HELP_S := 8.0
# A ball this near the bolt is coming for it.
const COMING_M := 60.0
const CALL_SLOW_S := 1.1
const CALL_FAST_S := 0.5
const SOURCE := Color("80faff")
const SINK := Color("fff3a6")
const COLD := Color("637485")

var active := false
var source := Vector3.INF
var destination := Vector3.INF
var _feet: Array[Vector3] = []
var _rings: Array[MeshInstance3D] = []
var _arrows: Array[Node3D] = []
var _center := Vector3.ZERO
var _gap_arrow: Node3D
var _beam: MeshInstance3D
var _call_wait := 0.0
var _beat := 0.0
var _idle := 0.0
var _split := false
var _mouth := 0.0
var _lined_up := false
var _crashing := false
var _hand
var _carry
var _rows
var _terrain
var _rig: Rig
var _landmark_scale := Vector3.ONE
var _hidden: Array[Node3D] = []
var _fall := 0.0
var _standing: Array[Transform3D] = []
var _road: Array[Transform3D] = []
var _shapes: Array[CollisionShape3D] = []
var _halves: Array[StaticBody3D] = []
var _shells: Array[Node3D] = []


func start(hand, carry, terrain, rows) -> void:
	_hand = hand
	_carry = carry
	_terrain = terrain
	_rows = rows
	# The intact spire remains full height on the climb. Once engaged,
	# its 50 m base retracts to 8 m, clear of all three chord routes.
	if is_instance_valid(_rows) and is_instance_valid(_rows.landmark):
		_landmark_scale = _rows.landmark.scale
		_rows.landmark.scale = _landmark_scale * STONE_SCALE
		_rows.landmark.hide()
	var mind = hand.mount_driver
	for offset: Vector3 in mind.perch_offsets:
		var at: Vector3 = hand.home + offset
		at.y = terrain.height(at.x, at.z)
		_feet.append(at)
		_rings.append(_ring(at))
		_arrows.append(_arrow(at))
		_arrows[-1].name = "Arrows%d" % (_arrows.size() - 1)
	var mark: Vector2 = terrain.map().beacon
	_center = Vector3(mark.x, terrain.height(mark.x, mark.y), mark.y)
	_gap_arrow = Node3D.new()
	add_child(_gap_arrow)
	_gap_arrow.global_position = _center
	_gap_arrow.visible = false
	Rig.arrows(_gap_arrow, SOURCE, 2, GAP + 9.5)
	_beam = Rig.beam()
	add_child(_beam)
	mind.start_relay(hand, _center)
	_rig = Rig.new()
	add_child(_rig)
	_rig.setup(_feet, hand.home)
	for side in [-1, 1]:
		_shells.append(_rig.stone(side, _center))
	mind.took_off.connect(_hop)
	mind.lightning_at.connect(_aimed)
	_carry.mark_perch(Vector3.INF)
	active = true


func _aimed(at: Vector3) -> void:
	if active:
		bolt.emit(_hand.global_position, at)


func _hop(previous: int, next: int) -> void:
	if not active:
		return
	var mind = _hand.mount_driver
	_rig.light_post(next)
	_rig.jump(_hand.home + mind.perch_offsets[previous], _hand.home + mind.perch_offsets[next], mind.ARC_RISE)
	destination = _feet[next]
	source = _center if _split else _feet[previous]
	_carry.mark_perch(source)
	_flash()
	_show_feet()


func _flash() -> void:
	if _split:
		bolt.emit(_center + Vector3(-GAP, 2, 0), _center + Vector3(GAP, 2, 0))
	else:
		bolt.emit(source + Vector3.UP * 70.0, source)


# One place at a time: first where the bolt is, then, with the bolt on the ball, the post it belongs to.
func _show_feet() -> void:
	var goal := target()
	var carrying: bool = _carry.seconds_left() > 0.0
	for i in _feet.size():
		var here: bool = _feet[i] == goal
		var receiving := not _crashing and _feet[i] == destination
		_rings[i].material_override.albedo_color = SINK if receiving else (SOURCE if here else COLD)
		_arrows[i].visible = here
		if here:
			Rig.tint(_arrows[i], SINK if carrying else SOURCE)
			Rig.stamp(_arrows[i], 1.0, carrying)
	_gap_arrow.visible = _split and goal == _center
	_beam.visible = goal.is_finite()
	if _beam.visible:
		_beam.global_position = goal + Vector3.UP * (Rig.BEAM_FROM_M + Rig.BEAM_M * 0.5)
		_beam.material_override.albedo_color = Color(SINK if carrying else SOURCE, 0.6)


# The bolt is lost, but the same place gives a new one at once.
func expire() -> void:
	if not active or not is_instance_valid(_hand):
		return
	_hand.strike_expired()
	_hand.mount_driver.waits = false
	if source.is_finite():
		_carry.mark_perch(source)
		_flash()
	_show_feet()


# While the ball carries the bolt its post calls: a beat with a bell, a flash and the arrows stamping down round it,
# faster as the fuse burns.
func _call(delta: float) -> void:
	_beat += delta
	_call_wait -= delta
	var burnt: float = 1.0 - _carry.seconds_left() / _carry.FUSE_S
	if _call_wait <= 0.0:
		_call_wait = lerpf(CALL_SLOW_S, CALL_FAST_S, burnt)
		_beat = 0.0
		called.emit(destination, burnt)
	for i in _feet.size():
		if _feet[i] == destination:
			Rig.stamp(_arrows[i], _beat / CALL_FAST_S, true)


func step(delta: float, ball: Vector3) -> void:
	if _fall > 0.0:
		_lower(delta)
	if not active or not is_instance_valid(_hand):
		return
	_rig.step(delta)
	if _crashing:
		if _hand.mount_driver.phase == "down":
			_crashing = false
			_hand.finish_strike()
			_after_hit()
		return
	if _split:
		# Hold the chosen end around the midline and keep pointing into
		# the slot until the roller has actually drifted out of it.
		var d := ball - _center
		if _mouth == 0.0 or d.z * _mouth < -7.5:
			_mouth = 1.0 if d.z > 0.0 else -1.0
		_lined_up = absf(d.x) <= (GAP - 1.0 if _lined_up else GAP - 2.5)
	_idle += delta
	var carrying: bool = _carry.seconds_left() > 0.0
	# The hand stays on the post it was called to, or the ball would chase it round the bowl.
	_hand.mount_driver.waits = carrying or _wanted(ball)
	if not destination.is_finite():
		return
	if carrying:
		_call(delta)
	if _idle + 0.000001 >= (FIRST_HELP_S if _hand.chunks_left() == BossPosture.CHUNKS else HELP_S):
		_idle = 0.0
		_flash()
		bolt.emit(source + Vector3.UP, destination + Vector3.UP)
	if _carry.seconds_left() == 0.0:
		if _carry.live() and _inside(ball, source, GAP if _split else FOOT) and _carry.take():
			bolt.emit(source + Vector3.UP * 4.0, ball)
			bolt.emit(ball, destination + Vector3.UP * 4.0)
			_call_wait = 0.0
			_show_feet()
	elif _inside(ball, destination, FOOT):
		_deliver(ball, destination)


# Each hop takes the bolt to another post. It lies still until the first delivery, and later while the ball comes for it.
func _wanted(ball: Vector3) -> bool:
	if not _carry.live() or not source.is_finite():
		return false
	return _hand.chunks_left() == BossPosture.CHUNKS or Vector2(ball.x - source.x, ball.z - source.z).length() < COMING_M


func touch_hand(ball: Vector3) -> void:
	if active and not _crashing and is_instance_valid(_hand) and _carry.seconds_left() > 0.0:
		_deliver(ball, _hand.global_position)


func _deliver(ball: Vector3, at: Vector3) -> void:
	var top: Vector3 = _hand.global_position
	if not _hand.receive_strike():
		return
	_carry.spend("delivered")
	bolt.emit(ball, at)
	if at != top:
		bolt.emit(at, top)
	_crashing = is_instance_valid(_hand) and _hand.mount_driver.phase == "knocked"
	if _crashing:
		# At 20 m/s the ball crosses the post halfway through the fall.
		if _hand.chunks_left() == 1:
			_clear_post()
		_show_feet()
	else:
		_after_hit()


static func _inside(ball: Vector3, foot: Vector3, radius: float) -> bool:
	var d := ball - foot
	return d.y >= -2.0 and d.y <= 7.0 and d.x * d.x + d.z * d.z <= radius * radius


func _after_hit() -> void:
	_idle = 0.0
	source = Vector3.INF
	destination = Vector3.INF
	if is_instance_valid(_hand):
		_hand.mount_driver.waits = false
	_show_feet()
	if not active or not is_instance_valid(_hand):
		return
	if _hand.chunks_left() == 2:
		_open_gap()
	elif _hand.chunks_left() == 1:
		for i in _halves.size():
			var side := -1 if i == 0 else 1
			_halves[i].rotation.z = -side * 0.30
			_halves[i].position.x += side * 6.0


func target() -> Vector3:
	if not active or _crashing:
		return Vector3.INF
	# A crew can take the charge between hops. The old pickup is then dark.
	return destination if _carry.seconds_left() > 0.0 else _carry.needle()


func seeking_gap() -> bool:
	return _split and target() == _center


# The electrical contact stays at the centre. The visible marker leads
# around the near corner first, including a landing outside a side post.
func guide(ball: Vector3) -> Vector3:
	if not seeking_gap():
		return target()
	var d := ball - _center
	var x := absf(d.x)
	if _lined_up or x <= GAP - 2.5:
		return _center
	var side := signf(d.x)
	for foot in _feet:
		var post := foot - _center
		if post.x * side < GAP or d.z >= post.z + 14.0:
			continue
		if x > absf(post.x) + 3.0 and d.z < post.z + 7.5:
			return foot + Vector3(side * 9, 0, 10.5)
		if x > absf(post.x) - 6.0:
			return foot + Vector3(-side * 12, 0, 10.5)
	var end := _mouth if _mouth != 0.0 else (1.0 if d.z > 0.0 else -1.0)
	var corner := side * maxf(GAP + 11.0, x) if absf(d.z) < 11.5 and x > GAP else 0.0
	return _center + Vector3(corner, 0, end * 17.5)


func _ring(at: Vector3) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var hoop := TorusMesh.new()
	hoop.outer_radius = FOOT
	hoop.inner_radius = FOOT - 1.2
	ring.mesh = hoop
	ring.material_override = Rig.paint(COLD)
	add_child(ring)
	ring.global_position = at + Vector3.UP * 0.55
	return ring


func _arrow(at: Vector3) -> Node3D:
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = at
	marker.visible = false
	Rig.arrows(marker, SINK)
	return marker


func _retire(piece: Node3D) -> void:
	_hidden.append(piece)
	piece.hide()
	for shape: CollisionShape3D in piece.find_children("*", "CollisionShape3D", true, false):
		if not shape.disabled:
			_shapes.append(shape)
			shape.set_deferred("disabled", true)


func _open_gap() -> void:
	_split = true
	fracture.emit(_center)
	if is_instance_valid(_rows) and is_instance_valid(_rows.landmark):
		_retire(_rows.landmark)
	for side in [-1, 1]:
		var half := _block(Vector3(8, 40, 15), _center + Vector3(side * (GAP + 4.0), 19, 0))
		var shell := _shells[_halves.size()]
		shell.reparent(half, false)
		shell.transform = Transform3D.IDENTITY
		_halves.append(half)
	_flash()


func _block(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	body.global_position = at
	return body


func _clear_post() -> void:
	if is_instance_valid(_rows):
		for post in _rows.get_children():
			if post not in _hidden and post.has_meta("park_recipe") and post.global_position.distance_to(destination) < 2.0:
				_retire(post)


func won() -> void:
	if not active:
		return
	active = false
	_carry.spend("won")
	_carry.mark_perch(Vector3.INF)
	for ring in _rings:
		ring.hide()
	for marker in _arrows:
		marker.hide()
	_gap_arrow.hide()
	_beam.hide()
	_rig.hide()
	if _halves.is_empty() or not is_instance_valid(_hand):
		return
	# The death signal fires in the delivery tick, or on impact after
	# a knockdown. Read the live approach in both cases.
	var ball: Vector3 = _hand.target.shown_position()
	var forward: Vector3 = _hand.target.planar_velocity().normalized()
	if forward.is_zero_approx():
		forward = Vector3(destination.x - _center.x, 0, destination.z - _center.z).normalized()
	_clear_post()
	# The uphill running face is local -Z. Bury its leading edge by
	# 35 cm so a sphere coming off level ground cannot hit a step.
	var toe := ball + forward * 23.0
	toe.y = _terrain.height(toe.x, toe.z) - 0.35
	var axes := Basis.looking_at(-forward, Vector3.UP) * Basis(Vector3.RIGHT, 1.29)
	var mid := toe - axes * Vector3(0, -20, -7.5)
	for i in _halves.size():
		var half := _halves[i]
		half.collision_layer = 0
		_standing.append(half.global_transform)
		_road.append(Transform3D(axes, mid + axes.x * (-4.0 if i == 0 else 4.0)))
	_fall = FALL_S


func _lower(delta: float) -> void:
	_fall = maxf(0.0, _fall - delta)
	var fraction := 1.0 - _fall / FALL_S
	for i in _halves.size():
		var half := _halves[i]
		half.global_transform = _standing[i].interpolate_with(_road[i], fraction * fraction)
		if _fall == 0.0:
			half.collision_layer = 1
	if _fall == 0.0:
		fracture.emit(_road[0].origin)


func restore() -> void:
	active = false
	_fall = 0.0
	if is_instance_valid(_rows) and is_instance_valid(_rows.landmark):
		_rows.landmark.scale = _landmark_scale
		_rows.landmark.show()
	for piece in _hidden:
		if is_instance_valid(piece):
			piece.show()
	for shape in _shapes:
		if is_instance_valid(shape):
			shape.set_deferred("disabled", false)
	for half in _halves:
		half.collision_layer = 0


func _exit_tree() -> void:
	# Detach the lenses and their surface overrides before their RIDs retire.
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = null
		for i in mesh.get_surface_override_material_count():
			mesh.set_surface_override_material(i, null)
