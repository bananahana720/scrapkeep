extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")

const HISTORY: Array[String] = [
	"4-park_sinkhole.md combat.gd:488",
	"4-park_sinkhole.md tests/alpha_posture_bands_w23_test.gd:27",
	"4-park_sinkhole.md tools/bot_driver.gd:178",
	"4-park_sinkhole.md world.gd:505",
]
const CITING: Array[String] = [
	"res://../../docs/art/reference/MOTION-SPEC.md",
	"res://design-v3/CUSTOMIZE.md",
	"res://design-v3/PILOT-CLIPS.md",
	"res://design-v3/ROSTER-LOOK.md",
	"res://design-v3/park/stages/1-park_dam.md",
	"res://design-v3/park/stages/2-park_flume.md",
	"res://design-v3/park/stages/3-park_pit.md",
	"res://design-v3/park/stages/4-park_sinkhole.md",
	"res://design-v3/park/stages/5-park_islands.md",
	"res://design-v3/park/stages/6-park_crown.md",
	"res://src/world/park/park_crown.json",
	"res://src/world/park/park_dam.json",
	"res://src/world/park/park_flume.json",
	"res://src/world/park/park_islands.json",
	"res://src/world/park/park_pit.json",
	"res://src/world/park/park_sinkhole.json",
	"res://src/world/park/park_test.json",
]
const ROOTS := ["res://src", "res://tools", "res://tests"]
const LINE_CITATION := "[\\w/.]*\\.(?:gd|py|mjs|gdshader)(?::|#L)\\d+|`:\\d+|[\\w/.-]*\\.md(?::|#L)\\d+"
const SHAPES := [
	{"pattern": "\\(([\\w/]+\\.(?:gd|py)) ([A-Za-z_]\\w*)(?:\\(\\))?[),]", "file": 1, "name": 2},
	{"pattern": "(?<!\\.gd` |\\.py` )((?:`[A-Za-z_]\\w*(?:\\(\\))?`(?:\\(\\))?(?:,? and |,? or |, | to ))*)`([A-Za-z_]\\w*)(?:\\(\\))?`(?:\\(\\))? in `([\\w/]*\\.(?:gd|py))`",
		"file": 3, "name": 2, "list": 1},
	{"pattern": "`([\\w/]*\\.(?:gd|py))` `([A-Za-z_]\\w*)(?:\\(\\))?`(?:\\(\\))?((?:(?:,? and |,? or |, | to )`[A-Za-z_]\\w*(?:\\(\\))?`(?:\\(\\))?+(?! in `))*)",
		"file": 1, "name": 2, "list": 3},
]
const MIN_CITATIONS := 661


func run(t) -> void:
	var sources := SourceScan.sources(t, ROOTS, ["gd", "py"])
	_check_plants(t, sources)
	_check_read_failures(t)
	var found: Array[String] = []
	var citations: Array = []
	for path in CITING:
		var body := SourceScan.text(t, path)
		found.append_array(_line_tokens(t, path.get_file(), body))
		citations.append_array(_citations(t, path.get_file(), body))
	found.sort()
	t.eq("cited pages cite code by name, apart from the ruled history tokens", found, HISTORY)
	t.check("symbol citations found on the cited pages", citations.size() >= MIN_CITATIONS,
		"%d found, want at least %d" % [citations.size(), MIN_CITATIONS])
	t.eq("every symbol citation names a symbol its file holds", _missing(t, citations, sources), [] as Array[String])


