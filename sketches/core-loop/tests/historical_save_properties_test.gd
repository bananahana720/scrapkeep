extends SceneTree

const T := preload("res://tests/support/t.gd")
const RunStore := preload("res://src/core/run_store.gd")
const SafeStore := preload("res://src/core/safe_store.gd")

var _t := T.new("historical_save_properties_test")
var _dir: String
var _cases := 0
var _first := ""


func _initialize() -> void:
	_dir = "user://historical_save_%d_%d/" % [OS.get_process_id(), get_instance_id()]
	if not _t.check("Create a fresh test directory", DirAccess.make_dir_absolute(_dir) == OK):
		quit(_t.verdict())
		return
	_merge()
	_late_writer()
	_other_run()
	_changed_slot()
	_backup()
	_bad_values()
	_interruption()
	_shapes()
	for name in DirAccess.get_files_at(_dir):
		_tidy(_dir + name)
	for name in DirAccess.get_directories_at(_dir):
		_tidy(_dir + name)
	_tidy(_dir)
	quit(_t.verdict())


func _tidy(path: String) -> void:
	if DirAccess.remove_absolute(path) != OK:
		_t.check("Remove test path", false, path)


func _case(ok: bool, detail: String) -> void:
	_cases += 1
	if not ok and _first.is_empty():
		_first = detail


func _finish(label: String, expected: int) -> void:
	_t.check(label, _first.is_empty() and _cases == expected, "%d/%d cases %s" % [_cases, expected, _first])
	_cases = 0
	_first = ""


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(text):
		_t.check("Write test fixture", false, path)
	if file != null:
		file.close()


func _bytes_equal(path: String, text: String) -> bool:
	return FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path) == text.to_utf8_buffer()


func _file_text(schema: int, generation: int, run: Dictionary) -> String:
	return JSON.stringify({"schema": schema, "generation": generation, "run": run}, "  ")


func _version(bits: int, retries: int) -> Dictionary:
	var doc := {"run_id": "same", "retries_spent": {"1": retries, "2": 7 - retries}}
	if bits & 1:
		doc["ended"] = true
	if bits & 2:
		doc["death_save_spent"] = true
	for world in [1, 2, 3]:
		if bits & (1 << (world + 1)):
			if not doc.has("worlds_cleared"):
				doc["worlds_cleared"] = []
			doc.worlds_cleared.append(world)
	return doc


func _merge() -> void:
	for a in 32:
		for b in 32:
			for x in [0, 1, 7]:
				for y in [0, 1, 7]:
					var left := _version(a, x)
					var right := _version(b, y)
					var merged := RunStore.merge(left, right)
					var worlds: Array = merged.get("worlds_cleared", []).duplicate()
					worlds.sort()
					var expected: Array = []
					for world in [1, 2, 3]:
						if world in left.get("worlds_cleared", []) or world in right.get("worlds_cleared", []):
							expected.append(world)
					var ok: bool = worlds == expected and merged.get("retries_spent") == {"1": maxi(x, y), "2": 7 - mini(x, y)}
					ok = ok and bool(merged.get("ended", false)) == bool((a | b) & 1)
					ok = ok and bool(merged.get("death_save_spent", false)) == bool((a | b) & 2)
					ok = ok and RunStore.merge(merged, right) == merged and left == _version(a, x) and right == _version(b, y)
					_case(ok, "left=%s right=%s merged=%s" % [left, right, merged])
	_finish("Merging two saves retains every terminal flag, world and highest retry count", 9216)


