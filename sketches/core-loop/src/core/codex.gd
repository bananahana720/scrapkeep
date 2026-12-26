extends Node

const SafeStore := preload("res://src/core/safe_store.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const Parts := preload("res://src/build/parts.gd")


const CATEGORIES := ["build", "world", "enemy", "npc", "coop"]
const STATE_FILE := "codex.json"
const LOG_FILE := "codex-log.ndjson"
const STATUSES := ["none", "unencountered", "new", "available"]
const SCHEMA := 1
const STATE_SHAPE := {"discovered": SafeStore.STRINGS, "found": SafeStore.STRINGS, "found_categories": SafeStore.STRING_MAP}

signal lore_found(id: String)

var events
var run
var flow
var storage_dir := "user://"
var last_error := ""
var log_error := ""
var _save_blocked := false

var _entries := {}
var _order: Array[String] = []
var _discovered := {}
var _found: Array[String] = []
var _found_category := {}
var _run_seen := {}
var _run_found := {}
var _attempt_seen: Array[String] = []
var _attempt_found: Array[String] = []
var _stage_seen_before_arena: Array[String] = []
var _stage_found_before_arena: Array[String] = []
var _warned := {}
var _zone := ""
var _guard_open := false
var _visibility_fn := Callable()
var _margin_fn := Callable()
var _pending_save := false
var _pending_logs: Array = []
var _pending_idle := 0.0
var _save_wait := 0.0


func setup(events_ref, run_ref, flow_ref, dir: String) -> void:
	name = "Codex"
	events = events_ref
	run = run_ref
	flow = flow_ref
	storage_dir = dir
	_load()
	events.run_started.connect(_on_run_started)
	events.stage_entered.connect(_on_stage_entered)
	events.stage_content_cleared.connect(_on_stage_content_cleared)
	if events.has_signal("stage_cleared"):
		events.stage_cleared.connect(func(_stage: int): flush_pending_io())
	if events.has_signal("run_ended"):
		events.run_ended.connect(func(_won: bool): flush_pending_io())
	_connect_lore()


func declare(entry: Dictionary) -> void:
	var id := String(entry.get("id", ""))
	if id == "":
		return
	var category := String(entry.get("category", ""))
	if not category in CATEGORIES:
		_warn_once("category:" + id, "codex: %s declares unknown category \"%s\"; not registered" % [id, category])
		return
	if not _entries.has(id):
		_order.append(id)
	_entries[id] = {
		"id": id,
		"category": category,
		"name": String(entry.get("name", id.replace("_", " ").capitalize())),
		"hint": String(entry.get("hint", "")),
		"clue": String(entry.get("clue", "")),
		"text": String(entry.get("text", "")),
		"unlisted": bool(entry.get("unlisted", false)),
		# About something no run can meet: listed, and counted, only once it is known.
		"unmet": bool(entry.get("unmet", false)),
	}


func declare_story_entries(entries_list: Array) -> void:
	for entry in entries_list:
		if entry is Dictionary:
			declare(entry)


func set_story_hooks(visibility_fn: Callable, margin_fn: Callable) -> void:
	_visibility_fn = visibility_fn
	_margin_fn = margin_fn


func known(id: String) -> bool:
	return _discovered.has(id)


func discovered() -> Array:
	return _discovered.keys()


func found() -> Array:
	return _found.duplicate()


func found_category(text: String) -> String:
	return _found_category.get(text, "world")


func discovered_this_run() -> Array:
	return _run_seen.keys()


func run_marks() -> Dictionary:
	return {"seen": _run_seen.keys(), "found": _run_found.keys()}


# Prior stages already paid for these. Leave this attempt's lists empty for Retry.
func resume_marks(marks: Dictionary) -> void:
	for id in marks.seen:
		_run_seen[id] = true
	for text in marks.found:
		_run_found[text] = true


func name_of(id: String) -> String:
	if _entries.has(id):
		return _entries[id]["name"]
	return id.replace("_", " ").capitalize()


func category_of(id: String) -> String:
	if _entries.has(id):
		return _entries[id].category
	return "world" if id.begins_with("lore.") else "build"


func entry_info(id: String) -> Dictionary:
	return (_entries[id] as Dictionary).duplicate() if _entries.has(id) else {}


func entries(category := "", profile = null) -> Array:
	var list: Array = []
	var known_cb := Callable(self, "known")
	for id in _order:
		var entry: Dictionary = _entries[id]
		if category != "" and entry["category"] != category:
			continue
		if (entry["unlisted"] or entry["unmet"]) and not known(id):
			continue
		if _visibility_fn.is_valid() and not bool(_visibility_fn.call(id, known_cb)):
			continue
		var shown := entry.duplicate()
		shown["known"] = known(id)
		shown["status"] = status(id, profile)
		list.append(shown)
	return list


func entry_detail(id: String, _profile = null) -> String:
	if not _entries.has(id):
		return ""
	var entry: Dictionary = _entries[id]
	if known(id):
		var text := String(entry.get("text", ""))
		if _margin_fn.is_valid():
			var margin := String(_margin_fn.call(id, Callable(self, "known")))
			if margin != "":
				text = (text + margin) if (margin.begins_with("\n") or text == "") else ("%s\n%s" % [text, margin])
		return text
	var hint := String(entry.get("hint", ""))
	var clue := String(entry.get("clue", ""))
	if clue != "":
		return ("%s %s" % [hint, clue]).strip_edges() if hint != "" else clue
	return hint


func status(id: String, profile = null) -> String:
	if not _entries.has(id):
		return "none"
	if not known(id):
		return "unencountered"
	var reader = profile if profile != null else _profile()
	return "available" if reader != null and reader.is_seen(id) else "new"


func open_entry(id: String, profile = null) -> bool:
	if not _entries.has(id) or not known(id):
		return false
	var reader = profile if profile != null else _profile()
	if reader == null or not reader.mark_seen(id):
		return false
	if reader.can_save and not reader.save():
		last_error = "logbook marker not saved: %s" % reader.last_error
	return true


func _profile():
	if flow != null and flow.get("ctx") != null:
		return flow.ctx.profile
	return null


func completion(category: String) -> float:
	var listed := entries(category)
	if listed.is_empty():
		return 0.0
	var got := 0
	for entry in listed:
		if entry["known"]:
			got += 1
	return float(got) / float(listed.size())


func mark_discovered(id: String, at := Vector3.ZERO, participants: Array = ["player"]) -> bool:
	var first_this_run := not _run_seen.has(id)
	var first_time := mark_known(id, participants)
	if not _entries.has(id):
		_warn_once("undeclared:" + id, "codex: %s was discovered but never declared" % id)
	if first_this_run:
		events.synergy_discovered.emit(id, category_of(id), first_time)
		if flow != null and flow.has_method("discovery_burst"):
			flow.discovery_burst(at)
	return first_time


func mark_known(id: String, participants: Array = ["player"]) -> bool:
	var first_time := not _discovered.has(id)
	if first_time:
		_discovered[id] = true
		_save()
	if not _run_seen.has(id):
		_run_seen[id] = true
		_attempt_seen.append(id)
		_log({"kind": "discovered", "category": category_of(id), "id": id, "participants": participants})
	return first_time


func file_note(id: String) -> bool:
	if not mark_known(id):
		return false
	lore_found.emit(id)
	return true


func mark_found(text: String, category := "world", participants: Array = ["player"]) -> bool:
	var first_time := not text in _found
	if first_time:
		_found.append(text)
		_found_category[text] = category
		_save()
	if _run_found.has(text):
		return first_time
	_run_found[text] = true
	_attempt_found.append(text)
	_log({"kind": "found", "category": category, "text": text, "participants": participants})
	events.interaction_found.emit(text)
	return first_time


func _on_run_started(_class_id: String) -> void:
	flush_pending_io()
	_run_seen = {}
	_run_found = {}
	_attempt_seen = []
	_attempt_found = []
	_stage_seen_before_arena = []
	_stage_found_before_arena = []


func _on_stage_entered(stage: int, retry: bool) -> void:
	var profile = _profile()
	if run != null and profile != null:
		run.reconcile_tallies(profile.run_tallies(run.run_id))
	_enter_zone(stage)
	if retry:
		_rewind(_attempt_seen + _stage_seen_before_arena, _attempt_found + _stage_found_before_arena)
	_attempt_seen = []
	_attempt_found = []
	_stage_seen_before_arena = []
	_stage_found_before_arena = []


func _on_stage_content_cleared(reason: String) -> void:
	flush_pending_io()
	if reason == "arena":
		_stage_seen_before_arena.append_array(_attempt_seen)
		_stage_found_before_arena.append_array(_attempt_found)
	elif reason == "arena_retry":
		_rewind(_attempt_seen, _attempt_found)
	else:
		return
	_attempt_seen = []
	_attempt_found = []


func _rewind(seen: Array, found: Array) -> void:
	for id in seen:
		_run_seen.erase(id)
	for text in found:
		_run_found.erase(text)


func _connect_lore() -> void:
	events.activity_done.connect(func(_id: String, _at: Vector3): _lore_moment())
	events.world_fact.connect(func(kind: String, _at: Vector3):
		if kind == "wall_crumbled":
			_lore_moment())
	events.rescue_completed.connect(func(_quest: String): _lore_moment())
	events.part_gained.connect(func(part_id: String, _source: String):
		var def: Resource = Parts.def(part_id)
		if def != null and def.rarity == "relic":
			_lore_moment())
	events.posture_changed.connect(_on_lore_posture)
	events.beacon_unsealed.connect(func(_stage: int): _lore_moment())
	events.stage_cleared.connect(func(_stage: int): _lore_moment())


func _on_lore_posture(_enemy, _posture: float, staggered: bool) -> void:
	if staggered and not _guard_open:
		_lore_moment()
	_guard_open = staggered


func _stage_table():
	if flow != null and flow.get("ctx") != null:
		return flow.ctx.stages
	return null


func _enter_zone(stage: int) -> void:
	var table = _stage_table()
	if table == null:
		return
	_zone = "%d-%d" % [table.world_of(stage), table.local(stage)]
	_guard_open = false
	for row in LoreRows.ROWS:
		if row["kind"] == "exchange" and row["zone"] == _zone:
			_mark_lore(row["id"], false)


func _lore_moment() -> void:
	var plates := _stage_table() == ParkDefs
	var earlier := ""
	for row in LoreRows.ROWS:
		if row.kind != "field_note" or _discovered.has(row.id) or (plates and row.has("fragment")):
			continue
		if row.zone == _zone:
			_mark_lore(row.id)
			return
		if earlier == "" and row.zone < _zone:
			earlier = row.id
	if earlier != "":
		_mark_lore(earlier)


func _mark_lore(id: String, is_note := true) -> void:
	if _discovered.has(id):
		return
	_discovered[id] = true
	_save()
	if is_note:
		lore_found.emit(id)


func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(message)


func _log(fields: Dictionary) -> void:
	var line := fields.duplicate()
	line["run_id"] = run.run_id if run != null else ""
	line["stage"] = run.stage if run != null else 0
	line["stage_ticks"] = int(round(run.stage_time * Engine.physics_ticks_per_second)) if run != null else 0
	line["parts"] = run.parts.duplicate() if run != null else []
	line["heft"] = run.heft() if run != null else 1.0
	append_line(storage_dir.path_join(LOG_FILE), JSON.stringify(line))


func settle_run_log(outcome: String, totals: Dictionary) -> void:
	flush_pending_io()
	if run == null:
		return
	var profile = _profile()
	if profile == null:
		return
	var changed: bool = profile.record_run_tallies(run.run_id, totals)
	var settled := false
	if outcome in ["won", "died", "lost"] and (outcome != "died" or run.over):
		settled = profile.settle_run_tallies(run.run_id)
	if profile.can_save and (changed or settled or not profile.last_error.is_empty()) and not profile.save():
		last_error = "run tallies not saved: %s" % profile.last_error


func _process(delta: float) -> void:
	if not _pending_save and _pending_logs.is_empty():
		return
	var in_play: bool = flow != null and flow.has_method("in_play") and flow.in_play()
	if in_play and _horde_active():
		_pending_idle = 0.0
		return
	_pending_idle += maxf(0.0, delta)
	if not _pending_logs.is_empty() and (not in_play or _pending_idle >= 2.0):
		_flush_logs()
	if _pending_save and _pending_idle >= (maxf(2.0, _save_wait) if in_play else _save_wait):
		_pending_idle = 0.0
		_write_save_now()


func _exit_tree() -> void:
	flush_pending_io()


func _horde_active() -> bool:
	if flow == null:
		return false
	var flow_ctx = flow.get("ctx")
	var root_node = flow_ctx.get("root") if flow_ctx != null else flow.get("root")
	return root_node != null and is_instance_valid(root_node) and bool(root_node.get_meta("horde_active", false))


func _should_defer_io() -> bool:
	return Engine.is_in_physics_frame() and flow != null and flow.has_method("in_play") and flow.in_play() and _horde_active()


func flush_pending_io() -> void:
	_pending_idle = 0.0
	if _pending_save:
		_write_save_now()
	if not _pending_logs.is_empty():
		_flush_logs()


func _flush_logs() -> void:
	var queued := _pending_logs
	_pending_logs = []
	for row in queued:
		_append_line_now(String(row[0]), String(row[1]))


func append_line(path: String, text: String) -> bool:
	if _should_defer_io():
		_pending_idle = 0.0
	elif _pending_logs.is_empty():
		return _append_line_now(path, text)
	# New discoveries must not overtake entries waiting for a quiet frame.
	_pending_logs.append([path, text])
	return true


func _append_line_now(path: String, text: String) -> bool:
	var err := SafeStore.append_line(path, text)
	if err != OK:
		log_error = "cannot write %s: %s" % [path, error_string(err)]
		return false
	return true


func _read_disk(path: String) -> Dictionary:
	var read := SafeStore.read_json(path)
	var state: String = read["state"]
	if state == "missing" or state == "io_error":
		return read
	if state != "ok":
		return {"state": "unreadable"}
	var parsed: Dictionary = read["doc"]
	if parsed.has("schema"):
		var s = parsed["schema"]
		if not SafeStore.is_count(s):
			return {"state": "unreadable"}
		if int(s) > SCHEMA:
			return {"state": "newer", "version": int(s)}
	return read if SafeStore.shape_ok(parsed, STATE_SHAPE) else {"state": "unreadable"}


func _block_save(reason: String) -> void:
	_save_blocked = true
	_pending_save = false
	_save_wait = 0.0
	last_error = reason


func _merge_doc(doc: Dictionary, disc: Dictionary, fnd: Array[String], cats: Dictionary) -> void:
	for id in doc.get("discovered", []):
		disc[String(id)] = true
	for text in doc.get("found", []):
		if not String(text) in fnd:
			fnd.append(String(text))
	for key in doc.get("found_categories", {}):
		if not cats.has(String(key)):
			cats[String(key)] = String(doc["found_categories"][key])


func _load() -> void:
	var path := storage_dir.path_join(STATE_FILE)
	var read := _read_disk(path)
	var state: String = read["state"]
	if state == "missing":
		return
	if state == "newer":
		_block_save("not saving: %s is schema %d, written by a newer build; this build reads up to %d" % [path, int(read["version"]), SCHEMA])
		return
	if state == "io_error":
		_block_save("codex file unreadable (%s); not saving this session" % error_string(int(read["error"])))
		return
	if state != "ok":
		var copy := _read_disk(path + SafeStore.COPY_SUFFIX)
		if copy["state"] == "ok":
			var err := SafeStore.put_back(path, copy["bytes"])
			if err != OK:
				_merge_doc(copy["doc"], _discovered, _found, _found_category)
				_block_save("codex file unreadable and its copy could not be put back (%s); not saving this session" % error_string(err))
				return
			read = copy
			state = "ok"
	if state != "ok":
		var kept := SafeStore.quarantine(path)
		if kept.is_empty():
			_block_save("codex file unreadable and could not be moved aside; not saving this session")
			return
		last_error = "codex file unreadable; kept as %s; starting empty" % kept
	else:
		last_error = ""
	_save_blocked = false
	_pending_save = false
	_save_wait = 0.0
	_discovered = {}
	_found = []
	_found_category = {}
	if state == "ok":
		_merge_doc(read["doc"], _discovered, _found, _found_category)


func _save() -> void:
	if _save_blocked:
		return
	if _should_defer_io():
		_pending_save = true
		_pending_idle = 0.0
		return
	_write_save_now()


func _write_save_now() -> void:
	if _save_blocked:
		_pending_save = false
		_save_wait = 0.0
		return
	var path := storage_dir.path_join(STATE_FILE)
	var read := _read_disk(path)
	var state: String = read["state"]
	if state == "newer" or state == "unreadable":
		var why := "was replaced by a newer build since it was loaded" if state == "newer" else "changed since it was loaded and cannot be read"
		_block_save("not saving: %s %s" % [path, why])
		return
	var err: int = int(read["error"]) if state == "io_error" else int(OK)
	var disc := _discovered.duplicate()
	var fnd: Array[String] = _found.duplicate()
	var cats := _found_category.duplicate()
	if err == OK:
		if state == "ok":
			_merge_doc(read["doc"], disc, fnd, cats)
		err = int(SafeStore.write_kept(path, JSON.stringify({"schema": SCHEMA, "discovered": disc.keys(), "found": fnd, "found_categories": cats}, "  ")))
	if err != OK:
		_pending_save = true
		_pending_idle = 0.0
		_save_wait = 2.0 if _save_wait <= 0.0 else minf(_save_wait * 2.0, 30.0)
		last_error = "cannot save %s: %s" % [path, error_string(err)]
		return
	_discovered = disc
	_found = fnd
	_found_category = cats
	_pending_save = false
	_save_wait = 0.0
	last_error = ""
