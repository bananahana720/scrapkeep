extends Control

# The next morning on a plain dark ground: a time clock comes down on the runner's card and leaves one
# more round hole than yesterday, two lunch tins stand ready, and one line is written on the card by hand.
# A pilot who became free that day is pinned to it: the face, with an open lock once the pilot can be chosen.

signal punched

const Palette := preload("res://src/core/palette.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const Keycap := preload("res://src/ui/keycap.gd")
const Glyphs := preload("res://src/ui/glyphs.gd")
const Icons := preload("res://src/ui/icons.gd")

const NIGHT := Color("0d1217")
const TABLE := Color("171d20")
const PAPER := Color("e9dcbd")
const PAPER_EDGE := Color("b7a47c")
const RULE := Color("bfae88")
const PENCIL := Color("33302a")
const IRON := Color("39423f")
const IRON_LIT := Color("5b6661")
const TIN := Color("7f8b87")
const TIN_LIT := Color("b4bcb4")

const DOWN_S := 0.2
const PUNCH_S := 0.55
# It stands on the hole long enough to be seen before it goes up again.
const LIFT_AT_S := 0.8
const UP_S := 1.15
const HOLES_PER_ROW := 8
const ROWS := 4
const CARD := Rect2(430.0, 190.0, 740.0, 520.0)
const HOLES_AT := Vector2(74.0, 74.0)
const HOLE_STEP := Vector2(84.0, 62.0)
const HOLE_R := 15.0
const LINE_AT := Vector2(56.0, 352.0)
const LINE_SIZE := 38
const LINE_LEAD := 52.0
const TILT := -0.022
const PAGE_KEY_AT := Vector2(1460.0, 846.0)
const GO_KEY_AT := Vector2(800.0, 800.0)
const KEY_H := 26.0
const KEY_WORD := 18
# On the card's lower edge, under the longest line.
const FACE_AT := Vector2(664.0, 520.0)
const FACE_R := 46.0
const FACE_STEP := 116.0
# What went and what stayed, on a scrap of paper left of the card.
const SCRAP := Vector2(66.0, 420.0)
const SCRAP_PAD := 18.0
const SCRAP_WIDE := 330.0
const LEDGER_ROW := 36.0
const LEDGER_SIZE := 24
const LEDGER_ICON := 26.0
const LEDGER_INDENT := 58.0
const KEPT := "your own tools"
const FELL := "where you fell"
# What can go with a run, and the word for one of it.
const ONE := {"cogs": "cog", "parts": "part", "panels": "panel"}

var holes := 1
var line := ""
var page_offered := true
# The pointer is on the page key.
var page_lit := false
# Nobody was at the controls of the run before, so the card says that it waits for a key.
var waits := false
# The pilots who became free in the run that is over.
var freed: Array[String] = []
# What the scrap says, as `draw_ledger` takes it.
var ledger := {}
var _t := 0.0
var _still := false
var _rows := PackedStringArray()


func _init() -> void:
	name = "MorningCard"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


# `mornings` is how many came before today's hole. Reduced motion shows the finished card.
# So does `again`, for a card that was punched before the page was looked at.
func open(mornings: int, words: String, still: bool, again := false) -> void:
	holes = maxi(1, mornings) + 1
	line = words
	_rows = wrapped(words, CARD.size.x - LINE_AT.x * 2.0)
	_still = still or again
	page_offered = true
	page_lit = false
	waits = false
	_t = UP_S if _still else 0.0
	queue_redraw()
	if still and not again:
		punched.emit()


func show_freed(pilots: Array) -> void:
	freed.assign(pilots)
	queue_redraw()


func show_ledger(said: Dictionary) -> void:
	ledger = said
	queue_redraw()


func step(delta: float) -> void:
	if _t >= UP_S:
		return
	var before := _t
	_t = minf(UP_S, _t + delta)
	if before < PUNCH_S and _t >= PUNCH_S:
		punched.emit()
	queue_redraw()


func offer_page(on: bool) -> void:
	if page_offered != on:
		page_offered = on
		queue_redraw()


func light_page(on: bool) -> void:
	if page_lit != on:
		page_lit = on
		queue_redraw()


func wait_for_key(on: bool) -> void:
	if waits != on:
		waits = on
		queue_redraw()


# The holes on today's card. A full card is followed by a fresh one.
static func holes_shown(count: int) -> int:
	return (count - 1) % (HOLES_PER_ROW * ROWS) + 1


static func hole_at(index: int) -> Vector2:
	return HOLES_AT + Vector2(index % HOLES_PER_ROW, index / HOLES_PER_ROW) * HOLE_STEP


static func wrapped(words: String, widest: float, letters := LINE_SIZE) -> PackedStringArray:
	var out := PackedStringArray()
	var row := ""
	for word in words.split(" ", false):
		var next := word if row == "" else row + " " + word
		if row != "" and UiFonts.handwriting().get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > widest:
			out.append(row)
			next = word
		row = next
	if row != "":
		out.append(row)
	return out


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	var base := frame(size)
	draw_rect(Rect2(0.0, (base * Vector2(0.0, 640.0)).y, size.x, size.y), TABLE)
	draw_set_transform_matrix(base)
	_draw_tin(Vector2(1250.0, 660.0))
	_draw_tin(Vector2(1392.0, 676.0))
	if not ledger_rows(ledger).is_empty():
		draw_set_transform_matrix(base * Transform2D(-TILT, SCRAP))
		draw_paper(self, Rect2(Vector2.ZERO, Vector2(SCRAP_WIDE, SCRAP_PAD * 2.0 + ledger_height(ledger))))
		draw_ledger(self, Vector2.ONE * SCRAP_PAD, ledger)
	var middle := CARD.get_center()
	draw_set_transform_matrix(base * Transform2D(TILT, middle) * Transform2D(0.0, CARD.size * -0.5))
	_draw_card()
	draw_set_transform_matrix(base * Transform2D(TILT, middle) * Transform2D(0.0, CARD.size * -0.5 + hole_at(holes_shown(holes) - 1)))
	_draw_clock()
	draw_set_transform_matrix(base)
	if page_offered:
		draw_page_key(self, "Page", page_lit)
	if waits and _t >= UP_S:
		_draw_go_key()
	draw_set_transform_matrix(Transform2D.IDENTITY)


# The card is drawn for 1600 by 900 and fitted to the middle of the screen.
static func frame(screen: Vector2) -> Transform2D:
	var fit := minf(screen.x / 1600.0, screen.y / 900.0)
	return Transform2D(0.0, Vector2.ONE * fit, 0.0, (screen - Vector2(1600.0, 900.0) * fit) * 0.5)


static func draw_page_key(on: CanvasItem, word: String, lit := false) -> void:
	var key := Glyphs.notes()
	var wide := Keycap.size_of(key, KEY_H).x
	var ink := Color.WHITE if lit else Palette.SAND
	Keycap.draw(on, PAGE_KEY_AT, key, ink, KEY_H)
	on.draw_string(UiFonts.bold(), PAGE_KEY_AT + Vector2(8.0 + wide * 0.5, 7.0), word, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_WORD, ink)
	if lit:
		var under := page_key_spot(word)
		on.draw_line(Vector2(under.position.x, under.end.y), under.end, ink, 2.0)


# Where the key and its word stand, with room around them for a pointer, in the 1600 by 900 of `frame`.
static func page_key_spot(word: String) -> Rect2:
	var wide := Keycap.size_of(Glyphs.notes(), KEY_H).x
	var said := UiFonts.bold().get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_WORD).x
	return Rect2(PAGE_KEY_AT - Vector2(wide * 0.5, KEY_H * 0.5), Vector2(wide + 8.0 + said, KEY_H)).grow(12.0)


