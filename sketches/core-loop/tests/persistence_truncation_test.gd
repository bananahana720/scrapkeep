extends SceneTree

# A user file cut short mid-save must never be replaced by an empty store: the loader
# keeps the unreadable file as a .bad copy, and saves go through a temp file and rename.

const Profile := preload("res://src/core/profile.gd")
const RunStore := preload("res://src/core/run_store.gd")
const Codex := preload("res://src/core/codex.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const SettingsStore := preload("res://src/ui/settings_store.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const Ceremony := preload("res://src/presentation/reward_ceremony.gd")

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FAIL: ", what)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _bad_copies(dir: String, file: String) -> Array:
	var out := []
	for name in DirAccess.get_files_at(dir):
		if name.begins_with(file + ".bad"):
			out.append(dir.path_join(name))
	return out


func _expect_kept(dir: String, file: String, original: String, label: String) -> void:
	var bad := _bad_copies(dir, file)
	_check(bad.size() == 1, "%s: one .bad copy kept (got %d)" % [label, bad.size()])
	if bad.size() == 1:
		_check(FileAccess.get_file_as_string(bad[0]) == original, "%s: .bad holds the original bytes" % label)
	_check(JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(file))) != null, "%s: rewritten file parses" % label)
	for name in DirAccess.get_files_at(dir):
		_check(not name.ends_with(".tmp"), "%s: no leftover temp file (%s)" % [label, name])

# A directory nothing can be renamed in, so a load cannot move its file aside. Mode 555 does
# it for a normal user; root ignores the mode, so the immutable flag does it there (chattr
# refuses for a normal user and the mode stands alone).
func _lock_dir(real: String) -> void:
	OS.execute("chmod", ["555", real])
	OS.execute("chattr", ["+i", real])


func _unlock_dir(real: String) -> void:
	OS.execute("chattr", ["-i", real])
	OS.execute("chmod", ["755", real])

var _case_n := 0


func _fresh_dir(text_file: String, text: String) -> String:
	_case_n += 1
	var dir := "user://persist-trunc-%d-case%d" % [OS.get_process_id(), _case_n]
	DirAccess.make_dir_recursive_absolute(dir)
	_write(dir.path_join(text_file), text)
	return dir


func _wrong_typed() -> void:
	var codex_cases := [
		'{"discovered": null, "found": ["ice bridge"], "found_categories": {"ice bridge": "world"}}',
		'{"discovered": ["a"], "found": null, "found_categories": {"a": "world"}}',
		'{"discovered": "ab", "found": ["x"]}',
		'{"discovered": ["a"], "found": ["x"], "found_categories": ["x"]}',
		'{"discovered": [1], "found": ["x"]}',
	]
	for i in codex_cases.size():
		var dir := _fresh_dir("codex.json", codex_cases[i])
		var events = GameEvents.new()
		var codex = Codex.new()
		codex.setup(events, null, null, dir)
		codex.declare({"id": "parting_shot", "category": "build"})
		codex.mark_discovered("parting_shot")
		_expect_kept(dir, "codex.json", codex_cases[i], "codex wrong-typed %d" % i)
		events.free()
		codex.free()

	var settings_cases := [
		'{"volumes": {"music": [1], "sfx": 0.4}, "comfort": {"shake": 0.3}}',
		'{"volumes": {"music": "loud"}, "comfort": {"shake": 0.3}}',
		'{"volumes": {"music": 0.2}, "comfort": {"shake": null}}',
		'{"volumes": [0.2], "comfort": {"shake": 0.3}}',
		'{"volumes": {"music": 0.2}, "bindings": {"cl_jump": 5}}',
	]
	for i in settings_cases.size():
		var dir := _fresh_dir("settings.json", settings_cases[i])
		var settings = SettingsStore.new(dir)
		settings.set_volume("music", 0.9)
		_expect_kept(dir, "settings.json", settings_cases[i], "settings wrong-typed %d" % i)

	var ui_cases := [
		'{"glyph_uses": {"jump": [1], "dash": 3}, "callouts_seen": ["a"]}',
		'{"glyph_uses": {"dash": 3}, "callouts_seen": null}',
		'{"glyph_uses": {"dash": 3}, "discoveries_seen": [1, null]}',
		'{"glyph_uses": [3], "callouts_seen": ["a"]}',
	]
	for i in ui_cases.size():
		var dir := _fresh_dir("ui-profile.json", ui_cases[i])
		var profile = UiProfile.new(dir)
		profile.mark_discovered("x")
		_expect_kept(dir, "ui-profile.json", ui_cases[i], "ui_profile wrong-typed %d" % i)

	var finds_cases := ['[null, 1, [2], {"a": 1}, "shell"]', '["shell", 1]', '["shell", null]', '["shell", {"a": 1}]']
	for i in finds_cases.size():
		var dir := _fresh_dir(Ceremony.SEEN_FILE, finds_cases[i])
		var ceremony = Ceremony.new()
		ceremony._seen_path = dir.path_join(Ceremony.SEEN_FILE)
		ceremony._load_seen()
		ceremony._mark_seen("x")
		_expect_kept(dir, Ceremony.SEEN_FILE, finds_cases[i], "reward_ceremony wrong-typed %d" % i)
		ceremony.free()


