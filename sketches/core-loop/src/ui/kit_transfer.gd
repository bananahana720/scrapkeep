extends Control

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const UiDraw := preload("res://src/ui/ui_draw.gd")
const Makers := preload("res://src/ui/makers.gd")
const JobCard := preload("res://src/ui/job_card.gd")
const KitArt := preload("res://src/ui/kit_art.gd")


const DURATION := 0.46
const POP := 1.12
const LAND := 0.72
const BREAK_AT := 0.1
const BREAK_END := 0.55
const CUTS := [
	Vector2(0, 0), Vector2(0.24, 0), Vector2(0.36, 0), Vector2(0.67, 0), Vector2(0.91, 0),
	Vector2(1, 0), Vector2(1, 0.43), Vector2(1, 0.63), Vector2(1, 1), Vector2(0.78, 1),
	Vector2(0.44, 1), Vector2(0.33, 1), Vector2(0, 1), Vector2(0, 0.77), Vector2(0, 0.31),
]

var _source := Rect2()
var _socket := Rect2()
var _target := Rect2()
var _ball := Vector2.INF
var _rail := 0.0
var _picture: Texture2D
var _mark: Texture2D
var _ink := Color.WHITE
var _t := 0.0
var _part: Texture2D
var _family := {}
# The mark as the poster printed it. A node of its own because ink takes a shader.
var _print := TextureRect.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_print.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_print.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_print.material = Makers.woodcut(Makers.FLAP_INK)
	add_child(_print)
	hide()


func launch(card: Control, emblem: Dictionary, destination: Rect2, ball := Vector2.INF) -> float:
	var local := get_global_transform_with_canvas().affine_inverse()
	var from := local * card.get_global_transform_with_canvas()
	_source = from * Rect2(Vector2.ZERO, card.size)
	_socket = from * emblem.rect
	_target = local * destination if destination.has_area() else Rect2()
	_ball = local * ball if ball.is_finite() else Vector2.INF
	# Bank around the shell and enter the socket from the side closest to it.
	var centre := _ball.x if _ball.is_finite() else size.x * 0.5
	var side := -1.0 if _target.get_center().x < centre else 1.0
	_rail = clampf(centre + side * size.y * 0.4, _socket.size.x, maxf(_socket.size.x, size.x - _socket.size.x))
	_picture = emblem.get("picture")
	_mark = emblem.texture
	_ink = emblem.ink
	_part = emblem.get("part")
	_family = emblem.get("family", {})
	_print.texture = _mark
	_print.visible = Makers.cards != "" and not _family.is_empty() and _part == null
	if card.has_method("picture_rect") and Makers.cards != "" and not _family.is_empty():
		_socket = from * card.picture_rect()
	show()
	advance(0.0)
	# Before the HUD has sockets, the next deal follows the shards directly.
	return DURATION if _target.has_area() else DURATION * BREAK_END


func advance(progress: float) -> void:
	_t = progress if _target.has_area() else progress * BREAK_END
	if progress >= 1.0:
		hide()
	else:
		queue_redraw()


func _draw() -> void:
	if Makers.cards != "" and not _family.is_empty():
		_drop_part()
		return
	var pop := clampf(_t / 0.14, 0.0, 1.0)
	var centre := _source.get_center()
	var light := sin(PI * clampf(_t / 0.24, 0.0, 1.0))
	if light > 0.0:
		var panel := Rect2(centre - _source.size * 0.5 * lerpf(1.0, POP, pop), _source.size * lerpf(1.0, POP, pop))
		draw_texture_rect(KitArt.GLOW, panel.grow(62.0), false, Color(_ink, FlashGuard.alpha(light)))
		draw_rect(panel, Color(Palette.LEDGER_CREAM, FlashGuard.info(light)), false, 8.0)
	if _t < BREAK_AT:
		return
	var break_t := clampf(inverse_lerp(BREAK_AT, BREAK_END, _t), 0.0, 1.0)
	if break_t < 1.0:
		if _picture != null:
			_shatter(break_t)
		_burst(centre, break_t, _source.size.x * 0.85)
	if _ball.is_finite():
		_return_to_ball(centre)
	if not _target.has_area():
		return
	var end := _target.get_center()
	if _t < LAND:
		_fly(clampf((_t - 0.14) / (LAND - 0.14), 0.0, 1.0))
	else:
		draw_texture_rect(_mark, _target.grow(-1.5), false)
		_burst(end, (_t - LAND) / (1.0 - LAND), _target.size.x * 1.38)


