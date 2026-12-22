extends SceneTree

const Game := preload("res://src/game.gd")
const Screens := preload("res://src/ui/screens.gd")
const UiTokens := preload("res://src/ui/ui_tokens.gd")
const Wordmark := preload("res://src/ui/wordmark.gd")
const T := preload("res://tests/support/t.gd")

# The main menu (decisions.tsv 2026-10-16 alpha-scope): a fresh title reads SCRAPKEEP and offers
# Play, Camp, Settings, Help, Achievements and Quit in that order; Play is the primary button and
# goes to pilot select; Quit sits on Esc; the name stamps in from a tilt and rests straight;
# reduced motion shows it at rest at once.

var _t := T.new("ui_main_menu_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _yard_and_plate() -> void:
	for hz in [60, 90, 120]:
		var play := Button.new()
		root.add_child(play)
		play.grab_focus()
		var plate := Wordmark.play_button(play, Color.WHITE, Color.BLACK)
		var yard := Wordmark.Sparks.new(true)
		var origin := yard.carriage_at()
		for tick in hz * 4:
			yard.advance(1.0 / hz)
			plate.breathe(1.0 / hz, false)
			if tick + 1 == roundi(hz * 0.3) or tick + 1 == roundi(hz * 2.7):
				_t.near("brass sweeps across Play every 2.4 seconds at %d Hz" % hz, plate.sheen(), 0.407, 0.001)
		var travel := yard.carriage_at() - origin
		_t.check("the hauler climbs clear of the wordmark at %d Hz" % hz, origin.y <= 130.0 and travel.x > 220.0 and travel.y < -40.0)
		plate.breathe(0.0, true)
		_t.eq("reduced motion parks the sheen at %d Hz" % hz, plate.sheen(), 0.0)
		play.disabled = true
		plate.breathe(0.3, false)
		_t.eq("disabled Play stays still at %d Hz" % hz, plate.sheen(), 0.0)
		yard.free()
		play.free()


func _run() -> void:
	root.size = Vector2i(1600, 900)
	_yard_and_plate()
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await _frames(3)
	var screens = game.screens
	screens.prologue_enabled = false
	game.ctx.calm = true
	screens._on_flow_changed("title")
	_t.check("the name stamps in", screens._stamp_tween != null and screens._stamp_tween.is_valid())
	await _frames(2)
	var order: Array = screens._actions.get_children().map(func(b): return b.action)
	_t.eq("the fresh menu's buttons, in order", order, ["start", "camp", "settings", "help", "achievements", "quit"])
	_t.eq("the primary reads Play", screens.button_for("start").text, "Play")
	_t.check("Play is the primary button", screens.button_for("start").has_meta("primary"))
	var quit: Button = screens.button_for("quit")
	_t.check("Quit is on Esc", quit != null and quit.key == "key_esc" and quit.text == "Quit")
	_t.eq("the title reads SCRAPKEEP", screens._title.text, Screens.TITLE)
	# W1-47: the name is drawn art laid inside the label, which keeps the word for screen readers.
	_t.check("the title shows the drawn wordmark", screens._wordmark.visible and screens._wordmark.texture != null
		and screens._wordmark.get_parent() == screens._title)
	_t.eq("the label draws no glyphs of its own", screens._title.get_theme_color("font_color"), Color.TRANSPARENT)
	_t.check("the wordmark stays inside the label", screens._title.get_global_rect().encloses(screens._wordmark.get_global_rect()),
		"%s in %s" % [screens._wordmark.get_global_rect(), screens._title.get_global_rect()])
	_t.check("Play rests under the name on the left", screens.button_for("start").position.y >= 0.0
		and screens._veil.anchor_right <= 0.5 and screens._veil.anchor_left == 0.0)
	_t.eq("the ready line names the launch set, the open pilots and the run's stages", screens.ready_line(1234),
		"SCRAPKEEP_MENU_READY ms=1234 profile=default pilots=1/7 stages=6")

	# Steps the stamp past its end on the tween's own clock, not the wall clock.
	screens._stamp_tween.custom_step(Screens.STAMP_TIME + 0.2)
	await _frames(1)
	_t.near("the name rests straight", screens._title.rotation, 0.0, 0.001)
	_t.near("the name rests at full size", screens._title.scale.x, 1.0, 0.001)

	var stage = game.presentation.title_stage
	game.set_meta(&"intro_hold", true)
	stage.intro_hold = true
	game.flow.show_title()
	await _frames(2)
	screens._process(0.2)
	var start: Button = screens.button_for("start")
	var logo := screens.find_child("Wordmark", true, false) as TextureRect
	var fitted_width := minf(logo.size.x, logo.size.y * logo.texture.get_size().aspect())
	_t.check("the name leads the invitation", fitted_width >= start.size.x * 1.9, "%s over %s" % [fitted_width, start.size.x])
	_t.check("only keyed Play is available before navigation", start.visible and start.key == "key_space" and not screens.button_for("camp").visible)
	_t.check("Play waits for the name", start.modulate.a == 0.0)
	var more := screens.find_child("MoreChoices", true, false) as Button
	_t.check("More and Play use the headline step and solid ink", more.get_theme_font_size("font_size") == UiTokens.HEADING
		and start.get_theme_font_size("font_size") == UiTokens.HEADING and more.get_theme_color("font_color").a == 1.0)
	screens.unseal_title(0.69)
	_t.check("the iris admits keyed Play without a second stamp", not logo.visible and start.modulate.a == 1.0 and start.key == "key_space")
	screens.unseal_title(1.0)
	var yard := screens.find_child("SpillwayHaul", true, false) as Control
	_t.check("the cable yard runs behind the compact title", yard.visible)
	_t.check("the live stamp takes over above both choices", logo.visible and more.modulate.a == 1.0 and start.scale.is_equal_approx(Vector2.ONE))
	game.flow.show_title()
	start = screens.button_for("start")
	await _frames(2)
	game.remove_meta(&"intro_hold")
	screens._process(0.17)
	_t.check("the whole keyed button springs forward", start.modulate.a == 1.0 and start.scale.x > 1.07 and start.scale.y < 1.04 and start.key == "key_space")
	screens._process(0.12)
	_t.check("Play settles without shifting the menu", start.scale.is_equal_approx(Vector2.ONE) and not screens.button_for("camp").visible)
	game.set_meta(&"intro_hold", true)
	start.grab_focus()
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = 0.16
	screens._input(stick)
	_t.check("stick drift does not open the menu", not screens.button_for("camp").visible)
	var down := InputEventKey.new()
	down.keycode = KEY_DOWN
	down.pressed = true
	screens._input(down)
	_t.check("opening the drawer clears the moving yard", not yard.visible)
	_t.check("navigation shows all choices without pulling away", screens.button_for("quit").visible and not stage.deck_opening()
		and start.modulate.a == 1.0 and screens.button_for("camp").has_focus() and is_equal_approx(stage.camera.fov, stage.COCKPIT_FOV))
	game.flow.show_title()
	screens.button_for("start").grab_focus()
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_DOWN
	pad.pressed = true
	screens._input(pad)
	_t.check("one pad step reaches Camp", screens.button_for("camp").has_focus())
	game.flow.show_title()
	game.screen_key(KEY_G)
	_t.check("settings shortcut opens without a disclosure over it", screens.settings_open() and not screens.find_child("MoreChoices", true, false).visible)
	screens.toggle_settings()
	_t.check("closing settings restores the full menu", screens.button_for("quit").visible)
	stage.release_intro()

	stage.intro_hold = true
	game.flow.show_title()
	screens._process(0.2)
	screens.button_for("start").grab_focus()
	var next := InputEventAction.new()
	next.action = &"ui_focus_next"
	next.pressed = true
	root.push_input(next, true)
	_t.check("scripted navigation during the reveal focuses Camp", screens.button_for("camp").has_focus())
	stage.release_intro()
	game.remove_meta(&"intro_hold")

	game.flow.press_start()
	await _frames(3)
	_t.eq("Play opens pilot select", game.flow.state_name(), "class_select")

	game.camera.reduced_motion = true
	game.set_meta(&"intro_hold", true)
	game.flow.show_title()
	await _frames(2)
	_t.check("reduced motion shows every choice immediately", screens.button_for("quit").visible and screens.button_for("quit").modulate.a == 1.0)
	_t.check("reduced motion hides the moving yard", not yard.visible)
	_t.check("reduced motion shows the name at rest at once", screens._title.scale == Vector2.ONE and screens._title.rotation == 0.0,
		"rotation %s scale %s" % [screens._title.rotation, screens._title.scale])
	game.free()
	quit(_t.verdict())
