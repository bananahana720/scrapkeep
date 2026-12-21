extends RefCounted

const StageReaper := preload("res://src/core/stage_reaper.gd")
const SiteBeats := preload("res://src/world/events/site_beats.gd")
const Weather := preload("res://src/world/events/weather.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const Natural := preload("res://src/world/events/natural.gd")
const SCRIPTS := {
	"natural": Natural,
	"fleet": preload("res://src/world/events/fleet.gd"),
	"ancient": preload("res://src/world/events/ancient.gd"),
	"industrial": preload("res://src/world/events/industrial.gd"),
}


# WorldLook already applies the all-stage sky. A passing front borrows the
# environment and the modifier's particle slot only for its live interval.
class WeatherFront:
	var _world
	var _weather: Weather
	var _id := ""

	func _init(world) -> void:
		_world = world

	func handle(action: String, row: Dictionary, context: Dictionary) -> void:
		if row.trigger.on == "always" and float(row.live_s) == 0.0:
			return
		if action == "land":
			_id = row.id
			var weather := Weather.new(_world.terrain.environment)
			weather.hook(action, row, context)
			_weather = weather
			_weather_audio(String(weather.current.get("sound", "")), String(weather.current.get("music_layer", "")))
		elif action == "end" and row.id == _id:
			release()

	func _weather_audio(sound_id: String, layer_id: String) -> void:
		var root_node = _world.get("ctx").get("root") if _world != null and _world.get("ctx") != null else null
		var pres = root_node.get("presentation") if root_node != null else null
		var audio = pres.get("audio") if pres != null else null
		if audio == null:
			return
		if sound_id == "" and layer_id == "":
			if audio.has_method("clear_weather"):
				audio.clear_weather()
		elif audio.has_method("set_weather"):
			audio.set_weather(sound_id, layer_id)

	func release() -> void:
		if _weather == null:
			return
		_weather.hook("end", {}, {})
		_weather_audio("", "")
		_weather = null
		_id = ""
		if is_instance_valid(_world.get("activities")):
			StageModifier.set_air(_world.activities.stage_modifier)


static func prepare(terrain, stage: int) -> Dictionary:
	if not terrain.is_ready(stage):
		terrain.prepare(stage)
		return {"status": "terrain_preparing"}
	return Natural.prewarm(terrain, stage)


static func build(world, director) -> Dictionary:
	var handlers := {}
	var map = world.terrain.map()
	if not "park" in map or map.park.is_empty():
		return handlers
	for family in SCRIPTS:
		var handler = SCRIPTS[family].new()
		if handler is Node:
			world.add_child(handler)
		handler.setup(world)
		director.register_family(family, Callable(handler, "handle"))
		handlers[family] = handler
	var beats := SiteBeats.new()
	world.add_child(beats)
	beats.setup(director)
	handlers.beats = beats
	var weather := WeatherFront.new(world)
	director.register_family("weather", weather.handle)
	handlers.weather = weather
	return handlers


static func release(director, handlers: Dictionary, reap_host: Node = null) -> void:
	if director != null:
		director.reset_park_families()
	var dying: Array = []
	var defer_free: bool = reap_host != null and is_instance_valid(reap_host) and reap_host.is_inside_tree()
	for handler in handlers.values():
		handler.release()
		if handler is Node:
			if defer_free:
				for child in (handler as Node).get_children():
					dying.append(child)
	if defer_free and not dying.is_empty():
		StageReaper.take(reap_host, dying, 1200)
	for handler in handlers.values():
		if handler is Node:
			handler.free()
	handlers.clear()
