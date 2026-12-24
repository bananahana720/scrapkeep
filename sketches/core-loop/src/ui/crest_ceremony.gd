extends "res://src/core/crest_mark.gd"

const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")

const VEIL := 0.72
# While the ball still rolls the way ahead of it must stay easy to read.
const ROLLING_VEIL := 0.26
const CROWN_SCALE := 0.44
const CROWN_GAP := 22.0
const CROWN_TOP_MARGIN := 24.0
# A crowned win's words: between the emblem and the ball, and the tally along the foot.
const WORDS_GAP := 28.0
const WORDS := Vector2(1120.0, 112.0)
const FOOTER := Vector2(840.0, 128.0)
const POOL_R := 190.0


# Where a crowned win is drawn: the emblem and its words over the victor, the tally under it,
# so that nothing lands on a ball that is still rolling.
static func crown_layout(screen: Vector2, stage: Dictionary) -> Dictionary:
	var scale := minf(screen.x / 1600.0, screen.y / 900.0)
	var victor: Vector2 = stage.victor
	var top: Vector2 = stage.get("victor_top", victor)
	var half := 220.0 * CROWN_SCALE * scale
	var raised := top.y - half - (WORDS_GAP + WORDS.y + CROWN_GAP) * scale
	var centre := Vector2(victor.x, maxf(raised, half + CROWN_TOP_MARGIN * scale))
	var caption := Vector2(screen.x * 0.5, centre.y + half + WORDS_GAP * scale)
	return {"scale": scale, "crown_size": CROWN_SCALE, "centre": centre, "victor": victor, "top": top,
		"caption": caption,
		"words": Rect2(caption - Vector2(WORDS.x * 0.5, 20.0) * scale, WORDS * scale),
		"footer": Rect2(Vector2(screen.x * 0.5 - FOOTER.x * 0.5 * scale, screen.y - FOOTER.y * scale), FOOTER * scale)}


static func draw(canvas: Control, screen: Vector2, card: Dictionary, build: float, burst_s: float, fade: float, reduced: bool,
		stage := {}) -> void:
	var state := pose(build, burst_s, reduced)
	var scale := minf(screen.x / 1600.0, screen.y / 900.0)
	var centre := screen * 0.5 - Vector2(0, 106) * scale * float(state.lift)
	var alpha := fade * float(state.plate)
	var strike := float(state.strike)
	var light := FlashGuard.alpha(maxf(float(state.charge) * (1.0 - float(state.lift)), strike))
	var crown: bool = stage.has("victor") and not card.get("dock", false)
	var crown_size := 1.0
	var veil := ROLLING_VEIL if card.get("rolls", false) else VEIL
	var layout := {}
	if crown:
		layout = crown_layout(screen, stage)
		crown_size = float(layout.crown_size)
		centre = layout.centre
		_spotlight(canvas, screen, layout.victor, scale, veil * alpha)
		_shaft(canvas, centre + Vector2.DOWN * 150.0 * CROWN_SCALE * scale, layout.top, scale, alpha * float(state.lift))
	else:
		canvas.draw_rect(Rect2(Vector2.ZERO, screen), Color(INK, veil * alpha))
	canvas.draw_set_transform(centre, 0.0, Vector2.ONE * scale * crown_size)
	glow(canvas, Vector2.ZERO, Vector2(760, 510), Color(Palette.ARC, 0.28 * alpha))
	glow(canvas, Vector2.ZERO, Vector2(445, 375) * (1.0 + 0.5 * strike), Color(GOLD, (0.48 + 0.44 * light) * alpha))
	if not reduced:
		_sparks(canvas, build, burst_s, alpha)
	var size := scale * crown_size * (1.0 + 0.16 * strike - 0.06 * float(state.charge) * (1.0 - float(state.lift)))
	if card.get("dock", false) and not reduced:
		var destination := dock(screen)
		var travel := smoothstep(0.0, 1.0, 1.0 - fade)
		centre = centre.lerp(destination.get_center(), travel)
		size = lerpf(size, destination.size.x / SPAN.x, travel)
		alpha = 1.0
	emblem(canvas, centre, size, state, alpha, card.part)
	if not reduced:
		canvas.draw_set_transform(centre, 0.0, Vector2.ONE * size)
		glint(canvas, Vector2(-114, -158), build - 0.68, alpha)
		glint(canvas, Vector2(468, -119), burst_s - 0.12, alpha)
		glint(canvas, Vector2(-355, -33), burst_s - 0.41, alpha)
		glint(canvas, Vector2(0, 170), burst_s - 0.79, alpha)
	canvas.draw_set_transform(Vector2.ZERO)
	if burst_s > 0.0:
		var caption := screen * 0.5 + Vector2(0, 160 + 35 * (1.0 - float(state.lift))) * scale
		if crown:
			caption = layout.caption
		_caption(canvas, card, caption, scale, fade * minf(1.0, burst_s / 0.2), burst_s, reduced, layout)


