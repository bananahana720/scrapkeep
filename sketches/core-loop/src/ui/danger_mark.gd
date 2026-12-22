extends Control

const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")


# How far out the wedge starts, its length and half its width, in pixels.
const REACH := 96.0
const LENGTH := 46.0
const HALF := 17.0
const POINTER_MIN_PX := 14.0
const POINTER_HIDE_PX := 8.0

var pointer := Vector2.ZERO
var ball_box := Rect2()
var run := -1.0
var _pointer_latched := false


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


func aim(cam: Camera3D, ball: Vector3, escape: Dictionary) -> void:
	var dir := Vector2.ZERO
	var box := Rect2()
	if cam != null and escape.has("source"):
		var source: Vector3 = escape["source"]
		var threshold := POINTER_HIDE_PX if _pointer_latched else POINTER_MIN_PX
		dir = _screen_dir_threshold(cam, ball, source, threshold)
		_pointer_latched = dir != Vector2.ZERO
		if not cam.is_position_behind(ball):
			var c := cam.unproject_position(ball).round()
			var r := roundf((cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS) - c).length())
			box = Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	else:
		_pointer_latched = false
	if dir != pointer or box != ball_box:
		pointer = dir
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


func rect() -> Rect2:
	var box := Rect2()
	for point in wedge():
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
