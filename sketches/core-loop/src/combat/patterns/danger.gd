extends RefCounted

# One thing that hurts the ball on its way over the ground: a line from `a` to `b`, so thick and so high, that moves.
# Every pattern answers dangers(within_s) -> Array[Danger] with these, for whoever reads a pattern and does not draw it:
# the robot player, the measures, the warnings. A pattern keeps its own flat arrays for play and builds these only on asking.

const Danger := preload("res://src/combat/patterns/danger.gd")
const Tuning := preload("res://src/movement/tuning.gd")

var id := 0
var a := Vector3.ZERO
var b := Vector3.ZERO
var radius := 0.5
var height := 1.2
var velocity := Vector3.ZERO
# Seconds from now.
var live_from := 0.0
var live_until := INF
var owner: Node3D


static func make(id_: int, a_: Vector3, b_: Vector3, radius_: float, velocity_: Vector3) -> Danger:
	var one := Danger.new()
	one.id = id_
	one.a = a_
	one.b = b_
	one.radius = radius_
	one.velocity = velocity_
	return one


## Metres of free air between the ball and the danger at their nearest, while the ball goes from `from` to `to` between
## `start` and `start + seconds`. Below zero they touch. INF while it hurts nobody or the ball is over it.
func room(from: Vector3, to: Vector3, start: float, seconds: float) -> float:
	if start + seconds < live_from or start > live_until:
		return INF
	if minf(from.y, to.y) - Tuning.RADIUS > maxf(a.y, b.y) + height:
		return INF
	return swept(from, to, a + velocity * start, b + velocity * start, velocity * seconds) - radius - Tuning.RADIUS


## Level metres between a ball that rolls from `from` to `to` and a line that moves by `gone` in the same time.
static func swept(from: Vector3, to: Vector3, line_a: Vector3, line_b: Vector3, gone: Vector3) -> float:
	var near := Geometry2D.get_closest_points_between_segments(_flat(from), _flat(to - gone), _flat(line_a), _flat(line_b))
	return near[0].distance_to(near[1])


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)
