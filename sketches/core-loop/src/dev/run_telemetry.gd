extends Node
# Writes one JSON-lines file per run to user://telemetry/, for tuning. Off unless a source run
# has --telemetry, --dev or --sandbox; release builds do not carry this file.
# Rows wait in memory and go to a worker thread when a stage attempt starts or ends.

const AppShell := preload("res://src/core/app_shell.gd")
const Frames := preload("res://src/dev/run_telemetry_frames.gd")
const RunFile := preload("res://src/dev/run_telemetry_file.gd")

const VERSION := 1
const DIR := "user://telemetry"
const DIR_FLAG := "--telemetry-dir="
const BUILD_FLAG := "--telemetry-build="
const FIGHT_ALIVE := 8
const FIGHT_S := 2.0
const LAST_HITS := 5

enum { IDLE, ARMED, OPEN }

var game
var run
var dir := DIR
var file: RunFile = null
var frames := Frames.new()

var _state := IDLE
var _rows: Array = []
var _batches: Array = []
var _task := -1
var _t := 0.0

var _attempts := {}
var _attempts_run := ""
var _attempt := 0
var _attempt_open := false
var _arena := false
var _stage := 0
var _world := 0
var _stage_s := 0.0
var _engage_s: Variant = null
var _break_s: Variant = null
var _uses := {}
var _slid := {}
var _dealt_base := {}
var _last: Array = []
var _offers := {}

var _last_usec := -1
var _alive := 0
var _dealt_total := 0.0
var _fight_until := -1.0
var _sandbox_seen := 0


func setup(game_ref) -> void:
	name = "RunTelemetry"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	game = game_ref
	run = game.run
	dir = AppShell.flag_value(DIR_FLAG, DIR)
	set_process(not AppShell.headless())
	var events = game.events
	events.run_started.connect(_on_run_started)
	events.stage_entered.connect(func(_index: int, _retry: bool): _begin_attempt(false))
	events.stage_content_cleared.connect(func(reason: String):
		if reason == "arena" or reason == "arena_retry":
			_begin_attempt(true))
	events.warden_engaged.connect(func(_index: int): _engage_s = _now_s())
	events.beacon_unsealed.connect(func(_index: int): _break_s = _now_s())
	events.stage_cleared.connect(func(_index: int):
		if not _arena:
			_on_cleared())
	events.boss_defeated.connect(func():
		if _arena:
			_on_cleared())
	events.player_blow.connect(_on_blow)
	events.blow_glanced.connect(func(_from: Vector3): _count(_slid, "glance"))
	events.player_died.connect(_on_died)
	events.enemy_struck.connect(func(_enemy: Node3D, _kind: String, _force: float): _mark_fight())
	events.reward_offered.connect(_on_offered)
	events.reward_chosen.connect(func(id: String): _on_picked("gate", id))
	events.tree_offered.connect(func(_class_id: String, _depth: int, choices: Array): _offer("tree", choices))
	events.tree_picked.connect(func(_class_id: String, id: String, _depth: int): _on_picked("tree", id))
	events.part_gained.connect(func(id: String, source: String): _row("item", {"id": id, "source": source}))
	events.flow_changed.connect(func(state: String):
		if state == "title":
			_close_run("abandoned"))
	events.run_ended.connect(func(won: bool): _close_run("won" if won else "lost"))
	_connect_uses(events)


func _connect_uses(events) -> void:
	events.jumped.connect(func(_air: bool): _count(_uses, "jump"))
	events.boosted.connect(func(_dir: Vector3): _count(_uses, "boost"))
	events.dashed.connect(func(_dir: Vector3): _count(_uses, "dash"))
	events.slammed.connect(func(_at: Vector3, _strength: float, _flatness: float): _count(_uses, "slam"))
	events.grapple_fired.connect(func(_anchor: Vector3): _count(_uses, "grapple"))
	# A hook that bites a machine is told as a grapple first, then as a bite: it is one use.
	events.harpoon_bit.connect(func(_enemy: Node3D, _at: Vector3):
		_count(_uses, "grapple", -1)
		_count(_uses, "harpoon"))
	events.slot_cast.connect(func(_slot: String, id: String, _at: Vector3): _count(_uses, id))
	events.active_fired.connect(func(id: String, _at: Vector3, _n: int): _count(_uses, id))
	events.ultimate_started.connect(func(id: String, _path: String, _from: Vector3, _to: Vector3, _s: float): _count(_uses, id))


func _count(into: Dictionary, id: String, by := 1) -> void:
	if not _attempt_open:
		return
	var n := int(into.get(id, 0)) + by
	if n > 0:
		into[id] = n
	else:
		into.erase(id)


func _now_s() -> float:
	return snappedf(run.stage_time, 0.01)


func _hp() -> float:
	return snappedf(clampf(run.hp / maxf(run.max_hp, 0.001), 0.0, 1.0), 0.001)


# A resumed run is announced before its saved numbers are in, so its first line waits for the first row.
func _on_run_started(_class_id: String) -> void:
	_close_run("abandoned")
	_state = ARMED
	_stage = 0
	_world = 0
	_t = 0.0
	_offers.clear()


