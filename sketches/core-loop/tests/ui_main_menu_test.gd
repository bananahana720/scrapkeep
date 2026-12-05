extends SceneTree

const Game := preload("res://src/game.gd")
const Screens := preload("res://src/ui/screens.gd")
const T := preload("res://tests/support/t.gd")
const Comfort := preload("res://src/core/comfort.gd")
const Frames := preload("res://tests/support/frames.gd")

var _t := T.new("ui_main_menu_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await Frames.wait(process_frame, 3)
	var screens = game.screens
	screens.prologue_enabled = false
	game.ctx.calm = true
	screens._on_flow_changed("title")
	_t.check("the name stamps in", screens._stamp_tween != null and screens._stamp_tween.is_valid())
	await Frames.wait(process_frame, 2)
	var order: Array = screens._actions.get_children().map(func(b): return b.action)
	_t.eq("the fresh menu's buttons, in order", order, ["start", "camp", "settings", "help", "achievements", "quit"])
	_t.eq("the primary reads Play", screens.button_for("start").text, "Play")
	_t.check("Play is the primary button", screens.button_for("start").has_meta("primary"))
	var quit: Button = screens.button_for("quit")
	_t.check("Quit is on Esc", quit != null and quit.key == "key_esc" and quit.text == "Quit")
	_t.eq("the title reads SCRAPKEEP", screens._title.text, Screens.TITLE)
	_t.check("the title shows the drawn wordmark", screens._wordmark.visible and screens._wordmark.texture != null
		and screens._wordmark.get_parent() == screens._title)
	_t.eq("the label draws no glyphs of its own", screens._title.get_theme_color("font_color"), Color.TRANSPARENT)
	_t.check("the wordmark stays inside the label", screens._title.get_global_rect().encloses(screens._wordmark.get_global_rect()),
		"%s in %s" % [screens._wordmark.get_global_rect(), screens._title.get_global_rect()])
	_t.check("the band starts below the wordmark", screens._veil.anchor_top > 0.0 and screens._veil.anchor_top < 0.5,
		str(screens._veil.anchor_top))
	_t.eq("the ready line names the launch set, the open pilots and the run's stages", screens.ready_line(1234),
		"SCRAPKEEP_MENU_READY ms=1234 profile=default pilots=1/6 stages=6")

	screens._stamp_tween.custom_step(Screens.STAMP_TIME + 0.2)
	await Frames.wait(process_frame, 1)
	_t.near("the name rests straight", screens._title.rotation, 0.0, 0.001)
	_t.near("the name rests at full size", screens._title.scale.x, 1.0, 0.001)

	game.flow.press_start()
	await Frames.wait(process_frame, 3)
	_t.eq("Play opens pilot select", game.flow.state_name(), "class_select")

	Comfort.reduced_motion = true
	game.flow.show_title()
	await Frames.wait(process_frame, 2)
	_t.check("reduced motion shows the name at rest at once", screens._title.scale == Vector2.ONE and screens._title.rotation == 0.0,
		"rotation %s scale %s" % [screens._title.rotation, screens._title.scale])
	Comfort.reduced_motion = false
	game.free()
	quit(_t.verdict())
