# smoke: fixed-fps=60 timeout=600s
extends SceneTree

# Play as a player presses it: the game starts in steps behind its card, nothing is switched to a test, and every key
# goes in at the window and comes up again. Only the question whether somebody watches is answered with yes.
#   - Play pressed while the game still loads waits, and the settings opened meanwhile take it back, also when they are
#     closed again before the game is ready;
#   - whoever looks away while it loads finds the run in the pause menu;
#   - so does Camp: the walk begins, no run does;
#   - pressed again it opens the day in Camp with the whole scene, whose first picture no early key prevents;
#   - the launch covers the picture, and one run begins in the first park;
#   - on a computer's first start the run follows the title without the scene and without a wait for Camp, also when Play
#     is pressed again in the same sitting, and the next start of the program makes the whole scene up;
#   - an older save whose last pilot nobody can choose now gets another one, the same on the title, in the scene and
#     in the run, and a card of the pilot page starts its own pilot.

const T := preload("res://tests/support/t.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Profile := preload("res://src/core/profile.gd")

const WAIT_S := 120
const STRAIGHT := {"scene": false, "wait": false, "free": false}

var _t := T.new("play_real_way_test")
var _game
var _runs := [0]


class Watched extends "res://src/game.gd":
	func _take_live() -> bool:
		return not bot_driven

	func be_a_first_start() -> void:
		_first_start = true
		_started_cold = true


func _initialize() -> void:
	_run.call_deferred()


func _until(done: Callable) -> bool:
	for i in WAIT_S * 60:
		if done.call():
			return true
		await process_frame
	return done.call()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key)
		await process_frame


func _shot() -> String:
	return _game.camp_morning.shot() if _game.morning_playing() else ""


func _folder(what: String) -> String:
	var folder := "user://play-real-way-%d-%s" % [OS.get_process_id(), what]
	DirAccess.make_dir_recursive_absolute(folder)
	return folder


func _boot(folder: String, first_start := false) -> void:
	_game = Watched.new()
	_game.staged_boot_override = true
	_game.storage_dir = folder
	_game.set_meta(&"intro_hold", true)
	root.add_child(_game)
	if first_start:
		_game.be_a_first_start()
	await _game.prepare()
	await _until(func(): return _game.screens.button_for("start") != null)


# Play, until the ball is in the park: whether Camp's scene showed, and whether anybody waited for it.
func _straight() -> Dictionary:
	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	var saw := {"scene": false, "wait": false, "free": false}
	for i in WAIT_S * 60:
		if _game.flow.in_stage():
			break
		saw.scene = saw.scene or _game.morning_playing()
		saw.wait = saw.wait or (_game.gameplay_ready() and _game.play_pending())
		var play: Button = _game.screens.button_for("start")
		saw.free = saw.free or play != null and _game.flow.state_name() == "title" and (play.text != "Starting" or not play.disabled)
		await process_frame
	return saw


func _fall() -> void:
	await _until(func(): return not _game.launch_take.busy())
	_game.run.damage(9999.0, "test")
	await _until(func(): return _game.flow.state_name() == "dead")


func _pictures() -> Array:
	var seen := []
	for i in WAIT_S * 60:
		if _shot() != "" and (seen.is_empty() or seen[-1] != _shot()):
			seen.append(_shot())
		if not _game.morning_playing():
			break
		await process_frame
	return seen


func _first_start() -> void:
	var folder := _folder("first-start")
	await _boot(folder, true)
	_t.eq("a computer's first start: no scene, no wait for Camp and a Play that says it starts", await _straight(), STRAIGHT)
	_t.check("and the run begins in the first park", _game.flow.in_stage() and _game.run.stage == 1)
	_t.check("with the ball in the player's hands", await _until(func(): return _game.flow.hands_on() and not _game.launch_take.busy()))
	await _fall()
	_game.flow.show_title()
	await _until(func(): return _game.screens.button_for("start") != null)
	await _frames(30)
	_t.eq("nor for the next run of that sitting", await _straight(), STRAIGHT)
	await _fall()
	_game.free()
	await _boot(folder)
	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	await _until(_game.morning_playing)
	_t.eq("the next start of the program makes the whole scene up", await _pictures(), ["cup", "clock", "ball"])
	await _until(_game.flow.in_stage)
	_game.free()


func _looks_away() -> void:
	await _boot(_folder("away"), true)
	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	_t.check("somebody looks away while the game loads", _game.play_pending() and _game.get_node_or_null("AutoPause") == null)
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _until(_game.flow.in_stage)
	var menu = _game.get_node("PauseMenu")
	await _until(menu.is_open)
	_t.check("and finds the run in the pause menu", menu.is_open() and paused and _game.run.stage == 1)
	menu.close()
	root.propagate_notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN)
	_game.free()


func _boot_older(last: Resource, what: String) -> void:
	var folder := _folder(what)
	var profile := Profile.new(folder.path_join("profile.json"))
	profile.load_profile()
	for def in ClassDef.all():
		profile.unlock_pilot(def.id)
	profile.set_last_pilot(last.id)
	_t.check("%s: the older save is written" % what, profile.save(), profile.last_error)
	await _boot(folder)


