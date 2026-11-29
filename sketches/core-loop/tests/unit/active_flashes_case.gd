extends RefCounted

const ActiveDefs := preload("res://src/combat/actives/active_defs.gd")
const SourceScan := preload("res://tests/support/source_scan.gd")

const DIR := "res://src/combat/actives/"


static func _unguarded(t, path: String, text: String) -> Array:
	var out := []
	var line_of := func(at: int) -> String: return "%s:%d" % [path.get_file(), text.substr(0, at).count("\n") + 1]
	for m in SourceScan.search(t, text, "effects\\b"):
		var start := m.get_start()
		var d := SourceScan.search(t, text.substr(start, 24), "^effects\\.(arc|ring|spark|beam)\\(")
		if d.is_empty():
			out.append(line_of.call(start) + " (not a direct draw)")
			continue
		var args := _args(text, start + d[0].get_end() - 1)
		var colour: String = args[args.size() - 2] if d[0].get_string(1) == "beam" and args.size() >= 2 else args[args.size() - 1]
		if not colour.strip_edges().begins_with("FlashGuard.peak("):
			out.append(line_of.call(start))
	for m in SourceScan.search(t, text, "\"color\"\\s*:\\s*([^,}]+)"):
		if not m.get_string(1).strip_edges().begins_with("FlashGuard.peak("):
			out.append(line_of.call(m.get_start()) + " (chain colour)")
	return out


static func _args(text: String, open: int) -> Array:
	var args := []
	var depth := 0
	var from := open + 1
	for i in range(open, text.length()):
		var c := text[i]
		if c == "(" or c == "[" or c == "{":
			depth += 1
		elif c == ")" or c == "]" or c == "}":
			depth -= 1
			if depth == 0:
				args.append(text.substr(from, i - from))
				return args
		elif c == "," and depth == 1:
			args.append(text.substr(from, i - from))
			from = i + 1
	return args


func run(t) -> void:
	var unguarded := []
	var texts := SourceScan.sources(t, [DIR])
	var scripts := texts.size()
	for path in texts:
		unguarded.append_array(_unguarded(t, path, texts[path]))
	t.eq("01 every mark an active draws goes through FlashGuard.peak", unguarded, [])
	var probe := "res://tests/fixtures/active_flashes_probe.txt"
	var caught := _unguarded(t, probe, SourceScan.text(t, probe))
	t.check("01b the scan catches a bare colour, a wrapped call, an alias and a chain colour",
		caught.size() == 4, str(caught))
	var outside := []
	for id in ActiveDefs.ROWS:
		var path: String = (ActiveDefs.ROWS[id]["kind"] as GDScript).resource_path
		if not path.begins_with(DIR):
			outside.append(path)
	t.check("02 every active's script lives where the scan reads", outside.is_empty() and scripts >= ActiveDefs.ROWS.size(), str(outside))
