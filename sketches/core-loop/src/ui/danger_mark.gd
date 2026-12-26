extends Control

const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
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
# From this share of the ball's own depth on, the height of a danger counts whole.
const FULL_HEIGHT_AT := 0.5

var pointer := Vector2.ZERO
# Screen direction of the clear side, or zero when no arrow stands.
var way := Vector2.ZERO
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
	var out := Vector2.ZERO
	var box := Rect2()
	if cam != null and escape.has("source"):
		var source: Vector3 = escape["source"]
		var threshold := POINTER_HIDE_PX if _pointer_latched else POINTER_MIN_PX
		if not cam.is_position_behind(ball):
			var c := cam.unproject_position(ball).round()
			var r := roundf((cam.unproject_position(ball + cam.global_basis.x * Tuning.RADIUS) - c).length())
			var aside := Vector2(source.x - ball.x, source.z - ball.z).length() * r / Tuning.RADIUS
			_pointer_latched = aside >= threshold
			dir = source_dir(cam, ball, source) if _pointer_latched else (Vector2.UP if source.y >= ball.y else Vector2.DOWN)
			box = Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
			var clear: Vector3 = escape.get("dir", Vector3.ZERO)
			if clear != Vector3.ZERO:
				out = screen_dir(cam, ball, ball + clear * 3.0)
	else:
		_pointer_latched = false
	if dir != pointer or box != ball_box or out != way:
		pointer = dir
		way = out
		ball_box = box
		queue_redraw()


# The side of the ball a danger comes from on the screen. In view it is where the picture shows it. The nearer it comes to
# the lens and behind it, the less its height counts: one behind the lens and above the ball would seem to come from ahead.
# Nothing is divided by the depth, so nothing jumps where it passes the lens.
static func source_dir(cam: Camera3D, ball: Vector3, source: Vector3) -> Vector2:
	var to_lens := cam.global_transform.affine_inverse()
	var b := to_lens * ball
	var seen := clampf((to_lens * source).z / (FULL_HEIGHT_AT * b.z), 0.0, 1.0)
	var at := to_lens * Vector3(source.x, lerpf(ball.y, source.y, seen), source.z)
	# Both depths are negative in front of the lens.
	var out := Vector2(b.x * at.z - at.x * b.z, at.y * b.z - b.y * at.z)
	# One that the ball itself hides has no side in the picture: there the ground says it.
	var clear := smoothstep(0.0, 1.0, out.length() / maxf(absf(at.z) * Tuning.RADIUS, 0.01))
	return ground_dir(cam, ball, source).slerp(out.normalized(), clear) if out.length() > 0.001 else ground_dir(cam, ball, source)


# Where a world point lies from the ball, as a direction on the screen: up is ahead, down is behind.
static func ground_dir(cam: Camera3D, ball: Vector3, point: Vector3) -> Vector2:
	var forward := -cam.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.05:
		forward = cam.global_basis.y
		forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP)
	var to := point - ball
	var out := Vector2(to.dot(right), -to.dot(forward))
	return out.normalized() if out.length() > 0.05 else Vector2.DOWN


static func screen_dir(cam: Camera3D, ball: Vector3, source: Vector3) -> Vector2:
	if not cam.is_position_behind(source):
		var d := cam.unproject_position(source) - cam.unproject_position(ball)
		return d.normalized() if d.length() >= POINTER_MIN_PX else Vector2.ZERO
	var inv := cam.global_transform.affine_inverse()
	var off := inv * source - inv * ball
	var flat := Vector2(off.x, -off.y)
	return flat.normalized() if flat.length() > 0.01 else Vector2.DOWN


# The side the red comes from on the screen.
func side() -> Vector2:
	return pointer if pointer != Vector2.ZERO else Vector2.UP


# Red light closing in on the ball from the side the blow comes from. It touches as the blow lands.
func wedge() -> PackedVector2Array:
	if not shown() or not ball_box.has_area():
		return PackedVector2Array()
	var ball := ball_box.size.x * 0.5
	var dir := side()
	var tip := ball_box.get_center() + dir * lerpf(ball + REACH, ball * 0.96, run)
	var base := tip + dir * LENGTH
	var wide := dir.orthogonal() * HALF * lerpf(0.8, 1.3, run)
	return PackedVector2Array([tip, base + wide, base - wide])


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
