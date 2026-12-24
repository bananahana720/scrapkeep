extends Node3D

# Light the player's biggest shots throw: lines, spots and sparks that face the lens, white hot in the middle and pale
# gold at the edge, or dark where they are thrown earth. Drawn against depth and under every danger mark. Nothing of it is
# drawn between the lens and the ball. What it shows is one list per kind that ages out, so nothing piles up.

const Effects := preload("res://src/combat/effects.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const PRIORITY := 0
# Over 1.5 the world's glow picks it up.
const ENERGY := 2.4
const WARM_ALPHA := 0.55
const CORE_SHARE := 0.3
const HALO_ALPHA := 0.4
const SEAM_LIFE := 0.6
const SPOT := 0.55
const SPARK_LIFE := 0.34
const SPARK_CAP := 160
const SPARK_FALL := 16.0
const SPARK_WIDTH := 0.09
const HEAVY_LIFE := 0.6
const HEAVY_WIDTH := 0.17
const EARTH_LIFE := 0.6
const EARTH_WIDTH := 0.2
# The ball with its gear on: nothing nearer to the lens crosses it.
const BALL_HULL := 1.35
const FAINT := 0.01
# Light on the ground ends this far before a danger mark.
const MARK_GAP := 0.3

# The committed shapes that are being shown, by layer, as they were given to the hit test.
var shapes := {}
var ball_at := Callable()
var flashes := 0

var _spots: Array = []
var _sparks: Array = []
var _since_flash := INF
var _rng := RandomNumberGenerator.new()
var _mesh := ImmediateMesh.new()
var _material: StandardMaterial3D
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _marks: Array = []
var _lens: Camera3D
var _eye := Vector3.ZERO
var _way := Vector3.FORWARD
var _per_metre := 0.0
var _sight := Vector3.ZERO
var _ball_deep := 0.0


func _init() -> void:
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


# The record of a layer goes; its light fades by itself.
func release(layer: String) -> void:
	shapes.erase(layer)


func clear() -> void:
	shapes.clear()
	_spots.clear()
	_sparks.clear()
	_since_flash = INF
	_mesh.clear_surfaces()
	set_process(false)


func lit() -> bool:
	return not (_spots.is_empty() and _sparks.is_empty())


# How many sparks and clods are in the air.
func thrown() -> int:
	return _sparks.size()


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_since_flash += delta
	_age(delta)
	_mesh.clear_surfaces()
	if not lit():
		_since_flash = INF
		set_process(false)
		return
	_vertices.clear()
	_colors.clear()
	_look()
	_draw()
	if _vertices.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for i in _vertices.size():
		_mesh.surface_set_color(_colors[i])
		_mesh.surface_add_vertex(_vertices[i])
	_mesh.surface_end()


func _age(delta: float) -> void:
	_spots = _older(_spots, delta, SEAM_LIFE)
	_sparks = _older(_sparks, delta, SPARK_LIFE)


# Every entry a step older, without those past their own life, or past `life` when they carry none.
static func _older(list: Array, delta: float, life: float) -> Array:
	for entry in list:
		entry["age"] += delta
	return list.filter(func(entry): return entry["age"] < entry.get("life", life))


func _draw() -> void:
	for spot in _spots:
		_spot(spot["at"], SPOT, 1.0 - float(spot["age"]) / SEAM_LIFE)
	for spark in _sparks:
		var t: float = spark["age"]
		var share := t / float(spark["life"])
		var from := _fallen(spark, maxf(0.0, t - 0.035))
		if spark["earth"]:
			_strip(from, _fallen(spark, t), EARTH_WIDTH, _earth(1.0 - share * share))
		else:
			_ribbon(from, _fallen(spark, t), spark["width"], 1.0 - share, share)


# How bright a new blow may start: full, or warm when the last full one was less than a third of a second ago.
func _flash() -> float:
	if _since_flash < FlashGuard.MIN_PERIOD:
		return WARM_ALPHA
	_since_flash = 0.0
	flashes += 1
	return 1.0


# Heavy sparks are thicker and fly longer; earth is dark.
func _throw(at: Vector3, normal: Vector3, count: int, earth := false, heavy := false) -> void:
	if MotionPrefs.reduced_motion:
		return
	for i in mini(count, SPARK_CAP - _sparks.size()):
		var way := normal + Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.2, 0.9), _rng.randf_range(-0.8, 0.8))
		_sparks.append({"at": at, "way": way.normalized() * _rng.randf_range(5.0, 11.0), "age": _rng.randf_range(0.0, 0.08),
			"life": EARTH_LIFE if earth else HEAVY_LIFE if heavy else SPARK_LIFE, "width": HEAVY_WIDTH if heavy else SPARK_WIDTH, "earth": earth})


static func _fallen(spark: Dictionary, t: float) -> Vector3:
	return spark["at"] + (spark["way"] as Vector3) * t + Vector3.DOWN * SPARK_FALL * t * t * 0.5


