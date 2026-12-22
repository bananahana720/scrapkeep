extends Control

const UiTokens := preload("res://src/ui/ui_tokens.gd")
const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Icons := preload("res://src/ui/icons.gd")
const ScreenRegions := preload("res://src/ui/screen_regions.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


const FONT := UiTokens.HEADING
const ROW := 62.0
const RISE := float(UiTokens.GAP_M)
const SLAM := 0.09
const SWELL := 1.22
const FADE := 0.25
const OUTLINE := 6
const WIDTH := 480.0
const PLATE_PAD_X := 18.0
const PLATE_PAD_Y := 5.0
const BOTTOM_INSET := 6.0
const ACCENT_W := 4.0
const PIP_WIDTH := 14.0
const PLATE_EXTRA := PLATE_PAD_X * 2.0 + PIP_WIDTH + 10.0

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
# The screen's one card slot (screen_busy.gd); a name that cannot show now is not worth waiting for.
var busy = null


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
	if busy != null and not busy.claim_note(SLOT):
		return
	for line in lines:
		if int(line[2]) == row:
			lines.erase(line)
			break
	lines.append([words, tint, row, 0.0, life])
	queue_redraw()


static func _height(rows: int) -> float:
	return ROW * rows + RISE + PLATE_PAD_Y * 2.0 + BOTTOM_INSET


func layout(size_now: Vector2, rows: int) -> void:
	var bottom := ScreenRegions.rect("bottom", size_now)
	size = Vector2(WIDTH, _height(rows))
	position = Vector2(float(UiTokens.GAP_L), bottom.position.y - size.y - float(UiTokens.GAP_S))


func _free_slot() -> void:
	if busy != null:
		busy.done(SLOT)


func clear() -> void:
	_free_slot()
	if lines.is_empty():
		return
	lines.clear()
	queue_redraw()


var _redraw_accum := 0.0


func step(delta: float) -> void:
	if lines.is_empty():
		_redraw_accum = 0.0
		return
	if busy != null and not busy.holds(SLOT):
		lines.clear()
		queue_redraw()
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
		wide = maxf(wide, minf(size.x - PLATE_EXTRA, font.get_string_size(String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, ceili(FONT * SWELL)).x))
		rows = maxi(rows, int(line[2]) + 1)
	var h := _height(rows)
	return Rect2(position + Vector2.DOWN * (size.y - h), Vector2(maxf(size.x, wide + PLATE_EXTRA), h))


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
	var keeper_fill := UiTokens.hand_fill(UiTokens.Hand.KEEPER)
	var diamond := Icons.shape("diamond")
	for line in lines:
		var age: float = line[3]
		var life: float = line[4]
		var t := clampf(age / life, 0.0, 1.0)
		var leave := clampf((age - (life - FADE)) / FADE, 0.0, 1.0)
		var alpha := 1.0 - leave
		var scale_now := 1.0 if UiTokens.reduced_motion or age >= SLAM else lerpf(SWELL, 1.0, age / SLAM)
		var lift := 0.0 if UiTokens.reduced_motion else RISE * t
		var base := size.y - PLATE_PAD_Y - BOTTOM_INSET - ROW * int(line[2]) - lift - font.get_descent(FONT)
		var px := int(round(FONT * scale_now))
		var words := String(line[0])
		var text_size := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
		# A long name shrinks to stay inside its plate.
		var room := size.x - PLATE_EXTRA
		if text_size.x > room:
			px = floori(px * room / text_size.x)
			text_size = font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
		var at := Vector2(PLATE_PAD_X + PIP_WIDTH + 8.0, base)
		var tint := UiTokens.lift_contrast(line[1] as Color, keeper_fill, 4.5)
		var box := Rect2(
			Vector2(0.0, base - font.get_ascent(px) - PLATE_PAD_Y),
			Vector2(text_size.x + PLATE_EXTRA, font.get_height(px) + PLATE_PAD_Y * 2.0)
		)
		UiDraw.hand_plate(self, box, UiTokens.Hand.KEEPER, alpha)
		var fg_alpha := FlashGuard.info(alpha)
		var pip_rect := Rect2(Vector2(PLATE_PAD_X, box.get_center().y - PIP_WIDTH * 0.5), Vector2(PIP_WIDTH, PIP_WIDTH))
		UiDraw.icon(self, diamond, pip_rect, Color(tint, fg_alpha))
		draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, OUTLINE, Color(UiDraw.OUTLINE, alpha))
		draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(tint, fg_alpha))
