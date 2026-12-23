extends RefCounted

# While a Warden or boss is awake, each small machine waiting its turn has a place of its own on a
# ring round the ball, so that they do not stand in a heap. A place is a bearing and a distance from
# the ball: it travels with the ball and is kept for as long as its holder asks for it. All places
# sway together, so the waiting walk without ever changing places.

const LandingBook := preload("res://src/combat/landing_book.gd")
const Roster := preload("res://src/combat/roster.gd")

# The least distance between two places, and from a heavy machine's place to any other.
const APART_M := 5.0
const HEAVY_APART_M := 7.0
# A second ring this much further out takes whoever finds the first one full.
const RING_STEP_M := 5.0
const BEARINGS := 36
const SWAY_RAD := 0.25
const SWAY_S := 12.0
# A place not asked for this long is free again.
const LAPSE_S := 1.0
# A place lies on the ball's level, give or take this, or it is no place.
const LEVEL_M := 6.0

static var _held := {}


static func _reset() -> void:
	_held = {}


static func forget() -> void:
	_reset()


# The way a unit walks to its place at its pace, or INF when there is no place to be had.
static func toward(unit: Node3D, ball: Vector3, near: float, pace: float) -> Vector3:
	var spot := place(unit, ball, near)
	if spot == Vector3.INF:
		return Vector3.INF
	var way := Vector3(spot.x - unit.global_position.x, 0.0, spot.z - unit.global_position.z)
	return way.limit_length(1.0) * pace


# Where a unit waits, `near` metres or one ring further from the ball. INF when both rings are full.
# A unit has a `kind`, a `half_height` and a `terrain`, which may be null.
static func place(unit: Node3D, ball: Vector3, near: float) -> Vector3:
	var id := unit.get_instance_id()
	var frame := Engine.get_physics_frames()
	_lapse(frame)
	var sway := SWAY_RAD * sin(TAU * float(frame) / (SWAY_S * Engine.physics_ticks_per_second))
	var mine: Dictionary = _held.get(id, {})
	if not mine.is_empty() and _open(unit, ball, mine.yaw, mine.far):
		mine.frame = frame
		return _point(ball, mine.yaw + sway, mine.far)
	_held.erase(id)
	var heavy := String(Roster.row(String(unit.kind)).get("chassis", "")) == "heavy"
	var apart := HEAVY_APART_M if heavy else APART_M
	var own := atan2(unit.global_position.x - ball.x, unit.global_position.z - ball.z) - sway
	for far: float in [near, near + RING_STEP_M]:
		# The free bearing nearest to where it stands, so nobody crosses the ring for a place.
		for step in range(0, BEARINGS + 1):
			var yaw := own + ceilf(step * 0.5) * (1.0 if step % 2 else -1.0) * TAU / BEARINGS
			if _open(unit, ball, yaw, far) and _clear_of_others(ball, yaw, far, apart):
				_held[id] = {"unit": unit, "yaw": yaw, "far": far, "apart": apart, "frame": frame}
				return _point(ball, yaw + sway, far)
	return Vector3.INF


static func _point(ball: Vector3, yaw: float, far: float) -> Vector3:
	return ball + Vector3(sin(yaw), 0.0, cos(yaw)) * far


# Out of the way out through the whole sway, and on the ball's level.
static func _open(unit: Node3D, ball: Vector3, yaw: float, far: float) -> bool:
	for off: float in [-SWAY_RAD, 0.0, SWAY_RAD]:
		if LandingBook.in_exit(_point(ball, yaw + off, far)):
			return false
	var ground = unit.terrain
	if ground == null:
		return true
	var spot := _point(ball, yaw, far)
	return absf(float(ground.height(spot.x, spot.z)) - float(ground.height(ball.x, ball.z))) <= LEVEL_M


static func _clear_of_others(ball: Vector3, yaw: float, far: float, apart: float) -> bool:
	var spot := _point(ball, yaw, far)
	for other: Dictionary in _held.values():
		if spot.distance_to(_point(ball, other.yaw, other.far)) < maxf(apart, other.apart):
			return false
	return true


static func _lapse(frame: int) -> void:
	var limit := ceili(LAPSE_S * Engine.physics_ticks_per_second)
	for id in _held.keys():
		var entry: Dictionary = _held[id]
		if not is_instance_valid(entry.unit) or frame - int(entry.frame) > limit:
			_held.erase(id)
