extends Node3D

# The light of Rivet's cutter: a thin hot blade from the ball to what it cuts, sparks and a glowing seam where it
# touches, and a trace that fades. A cut is one entry that ages out, so past positions of the blade never pile up.

const Effects := preload("res://src/combat/effects.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

# Under every danger mark, and behind whatever stands in front of it.
const PRIORITY := 0
# Over 1.5 the world's glow picks it up.
const ENERGY := 2.4
const BEAM_HOT := 0.09
# No shorter than FlashGuard.MIN_PERIOD, so an idle blade has always rested long enough to flash again.
const BEAM_LIFE := 0.34
const SWEEP := 0.2
const SEAM_LIFE := 0.6
const TRAIL_DEG := 8.0
const TRAIL_STEPS := 4
const TRAIL_ALPHA := 0.16
const RIM_ALPHA := 0.4
const WARM_ALPHA := 0.55
const WIDEST := 0.9
const CORE_SHARE := 0.3
const HALO_ALPHA := 0.4
const SEAM_WIDTH := 0.26
const SEAM_JUMP := 3.0
const SPOT := 0.55
const SPARK_LIFE := 0.34
const SPARK_CAP := 72
const SPARK_FALL := 16.0
const SPARK_WIDTH := 0.09
# The ball with its gear on: the blade starts outside it, and nothing nearer to the lens crosses it.
const BALL_HULL := 1.35
# The light leaves the ball at its crown and meets the cut where the cut ends: from the axle it would hide behind the ball.
const CROWN := Vector3.UP * 0.9
const CROWN_GAP := 0.6
const NEAR_STEP := 1.0
const NEAR_REACH := 16.0
const FAR_STEP := 6.0
const FAINT := 0.01

# The committed shapes that are being shown, by layer, as they were given to the hit test.
var shapes := {}
var ball_at := Callable()
var flashes := 0

var _cuts: Array = []
var _spots: Array = []
var _sparks: Array = []
var _since_flash := INF
var _rng := RandomNumberGenerator.new()
var _mesh := ImmediateMesh.new()
var _material: StandardMaterial3D
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _lens: Camera3D
var _eye := Vector3.ZERO
var _way := Vector3.FORWARD
var _per_metre := 0.0
var _sight := Vector3.ZERO
var _ball_deep := 0.0


func _init() -> void:
	name = "CutterBlade"
	_rng.seed = 0xC07


func _ready() -> void:
	top_level = true
	_material = material()
	var view := MeshInstance3D.new()
	view.mesh = _mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	set_process(false)


static func material() -> StandardMaterial3D:
	var mat := Indicator.material(true)
	mat.no_depth_test = false
	mat.render_priority = PRIORITY
	mat.albedo_color = Color(ENERGY, ENERGY, ENERGY)
	mat.distance_fade_min_distance = Effects.LENS_GONE_M
	mat.distance_fade_max_distance = Effects.LENS_WHOLE_M
	return mat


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


# The record of a layer goes; its light fades by itself.
func release(layer: String) -> void:
	shapes.erase(layer)


func clear() -> void:
	shapes.clear()
	_cuts.clear()
	_spots.clear()
	_sparks.clear()
	_since_flash = INF
	_mesh.clear_surfaces()
	set_process(false)


func lit() -> bool:
	return not (_cuts.is_empty() and _spots.is_empty() and _sparks.is_empty())


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_since_flash += delta
	for cut in _cuts:
		cut["age"] += delta
		if cut.has("met"):
			_meet(cut)
	for spot in _spots:
		spot["age"] += delta
	for spark in _sparks:
		spark["age"] += delta
	_cuts = _cuts.filter(func(cut): return cut["age"] < cut["life"])
	_spots = _spots.filter(func(spot): return spot["age"] < SEAM_LIFE)
	_sparks = _sparks.filter(func(spark): return spark["age"] < SPARK_LIFE)
	_mesh.clear_surfaces()
	if not lit():
		_since_flash = INF
		set_process(false)
		return
	_draw()


# How bright a new cut may start: full, or warm when the last full one was less than a third of a second ago.
func _flash() -> float:
	if _since_flash < FlashGuard.MIN_PERIOD:
		return WARM_ALPHA
	_since_flash = 0.0
	flashes += 1
	return 1.0


func _throw(at: Vector3, normal: Vector3, count: int) -> void:
	if MotionPrefs.reduced_motion:
		return
	for i in mini(count, SPARK_CAP - _sparks.size()):
		var way := normal + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.2, 0.9), _rng.randf_range(-0.8, 0.8))
		_sparks.append({"at": at, "way": way.normalized() * _rng.randf_range(5.0, 11.0), "age": _rng.randf_range(0.0, 0.08)})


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
	_vertices.clear()
	_colors.clear()
	_look()
	for cut in _cuts:
		if cut.has("met"):
			_draw_sweep(cut)
		else:
			var age: float = cut["age"]
			var left := 1.0 - smoothstep(BEAM_HOT, BEAM_LIFE, age)
			_blade(cut["from"], cut["ends"][0]["to"], float(cut["width"]) * lerpf(0.4, 1.0, left), left * float(cut["heat"]), 1.0 - left)
	for spot in _spots:
		_spot(spot["at"], SPOT, 1.0 - float(spot["age"]) / SEAM_LIFE)
	for spark in _sparks:
		var t: float = spark["age"]
		var before := maxf(0.0, t - 0.035)
		_ribbon(_fallen(spark, before), _fallen(spark, t), SPARK_WIDTH, 1.0 - t / SPARK_LIFE, t / SPARK_LIFE)
	if _vertices.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in _vertices.size():
		_mesh.surface_set_color(_colors[i])
		_mesh.surface_add_vertex(_vertices[i])
	_mesh.surface_end()