func _well_formed_kept() -> void:
	var codex_text := '{"discovered": ["a"], "found": ["x"], "found_categories": {"x": "world"}}'
	var dir := _fresh_dir("codex.json", codex_text)
	var events = GameEvents.new()
	var codex = Codex.new()
	codex.setup(events, null, null, dir)
	codex.declare({"id": "parting_shot", "category": "build"})
	_check(codex._found == ["x"] and codex._discovered.has("a"), "codex: a well-formed file loads")
	codex.mark_discovered("parting_shot")
	_check(_bad_copies(dir, "codex.json").is_empty(), "codex: a well-formed file is not quarantined")
	events.free()
	codex.free()

	var sdir := _fresh_dir("settings.json", '{"volumes": {"music": 0.2, "sfx": 1}, "comfort": {"shake": 0.3}}')
	var settings = SettingsStore.new(sdir)
	_check(is_equal_approx(float(settings.volumes.get("sfx", -1)), 1.0) and settings.comfort.has("shake"), "settings: a well-formed file loads")
	_check(_bad_copies(sdir, "settings.json").is_empty(), "settings: a well-formed file is not quarantined")

	var udir := _fresh_dir("ui-profile.json", '{"glyph_uses": {"jump": 2}, "callouts_seen": ["a"], "discoveries_seen": ["b"]}')
	var profile = UiProfile.new(udir)
	_check(profile.uses("jump") == 2 and profile.seen("a") and profile.discovered("b"), "ui_profile: a well-formed file loads")
	profile.mark_seen("c")
	_check(_bad_copies(udir, "ui-profile.json").is_empty(), "ui_profile: a well-formed file is not quarantined")


func _write_stays_atomic() -> void:
	var dir := _fresh_dir("keep.json", '{"good": true}')
	var path := dir.path_join("keep.json")
	DirAccess.make_dir_recursive_absolute(SafeStore.tmp_path(path))
	var err := SafeStore.write_atomic(path, '{"good": false, "padding": "xxxxxxxxxxxxxxxx"}')
	_check(err != OK, "write_atomic reports an error when the temp file cannot be made")
	_check(FileAccess.get_file_as_string(path) == '{"good": true}', "write_atomic leaves the target whole when the temp file cannot be made")
	DirAccess.remove_absolute(SafeStore.tmp_path(path))

	var other := dir.path_join("other.json")
	_check(SafeStore.write_atomic(other, "[1]") == OK and FileAccess.get_file_as_string(other) == "[1]", "write_atomic writes a new file")
	_check(not FileAccess.file_exists(SafeStore.tmp_path(other)), "write_atomic leaves no temp file after a save")
	_check(SafeStore.tmp_path(other) != other + ".tmp", "the temp name is per-process")


func _holds_bytes(dir: String, file: String, original: String) -> bool:
	for copy in _bad_copies(dir, file):
		if FileAccess.get_file_as_string(copy) == original:
			return true
	return false


