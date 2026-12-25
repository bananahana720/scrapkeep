# smoke: fixed-fps=60 timeout=300s
extends SceneTree

# A run opens in Camp (camp_morning.gd), from Play on the title and from the pilot page alike:
#   - an empty save, which has no pilot page at all, gets the whole scene, and the run follows it by itself;
#   - every later run gets the short one, and so does a save from before the scene that has a run behind it;
#   - a key ends either, and the whole one counts as seen once it is over or ended, not when it begins;
#   - the Play key pressed twice starts one run;
#   - whoever goes to the pilot page, into Camp or opens a page while Play waits for Camp to stand takes the start back;
#   - it waits six seconds for a Camp that does not come, and one second for the parts of the menu before it, but five
#     if the save never had the whole scene;
#   - a save that lost the whole scene to a slow Camp waits all six seconds with the next Play, even for one
#     that does not grow yet, and only that once;
#   - the title goes on until the driver has built Camp and the ball: up to ten seconds for a save that never had the scene, six
#     for the others, and then the run begins without it;
#   - Camp is read ahead of the rest for a Play that already waits, unless the save had its first day;
#   - a Camp nobody has begun counts as nothing, and pieces that go up in one burst before a standstill count for how
#     fast it grows;
#   - a focus that is lost during the scene pauses the run as soon as there is one;
#   - where Camp cannot show it, the run starts without it, and a save that had no run before gets the whole one next time;
#   - on a computer's first start nothing but the park is waited for, whatever the driver does: Camp is shown while the
#     park still loads, if it can be drawn by then, and the run begins as soon as the park is there.
#
# PLANT --plant-seen -> [the first run of a save opens with the whole scene]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const CampHub := preload("res://src/world/camp_hub.gd")
const FirstDraws := preload("res://src/presentation/first_draws.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const SCENE_S := 14
const PATIENCE_S := 6
# The driver's threads work in real time, which the test's own clock outruns.
const DRIVER_MS := 30000
const WHOLE := ["cup", "clock", "ball"]
const SHORT := ["clock", "ball"]

var _t := T.new("play_opens_day_test")
var _game
var _runs := [0]
var _driver_done := true


# A Camp that grows as fast as the test says, and then lacks its far land for good or stands.
class SlowCamp extends Node:
	var built := false
	var walking := false
	var a_second := 0.0
	var far_land := false
	var burst := 0.0
	# It stands still for so long before it grows, after the burst if there is one.
	var rests_s := 0.0
	var _from := SimClock.msec()
	var _asked := false

	func build_a_little() -> bool:
		_asked = true
		built = far_land and how_built() >= 1.0
		return built

	func only_waits() -> bool:
		return not far_land and how_built() >= 0.92

	func how_built() -> float:
		return minf(0.2 + (burst if _asked else 0.0) + a_second * maxf((SimClock.msec() - _from) / 1000.0 - rests_s, 0.0), 1.0 if far_land else 0.92)


# The part of the menu that makes Camp never arrives.
class LateMenu extends "res://src/game.gd":
	func _step_menu_modules_later() -> void:
		pass

	func lose_camp() -> void:
		_camp = null
		_menu_step = RUN_MENU_STEPS
		_bg_loaded.erase(MENU_PATHS[RUN_MENU_STEPS])
		_bg_inflight = MENU_PATHS[RUN_MENU_STEPS]

	# What is read first while the park loads, after Play was pressed or not.
	func reads_first(play: String) -> String:
		_bg_queue = [BAKE_WARM_PATH, CAMP_MORNING_PATH, MENU_PATHS[2], MENU_PATHS[3]]
		_pending_play_action = play
		var path := _next_to_read()
		_pending_play_action = ""
		_bg_queue.clear()
		return path


# A game whose first park is there when the test says so.
class Loading extends Game:
	var comes := false
	var all_read := false

	func _all_loaded() -> bool:
		return (all_read or not comes) and super()

	func first_park() -> Dictionary:
		return {"state": &"coming", "share": 0.5} if comes else super()


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(done: Callable, seconds: int) -> bool:
	for i in seconds * 60:
		if done.call():
			return true
		await process_frame
	return done.call()


func _until_real(done: Callable) -> bool:
	var end := SimClock.display_msec() + DRIVER_MS
	while not done.call():
		if SimClock.display_msec() > end:
			return false
		await process_frame
	return true


# The game's patience with Camp runs on the wall clock, so the scene is asked for with Camp up already.
func _boot(camp_stands := true, game: Node = null) -> void:
	if _game != null:
		_game.free()
	_game = game if game != null else Game.new()
	_game.test_mode = true
	_game.driver_rests = func() -> bool: return _driver_done
	root.add_child(_game)
	while _game.flow == null or not _game.gameplay_ready():
		await process_frame
	_game.bot_driven = false
	_game.force_morning = true
	_game.player.source = Intent.Scripted.new()
	_runs = [0]
	_game.ctx.events.run_started.connect(func(_class_id: String): _runs[0] += 1)
	if camp_stands:
		_game.camp_hub.ensure_built()
	await _frames(3)


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key)


