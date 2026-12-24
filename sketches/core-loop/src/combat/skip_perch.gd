extends "res://src/combat/swarm.gd"

# A rack of the Warden's drones sitting in an ore skip. While they sit, a blow on that skip barely moves it.
# A ball through the rack or a heavy blow on the skip throws them off, and the ones still flying come back.

# Both racks together are the ten machines this fight may have about it at once.
const SEATS := [2, 3]
const SHOCK_PUNCH := 12.0
const AWAY_SECONDS := 12.0
const REACH := 3.2
const GRIP_SECONDS := 0.5

var ground
var _seat := Vector3.ZERO
var _left := false


func _init(fleet_ref, seat: Vector3, out: Vector3, ground_ref) -> void:
	super(fleet_ref, seat)
	rows = SEATS
	_seat = seat
	facing = -out
	ground = ground_ref


# The blow that throws them off is still theirs to soak.
func holds() -> bool:
	return not _left and not alive().is_empty() and (state != State.SCATTERED or t <= GRIP_SECONDS)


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
