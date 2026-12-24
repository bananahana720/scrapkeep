extends RefCounted

# Where the double beat comes, park by park. A row with `at` is a place it frees: the beat falls so
# that the free second begins just before the ball gets there. It comes in about CHANCE of the runs
# and a minute after the last of its kind.
#   always      in every run, and without that minute
#   after_s     so many seconds into the stage; it frees nothing, and nothing waits for it
#   near_m      when the ball comes this near to `at`; it frees nothing
#   rest_s      how long after the beat before, if not the usual few seconds
#   until_seen  every time the ball gets there, until this player has once seen it free something
const CHANCE := 0.67
const ROWS := {
	"park_dam": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "stoplogs", "at": Vector2(128, 90), "always": true, "until_seen": true},
		{"id": "slot_bulkhead", "at": Vector2(20, 30)},
		{"id": "last_quiet", "at": Vector2(125, 330), "near_m": 60.0, "always": true, "rest_s": 10.0},
	],
	"park_flume": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "dominoes", "at": Vector2(-196, -415)},
	],
	"park_pit": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "ore_chutes", "at": Vector2(190, -85)},
	],
	"park_sinkhole": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "propped_room", "at": Vector2(0, -20)},
	],
	"park_islands": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "tram_halt", "at": Vector2(0, -430), "until_seen": true},
	],
	"park_crown": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "yard_thrower", "at": Vector2(0, -77)},
	],
	"park_kilns": [
		{"id": "opening", "after_s": 2.2, "always": true},
		{"id": "soft_room", "at": Vector2(-229, -32), "until_seen": true},
	],
}


static func of(map_id: String) -> Array:
	return ROWS.get(map_id, [])