# Camp's parts come when somebody needs them, so there may be no scene yet to ask.
func _playing() -> bool:
	return _game.camp_morning != null and _game.camp_morning.playing()


func _shot() -> String:
	return _game.camp_morning.shot() if _playing() else ""


func _in_park() -> bool:
	return _game.flow.in_stage() and _game.run.stage == 1


# Until the ball is in the park: the pictures of the scene in their order.
func _pictures() -> Array:
	var seen := []
	for i in SCENE_S * 60:
		if _in_park():
			break
		if _shot() != "" and (seen.is_empty() or seen[-1] != _shot()):
			seen.append(_shot())
		await process_frame
	return seen


func _back_to_title() -> void:
	_game.flow.end_run_summary(false)
	_game.flow.show_title()
	await _frames(3)


func _run() -> void:
	await _boot()
	if "--plant-seen" in OS.get_cmdline_user_args():
		_game.screens.ui_profile.mark_seen(Game.DAY_SEEN)
	_t.check("an empty save has no pilot page", _game.screens.button_for("pilot") == null)
	_game.screen_key(KEY_SPACE)
	_game.screen_key(KEY_SPACE)
	_t.eq("the first run of a save opens with the whole scene", await _pictures(), WHOLE)
	_t.check("the run follows by itself", _in_park(), _game.flow.state_name())
	_t.eq("one run began", _runs[0], 1)
	_t.eq("with the first pilot", _game.run.class_id(), _game.flow.classes[0].id)
	_t.check("the scene has let go of the picture", not _playing() and _game.camera.cam.current and not _game.screens.visible)

	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("the second run opens with the short one", await _pictures(), SHORT)
	await _back_to_title()
	_game.screen_key(KEY_P)
	await _frames(3)
	_game.pick_pilot(0)
	_t.eq("and so does one from the pilot page", await _pictures(), SHORT)
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	await _until(_playing, SCENE_S)
	await _frames(20)
	_key(KEY_F)
	await _frames(3)
	_t.check("a key ends the short one", _in_park() and not _playing() and _runs[0] == 4, _game.flow.state_name())

	await _boot()
	_game.screen_key(KEY_SPACE)
	await _until(_playing, SCENE_S)
	await _frames(90)
	_t.check("a scene that only began does not count as seen", _playing() and not _game.camp_morning.seen())
	_key(KEY_F)
	_t.check("a key ends the whole one, and it counts", _game.screens.ui_profile.seen(Game.DAY_SEEN))
	await _frames(3)
	_t.check("and the run begins", _in_park() and not _playing() and _runs[0] == 1, _game.flow.state_name())

	await _older("a save with a run behind it", func(profile): profile.set_last_pilot(_game.flow.classes[0].id))
	await _older("a save from before pilots were kept", func(profile): profile.add_stat("deaths"))

	await _waits_for_camp("the pilot page", func(): _game.flow.press_start(), "class_select")
	await _waits_for_camp("a walk into Camp", func(): _game.screens.toggle_camp(), "title")
	await _waits_for_camp("the settings", func(): _game.screen_key(KEY_G), "title")
	await _waits_for_camp("the help", func(): _game.screen_key(KEY_H), "title")
	await _waits_for_camp("the achievements", func(): _game.screen_key(KEY_A), "title")
	await _says_starting()
	await _has_patience()
	await _waits_for_driver()
	await _pauses_when_nobody_looks()

	await _first_start_waits_for_the_park_alone()

	await _boot()
	_game.camp_hub.walking = true
	_game.launch_straight()
	_game.camp_hub.walking = false
	_t.check("where Camp cannot show it the run starts without it", _in_park() and not _playing(), _game.flow.state_name())
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("and the next run gets the whole scene", await _pictures(), WHOLE)
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("once", await _pictures(), SHORT)
	await _boot()
	_game.screens.toggle_camp()
	_game.launch_from_gate(false)
	await _until(_in_park, SCENE_S)
	_t.check("the first run of a save rolls out of Camp's gate", _in_park() and _runs[0] == 1, _game.flow.state_name())
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("and the first one from the title still gets the whole scene", await _pictures(), WHOLE)
	await _boot()
	_game.ctx.profile.add_stat("deaths")
	_game.camp_hub.walking = true
	_game.launch_straight()
	_game.camp_hub.walking = false
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("a save with a run behind it is owed no scene", await _pictures(), SHORT)
	_game.free()
	quit(_t.verdict())


