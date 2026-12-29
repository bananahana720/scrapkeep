extends Node

# Take input while main.tscn loads on one worker. Loading its interdependent scripts
# on separate workers can deadlock. Headless launches build synchronously so a
# frame-limited run cannot quit partway through a threaded load.

const AppShell := preload("res://src/core/app_shell.gd")
const BuildStamp := preload("res://src/core/build_stamp.gd")
# The drawn name (src/ui/wordmark.gd preloads nothing), so the card stamps the same name as the title.
const Wordmark := preload("res://src/ui/wordmark.gd")
const TitleReveal := preload("res://src/boot/title_reveal.gd")
const GAME_SCENE := "res://main.tscn"
const FONT_PATH := "res://assets/fonts/NotoSans-Bold.ttf"
# Palette.CHARCOAL and Palette.AMBER, copied: palette.gd pulls the material table with it.
const CHARCOAL := Color("242a28")
const AMBER := Color("e5a044")
const FADE_S := 0.58
# The fade waits for stage 1's ground behind the menu, at most this long, so the 3D park title is
# what the card fades onto.
const GROUND_WAIT_S := TitleReveal.OPEN_S + 0.04
# A loader-thread call into the RenderingServer that returns a value is thought to wait for the main
# thread's next frame, and at vsync a frame waits for the display (up to 16.7 ms a call). While
# the game loads it draws without vsync, capped at LOAD_FPS, and the project's
# vsync and frame cap come back at the hand-off, before the game's own setup runs. The 4080 read
# cold menu-ready at 7.8 to 8.3 s before the card and 9.6 to 10.2 s with it (scrapkeep#241).
const LOAD_FPS := 480

signal title_interactive(ms: int)
signal handed_off(game: Node)

var force_card := false
var force_sync := false
var close_handler := Callable()
var game_scene := GAME_SCENE

var _card: Control
var _reveal: TitleReveal
var _play: Button
var _play_plate: Wordmark.PlayPlate
var _sign: Control
var _status: Label
var _bar: ProgressBar
var _stamp: Label
var _loading := false
var _game: Node
var _start_wanted := false
var _closing := false
var _failed := false
var _ground_wait := 0.0
var _fade_started := false
# The window's vsync mode and Engine.max_fps from before the load, put back at the hand-off.
var _paced := {}


func _ready() -> void:
	name = "Boot"
	# The card fades over a paused tree too: Continue opens the kit pick, which pauses, and a card
	# that paused with it would stay over the screen for good.
	process_mode = Node.PROCESS_MODE_ALWAYS
	print(BuildStamp.line())
	var replay := AppShell.has_flag("--dev-replay")
	if replay or _use_card():
		# A close request in the middle of the load waits for it (_notification, _poll).
		get_tree().auto_accept_quit = false
		_build_card()
		_boot("boot_card")
		_announce_interactive.call_deferred()
		if replay:
			# Both renderers hand off on the same frame, with the real reveal and keyboard focus.
			await title_interactive
			await _add_game(load(game_scene))
		else:
			_unpace()
			ResourceLoader.load_threaded_request(game_scene, "", false)
			_loading = true
	else:
		_build_in_place.call_deferred()


func _use_card() -> bool:
	if force_sync or AppShell.has_flag("--boot-sync"):
		return false
	if force_card or AppShell.has_flag("--boot-card"):
		return true
	return not AppShell.headless()


# The synchronous path: the old main scene, built in place, /root/Game, the boot scene gone.
func _build_in_place() -> void:
	_add_game(load(game_scene))
	if not _failed:
		queue_free()


func _process(delta: float) -> void:
	if _game == null:
		if _loading:
			_poll()
		return
	_step_fade(delta)


func _poll() -> void:
	var state := ResourceLoader.load_threaded_get_status(game_scene)
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_loading = false
	_boot("boot_loaded")
	if state == ResourceLoader.THREAD_LOAD_LOADED:
		await _add_game(ResourceLoader.load_threaded_get(game_scene))
	else:
		push_warning("boot: threaded load of %s failed; loading it in place" % game_scene)
		await _add_game(load(game_scene))
	if _closing:
		_quit()


func _advance(task: String, completed: int, total: int) -> void:
	_bar.indeterminate = false
	_bar.max_value = total + 1
	_bar.value = completed + 1
	_status.text = task
	_boot(task)
	await get_tree().process_frame


func _unpace() -> void:
	_paced = {"vsync": DisplayServer.window_get_vsync_mode(), "max_fps": Engine.max_fps}
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = LOAD_FPS


func _repace() -> void:
	if _paced.is_empty():
		return
	DisplayServer.window_set_vsync_mode(_paced["vsync"])
	Engine.max_fps = _paced["max_fps"]
	_paced = {}


