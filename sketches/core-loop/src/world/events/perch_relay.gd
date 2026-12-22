extends Node3D

signal bolt(from: Vector3, to: Vector3)

const FOOT := 14.0
const GAP := 8.0
const HELP_S := 20.0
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
var _idle := 0.0
var _split := false
var _crashing := false
var _hand
var _carry
var _rows
var _hidden: Node3D
var _shapes: Array[CollisionShape3D] = []
var _halves: Array[StaticBody3D] = []


func start(hand, carry, terrain, rows) -> void:
	_hand = hand
	_carry = carry
	_rows = rows
	var mind = hand.mount_driver
	mind.start_relay(hand)
	for offset: Vector3 in mind.perch_offsets:
		var at: Vector3 = hand.home + offset
		at.y = terrain.height(at.x, at.z)
		_feet.append(at)
		_rings.append(_ring(at))
		_arrows.append(_arrow(at))
	var mark: Vector2 = terrain.map().beacon
	_center = Vector3(mark.x, terrain.height(mark.x, mark.y), mark.y)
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


func _show_feet() -> void:
	for i in _feet.size():
		var receiving := _feet[i] == destination
		var giving: bool = _feet[i] == _carry.needle()
		_rings[i].material_override.albedo_color = SINK if receiving else (SOURCE if giving else COLD)
		_arrows[i].visible = receiving


func step(delta: float, ball: Vector3) -> void:
	if not active or not is_instance_valid(_hand):
		return
	if _crashing:
		if _hand.mount_driver.phase == "down":
			_crashing = false
			_hand.finish_strike()
			_after_hit()
		return
	_idle += delta
	if not destination.is_finite():
		return
	if _idle + 0.000001 >= HELP_S:
		_idle = 0.0
		_flash()
		bolt.emit(source + Vector3.UP, destination + Vector3.UP)
	if _carry.seconds_left() == 0.0:
		if _carry.live() and _inside(ball, source, GAP if _split else FOOT) and _carry.take():
			bolt.emit(source + Vector3.UP * 4.0, ball)
			_show_feet()
	elif _inside(ball, destination, FOOT):
		var top: Vector3 = _hand.global_position
		if _hand.receive_strike():
			_carry.spend()
			bolt.emit(ball, destination)
			bolt.emit(destination, top)
			_crashing = is_instance_valid(_hand) and _hand.mount_driver.phase == "knocked"
			if not _crashing:
				_after_hit()


static func _inside(ball: Vector3, foot: Vector3, radius: float) -> bool:
	var d := ball - foot
	return d.y >= -2.0 and d.y <= 7.0 and d.x * d.x + d.z * d.z <= radius * radius


func _after_hit() -> void:
	_idle = 0.0
	source = Vector3.INF
	destination = Vector3.INF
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


# A ground ring can pass directly through the chase view on a fast turn.
# Discard its near pixels rather than hiding an entire distant marker.
static func _marker_paint(tint: Color, lit := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	if not lit:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	paint.distance_fade_min_distance = 5.0
	paint.distance_fade_max_distance = 10.0
	return paint


func _ring(at: Vector3) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var hoop := TorusMesh.new()
	hoop.outer_radius = FOOT
	hoop.inner_radius = FOOT - 1.2
	ring.mesh = hoop
	ring.material_override = _marker_paint(COLD)
	add_child(ring)
	ring.global_position = at + Vector3.UP * 0.55
	return ring


func _arrow(at: Vector3) -> Node3D:
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = at
	marker.visible = false
	# Four pairs of sloping bars point down to the delivery ring.
	for face in 4:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, face * PI / 2.0)
		for side in [-1, 1]:
			var bar := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.0, 5.0, 1.0)
			bar.mesh = box
			bar.material_override = _marker_paint(SINK)
			bar.position = axis * 10.0 + Vector3.UP * 6.0 + axis.cross(Vector3.UP) * side * 1.5
			bar.rotate(axis, side * 0.7)
			marker.add_child(bar)
	return marker


func _open_gap() -> void:
	_split = true
	if is_instance_valid(_rows) and is_instance_valid(_rows.landmark):
		_hidden = _rows.landmark
		_hidden.hide()
		for shape: CollisionShape3D in _hidden.find_children("*", "CollisionShape3D", true, false):
			if not shape.disabled:
				_shapes.append(shape)
				shape.set_deferred("disabled", true)
	for side in [-1, 1]:
		var half := _block(Vector3(8, 40, 15), _center + Vector3(side * (GAP + 4.0), 19, 0))
		_halves.append(half)
	_flash()


func _block(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _marker_paint(Color.WHITE, true)
	body.add_child(mesh)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	body.global_position = at
	return body


func won() -> void:
	if not active:
		return
	active = false
	_carry.spend()
	_carry.mark_perch(Vector3.INF)
	for ring in _rings:
		ring.hide()
	for marker in _arrows:
		marker.hide()
	# The two broken halves lie uphill together, leaving the ball's
	# existing approach open to either side.
	for i in _halves.size():
		var half := _halves[i]
		half.rotation = Vector3(1.29, 0, 0)
		half.global_position = _center + Vector3(-4.0 if i == 0 else 4.0, -2.5, 0)


func restore() -> void:
	active = false
	if is_instance_valid(_hidden):
		_hidden.show()
	for shape in _shapes:
		if is_instance_valid(shape):
			shape.set_deferred("disabled", false)
	for half in _halves:
		half.collision_layer = 0