# The part leaves its poster, drops into the ball, and turns up at its place in the display.
func _drop_part() -> void:
	const IN_BALL := 0.52
	var from := _socket.get_center()
	var ball := _ball if _ball.is_finite() else Vector2(size.x * 0.5, size.y * 0.72)
	var side := _socket.size.y
	if _t < IN_BALL:
		var u := _t / IN_BALL
		var fall := u * u * (2.2 - 1.2 * u)
		var hop := Vector2.UP * 70.0 * sin(minf(1.0, u * 1.6) * PI) * (1.0 - u)
		_thing(from.lerp(ball, fall) + hop, lerpf(side, 56.0, fall), 0.9 * u * signf(ball.x - from.x))
		return
	var ring := (_t - IN_BALL) / (1.0 - IN_BALL)
	if ring < 1.0:
		draw_arc(ball, 34.0 + 90.0 * ring, 0.0, TAU, 48, Color(Makers.FLAP_INK, FlashGuard.info(0.8 * (1.0 - ring))), 5.0 * (1.0 - ring) + 1.0, true)
	if _target.has_area():
		var u := smoothstep(0.0, 1.0, ring)
		var to := _target.get_center()
		_thing(ball.bezier_interpolate(ball + Vector2(0.0, -120.0), to + Vector2(0.0, -120.0), to, u), lerpf(56.0, _target.size.y, u), 0.0)


func _thing(at: Vector2, side: float, turn: float) -> void:
	draw_set_transform(at, turn, Vector2.ONE)
	var seat := Rect2(-Vector2.ONE * side * 0.5, Vector2.ONE * side)
	if _part != null:
		draw_texture_rect(_part, seat.grow(side * 0.08), false)
	else:
		draw_colored_polygon(JobCard.shape(_family.shape, Vector2.ZERO, side * 0.46), _family.ink)
		_print.size = Vector2.ONE * side * 0.72
		_print.pivot_offset = _print.size * 0.5
		_print.position = at - _print.pivot_offset
		_print.rotation = turn
	draw_set_transform(Vector2.ZERO)


