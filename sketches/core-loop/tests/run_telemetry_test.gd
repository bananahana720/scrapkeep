extends SceneTree

const Game := preload("res://src/game.gd")
const Recorder := preload("res://src/dev/run_telemetry.gd")
const RunFile := preload("res://src/dev/run_telemetry_file.gd")
const Frames := preload("res://src/dev/run_telemetry_frames.gd")
const T := preload("res://tests/support/t.gd")

# The run recorder (src/dev/run_telemetry.gd) on a whole game: which rows a run leaves, in which
# file, and that a game started without its flags has no recorder at all.
# Blows go through run.damage and retries through flow. Offers, clears and the boss are told on the
# event bus. Frame lengths are fed in, because a headless run draws none.


class Biter:
	extends Node3D
	var kind := "biter"


var _t := T.new("run_telemetry_test")
var _game
var _rec
var _dir := ""
var _biter := Biter.new()


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _attach() -> void:
	_rec = Recorder.new()
	_game.add_child(_rec)
	_rec.setup(_game)
	_rec.dir = _dir


func _rows() -> Array:
	_rec.finish_writing()
	return _read(_rec.file.path)


static func _read(path: String) -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		out.append(JSON.parse_string(line))
	return out


func _of(kind: String) -> Array:
	return _rows().filter(func(row): return row["k"] == kind)


func _run() -> void:
	while _game.flow == null or _game.ctx == null or _game.ctx.run_log == null or _game.combat == null:
		await physics_frame
	await physics_frame
	_t.check("a game started without the flag has no recorder", _game.get_node_or_null("RunTelemetry") == null)
	_dir = String(_game.storage_dir).path_join("telemetry")
	_frame_maths()
	_file_caps()
	_attach()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_header()
	_hits()
	_cards()
	_uses()
	_sandbox()
	_death_and_retry()
	_clear_and_boss()
	_t.check("every row but the first carries its time, stage and world",
		_rows().slice(1).all(func(row): return row.has("t") and row.has("stage") and row.has("world")))
	_ending()
	_sweep()
	_biter.free()
	_game.free()
	quit(_t.verdict())


func _header() -> void:
	var first: Dictionary = _rows()[0]
	_t.check("the first row describes the run", first["k"] == "run" and first["v"] == 1 and first["run_id"] == _game.run.run_id
		and first["table"] == "park" and first["mode"] == "test" and first["headless"] == true and first["sandbox"] == false, str(first))
	_t.check("the file is named by time and run", RegEx.create_from_string(RunFile.NAME_PATTERN).search(_rec.file.path.get_file()) != null
		and _rec.file.path.contains(_game.run.run_id), _rec.file.path.get_file())
	var enter: Array = _of("enter")
	_t.check("the first stage is entered once, on attempt 1", enter.size() == 1 and enter[0]["attempt"] == 1 and enter[0]["stage"] == 1 and enter[0]["map"] != "", str(enter))


func _hits() -> void:
	_blow({"amount": 8.0, "lost": 8.0, "hull": 5.0, "armoured": 2.0, "source": "bite", "attack": "snap", "by": _biter, "marked": true})
	_blow({"amount": 8.0, "lost": 0.0, "hull": 0.0, "armoured": 0.0, "source": "bite", "attack": "snap", "by": null, "marked": false})
	_game.events.blow_glanced.emit(Vector3.ZERO)
	_rec.flush()
	var hits := _of("hit")
	_t.check("a blow that cost something is one hit row", hits.size() == 1, "%d rows" % hits.size())
	var hit: Dictionary = hits[0]
	_t.check("the hit names its source, attack and machine, and what it cost", hit["src"] == "bite" and hit["atk"] == "snap" and hit["by"] == "biter"
		and is_equal_approx(hit["lost"], 7.0) and hit["marked"] == true, str(hit))


func _blow(told: Dictionary) -> void:
	_game.events.player_blow.emit(told.merged({"from": Vector3.INF, "side": Vector3.INF, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()}))


