extends "res://src/combat/swarm.gd"

# A rack of the Warden's drones sitting in an ore skip. While they sit, a blow on that skip barely moves it.
# A ball through the rack or a heavy blow on the skip throws them off, and the ones still flying come back.

# Both racks together are the ten machines this fight may have about it at once.
const SEATS := [2, 3]
const SHOCK_PUNCH := 12.0
const AWAY_SECONDS := 12.0
const REACH := 3.2
const GRIP_SECONDS := 0.5
# On the way back to the skip a drone flies this wide round the ball.
const ROUND := 8.0
const TOO_NEAR := 6.0

var ground
var _seat := Vector3.ZERO
var _left := false
var _off_duty := 0.0
var _ball := Vector3.INF


func _init(fleet_ref, seat: Vector3, out: Vector3, ground_ref) -> void:
	super(fleet_ref, seat)
	rows = SEATS
	_seat = seat
	facing = -out
	ground = ground_ref


# The blow that throws them off is still theirs to soak.
func holds() -> bool:
	return not _left and _off_duty <= 0.0 and not alive().is_empty() and (state != State.SCATTERED or t <= GRIP_SECONDS)


# Thrown off, they go straight back to the skip and out of the way, but have no hold on it before they would have had.
func go_home() -> void:
	if state == State.SCATTERED and t > GRIP_SECONDS and not _left:
		_off_duty = AWAY_SECONDS - t
		_reform()


func slot(index: int) -> Vector3:
	var at := super.slot(index)
	if _off_duty <= 0.0 or not _ball.is_finite() or index >= drones.size() or not is_instance_valid(drones[index]):
		return at
	return way_round(drones[index].global_position, at, _ball)


# Where to fly next from `from` to `to` without crossing the ball.
static func way_round(from: Vector3, to: Vector3, ball: Vector3) -> Vector3:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var long := way.length()
	if long < 0.1:
		return to
	way /= long
	var off := Vector3(from.x - ball.x, 0.0, from.z - ball.z)
	var along := -off.dot(way)
	var aside := off + way * clampf(along, 0.0, long)
	if along < -0.5 or aside.length() >= TOO_NEAR:
		return to
	var side := aside.normalized() if aside.length() > 0.1 else way.cross(Vector3.UP)
	return Vector3(ball.x, to.y, ball.z) + side * ROUND


# These are why a pass did nothing, and they say so.
func flare() -> void:
	for drone in alive():
		drone.flash()


func leave() -> void:
	_left = true
	scatter(centre)


func flying_high() -> bool:
	return state == State.SCATTERED


func step(delta: float, ball: Vector3, ball_speed: float) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _frame:
		return
	_frame = frame
	t += delta
	_off_duty -= delta
	_ball = ball
	centre = _seat
	if state == State.SCATTERED:
		if t >= AWAY_SECONDS and not _left:
			_reform()
	elif ball_speed >= SCATTER_SPEED and _nearest(ball) <= REACH:
		scatter(ball)


func _nearest(ball: Vector3) -> float:
	var best := INF
	for drone in alive():
		best = minf(best, drone.global_position.distance_to(ball))
	return best
