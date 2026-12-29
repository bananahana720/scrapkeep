extends Control

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


const FONT := UiTokens.BODY
const ROW := 30.0
const RISE := float(UiTokens.GAP_M)
const FADE := 0.25
const OUTLINE := 5
const WIDTH := 280.0
const PAD_X := 4.0
const PAD_Y := 3.0
const BOTTOM_INSET := 6.0
# The arrowhead before the words: this went up.
const UP := 14.0
const EXTRA := PAD_X * 2.0 + UP + 10.0

const MAKER_QUIPS := {
	"louvre": "Fleet Surplus. Vents hot, bills twice.",
	"rivet": "Keeper Forge. Bolted tight, zero paperwork.",
	"skirt": "Spillway Foundry. Wider splash, wetter boots.",
	"sight": "Old Works Optics. Approved at distance.",
	"fin": "Roost Alloy. Built for bad corners.",
	"drum": "Winch Works. Pulls first, asks later.",
	"collar": "Keeper Surplus. Snaps back on beat.",
	"spool": "Highdraft Rigging. Extra line, no net.",
	"tank": "Dig Smeltery. Heavy drop, louder floor.",
	"bumper": "Redjaw Plate. Polite nod, bent steel.",
	"tile": "Moss Stores. Packed an extra weld.",
	"bracket": "Switchboard Surplus. Hotter charge, warmer pocket.",
}

const MAKER_SLOGANS := {
	"fleet_surplus": "Counted twice, rounded up.",
	"spillway_works": "Aligned for frictionless compliance.",
	"redjaw": "Bolted by hand, runs loud.",
	"highdraft_roosts": "Rigged high, trimmed close.",
	"waking": "Wound deep, settled in stone.",
	"mind_glass": "Ground fine, read twice.",
	"moss": "Unscheduled output, zero supervisor.",
	"fleet": "Counted twice, rounded up.",
	"keeper": "Bolted by hand, runs loud.",
	"works": "Aligned for frictionless compliance.",
	"rogue": "Unscheduled output, zero supervisor.",
	"patch": "Warranty voided in chalk.",
}

const SLOT := "hud:pickups"

var lines: Array = []
# The screen's one card slot (screen_busy.gd). A name that cannot show now is not worth waiting for, unless a named fight
# holds it off: what the player got in there is said after it.
var busy = null
var _later: Array = []


static func quip_for(words: String) -> String:
	var lower := words.to_lower()
	for noun in MAKER_QUIPS:
		if lower.contains(noun):
			return String(MAKER_QUIPS[noun])
	return ""


static func maker_slogan(maker: String) -> String:
	return String(MAKER_SLOGANS.get(maker.to_lower(), ""))


static func story_line(id_or_part: String, maker := "") -> String:
	if id_or_part != "":
		var parts_mod = load("res://src/build/parts.gd")
		if parts_mod != null:
			var s := String(parts_mod.story_of(id_or_part))
			if s != "":
				return s
	return maker_slogan(maker)


func _init() -> void:
	name = "PickupLines"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_line(words: String, tint: Color, row: int, life: float) -> void:
	if words.strip_edges() == "":
		return
	var line := [words, tint, row, 0.0, life]
	if busy != null and not busy.claim_note(SLOT):
		if busy.named_fight():
			_later.append(line)
		return
	_put(line)


func _put(line: Array) -> void:
	lines = lines.filter(func(other): return int(other[2]) != int(line[2]))
	lines.append(line)
	queue_redraw()


# As many at a time as have a row of their own.
func _say_later() -> void:
	if _later.is_empty() or not lines.is_empty() or busy == null or busy.named_fight() or not busy.claim_note(SLOT):
		return
	while not _later.is_empty() and not lines.any(func(line): return int(line[2]) == int(_later[0][2])):
		_put(_later.pop_front())


# A new run: what the last one still had to say is gone.
func forget() -> void:
	_later.clear()
	clear()


static func _height(rows: int) -> float:
	return ROW * rows + RISE + PAD_Y * 2.0 + BOTTOM_INSET


