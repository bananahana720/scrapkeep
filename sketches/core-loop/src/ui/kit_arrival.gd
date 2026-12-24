extends Control

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const KitArt := preload("res://src/ui/kit_art.gd")
const Makers := preload("res://src/ui/makers.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")


const PRIZE := preload("res://assets/ui/kit_prize.svg")
const MINT := Color("88ffdc")
const LIFT := 0.16
const SPLIT := 0.32
const SETTLE := 0.61
const SEAL := 86.0
# At the ends of a fade, single-precision canvas coordinates can collapse a spark to a line.
const MIN_LIGHT := 0.025

var elapsed := SETTLE
var origin := Vector2.ZERO
var _centre := Vector2.ZERO


func _init() -> void:
	accessibility_name = "Paused"
	custom_minimum_size = Vector2(320, 70)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1


func launch(player) -> void:
	var view := get_viewport()
	var screen := view.get_visible_rect()
	_centre = screen.get_center()
	origin = _centre + Vector2.DOWN * screen.size.y * 0.15
	var camera := view.get_camera_3d()
	if player != null and camera != null:
		var ball: Vector3 = player.shown_position()
		if not camera.is_position_behind(ball):
			var point := camera.unproject_position(ball)
			if screen.has_point(point):
				origin = point
	elapsed = SETTLE if UiTokens.reduced_motion else 0.0
	modulate.a = 1.0
	queue_redraw()


func advance(delta: float) -> void:
	if elapsed < SETTLE:
		elapsed = SETTLE if UiTokens.reduced_motion else minf(SETTLE, elapsed + delta)
		queue_redraw()


func opening() -> bool:
	return elapsed < SETTLE


func spread() -> float:
	return clampf(inverse_lerp(SPLIT, SETTLE, elapsed), 0.0, 1.0)


func _draw() -> void:
	var seat := size * 0.5
	var at := seat
	var side := SEAL
	if opening():
		var local := get_global_transform_with_canvas().affine_inverse()
		var start := local * origin
		var mid := local * _centre
		var rise := clampf(elapsed / LIFT, 0.0, 1.0)
		var lift := 1.0 - pow(1.0 - rise, 3.0)
		var deal := smoothstep(SPLIT, SETTLE, elapsed)
		at = start.lerp(mid, lift).lerp(seat, deal)
		side = lerpf(lerpf(40.0, 197.0, lift) + 22.0 * sin(PI * rise), SEAL, deal)
		if 1.0 - deal >= MIN_LIGHT:
			_burst(start, at, side, deal)
	var rect := Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	if Makers.cards != "":
		_brass(rect)
		return
	if spread() > 0.3:
		_rails(seat, smoothstep(0.3, 1.0, spread()))
	# Keep a subtle warm workshop beacon glow behind the settled prize medallion.
	var halo_a := 0.42 if not opening() else lerpf(0.75, 0.42, spread())
	var halo_r := side * (0.95 if not opening() else lerpf(1.25, 0.95, spread()))
	draw_texture_rect(KitArt.GLOW, Rect2(at - Vector2.ONE * halo_r, Vector2.ONE * halo_r * 2.0), false,
		Color(Palette.SODIUM, FlashGuard.alpha(halo_a)))
	var ring_r := side * 0.54
	var ring_pts := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0 + PI / 12.0
		ring_pts.append(at + Vector2.from_angle(a) * ring_r)
	ring_pts.append(ring_pts[0])
	draw_colored_polygon(ring_pts.slice(0, 12), Color(Palette.CHARCOAL, 0.88))
	draw_polyline(ring_pts, Color(Palette.SODIUM, 0.88 if not opening() else lerpf(1.0, 0.88, spread())), 2.5, true)
	draw_texture_rect(PRIZE, rect, false)
	if opening() and elapsed > 0.08 and elapsed < SPLIT:
		var lit := sin(PI * inverse_lerp(0.08, SPLIT, elapsed))
		if lit < MIN_LIGHT:
			return
		var origin_px := at - Vector2(0.26, 0.265) * side
		var glow := Vector2.ONE * (0.36 * side * lit)
		draw_texture_rect(KitArt.GLOW, Rect2(origin_px - glow, glow * 2.0), false, Color(Palette.SODIUM, FlashGuard.alpha(lit)))
		for i in 4:
			var arm := Vector2.from_angle(PI * i * 0.5 + 0.21)
			var wing := arm.orthogonal() * 5.5 * lit
			var tip := origin_px + arm * side * (0.28 if i % 2 == 1 else 0.42) * lit
			draw_colored_polygon(PackedVector2Array([origin_px - wing, tip, origin_px + wing]), Color(Palette.LEDGER_CREAM, FlashGuard.info(lit)))


