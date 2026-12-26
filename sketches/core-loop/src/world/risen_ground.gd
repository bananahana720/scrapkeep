extends Node3D

# Ground that lies in the earth until it is called: it rises, is solid once it stands, and sinks again. A ball that
# passes by in between meets nothing, and it never turns solid round a ball: with one that near it goes down again.
# Give it a node that holds one StaticBody3D and its outlines in `rows`. The drawing belongs into `view`.

# It starts to rise at these places, or it stands.
signal stirred(places: Array[Vector3])
signal stood(at: Vector3)

const RISE_S := 1.8
const SINK_S := 2.5
# So deep that nothing of it shows from a lower bench either.
const DEEP_M := 50.0
# It neither turns solid nor goes from under a ball this near.
const NEAR_M := 6.0
# Whoever stays on it longer than this when it is over is let down.
const LINGER_S := 8.0

var view := Node3D.new()
var ground: Node3D

var _ball: Callable
var _shape: CollisionShape3D
var _wait := 0.0
var _up := 0.0
var _way := 0.0
var _box := AABB()
var _over := -1.0


# `ball` gives where the ball is.
func hold(new_ground: Node3D, ball: Callable) -> void:
	_ball = ball
	ground = new_ground
	add_child(ground)
	add_child(view)
	_shape = ground.find_children("*", "CollisionShape3D", true, false)[0]
	var faces := (_shape.shape as ConcavePolygonShape3D).get_faces()
	_box = AABB(faces[0], Vector3.ZERO)
	for p in faces:
		_box = _box.expand(p)
	_show()


func rise(after_s: float) -> void:
	_way = 1.0
	_wait = after_s
	_over = -1.0


# Goes down as soon as the ball is off it.
func sink() -> void:
	if _way > 0.0 and _over < 0.0:
		_over = 0.0


func stands() -> bool:
	return not _shape.disabled


# Three places along it.
func _feet() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var rows: Array[PackedVector3Array] = ground.rows
	for share: float in [0.15, 0.5, 0.85]:
		var row := rows[int(rows.size() * share)]
		out.append(to_global(row[0].lerp(row[row.size() / 2], 0.5)))
	return out


func _near() -> bool:
	var ball := _shape.global_transform.affine_inverse() * (_ball.call() as Vector3)
	return ball.distance_to(ball.clamp(_box.position, _box.end)) < NEAR_M


func _physics_process(delta: float) -> void:
	if _way == 0.0:
		return
	if _over >= 0.0:
		_over += delta
		if _way > 0.0 and (_up < 1.0 or _over > LINGER_S or not _near()):
			_way = -1.0
			_wait = 0.0
	_wait -= delta
	if _wait > 0.0:
		return
	var next := clampf(_up + _way * delta / (RISE_S if _way > 0.0 else SINK_S), 0.0, 1.0)
	if next == 1.0 and _up < 1.0 and _near():
		_way = -1.0
		return
	if next == _up:
		return
	if _up == 0.0:
		stirred.emit(_feet())
	_up = next
	if _up == 0.0:
		_way = 0.0
	elif _up == 1.0:
		stood.emit(_shape.global_transform * _box.get_center())
	_show()


func _show() -> void:
	_shape.disabled = _up < 1.0
	view.visible = _up > 0.0
	view.position.y = -DEEP_M * (1.0 - _up) * (1.0 - _up)
