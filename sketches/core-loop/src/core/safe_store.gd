extends RefCounted


# Beside each save lies a copy of the last one that was finished. It is read only when the save itself is damaged, never
# when it is missing: a file somebody deleted stays deleted.
const COPY_SUFFIX := ".bak"
# JSON numbers round-trip exactly through Godot only up to this integer.
const MAX_SAFE_INT := 9007199254740991


static func is_count(value: Variant) -> bool:
	if value is int:
		return value >= 0 and value <= MAX_SAFE_INT
	if value is float:
		var number: float = value
		return number >= 0.0 and number <= float(MAX_SAFE_INT) and floorf(number) == number
	return false


static func tmp_path(path: String) -> String:
	return "%s.%d.tmp" % [path, OS.get_process_id()]


static func write_atomic(path: String, text: String) -> Error:
	return write_bytes_atomic(path, text.to_utf8_buffer())


static func write_bytes_atomic(path: String, bytes: PackedByteArray) -> Error:
	var err := stage_bytes(path, bytes)
	if err == OK:
		var tmp := tmp_path(path)
		err = DirAccess.rename_absolute(tmp, path)
		if err != OK:
			DirAccess.remove_absolute(tmp)
	return err


# The copy is written after the save, so at any moment one of the two is whole. A copy that fails does not undo the save.
static func write_kept(path: String, text: String) -> Error:
	var bytes := text.to_utf8_buffer()
	var err := write_bytes_atomic(path, bytes)
	if err == OK:
		write_bytes_atomic(path + COPY_SUFFIX, bytes)
	return err


# Puts the copy in the place of a damaged save. The damaged bytes are set aside first and the save is never missing
# in between, so a game killed in here finds both files again.
static func put_back(path: String, copy: PackedByteArray) -> Error:
	var bad := _free_bad_name(path)
	var err := write_bytes_atomic(bad, FileAccess.get_file_as_bytes(path))
	if err != OK:
		return err
	err = write_bytes_atomic(path, copy)
	if err != OK:
		DirAccess.remove_absolute(bad)
		return err
	push_warning("%s was damaged and is back from its copy; the damaged file is %s" % [path, bad])
	return OK


# The caller publishes tmp_path(path) or removes it after a failed swap.
static func stage_bytes(path: String, bytes: PackedByteArray) -> Error:
	var tmp := tmp_path(path)
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not is_instance_valid(file):
		return FileAccess.get_open_error()
	var err := _write(file, bytes, 0)
	file.close()
	if err != OK:
		DirAccess.remove_absolute(tmp)
	return err


static func append_line(path: String, line: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE_READ)
	if file == null:
		return FileAccess.get_open_error()
	file.seek_end()
	var offset := file.get_position()
	var row := (line + "\n").to_utf8_buffer()
	var err := _write(file, row, offset)
	file.close()
	if err != OK:
		# Reopen with a clean stdio buffer so BSD fseeko can read and truncate partial bytes.
		var clean := FileAccess.open(path, FileAccess.READ_WRITE)
		if clean != null:
			var end := clean.get_length()
			if end > offset and end < offset + row.size():
				clean.seek(offset)
				if clean.get_buffer(end - offset) == row.slice(0, end - offset) and clean.get_length() == end:
					clean.resize(offset)
			clean.close()
	return err


static func _write(file: FileAccess, bytes: PackedByteArray, offset: int) -> Error:
	# A buffered write can report OK even when the disk only accepted a prefix.
	var stored := file.store_buffer(bytes)
	file.flush()
	var err := file.get_error()
	if err != OK:
		return err
	return OK if stored and file.get_length() == offset + bytes.size() else ERR_FILE_CANT_WRITE


static func read_json(path: String, type := TYPE_DICTIONARY) -> Dictionary:
	if path.is_empty() or DirAccess.dir_exists_absolute(path):
		return {"state": "missing"}
	var file := FileAccess.open(path, FileAccess.READ)
	if not is_instance_valid(file):
		var err := FileAccess.get_open_error()
		if err == ERR_FILE_NOT_FOUND:
			return {"state": "missing"}
		return {"state": "io_error", "error": int(err) if err != OK else int(ERR_FILE_CANT_OPEN)}
	var length := file.get_length()
	var bytes := file.get_buffer(length) if length > 0 else PackedByteArray()
	var read_err := file.get_error()
	file.close()
	if bytes.size() != length or (read_err != OK and read_err != ERR_FILE_EOF):
		return {"state": "io_error", "error": int(read_err) if read_err != OK and read_err != ERR_FILE_EOF else int(ERR_FILE_CANT_READ)}
	var parsed = parse(bytes.get_string_from_utf8(), type)
	if typeof(parsed) == TYPE_NIL:
		return {"state": "corrupt", "bytes": bytes}
	return {"state": "ok", "doc": parsed, "bytes": bytes}


