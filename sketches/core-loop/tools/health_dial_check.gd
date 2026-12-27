extends SceneTree

# Draws the health dial and measures the picture: whoever sees it without having learnt it must see how much is left.
# A full dial has nothing dark on its face, the light part of the scale shrinks with the health, and under the ends of the
# scale stand an empty heart (low) and a full one. Needs a screen; machines without a GPU take xvfb-run and
# --rendering-driver opengl3.
#   godot --path . -s tools/health_dial_check.gd

const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const RIM := 160.0
# In rims: inside the bezel's shadow.
const FACE := 0.70
const STEPS: Array[float] = [1.0, 0.95, 0.8, 0.6, 0.4, 0.2, 0.05]
# In rims from the middle: the middle of each sign, and how large a piece of it is looked at.
const LOW_AT := Vector2(-0.485, 0.50)
const FULL_AT := Vector2(0.36, 0.42)
const SIGN_PIECE := 0.045

var _failed := 0
var _canvas := SubViewport.new()


func check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		push_error("FAIL: " + what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("health_dial_check draws, so it needs a screen")
		quit(2)
		return
	# A canvas of its own, so the window's size and stretch have no say.
	_canvas.size = Vector2i(500, 500)
	_canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_canvas)
	var light_before := INF
	var dark_when_full := 0.0
	for health in STEPS:
		var seen := await _measure(health)
		print("health %.2f: light %.3f, dark %.3f, low sign %.2f, full sign %.2f" % [health, seen.light, seen.dark, seen.low_sign, seen.full_sign])
		if health == 1.0:
			# Only the hand and the lines round the signs are dark.
			dark_when_full = seen.dark
			check(seen.dark < 0.12, "a full dial has something dark on its face, which reads as lost health")
		else:
			# The first few percent lie under the hand, which shows them itself.
			check(seen.dark > dark_when_full + 0.01 or health > 0.9, "nothing is missing at %.2f" % health)
			check(seen.light < light_before - 0.005, "less health does not show as a smaller light part at %.2f" % health)
		check(seen.full_sign > 0.95, "the sign under the full end is not a filled heart at %.2f" % health)
		check(seen.low_sign < 0.05, "the sign under the low end is not an empty heart at %.2f" % health)
		light_before = seen.light
	print("health_dial_check: ", "PASS" if _failed == 0 else "FAIL %d" % _failed)
	quit(0 if _failed == 0 else 1)


# Shares of the face that are light and dark, and how much of the middle of each sign is light.
func _measure(health: float) -> Dictionary:
	var face := GaugeFace.new(RIM)
	var reading := Reading.new()
	reading.reduced = true
	reading.set_health(health, 1.0, Vector2.ZERO, 0.0)
	# Cracks have their own look, and their own test.
	reading.crack = 0.0
	reading.swing(0.1)
	_canvas.add_child(face)
	face.show_reading(reading)
	for i in 4:
		await process_frame
	var picture := _canvas.get_texture().get_image()
	var middle := face.size * 0.5
	face.queue_free()
	return {"light": _share(picture, middle, FACE, _is_light), "dark": _share(picture, middle, FACE, _is_dark),
		"low_sign": _share(picture, middle + LOW_AT * RIM, SIGN_PIECE, _is_light),
		"full_sign": _share(picture, middle + FULL_AT * RIM, SIGN_PIECE, _is_light)}


static func _is_light(c: Color) -> bool:
	return c.v > 0.75 and c.s < 0.25


static func _is_dark(c: Color) -> bool:
	return c.v < 0.32


static func _share(picture: Image, middle: Vector2, rims: float, is_it: Callable) -> float:
	var reach := int(RIM * rims)
	var all := 0
	var hits := 0
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			if Vector2(x, y).length() > reach:
				continue
			all += 1
			if is_it.call(picture.get_pixel(int(middle.x) + x, int(middle.y) + y)):
				hits += 1
	return hits / float(all)
