extends "res://src/combat/own_light.gd"

# The light of Rivet's cutter: a thin hot blade from the ball to what it cuts, sparks and a glowing seam where it
# touches, and a trace that fades.

const BEAM_HOT := 0.09
# No shorter than FlashGuard.MIN_PERIOD, so an idle blade has always rested long enough to flash again.
const BEAM_LIFE := 0.34
const SWEEP := 0.2
const TRAIL_DEG := 8.0
const TRAIL_STEPS := 4
const TRAIL_ALPHA := 0.16
const RIM_ALPHA := 0.4
const WIDEST := 0.9
const SEAM_WIDTH := 0.26
const SEAM_JUMP := 3.0
# The light leaves the ball at its crown and meets the cut where the cut ends: from the axle it would hide behind the ball.
const CROWN := Vector3.UP * 0.9
const CROWN_GAP := 0.6
const NEAR_STEP := 1.0
const NEAR_REACH := 16.0
const FAR_STEP := 6.0

var _cuts: Array = []


func _init() -> void:
	super._init()
	name = "CutterBlade"


# One straight cut. `shape` is the committed line.
func beam(layer: String, shape: Dictionary, together := false) -> void:
	shapes[layer] = shape
	var cover: Array = shape.get("cover", [])
	_cuts.append({"from": shape["origin"] + CROWN, "ends": [{"to": shape["endpoint"]}], "width": shape["width"], "age": 0.0,
		"life": BEAM_LIFE, "heat": _cuts[-1]["heat"] if together and not _cuts.is_empty() else _flash()})
	if not cover.is_empty():
		touch(cover[0], cover[1])
	set_process(true)


# The blade swung across a sector. `ends` are where it reaches, from one side to the other: {"to", "normal"},
# with a normal only where the world stops it.
func sweep(layer: String, shape: Dictionary, ends: Array) -> void:
	shapes[layer] = shape
	_cuts.append({"from": shape["origin"] + CROWN, "ends": ends, "width": WIDEST, "age": 0.0, "life": SWEEP + SEAM_LIFE,
		"heat": _flash(), "met": 0, "step": 2.0 * float(shape["half_angle"]) / maxf(1.0, ends.size() - 1)})
	set_process(true)


# The blade bites here: a hot spot that cools, and sparks.
func touch(at: Vector3, normal: Vector3, count := 6) -> void:
	_spots.append({"at": at, "age": 0.0})
	_throw(at, normal, count)
	set_process(true)


func clear() -> void:
	_cuts.clear()
	super.clear()


func lit() -> bool:
	return not _cuts.is_empty() or super.lit()


func _age(delta: float) -> void:
	super._age(delta)
	_cuts = _older(_cuts, delta, BEAM_LIFE)
	for cut in _cuts:
		if cut.has("met"):
			_meet(cut)


func _reached(cut: Dictionary) -> float:
	var last := float((cut["ends"] as Array).size() - 1)
	return last if MotionPrefs.reduced_motion else minf(last, last * float(cut["age"]) / SWEEP)


func _meet(cut: Dictionary) -> void:
	var ends: Array = cut["ends"]
	while int(cut["met"]) <= int(_reached(cut)) and int(cut["met"]) < ends.size():
		var end: Dictionary = ends[cut["met"]]
		if end.has("normal"):
			_throw(end["to"], end["normal"], 2)
		cut["met"] = int(cut["met"]) + 1


func _draw() -> void:
	for cut in _cuts:
		if cut.has("met"):
			_draw_sweep(cut)
		else:
			var left := 1.0 - smoothstep(BEAM_HOT, BEAM_LIFE, cut["age"])
			_blade(cut["from"], cut["ends"][0]["to"], float(cut["width"]) * lerpf(0.4, 1.0, left), left * float(cut["heat"]), 1.0 - left)
	super._draw()


