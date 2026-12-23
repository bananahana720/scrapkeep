extends RefCounted

# Gets a walking machine round a wall or a rock that stands between it and where it wants to go. Pressed against
# something that never moves, it soon turns along it, follows it past its end and then goes on as it liked.
# This only decides where to, the machine moves itself.
const BLOCKED_S := 0.3
# In that time it got nowhere if it covered less than this share of what its pace allows. The way it covered
# counts and not its speed: at the edge of two wishes it runs on the spot, left and right in turn.
const STUCK_SHARE := 0.25
# It keeps its line this far past the end of the wall, so that it doesn't catch on the corner.
const PAST_M := 2.5
# A lean on the wall, to feel where it ends.
const LEAN := 0.3
# Caught this often on the same errand it tries the other way round, and at once if it was following the wall.
const TRIES := 2

var _along := Vector3.ZERO
var _wall := Vector3.ZERO
var _touched := Vector3.ZERO
var _from := Vector3.INF
var _tried := 0.0
var _past := 0.0
var _tries := 0
var _other_way := false


# The errand is over: it attacks, or it starts anew.
func stop() -> void:
	_let_go()
	_tries = 0
	_other_way = false


func _let_go() -> void:
	_along = Vector3.ZERO
	_wall = Vector3.ZERO
	_touched = Vector3.ZERO
	_from = Vector3.INF
	_tried = 0.0
	_past = 0.0


# Where to walk instead of `wanted`. `side`, 1 or -1, says which way round it goes first, in the same sense as
# LandingBook.around.
func steer(body: CharacterBody3D, wanted: Vector3, side: float, delta: float) -> Vector3:
	if wanted == Vector3.ZERO:
		_let_go()
		return wanted
	var wall := _wall_at(body)
	var pace := wanted.length()
	if wall != Vector3.ZERO:
		_touched = wall
	_tried += delta
	if not _from.is_finite():
		_begin_try(body)
	elif _tried >= BLOCKED_S:
		var got := Vector2(body.global_position.x - _from.x, body.global_position.z - _from.z).length()
		if _touched != Vector3.ZERO and got < pace * _tried * STUCK_SHARE:
			if _along != Vector3.ZERO or _tries >= TRIES:
				_other_way = not _other_way
				_tries = 0
			_tries += 1
			_wall = _touched
			_along = Vector3.UP.cross(_wall) * (-side if _other_way else side)
			_past = 0.0
		_begin_try(body)
	if _along == Vector3.ZERO:
		return wanted
	_past = _past + pace * delta if wall == Vector3.ZERO else 0.0
	if _past >= PAST_M:
		_let_go()
		return wanted
	return (_along - _wall * LEAN if _past == 0.0 else _along).normalized() * pace


func _begin_try(body: CharacterBody3D) -> void:
	_from = body.global_position
	_touched = Vector3.ZERO
	_tried = 0.0


# Flat, away from what it touches. Machines and the ball don't count: they get out of the way by themselves.
static func _wall_at(body: CharacterBody3D) -> Vector3:
	var away := Vector3.ZERO
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		var normal := hit.get_normal()
		if normal.y < 0.5 and hit.get_collider() is StaticBody3D:
			away += Vector3(normal.x, 0.0, normal.z)
	return away.normalized()