static func _spotlight(canvas: Control, screen: Vector2, at: Vector2, scale: float, alpha: float) -> void:
	var pool := Rect2(at - Vector2.ONE * POOL_R * scale, Vector2.ONE * POOL_R * 2.0 * scale)
	var veil := Color(INK, alpha)
	var radius := POOL_R * scale
	for quadrant in 4:
		var start := quadrant * PI * 0.5
		var corner := at + Vector2.from_angle(start + PI * 0.25) * radius * sqrt(2.0)
		var wedge := PackedVector2Array([corner])
		for i in 17:
			wedge.append(at + Vector2.from_angle(start + PI * i / 32.0) * radius)
		canvas.draw_colored_polygon(wedge, veil)
	canvas.draw_arc(at, radius * 0.85, 0, TAU, 64, Color(INK, alpha * 0.45), radius * 0.3)
	canvas.draw_rect(Rect2(0, 0, screen.x, maxf(pool.position.y, 0.0)), veil)
	canvas.draw_rect(Rect2(0, pool.end.y, screen.x, maxf(screen.y - pool.end.y, 0.0)), veil)
	canvas.draw_rect(Rect2(0, pool.position.y, maxf(pool.position.x, 0.0), pool.size.y), veil)
	canvas.draw_rect(Rect2(pool.end.x, pool.position.y, maxf(screen.x - pool.end.x, 0.0), pool.size.y), veil)
	glow(canvas, at + Vector2.DOWN * 40.0 * scale, Vector2(150, 60) * scale, Color(GOLD, 0.3 * alpha))


static func _shaft(canvas: Control, from: Vector2, to: Vector2, scale: float, alpha: float) -> void:
	if alpha <= 0.0 or to.y <= from.y:
		return
	var narrow := 36.0 * scale
	var wide := 92.0 * scale
	var lit := Color(GOLD, FlashGuard.alpha(0.34 * alpha))
	var gone := Color(GOLD, 0.0)
	canvas.draw_polygon(PackedVector2Array([from + Vector2.LEFT * narrow, from + Vector2.RIGHT * narrow,
		to + Vector2.RIGHT * wide, to + Vector2.LEFT * wide]), PackedColorArray([lit, lit, gone, gone]))


static func _sparks(canvas: Control, build: float, burst_s: float, alpha: float) -> void:
	var time := build + maxf(burst_s, 0.0) * 0.6
	var strength := FlashGuard.alpha(alpha)
	for index in 54:
		var phase := fposmod(index * 0.618 + time * (0.41 + index % 5 * 0.075), 1.0)
		var across := sin(index * 73.0) * 607 + sin(phase * TAU + index) * 42
		var at := Vector2(across, 345.0 - phase * 740.0)
		var tint := Color(GOLD if index % 3 else Palette.ARC, sin(PI * phase) * strength)
		canvas.draw_line(at, at + Vector2(2, -4 - index % 9), tint, 1.5 + index % 3, true)
	if burst_s < 0.0 or burst_s > 1.4:
		return
	var wave := land(burst_s, 0.0, 0.54)
	canvas.draw_arc(Vector2.ZERO, 146 + 195 * wave, 0, TAU, 96, Color(IVORY, (1.0 - wave) * strength), 5.0, true)
	for index in 48:
		var travel := land(burst_s, 0.0, 0.85 + 0.08 * (index % 7))
		var ray := Vector2.from_angle(index * 2.4) * Vector2(1.4, 0.92)
		var at := ray * (128 + travel * (110 + index % 7 * 24)) + Vector2.DOWN * 58 * burst_s * burst_s
		var tail := ray * (4.0 + (1.0 - travel) * 42.0) - Vector2.DOWN * 8 * burst_s
		canvas.draw_line(at, at - tail, Color(IVORY if index % 2 else GOLD, strength * (1.0 - travel * travel)), 3 + index % 3, true)


