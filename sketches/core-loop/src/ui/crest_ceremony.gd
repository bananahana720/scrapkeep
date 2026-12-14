extends "res://src/core/crest_mark.gd"

const UiFonts := preload("res://src/ui/ui_fonts.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")


static func draw(canvas: Control, screen: Vector2, card: Dictionary, build: float, burst_s: float, fade: float, reduced: bool) -> void:
	var state := pose(build, burst_s, reduced)
	var scale := minf(screen.x / 1600.0, screen.y / 900.0)
	var centre := screen * 0.5 - Vector2(0, 106) * scale * float(state.lift)
	var alpha := fade * float(state.plate)
	var strike := float(state.strike)
	var light := FlashGuard.alpha(maxf(float(state.charge) * (1.0 - float(state.lift)), strike))
	canvas.draw_rect(Rect2(Vector2.ZERO, screen), Color(INK, 0.8 * alpha))
	canvas.draw_set_transform(centre, 0.0, Vector2.ONE * scale)
	glow(canvas, Vector2.ZERO, Vector2(760, 510), Color(Palette.ARC, 0.28 * alpha))
	glow(canvas, Vector2.ZERO, Vector2(445, 375) * (1.0 + 0.5 * strike), Color(GOLD, (0.48 + 0.44 * light) * alpha))
	if not reduced:
		_sparks(canvas, build, burst_s, alpha)
	var size := scale * (1.0 + 0.16 * strike - 0.06 * float(state.charge) * (1.0 - float(state.lift)))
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
		_caption(canvas, card, caption, scale, fade * minf(1.0, burst_s / 0.2))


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
	canvas.draw_arc(Vector2.ZERO, 183 + 308 * wave, 0, TAU, 96, Color(IVORY, (1.0 - wave) * strength), 6.0, true)
	for index in 48:
		var travel := land(burst_s, 0.0, 0.85 + 0.08 * (index % 7))
		var ray := Vector2.from_angle(index * 2.4) * Vector2(1.5, 1.0)
		var at := ray * (152 + travel * (148 + index % 9 * 32)) + Vector2.DOWN * 95 * burst_s * burst_s
		var tail := ray * (4.0 + (1.0 - travel) * 55.0) - Vector2.DOWN * 12 * burst_s
		canvas.draw_line(at, at - tail, Color(IVORY if index % 2 else GOLD, strength * (1.0 - travel * travel)), 3 + index % 4, true)


static func _caption(canvas: Control, card: Dictionary, origin: Vector2, scale: float, alpha: float) -> void:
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
	var name_at := left + Vector2.DOWN * 83 * scale
	var name_size := maxi(UiTokens.CAPTION, roundi(74 * scale))
	var name := String(card.name).to_upper()
	canvas.draw_string(words, left, card.stamp, HORIZONTAL_ALIGNMENT_CENTER, width, stamp_size, gold)
	canvas.draw_string_outline(title, name_at + Vector2.DOWN * 4, name, HORIZONTAL_ALIGNMENT_CENTER, width, name_size, 7, ink)
	canvas.draw_string(title, name_at, name, HORIZONTAL_ALIGNMENT_CENTER, width, name_size, Color(IVORY, alpha))
	canvas.draw_string(words, left + Vector2.DOWN * 139 * scale, card.verb, HORIZONTAL_ALIGNMENT_CENTER, width,
		maxi(UiTokens.CAPTION, roundi(34 * scale)), Color(Palette.LEDGER_CREAM, alpha))
