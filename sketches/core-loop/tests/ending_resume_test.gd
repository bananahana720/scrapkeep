extends SceneTree

const Game := preload("res://src/game.gd")
const RunStore := preload("res://src/core/run_store.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const T := preload("res://tests/support/t.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")


class LateTerrain extends RefCounted:
	var stage := 1
	var ready_now := false
	var reads := 0

	func is_ready(_stage: int) -> bool:
		return ready_now

	func map_for(_stage: int):
		reads += 1
		return null

# A quit after the Mind falls and before the ending is over: Continue plays the ending again,
# and the pictures hand over to a live ball in the very old hole.

const DIR := "user://ending_resume_test/"
const PATH := DIR + "run.json"

var _game
var _t := T.new("ending_resume_test")


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	_run.call_deferred()


func _boot():
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = PATH
	root.add_child(game)
	return game


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	_game = _boot()
	await _frames(2)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(30)
	_game.events.boss_defeated.emit()
	await _frames(30)
	var in_beat: bool = _game.flow.state_name() == "victory"
	var marked: bool = RunStore.new(PATH).load().has("boss_won")
	_game.free()
	var saved := {}
	for name in DirAccess.get_files_at(DIR):
		saved[name] = FileAccess.get_file_as_bytes(DIR + name)
	await _quick_continue_counts_the_win()
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	for name in saved:
		var file := FileAccess.open(DIR + name, FileAccess.WRITE)
		file.store_buffer(saved[name])
		file.close()

	_game = _boot()
	await _frames(2)
	var resumed: bool = _game.flow.resume_run()
	await _frames(2)
	var seq = _game.screens.ending_sequence
	_t.check("Continue after the fall opens the ending's pictures",
		in_beat and marked and resumed and _game.flow.state_name() == "victory" and is_instance_valid(seq) and seq.prelude,
		"in beat %s, marked %s, resumed %s, flow %s, pictures %s" % [in_beat, marked, resumed, _game.flow.state_name(), is_instance_valid(seq)])
	await _frames(120)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	_game.screens._input(key)
	await _frames(2)
	_t.eq("a key hands the pictures over to the hole", _game.flow.state_name(), "lap")
	var lap = _game.flow.lap
	var at: Vector3 = _game.player.ball_position()
	_t.check("the ball is live above the hole", is_instance_valid(lap) and not _game.player.frozen()
		and at.distance_to(lap.entry_point()) < 12.0, "ball %s, frozen %s" % [at, _game.player.frozen()])
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	_game.free()
	await _late_trophy_leaves_the_pictures_seen()
	await _no_find_card_lies_over_the_pictures()
	_cleared_props_stay_cleared()
	quit(_t.verdict())


# A Continue pressed while the park loads runs before the first physics tick.
func _quick_continue_counts_the_win() -> void:
	_game = _boot()
	# A bot's runs are not counted.
	_game.bot_driven = false
	_game.request_play("resume")
	await _frames(2)
	_t.check("a quick Continue into the ending still counts the won run",
		_game.flow.state_name() == "victory" and _game.ctx.profile.earned("first_win"),
		"flow %s, run won %s" % [_game.flow.state_name(), _game.ctx.profile.earned("first_win")])
	_t.eq("and counts it once", int(_game.ctx.profile.stat("runs_won")), 1)
	_game.flow.show_title()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_t.check("so the crew of the next run knows that one was won", LineMemory.past(_game.ctx.lines.memory, "").get("first_win", false),
		str(_game.ctx.lines.memory.before))
	_game.free()


# The win waits for the trophy only so long, and the ending may start with it still to come.
func _late_trophy_leaves_the_pictures_seen() -> void:
	_game = _boot()
	await _frames(2)
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(60)
	var hidden_in_the_fight: bool = not _game.screens.visible
	_game.flow.victory_waits = func(): return true
	_game.events.boss_defeated.emit()
	var most := 40 * Engine.physics_ticks_per_second
	var frames := 0
	while not is_instance_valid(_game.screens.ending_sequence) and frames < most:
		await physics_frame
		frames += 1
	await _frames(5)
	var seq = _game.screens.ending_sequence
	_t.check("the pictures are seen when the trophy is still to come",
		hidden_in_the_fight and is_instance_valid(seq) and seq.is_visible_in_tree(),
		"hidden in the fight %s, flow %s, pictures %s after %d of %d frames, seen %s" % [hidden_in_the_fight, _game.flow.state_name(), is_instance_valid(seq), frames, most, is_instance_valid(seq) and seq.is_visible_in_tree()])
	_game.free()


# A find made in the last fight waits for quiet. The run is over by then, and the quiet belongs to the pictures.
func _no_find_card_lies_over_the_pictures() -> void:
	_game = _boot()
	await _frames(2)
	# A bot's pictures close after a second. This part plays the human.
	_game.bot_driven = false
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _frames(5)
	_game.flow.enter_stage(StageDefs.COUNT, Vector3(0.0, 0.0, 14.0), false)
	_game.flow.enter_boss(Vector3(15.0, 0.0, 0.0))
	await _frames(60)
	var ceremony = _game.presentation.ceremony
	_game.events.part_gained.emit("echo_charge", "drop")
	_game.flow.victory_waits = func(): return false
	_game.events.boss_defeated.emit()
	await _frames(2)
	var waiting: bool = ceremony.has_card("echo_charge")
	var second := Engine.physics_ticks_per_second
	var frames := 0
	while not is_instance_valid(_game.screens.ending_sequence) and frames < 40 * second:
		if not ceremony.has_card("echo_charge"):
			ceremony.present(ceremony.find_of("echo_charge", "drop"))
		await physics_frame
		frames += 1
	var over := ""
	for i in 8 * second:
		await physics_frame
		if not ceremony.view.card.is_empty():
			over = String(ceremony.view.card["name"])
			break
	_t.check("no find's card lies over the ending's pictures", waiting and is_instance_valid(_game.screens.ending_sequence) and over == "",
		"waiting at the win %s, pictures %s, card '%s'" % [waiting, is_instance_valid(_game.screens.ending_sequence), over])
	_game.free()


# On a Continue the park under the ending is cleared while its props still wait for the ground.
func _cleared_props_stay_cleared() -> void:
	var events := GameEvents.new()
	root.add_child(events)
	var terrain := LateTerrain.new()
	var props := ParkProps.new()
	root.add_child(props)
	props.setup({"events": events, "terrain": terrain, "player": null, "dev": false})
	events.stage_content_cleared.emit("lap")
	terrain.ready_now = true
	props._process(1.0 / Engine.physics_ticks_per_second)
	_t.eq("a cleared park's waiting props are never built", terrain.reads, 0)
	props.free()
	events.free()
