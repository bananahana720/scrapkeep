extends RefCounted

const DECLARATION := "(?m)^\\s*(?:static\\s+|@[a-z0-9_]+(?:\\([^)]*\\))?\\s+)*"
const _META := "\\^$.|?*+()[]{}"
const _LITERAL_ESCAPES := ".()[]{}\"'/-_$^+*?\\"
const _COMMON_WORDS := {"const": true, "var": true, "func": true, "else": true, "return": true, "static": true, "class": true, "preload": true}

static var _walk_cache := {}
static var _text_cache := {}
static var _sources_cache := {}
static var _regex_cache := {}
static var _prefilter_cache := {}


static func reset_for_tests() -> void:
	_walk_cache.clear()
	_text_cache.clear()
	_sources_cache.clear()
	_regex_cache.clear()
	_prefilter_cache.clear()


static func matching(t, roots: Array, pattern: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(captures(t, roots, pattern).keys())
	return out


static func captures(t, roots: Array, pattern: String) -> Dictionary:
	var out := {}
	var re := _compile(t, pattern)
	if re == null:
		return out
	var texts := _sources_raw(t, roots)
	var lits: Array[String] = _prefilter_for(pattern)
	var lit_count := lits.size()
	var single := lits[0] if lit_count == 1 else ""
	for path in texts:
		var body: String = texts[path]
		if lit_count == 1:
			if not body.contains(single):
				continue
		elif lit_count > 1:
			var matched := false
			for lit in lits:
				if body.contains(lit):
					matched = true
					break
			if not matched:
				continue
		var found := re.search_all(body)
		if found.is_empty():
			continue
		var rows: Array[PackedStringArray] = []
		for hit in found:
			rows.append(hit.strings)
		out[path] = rows
	return out


static func sources(t, roots: Array) -> Dictionary:
	return _sources_raw(t, roots).duplicate(false)


static func _sources_raw(t, roots: Array) -> Dictionary:
	var out := {}
	if roots.is_empty():
		t.check("source scan has roots", false, "no root folder")
		return out
	var all_res := true
	var root_strs: Array[String] = []
	for root in roots:
		var rs := String(root)
		root_strs.append(rs)
		if not rs.begins_with("res://"):
			all_res = false
	var cache_key := "\n".join(root_strs) if all_res else ""
	if all_res and _sources_cache.has(cache_key):
		return _sources_cache[cache_key]
	var paths: Array[String] = []
	var clean := all_res
	for rs in root_strs:
		var files: Array[String] = []
		if rs.begins_with("res://") and _walk_cache.has(rs):
			files.assign(_walk_cache[rs])
		else:
			if not _walk(t, rs, files):
				clean = false
				continue
			if files.is_empty():
				t.check("source scan finds scripts under " + rs, false, "no .gd file")
				clean = false
				continue
			if rs.begins_with("res://"):
				_walk_cache[rs] = files.duplicate()
		paths.append_array(files)
	paths.sort()
	for path in paths:
		var body := text(t, path)
		if not body.is_empty():
			out[path] = body
		else:
			clean = false
	if clean:
		_sources_cache[cache_key] = out
	return out


static func text(t, path: String) -> String:
	var is_res := path.begins_with("res://")
	if is_res and _text_cache.has(path):
		return _text_cache[path]
	var body := FileAccess.get_file_as_string(path)
	var err := FileAccess.get_open_error()
	if err != OK or body.is_empty():
		t.check("source scan reads " + path, false, "error %d, %d characters" % [err, body.length()])
		return ""
	if is_res:
		_text_cache[path] = body
	return body


static func search(t, body: String, pattern: String) -> Array[RegExMatch]:
	var re := _compile(t, pattern)
	if re == null:
		var none: Array[RegExMatch] = []
		return none
	return re.search_all(body)


static func _compile(t, pattern: String) -> RegEx:
	if _regex_cache.has(pattern):
		return _regex_cache[pattern]
	var re := RegEx.new()
	if re.compile(pattern, false) != OK or not re.is_valid():
		t.check("source scan pattern compiles", false, pattern)
		return null
	_regex_cache[pattern] = re
	return re


static func _prefilter_for(pattern: String) -> Array[String]:
	if _prefilter_cache.has(pattern):
		return _prefilter_cache[pattern]
	var lits := _extract_prefilter(pattern)
	_prefilter_cache[pattern] = lits
	return lits


static func _extract_prefilter(pattern: String) -> Array[String]:
	var empty: Array[String] = []
	if pattern.contains("(?i") or pattern.contains("(?x") or pattern.contains("(?s") or pattern.contains("(?-"):
		return empty
	var p := pattern.trim_prefix("(?m)") if pattern.begins_with("(?m)") else pattern
	if _has_unsupported_group_modifier(p):
		return empty
	return _branch_prefilter(p)


static func _has_unsupported_group_modifier(p: String) -> bool:
	var i := 0
	var n := p.length()
	var in_class := false
	while i < n:
		var c := p[i]
		if c == "\\":
			i += 2
			continue
		if in_class:
			if c == "]":
				in_class = false
			i += 1
			continue
		if c == "[":
			in_class = true
			if i + 1 < n and p[i + 1] == "^":
				i += 1
			if i + 1 < n and p[i + 1] == "]":
				i += 1
			i += 1
			continue
		if c == "(" and i + 1 < n and p[i + 1] == "?":
			var tag := p.substr(i + 2, 1)
			if tag != ":" and tag != "!" and tag != "=" and tag != "<":
				return true
		i += 1
	return false


static func _split_top_level_alt(p: String) -> Array[String]:
	var out: Array[String] = []
	var depth := 0
	var in_class := false
	var start := 0
	var i := 0
	var n := p.length()
	while i < n:
		var c := p[i]
		if c == "\\":
			i += 2
			continue
		if in_class:
			if c == "]":
				in_class = false
			i += 1
			continue
		if c == "[":
			in_class = true
			if i + 1 < n and p[i + 1] == "^":
				i += 1
			if i + 1 < n and p[i + 1] == "]":
				i += 1
		elif c == "(":
			depth += 1
		elif c == ")":
			depth -= 1
		elif c == "|" and depth == 0:
			out.append(p.substr(start, i - start))
			start = i + 1
		i += 1
	out.append(p.substr(start, n - start))
	return out


static func _quantifier_end(p: String, pos: int) -> Dictionary:
	var n := p.length()
	if pos >= n:
		return {"end": pos, "optional": false}
	var c := p[pos]
	if c == "?" or c == "*":
		var end := pos + 1
		if end < n and (p[end] == "?" or p[end] == "+"):
			end += 1
		return {"end": end, "optional": true}
	if c == "+":
		var end := pos + 1
		if end < n and (p[end] == "?" or p[end] == "+"):
			end += 1
		return {"end": end, "optional": false}
	if c == "{":
		var close := p.find("}", pos + 1)
		if close > pos:
			var body := p.substr(pos + 1, close - pos - 1)
			var opt := body.begins_with("0") or body.begins_with(",")
			var end := close + 1
			if end < n and (p[end] == "?" or p[end] == "+"):
				end += 1
			return {"end": end, "optional": opt}
	return {"end": pos, "optional": false}


static func _branch_prefilter(p: String) -> Array[String]:
	var empty: Array[String] = []
	var branches := _split_top_level_alt(p)
	if branches.size() == 1:
		return _seq_prefilter(branches[0])
	var merged: Array[String] = []
	var seen := {}
	var overflow := false
	var common_pfx := ""
	var has_pfx := false
	for br in branches:
		var sub := _seq_prefilter(br)
		if sub.is_empty():
			return empty
		for lit in sub:
			if not has_pfx:
				common_pfx = lit
				has_pfx = true
			else:
				common_pfx = _common_prefix(common_pfx, lit)
			if not seen.has(lit):
				seen[lit] = true
				merged.append(lit)
				if merged.size() > 24:
					overflow = true
	if overflow:
		return _one(common_pfx) if common_pfx.length() >= 1 else empty
	return merged


static func _one(s: String) -> Array[String]:
	var out: Array[String] = [s]
	return out


static func _common_prefix(a: String, b: String) -> String:
	var limit := mini(a.length(), b.length())
	var k := 0
	while k < limit and a[k] == b[k]:
		k += 1
	return a.substr(0, k)


static func _leading_prefix(p: String) -> String:
	var branches := _split_top_level_alt(p)
	if branches.size() > 1:
		var pfx := _leading_prefix(branches[0])
		for k in range(1, branches.size()):
			if pfx.is_empty():
				return ""
			pfx = _common_prefix(pfx, _leading_prefix(branches[k]))
		return pfx
	var s := branches[0]
	var n := s.length()
	if n == 0:
		return ""
	if s[0] == "(":
		var depth := 1
		var j := 1
		var in_class := false
		while j < n and depth > 0:
			var ch := s[j]
			if ch == "\\":
				j += 2
				continue
			if in_class:
				if ch == "]":
					in_class = false
				j += 1
				continue
			if ch == "[":
				in_class = true
				if j + 1 < n and s[j + 1] == "^":
					j += 1
				if j + 1 < n and s[j + 1] == "]":
					j += 1
			elif ch == "(":
				depth += 1
			elif ch == ")":
				depth -= 1
			j += 1
		if depth != 0:
			return ""
		if _quantifier_end(s, j)["optional"]:
			return ""
		var inner_start := 1
		if s.substr(1, 1) == "?":
			if s.substr(2, 1) != ":":
				return ""
			inner_start = 3
		return _leading_prefix(s.substr(inner_start, j - 1 - inner_start))
	var out := ""
	var i := 0
	while i < n:
		var c := s[i]
		if c == "\\":
			if i + 1 >= n or not _LITERAL_ESCAPES.contains(s[i + 1]):
				break
			var q := _quantifier_end(s, i + 2)
			if q["optional"]:
				break
			out += s[i + 1]
			if int(q["end"]) > i + 2:
				break
			i += 2
			continue
		if _META.contains(c):
			break
		var q := _quantifier_end(s, i + 1)
		if q["optional"]:
			break
		out += c
		if int(q["end"]) > i + 1:
			break
		i += 1
	return out


static func _lit_rank(s: String) -> int:
	if s.is_empty():
		return 0
	if _COMMON_WORDS.has(s.strip_edges()):
		return 1
	return 10 + s.length()


static func _seq_prefilter(seq: String) -> Array[String]:
	var empty: Array[String] = []
	var best_single := ""
	var best_alts: Array[String] = []
	var lit := ""
	var i := 0
	var n := seq.length()
	while i < n:
		var c := seq[i]
		if c == "[":
			if _lit_rank(lit) > _lit_rank(best_single):
				best_single = lit
			lit = ""
			i += 1
			if i < n and seq[i] == "^":
				i += 1
			if i < n and seq[i] == "]":
				i += 1
			while i < n:
				if seq[i] == "\\":
					i += 2
					continue
				if seq[i] == "]":
					i += 1
					break
				i += 1
			i = int(_quantifier_end(seq, i)["end"])
			continue
		if c == "(":
			var lit_before := lit
			if _lit_rank(lit) > _lit_rank(best_single):
				best_single = lit
			lit = ""
			var depth := 1
			var j := i + 1
			var in_class := false
			while j < n and depth > 0:
				var ch := seq[j]
				if ch == "\\":
					j += 2
					continue
				if in_class:
					if ch == "]":
						in_class = false
					j += 1
					continue
				if ch == "[":
					in_class = true
					if j + 1 < n and seq[j + 1] == "^":
						j += 1
					if j + 1 < n and seq[j + 1] == "]":
						j += 1
				elif ch == "(":
					depth += 1
				elif ch == ")":
					depth -= 1
				j += 1
			if depth != 0:
				return empty
			var q := _quantifier_end(seq, j)
			var opt: bool = q["optional"]
			var inner_start := i + 1
			var skip_group := opt
			if not skip_group and seq.substr(i + 1, 1) == "?":
				var mod := seq.substr(i + 2, 1)
				if mod == ":" or mod == "=":
					inner_start = i + 3
				else:
					skip_group = true
			if not skip_group:
				var inner := seq.substr(inner_start, j - 1 - inner_start)
				if lit_before != "":
					var lead := _leading_prefix(inner)
					if lead != "":
						var combined := lit_before + lead
						if _lit_rank(combined) > _lit_rank(best_single):
							best_single = combined
				var cand := _branch_prefilter(inner)
				if cand.size() == 1:
					if _lit_rank(cand[0]) > _lit_rank(best_single):
						best_single = cand[0]
				elif cand.size() > 1 and _min_len(cand) >= 2:
					if best_alts.is_empty() or cand.size() < best_alts.size() \
							or (cand.size() == best_alts.size() and _min_len(cand) > _min_len(best_alts)):
						best_alts = cand
			i = int(q["end"])
			continue
		if c == "\\":
			if i + 1 >= n:
				break
			var nxt := seq[i + 1]
			if _LITERAL_ESCAPES.contains(nxt):
				var q := _quantifier_end(seq, i + 2)
				if q["optional"]:
					if _lit_rank(lit) > _lit_rank(best_single):
						best_single = lit
					lit = ""
				else:
					lit += nxt
					if int(q["end"]) > i + 2:
						if _lit_rank(lit) > _lit_rank(best_single):
							best_single = lit
						lit = ""
				i = int(q["end"])
			else:
				if _lit_rank(lit) > _lit_rank(best_single):
					best_single = lit
				lit = ""
				i = int(_quantifier_end(seq, i + 2)["end"])
			continue
		if _META.contains(c):
			if _lit_rank(lit) > _lit_rank(best_single):
				best_single = lit
			lit = ""
			i = int(_quantifier_end(seq, i + 1)["end"])
			continue
		var q := _quantifier_end(seq, i + 1)
		if q["optional"]:
			if _lit_rank(lit) > _lit_rank(best_single):
				best_single = lit
			lit = ""
		else:
			lit += c
			if int(q["end"]) > i + 1:
				if _lit_rank(lit) > _lit_rank(best_single):
					best_single = lit
				lit = ""
		i = int(q["end"])
	if _lit_rank(lit) > _lit_rank(best_single):
		best_single = lit
	if _lit_rank(best_single) >= 13:
		return _one(best_single)
	if not best_alts.is_empty() and _min_len(best_alts) >= 3:
		return best_alts
	if _lit_rank(best_single) >= 12:
		return _one(best_single)
	if not best_alts.is_empty() and _min_len(best_alts) >= 2:
		return best_alts
	if best_single.length() >= 3:
		return _one(best_single)
	return empty


static func _min_len(lits: Array[String]) -> int:
	var lo := 999999
	for s in lits:
		if s.length() < lo:
			lo = s.length()
	return lo if lo < 999999 else 0


static func _walk(t, root: String, out: Array[String]) -> bool:
	var dir := DirAccess.open(root)
	if dir == null:
		t.check("source scan opens " + root, false, "error %d" % DirAccess.get_open_error())
		return false
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not name.begins_with("."):
			var full := root.path_join(name)
			if dir.current_is_dir():
				_walk(t, full, out)
			elif name.ends_with(".gd"):
				out.append(full)
		name = dir.get_next()
	dir.list_dir_end()
	return true
