extends Control

const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WayOut := preload("res://src/combat/way_out.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")


# How far out the wedge starts, its length and half its width, in pixels.
const REACH := 96.0
const LENGTH := 46.0
const HALF := 17.0
# Two cream arrowheads on the clear side.
const ARROW := 15.0
const ARROW_GAP := float(UiTokens.GAP_XL)
const ARROW_INK := 9.0
const ARROW_LINE := 4.5
const POINTER_MIN_PX := 14.0
const POINTER_HIDE_PX := 8.0

var pointer := Vector2.ZERO
# Screen direction of the clear side, or zero when no arrow stands.
var way := Vector2.ZERO
var ball_box := Rect2()
var run := -1.0
var _pointer_latched := false
# Where the blow comes from and a point on the clear side.
var _source := Vector3.ZERO
var _clear := Vector3.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_run(value: float) -> void:
	var next := clampf(value, 0.0, 1.0) if value >= 0.0 else -1.0
	if next == run:
		return
	run = next
	queue_redraw()


func shown() -> bool:
	return run >= 0.0


func aim(cam: Camera3D, ball: Vector3, escape: Dictionary, velocity := Vector3.ZERO) -> void:
	var dir := Vector2.ZERO
	var out := Vector2.ZERO
	var box := Rect2()
	if cam != null and escape.has("source"):
		var source: Vector3 = escape["source"]
		_source = source
		var threshold := POINTER_HIDE_PX if _pointer_latched else POINTER_MIN_PX
		dir = _screen_dir_threshold(cam, ball, source, threshold)
		_pointer_latched = dir != Vector2.ZERO
		if not cam.is_position_behind(ball):
			var c := cam.unproject_position(ball).round()
			var r := roundf((cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS) - c).length())
			box = Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
			var clear: Vector3 = escape.get("dir", Vector3.ZERO)
			if clear != Vector3.ZERO and not WayOut.asks_back(clear, velocity):
				_clear = ball + clear * 3.0
				out = screen_dir(cam, ball, _clear)
	else:
		_pointer_latched = false
	if dir != pointer or box != ball_box or out != way:
		pointer = dir
		way = out
		ball_box = box
		queue_redraw()


static func screen_dir(cam: Camera3D, ball: Vector3, source: Vector3) -> Vector2:
	return _screen_dir_threshold(cam, ball, source, POINTER_MIN_PX)


static func _screen_dir_threshold(cam: Camera3D, ball: Vector3, source: Vector3, min_px: float) -> Vector2:
	if not cam.is_position_behind(source):
		var d := cam.unproject_position(source) - cam.unproject_position(ball)
		return d.normalized() if d.length() >= min_px else Vector2.ZERO
	var inv := cam.global_transform.affine_inverse()
	var off := inv * source - inv * ball
	var flat := Vector2(off.x, -off.y)
	return flat.normalized() if flat.length() > 0.01 else Vector2.DOWN


# Red light closing in on the ball from the side the blow comes from. It touches as the blow lands.
func wedge() -> PackedVector2Array:
	if not shown() or not ball_box.has_area():
		return PackedVector2Array()
	var ball := ball_box.size.x * 0.5
	var dir := pointer if pointer != Vector2.ZERO else Vector2.UP
	var tip := ball_box.get_center() + dir * lerpf(ball + REACH, ball * 0.96, run)
	var base := tip + dir * LENGTH
	var side := dir.orthogonal() * HALF * lerpf(0.8, 1.3, run)
	return PackedVector2Array([tip, base + side, base - side])


# What it takes up round the ball, the wedge first, then the arrowheads: the direction on the screen and the point in the world.
func sides() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_visible_in_tree() and not wedge().is_empty():
		out.append({"drawn": pointer if pointer != Vector2.ZERO else Vector2.UP, "at": _source})
		if way != Vector2.ZERO:
			out.append({"drawn": way, "at": _clear})
	return out


# The outlines of the arrowheads, inner one first.
func arrows() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if shown() and ball_box.has_area() and way != Vector2.ZERO:
		for i in 2:
			out.append(arrowhead(ball_box.get_center() + way * (ball_box.size.x * 0.5 + ARROW_GAP + ARROW * 1.5 * i), way, ARROW))
	return out


static func arrowhead(base: Vector2, dir: Vector2, size: float) -> PackedVector2Array:
	var side := dir.orthogonal() * size
	return PackedVector2Array([base + side, base + dir * size, base - side])


static func draw_arrowhead(canvas: CanvasItem, points: PackedVector2Array, scale_px := 1.0) -> void:
	canvas.draw_polyline(points, Color(UiTokens.INK, 0.7), ARROW_INK * scale_px, true)
	canvas.draw_polyline(points, Palette.LEDGER_CREAM, ARROW_LINE * scale_px, true)


func rect() -> Rect2:
	var box := Rect2()
	var points := wedge()
	for arrow in arrows():
		points.append_array(arrow)
	for point in points:
		box = box.expand(point) if box.has_area() else Rect2(point, Vector2.ONE)
	return box


func _draw() -> void:
	var red := wedge()
	if red.is_empty():
		return
	var mid := (red[0] + red[1] + red[2]) / 3.0
	var spill := PackedVector2Array()
	for point in red:
		spill.append(mid + (point - mid) * 1.45)
	draw_colored_polygon(spill, Color(Palette.HAZARD, 0.25))
	draw_colored_polygon(red, Color(Palette.HAZARD, lerpf(0.6, 1.0, run)))
	for arrow in arrows():
		draw_arrowhead(self, arrow)
