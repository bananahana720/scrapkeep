extends RefCounted

# The flat run-out beside a low edge. An edge of a few centimetres costs a ball no speed but throws a fast one up: 0.06 m
# sends one of 26 m/s up at almost 10 m/s. So whatever lies up to FROM_M over the ground runs out, SLOPE for each metre,
# until it is FOOT_M under the ground: a run-out that ends level with the ground still has an edge.
# tools/qa/snag_sweep.gd finds the edges that lack one. Solid and drawing are made of the same faces.

const FROM_M := 0.3
const SLOPE := 0.07
const FOOT_M := 0.04


const STEP_M := 0.25
const FAN := 12
# On ground that falls away as fast as the run-out does, it ends here all the same.
const MAX_M := 10.0


# Triangles beside `edge`, a row of points, towards `out`, which is level. `ground` gives the height at (x, z).
# On ground that falls away a run-out may fall by as much more: what throws a ball is its angle to the ground.
static func beside(edge: PackedVector3Array, out: Vector3, ground: Callable, slope := SLOPE) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var feet := PackedVector3Array()
	for p in edge:
		feet.append(_foot(p, out, ground, slope))
	var up := (edge[1] - edge[0]).cross(out).y >= 0.0
	for i in edge.size() - 1:
		for tri: Array in [[edge[i], edge[i + 1], feet[i + 1]], [edge[i], feet[i + 1], feet[i]]]:
			faces.append_array([tri[0], tri[2], tri[1]] if up else tri)
	return faces


# The run-out round a corner `p`, from the direction `from` to the direction `to`, both level.
static func round_corner(p: Vector3, from: Vector3, to: Vector3, ground: Callable, slope := SLOPE, to_slope := SLOPE) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var turn := from.signed_angle_to(to, Vector3.UP)
	var last := _foot(p, from, ground, slope)
	for i in FAN:
		var next := _foot(p, from.rotated(Vector3.UP, turn * (i + 1) / FAN), ground, lerpf(slope, to_slope, float(i + 1) / FAN))
		faces.append_array([p, next, last] if turn > 0.0 else [p, last, next])
		last = next
	return faces


# Whether the run-out from `p` gets under the ground at all, or hangs over ground that falls away faster.
static func lands(p: Vector3, out: Vector3, ground: Callable, slope := SLOPE) -> bool:
	var foot := _foot(p, out, ground, slope)
	return foot.y <= float(ground.call(foot.x, foot.z)) - FOOT_M


# Where the run-out from `p` goes under the ground.
static func _foot(p: Vector3, out: Vector3, ground: Callable, slope: float) -> Vector3:
	var foot := p
	var far := 0.0
	while foot.y > float(ground.call(foot.x, foot.z)) - FOOT_M and far < MAX_M:
		far += STEP_M
		foot = p + out * far + Vector3.DOWN * far * slope
	return foot