func _older(what: String, had: Callable) -> void:
	await _boot()
	had.call(_game.ctx.profile)
	_game.screen_key(KEY_SPACE)
	_t.eq("%s gets the short one" % what, await _pictures(), SHORT)


func _waits_for_camp(what: String, leave: Callable, ends_on: String) -> void:
	await _boot(false)
	_game.screen_key(KEY_SPACE)
	_t.check("%s: Play waits while Camp goes up" % what, _game.play_pending() and not _playing())
	leave.call()
	await _frames(3)
	_t.check("%s takes the start back" % what, _runs[0] == 0 and not _game.play_pending() and not _playing()
		and _game.flow.state_name() == ends_on, _game.flow.state_name())
	_game.camp_hub.ensure_built()
	await _frames(30)
	_t.check("%s: nothing starts once Camp stands either" % what, _runs[0] == 0 and not _playing())


func _says_starting() -> void:
	await _boot()
	_game.screen_key(KEY_SPACE)
	await _until(_playing, SCENE_S)
	var kept := 0
	var open := 0
	while _game.screens.visible and _playing():
		var play: Button = _game.screens.button_for("start")
		kept += int(play.text == "Starting" and play.disabled)
		open += int(play.text != "Starting" or not play.disabled)
		await process_frame
	_t.check("with Camp up already Play says so too, and cannot be pressed again", kept > 5 and open == 0, "%d frames, %d not" % [kept, open])
	await _boot(false)
	var word: String = _game.screens.button_for("start").text
	_game.screen_key(KEY_SPACE)
	var waits: String = _game.screens.button_for("start").text
	_game.camp_hub.ensure_built()
	var said := {}
	var fading := 0
	for i in SCENE_S * 60:
		if not _game.screens.visible:
			break
		said[_game.screens.button_for("start").text] = true
		fading += int(_playing())
		await process_frame
	_t.check("Play says that it starts until the picture is dark", waits != word and said.keys() == [waits] and fading > 5, "%s, %d frames of the fade" % [said.keys(), fading])
	await _until(_in_park, SCENE_S)
	await _back_to_title()
	_t.check("and can be pressed on the next title", _game.screens.button_for("start").text == word and not _game.screens.button_for("start").disabled,
		_game.screens.button_for("start").text)


# Seconds until the title stops waiting for a Camp that grows so fast, late_s after Play, and whether the scene came then.
func _waits_for(a_second: float, far_land := true, burst := 0.0, marks := [], late_s := 0.0) -> Array:
	await _boot()
	for mark: String in marks:
		_game.screens.ui_profile.mark_seen(mark)
	SimClock.movie_input = true
	var hub = _game.camp_hub
	var slow := SlowCamp.new()
	slow.a_second = a_second
	slow.far_land = far_land
	slow.burst = burst
	slow.rests_s = 1.0 if burst > 0.0 else late_s
	_game.camp_hub = slow
	_game.screen_key(KEY_SPACE)
	var ticks := 0
	while _game.flow.state_name() == "title" and not _playing() and ticks < 3 * PATIENCE_S * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
	var scene := _playing()
	SimClock.reset_for_tests()
	_game.camp_hub = hub
	slow.free()
	return [float(ticks) / Engine.physics_ticks_per_second, scene]


