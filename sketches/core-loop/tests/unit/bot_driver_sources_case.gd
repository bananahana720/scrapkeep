extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")
const START := "res://tools/bot_driver.gd"
const PRELOAD := "preload\\(\"([^\"]+\\.gd)\"\\)"


class Recorder:
	var failed: Array[String] = []

	func check(label: String, ok: bool, _detail: String = "") -> bool:
		if not ok:
			failed.append(label)
		return ok


static func _preloaded(t, start: String) -> Dictionary:
	var folder := start.get_base_dir() + "/"
	var texts := {}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var path: String = queue.pop_front()
		if texts.has(path):
			continue
		texts[path] = SourceScan.text(t, path)
		for m in SourceScan.search(t, texts[path], PRELOAD):
			if m.get_string(1).begins_with(folder):
				queue.append(m.get_string(1))
	t.check("%s preloads a script under its folder" % start, texts.size() > 1, "read %s" % [texts.keys()])
	return texts


static func _strip_gd_comment(line: String) -> String:
	var quote := ""
	var i := 0
	while i < line.length():
		var ch := line[i]
		if quote != "":
			if ch == "\\":
				i += 1
			elif ch == quote:
				quote = ""
		elif ch == "\"" or ch == "'":
			quote = ch
		elif ch == "#":
			return line.substr(0, i)
		i += 1
	return line


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func run(t) -> void:
	var texts := _preloaded(t, START)
	t.check("the bot-source scans read bot_driver.gd and every tools script it preloads, at any depth",
		texts.has("res://tools/bot_cadence.gd") and texts.has("res://tools/skill_band.gd"), "read %s" % [texts.keys()])

	var found := []
	for path in texts:
		for m in SourceScan.search(t, texts[path], "\\[\"(special_[a-z]+|line_(pressed|held|released)|bay_pick)\"\\]"):
			found.append("%s %s" % [path.get_file(), m.get_string(1)])
	t.check("bot_driver.gd writes no special_*, line_* or bay_pick key", found.is_empty(), "found %s" % [found])

	t.check("bot_driver.gd never reaches into weapon_driver private members", not texts[START].contains("weapon_driver._"), "")
	for path in texts:
		if path != START:
			t.check("%s is read and never reaches into weapon_driver private members" % path.get_file(),
				texts[path] != "" and not texts[path].contains("weapon_driver._"), "")

	var hits: Array[String] = []
	for path in texts:
		var lines := PackedStringArray()
		for line in texts[path].split("\n"):
			lines.append(_strip_gd_comment(line))
		var code := "\n".join(lines)
		for m in SourceScan.search(t, code, "(?i)\\bbeat\\b"):
			var idx := code.substr(0, m.get_start()).count("\n")
			hits.append("%s L%d: %s" % [path.get_file(), idx + 1, lines[idx].strip_edges()])
	t.check("tools/bot_driver.gd has zero non-comment beat reads (deaf-bot instrument)",
		hits.is_empty(), "found %s" % [hits])

	var tmp := OS.get_temp_dir().path_join("bot_driver_sources_case_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	var lone := tmp.path_join("lone.gd")
	var a := tmp.path_join("a.gd")
	var b := tmp.path_join("b.gd")
	_write(lone, "const Flow := preload(\"res://src/core/flow.gd\")\n")
	_write(a, "const B := preload(\"%s\")\n" % b)
	_write(b, "const A := preload(\"%s\")\n" % a)

	var rec := Recorder.new()
	var got := _preloaded(rec, lone)
	t.eq("a start that preloads nothing under its folder fails the walk", rec.failed,
		["%s preloads a script under its folder" % lone])
	t.eq("a start that preloads nothing under its folder reads only itself", got.keys(), [lone])

	rec = Recorder.new()
	got = _preloaded(rec, a)
	t.eq("a preload cycle ends with no failure", rec.failed, [])
	t.eq("a preload cycle reads each script once", got.keys(), [a, b])

	for path in [lone, a, b]:
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(tmp)
	t.check("bot driver sources scratch folder is removed", not DirAccess.dir_exists_absolute(tmp), tmp)
