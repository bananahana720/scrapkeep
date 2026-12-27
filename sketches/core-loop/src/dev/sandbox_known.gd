extends RefCounted

# What the player has met, read from the files of the real save. It opens them to read and never writes, moves or
# repairs one: a missing or damaged file means that nothing was met.

const SafeStore := preload("res://src/core/safe_store.gd")

const PROFILE := "profile.json"
const FINDS := "reward-finds.json"
const RUNS := "runs.ndjson"
const MET := "met."

var enemies := {}
var items := {}
var stages := {}


func read(dir: String, table: String) -> void:
	enemies.clear()
	items.clear()
	stages.clear()
	var profile := SafeStore.read_json(dir.path_join(PROFILE))
	if profile.state == "ok" and profile.doc.get("stats") is Dictionary:
		var stats: Dictionary = profile.doc.stats
		for key in stats:
			if String(key).begins_with(MET) and stats[key] is float and stats[key] > 0.0:
				enemies[String(key).trim_prefix(MET)] = true
	var finds := SafeStore.read_json(dir.path_join(FINDS), TYPE_ARRAY)
	if finds.state == "ok":
		_take_items(finds.doc)
	var file := FileAccess.open(dir.path_join(RUNS), FileAccess.READ)
	while file != null and not file.eof_reached():
		_take_run(file.get_line(), table)


func _take_run(line: String, table: String) -> void:
	var row = SafeStore.parse(line, TYPE_DICTIONARY) if line != "" else null
	if row == null or row.get("sandbox") == true or not row.get("stages") is Array:
		return
	for stage in row.stages:
		if not stage is Dictionary:
			continue
		_take_items(stage.get("part_ids_at_exit"))
		if row.get("table") == table and stage.get("stage") is float:
			stages[int(stage.stage)] = true


func _take_items(ids) -> void:
	if ids is Array:
		for id in ids:
			if id is String:
				items[id] = true
