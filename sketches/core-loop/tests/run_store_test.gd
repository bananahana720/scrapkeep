extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const RunStore := preload("res://src/core/run_store.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://run_store_test/"
const FIXTURE := "res://tests/fixtures/run_v0.json"

var _t := T.new("run_store_test")
var _n := 0


func _path() -> String:
	_n += 1
	return "%sr%d.json" % [DIR, _n]


func _write(file_path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _bytes(file_path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(file_path)


func _doc() -> Dictionary:
	var r := RunState.new(null)
	r.run_id = "1760000000-004242"
	r.run_seed = 99
	r.world = 2
	r.stage = 4
	r.scrap = 31
	r.parts.assign(["plate", "coil"])
	r.retries_spent = {1: 2, 2: 1}
	r.snapshot(Vector3(1.5, 0.0, -2.0), Vector3(0, 0, -12), 0.5)
	return r.to_entrance_doc()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	_missing()
	_round_trip()
	_stale_save()
	_unreadable()
	_newer()
	_migration()
	_interrupted()
	_merge_case()
	quit(_t.verdict())


func _missing() -> void:
	var s := RunStore.new(_path())
	_t.check("missing file loads as no run", s.load().is_empty())
	_t.check("missing file is not a refusal", s.refusal == "")
	_t.check("clear with no file is fine", s.clear())


func _round_trip() -> void:
	var p := _path()
	var s := RunStore.new(p)
	var doc := _doc()
	var err := s.save(doc)
	_t.check("first save: " + s.last_error, err == "")
	_t.check("generation 1 after first save", s.generation() == 1)
	_t.check("second save counts", s.save(doc) == "" and s.generation() == 2)
	var t := RunStore.new(p)
	var got := t.load()
	_t.check("loaded generation", t.generation() == 2)
	var same: bool = got.keys() == JSON.parse_string(JSON.stringify(doc)).keys()
	for key in ["run_id", "scrap", "stage", "world", "parts", "entry_velocity"]:
		same = same and JSON.stringify(got[key]) == JSON.stringify(JSON.parse_string(JSON.stringify(doc))[key])
	_t.check("doc survives the file unchanged", same)
	var back := RunState.new(null)
	_t.check("loaded doc passes RunState", back.from_entrance_doc(got))
	_t.check("RunState fields back", back.world == 2 and back.stage == 4 and back.retries_spent == {1: 2, 2: 1})
	_t.check("clear leaves a tombstone", t.clear() and FileAccess.file_exists(p))
	_t.check("no run after clear", t.load().is_empty())
	_t.check("a new run saves over the tombstone", t.save(doc) == "" and not RunStore.new(p).load().is_empty())


func _stale_save() -> void:
	var p := _path()
	var a := RunStore.new(p)
	a.save(_doc())
	a.save(_doc())
	_t.check("A saves generation 3", a.save(_doc()) == "" and a.generation() == 3)
	var b := RunStore.new(p)
	b.load()
	_t.check("B clears the run", b.clear())
	var late := a.save(_doc())
	_t.check("A's stale save is refused as run_ended, got '%s'" % late, late == RunStore.REFUSED_ENDED)
	_t.check("load shows no run after the stale save", RunStore.new(p).load().is_empty())


func _unreadable() -> void:
	var p := _path()
	var junk := "{half a sav".to_utf8_buffer()
	_write(p, junk)
	var s := RunStore.new(p)
	_t.check("unreadable loads as no run", s.load().is_empty())
	_t.check("unreadable file moved off the path", not FileAccess.file_exists(p))
	_t.check("one .bad keeps the original bytes", FileAccess.file_exists(p + ".bad") and _bytes(p + ".bad") == junk)
	_t.check("unreadable is named changed_on_disk: " + s.refusal, s.refusal == RunStore.REFUSED_CHANGED)
	var err := s.save(_doc())
	_t.check("next save proceeds: " + s.last_error, err == "")
	_t.check("the save clears the load's refusal", s.refusal == "")
	_t.check(".bad untouched by the save", _bytes(p + ".bad") == junk)


func _newer() -> void:
	var p := _path()
	var future := '{"schema": 9, "generation": 4, "run": {"x": 1}}'.to_utf8_buffer()
	_write(p, future)
	var s := RunStore.new(p)
	_t.check("newer schema loads as no run", s.load().is_empty())
	_t.check("refusal is named", s.refusal == RunStore.REFUSED_NEWER)
	_t.check("save refuses with the named cause", s.save(_doc()) == RunStore.REFUSED_NEWER)
	_t.check("newer file byte-identical", _bytes(p) == future)
	_t.check("error names the cause", s.last_error.contains("newer"))
	_t.check("clear lifts it", s.clear() and not FileAccess.file_exists(p))
	_t.check("save works after clear", s.save(_doc()) == "")


func _migration() -> void:
	var p := _path()
	var old := FileAccess.get_file_as_bytes(FIXTURE)
	_t.check("fixture present", old.size() > 0)
	_write(p, old)
	var s := RunStore.new(p)
	var got := s.load()
	_t.check("v0 pairs become the string map: %s" % [got.get("retries_spent")], got.get("retries_spent") == {"1": 2, "2": 1})
	_t.check("v0 fields kept", got.get("stage") == 5 or got.get("stage") == 5.0)
	_t.check("load alone does not touch the file", _bytes(p) == old)
	var err := s.save(got)
	_t.check("save after migration: " + s.last_error, err == "")
	_t.check(".v0 backup holds the old bytes", _bytes(p + ".v0") == old)
	var parsed = JSON.parse_string(_bytes(p).get_string_from_utf8())
	_t.check("file is v1 now", parsed["schema"] == 1 and int(parsed["generation"]) == 1)
	_t.check("v1 reloads the same", JSON.stringify(RunStore.new(p).load()) == JSON.stringify(got))


func _interrupted() -> void:
	var p := _path()
	var s := RunStore.new(p)
	_t.check("seed save", s.save(_doc()) == "")
	var whole := _bytes(p)
	var tmp := SafeStore.tmp_path(p)
	DirAccess.make_dir_recursive_absolute(tmp)
	var changed := _doc()
	changed["scrap"] = 500
	_t.check("interrupted write reports write_failed", s.save(changed) == RunStore.REFUSED_WRITE)
	DirAccess.remove_absolute(tmp)
	_t.check("old file whole", _bytes(p) == whole)
	for name in DirAccess.get_files_at(DIR):
		_t.check("no stray .tmp: " + name, not name.ends_with(".tmp"))
	_t.check("generation not advanced by the failed save: %d" % s.generation(), s.generation() == 1)
	_t.check("retry after the failure works", s.save(changed) == "")


func _merge_case() -> void:
	var p := _path()
	var a := RunStore.new(p)
	var base := _doc()
	base["ended"] = false
	base["worlds_cleared"] = [1]
	_t.check("a saves", a.save(base) == "")
	a.load()
	var b := RunStore.new(p)
	b.load()
	var theirs := _doc()
	theirs["retries_spent"] = {"1": 5, "2": 1}
	theirs["ended"] = true
	theirs["worlds_cleared"] = [1, 2]
	_t.check("b advances the file twice", b.save(theirs) == "" and b.save(theirs) == "")
	var ours := _doc()
	ours["retries_spent"] = {"1": 3, "2": 4}
	ours["ended"] = false
	ours["worlds_cleared"] = [1]
	var err := a.save(ours)
	_t.check("stale a saves: " + a.last_error, err == "")
	var got := RunStore.new(p).load()
	_t.check("larger retries per world: %s" % [got["retries_spent"]], got["retries_spent"] == {"1": 5, "2": 4})
	_t.check("ended never goes back to false", got["ended"] == true)
	_t.check("cleared worlds kept", got["worlds_cleared"].has(1) and got["worlds_cleared"].has(2))
	var spent_doc := _doc()
	spent_doc["death_save_spent"] = true
	var unspent_doc := _doc()
	unspent_doc["death_save_spent"] = false
	_t.check("death_save_spent: spent theirs onto unspent ours stays true", RunStore.merge(unspent_doc, spent_doc).get("death_save_spent", false) == true)
	_t.check("death_save_spent: unspent theirs onto spent ours stays true", RunStore.merge(spent_doc, unspent_doc).get("death_save_spent", false) == true)
	var c := RunStore.new(p)
	var held := c.load()
	held["retries_spent"] = {"1": 9, "2": 0}
	c.save(held)
	var stale := JSON.stringify({"schema": 1, "generation": 1, "run": {"retries_spent": {"1": 1, "2": 7}, "ended": true}})
	_write(p, stale.to_utf8_buffer())
	var merged := c.load()
	_t.check("load merges a lower generation: %s" % [merged], merged["retries_spent"] == {"1": 9, "2": 7} and merged["ended"] == true)
