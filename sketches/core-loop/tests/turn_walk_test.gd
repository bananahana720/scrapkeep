extends SceneTree
# smoke: fixed-fps=60 timeout=1800s (parks played by the bot, three times for each of three pilots)

# The turn in a real run: a save with runs behind it, each pilot a new player can choose, the real park with its
# machines, and the bot at the controls. Nobody raises the moment by hand. It is said on the way, it stands until it
# can be read, and if a fight takes it down it comes again.
#   walk    the park with the room
#   rushed  that park left after a few seconds: a later one has it, before the last boss, in words that fit there
#   door    that park rushed and the next two fought through without a pause: the way out of the last one has it
#           soon after the Warden's fall, and the park's "cleared" stamp comes when it comes in the same way without it
#   hurry   the same, by a player who is through the last gate the moment it opens: it is read before the last boss
#           strikes
#   --only=sable   plays one pilot, --part=door one part
#
# PLANT --plant-no-room -> [sable, walk has the turn on the way]

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const LineMemory := preload("res://src/core/line_memory.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const MomentWatch := preload("res://src/core/moment_watch.gd")
const T := preload("res://tests/support/t.gd")

const PILOTS := {"sable": "pylon_engineer", "rivet": "runner_gunner", "cannon": "remembered_cannon"}
const STAGE := 4
const LIMIT_S := 420.0
const RUSHED_S := 3.0
const LAST_STAGE := 6
const DOOR_FIGHT_S := 20.0
const DOOR_WITHIN_S := 6.0
const STAMP_MOVES_S := 0.5
const GATE_RUN_UP := 15.0
const GATE_SPEED := 45.0
const LIFT := 1.5
const FRAME_S := 0.05
# The walk is about the words: the ball outlives what the bot rolls into.
const HULL := 99999.0

var _t := T.new("turn_walk_test")
var _game
var _bot
var _playing := false
var _marks := {}
var _clock := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _physics_process(delta: float) -> bool:
	if _playing and _game.flow.in_play():
		_clock += delta
		if _bot != null:
			_bot.tick(delta)
	return false


func _run() -> void:
	var only := ""
	var part := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=")
		if word.begins_with("--part="):
			part = word.trim_prefix("--part=")
	for who in PILOTS:
		if only in ["", who]:
			for each in ["walk", "rushed", "door", "hurry"]:
				if part in ["", each]:
					await _walk(who, each)
				if part in ["", each] and each == "door":
					var with: float = _marks.get("stamp", INF)
					await _walk(who, each, true)
					var without: float = _marks.get("stamp", -INF)
					_t.check("%s, door: the stamp does not wait for the words" % who, absf(with - without) <= STAMP_MOVES_S,
						"%.2f s after the fall, %.2f without them" % [with, without])
	quit(_t.verdict())


func _walk(who: String, part: String, silent := false) -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.ctx.calm = true
	_played_before(who)
	var bot := BotDriver.new(_game, "skipper", 1)
	bot.class_index = BotDriver.class_index_for(1, PILOTS[who])
	bot.start()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	_game.run.set_max_hp(HULL)
	var lines = _game.ctx.lines
	var said: Array = []
	lines.director.picked.connect(func(id: String, moment: String):
		if moment == "turn":
			said.append(id))
	if silent or T.plant_active("--plant-no-room"):
		lines.set_physics_process(false)
	_clock = 0.0
	_bot = bot
	_playing = true
	if part != "walk":
		await _until(RUSHED_S)
		_game.flow.enter_stage(STAGE + 1, Vector3.ZERO, false)
	if part in ["door", "hurry"]:
		await _until(2.0 * RUSHED_S, true)
		_game.flow.enter_stage(LAST_STAGE, Vector3.ZERO, false)
		await _until(DOOR_FIGHT_S, true)
		_t.eq("%s, %s: nothing while the fights go on" % [who, part], said, [])
		_game.events.pressure_changed.emit(0.0)
		_game.flow.unseal()
	var name := "%s, %s" % [who, part]
	var from := _clock
	var room_at := -1.0
	var up_from := -1.0
	var stood := 0.0
	var whole := INF
	var words_up := ""
	var in_fight := false
	_marks = {}
	var through := part != "hurry"
	while _clock < LIMIT_S and stood < whole and bot.outcome == "" and not in_fight:
		await process_frame
		_mark(from)
		in_fight = _game.flow.state_name() == "boss" and not _game.flow.door_quiet()
		if not through:
			through = _through_the_gate()
		var ball: Vector3 = _game.player.shown_position()
		if room_at < 0.0 and Vector2(ball.x, ball.z).distance_to(MomentRows.TURN.at) <= float(MomentRows.TURN.within):
			room_at = _clock
		if said.is_empty():
			continue
		var words := _words(said.back())
		if not _game.get_node("Workshop").bubble.still_up(words):
			up_from = -1.0
			continue
		if up_from < 0.0:
			up_from = _clock
			words_up = words
			# The line may go on the very frame it has been read, which is counted here a frame later.
			whole = MomentWatch.READ_S + MomentWatch.READ_WORD_S * words.split(" ").size() - FRAME_S
			print("%s: %s in stage %d at %.1f s, %.1f s after the start, the room at %.1f s, ball %s" % [
				name, said.back(), _game.run.stage, up_from, up_from - from, room_at, ball.snappedf(1.0)])
		stood = _clock - up_from
	if part in ["door", "hurry"]:
		await _tell_times(name, from, up_from, words_up)
	_bot = null
	_playing = false
	if silent:
		_game.free()
		await process_frame
		return
	_t.eq("%s: begun once" % name, said.size(), 1)
	_t.check("%s has the turn on the way" % name, not said.is_empty(),
		"%.0f s played, the room at %.1f s, stage %d, %s %s" % [_clock, room_at, _game.run.stage, _game.flow.state_name(), bot.outcome])
	_t.check("%s: and it stands until it was read" % name, stood >= whole, "%.1f s of %.1f, begun %d times" % [stood, whole, said.size()])
	if part in ["door", "hurry"]:
		_t.check("%s: soon after the Warden's fall" % name, up_from >= 0.0 and up_from - from <= DOOR_WITHIN_S,
			"%.1f s of %.1f" % [up_from - from, DOOR_WITHIN_S])
	if part == "hurry":
		_t.eq("%s: the last boss's door was reached" % name, _game.flow.state_name(), "boss")
	_t.eq("%s: in words that %s" % [name, "belong to the room" if part == "walk" else "name no room"],
		said.map(func(id): return _row(id).get("place", "")), said.map(func(_id): return _place(STAGE) if part == "walk" else ""))
	_game.free()
	await process_frame


func _place(stage: int) -> String:
	return String(_game.ctx.stages.of(stage).get("map", ""))


# What happens when after the Warden's fall, in seconds.
func _mark(from: float) -> void:
	var at := _clock - from
	var stamp: bool = _game.presentation.flourish.playing and _game.presentation.flourish.live_kinds().has("stamp")
	if stamp and not _marks.has("stamp"):
		_marks.stamp = at
	if _marks.has("stamp") and not stamp and not _marks.has("stamp gone"):
		_marks["stamp gone"] = at
	if _game.flow.state_name() in ["launch", "boss"] and not _marks.has(_game.flow.state_name()):
		_marks[_game.flow.state_name()] = at


func _tell_times(name: String, from: float, up_from: float, words: String) -> void:
	var bubble = _game.get_node("Workshop").bubble
	var gone := -1.0
	while _clock - from < 14.0 and not (_game.flow.state_name() == "boss" and not _game.flow.door_quiet()):
		await process_frame
		_mark(from)
		if gone < 0.0 and up_from >= 0.0 and not bubble.still_up(words):
			gone = _clock - from
	print("TIMES %s: line %.2f to %.2f, %s" % [name, up_from - from, gone, _marks])


# Sends the ball through the middle gate at full speed as soon as its bar is up.
func _through_the_gate() -> bool:
	var gates = _game.ctx.build.gates
	var mid: int = gates.offers.size() >> 1
	if not gates.is_open() or not gates.armed(mid):
		return false
	var gate: Dictionary = gates.offers[mid]
	_bot = null
	var from: Vector3 = gate.at - gate.facing * GATE_RUN_UP
	_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, LIFT), gate.facing * GATE_SPEED)
	return true


