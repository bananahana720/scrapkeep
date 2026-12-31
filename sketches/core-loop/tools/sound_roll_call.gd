extends SceneTree

# Which sound answers which event, called one by one: every signal of the game that the presentation or the
# interface listens to is told to those listeners, twice in a row, and the audio's own log says what it was asked to play. No fight, no
# luck: the same game gives the same list, so two versions can be compared.
#   XDG_DATA_HOME=<a folder of its own> godot --headless --audio-driver Dummy --fixed-fps 60 --path .
#     -s res://tools/sound_roll_call.gd -- --out=<file.json> [--against=<older file.json>]
# With --against it prints what no longer sounds and what is new, and ends with 1 if something is gone. 2 is a fault of
# the call itself. About 50 seconds.
# It hears only what sounds at once, and a signal of two objects of one script is told for the first of them. A listener
# that wants a real pig, prize or rail stops with a script error in the log: what it plays after that is not in the list.
# A warning's own sound is held by windup_rows_test, a place's by world_fx_sound_test.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Audio := preload("res://src/presentation/audio.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")

const SEED := 5
# natural.gd stands in for the audio at the facts of the world and passes them on.
const LISTENERS := ["res://src/presentation/", "res://src/ui/", "res://src/world/events/natural.gd"]
# What a listener is told, by the name of the argument. Any other gets a plain value of its type.
const TOLD := {"kind": "chaser", "class_id": "runner_gunner", "faction": "fleet", "family": "fleet", "phase": 2, "cause": "seen", "reason": "clear", "world": 1, "stage": 1,
	"amount": 5, "seconds": 2.0, "speed": 20.0, "impact": 20.0, "strength": 1.0, "fraction": 0.5, "hp": 40.0}
# The one kind of record that is told: a blow or a mark. A listener that wants another says so in the log and goes on.
const BLOW := {"amount": 5.0, "lost": 5.0, "hull": 5.0, "armour": 0.0, "source": "chaser", "from": Vector3(10, 0, 0), "side": Vector3(10, 0, 0),
	"attack": "", "marked": true, "shove": 0.0, "frame": 0, "at": Vector3.ZERO, "strength": 1.0}
# The signals that carry a name out of a table: every name is called.
const TABLES := {"world_fact": EventKinds.WORLD_ROWS}

# What shuts the mix or changes the place comes last, or it would silence the rest.
const LAST := ["world_entered", "stage_entered", "stage_cleared", "flow_changed", "run_started", "player_died", "run_ended"]
# Notes that join in only when the beat is near: they come and go with the clock.
const WITH_THE_BEAT := ["grid_note", "onbeat"]

# What the audio's log says of a sound that was asked for and not started: refused, or left to the blow that covers it.
const UNHEARD := {"skip": " (refused)", "said": " (covered)", "waits": " (covered)"}

var _game: Game
var _audio: Audio
var _enemy: Enemy


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var settings := {}
	for arg in OS.get_cmdline_user_args():
		settings[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	if not settings.has("--out"):
		_stop("give --out=<file.json>")
		return
	# Read before anything is written: both may be the same file.
	var before := {}
	if settings.has("--against"):
		var older: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(settings["--against"])))
		if older is Dictionary:
			before = older
		if before.is_empty():
			_stop("no list in " + String(settings["--against"]))
			return
	await _start_game()
	var heard := _call_all()
	var answered := heard.values().filter(func(row: Array) -> bool: return row != [[], []]).size()
	if answered == 0:
		_stop("nothing answered")
		return
	var file := FileAccess.open(String(settings["--out"]), FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(heard, "\t", true)):
		_stop("cannot write " + String(settings["--out"]))
		return
	file.close()
	print("sound_roll_call: %d calls, %d of them answered" % [heard.size(), answered])
	quit(1 if not before.is_empty() and missing(before, heard) > 0 else 0)


func _stop(why: String) -> void:
	printerr("sound_roll_call: " + why)
	quit(2)


@warning_ignore_start("unsafe_method_access")
func _start_game() -> void:
	seed(SEED)
	# The audio's clock goes by the ticks of the game, not by how busy the computer is.
	SimClock.ticks = true
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.player.source = Intent.Scripted.new()
	_game.run.run_seed_override = SEED
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	while not _game.ctx.terrain.is_ready(1):
		await process_frame
	for i in 60:
		await process_frame
	_audio = _game.presentation.audio
	_enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(-70.0, -70.0, 2.0))
	_enemy.set_physics_process(false)
