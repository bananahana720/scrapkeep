extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")

const SCHEMA := 1
const MIGRATIONS := {0: "_migrate_0"}
const MAX_SAFE_INT := SafeStore.MAX_SAFE_INT

const REFUSED_NEWER := "newer_schema"
const REFUSED_QUARANTINE := "quarantine_failed"
const REFUSED_CHANGED := "changed_on_disk"
const REFUSED_READ := "read_failed"
const REFUSED_BACKUP := "backup_failed"
const REFUSED_WRITE := "write_failed"
const REFUSED_ENDED := "run_ended"
const SAVE_BLOCKERS := [REFUSED_NEWER, REFUSED_QUARANTINE]
const SENTENCES := {
	REFUSED_NEWER: "This run was saved by a newer version of the game; update it to continue.",
	REFUSED_QUARANTINE: "The saved run is damaged and could not be set aside, so nothing will be saved until it is removed.",
	REFUSED_CHANGED: "The saved run was damaged, so it was set aside and cannot be continued.",
	REFUSED_READ: "Can't read the saved run right now. Try again.",
	REFUSED_ENDED: "Your last run is over; start a new one.",
}

var path := "user://run.json"
var last_error := ""
var refusal := ""
var _refusal_why := ""

var _doc := {}
var _generation := 0
var _slot := ""
var _ended_id := ""
var _legacy_bytes := PackedByteArray()
var _backup_path := ""
var _backup_bytes := PackedByteArray()
var _end_owed := false
var _clear_retry := ""


func _init(file_path := "user://run.json") -> void:
	path = file_path


func generation() -> int:
	return _generation


# Anonymous saves have no stable ID. Only the exact entrance we resumed can own a retry.
func legacy_snapshot() -> PackedByteArray:
	return _legacy_bytes.duplicate()


func owns_run(run_id: String, legacy := PackedByteArray()) -> bool:
	return _slot == "run" and _run_id(_doc) == run_id and (not run_id.is_empty() or _legacy_bytes == legacy)


func end_owed() -> bool:
	return _end_owed


# Only a final game outcome should be retried. A manual clear is a single attempt.
func end_run() -> bool:
	_clear_retry = ""
	var ended := clear()
	_end_owed = not ended and _slot == "run" and not _clear_retry.is_empty()
	return ended


func flush_end() -> bool:
	if _end_owed:
		end_run()
	return not _end_owed


func load() -> Dictionary:
	if not flush_end():
		refusal = REFUSED_ENDED
		return {}
	var set_aside := refusal == REFUSED_CHANGED
	var read := _read()
	var state: String = read["state"]
	if state == "unreadable":
		read = _from_copy(read)
		state = read["state"]
	last_error = ""
	refusal = ""
	if state == "io_error":
		refusal = REFUSED_READ
		_refusal_why = read["why"]
		last_error = read["why"]
		return {}
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	if state == "missing":
		_bind("empty", 0)
		if set_aside:
			refusal = REFUSED_CHANGED
			last_error = _refusal_why
		return {}
	if state == "newer":
		_bind("", 0)
		return _refuse(REFUSED_NEWER, read["why"])
	if state == "tombstone":
		_bind("tombstone", int(read["generation"]), {}, String(read.get("ended_id", "")))
		refusal = REFUSED_ENDED
		last_error = "the run in %s ended at generation %d" % [path, _generation]
		return {}
	if state != "ok":
		var bad := SafeStore.quarantine(path)
		if bad.is_empty():
			_bind("", 0)
			return _refuse(REFUSED_QUARANTINE, "%s and could not be moved aside" % read["why"])
		last_error = "%s; kept as %s" % [read["why"], bad]
		refusal = REFUSED_CHANGED
		_refusal_why = last_error
		_bind("empty", 0)
		return {}
	var disk_gen: int = read["generation"]
	var run: Dictionary = read["run"]
	var own_id := _run_id(_doc)
	if _slot == "run" and not _doc.is_empty() and disk_gen < _generation and not own_id.is_empty() and own_id == _run_id(run):
		run = _merge_fields(_doc, run)
	else:
		_generation = disk_gen
	if int(read["from_version"]) < SCHEMA:
		_backup_path = "%s.v%d" % [path, read["from_version"]]
		_backup_bytes = read["bytes"]
	var run_copy := run.duplicate(true)
	_bind("run", _generation, run_copy, "", read["bytes"])
	return run_copy.duplicate(true)


