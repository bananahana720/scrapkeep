extends RefCounted
## Where the sound of a place goes: the lane of small effects (mix_rows.gd REST_BUS), so that it steps back in a fight and
## goes dull with a hurt.

const LANE := "SfxRest"


static func small() -> String:
	for bus: String in [LANE, "SFX"]:
		if AudioServer.get_bus_index(bus) >= 0:
			return bus
	return "Master"
