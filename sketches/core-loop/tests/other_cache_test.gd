# smoke: fixed-fps=60 timeout=300s
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const Objectives := preload("res://src/core/objectives.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

# A park holds several boxes that all look like a cache: those the lamp leads to, and the relic's, which it never leads
# to. A player who had just opened the relic's box still read "Crack open the cache" for half a minute and could not
# tell whether that box had counted. Once a box stands open the line says that it means the other one.
#
# PLANT --plant-box-stays-shut -> [park_sinkhole: with the relic's box open the line means the other cache]
# PLANT --plant-old-words -> [park_sinkhole: with the relic's box open the line means the other cache]

const NEAR_M := 60.0
const SPOTS := 12
const UP_M := 25.0
# The other three hold no cache that an ordinary roll opens from the road, so the lamp leads to none there.
const LEADS := ["park_pit", "park_sinkhole", "park_crown"]
const PLAIN := "Crack open the cache"
const OTHER := "Crack open the other cache"

var _t := T.new("other_cache_test")
var _game: Variant


func _initialize() -> void:
	if not _t.refused:
		_go.call_deferred()


func _go() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	@warning_ignore("unsafe_method_access")
	_game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	_game.flow.choose_class(0)
	var parks := 0
	for stage in range(1, ParkDefs.COUNT + 1):
		var map_id := String(ParkDefs.of(stage).get("map", ""))
		if LockRows.park_first(map_id).is_empty():
			continue
		parks += 1
		await _park(stage, map_id)
	@warning_ignore("return_value_discarded")
	_t.eq("every park was played", parks, ParkDefs.COUNT)
	@warning_ignore("unsafe_method_access")
	_game.queue_free()
	quit(_t.verdict())


func _hold(at: Vector3, seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		@warning_ignore("unsafe_method_access")
		_game.player.reset_to(at)
		await physics_frame


func _line() -> String:
	if T.plant_active("--plant-old-words"):
		@warning_ignore("unsafe_method_access")
		return Objectives.lead_words(_game.world.park_lead.leading().get("kind", ""))
	@warning_ignore("unsafe_method_access")
	return _game.hud.objective_reading().words


func _enter(stage: int) -> void:
	@warning_ignore("unsafe_method_access")
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	@warning_ignore("unsafe_method_access")
	await _hold(_game.player.shown_position(), 1.0)
	@warning_ignore("unsafe_method_access")
	_game.world.interact.finish_build()


# Stands the ball round each cache the lamp may show until the lamp, choosing anew, takes that one.
func _led_to_a_cache(map_id: String) -> Dictionary:
	var lead: Variant = _game.world.park_lead
	@warning_ignore("unsafe_method_access")
	for offer: Variant in lead.offers().filter(func(o: Variant) -> Variant: return o.kind == "cracked_cache"):
		for step in SPOTS:
			var at: Vector3 = offer.at + Vector3.FORWARD.rotated(Vector3.UP, TAU * step / SPOTS) * NEAR_M
			@warning_ignore("unsafe_method_access")
			at.y = _game.ctx.terrain.height(at.x, at.z) + UP_M
			await _hold(at, 0.1)
			@warning_ignore("unsafe_method_access")
			lead.begin(map_id, LockRows.park_first(map_id))
			await _hold(at, 0.3)
			@warning_ignore("unsafe_method_access")
			if lead.leading().get("key", "") == offer.key:
				return {"key": offer.key, "site": offer.site, "at": at}
	return {}


func _park(stage: int, map_id: String) -> void:
	await _enter(stage)
	var led := await _led_to_a_cache(map_id)
	if not _t.eq(map_id + ": whether the lamp leads to a cache", not led.is_empty(), map_id in LEADS) or led.is_empty():
		return
	@warning_ignore("return_value_discarded")
	_t.eq(map_id + ": with every box shut the line names the cache", _line(), PLAIN)

	@warning_ignore("unsafe_method_access")
	var boxes: Array = _game.world.interact.devices.filter(func(d: Variant) -> Variant: return is_instance_valid(d) and d.has_method("box_stands_open"))
	@warning_ignore("unsafe_method_access")
	var baskets: Array = boxes.filter(func(d: Variant) -> Variant: return d.spec.has("hook"))
	for basket: Variant in baskets:
		@warning_ignore("unsafe_method_access")
		_game.world.interact.fire(basket)
	await _hold(led.at, 0.3)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.check(map_id + ": (premise) a balloon's basket is open", not baskets.is_empty() and baskets.all(func(d: Variant) -> Variant: return d.broken()))
	@warning_ignore("return_value_discarded")
	_t.eq(map_id + ": a balloon's basket is no cache", _line(), PLAIN)

	var relic: Array = boxes.filter(func(d: Variant) -> Variant: return d.id == "relic_cache")
	if not _t.eq(map_id + ": the park has the relic's box", relic.size(), 1):
		return
	if not T.plant_active("--plant-box-stays-shut"):
		@warning_ignore("unsafe_method_access")
		_game.events.slammed.emit(relic[0].to_global(Vector3(0.0, 0.0, 8.0)), 30.0, 1.0)
	await _hold(led.at, 0.3)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	_t.eq(map_id + ": with the relic's box open the line means the other cache", [_line(), _game.world.park_lead.leading().get("key", "")], [OTHER, led.key])

	# The same park anew, where only another cache of the lamp's own is done.
	await _enter(stage)
	led = await _led_to_a_cache(map_id)
	if led.is_empty():
		return
	@warning_ignore("return_value_discarded")
	_t.eq(map_id + ": a new stay begins with the plain line", _line(), PLAIN)
	@warning_ignore("unsafe_method_access")
	var sites: Array = _game.world.activities.sites.filter(func(s: Variant) -> Variant: return s.id == "cracked_cache" and s != led.site)
	@warning_ignore("unsafe_method_access")
	var hidden: Array = sites.filter(func(s: Variant) -> Variant: return s.has_meta("find") or s.has_meta("room"))
	for place: Variant in hidden:
		place.done = true
	await _hold(led.at, 0.3)
	@warning_ignore("return_value_discarded")
	_t.check(map_id + ": (premise) the park hides places", not hidden.is_empty())
	@warning_ignore("return_value_discarded")
	_t.eq(map_id + ": a hidden place that was found is no cache", _line(), PLAIN)
	var second: Array = sites.filter(func(s: Variant) -> Variant: return not s.done)
	if second.is_empty():
		return
	second[0].done = true
	await _hold(led.at, 0.3)
	@warning_ignore("return_value_discarded")
	_t.eq(map_id + ": with another cache done the line means the other one", _line(), OTHER)