# The copy also remembers that a run has ended, so damage never brings one back.
func _from_copy(damaged: Dictionary) -> Dictionary:
	var copy: Dictionary = get_script().new(path + SafeStore.COPY_SUFFIX)._read()
	var state: String = copy["state"]
	if state != "ok" and state != "tombstone":
		return damaged
	var err := SafeStore.put_back(path, copy["bytes"])
	if err != OK:
		return {"state": "io_error", "error": int(err), "why": "%s and its copy could not be put back: %s" % [damaged["why"], error_string(err)]}
	return copy


func save(doc: Dictionary) -> String:
	return _write_slot(doc, false)


func replace(doc: Dictionary) -> String:
	return _write_slot(doc, true)


func _write_slot(doc: Dictionary, replacing: bool) -> String:
	if SAVE_BLOCKERS.has(refusal):
		last_error = "not saving: %s" % _refusal_why
		return refusal
	var next := doc.duplicate(true)
	var doc_id := _run_id(next)
	if (replacing and doc_id.is_empty()) or not SafeStore.all_finite(next) or not _valid_run(next):
		last_error = "not saving: invalid run document"
		return REFUSED_WRITE
	if not flush_end():
		return _clear_retry
	last_error = ""
	var read := _read()
	var state: String = read["state"]
	if state == "unreadable" and _slot == "run":
		read = _from_copy(read)
		state = read["state"]
	if state == "newer":
		_refuse(REFUSED_NEWER, read["why"])
		return REFUSED_NEWER
	if state == "io_error":
		last_error = "not saving: %s" % read["why"]
		return REFUSED_READ
	if state != "missing" and state != "ok" and state != "tombstone":
		last_error = "not saving: %s changed since it was loaded (%s)" % [path, read["why"]]
		return REFUSED_CHANGED
	var prev_path := path + ".prev"
	var prev_tmp := ""
	if replacing and state == "ok" and _run_id(read["run"]) == doc_id:
		if not _owns_disk_run(read):
			last_error = "not saving: another run now owns %s" % path
			return REFUSED_ENDED
		replacing = false
	if replacing:
		if (_slot == "run" and doc_id == _run_id(_doc)) \
				or (state == "tombstone" and doc_id == String(read.get("ended_id", ""))) \
				or (_slot == "tombstone" and doc_id == _ended_id):
			last_error = "not saving: the run in %s was already ended" % path
			return REFUSED_ENDED
	elif state == "missing":
		if _slot == "tombstone" or _slot == "run":
			last_error = "not saving: the run in %s was already ended" % path
			return REFUSED_ENDED
	elif state == "tombstone":
		last_error = "not saving: the run in %s was ended at generation %d; this store holds %d" % [path, int(read["generation"]), _generation]
		return REFUSED_ENDED
	else:
		if not _owns_disk_run(read) or doc_id != _run_id(_doc):
			last_error = "not saving: another run now owns %s" % path
			return REFUSED_ENDED
		next = _merge_fields(next, read["run"])
		if not _doc.is_empty():
			next = _merge_fields(next, _doc)
	if replacing or (state == "missing" and not doc_id.is_empty()):
		var held := _read_prev()
		if String(held["state"]) == "io_error":
			last_error = "not saving: %s" % held["why"]
			return REFUSED_READ
		if String(held["state"]) == "ok" and _run_id(held["run"]) == doc_id:
			last_error = "not saving: run %s is kept in %s.prev" % [doc_id, path]
			return REFUSED_ENDED
		if state == "ok":
			if String(held["state"]) == "newer":
				last_error = "kept the newer-schema %s.prev: %s" % [path, held["why"]]
				return REFUSED_BACKUP
			if DirAccess.dir_exists_absolute(prev_path):
				last_error = "could not keep the old run as %s.prev: path is a directory" % path
				return REFUSED_BACKUP
	var generation_now := maxi(_generation, int(read.get("generation", 0)))
	if not _can_increment(generation_now):
		return REFUSED_WRITE
	if not _keep_version_backup(read, not replacing):
		return REFUSED_BACKUP
	if replacing and state == "ok":
		prev_tmp = SafeStore.tmp_path(prev_path)
		var staged := SafeStore.stage_bytes(prev_path, read["bytes"])
		if staged != OK:
			last_error = "could not keep the old run as %s.prev: %s" % [path, error_string(staged)]
			return REFUSED_BACKUP
	var generation_after := generation_now + 1
	var encoded := JSON.stringify({"schema": SCHEMA, "generation": generation_after, "run": next}, "  ", true, true)
	var err := SafeStore.write_atomic(path, encoded)
	if err != OK:
		if not prev_tmp.is_empty() and FileAccess.file_exists(prev_tmp):
			DirAccess.remove_absolute(prev_tmp)
		last_error = "could not write %s: %s" % [path, error_string(err)]
		return REFUSED_WRITE
	if not prev_tmp.is_empty():
		if not _finish_prev_swap(prev_tmp, generation_after, next, encoded, "saved the new run"):
			return REFUSED_BACKUP
	else:
		_bind_live(generation_after, next, encoded)
		_drop_stale_prev(doc_id, read["bytes"] if (not replacing and state == "ok") else PackedByteArray())
	return ""