func layout(size_now: Vector2, rows: int) -> void:
	var bottom := ScreenRegions.rect("bottom", size_now)
	size = Vector2(WIDTH, _height(rows))
	position = Vector2(float(UiTokens.GAP_L), bottom.position.y - size.y - float(UiTokens.GAP_S))


func _free_slot() -> void:
	if busy != null:
		busy.done(SLOT)


func clear() -> void:
	_free_slot()
	_drop()


func _drop() -> void:
	if lines.is_empty():
		return
	if busy != null and busy.named_fight():
		for line in lines:
			line[3] = 0.0
		_later.append_array(lines)
	lines.clear()
	queue_redraw()


var _redraw_accum := 0.0


func step(delta: float) -> void:
	_say_later()
	if lines.is_empty():
		_redraw_accum = 0.0
		return
	if busy != null and (busy.gives_way(SLOT, rect()) or not busy.holds(SLOT)):
		_drop()
		return
	var i := lines.size() - 1
	while i >= 0:
		var line: Array = lines[i]
		line[3] = float(line[3]) + delta
		if float(line[3]) >= float(line[4]):
			lines.remove_at(i)
		i -= 1
	if lines.is_empty():
		_free_slot()
	_redraw_accum += delta
	var redraw_gap := 0.048 if lines.size() > 1 else 0.032
	if lines.is_empty() or _redraw_accum >= redraw_gap:
		_redraw_accum = 0.0
		queue_redraw()


func showing() -> bool:
	return not lines.is_empty()


func rect() -> Rect2:
	if not visible or not showing():
		return Rect2()
	var font := UiFonts.bold()
	var wide := 0.0
	var rows := 0
	for line in lines:
		wide = maxf(wide, minf(size.x - EXTRA, font.get_string_size(String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x))
		rows = maxi(rows, int(line[2]) + 1)
	var h := _height(rows)
	return Rect2(position + Vector2.DOWN * (size.y - h), Vector2(maxf(size.x, wide + EXTRA), h))


func drawn_words() -> PackedStringArray:
	var out := PackedStringArray()
	if visible:
		for line in lines:
			out.append(String(line[0]))
	return out


func word_colors() -> Array[Color]:
	var out: Array[Color] = []
	if not visible:
		return out
	for line in lines:
		var age := float(line[3])
		var life := float(line[4])
		var leave := clampf((age - (life - FADE)) / FADE, 0.0, 1.0)
		var alpha := FlashGuard.info(1.0 - leave)
		var tint: Color = line[1]
		var effective := tint if alpha >= 0.99 else UiTokens.INK.lerp(tint, alpha)
		if not out.any(func(c: Color): return c.is_equal_approx(effective)):
			out.append(effective)
	return out


func _draw() -> void:
	var font := UiFonts.bold()
	for line in lines:
		var age: float = line[3]
		var life: float = line[4]
		var leave := clampf((age - (life - FADE)) / FADE, 0.0, 1.0)
		var alpha := FlashGuard.info(1.0 - leave)
		var lift := 0.0 if UiTokens.reduced_motion else RISE * clampf(age / life, 0.0, 1.0)
		var base := size.y - PAD_Y - BOTTOM_INSET - ROW * int(line[2]) - lift - font.get_descent(FONT)
		var words := String(line[0])
		var px: int = FONT
		# A long name shrinks to stay inside its row.
		var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if wide > size.x - EXTRA:
			px = floori(px * (size.x - EXTRA) / wide)
		var ink := Color(line[1] as Color, alpha)
		var ground := Color(UiDraw.OUTLINE, alpha)
		var tip := Vector2(PAD_X + UP * 0.5, base - font.get_ascent(px) * 0.72)
		var arrow := PackedVector2Array([tip + Vector2(-UP * 0.5, UP * 0.6), tip, tip + Vector2(UP * 0.5, UP * 0.6)])
		draw_polyline(arrow, ground, 7.0, true)
		draw_polyline(arrow, ink, 3.5, true)
		var at := Vector2(PAD_X + UP + 8.0, base)
		draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, OUTLINE, ground)
		draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