func _burst(start: Vector2, at: Vector2, side: float, deal: float) -> void:
	var impact := 1.0 - smoothstep(0.04, 0.28, elapsed)
	var fade := 1.0 - deal
	# World-anchored vertical beacon shaft connecting the pickup ball to the rising seal.
	if fade >= MIN_LIGHT:
		var col_w := lerpf(28.0, 9.0, deal)
		var top_y := minf(at.y - 340.0, start.y - 520.0)
		var shaft_a := FlashGuard.alpha(0.5 * fade)
		draw_colored_polygon(PackedVector2Array([
			Vector2(start.x - col_w, start.y),
			Vector2(start.x + col_w, start.y),
			Vector2(start.x + col_w * 0.35, top_y),
			Vector2(start.x - col_w * 0.35, top_y),
		]), Color(Palette.SODIUM, shaft_a))
		draw_colored_polygon(PackedVector2Array([
			Vector2(start.x - col_w * 0.42, start.y),
			Vector2(start.x + col_w * 0.42, start.y),
			Vector2(start.x + col_w * 0.14, top_y),
			Vector2(start.x - col_w * 0.14, top_y),
		]), Color(Palette.LEDGER_CREAM, FlashGuard.alpha(0.65 * fade)))
		var anchor_r := 32.0 + 18.0 * (1.0 - impact)
		draw_arc(start, anchor_r, 0.0, TAU, 40, Color(Palette.SODIUM, FlashGuard.info(0.75 * fade)), 3.0, true)
		draw_arc(start, anchor_r * 0.56, 0.0, TAU, 32, Color(MINT, FlashGuard.info(0.65 * fade)), 2.5, true)
	var radius := side * 1.62
	var light := Rect2(at - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius)
	draw_texture_rect(KitArt.GLOW, light, false, Color(Palette.SODIUM, FlashGuard.alpha(0.72 * fade)))
	draw_texture_rect(KitArt.GLOW, light.grow(-side * 0.35), false, Color(MINT, FlashGuard.alpha(0.65 * fade)))
	if impact >= MIN_LIGHT:
		var ray := Vector2(20.0 * impact, 0)
		var head := at + Vector2.UP * 420.0 * impact
		for sign_x in [-1.0, 1.0]:
			var offset := Vector2.RIGHT * 52.0 * float(sign_x) * (1.4 - impact)
			var beam := at + offset + Vector2.UP * 310.0 * impact
			var gold := Color(Palette.SODIUM if sign_x > 0 else MINT, FlashGuard.alpha(impact * 0.72))
			draw_colored_polygon(PackedVector2Array([beam, at + offset * 0.65, at + offset * 1.45]), gold)
		draw_colored_polygon(PackedVector2Array([head, at - ray, at + ray]), Color(MINT, FlashGuard.alpha(impact)))
		draw_line(start, at, Color(Palette.SODIUM, FlashGuard.info(impact * 0.9)), 12.0 * impact + 2.0, true)
		draw_line(start, head, Color(Palette.LEDGER_CREAM, FlashGuard.info(impact)), 5.0, true)
		var ring := 24.0 + 210.0 * (1.0 - impact)
		draw_arc(start, ring, 0.0, TAU, 60, Color(Palette.SODIUM, FlashGuard.info(impact)), 8.0 * impact + 1.0, true)
	var wave := 1.0 - pow(1.0 - clampf(elapsed / 0.43, 0.0, 1.0), 3.0)
	var r := 49.0 + 104.0 * wave + 205.0 * deal
	draw_arc(at, r * 0.86, 0.0, TAU, 48, Color(Palette.SODIUM, FlashGuard.info(0.45 * fade)), 2.5, true)
	for i in 8:
		var a := i * TAU / 8.0 + 1.2 * wave
		draw_arc(at, r, a, a + 0.58, 10, Color(MINT, FlashGuard.info(0.78 * fade)), 3.0, true)
	for i in 30:
		var aim := Vector2.from_angle(TAU * (i + 0.17 * (i % 4)) / 30.0)
		var offset := (i * 17 % 13) / 12.0
		var tip := at + aim * (r + wave * (22.0 + 131.0 * offset))
		var wing := aim.orthogonal() * (2.0 + 5.0 * offset) * fade
		var tail := tip - aim * (12.0 + 55.0 * (impact + deal)) * (0.5 + offset)
		var ink := Palette.LEDGER_CREAM if i % 3 == 0 else Palette.SODIUM if i % 3 == 1 else MINT
		draw_colored_polygon(PackedVector2Array([tail, tip - wing, tip + aim * 12.0, tip + wing]), Color(ink, FlashGuard.info(fade)))


# The prize as the workshop hands it out: a brass tag with the step up struck into it.
func _brass(rect: Rect2) -> void:
	var tag := Rect2(rect.position + rect.size * Vector2(0.0, 0.13), rect.size * Vector2(1.0, 0.74))
	Makers.draw(self, "tag", tag)
	var middle := tag.get_center()
	var wide := tag.size.x * 0.20
	for row: float in [-0.10, 0.14]:
		var peak := middle + Vector2(0.0, tag.size.y * (row - 0.10))
		var line := PackedVector2Array([peak + Vector2(-wide, wide * 0.72), peak, peak + Vector2(wide, wide * 0.72)])
		draw_polyline(line * Transform2D(0.0, Vector2(0.0, -1.5)), Color(1.0, 0.93, 0.70, 0.6), tag.size.y * 0.10, true)
		draw_polyline(line, Makers.PRINT, tag.size.y * 0.10, true)


func _rails(at: Vector2, t: float) -> void:
	if t < MIN_LIGHT:
		return
	var edge := Color(Palette.SODIUM, 0.92 * t)
	var sub := Color(Palette.COPPER, 0.72 * t)
	for side in [-1.0, 1.0]:
		var near: Vector2 = at + Vector2(side * 52.0, 0)
		var end: Vector2 = near + Vector2(side * 168.0 * t, 0)
		draw_line(near, end, edge, 2.5, true)
		draw_line(near + Vector2.DOWN * 6, near.lerp(end, 0.72) + Vector2.DOWN * 6, sub, 2.0, true)
		draw_colored_polygon(PackedVector2Array([end + Vector2.LEFT * 7, end + Vector2.DOWN * 6, end + Vector2.RIGHT * 7, end + Vector2.UP * 6]), edge)
	# Subtle center pointer linking the prize medallion down to the cards below.
	var drop := at + Vector2.DOWN * 50.0
	var tip := drop + Vector2.DOWN * 16.0 * t
	draw_colored_polygon(PackedVector2Array([drop + Vector2(-7, 0), drop + Vector2(7, 0), tip]), edge)
