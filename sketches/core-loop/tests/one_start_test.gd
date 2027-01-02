# smoke: solo fixed-fps=60 (boots the whole game three times)
# guards: src/game.gd prepare _setup_gameplay_at_once _run_gameplay_setup_step
extends SceneTree

# PLANT --plant-lost-link -> [a player's start sets every link a test's start sets]
# PLANT --plant-late-listener -> [a player's start has the same listeners in the same order]
# PLANT --plant-moved-child -> [a player's start adds the same children in the same order]

# The game can start at once (tests, headless runs) or spread over frames behind the menu (players). Both must end as
# the same game: same children, same listeners in the same order, same links between the modules. Nothing here names a
# single link, so a new one that only one start sets is found as well.

@warning_ignore_start("return_value_discarded")

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")

const SAVES := "user://one-start-test"
const MODULES: Array[String] = ["flow", "combat", "build", "world", "presentation", "screens", "hud", "player", "progress"]
const FRAMES_MAX := 6000
# Helpers that live for the first few frames go, and what was put off to the next frame comes.
const SETTLE_FRAMES := 20
const GAME_LAMBDA := "Node3D game.gd <anonymous lambda>"
# What game.gd does differently for a player on purpose, whichever way it starts: the boss and the menus come in later
# frames, so the boss and the workshop's key listener stand elsewhere in the row, the camp grows piece by piece behind
# the title, and three listeners of its own ask for the boss and the run's menus.
# The comparison under test rules leaves nothing out.
const PLAYER_LATER: Array[String] = ["boss.gd", "camp_answers.gd", "LoreExchangeInput"]
const PLAYER_ASKS: Array[String] = ["flow_changed", "run_started", "stage_entered"]


class Shape:
	var children: Array[String] = []
	var listeners: Dictionary[String, Array] = {}
	var links: Dictionary[String, Array] = {}