func _add_game(scene: PackedScene) -> void:
	_repace()
	if scene == null:
		_broken("%s did not load" % game_scene)
		return
	var game = scene.instantiate()
	if game.get_script() == null:
		game.free()
		_broken("the game script of %s did not load" % game_scene)
		return
	var tree := get_tree()
	var mode: int = game.process_mode
	if _card != null:
		game.set_meta(&"intro_hold", true)
		game.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(game)
	if _card != null:
		await game.prepare(_advance)
		_bar.value = _bar.max_value
		_bar.hide()
		_status.hide()
		var reduced: bool = game.reduced_motion_on() if game.has_method("reduced_motion_on") else (game.camera != null and game.camera.reduced_motion)
		var staged: bool = game.has_method("gameplay_ready") and not game.gameplay_ready()
		_reveal.ready_to_play(Wordmark.sign_active() or reduced or game.flow.continue_ready or game.flow.saved_run_cause != "" or staged)
		game.process_mode = mode
	_game = game
	tree.current_scene = _game
	get_tree().auto_accept_quit = true
	handed_off.emit(_game)
	_hand_over_input()
	if _start_wanted:
		_on_play()


# A build that cannot start. With no card (a headless launch, a test, a bot) it exits at once with
# code 1. With the card up the player is told, Play becomes Quit, and the exit code is 1 however
# they leave (the card still owns the window's close, _notification). SCRAPKEEP_BOOT_FAILED marks
# the failure in the log. The exit with no card does not pass through close_handler: there is no
# close to watch, and a broken build must never stay up.
func _broken(why: String) -> void:
	_failed = true
	push_error("boot: %s" % why)
	print("SCRAPKEEP_BOOT_FAILED %s" % why)
	if _card == null:
		get_tree().quit(1)
		return
	_status.text = "This build did not load. Quit, then install it again."
	_bar.hide()
	if _stamp != null:
		_stamp.visible = true
	_play.text = "Quit"
	_play.modulate.a = 1.0
	_play.disabled = false
	_play.focus_mode = Control.FOCUS_ALL
	_play.grab_focus()


# The card stops taking input the moment the game is up; a keyboard or pad focus on it goes to the
# real title's first entry, so one press never reaches both.
func _hand_over_input() -> void:
	if _card == null:
		return
	var had_focus := _play.has_focus() or _start_wanted
	_ignore_mouse(_card)
	_play.focus_mode = Control.FOCUS_NONE
	_play.release_focus()
	if had_focus and _game.get("screens") != null and _game.flow.state_name() == "title":
		var start = _game.screens.button_for("continue" if _game.flow.continue_ready else "start")
		if start != null:
			start.grab_focus()


# MOUSE_FILTER_IGNORE does not cascade: every control on the card lets clicks through to the title.
func _ignore_mouse(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)


func _step_fade(delta: float) -> void:
	if _card == null:
		return
	var reduced: bool = _game.reduced_motion_on() if _game.has_method("reduced_motion_on") else (_game.camera != null and _game.camera.reduced_motion)
	if _play_plate != null:
		_play_plate.breathe(delta, reduced)
	if _fade_started:
		return
	# A hitch must not shorten the wait: no frame counts for more than 1/30 s.
	_ground_wait += minf(delta, 1.0 / 30.0)
	var presentation = _game.get("presentation")
	var stage = presentation.get("title_stage") if presentation != null else null
	var opening: bool = stage != null and stage.deck_opening() and not reduced \
		and not _game.flow.continue_ready and _game.flow.saved_run_cause == "" and not _game.screens.overlay_open()
	if opening and _reveal.holding():
		return
	var terrain = _game.ctx.terrain if _game.get("ctx") != null else null
	var ground_up: bool = not opening or terrain == null or terrain.is_ready(1)
	if not ground_up and _ground_wait < GROUND_WAIT_S:
		return
	_fade_started = true
	var tween := create_tween()
	if opening and stage.is_processing():
		tween.tween_method(_open_deck, 0.0, 1.0, FADE_S)
	else:
		tween.tween_property(_card, "modulate:a", 0.0, 0.18)
	tween.finished.connect(_fade_done)


func _open_deck(progress: float) -> void:
	var presentation = _game.get("presentation")
	var stage = presentation.get("title_stage") if presentation != null else null
	if stage == null:
		return
	if not stage.deck_opening():
		progress = 1.0
	stage.unseal_deck(progress)
	_reveal.unseal(progress)
	if _sign != null:
		_sign.visible = progress < 1.0
		_sign.modulate.a = 1.0 - smoothstep(0.0, 1.0, progress)
	_game.screens.unseal_title(progress)


