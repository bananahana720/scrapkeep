extends SceneTree

# Every spoken line needs a source in the game as it ships: a moment some code sends, a park,
# boss or pilot that exists, a thing that stands there and facts somebody notes. All of it is
# read from the shipped data and code. Only SILENT is kept by hand: the lines known to stay
# unsaid, grouped by why. A line without a source that is not listed turns the test red, and so
# does a listed line that has one, so the list shrinks with every repair. Lines that only wait
# for a pilot who cannot be chosen need no listing: the class rows say who that is.
#
#   --plant-park-loses-a-trace      a park no longer holds one kind of trace
#   --plant-misspelled-event        a sender spells its moment wrong
#   --plant-impossible-condition    a line asks for two things that exclude each other
#   --plant-listed-but-reachable    a line with a source is listed as silent
#   --as-three-pilots               not a fault: still green when only three pilots can be chosen
#   --list=<path>                   write every line without a source as tab-separated text

const T := preload("res://tests/support/t.gd")
const LineRows := preload("res://src/core/line_rows.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const Director := preload("res://src/core/line_director.gd")
const Watch := preload("res://src/core/moment_watch.gd")
const ThingRows := preload("res://src/core/thing_rows.gd")
const RunFacts := preload("res://src/core/run_facts.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const BeatRows := preload("res://src/world/beat_rows.gd")

const BOSS_SCRIPTS := {"brindle": "boss/boss.gd", "waking": "boss/waking.gd", "mind": "boss/mind.gd"}
# The data that names moments and facts without sending or noting them.
const NOT_SENDERS := ["core/line_rows.gd", "core/moment_rows.gd", "core/lore_rows.gd", "core/event_kinds.gd", "core/run_facts.gd"]
# A mismatch between a line and where it is tried weighs more than a missing source, so the
# cause named for a line is the missing source wherever there is one.
const MISMATCH := "x "
const MISMATCH_WEIGHT := 100

# why -> the lines.
# t3/middle-line and t3/foreman-phase-one each bring a source: take their lines off in the same step.
const SILENT := {
	"waits for t3/middle-line: no trace reports the thing yet": [
		"cannon.turn.1", "patch.turn.1", "rivet.turn.1", "sable.turn.1", "tally.turn.1", "tarn.turn.1",
	],
	"waits for t3/foreman-phase-one: the arena does not announce the first phase yet": [
		"mind.boss_beat.101", "mind.boss_beat.102", "mind.boss_beat.103", "mind.boss_beat.104", "mind.boss_beat.105",
	],
	"a boss speaks only in its arena": [
		"mind.beat_felt.1", "mind.gave_away.1", "mind.quiet_long.1", "mind.quiet_long.2", "mind.quiet_long.4",
		"waking.quiet_long.2",
	],
	"its pilot cannot be chosen yet": [
		"kest.trace_seen.104", "kest.turn.1", "tally.trace_seen.103", "tally.trace_seen.107",
	],
	"no park names the neighbour for its cage": [
		"dam_judge.freed.1", "dam_judge.freed.2", "dam_judge.freed.3", "pit_diner.freed.1", "pit_diner.freed.2",
		"pit_diner.freed.3", "rope_hand.freed.1", "rope_hand.freed.2", "rope_hand.freed.3",
	],
	"no trace or mark reports the thing": [
		"kest.trace_seen.110", "patch.back_again.3", "sable.trace_seen.4", "tally.back_again.102", "tarn.trace_seen.19",
	],
	"nothing notes the fact": [
		"caisson_crew.gave_away.1", "caisson_crew.gave_away.2", "cannon.gave_away.1", "cannon.gave_away.2",
		"cannon.gave_away.5", "cannon.quiet_long.29", "dig_crew.gave_away.2", "kest.gave_away.101",
		"kest.gave_away.102", "kest.gave_away.103", "mind.quiet_long.5", "moss.first_words.20", "moss.first_words.21",
		"moss.first_words.23", "moss.first_words.30", "moss.gave_away.1", "moss.gave_away.11", "moss.gave_away.12",
		"moss.gave_away.17", "moss.gave_away.18", "moss.gave_away.19", "moss.gave_away.3", "moss.gave_away.7",
		"moss.gave_away.8", "moss.gave_away.9", "patch.gave_away.2", "rivet.gave_away.2", "roost_crew.gave_away.1",
		"roost_crew.gave_away.3", "sable.back_again.20", "sable.back_again.7", "sable.gave_away.18",
		"sable.gave_away.3", "sable.gave_away.4", "sable.gave_away.5", "tally.gave_away.101", "tally.gave_away.103",
		"tally.gave_away.2", "tarn.gave_away.2", "tarn.gave_away.4", "tarn.gave_away.6",
	],
	"nothing sends the moment": [
		"brindle.gave_away.8", "brindle.gave_away.9", "cannon.present_used.tally", "fleet.chaser.pack_idle.4",
		"fleet.chaser.pack_work.1", "fleet.chaser.pack_work.4", "fleet.hooker.pack_idle.1", "fleet.hooker.pack_idle.4",
		"fleet.lobber.pack_idle.2", "fleet.lobber.pack_work.2", "fleet.lobber.pack_work.5",
		"fleet.mag_trapper.pack_idle.2", "fleet.mag_trapper.pack_idle.2b", "fleet.mag_trapper.pack_idle.3",
		"fleet.mag_trapper.pack_work.5", "fleet.plated_brute.pack_idle.3", "fleet.plated_brute.pack_idle.3b",
		"fleet.plated_brute.pack_work.5", "fleet.ramp_flipper.pack_idle.1", "fleet.ramp_flipper.pack_idle.2",
		"fleet.ramp_flipper.pack_work.1", "flume_crew.gave_away.1", "flume_crew.gave_away.3",
		"flume_crew.rolled_past.1", "kest.present_used.kest", "mind.rolled_past.1", "moss.present_used.kest",
		"moss.present_used.rivet", "moss.present_used.tally", "pump_crew.rolled_past.1", "pump_crew.rolled_past.2",
		"rivet.present_used.rivet", "rivet.present_used.tally", "sable.present_used.rivet", "tally.present_used.kest",
		"tally.present_used.tally",
	],
	"only the first step of the trick is ever sent": [
		"fleet.chaser.trick_repeated.4", "fleet.chaser.trick_repeated.7", "fleet.hooker.trick_repeated.4",
		"fleet.lobber.trick_repeated.3", "fleet.lobber.trick_repeated.4", "fleet.mag_trapper.trick_repeated.3",
		"fleet.plated_brute.trick_repeated.3", "fleet.plated_brute.trick_repeated.7",
		"fleet.ramp_flipper.trick_repeated.7", "fleet.ramp_flipper.trick_repeated.8",
	],
	"only the meeting and the wound of a rival are noted": [
		"moss.first_words.31", "moss.gave_away.13", "patch.gave_away.5", "tarn.gave_away.1",
	],
	"the game has a signal for the moment that no line hears": [
		"fleet.chaser.pack_offshift.2", "fleet.hooker.pack_offshift.2",
	],
	"the parks of act 4 hold no traces yet": [
		"cannon.trace_seen.101", "cannon.trace_seen.102", "kest.trace_seen.115", "kest.trace_seen.116",
		"patch.trace_seen.101", "patch.trace_seen.102", "rivet.trace_seen.102", "rivet.trace_seen.34",
		"rivet.trace_seen.36", "rivet.trace_seen.5", "sable.trace_seen.32", "sable.trace_seen.33",
		"sable.trace_seen.34", "sable.trace_seen.36", "sable.trace_seen.38", "tally.trace_seen.32",
		"tally.trace_seen.33", "tally.trace_seen.35", "tarn.trace_seen.30", "tarn.trace_seen.31", "tarn.trace_seen.32",
		"tarn.trace_seen.34", "tarn.trace_seen.5",
	],
	"the thing stands in no park": [
		"kest.trace_seen.101", "kest.trace_seen.102", "patch.trace_seen.9", "tally.trace_seen.105",
		"tally.trace_seen.2", "tarn.trace_seen.8",
	],
}

var _t: T
var _code := {}
var _contexts: Array = []
var _pilots: Array = []
var _choosable: Array = []
var _sent := {}
var _detail_words := {}
var _trace_gate := ""
var _written := {}
var _can_be_false := {}
var _derived := {}
var _derived_suffixes: Array = []
var _rows: Array = []


func _init() -> void:
	_t = T.new("line_sources")
	_read_code()
	_read_pilots()
	_read_parks()
	_read_senders()
	_read_facts()
	_rows = (LineRows.ROWS as Array).duplicate(true)
	if T.plant_active("--plant-impossible-condition"):
		_plant_clash()
	var found := _lines()
	found.blocked.merge(_older_tables())
	_judge(found)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--list="):
			_write_list(arg.trim_prefix("--list="), found)
	quit(_t.verdict())


# What is read.

func _read_code(folder := "res://src") -> void:
	for sub in DirAccess.get_directories_at(folder):
		if sub != "dev":
			_read_code(folder.path_join(sub))
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			var path := folder.path_join(file)
			_code[path.trim_prefix("res://src/")] = FileAccess.get_file_as_string(path)


func _read_pilots() -> void:
	for def in ClassDef.all():
		var short := String(PilotStory.SHORT_TOKENS.get(String(def.id), ""))
		if short == "":
			continue
		_pilots.append(short)
		if T.plant_active("--as-three-pilots"):
			if short in ["sable", "rivet", "cannon"]:
				_choosable.append(short)
		elif not "body_ready" in def or def.body_ready:
			_choosable.append(short)
	_t.check("pilots read from the class rows", _choosable.size() >= 3, "%s of %s can be chosen" % [_choosable, _pilots])


func _read_parks() -> void:
	var local := {}
	for i in ParkDefs.ALL.size():
		var stage: Dictionary = ParkDefs.ALL[i]
		var world := int(stage.world)
		local[world] = int(local.get(world, 0)) + 1
		var map := String(stage.map)
		var file := FileAccess.get_file_as_string("res://src/world/park/%s.json" % map)
		var layout = JSON.parse_string(file)
		if not layout is Dictionary:
			_t.check("layout of %s read" % map, false, "no data")
			continue
		var zone := "%d-%d" % [world, local[world]]
		_contexts.append({"place": map, "zone": zone, "world": world, "crew": LoreRows.WORLD_SITE_CREWS.get(zone, ""), "boss": "",
			"layout": layout, "text": file, "guest": AmbientKinds.cage_guest(map), "beats": not BeatRows.of(map).is_empty()})
	for world in Watch.ARENAS:
		var zone := "%d-2" % world
		var map := String(Watch.ARENAS[world])
		_contexts.append({"place": map, "zone": zone, "world": world, "crew": LoreRows.WORLD_SITE_CREWS.get(zone, ""), "boss": Watch.BOSSES.get(world, ""),
			"layout": {}, "text": FileAccess.get_file_as_string("res://src/world/park/%s.json" % map), "guest": {}, "beats": not BeatRows.of(map).is_empty()})
	if T.plant_active("--plant-park-loses-a-trace"):
		var lost := _a_named_trace_kind()
		for context in _contexts:
			var kept: Array = (context.layout.get("trace_rows", []) as Array).filter(func(row): return row.kind != lost)
			context.layout["trace_rows"] = kept
		print("planted: no park holds a trace of the kind '%s'" % lost)


# A kind of trace that some line points at and some park holds.
func _a_named_trace_kind() -> String:
	var named := {}
	for row in LineRows.ROWS:
		named[String(row.get("thing", ""))] = true
	for context in _contexts:
		for trace in context.layout.get("trace_rows", []):
			if named.has(String(trace.kind)) and not ThingRows.THINGS.has(String(trace.kind)):
				return String(trace.kind)
	return ""


func _read_senders() -> void:
	var call := RegEx.create_from_string("\\b(?:notice|choose|_tell)\\(|moment_seen\\.emit\\(|emit_signal\\(\"moment_seen\"")
	var word := RegEx.create_from_string("\"(\\w+)\"")
	var detail := RegEx.create_from_string("\"(step|into)\": \"(\\w+)\"")
	var gate := RegEx.create_from_string("\"(\\w+)\" in detail\\.things")
	var planted := T.plant_active("--plant-misspelled-event")
	for path: String in _code:
		if path in NOT_SENDERS:
			continue
		var block := ""
		for line: String in (_code[path] as String).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			if planted:
				line = line.replace("\"near_miss\"", "\"near_mis\"")
			if line.begins_with("const MOMENTS") or line.begins_with("static func moments("):
				block = "}" if line.begins_with("const") else "return"
			var found := call.search(line)
			var from := found.get_start() if found != null else (0 if block != "" else -1)
			if from >= 0:
				for hit in word.search_all(line, from):
					_sent[hit.get_string(1)] = true
			if found != null:
				for hit in detail.search_all(line):
					var key := hit.get_string(1)
					_detail_words[key] = _detail_words.get(key, []) + [hit.get_string(2)]
			var needs := gate.search(line)
			if needs != null:
				_trace_gate = needs.get_string(1)
			if block != "" and (line.ends_with(block) or line.contains(block + " ")):
				block = ""


func _read_facts() -> void:
	var writer := RegEx.create_from_string("RunFacts\\.(note|add|bump)\\(([^,]+?(?:\\([^)]*\\))?), *([^,)]+(?:\\)[^,)]*)?)(?:, *([^,)]+))?")
	var constant := RegEx.create_from_string("(?m)^const (\\w+) *:?= *\"(\\w+)\"")
	var stems: Array = Watch.BOSSES.values()
	for hit in RegEx.create_from_string("\"fact\": \"(\\w+)\"").search_all(_code.get("combat/rogue.gd", "")):
		stems.append(hit.get_string(1))
	for path: String in _code:
		if path == "core/run_facts.gd":
			continue
		var text: String = _code[path]
		var constants := {}
		for hit in constant.search_all(text):
			constants[hit.get_string(1)] = hit.get_string(2)
		for line: String in text.split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			var hit := writer.search(line)
			if hit == null:
				continue
			var name := hit.get_string(3).strip_edges()
			var value := hit.get_string(4).strip_edges() if hit.get_string(1) == "note" else ""
			var names: Array = []
			if name.begins_with("\""):
				names = [name.trim_prefix("\"").trim_suffix("\"")]
			elif constants.has(name):
				names = [constants[name]]
			elif name.contains("+ \""):
				var suffix := name.get_slice("+ \"", 1).trim_suffix("\"")
				names = stems.map(func(stem): return String(stem) + suffix)
			else:
				for fact in RunFacts.NAMES:
					if text.contains("\"%s\"" % fact):
						names.append(fact)
			for fact in names:
				_written[fact] = true
				if value != "" and value != "true":
					_can_be_false[fact] = true
	# What is worked out from earlier runs and from where this is, not noted during a run.
	var past: String = _code.get("core/line_memory.gd", "").get_slice("static func past(", 1).get_slice("\nstatic func", 0)
	for hit in RegEx.create_from_string("\"(\\w+)\": |out\\[\"(\\w+)\"\\]").search_all(past):
		_derived[hit.get_string(1) + hit.get_string(2)] = true
	for hit in RegEx.create_from_string("out\\[\\w+ \\+ \"(\\w+)\"\\]").search_all(past):
		_derived_suffixes.append(hit.get_string(1))
	var facts: String = _code.get("core/moment_watch.gd", "").get_slice("func _facts(", 1).get_slice("\nfunc ", 0)
	for hit in RegEx.create_from_string("out\\.(\\w+) =").search_all(facts):
		_derived[hit.get_string(1)] = true
	for fact in Director.COUNTED:
		_derived[fact] = true


# Lines.

func _lines() -> Dictionary:
	var blocked := {}
	var waiting := {}
	var follows := {}
	for row: Dictionary in _rows:
		var id := String(row.id)
		# The cause is what stays in the way whoever flies, so it holds when a pilot comes or goes.
		var why := _why_not(row, _pilots)
		if why.is_empty() and _choosable.size() < _pilots.size() and not _why_not(row, _choosable).is_empty():
			waiting[id] = true
			continue
		if not why.is_empty():
			blocked[id] = why
		if String(row.get("follows", "")) != "":
			follows[id] = String(row.follows)
	var ids := {}
	for row in _rows:
		ids[String(row.id)] = true
	var moved := true
	while moved:
		moved = false
		for id: String in follows:
			if blocked.has(id) or waiting.has(id):
				continue
			var first: String = follows[id]
			if not ids.has(first):
				blocked[id] = ["follows:" + first]
			elif blocked.has(first):
				blocked[id] = blocked[first]
			elif waiting.has(first):
				waiting[id] = true
			else:
				continue
			moved = true
	return {"blocked": blocked, "waiting": waiting}


# Nothing when some moment, place, pilot and detail let the line be said; else what is in the way
# where the least is.
func _why_not(row: Dictionary, pilots: Array) -> Array:
	var own := String(row.moment)
	var moments: Array = [own]
	for moment in MomentRows.ROWS:
		if String(MomentRows.ROWS[moment].get("also", "")) == own:
			moments.append(moment)
	moments = moments.filter(func(moment): return _sent.has(moment))
	if moments.is_empty():
		return ["moment:" + own]
	var best: Array = []
	var best_weight := 1 << 30
	for moment: String in moments:
		var rule: Dictionary = MomentRows.ROWS.get(moment, {})
		for context: Dictionary in _contexts:
			if bool(rule.get("boss", false)) and context.boss == "":
				continue
			for pilot: String in pilots:
				for detail: Dictionary in _details(moment, context, pilot, pilots):
					# An arena holds no traces, beats, crews or cages, so it is no place to look for one.
					if detail.has("none") and context.boss != "":
						continue
					var why := _blockers(row, rule, context, pilot, detail, pilots)
					if why.is_empty():
						return []
					var weight := 0
					for cause: String in why:
						weight += MISMATCH_WEIGHT if cause.begins_with(MISMATCH) else 1
					if weight < best_weight:
						best_weight = weight
						best = why
	if best.is_empty():
		return ["moment:" + own]
	if best.any(func(cause: String): return cause.begins_with(MISMATCH)):
		var parts: Array = best.map(func(cause: String): return cause.trim_prefix(MISMATCH))
		return ["clash:%s (%s)" % [row.id, ", ".join(parts)]]
	return best


# Every detail `moment` can carry here.
func _details(moment: String, context: Dictionary, pilot: String, pilots: Array) -> Array:
	var traces: Array = (context.layout.get("trace_rows", []) as Array).map(func(trace):
		return {"by": trace.kind, "beside": trace.get("beside", ""), "id": trace.id, "things": [trace.kind, trace.get("beside", ""), trace.id]})
	match moment:
		"trace_seen":
			return traces if not traces.is_empty() else [{"none": "trace"}]
		"turn":
			var gated: Array = traces.filter(func(detail): return _trace_gate in detail.things)
			return gated if not gated.is_empty() else [{"none": "thing:" + _trace_gate}]
		"beat_felt":
			return [{}] if context.beats else [{"none": "beat"}]
		"crew_brought_down", "crew_rolled_past":
			return [{}] if not (context.layout.get("crew_rows", []) as Array).is_empty() else [{"none": "crew"}]
		"cage_thanks":
			var freed: Array = []
			for cage in context.layout.get("rescue_rows", []):
				var who := String(MomentRows.RESCUES.get(cage.quest, cage.quest))
				if who in pilots:
					freed.append({"by": who})
			if not context.guest.is_empty():
				freed.append({"by": context.guest.get("kind", "")})
			return freed if not freed.is_empty() else [{"none": "cage"}]
		"flight_stupid":
			return (_detail_words.get("into", []) as Array).map(func(word): return {"into": word})
		"pair_setup":
			var trigger := String(Watch.PAIR_TRIGGERS.get(pilot, ""))
			var sent: bool = _code.get("core/moment_watch.gd", "").contains("_pair(\"%s\")" % trigger)
			return [{"pilot_moment": trigger}] if sent else [{"none": "pair:" + trigger}]
		"trick_repeated":
			return (_detail_words.get("step", []) as Array).map(func(word): return {"step": word})
		"boss_farewell":
			return [{"phase": "defeat"}]
		"boss_beat", "boss_cue":
			return _phases(context.boss).map(func(phase): return {"phase": phase})
	return [{}]


# The phases a boss announces. The first one only where entering the arena announces it.
func _phases(boss: String) -> Array:
	var script: String = _code.get(BOSS_SCRIPTS.get(boss, ""), "")
	if not script.contains("boss_phase_changed"):
		return []
	var out: Array = ["2", "3", "4"]
	var entry := script.get_slice("\nfunc enter_arena(", 1).get_slice("\nfunc ", 0)
	if entry.contains("boss_phase_changed") or entry.contains("_enter_phase(1)"):
		out.push_front("1")
	if _code.get("core/moment_watch.gd", "").contains("\"2_to_3\""):
		out.append(["3", "2_to_3"])
	return out


func _blockers(row: Dictionary, rule: Dictionary, context: Dictionary, pilot: String, detail: Dictionary, pilots: Array) -> Array:
	var why: Array = []
	if detail.has("none"):
		why.append("source:%s" % detail.none if not String(detail.none).contains(":") else String(detail.none))
	var acts: Array = row.get("act", [])
	if not acts.is_empty() and not acts.map(func(act): return int(act)).has(context.world):
		why.append(MISMATCH + "act")
	var place := String(row.get("place", ""))
	if not rule.get("first_call", false) and place != "" and place != context.place:
		why.append(MISMATCH + "place")
	var speaker := String(row.speaker)
	var by := String(detail.get("by", ""))
	var named := bool(rule.get("named_only", false))
	if named and speaker != by:
		why.append("speaker:" + speaker)
	elif not named and speaker in Director.PILOTS and speaker != pilot:
		why.append(MISMATCH + "pilot")
	if String(row.get("pilot", "")) not in ["", pilot]:
		why.append(MISMATCH + "pilot")
	if speaker in Director.CREWS and speaker != context.crew:
		why.append(MISMATCH + "crew")
	var thing := String(row.get("thing", ""))
	if speaker in Director.BOSSES and speaker != context.boss and not (speaker in MomentRows.ROAMING and thing != ""):
		why.append(MISMATCH + "boss")
	if MomentRows.VOICES.has(speaker) and not named:
		var kind := speaker.trim_prefix("fleet_")
		# A machine can stand near anywhere it fights; a neighbour only speaks when the moment is theirs.
		if by != kind if by != "" else not speaker.begins_with("fleet_"):
			why.append("speaker:" + speaker)
	if int(row.get("words", 0)) > int(rule.get("words", Director.WORDS)) and not rule.get("first_call", false):
		why.append("words:" + String(row.id))
	if thing != "" and not ThingRows.stands(thing, context.place, detail) and not why.has("thing:" + thing):
		why.append("thing:" + thing)
	for need in row.get("needs", []):
		var cause := _unmet(String(need), context, pilot, detail, pilots)
		if cause != "" and not why.has(cause):
			why.append(cause)
	return why


# "" when the need can hold here, else its cause.
func _unmet(need: String, context: Dictionary, pilot: String, detail: Dictionary, pilots: Array) -> String:
	var at := need.find(">=")
	var fact := need.left(at) if at > 0 else need.get_slice("=", 0)
	var want := "" if at > 0 or not need.contains("=") else need.get_slice("=", 1)
	if fact == "joined":
		return "" if want == "" or (want in pilots and want != pilot) else MISMATCH + "pilot"
	if fact in ["phase", "step", "into", "by", "pilot_moment"]:
		var got: Variant = detail.get(fact)
		if got == null:
			return "need:" + need
		var values: Array = got if got is Array else [got]
		if want == "" or want == "*" or values.has(want):
			return ""
		return "phase:%s/%s" % [context.boss, want] if fact == "phase" else "need:" + need
	if fact in MomentRows.CARRIED:
		return ""
	if fact == "not_yet":
		return "" if want in MomentRows.QUESTIONS else "need:" + need
	if _derived.has(fact) or _derived_suffixes.any(func(suffix): return fact.ends_with(suffix)):
		return ""
	if fact.begins_with("last_"):
		var before := fact.trim_prefix("last_")
		return _unmet(before + need.trim_prefix(fact), context, pilot, detail, pilots)
	if not _written.has(fact):
		return "fact:" + fact
	if want in ["false", "0"] and not _can_be_false.has(fact):
		return "fact:%s=false" % fact
	return ""


# The older tables: radio lines still said, the pair radio lines, and the marks things stand on.
func _older_tables() -> Dictionary:
	var blocked := {}
	var waited: Array = []
	for row in LoreRows.WORLD_CALLS:
		if row.get("spoken", false):
			waited.append(["call:" + String(row.id), String(row.on), String(row.get("arg", [0, ""])[1])])
	for pair in PilotStory.PAIRS:
		waited.append(["call:" + String(pair), String(PilotStory.PAIRS[pair].field.on), ""])
	for entry in waited:
		var event: String = entry[1]
		var arg: String = entry[2]
		var emitted := _code.values().any(func(text: String): return text.contains(".%s.emit(" % event))
		if event == "world_fact" and arg != "":
			emitted = emitted and _code.values().any(func(text: String): return text.contains("world_fact.emit(\"%s\"" % arg))
		if not emitted:
			blocked[entry[0]] = ["event:%s %s" % [event, arg]]
	for thing in ThingRows.THINGS:
		for map in ThingRows.THINGS[thing]:
			var mark := String(ThingRows.THINGS[thing][map])
			if not _contexts.any(func(context): return context.place == map and context.text.contains(mark)):
				blocked["mark:%s" % thing] = ["mark:%s/%s" % [thing, map]]
	return blocked


func _plant_clash() -> void:
	for row in _rows:
		if String(row.speaker) in Director.CREWS and String(row.get("place", "")) != "":
			var other: Array = _contexts.filter(func(context): return context.crew != "" and context.crew != row.speaker)
			row["place"] = other[0].place
			print("planted: %s now asks for a place its speaker is never in" % row.id)
			return


# The verdict.

func _judge(found: Dictionary) -> void:
	var listed := {}
	var twice: Array = []
	for reason: String in SILENT:
		for id: String in SILENT[reason]:
			if listed.has(id):
				twice.append(id)
			listed[id] = reason
	if T.plant_active("--plant-listed-but-reachable"):
		listed[_a_line_with_a_source(found)] = "planted"
	var fresh: Array = found.blocked.keys().filter(func(id): return not listed.has(id)).map(
		func(id): return "%s: %s" % [id, "; ".join(found.blocked[id])])
	fresh.sort()
	_t.check("every line has a source in the shipped game or is listed as silent", fresh.is_empty(),
		"\n  " + "\n  ".join(fresh) if not fresh.is_empty() else "")
	var stale: Array = listed.keys().filter(func(id): return not found.blocked.has(id) and not found.waiting.has(id))
	stale.sort()
	_t.check("every listed line is still without a source", stale.is_empty(), ", ".join(stale))
	_t.check("no line is listed twice", twice.is_empty(), ", ".join(twice))
	print("%d lines, %d without a source (%d listed), %d wait for a pilot who cannot be chosen"
		% [_rows.size(), found.blocked.size(), listed.size(), found.waiting.size()])


func _a_line_with_a_source(found: Dictionary) -> String:
	for row in _rows:
		if not found.blocked.has(String(row.id)) and not found.waiting.has(String(row.id)):
			return String(row.id)
	return ""


func _write_list(path: String, found: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	var rows := {}
	for row in _rows:
		rows[String(row.id)] = row
	for id in found.blocked:
		var row: Dictionary = rows.get(id, {})
		file.store_line("\t".join([id, row.get("moment", ""), row.get("speaker", ""), str(row.get("act", [])), row.get("place", ""),
			row.get("thing", ""), ",".join(row.get("needs", [])), "; ".join(found.blocked[id])]))
	for id in found.waiting:
		file.store_line("\t".join([id, rows[id].moment, rows[id].speaker, str(rows[id].get("act", [])), "", "", "", "waiting pilot"]))
