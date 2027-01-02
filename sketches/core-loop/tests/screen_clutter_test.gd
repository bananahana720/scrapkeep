extends SceneTree
# guards: src/ui/screens.gd _on_flow_changed, src/ui/pause_menu.gd setup

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WordBudget := preload("res://src/core/word_budget.gd")
const T := preload("res://tests/support/t.gd")

# The title, the achievements, the pause menu and the pages after a run stay bare: no helper text, badges, boxes in
# boxes or repeated
# numbers creeping back. Each page has a cap on what a player has to look past (WordBudget.clutter),
# and still holds its buttons and, after a loss, what broke the ball and what answers it.
#
# The caps sit a little above what the pages show today. A page that needs more has to earn it: raise
# its cap in the same change, on purpose.
#
# PLANT --plant-stat-box -> [title: no more pieces than the page needs], [achievements: no more pieces than the page needs], [death: no more pieces than the page needs], [lost run: no more pieces than the page needs], [won run: no more pieces than the page needs], [pause: no more pieces than the page needs]

# Pieces and words a page may show.
const CAPS := {
	"title": {"total": 11, "words": 10},
	# One mark for each achievement, and the words of one of them.
	"achievements": {"total": 90, "words": 24},
	"death": {"total": 9, "words": 55},
	"lost run": {"total": 13, "words": 55},
	"won run": {"total": 12, "words": 20},
	"pause": {"total": 37, "words": 46},
}
const SETTLE_FRAMES := 30

@warning_ignore_start("unsafe_method_access", "return_value_discarded")
var _t := T.new("screen_clutter_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


# The fault to catch: a box holding a number and what it counts, twice over.
func _plant_stat_boxes(layer: Node) -> Node:
	var row := HBoxContainer.new()
	row.position = Vector2(40.0, 40.0)
	for words: String in ["Stage", "Time"]:
		var box := PanelContainer.new()
		var column := VBoxContainer.new()
		for text: String in ["1", words]:
			var label := Label.new()
			label.text = text
			column.add_child(label)
		box.add_child(column)
		row.add_child(box)
	layer.add_child(row)
	return row


func _page(page: String, buttons: Array[String]) -> void:
	await _frames(SETTLE_FRAMES)
	var plant: Node = null
	if T.plant_active("--plant-stat-box"):
		# The screens hide themselves during a run (screens.gd, MENU_STATES), so behind the pause menu nothing on them counts.
		var layer: Node = _game.screens
		if page == "pause":
			layer = _game.get_node("PauseMenu")
		plant = _plant_stat_boxes(layer)
		await _frames(2)
	var seen: Dictionary = WordBudget.clutter(root)
	var cap: Dictionary = CAPS[page]
	_t.check("%s: no more pieces than the page needs" % page, int(seen["total"]) <= int(cap["total"]), "%s, cap %d" % [seen, int(cap["total"])])
	_t.check("%s: no more words than the page needs" % page, int(seen["words"]) <= int(cap["words"]), "%d, cap %d" % [int(seen["words"]), int(cap["words"])])
	var missing := PackedStringArray()
	for action: String in buttons:
		# The pause menu holds its own rows; every other page's buttons are the screens'.
		var button: Control = _game.get_node("PauseMenu").row(action) if page == "pause" else _game.screens.button_for(action)
		if button == null or not button.is_visible_in_tree():
			missing.append(action)
	_t.check("%s: its buttons are there" % page, missing.is_empty(), "missing %s" % ", ".join(missing))
	if plant != null:
		plant.free()


# What broke the ball and what answers it have to be readable on the page.
func _says_the_loss(page: String) -> void:
	var cause: String = _game.flow.death_cause
	var tip: String = _game.flow.death_tip
	var said: String = _game.screens.said_body()
	_t.check("%s: names the cause of death and its answer" % page,
		cause != "" and tip != "" and said.contains(cause) and said.contains(tip), said.replace("\n", " | "))


# Only the way out shows a picture of its key.
func _only_resume_shows_a_key() -> void:
	var menu := _game.get_node("PauseMenu")
	var rows: Array = menu.get("ROWS")
	var seen := 0
	var badged := PackedStringArray()
	for spec: Dictionary in rows:
		var id := String(spec["id"])
		var row: Control = menu.row(id)
		if id == "resume" or not row.is_visible_in_tree():
			continue
		seen += 1
		if not bool(row.get("bare")):
			badged.append(id)
	_t.check("pause: no key badge on any row but resume", seen > 0 and badged.is_empty(), "%d rows, badged: %s" % [seen, ", ".join(badged)])


# A run with its picks taken and eight kinds of panel fitted, paused.
func _open_pause() -> void:
	_game.flow.new_run()
	await _frames(10)
	var workshop: Node = _game.get_node("Workshop")
	var pick: Node = workshop.get("pick")
	while pick.is_open():
		workshop.choose(0)
		await _frames(20)
	workshop.close_all()
	await _frames(20)
	_game.run.panels.assign(["punch_rivet", "punch_rivet", "fin_plate", "splash_skirt", "ram_bumper", "vent_louvre", "winch_drum", "hull_tile", "rope_spool"])
	_game.get_node("PauseMenu").open()


func _start_run() -> void:
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(10)


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	await _frames(3)
	await _page("title", ["start", "camp", "settings", "help", "quit"])
	_game.screens.toggle_achievements()
	await _page("achievements", ["back"])
	_game.screens.toggle_achievements()

	await _start_run()
	_game.run.damage(9999.0, "chaser")
	await _page("death", ["new", "class"])
	_says_the_loss("death")

	# The same death, carried on to the page that ends the run.
	_game.flow.end_run_summary(false)
	await _page("lost run", ["again", "class", "camp"])
	_says_the_loss("lost run")

	_game.flow.new_run()
	await _frames(10)
	_game.flow.end_run_summary(true)
	await _page("won run", ["again", "class", "camp"])

	await _open_pause()
	await _page("pause", ["resume", "settings"])
	_only_resume_shows_a_key()
	quit(_t.verdict())
