extends SceneTree
# smoke: fixed-fps=60 (it counts physics frames until the hello, which follows the clock; on a busy computer the two drift apart)

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GreetingRows := preload("res://src/core/greeting_rows.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Codex := preload("res://src/core/codex.gd")
const Push := preload("res://tests/workshop/push.gd")
const T := preload("res://tests/support/t.gd")

const SETTLE_FRAMES := 12
# The driving lesson and the stage name hold the screen's one card before the crew speaks
# (src/ui/screen_busy.gd). These phases wait for the line, this many physics frames at most.
const SPOKEN := ["entry", "reach", "new_run", "fight"]
const CARDS_AHEAD := 1500

var _game
var _bubble
var _phase := "boot"
var _frames := 0
var _failures := 0


func _initialize() -> void:
	if T.new("ui_lore_wiring_test").refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "alpha"
	root.add_child(_game)


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _next(phase: String) -> void:
	_phase = phase
	_frames = 0


func _lines(zone: String, kind: String) -> Array:
	return LoreRows.ROWS.filter(func(row): return row["zone"] == zone and row["kind"] == kind)


func _said(row: Dictionary) -> bool:
	return _bubble.visible and _bubble.text == "%s: %s" % [row["speaker"], row["text"]]


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event, true)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	root.push_input(event, true)


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_frames += 1
	if _phase != "boot" and _frames < SETTLE_FRAMES:
		return false
	if _phase in SPOKEN and not _bubble.visible and not _game.presentation.reading() and _frames < CARDS_AHEAD:
		_game.player.set_velocity_now(Vector3.ZERO)
		return false
	var spillway := _lines("1-1", "exchange")
	match _phase:
		"boot":
			_game.ctx.calm = true
			_game.player.source = Intent.Scripted.new()
			_bubble = _game.get_node("Workshop").bubble
			_game.flow.press_start()
			_game.flow.choose_class(0)
			_next("entry")
		"entry":
			# A test's run has no opening, so the cold open's card starts with the stage and the
			# hello waits for it (bubble_gives_way_test). The card is not this test's subject.
			if _game.presentation.reading():
				_game.presentation.flourish.stop_all()
				_next("entry")
				return false
			_report("Spillway entry", _said(spillway[0]) and _bubble.showing(), _bubble.text)
			_bubble._process(30.0)
			_report("waits for advance", _said(spillway[0]), "simulated 30 seconds without input")
			_press("cl_jump")
			_press("ui_accept")
			_report("jump does not advance", _said(spillway[0]), _bubble.text)
			_press("cl_interact")
			_report("advance second line", _said(spillway[1]), _bubble.text)
			Push.key(root, KEY_ESCAPE)
			_report("Escape leaves the exchange alone", _said(spillway[1]), _bubble.text)
			_next("pause")
		"pause":
			_report("Escape pauses", _game.pause_toggled() or paused, "pause_toggled %s; paused %s" % [_game.pause_toggled(), paused])
			Push.key(root, KEY_ESCAPE)
			_press("cl_interact")
			_game.player.state.velocity = Vector3(0.0, 0.0, _game.ctx.tuning.f("cruise") + 2.0)
			_bubble._process(0.016)
			_report("a line that just came up stays readable at cruise", _said(spillway[2]) and _bubble.visible, "visible %s; text '%s'" % [_bubble.visible, _bubble.text])
			_bubble._process(30.0)
			_report("moving at cruise dismisses it once it could be read", not _bubble.visible and _bubble.text == "", "visible %s; text '%s'" % [_bubble.visible, _bubble.text])
			_game.player.state.velocity = Vector3.ZERO
			_press("cl_interact")
			_next("skipped")
		"skipped":
			_report("dismissed has no next line", not _bubble.visible and _bubble.text == "", _bubble.text)
			_game.flow.enter_stage(1, Vector3.ZERO, true)
			_next("retry")
		"retry":
			_report("same zone stays silent", not _bubble.visible and _bubble.text == "", "retry within the same run")
			_check_notes()
			_game.flow.enter_stage(2, Vector3.ZERO, false)
			_next("reach")
		"reach":
			var reach := _lines("1-2", "exchange")
			_report("Reach entry", _said(reach[0]), _bubble.text)
			_press("cl_interact")
			_report("action advances", _said(reach[1]), _bubble.text)
			_press("cl_interact")
			_report("third row in order", _said(reach[2]), _bubble.text)
			_press("cl_interact")
			_report("last line ends exchange", not _bubble.visible and _bubble.text == "", "all three lines completed")
			_game.flow.enter_stage(2, Vector3.ZERO, true)
			_next("completed")
		"completed":
			_report("completed zone stays silent", not _bubble.visible, "Reach retry within the same run")
			_game.flow.new_run()
			_next("new_run")
		"new_run":
			if _game.presentation.reading():
				_game.presentation.flourish.stop_all()
				_next("new_run")
				return false
			_report("the next run greets with the next words", _said(GreetingRows.again("1-1", 2)), _bubble.text)
			_report("note survives new run", _game.notes.note_entries().any(func(row): return row.id == _lines("1-1", "field_note")[0].id), "saved codex id remains known")
			var warden_intro: Dictionary = _lines("1-1", "intro")[0]
			_game.flow._read_sighting(_game.flow._warden_at)
			_report("a Warden sighted during the entry exchange waits it out", _said(GreetingRows.again("1-1", 2)), _bubble.text)
			_bubble.dismiss_exchange()
			_report("Warden sighting shows the Warden intro before the fight", _bubble.visible and _bubble.text == String(warden_intro["text"]), _bubble.text)
			_game.flow._engage()
			_report("Warden engagement clears the intro: no intro inside a fight", not _bubble.visible and _bubble.text == "", _bubble.text)
			_game.flow.enter_stage(2, Vector3.ZERO, false)
			_next("fight")
		"fight":
			var reach_intro: Dictionary = _lines("1-2", "intro")[0]
			_bubble.dismiss_exchange()
			_game.flow._read_sighting(_game.flow._warden_at)
			_report("stage-2 sighting shows that zone's Warden intro", _bubble.text == String(reach_intro["text"]), _bubble.text)
			_game.flow._engage()
			_report("stage-2 engagement clears it", not _bubble.visible and _bubble.text == "", _bubble.text)
			_report("no exchange during Warden fight", not _said(_lines("1-2", "exchange")[0]) and not _said(spillway[0]), "advance and entry signal cannot resume an exchange")
			_game.flow.enter_stage(2, Vector3.ZERO, true)
			_next("retry_after_fight")
		"retry_after_fight":
			_bubble.dismiss_exchange()
			_game.flow._read_sighting(_game.flow._warden_at)
			_report("a Warden intro the fight cut off is written on the retry", _bubble.visible and _bubble.text == String(_lines("1-2", "intro")[0]["text"]), _bubble.text)
			print("ui_lore_wiring_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
			quit(0 if _failures == 0 else 1)
			return true
	return false


func _check_notes() -> void:
	var lore_notes := LoreRows.ROWS.filter(func(row): return row["kind"] == "field_note")
	var found: Dictionary = lore_notes[0]
	_game.codex.declare({"id": found["id"], "category": "world", "name": "Field note", "text": found["text"]})
	_game.codex.mark_discovered(found["id"])
	var saved := Codex.new()
	saved.setup(_game.events, _game.run, null, _game.storage_dir)
	_report("note saved in profile codex", _game.codex.last_error == "" and saved.known(found["id"]), "fresh codex reads the discovered lore id")
	saved.free()
	var notes = _game.notes
	var entries: Array = notes.note_entries()
	_report("one discovery shows one complete entry", entries.size() == 1 and entries[0].text == found.text, str(entries.size()))
	_report("unread notes include no text or placeholders", not entries.any(func(row): return row.id == lore_notes[1].id), "second note is still out in the world")
	_game.hold_notes(true)
	notes.show_page(notes.pages().find("notes"))
	var page := _page_text(notes)
	_report("Notes opens on the discovery", notes.current_page() == "notes" and notes.tab_label() == "Notes"
			and page.contains("Spillway gates opened four times before breakfast."), page.left(90))
	_report("no locked rows or spoilers", not page.contains("Locked") and not page.contains(lore_notes[1].text), page.left(90))
	var last: Dictionary = lore_notes.back()
	_game.codex.file_note(last.id)
	notes.show_page(notes.pages().find("notes"))
	page = _page_text(notes)
	entries = notes.note_entries()
	_report("reading order follows most recent discovery", entries.size() == 2 and entries[0].id == last.id and entries[1].id == found.id,
		"last authored note acquired second")
	var top := page.find("Four fingers of the big glove")
	var earlier := page.find("Spillway gates opened four times")
	_report("latest note appears above the previous one", top >= 0 and earlier > top, page.left(130))
	for row in lore_notes:
		_game.codex.file_note(row.id)
	notes.show_page(notes.pages().find("notes"))
	page = _page_text(notes).to_lower()
	var missing := []
	for row in lore_notes:
		var parts := String(row.text).split(": ", true, 1)
		if not page.contains(parts[0].to_lower()) or not page.contains(parts[1].to_lower()):
			missing.append(row.id)
	_report("all collected notes retain their full text", missing.is_empty(), str(missing))
	var enemies: Array = _game.codex.entries("enemy")
	var last_enemy: Dictionary = enemies.back()
	_game.codex.mark_known(last_enemy.id)
	notes.show_page(notes.pages().find("enemy"))
	page = _page_text(notes)
	_report("the last enemy is readable before the unsolved clues", page.contains(last_enemy.name)
			and page.contains(_game.codex.entry_detail(last_enemy.id)) and page.find(last_enemy.name) >= 0 and page.find(last_enemy.name) < page.find(enemies[0].hint), page.left(150))
	missing.clear()
	for enemy in enemies:
		if not enemy.known and enemy.id != last_enemy.id and not page.contains(enemy.hint):
			missing.append(enemy.id)
	_report("clues reach the last page without exposing hidden answers", missing.is_empty() and not page.contains(enemies[0].name), str(missing))
	notes.show_page(notes.pages().find("build"))
	var hint: String = _game.codex.entries("build")[0].hint
	page = _page_text(notes)
	_report("identical clues print once", page.count(hint) == 1 and not page.contains("???"), page.left(180))
	_game.hold_notes(false)


func _page_text(notes) -> String:
	var readers: Array = notes.find_children("*", "RichTextLabel", true, false)
	return readers[0].get_parsed_text() if readers.size() == 1 else ""