func _store_cases() -> Array:
	return [
		{"label": "codex", "file": "codex.json", "make": func(dir: String) -> Variant:
			var events = GameEvents.new()
			var codex = Codex.new()
			codex.setup(events, null, null, dir)
			codex.declare({"id": "parting_shot", "category": "build"})
			return [codex, events],
		"save": func(store: Variant) -> void: store[0].mark_discovered("parting_shot"),
		"error": func(store: Variant) -> String: return store[0].last_error,
		"free": func(store: Variant) -> void:
			store[1].free()
			store[0].free()},
		{"label": "settings_store", "file": "settings.json", "make": func(dir: String) -> Variant: return SettingsStore.new(dir),
		"save": func(store: Variant) -> void: store.set_volume("music", 0.5),
		"error": func(store: Variant) -> String: return store.last_error,
		"free": func(_store: Variant) -> void: pass},
		{"label": "ui_profile", "file": "ui-profile.json", "make": func(dir: String) -> Variant: return UiProfile.new(dir),
		"save": func(store: Variant) -> void: store.mark_discovered("x"),
		"error": func(store: Variant) -> String: return store.last_error,
		"free": func(_store: Variant) -> void: pass},
		{"label": "reward_ceremony", "file": Ceremony.SEEN_FILE, "make": func(dir: String) -> Variant:
			var ceremony = Ceremony.new()
			ceremony._seen_path = dir.path_join(Ceremony.SEEN_FILE)
			ceremony._load_seen()
			return ceremony,
		"save": func(store: Variant) -> void: store._mark_seen("x"),
		"error": func(store: Variant) -> String: return store.last_error,
		"free": func(store: Variant) -> void: store.free()},
	]


func _directory_at_bad() -> void:
	for c in _store_cases():
		var dir := _fresh_dir(c["file"], "{corrupt")
		DirAccess.make_dir_recursive_absolute(dir.path_join(c["file"] + ".bad"))
		var store = c["make"].call(dir)
		c["save"].call(store)
		_check(_holds_bytes(dir, c["file"], "{corrupt"), "%s: a directory at .bad does not cost the unreadable file" % c["label"])
		c["free"].call(store)


func _unmovable_file_survives() -> void:
	for c in _store_cases():
		var dir := _fresh_dir(c["file"], "{corrupt")
		var path := dir.path_join(c["file"])
		var real := ProjectSettings.globalize_path(dir)
		_lock_dir(real)
		var store = c["make"].call(dir)
		_unlock_dir(real)
		c["save"].call(store)
		_check(FileAccess.get_file_as_string(path) == "{corrupt", "%s: a file that could not be moved aside is not overwritten" % c["label"])
		_check(not String(c["error"].call(store)).is_empty(), "%s: the refused save is recorded" % c["label"])
		c["free"].call(store)


func _healthy_reload_cases() -> Array:
	return [
		{"label": "codex", "file": "codex.json", "healthy": '{"discovered": ["a"], "found": [], "found_categories": {}}', "marker": "parting_shot",
		"reload": func(store: Variant) -> void: store[0]._load()},
		{"label": "settings_store", "file": "settings.json", "healthy": '{"volumes": {"music": 0.2}, "comfort": {}}', "marker": "0.5",
		"reload": func(store: Variant) -> void: store.load_saved()},
		{"label": "ui_profile", "file": "ui-profile.json", "healthy": '{"glyph_uses": {}, "callouts_seen": ["a"], "discoveries_seen": []}', "marker": "\"x\"",
		"reload": func(store: Variant) -> void: store.load_saved()},
		{"label": "reward_ceremony", "file": Ceremony.SEEN_FILE, "healthy": '["a"]', "marker": "\"x\"",
		"reload": func(store: Variant) -> void: store._load_seen()},
	]


