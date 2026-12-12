extends SceneTree

const Game := preload("res://src/game.gd")
const Companion := preload("res://src/core/companion.gd")
const Palette := preload("res://src/core/palette.gd")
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
		var shade := veil.get_child(0) as TextureRect if veil.get_child_count() else null
		var backing := Color.TRANSPARENT
		if shade and shade.texture is GradientTexture2D:
			backing = shade.texture.gradient.sample(first.end.x / shade.size.x)
		var worst := Color.WHITE.lerp(backing, backing.a)
		for ink in [Palette.AMBER, Palette.SAND, Color.WHITE]:
			var ratio := (_luminance(ink) + 0.05) / (_luminance(worst) + 0.05)
			_t.check("title ink contrast is at least 4.5 over brightest stage", ratio >= 4.5, str(ratio))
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

func _luminance(c: Color) -> float:
	var linear := c.srgb_to_linear()
	return linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722
