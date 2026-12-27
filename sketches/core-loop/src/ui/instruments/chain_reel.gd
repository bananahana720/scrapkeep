extends Control

# How many links the hook chain has, on a number reel as in an old pinball table: it knocks over by one figure for every
# link. When the line lets go two shutters close over the window from its sides, and they meet when the time to hook on again
# is over: the figure is the last thing they cover.
# The round eye beside it lights a quarter for every step the chain has climbed. A slam that cashes the chain in kicks the
# case and lights the whole eye; a dropped chain hangs from one screw.

const Kit := preload("res://src/ui/instruments/instrument_kit.gd")
const Needle := preload("res://src/ui/instruments/needle.gd")
const ToolFace := preload("res://src/ui/instruments/tool_face.gd")
const Palette := preload("res://src/core/palette.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Chain := preload("res://src/combat/chain.gd")

# The case is the money counter's, with a window for one large figure: the middle of its picture is cut short.
const WORD := Kit.PRINT_DARK
const ENAMEL := Color("e8dcc0")
const SIZE := Vector2(116.0, 58.0)
const ENDS := Vector2(124.0, 24.0)
# Where slot and eye lie in that picture, in its own pixels.
const PICTURE := Vector2(333.0, 128.0)
const SLOT := Rect2(117.0, 26.0, 202.0, 76.0)
const EYE := Vector2(56.0, 64.0)
const EYE_R := 31.0
const FIGURE := 36
const STEPS := [2, 4, 6, 8]
const QUARTER_GAP := 0.16
const LINK_R := 4.4
const SLAT := 6.0
const KICK := 9.0

var _count := 0
var _left := 1.0
var _paid := false
var _over := false
# The figure in the window, and how the reel swings into place.
var _turn := Needle.new(8.0, 0.5)
var _knock := Needle.new(6.5, 0.22)
var _case := Control.new()
var _window := Control.new()
var _figures := ToolFace.Layer.new(_draw_figures)
var _shutters: Array[ToolFace.Layer] = [ToolFace.Layer.new(_draw_shutter), ToolFace.Layer.new(_draw_shutter)]
var _eye := ToolFace.Layer.new(_draw_eye)
var _front := ToolFace.Layer.new(_draw_front)
var _drawn := INF


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var k := SIZE.y / PICTURE.y
	_window.position = SLOT.position * k
	_window.size = Vector2(SIZE.x - (PICTURE.x - SLOT.end.x) * k - _window.position.x, SLOT.size.y * k)
	_window.clip_contents = true
	_eye.position = EYE * k
	_case.size = SIZE
	# It hangs from the screws at its left end.
	_case.pivot_offset = Vector2(6.0, 6.0)
	for part: Control in [_case, _window]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_case)
	for part: CanvasItem in [_front, _eye, _window]:
		_case.add_child(part)
	_window.add_child(_figures)
	for shutter in _shutters:
		_window.add_child(shutter)


func reset() -> void:
	_count = 0
	_left = 1.0
	_over = false
	_turn.jump(0.0)
	_knock.jump(0.0)


func step(combo: int, left: float, paid: bool) -> void:
	if combo >= 2:
		if _over or _count < 2:
			_over = false
			_turn.jump(combo - 1.0)
			_repaint()
		if combo != _count:
			_count = combo
			if not UiTokens.reduced_motion:
				_knock.kick(KICK * 0.5)
			_repaint()
		_left = left
	elif _count >= 2 and not _over:
		_over = true
		_paid = paid
		_left = 1.0 if paid else 0.0
		if paid and not UiTokens.reduced_motion:
			_knock.kick(-KICK * 2.0)
		_repaint()


# The highest step reached, 0 to 4.
static func rung(count: int) -> int:
	return STEPS.filter(func(need: int): return count >= need).size()


