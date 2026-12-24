extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Codex := preload("res://src/core/codex.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Secrets := preload("res://src/core/secrets.gd")
const Intent := preload("res://src/movement/intent.gd")

const DIR := "user://lore_unlock_test/"
const ZONES := ["1-1", "1-2", "2-1", "2-2", "3-1", "3-2"]

class Ctx:
	var stages = AlphaDefs
	var profile = null

class FakeFlow:
	var ctx := Ctx.new()

class FakeProfile:
	var can_save := false
	var seen: Array[String] = []
	var marked: Array[String] = []

	func is_seen(id: String) -> bool:
		return id in seen

	func mark_seen(id: String) -> bool:
		marked.append(id)
		seen.append(id)
		return true

var _t
var _events
var _codex
var _found: Array[String] = []


func _initialize() -> void:
	_t = T.new("lore_unlock_test")
	_check_codex()
	_check_park_notes()
	_check_profile()
	_events.free()
	_codex.free()
	await _check_hud()
	quit(_t.verdict())


func _fresh(dir: String):
	if _codex != null:
		_codex.free()
		_events.free()
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.remove_absolute(dir.path_join(Codex.STATE_FILE))
	_events = GameEvents.new()
	_codex = Codex.new()
	_codex.setup(_events, null, FakeFlow.new(), dir)
	_found = []
	_codex.lore_found.connect(func(id: String): _found.append(id))


func _moment(i: int) -> void:
	match i:
		0: _events.activity_done.emit("enemy_camp", Vector3.ZERO)
		1: _events.world_fact.emit("wall_crumbled", Vector3.ZERO)
		2: _events.rescue_completed.emit("rivet")
		3: _events.part_gained.emit(_relic_part(), "chest")
		4:
			_events.posture_changed.emit(null, 100.0, true)
			_events.posture_changed.emit(null, 0.0, false)
		5: _events.beacon_unsealed.emit(1)
		6: _events.stage_cleared.emit(1)


func _relic_part() -> String:
	var Relics := load("res://src/build/relics.gd")
	return Relics.part_of(Relics.ids()[0])


func _ids(kind: String, zone := "") -> Array:
	return LoreRows.ROWS.filter(func(r): return r["kind"] == kind and (zone == "" or r["zone"] == zone)).map(func(r): return r["id"])


func _zone_known(zone: String) -> int:
	return _ids("field_note", zone).filter(func(id): return _codex.known(id)).size()


func _check_codex() -> void:
	_fresh(DIR)
	for z in ZONES.size():
		_events.stage_entered.emit(z + 1, false)
		for m in _ids("field_note", ZONES[z]).size():
			_moment(m % 7)
	var notes := _ids("field_note")
	var exchanges := _ids("exchange")
	_t.check("at least seven field notes per zone", ZONES.all(func(zone): return _ids("field_note", zone).size() >= 7))
	_t.eq("all field notes known", notes.filter(func(id): return _codex.known(id)).size(), notes.size())
	_t.eq("all 18 exchange rows known", exchanges.filter(func(id): return _codex.known(id)).size(), 18)
	_t.eq("lore_found fired once per note, in row order", _found, notes)
	var before: Array = _codex.discovered().duplicate()
	_moment(0)
	_t.eq("a moment with nothing unknown changes nothing", _codex.discovered().size(), before.size())
	_t.eq("no intro row was touched", _ids("intro").filter(func(id): return _codex.known(id)).size(), 0)

	var first := _ids("field_note", "1-1").size()
	var second := _ids("field_note", "1-2").size()
	_fresh(DIR)
	_events.stage_entered.emit(1, false)
	for m in 7:
		_moment(m)
	_t.eq("seven moments find the first seven 1-1 notes", _found, _ids("field_note", "1-1").slice(0, 7))
	for m in range(7, first):
		_moment(m % 7)
	_t.eq("zone 1-1 full after one moment per note", _zone_known("1-1"), first)
	_events.stage_entered.emit(2, false)
	_moment(0)
	_t.eq("a 1-2 moment unlocks a 1-2 note while 1-1 is full", [_zone_known("1-1"), _zone_known("1-2")], [first, 1])
	for m in range(1, second):
		_moment(m % 7)
	_t.eq("1-2 full", _zone_known("1-2"), second)

	_fresh(DIR)
	_events.stage_entered.emit(2, false)
	for m in second:
		_moment(m % 7)
	_t.eq("1-2 full, 1-1 empty", [_zone_known("1-1"), _zone_known("1-2")], [0, second])
	_moment(0)
	_t.eq("a moment in full 1-2 unlocks the earliest 1-1 note", [_zone_known("1-1"), _found[-1]], [1, _ids("field_note", "1-1")[0]])

	var reload = Codex.new()
	reload.setup(_events, null, FakeFlow.new(), DIR)
	_t.eq("known notes survive a reload", _ids("field_note").filter(func(id): return reload.known(id)), _ids("field_note").filter(func(id): return _codex.known(id)))
	_t.check("reload kept the exchange rows", reload.known(_ids("exchange", "1-2")[0]))
	reload.free()


func _check_park_notes() -> void:
	var dir := DIR.path_join("park")
	_fresh(dir)
	_codex.flow.ctx.stages = ParkDefs
	var sites := {}
	for z in ZONES.size():
		var stage := z + 1
		var path := "res://src/world/park/%s.json" % ParkDefs.of(stage).map
		var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for site in Secrets.plate_sites(park):
			sites[site.note] = site.row
		_events.stage_entered.emit(stage, false)
		for i in _ids("field_note", ZONES[z]).size():
			_moment(i % 7)
	_t.eq("the six parks have distinct notes to visit", sites.size(), 36)
	_t.eq("the lookout's shoulder deck holds the waterfall log", sites.get("lore.park_islands.note.lookout"), "lookout_shoulder")
	_t.eq("the balloon ticket is at the mooring pad", sites.get("lore.park_islands.note.balloon"), "mooring_pad")
	_t.eq("the tram ticket is at the head of the line", sites.get("lore.park_islands.note.tram"), "tram_head")
	_t.eq("the charge tally is on the storm collector", sites.get("lore.park_crown.note.fleet"), "crown_collector")
	var notes := _ids("field_note")
	_t.eq("events leave all plates worth visiting", _found, notes.filter(func(id): return not sites.has(id)))
	var paid_once := true
	for id in sites:
		paid_once = _codex.file_note(id) and not _codex.file_note(id) and _found.count(id) == 1 and paid_once
	_t.check("every visit files one new note, once", paid_once)
	var first_visit: Array = _codex.discovered_this_run()
	_t.eq("the run log lists each physical visit once and in order", first_visit, sites.keys())
	_t.check("field notes count as world discoveries", sites.keys().all(func(id): return _codex.category_of(id) == "world"))
	_events.stage_entered.emit(ZONES.size(), true)
	_t.check("a retry rewinds the run log without losing the notes",
		_codex.discovered_this_run().is_empty() and sites.keys().all(func(id): return _codex.known(id)))
	var reload = Codex.new()
	reload.setup(_events, null, FakeFlow.new(), dir)
	_t.check("all field notes survive a reload", notes.all(func(id): return reload.known(id)))
	reload.free()


func _check_profile() -> void:
	_fresh(DIR.path_join("profile"))
	var profile := FakeProfile.new()
	_codex.flow.ctx.profile = profile
	var id := "fixture.lore.profile"
	_codex.declare({"id": id, "category": "world", "name": "Profile note"})
	_t.check("profile fixture entry discovered", _codex.mark_discovered(id))
	_t.eq("unread flow profile entry is new", _codex.status(id), "new")
	_t.check("open_entry consumes flow profile", _codex.open_entry(id))
	_t.eq("flow profile mark_seen receives the entry id", profile.marked, [id])
	_t.eq("read flow profile entry becomes available", _codex.status(id), "available")


func _check_hud() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "alpha"
	root.add_child(game)
	await physics_frame
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.source = Intent.Scripted.new()
	await physics_frame
	var hud = game.hud
	# The cold open has the floor first (the pill waits for a flourish's reading matter); this is about the pill.
	game.presentation.flourish.stop_all()
	_t.check("no pulse before a note", not hud.lore_pulse_visible())
	game.codex.lore_found.emit("lore.spillway.note.shift")
	await process_frame
	_t.check("an unlock note never comes up over play", not hud.lore_pulse_visible())
	game.flow.end_run_summary(false)
	for i in 90:
		await process_frame
	_t.check("no pulse offers the key that opens the ended run's page", game.notes_blocked() and not hud.lore_pulse_visible())
	game.flow.show_title()
	await _pulse_up(game)
	_t.check("the pulse shows once the run is over", hud.lore_pulse_visible())
	hud._process(1.5)
	_t.check("the pulse holds at 1.5 s", hud.lore_pulse_visible())
	hud._process(1.6)
	_t.check("the pulse clears after 3 s", not hud.lore_pulse_visible())
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_BACK
	for press in [tab, pad]:
		game.notes.show_page(0)
		game.codex.lore_found.emit("lore.park_dam.note.plumb")
		await _pulse_up(game)
		press.pressed = true
		root.push_input(press)
		_t.check("the prompted button opens the new note", game.notes_held() and game.notes.current_page() == "notes")
		_t.check("opening the note dismisses its prompt", not hud.lore_pulse_visible())
		press.pressed = false
		root.push_input(press)
		_t.check("releasing the button closes the notes", not game.notes_held())
	root.remove_child(game)
	game.free()
	await process_frame


# The note waits for a quiet screen like any other card.
func _pulse_up(game) -> void:
	for i in 1200:
		if game.hud.lore_pulse_visible():
			return
		await process_frame