# The driver never becomes free in the first half: nobody may wait for it.
func _first_start_waits_for_the_park_alone() -> void:
	var driver := Semaphore.new()
	await _covered(false)
	var compile := WorkerThreadPool.add_task(driver.wait, true)
	_t.check("first start: the view is covered on the title", root.disable_3d)
	_game.screen_key(KEY_SPACE)
	await _until(_in_park, 2)
	_t.check("first start: a driver that never becomes free keeps nobody from the run", _in_park() and _runs[0] == 1 and not _playing(), _game.flow.state_name())
	_t.check("first start: and the park is seen", not root.disable_3d)
	driver.post()
	WorkerThreadPool.wait_for_task_completion(compile)

	await _covered(true)
	compile = WorkerThreadPool.add_task(driver.wait, true)
	_game.screen_key(KEY_SPACE)
	await _frames(60)
	RenderingServer.frame_post_draw.emit()
	await _frames(60)
	_t.check("first start: while the park loads and Camp cannot be drawn yet, the title lives on", _game.play_pending() and not _playing()
		and _game.flow.state_name() == "title" and not _in_park())
	_game.comes = false
	await _until(_in_park, 2)
	_t.check("first start: and once the park is there the run begins without Camp", _in_park() and _runs[0] == 1 and not _playing())
	driver.post()
	WorkerThreadPool.wait_for_task_completion(compile)

	# The driver knew Camp as it stood, but not in the light of the scene. The title's own stage is not finished yet.
	await _covered(true)
	var stage = _game.presentation.title_stage
	_game.presentation.title_stage = null
	_game.screen_key(KEY_SPACE)
	await _frames(3)
	RenderingServer.frame_post_draw.emit()
	await _until_real(_playing)
	_game.presentation.title_stage = stage
	_t.check("first start: Camp gets ready behind the title", _playing() and not _game.camp_morning.covers())
	compile = WorkerThreadPool.add_task(driver.wait, true)
	for i in 120:
		await process_frame
		RenderingServer.frame_post_draw.emit()
	_t.check("first start: it does not go dark for a picture the driver still compiles", _playing() and not _game.camp_morning.covers() and _shot() == "" and _game.screens.visible)
	_game.comes = false
	await _until(_in_park, 2)
	_t.check("first start: and when the park is there first, the run begins from the title", _in_park() and _runs[0] == 1 and not root.disable_3d)
	driver.post()
	WorkerThreadPool.wait_for_task_completion(compile)

	await _covered(true)
	_game.all_read = true
	_game.screen_key(KEY_SPACE)
	for i in 120:
		await process_frame
		RenderingServer.frame_post_draw.emit()
	_t.check("first start: with everything loaded Camp is not begun any more", _game.play_pending() and not _playing())
	_game.comes = false
	await _until(_in_park, 2)
	_t.check("first start: the run begins a moment later", _in_park() and _runs[0] == 1)

	await _covered(true)
	_game.screen_key(KEY_SPACE)
	await _until_real(func():
		RenderingServer.frame_post_draw.emit()
		return _shot() == "cup")
	_t.check("first start: Camp is shown when it can be drawn before the park is there", _shot() == "cup" and not root.disable_3d and _game.camp_hub.root.visible)
	await _until(_game.camp_morning.stands, SCENE_S)
	_key(KEY_F)
	await _frames(30)
	_t.check("first start: a key ends the telling, and the ball waits by the fire", _shot() == "ball" and _runs[0] == 0)
	_game.comes = false
	await _until(_in_park, 2)
	_t.check("first start: the park is there and the run begins", _in_park() and _runs[0] == 1 and not root.disable_3d)


func _covered(comes: bool) -> void:
	await _boot(true, Loading.new())
	_game.comes = comes
	_game.first_draws = FirstDraws.new()
	_game.add_child(_game.first_draws)
	_game.cover_park(true)


# Seconds until the title stops waiting for a part of the menu that does not come.
func _waits_for_menu(had_day: bool) -> float:
	await _boot(true, LateMenu.new())
	if had_day:
		_game.screens.ui_profile.mark_seen(Game.DAY_SEEN)
	_t.eq("Play pressed while the park loads: what is read first", _game.reads_first("start"), Game.BAKE_WARM_PATH if had_day else Game.CAMP_MORNING_PATH)
	_t.eq("and without Play", _game.reads_first(""), Game.BAKE_WARM_PATH)
	_game.lose_camp()
	SimClock.movie_input = true
	_game.screen_key(KEY_SPACE)
	var ticks := 0
	while _game.flow.state_name() == "title" and not _playing() and ticks < 3 * PATIENCE_S * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
	_t.check("then the run begins", _in_park() and not _playing() and _runs[0] == 1, _game.flow.state_name())
	return float(ticks) / Engine.physics_ticks_per_second