func _goes_choosing() -> void:
	await _boot_older(ClassDef.all()[0], "choosing")
	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	await _until(_game.screens.roster_ready)
	_t.check("the pilots are there before the game is ready", _game.play_pending() and not _game.gameplay_ready())
	await _key(KEY_P)
	_t.check("their page takes Play back", _game.flow.state_name() == "class_select" and not _game.play_pending())
	await _key(KEY_ESCAPE)
	await _until(_game.gameplay_ready)
	await _frames(30)
	_t.check("and nothing starts on the title afterwards", _game.flow.state_name() == "title" and not _game.play_pending()
		and not _game.morning_playing() and not _game.launch_take.busy(), _game.flow.state_name())
	_game.free()


func _older(last: Resource, by_card: bool) -> void:
	await _boot_older(last, last.id)
	var wanted: Resource
	if by_card:
		await _until(_game.gameplay_ready)
		await _key(KEY_P)
		await _until(_game.screens.roster_ready)
		var card = _game.screens.class_cards()[-1]
		wanted = card.def
		await _key(KEY_1 + _game.screens.class_cards().size() - 1)
	else:
		_game.screens.button_for("start").grab_focus()
		await _key(KEY_SPACE)
		_t.check("%s last: Play waits" % last.display_name, _game.play_pending())
		await _until(_game.gameplay_ready)
		wanted = _game.gate_pilot()
		var stage = _game.presentation.title_stage
		_t.check("%s last: the title shows who will roll" % last.display_name, stage == null or stage.hero_id == wanted.id)
	_t.check("%s last: it is one who can be chosen" % last.display_name, wanted.body_ready, wanted.display_name)
	await _until(_game.morning_playing)
	var in_ball: Resource = _game.camp_morning.pilot() if _game.morning_playing() else null
	_t.check("%s last: the same one sits in the scene" % last.display_name, in_ball != null and in_ball.id == wanted.id,
		String(in_ball.id) if in_ball != null else "no scene")
	await _until(_game.flow.in_stage)
	_t.eq("%s last: and rolls into the park" % last.display_name, _game.run.class_id(), wanted.id)
	_game.free()


func _run() -> void:
	await _boot(_folder("new"))
	_game.events.run_started.connect(func(_class_id: String): _runs[0] += 1)
	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	_t.check("Play waits while the game loads", _game.play_pending() and not _game.gameplay_ready())
	await _key(KEY_G)
	_t.check("the settings open meanwhile and take Play back", _game.screens.settings_open() and not _game.play_pending())
	await _key(KEY_ESCAPE)
	_t.check("they close again before the game is ready", not _game.screens.page_open() and not _game.gameplay_ready())
	_t.check("and Play can be pressed", _game.screens.button_for("start").text == "Play" and not _game.screens.button_for("start").disabled)
	await _key(KEY_K)
	_t.check("Camp waits as well while the game loads", _game.play_pending() and not _game.gameplay_ready())
	await _key(KEY_G)
	await _key(KEY_ESCAPE)
	await _until(_game.gameplay_ready)
	await _frames(30)
	_t.check("nothing starts by itself", _game.flow.state_name() == "title" and not _game.play_pending() and not _game.screens.walking() and _runs[0] == 0)

	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	_t.check("Play waits for Camp", _game.play_pending() and not _game.camp_hub.built)
	await _key(KEY_K)
	await _until(_game.screens.walking)
	await _frames(30)
	_t.check("Camp takes Play back: the walk begins and no run does", _game.screens.walking() and not _game.play_pending()
		and not _game.morning_playing() and _runs[0] == 0)
	await _key(KEY_ESCAPE)
	await _until(func(): return not _game.screens.walking())
	await _until(_game.camp_hub.build_a_little)
	await _frames(60)
	_t.check("nor does one after the walk", _game.flow.state_name() == "title" and not _game.morning_playing() and not _game.launch_take.busy() and _runs[0] == 0)

	_game.screens.button_for("start").grab_focus()
	await _key(KEY_SPACE)
	await _until(_game.morning_playing)
	var early := 0
	while _game.morning_playing() and not _game.camp_morning.stands():
		await _key(KEY_F)
		early += 1
	_t.check("keys in the dark do not end the scene", early > 10 and _game.morning_playing() and not _game.camp_morning.seen(), "%d keys" % early)
	_t.eq("the whole scene plays", await _pictures(), ["cup", "clock", "ball"])
	_t.check("the launch covers its end", _game.launch_take.busy() and _game.launch_take.live)
	await _until(func(): return _game.flow.in_stage())
	_t.check("and one run begins in the first park", _runs[0] == 1 and _game.run.stage == 1 and _game.camera.cam.current, "%d runs" % _runs[0])
	_t.check("the day counts", _game.camp_morning.seen())
	_game.free()

	await _looks_away()
	await _goes_choosing()
	await _first_start()
	var waiting := ClassDef.all().filter(func(def): return not def.body_ready)
	for def: Resource in waiting:
		await _older(def, false)
	await _older(waiting[0], true)
	quit(_t.verdict())
