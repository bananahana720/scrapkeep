extends RefCounted

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

# A pressure pulse is committed to one piece of ground. Once the valve
# whistles it cannot follow a turn, a brake or a jump.
const WARNING := 1.25
const RADIUS := 6.0
const HEIGHT := 2.0
const INTERVAL := 3.8
# The mark leads the ball at its real speed up to here.
const LEAD_SPEED := 30.0

var centre := Vector3.ZERO
var remaining := 0.0
var cooldown := 0.8
var _mark: Node3D


# Where the ball will be when the pulse lands if the player does nothing.
static func predict(ball: Vector3, motion: Vector3) -> Vector3:
	return ball + Vector3(motion.x, 0, motion.z).limit_length(LEAD_SPEED) * WARNING


func arm(parent: Node, terrain, at: Vector3) -> void:
	clear()
	_mark = Telegraph.ring(parent, terrain, Threat.Type.INSTANT, at, RADIUS, HEIGHT)
	centre = _mark.center
	remaining = WARNING
	cooldown = INTERVAL


func clear() -> void:
	remaining = 0.0
	if is_instance_valid(_mark):
		_mark.queue_free()
	_mark = null


# True in the tick the pulse lands on the ball.
func step(delta: float, ball: Vector3) -> bool:
	cooldown -= delta
	if remaining <= 0.0:
		return false
	remaining = maxf(0.0, remaining - delta)
	if remaining > 0.000001:
		_mark.set_progress(1.0 - remaining / WARNING)
		return false
	_mark.set_progress(1.0)
	var hit: bool = _mark.contains(ball)
	clear()
	return hit
