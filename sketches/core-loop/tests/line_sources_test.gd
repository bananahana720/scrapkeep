extends SceneTree

# Every spoken line needs a source in the game as it ships: a moment some code sends, a park,
# boss or pilot that exists, a thing that stands there and facts somebody notes. All of it is
# read from the shipped data and code. Only OPEN is kept by hand: what is knowingly without a
# source, by cause. An entry that blocks nothing any more turns the test red.
#
#   --plant-park-loses-a-trace      a park no longer holds one kind of trace
#   --plant-misspelled-event        a sender spells its moment wrong
#   --plant-impossible-condition    a line asks for two things that exclude each other
#   --plant-open-but-reachable      an open entry that nothing is blocked by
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

# cause -> why it is open.
const OPEN := {
	"thing:knocks": "no park holds such a trace",
	"thing:seventh_lamp": "no trace or mark reports it",
	"thing:arrow": "stands in no park",
	"thing:button": "stands in no park",
	"thing:grease": "stands in no park",
	"thing:hello": "stands in no park",
	"thing:numbered_planks": "stands in no park",
	"thing:pencil": "stands in no park",
	"thing:punched_board": "stands in no park",
	"thing:washer": "stands in no park",
	"thing:circle": "not in the world the line asks for",
	"thing:track": "not in the world the line asks for",
	"source:trace": "the World 4 parks hold no traces yet",
	"phase:waking/1": "that arena never announces its first phase",
	"phase:mind/1": "that arena never announces its first phase",
	"moment:pack_idle": "nothing sends it",
	"moment:pack_work": "nothing sends it",
	"moment:pack_offshift": "the game has a signal for it that no line hears",
	"moment:present_used": "nothing sends it",
	"moment:bell_answer": "nothing sends it",
	"moment:rolled_past": "nothing sends it",
	"moment:supper": "nothing sends it",
	"need:step=wrong": "only the first step is ever sent",
	"need:step=stopped": "only the first step is ever sent",
	"fact:bell_rung": "nothing notes it",
	"fact:bolt_home": "nothing notes it",
	"fact:brindle_hooked": "nothing notes it",
	"fact:camp_guest": "nothing notes it",
	"fact:lamp_taken": "nothing notes it",
	"fact:net_mended": "nothing notes it",
	"fact:water_on": "nothing notes it",
	"fact:rival_1": "only the meeting and the wound are noted",
	"fact:rival_2": "only the meeting and the wound are noted",
	"fact:rival_spared": "only the meeting and the wound are noted",
	"speaker:dam_judge": "no park names a neighbour for its cage",
	"speaker:pit_diner": "no park names a neighbour for its cage",
	"speaker:rope_hand": "no park names a neighbour for its cage",
	"clash:mind.beat_felt.1 (boss)": "a boss speaks only in its arena",
	"clash:mind.gave_away.1 (boss)": "a boss speaks only in its arena",
	"clash:mind.quiet_long.1 (boss)": "a boss speaks only in its arena",
	"clash:mind.quiet_long.2 (boss)": "a boss speaks only in its arena",
	"clash:mind.quiet_long.4 (boss)": "a boss speaks only in its arena",
	"clash:waking.quiet_long.2 (boss)": "a boss speaks only in its arena",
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


# The phases a boss announces. The first one only where its script enters it by number.
func _phases(boss: String) -> Array:
	var script: String = _code.get(BOSS_SCRIPTS.get(boss, ""), "")
	if not script.contains("boss_phase_changed"):
		return []
	var out: Array = ["2", "3", "4"]
	if script.contains("_enter_phase(1)"):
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
	var open := OPEN.duplicate()
	if T.plant_active("--plant-open-but-reachable"):
		open["moment:near_miss"] = "planted"
	var used := {}
	var fresh := {}
	for id in found.blocked:
		for cause: String in found.blocked[id]:
			if open.has(cause):
				used[cause] = true
			else:
				fresh[cause] = fresh.get(cause, []) + [id]
	var told: Array = fresh.keys().map(func(cause): return "%s (%d: %s)" % [cause, fresh[cause].size(), fresh[cause][0]])
	told.sort()
	_t.check("every line has a source in the shipped game", fresh.is_empty(), "\n  " + "\n  ".join(told) if not told.is_empty() else "")
	var stale: Array = open.keys().filter(func(cause): return not used.has(cause))
	_t.check("every open entry still blocks something", stale.is_empty(), ", ".join(stale))
	print("%d lines, %d without a source (%d open causes), %d wait for a pilot who cannot be chosen"
		% [_rows.size(), found.blocked.size(), used.size(), found.waiting.size()])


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