func _open_run() -> void:
	_state = OPEN
	var id := String(run.run_id)
	if id != _attempts_run:
		_attempts.clear()
		_attempts_run = id
	var utc := Time.get_datetime_string_from_system(true)
	file = RunFile.new(dir, _free_stamp(utc, id), id)
	_rows = [{"k": "run", "v": VERSION, "run_id": id, "utc": utc + "Z", "build": AppShell.flag_value(BUILD_FLAG, "dev"),
		"pilot": String(run.class_id()), "table": _table(), "seed": run.run_seed, "mode": _mode(), "dev": bool(game.dev),
		"sandbox": _marked(), "headless": AppShell.headless(), "hz": Engine.physics_ticks_per_second,
		"resumed": run.run_time > 0.0}]
	_t = run.run_time


# Continue pressed within a second of leaving would name the same file again.
func _free_stamp(utc: String, id: String) -> String:
	var at := Time.get_unix_time_from_datetime_string(utc)
	while true:
		var stamp := Time.get_datetime_string_from_unix_time(at).replace("-", "").replace(":", "")
		var path := RunFile.new(dir, stamp, id).path
		if not FileAccess.file_exists(path) and (file == null or file.path != path):
			return stamp
		at += 1
	return ""


func _table() -> String:
	var tables: Dictionary = game.get_script().get_script_constant_map().get("TABLES", {})
	for id in tables:
		if tables[id] == game.ctx.stages:
			return String(id)
	return "other"


# A game under test counts as bot-driven too; only a whole-run bot fixes the run's seed.
func _mode() -> String:
	if AppShell.has_flag("--self-play") or run.run_seed_override != null:
		return "bot"
	if game.test_mode:
		return "test"
	return "bot" if run.bot_driven else "play"


func _row(kind: String, fields := {}) -> void:
	if _state == IDLE:
		return
	if _state == ARMED:
		_open_run()
	_t = run.run_time
	if _stage == 0:
		_locate()
	_push(kind, fields)


func _push(kind: String, fields: Dictionary) -> void:
	var row := {"k": kind, "t": snappedf(_t, 0.01), "stage": _stage, "world": _world}
	if _arena:
		row["arena"] = true
	row.merge(fields, true)
	_rows.append(row)


func _locate() -> void:
	_stage = run.stage
	_world = int(game.ctx.stages.world_of(_stage))


func _begin_attempt(arena: bool) -> void:
	if _state == IDLE:
		return
	_end_attempt("left")
	_arena = arena
	_locate()
	var key := "%d%s" % [_stage, "a" if arena else ""]
	if String(run.run_id) != _attempts_run:
		_attempts.clear()
		_attempts_run = String(run.run_id)
	_attempts[key] = int(_attempts.get(key, 0)) + 1
	_attempt = _attempts[key]
	_attempt_open = true
	_stage_s = 0.0
	_engage_s = null
	_break_s = null
	_uses.clear()
	_slid.clear()
	_last.clear()
	_dealt_base = (_ledger().get("by_source", {}) as Dictionary).duplicate()
	_dealt_total = float(_ledger().get("total", 0.0))
	_fight_until = -1.0
	_last_usec = -1
	frames.reset()
	_row("enter", {"map": String(game.flow.stage_def().get("map", "")), "attempt": _attempt, "arena": arena})
	flush()


func _end_attempt(outcome: String) -> void:
	if not _attempt_open:
		return
	_take_sandbox_rows()
	_close_gate(outcome)
	_attempt_open = false
	var headless := AppShell.headless()
	_push("stage", {"arena": _arena, "attempt": _attempt, "outcome": outcome, "s": snappedf(_stage_s, 0.01),
		"uses": _uses.duplicate(), "slid": _slid.duplicate(), "dealt": _dealt(),
		"frames": {"all": null, "fight": null} if headless else frames.summary(),
		"spikes": [] if headless else frames.spikes()})
	flush()


func _on_cleared() -> void:
	if not _attempt_open:
		return
	_stage_s = run.stage_time
	_row("clear", {"arena": _arena, "s": _now_s(), "engage_s": _engage_s, "break_s": _break_s, "hp": _hp()})
	_end_attempt("cleared")


func _on_died() -> void:
	if not _attempt_open:
		return
	_stage_s = run.stage_time
	var blow: Dictionary = _last.back() if not _last.is_empty() else {"src": "", "atk": "", "by": ""}
	_row("death", {"arena": _arena, "s": _now_s(), "src": blow["src"], "atk": blow["atk"], "by": blow["by"],
		"last": _last.map(func(hit): return {"t": hit["t"], "src": hit["src"], "atk": hit["atk"], "lost": hit["lost"]})})
	_end_attempt("died")


# A new run is announced after the old one's numbers are wiped, so the last ones seen stand.
func _close_run(outcome: String) -> void:
	if _state != OPEN:
		_state = IDLE
		return
	_end_attempt("left")
	_t = maxf(_t, run.run_time)
	_push("end", {"outcome": outcome, "s": snappedf(_t, 0.01), "sandbox": _marked(), "dropped": 0})
	flush()
	_state = IDLE
	_arena = false


