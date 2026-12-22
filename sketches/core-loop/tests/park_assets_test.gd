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
	var first := Assets.paths("park_dam")
	t.check("first park is resident before entry", not first.is_empty() and first.all(ResourceLoader.has_cached))
	events.stage_entered.emit(1, false)
	await _drain(prep)
	var second := Assets.paths("park_flume")
	t.check("upcoming park shares the channel", not first.filter(func(path): return path in second).is_empty())
	t.check("second park is resident before entry", second.all(ResourceLoader.has_cached))
	events.stage_entered.emit(1, true)
	t.check("retry does not schedule duplicate work", prep.ready_for_use())
	t.check("unknown parks have nothing to prepare", Assets.paths("missing").is_empty())
	prep.free()
	events.free()
	quit(t.verdict())


func _drain(prep: Assets) -> void:
	var frames := 0
	while not prep.ready_for_use() and frames < 6000:
		frames += 1
		await process_frame
	t.check("asset preparation drains", prep.ready_for_use())
