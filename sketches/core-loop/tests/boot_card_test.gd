extends SceneTree

# The 2D title card (src/boot/boot.gd; Andrew, 18 Oct, launch screen option A). Frame-driven, on a
# headless display, with the card forced on (force_card). Checked: the card is interactive before
# the game exists; it loads unpaced (no vsync, LOAD_FPS) and the hand-off puts the project's pacing
# back before the game is added; the game hands off and the 3D title's MENU_READY follows; a Start picked while
# loading is honoured once the game is up; a close request mid-load waits for the load; and the
# synchronous path (what a headless launch, a test or a bot takes) leaves no card and no errors at
# quit on the main scene's 300-frame boot. A build whose game does not load says so and exits with
# code 1, with and without the card (tests/support/boot_broken_child.gd, one process a case).

const Push := preload("res://tools/support/push.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const RunStore := preload("res://src/core/run_store.gd")
const T := preload("res://tests/support/t.gd")
const TeardownNoise := preload("res://tests/support/teardown_noise.gd")
const TitleIntros := preload("res://src/presentation/title_intros.gd")
const TitleReveal := preload("res://src/boot/title_reveal.gd")
const Makers := preload("res://src/ui/makers.gd")
const TitleSign := preload("res://src/ui/title_sign.gd")
const Screens := preload("res://src/ui/screens.gd")
const Boot := preload("res://src/boot/boot.gd")
const BOOT_SCENE := "res://src/boot/boot.tscn"
const FRAMES_MAX := 4000

var _t := T.new("boot_card_test")
var _interactive_before_game := false
var _interactive_ms := -1


func _initialize() -> void:
	_run.call_deferred()


func _card(force_card := true):
	var boot = load(BOOT_SCENE).instantiate()
	boot.force_card = force_card
	_interactive_before_game = false
	boot.title_interactive.connect(func(ms: int):
		_interactive_ms = ms
		_interactive_before_game = root.get_node_or_null("Game") == null)
	root.add_child(boot)
	return boot


func _wait_for_game() -> Node:
	var frames := 0
	while frames < FRAMES_MAX:
		var scene := root.get_node_or_null("Game")
		if scene != null and current_scene == scene:
			return scene
		await process_frame
		frames += 1
	return null


func _advances(readings: Array[float]) -> bool:
	var previous := 0.0
	for value in readings:
		if value <= previous or value >= 1.0:
			return false
		previous = value
	return previous > 0.0


func _logo_arrival() -> void:
	for hz in [60, 90, 120]:
		var reveal := TitleReveal.new()
		var column := VBoxContainer.new()
		var logo := TitleReveal.Wordmark.view(168.0)
		logo.size = logo.custom_minimum_size
		root.add_child(reveal)
		reveal.add_child(column)
		column.add_child(logo)
		reveal.dress(logo, column)
		reveal.ready_to_play(false)
		var poster := reveal.find_children("*", "ColorRect", true, false).front() as ColorRect
		var ink := Rect2(73, 44, 755, 153)
		var art_scale := logo.size.y / 240.0
		var printed := Rect2(ink.position * art_scale, ink.size * art_scale)
		var step := 1.0 / float(hz)
		var start_scale := logo.scale.x
		var peak := 0.0
		var strike := 0.0
		var opened := 0.0
		var clear_space := true
		var lit := true
		var dim := true
		var afterglow := false
		for tick in hz * 3:
			reveal._process(step)
			var time: float = (tick + 1) * step
			if strike == 0.0 and logo.material.get_shader_parameter("impact") > 0.98:
				strike = time
			if time <= 1.25:
				dim = dim and poster.material.get_shader_parameter("daylight") < 0.01
			if tick == roundi(1.65 * hz):
				afterglow = poster.material.get_shader_parameter("heat") > 0.25
			if reveal.holding():
				var bounds := logo.get_transform() * printed
				clear_space = clear_space and bounds.position.x >= 22 and bounds.end.x <= 626
				peak = maxf(peak, logo.scale.x)
				if strike > 0.0:
					lit = lit and logo.scale.x >= 1.05 and (time < 1.72 or poster.material.get_shader_parameter("daylight") > 0.98) \
						and logo.material.get_shader_parameter("crown") == 0.0
			else:
				if opened == 0.0:
					opened = time
				reveal.unseal(minf(1.0, (time - opened) / Boot.FADE_S))
		_t.check("the name punches forward on the flash at %d Hz" % hz, peak > start_scale * 1.24 and strike >= 1.20 and strike <= 1.24, str(strike))
		_t.check("the strike clears both the edge and the ball at %d Hz" % hz, clear_space)
		_t.check("the yard lights up after the landing at %d Hz" % hz, dim and afterglow)
		_t.check("the completed name holds through the burst at %d Hz" % hz, lit and opened - strike >= 0.89 and opened - strike <= 0.94, str(opened - strike))
		_t.check("the card clears within three seconds at %d Hz" % hz, not column.visible and Boot.GROUND_WAIT_S + Boot.FADE_S + 2.0 * step <= 3.0)
		var menu := TextureRect.new()
		TitleReveal.Wordmark.thump(menu, 0.0, true)
		_t.check("the enamel lands at the menu's larger angle and scale at %d Hz" % hz, logo.material != null
			and logo.rotation < 0.0 and logo.scale.is_equal_approx(menu.scale) and is_equal_approx(logo.rotation, menu.rotation))
		menu.free()
		reveal.ready_to_play(true)
		_t.check("reduced motion skips the strike and hold at %d Hz" % hz, not reveal.holding() and logo.material == null)
		reveal.free()


# The next launch shares this one's save folder, and a run left open there would be offered first.
func _end(game) -> void:
	if game.flow.in_play():
		game.flow.end_run_summary(false)
	BackgroundLoads.settle()
	game.free()


func _run() -> void:
	_logo_arrival()
	# 1. The card takes input before the game exists; an early Start is held, then honoured.
	_t.check("the 3D title has not announced itself yet", not Screens._ready_announced)
	var max_fps := Engine.max_fps
	# A headless window has no vsync to read, so the checks read the frame cap the card sets with it.
	var cap_at_game := []
	var on_added := func(node: Node):
		if node.name == "Game" and node.get_parent() == root:
			cap_at_game.append(Engine.max_fps)
	node_added.connect(on_added)
	var boot = _card()
	_t.check("the card loads unpaced: the frame cap at LOAD_FPS, the project's saved", Engine.max_fps == boot.LOAD_FPS and int(boot._paced.get("max_fps", -1)) == max_fps, "max_fps %d" % Engine.max_fps)
	var play := boot.find_child("Play", true, false) as Button
	var status := boot.find_child("Loading", true, false) as Label
	var rail := boot.find_children("*", "ProgressBar", true, false)[0] as ProgressBar
	_t.check("Play is live but leaves the first frame to the name", play.visible and not play.disabled and play.modulate.a == 0.0)
	play.pressed.emit()
	await process_frame
	await process_frame
	_t.check("the card prints TITLE_INTERACTIVE before the game exists", _interactive_ms >= 0 and _interactive_before_game, str(_interactive_ms))
	_t.check("an early Start shows the loading state", status.text.begins_with("Loading") and rail.indeterminate and play.disabled and play.modulate.a == 1.0)
	_t.eq("Play keeps its width when it is pressed early", play.size.x, TitleSign.WIDTH if Makers.title != "" else TitleReveal.Wordmark.BUTTON.x)
	var logo := boot.find_child("Wordmark", true, false) as TextureRect
	if Makers.title != "":
		var boot_sign := boot.find_child("TitleSign", true, false) as TitleSign
		_t.check("the boot sign carries the name plate", boot_sign != null and boot_sign.name_box().has_area() and not logo.is_visible_in_tree())
	else:
		_t.check("the tilted name starts wider than Play", logo != null and logo.size.x * logo.scale.x > play.size.x and logo.rotation < 0.0)
	var steps: Array[String] = []
	var early_updates: Array[String] = []
	var amounts: Array[float] = []
	var watch := func():
		var building := root.get_node_or_null("Game")
		if building != null and building != current_scene:
			if building.can_process():
				early_updates.append(status.text)
			if not steps.has(status.text):
				steps.append(status.text)
				amounts.append(rail.ratio)
	process_frame.connect(watch)
	var game = await _wait_for_game()
	process_frame.disconnect(watch)
	_t.check("the card can draw real setup phases before the game becomes current", steps.size() >= 3, str(steps))
	_t.check("setup progresses in order and reaches full only at hand-off", _advances(amounts) and rail.ratio == 1.0, str(amounts))
	_t.check("the completed loading rail clears for Play", not rail.visible and not status.visible)
	_t.check("the world stays inactive during setup and is live at hand-off", early_updates.is_empty() and game != null and game.can_process())
	_t.check("the game hands off as /root/Game and is the current scene", game != null and current_scene == game)
	if game == null:
		quit(_t.verdict())
		return
	_t.check("MENU_READY follows the hand-off", Screens._ready_announced)
	node_added.disconnect(on_added)
	_t.check("the hand-off puts the project's pacing back before the game is added", cap_at_game == [max_fps] and Engine.max_fps == max_fps and boot._paced.is_empty(), "at the game %s, now %d" % [cap_at_game, Engine.max_fps])
	_t.check("the early Start is honoured after the load", game.flow.state_name() == "stage", game.flow.state_name())
	_t.check("the card stopped taking input at the hand-off", boot._card.mouse_filter == Control.MOUSE_FILTER_IGNORE and not play.has_focus())
	var frames := 0
	while is_instance_valid(boot) and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	_t.check("the card fades and the boot scene is freed", not is_instance_valid(boot), "%d frames" % frames)
	_end(game)
	await process_frame

	# 1b. After the hand-off, while the card still fades: it is click-through, and a Play that lands starts.
	var late_boot = _card()
	var seen = await _wait_for_game()
	var fading_game = seen
	var blocking := []
	var stack := [late_boot._card]
	while not stack.is_empty():
		var node = stack.pop_back()
		if node is Control and node.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			blocking.append(node.name)
		stack.append_array(node.get_children())
	_t.check("after the hand-off every control on the card lets clicks through", is_instance_valid(late_boot) and blocking.is_empty(), str(blocking))
	_t.check("the title is up and waiting under the fading card", fading_game != null and fading_game.flow.state_name() == "title")
	await process_frame
	await process_frame
	var loading_button: Rect2 = late_boot.find_child("Play", true, false).get_global_rect()
	var ready_button: Rect2 = fading_game.screens.button_for("start").get_global_rect()
	_t.check("Play stays in place through hand-off", loading_button.is_equal_approx(ready_button), "%s to %s" % [loading_button, ready_button])
	late_boot._play.pressed.emit()
	_t.check("a Play after the hand-off starts the run", fading_game.flow.state_name() == "stage", fading_game.flow.state_name())
	frames = 0
	while is_instance_valid(late_boot) and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	_end(fading_game)
	await process_frame

	# 2. The synchronous path: headless without the card flag builds the game in place.
	var plain = _card(false)
	var printed := _interactive_ms
	var built = await _wait_for_game()
	_t.check("headless takes the synchronous path: the game is in place", built != null and _interactive_ms == printed)
	_t.check("the game is a played game at the title", built != null and built.flow.state_name() == "title" and not built.test_mode)
	await process_frame
	_t.check("the boot scene is gone", not is_instance_valid(plain))
	built.free()
	await process_frame

	# 5. The opening waits for the card (title_stage.intro_hold, released when the card's fade ends).
	# A headless display never autoplays, so the stage's autoplay is switched on once the game is up;
	# the hold itself was set before the game entered the tree (checked at handed_off, which fires
	# after the stage's own setup and first show_flow).
	var held_at_handoff := []
	var hold_boot = _card()
	hold_boot.handed_off.connect(func(g: Node): held_at_handoff.append(g.presentation.title_stage.intro_hold))
	var hold_game = await _wait_for_game()
	var stage = hold_game.presentation.title_stage
	_t.check("the stage is held before the hand-off signal, ahead of any autoplay", held_at_handoff == [true], str(held_at_handoff))
	stage.intro_autoplay = true
	stage.show_flow("title")
	for i in 3:
		await process_frame
	_t.check("no opening plays while the card is up", is_instance_valid(hold_boot) and stage.intro_hold and not stage.intro_playing() and not stage._intro_tried)
	var menu = hold_game.screens
	var story: Label = menu.find_children("*", "Label", true, false).filter(func(label): return label.text == menu.said_body()).front()
	var start := menu.button_for("start") as Button
	_t.check("Play accepts input without covering the strike", start.visible and not start.disabled and start.modulate.a == 0.0
		and not menu.button_for("camp").visible and not story.visible)
	var stamp := hold_boot.find_child("Wordmark", true, false) as TextureRect
	var enamel := menu.find_child("Wordmark", true, false) as TextureRect
	var menu_sign := menu.find_child("TitleSign", true, false) as TitleSign
	var single := true
	var invited := false
	frames = 0
	while is_instance_valid(hold_boot) and frames < FRAMES_MAX:
		if Makers.title != "":
			single = single and not stamp.is_visible_in_tree() and not enamel.is_visible_in_tree() and menu_sign != null and menu_sign.name_box().has_area()
			invited = invited or (start.modulate.a == 1.0 and start.key == "key_space" and stage.arriving())
		elif stamp.material.get_shader_parameter("crown") > 0.0:
			single = single and stamp.is_visible_in_tree() != enamel.is_visible_in_tree()
			invited = invited or (start.modulate.a == 1.0 and start.key == "key_space" and stage.arriving())
		await process_frame
		frames += 1
	_t.check("one wordmark owns every frame of the fade", single and (menu_sign.name_box().has_area() if Makers.title != "" else enamel.is_visible_in_tree()))
	_t.check("keyed Play arrives before the ball is home", invited)
	_t.check("the card is gone after its fade", not is_instance_valid(hold_boot), "%d frames" % frames)
	_t.check("the fade's end lifts the hold", not stage.intro_hold)
	menu._process(6.0)
	var more := menu.find_child("MoreChoices", true, false) as Button
	_t.check("the settled title invites Play and names the disclosure", not stage.deck_opening() and start.visible and start.modulate.a == 1.0
		and not menu.button_for("camp").visible and not story.visible and more.visible and not more.disabled and more.text == "More" and more.modulate.a == 1.0)
	_t.check("the title reserves the screen from tune cards", hold_game.ctx.screen_busy.busy())
	more.pressed.emit()
	_t.check("more restores every choice and the story together", not more.visible and menu.button_for("camp").has_focus()
		and menu.button_for("quit").visible and story.visible and story.modulate.a == 1.0)
	_t.check("expanding releases the screen", not hold_game.ctx.screen_busy.busy())
	await process_frame
	await process_frame
	_t.check("the title stays available after the fade", not stage.intro_playing() and not stage._intro_tried)
	stage.step_intro_idle(stage.INTRO_IDLE_S)
	_t.check("the opening plays after an idle title", stage.intro_playing())
	var shown_after: bool = hold_game.ctx.profile.is_seen(TitleIntros.SEEN_PREFIX + "sable") or stage._intro_tried
	stage.intro.skip()
	await process_frame
	stage.show_flow("title")
	await process_frame
	await process_frame
	_t.check("a second return to the title does not replay the opening", shown_after and not stage.intro_playing())
	hold_game.free()
	await process_frame

	# 5d. A card freed before its fade ends leaves the opening untried and nothing marked shown.
	var early_boot = _card()
	var early_game = await _wait_for_game()
	var early_stage = early_game.presentation.title_stage
	early_stage.intro_autoplay = true
	var seen_before: bool = early_game.ctx.profile.is_seen(TitleIntros.SEEN_PREFIX + "sable")
	var gen_before: int = early_game.ctx.profile.generation()
	await process_frame
	await process_frame
	early_boot.free()
	for i in 4:
		await process_frame
	_t.check("an early-freed card clears the hold without starting the opening", not early_stage.intro_hold and not early_stage.intro_playing() and not early_stage._intro_tried)
	_t.check("and marks nothing shown nor writes the profile", early_game.ctx.profile.is_seen(TitleIntros.SEEN_PREFIX + "sable") == seen_before and early_game.ctx.profile.generation() == gen_before)
	early_game.free()
	await process_frame

	# 5a. A late hold also stops autoplay.
	var late_game = load("res://main.tscn").instantiate()
	root.add_child(late_game)
	var late_stage = late_game.presentation.title_stage
	late_stage.intro_autoplay = true
	late_stage._intro_tried = false
	late_stage.show_flow("title")
	late_stage.intro_hold = true
	late_stage.step_intro_idle(late_stage.INTRO_IDLE_S)
	for i in 3:
		await process_frame
	_t.check("a hold set after showing the title still stops autoplay", not late_stage.intro_playing() and not late_stage._intro_tried)
	late_stage.release_intro()
	await process_frame
	await process_frame
	late_stage.step_intro_idle(late_stage.INTRO_IDLE_S)
	_t.check("release then permits idle playback", late_stage.intro_playing())
	late_game.free()
	await process_frame

	# 5b. A Start pressed during the card: the run starts, no opening plays over it, the hold is released.
	var start_boot = _card()
	var held_at_start := []
	start_boot.handed_off.connect(func(ready: Node):
		ready.ctx.events.flow_changed.connect(func(state: String):
			if state == "stage":
				held_at_start.append(ready.presentation.title_stage.intro_hold)))
	start_boot._play.pressed.emit()
	var start_game = await _wait_for_game()
	var start_stage = start_game.presentation.title_stage
	start_stage.intro_autoplay = true
	_t.check("the early Start is in the first park with the stage held", start_game.flow.state_name() == "stage" and held_at_start == [true])
	frames = 0
	while is_instance_valid(start_boot) and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	await process_frame
	await process_frame
	_t.check("the hold is not stuck after the card", not start_stage.intro_hold)
	_t.check("no opening plays over the run start", not start_stage.intro_playing() and start_game.flow.state_name() == "stage")
	start_game.flow.show_title()
	await process_frame
	await process_frame
	start_stage.step_intro_idle(start_stage.INTRO_IDLE_S)
	_t.check("a later return to the title is eligible again", start_stage.intro_playing())
	start_stage.intro.skip()
	var path := "user://boot-card-%d.json" % get_instance_id()
	start_game.flow.store = RunStore.new(path)
	start_game.flow.press_start()
	start_game.flow.choose_class(0)
	await process_frame
	var saved := FileAccess.get_file_as_bytes(path)
	_t.check("a real stage entry was saved", not saved.is_empty())
	start_game.free()
	paused = false
	await process_frame

	# A queued Play cannot silently select New run over an existing stage.
	var use_save := func(node: Node):
		if node.name == "Game" and node.get_parent() == root:
			node.run_store_path = path
	node_added.connect(use_save)
	var paused_boot = _card()
	var first := paused_boot.find_child("Play", true, false) as Button
	first.pressed.emit()
	var paused_game = await _wait_for_game()
	node_added.disconnect(use_save)
	var resume: Button = paused_game.screens.button_for("continue")
	_t.check("a saved run skips the logo hold", paused_boot.find_child("Wordmark", true, false).material == null and paused_game.screens.button_for("camp").visible)
	_t.check("early Play offers the saved run before New run", paused_game.flow.state_name() == "title" and resume != null and resume.has_focus(), paused_game.flow.state_name())
	_t.check("showing Continue keeps the whole save intact", FileAccess.get_file_as_bytes(path) == saved)
	if resume != null:
		Push.key(root, KEY_ENTER)
	_t.check("Enter follows the highlighted Continue", paused_game.flow.in_play(), paused_game.flow.state_name())
	paused = true
	frames = 0
	while is_instance_valid(paused_boot) and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	_t.check("the card fades and frees with the tree paused", not is_instance_valid(paused_boot), "%d frames" % frames)
	paused = false
	paused_game.free()
	DirAccess.remove_absolute(path)
	await process_frame

	# 5c. The no-card path never holds.
	var plain_boot = _card(false)
	var plain_game = await _wait_for_game()
	var plain_stage = plain_game.presentation.title_stage
	_t.check("the in-place path sets no hold", not plain_game.has_meta(&"intro_hold") and not plain_stage.intro_hold)
	plain_stage.intro_autoplay = true
	plain_stage.show_flow("title")
	await process_frame
	await process_frame
	plain_stage.step_intro_idle(plain_stage.INTRO_IDLE_S)
	_t.check("the in-place path plays after the same idle delay", plain_stage.intro_playing())
	plain_game.free()
	await process_frame

	# 3. No errors at quit: the main scene's 300-frame boot in its own process.
	var out := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "300"], out, true)
	var text := TeardownNoise.strip("\n".join(out))
	var bad := RegEx.create_from_string("(?m)^(SCRIPT ERROR|ERROR)")
	_t.check("the 300-frame boot of the main scene exits clean", code == 0 and bad.search(text) == null, "exit %d %s" % [code, text.substr(0, 400)])

	# 6. A build whose game does not load. Each case runs in its own process, because the boot's
	# answer is an error line and an exit code, and neither belongs in this test's own output.
	for mode in ["sync", "missing", "play", "close"]:
		var child_out := []
		var child_code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/support/boot_broken_child.gd", "--", mode], child_out, true)
		var child_text := "\n".join(child_out)
		# The child's tail goes on one line: its ERROR line at a line start would fail this test's run.
		var child_tail := child_text.right(400).replace("\n", " | ")
		_t.check("a game that does not load (%s) ends the boot with code 1 and the failure line" % mode, child_code == 1 and child_text.contains("SCRAPKEEP_BOOT_FAILED"), "exit %d %s" % [child_code, child_tail])
		if mode in ["play", "close"]:
			_t.check("the card says so and offers Quit, with no game added (%s)" % mode, child_text.contains("BOOT_CHILD play=Quit disabled=false focus=true game=false status=This build did not load"), child_tail)

	# 4. A close request mid-load waits for the load, a frame at a time.
	var closes := []
	var closing = load(BOOT_SCENE).instantiate()
	closing.force_card = true
	closing.close_handler = func(): closes.append(root.get_node_or_null("Game") != null)
	root.add_child(closing)
	closing.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_t.check("a close request mid-load is held, not carried out", closing._closing and closes.is_empty() and root.get_node_or_null("Game") == null)
	var late = await _wait_for_game()
	await process_frame
	_t.check("the close is carried out once the load is done", late != null and closes == [true], str(closes))
	quit(_t.verdict())
