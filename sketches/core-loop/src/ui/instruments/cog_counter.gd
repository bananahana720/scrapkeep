extends Control

# Money: a counter with number wheels that rises from behind the pipe when the amount changes, rolls to it and sinks
# back. A gear turns with it, a tooth for every cog.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const SIZE := Vector2(120.0, 46.0)
const STAY_S := 3.0
const SINK_S := 0.35
const RISE := 40.0
# The slot and the round window, as shares of the case: the bake says where they are (counter in parts.py).
const SLOT := Rect2(0.342, 0.19, 0.623, 0.62)
const EYE_AT := Vector2(0.169, 0.5)
const GEAR := 0.60
const WHEELS := 3
const FIGURE := 24
# The wheels are home after about half a second, however far they have to go.
const ROLL := 9.0

var amount := 0
var _shown := 0.0
var _left := 0.0
var _up := Needle.new(3.0, 0.62)
var _case := Control.new()
var _wheels := Control.new()
var _figures := ToolFace.Layer.new(_draw_wheels)
var _gear := ToolFace.Layer.new(_draw_gear)
var _front := ToolFace.Layer.new(_draw_front)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE
	modulate.a = 0.0
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for part: Control in [_case, _wheels]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wheels.position = SLOT.position * SIZE
	_wheels.size = SLOT.size * SIZE
	_wheels.clip_contents = true
	_wheels.add_child(_figures)
	_gear.position = EYE_AT * SIZE
	add_child(_case)
	# The baked case has its floor in the windows, so gear and wheels lie on it.
	for part: CanvasItem in [_front, _gear, _wheels]:
		_case.add_child(part)


func set_amount(value: int) -> void:
	if value != amount:
		amount = value
		wake()


func wake() -> void:
	_left = STAY_S
	if UiTokens.reduced_motion:
		_shown = amount
		_up.jump(1.0)
	_redraw()


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(0.0, _left - delta)
	if UiTokens.reduced_motion:
		_up.jump(1.0)
	else:
		_up.step(1.0 if _left > SINK_S else 0.0, delta)
	_case.position.y = RISE * (1.0 - _up.at)
	modulate.a = clampf(minf(_up.at * 2.0, _left / SINK_S * 2.0), 0.0, 1.0)
	if _shown != amount:
		_shown = rolled(_shown, amount, delta)
		_redraw()


# Where the wheels stand a moment later.
static func rolled(from: float, to: float, delta: float) -> float:
	var next := to + (from - to) * exp(-ROLL * delta)
	return to if absf(next - to) < 0.03 else next


# How far wheel `place` (0 for the ones) has turned: its figure, and the share of the way to the next. A wheel is
# only taken along by the last figure of the one beside it.
static func turned(value: float, place: int) -> Vector2:
	var unit := pow(10.0, place)
	var whole := floorf(value / unit)
	var share := value / unit - whole
	return Vector2(fmod(whole, 10.0), maxf(0.0, (share - 1.0 + 1.0 / unit) * unit))


func drawn_marks() -> bool:
	return _left > 0.0


func drawn_words() -> PackedStringArray:
	return PackedStringArray([str(amount)]) if _left > 0.0 else PackedStringArray()


func word_colors() -> Array[Color]:
	return [Palette.LEDGER_CREAM]


func _redraw() -> void:
	_figures.queue_redraw()
	_front.queue_redraw()
	_gear.queue_redraw()
	_gear.rotation = _shown * TAU / 10.0


static func light() -> Color:
	return Kit.tint().lerp(Color.WHITE, 0.45)


func _draw_wheels(on: CanvasItem) -> void:
	draw_wheels(on, _wheels.size, _shown, maxi(WHEELS, str(maxi(amount, ceili(_shown))).length()), FIGURE)


# `count` number wheels side by side in `room`, turned to `value`.
static func draw_wheels(on: CanvasItem, room: Vector2, value: float, count: int, figure_size: int) -> void:
	var wide := room.x / count
	var font := UiFonts.mono()
	var fs := mini(figure_size, int(wide * 1.45))
	var base := room.y * 0.5 + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	var ink := Palette.LEDGER_CREAM * light()
	for i in count:
		var place := count - 1 - i
		var turn := turned(value, place)
		var left := i * wide
		for step in 2:
			var figure := int(turn.x + step) % 10
			# A wheel that has not begun to count is blank.
			if place > 0 and value + 1.0 < pow(10.0, place) or place > 0 and step == 0 and value < pow(10.0, place):
				continue
			var text := str(figure)
			on.draw_string(font, Vector2(left + (wide - UiFonts.width(text, fs, true)) * 0.5, base + (step - turn.y) * room.y), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		if i > 0:
			on.draw_line(Vector2(left, 0.0), Vector2(left, room.y), Color(0.0, 0.0, 0.0, 0.9), 2.0)
	# The wheels are round: they turn away from the light above and below.
	for edge: float in [0.0, room.y]:
		var to := lerpf(edge, room.y * 0.5, 0.55)
		var dark := Color(0.0, 0.0, 0.0, 0.85)
		var clear := Color(0.0, 0.0, 0.0, 0.0)
		on.draw_polygon(PackedVector2Array([Vector2(0.0, edge), Vector2(room.x, edge), Vector2(room.x, to), Vector2(0.0, to)]),
			PackedColorArray([dark, dark, clear, clear]))


func _draw_gear(on: CanvasItem) -> void:
	var side := GEAR * SIZE.y
	on.draw_texture_rect(Kit.flat("counter_gear"), Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side), false, light())


func _draw_front(on: CanvasItem) -> void:
	on.draw_texture_rect(Kit.flat("counter"), Rect2(Vector2.ZERO, SIZE), false, light())