static func _fallen(spark: Dictionary, t: float) -> Vector3:
	return spark["at"] + (spark["way"] as Vector3) * t + Vector3.DOWN * SPARK_FALL * t * t * 0.5


func _look() -> void:
	_lens = get_viewport().get_camera_3d()
	_ball_deep = 0.0
	if _lens == null:
		return
	_eye = _lens.global_position
	_way = -_lens.global_basis.z
	var frame := _lens.get_viewport().get_visible_rect().size
	var wide := frame.x / frame.y if _lens.keep_aspect == Camera3D.KEEP_HEIGHT else 1.0
	_per_metre = tan(deg_to_rad(_lens.fov) * 0.5) * wide * Effects.LENS_SHARE
	if ball_at.is_valid():
		var to: Vector3 = ball_at.call() - _eye
		_ball_deep = to.length()
		_sight = to / maxf(_ball_deep, 0.001)


# Whether a disc of this radius is off the lens and off the line of sight to the ball.
func _clear_of_ball(at: Vector3, radius: float) -> bool:
	if _lens == null:
		return true
	var from := at - _eye
	if from.dot(_way) <= Effects.LENS_CUT_M:
		return false
	var deep := from.dot(_sight)
	if _ball_deep <= 0.0 or deep >= _ball_deep or deep <= 0.0:
		return true
	return (from - _sight * deep).length() > BALL_HULL * deep / _ball_deep + radius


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
		# Metal cools unevenly: some of it stays hot and wide, some is dark at once.
		var hot := pow(1.0 - cold, 1.0 + 2.5 * absf(sin(i * 2.4)))
		_ribbon(_lifted(a["to"]), _lifted(b["to"]), SEAM_WIDTH * (0.35 + 0.9 * hot) * (1.0 if met else 0.5), (1.0 if met else RIM_ALPHA) * hot * hot, cold)


static func _end(ends: Array, index: float) -> Vector3:
	var low := int(index)
	return (ends[low]["to"] as Vector3).lerp(ends[mini(low + 1, ends.size() - 1)]["to"], index - low)


# Towards the lens, so a seam does not sink into the face it lies on.
func _lifted(at: Vector3) -> Vector3:
	return at + (_eye - at).normalized() * 0.12 if _lens != null else at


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


# A line that faces the lens: white in the middle, gold and gone at its edges.
func _ribbon(a: Vector3, b: Vector3, width: float, alpha: float, cold: float) -> void:
	if alpha <= FAINT or a.is_equal_approx(b):
		return
	var half_a := width * 0.5
	var half_b := half_a
	var side := (b - a).cross(_eye - a if _lens != null else Vector3.UP).normalized()
	if _lens != null:
		if not _clear_of_ball(a, half_a) or not _clear_of_ball(b, half_b):
			return
		half_a = minf(half_a, (a - _eye).dot(_way) * _per_metre)
		half_b = minf(half_b, (b - _eye).dot(_way) * _per_metre)
	var core := _shade(alpha, cold)
	var halo := Color(Palette.CUT_GOLD, _shade(alpha, 1.0).a * HALO_ALPHA)
	var none := Color(Palette.CUT_GOLD, 0.0)
	var core_a := side * half_a * CORE_SHARE
	var core_b := side * half_b * CORE_SHARE
	_quad(a - core_a, b - core_b, b + core_b, a + core_a, core, core, core, core)
	for way in [-1.0, 1.0]:
		_quad(a + core_a * way, b + core_b * way, b + side * half_b * way, a + side * half_a * way, halo, halo, none, none)


func _spot(at: Vector3, radius: float, left: float) -> void:
	if left <= FAINT or not _clear_of_ball(at, radius):
		return
	var right := _lens.global_basis.x if _lens != null else Vector3.RIGHT
	var up := _lens.global_basis.y if _lens != null else Vector3.UP
	var centre := _lifted(at)
	var core := _shade(left, 1.0 - left)
	var none := Color(Palette.CUT_GOLD, 0.0)
	var size := radius * lerpf(0.5, 1.0, left)
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		_vertices.append_array([centre, centre + (right * cos(a) + up * sin(a)) * size, centre + (right * cos(b) + up * sin(b)) * size])
		_colors.append_array([core, none, none])


static func _shade(alpha: float, cold: float) -> Color:
	return Color(Palette.CUT_HOT.lerp(Palette.CUT_GOLD, cold), FlashGuard.info(alpha))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color_a: Color, color_b: Color, color_c: Color, color_d: Color) -> void:
	_vertices.append_array([a, b, c, a, c, d])
	_colors.append_array([color_a, color_b, color_c, color_a, color_c, color_d])
