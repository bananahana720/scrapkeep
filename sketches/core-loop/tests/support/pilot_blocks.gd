extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")
const ROW := '^"([a-z0-9_]+)"\\s*:\\s*\\{|"id":\\s*"([a-z0-9_]+)"'

static func ids(t, path: String) -> Array:
	var out := []
	var inside := false
	for line in SourceScan.text(t, path).split("\n"):
		var s := line.strip_edges()
		if s.begins_with("# --- end "):
			inside = false
		elif s.begins_with("# --- ") and "P-C" in s:
			inside = true
		elif inside:
			var found := SourceScan.search(t, s, ROW)
			if not found.is_empty():
				var m := found[0]
				var id := m.get_string(1) if m.get_string(1) != "" else m.get_string(2)
				if not id in out:
					out.append(id)
	return out


static func shared(t, all_ids: Array, path: String) -> Array:
	var pilot := ids(t, path)
	return all_ids.filter(func(id): return not id in pilot)