func _reload_unblocks(missing: bool) -> void:
	var stores := {}
	for c in _store_cases():
		stores[c["label"]] = c
	for h in _healthy_reload_cases():
		if missing and h["label"] == "codex":
			continue
		var c: Dictionary = stores[h["label"]]
		var dir := _fresh_dir(h["file"], "{corrupt")
		var path := dir.path_join(h["file"])
		var real := ProjectSettings.globalize_path(dir)
		_lock_dir(real)
		var store = c["make"].call(dir)
		_unlock_dir(real)
		c["save"].call(store)
		_check(FileAccess.get_file_as_string(path) == "{corrupt", "%s: blocked store keeps bad file until reload" % h["label"])
		if missing:
			DirAccess.remove_absolute(path)
		else:
			_write(path, h["healthy"])
		h["reload"].call(store)
		_check(String(c["error"].call(store)).is_empty(), "%s: reload clears last_error (got \"%s\")" % [h["label"], String(c["error"].call(store))])
		c["save"].call(store)
		_check(FileAccess.file_exists(path) and FileAccess.get_file_as_string(path).contains(h["marker"]) and String(c["error"].call(store)).is_empty(),
			"%s: reload lifts the save block" % h["label"])
		c["free"].call(store)


func _write_recovery_clears_error() -> void:
	var sdir := _fresh_dir("settings.json", '{"volumes": {"music": 0.2}, "comfort": {}}')
	var spath := sdir.path_join("settings.json")
	var stmp := SafeStore.tmp_path(spath)
	var settings := SettingsStore.new(sdir)
	DirAccess.make_dir_recursive_absolute(stmp)
	settings.set_volume("music", 0.5)
	_check(not settings.last_error.is_empty() and FileAccess.get_file_as_string(spath).contains("0.2"),
		"settings_store: blocked tmp keeps saved file and records write error")
	DirAccess.remove_absolute(stmp)
	settings.save()
	_check(settings.last_error.is_empty() and FileAccess.get_file_as_string(spath).contains("0.5"),
		"settings_store: recovered write persists and clears last_error")

	var udir := _fresh_dir("ui-profile.json", '{"glyph_uses": {}, "callouts_seen": ["a"], "discoveries_seen": []}')
	var upath := udir.path_join("ui-profile.json")
	var utmp := SafeStore.tmp_path(upath)
	var profile := UiProfile.new(udir)
	DirAccess.make_dir_recursive_absolute(utmp)
	profile.mark_discovered("x")
	_check(not profile.last_error.is_empty() and not FileAccess.get_file_as_string(upath).contains("\"x\""),
		"ui_profile: blocked tmp keeps saved file and records write error")
	DirAccess.remove_absolute(utmp)
	profile.flush_pending()
	_check(profile.last_error.is_empty() and UiProfile.new(udir).discovered("x"),
		"ui_profile: recovered flush persists and clears last_error")

	for c in _store_cases():
		if c.label != "reward_ceremony":
			continue
		var dir := _fresh_dir(c.file, '["a"]')
		var path := dir.path_join(c.file)
		var tmp := SafeStore.tmp_path(path)
		var ceremony = c.make.call(dir)
		DirAccess.make_dir_recursive_absolute(tmp)
		c.save.call(ceremony)
		_check(ceremony.seen("x") and not ceremony.last_error.is_empty() and FileAccess.get_file_as_string(path) == '["a"]',
			"A blocked reward write still remembers the reveal in play")
		DirAccess.remove_absolute(tmp)
		_write(path, '["a","b"]')
		ceremony.flush_pending()
		var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(ceremony.last_error.is_empty() and saved is Array and saved.size() == 3 and saved.has("x") and saved.has("a") and saved.has("b"),
			"Retry preserves another writer's reward and saves the missed reveal exactly once")
		c.free.call(ceremony)


func _blocked_save_after_merge() -> void:
	var dir := "user://persist-trunc-%d-merge-block" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("ui-profile.json")
	var profile = UiProfile.new(dir)
	_write(path, "{corrupt")
	var real := ProjectSettings.globalize_path(dir)
	_lock_dir(real)
	profile.mark_discovered("x")
	_unlock_dir(real)
	_check(FileAccess.get_file_as_string(path) == "{corrupt", "ui_profile: the unreadable file is untouched by a save that finds it mid-merge")
	_check(profile.last_error.contains("could not be moved aside"), "ui_profile: a save blocked by its merge records the block (got \"%s\")" % profile.last_error)


