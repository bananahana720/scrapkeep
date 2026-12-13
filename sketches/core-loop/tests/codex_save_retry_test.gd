extends SceneTree

const Codex := preload("res://src/core/codex.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const SliceDefs := preload("res://src/core/slice_defs.gd")
const T := preload("res://tests/support/t.gd")
const PROP_SEED := 20261212
const FUTURE_JSON := '{"schema": 2, "discovered": {"future_v2": true}, "extra_v2": [1, 2]}'

var _t := T.new("codex_save_retry_test")
var _root_dir := ""
var _case_n := 0

class StubFlow extends RefCounted:
	var playing := false
	var root: Node = null
	var ctx = null
	var bursts := 0
	func in_play() -> bool: return playing
	func discovery_burst(_at: Vector3) -> void: bursts += 1


func _initialize() -> void:
	_root_dir = "user://codex-save-retry-%d-%d" % [OS.get_process_id(), get_instance_id()]
	DirAccess.make_dir_recursive_absolute(_root_dir)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_t.check("Immediate saves run outside physics", not Engine.is_in_physics_frame())
	_test_recovery_and_backoff()
	_test_guards_and_merge()
	await physics_frame
	_test_sequences()
	_test_horde_physics()
	root.remove_meta("horde_active")
	_rm_tree(_root_dir)
	quit(_t.verdict())


func _open(ids: Array = [], opts: Dictionary = {}) -> Dictionary:
	_case_n += 1
	var dir := _root_dir.path_join("c%d" % _case_n)
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(Codex.STATE_FILE)
	if opts.has("seed"): _write(path, String(opts["seed"]))
	root.set_meta("horde_active", bool(opts.get("horde", false)))
	var flow := StubFlow.new()
	flow.playing = bool(opts.get("playing", false))
	flow.ctx = {"stages": SliceDefs, "profile": null, "root": root} if opts.get("ctx", false) else null
	flow.root = null if flow.ctx != null else root
	if opts.get("lock", false): _lock_dir(dir, true)
	var ev := GameEvents.new()
	var codex := Codex.new()
	codex.setup(ev, null, flow, dir)
	if opts.get("lock", false): _lock_dir(dir, false)
	for id in ids: codex.declare({"id": String(id), "category": "world"})
	return {"dir": dir, "path": path, "ev": ev, "codex": codex, "flow": flow}


func _close(e: Dictionary) -> void:
	if is_instance_valid(e.codex): e.codex.free()
	e.ev.free()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null or not f.store_string(text): _t.check("write fixture", false, path)
	if f != null: f.close()


func _block(path: String, on: bool) -> void:
	var tmp := SafeStore.tmp_path(path)
	if on: DirAccess.make_dir_recursive_absolute(tmp)
	elif DirAccess.dir_exists_absolute(tmp): DirAccess.remove_absolute(tmp)


func _lock_dir(dir: String, on: bool) -> void:
	var real := ProjectSettings.globalize_path(dir)
	OS.execute("chmod" if on else "chattr", ["555" if on else "-i", real])
	OS.execute("chattr" if on else "chmod", ["+i" if on else "755", real])


func _rm_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path): return
	for sub in DirAccess.get_directories_at(path): _rm_tree(path.path_join(sub))
	for file_name in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _reload(dir: String) -> Dictionary:
	var ev := GameEvents.new()
	var c := Codex.new()
	c.setup(ev, null, null, dir)
	var d := c.discovered()
	d.sort()
	var cats := {}
	for t in c.found(): cats[String(t)] = c.found_category(String(t))
	var out := {"disc": d, "found": c.found(), "cats": cats}
	_close({"codex": c, "ev": ev})
	return out


func _log_rows(dir: String) -> Array:
	var p := dir.path_join(Codex.LOG_FILE)
	if not FileAccess.file_exists(p): return []
	return Array(FileAccess.get_file_as_string(p).strip_edges().split("\n", false)).map(func(s):
		var r = JSON.parse_string(s)
		return "%s:%s" % [r.get("kind", ""), r.get("id", r.get("text", ""))] if r is Dictionary else "<bad>")


func _bad_copies(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir)).filter(func(f): return String(f).begins_with(Codex.STATE_FILE + ".bad"))


func _step(codex: Codex, seconds: float, hz: int) -> void:
	for _i in int(round(seconds * float(hz))): codex._process(1.0 / float(hz))


