extends RefCounted


const SafeStore := preload("res://src/core/safe_store.gd")

const SCHEMA := 1
const MIGRATIONS := {0: "_migrate_0"}
const MAX_SAFE_INT := 9007199254740991

const REFUSED_NEWER := "newer_schema"
const REFUSED_QUARANTINE := "quarantine_failed"
const REFUSED_CHANGED := "changed_on_disk"
const REFUSED_BACKUP := "backup_failed"
const REFUSED_WRITE := "write_failed"
const REFUSED_ENDED := "run_ended"
const SAVE_BLOCKERS := [REFUSED_NEWER, REFUSED_QUARANTINE]
const SENTENCES := {
	REFUSED_NEWER: "This run was saved by a newer version of the game; update it to continue.",
	REFUSED_QUARANTINE: "The saved run is damaged and could not be set aside, so nothing will be saved until it is removed.",
	REFUSED_CHANGED: "The saved run was damaged, so it was set aside and cannot be continued.",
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
var _next_run := {}
var _backup_path := ""
var _backup_bytes := PackedByteArray()


func _init(file_path := "user://run.json") -> void:
	path = file_path


func generation() -> int:
	return _generation


func load() -> Dictionary:
	var set_aside := refusal == REFUSED_CHANGED
	last_error = ""
	refusal = ""
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	_next_run = {}
	var read := _read()
	var state: String = read["state"]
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
		_bind("tombstone", int(read["generation"]))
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
	var disk_id := _run_id(run)
	var merge_lower: bool = _slot == "run" and not _doc.is_empty() and disk_gen < _generation \
		and (own_id == disk_id or (not own_id.is_empty() and not run.has("run_id")))
	if merge_lower:
		run = _merge_fields(_doc, run)
	else:
		_generation = disk_gen
	if read["from_version"] < SCHEMA:
		_backup_path = "%s.v%d" % [path, read["from_version"]]
		_backup_bytes = read["bytes"]
	var run_copy := run.duplicate(true)
	_bind("run", _generation, run_copy, "", read["bytes"])
	return run_copy.duplicate(true)


func save(doc: Dictionary) -> String:
	last_error = ""
	if SAVE_BLOCKERS.has(refusal):
		last_error = "not saving: %s" % _refusal_why
		return refusal
	var next := doc.duplicate(true)
	if not SafeStore.all_finite(next) or not _valid_run(next):
		_next_run = {}
		last_error = "not saving: invalid run document"
		return REFUSED_WRITE
	refusal = ""
	var read := _read()
	var state: String = read["state"]
	if state == "newer":
		_next_run = {}
		_refuse(REFUSED_NEWER, read["why"])
		return REFUSED_NEWER
	if state != "missing" and state != "ok" and state != "tombstone":
		_next_run = {}
		last_error = "not saving: %s changed since it was loaded (%s)" % [path, read["why"]]
		return REFUSED_CHANGED
	var doc_id := _run_id(doc)
	var explicit_new_run: bool = _next_run.get("id") == doc_id and _next_run.get("bytes") == read.get("bytes")
	if not explicit_new_run:
		var had_bound := not _next_run.is_empty()
		_next_run = {}
		if had_bound and not (state == "ok" and _owns_disk_run(read) and doc_id == _run_id(_doc)):
			last_error = "not saving: another run was expected for %s" % path
			return REFUSED_ENDED
	var generation_now := maxi(_generation, int(read.get("generation", 0)))
	var backup_path := _backup_path
	var backup_bytes := _backup_bytes
	if not _can_increment(generation_now):
		return REFUSED_WRITE
	if not explicit_new_run and state == "missing":
		if (_slot == "cleared" and (doc_id.is_empty() or doc_id == _ended_id)) \
				or (_slot == "run" and doc_id != _run_id(_doc)):
			last_error = "not saving: the run in %s was already ended" % path
			return REFUSED_ENDED
		if _slot == "run" and not _doc.is_empty():
			next = _merge_fields(next, _doc)
	elif not explicit_new_run and state == "tombstone":
		var tomb_gen: int = read["generation"]
		var can_replace: bool = tomb_gen == _generation and (_slot == "tombstone"
			or (_slot == "cleared" and not doc_id.is_empty() and doc_id != _ended_id))
		if not can_replace:
			last_error = "not saving: the run in %s was ended at generation %d; this store holds %d" % [path, tomb_gen, _generation]
			return REFUSED_ENDED
	elif not explicit_new_run:
		if not _owns_disk_run(read) or doc_id != _run_id(_doc):
			last_error = "not saving: another run now owns %s" % path
			return REFUSED_ENDED
		next = _merge_fields(next, read["run"])
		if not _doc.is_empty():
			next = _merge_fields(next, _doc)
	if state == "ok" and backup_path.is_empty() and read["from_version"] < SCHEMA:
		backup_path = "%s.v%d" % [path, read["from_version"]]
		backup_bytes = read["bytes"]
	if not backup_path.is_empty():
		if not FileAccess.file_exists(backup_path):
			var kept := SafeStore.write_atomic(backup_path, backup_bytes.get_string_from_utf8())
			if kept != OK:
				last_error = "could not keep the old run as %s: %s" % [backup_path, error_string(kept)]
				return REFUSED_BACKUP
		_backup_path = ""
		_backup_bytes = PackedByteArray()
	var file_doc := {"schema": SCHEMA, "generation": generation_now + 1, "run": next}
	var encoded := JSON.stringify(file_doc, "  ", true, true)
	var err := SafeStore.write_atomic(path, encoded)
	if err != OK:
		last_error = "could not write %s: %s" % [path, error_string(err)]
		return REFUSED_WRITE
	_bind("run", generation_now + 1, next, "", encoded.to_utf8_buffer())
	_next_run = {}
	return ""


func keep_prev(next_run_id := "") -> bool:
	last_error = ""
	_next_run = {}
	if SAVE_BLOCKERS.has(refusal):
		return true
	var read := _read()
	var state: String = read["state"]
	if state == "newer" or state == "unreadable":
		return true
	if state == "ok":
		var held = get_script().new(path + ".prev")._read()
		if held["state"] == "newer":
			last_error = "kept the newer-schema %s.prev: %s" % [path, held["why"]]
			return false
		var err := SafeStore.write_atomic(path + ".prev", read["bytes"].get_string_from_utf8())
		if err != OK:
			last_error = "could not keep the old run as %s.prev: %s" % [path, error_string(err)]
			return false
	if not next_run_id.is_empty():
		var disk_id := _run_id(read["run"]) if state == "ok" else ""
		if not (_slot == "cleared" and next_run_id == _ended_id) and (state != "ok" or next_run_id != disk_id):
			_next_run = {"id": next_run_id, "bytes": read.get("bytes")}
	return true


func restore_prev() -> bool:
	last_error = ""
	_next_run = {}
	var prev = get_script().new(path + ".prev")
	var back: Dictionary = prev._read()
	if back["state"] != "ok":
		last_error = "no run to restore from %s.prev: %s" % [path, back.get("why", back["state"])]
		return false
	var current := _read()
	if current["state"] == "newer":
		last_error = "kept the newer-schema run: %s" % current["why"]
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
	var file_doc := {"schema": SCHEMA, "generation": generation, "run": back["run"]}
	var encoded := JSON.stringify(file_doc, "  ", true, true)
	var tmp := path + ".prev.tmp"
	if current["state"] == "ok":
		var held := SafeStore.write_atomic(tmp, current["bytes"].get_string_from_utf8())
		if held != OK:
			last_error = "could not keep the replaced run as %s: %s" % [tmp, error_string(held)]
			return false
	var err := SafeStore.write_atomic(path, encoded)
	if err != OK:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		if not bad.is_empty():
			DirAccess.rename_absolute(bad, path)
		last_error = "could not write %s: %s" % [path, error_string(err)]
		return false
	_bind("run", generation, (back["run"] as Dictionary).duplicate(true), "", encoded.to_utf8_buffer())
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	refusal = ""
	if current["state"] == "ok":
		if DirAccess.rename_absolute(tmp, path + ".prev") != OK:
			DirAccess.remove_absolute(tmp)
			last_error = "restored the run but could not keep the replaced one as %s.prev" % path
			return false
	else:
		DirAccess.remove_absolute(path + ".prev")
	return true


func clear() -> bool:
	_next_run = {}
	var read := _read()
	var state: String = read["state"]
	if state == "ok":
		var disk_gen: int = read["generation"]
		if not _owns_disk_run(read) or disk_gen > _generation:
			last_error = "not clearing: another run now owns %s" % path
			return false
		if not _can_increment(_generation):
			return false
		var generation_after := _generation + 1
		var tomb := {"schema": SCHEMA, "generation": generation_after, "ended": true}
		var wrote := SafeStore.write_atomic(path, JSON.stringify(tomb, "  ", true, true))
		if wrote != OK:
			last_error = "could not write %s: %s" % [path, error_string(wrote)]
			return false
		_bind("cleared", generation_after, {}, _run_id(_doc))
	elif state == "tombstone":
		last_error = "not clearing: the run in %s is already ended" % path
		return false
	else:
		# Only an explicit clear after a refusal may set a future save aside.
		if state != "missing" and (state != "newer" or refusal != REFUSED_NEWER or SafeStore.quarantine(path).is_empty()):
			last_error = "not clearing: %s" % read["why"]
			return false
		_bind("empty", 0)
	refusal = ""
	last_error = ""
	_backup_path = ""
	_backup_bytes = PackedByteArray()
	return true


func _bind(slot: String, gen: int, doc := {}, ended_id := "", bytes := PackedByteArray()) -> void:
	_slot = slot
	_generation = gen
	_doc = doc
	_ended_id = ended_id
	_legacy_bytes = bytes if slot == "run" and _run_id(doc).is_empty() else PackedByteArray()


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
	var disk_bytes: PackedByteArray = read["bytes"]
	return disk_bytes == _legacy_bytes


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
	if not FileAccess.file_exists(path):
		return {"state": "missing"}
	var bytes := FileAccess.get_file_as_bytes(path)
	var parsed = SafeStore.parse(bytes.get_string_from_utf8(), TYPE_DICTIONARY)
	if parsed == null:
		return {"state": "unreadable", "why": "unreadable %s" % path}
	var version := 0
	if parsed.has("schema"):
		if not _is_whole_int(parsed["schema"]):
			return {"state": "unreadable", "why": "%s has a schema that is not a whole number" % path}
		version = int(parsed["schema"])
	if version > SCHEMA:
		return {"state": "newer", "why": "%s is schema %d, written by a newer build; this build reads up to %d" % [path, version, SCHEMA]}
	if version < 0:
		return {"state": "unreadable", "why": "%s has schema %d" % [path, version]}
	if parsed.has("generation") and not _is_nonneg_int(parsed["generation"]):
		return {"state": "unreadable", "why": "%s has a generation that is not a whole number" % path}
	if parsed.has("ended") and not (parsed["ended"] is bool):
		return {"state": "unreadable", "why": "%s has an ended flag that is not a boolean" % path}
	if bool(parsed.get("ended", false)) and parsed.has("run"):
		return {"state": "unreadable", "why": "%s cannot be both ended and live" % path}
	var from_version := version
	while version < SCHEMA:
		parsed = call(MIGRATIONS[version], parsed)
		version += 1
	if bool(parsed.get("ended", false)) and not parsed.has("run"):
		return {"state": "tombstone", "generation": int(parsed.get("generation", 0)), "bytes": bytes}
	if not (parsed.get("run") is Dictionary):
		return {"state": "unreadable", "why": "%s has no run document" % path}
	var run: Dictionary = parsed["run"]
	if not _valid_run(run):
		return {"state": "unreadable", "why": "%s has invalid run fields" % path}
	return {"state": "ok", "run": run, "generation": int(parsed.get("generation", 0)), "from_version": from_version, "bytes": bytes}


func _migrate_0(doc: Dictionary) -> Dictionary:
	if doc.get("ended") is bool and bool(doc["ended"]) and not doc.has("run"):
		return {"schema": 1, "generation": doc.get("generation", 0), "ended": true}
	if not (doc.get("run") is Dictionary):
		return {"schema": 1}
	var run: Dictionary = (doc["run"] as Dictionary).duplicate(true)
	var pairs = run.get("retries_spent")
	if pairs is Array:
		var spent := {}
		var pairs_ok := true
		for pair in pairs:
			if pair is Array and pair.size() == 2 and _is_whole_int(pair[0]) and _is_whole_int(pair[1]):
				spent[str(int(pair[0]))] = int(pair[1])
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
			if not _is_whole_int(run["retries_spent"][w]):
				return false
			run["retries_spent"][w] = int(run["retries_spent"][w])
	if run.has("worlds_cleared"):
		if not (run["worlds_cleared"] is Array):
			return false
		for i in run["worlds_cleared"].size():
			if not _is_whole_int(run["worlds_cleared"][i]):
				return false
			run["worlds_cleared"][i] = int(run["worlds_cleared"][i])
	return true


static func _is_whole_int(value: Variant) -> bool:
	if value is int:
		var n: int = value
		return n >= -MAX_SAFE_INT and n <= MAX_SAFE_INT
	if value is float:
		var f: float = value
		return is_finite(f) and f >= -float(MAX_SAFE_INT) and f <= float(MAX_SAFE_INT) and floor(f) == f
	return false


static func _is_nonneg_int(value: Variant) -> bool:
	return _is_whole_int(value) and int(value) >= 0