func restore_prev() -> bool:
	if not flush_end():
		return false
	last_error = ""
	var prev_path := path + ".prev"
	var back := _read_prev()
	if back["state"] != "ok":
		last_error = "no run to restore from %s.prev: %s" % [path, back.get("why", back["state"])]
		return false
	var current := _read()
	if current["state"] == "newer":
		last_error = "kept the newer-schema run: %s" % current["why"]
		return false
	if current["state"] == "io_error":
		last_error = "kept %s: %s" % [path, current["why"]]
		return false
	var back_id := _run_id(back["run"])
	if not back_id.is_empty():
		if current["state"] == "ok" and back_id == _run_id(current["run"]):
			last_error = "cannot restore %s.prev: run %s is already active in %s" % [path, back_id, path]
			return false
		if (current["state"] == "tombstone" and back_id == String(current.get("ended_id", ""))) \
				or (_slot == "tombstone" and back_id == _ended_id):
			last_error = "cannot restore %s.prev: run %s has already ended" % [path, back_id]
			return false
	var newest := maxi(_generation, maxi(int(back["generation"]), int(current.get("generation", 0))))
	if not _can_increment(newest):
		return false
	var bad := ""
	if current["state"] == "unreadable":
		bad = SafeStore.quarantine(path)
		if bad.is_empty():
			last_error = "%s and could not be moved aside" % current["why"]
			return false
	var generation := newest + 1
	var encoded := JSON.stringify({"schema": SCHEMA, "generation": generation, "run": back["run"]}, "  ", true, true)
	var tmp := SafeStore.tmp_path(prev_path)
	if current["state"] == "ok":
		var held := SafeStore.stage_bytes(prev_path, current["bytes"])
		if held != OK:
			last_error = "could not keep the replaced run as %s: %s" % [tmp, error_string(held)]
			return false
	var err := SafeStore.write_atomic(path, encoded)
	if err != OK:
		if current["state"] == "ok":
			DirAccess.remove_absolute(tmp)
		if not bad.is_empty():
			DirAccess.rename_absolute(bad, path)
		last_error = "could not write %s: %s" % [path, error_string(err)]
		return false
	if current["state"] == "ok":
		return _finish_prev_swap(tmp, generation, back["run"], encoded, "restored the run")
	var removed := DirAccess.remove_absolute(prev_path)
	if removed != OK and FileAccess.file_exists(prev_path):
		if _rollback_restored_slot(current, bad):
			last_error = "could not remove %s.prev: %s" % [path, error_string(removed)]
			return false
		_bind_live(generation, back["run"], encoded)
		last_error = "restored the run but could not remove stale %s.prev: %s" % [path, error_string(removed)]
		return false
	_bind_live(generation, back["run"], encoded)
	return true


