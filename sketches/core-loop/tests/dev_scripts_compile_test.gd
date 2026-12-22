extends SceneTree

# The film and dev-console scripts load only when their flag is given, so nothing else compiles
# them. One that does not parse takes every recorded drive down with it.

const T := preload("res://tests/support/t.gd")
const FOLDER := "res://src/dev/"

var _t := T.new("dev_scripts_compile_test")


func _initialize() -> void:
	var broken: Array[String] = []
	var seen := 0
	for file: String in DirAccess.get_files_at(FOLDER):
		if file.get_extension() != "gd":
			continue
		seen += 1
		var script := load(FOLDER + file) as Script
		if script == null or not script.can_instantiate():
			broken.append(file)
	_t.check("there are dev scripts to compile", seen > 0, "%d" % seen)
	_t.eq("every dev script compiles", broken, [] as Array[String])
	quit(_t.verdict())
