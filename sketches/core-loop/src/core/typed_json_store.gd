class_name TypedJsonStore
extends RefCounted

const SafeStore := preload("res://src/core/safe_store.gd")


class ReadResult extends RefCounted:
	enum Status { OK, MISSING, IO_ERROR, CORRUPT, BAD_SCHEMA, NEWER_SCHEMA, WRONG_TYPE }

	var status: Status = Status.MISSING
	var doc: Dictionary = {}
	var bytes: PackedByteArray = PackedByteArray()
	var from_version: int = 0
	var newer_version: int = 0
	var error_code: Error = OK
	var why: String = ""

	func is_ok() -> bool:
		return status == Status.OK

	func is_missing() -> bool:
		return status == Status.MISSING

	func is_io_error() -> bool:
		return status == Status.IO_ERROR

	func is_newer() -> bool:
		return status == Status.NEWER_SCHEMA

	func is_unreadable() -> bool:
		return status == Status.CORRUPT or status == Status.BAD_SCHEMA or status == Status.WRONG_TYPE

	func needs_version_backup(target_schema: int) -> bool:
		return status == Status.OK and from_version < target_schema


class LoadOutcome extends RefCounted:
	enum Kind { OK, MISSING, KEPT, BLOCKED }

	var kind: Kind = Kind.MISSING
	var doc: Variant = null
	var bytes: PackedByteArray = PackedByteArray()
	var retryable: bool = false
	var why: String = ""

	func is_ok() -> bool:
		return kind == Kind.OK

	func is_blocked() -> bool:
		return kind == Kind.BLOCKED

	func is_hard_blocked() -> bool:
		return kind == Kind.BLOCKED and not retryable


class VersionBackup extends RefCounted:
	var backup_path: String = ""
	var backup_bytes: PackedByteArray = PackedByteArray()

	func has_pending() -> bool:
		return not backup_path.is_empty()

	func clear() -> void:
		backup_path = ""
		backup_bytes = PackedByteArray()

	func stage(base_path: String, from_version: int, raw_bytes: PackedByteArray) -> void:
		backup_path = "%s.v%d" % [base_path, from_version]
		backup_bytes = raw_bytes


static func read_versioned(
	file_path: String,
	max_schema: int,
	migrate: Callable = Callable(),
	shape: Dictionary = {},
) -> ReadResult:
	var out := ReadResult.new()
	var raw := SafeStore.read_json(file_path)
	var raw_state := String(raw["state"])
	if raw_state == "missing":
		out.status = ReadResult.Status.MISSING
		return out
	if raw_state == "io_error":
		out.status = ReadResult.Status.IO_ERROR
		out.error_code = int(raw["error"]) as Error
		out.why = "could not read %s: %s" % [file_path, error_string(out.error_code)]
		return out
	if raw_state != "ok":
		out.status = ReadResult.Status.CORRUPT
		out.why = "unreadable %s" % file_path
		return out
	out.bytes = raw["bytes"] as PackedByteArray
	var parsed: Dictionary = raw["doc"] as Dictionary
	var version := 0
	if parsed.has("schema"):
		if not SafeStore.is_count(parsed["schema"]):
			out.status = ReadResult.Status.BAD_SCHEMA
			out.why = "%s has schema %s" % [file_path, str(parsed["schema"])]
			return out
		version = int(parsed["schema"])
	if version > max_schema:
		out.status = ReadResult.Status.NEWER_SCHEMA
		out.newer_version = version
		out.why = "%s is schema %d, written by a newer build; this build reads up to %d" % [file_path, version, max_schema]
		return out
	out.from_version = version
	if migrate.is_valid():
		while version < max_schema:
			parsed = migrate.call(version, parsed) as Dictionary
			version += 1
	if not shape.is_empty() and not SafeStore.shape_ok(parsed, shape):
		out.status = ReadResult.Status.WRONG_TYPE
		out.why = "%s has fields of the wrong type" % file_path
		return out
	out.status = ReadResult.Status.OK
	out.doc = parsed
	return out


static func load_or_recover_unversioned(file_path: String, shape: Variant) -> LoadOutcome:
	var read := SafeStore.load_or_quarantine(file_path, shape)
	var out := LoadOutcome.new()
	var state := String(read["state"])
	out.why = String(read.get("why", ""))
	out.retryable = bool(read.get("retryable", false))
	match state:
		"ok":
			out.kind = LoadOutcome.Kind.OK
			out.doc = read["doc"]
			out.bytes = read["bytes"] as PackedByteArray
		"missing":
			out.kind = LoadOutcome.Kind.MISSING
		"kept":
			out.kind = LoadOutcome.Kind.KEPT
		_:
			out.kind = LoadOutcome.Kind.BLOCKED
	return out


static func write_document(
	file_path: String,
	doc: Variant,
	indent := "  ",
	sort_keys := false,
	full_precision := false,
	keep_copy := true,
) -> Error:
	if not SafeStore.all_finite(doc):
		return ERR_INVALID_DATA
	var encoded := JSON.stringify(doc, indent, sort_keys, full_precision)
	if keep_copy:
		return SafeStore.write_kept(file_path, encoded)
	return SafeStore.write_atomic(file_path, encoded)


static func flush_version_backup(backup: VersionBackup) -> Error:
	if not backup.has_pending():
		return OK
	var err := SafeStore.keep_backup(backup.backup_path, backup.backup_bytes)
	if err == OK:
		backup.clear()
	return err


static func copy_path(file_path: String) -> String:
	return file_path + SafeStore.COPY_SUFFIX


static func drop_copy(file_path: String) -> void:
	var bak := copy_path(file_path)
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(bak)


static func read_dict_file(file_path: String) -> Variant:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return null
	return SafeStore.parse(FileAccess.get_file_as_string(file_path), TYPE_DICTIONARY)