static func _caption(canvas: Control, card: Dictionary, origin: Vector2, scale: float, alpha: float,
		burst_s := 0.5, reduced := false, layout := {}) -> void:
	var crowned := not layout.is_empty()
	var gold := Color(GOLD, alpha)
	var ink := Color(INK, alpha)
	var title := UiFonts.face(UiTokens.Hand.KEEPER)
	var words := UiFonts.face(UiTokens.Hand.OLD_WORKS)
	var stamp_size := maxi(UiTokens.CAPTION, roundi(25 * scale))
	var stamp_half := words.get_string_size(card.stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, stamp_size).x * 0.5
	for side in [-1.0, 1.0]:
		var start := origin + Vector2(side * (stamp_half + 26 * scale), -9 * scale)
		canvas.draw_line(start, start + Vector2.RIGHT * side * 204 * scale, gold, 2.0, true)
		canvas.draw_line(start + Vector2.UP * 5 * scale, start + Vector2.DOWN * 5 * scale, gold, 10 * scale)
	var width := 1120 * scale
	var left := origin - Vector2.RIGHT * width * 0.5
	var name_at := left + Vector2.DOWN * (62 if crowned else 83) * scale
	var name_size := maxi(UiTokens.CAPTION, roundi((54 if crowned else 74) * scale))
	var name := String(card.name).to_upper()
	canvas.draw_string(words, left, card.stamp, HORIZONTAL_ALIGNMENT_CENTER, width, stamp_size, gold)
	canvas.draw_string_outline(title, name_at + Vector2.DOWN * 4, name, HORIZONTAL_ALIGNMENT_CENTER, width, name_size, 7, ink)
	canvas.draw_string(title, name_at, name, HORIZONTAL_ALIGNMENT_CENTER, width, name_size, Color(IVORY, alpha))
	canvas.draw_string(words, left + Vector2.DOWN * (96 if crowned else 139) * scale, card.verb, HORIZONTAL_ALIGNMENT_CENTER, width,
		maxi(UiTokens.CAPTION, roundi((26 if crowned else 34) * scale)), Color(Palette.LEDGER_CREAM, alpha))
	var tally_text := String(card.get("tally", ""))
	if tally_text != "":
		var tally_a := alpha * (1.0 if reduced else clampf((burst_s - 0.25) / 0.28, 0.0, 1.0))
		if tally_a > 0.01:
			var t_font := UiFonts.mono()
			var t_size := maxi(UiTokens.CAPTION, roundi(20 * scale))
			var t_w := t_font.get_string_size(tally_text, HORIZONTAL_ALIGNMENT_LEFT, -1, t_size).x + 42.0 * scale
			var t_h := 36.0 * scale
			var pill_y: float = layout.footer.position.y if crowned else origin.y + 168.0 * scale
			var pill := Rect2(Vector2(origin.x - t_w * 0.5, pill_y), Vector2(t_w, t_h))
			canvas.draw_rect(pill, Color(INK, 0.72 * tally_a))
			canvas.draw_rect(pill, Color(GOLD, 0.55 * tally_a), false, 1.5)
			canvas.draw_string(t_font, Vector2(pill.position.x, pill.position.y + t_h * 0.68), tally_text,
				HORIZONTAL_ALIGNMENT_CENTER, t_w, t_size, Color(IVORY, tally_a))
			# Whoever is still rolling has no key to spare, and none is asked for.
			if card.get("rolls", false):
				return
			var next_a := tally_a * 0.78
			canvas.draw_string(words, Vector2(left.x, pill_y + 66.0 * scale), "Any key continues",
				HORIZONTAL_ALIGNMENT_CENTER, width, maxi(UiTokens.CAPTION, roundi(19 * scale)), Color(GOLD, next_a))
