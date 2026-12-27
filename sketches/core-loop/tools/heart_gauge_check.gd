extends SceneTree

# Draws the health gauge and measures the picture: whoever sees it without having learnt it must see how much is left.
# A full gauge has nothing dark on its face, the first scratch shows, the light part shrinks with the health and from
# the top, and red is there only when little is left, down to the last bit of life. Needs a screen; GPU-less machines take xvfb-run and --rendering-driver opengl3.
#   godot --path . -s tools/heart_gauge_check.gd

const GaugeFace := preload("res://src/ui/instruments/gauge_face.gd")
const Reading := preload("res://src/ui/instruments/instrument_reading.gd")
const RIM := 160.0
# In rims: inside the bezel's shadow, clear of the glint on the glass.
const FACE := 0.70
const STEPS: Array[float] = [1.0, 0.99, 0.95, 0.8, 0.6, 0.4, 0.2, 0.03, 0.01]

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
		push_error("heart_gauge_check draws, so it needs a screen")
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
		print("health %.2f: light %.3f, dark %.3f, red %.3f, light in the upper half %.2f" % [health, seen.light, seen.dark, seen.red, seen.upper])
		if health == 1.0:
			# Only the line round the window is dark.
			dark_when_full = seen.dark
			check(seen.dark < 0.08, "a full gauge has something dark on its face, which reads as lost health")
		else:
			check(seen.dark > dark_when_full + 0.01, "nothing is missing at %.2f" % health)
		if health < 1.0 and health >= Reading.LOW:
			check(seen.light < light_before - 0.005, "less health does not show as a smaller light part at %.2f" % health)
		if health == 0.8:
			check(seen.light > seen.dark * 2.0, "at four fifths the light part does not outweigh the dark one")
		if health == 0.4:
			# The pale line round the empty part is light too.
			check(seen.upper < 0.35, "the gauge does not run empty from the top")
		check((seen.red > 0.002) == (health < Reading.LOW), "red shows at %.2f" % health if health >= Reading.LOW else "no red when little is left")
		light_before = seen.light
	print("heart_gauge_check: ", "PASS" if _failed == 0 else "FAIL %d" % _failed)
	quit(0 if _failed == 0 else 1)


# Shares of the face that are light, dark and red, and how much of the light lies in the upper half.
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
	var out := {"light": 0.0, "dark": 0.0, "red": 0.0, "upper": 0.0}
	var all := 0.0
	var reach := int(RIM * FACE)
	for y in range(-reach, reach):
		for x in range(-reach, reach):
			if Vector2(x, y).length() > reach:
				continue
			all += 1.0
			var c := picture.get_pixel(int(middle.x) + x, int(middle.y) + y)
			if c.r > 0.6 and c.g < c.r * 0.5:
				out.red += 1.0
			elif c.v > 0.75 and c.s < 0.25:
				out.light += 1.0
				if y < 0:
					out.upper += 1.0
			elif c.v < 0.32:
				out.dark += 1.0
	out.upper /= maxf(1.0, out.light)
	for key: String in ["light", "dark", "red"]:
		out[key] /= all
	return out
