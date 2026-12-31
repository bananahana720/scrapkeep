extends RefCounted

# The console's "event": starts one of a park's events as if its time had come, to see it from its first sign to its end.
# The first letters are enough; if two events begin with them, the first in the list starts.

const DevCommands := preload("res://src/dev/dev_commands.gd")
const EventDirector := preload("res://src/world/event_director.gd")


static func register(commands: DevCommands, director: Callable) -> void:
	commands.add("event", "[id]", "start one of this park's events as if its time had come, or list them with their phase",
		func(args: Array[String]) -> Variant:
			var here: EventDirector = director.call()
			return answer(here, DevCommands.word(args, 0, "")))


static func answer(director: EventDirector, word: String) -> Variant:
	if director == null:
		return "!no park yet"
	var phases: Dictionary[String, String] = {}
	for state: Dictionary in director.park_states():
		var row: Dictionary = state.row
		if state.weather:
			continue
		var shut: bool = row.get("off", false) and not row.get("by_hand", false)
		var phase: int = state.phase
		phases[str(row.id)] = "off" if shut else str(EventDirector.PHASE_NAMES[phase])
	if word.is_empty():
		var lines: PackedStringArray = []
		for id: String in phases:
			var _more := lines.append("%s %s" % [id, phases[id]])
		return {"ok": true, "text": "\n".join(lines), "data": phases}
	for id: String in phases:
		if not id.begins_with(word):
			continue
		if director.trigger_event(id):
			return "%s is called" % id
		return "!%s does not start: it is %s" % [id, phases[id]]
	return "!this park has: %s" % ", ".join(PackedStringArray(phases.keys()))
