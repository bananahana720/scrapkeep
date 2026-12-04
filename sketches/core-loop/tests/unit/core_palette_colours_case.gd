extends RefCounted

const SourceScan := preload("res://tests/support/source_scan.gd")

const PALETTE := "res://src/core/palette.gd"
const ANNOTATION := "(?:@[a-z0-9_]+(?:\\([^)]*\\))?\\s+)*"
const FORBIDDEN := "(?m)\\b(?:pre)?load\\s*\\(|\\.new\\s*\\(|^\\s*" + ANNOTATION + "static\\s+" + ANNOTATION + "var\\b"


class Recorder:
	var failed: Array[String] = []

	func check(label: String, ok: bool, _detail: String = "") -> bool:
		if not ok:
			failed.append(label)
		return ok


func _hits(t, body: String) -> Array[String]:
	var out: Array[String] = []
	for hit in SourceScan.search(t, body, FORBIDDEN):
		out.append(hit.get_string().strip_edges())
	return out


func _guard(t, path: String) -> void:
	var source := SourceScan.text(t, path)
	t.check("core palette reads", not source.is_empty(), path)
	var hits := _hits(t, source)
	t.check("core palette holds no preload, load, static var or .new()", hits.is_empty(), str(hits))


func run(t) -> void:
	t.eq("fixture control: a static var is found", _hits(t, "static var _cache := {}\n"), ["static var"])
	t.eq("fixture control: an annotated static var is found", _hits(t, "@warning_ignore(\"unused\") static var _n := 0\n"), ["@warning_ignore(\"unused\") static var"])
	t.eq("fixture control: a preload is found", _hits(t, "const Slots := preload(\"res://x.gd\")\n"), ["preload("])
	t.eq("fixture control: a load in a function is found", _hits(t, "static func f():\n\treturn load(\"res://y.tres\")\n"), ["load("])
	t.eq("fixture control: a material built in a function is found", _hits(t, "static func steel() -> StandardMaterial3D:\n\tvar mat := StandardMaterial3D.new()\n\treturn mat\n"), [".new("])
	t.eq("fixture control: a material held in a constant is found", _hits(t, "const GLOW := StandardMaterial3D.new ()\n"), [".new ("])
	t.eq("fixture control: a colour constant and a pure function pass", _hits(t, "const SAND := Color(\"d2c5a5\")\n\n\nstatic func live(_c = null) -> Color:\n\treturn SAND\n"), [])
	var missing := PALETTE.get_base_dir().path_join("no_such_palette.gd")
	var rec := Recorder.new()
	_guard(rec, missing)
	t.eq("the guard fails when it reads no file", rec.failed, ["source scan reads " + missing, "core palette reads"])
	_guard(t, PALETTE)
