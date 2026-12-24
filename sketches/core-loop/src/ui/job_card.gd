extends RefCounted

# One reward as a thing from the workshop: a poster on rubbed card ("poster"), or the part itself lying in its
# stores tray with a brass count tag ("tray"). Three things in this order: what it is, what it does with the
# number large, which key takes it. The tree card, the start picks and the shop's offers all come through here.

const Makers := preload("res://src/ui/makers.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const TILT := 0.021
const MARGIN := 28.0

# {"id", "name", "rows": [[number, words] | [words] | [press, number, words]], "key", "print", "mark", "sign"}


static func pose(size: Vector2, side: float, lift: float) -> Transform2D:
	var still := UiTokens.reduced_motion
	var s := lerpf(0.965, 1.02, lift)
	var turn := 0.0 if still else TILT * side * (1.0 - lift)
	var pivot := size * 0.5
	return Transform2D(turn, Vector2.ONE * s, 0.0, pivot + Vector2(0.0, 0.0 if still else -6.0 * lift)) * Transform2D(0.0, -pivot)


static func draw(canvas: Control, size: Vector2, job: Dictionary, side: float, lift: float, taken := 0.0) -> void:
	var base := pose(size, side, lift)
	canvas.draw_set_transform_matrix(base)
	var light := lerpf(0.74, 1.04, lift)
	var tone := Color(light, light, light)
	var body := Rect2(Vector2.ZERO, size)
	var tray := Makers.cards == "tray"
	Makers.draw(canvas, "ledger" if tray else "poster", body, tone)
	if lift > 0.0:
		Makers.draw_focus(canvas, body, 9.0, lift)
	var ink := Color(Makers.FLAP_INK.r * light, Makers.FLAP_INK.g * light, Makers.FLAP_INK.b * light) if tray else Makers.PRINT
	var small := size.y < 440.0
	var room := size.x - MARGIN * 2.0
	var words := Makers.poster_face()
	var foot := size.y - (30.0 if small else 36.0)
	var rows: Array = job.rows
	var lines_h := (62.0 if small else 92.0) + maxf(0.0, rows.size() - 1) * 36.0
	var effect_top := foot - 26.0 - lines_h
	var name_box := Rect2(MARGIN + 14.0, 22.0, room - 28.0, 46.0 if small else 58.0)
	var picture := Rect2(MARGIN, name_box.end.y + 4.0, room, effect_top - name_box.end.y - 10.0)
	if tray:
		picture = Rect2(MARGIN, 30.0, room, effect_top - name_box.size.y - 42.0)
		name_box.position.y = picture.end.y + 8.0
		Makers.draw(canvas, "well", picture, tone)
	_picture(canvas, picture, job, tray, tone)
	var name_px := Makers.fit(words, job.name, name_box.size.x, 32 if small else Makers.NAME)
	var at := Vector2(name_box.position.x, Makers.baseline(words, name_px, name_box.get_center().y))
	if tray:
		Makers.paint_words(canvas, words, at, job.name, name_px, ink, HORIZONTAL_ALIGNMENT_CENTER, name_box.size.x)
	else:
		Makers.print_words(canvas, words, at, job.name, name_px, ink, HORIZONTAL_ALIGNMENT_CENTER, name_box.size.x)
	for i in rows.size():
		if i == 0:
			_effect(canvas, Rect2(MARGIN, effect_top, room, lines_h - (rows.size() - 1) * 36.0), rows[0], tray, ink, tone)
		else:
			_more(canvas, Rect2(MARGIN, foot - 26.0 - 36.0 * (rows.size() - i), room, 34.0), rows[i], tray, ink)
	if job.get("sign") != null:
		canvas.draw_texture_rect(job.sign, Rect2(picture.end.x - 52.0, picture.position.y + 8.0, 42.0, 42.0), false, ink)
	Keycap.draw(canvas, Vector2(size.x * 0.5, foot), job.key, Color("241a14") if lift > 0.5 else Makers.FLAP_INK, 34.0,
		Makers.FOCUS if lift > 0.5 else Color("2a211b"), Color("8d7a5c"))
	if taken > 0.0:
		_tick(canvas, Vector2(size.x - 78.0, size.y - 86.0), taken)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _picture(canvas: CanvasItem, room: Rect2, job: Dictionary, tray: bool, tone: Color) -> void:
	var real := Makers.part(job.id)
	if real == null:
		if tray:
			Makers.draw(canvas, "note", room.grow(-9.0), tone)
		return
	var side := minf(room.size.x, room.size.y) * 1.16
	var box := Rect2(room.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	var fall := Vector2(-7.0, 9.0) if not tray else Vector2(-11.0, 15.0)
	canvas.draw_texture_rect(real, Rect2(box.position + fall, box.size), false, Color(0.05, 0.02, 0.0, 0.42))
	canvas.draw_texture_rect(real, Rect2(box.position + fall * 0.4, box.size), false, Color(0.05, 0.02, 0.0, 0.45))
	canvas.draw_texture_rect(real, box, false, tone)


# The number stands as large as wood type goes, its words right behind it.
static func _effect(canvas: CanvasItem, box: Rect2, row: Array, tray: bool, ink: Color, tone: Color) -> void:
	var number: String = row[row.size() - 2] if row.size() >= 2 else ""
	var words: String = row[-1]
	var press: String = row[0] if row.size() == 3 else ""
	var figures := Makers.poster_face()
	var text := UiFonts.bold()
	var middle := box.get_center().y
	if number == "":
		var set_words := Makers.set_lines(text, words, box.size.x - 20.0, 34)
		_block(canvas, text, set_words, Vector2(box.position.x, middle), box.size.x, HORIZONTAL_ALIGNMENT_CENTER, ink)
		return
	var px := Makers.fit(figures, number, box.size.x * 0.46, mini(Makers.NUMBER, int(box.size.y * 0.95)))
	var wide := figures.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var left := maxf(wide, 70.0)
	if tray:
		left += 34.0
	var set_words := Makers.set_lines(text, words if press == "" else "%s  %s" % [press, words], box.size.x - left - 22.0, 30)
	var widest := 0.0
	for line: String in set_words.lines:
		widest = maxf(widest, text.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, set_words.px).x)
	var x := box.get_center().x - (left + 16.0 + widest) * 0.5
	if tray:
		Makers.draw(canvas, "tag", Rect2(x, box.position.y + 4.0, left, box.size.y - 8.0), tone)
		Makers.print_words(canvas, figures, Vector2(x, Makers.baseline(figures, px, middle)), number, px, Makers.PRINT, HORIZONTAL_ALIGNMENT_CENTER, left)
	else:
		Makers.print_words(canvas, figures, Vector2(x, Makers.baseline(figures, px, middle)), number, px, Makers.PRINT_RED, HORIZONTAL_ALIGNMENT_CENTER, left)
	_block(canvas, text, set_words, Vector2(x + left + 16.0, middle), -1.0, HORIZONTAL_ALIGNMENT_LEFT, ink)


static func _more(canvas: CanvasItem, box: Rect2, row: Array, tray: bool, ink: Color) -> void:
	canvas.draw_line(box.position + Vector2(20.0, 0.0), Vector2(box.end.x - 20.0, box.position.y), Color(ink, 0.35), 1.5)
	var text := UiFonts.bold()
	var line := " ".join(row)
	var px := Makers.fit(text, line, box.size.x - 20.0, Makers.WORDS)
	var at := Vector2(box.position.x, Makers.baseline(text, px, box.get_center().y))
	if tray:
		Makers.paint_words(canvas, text, at, line, px, ink, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
	else:
		Makers.print_words(canvas, text, at, line, px, ink, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)


static func _block(canvas: CanvasItem, font: Font, words: Dictionary, at: Vector2, width: float, align: HorizontalAlignment, ink: Color) -> void:
	var px: int = words.px
	var pitch := px * 1.06
	for i: int in words.lines.size():
		var y: float = at.y + (i - (words.lines.size() - 1) * 0.5) * pitch
		canvas.draw_string(font, Vector2(at.x, Makers.baseline(font, px, y)), words.lines[i], align, width, px, ink)


static func _tick(canvas: CanvasItem, at: Vector2, amount: float) -> void:
	var r := lerpf(52.0, 40.0, amount)
	var red := Color(Makers.STAMP, clampf(amount * 2.0, 0.0, 0.9))
	canvas.draw_arc(at, r, 0.0, TAU, 40, red, 5.0, true)
	canvas.draw_polyline(PackedVector2Array([at + Vector2(-17, 1), at + Vector2(-5, 14), at + Vector2(19, -14)]), red, 9.0, true)


# A part nobody has photographed yet is printed: its old picture in one ink, so no colour of another game is left.
static func print_picture(host: Control, size: Vector2, job: Dictionary) -> TextureRect:
	if Makers.part(job.id) != null or job.get("print") == null:
		return null
	var small := size.y < 440.0
	var rect := TextureRect.new()
	rect.texture = job.print
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := 34.0 if Makers.cards == "tray" else (74.0 if small else 86.0)
	var rows: Array = job.rows
	var bottom := (128.0 if small else 162.0) + maxf(0.0, rows.size() - 1) * 36.0 + (56.0 if Makers.cards == "tray" else 0.0)
	rect.position = Vector2(MARGIN + 8.0, top)
	rect.size = Vector2(size.x - MARGIN * 2.0 - 16.0, size.y - top - bottom)
	rect.material = Makers.ink(0.14, Makers.PRINT, rect.size)
	host.add_child(rect)
	return rect