func clear() -> bool:
	_clear_retry = ""
	var read := _read()
	var state: String = read["state"]
	if state == "unreadable" and _slot == "run":
		read = _from_copy(read)
		state = read["state"]
	if state == "ok":
		var disk_gen: int = read["generation"]
		if not _owns_disk_run(read) or disk_gen > _generation:
			last_error = "not clearing: another run now owns %s" % path
			_end_owed = false
			return false
		if not _can_increment(_generation):
			_end_owed = false
			return false
		var generation_after := _generation + 1
		var own_id := _run_id(_doc)
		var tomb := {"schema": SCHEMA, "generation": generation_after, "ended": true}
		if not own_id.is_empty():
			tomb["ended_id"] = own_id
		# Without its copy first: a run that is over must not come back from there.
		_drop_copy()
		var wrote := SafeStore.write_kept(path, JSON.stringify(tomb, "  ", true, true))
		if wrote != OK:
			last_error = "could not write %s: %s" % [path, error_string(wrote)]
			_clear_retry = REFUSED_WRITE
			return false
		_bind("tombstone", generation_after, {}, own_id)
		_drop_stale_prev(own_id, read["bytes"])
	elif state == "tombstone":
		last_error = "not clearing: the run in %s is already ended" % path
		_end_owed = false
		return false
	else:
		# Only an explicit clear after a refusal may set a future save aside.
		if state != "missing" and (state != "newer" or refusal != REFUSED_NEWER or SafeStore.quarantine(path).is_empty()):
			last_error = "not clearing: %s" % read["why"]
			if state == "io_error" and _slot == "run":
				_clear_retry = REFUSED_READ
			else:
				_end_owed = false
			return false
		_drop_copy()
		_bind("empty", 0)
	refusal = ""
	last_error = ""
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	return true


func _drop_copy() -> void:
	if FileAccess.file_exists(path + SafeStore.COPY_SUFFIX):
		DirAccess.remove_absolute(path + SafeStore.COPY_SUFFIX)


func _keep_version_backup(read: Dictionary, use_held: bool) -> bool:
	var backup_path := _backup_path if use_held else ""
	var backup_bytes := _backup_bytes if use_held else PackedByteArray()
	if String(read["state"]) == "ok" and backup_path.is_empty() and int(read["from_version"]) < SCHEMA:
		backup_path = "%s.v%d" % [path, read["from_version"]]
		backup_bytes = read["bytes"]
	if backup_path.is_empty():
		return true
	var kept := SafeStore.keep_backup(backup_path, backup_bytes)
	if kept != OK:
		last_error = "could not keep the old run as %s: %s" % [backup_path, error_string(kept)]
		return false
	if use_held:
		_backup_path = ""
		_backup_bytes = PackedByteArray()
	return true


func _finish_prev_swap(tmp: String, generation: int, run: Dictionary, encoded: String, verb: String) -> bool:
	if DirAccess.rename_absolute(tmp, path + ".prev") != OK:
		if DirAccess.rename_absolute(tmp, path) == OK:
			last_error = "could not keep the replaced run as %s.prev; restored the original file" % path
			return false
		_bind_live(generation, run, encoded)
		last_error = "%s but could not move the replaced one from %s to %s.prev" % [verb, tmp, path]
		return false
	_bind_live(generation, run, encoded)
	return true


func _bind(slot: String, gen: int, doc := {}, ended_id := "", bytes := PackedByteArray()) -> void:
	_slot = slot
	_generation = gen
	_doc = doc
	_ended_id = ended_id
	_legacy_bytes = bytes if slot == "run" and _run_id(doc).is_empty() else PackedByteArray()
	_end_owed = false


