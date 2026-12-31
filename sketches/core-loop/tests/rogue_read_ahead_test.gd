# smoke: timeout=120s fixed-fps=60
extends SceneTree
# guards: src/combat/rogue.gd src/world/world.gd
# The first rogue has a script of its own. It is read while the ball rolls through the park, so the picture in which the
# rogue appears waits for nothing.
# Planted: world.gd without its read_ahead -> FAIL on "its script stands before it is met".
# Planted: combat.gd read_ahead that does nothing -> FAIL on the same.

const Game := preload("res://src/game.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const T := preload("res://tests/support/t.gd")
const WAITS_FRAMES := 480

var _t := T.new("rogue_read_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	for i in WAITS_FRAMES:
		if not game.world.rogue_plan.is_empty():
			break
		await physics_frame
	var kind := String(game.world.rogue_plan.get("kind", ""))
	var path := String(Rogue.ROWS.get(kind, {}).get("script", ""))
	if not _t.check("the first park's rogue has a script of its own", path != "", kind):
		quit(_t.verdict())
		return
	for i in WAITS_FRAMES:
		if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			break
		await physics_frame
	_t.eq("its script stands before it is met", BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_LOADED)
	var body := Rogue.make(kind)
	_t.check("and its body is made of it", body.get_script().resource_path == path)
	_t.eq("the ask is given back", BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	body.free()
	Rogue.read_ahead(kind)
	_t.eq("one that comes back is not read again", BackgroundLoads.status(path), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	game.queue_free()
	await process_frame
	quit(_t.verdict())