@warning_ignore_restore("unsafe_method_access")


func _call_all() -> Dictionary:
	var calls := {}
	for source: Object in _sources():
		var script: Script = source.get_script()
		var from := script.resource_path.get_file().get_basename()
		for row: Dictionary in script.get_script_signal_list():
			var id := String(row["name"])
			if calls.has("%s.%s" % [from, id]) or not source.get_signal_connection_list(id).any(_heeds):
				continue
			if TABLES.has(id):
				for kind: String in TABLES[id]:
					calls["%s.%s %s" % [from, id, kind]] = _call.bind(source, id, row["args"], kind)
			calls["%s.%s" % [from, id]] = _call.bind(source, id, row["args"], "")
	var order := calls.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return _place(a) < _place(b))
	var out := {}
	for id: String in order:
		var tell: Callable = calls[id]
		out[id] = tell.call()
	return out


func _place(id: String) -> String:
	return "%02d %s" % [LAST.find(id.get_slice(".", 1)) + 1, id]


# Everything that lives in the game but is not itself a listener: the nodes, and what the game's context holds.
func _sources() -> Array[Object]:
	var all: Array[Object] = []
	all.append_array(root.find_children("*", "", true, false))
	for holder: Object in [_game, _game.ctx, _game.player]:
		for row in holder.get_property_list():
			var held: Variant = holder.get(row["name"]) if int(row["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE else null
			if typeof(held) == TYPE_OBJECT and is_instance_valid(held) and not held in all:
				all.append(held)
	return all.filter(func(source: Object) -> bool: return source.get_script() != null and not _listens(source))


func _heeds(wire: Dictionary) -> bool:
	var listener: Callable = wire["callable"]
	return _listens(listener.get_object())


# What sounded at the first call and at the second straight after it.
func _call(source: Object, id: String, args: Array, kind: String) -> Array:
	seed(SEED)
	_audio.clear_sound_gap()
	var told := args.map(_value)
	if kind != "":
		told[0] = kind
	var out := []
	for turn in 2:
		var before := _audio.cue_log_total
		for wire: Dictionary in source.get_signal_connection_list(id).filter(_heeds):
			var listener: Callable = wire["callable"]
			listener.callv(told)
		var sounds := []
		for cue: Array in _audio.cues_since(before):
			var sound := String(cue[1])
			# A "room" is no sound but the space one makes in the mix.
			if cue[2] != "room" and not WITH_THE_BEAT.any(func(start: String) -> bool: return sound.begins_with(start)):
				sounds.append(sound + String(UNHEARD.get(cue[2], "")))
		out.append(sounds)
	return out


func _listens(who: Object) -> bool:
	if who == null or who.get_script() == null:
		return false
	var path: String = who.get_script().resource_path
	return LISTENERS.any(func(start: String) -> bool: return path.begins_with(start))


func _value(arg: Dictionary) -> Variant:
	var id := String(arg["name"])
	if TOLD.has(id) and typeof(TOLD[id]) == int(arg["type"]):
		return TOLD[id]
	match int(arg["type"]):
		TYPE_BOOL:
			return true
		TYPE_INT:
			return 1
		TYPE_FLOAT:
			return 1.0
		TYPE_STRING:
			return ""
		TYPE_VECTOR3:
			return _enemy.global_position
		TYPE_DICTIONARY:
			return BLOW
		TYPE_ARRAY:
			return []
		TYPE_OBJECT:
			return _enemy
	return null


# Prints what differs. Gives back how many calls lost a sound.
static func missing(before: Dictionary, now: Dictionary) -> int:
	var gone := 0
	for id: String in before:
		if not now.has(id):
			print("NO LONGER CALLED  %s" % id)
			gone += 1
			continue
		for turn in 2:
			var left: Array = now[id][turn]
			left = left.duplicate()
			var lost := []
			for sound: String in before[id][turn]:
				if sound in left:
					left.erase(sound)
				elif not sound.ends_with(")"):
					lost.append(sound)
			if not lost.is_empty():
				gone += 1
				print("GONE  %s, %s call: %s" % [id, ["first", "second"][turn], ", ".join(lost)])
			if not left.is_empty():
				print("NEW   %s, %s call: %s" % [id, ["first", "second"][turn], ", ".join(left)])
	for id: String in now:
		if not before.has(id):
			print("NEW   %s" % id)
	return gone
