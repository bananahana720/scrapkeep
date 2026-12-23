extends RefCounted

# Sample rows for tests of the park's event machinery. The game leaves most park rows off
# (park_events.gd); a test that needs one as its example names it on the park its director is built
# from, and the row then runs as its layout writes it.


# Names rows of a park to run. No ids: every row.
static func switch_on(park: Dictionary, ids: Array = []) -> Dictionary:
	var on := ids
	if on.is_empty():
		on = (park.get("event_rows", []) + park.get("weather_rows", [])).map(func(row): return row.id)
	park["events_on"] = on
	return park
