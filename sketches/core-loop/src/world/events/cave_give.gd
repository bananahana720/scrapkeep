extends StaticBody3D

# The banks of a cave-in are loose. Where a fast ball is about to come down on one, the rock gives way under it into a
# shallow trough: it falls away along the path of the ball, then bends up into the bank again, so the ball is turned and
# not stopped. Nothing touches the ball for that: the trough lies there before the ball does, nowhere higher than the
# bank, and flush with it all round. For this one ball it takes the place of the bank until the ball has left it.

const Tuning := preload("res://src/movement/tuning.gd")

const FAST_MPS := 30.0
# A ball that meets the bank at a flatter angle than this loses next to nothing.
const STEEP_DEG := 8.0
# Where the ground does not climb this much ahead of the ball, it is the floor, and the bank comes later.
const CLIMBS := 0.08
# So long before it lands the trough is laid. Earlier the player could still steer away from it.
const AHEAD_S := 0.1
const LOOKS_AHEAD_S := 1.2
const LOOK_STEP_M := 0.5
# How deep the trough is, no deeper than what is drawn may stand off the solid. It starts so far before the landing, and
# falls away over so much ground, or less where the edge of the hole is near.
const DEEP_M := 0.4
const BEFORE_M := 0.8
const FALLS_M := 3.3
const RISES_M := 8.0
# With less ground than this from the landing to the nearest side of the hole, the way up would be short and steep, or
# slope across the path, and firm rock keeps more of the speed. There the bank stays as it is.
const ROOM_M := 7.0
# This share of what is left to the edge is for the way up.
const UP_SHARE := 0.6
# It is this wide to each side, flat across in the middle.
const WIDE_M := 6.0
const FLAT_M := 2.5
# Near the edge the trough is at most this share of the depth of the bank, so the edge stays where it is.
const OF_BANK := 0.4
const SQUARE_M := 1.0

var room_m := ROOM_M
var _ground
var _player
var _ball: RigidBody3D
var _bank: PhysicsBody3D
var _solid := CollisionShape3D.new()
var _from := Vector2.ZERO
var _way := Vector2.RIGHT
var _falls := FALLS_M
var _rises := RISES_M


func _init(ground, bank: PhysicsBody3D) -> void:
	name = "Give"
	_ground = ground
	_bank = bank
	physics_material_override = bank.physics_material_override
	_solid.disabled = true
	add_child(_solid)
	set_physics_process(false)


func watch(player) -> void:
	if player != _player:
		_end()
	_player = player


# Only once the lid is down: while it sinks the bank under the trough would move.
func ready_at(share: float) -> void:
	set_physics_process(share >= 1.0)
	if share < 1.0:
		_end()


# Whether a ball has one under it now.
func gives() -> bool:
	return _ball != null


func _exit_tree() -> void:
	_end()


func _physics_process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var ball: RigidBody3D = _player.body()
	var at := Vector2(ball.global_position.x, ball.global_position.z)
	if _ball != null:
		if not _over(at):
			_end()
		return
	var velocity := ball.linear_velocity
	if Vector2(velocity.x, velocity.z).length() < FAST_MPS or not Rect2(_ground.low, _ground.high - _ground.low).has_point(at):
		return
	var lands := _landing(ball.global_position + Vector3.DOWN * Tuning.RADIUS, velocity, ball.get_gravity().y)
	if lands.is_empty() or lands.after_s > AHEAD_S or lands.steep < deg_to_rad(STEEP_DEG) or lands.climbs < CLIMBS:
		return
	var room: Vector2 = (lands.at - _ground.low).min(_ground.high - lands.at)
	if minf(room.x, room.y) < room_m:
		return
	_lay(lands.at, Vector2(velocity.x, velocity.z).normalized())
	_ball = ball
	_ball.add_collision_exception_with(_bank)