func _fail_disc(e: Dictionary, id: String, hold_s := 0.0, hz := 90) -> void:
	_block(e.path, true)
	e.codex.mark_discovered(id)
	if hold_s > 0.0: _step(e.codex, hold_s, hz)
	_block(e.path, false)


func _wait_retry(e: Dictionary, id: String, hz: int, hold_s: float, hold_hz: int, early_s: float, pass_s: float) -> bool:
	_fail_disc(e, id, hold_s, hold_hz)
	var ok: bool = e.codex.last_error.contains(Codex.STATE_FILE)
	if bool(root.get_meta("horde_active", false)):
		_step(e.codex, 5.0, hz)
		ok = ok and not FileAccess.file_exists(e.path)
		root.set_meta("horde_active", false)
	_step(e.codex, early_s, hz)
	ok = ok and not (FileAccess.file_exists(e.path) if hold_s == 0.0 else _reload(e.dir).disc.has(id))
	_step(e.codex, pass_s, hz)
	return ok and _reload(e.dir).disc.has(id) and e.codex.last_error == ""


func _test_recovery_and_backoff() -> void:
	var e := _open(["field_a", "lore.note_a"], {"ctx": true})
	var seen := [0, 0, []]
	e.ev.synergy_discovered.connect(func(_id: String, _cat: String, _first: bool): seen[0] += 1)
	e.ev.interaction_found.connect(func(_text: String): seen[1] += 1)
	e.codex.lore_found.connect(func(id: String): seen[2].append(id))
	var want_log := ["discovered:field_a", "discovered:lore.note_a", "found:steam cracks glass"]
	_block(e.path, true)
	e.ev.stage_entered.emit(1, false)
	e.ev.beacon_unsealed.emit(1)
	_t.check("The pilot can still discover a part", e.codex.mark_discovered("field_a", Vector3.ONE))
	_t.check("A note can be filed", e.codex.file_note("lore.note_a"))
	_t.check("A field interaction is recorded", e.codex.mark_found("steam cracks glass", "world"))
	_t.check("Failed writes leave discoveries available in memory", e.codex.known("field_a")
		and e.codex.known("lore.note_a") and e.codex.found() == ["steam cracks glass"])
	_t.check("Each new discovery still reaches the player", seen[0] == 1 and seen[1] == 1
		and seen[2].size() == 2 and "lore.note_a" in seen[2] and e.flow.bursts == 1)
	_t.check("The state file failed independently of the journal", e.codex.last_error.contains(Codex.STATE_FILE)
		and _log_rows(e.dir) == want_log)
	_block(e.path, false)
	e.codex.flush_pending_io()
	var st := _reload(e.dir)
	_t.check("Flush recovers the notes, discoveries and categories without logging again",
		e.codex.last_error == "" and _log_rows(e.dir) == want_log
		and st.disc.has("field_a") and st.disc.has("lore.note_a")
		and not seen[2].is_empty() and st.disc.has(String(seen[2][0]))
		and st.found == ["steam cracks glass"] and st.cats.get("steam cracks glass", "") == "world", e.codex.last_error)
	_close(e)

	var fail := ""
	for tr in [["stage_cleared", 1], ["stage_content_cleared", "arena"], ["run_ended", true], ["run_started", "kest"], ["settle_run_log", null], ["exit_tree", null]]:
		var id := "k_" + String(tr[0])
		var le := _open([id])
		if tr[0] == "exit_tree": root.add_child(le.codex)
		_fail_disc(le, id)
		if tr[0] == "settle_run_log": le.codex.settle_run_log("won", {})
		elif tr[0] == "exit_tree": le.codex.free()
		else: le.ev.emit_signal(String(tr[0]), tr[1])
		var persisted: bool = _reload(le.dir).disc == [id] and _log_rows(le.dir) == ["discovered:" + id]
		if fail == "" and (not persisted or (is_instance_valid(le.codex) and le.codex.last_error != "")):
			fail = String(tr[0])
		_close(le)
	_t.check("all 6 lifecycle boundaries flush failed save once without journal replay", fail == "", fail)

	fail = ""
	for hz in [60, 90, 120]:
		var he := _open(["a", "b", "c"])
		var ok := _wait_retry(he, "a", hz, 0.0, hz, 1.5, 0.7) and _wait_retry(he, "b", hz, 2.2, hz, 3.0, 1.2)
		if hz == 90: ok = ok and _wait_retry(he, "c", 90, 60.0, 1, 29.0, 1.2)
		if not ok and fail == "": fail = "hz=%d err=%s" % [hz, he.codex.last_error]
		_close(he)
	_t.check("title backoff (2s, 4s, 30s cap) holds across 60/90/120 Hz", fail == "", fail)
	var g := _open(["gated_id"], {"playing": true, "horde": true, "ctx": true})
	_t.check("failed retry stays silent in horde and saves after 2s calm", _wait_retry(g, "gated_id", 90, 0.0, 90, 1.5, 0.7), g.codex.last_error)
	_close(g)


