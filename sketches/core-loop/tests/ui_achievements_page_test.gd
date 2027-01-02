extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Achievements := preload("res://src/core/achievements.gd")
const AchievementsPage := preload("res://src/ui/achievements_page.gd")
const Secrets := preload("res://src/core/secrets.gd")
const WordBudget := preload("res://src/ui/word_budget.gd")
const Push := preload("res://tests/workshop/push.gd")
const Profile := preload("res://src/core/profile.gd")
const Progress := preload("res://src/core/progress.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ScreenBusy := preload("res://src/ui/screen_busy.gd")
const Hud := preload("res://src/ui/hud.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const T := preload("res://tests/support/t.gd")

# The title's achievements page and the toast for an earn (P3). On the real title, driven
# by its key and its button:
#   - A and the Achievements button open the page, Escape and Back close it;
#   - the page lists one row per achievement in table order, each in 15 words or fewer; an
#     unearned hidden row reads "???" and "Keep playing."; a counted row shows its progress
#     from Progress.count_of; an earned row shows its date;
#   - achievement_earned shows one toast with the row's name for 3 s; while a Warden fight
#     is live toasts wait, then show in order.
#   - 2026-10-10 (w13 B5 fix round, re-pin): a toast may carry a second "New look: <item>"
#     line (CUSTOMIZE section 4), so the toast checks expect Achievements.toast_text(id), the
#     one source of the toast's words, instead of bare names.
#   - PG10: a won run's bus facts earn first_win and mind_quieted, and the page shows both with their date.

const ROW_WORDS := 15
const EARNED_AT := 1790000000.0

var _t := T.new("ui_achievements_page_test")
var _game


# Hears the presses nothing above it marked handled: the ones game.gd _input would get (test mode hides that).
class Leak extends Node:
	var presses := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_pressed():
			presses += 1


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _settle(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= _game.get_process_delta_time()


# Waits for a card other than the last one returned to come up and returns it ([] at the bound). The
# bound is the source's own constants plus 60 frames: the screen's quiet hold for the first card after a
# fight (screen_busy.gd SETTLE), a card's life (hud.gd ACH_TOTAL) for each next, and the Warden's own earn, raised by the break itself,
# may also need the quiet hold.
var _last_toast: Array[String] = []


func _next_toast(bound: float) -> Array[String]:
	var limit := bound + 1.0
	while (_game.hud.ach_toasts().is_empty() or _game.hud.ach_toasts() == _last_toast) and limit > 0.0:
		await _settle(0.05)
		limit -= 0.05
	_last_toast = _game.hud.ach_toasts()
	return _last_toast


func _run() -> void:
	while _game.flow == null:
		await process_frame
	# The title track can be discovered while the player browses the page.
	for id in TuneRows.ids():
		_game.audio().knows_tune(String(id))
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	var screens = _game.screens
	await _settle(0.6)
	_t.eq("P3-3 the game starts on the title", _game.flow.state_name(), "title")
	_game.screen_key(KEY_A)
	_t.check("P3-3 the A key opens the page", screens.achievements_open() and not screens.help_open(), "open %s" % screens.achievements_open())
	_game.screen_key(KEY_H)
	_t.check("P3-3 H does not open Help over it", not screens.help_open(), "help %s" % screens.help_open())
	Push.key(root, KEY_ESCAPE)
	await _frames(2)
	_t.check("P3-3 Escape closes it", not screens.achievements_open() and _game.flow.state_name() == "title", "open %s" % screens.achievements_open())
	@warning_ignore("unsafe_method_access")
	_game.screen_key(KEY_A)
	await _frames(2)
	_t.check("P3-3 it opens again", screens.achievements_open(), "open %s" % screens.achievements_open())
	var page = screens.achievements_page()
	var rows: Dictionary = page.rows
	# 2026-10-17 (first-win secrets): the six secret paint rows stay off the page until earned.
	_t.eq("P3-3 one row per achievement", rows.keys(), _listed())
	for tier in range(1, 6):
		var id := "hard_rung_%d" % tier
		var prize := Achievements.reward_of(id)
		_t.check("Hard %d offers a look" % tier, rows.has(id) and prize.has("cosmetic"))
	await _frames(2)
	_t.check("Back stays visible during page entry", root.get_visible_rect().encloses(page.back.get_global_rect()))
	await _reach_rows(page)
	_keys_stay(page)
	page.back.grab_focus()
	Push.pad(root, JOY_BUTTON_A)
	await _frames(2)
	_t.check("pad A activates focused Back", not screens.achievements_open())
	_game.screen_key(KEY_A)
	await _settle(0.6)
	rows = page.rows
	var long := rows.keys().filter(func(id): return _words_of(AchievementsPage.reading(id, _game.ctx.profile, _game.progress)) > ROW_WORDS)
	_t.check("P3-3 every mark says 15 words or fewer", long.is_empty(), "long %s" % [long])
	var hidden := AchievementsPage.reading("clean_win", _game.ctx.profile, _game.progress)
	_t.check("P3-3 an unearned hidden row is ???", hidden["name"] == "???" and hidden["text"] == "Keep playing." and hidden["note"] == "", "%s" % [hidden])
	_t.check("P3-3 the page shows it so", _said(page, "clean_win").has("???") and _said(page, "clean_win").has("Keep playing."), "%s" % [_said(page, "clean_win")])
	_t.check("P3-3 a counted row shows its progress", _said(page, "kills_100").has("0 / 100"), "%s" % [_said(page, "kills_100")])
	_t.check("P3-3 a row with a count of one shows none", not _said(page, "first_win").any(func(s): return s.contains("/")), "%s" % [_said(page, "first_win")])
	_game.ctx.profile.add_stat("ach.kills_100", 37.0)
	_game.ctx.profile.earn("first_win", EARNED_AT)
	_game.ctx.profile.earn("clean_win", EARNED_AT)
	_t.near("P3-3 count_of reads the saved count", _game.progress.count_of("kills_100"), 37.0)
	screens.toggle_achievements()
	screens.toggle_achievements()
	rows = page.rows
	_t.check("P3-3 progress follows count_of", _said(page, "kills_100").has("37 / 100"), "%s" % [_said(page, "kills_100")])
	var stamp := Time.get_date_string_from_unix_time(int(EARNED_AT))
	_t.check("P3-3 an earned row shows its date", _said(page, "first_win").has(stamp), "%s want %s" % [_said(page, "first_win"), stamp])
	_t.check("P3-3 an earned hidden row shows its name", _said(page, "clean_win").has("Clean Run"), "%s" % [_said(page, "clean_win")])
	Push.click(root, screens.button_for("back"))
	await _frames(2)
	_t.check("P3-3 Back closes it", not screens.achievements_open(), "open %s" % screens.achievements_open())
	# The toast.
	_game.flow.force_warden = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	# The cold open has the floor first (plates wait for a flourish's reading matter); this is about the plates.
	_game.presentation.flourish.stop_all()
	await _settle(0.5)
	var hud = _game.hud
	_game.events.achievement_earned.emit("first_win")
	await _settle(0.5)
	_t.check("P3-5 an earn during a run shows nothing and waits", hud.ach_toasts().is_empty() and hud.ach_waiting() == [Achievements.toast_text("first_win")],
		"showing %s waiting %s" % [hud.ach_toasts(), hud.ach_waiting()])
	_game.flow._engage()
	_t.check("P3-5 the Warden fight is live", _game.flow.engaged() and _game.flow.sealed, "engaged %s sealed %s" % [_game.flow.engaged(), _game.flow.sealed])
	_game.events.achievement_earned.emit("first_event")
	_game.events.achievement_earned.emit("full_rack")
	_game.flow._unseal()
	# The Warden's crowd is removed for real (its telegraphs would keep the screen loud), and the
	# director spawns no next one, so the bounds below are the source's constants alone.
	_game.ctx.calm = true
	for node in _game.get_tree().get_nodes_in_group("enemy"):
		node.queue_free()
	await _settle(0.5)
	var earned: Array = ["first_win", "first_event", "full_rack", "warden_broken"].map(func(id): return Achievements.toast_text(id))
	_t.check("P3-5 after the fight the run is still on, so they all wait", hud.ach_toasts().is_empty() and hud.ach_waiting().slice(0, earned.size()) == earned,
		"showing %s waiting %s" % [hud.ach_toasts(), hud.ach_waiting()])
	# Back at Camp the screen has to be quiet for two seconds (screen_busy.gd), then the notes come one
	# at a time in the order earned: each is awaited, and a note that never shows fails the check.
	_game.flow.show_title()
	_t.eq("P3-5 once the run is left the first shows", await _next_toast(Hud.ACH_TOTAL + ScreenBusy.SETTLE), [earned[0]])
	for i in [1, 2, 3]:
		_t.eq("P3-5 then the next, in order (%d)" % i, await _next_toast(Hud.ACH_TOTAL + ScreenBusy.SETTLE), [earned[i]])
	_t.check("P3-5 no record card joined that line", hud.tune_waiting().is_empty(), "%s" % [hud.tune_waiting()])
	# 2026-10-05 (wave 14, prog-G10): the page after a won run's bus facts, on its own bus.
	var bus = GameEvents.new()
	_game.add_child(bus)
	var fresh := Profile.new("%s/progression_win.json" % _game.storage_dir)
	fresh.load_profile()
	var progress := Progress.new()
	_game.add_child(progress)
	const NOW := 1700000000.0
	progress.setup(bus, _game.run, fresh, func(): return NOW)
	bus.run_started.emit("x")
	bus.world_entered.emit(3)
	bus.boss_defeated.emit()
	bus.run_ended.emit(true)
	page.refresh(fresh, progress)
	rows = page.rows
	var won_stamp := Time.get_date_string_from_unix_time(int(NOW))
	var fw := _said(page, "first_win")
	var mq := _said(page, "mind_quieted")
	var fr := _said(page, "full_rack")
	_t.check("PG10 first_win row shows its name and date", fw.has(String(Achievements.row("first_win")["name"])) and fw.has(won_stamp), "%s" % [fw])
	_t.check("PG10 mind_quieted row shows its name and date", mq.has(String(Achievements.row("mind_quieted")["name"])) and mq.has(won_stamp), "%s" % [mq])
	_t.check("PG10 full_rack stays unearned", not AchievementsPage.reading("full_rack", fresh, progress)["earned"] and not fr.has(won_stamp), "%s" % [fr])
	_t.eq("PG10 first_win counted once", progress.count_of("first_win"), 1.0)
	_t.check("a normal win earns no Hard reward", not fresh.earned("hard_rung_1"))
	_game.run.run_tier = 2
	bus.run_started.emit("pylon_engineer")
	bus.run_ended.emit(true)
	for tier in range(1, 4):
		var id := "hard_rung_%d" % tier
		var look: String = Achievements.reward_of(id).cosmetic
		_t.eq("Hard 2 pays through rung %d" % tier, fresh.has_cosmetic(look), tier <= 2)
	progress.free()
	bus.free()
	_game.queue_free()
	quit(_t.verdict())


func _words_of(read: Dictionary) -> int:
	return WordBudget.words_in("%s %s %s" % [read["name"], read["text"], read["note"]])


# What the page says once this mark is chosen.
func _said(page: AchievementsPage, id: String) -> Array:
	var mark: Control = page.rows[id]
	mark.focus_entered.emit()
	return Array(page.said())


func _reach_rows(page: AchievementsPage) -> void:
	var original := root.size
	var original_scale := root.content_scale_size
	await _settle(0.6)
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = resolution
		root.content_scale_size = resolution
		await _frames(5)
		_t.eq("viewport checks actual resolution", Vector2i(root.get_visible_rect().size), resolution)
		var view := root.get_visible_rect()
		var wall: Rect2 = page.list_rect()
		_t.check("the wall sits inside the view at %s" % resolution, view.encloses(wall), "view %s wall %s" % [view, wall])
		_t.check("the wall is centred at %s" % resolution, absf(wall.get_center().x - view.get_center().x) <= 2.0, "view %s wall %s" % [view, wall])
		_t.check("Back is in view at %s" % resolution, view.encloses(page.back.get_global_rect()), str(page.back.get_global_rect()))
		var marks: Array[Control] = []
		marks.assign(page.rows.values())
		for pad: bool in [false, true]:
			# Along each line of marks and down to the next, to and fro, as a hand goes over the wall.
			marks[0].grab_focus()
			var reached := {}
			var step := 1
			var at := 0
			while at < marks.size():
				await process_frame
				if marks[at].has_focus():
					reached[marks[at]] = true
				var along := at + step
				var same_line: bool = along >= 0 and along < marks.size() and floori(along / float(AchievementsPage.COLUMNS)) == floori(at / float(AchievementsPage.COLUMNS))
				if same_line:
					_push(pad, "right" if step > 0 else "left")
					at = along
				else:
					_push(pad, "down")
					at += AchievementsPage.COLUMNS
					step = -step
					if at >= marks.size() and floori((marks.size() - 1) / float(AchievementsPage.COLUMNS)) == floori(at / float(AchievementsPage.COLUMNS)):
						at = marks.size() - 1
			await _frames(3)
			_t.eq("every mark is reached by %s at %s" % ["pad" if pad else "keyboard", resolution], reached.size(), marks.size())
			_t.check("down from the last line reaches Back at %s" % resolution, page.back.has_focus(), str(root.gui_get_focus_owner()))
	root.size = original
	root.content_scale_size = original_scale
	await _frames(5)


func _keys_stay(page: AchievementsPage) -> void:
	var marks: Array[Control] = []
	marks.assign(page.rows.values())
	var leak := Leak.new()
	root.add_child(leak)
	marks[0].grab_focus()
	var down: int = AchievementsPage.COLUMNS
	var walk: Array = [[KEY_A, 0], [KEY_D, 1], [KEY_S, down + 1], [KEY_A, down], [KEY_W, 0], [KEY_ENTER, 0], [KEY_SPACE, 0]]
	for step: Array in walk:
		var code: Key = step[0]
		var want: int = step[1]
		var before := leak.presses
		Push.key(root, code)
		var label := OS.get_keycode_string(code)
		_t.eq("%s on a mark goes no further than the page" % label, leak.presses - before, 0)
		_t.check("%s on a mark leaves the page open" % label, _game.screens.achievements_open())
		_t.check("%s leaves focus on mark %d" % [label, want], marks[want].has_focus(), str(root.gui_get_focus_owner()))
	leak.free()


func _push(pad: bool, way: String) -> void:
	if pad:
		Push.pad(root, {"right": JOY_BUTTON_DPAD_RIGHT, "left": JOY_BUTTON_DPAD_LEFT, "down": JOY_BUTTON_DPAD_DOWN}[way])
	else:
		Push.key(root, {"right": KEY_RIGHT, "left": KEY_LEFT, "down": KEY_DOWN}[way])


# The rows the page lists for the game's profile: every row but the shut ones.
func _listed() -> Array:
	return (Achievements.ids() + Achievements.hard_ids()).filter(func(id): return not Secrets.shut_row(id, _game.ctx.profile))