# The card is gone from the player's eye: the 3D title's opening may now play (title_stage.gd).
func _fade_done() -> void:
	_boot("card_clear")
	_release_intro()
	queue_free()


# _exit_tree only clears the hold (play=false): a card freed early or a quit mid-fade must not start
# an opening that was never seen, which would mark it shown and save the profile.
func _release_intro(play := true) -> void:
	if _game == null or not is_instance_valid(_game):
		return
	_game.remove_meta(&"intro_hold")
	var presentation = _game.get("presentation")
	var stage = presentation.get("title_stage") if presentation != null else null
	if stage == null or not is_instance_valid(stage):
		return
	if play:
		stage.release_intro()
	else:
		stage.intro_hold = false


func _exit_tree() -> void:
	_repace()
	_release_intro(false)


# A test sets close_handler to see the close without ending its process.
func _quit() -> void:
	if close_handler.is_valid():
		close_handler.call()
	else:
		get_tree().quit(1 if _failed else 0)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	# A close in the middle of the threaded load waits for it, a frame at a time (_poll).
	if _card != null and _game == null and not _failed:
		_closing = true
	else:
		_quit()


# The card takes input from its first drawn frame; the line is for the release gate.
func _announce_interactive() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if _play.focus_mode != Control.FOCUS_NONE:
		_play.grab_focus()
	var ms := Time.get_ticks_msec()
	print("SCRAPKEEP_TITLE_INTERACTIVE ms=%d" % ms)
	title_interactive.emit(ms)


func _unhandled_input(event: InputEvent) -> void:
	if _card == null or _game != null or _failed or _start_wanted or _play == null or _play.disabled:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		_on_play()


func _on_play() -> void:
	if _failed:
		_quit()
		return
	if _game != null:
		# Play was offered before we knew whether there was a run to resume.
		var flow = _game.flow
		if flow != null and flow.state_name() == "title" and not flow.continue_ready and flow.saved_run_cause == "":
			if _game.has_method("request_play"):
				_game.request_play("start")
			else:
				flow.press_start()
		return
	if _start_wanted:
		return
	_start_wanted = true
	_play.text = "Starting"
	_play.modulate.a = 1.0
	_play.disabled = true
	_play.focus_mode = Control.FOCUS_NONE


func _build_card() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_card)
	_reveal = TitleReveal.new()
	_card.add_child(_reveal)
	var box := VBoxContainer.new()
	_card.add_child(box)
	var font: Font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null
	var slot := Label.new()
	slot.accessibility_name = Wordmark.NAME
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(slot)
	var logo := Wordmark.dress(slot)
	_reveal.dress(logo, box)
	var use_sign := Wordmark.sign_active()
	if use_sign:
		logo.hide()
		_reveal.ready_to_play(true)
	else:
		Wordmark.fit_menu(box, slot)
		_card.resized.connect(Wordmark.fit_menu.bind(box, slot))
	_play = Button.new()
	_play.name = "Play"
	_play.text = "Play"
	_play.modulate.a = 0.0
	_play.add_theme_font_size_override("font_size", 32)
	if not use_sign:
		_play_plate = Wordmark.play_button(_play, AMBER, CHARCOAL)
		_play.add_theme_color_override("font_disabled_color", AMBER)
	box.add_child(_play)
	_status = Label.new()
	_status.name = "Loading"
	_status.text = "Loading"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 21)
	_status.add_theme_color_override("font_color", Color("fff2d1"))
	_status.add_theme_constant_override("outline_size", 4)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font != null:
		_play.add_theme_font_override("font", font)
		_status.add_theme_font_override("font", font)
	box.add_child(_status)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.indeterminate = true
	_bar.custom_minimum_size = Vector2(Wordmark.BUTTON.x, 6)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var rail := StyleBoxFlat.new()
	rail.bg_color = CHARCOAL.darkened(0.5)
	_bar.add_theme_stylebox_override("background", rail)
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_bar)
	if use_sign:
		_sign = Wordmark.fit_sign(_card, box, slot, _play, _bar)
	_stamp = Label.new()
	_stamp.name = "BuildStamp"
	_stamp.text = BuildStamp.label()
	_stamp.visible = false
	_stamp.add_theme_font_size_override("font_size", 15)
	_stamp.add_theme_color_override("font_color", Color("fff2d1"))
	_stamp.add_theme_constant_override("outline_size", 5)
	_stamp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_stamp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stamp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.add_child(_stamp)
	_play.pressed.connect(_on_play)


func _boot(step: String) -> void:
	if AppShell.has_flag("--boot-profile"):
		print("SCRAPKEEP_BOOT %s ms=%d" % [step, Time.get_ticks_msec()])
