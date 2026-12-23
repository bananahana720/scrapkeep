# smoke: fixed-fps=30 (cards have their time by the game clock, so the waits are frames)
extends SceneTree

# An unlock card is never lost and never doubled: it waits while the ball is in play and through
# the ending, comes up once at the camp, and survives closing the game before it was shown.

const Game := preload("res://src/game.gd")
const Profile := preload("res://src/core/profile.gd")
const Achievements := preload("res://src/core/achievements.gd")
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
func _open_game():
	var game := Game.new()
	game.test_mode = true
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