func _test_guards_and_merge() -> void:
	var block_fail := ""
	for row in [["blocked_corrupt", "lock", "{corrupt", "could not be moved aside"], ["newer_load", "load", FUTURE_JSON, "newer build"],
			["mid_newer", "mid", FUTURE_JSON, "newer build"], ["mid_corrupt", "mid", "{corrupt_mid", "not saving"]]:
		var mode := String(row[1])
		var e := _open(["local_a", "local_b"], {"seed": row[2], "lock": mode == "lock"} if mode != "mid" else {})
		if mode == "mid":
			_fail_disc(e, "local_a")
			_write(e.path, String(row[2]))
			e.codex.flush_pending_io()
		e.codex.mark_discovered("local_b")
		_step(e.codex, 10.0, 60)
		e.codex.flush_pending_io()
		e.ev.run_ended.emit(false)
		var ok: bool = e.codex.known("local_b") and FileAccess.get_file_as_string(e.path) == String(row[2]) and _bad_copies(e.dir).is_empty() and e.codex.last_error.contains(String(row[3]))
		if mode == "lock":
			DirAccess.remove_absolute(e.path)
			e.codex.mark_discovered("local_a")
			e.codex.flush_pending_io()
			ok = ok and not FileAccess.file_exists(e.path)
		if not ok and block_fail == "": block_fail = "%s: %s" % [row[0], e.codex.last_error]
		_close(e)
	_t.check("permanent blocks (locked corrupt, newer load, mid newer/corrupt) keep bytes and stop retries", block_fail == "", block_fail)

	var bad_fail := ""
	for bad_s in ['"2"', "-1", "1.5", "1e309", "9007199254740992", "true", "null"]:
		var raw := '{"schema": %s, "discovered": ["x"]}' % bad_s
		var b := _open(["after_q"], {"seed": raw})
		var bads := _bad_copies(b.dir)
		var q_ok := not FileAccess.file_exists(b.path) and bads.size() == 1 and FileAccess.get_file_as_string(String(b.dir).path_join(String(bads[0]))) == raw
		b.codex.mark_discovered("after_q")
		if not (q_ok and _reload(b.dir).disc == ["after_q"] and b.codex.last_error == "") and bad_fail == "": bad_fail = "schema=%s err=%s" % [bad_s, b.codex.last_error]
		_close(b)
	_t.check("bogus schemas quarantine intact and remain writable", bad_fail == "", bad_fail)

	var mg := _open(["from_a"], {"seed": '{"discovered": ["seed_id"], "found": ["seed note"], "found_categories": {"seed note": "world"}}'})
	_block(mg.path, true)
	mg.codex.mark_discovered("from_a")
	mg.codex.mark_found("note_a", "world")
	_write(mg.path, '{"schema": 1, "discovered": ["seed_id", "from_b"], "found": ["seed note", "note_b"], "found_categories": {"seed note": "world", "note_b": "enemy", "note_a": "enemy"}}')
	mg.codex.flush_pending_io()
	var no_adopt: bool = not mg.codex.known("from_b") and not ("note_b" in mg.codex.found())
	_block(mg.path, false)
	mg.codex.flush_pending_io()
	var st := _reload(mg.dir)
	var doc = JSON.parse_string(FileAccess.get_file_as_string(mg.path))
	_t.check("A stale writer keeps both sets of discoveries and their categories",
		no_adopt and mg.codex.last_error == "" and doc is Dictionary and int(doc.get("schema", 0)) == 1
		and st.disc == ["from_a", "from_b", "seed_id"] and st.found.size() == 3
		and st.cats == {"seed note": "world", "note_a": "world", "note_b": "enemy"}, mg.codex.last_error)
	_close(mg)


