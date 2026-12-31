extends RefCounted

const Codex := preload("res://src/core/codex.gd")
const CombatCodex := preload("res://src/combat/codex_entries.gd")
const BossCodex := preload("res://src/boss/codex_entries.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

# A trick no fight allows, or none reports yet, is no goal for a player who lacks it, and stays with a
# player who has it. Read from a codex file as an old save holds it. A trick on a machine that no park
# sends out is left out the same way, and so is the move of a pilot without a ready body. Nothing else is.
# PLANT --plant-listed-trick -> [a player without them is not shown the unlisted tricks]
# PLANT --plant-lost-page -> [nothing else is left out]


func run(t) -> void:
	var unlisted: Array = CombatCodex.RETIRED + CombatCodex.DETECTOR_PENDING + BossCodex.DETECTOR_PENDING
	var ids: Array = _rows().map(func(row): return row.id)
	t.check("every unlisted trick still has its row", unlisted.all(func(id): return id in ids), str(unlisted))
	var fresh = _codex([])
	var shown: Array = fresh.entries().map(func(e): return e.id)
	if T.plant_active("--plant-listed-trick"):
		shown.append(unlisted[0])
	t.check("a player without them is not shown the unlisted tricks", not unlisted.any(func(id): return id in shown), str(shown.size()))
	if T.plant_active("--plant-lost-page"):
		shown.erase("counter_ram")
	var kind_of := func(id: String) -> String: return String(CombatCodex.DETECTORS.get(id, {}).get("kind", ""))
	var homeless: Array = ids.filter(func(id: String) -> bool: return PackMuster.homeless(kind_of.call(id)) or kind_of.call(id) in CombatCodex.NOT_YET)
	var grounded: Array = CombatCodex.ENTRIES.filter(func(row): return ClassDef.waits_for_body(String(row.get("kit", "")))).map(func(row): return row["id"])
	t.eq("nothing else is left out", ids.filter(func(id): return not id in shown and not id in unlisted and not id in homeless and not id in grounded), [])
	t.eq("and all of those are", homeless.filter(func(id): return id in shown), [])
	fresh.free()
	var all_the_rest = _codex(shown)
	t.eq("the page can be filled without them", all_the_rest.completion("enemy"), 1.0)
	all_the_rest.free()
	for id in unlisted:
		var old = _codex([id, "counter_ram"])
		var kept: Array = old.entries().filter(func(e): return e.id == id)
		t.check("an old save keeps %s" % id, old.last_error == "" and old.known(id) and kept.size() == 1 and kept[0].known, old.last_error)
		t.check("and its page has its text", old.entry_detail(id) != "" and old.entry_detail(id) == String(old.entry_info(id).text), old.entry_detail(id))
		old.free()


func _rows() -> Array:
	return CombatCodex.all() + BossCodex.all().map(func(row): return row.merged({"category": BossCodex.CATEGORY}))


func _codex(discovered: Array):
	var dir := "user://unlisted_tricks_case"
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(Codex.STATE_FILE)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema": 1, "discovered": discovered, "found": [], "found_categories": {}}))
	file.close()
	var codex := Codex.new()
	var events := GameEvents.new()
	codex.add_child(events)
	codex.setup(events, null, null, dir)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	for entry in _rows():
		codex.declare(entry)
	return codex
