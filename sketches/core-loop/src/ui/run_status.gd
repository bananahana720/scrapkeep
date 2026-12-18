extends Control

const EventKinds := preload("res://src/core/event_kinds.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Icons := preload("res://src/ui/icons.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")


const PIP := 18.0
const PIP_STEP := 24.0
const ROW_GAP := 8.0
const BAR_X := 28.0
const THREAT_TIERS := 2
const STEP := Vector2(22.0, 17.0)
const STEP_GAP := 5.0
const STEP_FOOT := 0.35
const THREAT_WORD := "Threat"
const WORD_FONT := UiTokens.BODY
const WORD_GAP := 5.0
const WORD_PAD := 6.0
const RISE_BLINK := 1.5
const RISE_HZ := 3.0
const PLATE_WIDTH := 156.0
const PLATE_PAD_X := 18.0
const PLATE_PAD_Y := 14.0
const PILL_PAD_X := 10.0
const PILL_PAD_Y := 5.0

var stage := 1
var stages := 3
var has_boss := false
var in_arena := false
var threat := 0
var _rise_left := 0.0
var _drawn := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_w := maxf(PLATE_WIDTH, word_left() + UiDraw.width(THREAT_WORD, WORD_FONT) + WORD_PAD + PILL_PAD_X)
	custom_minimum_size = Vector2(inner_w + PLATE_PAD_X * 2.0, PIP + ROW_GAP + STEP.y + 1.0 + PLATE_PAD_Y * 2.0)
	size = custom_minimum_size
	set_process(false)


func set_status(stage_now: int, stage_count: int, boss_exists: bool, arena: bool, threat_tier: int) -> void:
	if _drawn and stage_now == stage and stage_count == stages and boss_exists == has_boss and arena == in_arena and threat_tier == threat:
		return
	stage = stage_now
	stages = stage_count
	has_boss = boss_exists
	in_arena = arena
	if steps_lit_at(threat_tier) > steps_lit():
		_rise_left = RISE_BLINK
		set_process(true)
	threat = threat_tier
	_drawn = true
	queue_redraw()


func rising() -> bool:
	return _rise_left > 0.0


func _process(delta: float) -> void:
	if _rise_left > 0.0:
		_rise_left = maxf(0.0, _rise_left - delta)
		queue_redraw()
		if _rise_left <= 0.0:
			set_process(false)
	else:
		set_process(false)


func _draw() -> void:
	var fleet_fill := UiDraw.TRACK
	var plate := UiDraw.instrument_plate(UiDraw.TRACK, Color(Palette.COPPER, 0.72))
	plate.set_border_width_all(1)
	plate.shadow_size = 1
	draw_style_box(plate, Rect2(Vector2.ZERO, size))
	var ox := PLATE_PAD_X
	var oy := PLATE_PAD_Y
	var cleared_color := UiTokens.lift_contrast(EventKinds.color("stage_cleared"), fleet_fill, 4.5)
	var current_color := UiTokens.lift_contrast(EventKinds.color("stage_entered"), fleet_fill, 4.5)
	var diamond := Icons.shape("diamond")
	var threat_raw := EventKinds.color("threat_rose")
	var threat_color := UiTokens.lift_contrast(threat_raw, fleet_fill, 4.5)
	var foot := size.y - PLATE_PAD_Y - 1.0
	var hot := threat >= 1 or rising()
	var bright := Palette.LEDGER_CREAM if rising() and (UiTokens.reduced_motion or fmod(_rise_left * RISE_HZ, 1.0) >= 0.5) else threat_color
	var word_w := UiDraw.width(THREAT_WORD, WORD_FONT)
	var pill_rect := Rect2(Vector2(ox + word_left() - PILL_PAD_X * 0.5, foot - STEP.y * 0.5 - (STEP.y + PILL_PAD_Y * 2.0) * 0.5),
		Vector2(word_w + PILL_PAD_X, STEP.y + PILL_PAD_Y * 2.0))
	var pill_fill := Color("2b110d") if hot else Color("23130d")
	var pill_border := threat_color if hot else UiTokens.hand_edge(UiTokens.Hand.FLEET)
	# Pass 1: polygons + pill
	var ring_pts := PackedVector2Array()
	for i in steps():
		var step := step_points(i, Vector2(ox + BAR_X, foot))
		var lit := threat_color if i < steps_lit() else UiDraw.TRACK
		var col := bright if i == steps_lit() - 1 else lit
		draw_colored_polygon(step, col)
		for si in step.size():
			ring_pts.append(step[si])
			ring_pts.append(step[(si + 1) % step.size()])
	UiDraw.pill(self, pill_rect, pill_fill, pill_border)
	# Pass 2: all icons together
	var current_centre := Vector2.ZERO
	var has_current_arc := false
	for i in stages:
		var at := Vector2(ox + i * PIP_STEP, oy)
		var rect := Rect2(at, Vector2(PIP, PIP))
		var n := i + 1
		if n < stage or in_arena:
			var centre := rect.get_center()
			var tick := PackedVector2Array([centre + Vector2(-8, -1), centre + Vector2(-2, 6), centre + Vector2(9, -6)])
			draw_polyline(tick, UiDraw.OUTLINE, 7.0, true)
			draw_polyline(tick, cleared_color, 4.0, true)
		elif n == stage:
			current_centre = rect.get_center()
			has_current_arc = true
			UiDraw.icon(self, diamond, rect, current_color)
		else:
			# Crisp closed 4-sided diamond outline avoids subpixel aliasing into diagonal bars.
			var c := rect.get_center()
			var r := PIP * 0.42
			var dm := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)])
			draw_polyline(dm, Color(current_color, 0.82), 2.0, true)
	if has_boss:
		var boss_color := UiTokens.lift_contrast(EventKinds.color("boss_arena_entered"), fleet_fill, 4.5)
		UiDraw.icon(self, Icons.texture("fac_fleet"), Rect2(Vector2(ox + stages * PIP_STEP, oy - 2.0), Vector2(PIP + 4.0, PIP + 4.0)),
			Icons.tint("fac_fleet", boss_color if in_arena else Color(boss_color, 0.4)))
	UiDraw.icon(self, Icons.texture("res_difficulty"), Rect2(Vector2(ox + 2.0, foot - 13.0), Vector2(15.0, 15.0)),
		Icons.tint("res_difficulty", threat_color))
	# Pass 3: polylines & arcs & text
	if not ring_pts.is_empty():
		draw_multiline(ring_pts, UiDraw.OUTLINE, 1.8, true)
	if has_current_arc:
		draw_arc(current_centre, PIP * 0.62, 0.0, TAU, 20, UiDraw.OUTLINE, 3.2, true)
		draw_arc(current_centre, PIP * 0.62, 0.0, TAU, 20, Palette.BRASS, 1.6, true)
	UiDraw.text(self, ox + word_left(), foot - STEP.y * 0.5, THREAT_WORD, WORD_FONT, Palette.SAND)


static func word_left() -> float:
	return BAR_X + steps() * (STEP.x + STEP_GAP) + WORD_GAP


func drawn_words() -> PackedStringArray:
	return PackedStringArray([THREAT_WORD])


func word_colors() -> Array[Color]:
	return [Palette.SAND]


static func steps() -> int:
	return THREAT_TIERS + 1


func steps_lit() -> int:
	return steps_lit_at(threat)


static func steps_lit_at(tier: int) -> int:
	return clampi(tier, 0, THREAT_TIERS) + 1


static func step_points(i: int, origin: Vector2) -> PackedVector2Array:
	var left := origin.x + i * (STEP.x + STEP_GAP)
	var low := 4.0 + (STEP.y - 4.0) * (i + STEP_FOOT) / steps()
	var high := 4.0 + (STEP.y - 4.0) * (i + 1.0) / steps()
	return PackedVector2Array([Vector2(left, origin.y), Vector2(left, origin.y - low), Vector2(left + STEP.x, origin.y - high), Vector2(left + STEP.x, origin.y)])
