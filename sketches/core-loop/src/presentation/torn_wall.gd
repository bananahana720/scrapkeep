extends RefCounted
## What is left of the powerhouse's upper storey: a standing wall whose top was ripped away (a board row with `torn`).
## The row's own height is solid. Above it only thin teeth, bent bars and window steel stand, which stop no ball.

const Iron := preload("res://src/presentation/riveted_iron.gd")

const PIER_M := 1.5
const BAY_M := 6.4
const SILL_M := 2.2
const PANE_M := Vector2(1.25, 1.45)
const TOOTH_M := 0.62
const REBAR_M := 0.045
const RANGE_M := 420.0


## Builds the wall under `parent`. It stands highest at the lower end of its long side and falls away from there.
static func raise(parent: Node3D, row: Dictionary, dice: RandomNumberGenerator) -> void:
	dice.seed = hash(String(row["id"]))
	var size := Vector3(row["size"][0], row["size"][1], row["size"][2])
	var middle := Vector3(row["at"][0], row["at"][1], row["at"][2])
	var along := Vector3.RIGHT if size.x >= size.z else Vector3.BACK
	var out := Vector3.BACK if size.x >= size.z else Vector3.RIGHT
	var long := maxf(size.x, size.z)
	var thick := out * minf(size.x, size.z)
	var foot := middle - size * 0.5
	var stone := Iron.new(dice)
	var iron := Iron.new(dice)
	var glass := Iron.new(dice)
	var teeth := PackedFloat32Array()
	var count := ceili(long / TOOTH_M)
	for k in count + 1:
		var fall := float(k) / count
		var step := 0.12 * floorf(fall * 4.0)
		teeth.append(size.y * (1.5 - 0.36 * fall - step) + dice.randf_range(-0.9, 0.9))
	var top := func(s: float) -> float:
		var at := clampf(s / long, 0.0, 1.0) * count
		var low := mini(floori(at), count - 1)
		return lerpf(teeth[low], teeth[low + 1], at - low)

	var bays := maxi(1, roundi((long - PIER_M) / BAY_M))
	var step := (long - PIER_M) / bays
	for k in bays + 1:
		_block(stone, iron, foot, along, thick, step * k, PIER_M, 0.0, top, dice)
	for k in bays:
		var from := step * k + PIER_M
		var wide := step - PIER_M
		var inset := thick * 0.25
		_block(stone, null, foot + inset, along, thick * 0.5, from, wide, 0.0, func(_s: float) -> float: return SILL_M, dice)
		var beam := size.y * 0.98
		# The ring beam over the first windows still hangs on. Beyond it there is only window steel.
		if k == 0:
			_block(stone, iron, foot + inset, along, thick * 0.5, from, wide * 0.86, beam, top, dice)
		_steel_window(iron, glass, foot + thick * 0.5, along, out, from, wide, beam if k == 0 else -1.0, top, dice)
	# Roof beams that lost their other end.
	for k in 3:
		var s := PIER_M * 0.5 + step * minf(k, bays) * 0.62
		var head: Vector3 = foot + along * s + Vector3.UP * (float(top.call(s)) - 1.3) + thick * 0.5
		var reach := dice.randf_range(4.0, 7.5)
		var knee := head + out * reach * 0.55 + Vector3.UP * dice.randf_range(-0.3, 0.3)
		var tip := knee + out * reach * 0.45 + Vector3.DOWN * dice.randf_range(1.2, 2.6) + along * dice.randf_range(-0.8, 0.8)
		iron.bar(head, knee, Vector3.UP, 0.34, 0.6)
		iron.bar(knee, tip, Vector3.UP, 0.34, 0.6)
	stone.show(parent, 0.0, Iron.concrete())
	iron.show(parent, RANGE_M)
	glass.show(parent, RANGE_M, Iron.glass())


