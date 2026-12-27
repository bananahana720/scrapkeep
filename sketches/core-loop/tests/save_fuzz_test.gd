extends SceneTree
# smoke: timeout=120s

# Damages every save file the way a crash, a full disk or a bad sector does and loads it again. What the last finished
# save held must come back, the game must go on saving, and no script may fail over what it reads.
#   bytes   cuts, zeroed ends, flipped and swapped bytes in the file itself; the copy beside it is whole
#   stuck   the copy cannot be put back, or both files are damaged
#   ends    a run that has ended stays ended, whichever of the two files is damaged
#   types   a run document that parses but holds a wrong value anywhere: refused, or taken without a script error
#   old     saves from before the copy existed, and saves of older schemas
#   kill    another engine saves without pause and is killed: nothing it had finished is lost
# PLANT --plant-no-copy -> [run in park: the last save comes back], [profile: the last save comes back]
# --plant-script-error shows that a script error is noticed; the runner of plants takes no script error, so by hand.
# --rounds=N repeats the drawn damage N times as often (a night takes 40), --seed=N draws other damage.

const T := preload("res://tests/support/t.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const RunState := preload("res://src/core/run_state.gd")
const RunStore := preload("res://src/core/run_store.gd")
const Profile := preload("res://src/core/profile.gd")
const Codex := preload("res://src/core/codex.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const COPY := ".bak"
const RUN_ID := "1760000000-004242"
const WRONG := [null, true, -1, 0, 0.5, 1.0e300, "", "x", [], [null], {}, {"x": null}]


class Trap extends Logger:
	var lines := PackedStringArray()
	var _mutex := Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool,
			type: int, traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_SCRIPT:
			return
		var at := "%s:%d" % [file, line]
		if not traces.is_empty() and traces[0].get_frame_count() > 0:
			at = "%s:%d" % [traces[0].get_frame_file(0), traces[0].get_frame_line(0)]
		_mutex.lock()
		lines.append("%s %s" % [at, rationale if rationale != "" else code])
		_mutex.unlock()


var _t := T.new("save_fuzz_test")
var _trap := Trap.new()
var _rng := RandomNumberGenerator.new()
var _dir := "user://save_fuzz/"
var _rounds := 1


func _initialize() -> void:
	_rounds = maxi(1, int(_word("--rounds="))) if _word("--rounds=") != "" else 1
	_rng.seed = int(_word("--seed=")) if _word("--seed=") != "" else 20261226
	OS.add_logger(_trap)
	for part: Array in [["bytes", _bytes], ["stuck", _stuck], ["ends", _ends], ["types", _types], ["old", _old], ["kill", _kill]]:
		_clear(_dir)
		DirAccess.make_dir_recursive_absolute(_dir)
		await part[1].call()
	_clear(_dir)
	OS.remove_logger(_trap)
	quit(_t.verdict())


func _word(flag: String) -> String:
	for word in OS.get_cmdline_user_args():
		if word.begins_with(flag):
			return word.trim_prefix(flag)
	return ""


# ---- the saves

func _run_doc(kind: String) -> Dictionary:
	var run := RunState.new(null)
	run.run_id = RUN_ID
	run.run_seed = 99
	run.world = 2
	run.stage = 4
	run.scrap = 31
	run.parts.assign(["plate", "coil"])
	run.retries_spent = {1: 2, 2: 1}
	run.curses = {"rust": {"stacks": 2, "source": "test", "tier": 1}}
	run.death_save_spent = kind == "spent death"
	run.snapshot(Vector3(1.5, 0.0, -2.0), Vector3(0, 0, -12), 0.5)
	# Between two parks and in an arena the saved document is that of a cleared park.
	var doc := run.to_cleared_doc(null, Vector3(0, 1, -20)) if kind == "arena" else run.to_entrance_doc()
	if kind == "arena":
		doc["landed"] = true
	doc["class_id"] = "runner_gunner"
	doc["codex_run"] = {"seen": ["a"], "found": ["b"]}
	doc["owed_picks"] = {"owed": 1, "opened": [1], "waiting": [4], "turned": true}
	return doc


# Every kind of file: write saves it twice, so that a copy has something to be older than; read loads it afresh and
# gives back what a player would have; more saves once more after a load.
func _kinds() -> Array:
	var kinds := []
	for kind in ["park", "arena", "spent death"]:
		kinds.append({"name": "run in " + kind, "file": "run.json",
			"write": func(dir: String) -> void:
				var store := RunStore.new(dir + "run.json")
				store.load()
				store.replace(_run_doc("park"))
				store.save(_run_doc(kind)),
			"read": func(dir: String) -> Variant: return RunStore.new(dir + "run.json").load(),
			"more": func(dir: String) -> bool:
				var store := RunStore.new(dir + "run.json")
				return store.save(store.load()) == ""})
	kinds.append({"name": "profile", "file": "profile.json",
		"write": func(dir: String) -> void:
			var profile := Profile.new(dir + "profile.json")
			profile.load_profile()
			profile.unlock_cosmetic("paint_a")
			profile.save()
			profile.unlock_cosmetic("paint_b")
			profile.camp_set("skee_best", 40)
			profile.save(),
		"read": func(dir: String) -> Variant:
			var profile := Profile.new(dir + "profile.json")
			profile.load_profile()
			return [profile.has_cosmetic("paint_a"), profile.has_cosmetic("paint_b"), profile.camp_get("skee_best", 0)],
		"more": func(dir: String) -> bool:
			var profile := Profile.new(dir + "profile.json")
			profile.load_profile()
			return profile.save()})
	kinds.append({"name": "codex", "file": "codex.json",
		"write": func(dir: String) -> void: _codex(dir, ["parting_shot", "second"]),
		"read": func(dir: String) -> Variant: return _codex(dir, []),
		"more": func(dir: String) -> bool: return "third" in _codex(dir, ["third"])})
	kinds.append({"name": "settings", "file": "settings.json",
		"write": func(dir: String) -> void:
			var settings := SettingsStore.new(dir)
			settings.set_volume("music", 0.25)
			settings.set_comfort("shake", 0.5),
		"read": func(dir: String) -> Variant:
			var settings := SettingsStore.new(dir)
			return [settings.volumes, settings.comfort],
		"more": func(dir: String) -> bool:
			var settings := SettingsStore.new(dir)
			settings.save()
			return settings.last_error == ""})
	kinds.append({"name": "hints seen", "file": "ui-profile.json",
		"write": func(dir: String) -> void:
			var hints := UiProfile.new(dir)
			hints.mark_seen("a")
			hints.mark_discovered("b"),
		"read": func(dir: String) -> Variant:
			var hints := UiProfile.new(dir)
			return [hints.seen("a"), hints.discovered("b")],
		"more": func(dir: String) -> bool:
			var hints := UiProfile.new(dir)
			hints.mark_seen("c")
			return UiProfile.new(dir).seen("c")})
	return kinds


func _codex(dir: String, marks: Array) -> Array:
	var events = GameEvents.new()
	var codex = Codex.new()
	codex.setup(events, null, null, dir)
	for id: String in marks:
		codex.declare({"id": id, "category": "build"})
		codex.mark_discovered(id)
	var known: Array = codex.discovered()
	codex.free()
	events.free()
	known.sort()
	return known


# ---- damage to the file itself

func _bytes() -> void:
	for kind: Dictionary in _kinds():
		var dir := _dir + String(kind.name).replace(" ", "_") + "/"
		DirAccess.make_dir_recursive_absolute(dir)
		kind.write.call(dir)
		var image := _image(dir)
		if T.plant_active("--plant-no-copy"):
			image.erase(kind.file + COPY)
		var whole: PackedByteArray = image[kind.file]
		var want = _plain(kind.read.call(dir))
		var lost := PackedStringArray()
		var stuck := PackedStringArray()
		var tried := 0
		var seen := _trap.lines.size()
		for damage: Array in _damages(whole):
			tried += 1
			_put_back(dir, image)
			_put(dir + kind.file, damage[1])
			var got = _plain(kind.read.call(dir))
			# Damage that still reads as a whole file of the right kind cannot be told from a save.
			if got != want and not _still_a_file(damage[1]):
				lost.append(damage[0])
			if tried % 8 == 0 and not kind.more.call(dir):
				stuck.append(damage[0])
		_t.check("%s: the last save comes back" % kind.name, lost.is_empty(), _some(lost, tried))
		_t.check("%s: and goes on being saved" % kind.name, stuck.is_empty(), _some(stuck, tried))
		_no_errors("%s: no script fails over it" % kind.name, seen)
		_put_back(dir, image)
		@warning_ignore("integer_division")
		_put(dir + kind.file, whole.slice(0, whole.size() / 2))
		kind.read.call(dir)
		@warning_ignore("integer_division")
		_t.check("%s: the damaged file is kept beside it" % kind.name,
			_bytes_of(dir, kind.file + ".bad") == whole.slice(0, whole.size() / 2))


func _damages(whole: PackedByteArray) -> Array:
	var out := [["empty", PackedByteArray()], ["all zero", _zeros(whole.size())], ["one byte", whole.slice(0, 1)]]
	var size := whole.size()
	for i in 24 * _rounds:
		var at := _rng.randi_range(1, size - 1)
		out.append(["cut at %d" % at, whole.slice(0, at)])
		var zeroed := whole.slice(0, at)
		zeroed.append_array(_zeros(size - at))
		out.append(["zero from %d" % at, zeroed])
		var flipped := whole.duplicate()
		for n in _rng.randi_range(1, 6):
			flipped[_rng.randi_range(0, size - 1)] = _rng.randi_range(0, 255)
		out.append(["bytes changed near %d" % at, flipped])
		var hole := whole.duplicate()
		for n in range(at, mini(size, at + 512)):
			hole[n] = 0
		out.append(["hole at %d" % at, hole])
		var twice := whole.duplicate()
		twice.append_array(whole.slice(at))
		out.append(["end from %d written twice" % at, twice])
	return out


func _still_a_file(bytes: PackedByteArray) -> bool:
	return SafeStore.parse(bytes.get_string_from_utf8(), TYPE_DICTIONARY) != null


# ---- the copy cannot be put back, or is damaged as well

func _stuck() -> void:
	for kind: Dictionary in _kinds():
		var dir := _dir + "stuck/"
		_clear(dir)
		DirAccess.make_dir_recursive_absolute(dir)
		kind.write.call(dir)
		var want = _plain(kind.read.call(dir))
		var path: String = dir + kind.file
		var half := FileAccess.get_file_as_bytes(path)
		@warning_ignore("integer_division")
		half = half.slice(0, half.size() / 2)
		_put(path, half)
		# A folder of that name stands in for a disk that takes no more: the save cannot be written.
		DirAccess.make_dir_recursive_absolute(SafeStore.tmp_path(path))
		kind.read.call(dir)
		kind.more.call(dir)
		DirAccess.remove_absolute(SafeStore.tmp_path(path))
		_t.check("%s: a copy that could not be put back is there the next time" % kind.name, _plain(kind.read.call(dir)) == want)

		var seen := _trap.lines.size()
		_put(path, half)
		_put(path + COPY, half)
		kind.read.call(dir)
		_t.check("%s: with both damaged the game starts anew and saves" % kind.name, kind.file == "run.json" or kind.more.call(dir))
		_no_errors("%s: and no script fails" % kind.name, seen)


# ---- a run that has ended

func _ends() -> void:
	var dir := _dir + "ends/"
	DirAccess.make_dir_recursive_absolute(dir)
	var store := RunStore.new(dir + "run.json")
	store.load()
	store.replace(_run_doc("park"))
	store.save(_run_doc("spent death"))
	store.load()
	var live := _image(dir)
	_t.check("the run ends", store.end_run())
	var image := _image(dir)
	var back := PackedStringArray()
	for file: String in image:
		for damage: Array in _damages(image[file]):
			if _still_a_file(damage[1]):
				continue
			_put_back(dir, image)
			_put(dir + file, damage[1])
			if not RunStore.new(dir + "run.json").load().is_empty():
				back.append("%s %s" % [file, damage[0]])
	_t.check("an ended run stays ended", back.is_empty(), _some(back, back.size()))

	# The file is damaged while the game runs. What the run then loses must not come back from the older copy.
	_put_back(dir, live)
	store = RunStore.new(dir + "run.json")
	store.load()
	_put(dir + "run.json", "{".to_utf8_buffer())
	_t.check("damaged in play: the run still ends", store.end_run(), store.last_error)
	_t.check("damaged in play: and stays ended", RunStore.new(dir + "run.json").load().is_empty())
	_clear(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	store = RunStore.new(dir + "run.json")
	store.load()
	store.replace(_run_doc("park"))
	_put(dir + "run.json", "{".to_utf8_buffer())
	_t.eq("damaged in play: a spent second life is saved", store.save(_run_doc("spent death")), "")
	_t.check("damaged in play: and stays spent", RunStore.new(dir + "run.json").load().get("death_save_spent") == true)

	live.erase("run.json")
	_put_back(dir, live)
	_t.check("a run whose file somebody deleted stays deleted",
		live.has("run.json" + COPY) and RunStore.new(dir + "run.json").load().is_empty())


# ---- a document that parses and holds something wrong

func _types() -> void:
	var seen := _trap.lines.size()
	if T.plant_active("--plant-script-error"):
		_first_of([])
	var taken := 0
	var refused := 0
	for kind in ["park", "arena"]:
		var good: Dictionary = JSON.parse_string(JSON.stringify(_run_doc(kind), "", true, true))
		_t.eq("the whole %s document is taken" % kind, RunState.validate_entrance_doc(good), "")
		var paths := []
		_paths(good, [], paths)
		for path: Array in paths:
			for wrong in WRONG:
				var doc := good.duplicate(true)
				_set_at(doc, path, wrong)
				var run := RunState.new(null)
				if run.from_entrance_doc(doc):
					taken += 1
					run.to_entrance_doc()
				else:
					refused += 1
	_t.check("wrong values are tried and refused", refused > 100 and taken > 0, "%d refused, %d taken" % [refused, taken])
	_no_errors("no script fails over a wrong value in the run", seen)

	seen = _trap.lines.size()
	var dir := _dir + "types/"
	DirAccess.make_dir_recursive_absolute(dir)
	for kind: Dictionary in _kinds():
		_clear(dir)
		DirAccess.make_dir_recursive_absolute(dir)
		kind.write.call(dir)
		var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + kind.file))
		var paths := []
		_paths(good, [], paths)
		for path: Array in paths:
			if kind.file == "run.json" and path.size() > 2:
				continue
			for wrong in WRONG:
				var doc := good.duplicate(true)
				_set_at(doc, path, wrong)
				_put(dir + kind.file, JSON.stringify(doc).to_utf8_buffer())
				kind.read.call(dir)
	_no_errors("nor over one in any other save", seen)


func _first_of(list: Array) -> Variant:
	return list[0]


func _paths(value: Variant, at: Array, out: Array) -> void:
	if not at.is_empty():
		out.append(at)
	if value is Dictionary:
		for key in value:
			_paths(value[key], at + [key], out)
	elif value is Array:
		for i in mini(value.size(), 2):
			_paths(value[i], at + [i], out)


func _set_at(doc: Variant, path: Array, value: Variant) -> void:
	for i in path.size() - 1:
		doc = doc[path[i]]
	doc[path.back()] = value


# ---- saves of earlier games

func _old() -> void:
	for kind: Dictionary in _kinds():
		var dir := _dir + "old/"
		_clear(dir)
		DirAccess.make_dir_recursive_absolute(dir)
		kind.write.call(dir)
		var want = _plain(kind.read.call(dir))
		var copy: String = dir + kind.file + COPY
		if FileAccess.file_exists(copy):
			DirAccess.remove_absolute(copy)
		_t.check("%s: a save without a copy loads" % kind.name, _plain(kind.read.call(dir)) == want)
		_t.check("%s: and has a copy after the next save" % kind.name,
			kind.more.call(dir) and _bytes_of(dir, kind.file + COPY) == _bytes_of(dir, kind.file))
	var old := _dir + "old_run.json"
	_put(old, FileAccess.get_file_as_bytes("res://tests/fixtures/run_v0.json"))
	var store := RunStore.new(old)
	var doc := store.load()
	_t.check("the oldest kind of run loads", not doc.is_empty(), store.last_error)
	_t.check("and saves", store.save(doc) == "", store.last_error)


# ---- a real kill

func _kill() -> void:
	var dir := _dir + "kill/"
	DirAccess.make_dir_recursive_absolute(dir)
	var lost := PackedStringArray()
	var saves := 0
	for i in _rounds:
		_clear(dir)
		DirAccess.make_dir_recursive_absolute(dir)
		_put(dir + "run_doc.json", JSON.stringify(_run_doc("park"), "", true, true).to_utf8_buffer())
		var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"-s", "res://tests/support/save_writer.gd", "--", "--writer=" + dir])
		# Somewhere in its first saves; where inside a save it dies is up to the machine.
		var wanted := _rng.randi_range(1, 60)
		for frame in 20000:
			if _acked(dir) >= wanted:
				break
			await process_frame
		# Returns once the other engine is gone.
		OS.kill(pid)
		var done := _acked(dir)
		saves += done
		var run := RunStore.new(dir + "run.json").load()
		var profile := Profile.new(dir + "profile.json")
		profile.load_profile()
		var scrap := int(run.get("scrap", -1))
		if done < 1 or scrap < done or scrap > done + 1 or int(run.get("kills", -1)) != scrap:
			lost.append("run: %d finished, %d there" % [done, scrap])
		if int(profile.camp_get("skee_best", -1)) < done:
			lost.append("profile: %d finished, %s there" % [done, profile.camp_get("skee_best", -1)])
		profile.lock_stale_s = 0.0
		if not profile.save():
			lost.append("profile: " + profile.last_error)
	_t.check("a killed game loses no finished save", lost.is_empty() and saves > 0, "%d saves; %s" % [saves, _some(lost, _rounds)])