func _has_patience() -> void:
	var menu_s: float = await _waits_for_menu(true)
	_t.check("a save that had its first day waits one second for the menu", absf(menu_s - 1.0) < 0.3, "%.1f s" % menu_s)
	menu_s = await _waits_for_menu(false)
	_t.check("one that never had it waits five", absf(menu_s - 5.0) < 0.3, "%.1f s" % menu_s)
	_t.check("and waits longer for it next time", _game.screens.ui_profile.seen(Game.DAY_MISSED) and not _game.had_first_day())
	SimClock.reset_for_tests()
	var got: Array = await _waits_for(0.2)
	_t.check("a Camp that stands after four seconds is waited for", got[1] and absf(got[0] - 4.0) < 0.5, str(got))
	got = await _waits_for(0.1)
	_t.check("one that needs eight is not: the run starts at once", not got[1] and got[0] < 1.0 and _in_park() and _runs[0] == 1, str(got))
	got = await _waits_for(0.0)
	_t.check("nor is one that does not grow", not got[1] and got[0] < 1.0 and _in_park(), str(got))
	got = await _waits_for(0.4, true, 0.4)
	_t.check("a burst of pieces before a standstill counts", got[1] and absf(got[0] - 2.0) < 0.5, str(got))
	var bare = CampHub.new()
	_t.eq("a Camp nobody has begun counts as nothing", bare.how_built(), 0.0)
	bare.free()
	got = await _waits_for(0.4, true, 0.0, [Game.DAY_OWED, Game.DAY_MISSED], 2.0)
	_t.check("a save that lost the whole scene to a slow Camp waits for one that begins late", got[1] and absf(got[0] - 4.0) < 0.5, str(got))
	got = await _waits_for(0.05, true, 0.0, [Game.DAY_OWED, Game.DAY_MISSED])
	_t.check("six seconds and no longer", not got[1] and absf(got[0] - 6.0) < 0.5 and _in_park() and _game.screens.ui_profile.seen(Game.DAY_WAITED), str(got))
	got = await _waits_for(0.4, true, 0.0, [Game.DAY_OWED, Game.DAY_MISSED, Game.DAY_WAITED], 2.0)
	_t.check("and only once: after that the run starts at once again", not got[1] and got[0] < 1.0 and _in_park(), str(got))
	got = await _waits_for(0.6, false)
	_t.check("the far land alone is waited for, but not for long", not got[1] and got[0] > 2.5 and got[0] < 4.0 and _in_park(), str(got))
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("the next run gets the whole scene then", await _pictures(), WHOLE)


# Seconds until the run begins without the scene because the driver is never done.
func _never_done(had_day: bool) -> float:
	await _boot()
	if had_day:
		_game.screens.ui_profile.mark_seen(Game.DAY_SEEN)
	SimClock.movie_input = true
	_game.screen_key(KEY_SPACE)
	var ticks := 0
	while _game.flow.state_name() == "title" and not _playing() and ticks < 3 * PATIENCE_S * Engine.physics_ticks_per_second:
		await physics_frame
		ticks += 1
	_t.check("then the run begins without a picture of it", _in_park() and not _playing() and _runs[0] == 1, _game.flow.state_name())
	SimClock.reset_for_tests()
	return float(ticks) / Engine.physics_ticks_per_second


func _waits_for_driver() -> void:
	_driver_done = false
	await _boot()
	_game.screen_key(KEY_SPACE)
	await _frames(60)
	_t.check("while the driver builds Camp, Play waits on the title", _game.play_pending() and not _playing() and _game.flow.state_name() == "title")
	_game.screen_key(KEY_G)
	await _frames(3)
	_t.check("and can still be taken back", not _game.play_pending() and _runs[0] == 0)
	_game.screen_key(KEY_G)
	await _frames(3)
	_game.screen_key(KEY_SPACE)
	await _frames(3)
	_driver_done = true
	_t.eq("once it is done the whole scene comes", await _pictures(), WHOLE)

	_driver_done = false
	var took: float = await _never_done(false)
	_t.check("a save that never had the first day waits ten seconds for the driver", absf(took - 10.0) < 0.5, "%.1f s" % took)
	_t.check("and is not taken for one whose Camp was slow", not _game.screens.ui_profile.seen(Game.DAY_MISSED) and not _game.had_first_day())
	_driver_done = true
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	_t.eq("the next run gets the whole scene", await _pictures(), WHOLE)
	_driver_done = false
	took = await _never_done(true)
	_t.check("one that had it waits six", absf(took - 6.0) < 0.5, "%.1f s" % took)
	_driver_done = true


func _pauses_when_nobody_looks() -> void:
	await _boot()
	var menu = _game.get_node("PauseMenu")
	_game.screen_key(KEY_SPACE)
	await _until(_playing, SCENE_S)
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _pictures()
	await _until(menu.is_open, SCENE_S)
	_t.check("nobody looks when the scene ends: the run waits in the pause menu", _in_park() and menu.is_open() and paused)
	menu.close()
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _back_to_title()
	_game.screen_key(KEY_SPACE)
	await _until(_playing, SCENE_S)
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(5)
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _pictures()
	await _frames(30)
	_t.check("somebody who came back in time is not held up", _in_park() and not menu.is_open() and not paused)
