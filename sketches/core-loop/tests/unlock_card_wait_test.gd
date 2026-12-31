# smoke: fixed-fps=30 (cards have their time by the game clock, so the waits are frames)
extends SceneTree
# guards: src/ui/hud.gd _raise_owed_words _raise_card
# guards: src/core/profile.gd owed_word_cards

# An unlock card is never lost and never doubled: it waits while the ball is in play and through
# the ending, comes up once at the camp, and survives closing the game before it was shown. So does the
# card of a record or a chapter. The card of
# the next morning uses none of its time, and shows the face of a pilot who became free that day, once.

const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const Achievements := preload("res://src/core/achievements.gd")
const NextMorning := preload("res://src/ui/next_morning.gd")
const T := preload("res://tests/support/t.gd")

# Long enough for three cards one after another, each with its quiet second before it.
const CAMP_FRAMES := 450

var _t := T.new("unlock_card_wait_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


# A sitting of the game on the one save folder of this test run.
func _open_game(runs := ""):
	var game := Game.new()
	game.test_mode = true
	# A game that keeps its runs ends a lost one for good, as a player's does.
	if runs != "":
		game.table = "park"
		game.run_store_path = runs
	root.add_child(game)
	await _frames(3)
	game.screens.prologue_enabled = false
	game.ctx.calm = true
	return game


# A test game deletes its save folder on the way out, so the profile as it lay on disk when the game
# closed is put back for the next sitting.
func _close_game(game) -> void:
	var path: String = game.storage_dir.path_join("profile.json")
	var on_disk := FileAccess.get_file_as_bytes(path)
	game.queue_free()
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_buffer(on_disk)


func _start_run(game) -> void:
	game.flow.press_start()
	await _frames(2)
	game.flow.choose_class(0)
	await _frames(5)


# Every unlock card that comes up over `count` frames, each once per time it appears, and the most cards
# of any kind up at once. The camp's music raises radio notes of its own, which are not unlocks.
func _watch(game, count: int) -> Dictionary:
	var unlocks: Array = Achievements.all_rows().keys().map(func(id): return Achievements.toast_text(id))
	var came: Array[String] = []
	var up := ""
	var most := 0
	for i in count:
		await process_frame
		var shown: Array[String] = game.hud.ach_toasts()
		most = maxi(most, shown.size())
		var now := shown[0] if not shown.is_empty() and shown[0] in unlocks else ""
		if now != "" and now != up:
			came.append(now)
		up = now
	return {"came": came, "most": most}


# How many times the card with these words comes up at the camp.
func _times_up(game, text: String) -> int:
	var times := 0
	var was := false
	for i in CAMP_FRAMES * 2:
		await process_frame
		var up: bool = text in game.hud.ach_toasts()
		times += 1 if up and not was else 0
		was = up
	return times


# Nobody touches the controls, so the morning card stands until a key comes: far longer than an unlock card needs.
func _lost_run() -> void:
	var runs := "user://unlock_card_wait_test_run.json"
	var game = await _open_game(runs)
	game.bot_driven = false
	var morning = game.next_morning
	morning.enabled = true
	morning.set_process(false)
	await _start_run(game)
	game.events.rescue_completed.emit("isles")
	_t.check("a pilot is free and the card for it is owed", game.ctx.profile.has_pilot("tally") and "isles_rescued" in game.ctx.profile.owed_cards(), str(game.ctx.profile.owed_cards()))
	await _to_morning_card(game)
	_t.eq("the morning card shows who is free now", morning.card.freed, ["tally"] as Array[String])
	var seen: Dictionary = await _watch(game, CAMP_FRAMES)
	_t.eq("no unlock card has its time under the morning card", seen.came, [] as Array[String])
	_t.check("and it is still owed", "isles_rescued" in game.ctx.profile.owed_cards(), str(game.ctx.profile.owed_cards()))
	await _go_on(game)
	await _to_morning_card(game)
	_t.eq("the next morning tells it no more", morning.card.freed, [] as Array[String])
	await _go_on(game)
	game.flow.show_title()
	# A lost run earns a card or two of its own, so there are more than three.
	seen = await _watch(game, CAMP_FRAMES * 2)
	_t.eq("at the camp the unlock card comes once", seen.came.count(Achievements.toast_text("isles_rescued")), 1)
	_t.eq("and nothing is owed after the lost runs", game.ctx.profile.owed_cards(), [] as Array[String])
	await _close_game(game)
	DirAccess.remove_absolute(runs)


func _to_morning_card(game) -> void:
	game.run.damage(9999.0, "chaser")
	await _step_morning(game, func() -> bool: return game.next_morning.phase == NextMorning.CARD)
	_t.check("the lost run is followed by a morning card that waits", game.next_morning.phase == NextMorning.CARD and game.next_morning.card.waits and paused)


func _go_on(game) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	game.next_morning.press(key)
	await _step_morning(game, func() -> bool: return not game.next_morning.busy())
	_t.check("a key goes on to the next run", game.flow.in_play() and not game.next_morning.busy(), game.flow.state_name())


func _step_morning(game, done: Callable) -> void:
	for i in 900:
		await process_frame
		game.next_morning.step(1.0 / 30.0)
		if done.call():
			return


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var first := Achievements.toast_text("first_event")

	# A save from before cards were marked: unlocks in it, nothing owed.
	var dir := "user://test-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var old := Profile.new(dir.path_join("profile.json"))
	old.load_profile()
	old.earn("dig_rescued", 100.0)
	old.earn("warden_broken", 200.0)
	_t.check("an old save with unlocks is written", old.save(), old.last_error)
	var game = await _open_game()
	_t.check("the old unlocks are in the save", game.ctx.profile.earned("dig_rescued") and game.ctx.profile.earned("warden_broken"))
	game.flow.show_title()
	var seen: Dictionary = await _watch(game, CAMP_FRAMES)
	_t.eq("an old save brings up no old cards", seen.came, [] as Array[String])

	# Earned in the last second, the next run started at once, then back to camp.
	await _start_run(game)
	game.events.milestone_won.emit("unlock_card_test")
	game.flow.new_run()
	_t.check("the unlock is earned and its card is owed", game.ctx.profile.earned("first_event")
		and game.ctx.profile.owed_cards() == (["first_event"] as Array[String]), str(game.ctx.profile.owed_cards()))
	seen = await _watch(game, 120)
	_t.eq("no card comes up while the next run plays", seen.came, [] as Array[String])
	game.flow.show_title()
	seen = await _watch(game, CAMP_FRAMES)
	_t.eq("back at camp the card is there once", seen.came, [first] as Array[String])
	_t.eq("and nothing is owed any more", game.ctx.profile.owed_cards(), [] as Array[String])
	await _start_run(game)
	game.flow.show_title()
	seen = await _watch(game, CAMP_FRAMES)
	_t.eq("and it does not come again at the next camp", seen.came, [] as Array[String])
	await _close_game(game)
	game = await _open_game()
	game.flow.show_title()
	seen = await _watch(game, CAMP_FRAMES)
	_t.eq("nor at the next start of the game", seen.came, [] as Array[String])

	# The game is closed between the unlock and its card.
	await _start_run(game)
	game.events.rescue_completed.emit("rivet")
	await _close_game(game)
	var closed: Array[String] = [Achievements.toast_text("rivet_rescued"), Achievements.toast_text("ach_d7_fern")]
	game = await _open_game()
	game.flow.show_title()
	seen = await _watch(game, CAMP_FRAMES)
	_t.eq("a card the game closed on comes once at the next start", seen.came, closed)
	await _close_game(game)

	# A record's card is no unlock, and the game closed on it keeps it too.
	var record := "Kept Record\nOn Moss's jukebox at camp"
	game = await _open_game()
	await _start_run(game)
	game.hud.tune_found("Kept Record")
	await _close_game(game)
	game = await _open_game()
	game.flow.show_title()
	_t.eq("a record's card the game closed on comes once at the next start", await _times_up(game, record), 1)
	await _close_game(game)
	game = await _open_game()
	game.flow.show_title()
	_t.eq("and it does not come at the start after that", await _times_up(game, record), 0)
	await _close_game(game)

	await _lost_run()

	# Three owed at once, with the ending on the screen first.
	var saved := Profile.new(dir.path_join("profile.json"))
	saved.load_profile()
	for id in ["kills_100", "full_rack", "waking_stilled"]:
		saved.earn(id, 300.0)
		saved.owe_card(id)
	_t.check("three owed cards are in the save", saved.save(), saved.last_error)
	var three: Array[String] = []
	for id in ["kills_100", "full_rack", "waking_stilled"]:
		three.append(Achievements.toast_text(id))
	game = await _open_game()
	game.bot_driven = false
	game.screens.start_ending_sequence()
	seen = await _watch(game, 150)
	_t.check("the ending is up", game.screens.ending_open())
	_t.eq("no card lies over the ending", seen.came, [] as Array[String])
	game.screens.ending_sequence.finished.emit()
	game.flow.show_title()
	seen = await _watch(game, CAMP_FRAMES)
	_t.eq("after it, each owed card comes once, in turn", seen.came, three)
	_t.eq("never two at once", seen.most, 1)
	_t.eq("and all are paid", game.ctx.profile.owed_cards(), [] as Array[String])

	await _close_game(game)
	quit(_t.verdict())
