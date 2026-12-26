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
	_stale_clear_and_restore()
	_new_run_and_callbacks()
	_spent_lives_and_unloaded()
	_legacy_and_nonfinite()
	_reject_unsafe_updates()
	_restart_ownership()
	_generated_sequences()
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


func _bytes_raw(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _file_text(schema: int, generation: int, run: Dictionary) -> String:
	return JSON.stringify({"schema": schema, "generation": generation, "run": run}, "  ")


func _tomb_text(schema: int, generation: int) -> String:
	return JSON.stringify({"schema": schema, "generation": generation, "ended": true}, "  ")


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
			ok = active.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and active.replace({"run_id": "next"}) == "" and ok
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
		# Without the copy, as an older game left it.
		DirAccess.remove_absolute(path + ".bak")
		_write(path, bytes)
		_case(not store.clear() and _bytes_equal(path, bytes) and ok, path)
	_finish("Finishing a run leaves a replaced or unreadable save untouched", 3)
	for bytes in [future, "{broken", ""]:
		var path := _dir + "changed_copy_%d" % _cases
		var store := RunStore.new(path)
		var ok := store.save({"run_id": "mine"}) == ""
		_write(path, bytes)
		if bytes == future:
			_case(not store.clear() and _bytes_equal(path, bytes) and ok, path)
		else:
			_case(store.clear() and _bytes_equal(path + ".bad", bytes) and RunStore.new(path).load().is_empty() and ok, path)
	_finish("With its copy an unreadable run ends for good and the damaged bytes are kept", 3)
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
					ok = store.replace({"run_id": "new"}) == RunStore.REFUSED_BACKUP and ok and _bytes_equal(path, old) and _bytes_equal(prev, live)
				else:
					ok = result and store.load().get("run_id") == "prior" and _bytes_equal(prev, live)
					ok = ok and store.generation() == maxi(live_gen, old_gen) + 1
					ok = store.restore_prev() and ok and store.load().get("run_id") == "current"
					ok = ok and store.generation() == maxi(live_gen, old_gen) + 2
				_case(ok and not FileAccess.file_exists(SafeStore.tmp_path(prev)), path)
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
			var blocked := SafeStore.tmp_path(prev if operation == "swap_backup" else path)
			ok = DirAccess.make_dir_absolute(blocked) == OK and ok
			if operation == "save":
				ok = store.save({"run_id": "current", "stage": 2}) == RunStore.REFUSED_WRITE and ok
			else:
				ok = not store.restore_prev() and ok
			ok = ok and _bytes_equal(path, live) and _bytes_equal(prev, old) and store.generation() == generation
			ok = ok and not FileAccess.file_exists(SafeStore.tmp_path(prev))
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


func _stale_clear_and_restore() -> void:
	for next_gen in [0, 1, 2, 5]:
		var path := _dir + "clr_succ_%d" % next_gen
		var a := RunStore.new(path)
		var ok: bool = a.save({"run_id": "prior"}) == "" and a.clear()
		var tomb := FileAccess.get_file_as_string(path)
		ok = ok and not a.clear() and a.generation() == 2 and a.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, tomb)
		var succ := _file_text(RunStore.SCHEMA, next_gen, {"run_id": "next", "stage": 2})
		_write(path, succ)
		ok = ok and not a.clear() and a.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and a.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and a.save({"run_id": "third"}) == RunStore.REFUSED_ENDED
		_case(ok and _bytes_equal(path, succ), "after clear successor gen=%d" % next_gen)
	var sp := _dir + "clr_steal"
	var old := RunStore.new(sp)
	var active := RunStore.new(sp)
	var steal_ok: bool = old.save({"run_id": "prior"}) == "" and active.load().get("run_id") == "prior" and active.save({"run_id": "prior", "death_save_spent": true}) == ""
	var live_b := FileAccess.get_file_as_string(sp)
	steal_ok = steal_ok and not old.clear() and _bytes_equal(sp, live_b) and old.generation() == 1 and active.clear()
	var tomb_b := FileAccess.get_file_as_string(sp)
	steal_ok = steal_ok and not old.clear() and old.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and _bytes_equal(sp, tomb_b)
	_case(steal_ok and active.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and active.replace({"run_id": "next"}) == "" and RunStore.new(sp).load().get("run_id") == "next", "stale clear cannot kill active save or steal tombstone")
	for tomb_gen in [0, 1, 2, 5]:
		var path := _dir + "live_tomb_%d" % tomb_gen
		var s := RunStore.new(path)
		var ok: bool = s.save({"run_id": "prior"}) == "" and s.save({"run_id": "prior"}) == ""
		var tomb := _tomb_text(RunStore.SCHEMA, tomb_gen)
		_write(path, tomb)
		_case(ok and s.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and not s.clear() and _bytes_equal(path, tomb), "live vs tomb gen=%d" % tomb_gen)
	for replaced in [false, true]:
		var path := _dir + "fail_clr_%s" % str(replaced)
		var s := RunStore.new(path)
		var ok: bool = s.save({"run_id": "mine"}) == "" and s.save({"run_id": "mine"}) == ""
		var before := FileAccess.get_file_as_string(path)
		var blocked := SafeStore.tmp_path(path)
		ok = ok and DirAccess.make_dir_absolute(blocked) == OK and not s.clear() and _bytes_equal(path, before) and s.generation() == 2
		_tidy(blocked)
		if replaced:
			var other := _file_text(RunStore.SCHEMA, 1, {"run_id": "other"})
			_write(path, other)
			ok = ok and not s.clear() and _bytes_equal(path, other)
		else:
			ok = ok and s.clear() and s.generation() == 3
		_case(ok, "failed clear replaced=%s" % str(replaced))
	for next_gen in [0, 1, 6, 9]:
		var path := _dir + "rest_own_%d" % next_gen
		_write(path, _file_text(RunStore.SCHEMA, 5, {"run_id": "current"}))
		_write(path + ".prev", _file_text(RunStore.SCHEMA, 2, {"run_id": "prior"}))
		var s := RunStore.new(path)
		var ok: bool = s.restore_prev() and s.generation() == 6
		var incoming := _file_text(RunStore.SCHEMA, next_gen, {"run_id": "third"})
		_write(path, incoming)
		_case(ok and not s.clear() and s.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and s.save({"run_id": "fourth"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, incoming), "restore ownership gen=%d" % next_gen)
	var rp := _dir + "rest_active"
	var live_w := RunStore.new(rp)
	var rok: bool = live_w.save({"run_id": "current"}) == "" and live_w.save({"run_id": "current"}) == ""
	_write(rp + ".prev", _file_text(RunStore.SCHEMA, 1, {"run_id": "prior"}))
	var rest := RunStore.new(rp)
	rok = rok and rest.restore_prev() and rest.generation() == 3
	var rbytes := FileAccess.get_file_as_string(rp)
	rok = rok and live_w.save({"run_id": "current"}) == RunStore.REFUSED_ENDED and not live_w.clear() and _bytes_equal(rp, rbytes)
	_case(rok and rest.save({"run_id": "prior", "stage": 2}) == "" and rest.generation() == 4 and rest.clear() and rest.generation() == 5, "restored owner continues while displaced writer refused")
	var bp := _dir + "rest_bad_roll"
	var backup := _file_text(RunStore.SCHEMA, 3, {"run_id": "prior"})
	_write(bp, "{unreadable")
	_write(bp + ".prev", backup)
	var blk := SafeStore.tmp_path(bp)
	var bs := RunStore.new(bp)
	var bok: bool = DirAccess.make_dir_absolute(blk) == OK and not bs.restore_prev() and _bytes_equal(bp, "{unreadable") and not FileAccess.file_exists(bp + ".bad") and _bytes_equal(bp + ".prev", backup) and bs.generation() == 0
	_tidy(blk)
	_case(bok and bs.restore_prev() and _bytes_equal(bp + ".bad", "{unreadable") and bs.generation() == 4 and RunStore.new(bp).load().get("run_id") == "prior", "unreadable restore rolls back quarantine on write failure")
	_finish("Clear and restore bind slot ownership, block stale clears and roll back write failures", 17)


func _new_run_and_callbacks() -> void:
	for disk_gen in [0, 1, 7]:
		var path := _dir + "new_unloaded_%d" % disk_gen
		var prior := _file_text(RunStore.SCHEMA, disk_gen, {"run_id": "prior", "death_save_spent": true, "retries_spent": {"1": 4}})
		_write(path, prior)
		var s := RunStore.new(path)
		var ok: bool = not FileAccess.file_exists(path + ".prev") and s.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, prior)
		ok = ok and s.replace({"run_id": "prior", "death_save_spent": false}) == RunStore.REFUSED_ENDED and s.replace({"stage": 1}) == RunStore.REFUSED_WRITE and s.save({"run_id": "rogue"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, prior)
		ok = ok and not s.clear() and s.save({"run_id": "next"}) == RunStore.REFUSED_ENDED
		ok = ok and s.replace({"run_id": "next", "stage": 1}) == "" and _bytes_equal(path + ".prev", prior)
		var loaded := RunStore.new(path).load()
		ok = ok and loaded.get("run_id") == "next" and not bool(loaded.get("death_save_spent", false)) and loaded.get("retries_spent", {}).is_empty() and s.generation() == disk_gen + 1
		var third := _file_text(RunStore.SCHEMA, 0, {"run_id": "third"})
		_write(path, third)
		_case(ok and s.save({"run_id": "fourth"}) == RunStore.REFUSED_ENDED and not s.clear() and _bytes_equal(path, third), "bound new run over live gen=%d" % disk_gen)
	for tomb_gen in [0, 1, 7]:
		var path := _dir + "new_tomb_%d" % tomb_gen
		var tomb := _tomb_text(RunStore.SCHEMA, tomb_gen)
		_write(path, tomb)
		var s := RunStore.new(path)
		var ok: bool = s.save({"run_id": "rogue"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, tomb)
		_case(ok and s.replace({"run_id": "next", "stage": 1}) == "" and s.generation() == tomb_gen + 1 and RunStore.new(path).load().get("run_id") == "next", "bound new run over tomb gen=%d" % tomb_gen)
	var sp := _dir + "stale_cb"
	var s := RunStore.new(sp)
	var sok: bool = s.save({"run_id": "run_a"}) == "" and s.clear() and s.save({"run_id": "run_b"}) == RunStore.REFUSED_ENDED and s.replace({"run_id": "run_b"}) == ""
	var b_bytes := FileAccess.get_file_as_string(sp)
	sok = sok and s.save({"run_id": "run_a"}) == RunStore.REFUSED_ENDED and s.save({"run_id": "rogue"}) == RunStore.REFUSED_ENDED and _bytes_equal(sp, b_bytes)
	var run_c := _file_text(RunStore.SCHEMA, 5, {"run_id": "run_c", "death_save_spent": true})
	_write(sp, run_c)
	for stale_id in ["run_a", "run_b", "run_c", "rogue"]:
		sok = sok and s.save({"run_id": stale_id, "death_save_spent": false}) == RunStore.REFUSED_ENDED and _bytes_equal(sp, run_c)
	sok = sok and s.replace({"run_id": "run_b", "death_save_spent": false}) == RunStore.REFUSED_ENDED and s.replace({"run_id": "run_c", "death_save_spent": false}) == RunStore.REFUSED_ENDED and _bytes_equal(sp, run_c)
	sok = sok and not s.clear() and s.replace({"run_id": "run_d", "stage": 1}) == "" and s.generation() == 6 and _bytes_equal(sp + ".prev", run_c)
	var got_d := RunStore.new(sp).load()
	_case(sok and got_d.get("run_id") == "run_d" and not bool(got_d.get("death_save_spent", false)), "stale callbacks refused without seen-id tracking")
	for change in ["advance", "replace", "tombstone"]:
		var path := _dir + "new_race_%s" % change
		_write(path, _file_text(RunStore.SCHEMA, 2, {"run_id": "prior"}))
		var rs := RunStore.new(path)
		var ok: bool = rs.load().get("run_id") == "prior"
		var after := _tomb_text(RunStore.SCHEMA, 3) if change == "tombstone" else _file_text(RunStore.SCHEMA, 3 if change == "advance" else 2, {"run_id": "prior" if change == "advance" else "other"})
		_write(path, after)
		ok = ok and rs.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, after)
		if change != "advance":
			ok = ok and rs.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and rs.replace({"run_id": "prior"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, after)
		ok = ok and rs.replace({"run_id": "fresh"}) == "" and rs.load().get("run_id") == "fresh"
		ok = ok and (not FileAccess.file_exists(path + ".prev") if change == "tombstone" else _bytes_equal(path + ".prev", after))
		_case(ok, "Only a deliberate new run can replace a changed slot (%s)" % change)
	for mode in ["retry", "changed", "flush_old"]:
		var path := _dir + "new_fail_%s" % mode
		var prev_z := _file_text(RunStore.SCHEMA, 1, {"run_id": "prev_z", "stage": 4})
		var rs := RunStore.new(path)
		var ok: bool = rs.save({"run_id": "prior", "death_save_spent": false}) == ""
		var prior := FileAccess.get_file_as_string(path)
		_write(path + ".prev", prev_z)
		var blocked := SafeStore.tmp_path(path)
		ok = ok and DirAccess.make_dir_absolute(blocked) == OK and rs.replace({"run_id": "next"}) == RunStore.REFUSED_WRITE and _bytes_equal(path, prior) and _bytes_equal(path + ".prev", prev_z)
		_tidy(blocked)
		if mode == "retry":
			ok = ok and rs.replace({"run_id": "next", "stage": 2}) == "" and rs.generation() == 2 and RunStore.new(path).load().get("run_id") == "next" and _bytes_equal(path + ".prev", prior)
		elif mode == "changed":
			var other := _file_text(RunStore.SCHEMA, 4, {"run_id": "other"})
			_write(path, other)
			ok = ok and rs.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and rs.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, other) and _bytes_equal(path + ".prev", prev_z)
			ok = ok and rs.replace({"run_id": "next"}) == "" and rs.generation() == 5 and _bytes_equal(path + ".prev", other)
		else:
			ok = ok and rs.save({"run_id": "prior", "death_save_spent": true}) == "" and bool(RunStore.new(path).load().get("death_save_spent", false)) and _bytes_equal(path + ".prev", prev_z) and rs.save({"run_id": "next"}) == RunStore.REFUSED_ENDED
		_case(ok, "failed new run write mode=%s" % mode)
	for fail_kind in ["newer_prev", "blocked_prev", "blocked_v0"]:
		var path := _dir + "bak_%s" % fail_kind
		if fail_kind == "blocked_v0":
			var v0 := '{"schema":0,"run":{"run_id":"old","stage":2}}'
			_write(path, v0)
			var vs := RunStore.new(path)
			var v0_doc := vs.load()
			var blk := SafeStore.tmp_path(path + ".v0")
			var ok: bool = DirAccess.make_dir_absolute(blk) == OK and vs.save(v0_doc) == RunStore.REFUSED_BACKUP and _bytes_equal(path, v0)
			_tidy(blk)
			_case(ok and vs.save(v0_doc) == "" and _bytes_equal(path + ".v0", v0), "blocked v0 backup refuses then retries")
		else:
			var prior := _file_text(RunStore.SCHEMA, 2, {"run_id": "prior"})
			_write(path, prior)
			var blk := SafeStore.tmp_path(path + ".prev")
			var prev_text := _file_text(RunStore.SCHEMA + 5, 1, {"run_id": "future"})
			var ok: bool = true
			if fail_kind == "newer_prev":
				_write(path + ".prev", prev_text)
			else:
				ok = DirAccess.make_dir_absolute(blk) == OK
			var bs := RunStore.new(path)
			ok = ok and bs.replace({"run_id": "next"}) == RunStore.REFUSED_BACKUP and bs.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and _bytes_equal(path, prior)
			if fail_kind == "newer_prev":
				ok = ok and _bytes_equal(path + ".prev", prev_text)
			else:
				_tidy(blk)
			_case(ok, "backup failure=%s blocks overwrite" % fail_kind)
	_finish("Bound new-run transition rejects stale callbacks, races and backup failures", 16)


func _spent_lives_and_unloaded() -> void:
	for gen in [0, 1, 9]:
		for kind in ["named", "legacy", "tombstone"]:
			var path := _dir + "unloaded_%s_%d" % [kind, gen]
			var text := _tomb_text(RunStore.SCHEMA, gen) if kind == "tombstone" else _file_text(RunStore.SCHEMA, gen, {"run_id": "current", "death_save_spent": true} if kind == "named" else {"stage": 2, "death_save_spent": true})
			_write(path, text)
			var u := RunStore.new(path)
			var ok: bool = u.save({"run_id": "next"}) == RunStore.REFUSED_ENDED and u.save({"run_id": "current"}) == RunStore.REFUSED_ENDED and u.save({"stage": 3}) == RunStore.REFUSED_ENDED and not u.clear()
			_case(ok and _bytes_equal(path, text), "unloaded vs %s gen=%d" % [kind, gen])
	for disk_gen in [0, 1, 2, 5]:
		var path := _dir + "lives_%d" % disk_gen
		var s := RunStore.new(path)
		var ok: bool = s.save({"run_id": "same", "retries_spent": {"1": 1}, "death_save_spent": false}) == "" and s.save({"run_id": "same", "retries_spent": {"1": 1}, "death_save_spent": false}) == ""
		_write(path, _file_text(RunStore.SCHEMA, disk_gen, {"run_id": "same", "retries_spent": {"1": 4, "2": 2}, "death_save_spent": true, "worlds_cleared": [1, 2]}))
		ok = ok and s.save({"run_id": "same", "retries_spent": {"1": 2}, "death_save_spent": false, "worlds_cleared": [1]}) == ""
		var after := RunStore.new(path).load()
		ok = ok and s.generation() == maxi(2, disk_gen) + 1 and bool(after.get("death_save_spent", false)) and after.get("retries_spent") == {"1": 4, "2": 2} and (after.get("worlds_cleared", []) as Array).has(1) and (after.get("worlds_cleared", []) as Array).has(2)
		ok = ok and s.replace({"run_id": "same", "retries_spent": {"1": 0}, "death_save_spent": false}) == ""
		var after2 := RunStore.new(path).load()
		_case(ok and bool(after2.get("death_save_spent", false)) and after2.get("retries_spent") == {"1": 4, "2": 2}, "same-run lives gen=%d" % disk_gen)
	_finish("Unloaded handles never clobber slots and same-run spent lives never regress", 13)


func _legacy_and_nonfinite() -> void:
	_case(RunStore.merge({"run_id": "next"}, {"death_save_spent": true, "retries_spent": {"1": 5}}) == {"run_id": "next"}, "named ignores ID-less merge")
	_case(RunStore.merge({"stage": 1}, {"run_id": "old", "death_save_spent": true, "retries_spent": {"1": 5}}) == {"stage": 1}, "ID-less ignores named merge")
	var lm := RunStore.merge({"retries_spent": {"1": 1}}, {"retries_spent": {"1": 5}, "death_save_spent": true})
	_case(lm.get("retries_spent") == {"1": 5} and bool(lm.get("death_save_spent", false)), "two ID-less legacy docs merge")
	for gen in [0, 1, 3, 7]:
		var p1 := _dir + "leg_named_%d" % gen
		_write(p1, _file_text(RunStore.SCHEMA, 2, {"stage": 2, "death_save_spent": true}))
		var leg := RunStore.new(p1)
		var ok1: bool = int(leg.load().get("stage", 0)) == 2
		var named_b := _file_text(RunStore.SCHEMA, gen, {"run_id": "next", "stage": 1})
		_write(p1, named_b)
		_case(ok1 and leg.save({"stage": 3}) == RunStore.REFUSED_ENDED and not leg.clear() and _bytes_equal(p1, named_b), "legacy vs named gen=%d" % gen)
		var p2 := _dir + "named_leg_%d" % gen
		var named := RunStore.new(p2)
		var ok2: bool = named.save({"run_id": "prior"}) == "" and named.save({"run_id": "prior"}) == ""
		var leg_b := _file_text(RunStore.SCHEMA, gen, {"stage": 2, "retries_spent": {"1": 1}})
		_write(p2, leg_b)
		_case(ok2 and named.save({"run_id": "prior"}) == RunStore.REFUSED_ENDED and not named.clear() and _bytes_equal(p2, leg_b), "named vs legacy gen=%d" % gen)
	var lp := _dir + "leg_life"
	_write(lp, _file_text(RunStore.SCHEMA, 2, {"stage": 2, "death_save_spent": true, "retries_spent": {"1": 3}}))
	var la := RunStore.new(lp)
	var lok: bool = int(la.load().get("stage", 0)) == 2
	var foreign := _file_text(RunStore.SCHEMA, 2, {"stage": 9, "retries_spent": {"1": 0}})
	_write(lp, foreign)
	lok = lok and not la.clear() and la.save({"stage": 3}) == RunStore.REFUSED_ENDED and _bytes_equal(lp, foreign)
	var lnp := _dir + "leg_new"
	var spent_leg := _file_text(RunStore.SCHEMA, 3, {"stage": 4, "death_save_spent": true, "retries_spent": {"1": 6}})
	_write(lnp, spent_leg)
	var fresh := RunStore.new(lnp)
	lok = lok and fresh.replace({"run_id": "next", "stage": 1}) == "" and _bytes_equal(lnp + ".prev", spent_leg)
	var after_leg := RunStore.new(lnp).load()
	lok = lok and after_leg.get("run_id") == "next" and not bool(after_leg.get("death_save_spent", false)) and after_leg.get("retries_spent", {}).is_empty() and fresh.generation() == 4
	var lcp := _dir + "leg_clr"
	_write(lcp, _file_text(RunStore.SCHEMA, 1, {"stage": 2}))
	var lc := RunStore.new(lcp)
	lok = lok and int(lc.load().get("stage", 0)) == 2 and lc.clear() and not lc.clear() and lc.save({"stage": 3}) == RunStore.REFUSED_ENDED and lc.save({"run_id": "next", "stage": 1}) == RunStore.REFUSED_ENDED and lc.replace({"run_id": "next", "stage": 1}) == "" and lc.generation() == 3
	_case(lok, "legacy lifecycle and explicit new run")
	var v0p := _dir + "v0_sparse"
	_write(v0p, '{"schema":0,"run":{"stage":3,"retries_spent":[[1,2],[2,1]]}}')
	var slp := _dir + "schemaless"
	_write(slp, '{"run":{"stage":2}}')
	var v0t := _dir + "v0_tomb"
	var v0t_txt := '{"schema":0,"generation":4,"ended":true}'
	_write(v0t, v0t_txt)
	var v0ts := RunStore.new(v0t)
	_case(RunStore.new(v0p).load().get("retries_spent") == {"1": 2, "2": 1} and int(RunStore.new(slp).load().get("stage", 0)) == 2
		and v0ts.load().is_empty() and v0ts.refusal == RunStore.REFUSED_ENDED and v0ts.generation() == 4 and _bytes_equal(v0t, v0t_txt), "sparse legacy v0, schemaless and v0 tombstone load cleanly")
	var corrupt := [
		"{}", '{"schema":0}', '{"schema":0,"run":"bad"}', '{"schema":0,"run":{}}', '{"schema":1,"generation":1,"run":{}}',
		'{"schema":0,"generation":"bad","run":{"run_id":"a"}}', '{"schema":0,"run":{"run_id":"a","retries_spent":[[1,"bad"]]}}',
		'{"schema":0,"run":{"run_id":"a","retries_spent":[[1]]}}', '{"schema":1,"generation":-1,"run":{"run_id":"a"}}',
		'{"schema":1,"generation":1.5,"run":{"run_id":"a"}}', '{"schema":1.5,"generation":1,"run":{"run_id":"a"}}',
		'{"schema":1,"ended":"true"}', '{"schema":1,"ended":true,"run":{"run_id":"a"}}', '{"schema":1,"generation":1,"run":{"run_id":123}}',
		'{"schema":1,"generation":1e309,"run":{"run_id":"a"}}', '{"schema":1,"generation":-1e310,"run":{"run_id":"a"}}',
		'{"schema":1,"generation":1e309,"ended":true}', '{"schema":1e309,"generation":1,"run":{"run_id":"a"}}',
		'{"schema":-1e310,"generation":1,"run":{"run_id":"a"}}', '{"schema":1,"generation":1e20,"run":{"run_id":"a"}}',
		'{"schema":0,"run":{"run_id":"a","retries_spent":[[1,1e309]]}}',
	]
	for idx in corrupt.size():
		var raw: String = corrupt[idx]
		var path := _dir + "bad_%d" % idx
		_write(path, raw)
		var st := RunStore.new(path)
		var ok: bool = st.save({"run_id": "next"}) == RunStore.REFUSED_CHANGED and not st.clear() and _bytes_equal(path, raw)
		ok = ok and st.replace({"run_id": "next"}) == RunStore.REFUSED_CHANGED and _bytes_equal(path, raw)
		_case(ok and st.load().is_empty() and st.refusal == RunStore.REFUSED_CHANGED and not FileAccess.file_exists(path) and _bytes_equal(path + ".bad", raw), "corrupt[%d]=%s" % [idx, raw])
	var dshape := {"camp": SafeStore.DICT}
	var nf_ok: bool = SafeStore.parse('{"camp":{"skee_best":1e309}}', TYPE_DICTIONARY, dshape) == null and SafeStore.parse('{"camp":{"nested":[-1e310]}}', TYPE_DICTIONARY, dshape) == null
	nf_ok = nf_ok and not SafeStore.shape_ok({"camp": {"skee_best": INF}}, dshape) and not SafeStore.shape_ok({"camp": {"skee_best": NAN}}, dshape) and SafeStore.shape_ok({"camp": {"trial": null, "best": 42}}, dshape)
	_case(nf_ok, "SafeStore DICT and parse reject nonfinite while keeping finite dicts")
	_finish("Sparse legacy is preserved while corruption and nonfinite JSON are refused intact", 35)


func _probe_disk(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"state": "missing", "gen": 0, "run": {}, "id": "", "bytes": PackedByteArray()}
	var bytes := FileAccess.get_file_as_bytes(path)
	var parsed = SafeStore.parse(bytes.get_string_from_utf8(), TYPE_DICTIONARY)
	if parsed == null:
		return {"state": "bad", "gen": -1, "run": {}, "id": "", "bytes": bytes}
	if bool(parsed.get("ended", false)) and not parsed.has("run"):
		return {"state": "tombstone", "gen": int(parsed.get("generation", 0)), "run": {}, "id": "", "bytes": bytes}
	var run: Dictionary = parsed.get("run", {}) if parsed.get("run") is Dictionary else {}
	return {"state": "ok", "gen": int(parsed.get("generation", 0)), "run": run, "id": String(run["run_id"]) if run.get("run_id") is String else "", "bytes": bytes}


func _check_spent(ever: Dictionary, id: String, run: Dictionary) -> bool:
	var spent: Dictionary = run.get("retries_spent", {}) if run.get("retries_spent") is Dictionary else {}
	var r1 := int(spent.get("1", 0))
	var ds := bool(run.get("death_save_spent", false))
	var worlds: Array = run.get("worlds_cleared", []) if run.get("worlds_cleared") is Array else []
	var cur: Dictionary = ever.get(id, {"ds": false, "r1": 0, "w": []})
	if (bool(cur["ds"]) and not ds) or r1 < int(cur["r1"]) or (cur["w"] as Array).any(func(w): return not worlds.any(func(v): return int(v) == int(w))):
		return false
	cur["ds"] = bool(cur["ds"]) or ds
	cur["r1"] = maxi(int(cur["r1"]), r1)
	for w in worlds:
		if not (cur["w"] as Array).has(int(w)):
			(cur["w"] as Array).append(int(w))
	ever[id] = cur
	return true


func _reject_unsafe_updates() -> void:
	var prior := _file_text(1, 2, {"run_id": "A", "stage": 1})
	var broken := [{"run_id": "A", "retries_spent": {1.0: 1}},
		{"run_id": "A", "stage": INF}, {"run_id": "A", "retries_spent": {"1": 0.5}},
		{"run_id": "A", "worlds_cleared": [1, "bad"]}, {"run_id": "A", "death_save_spent": "yes"},
		{"run_id": "A", "retries_spent": {"1": -1}}, {"run_id": "A", "worlds_cleared": [-1]},
		{"run_id": "A", "retries_spent": {"9".repeat(32): 1}}, {"run_id": "A", "retries_spent": {"-1": 0}}]
	for i in broken.size():
		var path := _dir + "invalid_update_%d" % i
		_write(path, prior)
		var store := RunStore.new(path)
		store.load()
		_case(store.save(broken[i]) == RunStore.REFUSED_WRITE and _bytes_equal(path, prior) and store.generation() == 2,
			"bad update %d" % i)
	var limit := _file_text(1, 9007199254740991, {"run_id": "A"})
	for op in ["save", "clear", "restore"]:
		var path: String = _dir + "max_gen_" + op
		_write(path, limit)
		_write(path + ".prev", prior)
		var store := RunStore.new(path)
		var held := store.load()
		var refused := false
		match op:
			"save": refused = store.save(held) == RunStore.REFUSED_WRITE
			"clear": refused = not store.clear()
			"restore": refused = not store.restore_prev()
		_case(not held.is_empty() and refused and _bytes_equal(path, limit) and _bytes_equal(path + ".prev", prior), op)
	var path := _dir + "foreign_legacy"
	_write(path, _file_text(1, 1, {"stage": 1}))
	var old := RunStore.new(path)
	old.load()
	var replacement := _file_text(1, 12, {"stage": 9})
	_write(path, replacement)
	_case(old.save({"stage": 2}) == RunStore.REFUSED_ENDED and _bytes_equal(path, replacement), "different ID-less run")
	_finish("A refused update preserves both saves down to the last byte", broken.size() + 4)


func _restart_ownership() -> void:
	var current := {"run_id": "mine", "stage": 3, "death_save_spent": true}
	for generation in [0, 1, 9]:
		var path := _dir + "restart_%s" % generation
		_write(path, _file_text(1, generation, current))
		var owner := RunStore.new(path)
		var ready := not owner.load().is_empty() and owner.clear()
		var ended := _bytes_raw(path)
		var fresh := RunStore.new(path)
		_case(ready and fresh.load().is_empty() and fresh.save(current) == RunStore.REFUSED_ENDED
			and fresh.replace(current) == RunStore.REFUSED_ENDED and ended == _bytes_raw(path)
			and fresh.replace({"run_id": "new"}) == "", "ended at generation %s" % generation)
		_write(path, _file_text(1, 0, {"stage": 1, "parts": ["spare_frame"]}))
		var legacy := fresh.load()
		_case(legacy.get("stage") == 1 and legacy.get("parts") == ["spare_frame"]
			and not legacy.has("run_id"), "foreign legacy slot at generation %s" % generation)
		var stale := RunStore.new(path)
		var active := RunStore.new(path)
		_write(path, _file_text(1, generation, {"run_id": "mine"}))
		stale.load()
		active.load()
		var spent := active.save(current) == "" and active.replace({"run_id": "second"}) == ""
		var backup := _bytes_raw(path + ".prev")
		_write(path, "{truncated")
		_case(active.load().get("run_id") == "second" and stale.save({"run_id": "mine"}) == RunStore.REFUSED_ENDED
			and RunStore.new(path).load().get("run_id") == "second" and backup == _bytes_raw(path + ".prev"),
			"the copy brings back the new run, never the old one, at generation %s" % generation)
		# Without the copy, as an older game left it.
		DirAccess.remove_absolute(path + ".bak")
		_write(path, "{truncated")
		active.load()
		_case(spent and stale.save({"run_id": "mine"}) == RunStore.REFUSED_ENDED
			and not FileAccess.file_exists(path) and backup == _bytes_raw(path + ".prev"),
			"quarantine cannot refund the old run at generation %s" % generation)
		_write(path, _file_text(1, generation, current))
		active.load()
		active.clear()
		var restarted := RunStore.new(path)
		restarted.load()
		_write(path, _file_text(1, generation + 2, {"run_id": "other"}))
		_write(path + ".prev", _file_text(1, generation, current))
		_case(not restarted.restore_prev() and RunStore.new(path).load().get("run_id") == "other",
			"a loaded tombstone rejects its backup at generation %s" % generation)
	_finish("After restart only a deliberate new run replaces a tombstone, and legacy saves keep their identity", 15)


func _generated_sequences() -> void:
	for seed_i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x5A7E0001 + seed_i * 7919
		var path := _dir + "seq_%d" % seed_i
		var writers: Array = [RunStore.new(path), RunStore.new(path), RunStore.new(path)]
		var w_kind: Array[String] = ["unloaded", "unloaded", "unloaded"]
		var w_id: Array[String] = ["", "", ""]
		var ever_spent := {}
		var cleared_ids := {}
		var seq := 0
		var trace: Array[String] = []
		var ok := true
		for _step in 16:
			var wi := rng.randi_range(0, 2)
			var w: RunStore = writers[wi]
			var before := _probe_disk(path)
			var prev_before := _bytes_raw(path + ".prev")
			var gen_before := w.generation()
			var op := rng.randi_range(0, 9)
			var mutated := false
			var ext := false
			if op == 0:
				var got := w.load()
				trace.append("w%d.load" % wi)
				w_kind[wi] = "empty" if before["state"] == "missing" else ("tomb" if before["state"] == "tombstone" else "run")
				w_id[wi] = String(got.get("run_id", "")) if before["state"] == "ok" else ""
			elif op <= 2:
				var tid: String = w_id[wi]
				if tid.is_empty():
					seq += 1
					tid = "r%d_%d" % [seed_i, seq]
				var err := w.save({"run_id": tid, "stage": rng.randi_range(1, 5), "death_save_spent": (op == 1 and rng.randf() < 0.5),
					"retries_spent": {"1": rng.randi_range(0, 4) if op == 1 else 0}, "worlds_cleared": [1] if (op == 1 and rng.randf() < 0.4) else []})
				trace.append("w%d.save(%s)=%s" % [wi, tid, err])
				if before["state"] == "ok" and (w_kind[wi] != "run" or w_id[wi] != String(before["id"]) or w_id[wi] != tid):
					ok = ok and err == RunStore.REFUSED_ENDED and _probe_disk(path)["bytes"] == before["bytes"]
				if err == "":
					mutated = true
					w_kind[wi] = "run"
					w_id[wi] = tid
			elif op == 3:
				seq += 1
				var fresh_id := "r%d_%d" % [seed_i, seq]
				var err := w.replace({"run_id": fresh_id, "stage": 1, "death_save_spent": false, "retries_spent": {"1": 0}})
				trace.append("w%d.new(%s)=%s" % [wi, fresh_id, err])
				var now := _probe_disk(path)
				ok = ok and err == "" and now["id"] == fresh_id and not bool((now["run"] as Dictionary).get("death_save_spent", false))
				if err == "":
					mutated = true
					w_kind[wi] = "run"
					w_id[wi] = fresh_id
			elif op == 4:
				seq += 1
				var wrong_id := String(before["id"]) if (rng.randf() < 0.5 and not String(before["id"]).is_empty()) else "rogue_%d" % seq
				var err := w.save({"run_id": wrong_id, "stage": 1, "death_save_spent": false})
				trace.append("w%d.stale(%s)=%s" % [wi, wrong_id, err])
				var owns_same: bool = before["state"] == "ok" and w_kind[wi] == "run" and w_id[wi] == String(before["id"]) and w_id[wi] == wrong_id
				var can_claim_empty: bool = before["state"] == "missing" and w_kind[wi] in ["unloaded", "empty"]
				if not (owns_same or can_claim_empty):
					ok = ok and err == RunStore.REFUSED_ENDED and _probe_disk(path)["bytes"] == before["bytes"]
				elif err == "":
					mutated = true
					w_kind[wi] = "run"
					w_id[wi] = wrong_id
			elif op == 5:
				var cleared := w.clear()
				trace.append("w%d.clear=%s" % [wi, str(cleared)])
				if before["state"] == "tombstone" or (before["state"] == "ok" and (w_kind[wi] != "run" or w_id[wi] != String(before["id"]) or int(before["gen"]) > gen_before)):
					ok = ok and not cleared and _probe_disk(path)["bytes"] == before["bytes"]
				if cleared:
					if before["state"] == "ok":
						mutated = true
						if not String(before["id"]).is_empty():
							cleared_ids[before["id"]] = true
						w_kind[wi] = "cleared"
					else:
						w_kind[wi] = "empty"
						w_id[wi] = ""
			elif op == 6:
				var prev_info := _probe_disk(path + ".prev")
				var restored := w.restore_prev()
				trace.append("w%d.restore=%s" % [wi, str(restored)])
				ok = ok and restored == (prev_info["state"] == "ok")
				if restored:
					mutated = true
					w_kind[wi] = "run"
					w_id[wi] = String(prev_info["id"])
				else:
					ok = ok and _probe_disk(path)["bytes"] == before["bytes"]
			elif op == 7:
				var blk := SafeStore.tmp_path(path)
				ok = ok and DirAccess.make_dir_absolute(blk) == OK
				var err := w.save({"run_id": w_id[wi] if not w_id[wi].is_empty() else "fail_id", "stage": 1})
				_tidy(blk)
				trace.append("w%d.fail=%s" % [wi, err])
				ok = ok and err != "" and _probe_disk(path)["bytes"] == before["bytes"] and _bytes_raw(path + ".prev") == prev_before and w.generation() == gen_before
			elif op == 8:
				ext = true
				var ext_gen: int = 0 if rng.randf() < 0.5 else int(before["gen"])
				seq += 1
				var ext_doc := {"run_id": "ext%d_%d" % [seed_i, seq], "stage": 1} if rng.randf() < 0.5 else {"stage": 2, "death_save_spent": true, "retries_spent": {"1": 3}}
				_write(path, _file_text(RunStore.SCHEMA, ext_gen, ext_doc))
				trace.append("ext(%s,g%d)" % [ext_doc.get("run_id", "leg"), ext_gen])
			else:
				writers[wi] = RunStore.new(path)
				w_kind[wi] = "unloaded"
				w_id[wi] = ""
				trace.append("w%d.fresh" % wi)
			var after := _probe_disk(path)
			if mutated:
				ok = ok and after["state"] != "bad" and int(after["gen"]) > int(before["gen"]) and w.generation() == int(after["gen"])
			if after["state"] == "ok" and not String(after["id"]).is_empty():
				ok = ok and (ext or (not cleared_ids.has(after["id"]) and _check_spent(ever_spent, String(after["id"]), after["run"])))
				if ext:
					_check_spent(ever_spent, String(after["id"]), after["run"])
			ok = ok and not FileAccess.file_exists(SafeStore.tmp_path(path + ".prev")) and not FileAccess.file_exists(SafeStore.tmp_path(path))
			if not ok:
				break
		_case(ok, "seed=%d trace=%s" % [seed_i, " -> ".join(trace)])
	_finish("Generated multi-writer sequences preserve ownership, monotonicity and spent lives", 40)
