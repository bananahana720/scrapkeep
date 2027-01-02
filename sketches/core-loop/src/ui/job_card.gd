extends RefCounted

# One reward as a poster the workshop printed: black, and one spot ink that tells the part's family, always with
# the family's own shape. Its picture is a coloured sheet pasted on. It hangs from two clips on a line.
# What it is, what it does with the number large, which key takes it.

const Makers := preload("res://src/ui/makers.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const MARGIN := 28.0
const TILT := 0.016
const CLIP := Vector2(44.0, 46.0)
# Where the clips sit from the poster's sides.
const CLIP_IN := 74.0
const FALL := 620.0
# How far the key stands above the lower edge.
const KEY_UP := 38.0
# A held upgrade that this one ends, and the size of its name.
const ENDED := Vector2(150.0, 118.0)
const ENDED_WORDS := 21
const PRESS_W := 132.0
const GAP := 14.0

# A job is {"id", "name", "family", "rows": [[number, words] | [words] | [press, number, words]], "key", "picture", "sign"}


# Hung by its top edge. `hang` is what the line does: how far up it still is, and how it swings.
static func pose(size: Vector2, side: float, lift: float, hang := Vector3.ZERO) -> Transform2D:
	var still := UiTokens.reduced_motion
	var s := lerpf(1.0, 1.035, lift)
	var turn := 0.0 if still else TILT * side * (1.0 - lift) + hang.z
	var nail := Vector2(size.x * 0.5, -10.0)
	return Transform2D(turn, Vector2.ONE * s, 0.0, nail + Vector2(hang.x, hang.y)) * Transform2D(0.0, -nail)


static func draw(canvas: Control, size: Vector2, job: Dictionary, base: Transform2D, lift: float) -> void:
	canvas.draw_set_transform_matrix(base)
	var light := lerpf(0.90, 1.06, lift)
	var tone := Color(light, light, light)
	var body := Rect2(Vector2.ZERO, size)
	var family: Dictionary = Makers.family(job.get("family", ""))
	Makers.draw(canvas, "poster", body, tone)
	if lift > 0.0:
		Makers.draw_focus(canvas, body, 9.0, lift)
	var spot: Color = family.ink
	var kind: String = family.shape
	var name_box := Rect2(MARGIN + 8.0, 18.0, size.x - MARGIN * 2.0 - 16.0, 54.0)
	var y := name_box.end.y + 1.0
	# The spot ink runs once along the foot of the name, broken by the family's shape.
	var mid := size.x * 0.5
	for way: float in [-1.0, 1.0]:
		canvas.draw_line(Vector2(mid + way * 20.0, y), Vector2(mid + way * (size.x * 0.5 - MARGIN), y), spot, 4.0)
	canvas.draw_colored_polygon(shape(kind, Vector2(mid, y), 10.0), spot)
	var title: String = job.name
	var words := Makers.poster_face()
	var name_px := Makers.fit(words, title, name_box.size.x, Makers.NAME)
	Makers.print_words(canvas, words, Vector2(name_box.position.x, Makers.baseline(words, name_px, name_box.get_center().y)), title,
		name_px, Makers.PRINT, HORIZONTAL_ALIGNMENT_CENTER, name_box.size.x)
	_picture(canvas, picture_rect(size), job, light)
	_rows(canvas, Rect2(MARGIN, picture_rect(size).end.y + 6.0, size.x - MARGIN * 2.0, 0.0).expand(Vector2(MARGIN, size.y - KEY_UP - 26.0)), job.rows, spot)
	var key := Vector2(size.x * 0.5, size.y - KEY_UP)
	@warning_ignore("return_value_discarded")
	Keycap.draw(canvas, key, job.key, Makers.PRINT if lift > 0.5 else Makers.FLAP_INK, 34.0,
		Makers.FOCUS if lift > 0.5 else Color("2a211b"), Color("8d7a5c"))
	if lift > 0.0:
		pencil_ring(canvas, key, Vector2(46.0, 27.0), lift, Makers.PENCIL)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


# The coloured sheet pasted on the poster, a little faded, and the tool it changes in its corner.
static func _picture(canvas: Control, box: Rect2, job: Dictionary, light: float) -> void:
	var sheet: Texture2D = job.picture
	canvas.draw_rect(Rect2(box.position + Vector2(2.0, 3.0), box.size).grow(4.0), Color(0.05, 0.02, 0.0, 0.35))
	canvas.draw_rect(box.grow(4.0), Makers.FLAP_INK * Color(light, light, light))
	canvas.draw_texture_rect(sheet, box, false, Color(1.0, 0.965, 0.90) * Color(light, light, light))
	if job.get("sign") != null:
		var tool_sign: Texture2D = job.sign
		var seat := Rect2(box.position + Vector2(10.0, box.size.y - 62.0), Vector2.ONE * 52.0)
		canvas.draw_rect(seat, Makers.FLAP_INK)
		canvas.draw_rect(seat, Makers.PRINT, false, 3.0)
		canvas.draw_texture_rect(tool_sign, seat.grow(-7.0), false, Makers.PRINT)
	var ended: Array = job.get("ended", [])
	# More than two lie over one another, clear of the tool sign.
	var step := minf(ENDED.x + 10.0, (box.size.x - ENDED.x - 82.0) / maxf(1.0, ended.size() - 1.0))
	for i in ended.size():
		_ended(canvas, Rect2(box.end - ENDED - Vector2(10.0 + step * (ended.size() - 1 - i), 10.0), ENDED), ended[i])


# A poster the pilot already holds, struck out: what this one puts an end to.
static func _ended(canvas: Control, box: Rect2, gone: Dictionary) -> void:
	canvas.draw_rect(Rect2(box.position + Vector2(2.0, 3.0), box.size), Color(0.05, 0.02, 0.0, 0.45))
	canvas.draw_rect(box, Makers.FLAP_INK)
	canvas.draw_rect(box, Makers.PRINT, false, 3.0)
	var sheet := Rect2(box.position + Vector2(6.0, 30.0), box.size - Vector2(12.0, 36.0))
	var picture: Texture2D = gone.picture
	if picture != null:
		canvas.draw_texture_rect(picture, sheet, false, Color(0.62, 0.58, 0.54))
	var words := UiFonts.bold()
	var title: String = gone.name
	var px := Makers.fit(words, title, box.size.x - 12.0, ENDED_WORDS)
	Makers.print_words(canvas, words, Vector2(box.position.x, Makers.baseline(words, px, box.position.y + 16.0)), title, px,
		Makers.PRINT, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
	for way: float in [-1.0, 1.0]:
		var reach := Vector2(sheet.size.x * 0.5 - 8.0, (sheet.size.y * 0.5 - 6.0) * way)
		canvas.draw_line(sheet.get_center() - reach, sheet.get_center() + reach, Makers.PRINT, 14.0, true)
		canvas.draw_line(sheet.get_center() - reach, sheet.get_center() + reach, Makers.FLAP_INK, 7.0, true)


static func draw_clips(canvas: Control, size: Vector2, base: Transform2D) -> void:
	canvas.draw_set_transform_matrix(base)
	for x: float in [CLIP_IN, size.x - CLIP_IN]:
		Makers.draw(canvas, "clip", Rect2(Vector2(x - CLIP.x * 0.5, -CLIP.y * 0.62), CLIP))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


# What stays in the clips when a poster is torn off.
static func draw_scraps(canvas: Control, size: Vector2, base: Transform2D) -> void:
	canvas.draw_set_transform_matrix(base)
	for i in 2:
		var x := CLIP_IN if i == 0 else size.x - CLIP_IN
		var scrap := PackedVector2Array([Vector2(x - 30, 0), Vector2(x + 28, 0), Vector2(x + 21, 13), Vector2(x + 12, 9), Vector2(x + 4, 24), Vector2(x - 7, 15), Vector2(x - 15, 21), Vector2(x - 24, 8)])
		canvas.draw_colored_polygon(scrap, Color("cbb288"))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func picture_rect(size: Vector2) -> Rect2:
	var wide := size.x - MARGIN * 2.0
	return Rect2(MARGIN, 90.0, wide, wide * KitArt.PICTURE.size.y / KitArt.PICTURE.size.x)


# Every line has the same three places: when it happens, how many, and what.
static func _rows(canvas: Control, box: Rect2, rows: Array, spot: Color) -> void:
	var pitch := box.size.y / rows.size()
	for i in rows.size():
		var y := box.position.y + pitch * (i + 0.5)
		if i > 0:
			canvas.draw_line(Vector2(box.position.x + 12.0, y - pitch * 0.5), Vector2(box.end.x - 12.0, y - pitch * 0.5), Color(Makers.PRINT, 0.35), 1.5)
		var row: Array = rows[i]
		_row(canvas, box, y, minf(pitch - 6.0, 52.0), row, spot)


static func _row(canvas: Control, box: Rect2, y: float, high: float, row: Array, spot: Color) -> void:
	var words: String = row[-1]
	var number: String = row[-2] if row.size() > 1 else ""
	var press: String = row[0] if row.size() == 3 else ""
	var figures := Makers.poster_face()
	var text := UiFonts.bold()
	if number == "":
		var alone_px := Makers.fit(text, words, box.size.x - 16.0, 30)
		Makers.print_words(canvas, text, Vector2(box.position.x, Makers.baseline(text, alone_px, y)), words, alone_px,
			Makers.PRINT, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)
		return
	var number_px := Makers.fit(figures, number, box.size.x * 0.34, int(high))
	var wide := figures.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, number_px).x
	var at := box.position.x + PRESS_W if press != "" else box.position.x
	var room := box.end.x - at - wide - GAP
	var words_px := Makers.fit(text, words, room, 30)
	if press != "":
		var press_px := Makers.fit(text, press, PRESS_W - 12.0, Makers.WORDS)
		Makers.print_words(canvas, text, Vector2(box.position.x + 6.0, Makers.baseline(text, press_px, y)), press, press_px, Makers.PRINT)
	else:
		at = box.get_center().x - (wide + GAP + text.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, words_px).x) * 0.5
	Makers.print_words(canvas, figures, Vector2(at, Makers.baseline(figures, number_px, y)), number, number_px, spot)
	Makers.print_words(canvas, text, Vector2(at + wide + GAP, Makers.baseline(text, words_px, y)), words, words_px, Makers.PRINT)


