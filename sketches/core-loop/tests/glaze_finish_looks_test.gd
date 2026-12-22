extends SceneTree

# Ensures every `glaze` contraption row across all parks names a finish with a
# registered visual look in Contraptions.GLAZE_FINISHES, and proves the check
# fails on a planted bad row.

const Contraptions := preload("res://src/world/contraptions.gd")
const PARK_DIR := "res://src/world/park"

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _row_has_look(row: Dictionary) -> bool:
	var finish := String(row.get("finish", ""))
	if not Contraptions.GLAZE_FINISHES.has(finish):
		return false
	return Contraptions.glaze_material_for(finish) != null


func _run() -> void:
	# Planted fault proof: an unknown finish MUST be rejected.
	var planted := {"id": "planted_glaze", "kind": "glaze", "finish": "unauthored_obsidian_wax", "sheen": true}
	_check(not _row_has_look(planted), "planted fault: glaze row with unknown finish is caught")

	var checked := 0
	var saw_sinkhole := false
	var saw_islands := false
	var files := DirAccess.get_files_at(PARK_DIR)
	files.sort()
	for f in files:
		if not (f.begins_with("park_") and f.ends_with(".json")):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(PARK_DIR.path_join(f)))
		if not (data is Dictionary):
			continue
		for row in data.get("contraption_rows", []):
			if not (row is Dictionary) or String(row.get("kind", "")) != "glaze":
				continue
			checked += 1
			var rid := String(row.get("id", ""))
			var finish := String(row.get("finish", ""))
			_check(_row_has_look(row), "%s:%s finish '%s' has a registered glaze look" % [f, rid, finish])
			_check(bool(row.get("sheen", false)), "%s:%s has sheen enabled" % [f, rid])
			if f == "park_sinkhole.json" and rid == "tube_glaze":
				saw_sinkhole = (finish == "bore")
			if f == "park_islands.json" and rid == "lookout_slipstream":
				saw_islands = (finish == "wind")

	_check(checked >= 4, "checked at least 4 glaze rows across parks (saw %d)" % checked)
	_check(saw_sinkhole, "park_sinkhole tube_glaze uses finish 'bore'")
	_check(saw_islands, "park_islands lookout_slipstream uses finish 'wind'")
	print("glaze_finish_looks_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
