extends RefCounted
## The pipework of a room with boilers: every boiler gives its steam to one lagged main under the roof, which leaves
## through the nearest chimney. Each stands on a plinth, high enough to be seen over the channel's bank, with a valve and
## a ladder at the fire door's side.

const Iron := preload("res://src/presentation/riveted_iron.gd")

const MAIN_R := 0.55
const RISER_R := 0.27
const BEND_M := 1.3
const BEND_STEPS := 6
const LAG_M := 1.5
const HANGER_M := 7.4
## The main starts this far before the first boiler.
const LEAD_M := 6.5
## Where things stand at a boiler, seen from its middle: out through the fire door and to the side.
const RISER_AT := Vector2(3.9, -3.5)
const TAP_AT := Vector2(-1.6, 1.4)
const TAP_Y := 9.8
const VALVE_Y := 3.4
const LADDER_FOOT := Vector2(5.1, 3.6)
const LADDER_HEAD := Vector2(1.9, 3.0)
const LADDER_M := 9.8
const LADDER_WIDE_M := 0.8
const RUNG_M := 0.42
const STEP_OUT_M := 0.25


## `boilers` are the prop rows with a `main_at` ([x, y] of the main, which runs along z).
static func plumb(parent: Node3D, boilers: Array, chimneys: Array, roof_y: float, daylight: float, dice: RandomNumberGenerator) -> void:
	dice.seed = hash(boilers.size())
	var x := float(boilers[0]["main_at"][0])
	var y := float(boilers[0]["main_at"][1])
	var first := INF
	var last := -INF
	for row: Dictionary in boilers:
		first = minf(first, float(row["at"][2]))
		last = maxf(last, float(row["at"][2]))
		var iron := Iron.new(dice)
		iron.daylight = daylight
		_stand(iron, row, x, y)
		var stone := Iron.new(dice)
		stone.daylight = daylight
		_plinth(stone, iron, row)
		stone.show(parent, 0.0, Iron.concrete())
		iron.show(parent)
	var line := PackedVector3Array([Vector3(x, y, first - LEAD_M)])
	var out := Vector3(x, roof_y, last + LEAD_M)
	for row: Dictionary in chimneys:
		var top := Vector3(row["to"][0], roof_y, row["to"][2])
		if top.z > last and (absf(top.x - x) < absf(out.x - x) or out.z == last + LEAD_M):
			out = top
	line.append(Vector3(x, y, out.z))
	line.append(out)
	var main := Iron.new(dice)
	main.daylight = daylight
	_pipe(main, line, MAIN_R, 18, Iron.Paint.CREAM)
	_flange(main, line[0], Vector3.BACK, MAIN_R)
	var run := first - LEAD_M + LAG_M
	while run < out.z - BEND_M * 2.0:
		_collar(main, Vector3(x, y, run), Vector3.BACK, MAIN_R + 0.03, 0.09, Iron.Paint.IRON)
		run += LAG_M
	run = first - LEAD_M + 1.0
	while run < out.z:
		for way: float in [-1.0, 1.0]:
			main.strap(Vector3(x + way * (MAIN_R + 0.05), y, run), Vector3(x + way * (MAIN_R + 0.05), roof_y, run), Vector3.BACK, 0.07)
		_collar(main, Vector3(x, y, run), Vector3.BACK, MAIN_R + 0.06, 0.16, Iron.Paint.IRON)
		run += HANGER_M
	main.show(parent)