func _late_writer() -> void:
	for writes in [1, 2, 4, 9]:
		for extra in [0, 1, 3]:
			var path := _dir + "end_%s_%s" % [writes, extra]
			var old := RunStore.new(path)
			var ok := true
			for i in writes:
				ok = old.save({"run_id": "prior"}) == "" and ok
			var active := RunStore.new(path)
			ok = active.load().get("run_id") == "prior" and ok
			for i in extra:
				ok = active.save({"run_id": "prior"}) == "" and ok
			ok = active.clear() and ok
			var tomb := FileAccess.get_file_as_string(path)
			ok = old.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and ok
			ok = ok and _bytes_equal(path, tomb) and RunStore.new(path).load().is_empty()
			ok = active.save({"run_id": "next"}) == "" and ok
			ok = ok and RunStore.new(path).load().get("run_id") == "next" and active.generation() == writes + extra + 2
			var successor := FileAccess.get_file_as_string(path)
			ok = old.save({"run_id": "prior", "death_save_spent": true}) == RunStore.REFUSED_ENDED and ok
			ok = _bytes_equal(path, successor) and ok
			ok = not old.clear() and ok
			ok = _bytes_equal(path, successor) and ok
			_case(ok, "writer generation=%s additional writes=%s" % [writes, extra])
	_finish("A late writer cannot revive an ended run or block an intentional new one", 12)


func _other_run() -> void:
	var old := _version(31, 7)
	var next := {"run_id": "next"}
	_t.eq("A new run inherits no spent lives or cleared worlds", RunStore.merge(next, old), next)
	for generation in [0, 1, 9]:
		for operation in ["save", "clear", "load"]:
			var path := _dir + "new_%s_%s" % [generation, operation]
			var store := RunStore.new(path)
			var ok := store.save(old) == ""
			var incoming := _file_text(RunStore.SCHEMA, generation, next)
			_write(path, incoming)
			match operation:
				"save": ok = store.save(old) == RunStore.REFUSED_ENDED and ok
				"clear": ok = not store.clear() and ok
				"load": ok = store.load() == next and store.generation() == generation and ok
			_case(ok and _bytes_equal(path, incoming), path)
	_finish("Replacing a slot changes its owner even if the generation goes backwards", 9)


func _changed_slot() -> void:
	var future := _file_text(RunStore.SCHEMA + 1, 2, {"run_id": "future"})
	for bytes in [future, "{broken", ""]:
		var path := _dir + "changed_%d" % _cases
		var store := RunStore.new(path)
		var ok := store.save({"run_id": "mine"}) == ""
		_write(path, bytes)
		_case(not store.clear() and _bytes_equal(path, bytes) and ok, path)
	_finish("Finishing a run leaves a replaced or unreadable save untouched", 3)
	var explicit := _dir + "manual"
	_write(explicit, future)
	var store := RunStore.new(explicit)
	_t.check("Explicitly clearing a refused future save keeps the original bytes",
		store.load().is_empty() and store.refusal == RunStore.REFUSED_NEWER and store.clear()
		and not FileAccess.file_exists(explicit) and _bytes_equal(explicit + ".bad", future))


func _backup() -> void:
	for live_gen in [0, 3, 17]:
		for old_gen in [0, 3, 17]:
			for schema in [RunStore.SCHEMA, RunStore.SCHEMA + 1, RunStore.SCHEMA + 98]:
				var path := _dir + "swap_%d_%d_%d" % [live_gen, old_gen, schema]
				var prev := path + ".prev"
				var live := _file_text(schema, live_gen, {"run_id": "current"})
				var old := _file_text(RunStore.SCHEMA, old_gen, {"run_id": "prior"})
				_write(path, live)
				_write(prev, old)
				var store := RunStore.new(path)
				var result := store.restore_prev()
				var ok := false
				if schema > RunStore.SCHEMA:
					ok = not result and _bytes_equal(path, live) and _bytes_equal(prev, old)
					_write(path, old)
					_write(prev, live)
					ok = not store.keep_prev() and ok and _bytes_equal(path, old) and _bytes_equal(prev, live)
				else:
					ok = result and store.load().get("run_id") == "prior" and _bytes_equal(prev, live)
					ok = ok and store.generation() == maxi(live_gen, old_gen) + 1
					ok = store.restore_prev() and ok and store.load().get("run_id") == "current"
					ok = ok and store.generation() == maxi(live_gen, old_gen) + 2
				_case(ok and not FileAccess.file_exists(prev + ".tmp"), path)
	_finish("Backups swap monotonically and both directions protect newer schemas", 27)