static func on_page_key(at: Vector2, screen: Vector2, word: String) -> bool:
	return page_key_spot(word).has_point(frame(screen).affine_inverse() * at)


static func draw_paper(on: CanvasItem, box: Rect2) -> void:
	on.draw_rect(Rect2(box.position + Vector2(10.0, 14.0), box.size), Color(0.0, 0.0, 0.0, 0.45))
	on.draw_rect(box, PAPER)
	on.draw_rect(box, PAPER_EDGE, false, 2.0)


static func counted(what: String, count: int) -> String:
	return "%d %s" % [count, ONE[what] if count == 1 else what]


# `said` has `cogs`, `parts` and `panels`, the counts that went with the run. Without them nothing is known.
# `fetch` names the part that lies where the ball broke (build/last_part.gd).
# `trail` has how far and the rank of each park's track (core/trail.gd).
# Each row is its heading, what its picture shows, and the words beside that.
static func ledger_rows(said: Dictionary) -> Array:
	var out := []
	if not said.has("cogs"):
		return out
	for what: String in ONE:
		var count := int(said.get(what, 0))
		if count > 0:
			out.append(["Gone" if out.is_empty() else "", what, counted(what, count)])
	out.append(["Kept", "", KEPT])
	if said.has("fetch"):
		out.append(["Fetch", "", said["fetch"]])
		out.append(["", "", FELL])
	if said.has("trail"):
		out.append(["Trail", "trail", ""])
	return out


