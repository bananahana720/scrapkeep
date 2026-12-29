extends Node3D

# A high bank bent round a turn, as a bob run has one. A fast ball that comes in along the ground is taken up its face,
# rides round and comes out along the ground the other way. The bend tightens and opens again over `ease_m`, so the ball
# climbs and sinks and is never knocked. The face grows out of the ground and sinks into it again the same way.
# It has no grip: a ball pressed this hard against a face would be braked by it.
#   from, way            where the bend starts and the way the ball comes, x and z
#   turn_deg             how far round: plus turns the ball from +z toward +x
#   radius, ease_m       the bend at its tightest, and the length over which it tightens
#   lead_m, lead_out_m   the straight before the bend in which the face grows, so far out at its start that no ball meets
#                        the low end and is thrown up by it
#   foot_m               the radius of its rounded foot: a small one takes the ball a little way up, a large one far
#   height_m, lean_m     how high it stands, and how far its top hangs over

const SweptRock := preload("res://src/world/swept_rock.gd")
const SweptDeck := preload("res://src/world/swept_deck.gd")

const STEP_M := 1.0
const FOOT_STEPS := 10
const FACE_STEPS := 6
# The floor in front of the face is one sheet, a hair above the ground, so the ball meets no seam while it is pressed down.
const APRON_M := 7.0
const PROUD_M := 0.06
const APRON_DIP_M := 0.18
const RISE_M := 9.0
const OUT_M := 24.0
const DRAW_BACK_M := 3.0
const LIP_M := 1.5
const DEEP_M := 1.5

# The outlines of the solid one after the other. presentation/ride_look.gd draws them.
var rows: Array[PackedVector3Array] = []
var end := Vector2.ZERO
var end_way := Vector2.ZERO


func build(spec: Dictionary, height: Callable) -> void:
	var rock := SweptRock.new()
	var last := PackedVector3Array()
	var line := plan(spec)
	var left := float(spec.turn_deg) > 0.0
	var flip := not left
	var total: float = line[-1].z
	var level := float(height.call(line[line.size() / 2].x, line[line.size() / 2].y)) + PROUD_M
	var bent := total - OUT_M
	for i in line.size():
		var at := Vector2(line[i].x, line[i].y)
		var s: float = line[i].z
		var way := Vector2(sin(line[i].w), cos(line[i].w))
		var out := Vector2(-way.y, way.x) * (1.0 if left else -1.0)
		# Past the bend the face runs on straight, draws back from the ball and sinks away.
		var past := clampf((s - bent) / OUT_M, 0.0, 1.0)
		var grown := smoothstep(0.0, 1.0, s / float(spec.lead_m)) * (1.0 - smoothstep(0.3, 1.0, past))
		var hang := 1.0 - smoothstep(0.5, 0.8, s / bent)
		var row := _outline(at + out * (past * past * DRAW_BACK_M + float(spec.lead_out_m) * (1.0 - smoothstep(0.0, 1.0, s / float(spec.lead_m)))), out, spec, grown, hang, level - APRON_DIP_M * (1.0 - smoothstep(0.0, RISE_M, minf(s, total - s))), height)
		if last.is_empty():
			rock.join(_shut(row), row, Vector2(s - 1.0, s), flip)
		else:
			rock.join(last, row, Vector2(s - STEP_M, s), flip)
		last = row
		rows.append(row)
		end = at
		end_way = way
	rock.join(last, _shut(last), Vector2(total, total + 1.0), flip)
	add_child(SweptDeck.one_sided(rock.body(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0)))


# The line of the bend on the map: x, z, metres so far, heading.
static func plan(spec: Dictionary) -> Array[Vector4]:
	var turn := deg_to_rad(float(spec.turn_deg))
	var ease_m := float(spec.ease_m)
	var radius := float(spec.radius)
	var total := absf(turn) * radius + ease_m
	var lead := float(spec.lead_m)
	var steps := ceili(total / STEP_M)
	var d := total / steps
	var at: Vector2 = spec.from
	var way: Vector2 = spec.way
	var head := atan2(way.x, way.y)
	var out: Array[Vector4] = [Vector4(at.x, at.y, 0.0, head)]
	for i in ceili(lead / STEP_M):
		at += way.normalized() * lead / ceili(lead / STEP_M)
		out.append(Vector4(at.x, at.y, lead * (i + 1) / ceili(lead / STEP_M), head))
	for i in steps:
		var s := (i + 0.5) * d
		var bend := minf(minf(s, total - s) / ease_m, 1.0) / radius * signf(turn)
		at += Vector2(sin(head + bend * d * 0.5), cos(head + bend * d * 0.5)) * d
		head += bend * d
		out.append(Vector4(at.x, at.y, lead + (i + 1) * d, head))
	for i in ceili(OUT_M / STEP_M):
		at += Vector2(sin(head), cos(head)) * OUT_M / ceili(OUT_M / STEP_M)
		out.append(Vector4(at.x, at.y, lead + total + OUT_M * (i + 1) / ceili(OUT_M / STEP_M), head))
	return out


# The bend alone, without the straight behind it, as a line on the map.
static func bend(spec: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var line := plan(spec)
	for i in range(0, line.size() - ceili(OUT_M / STEP_M), 5):
		out.append(Vector2(line[i].x, line[i].y))
	return out


static func _outline(at: Vector2, out: Vector2, spec: Dictionary, grown: float, hang: float, level: float, height: Callable) -> PackedVector3Array:
	var foot_m := float(spec.foot_m)
	var high := maxf(float(spec.height_m) * grown, 0.05)
	var bend := acos(clampf(1.0 - high / foot_m, 0.0, 1.0))
	var points := PackedVector2Array([Vector2(-APRON_M - 2.0, -DEEP_M), Vector2(-APRON_M, -APRON_DIP_M)])
	for i in FOOT_STEPS + 1:
		var a := bend * i / FOOT_STEPS
		points.append(Vector2(sin(a), 1.0 - cos(a)) * foot_m)
	var top := points[-1]
	for i in range(1, FACE_STEPS + 1):
		var u := float(i) / FACE_STEPS
		points.append(Vector2(top.x - float(spec.lean_m) * grown * hang * u * u * u, lerpf(top.y, high, u)))
	points.append(Vector2(top.x + LIP_M * grown, high + LIP_M * 0.4 * grown))
	var row := PackedVector3Array()
	for p in points:
		row.append(Vector3(at.x + out.x * p.x, level + p.y, at.y + out.y * p.x))
	# The back slopes down to the ground, flatter where the bank is low.
	var edge := points[-1]
	var toe := at + out * (edge.x + 2.0 + edge.y * lerpf(3.0, 0.8, grown))
	# It does not climb a cliff behind it.
	row.append(Vector3(toe.x, minf(float(height.call(toe.x, toe.y)) - DEEP_M, level + edge.y - 0.5), toe.y))
	# Where the ground behind stands higher than the bank, the underside must still pass below the ball.
	row.append(Vector3(toe.x, minf(row[-1].y, level - DEEP_M) - 0.1, toe.y))
	return row


static func _shut(row: PackedVector3Array) -> PackedVector3Array:
	var out := row.duplicate()
	out.fill(row[0].lerp(row[-1], 0.5))
	return out
