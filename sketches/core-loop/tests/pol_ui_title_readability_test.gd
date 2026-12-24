extends SceneTree

const Game := preload("res://src/game.gd")
const Companion := preload("res://src/core/companion.gd")
const Makers := preload("res://src/ui/makers.gd")
const TitleSign := preload("res://src/ui/title_sign.gd")
const T := preload("res://tests/support/t.gd")
var _t := T.new("pol_ui_title_readability_test")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = "user://title-readable-%d.json" % get_instance_id()
	root.add_child(game)
	await process_frame
	game.screens._tween.custom_step(1.0)
	var screens = game.screens
	var veil: ColorRect = screens._veil
	var column: Control = screens._content
	var buttons: Container = screens._actions
	_t.check("the right half of the stage stays clear", veil.anchor_right <= 0.5 and column.anchor_right <= 0.5)
	game.ctx.profile.set_companion(Companion.with_piece({}, "escape_vent"))
	screens.prologue_enabled = false
	game.flow.press_start()
	game.flow.choose_class(0)
	await process_frame
	game.flow.show_title()
	_t.eq("saved title includes every action", buttons.get_child_count(), 8)
	for frame in 24:
		await process_frame
	for pixels in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]:
		root.size = pixels
		root.content_scale_size = pixels
		for frame in 3:
			await process_frame
		var limit := Rect2(0.0, 0.0, pixels.x * 0.5, pixels.y)
		var prev := 0.0
		for child in column.get_children():
			if child.visible:
				var bounds: Rect2 = child.get_global_rect()
				_t.check("title contents fit without covering each other at %s" % pixels, limit.encloses(bounds) and bounds.position.y >= prev, str(bounds))
				prev = bounds.end.y
		var first: Rect2 = buttons.get_child(0).get_global_rect()
		prev = first.position.y
		for button in buttons.get_children():
			var rect: Rect2 = button.get_global_rect()
			_t.check("one aligned choice per row at %s" % pixels, rect.position.y >= prev and rect.position.x == first.position.x and rect.size.x == first.size.x and limit.encloses(rect), str(rect))
			prev = rect.end.y
	# The words are printed on plates of their own, so the stage behind them never counts.
	for piece in ["plate", "plate_b", "plate_c"]:
		var ratio := (_plate_light(piece) + 0.05) / (_luminance(Makers.PRINT) + 0.05)
		_t.check("title ink contrast is at least 4.5 on the darkest tenth of %s" % piece, ratio >= 4.5, str(ratio))
	game.screens.toggle_help()
	_t.eq("help restores full backdrop", veil.anchor_right, 1.0)
	game.screens.toggle_help()
	_t.check("help back reveals stage again", veil.anchor_right <= 0.5)
	game.screens.toggle_camp()
	_t.eq("camp restores full backdrop", veil.anchor_right, 1.0)
	game.screens.toggle_camp()
	_t.check("leaving the camp restores the title layout", veil.anchor_right <= 0.5, str(veil.anchor_right))
	game.flow.press_start()
	_t.eq("class cards keep full backdrop", veil.anchor_right, 1.0)
	game.flow.store.clear()
	game.free()
	quit(_t.verdict())

# The light of a resting plate where its word is printed: nine in ten points there are brighter.
func _plate_light(piece: String) -> float:
	var image := Makers.picture(piece).get_image()
	if image.is_compressed():
		image.decompress()
	var tone := TitleSign.Row.plate_tone()
	var points := []
	for y in 12:
		for x in 40:
			var c := image.get_pixel(int(image.get_width() * lerpf(0.30, 0.85, x / 39.0)), int(image.get_height() * lerpf(0.38, 0.62, y / 11.0)))
			points.append(_luminance(Color(minf(1.0, c.r * tone.r), minf(1.0, c.g * tone.g), minf(1.0, c.b * tone.b))))
	points.sort()
	return points[points.size() / 10]


func _luminance(c: Color) -> float:
	var linear := c.srgb_to_linear()
	return linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722
