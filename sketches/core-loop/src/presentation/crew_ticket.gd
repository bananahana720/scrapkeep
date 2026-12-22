extends Control

const Palette := preload("res://src/core/palette.gd")


const HELMET := preload("res://assets/ui/crew_helmet.svg")
const READ := 2.45
const FOLD := 0.19

var _line: Label
var _width := 0.0
var _badge := 0.0


func _init(line: Label, width: float, side: float) -> void:
	name = "ShiftTicket"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	accessibility_name = "Pump Crew"
	_badge = side
	_width = width
	_line = line
	custom_minimum_size = Vector2.ONE * side
	if line == null:
		return
	add_child(line)
	custom_minimum_size.x = width
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.resized.connect(_fit_line)
	line.custom_minimum_size.x = width - side - 24.0
	line.reset_size()
	_fit_line()


func _fit_line() -> void:
	if _line == null:
		return
	custom_minimum_size.y = maxf(_badge, _line.size.y + 12.0)
	reset_size()
	_line.position = Vector2(_badge + 5.0, (size.y - _line.size.y) * 0.5)


func fold() -> void:
	if _line == null:
		return
	_line.hide()
	_line = null
	custom_minimum_size.x = _badge
	reset_size()
	queue_redraw()


func advance(seconds: float, still: bool) -> void:
	if _line == null or seconds <= READ:
		return
	if still or seconds >= READ + FOLD:
		fold()
		return
	var t := (seconds - READ) / FOLD
	_line.modulate.a = 1.0 - smoothstep(0.0, 0.35, t)
	custom_minimum_size.x = lerpf(_width, _badge, smoothstep(0.35, 1.0, t))
	reset_size()
	queue_redraw()


# The plate goes with its words: it is never drawn without them.
func box_alpha() -> float:
	return _line.modulate.a if _line != null and _line.visible and _line.text.strip_edges() != "" else 0.0


func badge_rect() -> Rect2:
	return Rect2(Vector2(0.0, (size.y - _badge) * 0.5), Vector2.ONE * _badge)


func _draw() -> void:
	var badge := badge_rect()
	var alpha := box_alpha()
	if alpha > 0.0:
		var body := Rect2(Vector2(_badge * 0.5, 0), Vector2(size.x - _badge * 0.5, size.y))
		draw_colored_polygon(PackedVector2Array([body.position, Vector2(size.x - 9, 0), Vector2(size.x, 9),
			body.end - Vector2.DOWN * 9, body.end - Vector2.RIGHT * 9, Vector2(_badge * 0.5, size.y)]), Color("101922e8", 0.91 * alpha))
		draw_line(body.position + Vector2(0, 1), Vector2(body.end.x - 10, 1), Color(Palette.COPPER, alpha), 2.0)
	draw_circle(badge.get_center(), _badge * 0.5, Color("101822"))
	draw_arc(badge.get_center(), _badge * 0.5 - 2.0, 0, TAU, 36, Palette.COPPER, 2.0, true)
	draw_texture_rect(HELMET, badge.grow(-3.0), false)
