extends RefCounted

# What a line may point at, and where each thing stands: park id -> a mark in that park's
# layout file that shows it is there. A line naming a thing plays only where it stands, or when
# the moment says it is there. A thing that stands nowhere keeps its lines out of the game
# until it is placed. A new thing gets its row here.

const ParkDefs := preload("res://src/core/park_defs.gd")

static var THINGS: Dictionary = _build_things()


static func _build_things() -> Dictionary:
	var dam: String = ParkDefs.PARKS[0]["map"]
	var flume: String = ParkDefs.PARKS[1]["map"]
	var pit: String = ParkDefs.PARKS[2]["map"]
	var sinkhole: String = ParkDefs.PARKS[3]["map"]
	var islands: String = ParkDefs.PARKS[4]["map"]
	var crown: String = ParkDefs.PARKS[5]["map"]
	var kilns: String = ParkDefs.ALL[6]["map"]
	return {
		"hoist": {pit: "hoist_house"},
		"lamp": {pit: "undercut_lamps", sinkhole: "gallery_lamps"},
		"lift": {dam: "service_lift", flume: "hollow_lift", pit: "tipple_lift", sinkhole: "great_room_lift"},
		"pump": {dam: "pump_yard", sinkhole: "pump_gallery"},
		"pylon": {flume: "surge_pylon"},
		"railing": {dam: "crest_rail", pit: "pipeline_rail"},
		"roof": {dam: "powerhouse_roof_ramp", pit: "hoist_roof_line", sinkhole: "west_tube_roof"},
		"winch": {dam: "dropship_winches", islands: "quay_winch_pad", crown: "fleet_gauntlet_winch"},
		"chimney": {dam: "chimney"},
		"cone": {sinkhole: "lava_cone_note"},
		"door": {dam: "hall_door_west", sinkhole: "sink_set_mouth_door", crown: "crown_post_door", kilns: "bottle_door"},
		"hook_mark": {dam: "slot_hook", sinkhole: "malpais_hook_1"},
		"seventh_lamp": {sinkhole: "gallery_lamps"},
		"ticket_desk": {sinkhole: "mining_pump_ticket"},
		"weigh_hut": {pit: "weigh_loop"},
		"bean": {}, "coal_bucket": {}, "cut_lift": {}, "drainpipe": {}, "lunch_tins": {}, "scrape": {},
		"turbine": {}, "waterwheel": {},
	}


# Things that are wherever the moment says they are: where the ball ended up (detail "into"),
# or what a trace is, lies beside, or is called (detail "things").
const SHOWN_BY_MOMENT := ["net", "seventh_lamp",
	"arrow", "circle", "dent", "knocks", "patch", "scratches", "skid", "split_sail", "stop", "track",
	"boot_print", "button", "crumbs", "glove", "grease", "hello", "numbered_planks", "pencil",
	"punched_board", "washer",
	"crown_perches", "dam_first", "flume_low", "pit_lip"]

# Drawn, but not yet readable from a rolling ball: no line names it until it is.
const UNREADABLE: Array[String] = ["punched_board"]


static func stands(thing: String, place: String, detail: Dictionary) -> bool:
	if thing in UNREADABLE:
		return false
	if String(detail.get("into", "")) == thing or (detail.get("things", []) as Array).has(thing):
		return true
	return (THINGS.get(thing, {}) as Dictionary).has(place)


static func reset_for_tests() -> void:
	THINGS = _build_things()