# For unversioned files, keep a bad copy only after a complete read.
static func load_or_quarantine(path: String, shape: Variant) -> Dictionary:
	var read := read_json(path, TYPE_DICTIONARY if shape is Dictionary else TYPE_ARRAY)
	if read.state == "missing":
		return read
	if read.state == "io_error":
		return {"state": "blocked", "retryable": true, "why": "cannot read %s: %s" % [path, error_string(read.error)]}
	if read.state == "ok":
		var valid := shape_ok(read.doc, shape) if shape is Dictionary else _shape_ok(read.doc, shape)
		if valid:
			return read
	var copy := read_json(path + COPY_SUFFIX, TYPE_DICTIONARY if shape is Dictionary else TYPE_ARRAY)
	if copy.state == "ok" and (shape_ok(copy.doc, shape) if shape is Dictionary else _shape_ok(copy.doc, shape)):
		var back := put_back(path, copy.bytes)
		if back != OK:
			return {"state": "blocked", "retryable": true, "why": "cannot put back %s: %s" % [path, error_string(back)]}
		return copy
	var kept := quarantine(path)
	if kept.is_empty():
		return {"state": "blocked", "why": "unreadable %s and could not be moved aside" % path}
	return {"state": "kept", "why": "unreadable %s kept as %s" % [path, kept]}


static func keep_backup(base: String, bytes: PackedByteArray) -> Error:
	var target := base
	var n := 1
	while FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
		var existing := read_json(target)
		if String(existing["state"]) == "ok" and (existing["bytes"] as PackedByteArray) == bytes:
			return OK
		target = "%s.%d" % [base, n]
		n += 1
	return write_bytes_atomic(target, bytes)


static func parse(text: String, type: int, shape := {}) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	if typeof(json.data) != type:
		return null
	if not all_finite(json.data):
		return null
	if not shape.is_empty() and (not (json.data is Dictionary) or not shape_ok(json.data, shape)):
		return null
	return json.data


static func shape_ok(doc: Dictionary, shape: Dictionary) -> bool:
	for key in shape:
		if doc.has(key) and not _shape_ok(doc[key], shape[key]):
			return false
	return true


const STRINGS := "strings"
const NUMBERS := "numbers"
const STRING_MAP := "string_map"
const DICT := "dict"


static func is_strings(value: Variant) -> bool:
	return _shape_ok(value, STRINGS)


static func _shape_ok(value: Variant, kind: String) -> bool:
	if kind == STRINGS:
		return value is Array and _all(value, TYPE_STRING)
	if kind == NUMBERS:
		return value is Dictionary and _all(value.values(), TYPE_FLOAT, TYPE_INT)
	if kind == STRING_MAP:
		return value is Dictionary and _all(value.values(), TYPE_STRING)
	if kind == DICT:
		return value is Dictionary and all_finite(value)
	return false


static func _all(items: Array, type: int, alt := -1) -> bool:
	for item in items:
		if typeof(item) != type and typeof(item) != alt:
			return false
		if item is float and not is_finite(item):
			return false
	return true


static func all_finite(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is Array:
		for item in value:
			if not all_finite(item):
				return false
	elif value is Dictionary:
		for key in value:
			if not all_finite(key) or not all_finite(value[key]):
				return false
	return true


static func _free_bad_name(path: String) -> String:
	var bad := path + ".bad"
	var n := 1
	while FileAccess.file_exists(bad) or DirAccess.dir_exists_absolute(bad):
		bad = "%s.bad%d" % [path, n]
		n += 1
	return bad


static func quarantine(path: String) -> String:
	var bad := _free_bad_name(path)
	if DirAccess.rename_absolute(path, bad) != OK:
		return ""
	return bad
