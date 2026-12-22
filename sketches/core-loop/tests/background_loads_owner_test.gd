extends SceneTree

const T := preload("res://tests/support/t.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Game := preload("res://src/game.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const ArenaMindDress := preload("res://src/presentation/arena_mind_dress.gd")
const Boss := preload("res://src/boss/boss.gd")
const Flow := preload("res://src/core/flow.gd")

# Several owners may ask for one path, and take and drop release one ask whoever calls them. So an
# owner that releases a load it never asked for leaves the real asker with nothing. Each case asks
# for a path first, as somebody else, then lets an owner take or drop, and the first ask must remain.
#
# One lane, held by a sound sample for the whole test, so no asked file starts by itself.

const BLOCKER := "res://assets/audio/baked_sfx/"
const MODULE := "res://tests/support/module_stub.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new("background_loads_owner_test")
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	await process_frame

	var parts: Array = []
	for key in ArenaMindDress.PARTS:
		parts.append(ArenaMindDress.dir.path_join(ArenaMindDress.PARTS[key][0]))
	_first_asker(t, "leaving the Mind's fight", [MindDress.base_path, MindDress.kit_path],
		func(): MindDress.settle())
	_first_asker(t, "leaving the Mind's arena", parts, func(): ArenaMindDress.settle())
	var boss := Boss.new()
	_first_asker(t, "the first boss pickup", [Boss.PICKUP_PATH], func(): boss._ensure_pickup_assets())
	boss.free()
	var flow := Flow.new()
	_first_asker(t, "a boss module built at once", [MODULE], func(): flow._load_module(MODULE))
	flow.free()

	var codex: String = Game.CODEX_PATH
	game._bg_loaded[codex] = load(codex)
	_first_asker(t, "quitting while the park loads", [codex], func():
		game._begin_gameplay_bg_load()
		game._settle_bg_loads())

	game.queue_free()
	await process_frame
	quit(t.verdict())


func _first_asker(t: T, label: String, paths: Array, other_owner: Callable) -> void:
	BackgroundLoads.reset_for_tests(1)
	var sample: String = BLOCKER + DirAccess.get_files_at(BLOCKER)[0].trim_suffix(".import").trim_suffix(".remap")
	BackgroundLoads.request(sample)
	for path in paths:
		BackgroundLoads.request(path)
	other_owner.call()
	var lost := paths.filter(func(p): return BackgroundLoads.status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	t.eq("%s leaves the first asker its load" % label, lost, [])
	BackgroundLoads.reset_for_tests()
