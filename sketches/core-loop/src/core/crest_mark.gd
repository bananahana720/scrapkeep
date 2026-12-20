extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const PLATE := preload("res://assets/ui/crest_plate.svg")
const PORTRAITS := {
	"admirals_crest": preload("res://assets/ui/crest_brindle.svg"),
	"drill_crown": preload("res://assets/ui/crest_waking.svg"),
	"foremans_iris": preload("res://assets/ui/crest_mind.svg"),
}
const WING := preload("res://assets/ui/crest_wing.svg")
const GLOW := preload("res://assets/ui/crest_glow.svg")
const INK := Color("071923")
const GOLD := Color("ffcf71")
const IVORY := Color("fff1c7")
const SPAN := Vector2(980, 440)
const SHINE_SECONDS := 0.44
const PILOTS := {
	"sable": preload("res://assets/icons/cls_sable.svg"),
	"tarn": preload("res://assets/icons/cls_tarn.svg"),
	"cannon": preload("res://assets/icons/cls_cannon.svg"),
	"patch": preload("res://assets/icons/cls_patch.svg"),
	"rivet": preload("res://assets/icons/cls_rivet.svg"),
	"kest": preload("res://assets/icons/cls_kest.svg"),
	"tally": preload("res://assets/icons/cls_tally.svg"),
}


static func land(progress: float, start: float, span: float) -> float:
	return 1.0 - pow(1.0 - clampf((progress - start) / span, 0.0, 1.0), 3.0)


static func pose(build: float, burst_s: float, reduced: bool) -> Dictionary:
	var assembled := 1.0 if reduced or burst_s >= 0.0 else build
	var lift := 1.0 if reduced else land(burst_s, 0.0, 0.32)
	var strike := 0.0 if reduced or burst_s < 0.0 else 1.0 - land(burst_s, 0.0, 0.24)
	return {"plate": land(assembled, 0.0, 0.24), "portrait": land(assembled, 0.16, 0.2),
		"port": land(assembled, 0.34, 0.26), "starboard": land(assembled, 0.47, 0.26),
		"lift": lift, "strike": strike, "charge": smoothstep(0.68, 1.0, assembled)}


static func dock(screen: Vector2) -> Rect2:
	var size := SPAN * minf(screen.x / 1600.0, screen.y / 900.0) * 0.61
	return Rect2(screen * Vector2(0.5, 0.19) - size * 0.5, size)


static func crew_mark(canvas: Control, pilot: String) -> void:
	var scale := canvas.size.x / SPAN.x
	var centre := Vector2(canvas.size.x * 0.5, SPAN.y * scale * 0.5)
	_wing(canvas, centre, -scale, 1.0, 1.0)
	_wing(canvas, centre, scale, 1.0, 1.0)
	canvas.draw_set_transform(centre, 0.0, Vector2.ONE * scale)
	canvas.draw_texture_rect(PLATE, Rect2(-220, -220, 440, 440), false)
	canvas.draw_texture_rect(PILOTS[pilot], Rect2(-159, -159, 318, 318), false)
	canvas.draw_set_transform(Vector2.ZERO)


static func seal(canvas: Control, bounds: Rect2, shine_s: float, trophy: String) -> void:
	var centre := bounds.get_center()
	var scale := bounds.size.x / SPAN.x
	canvas.draw_set_transform(centre, 0.0, Vector2.ONE * scale)
	glow(canvas, Vector2.ZERO, Vector2(610, 350), Color(Palette.ARC, 0.32))
	glow(canvas, Vector2.ZERO, Vector2(387, 336), Color(GOLD, 0.57))
	emblem(canvas, centre, scale, pose(1.0, 1.0, true), 1.0, trophy)
	canvas.draw_set_transform(centre, 0.0, Vector2.ONE * scale)
	glint(canvas, Vector2(0, 170), shine_s, 1.0)
	glint(canvas, Vector2(-448, -106), shine_s - 0.12, 1.0)
	glint(canvas, Vector2(448, -106), shine_s - 0.12, 1.0)
	canvas.draw_set_transform(Vector2.ZERO)


static func emblem(canvas: Control, centre: Vector2, size: float, state: Dictionary, alpha: float, trophy: String) -> void:
	_wing(canvas, centre, -size, state.port, alpha)
	_wing(canvas, centre, size, state.starboard, alpha)
	var arrive := 1.0 - float(state.plate)
	canvas.draw_set_transform(centre, -0.92 * arrive, Vector2.ONE * size * (1.0 + 0.65 * arrive))
	canvas.draw_texture_rect(PLATE, Rect2(-220, -220, 440, 440), false, Color(Color.WHITE, alpha))
	var press := 1.0 - float(state.portrait)
	canvas.draw_set_transform(centre, 0.12 * press, Vector2.ONE * size * (1.0 + 0.85 * press))
	canvas.draw_texture_rect(PORTRAITS[trophy], Rect2(-180, -180, 360, 360), false, Color(Color.WHITE, alpha * (1.0 - press)))


static func _wing(canvas: Control, centre: Vector2, signed_size: float, lock: float, alpha: float) -> void:
	if lock <= 0.0:
		return
	var offset := Vector2(255 * signed_size, 68 * absf(signed_size)) * (1.0 - lock)
	canvas.draw_set_transform(centre + offset, signf(signed_size) * (1.0 - lock) * 0.28, Vector2(signed_size, absf(signed_size)))
	canvas.draw_texture_rect(WING, Rect2(106, -137, 384, 288), false, Color(Color.WHITE, alpha * lock))


static func glow(canvas: Control, at: Vector2, radius: Vector2, color: Color) -> void:
	canvas.draw_texture_rect(GLOW, Rect2(at - radius, radius * 2.0), false, color)


static func glint(canvas: Control, at: Vector2, elapsed: float, alpha: float) -> void:
	if elapsed <= 0.0 or elapsed >= 0.32:
		return
	var weight := sin(PI * elapsed / 0.32)
	var strength := FlashGuard.alpha(alpha * weight)
	glow(canvas, at, Vector2(112, 78) * weight, Color(GOLD, strength))
	glow(canvas, at, Vector2(140, 7) * weight, Color(IVORY, strength))
	glow(canvas, at, Vector2(6, 54) * weight, Color(Color.WHITE, strength))