func _test_horde_physics() -> void:
	var e := _open(["horde_trick", "horde_calm"], {"playing": true, "horde": true})
	var ok: bool = Engine.is_in_physics_frame() and e.codex.mark_discovered("horde_trick") and e.codex.mark_found("slag melts armor", "enemy")
	ok = ok and not FileAccess.file_exists(e.path) and _log_rows(e.dir).is_empty()
	_step(e.codex, 5.0, 90)
	_t.check("real horde physics defers state and journal I/O while active", ok and not FileAccess.file_exists(e.path) and _log_rows(e.dir).is_empty())
	var want_log := ["discovered:horde_trick", "found:slag melts armor"]
	_block(e.path, true)
	e.ev.stage_cleared.emit(1)
	ok = e.codex.last_error.contains(Codex.STATE_FILE) and not FileAccess.file_exists(e.path) and _log_rows(e.dir) == want_log
	_block(e.path, false)
	_step(e.codex, 5.0, 90)
	ok = ok and not FileAccess.file_exists(e.path)
	e.ev.run_ended.emit(true)
	var st1 := _reload(e.dir)
	_t.check("horde blocked flush drains journal once, stays gated, and recovers on boundary",
		ok and e.codex.last_error == "" and _log_rows(e.dir) == want_log
		and st1.disc == ["horde_trick"] and st1.found == ["slag melts armor"], e.codex.last_error)
	e.ev.run_started.emit("kest")
	e.codex.mark_discovered("horde_calm")
	root.set_meta("horde_active", false)
	e.codex.mark_discovered("horde_trick")
	_step(e.codex, 1.5, 90)
	ok = not _reload(e.dir).disc.has("horde_calm") and _log_rows(e.dir) == want_log
	_step(e.codex, 0.7, 90)
	_t.check("horde deferred state and journal flush after 2s calm window",
		ok and e.codex.last_error == "" and _reload(e.dir).disc == ["horde_calm", "horde_trick"]
		and _log_rows(e.dir) == want_log + ["discovered:horde_calm", "discovered:horde_trick"], e.codex.last_error)
	_close(e)


func _test_sequences() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = PROP_SEED
	var err := ""
	for c in 30:
		var hz: int = [60, 90, 120][c % 3]
		var e := _open(["d_0", "d_1", "d_2", "d_3", "d_4", "d_5", "d_6", "d_7"])
		var known := []
		var found := {}
		var journal := []
		var start := 0
		for step in 24:
			var op := rng.randi_range(0, 9)
			match op:
				0, 1, 2:
					var id := ("d_%d" % rng.randi_range(0, 7)) if op < 2 else ("lore.%d" % rng.randi_range(0, 5))
					var _r = e.codex.mark_discovered(id) if op < 2 else e.codex.file_note(id)
					if not known.has(id): known.append(id)
					if not journal.slice(start).has("discovered:" + id): journal.append("discovered:" + id)
				3:
					var text := "find_%d" % rng.randi_range(0, 5)
					var cat := "enemy" if step % 2 == 0 else "world"
					e.codex.mark_found(text, cat)
					if not found.has(text): found[text] = cat
					if not journal.slice(start).has("found:" + text): journal.append("found:" + text)
				4: _block(e.path, not DirAccess.dir_exists_absolute(SafeStore.tmp_path(e.path)))
				5: e.flow.playing = not e.flow.playing
				6: root.set_meta("horde_active", not bool(root.get_meta("horde_active", false)))
				7: _step(e.codex, rng.randf_range(0.25, 3.0), hz)
				8: e.ev.emit_signal("stage_cleared" if step % 2 == 0 else "run_ended", 1 if step % 2 == 0 else true)
				9:
					e.ev.run_started.emit("kest")
					start = journal.size()
		_block(e.path, false)
		e.codex.flush_pending_io()
		var st := _reload(e.dir)
		known.sort()
		if (st.disc != known or st.cats != found or st.found.size() != found.size() or _log_rows(e.dir) != journal or e.codex.last_error != "") and err == "":
			err = "seed=%d case=%d hz=%d disc=%s/%s found=%s/%s log=%s/%s err=%s" % [PROP_SEED, c, hz, st.disc, known, st.cats, found, _log_rows(e.dir), journal, e.codex.last_error]
		_close(e)
	_t.check("30 replayable sequences preserve discoveries, categories, and exact journal across 60/90/120 Hz", err == "", err)
