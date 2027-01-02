extends Control

# A blow that cost something, on the ball itself: a short torn scrape in the rim on the side it came
# from, glowing and gone again. A little one is shorter, thinner and sooner gone than a lot (DamageRule.hurt); one the
# armour paid alone is the smallest and dull, because red means health. It hugs the ball after the hit. A warning lies on the ground, or
# points at the ball from outside, before it.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")

const AFTER_LENS := 121
const SECONDS := 0.6
# What less than a lot keeps of the length, the depth and the time.
const LITTLE_SPAN := 0.55
const LITTLE_DEPTH := 0.55
const LITTLE_SECONDS := 0.6
# How much of the rim it takes: a pack's blow, and a marked one.
const SPAN := deg_to_rad(52.0)
const BIG_SPAN := deg_to_rad(88.0)
# Depth as a share of the ball's radius on screen, and the least it may be in pixels.
const DEPTH := 0.2
const BIG_DEPTH := 0.3
const MIN_PX := 9.0
const STEPS := 14
# The dark edge round it. On a ball so small that this eats its inner rim, nothing is drawn.
const EDGE := 4.0
# Torn outer edge, one bite for each step.
const TEETH: Array[float] = [0.0, 0.5, 0.34, 0.86, 0.6, 1.0, 0.72, 0.96, 0.66, 1.0, 0.58, 0.8, 0.3, 0.46, 0.0]
# One that slid off and cost nothing: two pale lines round the shell, and no scrape.
const SLID_SECONDS := 0.32
# A crowd that grazes the ball draws them again this long after they began, at the earliest.
const SLID_AGAIN_S := 0.8
const SLID_SPAN := deg_to_rad(70.0)
const HOT_S := 0.16
const FADE_S := 0.18

# While this says yes another mark tells the side, and two on one side are one too many.
var gives_way := Callable()
var _way := Vector3.ZERO
var _weight := 0.0
var _big := false
var _level := DamageRule.Hurt.LOT  # gone-name-ok
var _age := SECONDS
var _slid := false
var _since_slid := INF
# Since it last lit up: a heavier blow turns a fresh scrape round without lighting it again.
var _lit := INF
var _at := Vector2.ZERO
var _px := 0.0
var _dir := Vector2.UP
var _rig
var _player


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_priority = AFTER_LENS
	visible = false


func setup(camera_rig, player) -> void:
	_rig = camera_rig
	_player = player


func _process(delta: float) -> void:
	_since_slid += delta
	if shown() and _player != null:
		step(delta, _rig.cam if _rig != null else null, _player.shown_position())


# `way` points from the ball to where the blow came from, `weight` is what it cost. While one shows, only a
# greater step or a dearer one of the same step takes its place. True when this one shows: from the next step on, which
# knows where the ball is.
func strike(way: Vector3, weight: float, big := false, level := DamageRule.Hurt.LOT) -> bool:  # gone-name-ok
	if way.length_squared() < 0.0001 or (shown() and not _slid and (level < _level or (level == _level and weight <= _weight))):
		return false
	_way = way.normalized()
	_weight = weight
	_big = big
	_level = level
	_slid = false
	if level != DamageRule.Hurt.NONE and _lit >= FlashGuard.MIN_PERIOD:
		_lit = 0.0
	_age = 0.0
	return true


# A blow that slid off, from `way`. Any that cost something takes its place.
func slide(way: Vector3) -> bool:
	if way.length_squared() < 0.0001 or shown() or _since_slid < SLID_AGAIN_S:
		return false
	_way = way.normalized()
	_weight = 0.0
	_slid = true
	_since_slid = 0.0
	_age = 0.0
	return true


func slid() -> bool:
	return _slid and shown()


func shown() -> bool:
	return _age < seconds()


static func seconds_of(level: int) -> float:
	return SECONDS * (1.0 if level == DamageRule.Hurt.LOT else LITTLE_SECONDS)  # gone-name-ok


## How long this one stays.
func seconds() -> float:
	return SLID_SECONDS if _slid else seconds_of(_level)


func span() -> float:
	return (BIG_SPAN if _big else SPAN) * (1.0 if _level == DamageRule.Hurt.LOT else LITTLE_SPAN)  # gone-name-ok