# The ring somebody draws round what they want, not quite closed.
static func pencil_ring(canvas: CanvasItem, at: Vector2, reach: Vector2, amount: float, ink: Color) -> void:
	var points := PackedVector2Array()
	var count := maxi(2, int(44 * amount))
	@warning_ignore_start("return_value_discarded")
	for i in count:
		var t := i / 43.0
		var a := -2.2 + t * TAU * 1.08
		var r := 1.0 + 0.05 * sin(a * 3.0 + 0.7) + 0.10 * t
		points.append(at + Vector2(cos(a) * reach.x, sin(a) * reach.y) * r)
	@warning_ignore_restore("return_value_discarded")
	canvas.draw_polyline(points, Color(ink, 0.85), 3.6, true)
	canvas.draw_polyline(points * Transform2D(0.0, Vector2(0.8, -0.9)), Color(ink, 0.45), 2.0, true)


static func shape(kind: String, at: Vector2, r: float) -> PackedVector2Array:
	var sides: int = {"diamond": 4, "square": 4, "hexagon": 6, "arrow": 3}.get(kind, 40)
	var from: float = {"diamond": -PI * 0.5, "square": -PI * 0.25, "arrow": -PI * 0.5}.get(kind, 0.0)
	var reach := r * (1.18 if kind in ["square", "diamond", "arrow"] else 1.0)
	var out := PackedVector2Array()
	for i in sides:
		@warning_ignore("return_value_discarded")
		out.append(at + Vector2.from_angle(from + TAU * i / sides) * reach)
	return out
