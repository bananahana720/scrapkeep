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
#   nose_m                     how far the end runs on, down to a point in the ground: for an end that a ball rolls past
#                              (0 unless given: the end is cut square, against something)
#   rise_m                     length over which the start grows out of the ground, as a bank a ball rides over
#                              and never as a step it hits (0 unless given: the wall stands at once)
#   grip                       the face's friction, 0 where a ball pressed against it must still slide on

const SweptRock := preload("res://src/world/swept_rock.gd")

const KIND := "catch_wall"
const STEP_M := 3.0
const TAPER_M := 20.0
const FOOT_STEPS := 12
const FACE_STEPS := 5
# The foot starts this deep: the ground beside it is uneven, and a shallower one leaves a seam that holds a ball.
const SUNK_M := 0.35
const BACK_M := 7.0
# The most its floor rises for each metre along the wall.
const RISES_MOST := 0.3
# Above the face the rock is broken: how far the crown rises, as a share of the wall's height, and how it changes along the wall.
const CROWN := 0.42
const CROWN_EVERY_M := 26.0
# The crown breaks in steps, as columns do, and has sunk to nothing over the last metres of the wall.
const CROWN_STEPS := 5.0
const CROWN_END_M := 45.0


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
	var rise := float(spec.get("rise_m", 0.0))
	var rock := SweptRock.new()
	var broken := FastNoiseLite.new()
	broken.seed = name.hash()
	broken.frequency = 1.0 / CROWN_EVERY_M
	broken.fractal_octaves = 2
	var foot := float(spec["foot"])
	var last := PackedVector3Array()
	var aways := PackedVector3Array()
	var crowns := PackedVector2Array()
	# How wide, how much of the whole and how high the floor is at each step.
	var wides := PackedFloat32Array()
	var shares := PackedFloat32Array()
	var floors := PackedFloat32Array()
	var _sizes := [aways.resize(steps + 1), crowns.resize(steps + 1), wides.resize(steps + 1), shares.resize(steps + 1), floors.resize(steps + 1)]
	for j in steps + 1:
		var s := length * j / steps
		var away := out.rotated(Vector3.UP, turn * j / steps)
		var ease := smoothstep(0.0, 1.0, (length - s) / taper) if taper > 0.01 else 1.0
		var share := lerpf(maxf(float(spec.get("end_share", 0.0)), 0.02), 1.0, ease)
		var wide := radius + lead.y * (1.0 - smoothstep(0.0, 1.0, s / lead.x))
		var crown := Vector2(roundf((broken.get_noise_2d(s, 0.0) + 0.5) * CROWN_STEPS) / CROWN_STEPS * smoothstep(0.0, CROWN_END_M, length - s),
				broken.get_noise_2d(s, 90.0) + 0.5)
		aways[j] = away
		wides[j] = wide
		shares[j] = share
		crowns[j] = crown
		var toe := middle + away * (wide - foot * share)
		floors[j] = (ground.call(toe.x, toe.z, 0.0) as Vector3).y
	# A wall that runs into a cliff ends in it and does not climb it.
	var most := RISES_MOST * length / steps
	for j in range(1, steps + 1):
		floors[j] = minf(floors[j], floors[j - 1] + most)
	for j in range(steps - 1, -1, -1):
		floors[j] = minf(floors[j], floors[j + 1] + most)
	for j in steps + 1:
		var s := length * j / steps
		var row := _outline(spec, middle, aways[j], wides[j], shares[j],
				1.0 if rise <= 0.0 else clampf(s / rise, 0.01, 1.0),
				crowns[j], floors[j] - SUNK_M, ground)
		if last.is_empty():
			rock.join(_shut(row), row, Vector2(-BACK_M, 0.0), turn < 0.0, false)
		else:
			rock.join(last, row, Vector2(s - length / steps, s), turn < 0.0, false)
		last = row
	var tip := _shut(last)
	var nose := float(spec.get("nose_m", 0.0))
	if nose > 0.0:
		var under := middle + out.rotated(Vector3.UP, turn + signf(turn) * nose / radius) * (radius + BACK_M * 0.25)
		var on_land: Vector3 = ground.call(under.x, under.z, 0.0)
		under.y = on_land.y
		tip.fill(Vector3(under.x, minf(under.y, floors[steps]) - SUNK_M, under.z))
	rock.join(last, tip, Vector2(length, length + BACK_M), turn < 0.0, false)
	add_child(rock.body(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, float(spec.get("grip", -1.0))))
	add_child(SweptRock.view("Face", [rock.arrays()]))


# An end is closed toward the middle of its foot: the wall is a shell and a ball could roll into it.
static func _shut(row: PackedVector3Array) -> PackedVector3Array:
	var out := row.duplicate()
	out.fill((row[1] + row[-1]) * 0.5)
	return out


static func _outline(spec: Dictionary, middle: Vector3, away: Vector3, radius: float, ease: float, grown: float, crown: Vector2, floor_y: float, ground: Callable) -> PackedVector3Array:
	var foot := float(spec["foot"]) * ease
	var height := float(spec["height"]) * ease * grown
	# How far up the rounded foot this row reaches: all the way, but for a start that is still low.
	var bend := acos(clampf(1.0 - height / foot, 0.0, 1.0))
	var lean := float(spec["lean"]) * ease
	var points := PackedVector2Array([Vector2(radius - foot - 0.5, -0.5)])
	for i in FOOT_STEPS + 1:
		var a := bend * i / FOOT_STEPS
		points.append(Vector2(radius - foot + sin(a) * foot, foot - cos(a) * foot))
	var top := points[-1]
	for i in range(1, FACE_STEPS + 1):
		var u := float(i) / FACE_STEPS
		points.append(Vector2(top.x - lean * grown * u * u, lerpf(top.y, height, u)))
	# The crown stands back from the face and leans away from it, so a ball that tops the wall slides off.
	var broken := height * CROWN * clampf(crown.x, 0.05, 1.0)
	var back := BACK_M * ease * clampf(crown.y, 0.1, 0.9)
	points.append(Vector2(points[-1].x + back * 0.35, height + broken * 0.55))
	points.append(Vector2(points[-1].x + back * 0.35, height + broken))
	points.append(Vector2(maxf(points[-1].x, top.x + BACK_M * ease), height + broken * 0.35))
	var out := PackedVector3Array()
	for p in points:
		out.append(middle + away * p.x + Vector3.UP * (floor_y + p.y))
	var behind := middle + away * (radius + BACK_M * ease + 4.0)
	var behind_y: float = (ground.call(behind.x, behind.z, 0.0) as Vector3).y
	out.append(Vector3(behind.x, minf(behind_y, floor_y) - 1.0, behind.z))
	return out
