extends "res://src/combat/own_light.gd"

# The light of Rivet's cutter: a thin hot blade from the ball to what it cuts, heavy sparks where it bites, a glowing
# seam on ground and machine that cools for a second, and two lamps that light up the ground under it and what it hits.

const BEAM_HOT := 0.09
# No shorter than FlashGuard.MIN_PERIOD, so an idle blade has always rested long enough to flash again.
const BEAM_LIFE := 0.34
const SWEEP := 0.2
const TRAIL_DEG := 8.0
const TRAIL_STEPS := 4
const TRAIL_ALPHA := 0.16
const RIM_ALPHA := 0.4
const WIDEST := 0.9
# How long the ground and the machine show a cut.
const SCAR_LIFE := 1.0
# A seam is as wide as it must be to be seen from the ball: this share of its distance, between these widths.
const SEAM_SHARE := 0.045
const SEAM_WIDTH := Vector2(0.3, 0.95)
const RIM_WIDTH := 0.14
const TRACE_BENDS := 24
const GASH_BENDS := 8
const GASH_ROUND := 0.95
const GASH_WIDTH := 0.42
const BITE_SPARKS := 12
const HEAVY_SPARKS := 6
# The lamp under the blade and the one at the bite: how strong, how far, and where along the blade.
const LAMP := Vector2(5.0, 13.0)
const BITE_LAMP := Vector2(6.0, 9.0)
const LAMP_OUT := 7.0
const BITE_OFF := 1.6
const SEAM_JUMP := 3.0
# The light leaves the ball at its crown and meets the cut where the cut ends: from the axle it would hide behind the ball.
const CROWN := Vector3.UP * 0.9
const CROWN_GAP := 0.6
# The blade runs out to a point over its last metres.
const POINT := 5.0
const POINT_WIDTH := 0.15
const NEAR_STEP := 1.0
const NEAR_REACH := 16.0
const FAR_STEP := 6.0

var _cuts: Array = []
var _seams: Array = []
var _bite := {}
var _lamps: Array[OmniLight3D] = []
var _side := 1.0


func _init() -> void:
	super._init()
	name = "CutterBlade"


func _ready() -> void:
	super._ready()
	for size in [LAMP, BITE_LAMP]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Palette.CUT_GOLD
		lamp.omni_range = size.y
		lamp.shadow_enabled = false
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)


# One straight cut. `shape` is the committed line, `ground` the points under it that it scorches. High in the air it
# scorches nothing, and a thin trace of the blade itself cools there instead.
func beam(layer: String, shape: Dictionary, together := false, ground := PackedVector3Array()) -> void:
	shapes[layer] = shape
	var cover: Array = shape.get("cover", [])
	_cuts.append({"from": shape["origin"] + CROWN, "ends": [{"to": shape["endpoint"]}], "width": shape["width"], "age": 0.0,
		"life": BEAM_LIFE, "heat": _cuts[-1]["heat"] if together and not _cuts.is_empty() else _flash()})
	if ground.size() > 1:
		_seams.append({"points": ground, "from": shape["origin"], "age": 0.0})
	else:
		var trace := PackedVector3Array()
		for k in TRACE_BENDS + 1:
			trace.append((shape["origin"] + CROWN as Vector3).lerp(shape["endpoint"], float(k) / TRACE_BENDS))
		_seams.append({"points": trace, "air": true, "age": 0.0})
	if not cover.is_empty():
		touch(cover[0], cover[1])
	set_process(true)


# The blade swung across a sector. `ends` are where it reaches, from one side to the other: {"to", "normal"},
# with a normal only where the world stops it, and "ground" where the cut reaches down to the ground there.
func sweep(layer: String, shape: Dictionary, ends: Array) -> void:
	shapes[layer] = shape
	_cuts.append({"from": shape["origin"] + CROWN, "ends": ends, "width": WIDEST, "age": 0.0, "life": SWEEP + SCAR_LIFE,
		"heat": _flash(), "met": 0, "step": 2.0 * float(shape["half_angle"]) / maxf(1.0, ends.size() - 1)})
	set_process(true)


# The blade bites here: a hot spot that cools, and sparks.
func touch(at: Vector3, normal: Vector3) -> void:
	_spots.append({"at": at, "age": 0.0})
	_throw(at, normal, HEAVY_SPARKS, false, true)
	_throw(at, normal, BITE_SPARKS)
	_bite = {"at": at + normal * BITE_OFF, "age": 0.0}
	set_process(true)


# A machine is cut on the side that faces `toward`: a seam round its hull that stays on it, and the bite itself.
func gash(on: Node3D, toward: Vector3, hull: float) -> void:
	var flat := Vector3(toward.x, 0.0, toward.z).normalized()
	_side = -_side
	var points := PackedVector3Array()
	for k in GASH_BENDS + 1:
		var bend := lerpf(-GASH_ROUND, GASH_ROUND, float(k) / GASH_BENDS)
		points.append((flat.rotated(Vector3.UP, bend) + Vector3.UP * (toward.y + _side * bend * 0.45)) * hull)
	_seams.append({"points": points, "on": on, "age": 0.0})
	touch(on.global_position + toward * hull, toward)


func clear() -> void:
	_cuts.clear()
	_seams.clear()
	_bite = {}
	for lamp in _lamps:
		lamp.visible = false
	super.clear()


func lit() -> bool:
	return not (_cuts.is_empty() and _seams.is_empty()) or super.lit()