## A piece of concrete from height `low` up to the torn line, with the bars it was cast round.
static func _block(stone: Iron, iron: Iron, foot: Vector3, along: Vector3, thick: Vector3, from: float, wide: float, low: float,
		top: Callable, dice: RandomNumberGenerator) -> void:
	var steps := maxi(1, ceili(wide / TOOTH_M))
	var heights := PackedFloat32Array()
	var least := INF
	for k in steps + 1:
		heights.append(maxf(low + 0.3, float(top.call(from + wide * k / steps))))
		least = minf(least, heights[k])
	var corner := foot + along * from + Vector3.UP * low
	var body := Vector3.UP * (least - low)
	for way: float in [0.0, 1.0]:
		var face := thick.normalized() * (way * 2.0 - 1.0)
		stone.flat(corner + thick * way, along * wide, body, face, stone.pour(Iron.Scan.LAYERS))
		stone.flat(corner + along * wide * way, thick, body, along * (way * 2.0 - 1.0), stone.pour(Iron.Scan.BOARDS))
		var broken := stone.pour(Iron.Scan.CRACKED)
		for k in steps:
			var a := corner + thick * way + body + along * wide * k / steps
			var b := a + along * wide / steps
			_sheet(stone, [a, b, b + Vector3.UP * (heights[k + 1] - least), a + Vector3.UP * (heights[k] - least)], face, along, Vector3.UP, corner, broken)
		var end := corner + along * wide * way + body
		var rest := Vector3.UP * (heights[steps if way > 0.5 else 0] - least)
		_sheet(stone, [end, end + thick, end + thick + rest, end + rest], along * (way * 2.0 - 1.0), thick.normalized(), Vector3.UP, corner, broken)
	if low > 0.0:
		stone.flat(corner, along * wide, thick, Vector3.DOWN, stone.pour(Iron.Scan.STAINED, 0.6))
	var rough := stone.pour(Iron.Scan.CRACKED)
	for k in steps:
		var a := corner + along * wide * k / steps + Vector3.UP * (heights[k] - low)
		var b := corner + along * wide * (k + 1) / steps + Vector3.UP * (heights[k + 1] - low)
		_sheet(stone, [a, b, b + thick, a + thick], Vector3.UP, (b - a).normalized(), thick.normalized(), corner, rough)
	if not is_instance_valid(iron):
		return
	for k in steps:
		for side: float in [0.22, 0.78]:
			if dice.randf() < 0.35:
				continue
			var root := corner + along * wide * (k + 0.5) / steps + thick * side + Vector3.UP * ((heights[k] + heights[k + 1]) * 0.5 - low - 0.1)
			var lean := Vector3(dice.randf_range(-0.5, 0.5), 0.0, dice.randf_range(-0.5, 0.5))
			var mid := root + Vector3.UP * dice.randf_range(0.4, 0.9) + lean * 0.3
			iron.round_bar(PackedVector3Array([root, mid, mid + lean + Vector3.UP * dice.randf_range(0.0, 0.7)]),
				PackedFloat32Array([REBAR_M, REBAR_M, REBAR_M]), 5, Iron.Paint.IRON)


## Four points in order round their edge, all in one plane, without a seam of their own.
static func _sheet(stone: Iron, ring: Array, out: Vector3, x: Vector3, y: Vector3, from: Vector3, look: Color) -> void:
	var points := PackedInt32Array()
	var edge := PackedVector3Array(ring)
	var n := (edge[1] - edge[0]).cross(edge[3] - edge[0])
	if n.length() < 0.0001:
		n = (edge[2] - edge[1]).cross(edge[2] - edge[0])
	if n.length() < 0.0001:
		return
	n = n.normalized() * (1.0 if n.dot(out) > 0.0 else -1.0)
	for p: Vector3 in ring:
		points.append(stone.point(p, n, x, y, Vector2((p - from).dot(x), (p - from).dot(y)) + Iron.NO_EDGE * 0.5, Iron.NO_EDGE, look))
	stone.quad(points[0], points[1], points[2], points[3])


## The steel of a window with the sky behind it. A third of its panes are left. Under a beam it is whole, elsewhere its
## uprights end where the wall was torn, and lean.
static func _steel_window(iron: Iron, glass: Iron, foot: Vector3, along: Vector3, out: Vector3, from: float, wide: float, head: float,
		top: Callable, dice: RandomNumberGenerator) -> void:
	var across := maxi(2, roundi(wide / PANE_M.x))
	var ends := PackedFloat32Array()
	for i in across + 1:
		var s := from + wide * i / across
		ends.append(head if head > 0.0 else float(top.call(s)) * dice.randf_range(0.62, 0.95))
		var low := foot + along * s + Vector3.UP * SILL_M
		var knee := foot + along * s + Vector3.UP * (ends[i] if head > 0.0 else ends[i] * 0.8)
		var thick := 0.24 if i in [0, across] else 0.13
		iron.strap(low, knee, out, thick, Iron.Paint.TEAL)
		if head < 0.0:
			var lean := out * dice.randf_range(-1.3, 1.3) + along * dice.randf_range(-0.4, 0.4)
			iron.strap(knee, knee + Vector3.UP * ends[i] * 0.2 + lean, out, thick, Iron.Paint.TEAL)
	var j := 0
	while SILL_M + PANE_M.y * j < (head if head > 0.0 else 40.0):
		var y := SILL_M + PANE_M.y * j
		var any := false
		for i in across:
			var least := minf(ends[i], ends[i + 1]) * (1.0 if head > 0.0 else 0.8)
			if y > least:
				continue
			any = true
			var corner := foot + along * (from + wide * i / across) + Vector3.UP * y
			var cell := along * wide / across
			iron.strap(corner, corner + cell, out, 0.13, Iron.Paint.TEAL)
			if y + PANE_M.y <= least + 0.05 and dice.randf() < 0.34:
				var pane := glass.pane(false)
				for way: float in [-1.0, 1.0]:
					glass.flat(corner, cell, Vector3.UP * PANE_M.y, out * way, pane)
		if not any:
			break
		j += 1