func _cards() -> void:
	var events = _game.events
	var gate := func(ids: Array): return ids.map(func(id): return {"part_id": id, "at": Vector3.ZERO})
	events.reward_offered.emit(gate.call(["a", "b"]))
	events.reward_offered.emit(gate.call(["a", "b"]))
	events.reward_offered.emit(gate.call(["a", "b", "c"]))
	_game.run.run_time += 2.5
	events.reward_chosen.emit("b")
	events.tree_offered.emit("pilot", 1, ["x", "y"])
	events.tree_picked.emit("pilot", "x", 1)
	events.part_gained.emit("b", "gate")
	_rec.flush()
	var offers := _of("offer")
	_t.eq("each card of an open gate is written once", offers.map(func(row): return row["ids"]), [["a", "b"], ["c"], ["x", "y"]])
	var picks := _of("pick")
	_t.check("a pick carries what was left and the wait", picks.size() == 2 and picks[0]["id"] == "b" and picks[0]["over"] == ["a", "c"] and is_equal_approx(picks[0]["wait_s"], 2.5), str(picks))
	_t.check("a taken gate is no skip", _of("skip").is_empty())
	var items := _of("item")
	_t.check("a gained part is an item row with its source", items.any(func(row): return row["id"] == "b" and row["source"] == "gate"), str(items))


func _uses() -> void:
	var events = _game.events
	events.jumped.emit(false)
	events.jumped.emit(true)
	events.grapple_fired.emit(Vector3.ZERO)
	events.grapple_fired.emit(Vector3.ZERO)
	events.harpoon_bit.emit(_biter, Vector3.ZERO)
	events.slot_cast.emit("special", "some_cast", Vector3.ZERO)
	var by_source: Dictionary = _game.run.get_meta("delivered_damage")["by_source"]
	by_source["test_gun"] = float(by_source.get("test_gun", 0.0)) + 12.5


func _sandbox() -> void:
	_t.check("a clean run writes no sandbox rows", _of("sandbox").is_empty())
	_game.run.set_meta("sandbox", true)
	_game.run.set_meta("sandbox_log", [{"t": 1.0, "what": "spawn", "args": "biter 3"}])
	_rec.flush()
	_rec.flush()
	var rows := _of("sandbox")
	_t.check("a sandbox entry is written once", rows.size() == 1 and rows[0]["what"] == "spawn" and rows[0]["args"] == "biter 3", str(rows))


func _death_and_retry() -> void:
	_game.events.reward_offered.emit([{"part_id": "d", "at": Vector3.ZERO}])
	_game.run.death_save_spent = true
	_game.run.one_shot_guard = false
	for i in 6:
		_game.run.damage(1.0, "graze", {"by": _biter, "attack": "scrape"})
	_game.run.damage(9999.0, "crush", {"by": _biter, "attack": "stomp"})
	_t.check("the planted blow kills", not _game.run.alive(), "hp %s" % _game.run.hp)
	var deaths := _of("death")
	_t.check("one death, told by its last blow", deaths.size() == 1 and deaths[0]["src"] == "crush" and deaths[0]["atk"] == "stomp" and deaths[0]["by"] == "biter", str(deaths))
	_t.check("a death carries the last five hits, newest last", deaths[0]["last"].size() == 5 and deaths[0]["last"][-1]["src"] == "crush" and deaths[0]["last"][0]["src"] == "graze", str(deaths[0]["last"]))
	var skips := _of("skip")
	_t.check("an open gate with nothing taken is a skip, and says why it closed", skips.size() == 1 and skips[0]["ids"] == ["d"] and skips[0]["why"] == "died", str(skips))
	var stage: Dictionary = _of("stage")[0]
	_t.check("the attempt closes as died", stage["outcome"] == "died" and stage["attempt"] == 1, str(stage))
	_t.check("a hook that bit a machine is a harpoon, the other a grapple", stage["uses"].get("grapple") == 1.0 and stage["uses"].get("harpoon") == 1.0, str(stage["uses"]))
	_t.check("jumps and casts are counted", stage["uses"].get("jump") == 2.0 and stage["uses"].get("some_cast") == 1.0, str(stage["uses"]))
	_t.check("blows that cost nothing are counted by source", stage["slid"].get("bite") == 1.0 and stage["slid"].get("glance") == 1.0, str(stage["slid"]))
	_t.check("damage dealt is the attempt's own", stage["dealt"].get("test_gun") == 12.5, str(stage["dealt"]))
	_t.check("a headless run has no frame numbers", stage["frames"] == {"all": null, "fight": null} and stage["spikes"] == [], str(stage["frames"]))
	_game.flow.retry_stage()
	var enters := _of("enter")
	_t.check("a retry is attempt 2 of the same stage", enters.size() == 2 and enters[1]["attempt"] == 2 and enters[1]["stage"] == 1, str(enters))
	_game.flow.retry_stage()
	var stages := _of("stage")
	_t.check("a retry while alive leaves the attempt, with fresh counts", stages.size() == 2 and stages[1]["outcome"] == "left" and stages[1]["uses"].is_empty() and stages[1]["dealt"].is_empty(), str(stages[-1]))


