extends SceneTree
# guards: src/dev/agent_play.gd _worth_drawing
# guards: src/dev/agent_play.gd _receive
# guards: tools/eye_film.gd _save

# Without a graphics card the play tool leaves most pictures out, but never so many that the game stands still: the title
# and the cover go on only after a picture was drawn. And what the tools write down names the renderer.

const AgentPlay := preload("res://src/dev/agent_play.gd")
const DrawnBy := preload("res://src/dev/drawn_by.gd")
const EyeFilm := preload("res://tools/eye_film.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://agent_play_pictures_test"
const ROUNDS := 3


class Game extends Node:
	var launch_take: LaunchTake
	var player: Node
	var flow: Node


class Play extends AgentPlay:
	func without_a_card(stage: int) -> void:
		_by_processor = true
		_left = 100
		_begin_stage = stage

	# The most frames in a row that are not worth drawing.
	func longest_wait(tree: SceneTree) -> int:
		var longest := 0
		var now := 0
		for frame in SOFT_EVERY * ROUNDS:
			now = 0 if _worth_drawing() else now + 1
			longest = maxi(longest, now)
			await tree.process_frame
		return longest

	func answer(dir: String) -> bool:
		inbox = dir
		_reply = dir.path_join("ready.json")
		return _receive()


class Film extends EyeFilm:
	func keep_one(dir: String) -> void:
		_dir = dir
		_rows = FileAccess.open(dir.path_join("film.ndjson"), FileAccess.WRITE)
		_save(Image.create_empty(8, 8, false, Image.FORMAT_RGB8), "test", {}, {}, 0.0)


var _t := T.new("agent_play_pictures_test")
var _game := Game.new()
var _play := Play.new()
var _ok := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game.add_child(_play)
	var cover := LaunchTake.new()
	for stage: int in [7, 0]:
		_play.without_a_card(stage)
		_game.launch_take = null
		_ok = _t.check("stage %d, no cover yet: a picture in time" % stage, await _play.longest_wait(self) < AgentPlay.SOFT_EVERY)
		_game.launch_take = cover
		cover.phase = LaunchTake.IDLE
		_ok = _t.check("stage %d, the cover rests: a picture in time" % stage, await _play.longest_wait(self) < AgentPlay.SOFT_EVERY)
		cover.phase = LaunchTake.HOLD
		_ok = _t.check("stage %d, the cover covers: a picture in time" % stage, await _play.longest_wait(self) < AgentPlay.SOFT_EVERY)
	_names_the_renderer()
	cover.free()
	_game.free()
	quit(_t.verdict())


func _names_the_renderer() -> void:
	var dir := ProjectSettings.globalize_path(DIR)
	for folder: String in ["in", "out"]:
		_ok = DirAccess.make_dir_recursive_absolute(dir.path_join(folder)) == OK
	var request := FileAccess.open(dir.path_join("in/1.req.json"), FileAccess.WRITE)
	_ok = request.store_string(JSON.stringify({"id": "1", "cmd": {"steps": [], "debug": false}}))
	request.close()
	_ok = _t.check("the play tool takes the next act", _play.answer(dir))
	_ok = _t.eq("its answer names the renderer", _row(dir.path_join("ready.json")).get("drawn_by"), DrawnBy.words())

	Film.new().keep_one(dir)
	_ok = _t.eq("a row of the film names the renderer", _row(dir.path_join("film.ndjson")).get("drawn_by"), DrawnBy.words())
	_ok = _t.check("the words name method and driver", DrawnBy.words().contains(RenderingServer.get_current_rendering_method())
		and DrawnBy.words().contains(RenderingServer.get_current_rendering_driver_name()))


func _row(file: String) -> Dictionary:
	var row: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	return row if row is Dictionary else {}
