extends RefCounted

# A pressure pulse is committed to one piece of ground. Once the valve
# whistles it cannot follow a turn, a brake or a jump.
const WARNING := 1.25
const RADIUS := 5.0
const HEIGHT := 2.0
const INTERVAL := 1.5

var centre := Vector3.ZERO
var remaining := 0.0
var cooldown := 0.8


func predict(ball: Vector3, motion: Vector3) -> Vector3:
	var flat := Vector3(motion.x, 0, motion.z)
	# Lead an attack on the way in. On the way back the player is often
	# looking at the winch, so keep the mark close and let a roll clear it.
	var lead := flat * WARNING
	if lead.z < 0.0:
		lead = lead.limit_length(10.0)
	return ball + lead


func arm(at: Vector3) -> void:
	centre = at
	remaining = WARNING
	cooldown = INTERVAL


# The steam is let out elsewhere: this place is free.
func call_off() -> void:
	remaining = 0.0


func step(delta: float, ball: Vector3) -> bool:
	cooldown -= delta
	if remaining <= 0.0:
		return false
	remaining = maxf(0.0, remaining - delta)
	if remaining > 0.000001:
		return false
	remaining = 0.0
	return reaches(ball)


func reaches(ball: Vector3) -> bool:
	var offset := ball - centre
	return offset.y < HEIGHT and Vector2(offset.x, offset.z).length_squared() <= RADIUS * RADIUS