# What of the window the shutter covers.
func shut() -> float:
	return 1.0 - _left


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _count < 2:
		return
	# The display is told less often than it is drawn, so the shutter runs on by itself between two tellings.
	if _left < 1.0 and not _over:
		_left = maxf(0.0, _left - delta / Chain.GRACE)
	if UiTokens.reduced_motion:
		_turn.jump(_count)
		_knock.jump(0.0)
	else:
		_turn.step(_count, delta)
		_knock.step(0.0, delta)
	_case.position.y = -absf(_knock.at) * 10.0
	_case.rotation = _knock.at * 0.10 + (0.16 if _over and not _paid and not UiTokens.reduced_motion else 0.0)
	var half := _window.size.x * 0.5
	_shutters[0].position.x = -half * _left
	_shutters[1].position.x = half + half * _left
	if absf(_turn.at - _drawn) > 0.004:
		_drawn = _turn.at
		_figures.queue_redraw()


func _repaint() -> void:
	_figures.queue_redraw()
	_eye.queue_redraw()
	_front.queue_redraw()
	for shutter in _shutters:
		shutter.queue_redraw()


static func _light() -> Color:
	return Kit.tint().lerp(Color.WHITE, 0.55)


func _draw_front(on: CanvasItem) -> void:
	Kit.stretched(on, Kit.flat("counter"), Rect2(Vector2.ZERO, SIZE), Rect2(Vector2.ZERO, PICTURE), ENDS, _light())


# A pale reel with dark figures: the money counter has it the other way round.
func _draw_figures(on: CanvasItem) -> void:
	var room := _window.size
	var light := _light()
	on.draw_rect(Rect2(Vector2.ZERO, room), ENAMEL * light)
	var font := UiFonts.bold()
	var base := room.y * 0.5 + (font.get_ascent(FIGURE) - font.get_descent(FIGURE)) * 0.5
	var at := maxf(0.0, _turn.at)
	for figure: int in [floori(at), floori(at) + 1]:
		var text := str(figure)
		var fs := FIGURE if text.length() < 2 else int(FIGURE * 0.86)
		var y := base + (figure - at) * room.y
		on.draw_string(font, Vector2((room.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) * 0.5, y), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Kit.PRINT_DARK)
	# The reel is round: it turns away from the light above and below.
	for edge: float in [0.0, room.y]:
		var to := lerpf(edge, room.y * 0.5, 0.45)
		var dark := Color(0.0, 0.0, 0.0, 0.62)
		var clear := Color(0.0, 0.0, 0.0, 0.0)
		on.draw_polygon(PackedVector2Array([Vector2(0.0, edge), Vector2(room.x, edge), Vector2(room.x, to), Vector2(0.0, to)]),
			PackedColorArray([dark, dark, clear, clear]))


# One of the two: upright steel slats with a cream lip on either side, so that both are one drawing.
func _draw_shutter(on: CanvasItem) -> void:
	var room := Vector2(_window.size.x * 0.5, _window.size.y)
	var light := _light()
	on.draw_rect(Rect2(Vector2.ZERO, room), Kit.STEEL.darkened(0.45) * light)
	var x: float = SLAT
	while x < room.x:
		on.draw_line(Vector2(x, 0.0), Vector2(x, room.y), Kit.PRINT_DARK, 1.5)
		on.draw_line(Vector2(x + 1.5, 0.0), Vector2(x + 1.5, room.y), Kit.STEEL * light, 1.0)
		x += SLAT
	for lip: float in [0.0, room.x - 2.0]:
		on.draw_rect(Rect2(lip, 0.0, 2.0, room.y), Kit.PRINT_CREAM * light)


func _draw_eye(on: CanvasItem) -> void:
	var r := EYE_R * SIZE.y / PICTURE.y
	var lit := 4 if _over and _paid else (0 if _over else rung(_count))
	for i in 4:
		var from := -PI * 0.5 + i * PI * 0.5 + QUARTER_GAP
		on.draw_arc(Vector2.ZERO, r * 0.78, from, from + PI * 0.5 - QUARTER_GAP * 2.0, 10, Kit.PHOSPHOR if i < lit else Kit.PHOSPHOR_COLD, r * 0.34, true)
	# Two links: what is counted here.
	for x: float in [-0.7, 0.7]:
		on.draw_arc(Vector2(x * LINK_R * 0.8, 0.0), LINK_R * 0.8, 0.0, TAU, 16, Kit.PRINT_CREAM * _light(), 1.8, true)