# Where a ball in the air comes down on the ground of the hole, when, and at what angle. Empty for one that rolls and for
# one that flies over it all.
func _landing(foot: Vector3, velocity: Vector3, gravity: float) -> Dictionary:
	var flat := Vector2(velocity.x, velocity.z)
	var step_s := LOOK_STEP_M / flat.length()
	var way := flat.normalized()
	var t := 0.0
	var over: float = foot.y - _ground.floor_at(Vector2(foot.x, foot.z), 1.0)
	if over < 0.1:
		return {}
	while t < LOOKS_AHEAD_S:
		t += step_s
		var at := Vector2(foot.x, foot.z) + flat * t
		if at.x < _ground.low.x or at.y < _ground.low.y or at.x > _ground.high.x or at.y > _ground.high.y:
			return {}
		var now: float = foot.y + velocity.y * t + 0.5 * gravity * t * t - _ground.floor_at(at, 1.0)
		if now <= 0.0:
			t -= step_s * now / (now - over)
			at = Vector2(foot.x, foot.z) + flat * t
			var climbs := (float(_ground.floor_at(at + way, 1.0)) - float(_ground.floor_at(at - way, 1.0))) * 0.5
			return {"at": at, "after_s": t, "climbs": climbs, "steep": atan(climbs) - atan((velocity.y + gravity * t) / flat.length())}
		over = now
	return {}


# How deep the trough is at a place.
func _deep(at: Vector2) -> float:
	var off := at - _from
	var along := off.dot(_way)
	var beside := absf(off.cross(_way))
	if along <= 0.0 or along >= _falls + _rises or beside >= WIDE_M:
		return 0.0
	var share := along / _falls if along < _falls else 0.5 + 0.5 * cos(PI * (along - _falls) / _rises)
	return minf(DEEP_M * share * (1.0 - smoothstep(FLAT_M, WIDE_M, beside)), OF_BANK * _ground.deep_at(at))


func _over(at: Vector2) -> bool:
	var off := at - _from
	return off.dot(_way) > -3.0 and absf(off.cross(_way)) < WIDE_M \
			and Rect2(_ground.low, _ground.high - _ground.low).grow(1.0).has_point(at) and off.dot(_way) < _falls + _rises


func _lay(lands: Vector2, way: Vector2) -> void:
	_way = way
	_from = lands - way * BEFORE_M
	# From there to the edge of the hole.
	var left := INF
	for axis in 2:
		if absf(way[axis]) > 0.001:
			left = minf(left, ((_ground.high[axis] if way[axis] > 0.0 else _ground.low[axis]) - _from[axis]) / way[axis])
	_rises = minf(RISES_M, left * UP_SHARE)
	_falls = minf(FALLS_M, left - _rises)
	# On the squares of the bank, so that the two are one surface where the trough ends.
	var box := Rect2(_from - way * 3.0, Vector2.ZERO)
	for along: float in [-3.0, _falls + _rises + 1.0]:
		for beside: float in [-WIDE_M, WIDE_M]:
			box = box.expand(_from + way * along + way.orthogonal() * beside)
	var first := Vector2i(((box.position - _ground.low) / SQUARE_M).floor()).clamp(Vector2i.ZERO, _ground.count)
	var last := Vector2i(((box.end - _ground.low) / SQUARE_M).ceil()).clamp(Vector2i.ZERO, _ground.count)
	var wide := last.x - first.x + 1
	var origin := Vector3(_from.x, _ground.old_at(_from), _from.y)
	var corners := PackedVector3Array()
	for j in range(first.y, last.y + 1):
		for i in range(first.x, last.x + 1):
			var at: Vector2 = _ground.low + Vector2(i, j) * SQUARE_M
			corners.append(Vector3(at.x, _ground.bank(at, 1.0) - _deep(at), at.y) - origin)
	var faces := PackedVector3Array()
	for j in last.y - first.y:
		for i in last.x - first.x:
			var k := j * wide + i
			for c: int in [k, k + 1, k + wide + 1, k, k + wide + 1, k + wide]:
				faces.append(corners[c])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	_solid.shape = shape
	_solid.position = origin
	_solid.disabled = false


func _end() -> void:
	if _ball == null:
		return
	if is_instance_valid(_ball):
		_ball.remove_collision_exception_with(_bank)
	_ball = null
	_solid.disabled = true