func _age(delta: float) -> void:
	super._age(delta)
	_seams = _older(_seams, delta, SCAR_LIFE).filter(func(seam): return not seam.has("on") or (is_instance_valid(seam["on"]) and seam["on"].is_visible_in_tree()))
	if not _bite.is_empty():
		_bite["age"] += delta
	_cuts = _older(_cuts, delta, BEAM_LIFE)
	for cut in _cuts:
		if cut.has("met"):
			_meet(cut)
	_shine()


# The lamps follow the brightest blade and the newest bite, and fade with them.
func _shine() -> void:
	var power := 0.0
	var at := Vector3.ZERO
	for cut in _cuts:
		var swing := SWEEP if cut.has("met") else 0.0
		var left: float = (1.0 - smoothstep(swing + BEAM_HOT, swing + BEAM_LIFE, cut["age"])) * float(cut["heat"])
		if left > power:
			power = left
			var to := _end(cut["ends"], _reached(cut) if cut.has("met") and not MotionPrefs.reduced_motion else (cut["ends"].size() - 1) * 0.5)
			at = (cut["from"] as Vector3).move_toward(to, minf(LAMP_OUT, (cut["from"] as Vector3).distance_to(to) * 0.6))
	_burn(_lamps[0], LAMP.x * power, at)
	var bite := 0.0 if _bite.is_empty() or _cuts.is_empty() else (1.0 - smoothstep(BEAM_HOT, BEAM_LIFE, _bite["age"])) * float(_cuts[-1]["heat"])
	_burn(_lamps[1], BITE_LAMP.x * bite, _bite.get("at", Vector3.ZERO))


func _burn(lamp: OmniLight3D, energy: float, at: Vector3) -> void:
	lamp.visible = energy > FAINT
	lamp.light_energy = FlashGuard.spike(0.0, energy)
	lamp.global_position = at


func _reached(cut: Dictionary) -> float:
	var last := float((cut["ends"] as Array).size() - 1)
	return last if MotionPrefs.reduced_motion else minf(last, last * float(cut["age"]) / SWEEP)


func _meet(cut: Dictionary) -> void:
	var ends: Array = cut["ends"]
	while int(cut["met"]) <= int(_reached(cut)) and int(cut["met"]) < ends.size():
		var end: Dictionary = ends[cut["met"]]
		if end.has("normal"):
			_throw(end["to"], end["normal"], 1, false, true)
			_throw(end["to"], end["normal"], 2)
		elif end.has("ground"):
			# Back towards the ball: nothing flies past what the cut reaches.
			var back: Vector3 = (cut["from"] - end["ground"]) * Vector3(1.0, 0.0, 1.0)
			_throw(end["ground"], back.normalized() * 1.5 + Vector3.UP, 1, int(cut["met"]) % 2 == 0, true)
		cut["met"] = int(cut["met"]) + 1


func _draw() -> void:
	for cut in _cuts:
		if cut.has("met"):
			_draw_sweep(cut)
		else:
			var left := 1.0 - smoothstep(BEAM_HOT, BEAM_LIFE, cut["age"])
			_blade(cut["from"], cut["ends"][0]["to"], float(cut["width"]) * lerpf(0.4, 1.0, left), left * float(cut["heat"]), 1.0 - left)
	for seam in _seams:
		_draw_seam(seam)
	super._draw()


func _draw_seam(seam: Dictionary) -> void:
	var points: PackedVector3Array = seam["points"]
	var off: Vector3 = seam["on"].global_position if seam.has("on") else Vector3.ZERO
	var cold: float = clampf(seam["age"] / SCAR_LIFE, 0.0, 1.0)
	for i in range(1, points.size()):
		var a := points[i - 1] + off
		var b := points[i] + off
		var hot := _uneven(cold, i)
		if seam.has("air"):
			_ribbon(a, b, RIM_WIDTH, RIM_ALPHA * hot, cold)
			continue
		if absf(a.y - b.y) > SEAM_JUMP:
			continue
		if seam.has("on"):
			_ribbon(_lifted(a), _lifted(b), GASH_WIDTH * (0.35 + 0.65 * hot), hot, cold)
		else:
			_ground_line(a, b, _seam_width(b.distance_to(seam["from"])) * (0.35 + 0.65 * hot), hot, cold)


static func _seam_width(distance: float) -> float:
	return clampf(distance * SEAM_SHARE, SEAM_WIDTH.x, SEAM_WIDTH.y)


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
		var cold := clampf((age - passed) / SCAR_LIFE, 0.0, 1.0)
		var at_a: Vector3 = a.get("ground", a["to"])
		var at_b: Vector3 = b.get("ground", b["to"])
		var met := (a.has("normal") or a.has("ground")) and (b.has("normal") or b.has("ground"))
		# A step in depth is a corner of the world the blade never drew across.
		if absf(from.distance_to(at_a) - from.distance_to(at_b)) > SEAM_JUMP:
			continue
		var hot := _uneven(cold, i)
		_ground_line(at_a, at_b, (_seam_width(from.distance_to(at_b)) if met else RIM_WIDTH) * (0.35 + 0.65 * hot), (1.0 if met else RIM_ALPHA) * hot, cold)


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
		var wide := minf(width, WIDEST)
		_ribbon(from + way * at, from + way * next, wide * _pointed(length - at), alpha, cold, wide * _pointed(length - next))
		at = next


static func _pointed(left: float) -> float:
	return lerpf(POINT_WIDTH, 1.0, clampf(left / POINT, 0.0, 1.0))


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
