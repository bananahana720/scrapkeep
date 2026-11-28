extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")

const OWNER := "res://src/core/model_file.gd"
const READ := "(?<![\\w.])((?:ResourceLoader\\.)?(?:load|load_threaded_request|load_threaded_get))\\(([^\\n]*)"
const NAMED := SourceScan.DECLARATION + "(?:const|var)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*[A-Za-z0-9_\\[\\]]+\\s*)?:?=\\s*([^\\n]+)"
const GLB := "\\.glb[\"']"
const SCENE_TYPES := ["", "PackedScene"]

const LEFT := {
	"res://src/boss/mind_dress.gd": [3, "threaded warm-ahead of the mind boss base and kit: prepare() asks, settle() and _take() collect"],
	"res://src/boss/requisition.gd": [2, "threaded warm-ahead of Brindle and the scooter, one file per frame in warm()"],
	"res://src/presentation/arena_bowl_dress.gd": [3, "threaded warm-ahead of the bowl kits, collected one per frame"],
	"res://src/presentation/arena_mind_dress.gd": [3, "threaded warm-ahead of the mind arena kit"],
	"res://src/presentation/bake_warm.gd": [3, "threaded warm-up of the models the next stage bakes, one per frame"],
	"res://src/experimental/live_run_bridge.gd": [1, "reads a .tscn chunk scene named in CHUNK_SCENES, not a model file; the scan only sees a scene read whose path it cannot resolve"],
	"res://src/world/scatter.gd": [2, "threaded read of the scatter models with CACHE_MODE_IGNORE during the stage build, collected per frame"],
	"res://src/world/park/park_recipes.gd": [4, "threaded read of the park's recipe models and slot materials during the park build, with a main-thread read of the same list when headless"],
}


class Recorder:
	var failed: Array[String] = []

	func check(label: String, ok: bool, _detail: String = "") -> bool:
		if not ok:
			failed.append(label)
		return ok


static func reads(t, roots: Array, pattern := READ) -> Dictionary:
	var out := {}
	var hits: Dictionary = SourceScan.captures(t, roots, pattern)
	t.check("the model read scan finds load calls", not hits.is_empty())
	var named := SourceScan.captures(t, roots, NAMED)
	var glb := SourceScan.matching(t, roots, GLB)
	for path: String in hits:
		var names := {}
		for row: PackedStringArray in named.get(path, []):
			names[row[1]] = row[2].strip_edges() if not names.has(row[1]) else ""
		for row: PackedStringArray in hits[path]:
			if is_model_read(row[1], row[2], names, path in glb):
				out[path] = int(out.get(path, 0)) + 1
	return out


static func is_model_read(call: String, rest: String, names: Dictionary, names_glb: bool) -> bool:
	var parsed := _call(rest)
	var args: Array = parsed["args"]
	if args.is_empty():
		return false
	var cast := ""
	var tail: String = parsed["tail"]
	if tail.begins_with("as "):
		cast = tail.substr(3).get_slice(" ", 0).get_slice(")", 0).strip_edges()
	if call.ends_with("load_threaded_request") and args.size() > 1:
		cast = String(args[1]).trim_prefix("\"").trim_suffix("\"")
	var known := _resolve(args[0], names, 0)
	if known == "glb":
		return true
	if known == "other":
		return false
	return cast == "PackedScene" or (names_glb and cast in SCENE_TYPES)


static func _resolve(text: String, names: Dictionary, depth: int) -> String:
	var value := text.strip_edges()
	if value.contains(".glb"):
		return "glb"
	if value.begins_with("\"") and value.ends_with("\"") and value.count("\"") == 2:
		return "other"
	if depth < 4 and value.is_valid_identifier() and String(names.get(value, "")) != "":
		return _resolve(names[value], names, depth + 1)
	return ""