# A run that was changed under --dev and goes on without it has the mark only in its save.
func _marked() -> bool:
	return run.get_meta("sandbox", false) or run.extra.get("sandbox") == true


func _ledger() -> Dictionary:
	return run.get_meta("delivered_damage", {})


func _dealt() -> Dictionary:
	var out := {}
	var now: Dictionary = _ledger().get("by_source", {})
	for source in now:
		var amount := snappedf(float(now[source]) - float(_dealt_base.get(source, 0.0)), 0.1)
		if amount > 0.0:
			out[source] = amount
	return out


func _on_blow(blow: Dictionary) -> void:
	_mark_fight()
	var source := String(blow["source"])
	var lost := float(blow["hull"]) + float(blow["armoured"])
	if lost <= 0.0:
		_count(_slid, source)
		return
	var hit := {"src": source, "atk": String(blow["attack"]), "by": _kind_of(blow["by"]),
		"amount": snappedf(blow["amount"], 0.1), "lost": snappedf(lost, 0.1), "hp": _hp(),
		"v": snappedf(game.player.planar_velocity().length(), 0.1), "marked": bool(blow["marked"]), "arena": _arena}
	_row("hit", hit)
	_last.append({"t": snappedf(run.run_time, 0.01), "src": source, "atk": hit["atk"], "by": hit["by"], "lost": hit["lost"]})
	if _last.size() > LAST_HITS:
		_last.pop_front()


static func _kind_of(body) -> String:
	if not is_instance_valid(body):
		return ""
	var kind = body.get("kind")
	return String(kind) if kind is String or kind is StringName else ""


func _on_offered(offers: Array) -> void:
	_offer("gate", offers.map(func(offer): return String(offer["part_id"])))


# A gate that grows a card, or turns some over, is still the same gate: only its new cards are written.
func _offer(from: String, ids: Array) -> void:
	if _state == IDLE:
		return
	var open: Dictionary = _offers.get(from, {})
	var fresh := ids.filter(func(id): return not id in open.get("seen", []))
	if open.is_empty():
		open = {"seen": [], "at": run.run_time}
		_offers[from] = open
	elif fresh.is_empty():
		open["ids"] = ids.duplicate()
		return
	open["ids"] = ids.duplicate()
	open["seen"].append_array(fresh)
	_row("offer", {"ids": fresh, "from": from})


func _on_picked(from: String, id: String) -> void:
	var open: Dictionary = _offers.get(from, {})
	_offers.erase(from)
	_row("pick", {"id": id, "over": open.get("ids", []).filter(func(other): return other != id),
		"wait_s": snappedf(run.run_time - float(open.get("at", run.run_time)), 0.01), "from": from})


# A tree choice stays open from park to park, so only the gate can be passed by.
func _close_gate(outcome: String) -> void:
	var open: Dictionary = _offers.get("gate", {})
	_offers.erase("gate")
	if not open.is_empty():
		_push("skip", {"ids": open["ids"], "from": "gate", "why": outcome})


func _take_sandbox_rows() -> void:
	if not run.has_meta("sandbox_log"):
		return
	var entries: Array = run.get_meta("sandbox_log")
	if entries.size() < _sandbox_seen:
		_sandbox_seen = 0
	while _sandbox_seen < entries.size():
		var entry: Dictionary = entries[_sandbox_seen]
		_sandbox_seen += 1
		_push("sandbox", {"t": snappedf(float(entry.get("t", _t)), 0.01), "what": String(entry.get("what", "")), "args": str(entry.get("args", ""))})


func _mark_fight() -> void:
	_fight_until = run.stage_time + FIGHT_S


func _physics_process(_delta: float) -> void:
	if _task != -1 or not _batches.is_empty():
		_pump()
	if not _attempt_open:
		return
	_t = run.run_time
	_stage_s = run.stage_time
	var dealt := float(_ledger().get("total", 0.0))
	if dealt != _dealt_total:
		_dealt_total = dealt
		_mark_fight()
	var combat = game.combat
	_alive = combat.spatial_hash.size() if combat != null else 0
	_take_sandbox_rows()


func _process(_delta: float) -> void:
	if not _attempt_open:
		return
	var now := Time.get_ticks_usec()
	if _last_usec >= 0:
		frames.add((now - _last_usec) / 1000.0, _alive >= FIGHT_ALIVE or run.stage_time < _fight_until, run.stage_time, _alive)
	_last_usec = now


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_last_usec = -1


func flush() -> void:
	if _state == OPEN:
		_take_sandbox_rows()
	if _rows.is_empty():
		return
	_batches.append([file, _rows])
	_rows = []
	_pump()


# One task at a time: rows that come while one is writing wait for the next.
func _pump() -> void:
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if not _batches.is_empty():
		_task = WorkerThreadPool.add_task(_write.bind(_batches), false, "run telemetry")
		_batches = []


static func _write(batches: Array) -> void:
	for batch in batches:
		batch[0].write(batch[1])


func finish_writing() -> void:
	while _task != -1 or not _batches.is_empty():
		if _task != -1:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		_pump()


func _exit_tree() -> void:
	_close_run("abandoned")
	finish_writing()