func _clear_and_boss() -> void:
	var events = _game.events
	_game.run.stage_time = 30.0
	_blow({"amount": 1.0, "hull": 1.0, "armoured": 0.0, "source": "bite", "attack": "", "by": null, "marked": false})
	events.warden_engaged.emit(1)
	_game.run.stage_time = 60.0
	events.stage_cleared.emit(1)
	var clears := _of("clear")
	_t.check("a clear has its time and when the Warden was met", clears.size() == 1 and clears[0]["s"] == 60.0 and clears[0]["engage_s"] == 30.0 and clears[0]["hp"] > 0.0, str(clears))
	_t.check("the attempt closes as cleared", _of("stage")[-1]["outcome"] == "cleared")
	events.stage_content_cleared.emit("arena")
	_rec.flush()
	_t.check("the arena is an attempt of its own", _of("enter")[-1]["arena"] == true and _of("enter")[-1]["attempt"] == 1, str(_of("enter")[-1]))
	events.stage_content_cleared.emit("arena_retry")
	_t.check("an arena retry counts up", _of("enter")[-1]["attempt"] == 2 and _of("stage")[-1]["arena"] == true, str(_of("enter")[-1]))


func _ending() -> void:
	var first: String = _rec.file.path
	_game.flow.show_title()
	_rec.finish_writing()
	var last: Dictionary = _read(first)[-1]
	_t.check("leaving for the title ends the file as abandoned", last["k"] == "end" and last["outcome"] == "abandoned" and last["sandbox"] == true and last["dropped"] == 0.0, str(last))
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var second: String = _rec.file.path
	_t.check("the next run has a file of its own", second != first, second.get_file())
	_game.run.run_time = 0.0
	_game.events.run_started.emit("pilot")
	_rec.finish_writing()
	_t.check("a run begun over an open one ends it as abandoned", _read(second)[-1]["k"] == "end" and _read(second)[-1]["outcome"] == "abandoned", str(_read(second)[-1]))
	_game.events.stage_entered.emit(1, false)
	var third: String = _rec.file.path
	_game.events.run_ended.emit(false)
	_game.events.part_gained.emit("late", "test")
	_rec.finish_writing()
	_t.check("a lost run ends once, and nothing follows it", _read(third)[-1]["outcome"] == "lost" and _rec.file.path == third)
	# As Continue does it: the saved numbers arrive only after the run is announced.
	_game.events.run_started.emit("pilot")
	_game.run.run_id = "resumed-1"
	_game.run.run_time = 90.0
	_game.events.stage_entered.emit(1, false)
	_rec.finish_writing()
	var resumed: Dictionary = _read(_rec.file.path)[0]
	_t.check("a resumed run opens a clean file under its own id", resumed["run_id"] == "resumed-1" and resumed["resumed"] == true and _rec.file.path != third, str(resumed))
	var open_file: String = _rec.file.path
	_game.remove_child(_rec)
	_rec.free()
	_t.check("closing the game writes the end", _read(open_file)[-1]["k"] == "end", str(_read(open_file)[-1]))