func _save_error_survives_log_error() -> void:
	var dir := "user://persist-trunc-%d-nope/missing" % OS.get_process_id()
	var events = GameEvents.new()
	var codex = Codex.new()
	codex.setup(events, null, null, dir)
	codex.declare({"id": "parting_shot", "category": "build"})
	codex.mark_discovered("parting_shot")
	_check(codex.last_error.contains("codex.json"), "codex: the save failure stays in last_error after the log append fails (got \"%s\")" % codex.last_error)
	_check(str(codex.get("log_error")).contains("codex-log.ndjson"), "codex: the log failure is kept as well")
	events.free()
	codex.free()


func _reload_replaces() -> void:
	var cases := [
		{"label": "codex", "file": "codex.json", "text": '{"discovered": ["a"], "found": ["f1"], "found_categories": {"f1": "world"}}',
		"make": func(dir: String) -> Variant:
			var events = GameEvents.new()
			var codex = Codex.new()
			codex.setup(events, null, null, dir)
			codex.declare({"id": "parting_shot", "category": "build"})
			return [codex, events],
		"reload": func(store: Variant) -> void: store[0]._load(),
		"state": func(store: Variant) -> Array: return [store[0].found(), store[0].discovered()],
		"want": [["f1"], ["a"]],
		"free": func(store: Variant) -> void:
			store[1].free()
			store[0].free()},
		{"label": "settings_store", "file": "settings.json", "text": '{"volumes": {"music": 0.2}, "comfort": {"shake": 0.3}}',
		"make": func(dir: String) -> Variant: return SettingsStore.new(dir),
		"reload": func(store: Variant) -> void: store.load_saved(),
		"state": func(store: Variant) -> Array: return [store.volumes.keys(), store.comfort.keys()],
		"want": [["music"], ["shake"]],
		"free": func(_store: Variant) -> void: pass},
		{"label": "ui_profile", "file": "ui-profile.json", "text": '{"glyph_uses": {"jump": 2}, "callouts_seen": ["a"], "discoveries_seen": ["b"]}',
		"make": func(dir: String) -> Variant: return UiProfile.new(dir),
		"reload": func(store: Variant) -> void: store.load_saved(),
		"state": func(store: Variant) -> Array: return [store.callouts_seen, store.discoveries_seen, store.uses("jump")],
		"want": [["a"], ["b"], 2],
		"free": func(_store: Variant) -> void: pass},
		{"label": "reward_ceremony", "file": Ceremony.SEEN_FILE, "text": '["a"]',
		"make": func(dir: String) -> Variant:
			var ceremony = Ceremony.new()
			ceremony._seen_path = dir.path_join(Ceremony.SEEN_FILE)
			ceremony._load_seen()
			return ceremony,
		"reload": func(store: Variant) -> void: store._load_seen(),
		"state": func(store: Variant) -> Array: return [store._seen.keys()],
		"want": [["a"]],
		"free": func(store: Variant) -> void: store.free()},
	]
	for c in cases:
		var dir := _fresh_dir(c["file"], c["text"])
		var store = c["make"].call(dir)
		c["reload"].call(store)
		c["reload"].call(store)
		_check(c["state"].call(store) == c["want"], "%s: a reload replaces the in-memory state (got %s)" % [c["label"], str(c["state"].call(store))])
		c["free"].call(store)

	var dir := _fresh_dir("codex.json", cases[0]["text"])
	var store = cases[0]["make"].call(dir)
	store[0]._load()
	store[0].mark_discovered("parting_shot")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("codex.json")))
	_check(saved != null and saved["found"] == ["f1"], "codex: the save after a reload writes no duplicate")
	cases[0]["free"].call(store)


# A failed read says nothing about the bytes on disk. Exercise real permission
# errors where they are enforced (a privileged process may still read the file).
func _without_read_access(path: String, attempt: Callable) -> bool:
	var mode := FileAccess.get_unix_permissions(path)
	var original := FileAccess.get_file_as_bytes(path)
	if FileAccess.set_unix_permissions(path, 0) != OK:
		return false
	var enforced := FileAccess.open(path, FileAccess.READ) == null
	if enforced:
		attempt.call()
		_check(_bad_copies(path.get_base_dir(), path.get_file()).is_empty(), path + " was never quarantined")
	_check(FileAccess.set_unix_permissions(path, mode) == OK, "Restore access to " + path)
	_check(FileAccess.file_exists(path) and FileAccess.get_file_as_bytes(path) == original, "Keep the exact bytes at " + path)
	return enforced


