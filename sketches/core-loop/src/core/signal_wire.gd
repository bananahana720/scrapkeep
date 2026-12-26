class_name SignalWire
extends RefCounted

const PartShow := preload("res://src/core/part_show.gd")


static func arg_count(obj: Object, signal_name: String) -> int:
	for info in obj.get_signal_list():
		if info["name"] == signal_name:
			return (info["args"] as Array).size()
	return 0


static func listen(events: Object, signal_name: String, callable: Callable) -> void:
	if events.has_signal(signal_name) and not events.is_connected(signal_name, callable):
		events.connect(signal_name, callable)


# For what shows or sounds at the ball when a part is gained: at once, or when a part still on its way arrives.
# `note` is asked when the part is gained; its answer comes as the third argument.
static func listen_part_shown(events: Object, shown: Callable, note := Callable()) -> void:
	if not events.has_signal("part_gained"):
		return
	if not events.has_meta("part_shows"):
		events.set_meta("part_shows", [])
	var all: Array = events.get_meta("part_shows")
	if not all.any(func(one) -> bool: return one.shown == shown):
		all.append(PartShow.new(events, shown, note))