func _bind_live(generation: int, run: Dictionary, encoded: String) -> void:
	var bytes := encoded.to_utf8_buffer()
	# An older copy may hold another run.
	if SafeStore.write_bytes_atomic(path + SafeStore.COPY_SUFFIX, bytes) != OK:
		_drop_copy()
	_bind("run", generation, run.duplicate(true), "", bytes)
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	refusal = ""


func _rollback_restored_slot(current: Dictionary, bad: String) -> bool:
	if current["state"] == "missing":
		return DirAccess.remove_absolute(path) == OK
	if not bad.is_empty():
		return DirAccess.rename_absolute(bad, path) == OK
	if current["state"] == "tombstone":
		return SafeStore.write_bytes_atomic(path, current["bytes"]) == OK
	return false


func _read_prev() -> Dictionary:
	return get_script().new(path + ".prev")._read()


func _drop_stale_prev(run_id: String, raw_bytes := PackedByteArray()) -> void:
	var prev_path := path + ".prev"
	var held := _read_prev()
	if String(held["state"]) != "ok":
		return
	if (not run_id.is_empty() and _run_id(held["run"]) == run_id) \
			or (run_id.is_empty() and not raw_bytes.is_empty() and (held["bytes"] as PackedByteArray) == raw_bytes):
		DirAccess.remove_absolute(prev_path)


func _can_increment(current: int) -> bool:
	if current < MAX_SAFE_INT:
		return true
	last_error = "the generation in %s cannot be advanced safely" % path
	return false


func _owns_disk_run(read: Dictionary) -> bool:
	if _slot != "run":
		return false
	var own_id := _run_id(_doc)
	if own_id != _run_id(read["run"]):
		return false
	if not own_id.is_empty():
		return true
	return (read["bytes"] as PackedByteArray) == _legacy_bytes


static func _run_id(doc: Dictionary) -> String:
	var id = doc.get("run_id")
	return id if id is String else ""


static func merge(ours: Dictionary, theirs: Dictionary) -> Dictionary:
	if _run_id(ours) != _run_id(theirs):
		return ours.duplicate(true)
	return _merge_fields(ours, theirs)


static func _merge_fields(ours: Dictionary, theirs: Dictionary) -> Dictionary:
	var out := ours.duplicate(true)
	var spent := {}
	for src in [out.get("retries_spent"), theirs.get("retries_spent")]:
		if src is Dictionary:
			for w in src:
				var key := str(w)
				spent[key] = maxi(int(spent.get(key, 0)), int(src[w]))
	if not spent.is_empty() or out.has("retries_spent"):
		out["retries_spent"] = spent
	if bool(theirs.get("ended", false)):
		out["ended"] = true
	if bool(theirs.get("death_save_spent", false)):
		out["death_save_spent"] = true
	var cleared: Array = out.get("worlds_cleared", []).duplicate() if out.get("worlds_cleared") is Array else []
	if theirs.get("worlds_cleared") is Array:
		for w in theirs["worlds_cleared"]:
			if not cleared.has(w):
				cleared.append(w)
	if not cleared.is_empty() or out.has("worlds_cleared"):
		out["worlds_cleared"] = cleared
	return out


func refusal_sentence() -> String:
	return String(SENTENCES.get(refusal, ""))


func _refuse(cause: String, why: String) -> Dictionary:
	refusal = cause
	_refusal_why = why
	last_error = "not saving: %s" % why
	return {}


