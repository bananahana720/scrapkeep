extends Control

const Icons := preload("res://src/ui/icons.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const ScrapFrame := preload("res://src/ui/scrap_frame.gd")
const Worlds := preload("res://src/core/worlds.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")


const ICON := 44.0
const FONT := UiTokens.HEADING
const LINE_FONT := UiTokens.BODY
const LINE_GAP := 8.0
const GAP := 14.0
const FADE_IN := 0.25
const HOLD := 1.4
const FADE_OUT := 0.4
const BONE := Color("f3ecdc")
const LIGHTEN := 0.5
const TEXT_OUTLINE := 10
const MIN_CONTRAST := 7.0
const MEMO_PAD := Vector2(UiTokens.GAP_L, UiTokens.GAP_S)
const SEAM_ROOM := float(UiTokens.GAP_S)
const SEPARATOR := "  /  "
const SERIAL := 47

var icon_id := ""
var title := ""
var world := ""
var line := ""
var color := Color.WHITE
var _part: Texture2D
var _tween: Tween
var _waiting := false
var _memo_box: StyleBox = ScrapFrame.hand_plate(UiTokens.Hand.KEEPER, SERIAL)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	modulate.a = 0.0


static func voices(card_line: String) -> Dictionary:
	var crew := PackedStringArray()
	var memo := PackedStringArray()
	for part in card_line.split(SEPARATOR, false):
		var cursed: bool = part == StageModifier.CURSE.line or part.begins_with(String(StageModifier.CURSE.word) + ":")
		if cursed:
			crew.append(part)
		else:
			memo.append(part)
	return {"crew": SEPARATOR.join(crew), "memo": SEPARATOR.join(memo)}


func memo_text() -> String:
	return String(voices(line)["memo"])


func memo_box() -> StyleBox:
	return _memo_box


func memo_size() -> Vector2:
	var memo := memo_text()
	if memo.is_empty():
		return Vector2.ZERO
	var font := UiFonts.face(UiTokens.Hand.KEEPER)
	return Vector2(font.get_string_size(memo, HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_FONT).x, font.get_height(LINE_FONT)) \
		+ MEMO_PAD * 2.0 + Vector2(0.0, SEAM_ROOM)


static func word_colour(tint: Color) -> Color:
	return Color(tint.lerp(BONE, LIGHTEN), 1.0)


func heading() -> PackedStringArray:
	if title.is_empty():
		return PackedStringArray()
	return PackedStringArray([title]) if world.is_empty() else PackedStringArray([world, title])


func _world_width() -> float:
	return 0.0 if world.is_empty() else UiDraw.width(world, LINE_FONT) + GAP * 2.0


func extent() -> Vector2:
	var w := 0.0 if title.is_empty() else ICON + GAP + _world_width() + UiDraw.width(title, FONT)
	if line.is_empty():
		return Vector2(w, ICON + 8.0)
	var crew := String(voices(line)["crew"])
	var h := 0.0 if title.is_empty() else ICON + 8.0
	if not crew.is_empty():
		w = maxf(w, UiDraw.width(crew, LINE_FONT))
		h += LINE_GAP + LINE_FONT
	var memo := memo_size()
	if memo != Vector2.ZERO:
		w = maxf(w, memo.x)
		h += LINE_GAP + memo.y
	return Vector2(w, h)


func showing() -> bool:
	return visible and not _waiting


# A bigger card has the screen: keep the whole card and its time for after it.
func wait(on: bool) -> void:
	if on == _waiting:
		return
	_waiting = on
	self_modulate.a = 0.0 if on else 1.0
	if _tween != null and _tween.is_valid():
		if on:
			_tween.pause()
		else:
			_tween.play()
	queue_redraw()


# The full discovery waits for Drive and the crew. Stamp the existing
# stage badge now without putting another line beside the ball.
func stamp_part(mark: Texture2D) -> void:
	_part = mark
	queue_redraw()


func starter_mark() -> Texture2D:
	return _part if visible else null


func show_stage(table, stage: int, tint: Color, subline: String) -> void:
	var region: int = table.world_of(stage)
	var entering: bool = stage == table.first_of(region) and table.worlds().size() > 1
	show_card("obj_beacon", table.of(stage).name, tint, subline, Worlds.row(region).name if entering else "")


func show_card(icon: String, text: String, tint: Color, subline := "", world_name := "") -> void:
	# The card before is over; its time is not to go on.
	if _tween != null:
		_tween.kill()
	wait(false)
	_part = null
	icon_id = icon
	title = text
	world = world_name
	line = subline
	color = tint
	custom_minimum_size = extent()
	visible = true
	_tween = create_tween().set_trans(UiTokens.hand(UiTokens.Hand.KEEPER).trans)
	_tween.tween_property(self, "modulate:a", 1.0, FADE_IN * (1.0 - modulate.a))
	_tween.tween_interval(HOLD)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT)
	# A tween that has ended counts as valid for one more frame, and play() refuses it.
	_tween.tween_callback(func():
		visible = false
		_tween = null)
	queue_redraw()


