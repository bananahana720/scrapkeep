extends RefCounted

# One reward as a poster the workshop printed: black, and one spot ink that tells the part's family, always with
# the family's own shape. It hangs from two clips on a line ("poster"), or lies in a stores tray ("tray").
# What it is, a cut of what it does to a park, one plain line for the same, a small one for the rest, and the key.

const Makers := preload("res://src/ui/makers.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Deeds := preload("res://src/ui/deeds.gd")

const MARGIN := 28.0
const TILT := 0.016
const CLIP := Vector2(44.0, 46.0)
# Where the clips sit from the poster's sides.
const CLIP_IN := 74.0
const FALL := 620.0
# A poster lower than this sets its name and lines smaller.
const SMALL_H := 440.0
const CUT := Color("efe2c4")

# A job is {"id", "name", "family", "says": [plain line, small line or ""], "rows": [[number, words] | [words] | [press, number, words]], "key", "mark", "sign"}.
# A poster prints "says"; a tray shows "rows".


# Hung by its top edge. `hang` is what the line does: how far up it still is, and how it swings.
static func pose(size: Vector2, side: float, lift: float, hang := Vector3.ZERO) -> Transform2D:
	var still := UiTokens.reduced_motion
	var s := lerpf(1.0, 1.035, lift)
	var turn := 0.0 if still else TILT * side * (1.0 - lift) + hang.z
	var nail := Vector2(size.x * 0.5, -10.0)
	return Transform2D(turn, Vector2.ONE * s, 0.0, nail + Vector2(hang.x, hang.y)) * Transform2D(0.0, -nail)


static func draw(canvas: Control, size: Vector2, job: Dictionary, base: Transform2D, lift: float) -> void:
	canvas.draw_set_transform_matrix(base)
	var light := lerpf(0.93, 1.06, lift)
	var tone := Color(light, light, light)
	var body := Rect2(Vector2.ZERO, size)
	var tray := Makers.cards == "tray"
	var family: Dictionary = Makers.family(job.get("family", ""))
	Makers.draw(canvas, "ledger" if tray else "poster", body, tone)
	if lift > 0.0:
		Makers.draw_focus(canvas, body, 9.0, lift)
	var ink: Color = Makers.FLAP_INK if tray else Makers.PRINT
	var plan := layout(size, job)
	var words := Makers.poster_face()
	var name_box: Rect2 = plan.name
	if tray:
		Makers.draw(canvas, "well", plan.picture, tone)
	else:
		# The spot ink runs once along the foot of the name, broken by the family's shape.
		var small := size.y < SMALL_H
		var y := name_box.end.y + (6.0 if small else 1.0)
		var mid := size.x * 0.5
		for way: float in [-1.0, 1.0]:
			canvas.draw_line(Vector2(mid + way * 24.0, y), Vector2(mid + way * (size.x * 0.5 - MARGIN), y), family.ink, 4.0)
		canvas.draw_colored_polygon(shape(family.shape, Vector2(mid, y), 8.0 if small else 13.0), family.ink)
	var name_px := Makers.fit(words, job.name, name_box.size.x, plan.name_px)
	var at := Vector2(name_box.position.x, Makers.baseline(words, name_px, name_box.get_center().y))
	if tray:
		Makers.paint_words(canvas, words, at, job.name, name_px, ink, HORIZONTAL_ALIGNMENT_CENTER, name_box.size.x)
	else:
		Makers.print_words(canvas, words, at, job.name, name_px, ink, HORIZONTAL_ALIGNMENT_CENTER, name_box.size.x)
	var rows: Array = job.rows if tray else []
	if not tray:
		_says(canvas, plan.effect, job.says, ink)
	for i in rows.size():
		if i == 0:
			_effect(canvas, plan.effect, rows[0], tray, ink, family.ink, tone)
		else:
			_more(canvas, Rect2(MARGIN, plan.foot - 26.0 - 36.0 * (rows.size() - i), size.x - MARGIN * 2.0, 34.0), rows[i], tray, ink)
	if job.get("sign") != null:
		var corner: Rect2 = plan.picture
		canvas.draw_texture_rect(job.sign, Rect2(corner.end.x - 46.0, corner.position.y + 6.0, 42.0, 42.0), false, ink)
	var key := Vector2(size.x * 0.5, plan.foot)
	Keycap.draw(canvas, key, job.key, Color("241a14") if lift > 0.5 else Makers.FLAP_INK, 34.0,
		Makers.FOCUS if lift > 0.5 else Color("2a211b"), Color("8d7a5c"))
	if lift > 0.0:
		pencil_ring(canvas, key, Vector2(46.0, 27.0), lift, Makers.PENCIL if not tray else Makers.FLAP_INK)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func draw_clips(canvas: Control, size: Vector2, base: Transform2D) -> void:
	if Makers.cards == "tray":
		return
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


static func layout(size: Vector2, job: Dictionary) -> Dictionary:
	var small := size.y < SMALL_H
	var room := size.x - MARGIN * 2.0
	var foot := size.y - (30.0 if small else 38.0)
	var lines_h := 62.0 if small else 110.0
	var effect_top: float = foot - 26.0 - lines_h - (maxf(0.0, job.rows.size() - 1) * 36.0 if Makers.cards == "tray" else 0.0)
	var name_box := Rect2(MARGIN + 8.0, 20.0, room - 16.0, 46.0 if small else 56.0)
	var picture := Rect2(MARGIN, name_box.end.y + 14.0, room, effect_top - name_box.end.y - 18.0)
	if Makers.cards == "tray":
		picture = Rect2(MARGIN, 30.0, room, effect_top - name_box.size.y - 42.0)
		name_box.position.y = picture.end.y + 8.0
	return {"name": name_box, "name_px": 32 if small else Makers.NAME, "picture": picture, "foot": foot,
		"effect": Rect2(MARGIN, effect_top, room, lines_h)}


static func _says(canvas: CanvasItem, box: Rect2, says: Array, ink: Color) -> void:
	var text := UiFonts.bold()
	var small: String = says[1]
	var foot := 40.0 if small != "" else 0.0
	var plain := Makers.set_lines(text, says[0], box.size.x - 8.0, 30)
	_block(canvas, text, plain, Vector2(box.position.x, box.position.y + (box.size.y - foot) * 0.5), box.size.x, HORIZONTAL_ALIGNMENT_CENTER, ink)
	if small != "":
		var px := Makers.fit(text, small, box.size.x - 8.0, Makers.CAPTION + 1)
		canvas.draw_string(text, Vector2(box.position.x, Makers.baseline(text, px, box.end.y - 24.0)), small, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, px, Makers.PRINT_SOFT)


# The number stands as large as wood type goes, its words right behind it.
static func _effect(canvas: CanvasItem, box: Rect2, row: Array, tray: bool, ink: Color, spot: Color, tone: Color) -> void:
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
	Makers.print_words(canvas, figures, Vector2(x, Makers.baseline(figures, px, middle)), number, px, Makers.PRINT if tray else spot, HORIZONTAL_ALIGNMENT_CENTER, left)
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


# The ring somebody draws round what they want, not quite closed.
static func pencil_ring(canvas: CanvasItem, at: Vector2, reach: Vector2, amount: float, ink: Color) -> void:
	var points := PackedVector2Array()
	var count := maxi(2, int(44 * amount))
	for i in count:
		var t := i / 43.0
		var a := -2.2 + t * TAU * 1.08
		var r := 1.0 + 0.05 * sin(a * 3.0 + 0.7) + 0.10 * t
		points.append(at + Vector2(cos(a) * reach.x, sin(a) * reach.y) * r)
	canvas.draw_polyline(points, Color(ink, 0.85), 3.6, true)
	canvas.draw_polyline(points * Transform2D(0.0, Vector2(0.8, -0.9)), Color(ink, 0.45), 2.0, true)


static func shape(kind: String, at: Vector2, r: float) -> PackedVector2Array:
	var sides: int = {"diamond": 4, "square": 4, "hexagon": 6, "arrow": 3}.get(kind, 40)
	var from: float = {"diamond": -PI * 0.5, "square": -PI * 0.25, "arrow": -PI * 0.5}.get(kind, 0.0)
	var reach := r * (1.18 if kind in ["square", "diamond", "arrow"] else 1.0)
	var out := PackedVector2Array()
	for i in sides:
		out.append(at + Vector2.from_angle(from + TAU * i / sides) * reach)
	return out


# The printed picture: what the part does, cut in wood and printed in the family's ink. A part without a cut shows its
# mark on the family's shape. A node of its own because ink takes a shader.
static func print_picture(host: Control, size: Vector2, job: Dictionary) -> Control:
	var box: Rect2 = layout(size, job).picture
	var family: Dictionary = Makers.family(job.get("family", ""))
	var out := Control.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size = box.size
	out.set_meta(&"at", box.position)
	host.add_child(out)
	var tray := Makers.cards == "tray"
	if not tray and Deeds.has(job.id):
		var scene := Control.new()
		scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
		scene.material = Makers.ink(0.16)
		scene.draw.connect(func():
			var s := minf(box.size.x / Deeds.FIELD.x, box.size.y / Deeds.FIELD.y)
			var block := Rect2((box.size - Deeds.FIELD * s) * 0.5, Deeds.FIELD * s)
			scene.draw_rect(block, family.ink)
			Deeds.draw(scene, block, job.id, CUT, family.ink))
		scene.clip_contents = true
		scene.size = box.size
		out.add_child(scene)
		return out
	if not tray:
		var ground := Control.new()
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ground.material = Makers.ink(0.24)
		ground.draw.connect(func():
			var middle := box.size * 0.5
			var arrow: bool = family.shape == "arrow"
			ground.draw_colored_polygon(shape(family.shape, middle + (Vector2(0.0, box.size.y * 0.13) if arrow else Vector2.ZERO), box.size.y * (0.56 if arrow else 0.47)), family.ink))
		out.add_child(ground)
	var real := Makers.part(job.id)
	if real != null:
		var side := box.size.y * 1.16
		var seat := Rect2((box.size - Vector2.ONE * side) * 0.5, Vector2.ONE * side)
		for fall: Vector2 in [Vector2(-8.0, 10.0), Vector2(-3.0, 4.0)]:
			out.add_child(_sheet(real, Rect2(seat.position + fall, seat.size), Color(0.05, 0.02, 0.0, 0.40)))
		out.add_child(_sheet(real, seat, Color.WHITE))
	elif job.get("mark") != null:
		var side := box.size.y * 0.80
		var cut := _sheet(job.mark, Rect2((box.size - Vector2.ONE * side) * 0.5, Vector2.ONE * side), Color.WHITE)
		cut.material = Makers.woodcut(Makers.FLAP_INK)
		out.add_child(cut)
	return out


static func _sheet(tex: Texture2D, seat: Rect2, tone: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.position = seat.position
	rect.size = seat.size
	rect.modulate = tone
	return rect
