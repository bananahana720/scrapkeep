extends SceneTree

# Every way the game gives the run something is named in the pickup catalogue, so a new kind of pickup fails here
# until it is drawn by tools/pickups_seen.gd or said to have no loose thing. This test draws nothing and says
# nothing about what is seen.
# Planted faults, each must fail: `-- plant_new_grant` adds a way of giving nobody named.
const Catalogue := preload("res://tools/support/pickup_catalogue.gd")
const Consumables := preload("res://src/build/consumables.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("pickup_sources_test")


func _initialize() -> void:
	_run.call_deferred()


func _scripts(dir: String, out: Array) -> void:
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	for name in DirAccess.get_directories_at(dir):
		_scripts(dir.path_join(name), out)


func _found() -> Dictionary:
	var grant := RegEx.create_from_string("\\b_?run\\.(add_scrap|add_cogs|add_part|add_panel|add_consumable|add_core|add_event_core|add_relic|recover_mass)\\(|\\.(cache_found)\\(")
	var files: Array = []
	_scripts("res://src", files)
	var out := {}
	for path: String in files:
		for hit in grant.search_all(FileAccess.get_file_as_string(path)):
			var method := hit.get_string(1) if hit.get_string(1) != "" else hit.get_string(2)
			out["%s %s" % [path.trim_prefix("res://src/"), method]] = true
	return out


func _run() -> void:
	var found := _found()
	if T.plant_active("plant_new_grant"):
		found["world/new_thing.gd add_part"] = true
	_t.check("the sources are read", found.size() > 40, "%d ways of giving" % found.size())
	var unnamed: Array = found.keys().filter(func(site): return not Catalogue.GRANTS.has(site))
	_t.check("every way of giving is named in the catalogue", unnamed.is_empty(), str(unnamed))
	var gone: Array = Catalogue.GRANTS.keys().filter(func(site): return not found.has(site))
	_t.check("the catalogue names none that is gone", gone.is_empty(), str(gone))
	var drawn := {}
	for kind in Catalogue.kinds():
		drawn[kind[0]] = true
	var undrawn: Array = Catalogue.GRANTS.values().filter(func(group): return not " " in group and not drawn.has(group))
	_t.check("every group the catalogue names is drawn", undrawn.is_empty(), str(undrawn))
	var declared: Array = []
	for hit in RegEx.create_from_string("const (KIND_[A-Z_]+) :=").search_all(FileAccess.get_file_as_string("res://src/build/scrap_field.gd")):
		declared.append(hit.get_string(1))
	declared.sort()
	var known: Array = Catalogue.FIELD_KINDS.duplicate()
	known.sort()
	_t.eq("the field has no kind of pickup the catalogue lacks", declared, known)
	var tools := Catalogue.tools()
	var rows: Array = Consumables.ROWS.keys()
	rows.append_array(Consumables.ROWS_W50.keys())
	_t.check("every tool that has a row is listed", rows.all(func(id): return tools.has(id)), str(rows.filter(func(id): return not tools.has(id))))
	quit(_t.verdict())