func _without_dir_access(dir: String, file_path: String, attempt: Callable) -> bool:
	var real := ProjectSettings.globalize_path(dir)
	var mode := FileAccess.get_unix_permissions(real)
	var original := FileAccess.get_file_as_bytes(file_path)
	if FileAccess.set_unix_permissions(real, 0) != OK:
		return false
	var enforced := FileAccess.open(file_path, FileAccess.READ) == null
	if enforced:
		attempt.call()
	_check(FileAccess.set_unix_permissions(real, mode) == OK, "Restore dir access to " + dir)
	if enforced:
		_check(_bad_copies(dir, file_path.get_file()).is_empty(), file_path + " was never quarantined under denied parent")
	_check(FileAccess.file_exists(file_path) and FileAccess.get_file_as_bytes(file_path) == original, "Keep the exact bytes under denied parent at " + file_path)
	return enforced


func _temporary_read_failure() -> void:
	if OS.get_name() not in ["Linux", "macOS", "FreeBSD"]:
		return
	var cases := {}
	for c in _store_cases():
		cases[c.label] = c
	for h in _healthy_reload_cases():
		var c: Dictionary = cases[h.label]
		var dir := _fresh_dir(h.file, h.healthy)
		var fpath := dir.path_join(h.file)
		var box := [null]
		var enforced := _without_read_access(fpath, func() -> void:
			box[0] = c.make.call(dir)
			c.save.call(box[0])
			_check(not String(c.error.call(box[0])).is_empty(), h.label + " reports the read failure")
			if h.label != "codex":
				h.reload.call(box[0]))
		if box[0] != null:
			if enforced and h.label != "codex":
				c.save.call(box[0])
				_check(FileAccess.get_file_as_string(fpath) == h.healthy, h.label + ": startup refusal keeps good save intact after access returns without reload")
				DirAccess.remove_absolute(fpath)
				h.reload.call(box[0])
				c.save.call(box[0])
				_check(FileAccess.file_exists(fpath) and FileAccess.get_file_as_string(fpath).contains(h.marker) and String(c.error.call(box[0])).is_empty(),
					h.label + ": explicit reload to missing after read refusal lifts block")
			c.free.call(box[0])
		if h.label == "codex":
			continue
		var pdir := _fresh_dir(h.file, h.healthy)
		var ppath := pdir.path_join(h.file)
		var pbox := [null]
		var penforced := _without_dir_access(pdir, ppath, func() -> void:
			pbox[0] = c.make.call(pdir)
			_check(not String(c.error.call(pbox[0])).is_empty(), h.label + ": denied parent reports read failure")
			h.reload.call(pbox[0])
			_check(not String(c.error.call(pbox[0])).is_empty(), h.label + ": reload under denied parent stays blocked, not missing"))
		if pbox[0] != null:
			if penforced:
				c.save.call(pbox[0])
				_check(FileAccess.get_file_as_string(ppath) == h.healthy, h.label + ": denied-parent startup refusal keeps good save after restore without reload")
				if h.label in ["ui_profile", "reward_ceremony"]:
					if h.label == "ui_profile":
						_write(ppath, '{"glyph_uses":{"jump":7},"callouts_seen":["a"]}')
						pbox[0].add_use("jump")
					var tmp := SafeStore.tmp_path(ppath)
					DirAccess.make_dir_recursive_absolute(tmp)
					pbox[0].flush_pending()
					_check(not String(c.error.call(pbox[0])).is_empty(), h.label + " retries the read while writes remain blocked")
					DirAccess.remove_absolute(tmp)
					pbox[0].flush_pending()
					var reopened = c.make.call(pdir)
					if h.label == "ui_profile":
						_check(reopened.seen("a") and reopened.discovered("x") and reopened.uses("jump") == 8,
							"Count actions during the outage once even when the first write fails")
					else:
						_check(reopened.seen("a") and reopened.seen("x"), "Reward history merges the outage and the original save without a reload")
					c.free.call(reopened)
					_write(ppath, h.healthy)
				h.reload.call(pbox[0])
				c.save.call(pbox[0])
				_check(FileAccess.get_file_as_string(ppath).contains(h.marker) and String(c.error.call(pbox[0])).is_empty(),
					h.label + ": explicit reload after denied parent restores saving")
			c.free.call(pbox[0])

	var udir := _fresh_dir("ui-profile.json", '{"glyph_uses": {"jump": 2}, "callouts_seen": ["a"], "discoveries_seen": ["d0"]}')
	var upath := udir.path_join("ui-profile.json")
	var ui := UiProfile.new(udir)
	var other := UiProfile.new(udir)
	other.mark_seen("b")
	var ui_file_denied := _without_read_access(upath, func() -> void:
		ui.mark_discovered("d1")
		_check(not ui.last_error.is_empty(), "ui_profile: mid-session read failure records error"))
	if ui_file_denied:
		ui.flush_pending()
		var after_file := UiProfile.new(udir)
		_check(ui.last_error.is_empty() and after_file.seen("a") and after_file.seen("b") and after_file.discovered("d0")
			and after_file.discovered("d1") and after_file.uses("jump") == 2,
			"ui_profile: mid-session file read denial recovers on flush and merges concurrent owner")
	var ui_dir_denied := _without_dir_access(udir, upath, func() -> void:
		ui.add_use("dash")
		_check(not ui.last_error.is_empty(), "ui_profile: mid-session denied parent records error"))
	if ui_dir_denied:
		ui.mark_discovered("d2")
		var after_dir := UiProfile.new(udir)
		_check(ui.last_error.is_empty() and after_dir.uses("dash") == 1 and after_dir.discovered("d1")
			and after_dir.discovered("d2") and after_dir.seen("b"),
			"ui_profile: mid-session denied parent recovers on next save")
	var profile_path := _fresh_dir("profile.json", "{}").path_join("profile.json")
	var profile := Profile.new(profile_path)
	profile.load_profile()
	profile.add_stat("kills", 3.0)
	_check(profile.save(), "Seed the profile")
	profile.add_stat("kills", 2.0)
	_without_read_access(profile_path, func() -> void:
		var fresh := Profile.new(profile_path)
		_check(not fresh.load_profile() and not fresh.can_save, "A new profile cannot overwrite an inaccessible one")
		_check(not profile.save() and profile.can_save, "An in-game read failure leaves progress retryable"))
	var reloaded := Profile.new(profile_path)
	_check(profile.save() and reloaded.load_profile() and reloaded.stat("kills") == 5.0, "Recovered profile includes both earnings")
	var path := profile_path.get_base_dir().path_join("run.json")
	var store := RunStore.new(path)
	_check(store.save({"run_id": "first"}) == "" and store.replace({"run_id": "second"}) == "", "Seed both run slots")
	_without_read_access(path, func() -> void:
		var fresh := RunStore.new(path)
		_check(fresh.load().is_empty() and fresh.refusal == RunStore.REFUSED_READ, "Continue reports a temporary read error")
		_check(not store.restore_prev() and not store.clear(), "An inaccessible slot cannot be replaced or ended"))
	_without_read_access(path + ".prev", func() -> void:
		_check(store.replace({"run_id": "third"}) == RunStore.REFUSED_READ, "A new run must preserve an unreadable backup"))
	_check(store.load().get("run_id") == "second" and store.restore_prev() and store.load().get("run_id") == "first",
		"Both runs survive restored access")


