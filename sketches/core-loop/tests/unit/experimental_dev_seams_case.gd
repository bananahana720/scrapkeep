extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")
const EnvTags := preload("res://src/experimental/env_tags.gd")
const DEV_DIR := "res://src/dev"
const EXPERIMENTAL_DIR := "res://src/experimental"
const CAPTURE := "res://src/dev/dev_capture.gd"
const ACTOR_CRAFT := "res://src/experimental/live_world_actor_craft.gd"
const BRIDGE := "res://src/experimental/live_run_bridge.gd"


func run(t) -> void:
	for name in ["_busy", "_shots", "shot_dir"]:
		t.eq("only dev_capture.gd declares %s in src/dev" % name,
			SourceScan.matching(t, [DEV_DIR], SourceScan.DECLARATION + "var\\s+" + name + "\\b"), [CAPTURE])
	t.eq("only dev_capture.gd declares the SHOT_DIR, SHEET_* and SAME_LUMA constants in src/dev",
		SourceScan.matching(t, [DEV_DIR], "(?m)^\\s*const\\s+(SHOT_DIR|SHEET_[A-Z0-9_]+|SAME_LUMA)\\b"), [CAPTURE])
	t.eq("only dev_capture.gd declares the still, QA-pack and sheet calls in src/dev",
		SourceScan.matching(t, [DEV_DIR],
			"(?m)^\\s*(static\\s+)?func\\s+(shot|shot_detailed|qa_pack_detailed|contact_sheet|sheet_detailed|sheet_ids|sheet_grid)\\("),
		[CAPTURE])

	for name in ["_mesh_cache", "_fx_mats"]:
		t.eq("only live_world_actor_craft.gd declares %s in src/experimental" % name,
			SourceScan.matching(t, [EXPERIMENTAL_DIR], SourceScan.DECLARATION + "var\\s+" + name + "\\b"), [ACTOR_CRAFT])
	t.eq("only live_world_actor_craft.gd declares mesh builders in src/experimental",
		SourceScan.matching(t, [EXPERIMENTAL_DIR], "(?m)^\\s*(static\\s+)?func\\s+\\w+_mesh\\("), [ACTOR_CRAFT])

	t.eq("only live_run_bridge.gd holds the experimental audio cooldowns",
		SourceScan.matching(t, [EXPERIMENTAL_DIR], SourceScan.DECLARATION + "var\\s+audio_cooldowns\\b"), [BRIDGE])
	t.eq("no script under src/ declares _last_trigger_s",
		SourceScan.matching(t, ["res://src"], SourceScan.DECLARATION + "var\\s+_last_trigger_s\\b"), [])

	_graph_and_code_hygiene(t)


func _graph_and_code_hygiene(t) -> void:
	var texts := SourceScan.sources(t, [EXPERIMENTAL_DIR])
	t.check("script walk of %s finds env_tags.gd" % EXPERIMENTAL_DIR, texts.has("res://src/experimental/env_tags.gd"), "found %d" % texts.size())

	var preload_pattern := 'preload\\("([^"]+)"\\)'
	var preload_re := RegEx.new()
	t.eq("regex compiles: %s" % preload_pattern, preload_re.compile(preload_pattern), OK)
	var static_var_pattern := "(?m)^\\s*static\\s+var\\b"
	var static_var_re := RegEx.new()
	t.eq("regex compiles: %s" % static_var_pattern, static_var_re.compile(static_var_pattern), OK)
	var tag_const_pattern := "(?m)^\\s*const\\s+(ENV_TAGS|CANONICAL_TAGS|TAG_(ELECTRIFIED|BURNING|SLAG_COATED|MAGNETIC|COOLANT_BRITTLE|SOAKED_CONDUCTIVE))\\b"
	var tag_const_re := RegEx.new()
	t.eq("regex compiles: %s" % tag_const_pattern, tag_const_re.compile(tag_const_pattern), OK)
	var never_brake_pattern := "(?m)^\\s*(static\\s+)?func\\s+_?never_brake\\w*\\b"
	var never_brake_re := RegEx.new()
	t.eq("regex compiles: %s" % never_brake_pattern, never_brake_re.compile(never_brake_pattern), OK)

	var graph := {}
	var static_vars: Array[String] = []
	var comment_hits: Array[String] = []
	var tag_decl_dups: Array[String] = []
	var tag_vocab_dups: Array[String] = []
	var never_brake_dups: Array[String] = []

	for path in texts:
		var text: String = texts[path]
		var deps: Array[String] = []
		for m in preload_re.search_all(text):
			var dep := String(m.get_string(1))
			if dep.ends_with(".gd"):
				deps.append(dep)
		graph[path] = deps
		if static_var_re.search(text) != null:
			static_vars.append(path)
		if path != "res://src/experimental/env_tags.gd":
			if tag_const_re.search(text) != null:
				tag_decl_dups.append(path)
			var all_tags_present := true
			for tag_name in EnvTags.CANONICAL_TAGS:
				if not text.contains('&"' + String(tag_name) + '"'):
					all_tags_present = false
					break
			if all_tags_present:
				tag_vocab_dups.append(path)
		if never_brake_re.search(text) != null:
			never_brake_dups.append(path)
		var lines := text.split("\n")
		for idx in lines.size():
			var stripped := lines[idx].strip_edges()
			if stripped.begins_with("#"):
				comment_hits.append("%s:%d" % [path, idx + 1])

	var has_cycle := _has_directed_cycle(graph)
	t.eq("zero circular preload dependencies in src/experimental", has_cycle, false)
	t.eq("zero mutable static var in src/experimental", static_vars, [])
	t.eq("zero # comment lines in src/experimental", comment_hits, [])
	t.eq("env tag name constants declared only in env_tags.gd", tag_decl_dups, [])
	t.eq("canonical env tag vocabulary declared only in env_tags.gd", tag_vocab_dups, [])
	t.eq("zero duplicate never_brake helpers in src/experimental", never_brake_dups, [])


func _has_directed_cycle(graph: Dictionary) -> bool:
	var state := {}
	for node in graph.keys():
		if int(state.get(node, 0)) == 0:
			if _dfs_cycle(String(node), graph, state):
				return true
	return false


func _dfs_cycle(node: String, graph: Dictionary, state: Dictionary) -> bool:
	state[node] = 1
	for nxt in graph.get(node, []):
		var ns := String(nxt)
		if not graph.has(ns):
			continue
		var st := int(state.get(ns, 0))
		if st == 1:
			return true
		if st == 0 and _dfs_cycle(ns, graph, state):
			return true
	state[node] = 2
	return false