static func _stand(iron: Iron, row: Dictionary, x: float, y: float) -> void:
	var at := Vector3(row["at"][0], float(row["at"][1]) + float(row["plinth_m"]), row["at"][2])
	var out := _out(row)
	var aside := out.cross(Vector3.UP)
	var spot := func(plan: Vector2, high: float) -> Vector3: return at + out * plan.x + aside * plan.y + Vector3.UP * high
	# The tall one stands before the boiler, turns under the roof and drops its steam in the main.
	var foot: Vector3 = spot.call(RISER_AT, 0.0)
	var top := y - at.y + 0.9
	_pipe(iron, PackedVector3Array([foot, foot + Vector3.UP * top, Vector3(x, at.y + top, foot.z), Vector3(x, y, foot.z)]), RISER_R, 12, Iron.Paint.IRON)
	_collar(iron, foot + Vector3.UP * 0.08, Vector3.UP, RISER_R * 2.0, 0.16, Iron.Paint.IRON)
	for high: float in [VALVE_Y - 0.7, VALVE_Y + 0.7, 8.6]:
		_flange(iron, foot + Vector3.UP * high, Vector3.UP, RISER_R)
	_valve(iron, foot + Vector3.UP * VALVE_Y, Vector3.UP, out, RISER_R)
	# A short one from the crown of the shell.
	var tap: Vector3 = spot.call(TAP_AT, TAP_Y)
	_pipe(iron, PackedVector3Array([tap, Vector3(tap.x, y, tap.z), Vector3(x, y, tap.z)]), RISER_R * 1.3, 12, Iron.Paint.CREAM)
	_flange(iron, tap + Vector3.UP * 1.0, Vector3.UP, RISER_R * 1.3)
	_valve(iron, tap + Vector3.UP * 1.9, Vector3.UP, out, RISER_R * 1.3)
	# A feed line at knee height from the riser's side into the shell, with a cock on it.
	var low := foot + Vector3.UP * 1.5
	_pipe(iron, PackedVector3Array([low, low - out * 1.1, low - out * 1.1 + aside * 1.6]), 0.1, 8, Iron.Paint.IRON)
	_wheel(iron, low + out * 0.45, out, 0.22)
	iron.round_bar(PackedVector3Array([low, low + out * 0.45]), PackedFloat32Array([0.05, 0.05]), 8, Iron.Paint.IRON)
	_ladder(iron, spot.call(LADDER_FOOT, 0.0), spot.call(LADDER_HEAD, LADDER_M), aside)


## The way the fire door looks.
static func _out(row: Dictionary) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(float(row.get("yaw_deg", 0.0)))) * Vector3.FORWARD


## A poured block as wide as the row is solid, with an iron nose round its top and rungs up its face.
static func _plinth(stone: Iron, iron: Iron, row: Dictionary) -> void:
	var out := _out(row)
	var aside := out.cross(Vector3.UP)
	var tall: float = row["plinth_m"]
	var foot := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var half := Vector3(row["solid"][0], 0.0, row["solid"][2]) * 0.5
	var turn := Basis(aside, Vector3.UP, -out)
	for way: float in [-1.0, 1.0]:
		stone.flat(foot + out * half.z * way - aside * half.x, aside * half.x * 2.0, Vector3.UP * tall, out * way, stone.pour(Iron.Scan.BOARDS, 0.9))
		stone.flat(foot + aside * half.x * way - out * half.z, out * half.z * 2.0, Vector3.UP * tall, aside * way, stone.pour(Iron.Scan.LAYERS, 0.9))
		iron.box(foot + out * half.z * way + Vector3.UP * (tall - 0.12), Vector3(half.x + 0.06, 0.14, 0.06), turn, Iron.Paint.YELLOW, Iron.Rivets.ROWS)
		iron.box(foot + aside * half.x * way + Vector3.UP * (tall - 0.12), Vector3(0.06, 0.14, half.z), turn, Iron.Paint.YELLOW, Iron.Rivets.ROWS)
	stone.flat(foot + Vector3.UP * tall - aside * half.x - out * half.z, aside * half.x * 2.0, out * half.z * 2.0, Vector3.UP, stone.pour(Iron.Scan.STAINED))
	var step := foot + out * (half.z + STEP_OUT_M) + aside * LADDER_FOOT.y
	_ladder(iron, step, step + Vector3.UP * (tall + 0.9), aside)