# The line that belongs to a stage, by itself and without the name.
func show_line(tint: Color, subline: String) -> void:
	show_card("", "", tint, subline)


func extend() -> void:
	if visible:
		show_card(icon_id, title, color, line, world)


func drawn_words() -> PackedStringArray:
	if not showing():
		return PackedStringArray()
	var words := heading()
	if not line.is_empty():
		words.append(line)
	return words


func word_colors() -> Array[Color]:
	if not showing():
		return []
	var out: Array[Color] = [word_colour(color)]
	if memo_text() != "":
		var ink: Color = UiTokens.HANDS[UiTokens.Hand.KEEPER].ink
		if not out.any(func(c: Color): return c.is_equal_approx(ink)):
			out.append(ink)
	return out


func _draw() -> void:
	var y := 0.0 if title.is_empty() else _draw_name() + LINE_GAP
	if line.is_empty():
		return
	var crew := String(voices(line)["crew"])
	if not crew.is_empty():
		var cw := UiDraw.width(crew, LINE_FONT)
		var cp := Rect2(Vector2((size.x - cw) * 0.5 - float(UiTokens.GAP_M), y - 2.0), Vector2(cw + float(UiTokens.GAP_M) * 2.0, LINE_FONT + 6.0))
		UiDraw.pill(self, cp, UiTokens.hand_fill(UiTokens.Hand.ROGUE), UiTokens.hand_edge(UiTokens.Hand.ROGUE))
		_words((size.x - cw) * 0.5, y + LINE_FONT * 0.5, crew, LINE_FONT)
		y += LINE_FONT + LINE_GAP + 4.0
	var memo := memo_size()
	if memo == Vector2.ZERO:
		return
	var plate := Rect2(Vector2((size.x - memo.x) * 0.5, y), memo)
	draw_style_box(_memo_box, plate)
	var font := UiFonts.face(UiTokens.Hand.KEEPER)
	draw_string(font, plate.position + Vector2(MEMO_PAD.x, MEMO_PAD.y + font.get_ascent(LINE_FONT)), memo_text(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_FONT, UiTokens.HANDS[UiTokens.Hand.KEEPER].ink)


# The plate with the name. Gives back where it ends.
func _draw_name() -> float:
	var prefix := _world_width()
	var w := ICON + GAP + prefix + UiDraw.width(title, FONT)
	var x := (size.x - w) * 0.5
	var mid := (ICON + 8.0) * 0.5 if not line.is_empty() else size.y * 0.5
	var banner := Rect2(Vector2(x - float(UiTokens.GAP_XL), mid - ICON * 0.5 - float(UiTokens.GAP_M)),
		Vector2(w + float(UiTokens.GAP_XL) * 2.0, ICON + float(UiTokens.GAP_M) * 2.0))
	UiDraw.hand_plate(self, banner, UiTokens.Hand.FLEET)
	var socket := Rect2(Vector2(x, mid - ICON * 0.5), Vector2(ICON, ICON))
	if _part == null:
		UiDraw.icon(self, Icons.texture(icon_id), socket, Icons.tint(icon_id, color))
	else:
		UiDraw.pill(self, socket.grow(2.0), UiDraw.OUTLINE, BONE)
		draw_texture_rect(_part, socket, false)
		var pin := socket.end - Vector2(3, 3)
		draw_circle(pin, 11.0, UiDraw.OUTLINE)
		draw_circle(pin, 9.0, Color("b3ffcf"))
		draw_polyline(PackedVector2Array([pin + Vector2(-5, 0), pin + Vector2(-1, 4), pin + Vector2(6, -4)]), UiDraw.OUTLINE, 3.0, true)
	x += ICON + GAP
	if not world.is_empty():
		_words(x, mid, world, LINE_FONT)
		var divider := Vector2(x + prefix - GAP, mid)
		draw_line(divider + Vector2.UP * GAP, divider + Vector2.DOWN * GAP, word_colour(color), 2.0)
	_words(x + prefix, mid - 1.0, title, FONT)
	return banner.end.y


func _words(x: float, y: float, value: String, font_size: int) -> void:
	var font := UiFonts.bold()
	var at := Vector2(x, y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, TEXT_OUTLINE, UiDraw.OUTLINE)
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, word_colour(color))