static func ledger_height(said: Dictionary) -> float:
	return LEDGER_ROW * ledger_rows(said).size()


static func draw_ledger(on: CanvasItem, at: Vector2, said: Dictionary) -> void:
	var hand := UiFonts.handwriting()
	for row: Array in ledger_rows(said):
		var middle := at.y + LEDGER_ROW * 0.5
		var foot := middle + LEDGER_SIZE * 0.35
		on.draw_string(hand, Vector2(at.x, foot), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, LEDGER_SIZE, PENCIL)
		var x := at.x + LEDGER_INDENT
		if row[1] == "trail":
			for ride: Array in said["trail"]:
				_draw_way(on, Vector2(x + LEDGER_ICON * 0.5, middle), ride[0], ride[1])
				x += LEDGER_ICON + 7.0
		elif row[1] != "":
			_draw_metal(on, Vector2(x + LEDGER_ICON * 0.5, middle), row[1])
			x += LEDGER_ICON + 9.0
		on.draw_string(hand, Vector2(x, foot), row[2], HORIZONTAL_ALIGNMENT_LEFT, -1, LEDGER_SIZE, PENCIL)
		at.y += LEDGER_ROW


# A ring that closes as far as the ride got. Ridden to the end it is full, with a tick over it for each faster rank.
static func _draw_way(on: CanvasItem, at: Vector2, far: float, rank: int) -> void:
	var reach := LEDGER_ICON * 0.36
	on.draw_arc(at, reach, 0.0, TAU, 24, PAPER_EDGE, 2.0, true)
	if rank > 0:
		on.draw_circle(at, reach, PENCIL, true, -1.0, true)
	elif far > 0.0:
		on.draw_arc(at, reach, -PI * 0.5, -PI * 0.5 + TAU * far, 24, PENCIL, 4.0, true)
	for tick in rank - 1:
		var x := at.x + (tick - (rank - 2) * 0.5) * 6.0
		on.draw_line(Vector2(x, at.y - reach - 7.0), Vector2(x, at.y - reach - 2.0), PENCIL, 2.0)


# A cog has teeth, a part is the nut that held it, a panel is a plate with its two rivets.
static func _draw_metal(on: CanvasItem, at: Vector2, what: String) -> void:
	var reach := LEDGER_ICON * 0.5
	if what == "panels":
		on.draw_rect(Rect2(at - Vector2(reach, reach * 0.7), Vector2(reach, reach * 0.7) * 2.0), PENCIL)
		for way: float in [-1.0, 1.0]:
			on.draw_circle(at + Vector2(way * reach * 0.6, 0.0), reach * 0.2, PAPER, true, -1.0, true)
		return
	var teeth := what == "cogs"
	if teeth:
		for i in 8:
			var way := Vector2.from_angle(TAU * i / 8.0)
			on.draw_line(at + way * reach * 0.6, at + way * reach, PENCIL, 5.0, true)
		on.draw_circle(at, reach * 0.74, PENCIL, true, -1.0, true)
	else:
		var rim := PackedVector2Array()
		for i in 6:
			rim.append(at + Vector2.from_angle(TAU * i / 6.0) * reach)
		on.draw_colored_polygon(rim, PENCIL)
	on.draw_circle(at, reach * (0.32 if teeth else 0.48), PAPER, true, -1.0, true)


func _draw_go_key() -> void:
	var key := "pad_a" if Glyphs.is_pad() else "key_space"
	Keycap.draw(self, GO_KEY_AT, key, Palette.SAND, KEY_H * 1.4)


func _draw_card() -> void:
	draw_paper(self, Rect2(Vector2.ZERO, CARD.size))
	for row in ROWS + 1:
		var y := HOLES_AT.y + (row - 0.5) * HOLE_STEP.y
		draw_line(Vector2(34.0, y), Vector2(CARD.size.x - 34.0, y), RULE, 1.5)
	var shown := holes_shown(holes)
	for i in HOLES_PER_ROW * ROWS:
		var at := hole_at(i)
		if i < shown - 1 or (i == shown - 1 and _t >= PUNCH_S):
			draw_circle(at, HOLE_R, NIGHT, true, -1.0, true)
			draw_arc(at, HOLE_R + 0.5, 0.0, TAU, 32, PAPER_EDGE, 1.5, true)
		else:
			draw_circle(at, 2.0, RULE)
	for i in _rows.size():
		draw_string(UiFonts.handwriting(), LINE_AT + Vector2(0.0, 30.0 + LINE_LEAD * i), _rows[i], HORIZONTAL_ALIGNMENT_LEFT, -1, LINE_SIZE, PENCIL)
	for i in freed.size():
		_draw_freed(FACE_AT - Vector2(FACE_STEP * i, 0.0), freed[i])


