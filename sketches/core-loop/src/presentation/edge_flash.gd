extends Control

const FlashGuard := preload("res://src/core/flash_guard.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Palette := preload("res://src/core/palette.gd")

# Orange and red at the edge of the picture mean "you lost health", and nothing else. So there are
# two calls: hurt() asks what was lost and draws nothing without a loss, accent() takes no colour.
const ACCENT := Palette.LEDGER_CREAM


const BAND := 0.16
const ACCENT_BAND := 0.11
const SIDE_FLOOR := 0.15
const NOTCH_S := 0.4
const NOTCH_WIDE := UiTokens.GAP_XXXL
const NOTCH_DEEP := UiTokens.GAP_XL
const NOTCH_INSET := UiTokens.GAP_S

# Panels with a number the player reads now, as screen rectangles. The wedge steps in past them.
var keep_off := Callable()
var direction := Vector2.ZERO
var color := Color.RED
var alpha := 0.0
var flash_scale := 1.0
var _band := BAND
var _peak := 0.0
var _left := 0.0
var _life := 0.4
var _notch_left := 0.0
var _notch_scale := 1.0


func _init() -> void:
	name = "EdgeFlash"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


# A blow that cost something: `lost` is what it took. `notch` scales the wedge on the side it came
# from, and how long that stays.
func hurt(lost: float, toward: Vector2, tint: Color, strength: float, seconds: float, band := BAND, notch := 1.0) -> void:
	if lost <= 0.0:
		return
	direction = toward.normalized() if toward.length() > 0.01 else Vector2.ZERO
	color = tint
	_band = band
	_notch_scale = notch
	_peak = clampf(strength * minf(flash_scale, FlashGuard.info(1.0)), 0.0, 1.0)
	_life = maxf(0.05, seconds)
	_left = _life
	alpha = _peak
	_notch_left = NOTCH_S * _notch_scale if direction != Vector2.ZERO else 0.0
	set_process(true)
	queue_redraw()


# Any other moment at the edge: a thin cream rim. It never covers a hurt that is still showing.
func accent(strength: float, seconds: float, band := ACCENT_BAND) -> void:
	var next_peak := clampf(strength * minf(flash_scale, FlashGuard.info(1.0)), 0.0, 1.0)
	if next_peak <= 0.001:
		return
	if _left > 0.0 and _notch_left > 0.0 and _peak >= next_peak:
		return
	direction = Vector2.ZERO
	color = ACCENT
	_band = clampf(band, 0.04, BAND)
	_peak = next_peak
	_life = maxf(0.05, seconds)
	_left = _life
	alpha = _peak
	_notch_left = 0.0
	set_process(true)
	queue_redraw()


func band_fraction() -> float:
	return _band


func center_clear_rect() -> Rect2:
	var band := minf(size.x, size.y) * _band
	return Rect2(Vector2(band, band), Vector2(maxf(0.0, size.x - band * 2.0), maxf(0.0, size.y - band * 2.0)))


func notch_shown() -> bool:
	return _notch_left > 0.0


func weight(edge: Vector2) -> float:
	if direction == Vector2.ZERO:
		return 1.0
	return maxf(SIDE_FLOOR, direction.dot(edge))


func _process(delta: float) -> void:
	if _left <= 0.0 and _notch_left <= 0.0:
		set_process(false)
		return
	_left = maxf(0.0, _left - delta)
	_notch_left = maxf(0.0, _notch_left - delta)
	alpha = _peak * ease(_left / _life, 0.6) if _life > 0.0 else 0.0
	queue_redraw()
	if _left <= 0.0 and _notch_left <= 0.0:
		set_process(false)


static func notch_points(toward: Vector2, view: Vector2, size_scale := 1.0) -> PackedVector2Array:
	var dir := toward.normalized()
	var half := view * 0.5 - Vector2.ONE * NOTCH_INSET
	var to_side := half.x / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var to_top := half.y / absf(dir.y) if absf(dir.y) > 0.001 else INF
	var tip := view * 0.5 + dir * minf(to_side, to_top)
	var keep := NOTCH_INSET + NOTCH_WIDE * size_scale * 0.5
	var out := Vector2(signf(dir.x), 0.0)
	if to_side <= to_top:
		tip.y = clampf(tip.y, keep, view.y - keep)
	else:
		tip.x = clampf(tip.x, keep, view.x - keep)
		out = Vector2(0.0, signf(dir.y))
	var base := tip - out * NOTCH_DEEP * size_scale
	var side := Vector2(-out.y, out.x) * NOTCH_WIDE * size_scale * 0.5
	return PackedVector2Array([tip, base + side, base - side])


# Slide the wedge inward until it leaves every rectangle alone.
static func step_clear(wedge: PackedVector2Array, keep: Array) -> PackedVector2Array:
	var inward := ((wedge[1] + wedge[2]) * 0.5 - wedge[0]).normalized()
	var out := wedge.duplicate()
	for turn in keep.size():
		var moved := false
		for rect: Rect2 in keep:
			var box := Rect2(out[0], Vector2.ZERO).expand(out[1]).expand(out[2])
			if not rect.has_area() or not box.intersects(rect.grow(NOTCH_INSET)):
				continue
			var free := rect.grow(NOTCH_INSET + 1.0)
			var shift := maxf(maxf((free.end.x - box.position.x) * inward.x, (free.position.x - box.end.x) * inward.x),
				maxf((free.end.y - box.position.y) * inward.y, (free.position.y - box.end.y) * inward.y))
			for i in out.size():
				out[i] += inward * shift
			moved = true
		if not moved:
			break
	return out


func _draw() -> void:
	if alpha > 0.001:
		_draw_bands()
	if _notch_left > 0.0:
		var wedge := notch_points(direction, size, _notch_scale)
		if keep_off.is_valid():
			wedge = step_clear(wedge, keep_off.call())
		draw_colored_polygon(wedge, UiTokens.INK)
		wedge.append(wedge[0])
		draw_polyline(wedge, Color(color, 1.0), UiTokens.FOCUS_EDGE, true)


func _draw_bands() -> void:
	var w := size.x
	var h := size.y
	var band := minf(w, h) * _band
	var clear := Color(color, 0.0)
	var edges := [
		[Vector2.LEFT, [Vector2(0, 0), Vector2(band, 0), Vector2(band, h), Vector2(0, h)], [1, 0, 0, 1]],
		[Vector2.RIGHT, [Vector2(w - band, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - band, h)], [0, 1, 1, 0]],
		[Vector2.UP, [Vector2(0, 0), Vector2(w, 0), Vector2(w, band), Vector2(0, band)], [1, 1, 0, 0]],
		[Vector2.DOWN, [Vector2(0, h - band), Vector2(w, h - band), Vector2(w, h), Vector2(0, h)], [0, 0, 1, 1]],
	]
	for edge in edges:
		var a := alpha * weight(edge[0])
		var colors := PackedColorArray()
		for outer in edge[2]:
			colors.append(Color(color, a) if outer == 1 else clear)
		draw_polygon(PackedVector2Array(edge[1]), colors)