func _return_to_ball(from: Vector2) -> void:
	const ARRIVE := 0.38
	if _t < ARRIVE:
		var u := clampf((_t - BREAK_AT) / (ARRIVE - BREAK_AT), 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var ctrl := from.lerp(_ball, 0.5) + Vector2.UP * 80.0
		var at := from.bezier_interpolate(ctrl, _ball + Vector2.UP * 55.0, _ball, e)
		var prev := at
		for i in range(1, 10):
			var back := maxf(0.0, e - 0.055 * i)
			var trail := from.bezier_interpolate(ctrl, _ball + Vector2.UP * 55.0, _ball, back)
			var taper := (10.0 - i) / 10.0
			draw_line(prev, trail, Color(Palette.SODIUM, FlashGuard.alpha(0.75 * taper)), 30.0 * taper, true)
			draw_line(prev, trail, Color(_ink, FlashGuard.alpha(0.85 * taper)), 14.0 * taper, true)
			draw_line(prev, trail, Color(Palette.LEDGER_CREAM, FlashGuard.info(taper)), 5.0 * taper, true)
			prev = trail
		var orb := 26.0 + 36.0 * sin(u * PI)
		draw_texture_rect(KitArt.GLOW, Rect2(at - Vector2.ONE * orb * 1.8, Vector2.ONE * orb * 3.6), false,
			Color(Palette.SODIUM, FlashGuard.alpha(0.88)))
		draw_circle(at, orb * 0.42, Color(Palette.LEDGER_CREAM, FlashGuard.info(0.95)))
	else:
		# Luminous burst settling directly onto the pilot's ball as control returns.
		var bt := clampf((_t - ARRIVE) / (1.0 - ARRIVE), 0.0, 1.0)
		var fade := 1.0 - bt * bt
		var bloom := 72.0 + 160.0 * (1.0 - pow(1.0 - bt, 3.0))
		draw_texture_rect(KitArt.GLOW, Rect2(_ball - Vector2.ONE * bloom, Vector2.ONE * bloom * 2.0), false,
			Color(Palette.SODIUM, FlashGuard.alpha(0.78 * fade)))
		draw_texture_rect(KitArt.GLOW, Rect2(_ball - Vector2.ONE * bloom * 0.65, Vector2.ONE * bloom * 1.3), false,
			Color(_ink, FlashGuard.alpha(0.72 * fade)))
		draw_arc(_ball, 28.0 + 150.0 * bt, 0.0, TAU, 56, Color(Palette.LEDGER_CREAM, FlashGuard.info(fade)), 6.0 * fade + 1.0, true)
		draw_arc(_ball, 18.0 + 106.0 * bt, 0.0, TAU, 48, Color(Palette.SODIUM, FlashGuard.info(0.85 * fade)), 4.0 * fade + 1.0, true)
		for i in 16:
			var aim := Vector2.from_angle(TAU * i / 16.0 + 0.1 * (i % 3))
			var dist := 34.0 + 148.0 * bt * (0.72 + 0.28 * ((i * 5 % 7) / 6.0))
			var tip := _ball + aim * dist
			var tail := tip - aim * (36.0 + 28.0 * fade)
			var wing := aim.orthogonal() * (3.5 * fade + 1.0)
			var spark_col := Palette.LEDGER_CREAM if i % 3 == 0 else Palette.SODIUM if i % 3 == 1 else _ink
			draw_colored_polygon(PackedVector2Array([tail, tip - wing, tip + aim * 10.0, tip + wing]),
				Color(spark_col, FlashGuard.info(fade)))


func _shatter(t: float) -> void:
	var stretch := _source.size / KitArt.SIZE * POP
	var size_px := KitArt.PICTURE.size * stretch
	var top := _source.get_center() + (KitArt.PICTURE.position - KitArt.SIZE * 0.5) * stretch
	var impact := Vector2(0.48, 0.54)
	var fade := 1.0 - t * t
	var shade := Color(Color.WHITE, fade)
	var colors := PackedColorArray([shade, shade, shade])
	for i in CUTS.size():
		var uv := PackedVector2Array([impact, CUTS[i], CUTS[(i + 1) % CUTS.size()]])
		var middle := (uv[0] + uv[1] + uv[2]) / 3.0
		var speed := 0.65 + 0.12 * (i * 5 % 7)
		var spin := (1.0 if i % 2 == 0 else -1.0) * t * speed
		var offset := (middle - impact) * size_px * t * speed + Vector2.DOWN * t * t * 98.0
		var pts := PackedVector2Array()
		for point in uv:
			var arm := (point - middle) * size_px
			pts.append(top + middle * size_px + offset + arm.rotated(spin) * (1.0 - t * 0.63))
		if _picture is AtlasTexture:
			# A polygon uses sheet UVs, unlike draw_texture_rect on an atlas tile.
			var tile := _picture as AtlasTexture
			for j in uv.size():
				uv[j] = (tile.region.position + uv[j] * tile.region.size) / tile.atlas.get_size()
			draw_polygon(pts, colors, uv, tile.atlas)
		else:
			draw_polygon(pts, colors, uv, _picture)
		draw_line(pts[0], pts[1], Color(_ink, fade), 2.5, true)


func _burst(at: Vector2, t: float, radius: float) -> void:
	var fade := 1.0 - t
	var r := radius * (1.0 - fade * fade)
	draw_arc(at, maxf(1.0, r), 0.0, TAU, 52, Color(_ink, FlashGuard.info(fade)), 3.0 + 5.0 * fade, true)
	for i in 18:
		var dir := Vector2.from_angle(TAU * i / 18.0 + 0.04 * (i % 4))
		var tip := at + dir * (r * (0.83 + 0.09 * (i * 3 % 7)))
		var base := tip - dir * radius * 0.41 * fade
		var side := dir.orthogonal() * (2.0 + 0.025 * radius * fade)
		draw_colored_polygon(PackedVector2Array([base, tip + side, tip + dir * 7.0, tip - side]),
			Color(_ink if i % 3 == 0 else Palette.SODIUM if i % 3 == 1 else Palette.LEDGER_CREAM, fade))


func _path(u: float) -> Vector2:
	var from := _source.get_center() + (_socket.get_center() - _source.get_center()) * POP
	var to := _target.get_center()
	return from.bezier_interpolate(Vector2(_rail, from.y - 130.0), Vector2(_rail, to.y + 35.0), to, u)


func _fly(t: float) -> void:
	var u := t * t * (3.0 - 2.0 * t)
	var at := _path(u)
	var prev := at
	for i in range(1, 9):
		var trail := _path(maxf(0.0, u - 0.043 * i))
		var taper := (9.0 - i) / 9.0
		draw_line(prev, trail, Color(_ink, 0.6 * taper), 24.0 * taper, true)
		draw_line(prev, trail, Color(Palette.LEDGER_CREAM, taper), 6.0 * taper, true)
		prev = trail
	var side := lerpf(_socket.size.x * POP, _target.size.x, u) + 36.0 * sin(t * PI)
	var rect := Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	draw_texture_rect(KitArt.GLOW, rect.grow(side * 0.65), false, Color(_ink, FlashGuard.info(0.68)))
	UiDraw.pill(self, rect, Palette.CHARCOAL, _ink)
	draw_texture_rect(_mark, rect.grow(-1.5), false)