@warning_ignore_start("return_value_discarded")
func _add_uses_coalesces() -> void:
	var dir := "user://persist-trunc-%d-add-uses" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(UiProfile.FILE)
	var empty_profile := UiProfile.new(dir)
	var empty_actions: Array[String] = []
	empty_profile.add_uses(empty_actions)
	var blank_actions: Array[String] = [""]
	empty_profile.add_uses(blank_actions)
	_check(not FileAccess.file_exists(path), "ui_profile: add_uses with no non-empty actions does not write")

	var batch: Array[String] = ["harpoon", "", "letgo"]
	empty_profile.add_uses(batch)
	var reopened := UiProfile.new(dir)
	_check(reopened.uses("harpoon") == 1 and reopened.uses("letgo") == 1 and reopened.uses("") == 0,
		"ui_profile: add_uses persists all non-empty actions in one save")

	# Concurrent owner updates survive merge and counts stay uncapped above prompt retirement thresholds.
	_write(path, '{"glyph_uses": {"jump": 7, "slam": 5}, "callouts_seen": [], "discoveries_seen": []}')
	var uncapped := UiProfile.new(dir)
	var other := UiProfile.new(dir)
	other.mark_seen("concurrent_callout")
	var high_batch: Array[String] = ["jump", "slam"]
	uncapped.add_uses(high_batch)
	var after := UiProfile.new(dir)
	_check(after.uses("jump") == 8 and after.uses("slam") == 6 and after.seen("concurrent_callout"),
		"ui_profile: add_uses stays uncapped and merges concurrent disk data")
	_rm_tree(dir)
