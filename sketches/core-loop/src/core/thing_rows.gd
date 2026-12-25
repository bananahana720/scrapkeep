extends RefCounted

# What a line may point at, and where each thing stands: park id -> a mark in that park's
# layout file that shows it is there. A line naming a thing plays only where it stands, or when
# the moment says it is there. A thing that stands nowhere keeps its lines out of the game
# until it is placed. A new thing gets its row here.

const THINGS := {
	"hoist": {"park_pit": "hoist_house"},
	"lamp": {"park_pit": "undercut_lamps", "park_sinkhole": "gallery_lamps"},
	"lift": {"park_dam": "service_lift", "park_flume": "hollow_lift", "park_pit": "tipple_lift",
		"park_sinkhole": "great_room_lift"},
	"pump": {"park_dam": "pump_yard", "park_sinkhole": "pump_gallery"},
	"pylon": {"park_flume": "surge_pylon"},
	"railing": {"park_dam": "crest_rail", "park_pit": "pipeline_rail"},
	"roof": {"park_dam": "powerhouse_roof_ramp", "park_pit": "hoist_roof_line", "park_sinkhole": "west_tube_roof"},
	"winch": {"park_dam": "dropship_winches", "park_islands": "quay_winch_pad", "park_crown": "fleet_gauntlet_winch"},
	"bean": {}, "chimney": {}, "coal_bucket": {}, "cone": {}, "cut_lift": {}, "door": {},
	"drainpipe": {}, "hook_mark": {}, "lunch_tins": {}, "scrape": {}, "ticket_desk": {},
	"turbine": {}, "waterwheel": {}, "weigh_hut": {},
}

# Things that are wherever the moment says they are: where the ball ended up (detail "into"),
# or what a trace is, lies beside, or is called (detail "things").
const SHOWN_BY_MOMENT := ["net", "seventh_lamp",
	"arrow", "circle", "dent", "knocks", "patch", "scratches", "skid", "split_sail", "stop", "track",
	"boot_print", "button", "crumbs", "glove", "grease", "hello", "numbered_planks", "pencil",
	"punched_board", "washer",
	"crown_perches", "dam_first", "flume_low", "pit_lip"]

# Drawn, but not yet readable from a rolling ball: no line names it until it is.
const UNREADABLE := ["punched_board"]


static func stands(thing: String, place: String, detail: Dictionary) -> bool:
	if thing in UNREADABLE:
		return false
	if String(detail.get("into", "")) == thing or (detail.get("things", []) as Array).has(thing):
		return true
	return (THINGS.get(thing, {}) as Dictionary).has(place)
