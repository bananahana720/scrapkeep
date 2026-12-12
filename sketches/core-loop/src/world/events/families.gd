extends RefCounted

const Natural := preload("res://src/world/events/natural.gd")
const SCRIPTS := {
	"natural": Natural,
	"fleet": preload("res://src/world/events/fleet.gd"),
	"ancient": preload("res://src/world/events/ancient.gd"),
	"industrial": preload("res://src/world/events/industrial.gd"),
}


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
	return handlers


static func release(director, handlers: Dictionary) -> void:
	if director != null:
		director.reset_park_families()
	for handler in handlers.values():
		handler.release()
		if handler is Node:
			handler.free()
	handlers.clear()
