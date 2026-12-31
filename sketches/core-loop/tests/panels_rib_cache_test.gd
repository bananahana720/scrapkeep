extends SceneTree
# smoke: solo timeout=240s

const Game := preload("res://src/game.gd")
const Panels := preload("res://src/build/panels.gd")
const T := preload("res://tests/support/t.gd")
const Activities := preload("res://src/world/activities.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SideEnds := preload("res://src/world/side_ends.gd")
const GameEvents := preload("res://src/core/game_events.gd")

# IL-01 rib caches on the real Spillway (park table, stage 1, park_dam):
# 1. Panels.RIB_CACHES panels wait on the ground once the stage is in play, each in an
#    off-spine dead end (director.off_spine) or where a side way ends (side_ends.gd), apart from each other and from the spawn.
# 2. Each carries its tells: a lit lamp on a post and the chime loop, and the lamp goes with the cache.
# 3. A retry puts back the same caches at the same spots, never a second set.
# 4. Rolling onto one takes it as a panel.
# 6. The slow search for side ends is done by then, on the worker.
# 5. A park row tagged off_spine (the dam's lobber ledge, ruling bd) reads off the spine whatever the graph says.

const WAIT_TICKS := 600
# A cache may slide off a steep face to level ground beside its place (build.gd CACHE_SLIDE_M).
const ON_END_M := 14.0

var _t := T.new("panels_rib_cache_test")
var _game


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	# The search for side ends takes 100 ms or more: the worker has done it before the park is played, never the game itself.
	var ready: Array[bool] = []
	var game: Game = _game
	var events: GameEvents = game.ctx.events
	var _hears := events.stage_entered.connect(func(_stage: int, _retry: bool) -> void:
		ready.append(SideEnds.known(Activities.shared_graph(Activities.graph_path("park_dam")))))
	_game.flow.press_start()
	_game.flow.choose_class(1)
	var scrap = _game.build.scrap
	for i in WAIT_TICKS:
		await physics_frame
		if scrap.cache_count() > 0:
			break
	var _known := _t.check("the side ends are known when the park is entered", not ready.is_empty() and ready[0], str(ready))
	var caches: Array = scrap.caches()
	_t.eq("three caches wait", caches.size(), Panels.RIB_CACHES)
	var director = _game.ctx.root.get_node("World").director
	# Ruling bd: the lobber ledge is tagged off-spine, so its kills keep the rib rate though the cliff fill opened a drop in.
	_t.eq("the tagged lobber ledge reads off the spine", director.off_spine(Vector3(-185.0, _game.ctx.terrain.height(-185.0, 455.0), 455.0)), 1)
	var spawn: Vector3 = _game.player.ball_position()
	var apart := true
	var graph: ParkGraph = Activities.shared_graph(Activities.graph_path("park_dam"))
	var ends := Array(SideEnds.of(graph))
	for c in caches:
		_t.check("cache in a dead end or where a side way ends (%s)" % c["id"], director.off_spine(c["at"]) == 1 or ends.any(func(node: int) -> bool:
			return graph.position(node).distance_to(c["at"]) < ON_END_M), str(c["at"]))
		_t.check("cache far from the spawn (%s)" % c["id"], c["at"].distance_to(spawn) > 40.0, "%.0f m" % c["at"].distance_to(spawn))
		_t.check("cache holds a panel", Panels.ROWS.has(c["id"]), c["id"])
		var item: Node3D = c["item"]
		var lamp: Node3D = c["lamp"]
		var bulb: MeshInstance3D = lamp.get_node("Lamp") if lamp != null else null
		_t.check("lamp tell", bulb != null and bulb.material_override.emission_enabled and bulb.global_position.y - c["foot"].y > 2.0
			and Vector2(lamp.global_position.x - c["foot"].x, lamp.global_position.z - c["foot"].z).length() < 1.5, "%s" % [lamp])
		_t.check("chime tell", item.get_node_or_null("CacheChime") is AudioStreamPlayer3D, "CacheChime")
		for d in caches:
			if d != c and c["at"].distance_to(d["at"]) < 10.0:
				apart = false
	_t.check("caches stand apart", apart, "%d caches" % caches.size())
	var before := caches.map(func(c): return [c["at"].snapped(Vector3.ONE * 0.01), c["id"]])
	_game.flow.retry_stage()
	for i in 30:
		await physics_frame
	var after: Array = scrap.caches().map(func(c): return [c["at"].snapped(Vector3.ONE * 0.01), c["id"]])
	_t.eq("retry puts back the same caches", after, before)
	# Clearing the caches takes every lamp with it, the first time and the next.
	for attempt in 2:
		_t.eq("one lamp a cache before clear %d" % attempt, _lamps(scrap), Panels.RIB_CACHES)
		scrap.clear_caches()
		await process_frame
		_t.eq("no CacheLamp left after clear %d" % attempt, [_lamps(scrap), scrap.lamps_held()], [0, 0])
		_game.flow.retry_stage()
		for i in 30:
			await physics_frame
	_t.eq("panels before the take", _game.run.panels.size(), 0)
	var target: Vector3 = scrap.caches()[0]["at"]
	var taken_lamp: Node3D = scrap.caches()[0]["lamp"]
	_game.player.reset_to(target + Vector3.UP * 1.5)
	for i in 30:
		await physics_frame
		if _game.run.panels.size() > 0:
			break
	_t.eq("rolling onto a cache takes it", _game.run.panels.size(), 1)
	_t.eq("one cache left behind fewer", scrap.cache_count(), Panels.RIB_CACHES - 1)
	await process_frame
	_t.check("its lamp goes with it", not is_instance_valid(taken_lamp), "still standing")
	_game.free()
	quit(_t.verdict())


# The lamp posts standing under the field.
func _lamps(scrap: Node) -> int:
	return scrap.get_children().filter(func(n: Node): return n.has_node("Cage") and n.has_node("Lamp")).size()
