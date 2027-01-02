extends SceneTree

# A bot plays the three parks' worlds with one pilot and every line is written down: when,
# where, how fast the ball was, on what moment, by whom and after how much silence, and every
# moment that was let go with why. No picture is drawn. The bot is kept alive, and pushed on
# where it gets stuck, so the list reaches the later worlds; the list says each time it did
# either. Start it with node scripts/lines-run.mjs, which keeps the run away from real saves.
#
#   --pilot=<class id>   who is in the ball
#   --out=<file>         the list, tab separated
#   --first=0            the save has one run with this pilot behind it already
#   --seed=<n>           another bot run
#   --save=<folder>      plays on that save and leaves it there for the next run of the evening
#   --crew=all           everybody is home, so lines about the others can play
#   --minutes=<n>        stop after this much game time
#   --turn=bot           do not place the knocked wall where the bot misses it
#   --table=<name>       another stage table; refused, since its list would not be a player's

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const Profile := preload("res://src/core/profile.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const STUCK_S := 200.0
const PROFILE := "profile.json"
const TURN_AFTER_S := 45.0
const TURN_PLACE := "park_sinkhole"
const HEAL_UNDER := 0.2

var _args := {"first": "1", "seed": "0", "minutes": "90", "turn": "place"}
var _game
var _driver
var _ticks := 0
var _hooked := false
var _rows: Array = []
var _last_at := 0.0
var _pick := {}
var _key := ""
var _since := 0.0
var _turn_placed := false
var _turn_said := ""
var _traces := 0
var _ended_before := 0.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			_args[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	if BotDriver.class_index_for(0, String(_args.get("pilot", ""))) < 0 or not _args.has("out"):
		printerr("lines_run: usage: -- --pilot=<class id> --out=<file>")
		quit(2)
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = String(_args.get("table", Game.LAUNCH_TABLE))
	if _args.has("save") and FileAccess.file_exists(_kept()):
		var folder := "user://test-%d" % OS.get_process_id()
		_copy(_kept(), folder.path_join(PROFILE))
	root.add_child(_game)


func _copy(from: String, to: String) -> void:
	if DirAccess.make_dir_recursive_absolute(to.get_base_dir()) != OK or DirAccess.copy_absolute(from, to) != OK:
		printerr("lines_run: %s was not copied to %s" % [from, to])


func _kept() -> String:
	return String(_args.save).path_join(PROFILE)


func _profile() -> Profile:
	return _game.ctx.profile


func _runs_ended() -> float:
	return _profile().stat("deaths") + _profile().stat("runs_won")


func _clock() -> float:
	return float(_ticks) / float(Engine.physics_ticks_per_second)


func _place() -> String:
	var stages = _game.ctx.stages
	if _game.flow.state_name() == "boss":
		return "arena of world %d" % stages.world_of(_game.run.stage)
	return String(stages.of(_game.run.stage).get("map", ""))


func _row(moment: String, speaker: String, id: String, what: String) -> void:
	var player = _game.player
	_rows.append(["%.1f" % _clock(), _place(), "%.1f" % (player.state.velocity.length() if player != null else 0.0), moment,
		speaker, id, "" if speaker == "" else "%.1f" % (_clock() - _last_at), what])


func _start() -> void:
	if _game.ctx.stages != Game.TABLES[Game.LAUNCH_TABLE]:
		printerr("lines_run: refused, this is a test map and a player never sees it")
		quit(2)
		return
	_driver = BotDriver.new(_game, "skipper", int(_args.seed))
	_driver.class_index = BotDriver.class_index_for(0, String(_args.pilot))
	if _args.first == "0":
		var short: String = PilotStory.SHORT_TOKENS.get(String(_args.pilot), "")
		_game.ctx.profile.add_stat("deaths", 1)
		_game.ctx.profile.set_memory({"runs": 1, "pilot_runs": {short: 1}})
	if _args.get("crew", "") == "all":
		for def: ClassDef in _game.flow.classes:
			if not def.starter:
				_profile().unlock_pilot(String(def.id))
	_ended_before = _runs_ended()
	_game.run.run_seed_override = int(_args.seed)
	_driver.start()


func _hook() -> bool:
	var lines = _game.ctx.get("lines")
	var workshop = _game.get_node_or_null("Workshop")
	if lines == null or workshop == null or workshop.bubble == null:
		return false
	var bubble = workshop.bubble
	lines.logging = true
	bubble.said.connect(func(mood: String):
		var pick: Dictionary = lines.director.last_pick
		if not pick.is_empty() and pick != _pick:
			_pick = pick.duplicate()
			_row(_pick.moment, String(_pick.row.speaker), String(_pick.row.id), bubble.text)
			if _pick.moment == "turn":
				_turn_said = String(_pick.row.id)
		else:
			_row("outside the director: " + mood, bubble.caller(), "", bubble.text)
		_last_at = _clock())
	_game.events.moment_seen.connect(func(moment: String, detail: Dictionary):
		if moment == "trace_seen" and detail.get("id") != "placed":
			_traces += 1)
	lines.director.dropped.connect(func(moment: String, why: String): _row(moment, "", "", "dropped: " + why))
	return true


func _physics_process(delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	if _driver == null:
		_start()
		return false
	if not _hooked:
		_hooked = _hook()
	_ticks += 1
	var run = _game.run
	if run.hp > 0.0 and run.hp < run.max_hp * HEAL_UNDER:
		run.hp = run.max_hp * 0.5
		_row("", "", "", "the tool mended the ball")
	var over: bool = _driver.tick(delta)
	var state: String = _game.flow.state_name()
	var key := "%s %d" % [state, run.stage]
	if key != _key:
		_key = key
		_since = _clock()
		_row("", "", "", "now: stage %d, %s" % [run.stage, state])
	_place_turn()
	if state in ["stage", "beacon", "boss"] and (over or _clock() - _since > STUCK_S):
		over = not _push_on(state)
		_since = _clock()
	if over or _clock() >= float(_args.minutes) * 60.0:
		_finish()
		return true
	return false


func _place_turn() -> void:
	if _args.turn != "place" or _turn_placed or _turn_said != "" or _place() != TURN_PLACE or _clock() - _since < TURN_AFTER_S:
		return
	_turn_placed = true
	_row("turn", "", "", "the knocked wall was placed here by the tool")
	_game.events.moment_seen.emit("trace_seen", {"by": "knocks", "beside": "", "id": "placed"})


# False at the end of the last world.
func _push_on(state: String) -> bool:
	var run = _game.run
	_driver.outcome = ""
	_row("", "", "", "the tool pushed the run on from stage %d, %s" % [run.stage, state])
	if state == "boss":
		_game.events.boss_defeated.emit()
	elif _game.ctx.stages.is_world_last(run.stage):
		_game.flow.enter_boss(Vector3.ZERO)
	elif run.stage < _game.flow.final_stage():
		_game.flow.enter_stage(run.stage + 1, Vector3.ZERO, false)
	else:
		return false
	return true


func _finish() -> void:
	if _traces == 0:
		_row("", "", "", "no trace sent a moment in this run, so no trace line could play")
	if _args.has("save"):
		# A run the clock stopped was still one of the player's.
		if _runs_ended() == _ended_before:
			_profile().add_stat("deaths", 1)
		if not _profile().save():
			printerr("lines_run: the save was not written")
		_copy(String(_game.storage_dir).path_join(PROFILE), _kept())
	var out := FileAccess.open(String(_args.out), FileAccess.WRITE)
	out.store_line("\t".join(["time_s", "place", "speed_mps", "moment", "speaker", "line_id", "silence_s", "said_or_dropped"]))
	for row in _rows:
		out.store_line("\t".join(row))
	out.close()
	var said := _rows.filter(func(row): return row[4] != "").size()
	var summary := "lines_run: %d lines in %.0f s as %s, turn %s; %s" % [said, _clock(), _args.pilot,
		_turn_said if _turn_said != "" else "did not play", _args.out]
	print(summary)
	_game.free()
	quit(0)