# Its middle, as a direction from the ball on the screen.
func toward() -> Vector2:
	return _dir


# In front is up and behind is down, however far off the picture the attacker stands.
static func screen_way(cam: Basis, way: Vector3) -> Vector2:
	var ahead := Vector3(-cam.z.x, 0.0, -cam.z.z)
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3(cam.y.x, 0.0, cam.y.z).normalized()
	var flat := Vector2(way.dot(cam.x), -way.dot(ahead) - way.y)
	return flat.normalized() if flat.length() > 0.01 else Vector2.UP


func step(delta: float, cam: Camera3D, ball: Vector3) -> void:
	if not shown():
		return
	_age += delta
	_lit += delta
	if not shown() or cam == null or cam.is_position_behind(ball):
		visible = false
		_age = SECONDS
		return
	_at = cam.unproject_position(ball)
	_px = _at.distance_to(cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS))
	_dir = screen_way(cam.global_basis, _way)
	visible = _inner(EDGE) > 0.0 and not (gives_way.is_valid() and gives_way.call())
	queue_redraw()


func _inner(grow: float) -> float:
	return _px * 0.95 - grow


# The torn crescent. `grow` widens it by pixels for the dark edge under it.
func shape(depth: float, half: float, grow := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var mid := _dir.angle()
	var inner := _inner(grow)
	var spread := half + grow / maxf(_px, 1.0)
	for i in STEPS + 1:
		out.append(_at + Vector2.from_angle(mid + lerpf(-spread, spread, float(i) / STEPS)) * (inner + 2.0 * grow + 2.0 + depth * TEETH[i]))
	for i in STEPS + 1:
		out.append(_at + Vector2.from_angle(mid + lerpf(spread, -spread, float(i) / STEPS)) * inner)
	return out


func _draw() -> void:
	var strength := FlashGuard.info(1.0) * clampf((seconds() - _age) / FADE_S, 0.0, 1.0)
	if _slid:
		_draw_slide(strength)
		return
	var lot := _level == DamageRule.Hurt.LOT  # gone-name-ok
	var thick := 1.0 if lot else LITTLE_DEPTH
	var colour := Palette.SLATE if _level == DamageRule.Hurt.NONE else Palette.HAZARD
	var depth := maxf(_px * (BIG_DEPTH if _big else DEPTH), MIN_PX) * thick * lerpf(1.0, 0.6, _age / seconds())
	var half := span() * 0.5
	draw_colored_polygon(shape(depth, half, EDGE), Color(Palette.CHARCOAL, 0.9 * strength))
	draw_colored_polygon(shape(depth, half), Color(colour, strength))
	if _level != DamageRule.Hurt.NONE and _lit < HOT_S and not FlashGuard.on:
		draw_colored_polygon(shape(depth * 0.45, half * 0.6), Color(Palette.LEDGER_CREAM, strength * (1.0 - _lit / HOT_S)))
	# Two scratches run on over the shell, the way the blow went.
	for side: float in [-0.45, 0.3]:
		var from := _at + Vector2.from_angle(_dir.angle() + half * side) * _px * 0.9
		var to := from - _dir * _px * (0.34 if side < 0.0 else 0.22) * (1.0 if lot else LITTLE_SPAN)
		draw_line(from, to, Color(Palette.CHARCOAL, 0.8 * strength), 7.0 * thick, true)
		draw_line(from, to, Color(colour, strength), 3.5 * thick, true)


# They run round the rim, one ahead of the other, and off the ball at the end.
func _draw_slide(strength: float) -> void:
	var gone := _age / SLID_SECONDS
	for line: Array in [[0.98, 0.0, 5.0], [1.12, 0.25, 3.0]]:
		var from := _dir.angle() + SLID_SPAN * (gone - 0.6 + float(line[1]))
		var to := from + SLID_SPAN * lerpf(0.7, 0.3, gone)
		var rim := _px * float(line[0]) + 4.0
		draw_arc(_at, rim, from, to, STEPS, Color(Palette.CHARCOAL, 0.8 * strength), float(line[2]) + 4.0, true)
		draw_arc(_at, rim, from, to, STEPS, Color(Palette.SAND, strength), float(line[2]), true)