func _draw_sweep(cut: Dictionary) -> void:
	var ends: Array = cut["ends"]
	var from: Vector3 = cut["from"]
	var age: float = cut["age"]
	var heat: float = cut["heat"]
	var step: float = cut["step"]
	var reached := _reached(cut)
	if MotionPrefs.reduced_motion:
		var left := 1.0 - smoothstep(BEAM_HOT, BEAM_LIFE, age)
		_blade(from, ends[ends.size() / 2]["to"], cut["width"], left * heat, 1.0 - left)
	elif age <= SWEEP + BEAM_HOT:
		var left := 1.0 - smoothstep(SWEEP, SWEEP + BEAM_HOT, age)
		var trail := deg_to_rad(TRAIL_DEG) / TRAIL_STEPS / step
		var front := _end(ends, reached)
		_blade(from, front, cut["width"], left * heat, 0.0)
		for i in TRAIL_STEPS:
			var back := _end(ends, maxf(0.0, reached - trail * (i + 1)))
			_fan(from, front, back, TRAIL_ALPHA * left * heat * (1.0 - float(i) / TRAIL_STEPS), TRAIL_ALPHA * left * heat * (1.0 - float(i + 1) / TRAIL_STEPS))
			front = back
	for i in range(1, ends.size()):
		if float(i) > reached:
			break
		var a: Dictionary = ends[i - 1]
		var b: Dictionary = ends[i]
		var passed := 0.0 if MotionPrefs.reduced_motion else SWEEP * float(i) / (ends.size() - 1)
		var cold := clampf((age - passed) / SEAM_LIFE, 0.0, 1.0)
		var met := a.has("normal") and b.has("normal")
		# A step in depth is a corner of the world the blade never drew across.
		if absf(from.distance_to(a["to"]) - from.distance_to(b["to"])) > SEAM_JUMP:
			continue
		var hot := _uneven(cold, i)
		_ribbon(_lifted(a["to"]), _lifted(b["to"]), SEAM_WIDTH * (0.35 + 0.9 * hot) * (1.0 if met else 0.5), (1.0 if met else RIM_ALPHA) * hot * hot, cold)


static func _end(ends: Array, index: float) -> Vector3:
	var low := int(index)
	return (ends[low]["to"] as Vector3).lerp(ends[mini(low + 1, ends.size() - 1)]["to"], index - low)


# The hot line itself, from where the ball is now: what the ball has already passed is not drawn.
func _blade(from: Vector3, to: Vector3, width: float, alpha: float, cold: float) -> void:
	var length := from.distance_to(to)
	var way := (to - from) / maxf(length, 0.001)
	var at := _start(from, way)
	while at < length:
		var next := minf(length, at + (NEAR_STEP if at < NEAR_REACH else FAR_STEP))
		_ribbon(from + way * at, from + way * next, minf(width, WIDEST), alpha, cold)
		at = next


func _start(from: Vector3, way: Vector3) -> float:
	var passed: float = (ball_at.call() - from).dot(way) if ball_at.is_valid() else 0.0
	return maxf(CROWN_GAP, passed + BALL_HULL)


# A thin sheet between two blades, only as deep as the trail behind the leading edge.
func _fan(from: Vector3, a: Vector3, b: Vector3, alpha_a: float, alpha_b: float) -> void:
	var length_a := from.distance_to(a)
	var length_b := from.distance_to(b)
	var way_a := (a - from) / maxf(length_a, 0.001)
	var way_b := (b - from) / maxf(length_b, 0.001)
	var at := _start(from, way_a)
	var last := minf(length_a, length_b)
	while at < last:
		var next := minf(last, at + (NEAR_STEP if at < NEAR_REACH else FAR_STEP))
		var corners := [from + way_a * at, from + way_a * next, from + way_b * next, from + way_b * at]
		if corners.all(func(corner): return _clear_of_ball(corner, 0.0)):
			var hot := _shade(alpha_a, 0.4)
			var cool := _shade(alpha_b, 0.4)
			_quad(corners[0], corners[1], corners[2], corners[3], hot, hot, cool, cool)
		at = next