func _bad_values() -> void:
	for key in ["retries_spent", "worlds_cleared"]:
		for invalid in [false, null, "3", {}, []]:
			for occupied in [0, 1, 3]:
				var path := _dir + "invalid_%d" % _cases
				var run := {}
				run[key] = {"1": 2, "2": invalid} if key == "retries_spent" else [1, invalid]
				var text := _file_text(RunStore.SCHEMA, 7, run)
				_write(path, text)
				var ok := true
				for i in occupied:
					var collision := path + (".bad" if i == 0 else ".bad%d" % i)
					if i == 0:
						ok = DirAccess.make_dir_absolute(collision) == OK and ok
					else:
						_write(collision, "earlier")
				var store := RunStore.new(path)
				ok = store.load().is_empty() and store.refusal == RunStore.REFUSED_CHANGED and ok
				var bad := path + (".bad" if occupied == 0 else ".bad%d" % occupied)
				ok = ok and _bytes_equal(bad, text) and not FileAccess.file_exists(path)
				for i in occupied:
					ok = ok and (DirAccess.dir_exists_absolute(path + ".bad") if i == 0 else _bytes_equal(path + ".bad%d" % i, "earlier"))
				_case(ok, "%s invalid=%s occupied=%d" % [key, invalid, occupied])
	_finish("Wrong-typed counters are quarantined intact past prior files and directories", 30)


func _interruption() -> void:
	for generation in [0, 4, 17]:
		for operation in ["save", "swap_backup", "swap_live"]:
			var path := _dir + "interrupt_%d_%s" % [generation, operation]
			var prev := path + ".prev"
			var live := _file_text(RunStore.SCHEMA, generation, {"run_id": "current"})
			var old := _file_text(RunStore.SCHEMA, 1, {"run_id": "prior"})
			_write(path, live)
			_write(prev, old)
			var store := RunStore.new(path)
			var ok: bool = store.load().get("run_id") == "current"
			var blocked := SafeStore.tmp_path(prev + ".tmp" if operation == "swap_backup" else path)
			ok = DirAccess.make_dir_absolute(blocked) == OK and ok
			if operation == "save":
				ok = store.save({"run_id": "next"}) == RunStore.REFUSED_WRITE and ok
			else:
				ok = not store.restore_prev() and ok
			ok = ok and _bytes_equal(path, live) and _bytes_equal(prev, old) and store.generation() == generation
			ok = ok and not FileAccess.file_exists(prev + ".tmp")
			_tidy(blocked)
			ok = store.restore_prev() and ok and store.load().get("run_id") == "prior" and _bytes_equal(prev, live)
			_case(ok, path)
	_finish("Interrupted writes preserve both files and permit a retry", 9)


func _shapes() -> void:
	var fields := {"names": SafeStore.STRINGS, "scores": SafeStore.NUMBERS, "labels": SafeStore.STRING_MAP}
	var values := [null, false, 1, "x", {}, [], ["a"], ["a", 9], {"x": 3}, {"x": "a"}, {"a": 0, "b": "x"}]
	var valid := {"names": [5, 6], "scores": [4, 8], "labels": [4, 9]}
	for key in fields:
		for i in values.size():
			var doc := {"other": true}
			doc[key] = values[i]
			var parsed = SafeStore.parse(JSON.stringify(doc), TYPE_DICTIONARY, fields)
			_case((parsed != null) == (i in valid[key]), "%s=%s" % [key, values[i]])
	_case(SafeStore.parse("{}", TYPE_DICTIONARY, fields) != null, "legacy document with no optional fields")
	for overflow in ["1e309", "-1e310"]:
		var text := '{"scores":{"kills":%s}}' % overflow
		_case(SafeStore.parse(text, TYPE_DICTIONARY, fields) == null, text)
	_finish("Store schemas allow missing fields and reject wrong containers or mixed members", 36)