# Plays until the clock says so, with a fight that never lets go or without.
func _until(seconds: float, fought := false) -> void:
	var from := _clock
	var machine: Node3D
	while _clock - from < seconds:
		if fought:
			var beside: Vector3 = _game.player.shown_position() + Vector3(20.0, 2.0, 0.0)
			if not is_instance_valid(machine):
				machine = _game.ctx.spawner.spawn_enemy("chaser", beside)
			machine.global_position = beside
			_game.events.pressure_changed.emit(0.85)
		await process_frame
	if is_instance_valid(machine):
		machine.remove_from_group("enemy")
		machine.queue_free()


# A save with three runs behind it: the first lines of this pilot have been heard.
func _played_before(who: String) -> void:
	var memory := LineMemory.blank()
	memory.runs = 3
	memory.pilot_runs = {who: 3}
	for row in LineRows.ROWS:
		if row.speaker == who and row.moment in ["opening", "pair_setup"]:
			memory.heard[row.id] = 1
	_game.ctx.profile.set_memory(memory)
	_game.ctx.profile.add_stat("deaths", 3)


func _words(id: String) -> String:
	return _row(id).get("text", "")


func _row(id: String) -> Dictionary:
	for row in LineRows.ROWS:
		if row.id == id:
			return row
	return {}