static func _call(rest: String) -> Dictionary:
	var args := []
	var depth := 0
	var quoted := false
	var start := 0
	for i in rest.length():
		var c := rest[i]
		if c == "\"" and (i == 0 or rest[i - 1] != "\\"):
			quoted = not quoted
		elif quoted:
			continue
		elif c in ["(", "[", "{"]:
			depth += 1
		elif c in [")", "]", "}"] and depth > 0:
			depth -= 1
		elif c == ")" or (c == "," and depth == 0):
			args.append(rest.substr(start, i - start).strip_edges())
			start = i + 1
			if c == ")":
				return {"args": args.filter(func(a: String) -> bool: return a != ""), "tail": rest.substr(i + 1).strip_edges()}
	return {"args": [], "tail": ""}


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func run(t) -> void:
	var found := reads(t, ["res://src"])
	var unexpected: Array[String] = []
	for path: String in found:
		if path == OWNER:
			continue
		var want: int = LEFT[path][0] if LEFT.has(path) else 0
		if found[path] != want:
			unexpected.append("%s reads %d model files itself, want %d" % [path, found[path], want])
	for path: String in LEFT:
		t.check("%s is left out for a reason" % path, String(LEFT[path][1]) != "")
		if not found.has(path):
			unexpected.append("%s no longer reads a model file itself: drop it from LEFT" % path)
	unexpected.sort()
	t.eq("only ModelFile and the threaded readers in LEFT read a model file themselves", unexpected, [])

	var tmp := OS.get_temp_dir().path_join("model_loads_case_%d" % OS.get_process_id())
	var good := tmp.path_join("good")
	var bare := tmp.path_join("bare")
	var blank := tmp.path_join("blank")
	for dir in [good, bare, blank]:
		DirAccess.make_dir_recursive_absolute(dir)
	_write(good.path_join("a.gd"), "const KIT := \"res://k.glb\"\nconst LOOK := \"res://l.tres\"\nstatic var kit_path := KIT\n\nfunc f(path):\n\tload(kit_path)\n\tload(LOOK)\n\tload(path) as Material\n\tload(path) as PackedScene\n\tResourceLoader.load_threaded_request(path, \"Material\")\n\tResourceLoader.load_threaded_request(path)\n\tpreload(\"res://k.glb\")\n\tthing.load(path)\n")
	_write(good.path_join("b.gd"), "func g():\n\tload(\"res://src/x.gd\").new()\n\tload(\"res://m.glb\")\n")
	_write(good.path_join("c.gd"), "func h(path):\n\tvar a := (load(path) as PackedScene).instantiate()\n\tload(path)\n\tload(\"res://s.tscn\") as PackedScene\n")
	_write(bare.path_join("notes.txt"), "load(\"res://k.glb\")\n")
	_write(blank.path_join("blank.gd"), "")
	var rec := Recorder.new()
	var scratch := reads(rec, [good])
	t.eq("a scratch scan records no failure", rec.failed, [])
	t.eq("a read through a var that names a glb constant, a scene read and a bare threaded request in a file naming a glb count; a read cast to another type, a non-glb constant, preload and another object's load do not", scratch.get(good.path_join("a.gd"), 0), 3)
	t.eq("a literal glb read counts and a script read does not", scratch.get(good.path_join("b.gd"), 0), 1)
	t.eq("a scene read counts in a file naming no glb, and a bare read or a named non-glb scene does not", scratch.get(good.path_join("c.gd"), 0), 1)
	rec = Recorder.new()
	scratch = reads(rec, [blank])
	t.check("an empty read fails the model read scan", rec.failed.has("source scan reads " + blank.path_join("blank.gd")), str(rec.failed))
	t.check("a scan that finds no load call fails", rec.failed.has("the model read scan finds load calls"), str(rec.failed))
	t.eq("an empty read finds no reader", scratch, {})
	rec = Recorder.new()
	scratch = reads(rec, [bare])
	t.check("a root with no script fails the model read scan", rec.failed.has("source scan finds scripts under " + bare), str(rec.failed))
	var missing := tmp.path_join("missing")
	rec = Recorder.new()
	scratch = reads(rec, [missing])
	t.check("a root that does not open fails the model read scan", rec.failed.has("source scan opens " + missing), str(rec.failed))
	t.eq("a root that does not open finds no reader", scratch, {})
	rec = Recorder.new()
	scratch = reads(rec, [good], "(")
	t.check("a pattern that does not compile fails the model read scan", rec.failed.has("source scan pattern compiles"), str(rec.failed))
	t.eq("a pattern that does not compile finds no reader", scratch, {})

	for path in [good.path_join("a.gd"), good.path_join("b.gd"), good.path_join("c.gd"), bare.path_join("notes.txt"), blank.path_join("blank.gd")]:
		DirAccess.remove_absolute(path)
	for dir in [good, bare, blank, tmp]:
		DirAccess.remove_absolute(dir)
	t.check("the model read scan's scratch folder is removed", not DirAccess.dir_exists_absolute(tmp), tmp)