func _check_plants(t, sources: Dictionary) -> void:
	var lines := "`plated_brute.gd:12`, x.gd#L5, PARK.md:73, PARK.md#L7, SOUND-STORY.md:74, design-v3/TRAVERSAL.md#L14 and `:20`, but `plated_brute.gd` `SLAM_RADIUS` names a symbol"
	t.eq("line rule catches each line form and passes a name", _line_tokens(t, "plant", lines),
		["plant plated_brute.gd:12", "plant x.gd#L5", "plant PARK.md:73", "plant PARK.md#L7", "plant SOUND-STORY.md:74",
			"plant design-v3/TRAVERSAL.md#L14", "plant `:20"] as Array[String])
	var names := "(burrower.gd _on_slammed) (burrower.gd _no_such_name) `guard_kind()` in `src/combat/warden.gd`, " \
		+ "`guard_kind`() in `src/combat/warden.gd`, `terrain.gd` `grid_height` and `no_such_file.gd` `grid_height`"
	var planted := _citations(t, "plant", names)
	t.eq("each symbol shape parses, with () inside or after the backticks", planted.size(), 6)
	t.eq("symbol rule reports a gone name and a gone file", _missing(t, planted, sources),
		["plant: burrower.gd _no_such_name (no such symbol)", "plant: no_such_file.gd grid_height (no such file)"] as Array[String])
	t.eq("symbol rule reports every citation when it reads no source", _missing(t, planted, {}).size(), planted.size())
	var python := _citations(t, "plant", "`EXPORT_ROUTES` in `pilot_clips.py`, (shell_base.py CONTROLS) and `pilot_clips.py` `NO_SUCH_ROUTE`")
	t.eq("each symbol shape parses a .py name", python.size(), 3)
	t.eq("symbol rule reads .py sources and reports a gone .py name", _missing(t, python, sources),
		["plant: pilot_clips.py NO_SUCH_ROUTE (no such symbol)"] as Array[String])
	var listed := _citations(t, "plant", "`grid_height`, `_no_such_list_name` and `drop_point()` in `src/world/terrain.gd`")
	t.eq("a list of names parses one citation per name", listed.size(), 3)
	t.eq("symbol rule checks every name of a list", _missing(t, listed, sources),
		["plant: src/world/terrain.gd _no_such_list_name (no such symbol)"] as Array[String])
	var tail := _citations(t, "plant", "`src/world/terrain.gd` `grid_height`, `_no_such_tail_name` and `drop_point()`")
	t.eq("a file then a list of names parses one citation per name", tail.size(), 3)
	t.eq("symbol rule checks every name after a file", _missing(t, tail, sources),
		["plant: src/world/terrain.gd _no_such_tail_name (no such symbol)"] as Array[String])
	var own := _citations(t, "plant", "`terrain.gd` `grid_height`, `ROWS` in `src/presentation/music_rows.gd`")
	t.eq("a name followed by its own file is not read into the list after a file", own.size(), 2)
	t.eq("symbol rule checks that name in its own file", _missing(t, own, sources), [] as Array[String])
	var own_call := _citations(t, "plant", "`terrain.gd` `grid_height`, `ROWS`() in `src/presentation/music_rows.gd`")
	t.eq("a name with () after its backticks, followed by its own file, is not read into the list after a file", own_call.size(), 2)
	t.eq("symbol rule checks that called name in its own file", _missing(t, own_call, sources), [] as Array[String])
	var commented := _citations(t, "plant", "(comment_only.gd only_in_comment) (comment_only.gd declared)")
	var source := {"res://plant/comment_only.gd": "# only_in_comment\nfunc declared() -> void:\n\tpass\n"}
	t.eq("symbol rule refuses a name found only in a comment", _missing(t, commented, source),
		["plant: comment_only.gd only_in_comment (no such symbol)"] as Array[String])
	var twins := {"res://plant/a/twin.gd": "const ONLY_A := 1\n", "res://plant/b/twin.gd": "const ONLY_B := 1\n"}
	t.eq("symbol rule refuses a file name that more than one source holds", _missing(t, _citations(t, "plant", "(twin.gd ONLY_A) (a/twin.gd ONLY_A)"), twins),
		["plant: twin.gd ONLY_A (2 files)"] as Array[String])


func _check_read_failures(t) -> void:
	var rec := SourceScan.Recorder.new()
	var body := SourceScan.text(rec, "res://design-v3/park/stages/0-no_such_page.md")
	t.check("a page that does not open fails the case", body.is_empty() and rec.failed.size() == 1, "%d failures" % rec.failed.size())
	rec = SourceScan.Recorder.new()
	var none := SourceScan.sources(rec, ["res://no_such_folder"])
	t.check("a source folder that does not open fails the case", none.is_empty() and not rec.failed.is_empty(), "%d failures" % rec.failed.size())
	rec = SourceScan.Recorder.new()
	var hits := SourceScan.search(rec, "x.gd:1", "(")
	t.check("a pattern that does not compile fails the case", hits.is_empty() and rec.failed.size() == 1, "%d failures" % rec.failed.size())


func _line_tokens(t, page: String, text: String) -> Array[String]:
	var out: Array[String] = []
	for hit in SourceScan.search(t, text, LINE_CITATION):
		out.append("%s %s" % [page, hit.get_string()])
	return out


func _citations(t, page: String, text: String) -> Array:
	var out := []
	for shape in SHAPES:
		for hit in SourceScan.search(t, text, shape["pattern"]):
			out.append({"page": page, "file": hit.get_string(shape["file"]), "name": hit.get_string(shape["name"])})
			if shape.has("list"):
				for item in SourceScan.search(t, hit.get_string(shape["list"]), "`([A-Za-z_]\\w*)"):
					out.append({"page": page, "file": hit.get_string(shape["file"]), "name": item.get_string(1)})
	return out


func _missing(t, citations: Array, sources: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for citation in citations:
		var paths: Array[String] = []
		for path: String in sources:
			if path.ends_with("/" + citation["file"]):
				paths.append(path)
		var why := ""
		if paths.is_empty():
			why = "no such file"
		elif paths.size() > 1:
			why = "%d files" % paths.size()
		elif SourceScan.search(t, sources[paths[0]], "(?m)^[^#\\n]*\\b%s\\b" % citation["name"]).is_empty():
			why = "no such symbol"
		if why != "":
			out.append("%s: %s %s (%s)" % [citation["page"], citation["file"], citation["name"], why])
	out.sort()
	return out