func _look() -> void:
	_marks = get_tree().get_nodes_in_group(Threat.GROUP).filter(func(mark): return mark.has_method("descriptor")).map(func(mark): return mark.descriptor())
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


# A long line can cross the ball with both its ends clear of it.
func _line_clear(a: Vector3, b: Vector3, radius: float) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / BALL_HULL))
	for i in steps + 1:
		if not _clear_of_ball(a.lerp(b, float(i) / steps), radius):
			return false
	return true


# Towards the lens, so a line does not sink into the face it lies on.
func _lifted(at: Vector3) -> Vector3:
	return at + (_eye - at).normalized() * 0.12 if _lens != null else at


# Metal and ground cool unevenly: some of it stays hot and wide, some is dark at once.
static func _uneven(cold: float, index: int) -> float:
	return pow(1.0 - cold, 1.0 + 2.5 * absf(sin(index * 2.4)))


# A line on the ground: none of it lies in a danger mark, the glow would wash the mark out.
func _ground_line(a: Vector3, b: Vector3, width: float, alpha: float, cold: float) -> void:
	if not _marks.any(func(mark): return _in_mark(mark, a) or _in_mark(mark, b)):
		_ribbon(_lifted(a), _lifted(b), width, alpha, cold)


static func _in_mark(mark: Dictionary, at: Vector3) -> bool:
	if mark.get("aerial", false):
		return false
	var centre: Vector3 = mark["centre"]
	var off := Vector3(at.x - centre.x, 0.0, at.z - centre.z)
	if mark["form"] == "lane":
		var dir: Vector3 = mark["dir"]
		var along := off.dot(dir)
		return along > -float(mark["back"]) - MARK_GAP and along < float(mark["length"]) + MARK_GAP and (off - dir * along).length() < float(mark["half_width"]) + MARK_GAP
	var out := off.length()
	if out > float(mark["r_out"]) + MARK_GAP or out < float(mark["r_in"]) - MARK_GAP:
		return false
	return float(mark["a1"]) - float(mark["a0"]) >= TAU - 0.01 or fposmod(atan2(off.z, off.x) - float(mark["a0"]), TAU) <= float(mark["a1"]) - float(mark["a0"])


# A line that faces the lens: white in the middle, gold and gone at its edges. `tip` is its width at `b`, when it tapers.
func _ribbon(a: Vector3, b: Vector3, width: float, alpha: float, cold: float, tip := -1.0) -> void:
	if alpha <= FAINT:
		return
	var sides := _facing(a, b, width, tip)
	if sides.is_empty():
		return
	var core := _shade(alpha, cold)
	var halo := Color(Palette.CUT_GOLD, _shade(alpha, 1.0).a * HALO_ALPHA)
	var none := Color(Palette.CUT_GOLD, 0.0)
	var core_a := sides[0] * CORE_SHARE
	var core_b := sides[1] * CORE_SHARE
	_quad(a - core_a, b - core_b, b + core_b, a + core_a, core, core, core, core)
	for way in [-1.0, 1.0]:
		_quad(a + core_a * way, b + core_b * way, b + sides[1] * way, a + sides[0] * way, halo, halo, none, none)


# A plain line of one colour that faces the lens.
func _strip(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var sides := _facing(a, b, width)
	if color.a > FAINT and not sides.is_empty():
		_quad(a - sides[0], b - sides[1], b + sides[1], a + sides[0], color, color, color, color)


# Half the width at both ends of a line, across it as the lens sees it. Empty where it may not be drawn.
func _facing(a: Vector3, b: Vector3, width: float, tip := -1.0) -> PackedVector3Array:
	if a.is_equal_approx(b):
		return PackedVector3Array()
	var half_a := width * 0.5
	var half_b := half_a if tip < 0.0 else tip * 0.5
	var side := (b - a).cross(_eye - a if _lens != null else Vector3.UP).normalized()
	if _lens != null:
		if not _line_clear(a, b, half_a):
			return PackedVector3Array()
		half_a = minf(half_a, (a - _eye).dot(_way) * _per_metre)
		half_b = minf(half_b, (b - _eye).dot(_way) * _per_metre)
	return PackedVector3Array([side * half_a, side * half_b])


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


# Thrown ground gives off no light, so the material's energy is taken out of it.
static func _earth(alpha: float) -> Color:
	var tone := Palette.SANDSTONE.darkened(0.45).srgb_to_linear()
	return Color(Color(tone.r / ENERGY, tone.g / ENERGY, tone.b / ENERGY).linear_to_srgb(), FlashGuard.info(alpha))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color_a: Color, color_b: Color, color_c: Color, color_d: Color) -> void:
	_vertices.append_array([a, b, c, a, c, d])
	_colors.append_array([color_a, color_b, color_c, color_a, color_c, color_d])