static func shows_lock(pilot: String) -> bool:
	return not ClassDef.waits_for_body(pilot)


func _draw_freed(at: Vector2, pilot: String) -> void:
	draw_circle(at + Vector2(3.0, 5.0), FACE_R + 5.0, Color(0.0, 0.0, 0.0, 0.3), true, -1.0, true)
	draw_circle(at, FACE_R + 5.0, TABLE, true, -1.0, true)
	draw_texture_rect(Icons.texture(Icons.class_icon_id(pilot)), Rect2(at - Vector2.ONE * FACE_R, Vector2.ONE * FACE_R * 2.0), false)
	if not shows_lock(pilot):
		return
	var lock := at + Vector2(FACE_R * 0.78, FACE_R * 0.72)
	draw_circle(lock, 24.0, TABLE, true, -1.0, true)
	# Only one leg of the shackle is still in the lock.
	var bow := lock + Vector2(8.0, -8.0)
	draw_line(bow + Vector2(-7.0, 0.0), bow + Vector2(-7.0, 9.0), TIN_LIT, 3.5, true)
	draw_arc(bow, 7.0, PI, TAU, 16, TIN_LIT, 3.5, true)
	draw_line(bow + Vector2(7.0, 0.0), bow + Vector2(7.0, 3.0), TIN_LIT, 3.5, true)
	draw_rect(Rect2(lock + Vector2(-12.0, 0.0), Vector2(20.0, 15.0)), Palette.BRASS)
	draw_circle(lock + Vector2(-2.0, 7.0), 2.5, TABLE, true, -1.0, true)


# The clock's arm, drawn over the hole it is about to make.
func _draw_clock() -> void:
	var lift := 0.0
	if _t < DOWN_S:
		lift = 1.0
	elif _t < PUNCH_S:
		lift = 1.0 - ease((_t - DOWN_S) / (PUNCH_S - DOWN_S), 1.8)
	elif _t > LIFT_AT_S:
		lift = ease((_t - LIFT_AT_S) / (UP_S - LIFT_AT_S), 1.6)
	var up := Vector2(0.0, -HOLE_R - lift * 420.0)
	if lift >= 1.0 and _t > PUNCH_S:
		return
	draw_rect(Rect2(up + Vector2(-13.0, -70.0), Vector2(26.0, 84.0)), IRON_LIT)
	draw_rect(Rect2(up + Vector2(-13.0, -70.0), Vector2(8.0, 84.0)), TIN_LIT)
	draw_rect(Rect2(up + Vector2(-74.0, -330.0), Vector2(148.0, 262.0)), IRON)
	draw_rect(Rect2(up + Vector2(-74.0, -330.0), Vector2(148.0, 10.0)), IRON_LIT)
	var face := up + Vector2(0.0, -210.0)
	draw_circle(face, 56.0, Palette.BRASS, true, -1.0, true)
	draw_circle(face, 49.0, PAPER, true, -1.0, true)
	for hour in 12:
		var way := Vector2.from_angle(TAU * hour / 12.0)
		draw_line(face + way * 40.0, face + way * 46.0, PENCIL, 2.5, true)
	draw_line(face, face + Vector2.from_angle(TAU * (5.5 / 12.0) - PI * 0.5) * 26.0, PENCIL, 5.0, true)
	draw_line(face, face + Vector2.from_angle(PI * 0.5) * 38.0, PENCIL, 3.5, true)


func _draw_tin(foot: Vector2) -> void:
	var box := Rect2(foot + Vector2(-58.0, -92.0), Vector2(116.0, 92.0))
	draw_rect(Rect2(foot + Vector2(-54.0, -4.0), Vector2(124.0, 14.0)), Color(0.0, 0.0, 0.0, 0.4))
	draw_rect(box, TIN)
	draw_rect(Rect2(box.position, Vector2(14.0, box.size.y)), TIN_LIT)
	draw_rect(Rect2(box.position + Vector2(-4.0, 22.0), Vector2(box.size.x + 8.0, 7.0)), IRON_LIT)
	draw_arc(box.position + Vector2(box.size.x * 0.5, 2.0), 24.0, PI, TAU, 20, IRON_LIT, 6.0, true)
	draw_rect(Rect2(box.position + Vector2(box.size.x * 0.5 - 9.0, 16.0), Vector2(18.0, 22.0)), Palette.BRASS)