## A round pipe along a line whose corners are bent, never cut.
static func _pipe(iron: Iron, line: PackedVector3Array, radius: float, sides: int, paint: Iron.Paint) -> void:
	var path := PackedVector3Array([line[0]])
	for k in range(1, line.size() - 1):
		var back := line[k - 1] - line[k]
		var on := line[k + 1] - line[k]
		var reach := minf(maxf(BEND_M * radius / 0.4, radius * 1.6), minf(back.length(), on.length()) * 0.48)
		var from := line[k] + back.normalized() * reach
		var to := line[k] + on.normalized() * reach
		for i in BEND_STEPS + 1:
			var t := float(i) / BEND_STEPS
			path.append(from.lerp(line[k], t).lerp(line[k].lerp(to, t), t))
	path.append(line[line.size() - 1])
	var radii := PackedFloat32Array()
	radii.resize(path.size())
	radii.fill(radius)
	iron.round_bar(path, radii, sides, paint)


static func _collar(iron: Iron, at: Vector3, along: Vector3, radius: float, wide: float, paint: Iron.Paint) -> void:
	iron.round_bar(PackedVector3Array([at - along * wide * 0.5, at + along * wide * 0.5]), PackedFloat32Array([radius, radius]), 16, paint)


## Two rings bolted face to face.
static func _flange(iron: Iron, at: Vector3, along: Vector3, radius: float) -> void:
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.BACK).normalized()
	var other := along.cross(side)
	for way: float in [-1.0, 1.0]:
		_collar(iron, at + along * way * 0.07, along, radius * 1.6, 0.11, Iron.Paint.IRON)
	for k in 8:
		var bolt := at + (side * cos(TAU * k / 8.0) + other * sin(TAU * k / 8.0)) * radius * 1.38
		_collar(iron, bolt, along, 0.035, 0.34, Iron.Paint.IRON)


## A cast body on the pipe with its wheel on a stem.
static func _valve(iron: Iron, at: Vector3, along: Vector3, out: Vector3, radius: float) -> void:
	iron.round_bar(PackedVector3Array([at - along * radius * 2.2, at - along * radius, at + along * radius, at + along * radius * 2.2]),
		PackedFloat32Array([radius * 1.05, radius * 1.75, radius * 1.75, radius * 1.05]), 14, Iron.Paint.TEAL)
	iron.round_bar(PackedVector3Array([at, at + out * radius * 2.6]), PackedFloat32Array([radius, radius * 0.7]), 12, Iron.Paint.TEAL)
	iron.round_bar(PackedVector3Array([at, at + out * radius * 4.4]), PackedFloat32Array([0.05, 0.05]), 8, Iron.Paint.IRON)
	_wheel(iron, at + out * radius * 4.2, out, radius * 1.9)


static func _wheel(iron: Iron, at: Vector3, out: Vector3, radius: float) -> void:
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.BACK).normalized()
	var other := out.cross(side)
	var rim := PackedVector3Array()
	for k in 21:
		rim.append(at + (side * cos(TAU * k / 20.0) + other * sin(TAU * k / 20.0)) * radius)
	var thick := PackedFloat32Array()
	thick.resize(rim.size())
	thick.fill(0.045)
	iron.round_bar(rim, thick, 8, Iron.Paint.YELLOW)
	for k in 5:
		var spoke := side * cos(TAU * k / 5.0) + other * sin(TAU * k / 5.0)
		iron.round_bar(PackedVector3Array([at, at + spoke * radius]), PackedFloat32Array([0.04, 0.03]), 6, Iron.Paint.YELLOW)


static func _ladder(iron: Iron, foot: Vector3, head: Vector3, aside: Vector3) -> void:
	var up := head - foot
	var out := aside.cross(up).normalized()
	for way: float in [-1.0, 1.0]:
		var edge := aside * way * LADDER_WIDE_M * 0.5
		iron.strap(foot + edge, head + edge, aside, 0.12, Iron.Paint.YELLOW)
		iron.strap(foot + edge, head + edge, out, 0.05, Iron.Paint.YELLOW)
	for k in range(1, int(up.length() / RUNG_M)):
		var at := foot + up.normalized() * RUNG_M * k
		iron.round_bar(PackedVector3Array([at - aside * LADDER_WIDE_M * 0.5, at + aside * LADDER_WIDE_M * 0.5]), PackedFloat32Array([0.028, 0.028]), 6, Iron.Paint.IRON)