func _frame_maths() -> void:
	var frames := Frames.new()
	for i in 100:
		frames.add(5.0, false, 0.0, 0)
	_t.check("too few frames give no numbers", frames.summary() == {"all": null, "fight": null})
	frames.reset()
	# 1000 frames, the slowest ten at 40 to 49 ms: their mean is 44.5 ms.
	for i in 990:
		frames.add(8.0, i < 200, 1.0, 9)
	for i in 10:
		frames.add(40.0 + i, true, 2.0 + i, 12)
	var out := frames.summary()
	_t.check("the median, 99th and worst frame are right", absf(out["all"]["p50_ms"] - 8.0) <= 0.1 and absf(out["all"]["p99_ms"] - 8.0) <= 0.1 and out["all"]["worst_ms"] == 49.0 and out["all"]["n"] == 1000, str(out["all"]))
	_t.near("the 1 % low is the mean of the slowest hundredth", out["all"]["low1_fps"], 1000.0 / 44.5, 0.1)
	_t.check("fight frames are counted apart", out["fight"]["n"] == 210 and absf(out["fight"]["p99_ms"] - 47.0) <= 0.1, str(out["fight"]))
	var spikes := frames.spikes()
	_t.check("the five worst fight frames are kept, worst first", spikes.map(func(row): return row["ms"]) == [49.0, 48.0, 47.0, 46.0, 45.0] and spikes[0]["s"] == 11.0 and spikes[0]["alive"] == 12, str(spikes))
	frames.add(900.0, true, 0.0, 0)
	_t.check("a frame past the scale keeps its true length", frames.summary()["all"]["worst_ms"] == 900.0)


func _file_caps() -> void:
	var dir := _dir + "-caps"
	DirAccess.make_dir_recursive_absolute(dir)
	var others := ["run.json", "runs.ndjson", "run-notes.jsonl", "run-20200101T000000-a.jsonl.bak"]
	for name in others:
		FileAccess.open(dir.path_join(name), FileAccess.WRITE).store_string("keep")
	for i in 45:
		FileAccess.open(dir.path_join("run-20200101T0000%02d-a.jsonl" % i), FileAccess.WRITE).store_string("{}")
	var file := RunFile.new(dir, "20300101T000000", "b/../c")
	var rows := [{"k": "run"}]
	for i in 12000:
		rows.append({"k": "hit", "src": "x".repeat(100)})
	rows.append({"k": "end", "dropped": 0})
	file.write(rows)
	var size := FileAccess.get_file_as_bytes(file.path).size()
	var last: Dictionary = _read(file.path)[-1]
	_t.check("a file stops at its cap and still ends, saying how many rows it lost", size <= RunFile.MAX_BYTES and size > RunFile.MAX_BYTES - 2000
		and last["k"] == "end" and last["dropped"] == 12002 - _read(file.path).size(), "%d bytes, %s" % [size, last])
	var left := DirAccess.get_files_at(dir)
	var logs := Array(left).filter(func(name): return name.ends_with(".jsonl") and name != "run-notes.jsonl")
	_t.check("the 40 newest files stay", logs.size() == RunFile.KEEP and file.path.get_file() in logs and not "run-20200101T000005-a.jsonl" in logs and "run-20200101T000006-a.jsonl" in logs, "%d files" % logs.size())
	_t.check("no other file is touched", others.all(func(name): return name in left), str(others))
	_empty(dir)


func _sweep() -> void:
	_empty(_dir)


static func _empty(dir: String) -> void:
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
