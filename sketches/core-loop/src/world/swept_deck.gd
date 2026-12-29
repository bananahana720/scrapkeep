extends Node3D

# A deck the ball rolls on, laid along one straight line over the ground: a chute that catches a throw, or a ramp at the
# edge of a bench. Its sides and its back slope down to the ground, so a ball that comes from elsewhere rolls over them.
# presentation/ride_look.gd draws what is solid here. The profile is a list of [metres along the line, metres over `level`].

const SweptRock := preload("res://src/world/swept_rock.gd")

# The skirt reaches this far into the ground.
const SUNK_M := 1.0
const RUN_UNDER_M := 10.0
const UNDER_M := 0.12
const MOUTH := -0.35
const MOUTH_M := 5.0
const ROUND_OFF := [0.15, 0.4, 0.75, 1.15]
const ROUND_M := 0.5
const LOW_M := 1.6

# The outlines of the solid one after the other, for whoever draws it.
var rows: Array[PackedVector3Array] = []


# back_run: how many metres the slope behind the first point goes back for each metre down.
func build(from: Vector2, way: Vector2, level: float, profile: PackedVector2Array, half_m: float, back_run: float, height: Callable) -> void:
	var rock := SweptRock.new()
	var last := PackedVector3Array()
	for p in profile:
		var row := _outline(from + way * p.x, way, level + p.y, half_m, height)
		if last.is_empty():
			var back := from + way * (p.x - back_run * maxf(p.y, 0.0) - SUNK_M)
			var toe := row.duplicate()
			for i in row.size():
				var side := Vector2(row[i].x, row[i].z) - (from + way * p.x)
				toe[i] = _down(back + side, height)
			rock.join(_shut(toe), toe, Vector2.ZERO, true)
			rock.join(toe, row, Vector2(-1.0, p.x), true)
			rows.append(toe)
		else:
			rock.join(last, row, Vector2(p.x - 1.0, p.x), true)
		last = row
		rows.append(row)
	rock.join(last, _shut(last), Vector2(profile[-1].x, profile[-1].x + 1.0), true)
	add_child(one_sided(rock.body(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0)))


# The profile of a rolled bend: level at `foot_s`, `turn` radians steep at its other end. Before that end a straight of
# `straight_m` runs on in the same line. `before`: the bend lies before foot_s (a chute), else after it (a ramp).
static func bend(foot_s: float, radius: float, turn: float, straight_m: float, before: bool, tail_m := 0.0) -> PackedVector2Array:
	var way := -1.0 if before else 1.0
	# The level end goes on under the ground at a hair's slope, so the ball meets no edge there.
	var out := PackedVector2Array([Vector2(foot_s - (tail_m + RUN_UNDER_M) * way, -UNDER_M)])
	if tail_m > 0.0:
		out.append(Vector2(foot_s - tail_m * way, 0.0))
	var steps := maxi(4, ceili(turn / deg_to_rad(1.5)))
	for i in steps + 1:
		var a := turn * i / steps
		out.append(Vector2(foot_s + sin(a) * radius * way, (1.0 - cos(a)) * radius))
	if straight_m > 0.0:
		out.append(out[-1] + Vector2(cos(turn) * way, sin(turn)) * straight_m)
		# The very end falls away from the ball, so a throw that comes in low is still taken along.
		out.append(out[-1] + Vector2(cos(turn + MOUTH) * way, sin(turn + MOUTH)) * MOUTH_M)
	if not before:
		# The end is rounded off: the ball leaves the face before it comes to an edge.
		for fall: float in ROUND_OFF:
			out.append(out[-1] + Vector2(cos(turn - fall), sin(turn - fall)) * ROUND_M)
	if before:
		out.reverse()
	return out


# Solid from outside only. From both sides every seam of a hollow face would count as an edge, and a fast ball trips on it.
static func one_sided(body: StaticBody3D) -> StaticBody3D:
	((body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).backface_collision = false
	return body


static func _outline(at: Vector2, way: Vector2, y: float, half_m: float, height: Callable) -> PackedVector3Array:
	var side := way.orthogonal()
	var out := PackedVector3Array()
	for s: float in [-1.0, 1.0]:
		var edge := at + side * s * half_m
		var foot := edge
		# Twice, because the ground beside the deck can lie lower than the ground under it.
		for i in 2:
			foot = edge + side * s * _run_out(y - float(height.call(foot.x, foot.y)) + SUNK_M)
		var row := [_down(foot, height), Vector3(edge.x, y, edge.y)]
		if s > 0.0:
			row.reverse()
		out.append_array(row)
	return out


# How far outward a side reaches that is this high: gentle where a ball can roll over it, steep above that.
static func _run_out(high: float) -> float:
	return clampf(high, 0.0, LOW_M) * 3.0 + maxf(high - LOW_M, 0.0) * 0.3


static func _down(at: Vector2, height: Callable) -> Vector3:
	return Vector3(at.x, float(height.call(at.x, at.y)) - SUNK_M, at.y)


static func _shut(row: PackedVector3Array) -> PackedVector3Array:
	var out := row.duplicate()
	out.fill((row[0] + row[-1]) * 0.5)
	return out