func _read() -> Dictionary:
	var raw := SafeStore.read_json(path)
	var raw_state: String = raw["state"]
	if raw_state == "missing":
		return {"state": "missing"}
	if raw_state == "io_error":
		return {"state": "io_error", "error": raw["error"], "why": "could not read %s: %s" % [path, error_string(int(raw["error"]))]}
	if raw_state != "ok":
		return {"state": "unreadable", "why": "unreadable %s" % path}
	var bytes: PackedByteArray = raw["bytes"]
	var parsed: Dictionary = raw["doc"]
	var version := 0
	if parsed.has("schema"):
		if not SafeStore.is_count(parsed["schema"]):
			return {"state": "unreadable", "why": "%s has a schema that is not a whole number" % path}
		version = int(parsed["schema"])
	if version > SCHEMA:
		return {"state": "newer", "why": "%s is schema %d, written by a newer build; this build reads up to %d" % [path, version, SCHEMA]}
	if parsed.has("generation") and not SafeStore.is_count(parsed["generation"]):
		return {"state": "unreadable", "why": "%s has a generation that is not a whole number" % path}
	if parsed.has("ended") and not (parsed["ended"] is bool):
		return {"state": "unreadable", "why": "%s has an ended flag that is not a boolean" % path}
	if parsed.has("ended_id") and not (parsed["ended_id"] is String):
		return {"state": "unreadable", "why": "%s has an ended_id that is not a string" % path}
	if bool(parsed.get("ended", false)) and parsed.has("run"):
		return {"state": "unreadable", "why": "%s cannot be both ended and live" % path}
	var from_version := version
	while version < SCHEMA:
		parsed = call(MIGRATIONS[version], parsed)
		version += 1
	if bool(parsed.get("ended", false)) and not parsed.has("run"):
		return {"state": "tombstone", "generation": int(parsed.get("generation", 0)), "ended_id": String(parsed.get("ended_id", "")), "bytes": bytes}
	if not (parsed.get("run") is Dictionary):
		return {"state": "unreadable", "why": "%s has no run document" % path}
	var run: Dictionary = parsed["run"]
	if not _valid_run(run):
		return {"state": "unreadable", "why": "%s has invalid run fields" % path}
	return {"state": "ok", "run": run, "generation": int(parsed.get("generation", 0)), "from_version": from_version, "bytes": bytes}


func _migrate_0(doc: Dictionary) -> Dictionary:
	if doc.get("ended") is bool and bool(doc["ended"]) and not doc.has("run"):
		var tomb := {"schema": 1, "generation": doc.get("generation", 0), "ended": true}
		if doc.get("ended_id") is String and not String(doc["ended_id"]).is_empty():
			tomb["ended_id"] = String(doc["ended_id"])
		return tomb
	if not (doc.get("run") is Dictionary):
		return {"schema": 1}
	var run: Dictionary = (doc["run"] as Dictionary).duplicate(true)
	var pairs = run.get("retries_spent")
	if pairs is Array:
		var spent := {}
		var pairs_ok := true
		for pair in pairs:
			if pair is Array and pair.size() == 2 and SafeStore.is_count(pair[0]) and SafeStore.is_count(pair[1]):
				var key := str(int(pair[0]))
				spent[key] = maxi(int(spent.get(key, 0)), int(pair[1]))
			else:
				pairs_ok = false
				break
		if pairs_ok:
			run["retries_spent"] = spent
	return {"schema": 1, "generation": doc.get("generation", 0), "run": run}


static func _valid_run(run: Dictionary) -> bool:
	if run.is_empty() or not (run.get("run_id", "") is String):
		return false
	if not (run.get("ended", false) is bool) or not (run.get("death_save_spent", false) is bool):
		return false
	if run.has("retries_spent"):
		if not (run["retries_spent"] is Dictionary):
			return false
		for w in run["retries_spent"]:
			if not _is_nonneg_key(w) or not SafeStore.is_count(run["retries_spent"][w]):
				return false
			run["retries_spent"][w] = int(run["retries_spent"][w])
	if run.has("worlds_cleared"):
		if not (run["worlds_cleared"] is Array):
			return false
		for i in run["worlds_cleared"].size():
			if not SafeStore.is_count(run["worlds_cleared"][i]):
				return false
			run["worlds_cleared"][i] = int(run["worlds_cleared"][i])
	return true


static func _is_nonneg_key(key: Variant) -> bool:
	if key is int and SafeStore.is_count(key):
		return true
	if not (key is String):
		return false
	var s: String = key
	return s.length() > 0 and s.length() <= 16 and s.is_valid_int() and SafeStore.is_count(s.to_int()) and str(s.to_int()) == s