@warning_ignore_restore("return_value_discarded")


func _rm_tree(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_rm_tree(path.path_join(sub))
	for n in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(n))
	DirAccess.remove_absolute(path)


func _initialize() -> void:
	var base := "user://persist-trunc-%d" % OS.get_process_id()
	var cases := {
		"codex.json": '{\n  "discovered": ["wrecking_ball", "counter_ram"],\n  "found": ["ice bri',
		"ui-profile.json": '{\n  "callouts_seen": ["jump", "dash"],\n  "discoveries_seen": ["shell_ret',
		"settings.json": '{\n  "volumes": {"music": 0.2},\n  "comfort": {"shake": 0.',
		Ceremony.SEEN_FILE: '["wrecking_ball", "counter_',
	}
	for file in cases:
		var dir: String = base + "-" + String(file).get_basename()
		DirAccess.make_dir_recursive_absolute(dir)
		_write(dir.path_join(file), cases[file])

	var cdir: String = base + "-codex"
	var events = GameEvents.new()
	var codex = Codex.new()
	codex.setup(events, null, null, cdir)
	codex.declare({"id": "parting_shot", "category": "build"})
	codex.mark_discovered("parting_shot")
	_expect_kept(cdir, "codex.json", cases["codex.json"], "codex")
	events.free()
	codex.free()

	var udir: String = base + "-ui-profile"
	var profile = UiProfile.new(udir)
	profile.mark_discovered("x")
	_expect_kept(udir, "ui-profile.json", cases["ui-profile.json"], "ui_profile")

	var sdir: String = base + "-settings"
	var settings = SettingsStore.new(sdir)
	settings.set_volume("music", 0.5)
	_expect_kept(sdir, "settings.json", cases["settings.json"], "settings_store")

	var rdir: String = base + "-reward-finds"
	var ceremony = Ceremony.new()
	ceremony._seen_path = rdir.path_join(Ceremony.SEEN_FILE)
	ceremony._load_seen()
	ceremony._mark_seen("x")
	_expect_kept(rdir, Ceremony.SEEN_FILE, cases[Ceremony.SEEN_FILE], "reward_ceremony")
	ceremony.free()

	_wrong_typed()
	_well_formed_kept()
	_write_stays_atomic()
	_directory_at_bad()
	_unmovable_file_survives()
	_reload_unblocks(false)
	_reload_unblocks(true)
	_write_recovery_clears_error()
	_temporary_read_failure()
	_blocked_save_after_merge()
	_save_error_survives_log_error()
	_reload_replaces()
	_add_uses_coalesces()

	for d in DirAccess.get_directories_at("user://"):
		if d.begins_with("persist-trunc-%d" % OS.get_process_id()):
			_rm_tree("user://" + d)

	print("persistence_truncation_test: %s (%d fails)" % ["FAIL" if _fails > 0 else "PASS", _fails])
	quit(1 if _fails > 0 else 0)