func _acked(dir: String) -> int:
	return FileAccess.get_file_as_bytes(dir + "done").size() if FileAccess.file_exists(dir + "done") else 0


# ---- helpers

func _no_errors(label: String, from: int) -> void:
	var kinds := {}
	for line in _trap.lines.slice(from):
		kinds[line] = int(kinds.get(line, 0)) + 1
	_t.check(label, kinds.is_empty(), "" if kinds.is_empty() else "%d kinds: %s" % [kinds.size(), "\n  ".join(kinds.keys().slice(0, 12))])


# A number is a float once it has been through a file.
func _plain(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _some(names: PackedStringArray, of: int) -> String:
	return "" if names.is_empty() else "%d of %d: %s" % [names.size(), of, ", ".join(names.slice(0, 5))]


func _zeros(count: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(count)
	return out


func _image(dir: String) -> Dictionary:
	var out := {}
	for file in DirAccess.get_files_at(dir):
		out[file] = FileAccess.get_file_as_bytes(dir + file)
	return out


func _put_back(dir: String, image: Dictionary) -> void:
	for file in DirAccess.get_files_at(dir):
		if not image.has(file):
			DirAccess.remove_absolute(dir + file)
	for file: String in image:
		_put(dir + file, image[file])


func _put(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _bytes_of(dir: String, file: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(dir + file) if FileAccess.file_exists(dir + file) else PackedByteArray()


func _clear(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(sub) + "/")
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
