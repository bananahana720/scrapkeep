extends SceneTree

const Assets := preload("res://src/presentation/park_assets.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Events := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("park_assets_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var events := Events.new()
	var prep := Assets.new()
	root.add_child(prep)
	prep.start(Parks, events)
	t.check("opening park has a package", not prep.ready_for_use())
	await _drain(prep)
	# A new run reads the first park without the list of its entry.
	var first := Assets.paths("park_dam", false)
	t.check("first park is resident before entry", not first.is_empty() and first.all(ResourceLoader.has_cached))
	events.stage_entered.emit(1, false)
	await _drain(prep)
	var second := Assets.paths("park_flume")
	t.check("upcoming park shares the channel", not first.filter(func(path): return path in second).is_empty())
	t.check("second park is resident before entry", second.all(ResourceLoader.has_cached))
	events.stage_entered.emit(1, true)
	t.check("retry does not schedule duplicate work", prep.ready_for_use())
	t.check("unknown parks have nothing to prepare", Assets.paths("missing").is_empty())
	for map_id in ["park_dam", "park_flume"]:
		t.eq(map_id + " has every model of its breakables ready", _unlisted(map_id, Assets.paths(map_id, false)), [])
	t.check("planted: an empty list leaves the Dam's breakables out", not _unlisted("park_dam", []).is_empty())
	prep.free()
	await _a_saved_run_waits(events)
	await _behind_the_cover(events)
	events.free()
	quit(t.verdict())


# The park a saved run goes on in is read with the list of its entry, and keeps it while it is entered.
func _a_saved_run_waits(events: Events) -> void:
	for stage in [1, 5]:
		var prep := Assets.new()
		root.add_child(prep)
		prep.start(Parks, events, stage)
		var listed := Assets.paths(Parks.of(stage).map)
		var plain := Assets.paths(Parks.of(stage).map, false)
		t.check("park %d has a list for its entry" % stage, listed.size() > plain.size())
		await _drain(prep)
		t.check("park %d is read with its entry when a saved run waits there" % stage, listed.all(ResourceLoader.has_cached))
		events.stage_entered.emit(stage, false)
		t.check("park %d keeps them while it is entered" % stage, listed.all(ResourceLoader.has_cached))
		prep.free()
		await process_frame
		t.check("park %d gives them back" % stage, not listed.all(ResourceLoader.has_cached))


# The first start hides the view. The opening park must be asked for there, not when it opens.
func _behind_the_cover(events: Events) -> void:
	var was := root.disable_3d
	root.disable_3d = true
	var prep := Assets.new()
	root.add_child(prep)
	prep.start(Parks, events)
	for i in 600:
		await process_frame
	t.check("a covered view leaves the samples waiting", not prep.is_asked())
	prep.ask_covered()
	events.stage_entered.emit(1, false)
	var frames := 0
	while not prep.is_asked() and frames < 600:
		frames += 1
		await process_frame
	t.check("a first start asks for them behind the cover", prep.is_asked() and prep.get_child_count() > 1)
	prep.end_covered()
	await process_frame
	await process_frame
	t.check("and lets them go when the view opens", prep.get_child_count() <= 1)
	prep.free()
	root.disable_3d = was


func _drain(prep: Assets) -> void:
	var frames := 0
	while not prep.ready_for_use() and frames < 6000:
		frames += 1
		await process_frame
	t.check("asset preparation drains", prep.ready_for_use())


# Models a park's breakables stand, break and lie in that its lists do not name.
func _unlisted(map_id: String, listed: Array) -> Array:
	var out := []
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id))
	for row: Dictionary in park.destructible_rows:
		for key in ["model", "parts", "wreck"]:
			var path := "res://assets/models/%s.glb" % row.get(key, "")
			if row.has(key) and path not in listed and path not in out:
				out.append(path)
	return out
