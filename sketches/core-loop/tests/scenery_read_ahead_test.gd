extends SceneTree

# The code that dresses the next world is read during the park before it, not in the one picture
# in which the Warden's fight starts.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Intent := preload("res://src/movement/intent.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")

var _t: T = T.new("scenery_read_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()

	var last := 1
	while int(game.ctx.stages.world_of(last + 1)) == int(game.ctx.stages.world_of(1)):
		last += 1
	var key := Worlds.scenery_of(int(game.ctx.stages.world_of(last + 1)))
	var path := String(Game.SCENERY_PATHS[key])
	_t.check("nobody has read it yet", not ResourceLoader.has_cached(path))

	if last > 1:
		game.events.stage_entered.emit(last - 1, false)
		_t.eq("not in a park with another of its own world ahead",
			BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	game.events.stage_entered.emit(last, false)
	_t.check("the last park of a world asks for it",
		BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	game.events.stage_entered.emit(last, true)
	for _i: int in 120:
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			break
		await process_frame
	_t.eq("it is there before the fight", BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_LOADED)
	_t.check("and dresses nothing yet", not game.hooked_scenery().has(key))

	game.events.warden_engaged.emit(last)
	_t.check("the fight puts it to work", game.hooked_scenery().has(key))
	_t.eq("and nobody waits for it any more", BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	game.events.stage_entered.emit(last, true)
	_t.eq("a second try does not ask again", BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)

	game.free()
	await process_frame
	quit(_t.verdict())
