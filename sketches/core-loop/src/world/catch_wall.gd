extends Node3D

# A tall curved bank that takes a fast ball and turns it without stopping it: a rounded foot, a
# standing face and a top that leans over, bent round one arc. The ball meets it at a slant all
# the way along, so it keeps most of its speed.
#   from [x, z], heading_deg   where the face starts and the way a ball runs there
#   radius, turn_deg           the arc; minus turns the ball toward -x when it runs along +z
#   lead [long, out]           the start stands `out` metres wide and closes in over `long`, so no ball meets its end
#   height, foot, lean         face height, radius of the rounded foot, how far the top hangs over
#   taper_m                    length over which the end sinks away, 0 where it stands against something
#   end_share                  how much of the wall is left at that end, 0 to 1 (0 unless given)
#   grip                       the face's friction, 0 where a ball pressed against it must still slide on

const SweptRock := preload("res://src/world/swept_rock.gd")

const KIND := "catch_wall"
const STEP_M := 3.0
const TAPER_M := 20.0
const FOOT_STEPS := 7
const FACE_STEPS := 5
const SUNK_M := 0.35
const BACK_M := 7.0


func build(spec: Dictionary, ground: Callable) -> void:
	name = String(spec["id"])
	var turn := deg_to_rad(float(spec["turn_deg"]))
	var radius := float(spec["radius"])
	var first := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(float(spec["heading_deg"])))
	# From the middle of the arc to its start.
	var out := -first.rotated(Vector3.UP, PI * 0.5 * signf(turn))
	var start := Vector2(spec["from"][0], spec["from"][1])
	var middle := Vector3(start.x, 0.0, start.y) - out * radius
	var length := radius * absf(turn)
	var steps := ceili(length / STEP_M)
	var lead := Vector2(spec["lead"][0], spec["lead"][1])
	var taper := maxf(float(spec.get("taper_m", TAPER_M)), 0.01)
	var rock := SweptRock.new()
	var last := PackedVector3Array()
	for j in steps + 1:
		var s := length * j / steps
		var away := out.rotated(Vector3.UP, turn * j / steps)
		var ease := smoothstep(0.0, 1.0, (length - s) / taper) if taper > 0.01 else 1.0
		var wide := radius + lead.y * (1.0 - smoothstep(0.0, 1.0, s / lead.x))
		var row := _outline(spec, middle, away, wide, lerpf(maxf(float(spec.get("end_share", 0.0)), 0.02), 1.0, ease), ground)
		if last.is_empty():
			rock.join(_shut(row), row, Vector2(-BACK_M, 0.0), turn > 0.0, false)
		else:
			rock.join(last, row, Vector2(s - length / steps, s), turn > 0.0, false)
		last = row
	rock.join(last, _shut(last), Vector2(length, length + BACK_M), turn > 0.0, false)
	add_child(rock.body(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, float(spec.get("grip", -1.0))))
	add_child(SweptRock.view("Face", [rock.arrays()]))


# An end is closed toward the middle of its foot: the wall is a shell and a ball could roll into it.
static func _shut(row: PackedVector3Array) -> PackedVector3Array:
	var out := row.duplicate()
	out.fill((row[1] + row[-1]) * 0.5)
	return out


static func _outline(spec: Dictionary, middle: Vector3, away: Vector3, radius: float, ease: float, ground: Callable) -> PackedVector3Array:
	var foot := float(spec["foot"]) * ease
	var height := float(spec["height"]) * ease
	var lean := float(spec["lean"]) * ease
	var toe := middle + away * (radius - foot)
	var floor_y: float = (ground.call(toe.x, toe.z, 0.0) as Vector3).y - SUNK_M
	var points := PackedVector2Array([Vector2(radius - foot - 0.5, -0.5)])
	for i in FOOT_STEPS + 1:
		var a := PI * 0.5 * i / FOOT_STEPS
		points.append(Vector2(radius - foot + sin(a) * foot, foot - cos(a) * foot))
	for i in range(1, FACE_STEPS + 1):
		var u := float(i) / FACE_STEPS
		points.append(Vector2(radius - lean * u * u, lerpf(foot, height, u)))
	points.append(Vector2(radius + BACK_M * ease, height))
	var out := PackedVector3Array()
	for p in points:
		out.append(middle + away * p.x + Vector3.UP * (floor_y + p.y))
	var behind := middle + away * (radius + BACK_M * ease + 4.0)
	out.append(Vector3(behind.x, (ground.call(behind.x, behind.z, 0.0) as Vector3).y - 1.0, behind.z))
	return out
