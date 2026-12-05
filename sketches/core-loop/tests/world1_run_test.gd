# smoke: bots timeout=1800s (six launched-game children and one planted control, three at a time, each from the title through the dam, the flume and Brindle into stage 3; 250 to 340 s a child and 662 to 884 s in all on a 4-core cloud box; 1,137 s when one pilot needed a second go, 2026-11-10)
extends SceneTree

const T := preload("res://tests/support/t.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const QaWatch := preload("res://tools/qa_watch.gd")

const PILOTS := ["pylon_engineer", "runner_gunner", "demolitions_caster", "tarn", "tally", "remembered_cannon"]
const PARALLEL := 3
const CHILD_S := 1500.0
const BUDGET_S := 1650.0
const PLATE_BLANK_S := 10.0
const BAR_OFF_S := 3.0
const AGAIN_SEED := 2
const AGAIN_MAX := 2
const DIED := "self-play: run ended 'lost' "
const NEEDS := [
	["the dam's exit is taken", "self-play: stage 1 exit taken at "],
	["the flume is entered", "self-play: stage 2 entered at "],
	["Brindle's arena is entered", "self-play: boss arena entered at "],
	["Brindle goes down", "self-play: boss defeated at "],
	["stage 3 opens", "self-play: stage 3 entered at "],
]


func _initialize() -> void:
	var t := T.new("world1_run_test")
	var jobs := []
	for pilot in PILOTS:
		jobs.append({"name": pilot, "pilot": pilot, "args": _pilot_args(pilot, 1)})
	jobs.append({"name": "planted_end", "args": ["--self-play", "--self-play-until=3", "--self-play-watch=1", "--self-play-plant-end"]})
	var base := ProjectSettings.globalize_path("user://").path_join("world1-run-%d" % OS.get_process_id())
	var both := ChildRuns.run_launched_twice(jobs, base, CHILD_S, PARALLEL, BUDGET_S, _settled, _second_go)
	var runs: Array = both["first"]
	var again := {}
	for i in both["again"]:
		again[PILOTS[i]] = both["again"][i]
	print("world1_run_test: %d of %d pilots needed a second go%s" % [again.size(), PILOTS.size(),
		"" if again.is_empty() else " (%s)" % ", ".join(again.keys())])
	t.check("no more than %d pilots died on their first go" % AGAIN_MAX, again.size() <= AGAIN_MAX, "%d of %d%s" % [again.size(), PILOTS.size(),
		"" if again.is_empty() else ": " + ", ".join(again.keys())])
	for i in PILOTS.size():
		var pilot: String = PILOTS[i]
		for row in _judge(pilot, [runs[i]] + ([again[pilot]] if again.has(pilot) else [])):
			t.check("%s: %s" % [pilot, row[0]], row[1], row[2])
	var planted: Dictionary = runs[PILOTS.size()]
	t.check("control: a run that ends early reads as not reaching stage 3", not _reached(planted) and planted["code"] == 1,
		"exit %d; %s" % [planted["code"], _last_line(planted["text"])])
	t.check("control: and shows none of the run's milestones", NEEDS.all(func(need): return _line(planted["text"], need[1]) == ""),
		"%d of %d lines present" % [NEEDS.filter(func(need): return _line(planted["text"], need[1]) != "").size(), NEEDS.size()])
	var ended := {"code": 1, "timed_out": false, "text": "self-play: stage 1 entered at 9.10 s\n" + DIED + "at stage 1 before the goal at 61.20 s\n"}
	t.check("control: a pilot that died gets a second go", not _settled(ended))
	var others := {
		"reached stage 3": {"code": 0, "timed_out": false, "text": "self-play: done at 300.00 s\n"},
		"stalled": {"code": 3, "timed_out": false, "text": "self-play: stalled at stage 1 exit at 200.00 s pos 1.0,2.0,3.0\n"},
		"ended early without dying": planted,
		"the hull ran out and the game did not end the run": {"code": 1, "timed_out": false, "text": String(ended["text"]).replace("'lost'", "'died'")},
		"quit 1 with no ending line (a crash)": {"code": 1, "timed_out": false, "text": "self-play: stage 1 entered at 9.10 s\n"},
		"died, then crashed on the way out": {"code": 139, "timed_out": false, "text": ended["text"]},
		"killed at the wall": {"code": -1, "timed_out": true, "text": ended["text"]},
	}
	var wrongly: Array = others.keys().filter(func(what): return not _settled(others[what]))
	t.check("control: no other ending does", wrongly.is_empty(), "%d endings read; given a second go: %s" % [others.size(), wrongly])
	var good: Dictionary = again.get(PILOTS[0], runs[0])
	if _judge(PILOTS[0], [good]).all(func(row): return row[1]):
		t.check("control: a first go that died is made good by a second go that gets there", _judge(PILOTS[0], [ended, good]).all(func(row): return row[1]))
		t.check("control: two goes that both end early stay red", _failed(_judge(PILOTS[0], [planted, planted])).has("the run reaches stage 3 and quits 0"))
		var wedged: Dictionary = planted.duplicate()
		wedged["text"] = String(good["text"]).replace(" wedged=0 ", " wedged=1 ")
		t.eq("control: a wedge on the first go is not hidden by the second", _failed(_judge(PILOTS[0], [wedged, good])), ["the ball never wedged at rest and never fell through"])
		var spot := '{"at":[1.0,2.0,3.0],"kind":"wedged","stage":2}'
		wedged["text"] = String(wedged["text"]) + "\n" + QaWatch.TOLD_PREFIX + spot + "\n"
		var told: Array = _judge(PILOTS[0], [wedged, good]).filter(func(row): return row[0] == "the ball never wedged at rest and never fell through")
		t.check("control: and the red row says where", told.size() == 1 and String(told[0][2]).contains(spot), String(told[0][2]) if told.size() == 1 else "no row")
		var errored: Dictionary = planted.duplicate()
		errored["text"] = String(planted["text"]) + "\nSCRIPT ERROR: planted\n"
		t.eq("control: nor is an error line on the first go", _failed(_judge(PILOTS[0], [errored, good])), ["no script error or ERROR line"])
		var stuck_bar: Dictionary = planted.duplicate()
		stuck_bar["text"] = RegEx.create_from_string(" bar_off_max=\\S+").sub(String(good["text"]), " bar_off_max=40.0")
		t.eq("control: nor a hull bar that stood off the hull", _failed(_judge(PILOTS[0], [stuck_bar, good])), ["the hull bar never stands off the hull for %d s of play" % int(BAR_OFF_S)])
	else:
		print("world1_run_test: the second go's controls did not run (%s did not pass)" % PILOTS[0])
	var code := t.verdict()
	if code == 0:
		OS.execute("rm", ["-rf", base])
	quit(code)


func _judge(pilot: String, goes: Array) -> Array:
	var rows := []
	var run: Dictionary = goes[-1]
	var text: String = run["text"]
	var first := "" if goes.size() == 1 else "; second go, the first ended: %s" % _last_line(goes[0]["text"])
	rows.append(["the run reaches stage 3 and quits 0", _reached(run),
		"exit %d%s, %.0f s wall; %s%s" % [run["code"], " (killed: %d s a child, %d s in all)" % [int(CHILD_S), int(BUDGET_S)] if run["timed_out"] else "", run["seconds"], _last_line(text), first]])
	for need in NEEDS:
		rows.append([need[0], _line(text, need[1]) != "", _line(text, need[1])])
	var errors := []
	for go in goes:
		errors.append_array(_errors(go["text"]))
	rows.append(["no script error or ERROR line", errors.is_empty(), "%d lines%s" % [errors.size(), "" if errors.is_empty() else ": " + errors[0]]])
	var watch := _pairs(text, "self-play: watch ")
	rows.append(["the watch reported", not watch.is_empty(), _line(text, "self-play: watch ")])
	var watches: Array = goes.map(func(go): return _pairs(go["text"], "self-play: watch ")).filter(func(w): return not w.is_empty())
	rows.append(["the ball never wedged at rest and never fell through",
		not watches.is_empty() and watches.all(func(w): return int(w.get("wedged", -1)) == 0 and int(w.get("fell", -1)) == 0),
		"wedged %s, fell %s (stuck %s, hung %s, not judged)%s" % [_each(watches, "wedged"), _each(watches, "fell"), _each(watches, "stuck"), _each(watches, "hung"), _where(goes)]])
	rows.append(["the objective plate is never empty for %d s of play" % int(PLATE_BLANK_S),
		not watches.is_empty() and watches.all(func(w): return float(w.get("blank_max", INF)) < PLATE_BLANK_S),
		"longest empty stretch %s s, %s plate changes" % [_each(watches, "blank_max"), _each(watches, "objectives")]])
	rows.append(["the hull bar never stands off the hull for %d s of play" % int(BAR_OFF_S),
		not watches.is_empty() and watches.all(func(w): return float(w.get("bar_off_max", INF)) < BAR_OFF_S),
		"longest stretch off %s s" % _each(watches, "bar_off_max")])
	var skills := _pairs(text, "self-play: skills ")
	rows.append(["skill slots 2 and 3 are each cast", int(skills.get("slot2", 0)) >= 1 and int(skills.get("slot3", 0)) >= 1,
		"slot 2 %s casts, slot 3 %s casts, %s set pieces" % [skills.get("slot2", "?"), skills.get("slot3", "?"), skills.get("set_pieces", "?")]])
	rows.append(["stages 1, 2 and 3 in order", String(watch.get("stages", "")) == "1,2,3", "stages %s" % watch.get("stages", "?")])
	rows.append(["the run saved into its own folder", _saved(run["data"]), run["data"].get_file()])
	return rows


func _failed(rows: Array) -> Array:
	return rows.filter(func(row): return not row[1]).map(func(row): return row[0])


func _second_go(job: Dictionary):
	if not job.has("pilot"):
		return null
	return {"name": String(job["pilot"]) + "-again", "args": _pilot_args(job["pilot"], AGAIN_SEED)}


func _pilot_args(pilot: String, run_seed: int) -> Array:
	return ["--self-play", "--self-play-seed=%d" % run_seed, "--self-play-pilot=" + pilot, "--self-play-until=3",
		"--self-play-hold=1", "--self-play-watch=1"]


func _where(goes: Array) -> String:
	var rows := []
	for go in goes:
		for line in String(go["text"]).split("\n"):
			if line.begins_with(QaWatch.TOLD_PREFIX):
				rows.append(line.trim_prefix(QaWatch.TOLD_PREFIX).strip_edges())
	return "" if rows.is_empty() else "; " + "; ".join(rows)


func _each(watches: Array, key: String) -> String:
	return ", ".join(watches.map(func(w): return String(w.get(key, "?"))))


func _reached(run: Dictionary) -> bool:
	return run["code"] == 0 and not run["timed_out"]


func _settled(run: Dictionary) -> bool:
	return not (run["code"] == 1 and not run["timed_out"] and _line(run["text"], DIED) != "")


func _pairs(text: String, prefix: String) -> Dictionary:
	var out := {}
	for pair in _line(text, prefix).trim_prefix(prefix).split(" ", false):
		var at := pair.find("=")
		if at > 0:
			out[pair.substr(0, at)] = pair.substr(at + 1)
	return out


func _line(text: String, prefix: String) -> String:
	for line in text.split("\n"):
		if line.begins_with(prefix):
			return line.strip_edges()
	return ""


func _last_line(text: String) -> String:
	var lines := []
	for line in text.split("\n"):
		if line.begins_with("self-play: "):
			lines.append(line.strip_edges().trim_prefix("self-play: "))
	return " | ".join(lines.slice(-3))


func _errors(text: String) -> Array:
	var out := []
	for line in text.split("\n"):
		if line.contains("SCRIPT ERROR") or line.begins_with("ERROR"):
			out.append(line.strip_edges())
	return out


func _saved(data: String) -> bool:
	var apps := ChildRuns.userdata_root(data)
	for app in DirAccess.get_directories_at(apps):
		var userdata := apps.path_join(app)
		for dir in DirAccess.get_directories_at(userdata):
			if dir.begins_with("self-play-") and DirAccess.get_files_at(userdata.path_join(dir)).has("run.json"):
				return true
	return false