var _t := T.new("one_start_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var at_once := await _boot("at once", false, true)
	var spread := await _boot("spread out", true, true)
	_compare("the spread start", at_once, spread)
	var player := await _boot("a player's", true, false)
	_leave_out_player_rules(at_once)
	_leave_out_player_rules(player)
	_compare("a player's start", at_once, player)
	_remove_saves()
	quit(_t.verdict())


func _boot(label: String, staged: bool, test_rules: bool) -> Shape:
	_remove_saves()
	DirAccess.make_dir_recursive_absolute(SAVES)
	var game := (load("res://main.tscn") as PackedScene).instantiate() as Game
	game.test_mode = test_rules
	game.table = "park"
	game.storage_dir = SAVES
	if staged:
		game.staged_boot_override = true
		game.set_meta(&"intro_hold", true)
	root.add_child(game)
	if staged:
		await game.prepare()
	_t.eq("%s: the game stands when prepare() returns" % label, game.gameplay_ready(), not staged)
	var frames := 0
	while not game.gameplay_ready() and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	# What the modules put off to the end of the frame comes first. Then the menus: a player's come in later frames, so ask
	# for them now, and both starts have them all.
	await process_frame
	game.menu_modules()
	while not _first_park_ready(game) and frames < FRAMES_MAX:
		await process_frame
		frames += 1
	for i in SETTLE_FRAMES:
		await process_frame
	var missing := MODULES.filter(func(module: String) -> bool: return game.get(module) == null)
	_t.check("%s: the game and its first park get ready" % label, frames < FRAMES_MAX and missing.is_empty(),
		"%d frames, missing %s" % [frames, missing])
	if not test_rules:
		_plant(game)
	var shape := _shape_of(game)
	_t.check("%s: there is something to compare" % label,
		not shape.children.is_empty() and not shape.listeners.is_empty() and not shape.links.is_empty(),
		"%d children, %d signals, %d links" % [shape.children.size(), shape.listeners.size(), shape.links.size()])
	game.free()
	await process_frame
	return shape


func _first_park_ready(game: Game) -> bool:
	var ctx: Object = game.ctx
	var terrain: Object = ctx.get("terrain")
	return terrain.call("is_ready", 1)


func _plant(game: Game) -> void:
	var flow: Node = game.flow
	var events: Object = game.events
	if T.plant_active("--plant-lost-link"):
		flow.set("piece_in_reach", Callable())
	if T.plant_active("--plant-late-listener"):
		var entered := Signal(events, &"stage_entered")
		var first: Callable = entered.get_connections()[0].callable
		entered.disconnect(first)
		entered.connect(first)
	if T.plant_active("--plant-moved-child"):
		game.move_child(flow, -1)


func _shape_of(game: Game) -> Shape:
	var shape := Shape.new()
	for child in game.get_children():
		shape.children.append(_called(child))
	var events: Object = game.events
	for row in events.get_signal_list():
		var heard: Array[String] = []
		for connection in events.get_signal_connection_list(row.name):
			heard.append(_target(connection.callable))
		if not heard.is_empty():
			shape.listeners[row.name] = heard
	for module in MODULES:
		var owner: Object = game.get(module)
		if owner == null:
			continue
		for row in owner.get_property_list():
			if row.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and row.type in [TYPE_CALLABLE, TYPE_NIL]:
				var link: Variant = owner.get(row.name)
				if link is Callable:
					shape.links["%s.%s" % [module, row.name]] = [_target(link)]
	return shape


func _called(object: Object) -> String:
	if object == null:
		return "nobody"
	var script: Script = object.get_script()
	if script == null:
		return object.get_class()
	# A class inside another script has no file of its own.
	var file := script.resource_path.get_file()
	if file == "" and object is Node:
		file = String((object as Node).name)
	return "%s %s" % [object.get_class(), file]


func _target(link: Callable) -> String:
	return "%s %s" % [_called(link.get_object()), link.get_method()] if link.is_valid() else "not set"


func _leave_out_player_rules(shape: Shape) -> void:
	shape.children.assign(shape.children.filter(_not_later))
	for heard: String in shape.listeners.keys():
		shape.listeners[heard] = shape.listeners[heard].filter(func(who: String) -> bool:
			return _not_later(who) and not (who == GAME_LAMBDA and heard in PLAYER_ASKS))
		if shape.listeners[heard].is_empty():
			shape.listeners.erase(heard)


func _not_later(who: String) -> bool:
	return not PLAYER_LATER.any(func(file: String) -> bool: return who.contains(" " + file))


func _compare(start: String, at_once: Shape, other: Shape) -> void:
	var children := _difference(at_once.children, other.children)
	_t.check("%s adds the same children in the same order" % start, children == "", children)
	var listeners := _differences(at_once.listeners, other.listeners)
	_t.check("%s has the same listeners in the same order" % start, listeners == "", listeners)
	var links := _differences(at_once.links, other.links)
	_t.check("%s sets every link a test's start sets" % start, links == "", links)


func _differences(at_once: Dictionary[String, Array], other: Dictionary[String, Array]) -> String:
	var names := at_once.keys()
	names.append_array(other.keys().filter(func(key: String) -> bool: return not at_once.has(key)))
	var found: Array[String] = []
	for key: String in names:
		var difference := _difference(at_once.get(key, []), other.get(key, []))
		if difference != "":
			found.append("%s: %s" % [key, difference])
	return "; ".join(found)


# Who is missing on one side, or else the first place where the order parts.
func _difference(at_once: Array, other: Array) -> String:
	if at_once == other:
		return ""
	var only_other := other.duplicate()
	var only_at_once := at_once.filter(func(who: String) -> bool:
		var match_at := only_other.find(who)
		if match_at >= 0:
			only_other.remove_at(match_at)
		return match_at < 0)
	if not only_at_once.is_empty() or not only_other.is_empty():
		return "only at once %s, only here %s" % [only_at_once, only_other]
	var place := 0
	while at_once[place] == other[place]:
		place += 1
	return "place %d is %s at once, %s here" % [place, at_once[place], other[place]]


func _remove_saves() -> void:
	_empty(SAVES)


func _empty(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		_empty(folder.path_join(sub))
	DirAccess.remove_absolute(folder)
