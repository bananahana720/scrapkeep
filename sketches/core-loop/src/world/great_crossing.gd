extends RefCounted
# A road that the great ball rolls over. Says how long the road is still free and from which side the ball comes, so that
# signs beside the road can tell it. Holds nobody up. Knows nothing of nodes.

const GreatPath := preload("res://src/world/great_path.gd")
const GreatBody := preload("res://src/world/great_body.gd")
const Tuning := preload("res://src/movement/tuning.gd")

var path: GreatPath
var row := {}
# Metres along the way there.
var metre := 0.0
var at := Vector3.ZERO
# Along the road, one metre long: over the groove, away from the middle of the round.
var way := Vector3.BACK
# From the first moment the great ball touches the road's middle to the last: it is this long ahead of its middle.
var _half_s := 0.0
# From its front edge at the near edge of the road to its middle on the road's middle, on the way there and on the way back.
var _edge_s := [0.0, 0.0]


func setup(from: GreatPath, road: Dictionary, at_metre: float, middle: Vector3) -> void:
	path = from
	row = road
	metre = at_metre
	at = path.along(metre).at
	way = Vector3(at.x - middle.x, 0.0, at.z - middle.z).normalized()
	_half_s = (GreatBody.RADIUS + Tuning.RADIUS) / maxf(path.where(path.wait_at(metre, 0.0)).speed, 1.0)
	var off: float = road.half_m + GreatBody.RADIUS
	var marks := [metre, path.lap_m() - metre]
	for i in 2:
		_edge_s[i] = path.wait_on_lap(marks[i], path.wait_on_lap(marks[i] - off, 0.0))


# Seconds until it is on the road, 0 while it is.
func free_for(clock: float) -> float:
	return 0.0 if passing(clock) else path.wait_at(metre, clock) - _half_s


func passing(clock: float) -> bool:
	return path.wait_at(metre, clock - _half_s) <= _half_s * 2.0


# 1 when it comes from the right of somebody who goes along `way`, -1 from the left.
func side(clock: float) -> int:
	var there := path.where(clock - _half_s + path.wait_at(metre, clock - _half_s))
	var goes: Vector3 = there.way
	return 1 if goes.dot(way.cross(Vector3.UP)) < 0.0 else -1


# Whether the sign on that side of the road (1 right, -1 left) shows: first the one it comes from, then the other.
func shows(sign_side: int, clock: float) -> bool:
	return passing(clock) or edge_in(clock) < (row.warn_s if sign_side == side(clock) else row.then_s)


# Seconds until its front edge is at the near edge of the road. Below nought it is over the road's edge, not yet at its middle.
func edge_in(clock: float) -> float:
	return minf(path.wait_on_lap(metre, clock) - _edge_s[0], path.wait_on_lap(path.lap_m() - metre, clock) - _edge_s[1])
