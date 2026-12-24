class_name SignalWire
extends RefCounted


static func arg_count(obj: Object, signal_name: String) -> int:
	for info in obj.get_signal_list():
		if info["name"] == signal_name:
			return (info["args"] as Array).size()
	return 0


static func listen(events: Object, signal_name: String, callable: Callable) -> void:
	if events.has_signal(signal_name) and not events.is_connected(signal_name, callable):
		events.connect(signal_name, callable)


# For what shows or sounds at the ball when a part is gained: at once, or when a part still on its way arrives.
static func listen_part_shown(events: Object, shown: Callable) -> void:
	var heard: Array = events.get_meta("part_shown", [])
	if shown in heard or not events.has_signal("part_gained"):
		return
	events.set_meta("part_shown", heard + [shown])
	events.connect("part_gained", func(part_id: String, source: String):
		var wait = events.get("part_on_its_way_s")
		if wait == null or wait <= 0.0:
			shown.call(part_id, source)
			return
		events.get_tree().create_timer(wait, false).timeout.connect(func():
			if shown.is_valid():
				shown.call(part_id, source)))
